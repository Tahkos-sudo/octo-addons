"""Quete repetable reprise : points retires une fois finie, "?" affiche. Avec Questie : QUESTIE_SRC=dossier."""
import os, pathlib, re, sys
from lupa.lua51 import LuaRuntime
D = pathlib.Path(__file__).resolve().parents[1] / 'addons/OctoQuests'
SRC = os.environ.get("QUESTIE_SRC")
# Les conditions de Questie 12.21, en abrege ; les vraies fonctions si on les a.
LIFE = """function QuestLifecycle:UpdateQuest(questId) local quest = QuestieDB.GetQuest(questId) if (not quest) or Questie.db.char.complete[questId] then return end QuestieQuest:UpdateQuest(questId) end"""
QUEST = """function QuestieQuest:UpdateQuest(questId) local quest = QuestieDB.GetQuest(questId) if quest and (not Questie.db.char.complete[questId]) and quest:IsComplete() == 1 then quest.WasComplete = true QuestieMap:UnloadQuestFrames(questId) QuestFinisher.AddFinisher(quest) end end"""
FIN = """function QuestFinisher.AddFinisher(quest) local questId = quest.Id if (not ActiveQuests.Get(questId)) or IsQuestFlaggedCompleted(questId) or Questie.db.char.complete[questId] then return end MARK = questId end"""
COMPAT = """function QuestieCompat.IsQuestFlaggedCompleted(questID) if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(questID) end end"""
if SRC:
    def cut(path, head): return re.search(r"^function " + re.escape(head) + r".*?^end$", (pathlib.Path(SRC) / path).read_text(encoding='utf-8'), re.S | re.M)[0]
    LIFE = cut("Modules/Quest/Lifecycle/QuestLifecycle.lua", "QuestLifecycle:UpdateQuest"); QUEST = cut("Modules/Quest/QuestieQuest.lua", "QuestieQuest:UpdateQuest")
    COMPAT = cut("Modules/QuestieCompat.lua", "QuestieCompat.IsQuestFlaggedCompleted")
    FIN = cut("Modules/Quest/QuestFinisher.lua", "QuestFinisher.AddFinisher").replace("if quest.Finisher.NPC then", "MARK = questId if false then", 1)
M = r"""
local nop = function() end NOW, T = 0, {} function GetTime() return NOW end
C_Timer = {After=function(d, f) T[#T+1] = {NOW+d, f} end, NewTicker=function(_, f) TICK = f end}
function Wait(s) NOW = NOW + s local t = T T = {} for _, x in ipairs(t) do if x[1] <= NOW then x[2]() else T[#T+1] = x end end end
FR = {} function CreateFrame() local f = {e={}} function f:RegisterEvent(e) f.e[e] = 1 end function f:SetScript(_, h) f.h = h end FR[#FR+1] = f return f end
function Fire(e, ...) for _, f in ipairs(FR) do if f.e[e] then f.h(f, e, ...) end end end function hooksecurefunc() end function GetQuestReward() end
ID, INLOG, FLAGGED, DONE = 2586, true, true, 0
C_QuestLog = {IsOnQuest=function(i) return i == ID and INLOG end, IsQuestFlaggedCompleted=function(i) return i == ID and FLAGGED end, GetNumQuestLogEntries=function() return 0 end, GetInfo=nop} REAL = C_QuestLog.IsQuestFlaggedCompleted
Q = {Id=ID, Objectives={{}}, ObjectiveData={}, SpecialObjectives={}, Finisher={NPC={}}, sourceItemId=0, IsComplete=function() return DONE end}
FRAMES = {{data={ObjectiveData={}}}, {data={ObjectiveData={}}}} ACTIVE = {[ID]={quest=Q}}
Questie = {started=true, db={char={complete={[ID]=true}, collapsedQuests={}}, profile={}}, Debug=nop, SendMessage=nop}
QuestieDB = {GetQuest=function(i) return i == ID and Q end, QueryNPCSingle=nop} QuestieCompat, QuestLifecycle, QuestFinisher = {}, {}, {}
QuestieMap = {UnloadQuestFrames=function() FRAMES = {} end, GetFramesForQuest=function() return FRAMES end, questIdFrames={}}
ActiveQuests = {Get=function(i) return ACTIVE[i] end, Iterate=function() return pairs(ACTIVE) end}
QuestieQuest = {PopulateQuestLogInfo=nop, RegisterObjectiveTooltips=nop, UpdateObjectiveNotes=nop, ShouldShowQuestNotes=function() return true end}
SecretUnitTooltipCache = {Invalidate=nop} ThreadLib = {ThreadCallbackInstant=function(a, b) a() b() end} QuestieEvent = {IsEventQuest=nop} _IsFinisherDrawn = nop _AreAllObjectivesFinished = function() return false, 0 end
MOD = {} for _, n in ipairs{"QuestieDB","QuestieCompat","QuestLifecycle","QuestieMap","ActiveQuests","QuestieQuest"} do MOD[n] = _G[n] end
QuestieLoader = {ImportModule=function(_, n) return MOD[n] end} OctoQuestsDB = {} ns = {quests={}, questFixes={}}
"""
fails = []
def ck(n, g, w=True):
    ok = g == w; print("ok   " if ok else "ECHEC", n, "" if ok else (g, w))
    if not ok: fails.append(n)
def client(fix=True):
    L = LuaRuntime(); L.execute(M + COMPAT + "\n" + "IsQuestFlaggedCompleted = QuestieCompat.IsQuestFlaggedCompleted\n" + FIN + "\n" + QUEST + "\n" + LIFE)
    if fix:
        L.eval("function(s) return assert(loadstring(s)) end")((D / "Fixes.lua").read_text(encoding='utf-8'))("OctoQuests", L.eval("ns")); L.execute("ns.fixes.Install()")
    return L
E = lambda L, s: L.eval(s)
FINISH = "DONE = 1 QuestLifecycle:UpdateQuest(ID)"
L = client(False); L.execute(FINISH); ck("sans la correction : les points restent, pas de ?", (E(L, "#FRAMES"), E(L, "MARK")), (2, None))
L = client(); ck("mise en place", "quete reprise" in E(L, "table.concat(ns.fixes.missing, ',')"), False)
L.execute(FINISH); ck("avec : points retires, ? affiche", (E(L, "#FRAMES"), E(L, "MARK")), (0, 2586)); ck("comptee", E(L, "ns.fixes.reopened"), 1)
ck("la fonction du jeu n'est pas touchee", E(L, "C_QuestLog.IsQuestFlaggedCompleted == REAL and REAL(ID)"))
L.execute("Fire('QUEST_TURNED_IN', ID) Questie.db.char.complete[ID] = true QuestLifecycle:UpdateQuest(ID)"); ck("vient d'etre rendue : reste terminee", E(L, "Questie.db.char.complete[ID]"))
L = client(); L.execute("INLOG = false QuestieQuest:UpdateQuest(ID)"); ck("pas dans le journal : reste terminee", E(L, "Questie.db.char.complete[ID]"))
L = client(); L.execute("DONE = 1 TICK()"); ck("filet : un passage, on attend", E(L, "#FRAMES"), 2); L.execute("TICK()"); ck("filet : deux passages, nettoye", (E(L, "#FRAMES"), E(L, "MARK")), (0, 2586))
L = client(); L.execute("DONE = 1 FRAMES[1].data.ObjectiveData.IsPartyObjective = true FRAMES[2].data.ObjectiveData.isSpecial = true TICK() TICK() TICK()"); ck("points du groupe et objets speciaux : gardes", E(L, "#FRAMES"), 2)
L = client(); L.execute("TICK() TICK()"); ck("quete en cours : gardee", E(L, "#FRAMES"), 2)
print("TOUT PASSE" if not fails else "ECHECS"); sys.exit(bool(fails))
