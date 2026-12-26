import sys
from lupa.lua51 import LuaRuntime
SRC=open(__import__('pathlib').Path(__file__).resolve().parents[1]/'addons/TigerWatch/TigerWatch.lua',encoding='utf-8').read()
MOCK=r'''
CHAT,FRAMES,NOW={}, {},1000
DEFAULT_CHAT_FRAME={AddMessage=function(_,m) CHAT[#CHAT+1]=m end}
SlashCmdList={}
function GetTime() return NOW end
local function boom() error("valeur secrete manipulee",2) end
SECRETS=setmetatable({},{__mode="k"})
function Secret() local t=setmetatable({},{__eq=boom,__lt=boom,__le=boom,__add=boom,__concat=boom,__index=boom,__tostring=boom}) SECRETS[t]=true return t end
function issecretvalue(v) return type(v)=="table" and SECRETS[v]==true end
local function noop() end
local function region(kind) return {kind=kind,SetAllPoints=noop,SetPoint=noop,SetTexture=noop,SetVertexColor=noop,SetTextColor=function(s,r,g,b) s.g=g end,SetText=function(s,t) s.text=t end} end
CONT={}
UNKNOWN={}
function CreateFrame(kind,name,parent,tpl)
  if kind=="AuraContainer" and not NATIVE then error("Unknown frame type 'AuraContainer'") end
  local x={_s={},_e={},shown=true,alpha=1,level=1,kind=kind}
  for _,m in ipairs{"SetSize","SetPoint","SetMovable","EnableMouse","RegisterForDrag","SetClampedToScreen","ClearAllPoints","StartMoving","StopMovingOrSizing","SetAllPoints"} do x[m]=noop end
  function x:SetScale(n) self.scale=n end
  function x:SetAlpha(a) self.alpha=a end
  function x:SetFrameLevel(l) self.level=l end
  function x:GetFrameLevel() return self.level end
  function x:Show() self.shown=true end function x:Hide() self.shown=false end
  function x:GetPoint() return "CENTER",nil,"CENTER",10,20 end
  function x:SetScript(k,fn) self._s[k]=fn end
  function x:RegisterEvent(e)
    if e=="COMBAT_LOG_EVENT_UNFILTERED" then error("INTERDIT") end
    if UNKNOWN[e] then error("unknown event") end self._e[e]=true end
  function x:RegisterUnitEvent(e) self:RegisterEvent(e) end
  function x:CreateTexture() return region("Texture") end
  function x:CreateFontString() local r=region("FontString") self.fs=r return r end
  if kind=="AuraContainer" then
    assert(tpl=="CustomAuraContainerTemplate")
    x.slots={} x.updates=0 CONT[#CONT+1]=x
    function x:SetUnit(u) assert(type(u)=="string") self.unit=u end
    function x:SetEnabled(b) assert(type(b)=="boolean") self.enabled=b end
    function x:UpdateAllAuras() self.updates=self.updates+1 end
    function x:SetAuraSlotCandidateFilters(k,c) self.slots[k].cand=c end
    function x:AddAuraSlot(k,filter,o)
      assert(filter=="HELPFUL|PLAYER" or filter=="HARMFUL|PLAYER")
      assert(type(o.candidateFilters.includeSpellIDs)=="table")
      local b=CreateFrame("Button")
      function b:SetIcon(t) assert(t.kind=="Texture") self.icon=t end
      function b:SetDurationText(t,opt) assert(t.kind=="FontString") if NOOPT and opt then error("options refusees") end self.dt=t self.opt=opt end
      o.initializeFrame(b)
      local copy={} for id in pairs(o.candidateFilters.includeSpellIDs) do copy[id]=true end
      self.slots[k]={b=b,filter=filter,cand={includeSpellIDs=copy}}
    end
  end
  x.parent=parent FRAMES[#FRAMES+1]=x if name then _G[name]=x end
  return x
end
UIParent=CreateFrame("Frame")
Enum={LuaCurveType={Step=1},DurationTextBindingProperty={RemainingDuration=0}}
function CreateColor(...) return {...} end
C_StringUtil={CreateNumericRuleFormatter=function() return {SetBreakpoints=noop} end}
C_CurveUtil={CreateColorCurve=function() return {SetType=noop,AddPoint=noop} end}
C_AddOns={LoadAddOn=noop}
N={[5217]="Tiger's Fury",[1822]="Rake",[1079]="Rip",[9896]="Rip",[55555]="Rake",[99]="Claw"}
DESC={}
C_Spell={GetSpellName=function(i) return N[i] end,GetSpellInfo=function() end,GetSpellDescription=function(i) return DESC[i] or "" end}
GUID="Creature-0-1-2-3-777-0001" DEAD=false POWER="ENERGY" FIGHT=true CP=5
function UnitGUID() return GUID end
function UnitExists(u) return u=="player" or GUID~=nil end
function UnitIsDead() return DEAD end
function UnitCanAttack() return true end
function UnitAffectingCombat() return FIGHT end
function UnitPowerType() return 3,POWER end
function GetComboPoints() return CP end
function UnitName() return Secret() end
-- interdits : toute lecture d'aura
C_UnitAuras=setmetatable({},{__index=function() error("lecture d'aura interdite") end})
function Fire(e,...) for _,x in ipairs(FRAMES) do if x._e[e] and x._s.OnEvent then x._s.OnEvent(x,e,...) end end end
function Tick(dt) NOW=NOW+dt for _,x in ipairs(FRAMES) do if x._s.OnUpdate then x._s.OnUpdate(x,1) end end end
local n=0
function Cast(id,cp) CP=cp or CP n=n+1 local g="Cast-"..n Fire("UNIT_SPELLCAST_SENT","player","x",g,id) CP=(N[id]=="Rip") and 0 or CP Fire("UNIT_SPELLCAST_SUCCEEDED","player",g,id) end
function Target(g) GUID=g Fire("PLAYER_TARGET_CHANGED") end
function Slot(i) local c=0 for k,x in ipairs(FRAMES) do if x==TigerWatchFrame then local s=FRAMES[k+i] if i==3 then assert(FRAMES[k+4].parent==s) return s.shown and (FRAMES[k+4].fs.text or "") or "cache" end return s.shown and (s.fs.text or "") or "cache" end end end
'''
fails=[]
def client(native=True,db=None,pre=""):
    L=LuaRuntime(unpack_returned_tuples=True); L.execute(MOCK)
    L.execute("NATIVE=%s"%("true" if native else "false"))
    if db: L.execute("TigerWatchDB="+db)
    L.execute(pre)
    L.eval("function(s) return assert(loadstring(s,'TW')) end")(SRC)("TigerWatch")
    L.execute("Fire('ADDON_LOADED','TigerWatch') Fire('PLAYER_LOGIN') Fire('PLAYER_ENTERING_WORLD') Target(GUID)")
    return L
def ck(name,got,want):
    ok=got==want; print(("ok    " if ok else "ECHEC ")+name,"" if ok else f": {got!r} au lieu de {want!r}")
    if not ok: fails.append(name)
S=lambda L,i:L.eval(f"Slot({i})")
chat=lambda L:" ".join(str(v) for v in L.eval("CHAT").values())

L=client()
ck("3 slots natifs bien repartis",L.eval("CONT[1].slots.tf~=nil and CONT[2].slots.rake~=nil and CONT[2].slots.rip~=nil and CONT[2].unit=='target' and CONT[2].enabled"),True)
ck("cadre natif au-dessus du chrono",L.eval("CONT[2].level>TigerWatchFrame.level"),True)
ck("message d'accueil natif","affichage par le jeu" in chat(L),True)
u=L.eval("CONT[2].updates"); L.execute("Target('Creature-0-1-2-3-777-0002')"); ck("rafraichi au changement de cible",L.eval("CONT[2].updates")>u,True)
L.execute("Target(nil)"); ck("natif coupe sans cible",L.eval("CONT[2].enabled"),False)
L.execute("Tick(1)"); ck("sans cible : rien",S(L,3),"cache")

L=client(native=False)
ck("sans natif : mode chrono annonce","chrono" in chat(L),True)
L.execute("Cast(1079,5) Tick(0)"); ck("Rip 5 points = 18 s",S(L,3),"~18.0")
L.execute("Tick(20) Cast(1079,2) Tick(0)"); ck("Rip 2 points = 12 s",S(L,3),"~12.0")
L.execute("Cast(1822) Tick(1)"); ck("Rake 9 s",S(L,2),"~8.0")
L.execute("Target('Creature-0-1-2-3-777-0002') Tick(0)"); ck("autre cible : pas de chrono",S(L,2),"")
L.execute("Target('Creature-0-1-2-3-777-0001') Tick(1)"); ck("retour cible : chrono garde",S(L,2),"~7.0")
L.execute("Cast(5217) Tick(0)"); ck("Tiger's Fury 6 s",S(L,1),"~6.0")
L.execute("Fire('UNIT_SPELLCAST_SUCCEEDED','raid3','z',1822) Tick(0)"); ck("autre druide ignore",S(L,2),"~7.0")
L.execute("DEAD=true Tick(0)"); ck("cible morte : rien",S(L,2),"cache")
L.execute("DEAD=false POWER='MANA' Tick(0)"); ck("hors chat : invisible",L.eval("TigerWatchFrame.alpha"),0)
L.execute("POWER='ENERGY' Tick(0)"); ck("en chat : visible",L.eval("TigerWatchFrame.alpha"),1)

L=client(native=False)
L.execute("Cast(1822) NOW=NOW+3 Cast(1822) NOW=NOW+0.1 Fire('UNIT_COMBAT','target','DODGE','',Secret(),1) Tick(0)")
ck("Rake esquive : l'ancien reste",S(L,2),"~5.9")
L.execute("Fire('UNIT_COMBAT','target','DODGE','',0,1) Cast(1079,5) CP=5 Tick(0.5)"); ck("Rip esquive, annonce avant : annule",S(L,3),"")
L.execute("NOW=NOW+1 Cast(1079,5) CP=5 Fire('UNIT_COMBAT','target','PARRY','',0,1) Tick(0.5)"); ck("Rip pare, annonce apres : annule",S(L,3),"")
L.execute("NOW=NOW+1 Cast(1079,5) Fire('UNIT_COMBAT','target','DODGE','',0,1) Tick(0.5)"); ck("esquive d'un autre joueur : Rip garde",S(L,3),"~17.5")
L.execute("NOW=NOW+30 Tick(0)")
L.execute("NOW=NOW+1 Cast(1079,5) NOW=NOW+0.1 Fire('UNIT_COMBAT','target','IMMUNE','',0,4) Tick(0)"); ck("IMMUNE d'un sort de feu ignore",S(L,3),"~17.9")
L.execute("NOW=NOW+1 Cast(1079,5) NOW=NOW+0.1 Fire('UNIT_COMBAT','target','WOUND','',Secret(),1) Fire('UNIT_COMBAT','target','IMMUNE','',0,1) Tick(0)"); ck("Rip insensible",S(L,3),"IMM")
ck("Rake non touche par l'immunite de Rip",S(L,2)!="IMM",True)
L.execute("Target('Creature-0-1-2-3-777-0002') Tick(0)"); ck("1 seule cible : semblables epargnes",S(L,3),"")
L.execute("Cast(1079,5) Fire('UNIT_COMBAT','target','IMMUNE','',0,1) Target('Creature-0-1-2-3-777-0003') Tick(0)"); ck("2 cibles : tout le type est IMM",S(L,3),"IMM")
L.execute("SlashCmdList.TIGERWATCH('immune') Tick(0)"); ck("/tw immune",S(L,3),"")

L=client(native=False,pre="GUID=Secret()")
L.execute("Cast(1822) Tick(1)"); ck("instance : identite secrete, chrono ok",S(L,2),"~8.0")
L.execute("Target(Secret()) Tick(0)"); ck("instance : autre cible, pas de faux chrono",S(L,2),"")
L.execute("Fire('UNIT_SPELLCAST_SUCCEEDED','player',Secret(),Secret()) Fire('UNIT_COMBAT','target',Secret(),'',0,Secret()) CP=Secret() Fire('UNIT_POWER_UPDATE','player') UnitPowerType=function() return Secret(),Secret() end DEAD=false Tick(0) SlashCmdList.TIGERWATCH('debug')")
ck("tout secret : aucune erreur",True,True)

L=client(native=False,pre="DESC[1822]='X damage over 15 sec.  Awards 1 combo point.' DESC[1079]='1 point : 40 damage over 10 sec.\\n5 points: 90 damage over 22 sec.'")
L.execute("Cast(1822) Cast(1079,5) Tick(0)"); ck("durees lues dans l'infobulle",(S(L,2),S(L,3)),("~15.0","~22.0"))
L.execute("SlashCmdList.TIGERWATCH('duree rake 11') Cast(1822) Tick(0)"); ck("/tw duree",S(L,2),"~11.0")

L=client(); L.execute("Cast(55555)"); ck("rang inconnu appris par le natif",L.eval("CONT[2].slots.rake.cand.includeSpellIDs[55555] and TigerWatchDB.ids.rake[55555]"),True)
L=client(pre="NOOPT=true"); ck("options de texte refusees : repli",L.eval("CONT[2].slots.rake.b.dt~=nil"),True)
L=client(pre="UNKNOWN.UNIT_COMBAT=true"); L.execute("SlashCmdList.TIGERWATCH('debug')"); ck("evenement inconnu signale","UNIT_COMBAT" in chat(L),True)
L=client(db="{point='TOP',relPoint='TOP',x=5,y=6,scale=1.3,warn=3,catonly=false,durations={rip=99}}"); ck("anciens reglages : position gardee",L.eval("TigerWatchDB.point=='TOP' and TigerWatchDB.scale==1.3 and TigerWatchDB.durations==nil and TigerWatchDB.catonly"),True)
for c in ["unlock","lock","scale 1.4","scale x","warn 3","missing","cat","chrono","immune","duree rip 0","duree","debug","reset","","n'importe"]:
    L.eval("function(c) SlashCmdList.TIGERWATCH(c) Tick(0) end")(c)
ck("toutes les commandes",True,True)
IDOL="GetInventoryItemLink=function(u,s) return s==18 and '|cff|Hitem:1|h[Idol of Savagery]|h|r' or nil end "
TIP="C_TooltipInfo={GetInventoryItem=function() return {lines={{leftText='Idol of Savagery'},{leftText='%s'}}} end}"
RED=IDOL+TIP%"Equip: Reduces the time between periodic ticks and duration of Rake and Rip by 10%."
L=client(native=False,pre=RED); L.execute("Cast(1822) Cast(1079,5) Tick(0)"); ck("idole duree : 8.1 / 16.2",(S(L,2),S(L,3)),("~8.1","~16.2"))
L.execute("Cast(5217) Tick(0)"); ck("idole : Tiger's Fury inchange",S(L,1),"~6.0")
L=client(native=False,pre=IDOL+TIP%"Equip: Increases the damage of Rake and Rip by 12%."); L.execute("Cast(1822) Tick(0)"); ck("idole degats : 9 s",S(L,2),"~9.0")
L=client(native=False,pre=IDOL); L.execute("Cast(1822) Tick(0)"); ck("infobulle illisible : repli par le nom",S(L,2),"~8.1")
L.execute("GetInventoryItemLink=function() end Fire('PLAYER_EQUIPMENT_CHANGED',18) Tick(9) Cast(1822) Tick(0)"); ck("idole retiree : 9 s",S(L,2),"~9.0")
L=client(native=False,pre=RED+" DESC[1822]='damage over 8 sec.'"); L.execute("Cast(1822) Tick(0)"); ck("infobulle deja reduite : pas de double",S(L,2),"~8.0")
L=client(db="{schema=5,chrono=true}"); L.execute("Cast(1079,5) Tick(0)"); ck("natif ok : Rip en chiffres normaux",S(L,3),"18.0")
ck("Rip : pas de chiffre du jeu, texte devant",L.eval("CONT[2].slots.rip.b.dt==nil and CONT[2].slots.rake.b.dt~=nil and FRAMES[6].level>CONT[2].level"),True)
L.execute("Cast(1822) Tick(0)"); ck("natif ok : Rake sans ~",S(L,2),"")
L.execute("SlashCmdList.TIGERWATCH('chrono') Tick(0)"); ck("/tw chrono le force",S(L,2),"~9.0")
print("\n"+"\n".join(str(v) for v in client().eval("(function() CHAT={} SlashCmdList.TIGERWATCH('debug') return CHAT end)()").values()))
print("ECHECS:",fails) if fails else print("TOUT PASSE"); sys.exit(bool(fails))
