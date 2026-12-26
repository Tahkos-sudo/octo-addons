--[[-------------------------------------------------------------------------
  OctoQuests / Ghosts - masque les quetes de Forever qui n'existent pas sur Octo

  Le probleme : OctoQuests ajoute les quetes d'Octo a Questie, mais Questie
  garde aussi toute la base de Forever. Les deux cohabitent, et le joueur voit
  sur sa carte des quetes que le serveur ne donnera jamais.

  La reparation : Questie consulte une table unique, QuestieCorrections.
  hiddenQuests, partout ou il decide d'afficher une quete (icones de carte,
  quetes disponibles, navigateur de zones, infobulles). On y inscrit tout
  identifiant absent de la liste blanche d'Octo (Whitelist.lua).

  Deux precautions importantes :

  1. Questie REMPLACE cette table dans QuestieCorrections.Initialize(), et
     QuestieDB.lua en garde ensuite une reference locale. Il faut donc agir
     apres l'initialisation, et MUTER la table, jamais la remplacer.

  2. On note ce qu'on a masque nous-memes, et seulement ca, pour pouvoir le
     defaire exactement sans toucher aux masquages propres a Questie.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local ghosts = {}
ns.ghosts = ghosts

ghosts.status = "non tente"
ghosts.count = 0        -- combien on en a masque
ghosts.scanned = 0      -- combien Questie en connait au total
ghosts.ours = {}        -- les identifiants masques par nous, pour un retour en arriere exact
ghosts.spared = 0       -- hors liste blanche, mais epargnees car connues du joueur
ghosts.keptZone = 0     -- hors liste blanche, mais situees dans une zone propre a Octo
ghosts.octoZones = 0    -- combien de zones propres a Octo reconnues
ghosts.rechecks = 0     -- combien de fois on a relu le journal
ghosts.logSeen = false  -- le journal a-t-il deja repondu autre chose que vide

-- Garde-fou : si la liste blanche manquait ou que la base etait lue de travers,
-- on masquerait la quasi-totalite des quetes. Au-dela de cette proportion on
-- refuse d'agir et on le dit, plutot que de vider la carte du joueur.
local MAX_PART = 0.95

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OctoQuests|r : " .. tostring(msg))
end

-- La liste blanche en table d'appartenance, construite une fois.
local allowed, allowedFrom
local function Allowed()
  local src = ns.octoQuestIds or {}
  if allowed and allowedFrom == src then return allowed end
  allowed = {}
  for _, id in ipairs(src) do allowed[id] = true end
  allowedFrom = src
  return allowed
end

-- Les quetes que le joueur a dans son journal ou qu'il a deja terminees
-- existent forcement sur le serveur, quoi qu'en dise notre liste. La base
-- pfQuest d'Octo a une date : si Octo a ajoute des quetes depuis, elles n'y
-- sont pas. Ce filet evite de faire disparaitre une quete que le joueur est
-- en train de faire.
local function PlayerKnown()
  local known = {}
  if not C_QuestLog then return known end

  if C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
    for i = 1, (ok and n or 0) do
      local okI, info = pcall(C_QuestLog.GetInfo, i)
      if okI and type(info) == "table" and info.questID and not info.isHeader then
        known[info.questID] = "journal"
      end
    end
  end

  if C_QuestLog.GetAllCompletedQuestIDs then
    local ok, list = pcall(C_QuestLog.GetAllCompletedQuestIDs)
    if ok and type(list) == "table" then
      for _, id in ipairs(list) do known[id] = known[id] or "terminee" end
    end
  end

  return known
end

local function trim(s)
  return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

--[[-------------------------------------------------------------------------
  Les zones qui n'existent que chez Octo.

  La liste blanche vient de pfQuest, qui a une date : du contenu sorti depuis
  n'y est pas. Mais une regle tient sans elle : Forever n'a aucune quete dans
  une zone qui n'existe que sur Octo. Donc toute quete que Questie situe dans
  une telle zone est du contenu d'Octo, meme si notre liste l'ignore.

  On ne retient que les noms PROPRES a la plage d'Octo (9000+). Un nom que
  Forever porte aussi -- "The Deadmines", "Blackrock Mountain" -- est exclu,
  sinon la regle couvrirait les quetes de Forever qui s'y deroulent.
---------------------------------------------------------------------------]]

local octoOnly
local function OctoOnlyZones()
  if octoOnly then return octoOnly end
  octoOnly = {}
  if not (C_Map and C_Map.GetMapInfo) then return octoOnly end

  local forever, octo = {}, {}
  local function look(id, info)
    if type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return end
    local n = trim(info.name)
    if id >= 9000 then octo[n] = true else forever[n] = true end
  end

  for id = 1, 3000 do
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok then look(id, info) end
  end
  for id = 9000, 9299 do
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok then look(id, info) end
  end

  local n = 0
  for name in pairs(octo) do
    if not forever[name] then octoOnly[name] = true n = n + 1 end
  end
  ghosts.octoZones = n
  return octoOnly
end

-- La zone ou Questie situe cette quete est-elle propre a Octo ?
local function InOctoZone(id)
  local lib = ns.lib
  if not (lib and lib.Quest and lib.Quest.zoneOrSort) then return false end
  if not (C_Map and C_Map.GetAreaInfo) then return false end

  local ok, z = pcall(lib.Quest.zoneOrSort, id)
  if not ok or type(z) ~= "number" or z <= 0 then return false end   -- (negatif = categorie de tri)

  local okA, name = pcall(C_Map.GetAreaInfo, z)
  if not okA or type(name) ~= "string" then return false end
  return OctoOnlyZones()[trim(name)] == true
end

local function Corrections()
  if type(QuestieLoader) ~= "table" or type(QuestieLoader.ImportModule) ~= "function" then return nil end
  local ok, mod = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieCorrections")
  if ok and type(mod) == "table" and type(mod.hiddenQuests) == "table" then return mod end
  return nil
end

-- Questie n'est pret qu'une fois Questie.started a vrai : QuestieCorrections.
-- Initialize() tourne avant ce drapeau, donc la table est en place.
function ghosts.Ready()
  return Questie and Questie.started == true and Corrections() ~= nil
end

local function RedrawNow()
  local ok, mod = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieQuest")
  if ok and type(mod) == "table" and type(mod.SmoothReset) == "function" then
    pcall(mod.SmoothReset, mod)
    return true
  end
  return false
end

-- Tout redessiner vide les points de chaque quete. Si Questie est justement
-- en train de les poser, il tombe sur une table vide et affiche une erreur
-- (QuestieQuest.lua, _DrawObjectiveIcons). On attend donc qu'il ait fini.
local waiting = false
local function Redraw()
  if waiting then return end
  if not (C_Timer and C_Timer.After and ns.fixes and ns.fixes.Drawing) then return RedrawNow() end
  waiting = true
  local idle, tries = 0, 0
  local function Look()
    tries = tries + 1
    idle = ns.fixes.Drawing() and 0 or idle + 1
    if idle >= 3 or tries >= 60 then
      waiting = false
      RedrawNow()
    else
      C_Timer.After(0.5, Look)
    end
  end
  C_Timer.After(0.5, Look)
end

--[[-------------------------------------------------------------------------
  Masquage
---------------------------------------------------------------------------]]

-- early : Questie n'a encore rien dessine, il n'y a donc rien a redessiner.
function ghosts.Apply(verbose, early)
  if ghosts.count > 0 then return true end      -- deja fait

  local corr = Corrections()
  if not corr then
    ghosts.status = "Questie pas encore pret"
    return false
  end

  local lib = ns.lib
  if not (lib and lib.Quest and type(lib.Quest.GetAllIds) == "function") then
    ghosts.status = "QuestieDB n'expose pas GetAllIds"
    return false
  end

  local okIds, ids = pcall(lib.Quest.GetAllIds)
  if not okIds or type(ids) ~= "table" then
    ghosts.status = "lecture des identifiants impossible"
    return false
  end

  local white = Allowed()
  if not next(white) then
    ghosts.status = "liste blanche vide : Whitelist.lua n'est pas charge"
    return false
  end

  -- On compte d'abord, on agit ensuite : le garde-fou doit pouvoir refuser
  -- avant d'avoir touche quoi que ce soit.
  local total, strangers = 0, {}
  for _, id in ipairs(ids) do
    total = total + 1
    if not white[id] then strangers[#strangers + 1] = id end
  end

  ghosts.scanned = total
  if total == 0 then
    ghosts.status = "base de Questie vide"
    return false
  end

  if #strangers / total > MAX_PART then
    ghosts.status = ("refus : %d quetes sur %d seraient masquees (%.0f %%)")
      :format(#strangers, total, 100 * #strangers / total)
    Print("|cffff6060" .. ghosts.status .. "|r")
    Print("La liste blanche ne correspond pas a cette base. Rien n'a ete masque.")
    return false
  end

  local known = PlayerKnown()
  local hidden = corr.hiddenQuests
  local n, spared, zoned = 0, 0, 0
  for _, id in ipairs(strangers) do
    if known[id] then
      -- Le joueur l'a ou l'a eue : elle existe, notre liste est en retard.
      spared = spared + 1
    elseif InOctoZone(id) then
      -- Forever n'a pas de quete dans une zone propre a Octo.
      zoned = zoned + 1
    elseif hidden[id] == nil then
      -- On ne touche pas a ce que Questie masquait deja, pour pouvoir defaire
      -- notre seule part plus tard.
      hidden[id] = true
      ghosts.ours[id] = true
      n = n + 1
    end
  end

  ghosts.count = n
  ghosts.spared = spared
  ghosts.keptZone = zoned
  ghosts.status = ("%d quetes de Forever masquees sur %d connues de Questie%s%s")
    :format(n, total,
            spared > 0 and (", %d epargnees car dans ton journal"):format(spared) or "",
            zoned > 0 and (", %d gardees car en zone d'Octo"):format(zoned) or "")

  if n > 0 and not early then Redraw() end
  if verbose then Print(ghosts.status .. ".") end
  return true
end

function ghosts.Restore(verbose)
  local corr = Corrections()
  if not corr then
    if verbose then Print("Questie n'est pas accessible.") end
    return false
  end

  local hidden = corr.hiddenQuests
  local n = 0
  for id in pairs(ghosts.ours) do
    if hidden[id] == true then hidden[id] = nil end
    n = n + 1
  end

  ghosts.ours = {}
  ghosts.count = 0
  ghosts.status = ("%d quetes rendues visibles ; masquage inactif"):format(n)

  Redraw()
  if verbose then Print(ghosts.status .. ".") end
  return true
end

--[[-------------------------------------------------------------------------
  Relecture du journal.

  Le journal de quetes n'est pas rempli au moment ou le monde se charge : une
  lecture unique au demarrage peut le trouver vide et masquer a tort des
  quetes que le joueur a vraiment. On relit donc a chaque QUEST_LOG_UPDATE et
  a chaque quete acceptee, et on rend sa visibilite a tout ce qui se revele
  connu du joueur.
---------------------------------------------------------------------------]]

local lastRecheck = 0

function ghosts.Recheck(verbose)
  if not next(ghosts.ours) then return 0 end

  local corr = Corrections()
  if not corr then return 0 end

  local known = PlayerKnown()
  if next(known) then ghosts.logSeen = true end

  local hidden = corr.hiddenQuests
  local freed, redraw = 0, false
  for id, how in pairs(known) do
    if ghosts.ours[id] then
      hidden[id] = nil
      ghosts.ours[id] = nil
      ghosts.count = ghosts.count - 1
      ghosts.spared = ghosts.spared + 1
      freed = freed + 1
      -- Une quete deja finie n'a rien a dessiner : tout redessiner pendant
      -- que Questie retire ses points en laisserait sur la carte.
      if how == "journal" then redraw = true end
    end
  end

  ghosts.rechecks = ghosts.rechecks + 1

  if freed > 0 then
    ghosts.status = ("%d quetes de Forever masquees%s")
      :format(ghosts.count,
              ghosts.spared > 0 and (", %d epargnees car dans ton journal"):format(ghosts.spared) or "")
    if redraw then
      if C_Timer and C_Timer.After then C_Timer.After(1.5, Redraw) else Redraw() end
    end
    if verbose and redraw then
      Print(("%d quete(s) que tu as etaient masquees a tort : rendues visibles."):format(freed))
      Print("Tape |cffffd100/oq fantomes liste|r pour voir lesquelles.")
    end
  end

  return freed
end

-- Le journal se remplit apres l'entree dans le monde, et QUEST_LOG_UPDATE
-- part souvent : on limite la cadence, sans jamais rater une quete acceptee.
local ef = CreateFrame("Frame")
ef:RegisterEvent("QUEST_LOG_UPDATE")
ef:RegisterEvent("QUEST_ACCEPTED")
ef:SetScript("OnEvent", function(_, event)
  local now = GetTime and GetTime() or 0
  local forced = (event ~= "QUEST_LOG_UPDATE")
  if not forced then
    if ghosts.rechecks >= 30 and ghosts.logSeen then return end
    if now - lastRecheck < 3 then return end
  end
  lastRecheck = now
  pcall(ghosts.Recheck, true)
end)

--[[-------------------------------------------------------------------------
  Les quetes que le joueur a, mais que notre liste blanche ignore.

  Recalcule a chaque appel : c'est vivant, une quete prise apres le demarrage
  y apparait. C'est le signal le plus direct que la base pfQuest d'Octo a
  vieilli par rapport au serveur.
---------------------------------------------------------------------------]]

-- Ce que le client nous laisse lire : utile quand les chiffres surprennent.
function ghosts.LogSources()
  local a = C_QuestLog and C_QuestLog.GetNumQuestLogEntries and "oui" or "non"
  local b = C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs and "oui" or "non"
  local n = 0
  for _ in pairs(PlayerKnown()) do n = n + 1 end
  return a, b, n
end

function ghosts.ListSpared()
  local white = Allowed()
  local known = PlayerKnown()

  local a, b, n = ghosts.LogSources()
  Print(("journal lisible : %s | quetes terminees lisibles : %s | %d quetes connues de toi")
    :format(a, b, n))

  local ids = {}
  for id in pairs(known) do
    if not white[id] then ids[#ids + 1] = id end
  end
  table.sort(ids)

  if #ids == 0 then
    Print("aucune : tout ce que tu as est dans la liste blanche d'Octo.")
    return ids
  end

  Print(("%d quete(s) que tu as, absentes de notre liste blanche :"):format(#ids))

  local lib = ns.lib
  for _, id in ipairs(ids) do
    local name, zone
    if lib and lib.Quest then
      local okN, n = pcall(lib.Quest.name, id)
      if okN then name = n end
      local okZ, z = pcall(lib.Quest.zoneOrSort, id)
      if okZ and type(z) == "number" and z > 0 then
        local okA, a = pcall(C_Map.GetAreaInfo, z)
        zone = okA and a or nil
      end
    end
    Print(("  |cffffd100%d|r  %s%s  (%s)%s"):format(
      id, tostring(name or "?"),
      zone and (" - " .. zone) or "",
      known[id] == "journal" and "dans ton journal" or "deja terminee",
      InOctoZone(id) and " |cff40ff40[zone d'Octo]|r" or ""))
  end

  Print("Si ce sont de vraies quetes d'Octo, la base pfQuest est en retard sur le serveur.")
  return ids
end

--[[-------------------------------------------------------------------------
  Un identifiant precis, pour le diagnostic
---------------------------------------------------------------------------]]

function ghosts.Explain(id)
  local white = Allowed()
  local corr = Corrections()
  local hidden = corr and corr.hiddenQuests

  local name = "?"
  if ns.lib and ns.lib.Quest then
    local ok, n = pcall(ns.lib.Quest.name, id)
    if ok and n then name = n end
  end

  Print(("quete %d : |cffffd100%s|r"):format(id, tostring(name)))
  Print(("  dans la liste blanche d'Octo : %s"):format(white[id] and "|cff40ff40oui|r" or "|cffff6060non|r"))
  if hidden then
    local h = hidden[id]
    Print(("  masquee par Questie : %s%s"):format(
      h and "oui" or "non",
      ghosts.ours[id] and " |cff33ff99(par nous)|r" or (h and " (par Questie lui-meme)" or "")))
  end
  if not white[id] then
    if PlayerKnown()[id] then
      Print("  => absente de notre liste, mais tu l'as (ou l'as eue) : elle est epargnee.")
      Print("     Signe que la base pfQuest est en retard sur le serveur.")
    else
      Print("  => cette quete vient de Forever et n'existe pas sur Octo.")
    end
  end
end

--[[-------------------------------------------------------------------------
  Declenchement : apres Questie, avec des reessais le temps qu'il demarre
---------------------------------------------------------------------------]]

local tries = 0

-- Appele par Fixes.lua pendant le demarrage de Questie, avant son premier dessin.
function ghosts.Early()
  if OctoQuestsDB and OctoQuestsDB.hideGhosts == false then return end
  ghosts.Apply(true, true)
end

function ghosts.Start()
  OctoQuestsDB = OctoQuestsDB or {}
  if OctoQuestsDB.hideGhosts == false then
    ghosts.status = "desactive par le joueur (/oq fantomes on)"
    return
  end

  tries = tries + 1
  if ghosts.Ready() then
    ghosts.Apply(true)
    return
  end

  ghosts.status = "en attente de Questie"
  if tries < 12 and C_Timer and C_Timer.After then
    C_Timer.After(3, ghosts.Start)
  elseif tries >= 12 then
    ghosts.status = "Questie n'a jamais signale son demarrage"
  end
end
