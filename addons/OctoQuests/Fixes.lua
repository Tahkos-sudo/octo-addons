--[[-------------------------------------------------------------------------
  OctoQuests / Fixes - ce que Questie fait mal avec les quetes d'Octo

  1. ORDRE DES OBJECTIFS. Questie relie le n-ieme objectif du journal au
     n-ieme de sa base. pfQuest, lui, range les objectifs par identifiant :
     l'ordre est souvent faux. Resultat : on finit l'objectif A, Questie
     retire les points de B, et ceux de A restent. On relie donc par le NOM
     ecrit dans le journal.
  2. MOBS TROP FORTS. Pour un objet a ramasser, Questie montre tous les mobs
     du monde qui le lachent. On retire les points de ceux qui depassent le
     niveau de la quete, s'il en reste d'autres.
  3. QUETE RENDUE. Si le serveur n'annonce pas la fin d'une quete, Questie en
     garde les points. On le lui dit.
  4. CARTES RECADREES. Redridge, Eastern Plaguelands, Mulgore et Stonetalon
     n'ont pas le meme cadre sur Octo que dans la base de Questie. Les
     positions sont corrigees dans les donnees ; ici, les entrees de donjon.
  5. QUETE REPRISE. Une quete repetable deja rendue reste "terminee" pour le
     serveur. Questie ignore alors sa progression : ses points restent une
     fois l'objectif fini, et le "?" n'apparait pas. Si elle est dans le
     journal, elle est a refaire : on le lui dit.
  6. FAUX "?". Sans aucun objectif dans le journal, Questie croit la quete
     finie : vrai pour une livraison, faux si le jeu n'a pas transmis les
     objectifs. Si la base en connait, seul l'avis du jeu compte.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local fixes = { installed = false, reordered = 0, trimmed = 0, closed = 0, reopened = 0, missing = {} }
ns.fixes = fixes

-- Dessins en cours. Un dessin plante ne rend jamais la main : on l'oublie apres 20 s.
fixes.drawing = {}
function fixes.Drawing()
  local now, busy = GetTime(), false
  for mark, since in pairs(fixes.drawing) do
    if now - since > 20 then fixes.drawing[mark] = nil else busy = true end
  end
  return busy
end

local OVER = 5       -- niveaux au-dessus de la quete a partir desquels un mob est cache

local function Module(name)
  if type(QuestieLoader) ~= "table" then return nil end
  local ok, mod = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
  return ok and type(mod) == "table" and mod or nil
end

local QuestieDB, QuestLogCache, ActiveQuests, QuestEventHandler, AvailableQuests, QuestieMap

--[[ 1. Ordre des objectifs ------------------------------------------------]]

local function NameOf(data)
  if type(data.Text) == "string" and data.Text ~= "" then return data.Text end
  if not data.Id then return nil end
  local read = (data.Type == "monster" and QuestieDB.QueryNPCSingle) or (data.Type == "object" and QuestieDB.QueryObjectSingle)
    or (data.Type == "item" and QuestieDB.QueryItemSingle)
  if not read then return nil end
  local ok, name = pcall(read, data.Id, "name")
  return ok and type(name) == "string" and name ~= "" and name or nil
end

-- order[i] = quel objectif de la base correspond a la ligne i du journal ; nil si rien a changer.
function fixes.Match(rows, datas)
  local used, order, found = {}, {}, 0
  for i = 1, #rows do
    local text = rows[i].text
    if type(text) ~= "string" then return nil end
    text = text:lower()
    local best, length = nil, 0
    for j = 1, #datas do
      local name = not used[j] and NameOf(datas[j])
      if name and #name > length and text:find(name:lower(), 1, true) then best, length = j, #name end
    end
    if best then used[best] = true order[i] = best found = found + 1 end
  end
  if found == 0 then return nil end
  -- Les lignes sans nom reconnu recoivent ce qui reste, dans l'ordre d'origine.
  local j = 1
  for i = 1, #datas do
    if not order[i] then
      while used[j] do j = j + 1 end
      order[i] = j
      used[j] = true
    end
  end
  for i = 1, #datas do if order[i] ~= i then return order end end
  return nil, true
end

local function FixOrder(quest)
  if quest.octoOrdered or not (ns.quests[quest.Id] or (ns.questFixes[quest.Id] or {})[10]) then return end
  local datas = quest.ObjectiveData
  if type(datas) ~= "table" or #datas < 2 or next(quest.Objectives or {}) then return end
  local entry = QuestLogCache.GetQuest(quest.Id)
  local rows = entry and entry.objectives
  if type(rows) ~= "table" or #rows == 0 then return end
  local order = fixes.Match(rows, datas)
  if order then
    local new = {}
    for i = 1, #datas do new[i] = datas[order[i]] end
    for i = 1, #datas do datas[i] = new[i] end
    fixes.reordered = fixes.reordered + 1
  end
  quest.octoOrdered = true
end

--[[ 2. Mobs trop forts ----------------------------------------------------]]

function fixes.Trim(list, level)
  if type(list) ~= "table" or type(level) ~= "number" or level <= 0 then return list end
  local strong, keep = {}, false
  for key, source in pairs(list) do
    local placed = next(source.Spawns or {}) or next(source.Waypoints or {})
    local min = source.Hostile and QuestieDB.QueryNPCSingle(source.Id, "minLevel")
    if type(min) == "number" and min > level + OVER then
      if placed then strong[#strong + 1] = key end
    elseif placed then
      keep = true
    end
  end
  if keep then
    -- On vide ses points, mais il garde son infobulle : il lache bien l'objet.
    for _, key in ipairs(strong) do list[key].Spawns, list[key].Waypoints = {}, {} fixes.trimmed = fixes.trimmed + 1 end
  end
  return list
end

--[[ 3. Quete rendue -------------------------------------------------------]]

local rendering, turned, seen, absent = nil, {}, {}, {}

local function OnQuest(id)
  local ok, on = pcall(C_QuestLog.IsOnQuest, id)
  if not ok or on then return true end
  local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
  for i = 1, okN and n or 0 do
    local okI, info = pcall(C_QuestLog.GetInfo, i)
    if okI and info and info.questID == id then return true end
  end
  return false
end

local function Close(id, done)
  if not (QuestEventHandler and ActiveQuests) or not ActiveQuests.Get(id) then return end
  fixes.closed = fixes.closed + 1
  if done then pcall(QuestEventHandler.QuestTurnedIn, id, 0, 0) else pcall(QuestEventHandler.QuestRemoved, id) end
end

-- Des points qui resteraient pour une quete finie.
local function Sweep(id)
  if not (Questie and Questie.db and AvailableQuests and QuestieMap) then return end
  if Questie.db.char.complete[id] == true and not ActiveQuests.Get(id) and (QuestieMap.questIdFrames or {})[id] then
    fixes.closed = fixes.closed + 1
    pcall(AvailableQuests.RemoveQuest, id)
  end
end

function fixes.OnReward()
  local id = rendering
  if not id then return end
  turned[id] = GetTime()
  C_Timer.After(2, function() if not seen[id] and not OnQuest(id) then Close(id, true) end end)
  C_Timer.After(6, function() Sweep(id) seen[id] = nil turned[id] = nil end)
end

-- Toutes les 30 s : une quete que Questie suit mais que le journal n'a plus, deux fois de suite.
function fixes.Patrol()
  if not (Questie and Questie.started and ActiveQuests and ActiveQuests.Iterate) then return end
  pcall(fixes.Leftovers)
  local gone = {}
  local ok = pcall(function()
    for id in ActiveQuests.Iterate() do if not OnQuest(id) then gone[id] = true end end
  end)
  if not ok then return end
  for id in pairs(gone) do
    if absent[id] then
      local okF, flagged = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
      Close(id, okF and flagged)
      gone[id] = nil
    end
  end
  absent = gone
end

--[[ 5. Quete reprise ------------------------------------------------------]]

local again, stale, swept = {}, {}, {}

local function InLog(id)
  local ok, on = pcall(C_QuestLog.IsOnQuest, id)
  return ok and on == true
end

-- "false" est le mot de Questie pour une quete a refaire malgre l'avis du jeu.
-- Juste apres un rendu, elle peut etre encore un instant dans le journal : on n'y touche pas.
function fixes.Reopen(id)
  local complete = Questie and Questie.db and Questie.db.char and Questie.db.char.complete
  if not complete or not id or seen[id] or turned[id] or not InLog(id) then return end
  if complete[id] then
    complete[id] = false
    if not again[id] then fixes.reopened = fixes.reopened + 1 end
  end
  again[id] = true
end

-- Filet : des points d'objectif sur une quete finie, vus deux passages de suite.
function fixes.Leftovers()
  local QuestieQuest = Module("QuestieQuest")
  if not (QuestieQuest and QuestieQuest.UpdateQuest and QuestieMap and QuestieMap.GetFramesForQuest) or fixes.Drawing() then return end
  local now = {}
  for id, acceptance in ActiveQuests.Iterate() do
    local quest = type(acceptance) == "table" and acceptance.quest
    if quest and quest.IsComplete and InLog(id) and quest:IsComplete() == 1 then
      for _, frame in pairs(QuestieMap:GetFramesForQuest(id)) do
        local goal = frame.data and frame.data.ObjectiveData
        if goal and not goal.isSpecial and not goal.IsPartyObjective then now[id] = true break end
      end
    end
  end
  for id in pairs(now) do
    if stale[id] and (swept[id] or 0) < 3 then
      swept[id] = (swept[id] or 0) + 1
      now[id] = nil
      QuestieQuest:UpdateQuest(id)
    end
  end
  stale = now
end

--[[ 6. Faux "?" -----------------------------------------------------------]]

local held = {}        -- quetes que Questie croyait finies
fixes.held = held

function fixes.GameSaysDone(id)
  for _, name in ipairs({ "IsComplete", "ReadyForTurnIn" }) do
    local ok, done = pcall(C_QuestLog[name], id)
    if ok and done then return true end
  end
  return false
end

-- Reste-t-il quelque chose a faire d'apres la base ? Un objet deja en sac est une livraison.
local function WorkLeft(quest)
  for _, data in pairs(quest.ObjectiveData or {}) do
    if data.Type ~= "item" then return true end
    if data.Id and data.Id ~= quest.sourceItemId then
      local ok, count = pcall(C_Item and C_Item.GetItemCount or GetItemCount, data.Id)
      if ok and count == 0 then return true end
    end
  end
  return false
end

function fixes.NotReallyDone(id)
  local log = QuestLogCache and QuestLogCache.questLog_DO_NOT_MODIFY
  local entry = log and log[id]
  if not entry or entry.isComplete ~= 1 or next(entry.objectives or {}) or fixes.GameSaysDone(id) then return false end
  local quest = QuestieDB.GetQuest(id)
  return quest and WorkLeft(quest) or false
end

-- Le journal de Questie ne verra pas la vraie fin (deja "finie" pour lui) : on la guette.
function fixes.CheckHeld()
  local QuestieQuest = Module("QuestieQuest")
  for id in pairs(held) do
    if not InLog(id) then held[id] = nil
    elseif not fixes.NotReallyDone(id) then
      held[id] = nil
      if QuestieQuest and ActiveQuests.Get(id) then pcall(QuestieQuest.UpdateQuest, QuestieQuest, id) end
    end
  end
end

local checking = false
local function CheckSoon()
  if checking or not next(held) then return end
  checking = true
  C_Timer.After(1, function() checking = false fixes.CheckHeld() end)
end

--[[ Mise en place ---------------------------------------------------------]]

function fixes.Install()
  if fixes.installed then return true end
  local QuestieQuest, ZoneDB
  QuestieDB, QuestLogCache, ActiveQuests = Module("QuestieDB"), Module("QuestLogCache"), Module("ActiveQuests")
  QuestEventHandler, AvailableQuests, QuestieMap = Module("QuestEventHandler"), Module("AvailableQuests"), Module("QuestieMap")
  QuestieQuest, ZoneDB = Module("QuestieQuest"), Module("ZoneDB")
  if not (QuestieDB and QuestieDB.QueryNPCSingle and QuestieQuest) then return false end
  fixes.installed = true

  if QuestieQuest.PopulateQuestLogInfo and QuestLogCache and QuestLogCache.GetQuest then
    local original = QuestieQuest.PopulateQuestLogInfo
    QuestieQuest.PopulateQuestLogInfo = function(self, quest, ...)
      if quest then pcall(FixOrder, quest) end
      original(self, quest, ...)
      if quest and held[quest.Id] then quest.isComplete = nil end
    end
  else
    fixes.missing[#fixes.missing + 1] = "ordre des objectifs"
  end

  -- Les quetes de Forever sont cachees ici : Questie connait deja sa base et
  -- le journal, mais n'a encore rien dessine.
  if QuestieQuest.Initialize then
    local original = QuestieQuest.Initialize
    QuestieQuest.Initialize = function(...)
      original(...)
      if ns.ghosts and ns.ghosts.Early then pcall(ns.ghosts.Early) end
    end
  end

  if QuestieDB.IsComplete and QuestLogCache and QuestLogCache.questLog_DO_NOT_MODIFY then
    local original = QuestieDB.IsComplete
    QuestieDB.IsComplete = function(id)
      local state = original(id)
      if state ~= 1 then return state end
      local ok, wrong = pcall(fixes.NotReallyDone, id)
      if ok and wrong then held[id] = true return 0 end
      return state
    end
  else
    fixes.missing[#fixes.missing + 1] = "faux ?"
  end

  -- Avant chaque mise a jour d'une quete du journal.
  local lifecycle = Module("QuestLifecycle")
  local function Before(mod, name, read)
    local original = mod and mod[name]
    if type(original) ~= "function" then return end
    mod[name] = function(self, what, ...)
      pcall(fixes.Reopen, read(what))
      return original(self, what, ...)
    end
  end
  local function Same(id) return id end
  Before(lifecycle, "UpdateQuest", Same)
  Before(QuestieQuest, "UpdateQuest", Same)
  Before(QuestieQuest, "AddToQuestLog", function(quest) return type(quest) == "table" and quest.Id or nil end)
  -- Le "?" demande aussi l'avis du jeu, par une fonction de Questie : elle seule
  -- voit un C_QuestLog qui tient compte des quetes reprises. Celui du jeu n'est pas touche.
  local compat = Module("QuestieCompat")
  local ask = compat and compat.IsQuestFlaggedCompleted
  if type(ask) == "function" and type(setfenv) == "function" then
    local log = setmetatable({ IsQuestFlaggedCompleted = function(id)
      if again[id] and not seen[id] and not turned[id] and InLog(id) then return false end
      return C_QuestLog.IsQuestFlaggedCompleted(id)
    end }, { __index = C_QuestLog })
    pcall(setfenv, ask, setmetatable({ C_QuestLog = log }, { __index = _G }))
  else
    fixes.missing[#fixes.missing + 1] = "quete reprise"
  end

  -- Savoir quand Questie est en train de poser des points. Pas de pcall : le
  -- dessin s'interrompt et reprend, ce que pcall interdit.
  if QuestieQuest.PopulateObjective then
    local original = QuestieQuest.PopulateObjective
    QuestieQuest.PopulateObjective = function(...)
      local mark = {}
      fixes.drawing[mark] = GetTime()
      original(...)
      fixes.drawing[mark] = nil
    end
  end

  local calls = QuestieQuest.private and QuestieQuest.private.objectiveSpawnListCallTable
  if type(calls) == "table" and calls.item then
    local original = calls.item
    calls.item = function(itemId, objective, ...)
      local list = original(itemId, objective, ...)
      if OctoQuestsDB and OctoQuestsDB.allLevels then return list end
      if type(objective) == "table" and objective.questId then
        local ok, level = pcall(QuestieDB.QueryQuestSingle, objective.questId, "questLevel")
        if ok then pcall(fixes.Trim, list, level) end
      end
      return list
    end
  else
    fixes.missing[#fixes.missing + 1] = "niveau des mobs"
  end

  if ZoneDB and ZoneDB.GetDungeonLocation then
    local original, moved = ZoneDB.GetDungeonLocation, {}
    ZoneDB.GetDungeonLocation = function(self, areaId)
      local places = original(self, areaId)
      if type(places) ~= "table" then return places end
      if moved[places] == nil then
        local new, changed = {}, false
        for i, place in ipairs(places) do
          local fr = ns.mapFrames[place[1]]
          new[i] = fr and { place[1], place[2] * fr[1] + fr[2], place[3] * fr[3] + fr[4] } or place
          changed = changed or fr ~= nil
        end
        moved[places] = changed and new or false
      end
      return moved[places] or places
    end
  end

  if type(hooksecurefunc) == "function" and type(GetQuestReward) == "function" then hooksecurefunc("GetQuestReward", fixes.OnReward)
  else fixes.missing[#fixes.missing + 1] = "quete rendue" end
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, fixes.Patrol) end
  return true
end

local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_COMPLETE")
f:RegisterEvent("QUEST_TURNED_IN")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:SetScript("OnEvent", function(_, event, id)
  if event == "QUEST_LOG_UPDATE" then CheckSoon()
  elseif event == "QUEST_COMPLETE" then rendering = GetQuestID and GetQuestID() or nil
  elseif id then seen[id] = true C_Timer.After(6, function() Sweep(id) end) end
end)

-- Cadre de la base de Questie -> cadre du client Octo : x*a+b, y*c+d (en %).
ns.mapFrames = {
  [44]  = { 1, 5.09, 1, 0 },
  [139] = { 1 / 0.9, 1.635 / 0.9, 1 / 0.9, 3.785 / 0.9 },
  [215] = { 1 / 0.8349, -7 / 0.8349, 1 / 0.8348, -13.165 / 0.8348 },
  [406] = { 0.81145, 11.685, 0.81193, 13.078 },
}
