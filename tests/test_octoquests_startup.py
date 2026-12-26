"""Demarrage de Questie avec OctoQuests : jamais de remise a zero pendant un dessin."""
import pathlib, sys
from lupa.lua51 import LuaRuntime
D = pathlib.Path(__file__).resolve().parents[1] / 'addons/OctoQuests'
M = r"""
NOW, T, LOG = 0, {}, {} function GetTime() return NOW end
DEFAULT_CHAT_FRAME = {AddMessage=function(_, m) LOG[#LOG+1] = m end}
C_Timer = {After=function(d, f) T[#T+1] = {NOW+d, f} end, NewTicker=function() end}
function Wait(s) local e = NOW+s while true do local b for i, t in ipairs(T) do if t[1] <= e and (not b or t[1] < T[b][1]) then b = i end end if not b then break end local t = table.remove(T, b) NOW = math.max(NOW, t[1]) t[2]() end NOW = e end
FR = {} function CreateFrame() local f = {e={}} function f:RegisterEvent(e) self.e[e] = 1 end function f:SetScript(_, h) self.h = h end FR[#FR+1] = f return f end
function Fire(e, ...) for _, f in ipairs(FR) do if f.e[e] then f.h(f, e, ...) end end end
function hooksecurefunc() end function GetQuestReward() end
C_QuestLog = {GetNumQuestLogEntries=function() return #JOURNAL end, GetInfo=function(i) return {questID=JOURNAL[i]} end, GetAllCompletedQuestIDs=function() return {} end, IsOnQuest=function() return true end}
JOURNAL = {} HIDDEN = {} RESETS, ERRORS = 0, 0
OBJ = {}
-- comme Questie : un fil par objectif, qui rend la main entre deux paquets de points
local function thread(f) local co = coroutine.create(f) local function go() if coroutine.status(co) == 'dead' then return end local ok = coroutine.resume(co) if not ok then ERRORS = ERRORS + 1 return end C_Timer.After(0.05, go) end C_Timer.After(0, go) end
QQ = {}
function QQ:Initialize() INIT = true end
function QQ:PopulateObjective(o) o.AlreadySpawned[1] = {mapRefs={}} for i = 1, STEPS do local r = o.AlreadySpawned[1].mapRefs r[#r+1] = i coroutine.yield() end DONE = (DONE or 0) + 1 end
function QQ:Draw() FIRST = FIRST or next(HIDDEN) ~= nil for i = 1, 5 do OBJ[i] = {AlreadySpawned={}} thread(function() QQ:PopulateObjective(OBJ[i]) end) end end
function QQ:SmoothReset() RESETS = RESETS + 1 for _, o in ipairs(OBJ) do o.AlreadySpawned = {} end end
MOD = {QuestieDB={QueryNPCSingle=function() end}, QuestieQuest=QQ, QuestieCorrections={hiddenQuests=HIDDEN}}
QuestieLoader = {ImportModule=function(_, n) return MOD[n] end}
Questie = {started=false, db={char={complete={}}}} OctoQuestsDB = {} STEPS = 100
ns = {quests={}, questFixes={}, octoQuestIds={1,2,3}, lib={Quest={GetAllIds=function() return {1,2,3,50,51} end, name=function() end}}}
function Boot() QQ:Initialize() QQ:Draw() Questie.started = true end
"""
fails = []
def ck(n, g, w=True):
    ok = g == w
    print("ok   " if ok else "ECHEC", n, "" if ok else (g, w))
    if not ok: fails.append(n)
def client(old=False):
    L = LuaRuntime(); L.execute(M)
    for f in ("Ghosts.lua", "Fixes.lua"):
        L.eval("function(s) return assert(loadstring(s)) end")((D / f).read_text(encoding='utf-8'))("OctoQuests", L.eval("ns"))
    L.execute("ns.fixes.Install()")
    if old: L.execute("ns.ghosts.Early = nil ns.fixes.Drawing = nil")   # le comportement de la 2.1
    return L
L = client(old=True); L.execute("Boot() C_Timer.After(1, ns.ghosts.Start) Wait(60)")
ck("la 2.1 reproduit bien l'erreur", L.eval("ERRORS") > 0)
L = client(); L.execute("Boot() C_Timer.After(1, ns.ghosts.Start) Wait(60)")
ck("demarrage : aucune erreur", L.eval("ERRORS"), 0)
ck("quetes de Forever cachees avant le premier dessin", (L.eval("FIRST"), L.eval("HIDDEN[50] and HIDDEN[51] and HIDDEN[1]==nil")), (True, True))
ck("aucun redessin au demarrage, tous les points poses", (L.eval("RESETS"), L.eval("DONE")), (0, 5))
L.execute("JOURNAL={50} QQ:Draw() Fire('QUEST_ACCEPTED') Wait(3)")
ck("quete inconnue acceptee pendant un dessin : on attend", (L.eval("RESETS"), L.eval("ERRORS"), L.eval("HIDDEN[50]==nil")), (0, 0, True))
L.execute("Wait(30)"); ck("... puis on redessine une fois", (L.eval("RESETS"), L.eval("ERRORS")), (1, 0))
L = client(); L.execute("OctoQuestsDB.hideGhosts=false Boot() C_Timer.After(1, ns.ghosts.Start) Wait(60)")
ck("option coupee : rien de cache", L.eval("next(HIDDEN)==nil"))
L = client(); L.execute("Boot() Wait(10) ns.ghosts.Restore() ns.ghosts.Restore() Wait(40)")
ck("tout reafficher : un seul redessin", (L.eval("RESETS"), L.eval("ERRORS")), (1, 0))
L = client(); L.execute("ns.fixes.drawing[{}]=0 Boot() Wait(1) ns.ghosts.Restore() Wait(60)")
ck("un dessin plante ne bloque pas pour toujours", L.eval("RESETS"), 1)
print("ECHECS" if fails else "TOUT PASSE"); sys.exit(bool(fails))
