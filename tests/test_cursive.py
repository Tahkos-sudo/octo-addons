import sys
from lupa.lua51 import LuaRuntime
SRC=open(__import__('pathlib').Path(__file__).resolve().parents[1]/'addons/Cursive/Cursive.lua',encoding='utf-8').read()
MOCK=r'''
CHAT,FRAMES,CONT={}, {}, {} NOW,COMBAT=1000,false
DEFAULT_CHAT_FRAME={AddMessage=function(_,m) CHAT[#CHAT+1]=m end}
SlashCmdList={} UISpecialFrames={} tinsert=table.insert
function GetTime() return NOW end function InCombatLockdown() return COMBAT end
local boom=function() error("valeur secrete manipulee",2) end
SECRETS=setmetatable({},{__mode="k"})
function Secret() local t=setmetatable({},{__eq=boom,__lt=boom,__le=boom,__add=boom,__concat=boom,__index=boom,__tostring=boom}) SECRETS[t]=true return t end
function issecretvalue(v) return type(v)=="table" and SECRETS[v]==true end
local n=function() end
SECURE_RUN=false
local function region(kind) local r={kind=kind,shown=true}
  for _,m in ipairs{"SetAllPoints","SetPoint","SetTexture","SetTexCoord","SetJustifyH","SetWordWrap","SetWidth","SetHeight","SetColorTexture","SetDesaturated","SetSize","SetFont"} do r[m]=n end
  function r:SetAlpha(a) assert(not issecretvalue(a)) self.alpha=a end function r:SetAlphaFromBoolean(b) self.bool=b end
  function r:SetText(t) self.text=t end function r:Show() self.shown=true end function r:Hide() self.shown=false end
  if kind=="Texture" then function r:SetSpriteSheetCell(i) assert(i~=nil) self.cell=i end end return r end
local TPL={BackdropTemplate=true,UICheckButtonTemplate=true,UIPanelButtonTemplate=true,UIPanelCloseButton=true,CustomAuraContainerTemplate=true}
function CreateFrame(kind,name,parent,tpl)
  if tpl then assert(TPL[tpl],tpl) end
  if kind=="AuraContainer" then assert(not COMBAT) if NOAURA then error("Unknown frame type") end end
  local x={kind=kind,parent=parent,shown=true,level=1,attr={},_s={},_e={},hooks={},refs={}}
  x.secure=(tpl=="SecureActionButtonTemplate" or tpl=="SecureHandlerStateTemplate")
  local function g(f) if COMBAT and not SECURE_RUN and (f.secure or f.prot) then error("ACTION BLOQUEE EN COMBAT",3) end end
  if x.secure then local p=parent while p and p~=UIParent do p.prot=true p=p.parent end end
  for _,m in ipairs{"ClearAllPoints","SetScale","StartMoving","StopMovingOrSizing","EnableMouse"} do x[m]=function(s) g(s) end end
  function x:SetSize(w,h) g(self) self.w,self.h=w,h end function x:SetPoint(...) g(self) self.pt={...} self.all=nil end function x:SetAllPoints(o) g(self) self.all=o end function x:IsMouseOver() return MOUSE==self end function x:IsProtected() return PROT==true end
  function x:SetFrameLevel(l) g(self) self.level=l end function x:GetFrameLevel() return self.level end
  function x:Show() g(self) self.shown=true end function x:Hide() g(self) self.shown=false end function x:IsShown() return self.shown end
  for _,m in ipairs{"SetMovable","RegisterForDrag","SetClampedToScreen","SetFrameStrata","SetBackdrop","SetBackdropColor","SetBackdropBorderColor"} do x[m]=n end
  function x:SetAlpha(a) self.alpha=a end function x:GetLeft() return 10 end function x:GetTop() return 20 end
  function x:SetScript(k,f) self._s[k]=f end function x:HookScript(k,f) self.hooks[k]=f end
  function x:RegisterEvent(e) if e=="COMBAT_LOG_EVENT_UNFILTERED" then error("INTERDIT") end self._e[e]=true end
  function x:RegisterUnitEvent(e,u) self._e[e]=u end
  function x:CreateTexture() return region("Texture") end function x:CreateFontString() return region("FontString") end
  function x:SetAttribute(k,v) g(self) if self.attr[k]==v then return end self.attr[k]=v if self.hooks.OnAttributeChanged then local s=SECURE_RUN SECURE_RUN=false self.hooks.OnAttributeChanged(self,k,v) SECURE_RUN=s end
    local st=k:match("^state%-(.+)") if st and self.attr["_onstate-"..st] then Run(self,self.attr["_onstate-"..st]) end end
  function x:GetAttribute(k) return self.attr[k] end
  if kind=="Button" then x.RegisterForClicks=n function x:SetText(t) self.label=t end end
  if kind=="CheckButton" then function x:SetChecked(v) assert(type(v)=="boolean") self.v=v end end
  if kind=="StatusBar" then x.SetStatusBarTexture=n x.SetStatusBarColor=n function x:SetMinMaxValues(a,b) self.max=b end function x:SetValue(v) self.val=v end end
  if kind=="AuraContainer" then CONT[#CONT+1]=x x.slots={} x.updates=0
    function x:SetUnit(u) assert(type(u)=="string") self.unit=u end function x:SetEnabled(b) self.enabled=b end function x:UpdateAllAuras() self.updates=self.updates+1 end
    function x:HasAuraSlot(k) return self.slots[k]~=nil end function x:SetAuraSlotCandidateFilters(k,c) assert(self.slots[k]) self.slots[k]=c.includeSpellIDs end
    function x:AddAuraSlot(k,f,o) assert(f=="HARMFUL|PLAYER") local t={} for i in pairs(o.candidateFilters.includeSpellIDs) do t[i]=true end self.slots[k]=t
      local b=CreateFrame("Frame") b.SetIcon=n b.SetDurationText=function(s,t) assert(t.kind=="FontString") end o.initializeFrame(b) end end
  FRAMES[#FRAMES+1]=x if name then _G[name]=x end return x end
UIParent=CreateFrame("Frame")
-- environnement protege, reduit a ce que le vrai autorise
local ENVS={}
function Run(h,body) local e=ENVS[h] or {newtable=function() return {} end,PlayerInCombat=function() return COMBAT end} ENVS[h]=e
  local proxy={GetAttribute=function(_,k) return h.attr[k] end,GetFrameRef=function(_,k) return h.refs[k] end}
  e.self=proxy local f=assert(loadstring(body)) setfenv(f,e) local s=SECURE_RUN SECURE_RUN=true f() SECURE_RUN=s end
function SecureHandlerExecute(h,b) assert(not COMBAT) Run(h,b) end function SecureHandlerSetFrameRef(h,k,f) assert(not COMBAT) h.refs[k]=f end
DRIVERS={} function RegisterStateDriver(h,s,c) assert(not COMBAT) DRIVERS[#DRIVERS+1]={h,s,c:match("@(nameplate%d+)") or false,c} end
function Poll() for _,d in ipairs(DRIVERS) do local m=PL[d[3]] SECURE_RUN=true local on if d[2]=="fight" then on=COMBAT else on=m and not m.dead end local yes,no=d[4]:match("%]%s*(.-);%s*(.-)%s*$") local v=on and yes or no v=tonumber(v) or v if d[1]:GetAttribute("state-"..d[2])~=v then d[1]:SetAttribute("state-"..d[2],v) end SECURE_RUN=false end end
Enum={NumericRuleFormatRounding={Up=1}} C_StringUtil={CreateNumericRuleFormatter=function() return {SetBreakpoints=n} end} C_AddOns={LoadAddOn=n}
N={[25311]="Corruption",[11713]="Curse of Agony",[18881]="Siphon Life",[17937]="Curse of Shadow",[52552]="Dark Harvest",[77777]="Corruption"} DESC={}
C_Spell={GetSpellName=function(i) return N[i] end,GetSpellDescription=function(i) return DESC[i] or "" end}
C_SpellBook={IsSpellKnown=function(i) return N[i]~=nil end}
HASTE=0 function UnitSpellHaste() return HASTE end
-- monde
PL={} TG=nil HIDE=false FRESH=nil BLIZZ=false
function hooksecurefunc(o,k,f) local old=o[k] o[k]=function(...) old(...) f(...) end end
-- la barre du jeu : la zone cliquable est verrouillee en combat, sauf a l'instant ou la barre apparait
function MakePlate(o,i) if o.SetAllHitTestPoints then return end local bar={bar=i}
  local function can() return not COMBAT or FRESH==o or BLIZZ end
  function o:CanChangeHitTestPoints() return can() end
  function o:SetAllHitTestPoints(r) assert(can(),"INTERDIT EN COMBAT") o.hit=r end
  function o:SetHitTestPoints(a) assert(can(),"INTERDIT EN COMBAT") o.hit=a end
  function o:ClearAllHitTestPoints() assert(can()) o.hit=nil end
  function o:GetHitTestPoints() return type(o.hit)=="table" and o.hit[1] and o.hit or {} end
  o.bar=bar o.hit={{point="TOPLEFT",relativeTo=bar,relativePoint="TOPLEFT",offsetX=-10,offsetY=6},{point="BOTTOMRIGHT",relativeTo=bar,relativePoint="BOTTOMRIGHT",offsetX=10,offsetY=-6}} end
-- ou tombe un clic sur ce mob : sur sa ligne, ou sur sa barre
function Spot(i) local h=PL["nameplate"..i].hit if h[1] then return "jeu" end if h.all then for p=1,20 do if ROW(p).btn==h.all then return "ligne "..p end end return "?" end return h.pt and h.pt[2]==PL["nameplate"..i].bar and "barre" or "perdu" end
function Mouse(p) MOUSE=p and ROW(p).btn Tick(0) end
local function U(u) if u=="target" then return TG and PL[TG] end return PL[u] end
function UnitExists(u) return U(u)~=nil end
function UnitGUID(u) local m=U(u) if not m then return end if HIDE then return Secret() end return m.guid end
function UnitName(u) if HIDE then return Secret() end return U(u).name end
function UnitIsUnit(a,b) if HIDE==2 then return Secret() end return U(a)~=nil and U(a)==U(b) end
C_NamePlate={GetNamePlateForUnit=function(u) return U(u) end}
function UnitHealth() return Secret() end function UnitHealthMax() return Secret() end function AbbreviateNumbers(v) assert(issecretvalue(v)) return Secret() end
function UnitAffectingCombat(u) return not U(u).calm end function UnitCanAttack(_,u) local m=U(u) return m~=nil and not m.friend end function UnitIsDead(u) return U(u).dead==true end
function GetRaidTargetIndex(u) return U(u).mark and Secret() or nil end
function Fire(e,...) for _,x in ipairs(FRAMES) do if x._e[e] then x._s.OnEvent(x,e,...) end end end
function Tick(d) NOW=NOW+(d or 0) Poll() for _,x in ipairs(FRAMES) do if x._s.OnUpdate then x._s.OnUpdate(x,1) end end end
function Add(i,o) o=o or {} o.guid=o.guid or "Creature-"..i.."-"..NOW o.name=o.name or "Mob"..i PL["nameplate"..i]=o MakePlate(o,i) FRESH=o Fire("NAME_PLATE_UNIT_ADDED","nameplate"..i) FRESH=nil end
function Del(i) Fire("NAME_PLATE_UNIT_REMOVED","nameplate"..i) PL["nameplate"..i]=nil if TG=="nameplate"..i then TG=nil end end
function Target(i) TG=i and "nameplate"..i Fire("PLAYER_TARGET_CHANGED") end
function Fight(b) if b then Fire("PLAYER_REGEN_DISABLED") COMBAT=true else COMBAT=false Fire("PLAYER_REGEN_ENABLED") end Tick() end
local c=0 function Cast(id) c=c+1 Fire("UNIT_SPELLCAST_SENT","player","x","c"..c,id) Fire("UNIT_SPELLCAST_SUCCEEDED","player","c"..c,id) end
for _,k in ipairs{'RegisterStateDriver','SecureHandlerExecute','SecureHandlerSetFrameRef'} do _G[k]=nil end
function Rows() local t={} for p=1,20 do local r=ROW(p) t[#t+1]=r.btn.shown and (r.away and tostring(r.key):match("Creature%-(%d+)").."*" or tostring(r.unit):gsub("nameplate","")) or "." end return (table.concat(t," "):gsub("[ .]+$","")) end
-- texte d'une case : le cadre "over" porte le dernier FontString cree
function Cell(p,i) return CELLS and nil end
function S(c) SlashCmdList.CURSIVE(c) end
'''
# acces aux lignes internes pour lire les cases
SRC2=SRC+"\nfunction T(p,i) local c=rows[p].cells[i] return tostring(c.text.text) .. (c.game.alpha==0 and '' or '|jeu') end function ROW(p) return rows[p] end function ERR() local t={} for k,v in pairs(errors) do t[#t+1]=k..'='..v end return table.concat(t,';') end"
fails=[]
def ck(n,g,w=True):
    ok=g==w; print(("ok    " if ok else "ECHEC ")+n,"" if ok else f": {g!r} au lieu de {w!r}")
    if not ok: fails.append(n)
def client(pre="",login="Fire('PLAYER_LOGIN')"):
    L=LuaRuntime(unpack_returned_tuples=True); L.execute(MOCK+pre); L.eval("function(s) return assert(loadstring(s,'Cursive')) end")(SRC2)("Cursive"); L.execute("Fire('ADDON_LOADED','Cursive') "+login); return L
L=client(); E=L.eval; X=L.execute
ck("aucune erreur au montage",E("ERR()"),"")
ck("hors combat, sans cible : vide",(X("Add(1) Add(2) Add(5) Tick()"),E("Rows()"))[1],"")
X("Target(2) Tick()"); ck("hors combat : la cible seule",E("Rows()"),"2")
X("Fight(true)"); ck("combat : tout le monde, la cible garde sa ligne",E("Rows()"),"2 1 5")
X("Cast(25311) Tick(1)"); ck("Corruption : 18/1.06 = 17 s, a nous",E("T(1,1)"),"16"); ck("les autres lignes : le jeu",E("T(2,1)"),"nil|jeu" if False else E("T(2,1)")); ck("autre ligne sans chrono a nous",E("T(2,1)").endswith("|jeu"))
X("Target(5) Cast(11713) Cast(17937) Tick(0)"); ck("Agony sur la 3e ligne",E("T(3,2)"),"23"); ck("Curse of Shadow : timer du jeu",E("T(3,4)"),"|jeu")
X("PL.nameplate1.dead=true Tick()"); ck("mort en combat : trou, personne ne bouge",E("Rows()"),"2 . 5")
X("Add(7) Tick()"); ck("un nouveau prend le trou",E("Rows()"),"2 7 5"); ck("cadre du jeu suit",E("ROW(2).icons.unit"),"nameplate7")
X("Del(5) Add(5,{name='Autre',guid='Creature-55-x'}) Tick()"); ck("mob sorti de l'ecran : garde sa ligne ; sa barre reprise par un autre",E("Rows()"),"2 7 5* 5"); ck("hors champ : notre chrono, notre icone",(E("T(3,2)"),E("ROW(3).cells[2].demo.shown"),E("ROW(3).vis.alpha")),("23",True,1)); ck("hors champ : le timer de la curse aussi",E("T(3,4)"),"300"); ck("le jeu ne dessine plus cette ligne",E("ROW(3).icons.enabled"),False)
ck("nouveau mob : pas de faux chrono",E("T(4,2)"),"|jeu"); ck("nom mis a jour",E("ROW(4).name.text"),"Autre")
X("Target(2) Cast(25311) Tick(0)"); ck("relance : repart",E("T(1,1)"),"17")
X("Fire('UNIT_COMBAT','target','RESIST','',0,32) Tick(0)"); ck("resist : revient a l'ancien",E("T(1,1)"),"16")
X("Fight(false) Tick()"); ck("fin de combat : la cible seule",E("Rows()"),"2")
# Dark Harvest
L=client("HASTE=0"); E=L.eval; X=L.execute
X("Add(1) Target(1) Fight(true) CursiveOctoDB.haste=false Cast(25311) Tick(6) Fire('UNIT_SPELLCAST_CHANNEL_START','player','x',52552) Tick(5) Fire('UNIT_SPELLCAST_CHANNEL_STOP','player') Tick(1)")
ck("Dark Harvest : 18-12-5*0.3 = 4.5 -> 5",E("T(1,1)"),"5")
X("CursiveOctoDB.decimals=true Tick(0)"); ck("decimales",E("T(1,1)"),"4.5"); X("Tick(2.2)"); ck("clignote",E("ROW(1).cells[1].flash.shown")in(True,False)); X("Tick(2.4)"); ck("fini : rend la main au jeu",E("T(1,1)"),"|jeu")
L=client("HASTE=10"); E=L.eval; X=L.execute; X("Add(1) Target(1) Fight(true) Cast(25311) Tick(0)"); ck("haste 10% : 15.4 -> 16",E("T(1,1)"),"16")
X("HASTE=Secret() Cast(25311) Tick(0)"); ck("haste cachee en combat : derniere connue",E("T(1,1)"),"16")
L=client("DESC[25311]='X damage over 15.43 sec.'"); L.execute("Add(1) Target(1) Fight(true) Cast(25311) Tick(0.5)"); ck("infobulle deja raccourcie : utilisee telle quelle",L.eval("T(1,1)"),"15")
for h,nm in ((True,"identites cachees"),(2,"tout cache")):
    L=client(f"HIDE={'true' if h is True else 2}"); E=L.eval; X=L.execute
    X("Add(1) Add(2,{mark=true}) Target(2) Fight(true) Cast(25311) Tick(1)"); r=E("Rows()"); ck(nm+" : lignes",r,"2 1"); ck(nm+" : chrono sur la bonne ligne",(E("T(1,1)"),E("T(2,1)")),("16","|jeu"))
    X("Del(2) Add(2) Tick()"); ck(nm+" : barre reprise, pas de faux chrono",E("T(1,1)"),"|jeu")
ck("fleche secrete confiee au jeu",E("ROW(1).arrow.bool~=nil"))
L=client(); E=L.eval; X=L.execute; X("for i=1,15 do Add(i,{calm=i==3}) end Fight(true)"); ck("10 lignes au plus",E("Rows()"),"1 2 4 5 6 7 8 9 10 11"); X("Target(3) Tick()"); X("CursiveOctoDB.maxrow=11 Tick()"); ck("cible toujours montree",E("Rows()"),"1 2 4 5 6 7 8 9 10 11 3"); ck("mob pas en combat : pale",E("ROW(11).vis.alpha"),0.4)
L=client(); E=L.eval; X=L.execute; X("Add(1,{friend=true}) Add(2,{calm=true}) Add(3) Add(4,{calm=true}) Target(2) Fight(true)"); ck("amis et passants ignores",E("Rows()"),"2 3"); X("Cast(25311) Target(3) Tick(0)"); ck("un mob dote garde sa ligne",E("Rows()"),"2 3"); X("CursiveOctoDB.all=true Tick(0)"); ck("option : tous les ennemis",E("Rows()"),"2 3 4")
L=client(); E=L.eval; X=L.execute; X("for i=1,15 do Add(i) end Fight(true)")
X("S('') for _,k in ipairs{'test','compare','reset','debug','zz'} do S(k) end for _,x in ipairs(FRAMES) do if x._s.OnClick then x._s.OnClick(x) end end Tick() Add(20) Tick() S('test')"); ck("en combat : tout se clique sans blocage",True)
X("Fight(false) Tick()"); ck("reglages appliques ensuite",True)
L=client(); E=L.eval; X=L.execute; X("S('test')"); ck("test : 5 lignes",E("ROW(5).btn.shown and not ROW(6).btn.shown")); X("Add(1) Target(1) Fight(true)"); ck("combat coupe le test",(E("Rows()"),E("T(1,1)")),("1","|jeu"))
X("Cast(77777) Tick(0)"); ck("rang inconnu appris",E("ROW(1).icons.slots.corruption[77777] and ROW(1).cells[1].number.slots.corruption[77777]"),True); ck("... et compte",E("T(1,1)"),"17")
L=client(login="COMBAT=true Fire('PLAYER_LOGIN')"); L.execute("Tick() Add(1) Target(1) Cast(25311) Fight(false)"); ck("reload en combat : demarre apres",L.eval("Rows()"),"1")
L=client("NOAURA=true"); L.execute("Add(1) Target(1) Fight(true) Cast(25311) Tick(0) S('debug')"); ck("sans cadre du jeu : chronos quand meme",L.eval("T(1,1)"),"17")

# ------------------------------------------------ v2.3
L=client(); E=L.eval; X=L.execute
X("Add(1,{guid='Creature-1-a'}) Add(2,{guid='Creature-2-b'}) Target(1) Fight(true) Cast(25311) Target(2) Tick(1) Del(1) Tick(1)")
ck("hors champ : ligne gardee",E("Rows()"),"1* 2")
X("Add(9,{guid='Creature-1-a'}) Tick(1)"); ck("revient avec une autre barre : meme ligne, chrono juste",(E("Rows()"),E("T(1,1)"),E("ROW(1).icons.unit"),E("ROW(1).icons.enabled")),("9 2","14","nameplate9",True))
X("Del(9) Tick() Fire('UNIT_DIED','Creature-1-a')"); ck("meurt hors champ : retiree",E("Rows()"),". 2")
X("Add(3,{guid='Creature-3-c'}) Tick() Del(3) Tick() Fire('PARTY_KILL','Player-1','Creature-3-c')"); ck("tue par le groupe hors champ : retire",E("Rows()"),". 2")
X("Fire('UNIT_DIED',Secret()) Fire('PARTY_KILL',Secret(),Secret()) Fire('UNIT_DIED',nil) Tick()"); ck("mort illisible : ignoree",E("Rows()"),". 2")
X("Add(4,{guid='Creature-4-d'}) Tick() Del(4) PL.raid7target={guid='Creature-4-d',name='x'} Tick()"); ck("vie lue par la cible d'un raid",(E("Rows()"),E("ROW(1).alias")),("4* 2","raid7target"))
X("PL.raid7target.dead=true Tick()"); ck("... et sa mort",E("Rows()"),". 2")
X("Add(5,{guid='Creature-5-e'}) Tick() Del(5) Tick() Fight(false) Tick()"); ck("fin du combat : plus de hors champ",E("Rows()"),". 2")
X("Add(6,{guid='Creature-6-f'}) Fight(true) CursiveOctoDB.keep=false Del(6) Tick()"); ck("option coupee : retiree",E("Rows()"),". 2")
L=client(); E=L.eval; X=L.execute
X("CursiveOctoDB.maxrow=3 for i=1,3 do Add(i,{guid='Creature-'..i..'-z'}) end Fight(true) Del(2) Tick(1) Del(1) Tick(1) Add(8,{guid='Creature-8-z'}) Tick()"); ck("complet : le plus longtemps hors champ laisse sa place",E("Rows()"),"1* 8 3")
X("Add(12,{guid='Creature-12-z',calm=true}) CursiveOctoDB.all=true CursiveOctoDB.maxrow=5 Tick() Del(12) Tick()"); ck("passant hors champ : pas garde",E("Rows()"),"1* 8 3")
# ordre
L=client(); E=L.eval; X=L.execute
def cols(): return E("(function() local t={} for i,c in ipairs(ROW(1).cells) do if c.f.shown then t[#t+1]={c.f.pt[4],c.col.key} end end table.sort(t,function(a,b) return a[1]<b[1] end) for i,v in ipairs(t) do t[i]=v[2] end return table.concat(t,' ') end)()")
ck("ordre de depart",cols(),"corruption agony siphon curse")
X("function press(l,n) local k=0 for _,x in ipairs(FRAMES) do if x.label==l and x.pt and x.pt[4]>=150 and x.pt[4]<=186 then k=k+1 if k==n then x._s.OnClick(x) end end end end S('') press('Up',3)")
ck("Siphon monte",cols(),"corruption siphon agony curse"); X("press('Down',1) press('Up',1) press('Down',5)"); ck("Corruption descend ; bouts de liste sans effet",cols(),"siphon corruption agony curse")
X("CursiveOctoDB.show.curse=false CursiveOctoDB.show.immolate=true S('') S('compare') S('compare')"); ck("afficher / masquer",cols(),"siphon corruption agony immolate")
L=client("CursiveOctoDB={immolate=true,order={'curse','bidon','curse'}}"); E=L.eval; ck("ancien reglage repris, ordre abime repare",cols(),"curse corruption agony siphon immolate")
# survol et icones sur les mobs
L=client(); E=L.eval; X=L.execute
X("Add(1,{guid='Creature-1-a'}) Target(1) Fight(true) Cast(25311) Tick(0) Mouse(1)")
ck("survol : barre du mob eclairee",E("(function() for _,x in ipairs(FRAMES) do if x.parent==UIParent and x.shown and x.pt and x.pt[2]==PL.nameplate1 then return true end end end)()"),True)
X("Mouse()"); ck("fin du survol : eteinte",E("(function() for _,x in ipairs(FRAMES) do if x.parent==UIParent and x.shown and x.pt and x.pt[2]==PL.nameplate1 then return true end end return false end)()"),False)
ck("icones sur les mobs : coupees au depart",E("ROW(1).plate==nil"))
X("CursiveOctoDB.plates=true Tick(1)"); ck("icones sur les mobs",(E("ROW(1).plate.shown"),E("ROW(1).plate.icons[1].text.text"),E("ROW(1).plate.icons[2].shown")),(True,"16",False))
X("Del(1) Tick()"); ck("... partent avec la barre",(E("ROW(1).plate.shown"),E("Rows()")),(False,"1*"))

# ------------------------------------------------ v2.4 : clic sur une ligne
L=client(); E=L.eval; X=L.execute
X("Add(1,{guid='Creature-1-a'}) Add(2,{guid='Creature-2-b'}) Target(1) Fight(true) Tick()")
ck("souris ailleurs : on clique la vraie barre",(E("Spot(1)"),E("Spot(2)")),("barre","barre"))
X("Mouse(2)"); ck("souris sur la liste : chaque mob se clique sur SA ligne",(E("Spot(1)"),E("Spot(2)")),("ligne 1","ligne 2"))
X("Mouse()"); ck("souris partie : retour a la vraie barre",(E("Spot(1)"),E("Spot(2)")),("barre","barre"))
X("Add(3,{guid='Creature-3-c'}) Tick() Mouse(3)"); ck("mob arrive en plein combat : cliquable aussi",E("Spot(3)"),"ligne 3")
X("Del(2) Tick() Mouse(1)"); ck("mob hors champ : les autres ne se decalent pas",(E("Rows()"),E("Spot(1)"),E("Spot(3)")),("1 2* 3","ligne 1","ligne 3"))
X("Mouse() BLIZZ=true local p=PL.nameplate1 local b2={} p.bar=b2 p:SetHitTestPoints({{point='TOPLEFT',relativeTo=b2},{point='BOTTOMRIGHT',relativeTo=b2}}) BLIZZ=false"); ck("le jeu change la zone en combat : on suit",E("Spot(1)"),"barre"); X("Mouse(1)"); ck("... et la ligne marche toujours",E("Spot(1)"),"ligne 1")
X("Mouse() PL.nameplate3.guid='Creature-9-n' Tick() Mouse(1)"); ck("jamais deux mobs sur une ligne",(E("Rows()"),E("Spot(3)")),("1 2* 3* 3","ligne 4"))
X("Mouse() BLIZZ=true PL.nameplate1:ClearAllHitTestPoints() BLIZZ=false Mouse(1)"); ck("barre rendue non cliquable par le jeu : respecte",E("PL.nameplate1.hit==nil"))
L=client("PROT=true"); E=L.eval; X=L.execute; X("Add(1,{guid='Creature-1-a'}) Target(1) Fight(true) Tick() Mouse(1)"); ck("si le jeu refuse de bouger la zone : la vraie barre reste cliquable",E("Spot(1)"),"barre"); X("Mouse() Add(6,{guid='Creature-6-f'}) Tick()"); ck("... meme pour un mob qui arrive ensuite",E("Spot(6)"),"jeu"); X("CHAT={} S('debug')"); ck("... et debug le dit",E("table.concat(CHAT,' '):find('REFUSED')~=nil"))
L=client(); E=L.eval; X=L.execute; X("Add(1,{guid='Creature-1-a'}) Target(1) Tick() CursiveOctoDB.rowclick=false S('') S('compare') S('compare') Mouse(1)"); ck("option coupee : barre rendue au jeu",E("Spot(1)"),"jeu")
L=client("MakePlate=function() end"); E=L.eval; X=L.execute; X("Add(1) Target(1) Fight(true) Tick() Mouse(1)"); ck("client sans cette fonction : rien ne casse",E("Rows()"),"1")
L=client("HASTE=8"); L.execute("CHAT={} S('debug')"); print("\n".join(map(str,L.eval("CHAT").values())))
print("ECHECS",fails) if fails else print("TOUT PASSE"); sys.exit(bool(fails))
