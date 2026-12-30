import sys
from lupa.lua51 import LuaRuntime
SRC=open(__import__('pathlib').Path(__file__).resolve().parents[1]/'addons/OctoQuests/Fixes.lua',encoding='utf-8').read()
M=r'''
NOW,T,FR,LOG=0,{}, {}, {} function GetTime() return NOW end
C_Timer={After=function(d,f) T[#T+1]={NOW+d,f} end,NewTicker=function(d,f) TICK=f end}
function Wait(s) local e=NOW+s while true do local b for i,t in ipairs(T) do if t[1]<=e and (not b or t[1]<T[b][1]) then b=i end end if not b then break end local t=table.remove(T,b) NOW=t[1] t[2]() end NOW=e end
function CreateFrame() local f={e={}} function f:RegisterEvent(e) self.e[e]=1 end function f:SetScript(_,h) self.h=h end FR[#FR+1]=f return f end
function Fire(e,...) for _,f in ipairs(FR) do if f.e[e] then f.h(f,e,...) end end end
HOOK={} function hooksecurefunc(n,f) HOOK[n]=f end function GetQuestReward() end function GetQuestID() return QID end
NPC={[1]={name="Kobold Worker",minLevel=5},[2]={name="Kobold",minLevel=30},[3]={name="Big Kobold",minLevel=12},[9]={name="Quest Trigger",minLevel=1}} ITEM={[7]={name="Red Rose"},[8]={name="Red Rose Petal"}}
QL={} ACTIVE={} ONQ={} FLAG={}
M={ QuestieDB={IsComplete=function() return 0 end,QueryNPCSingle=function(i,k) return NPC[i] and NPC[i][k] end,QueryItemSingle=function(i,k) return ITEM[i] and ITEM[i][k] end,QueryObjectSingle=function() end,QueryQuestSingle=function(i,k) return 8 end},
 QuestLogCache={questLog_DO_NOT_MODIFY=QL,GetQuest=function(i) return QL[i] end}, ActiveQuests={Get=function(i) return ACTIVE[i] end,Iterate=function() return pairs(ACTIVE) end},
 QuestEventHandler={QuestTurnedIn=function(i) LOG[#LOG+1]="rendue"..i ACTIVE[i]=nil end,QuestRemoved=function(i) LOG[#LOG+1]="retiree"..i ACTIVE[i]=nil end},
 AvailableQuests={RemoveQuest=function(i) LOG[#LOG+1]="nettoyee"..i M.QuestieMap.questIdFrames[i]=nil end}, QuestieMap={questIdFrames={}},
 QuestieCompat={IsQuestFlaggedCompleted=function(i) return C_QuestLog.IsQuestFlaggedCompleted(i) end},
 ZoneDB={GetDungeonLocation=function(_,a) return DG[a] end},
 QuestieQuest={PopulateQuestLogInfo=function(self,q) SEEN=q end,private={objectiveSpawnListCallTable={item=function() return LIST end}}} }
DG={[2017]={{139,26.52,10.36},{139,41.45,17.74}},[1581]={{40,42.5,71.7}}}
QuestieLoader={ImportModule=function(_,n) return M[n] end} Questie={started=true,db={char={complete={}}}} OctoQuestsDB={}
C_QuestLog={IsOnQuest=function(i) return ONQ[i]==true end,GetNumQuestLogEntries=function() return 0 end,GetInfo=function() end,IsQuestFlaggedCompleted=function(i) return FLAG[i] end}
ns={quests={[100]={},[101]={}},questFixes={}}
function L() local s=table.concat(LOG," ") LOG={} return s end
function Order(id,datas,rows) local q={Id=id,ObjectiveData=datas,Objectives={}} QL[id]={objectives=rows} M.QuestieQuest:PopulateQuestLogInfo(q) local o={} for i,d in ipairs(q.ObjectiveData) do o[i]=d.Id end return table.concat(o,",") end
function m(i) return {Type="monster",Id=i} end function it(i) return {Type="item",Id=i} end function t(s) return {text=s} end
'''
bad=0
def ck(n,g,w=True):
    global bad; ok=g==w; bad+=not ok; print("ok   " if ok else "ECHEC",n,"" if ok else (g,w))
L=LuaRuntime(); L.execute(M); L.eval("function(s) return assert(loadstring(s)) end")(SRC)("OctoQuests",L.eval("ns")); E=L.eval
ck("mise en place",E("ns.fixes.Install() and #ns.fixes.missing"),0)
ck("ordre inverse corrige",E("Order(100,{m(1),m(3)},{t('Big Kobold slain: 0/8'),t('Kobold Worker slain: 0/5')})"),"3,1")
ck("format moderne 0/8 Nom",E("Order(100,{it(7),it(8)},{t('0/8 Red Rose Petal'),t('0/5 Red Rose')})"),"8,7")
ck("nom contenu dans un autre",E("Order(100,{m(2),m(1),m(3)},{t('Big Kobold slain: 0/1'),t('Kobold Worker slain: 0/1'),t('Kobold slain: 0/1')})"),"3,1,2")
ck("un nom inconnu prend la place restante",E("Order(100,{m(1),m(9)},{t('Explore the cave'),t('Kobold Worker slain: 0/1')})"),"9,1")
ck("bon ordre : rien ne bouge",E("Order(100,{m(1),m(3)},{t('Kobold Worker slain: 0/8'),t('Big Kobold slain: 0/5')})"),"1,3")
ck("quete classique : pas touchee",E("Order(5,{m(1),m(3)},{t('Big Kobold slain: 0/8'),t('Kobold Worker slain: 0/5')})"),"1,3")
ck("textes vides : pas touche",E("Order(101,{m(1),m(3)},{t(' : 0/8'),t(' : 0/5')})"),"1,3")
L.execute("function Src(i) return {Id=i,Hostile=true,Spawns={[1]={{1,1}}},Waypoints={}} end LIST={a=Src(1),b=Src(2)} R=M.QuestieQuest.private.objectiveSpawnListCallTable.item(7,{questId=100})")
ck("mob niv 30 pour une quete niv 8 : cache",E("next(R.b.Spawns)==nil and next(R.a.Spawns)~=nil"))
L.execute("LIST={b=Src(2)} R=M.QuestieQuest.private.objectiveSpawnListCallTable.item(7,{questId=100})"); ck("seule source : gardee",E("next(R.b.Spawns)~=nil"))
L.execute("LIST={v={Id=2,Spawns={[1]={{1,1}}},Waypoints={}},b=Src(2)} R=M.QuestieQuest.private.objectiveSpawnListCallTable.item(7,{questId=100})"); ck("vendeur garde, mob fort cache",E("next(R.v.Spawns)~=nil and next(R.b.Spawns)==nil"))
L.execute("OctoQuestsDB.allLevels=true LIST={a=Src(1),b=Src(2)} R=M.QuestieQuest.private.objectiveSpawnListCallTable.item(7,{questId=100}) OctoQuestsDB.allLevels=nil"); ck("/oq niveaux",E("next(R.b.Spawns)~=nil"))
L.execute("ACTIVE[100]={} ONQ[100]=true QID=100 Fire('QUEST_COMPLETE') HOOK.GetQuestReward() ONQ[100]=nil Wait(3)"); ck("rendue sans annonce : fermee",E("L()"),"rendue100")
L.execute("ACTIVE[100]={} QID=100 Fire('QUEST_COMPLETE') HOOK.GetQuestReward() Fire('QUEST_TURNED_IN',100) ACTIVE[100]=nil Questie.db.char.complete[100]=true M.QuestieMap.questIdFrames[100]={} Wait(7)"); ck("annoncee, mais des points restent : nettoyes",E("L()"),"nettoyee100")
L.execute("ACTIVE[100]={} ONQ[100]=true Fire('QUEST_COMPLETE') HOOK.GetQuestReward() Wait(7)"); ck("sac plein, quete toujours la : rien",E("L()"),"")
L.execute("TICK() ONQ[100]=nil TICK()"); ck("absente une fois : on attend",E("L()"),""); L.execute("TICK()"); ck("absente deux fois : retiree",E("L()"),"retiree100")
L.execute("ACTIVE[101]={} FLAG[101]=true TICK() TICK()"); ck("absente et terminee : rendue",E("L()"),"rendue101")
ck("entree de Stratholme",E("(function() local d=M.ZoneDB:GetDungeonLocation(2017) return string.format('%.1f %.1f',d[1][2],d[1][3]) end)()"),"31.3 15.7"); ck("Deadmines inchange",E("M.ZoneDB:GetDungeonLocation(1581)[1][2]"),42.5)
print("TOUT PASSE" if not bad else "ECHECS"); sys.exit(bool(bad))
