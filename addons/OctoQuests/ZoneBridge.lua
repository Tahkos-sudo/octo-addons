--[[-------------------------------------------------------------------------
  Pont de zones : relie les identifiants de zone d'Octo aux cartes du client.

  Questie place ses marqueurs en traduisant un areaId en uiMapID via sa table
  ZoneDB. Les zones ajoutees par Octo (Gilneas, Grim Reaches, Balor...) n'y
  figurent pas, donc les quetes qui s'y trouvent n'obtenaient aucun marqueur.

  Le client, lui, connait ses propres zones : C_Map.GetAreaInfo(areaId) en
  donne le nom. On apparie ce nom avec celui des cartes du client, et on
  complete ZoneDB avec le resultat.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local bridge = {
  resolved = {},     -- areaId -> uiMapID
  reverse = {},      -- uiMapID -> areaId
  unresolved = {},   -- areaId -> nom cherche
  hooked = false,
  count = 0,
}
ns.zoneBridge = bridge

function bridge.BuildReverse()
  local reverse = {}
  for areaId, uiMapId in pairs(bridge.resolved) do
    if not reverse[uiMapId] then reverse[uiMapId] = areaId end
  end
  bridge.reverse = reverse
end

-- Plage de balayage des cartes. Les zones classiques tiennent sous 2000 ;
-- on va au-dela pour couvrir d'eventuelles cartes custom d'Octo.
local MAX_UIMAP = 3000

--[[-------------------------------------------------------------------------
  Index des cartes du client : nom -> uiMapID
---------------------------------------------------------------------------]]

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function BuildMapIndex()
  local byName, byTrimmed = {}, {}
  local found = 0

  local function record(id, info)
    if not info or type(info.name) ~= "string" or info.name == "" then return end
    local mapType = info.mapType or 0
    local current = byName[info.name]
    -- A noms egaux, on prefere une carte de type Zone (3), puis le plus petit id.
    if (not current)
      or (mapType == 3 and current.mapType ~= 3)
      or (mapType == current.mapType and id < current.id) then
      byName[info.name] = { id = id, mapType = mapType }
      found = found + 1
    end
    local t = trim(info.name)
    if t ~= info.name and not byTrimmed[t] then
      byTrimmed[t] = { id = id, mapType = mapType }
    end
  end

  -- 1. Balayage direct des identifiants de carte.
  for id = 1, MAX_UIMAP do
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok then record(id, info) end
  end
  -- Les cartes de donjon ajoutees par Octo.
  for id = 9000, 9399 do
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok then record(id, info) end
  end

  -- 2. Parcours de l'arbre des cartes depuis les racines connues. Couvre les
  --    cartes custom dont l'identifiant sortirait de la plage ci-dessus.
  if C_Map.GetMapChildrenInfo then
    local roots = { 946, 947 }
    local ok, current = pcall(C_Map.GetBestMapForUnit, "player")
    if ok and current then roots[#roots + 1] = current end

    for _, root in ipairs(roots) do
      local ok2, children = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
      if ok2 and type(children) == "table" then
        for _, child in ipairs(children) do
          if child and child.mapID then
            record(child.mapID, child)
          end
        end
      end
    end
  end

  bridge.mapsIndexed = found
  return byName, byTrimmed
end

--[[-------------------------------------------------------------------------
  Resolution
---------------------------------------------------------------------------]]

---@param saved table? stockage persistant
---@param force boolean? ignorer le cache et rebalayer les cartes
local function Resolve(saved, force)
  -- Un resultat deja calcule evite de rebalayer les cartes a chaque connexion.
  -- Une nouvelle tentative, elle, doit rebalayer : si le cache vient d'un
  -- client pas encore pret, le relire ne corrigerait jamais rien.
  if (not force) and saved and type(saved.zoneMap) == "table" and saved.version == ns.ZONE_VERSION then
    local n = 0
    for areaId, uiMapId in pairs(saved.zoneMap) do
      bridge.resolved[areaId] = uiMapId
      n = n + 1
    end
    if n > 0 then
      bridge.count = n
      bridge.fromCache = true
      bridge.BuildReverse()
      return
    end
  end

  local byName, byTrimmed = BuildMapIndex()
  local n = 0

  bridge.resolved = {}
  bridge.unresolved = {}

  for areaId, fallbackName in pairs(ns.customAreas) do
    -- Le nom donne par le client fait foi ; le notre ne sert qu'en secours.
    local names = {}
    local ok, clientName = pcall(C_Map.GetAreaInfo, areaId)
    if ok and type(clientName) == "string" and clientName ~= "" then
      names[#names + 1] = clientName
    end
    if type(fallbackName) == "string" and fallbackName ~= names[1] then
      names[#names + 1] = fallbackName
    end

    local match
    for _, name in ipairs(names) do
      match = byName[name] or byTrimmed[name] or byName[trim(name)] or byTrimmed[trim(name)]
      if match then break end
    end

    if match then
      bridge.resolved[areaId] = match.id
      n = n + 1
    else
      bridge.unresolved[areaId] = names[1] or ("areaId " .. areaId)
    end
  end

  bridge.count = n
  bridge.fromCache = false
  bridge.BuildReverse()

  -- On ne met en cache qu'un resultat utile : si les cartes du client
  -- n'etaient pas encore pretes, il faut pouvoir reessayer plus tard.
  if saved and n > 0 then
    saved.zoneMap = {}
    for areaId, uiMapId in pairs(bridge.resolved) do saved.zoneMap[areaId] = uiMapId end
    saved.version = ns.ZONE_VERSION
  end
end

--[[-------------------------------------------------------------------------
  Greffe sur ZoneDB

  On n'ecrit pas dans les tables de Questie : on enveloppe ses deux fonctions
  de traduction. Nos zones passent par nous, tout le reste par Questie, et
  une mise a jour de Questie ne casse rien.
---------------------------------------------------------------------------]]

local function Hook()
  if bridge.hooked then return true end
  if type(QuestieLoader) ~= "table" or type(QuestieLoader.ImportModule) ~= "function" then
    return false, "QuestieLoader indisponible"
  end

  local ok, ZoneDB = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
  if not ok or type(ZoneDB) ~= "table" then
    return false, "module ZoneDB introuvable"
  end

  local originalGetUiMap = ZoneDB.GetUiMapIdByAreaId
  if type(originalGetUiMap) ~= "function" then
    return false, "ZoneDB:GetUiMapIdByAreaId absent"
  end

  ZoneDB.GetUiMapIdByAreaId = function(self, areaId)
    local mapped = bridge.resolved[areaId]
    if mapped then return mapped end
    return originalGetUiMap(self, areaId)
  end

  -- Sens inverse : sans cela, ouvrir la carte d'une zone custom peut lever
  -- une erreur, la fonction d'origine se terminant par un error().
  -- On lit bridge.reverse a l'appel, et non une copie figee ici : la table
  -- est reconstruite a chaque resolution, y compris lors d'un reessai.
  local originalGetArea = ZoneDB.GetAreaIdByUiMapId
  if type(originalGetArea) == "function" then
    ZoneDB.GetAreaIdByUiMapId = function(self, uiMapId)
      local ok2, result = pcall(originalGetArea, self, uiMapId)
      if ok2 and result then return result end
      return bridge.reverse[uiMapId]
    end
  end

  bridge.hooked = true
  return true
end

bridge.Resolve = Resolve
bridge.Hook = Hook
