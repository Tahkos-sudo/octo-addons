"""Faux "?" : une quete sans objectifs transmis n'est pas finie si la base en connait."""
import os, pathlib, re, sys
from lupa.lua51 import LuaRuntime
D = pathlib.Path(__file__).resolve().parents[1] / 'addons/OctoQuests'
SRC = os.environ.get("QUESTIE_SRC")
DONE = "function QuestieDB.IsComplete(questId) local e = QuestLogCache.questLog_DO_NOT_MODIFY[questId] if not e then return 0 end return e.isComplete or 0 end"
if SRC: DONE = re.search(r"^function QuestieDB\.IsComplete\(.*?^end$", (pathlib.Path(SRC) / "Database/QuestieDB.lua").read_text(encoding='utf-8'), re.S | re.M)[0]
M = r"""
T, FR, LOG, CALLS, GAME, BAG = {}, {}, {}, {}, {}, {} function GetTime() return 0 end DEFAULT_CHAT_FRAME = {AddMessage=function(_, m) LOG[#LOG+1] = m end}
C_Timer = {After=function(_, f) T[#T+1] = f end, NewTicker=function() end} function Wait() local t = T T = {} for _, f in ipairs(t) do f() end end
function CreateFrame() local f = {e={}} function f:RegisterEvent(e) f.e[e] = 1 end function f:SetScript(_, h) f.h = h end FR[#FR+1] = f return f end
function Fire(e, ...) for _, f in ipairs(FR) do if f.e[e] then f.h(f, e, ...) end end end function hooksecurefunc() end function GetQuestReward() end SlashCmdList = {}
C_Item = {GetItemCount=function(i) return BAG[i] or 0 end} C_Map = {}
C_QuestLog = {IsOnQuest=function() return true end, IsComplete=function(i) return GAME[i] end, GetNumQuestLogEntries=function() return 1 end, GetInfo=function() return {questID=1, title="Kill"} end, GetQuestObjectives=function() return {} end}
Q = {[1]={Id=1, sourceItemId=0, ObjectiveData={{Type="monster", Id=5}}}, [2]={Id=2, sourceItemId=70, ObjectiveData={{Type="item", Id=70}}}, [3]={Id=3, sourceItemId=0, ObjectiveData={}}, [4]={Id=4, sourceItemId=0, ObjectiveData={{Type="item", Id=80}}}, [5]={Id=5, sourceItemId=0, ObjectiveData={{Type="monster", Id=5}}}}
QuestLogCache = {questLog_DO_NOT_MODIFY={}, GetQuest=function() end} for i = 1, 4 do QuestLogCache.questLog_DO_NOT_MODIFY[i] = {isComplete=1, objectives={}} end QuestLogCache.questLog_DO_NOT_MODIFY[5] = {isComplete=1, objectives={{finished=true}}}
QuestieDB = {GetQuest=function(i) return Q[i] end, QueryNPCSingle=function() end}
QuestieQuest = {PopulateQuestLogInfo=function(_, q) q.isComplete = true end, UpdateQuest=function(_, i) CALLS[#CALLS+1] = i end, CheckQuestSourceItem=function() return true end}
MOD = {QuestieDB=QuestieDB, QuestLogCache=QuestLogCache, QuestieQuest=QuestieQuest, ActiveQuests={Get=function(i) return Q[i] end}, QuestieMap={RescaleIcons=function() SCALED = true end}}
QuestieLoader = {ImportModule=function(_, n) return MOD[n] end} Questie = {db={char={complete={}}, profile={globalScale=0.6}}} OctoQuestsDB = {} ns = {quests={}, questFixes={}, npcs={}, objects={}, items={}}
"""
fails = []
def ck(n, g, w=True):
    ok = g == w; print("ok   " if ok else "ECHEC", n, "" if ok else (g, w))
    if not ok: fails.append(n)
L = LuaRuntime(); L.execute(M + DONE); E = L.eval
load = lambda f: E("function(s) return assert(loadstring(s)) end")((D / f).read_text(encoding='utf-8'))("OctoQuests", E("ns"))
ck("avant : ? sur une quete a peine prise", E("QuestieDB.IsComplete(1)"), 1)
load("Fixes.lua"); L.execute("ns.fixes.Install()")
ck("quete de chasse sans objectifs transmis : en cours", E("QuestieDB.IsComplete(1)"), 0)
ck("livraison, objet donne avec la quete : ?", E("QuestieDB.IsComplete(2)"), 1)
ck("aller parler a quelqu'un : ?", E("QuestieDB.IsComplete(3)"), 1)
ck("objet a trouver : en cours", E("QuestieDB.IsComplete(4)"), 0); L.execute("BAG[80] = 1"); ck("... en sac : ?", E("QuestieDB.IsComplete(4)"), 1)
ck("objectifs transmis et finis : ?", E("QuestieDB.IsComplete(5)"), 1); ck("pas dans le journal", E("QuestieDB.IsComplete(9)"), 0)
L.execute("QuestieQuest:PopulateQuestLogInfo(Q[1])"); ck("Questie ne la garde pas finie", E("Q[1].isComplete"), None)
L.execute("Fire('QUEST_LOG_UPDATE') Wait() CALLS = {} Fire('QUEST_LOG_UPDATE') Wait()"); ck("toujours en cours : rien", E("#CALLS"), 0)
L.execute("GAME[1] = true Fire('QUEST_LOG_UPDATE') Wait()"); ck("finie pour le jeu : ? demande", (E("CALLS[1]"), E("QuestieDB.IsComplete(1)")), (1, 1))
load("Core.lua"); L.execute("SlashCmdList.OCTOQUESTS('taille 90')"); ck("/oq taille", (E("Questie.db.profile.globalScale"), E("SCALED"), E("LOG[#LOG]:find('90 %%') ~= nil")), (0.9, True, True))
L.execute("SlashCmdList.OCTOQUESTS('taille 9000')"); ck("taille absurde refusee", E("Questie.db.profile.globalScale"), 0.9)
L.execute("GAME[1] = nil SlashCmdList.OCTOQUESTS('journal')"); ck("/oq journal", E("LOG[#LOG]:find('faux %? retire') ~= nil and LOG[#LOG]:find('en cours') ~= nil"))
print("TOUT PASSE" if not fails else "ECHECS"); sys.exit(bool(fails))
