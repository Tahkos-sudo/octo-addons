from lupa.lua51 import LuaRuntime
SRC=open(__import__('pathlib').Path(__file__).resolve().parents[1]/'addons/MotWRaidQueue/MotWRaidQueue.lua',encoding='utf-8').read()
M=r'''
CHAT,FR={}, {} NOW,COMBAT,RAID=1000,false,true DEFAULT_CHAT_FRAME={AddMessage=function(_,m) CHAT[#CHAT+1]=m end} SlashCmdList={}
function GetTime() return NOW end function InCombatLockdown() return COMBAT end
SEC=setmetatable({},{__mode="k"}) local boom=function() error("secret",2) end
function Secret() local t=setmetatable({},{__eq=boom,__index=boom,__concat=boom,__lt=boom}) SEC[t]=true return t end function issecretvalue(v) return type(v)=="table" and SEC[v]==true end
local n=function() end local function reg() return {SetPoint=n,SetAllPoints=n,SetColorTexture=n,SetText=function(s,t) s.t=t end} end
function CreateFrame(k,name,p,t) local x={_s={},_e={},attr={},fs={}} x.sec=t~=nil if x.sec and p then p.prot=true end
 local function g() if COMBAT and (x.sec or x.prot) then error("BLOQUE",3) end end
 for _,m in ipairs{"SetSize","SetPoint","ClearAllPoints","StartMoving","StopMovingOrSizing"} do x[m]=g end x.shown=true function x:Show() g() x.shown=true end function x:Hide() g() x.shown=false end function x:IsShown() return x.shown end
 for _,m in ipairs{"SetMovable","SetClampedToScreen","EnableMouse","RegisterForDrag","RegisterForClicks","SetHighlightTexture"} do x[m]=n end
 function x:GetPoint() return "CENTER",nil,"CENTER",0,0 end function x:SetAttribute(a,v) g() self.attr[a]=v end function x:SetScript(a,f) self._s[a]=f end function x:RegisterEvent(e) self._e[e]=1 end
 function x:CreateTexture() return reg() end function x:CreateFontString() local r=reg() self.fs[#self.fs+1]=r return r end FR[#FR+1]=x if name then _G[name]=x end return x end
UIParent=CreateFrame("Frame")
NM={[9885]="Mark of the Wild",[1126]="Mark of the Wild",[467]="Thorns",[9910]="Thorns",[21850]="Gift of the Wild"}
GCD=0 FAR={} C_Spell={GetSpellName=function(i) return NM[i] end,GetSpellInfo=function() return {} end,IsSpellInRange=function(_,u) return not FAR[W[u].name] end,GetSpellCooldown=function() return {duration=GCD} end}
W={} local function add(u,name,...) W[u]={name=name,b={...}} end add("raid1","Tahkos",9885) add("raid2","Tankone",21850) add("raid3","Milo") add("raid4","Kael",9885) add("raid5","Mort") W.raid5.dead=true
function UnitExists(u) return W[u]~=nil end function UnitName(u) return W[u] and W[u].name end function UnitIsDeadOrGhost(u) return W[u].dead end function UnitIsConnected() return true end function IsInRaid() return RAID end
C_UnitAuras={GetAuraDataByIndex=function(u,i) if HIDE then error("secret") end local id=W[u].b[i] if type(id)=="table" then return {name=NM[id[1]],spellId=id[1],expirationTime=id[2]} end return id and {name=NM[id],spellId=id} end} UIErrorsFrame={AddMessage=function(_,m) MSG=m end}
function SetBindingClick(k,b) BIND=k return true end function SaveBindings() end function GetCurrentBindingSet() return 1 end
function Fire(e,...) for _,x in ipairs(FR) do if x._e[e] then x._s.OnEvent(x,e,...) end end end
function Press() local k=MotWRaidQueueKey k._s.PreClick(k) local a=k.attr.type and k.attr.macrotext or "rien" local u=a:match("@(%w+)%]") local s=a:match("%] ([^%]]+)$") if u and W[u] and not LOS and GCD==0 then local id=s=="Thorns" and 9910 or 9885 for i,v in ipairs(W[u].b) do if (type(v)=="table" and v[1] or v)==id then table.remove(W[u].b,i) break end end table.insert(W[u].b,TIMED and {id,NOW+600} or id) Fire("UNIT_SPELLCAST_SUCCEEDED","player","x",id) end k._s.PostClick(k) return u and (s..">"..(W[u] and W[u].name or u)) or a end
'''
bad=0
def ck(n,g,w):
    global bad; ok=g==w; bad+=not ok; print("ok   " if ok else "ECHEC",n,"" if ok else (g,w))
def cl(pre=""):
    L=LuaRuntime(); L.execute(M+"MotWRaidQueueDB={tanks={tankone='Tankone'}} "+pre); L.eval("function(s) return assert(loadstring(s)) end")(SRC)("MotWRaidQueue"); L.execute("Fire('ADDON_LOADED','MotWRaidQueue') Fire('PLAYER_LOGIN')"); return L
P=lambda L:L.eval("Press()")
L=cl(); ck("Epines d'abord",P(L),"Thorns>Tankone"); ck("puis Marque (Gift compte, mort ignore)",P(L),"Mark of the Wild>Milo"); ck("fini",P(L),"rien")
ck("fenetre cachee",L.eval("MotWRaidQueueFrame.shown"),False); ck("message",L.eval("MSG"),"Buffs a jour")
L=cl("TIMED=true W.raid2.b={{9910,NOW+300},21850}"); ck("Epines deja la : relancees une fois, puis Marque",[P(L) for _ in range(3)],["Thorns>Tankone","Mark of the Wild>Milo","rien"]); L.execute("NOW=NOW+30"); ck("30 s apres : rien",P(L),"rien"); L.execute("NOW=NOW+60"); ck("90 s apres : relance",P(L),"Thorns>Tankone")
L=cl("W.raid2.b={9910,21850}"); ck("duree inconnue : relancees une fois",[P(L),P(L),P(L)],["Thorns>Tankone","Mark of the Wild>Milo","rien"])
L=cl("FAR={Tankone=true}"); ck("tank loin : Marque",P(L),"Mark of the Wild>Milo"); ck("hors portee : rien",P(L),"rien")
L=cl("LOS=true W.raid4.b={}"); ck("pas en vue : passe au suivant",[P(L) for _ in range(4)],["Thorns>Tankone","Mark of the Wild>Milo","Mark of the Wild>Kael","rien"]); L.execute("NOW=NOW+4"); ck("reessaie",P(L),"Thorns>Tankone")
L=cl("GCD=1.5"); ck("pendant le GCD : garde sa place",[P(L),P(L)],["Thorns>Tankone"]*2)
L=cl("HIDE=true"); ck("buffs caches : chacun son tour",[P(L) for _ in range(6)],["Thorns>Tankone"]+["Mark of the Wild>"+x for x in("Tahkos","Tankone","Milo","Kael")]+["rien"])
L=cl(); L.execute("Fire('PLAYER_REGEN_DISABLED') COMBAT=true"); ck("combat : sous la souris",P(L),"/cancelform [@mouseover,help,nodead,form:1/2/3/4]\n/cast [@mouseover,help,nodead] Mark of the Wild"); L.execute("for _,c in ipairs{'touche F8','tank Bob','tanks','hide','show','debug',''} do SlashCmdList.MOTWRAIDQUEUE(c) end for _,x in ipairs(FR) do if x._s.OnUpdate then x._s.OnUpdate(x,1) end end COMBAT=false Fire('PLAYER_REGEN_ENABLED') SlashCmdList.MOTWRAIDQUEUE('touche shift-e')"); ck("touche",L.eval("BIND"),"SHIFT-E"); ck("reprend apres",P(L),"Thorns>Tankone")
L=cl(); L.execute("SlashCmdList.MOTWRAIDQUEUE('tank tankone') SlashCmdList.MOTWRAIDQUEUE('tank Milo')"); ck("liste des tanks",P(L),"Thorns>Milo")
L=cl("MotWRaidQueueDB=nil "); ck("premiere installation : aucun tank d'office",L.eval("next(MotWRaidQueueDB.tanks)==nil"),True); ck("... la Marque part quand meme",P(L).startswith("Mark of the Wild>"),True)
L.execute("SlashCmdList.MOTWRAIDQUEUE('tank Tankone')"); ck("... et un tank ajoute recoit Epines",P(L),"Thorns>Tankone")
print("TOUT PASSE" if not bad else "ECHECS")
