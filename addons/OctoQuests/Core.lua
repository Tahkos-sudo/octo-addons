--[[-------------------------------------------------------------------------
  OctoQuests - les quetes custom d'Octo dans Questie
  Client OctoForever (Interface 16001)

  Les donnees viennent de la base pfQuest d'Octo. Elles sont injectees dans
  QuestieDB par son API publique de Corrections dynamiques : une correction
  dynamique peut creer une entite absente de la base ("backend ids plus
  overlay-added ids", QuestieDB/src/read/shared.lua).
---------------------------------------------------------------------------]]

local ADDON, ns = ...

-- Contrat QuestieDB contre lequel cet addon est ecrit (QuestieDB/src/config.lua).
local CONTRACT = 6
local OWNER = "OctoQuests"

-- A incrementer quand ns.customAreas change : invalide la correspondance
-- de zones mise en cache chez le joueur.
ns.ZONE_VERSION = 2

local applied = false
local lastError
local zoneStatus = "non tente"

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OctoQuests|r : " .. msg)
end

--[[-------------------------------------------------------------------------
  Enregistrement aupres de QuestieDB
---------------------------------------------------------------------------]]

-- Questie ne connait que les races de Forever : sans ca, un Haut-elfe ou un
-- Gobelin ne voit aucune des quetes ouvertes a toute sa faction.
function ns.RaceRows()
  local rows = {}
  for _, id in ipairs(ns.allianceQuests or {}) do rows[id] = { [6] = 589 } end
  for _, id in ipairs(ns.hordeQuests or {}) do rows[id] = { [6] = 434 } end
  return rows
end

local function Apply()
  if applied then return true end

  if type(GetLibQuestieDB) ~= "function" then
    lastError = "QuestieDB n'est pas charge (GetLibQuestieDB absent)."
    return false
  end

  local lib, message = GetLibQuestieDB(CONTRACT, ADDON)
  if not lib then
    lastError = "QuestieDB a refuse le contrat " .. CONTRACT .. " : " .. tostring(message)
    return false
  end

  if type(lib.GetRegistrar) ~= "function" then
    lastError = "cette version de QuestieDB n'expose pas GetRegistrar."
    return false
  end

  local reg = lib.GetRegistrar(OWNER)

  -- Corrections dynamiques : appliquees a la lecture, c'est la voie prevue
  -- pour un addon tiers. Les corrections statiques, elles, ne sont pas
  -- livrees aux joueurs.
  local ok, err = pcall(function()
    reg.RegisterRuntimeCorrection("quest",  "octo-quests",  function() return ns.quests  end)
    reg.RegisterRuntimeCorrection("quest",  "octo-classic", function() return ns.questFixes end)
    reg.RegisterRuntimeCorrection("quest",  "octo-races",   ns.RaceRows)
    reg.RegisterRuntimeCorrection("item",   "octo-items",   function() return ns.items   end)
    reg.RegisterRuntimeCorrection("npc",    "octo-npcs",    function() return ns.npcs    end)
    reg.RegisterRuntimeCorrection("object", "octo-objects", function() return ns.objects end)
    reg.Apply()
  end)

  if not ok then
    lastError = "echec de l'enregistrement : " .. tostring(err)
    return false
  end

  applied = true
  ns.lib = lib
  return true
end

--[[-------------------------------------------------------------------------
  Comptage, pour le diagnostic
---------------------------------------------------------------------------]]

local function Count(t)
  local n = 0
  for _ in pairs(t or {}) do n = n + 1 end
  return n
end

--[[-------------------------------------------------------------------------
  Cycle de vie
---------------------------------------------------------------------------]]

-- Le pont de zones a besoin que Questie soit charge et initialise, donc on
-- l'installe a PLAYER_LOGIN et pas avant.
local function SetupZones(force)
  OctoQuestsDB = OctoQuestsDB or {}
  local bridge = ns.zoneBridge
  if not bridge then
    zoneStatus = "module absent"
    return
  end

  local ok, err = pcall(bridge.Resolve, OctoQuestsDB, force)
  if not ok then
    zoneStatus = "echec de la resolution : " .. tostring(err)
    return
  end

  local hooked, reason = bridge.Hook()
  if not hooked then
    zoneStatus = "zones resolues mais non greffees (" .. tostring(reason) .. ")"
    return
  end

  local missing = Count(bridge.unresolved)
  zoneStatus = ("%d zones d'Octo reliees a leur carte%s%s")
    :format(bridge.count,
            bridge.fromCache and " (depuis le cache)" or "",
            missing > 0 and (", %d non trouvees"):format(missing) or "")
end

-- Les cartes du client ne sont pas forcement lisibles des la connexion
-- (C_Map a besoin d'un client entierement charge). On reessaie donc, en
-- s'arretant des que tout est resolu.
local zoneAttempts = 0

local function TryZones(isRetry)
  zoneAttempts = zoneAttempts + 1
  local before = (ns.zoneBridge and ns.zoneBridge.count) or 0

  SetupZones(isRetry)

  local bridge = ns.zoneBridge
  local after = (bridge and bridge.count) or 0

  -- On ne reparle au joueur que si une nouvelle tentative a servi a quelque chose.
  if isRetry and after > before then
    Print("zones : " .. zoneStatus .. ".")
  end

  local incomplete = (not bridge) or Count(bridge.unresolved) > 0
  if incomplete and zoneAttempts < 4 and C_Timer and C_Timer.After then
    C_Timer.After(zoneAttempts * 5, function() TryZones(true) end)
  end
end

local zonesStarted = false

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 ~= ADDON then return end

  local injected = Apply()
  if ns.fixes then ns.fixes.Install() end

  if event == "PLAYER_LOGIN" then
    if injected then
      Print(("v2.1.3 : %d quetes d'Octo et %d objets de quete ajoutes a Questie.")
        :format(Count(ns.quests), Count(ns.items)))
    else
      Print("|cffff6060inactif|r : " .. tostring(lastError))
      Print("Tape |cffffd100/oq etat|r pour le detail.")
    end

  elseif event == "PLAYER_ENTERING_WORLD" and not zonesStarted then
    -- Les cartes ne sont lisibles qu'une fois le monde charge, pas des
    -- PLAYER_LOGIN. On part d'ici, avec des reessais si besoin.
    zonesStarted = true
    TryZones(false)
    -- Les fantomes de Forever : on attend que Questie ait demarre, Ghosts.lua
    -- s'en charge et reessaie tout seul.
    if ns.ghosts then ns.ghosts.Start() end
    if C_Timer and C_Timer.After then
      C_Timer.After(2, function() Print("zones : " .. zoneStatus .. ".") end)
    else
      Print("zones : " .. zoneStatus .. ".")
    end
  end
end)

--[[-------------------------------------------------------------------------
  Commandes
---------------------------------------------------------------------------]]

SLASH_OCTOQUESTS1 = "/oq"
SLASH_OCTOQUESTS2 = "/octoquests"
SlashCmdList["OCTOQUESTS"] = function(msg)
  local cmd, val = msg:lower():match("^(%S*)%s*(.-)%s*$")

  if cmd == "etat" or cmd == "status" or cmd == "" then
    Print(("donnees chargees : %d quetes, %d PNJ, %d objets")
      :format(Count(ns.quests), Count(ns.npcs), Count(ns.objects)))
    if applied then
      Print("enregistrement aupres de QuestieDB : |cff40ff40actif|r")
    else
      Print("enregistrement aupres de QuestieDB : |cffff6060inactif|r")
      Print("raison : " .. tostring(lastError or "non tente"))
    end
    Print("zones : " .. zoneStatus)
    if ns.ghosts then Print("fantomes de Forever : " .. ns.ghosts.status) end
    if ns.zoneBridge then
      Print(("cartes du client indexees : %s"):format(tostring(ns.zoneBridge.mapsIndexed or "non balaye")))
    end

    local bridge = ns.zoneBridge
    if bridge and next(bridge.unresolved or {}) then
      local list = {}
      for areaId, name in pairs(bridge.unresolved) do
        list[#list + 1] = ("%s (%d)"):format(tostring(name), areaId)
      end
      Print("zones non trouvees : " .. table.concat(list, ", "))
    end

    if ns.fixes then
      local x = ns.fixes
      Print(("corrections : %s | objectifs remis en ordre %d | mobs trop forts caches %d | quetes fermees %d%s")
        :format(x.installed and "actives" or "|cffff6060inactives|r", x.reordered, x.trimmed, x.closed,
          #x.missing > 0 and " | absent : " .. table.concat(x.missing, ", ") or ""))
    end
    Print("Verifie une quete precise avec |cffffd100/oq test <id>|r, par exemple /oq test 41814")

  elseif cmd == "zones" then
    local bridge = ns.zoneBridge
    if not bridge then
      Print("pont de zones absent.")
      return
    end
    Print(zoneStatus)
    Print(("cartes du client indexees : %s"):format(tostring(bridge.mapsIndexed or "non balaye")))
    local shown = 0
    for areaId, uiMapId in pairs(bridge.resolved) do
      local info = C_Map.GetMapInfo(uiMapId)
      Print(("  areaId %d -> carte %d  %s"):format(areaId, uiMapId, info and info.name or "?"))
      shown = shown + 1
      if shown >= 40 then Print("  ...") break end
    end

  elseif cmd == "rezones" then
    OctoQuestsDB = OctoQuestsDB or {}
    OctoQuestsDB.zoneMap = nil
    OctoQuestsDB.version = nil
    ns.zoneBridge.resolved = {}
    ns.zoneBridge.unresolved = {}
    zoneAttempts = 0
    TryZones(true)
    Print("correspondance de zones recalculee : " .. zoneStatus)
    Print(("cartes du client indexees : %s"):format(tostring(ns.zoneBridge.mapsIndexed or "?")))

  elseif cmd == "fantomes" or cmd == "ghosts" then
    local g = ns.ghosts
    if not g then Print("module Ghosts absent.") return end
    OctoQuestsDB = OctoQuestsDB or {}

    if val == "off" then
      OctoQuestsDB.hideGhosts = false
      g.Restore(true)
      Print("les quetes de Forever redeviennent visibles.")
    elseif val == "on" then
      OctoQuestsDB.hideGhosts = true
      g.Apply(true)
    elseif val == "liste" or val == "list" then
      g.ListSpared()
    elseif tonumber(val) then
      g.Explain(tonumber(val))
    else
      Print(g.status)
      Print(("liste blanche d'Octo : %d quetes"):format(#(ns.octoQuestIds or {})))
      if g.scanned > 0 then
        Print(("base de Questie : %d quetes ; masquees par nous : %d"):format(g.scanned, g.count))
      end
      Print(("zones propres a Octo reconnues : %d ; quetes gardees a ce titre : %d")
        :format(g.octoZones or 0, g.keptZone or 0))
      local a, b, n = g.LogSources()
      Print(("journal lisible : %s | terminees lisibles : %s | %d quetes connues de toi | %d relectures")
        :format(a, b, n, g.rechecks))
      Print("  /oq fantomes liste - les quetes que tu as et que notre liste ignore")
      Print("  /oq fantomes <id>  - pourquoi cette quete est masquee ou non")
      Print("  /oq fantomes off   - tout rendre visible")
      Print("  /oq fantomes on    - remasquer")
    end

  elseif cmd == "test" then
    local id = tonumber(val)
    if not id then
      Print("donne un identifiant de quete, par exemple /oq test 41814")
      return
    end

    local row = ns.quests[id]
    if row then
      Print(("dans nos donnees : |cffffd100%s|r"):format(tostring(row[1])))
    else
      Print("cet identifiant n'est pas dans nos donnees.")
    end

    -- Lecture via QuestieDB : c'est la vraie preuve que l'injection a pris
    if ns.lib and ns.lib.Quest then
      local okName, name = pcall(ns.lib.Quest.name, id)
      local okExists, exists = pcall(ns.lib.Quest.Exists, id)
      Print(("vu par QuestieDB : Exists=%s  name=%s")
        :format(okExists and tostring(exists) or "erreur",
                okName and tostring(name) or "erreur"))
    else
      Print("QuestieDB n'est pas accessible pour verifier.")
    end

  elseif cmd == "niveaux" then
    OctoQuestsDB = OctoQuestsDB or {}
    OctoQuestsDB.allLevels = not OctoQuestsDB.allLevels or nil
    Print(OctoQuestsDB.allLevels and "tous les mobs sont montres, meme trop forts. Fais /reload."
      or "les mobs trop forts pour la quete sont caches. Fais /reload.")

  elseif cmd == "taille" or cmd == "size" then
    local profile = Questie and Questie.db and Questie.db.profile
    if not profile then Print("Questie n'est pas pret.") return end
    local size = tonumber((val:gsub("%%", "")))
    if size and size >= 20 and size <= 300 then
      profile.globalScale = size / 100
      local ok, map = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieMap")
      if ok and map and map.RescaleIcons then pcall(map.RescaleIcons, map) end
    elseif val ~= "" then
      Print("donne une taille de 20 a 300, par exemple /oq taille 90")
      return
    end
    Print(("points de la carte : %d %% (60 %% a l'origine)"):format(profile.globalScale * 100 + 0.5))

  elseif cmd == "journal" then
    -- Pourquoi une quete a un "?" : ce que dit le jeu, et ce qu'en fait Questie.
    local okDB, db = pcall(QuestieLoader and QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID then
        local id = info.questID
        local okO, rows = pcall(C_QuestLog.GetQuestObjectives, id)
        local okC, state = pcall(okDB and db and db.IsComplete, id)
        local quest = okDB and db and db.GetQuest and db.GetQuest(id)
        Print(("%d %s | jeu : %d objectifs, %s | base : %s | Questie : %s%s"):format(id, tostring(info.title),
          okO and rows and #rows or 0, ns.fixes and ns.fixes.GameSaysDone(id) and "finie" or "en cours",
          quest and #(quest.ObjectiveData or {}) or "inconnue",
          okC and (state == 1 and "|cffffd100?|r" or state == -1 and "ratee" or "en cours") or "erreur",
          ns.fixes and ns.fixes.held[id] and " (faux ? retire)" or ""))
      end
    end

  elseif cmd == "reapply" then
    applied = false
    if Apply() then
      Print("reenregistrement effectue.")
    else
      Print("echec : " .. tostring(lastError))
    end

  else
    Print("commandes :")
    Print("  /oq etat          - etat de l'injection et des zones")
    Print("  /oq test <id>     - verifier une quete precise")
    Print("  /oq zones         - correspondances de zones trouvees")
    Print("  /oq rezones       - recalculer les correspondances de zones")
    Print("  /oq fantomes      - quetes de Forever masquees (on | off | <id>)")
    Print("  /oq taille <n>    - taille des points de la carte, en % (60 a l'origine)")
    Print("  /oq journal       - pourquoi une quete a un ? ou non")
    Print("  /oq niveaux       - cacher ou montrer les mobs trop forts pour la quete")
    Print("  /oq reapply       - reenregistrer aupres de QuestieDB")
  end
end
