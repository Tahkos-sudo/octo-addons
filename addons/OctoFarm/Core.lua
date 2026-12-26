--[[-------------------------------------------------------------------------
  OctoFarm - noeuds de recolte sur la carte et la minimap
  Client OctoForever (Interface 16001)

  Les donnees viennent de la base pfQuest d'Octo (vanilla + surcouche Turtle),
  converties en uiMapID du client Forever. Voir Data.lua.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local HBD     = LibStub("HereBeDragons-2.0")
local HBDPins = LibStub("HereBeDragons-Pins-2.0")

local HERB, ORE, CHEST = 1, 2, 3

-- Couleurs et libelles par type de noeud
local KIND = {
  [HERB]  = { label = "Herbes",   color = { 0.25, 0.90, 0.30 } },
  [ORE]   = { label = "Minerais", color = { 0.95, 0.60, 0.15 } },
  [CHEST] = { label = "Coffres",  color = { 1.00, 0.85, 0.25 } },
}

local DEFAULTS = {
  herb = true, ore = true, chest = false,
  minimap = true, worldmap = true,
  size = 16,
  realIcons = true,         -- l'icone de l'objet plutot qu'un carre de couleur
  hidden = {},              -- index de nom -> true : ce type precis est masque
  minimapAngle = 212,       -- position du bouton autour de la minimap
  customZones = {},         -- nom de zone custom -> uiMapID appris en jeu
}

local db                      -- raccourci vers OctoFarmDB
local minimapPool, mapPool = {}, {}
local minimapUsed, mapUsed = 0, 0
local currentMapID

--[[-------------------------------------------------------------------------
  Utilitaires
---------------------------------------------------------------------------]]

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OctoFarm|r : " .. msg)
end

local function IsKindShown(kind)
  if kind == HERB  then return db.herb  end
  if kind == ORE   then return db.ore   end
  if kind == CHEST then return db.chest end
  return false
end

-- Un noeud s'affiche si sa categorie est active ET si son type precis n'a pas
-- ete decoche dans le panneau.
--
-- db.hidden est indexe par NOM, pas par numero : les numeros changent des que
-- la base pfQuest est regeneree, et les filtres du joueur se mettraient alors
-- a masquer n'importe quoi.
local function IsNodeShown(p)
  return IsKindShown(p[3]) and not db.hidden[ns.names[p[4]]]
end

--[[-------------------------------------------------------------------------
  Icones reelles

  Chaque noeud donne un objet (Icons.lua fait la correspondance). On demande
  son icone au client plutot que d'en embarquer une : l'art est donc toujours
  celui de ta version du jeu. Les coffres n'ont pas d'objet du meme nom, et
  les quelques noeuds custom non plus : ils prennent l'icone de metier.
---------------------------------------------------------------------------]]

local FALLBACK = {
  [HERB]  = "Interface\\Minimap\\Tracking\\Herbalism",
  [ORE]   = "Interface\\Minimap\\Tracking\\Mining",
  [CHEST] = "Interface\\Icons\\INV_Box_01",
}

local texCache = {}

local function NodeTexture(nameIndex, kind)
  local cached = texCache[nameIndex]
  if cached ~= nil then return cached end

  local file
  local itemID = ns.nodeItem and ns.nodeItem[nameIndex]
  if itemID then
    if C_Item and C_Item.GetItemIconByID then
      local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
      if ok and icon then file = icon end
    end
    if not file and GetItemIcon then
      local ok, icon = pcall(GetItemIcon, itemID)
      if ok and icon then file = icon end
    end
  end

  file = file or FALLBACK[kind] or FALLBACK[CHEST]
  texCache[nameIndex] = file
  return file
end

-- Les noms presents dans les donnees, ranges par categorie. Sert au panneau.
local namesByKind

function ns.NamesByKind()
  if namesByKind then return namesByKind end

  local kindOf = {}
  local function scan(pts)
    for i = 1, #pts do
      local p = pts[i]
      kindOf[p[4]] = p[3]
    end
  end
  for _, pts in pairs(ns.zones) do scan(pts) end
  for _, pts in pairs(ns.pendingZones) do scan(pts) end

  namesByKind = { [HERB] = {}, [ORE] = {}, [CHEST] = {} }
  for idx, kind in pairs(kindOf) do
    local list = namesByKind[kind]
    if list then list[#list + 1] = { index = idx, name = ns.names[idx] or ("?" .. idx) } end
  end
  for _, list in pairs(namesByKind) do
    table.sort(list, function(a, b) return a.name < b.name end)
  end
  return namesByKind
end

-- Les noeuds des zones custom d'Octo sont ranges par nom tant que leur
-- uiMapID est inconnu. Une fois appris, ils rejoignent ns.zones.
local function MergeResolvedZone(zoneName, uiMapID)
  local pts = ns.pendingZones[zoneName]
  if not pts or not uiMapID or uiMapID == 0 then return false end

  local dest = ns.zones[uiMapID]
  if not dest then
    dest = {}
    ns.zones[uiMapID] = dest
  end
  for i = 1, #pts do
    dest[#dest + 1] = pts[i]
  end

  ns.pendingZones[zoneName] = nil
  db.customZones[zoneName] = uiMapID
  return true
end

-- Appelee a chaque changement de zone : si la zone courante est une zone
-- custom dont on ne connaissait pas encore l'uiMapID, on l'apprend.
local function LearnCurrentZone(uiMapID)
  if not uiMapID or uiMapID == 0 then return end
  local info = C_Map.GetMapInfo(uiMapID)
  local name = info and info.name
  if not name then return end

  if ns.pendingZones[name] then
    local n = #ns.pendingZones[name]
    if MergeResolvedZone(name, uiMapID) then
      Print(("zone custom reconnue : |cffffd100%s|r (%d noeuds, uiMapID %d)")
        :format(name, n, uiMapID))
    end
  end
end

-- Les zones custom deja apprises lors d'une session precedente
local function ApplyLearnedZones()
  for name, uiMapID in pairs(db.customZones) do
    if ns.pendingZones[name] then
      MergeResolvedZone(name, uiMapID)
    end
  end
end

--[[-------------------------------------------------------------------------
  Icones (mises en commun pour eviter d'en recreer a chaque rafraichissement)
---------------------------------------------------------------------------]]

local function CreateIcon(parent, isWorldMap)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(db.size, db.size)

  -- Un liseré colore par categorie, lisible d'un coup d'oeil, et l'art de
  -- l'objet a l'interieur.
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bg:SetAllPoints(f)
  f.bg = bg

  local tex = f:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  -- L'art des icones d'objet a un cadre peint : on le rogne.
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.tex = tex

  if isWorldMap then
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
      if not self.nodeName then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.nodeName, 1, 1, 1)
      local k = KIND[self.kind]
      if k then
        GameTooltip:AddLine(k.label, k.color[1], k.color[2], k.color[3])
      end
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  return f
end

-- Habille une icone selon le noeud qu'elle represente.
function ns.Dress(icon, p)
  local c = KIND[p[3]].color
  icon.tex:ClearAllPoints()
  if db.realIcons then
    -- L'art de l'objet se suffit : pas de fond, l'icone occupe tout le carre.
    icon.bg:Hide()
    icon.tex:SetAllPoints(icon)
    icon.tex:SetTexture(NodeTexture(p[4], p[3]))
    icon.tex:SetVertexColor(1, 1, 1)
  else
    -- Repli historique : un carre de couleur sur fond sombre.
    icon.bg:Show()
    icon.bg:SetVertexColor(0, 0, 0, 0.85)
    icon.tex:SetPoint("TOPLEFT", icon, "TOPLEFT", 2, -2)
    icon.tex:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
    icon.tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    icon.tex:SetVertexColor(c[1], c[2], c[3])
  end
end

local function AcquireIcon(pool, usedCount, isWorldMap)
  local f = pool[usedCount + 1]
  if not f then
    f = CreateIcon(UIParent, isWorldMap)
    pool[usedCount + 1] = f
  end
  f:SetSize(db.size, db.size)
  return f
end

--[[-------------------------------------------------------------------------
  Affichage
---------------------------------------------------------------------------]]

local function RefreshMinimap()
  HBDPins:RemoveAllMinimapIcons(ns)
  minimapUsed = 0
  if not db.minimap then return end

  local uiMapID = currentMapID
  local pts = uiMapID and ns.zones[uiMapID]
  if not pts then return end

  for i = 1, #pts do
    local p = pts[i]            -- { x, y, kind, nameIndex }
    if IsNodeShown(p) then
      minimapUsed = minimapUsed + 1
      local icon = AcquireIcon(minimapPool, minimapUsed - 1, false)
      ns.Dress(icon, p)
      HBDPins:AddMinimapIconMap(ns, icon, uiMapID, p[1] / 100, p[2] / 100, false, false)
    end
  end
end

local function RefreshWorldMap()
  HBDPins:RemoveAllWorldMapIcons(ns)
  mapUsed = 0
  if not db.worldmap or not WorldMapFrame or not WorldMapFrame:IsShown() then return end

  local uiMapID = WorldMapFrame:GetMapID()
  local pts = uiMapID and ns.zones[uiMapID]
  if not pts then return end

  for i = 1, #pts do
    local p = pts[i]
    if IsNodeShown(p) then
      mapUsed = mapUsed + 1
      local icon = AcquireIcon(mapPool, mapUsed - 1, true)
      ns.Dress(icon, p)
      icon.nodeName = ns.names[p[4]]
      icon.kind = p[3]
      HBDPins:AddWorldMapIconMap(ns, icon, uiMapID, p[1] / 100, p[2] / 100)
    end
  end
end

local function RefreshAll()
  RefreshMinimap()
  RefreshWorldMap()
end
ns.RefreshAll = RefreshAll

--[[-------------------------------------------------------------------------
  Evenements
---------------------------------------------------------------------------]]

local function UpdateZone()
  local uiMapID = C_Map.GetBestMapForUnit("player")
  if uiMapID == currentMapID then return end
  currentMapID = uiMapID
  LearnCurrentZone(uiMapID)
  RefreshMinimap()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("ZONE_CHANGED_INDOORS")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")

f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end

    OctoFarmDB = OctoFarmDB or {}
    db = OctoFarmDB
    for k, v in pairs(DEFAULTS) do
      if db[k] == nil then db[k] = v end
    end
    -- Les versions <= 2.1 indexaient les filtres par numero de nom. Ces
    -- numeros ne veulent plus rien dire : on les ecarte.
    for k in pairs(db.hidden) do
      if type(k) ~= "string" then db.hidden[k] = nil end
    end
    ApplyLearnedZones()
    if ns.PanelInit then ns.PanelInit(db) end

    if WorldMapFrame then
      WorldMapFrame:HookScript("OnShow", RefreshWorldMap)
      WorldMapFrame:HookScript("OnHide", function()
        HBDPins:RemoveAllWorldMapIcons(ns)
        mapUsed = 0
      end)
      -- Changement de carte affichee (zoom, navigation entre zones)
      if WorldMapFrame.OnMapChanged then
        hooksecurefunc(WorldMapFrame, "OnMapChanged", RefreshWorldMap)
      end
    end

  else
    UpdateZone()
    if event == "PLAYER_ENTERING_WORLD" then
      RefreshWorldMap()
    end
  end
end)

--[[-------------------------------------------------------------------------
  Commandes
---------------------------------------------------------------------------]]

local function Toggle(key, label)
  db[key] = not db[key]
  Print(label .. " : " .. (db[key] and "|cff40ff40ON|r" or "|cffff4040OFF|r"))
  RefreshAll()
  if ns.PanelRedraw then ns.PanelRedraw() end
end

SLASH_OCTOFARM1 = "/of"
SLASH_OCTOFARM2 = "/octofarm"
SlashCmdList["OCTOFARM"] = function(msg)
  local cmd, val = msg:lower():match("^(%S*)%s*(.-)%s*$")

  if cmd == "panneau" or cmd == "panel" or cmd == "filtres" then
    if ns.TogglePanel then ns.TogglePanel() end

  elseif cmd == "icones" or cmd == "icons" then
    db.realIcons = not db.realIcons
    Print("icones reelles : " .. (db.realIcons and "|cff40ff40ON|r" or "|cffff4040OFF|r"))
    RefreshAll()

  elseif cmd == "reset" then
    wipe(db.hidden)
    Print("tous les types de noeuds sont a nouveau affiches.")
    RefreshAll()
    if ns.PanelRedraw then ns.PanelRedraw() end

  elseif cmd == "herb" or cmd == "herbe" or cmd == "herbes" then
    Toggle("herb", "Herbes")
  elseif cmd == "ore" or cmd == "minerai" or cmd == "minerais" then
    Toggle("ore", "Minerais")
  elseif cmd == "chest" or cmd == "coffre" or cmd == "coffres" then
    Toggle("chest", "Coffres")
  elseif cmd == "mini" or cmd == "minimap" then
    Toggle("minimap", "Affichage minimap")
  elseif cmd == "map" or cmd == "carte" then
    Toggle("worldmap", "Affichage carte")
  elseif cmd == "size" or cmd == "taille" then
    local n = tonumber(val)
    if n and n >= 4 and n <= 24 then
      db.size = n
      Print("taille des icones : " .. n)
      RefreshAll()
    else
      Print("taille entre 4 et 24. Exemple : /of taille 12")
    end

  elseif cmd == "status" or cmd == "etat" then
    local zones, pts = 0, 0
    for _, v in pairs(ns.zones) do zones = zones + 1; pts = pts + #v end
    local waiting = 0
    for _ in pairs(ns.pendingZones) do waiting = waiting + 1 end
    Print(("%d zones connues, %d noeuds charges"):format(zones, pts))
    Print(("zones custom en attente de reconnaissance : %d"):format(waiting))
    local masked = 0
    for _ in pairs(db.hidden) do masked = masked + 1 end
    Print(("icones reelles : %s | types de noeuds masques : %d")
      :format(db.realIcons and "ON" or "off", masked))
    Print(("herbes %s | minerais %s | coffres %s | minimap %s | carte %s")
      :format(db.herb and "ON" or "off", db.ore and "ON" or "off",
              db.chest and "ON" or "off", db.minimap and "ON" or "off",
              db.worldmap and "ON" or "off"))
    if currentMapID then
      local info = C_Map.GetMapInfo(currentMapID)
      Print(("zone courante : %s (uiMapID %d) - %d noeuds affiches")
        :format(info and info.name or "?", currentMapID, minimapUsed))
    end

  else
    Print("commandes :")
    Print("  /of herbes | minerais | coffres   - afficher ou masquer un type")
    Print("  /of minimap | carte               - afficher ou masquer un support")
    Print("  /of taille 12                     - taille des icones (4-24)")
    Print("  /of panneau                       - panneau de filtres")
    Print("  /of icones                        - icones reelles ou carres de couleur")
    Print("  /of reset                         - reafficher tous les types")
    Print("  /of etat                          - diagnostic")
  end
end
