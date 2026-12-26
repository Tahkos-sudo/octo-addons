import sys
from lupa.lua51 import LuaRuntime
SRC=open(__import__('pathlib').Path(__file__).resolve().parents[1]/'addons/Rinse/Rinse.lua',encoding='utf-8').read()
MOCK=r'''
CHAT,FRAMES,CONT={}, {}, {} COMBAT=false
DEFAULT_CHAT_FRAME={AddMessage=function(_,m) CHAT[#CHAT+1]=m end}
SlashCmdList={} UISpecialFrames={} tinsert=table.insert
function InCombatLockdown() return COMBAT end
local function boom() error("valeur secrete manipulee",2) end
SECRETS=setmetatable({},{__mode="k"})
function Secret() local t=setmetatable({},{__eq=boom,__lt=boom,__le=boom,__add=boom,__concat=boom,__index=boom,__tostring=boom}) SECRETS[t]=true return t end
function issecretvalue(v) return type(v)=="table" and SECRETS[v]==true end
local noop=function() end
-- seules les methodes declarees existent : une faute de frappe leve
local function region(kind) local r={kind=kind,shown=true}
  for _,m in ipairs{"SetAllPoints","SetPoint","SetTexture","SetTexCoord","SetTextColor","SetJustifyH","SetWordWrap","SetWidth"} do r[m]=noop end
  if kind=="Texture" then function r:SetColorTexture(a,b,c,d) self.a=d end end
  function r:SetText(t) self.text=t end function r:Show() self.shown=true end function r:Hide() self.shown=false end return r end
local TPL={SecureActionButtonTemplate=true,BackdropTemplate=true,UICheckButtonTemplate=true,UIPanelButtonTemplate=true,UIPanelCloseButton=true,CustomAuraContainerTemplate=true}
function CreateFrame(kind,name,parent,tpl)
  if tpl then assert(TPL[tpl],"modele inconnu "..tpl) end
  if kind=="AuraContainer" then assert(not COMBAT,"creation en combat") if NOAURA then error("Unknown frame type") end end
  local x={kind=kind,parent=parent,shown=true,level=1,attr={},_s={},_e={},hooks={}}
  x.secure = tpl=="SecureActionButtonTemplate"
  local function guard(f) if not COMBAT then return end if f.secure or f.prot then error("ACTION BLOQUEE EN COMBAT",3) end end
  if x.secure then local p=parent while p and p~=UIParent do p.prot=true p=p.parent end end
  for _,m in ipairs{"SetSize","SetHeight","ClearAllPoints","SetAllPoints","SetPoint","SetScale","StartMoving","StopMovingOrSizing","SetFrameLevel","SetWidth"} do x[m]=function(s) guard(s) end end
  function x:SetFrameLevel(l) guard(self) self.level=l end function x:GetFrameLevel() return self.level end
  function x:SetSize(w,h) guard(self) self.w,self.h=w,h end
  function x:SetPoint(...) guard(self) self.pt={...} end
  function x:Show() guard(self) self.shown=true end function x:Hide() guard(self) self.shown=false end function x:IsShown() return self.shown end
  for _,m in ipairs{"SetMovable","EnableMouse","RegisterForDrag","SetClampedToScreen","SetFrameStrata"} do x[m]=noop end
  function x:SetAlpha(a) self.alpha=a end
  function x:GetLeft() return 100 end function x:GetTop() return 200 end
  function x:SetScript(k,f) self._s[k]=f end function x:HookScript(k,f) assert(kind~="AuraButton") self.hooks[k]=f end
  function x:RegisterEvent(e) if e=="COMBAT_LOG_EVENT_UNFILTERED" then error("INTERDIT") end self._e[e]=true end
  function x:CreateTexture() return region("Texture") end function x:CreateFontString() return region("FontString") end
  if tpl=="BackdropTemplate" then x.SetBackdrop=noop end
  if kind=="Button" then function x:SetText(t) self.label=t end function x:RegisterForClicks(c) self.clicks=c end x.SetHighlightTexture=noop
    function x:SetAttribute(k,v) guard(self) self.attr[k]=v end end
  if kind=="CheckButton" then function x:SetChecked(v) self.v=v end function x:GetChecked() return self.v end end
  if kind=="AuraContainer" then CONT[#CONT+1]=x x.updates=0
    function x:SetUnit(u) self.unit=u end function x:SetEnabled(b) assert(type(b)=="boolean") self.enabled=b end
    function x:UpdateAllAuras() self.updates=self.updates+1 end
    function x:SetAuraSlotCandidateFilters(k,c) assert(k=="debuff") self.types=c.includeDispelTypes end
    function x:AddAuraSlot(k,f,o) assert(f=="HARMFUL") self.types=o.candidateFilters.includeDispelTypes
      local b=CreateFrame("Frame") b.SetIcon=function(s,t) assert(t.kind=="Texture") s.icon=t end
      b.SetDurationText=function(s,t) assert(t.kind=="FontString") s.dt=t end b.SetApplicationCount=b.SetDurationText
      b.AddDispelTypeTexture=function(s,t,op) assert(op.customDispelColorMap.Curse) s.border=t end
      self.b=b o.initializeFrame(b) end end
  FRAMES[#FRAMES+1]=x if name then _G[name]=x end return x end
UIParent=CreateFrame("Frame")
Enum={NumericRuleFormatRounding={Up=1},CustomAuraButtonDispelTypeTextureStyle={PreserveAsset=3},SpellBookSpellBank={Pet=1}}
function CreateColor(...) return {...} end
C_StringUtil={CreateNumericRuleFormatter=function() return {SetBreakpoints=noop} end}
C_AddOns={LoadAddOn=noop}
RAID_CLASS_COLORS={DRUID={r=1,g=.5,b=0}}
KNOWN={}
C_SpellBook={IsSpellKnown=function(id,bank) return KNOWN[id]==true and (id<19000 or bank==1) end}
C_Spell={GetSpellInfo=noop,GetSpellName=function(id) return NAMES[id] end,IsSpellInRange=function(s,u) return FAR~=u end}
NAMES={[2782]="Remove Curse",[2893]="Abolish Poison",[8946]="Cure Poison",[4987]="Cleanse",[1152]="Purify",[19736]="Devour Magic"}
CLASS="DRUID" RAID=false UN={player="Tahkos"} SUB={}
function UnitClass(u) return "x",CLASS end function UnitName(u) return UN[u] end function UnitExists(u) return UN[u]~=nil end
function UnitIsDeadOrGhost() return false end function UnitIsConnected() return true end
function IsInRaid() return RAID end function GetRaidRosterInfo(i) return UN["raid"..i],0,SUB[i] end
function Fire(e,...) for _,x in ipairs(FRAMES) do if x._e[e] then x._s.OnEvent(x,e,...) end end end
function Tick() for _,x in ipairs(FRAMES) do if x._s.OnUpdate then x._s.OnUpdate(x,1) end end end
function Btn(u) for _,x in ipairs(FRAMES) do if x.secure and x.attr.unit==u and x.parent.shown then return x end end end
function NShown() local n=0 for _,x in ipairs(FRAMES) do if x.secure and x.attr.unit and x.parent.shown then n=n+1 end end return n end
function Cont(u) for _,c in ipairs(CONT) do if c.unit==u then return c end end end
function T(t) local r={} for k in pairs(t) do r[#r+1]=k end table.sort(r) return table.concat(r,",") end
function MakeRaid(n) RAID=true UN={player="Tahkos"} for i=1,n do UN["raid"..i]="P"..i SUB[i]=math.ceil(i/5) end end
function S(c) SlashCmdList.RINSE(c) end
'''
fails=[]
def ck(n,g,w=True):
    ok=g==w; print(("ok    " if ok else "ECHEC ")+n,"" if ok else f": {g!r} au lieu de {w!r}")
    if not ok: fails.append(n)
def client(pre="",known=(2782,2893,8946)):
    L=LuaRuntime(unpack_returned_tuples=True); L.execute(MOCK)
    for k in known: L.execute(f"KNOWN[{k}]=true")
    L.execute(pre); L.eval("function(s) return assert(loadstring(s,'Rinse')) end")(SRC)("Rinse")
    L.execute("Fire('ADDON_LOADED','Rinse') Fire('PLAYER_LOGIN') Fire('PLAYER_ENTERING_WORLD')"); return L
L=client()
E=L.eval
ck("seul : 1 case",E("NShown()"),1)
ck("clic gauche",E("Btn('player').attr.macrotext1"),"/cancelform [@player,help,nodead,form:1/2/3/4]\n/cast [@player,help,nodead] Remove Curse")
ck("clic droit : Abolish avant Cure",E("Btn('player').attr.macrotext2:match('%] ([^%]]+)$')"),"Abolish Poison")
ck("types du druide",E("T(Cont('player').types)"),"Curse,Poison")
ck("bouton devant le dessin",E("Btn('player').level>Cont('player').level"))
ck("touche sous la souris",E("RinseHover1.attr.macrotext:find('@mouseover',1,true)~=nil and RinseHover1.clicks=='AnyDown' and _G['BINDING_NAME_CLICK RinseHover2:LeftButton']"),"Sous la souris : Abolish Poison")
L.execute("UN.party1='Kael' UN.party2='Milo' Fire('GROUP_ROSTER_UPDATE')"); ck("groupe : 3 cases avec pseudos",(E("NShown()"),E("Btn('party1').parent.w")),(3,120))
L.execute("COMBAT=true UN.party3='Zed' Fire('GROUP_ROSTER_UPDATE') Fire('SPELLS_CHANGED') Fire('UNIT_PET') Tick() FAR='party1' Tick()"); ck("en combat : rien de bloque, rien ne bouge",E("NShown()"),3)
ck("hors portee : pale",E("Cont('party1').parent.alpha"),0.35)
for c in ["","","unlock","lock","test","scale 1.5","skip Milo","skip","reset","debug","zzz"]: L.eval("S")(c)
ck("en combat : toutes les commandes",True)
L.execute("COMBAT=false Fire('PLAYER_REGEN_ENABLED')"); ck("fin de combat : appliquee (Milo ignore, Zed arrive)",(E("NShown()"),E("Btn('party2')==nil"),E("Btn('party3')~=nil")),(3,True,True))
L=client(pre="MakeRaid(40)"); E=L.eval
ck("raid 40 : 40 cases compactes",(E("NShown()"),E("Btn('raid1').parent.w"),E("RinseOctoFrame.w"),E("RinseOctoFrame.h")),(40,22,190,118))
L.execute("RinseOctoDB.raidnames=true Fire('GROUP_ROSTER_UPDATE')"); ck("option pseudos en raid",E("Btn('raid1').parent.w"),120)
L.execute("RinseOctoDB.raidnames=false MakeRaid(20) Fire('GROUP_ROSTER_UPDATE')"); ck("raid 20 : moitie moins large",(E("NShown()"),E("RinseOctoFrame.w")),(20,94))
ck("cadres du jeu coupes pour les absents",E("Cont('raid30').enabled"),False)
L.execute("SUB[3]=8 Fire('GROUP_ROSTER_UPDATE')"); ck("groupe 8 : 5e colonne",E("Btn('raid3').parent.pt[4]"),96)
L.execute("UN.raidpet2='Loup' RinseOctoDB.pets=true Fire('UNIT_PET')"); ck("familiers",E("NShown()"),21)
u=E("Cont('raid1').updates"); L.execute("COMBAT=true Fire('GROUP_ROSTER_UPDATE')"); ck("raid bouge en combat : debuffs relus",E("Cont('raid1').updates")>u)
L=client(); E=L.eval; L.execute("S('test')"); ck("mode test : 40 cases",E("NShown()"),40)
L.execute("Fire('PLAYER_REGEN_DISABLED') COMBAT=true"); ck("un combat coupe le test",E("NShown()"),1)
L=client(pre="CLASS='PALADIN'",known=(4987,1152)); ck("paladin",(L.eval("T(Cont('player').types)"),L.eval("Btn('player').attr.macrotext1"),L.eval("Btn('player').attr.type2")),("Disease,Magic,Poison","/cast [@player,help,nodead] Cleanse",None))
L=client(pre="CLASS='PALADIN'",known=(1152,)); ck("petit paladin : Purify, pas de magie",L.eval("T(Cont('player').types)"),"Disease,Poison")
L=client(pre="CLASS='WARLOCK'",known=(19736,)); ck("demoniste : sort du familier",L.eval("T(Cont('player').types)"),"Magic")
L=client(pre="CLASS='WARRIOR'",known=()); ck("guerrier : fenetre cachee",L.eval("RinseOctoFrame.shown"),False)
L=client(pre="NOAURA=true"); L.execute("S('debug')"); ck("sans cadre du jeu : signale",any("probleme" in str(v) for v in L.eval("CHAT").values()))
L=client(pre="IsInRaid=function() return Secret() end UnitName=function() return Secret() end"); L.execute("Tick() S('skip') S('debug')"); ck("valeurs secretes : aucune erreur",True)
L=client(); L.execute("""S('') for _,x in ipairs(FRAMES) do if x.kind=='CheckButton' then x.v=not x.v x._s.OnClick(x) end end
for _,x in ipairs(FRAMES) do if x.label and x._s.OnClick then x._s.OnClick(x) end end"""); ck("panneau : tout se clique",True)
L=client(); L.execute("S('') local b for _,x in ipairs(FRAMES) do if x.kind=='CheckButton' then b=b or x end end b.v=false b._s.OnClick(b)"); ck("cacher Curse",L.eval("T(Cont('player').types)"),"Poison")
print("ECHECS",fails) if fails else print("TOUT PASSE"); sys.exit(bool(fails))
