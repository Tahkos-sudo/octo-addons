#!/usr/bin/env python3
"""Stockost hors du jeu, contre un faux client calque sur le releve de la sonde :
C_Container renvoyant des tables, C_Item.GetItemInfo a 18 valeurs, et
ContainerFrameItemButtonTemplate utilisable."""
import sys
from lupa.lua51 import LuaRuntime

B = str(__import__('pathlib').Path(__file__).resolve().parents[1] / 'addons/Stockost') + '/'
fails = []
lua = LuaRuntime(unpack_returned_tuples=True)

MOCK = r'''
CHAT, FRAMES, DRESSED, HEADERS = {}, {}, {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function(self, m) table.insert(CHAT, m) end }
SlashCmdList = {}
function hooksecurefunc() end
-- Fenetre de sacs du client, pour eprouver le remplacement.
GetAddOnMetadata = function() return "0.2.0" end
function InCombatLockdown() return false end
function UnitClass() return "Warlock", "WARLOCK" end
WHO = "Mainchar"
function UnitName() return WHO end
function GetRealmName() return "Octo" end
date = os.date
function UnitLevel() return 60 end
NUM_BAG_SLOTS = 4
BACKPACK_CONTAINER = 0
KEYRING_CONTAINER = -1
Enum = { BagIndex = { ReagentBag = 5 } }

local function mktex()
  local t = {}
  local function n() end
  for _, m in ipairs({"SetVertexColor","SetAllPoints","SetSize",
    "SetWidth","SetHeight","SetJustifyH","SetTextColor","ClearAllPoints",
    "SetFontObject","SetTexCoord","SetWordWrap"}) do t[m] = n end
  function t:SetTexture(f) self.file = f end
  function t:SetText(s) self.text = s
    if s and s:find("cffffd100") then
      HEADERS[#HEADERS+1] = { text = s, y = self._y or 0 }
    end
  end
  function t:SetPoint(_, _, _, x, y) self._x, self._y = x, y end
  function t:GetText() return self.text end
  function t:SetDesaturated(d) self.desat = d end
  function t:Show() self.shown = true end
  function t:Hide() self.shown = false end
  function t:SetBlendMode() end
  return t
end

function CreateFrame(kind, name, parent, tpl)
  if tpl and tpl ~= "ContainerFrameItemButtonTemplate"
     and tpl ~= "UIPanelScrollFrameTemplate" then
    error("modele refuse : " .. tostring(tpl))
  end
  local f = { _s = {}, _e = {}, _shown = false, _id = 0, _tpl = tpl, _name = name }
  local function n() end
  for _, m in ipairs({"SetSize","SetPoint","SetAllPoints","EnableMouse","ClearAllPoints",
    "SetMovable","RegisterForDrag","SetClampedToScreen","SetFrameStrata","SetWidth",
    "SetHeight","StartMoving","StopMovingOrSizing","SetAutoFocus","SetFontObject",
    "SetTextInsets","ClearFocus","SetScrollChild","RegisterEvent","SetScrollChild"}) do f[m] = n end
  function f:SetScale(v) self._scale = v end
  function f:SetPoint(_, _, _, x, y) self._x, self._y = x, y end
  function f:SetHeight(h) self._h = h end
  function f:GetHeight() return 768 end
  function f:GetLeft() return 100 end
  function f:GetTop() return 700 end
  function f:Show() self._shown = true if self._s.OnShow then self._s.OnShow(self) end end
  function f:Hide() self._shown = false end
  function f:IsShown() return self._shown end
  function f:SetID(i) self._id = i end
  function f:GetID() return self._id end
  function f:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
  function f:SetScript(s, fn) self._s[s] = fn end
  function f:GetScript(s) return self._s[s] end
  function f:RegisterEvent(e) self._e[e] = true end
  function f:GetName() return self._name end
  function f:CreateTexture() local t = mktex() self._made = (self._made or 0) + 1 return t end
  function f:CreateFontString() local t = mktex() FS = FS or {} FS[#FS+1] = t return t end
  function f:SetText(s) self._text = s end
  function f:GetText() return self._text or "" end
  table.insert(FRAMES, f)
  if tpl == "ContainerFrameItemButtonTemplate" then
    f.BattlepayItemTexture, f.NewItemTexture = mktex(), mktex()
    f.BattlepayItemTexture.shown = true
    function f:HookScript(sc, fn) self._s["hook_" .. sc] = fn end
  end
  if name then _G[name] = f end   -- le vrai jeu publie la frame sous son nom
  return f
end
UIParent = CreateFrame()
CHILDREN = {}
function UIParent:GetChildren() return unpack(CHILDREN) end
NOW = 0
function GetTime() return NOW end
function time() return 1766000000 end
function GetMoney() return 1234567 end
-- Volontairement absent : le repli maison doit prendre le relais.

-- Une fenetre de sacs au nom QUE JE N'AI PAS DEVINE : c'est tout l'interet.
MysteryBag = CreateFrame("Frame", "OctoCombinedBackpackThing", UIParent)
function MysteryBag:GetName() return "OctoCombinedBackpackThing" end
function MysteryBag:HookScript(script, fn) self._s["hook_" .. script] = fn end
table.insert(CHILDREN, MysteryBag)

ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
function ContainerFrameCombinedBags:HookScript(script, fn) self._s["hook_" .. script] = fn end

-- Les aides de Blizzard plantent sur ce client (ItemButtonTemplate.lua:28,
-- "attempt to index local 'countString'"). Si l'addon les appelle encore,
-- le test doit le dire.
HELPER_CALLS = 0
function SetItemButtonTexture() HELPER_CALLS = HELPER_CALLS + 1 error("countString nil") end
function SetItemButtonCount() HELPER_CALLS = HELPER_CALLS + 1 error("countString nil") end
function SetItemButtonQuality() HELPER_CALLS = HELPER_CALLS + 1 error("countString nil") end
function SetItemButtonDesaturated() HELPER_CALLS = HELPER_CALLS + 1 error("countString nil") end

-- ---- l'inventaire simule -------------------------------------------------
-- { itemID, nom, qualite, type, sous-type, equipLoc, classID, pile }
DB = {
  [6948]  = { "Hearthstone",        1, "Miscellaneous", "Junk",            "INVTYPE_NON_EQUIP_IGNORE", 15 },
  [2770]  = { "Copper Ore",         1, "Trade Goods",   "Metal & Stone",   "",  7 },
  [858]   = { "Lesser Healing Potion", 1, "Consumable", "Consumable",      "",  0 },
  [4496]  = { "Small Brown Pouch",  1, "Container",     "Bag",             "", 1 },
  [2901]  = { "Mining Pick",        1, "Weapon",        "Miscellaneous",   "INVTYPE_WEAPONMAINHAND", 2 },
  [1179]  = { "Ice Cold Milk",      1, "Consumable",    "Consumable",      "",  0 },
  [3371]  = { "Empty Vial",         1, "Trade Goods",   "Trade Goods",     "",  7 },
  [2589]  = { "Linen Cloth",        1, "Trade Goods",   "Cloth",           "",  7 },
  [7005]  = { "Skinning Knife",     1, "Weapon",        "Miscellaneous",   "INVTYPE_WEAPONMAINHAND", 2 },
  [1210]  = { "Shadowgem",          2, "Trade Goods",   "Metal & Stone",   "",  7 },
  [2447]  = { "Peacebloom",         1, "Trade Goods",   "Herb",            "",  7 },
  [5571]  = { "Small Black Pouch",  0, "Container",     "Bag",             "",  1 },
  [16207] = { "Runed Arcanite Rod", 1, "Trade Goods",   "Trade Goods",     "",  7 },
  [12345] = { "Battered Mail Boots",0, "Armor",         "Mail",            "INVTYPE_FEET", 4 },
  [50000] = { "Quest Widget",       1, "Quest",         "Quest",           "",  12 },
  [5255]  = { "Hollow Vendor Key",   1, "Key",           "Key",             "",  13 },
}

BAGS = {
  [0] = { 6948, 2770, 858, 4496, 2901, 1179, 3371, 2589, nil, nil, nil, nil, nil, nil, nil, nil },
  [1] = { 7005, 1210, 2447, 5571, 16207, 12345, 50000, 5255, nil, nil, nil, nil, nil, nil },
  [2] = {}, [3] = {}, [4] = {},
}
local SIZES = { [0]=16, [1]=14, [2]=14, [3]=14, [4]=14, [-1]=32 }
BAGS[-1] = {}
BANK_OPEN = false
-- La banque de ce client : deux conteneurs a des numeros qu'on ne devine pas.
local BANKSIZES = { [-3]=28, [11]=16 }
BAGS[-3] = { 2589, 1210 }
BAGS[11] = { 2447 }

C_Container = {
  GetContainerNumSlots = function(bag)
    if SIZES[bag] then return SIZES[bag] end
    if BANK_OPEN and BANKSIZES[bag] then return BANKSIZES[bag] end
    return 0
  end,
  GetContainerItemInfo = function(bag, slot)
    local id = BAGS[bag] and BAGS[bag][slot]
    if not id then return nil end
    local d = DB[id]
    return { itemID = id, itemName = d[1], quality = d[2], stackCount = 1,
             hyperlink = "|Hitem:" .. id .. "|h[" .. d[1] .. "]|h",
             iconFileID = 100000 + id, isLocked = false, isBound = false,
             hasLoot = false, hasNoValue = (d[2] == 0), isReadable = false,
             isFiltered = false }
  end,
  GetContainerItemQuestInfo = function(bag, slot)
    local id = BAGS[bag] and BAGS[bag][slot]
    if id == 50000 then return { isQuestItem = true, isActive = true, questID = 42 } end
    -- 6948 fait office de lettre qui DEMARRE une quete : questID sans quete active
    if id == 6948 then return { isQuestItem = false, isActive = false, questID = 99 } end
    return { isQuestItem = false, isActive = false }
  end,
}
C_Item = {
  GetItemInfo = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)")) or tonumber(link)
    local d = DB[id]
    if not d then return nil end
    return d[1], "link", d[2], 10, 1, d[4] and d[3] or d[3], d[4], 20, d[5],
           100000 + id, 100, d[6], 0, 1, 0, 0, false, false
  end,
}
C_NewItems = { IsNewItem = function() return false end }
C_TooltipInfo = { GetBagItem = function(bag, slot)
  local id = BAGS[bag] and BAGS[bag][slot]
  if id == 1179 then
    return { lines = { { leftText = "Ice Cold Milk" },
                       { leftText = "Must remain seated while drinking" } } }
  end
  return { lines = { { leftText = DB[id] and DB[id][1] or "" } } }
end }
'''
lua.execute(MOCK)


mk = lua.eval("function(s, n) return assert(loadstring(s, n)) end")
ns = lua.eval("{}")
print("Chargement (ordre du .toc)")
toc = open(B + 'Stockost.toc', encoding='utf-8').read()
for rel in [l.strip() for l in toc.splitlines()
            if l.strip().lower().endswith('.lua') and not l.strip().startswith('#')]:
    try:
        mk(open(B + rel, encoding='utf-8').read(), "@" + rel)("Stockost", ns)
        print(f"  OK   {rel}")
    except Exception as e:
        print(f"  ECHEC {rel}: {e}")
        sys.exit(1)

ev = lua.eval("""(function()
  for _, f in ipairs(FRAMES) do if f._e and f._e["ADDON_LOADED"] then return f end end
end)()""")
lua.eval("function(f) f._s.OnEvent(f, 'ADDON_LOADED', 'Stockost') end")(ev)
lua.eval("function(f) f._s.OnEvent(f, 'PLAYER_LOGIN') end")(ev)

print("\nBalayage des sacs")
n = int(lua.eval("function(ns) ns.Scan() return #ns.items end")(ns))
free = int(lua.eval("function(ns) return ns.freeSlots end")(ns))
total = int(lua.eval("function(ns) return ns.totalSlots end")(ns))
print(f"  {n} objets, {free}/{total} cases libres")
# showEmpty est vrai par defaut, comme dans l'original : 15 objets + 57 vides.
if n != 17: fails.append(f"{n} enregistrements, 17 attendus (16 objets + 1 case vide groupee)")
if total != 72: fails.append(f"{total} cases, 72 attendues (16+14*4)")

print("\nCategorisation")
rows = lua.eval(r'''function(ns)
  local out = {}
  for _, s in ipairs(ns.Group(nil)) do
    local names = {}
    for _, it in ipairs(s.items) do names[#names+1] = it.name end
    out[#out+1] = { cat = s.category.name, n = #s.items, items = table.concat(names, ", ") }
  end
  return out
end''')(ns)
for i in range(1, len(rows) + 1):
    r = rows[i]
    print(f"  {str(r['cat']):<34} {int(r['n'])}  {r['items']}")
if len(rows) < 4: fails.append(f"{len(rows)} sections seulement")

print("\nRegles en echec")
errs = lua.eval(r'''function(ns)
  local out = {}
  for rule, err in pairs(ns.ruleErrors) do out[#out+1] = rule .. " -> " .. err end
  return out
end''')(ns)
ne = len(list(errs.values())) if errs else 0
if ne == 0:
    print("  aucune")
else:
    for v in errs.values(): print("  " + str(v))
    fails.append(f"{ne} regle(s) en echec")

print("\nOuverture de la fenetre")
lua.eval("function(ns) ns.Toggle() end")(ns)
shown = lua.eval("function() return StockostFrame and StockostFrame:IsShown() end")()
print(f"  fenetre ouverte : {shown}")
if not shown: fails.append("la fenetre ne s'ouvre pas")

btn = lua.eval(r'''function()
  local n, dressed = 0, 0
  for _, f in ipairs(FRAMES) do
    if f._tpl == "ContainerFrameItemButtonTemplate" then
      n = n + 1
      -- habille = on lui a pose notre propre icone et notre propre compteur
      if f.icon and f.icon.file ~= nil and f.Count then dressed = dressed + 1 end
    end
  end
  return n, dressed
end''')()
nb, nd = int(btn[0]), int(btn[1])
print(f"  boutons d'objets crees : {nb}, habilles : {nd}")
helpers = int(lua.eval("HELPER_CALLS"))
derr = int(lua.eval("function(ns) return ns.dressErrors and #ns.dressErrors or 0 end")(ns))
print(f"  appels aux aides de Blizzard : {helpers} (doit etre 0)")
print(f"  erreurs d'affichage : {derr} (doit etre 0)")
if helpers != 0: fails.append("l'addon appelle encore les aides de Blizzard")
if derr != 0:    fails.append(f"{derr} erreur(s) d'affichage")
if nb != 104: fails.append(f"{nb} boutons crees, 104 attendus")
if nd != 16: fails.append(f"{nd} boutons avec icone, 16 attendus (les vides restent nus)")

parents = lua.eval(r'''function()
  local bad = 0
  for _, f in ipairs(FRAMES) do
    if f._tpl == "ContainerFrameItemButtonTemplate" then
      local nm = tostring(f._name)
      if not nm:match("^StockostItem") then bad = bad + 1 end
    end
  end
  return bad
end''')()
print(f"  boutons mal nommes : {int(parents)}")
if int(parents) != 0: fails.append("des boutons n'ont pas de nom exploitable")

print("\nRecherche 'cloth'")
found = lua.eval(r'''function(ns)
  local total = 0
  for _, s in ipairs(ns.Group("cloth")) do total = total + #s.items end
  return total
end''')(ns)
print(f"  {int(found)} objet(s)")
if int(found) < 1: fails.append("la recherche ne trouve rien")

print("\nBanque : decouverte, cache, consultation hors ligne")
bank = lua.eval(r'''function(ns)
  BANK_OPEN = true
  local found = ns.DiscoverBank()
  local cached = ns.CacheBank()
  ns.bankLive = true
  ns.SetView("bank")
  local liveCount = #ns.Scan()
  -- on quitte le banquier
  BANK_OPEN = false
  ns.bankLive = false
  local offline = #ns.Scan()
  ns.SetView("bags")
  return table.concat(found, ","), cached, liveCount, offline
end''')(ns)
bb, cached, live, offline = str(bank[0]), int(bank[1]), int(bank[2]), int(bank[3])
print(f"  conteneurs decouverts : {bb}")
print(f"  objets mis en cache : {cached}")
print(f"  lus banque ouverte : {live} | consultes banque fermee : {offline}")
if "-3" not in bb or "11" not in bb: fails.append(f"decouverte de la banque incomplete : {bb}")
if cached != 3:   fails.append(f"{cached} objets caches, 3 attendus")
if offline != 3:  fails.append(f"{offline} objets hors ligne, 3 attendus")

print("\nVue Cles : une cle rangee dans un sac ordinaire")
kr = lua.eval(r'''function(ns)
  ns.SetView("keyring")
  local items = ns.Scan()
  local keys, empties = {}, 0
  for _, r in ipairs(items) do
    if r.empty then empties = empties + 1 else keys[#keys+1] = r.name end
  end
  ns.SetView("bags")
  return table.concat(keys, ", "), empties, #ns.BagList()
end''')(ns)
keys, empties, nbags = str(kr[0]), int(kr[1]), int(kr[2])
print(f"  cles trouvees : {keys or '(aucune)'}")
print(f"  cases de porte-cles : {empties}")
if "Hollow Vendor Key" not in keys:
    fails.append("la cle rangee dans un sac n'apparait pas dans la vue Cles")

print("\nArgent sans GetCoinTextureString")
money = str(lua.eval("function(ns) return ns.MoneyText() end")(ns))
print(f"  {money}")
if "GoldIcon" not in money: fails.append("le repli d'affichage de l'argent ne marche pas")

print("\nClic sur un sac : ouvre PUIS ferme")
tog = lua.eval(r'''function(ns)
  -- celle-ci est accrochee des le chargement, par son nom connu
  local f = ContainerFrameCombinedBags
  if not ns.IsShown() then ns.Toggle() end   -- on part fenetre ouverte
  -- le joueur reclique sur son sac : le jeu reouvre la sienne
  f._shown = true
  if f._s.hook_OnShow then f._s.hook_OnShow(f) end
  ns.ConsumeWantOpen()
  local afterFirst = ns.IsShown()
  -- et encore une fois
  f._shown = true
  if f._s.hook_OnShow then f._s.hook_OnShow(f) end
  ns.ConsumeWantOpen()
  local afterSecond = ns.IsShown()
  return afterFirst, afterSecond
end''')(ns)
first, second = tog[0], tog[1]
print(f"  1er reclic -> fenetre visible : {first}  (attendu False)")
print(f"  2e  reclic -> fenetre visible : {second} (attendu True)")
if first:      fails.append("recliquer sur le sac ne ferme pas la fenetre")
if not second: fails.append("recliquer encore ne la rouvre pas")

print("\nMigration des anciens reglages")
mig = lua.eval(r'''function()
  return StockostDB.showEmpty, StockostDB.schema
end''')()
print(f"  showEmpty = {mig[0]}, schema = {int(mig[1])}")
if not mig[0]: fails.append("la migration n'a pas reactive les cases vides")

print("\nMarqueurs de quete et cases vides")
qm = lua.eval(r'''function(ns)
  local bang, border, none, stacked = 0, 0, 0, nil
  for _, f in ipairs(FRAMES) do
    if f._tpl == "ContainerFrameItemButtonTemplate" then
      local m = f.bsQuest or f.IconQuestTexture
      if m and m.shown then
        if m.file and tostring(m.file):find("QuestBang") then bang = bang + 1
        elseif m.file and tostring(m.file):find("QuestBorder") then border = border + 1 end
      else none = none + 1 end
      -- une case vide regroupee porte un compteur a deux chiffres
      if f.Count and f.Count.text and tonumber(f.Count.text)
         and tonumber(f.Count.text) > 40 then stacked = true end
    end
  end
  return bang, border, none, stacked and true or false
end''')(ns)
bang, border, none, stacked = int(qm[0]), int(qm[1]), int(qm[2]), qm[3]
print(f"  points d'exclamation : {bang}  (attendu 1)")
print(f"  points d'interrogation : {border}  (attendu 1)")
print(f"  case vide regroupee portant 57 : {stacked}")
if bang != 1:   fails.append(f"{bang} marqueur(s) '!', 1 attendu")
if border != 1: fails.append(f"{border} marqueur(s) '?', 1 attendu")
if not stacked: fails.append("les cases vides ne sont pas regroupees")

print("\nDisposition en lignes")
lay = lua.eval(r'''function(ns)
  -- positions des en-tetes : plusieurs sections doivent partager une ligne
  local rows, seen = {}, {}
  for _, f in ipairs(FRAMES) do end
  return nil
end''')(ns)
place = lua.eval(r'''function()
  -- On rejoue la mesure : combien d'en-tetes partagent le meme y ?
  local byY = {}
  for _, h in ipairs(HEADERS) do
    byY[h.y] = (byY[h.y] or 0) + 1
  end
  local lines, maxPerLine = 0, 0
  for _, n in pairs(byY) do
    lines = lines + 1
    if n > maxPerLine then maxPerLine = n end
  end
  return lines, maxPerLine, #HEADERS
end''')()
nlines, maxper, nheaders = int(place[0]), int(place[1]), int(place[2])
print(f"  {nheaders} sections reparties sur {nlines} ligne(s), jusqu'a {maxper} par ligne")
if nheaders < 2: fails.append("pas assez de sections pour juger")
if maxper < 2:   fails.append("les sections ne sont pas mises cote a cote")
if nlines >= nheaders: fails.append("une section par ligne : la disposition n'a pas change")

print("\nRemplacement des sacs de Blizzard")
rep = lua.eval(r'''function(ns)
  local f = ContainerFrameCombinedBags
  local found, hooked = 0, 0
  for _ in pairs(ns.blizzFrames) do found = found + 1 end
  for _ in pairs(ns.hooked) do hooked = hooked + 1 end
  -- le client ouvre sa fenetre : notre crochet doit la refermer
  f._shown = true
  if f._s.hook_OnShow then f._s.hook_OnShow(f) end
  return found, hooked, f._shown, ns.IsShown()
end''')(ns)
found, hooked, blizzShown, mine = int(rep[0]), int(rep[1]), rep[2], rep[3]
print(f"  frames detectees : {found}, accrochees : {hooked}")
print(f"  apres ouverture par le client : fenetre Blizzard visible = {blizzShown}, la notre = {mine}")
if found < 1:   fails.append("aucune fenetre de sacs detectee")
if hooked < 1:  fails.append("aucune fenetre accrochee")
if blizzShown:  fails.append("la fenetre de Blizzard n'a pas ete masquee")
if not mine:    fails.append("la notre ne s'est pas ouverte a la place")

print("\nApprentissage d'une fenetre au nom inconnu")
learn = lua.eval(r'''function(ns)
  ns.LearnStart()                       -- etape 1 : photo avant
  MysteryBag._shown = true              -- etape 2 : le joueur ouvre ses sacs
  ns.LearnTick()                        -- etape 3 : on compare
  local learned = {}
  for n in pairs(ns.db.learned or {}) do learned[#learned+1] = n end
  -- et maintenant le crochet doit la refermer
  local hooked = ns.hooked["OctoCombinedBackpackThing"] and true or false
  MysteryBag._shown = true
  if MysteryBag._s.hook_OnShow then MysteryBag._s.hook_OnShow(MysteryBag) end
  return table.concat(learned, ","), hooked, MysteryBag._shown
end''')(ns)
names, hooked, still = str(learn[0]), learn[1], learn[2]
print(f"  apprise : {names}")
print(f"  accrochee : {hooked}")
print(f"  refermee a la reouverture : {not still}")
if "OctoCombinedBackpackThing" not in names: fails.append("l'apprentissage n'a pas trouve la fenetre")
if not hooked: fails.append("la fenetre apprise n'a pas ete accrochee")
if still: fails.append("la fenetre apprise n'est pas masquee quand elle se rouvre")

print("\nBalayage par nom")
scan = lua.eval("function(ns) local l = ns.ScanFrames() local out = {} for _,e in ipairs(l) do out[#out+1]=e.name end return table.concat(out, \", \") end")(ns)
print(f"  {scan}")
if "OctoCombinedBackpackThing" not in str(scan): fails.append("le balayage ne repere pas la fenetre")

print("\nCommandes")
for cmd in ["etat", "colonnes 14", "vides", "cles", "frames", "remplacer",
            "balayage", "avaler OctoCombinedBackpackThing", "oublier", "aide"]:
    lua.execute("CHAT = {}")
    try:
        lua.eval("function(c) SlashCmdList['STOCKOST'](c) end")(cmd)
        print(f"  /bs {cmd:<12} -> {len(list(lua.eval('CHAT').values()))} message(s)")
    except Exception as e:
        print(f"  /bs {cmd} ECHEC : {e}")
        fails.append(f"/bs {cmd}")

print("\n=== v0.9 ===")
def ck(name, got, want=True):
    ok = got == want
    print(("  ok    " if ok else "  ECHEC ") + name, "" if ok else f"{got!r} au lieu de {want!r}")
    if not ok: fails.append(name)
E = lua.eval
lua.globals().ns = ns
lua.execute(r"""
ns.db.showEmpty = true
function reopen() if ns.IsShown() then ns.Toggle() end ns.Toggle() end
function btn(id) for _, f in ipairs(FRAMES) do if f._tpl == "ContainerFrameItemButtonTemplate" and f._shown and f.bsRecord and f.bsRecord.id == id then return f end end end
function glows() local n = 0 for _, f in ipairs(FRAMES) do if f._shown and f.bsNew and f.bsNew.shown then n = n + 1 end end return n end
function sections() local o = {} for _, s in ipairs(ns.SearchChars("cloth")) do o[#o+1] = s.category.name .. ":" .. #s.items end return table.concat(o, "|") end
function plainN() local n = 0 for _, f in ipairs(FRAMES) do if f._shown and not f._tpl and f.bsRecord then n = n + 1 end end return n end
EV = nil for _, f in ipairs(FRAMES) do if f._e and f._e["ADDON_LOADED"] then EV = f break end end
function fire(e, a) EV._s.OnEvent(EV, e, a) end
function tick(s) NOW = NOW + s EV._s.OnUpdate(EV) end
ns.SetView("bags") reopen()
""")
ck("halo de la boutique eteint partout", E("(function() for _, f in ipairs(FRAMES) do if f._tpl=='ContainerFrameItemButtonTemplate' and f._shown and f.BattlepayItemTexture.shown then return false end end return true end)()"))
lua.execute("ns.Me().seen=nil tick(10) fire('BAG_UPDATE') tick(5) reopen()")
ck("premiere fois : rien ne brille", E("glows()"), 0)
lua.execute("BAGS[2][1]=12345 BAGS[1][6]=nil DB[777]={'Shiny Thing',2,'Armor','Mail','',4} BAGS[2][2]=777 fire('BAG_UPDATE') tick(3) tick(3)")
ck("un objet nouveau : lui seul brille (deplacer ne compte pas)", (E("glows()"), E("btn(777).bsNew.shown")), (1, True))
lua.execute("reopen()"); ck("brille encore apres reouverture", E("glows()"), 1)
lua.execute("local b=btn(777) b._s.hook_OnEnter(b)"); ck("souris dessus : eteint", E("glows()"), 0)
lua.execute("reopen()"); ck("reste eteint", E("glows()"), 0)
ck("taille : echelle 42/37", round(E("btn(777)._scale")*37), 42)
# banque par perso
lua.execute("fire('BANKFRAME_CLOSED')"); ck("fermer la banque n'efface rien", E("#ns.db.chars['Mainchar-Octo'].bank"), 3)
lua.execute("ns.charKeySelf=nil WHO='Reroll' ns.SetView('bank') reopen()")
ck("reroll : banque vide, pas celle du main", E("#ns.items"), 0)
lua.execute("tick(1) fire('BAG_UPDATE') tick(5) ns.SetView('chars')")
ck("onglet Persos : ouvre le main", E("ns.charKey"), "Mainchar-Octo")
ck("3 objets, boutons en lecture seule", (E("#ns.items"), E("plainN()")), (3, 3))
ck("aucun bouton actif du jeu a l'ecran", E("(function() for _,f in ipairs(FRAMES) do if f._tpl=='ContainerFrameItemButtonTemplate' and f._shown then return true end end return false end)()"), False)
lua.execute("ns.charPart='bags' ns.Refresh()"); ck("ses sacs aussi", E("#ns.items") > 10)
ck("recherche chez tous", E("sections()"), "Reroll - Sacs:1|Mainchar - Banque:1|Mainchar - Sacs:1")
lua.execute("SlashCmdList['STOCKOST']('supprimer mainchar')"); ck("supprimer un perso", E("ns.db.chars['Mainchar-Octo']==nil"))
lua.execute("SlashCmdList['STOCKOST']('supprimer reroll')"); ck("jamais le perso connecte", E("ns.db.chars['Reroll-Octo']~=nil"))
# rangement : reproduit une vraie capture
lua.execute(r"""
ns.db.columns=12 ns.db.size=42 ns.SetView('bags')
local g=ns.Group
ns.Group=function() local o={} for i,d in ipairs({{'Trade Tools',1},{'Elixirs',1},{'Juju',2},{'Quest Items',15},{'Teleports',2},{'Soulbound Gear',29},{'Explosives',6},{'Consumables',2},{'Trade Goods',3},{'Empty Slots',1},{'Other',7}}) do
 local it={} for k=1,d[2] do it[k]={offline=true,id=1,icon=1,count=1,name='x'} end o[i]={category={name=d[1],id=({['Quest Items']='Quest',['Empty Slots']='EmptySlot'})[d[1]] or d[1]},items=it} end return o end
HEADERS={} reopen() ns.Group=g
""")
n=lua.eval("#HEADERS"); print("  %d en-tetes poses"%n)
d=lua.eval("""(function() local r={} for _,t in ipairs(FS) do if t.shown and t._y and t.text and t.text:find('cffffd100') then r[t._y]=(r[t._y] or '')..t.text:sub(11,-3)..' @'..math.floor(t._x)..'  ' end end return r end)()""")
rows=[d[k] for k in sorted(d.keys(),reverse=True)]
for r in rows: print("   ",r)
ck("cases vides en haut a droite", rows[0].strip().split("  ")[-1].startswith("Empty Slots")); ck("quetes en bas", rows[-1].strip().startswith("Quest Items"))
ck("Teleports rejoint la ligne de Trade Tools", "Teleports" in rows[0] and "Trade Tools" in rows[0])
print("    hauteur fenetre", E("StockostFrame._h"))

print("\n=== Combat (rechargement complet) ===")
def fresh(pre, combat_login=False):
    L = LuaRuntime(unpack_returned_tuples=True)
    L.execute(MOCK); L.execute("COMBAT=false function InCombatLockdown() return COMBAT end local cf=CreateFrame function CreateFrame(k,n,p,t) if COMBAT and t=='ContainerFrameItemButtonTemplate' then error('INTERDIT EN COMBAT') end return cf(k,n,p,t) end " + pre)
    n = L.eval("{}"); L.globals().ns = n
    for rel in [l.strip() for l in toc.splitlines() if l.strip().endswith('.lua')]:
        L.eval("function(s, n) return assert(loadstring(s, n)) end")(open(B + rel, encoding='utf-8').read(), "@" + rel)("Stockost", n)
    L.execute(r"""for _, f in ipairs(FRAMES) do if f._e and f._e["ADDON_LOADED"] then EV = f break end end
    function fire(e, a) EV._s.OnEvent(EV, e, a) end function tick(s) NOW = NOW + s EV._s.OnUpdate(EV) end
    function live() local n = 0 for _, f in ipairs(FRAMES) do if f._shown and f._tpl == "ContainerFrameItemButtonTemplate" and f.bsRecord then n = n + 1 end end return n end
    function ro() local n = 0 for _, f in ipairs(FRAMES) do if f._shown and not f._tpl and f.bsRecord then n = n + 1 end end return n end
    fire('ADDON_LOADED', 'Stockost')""")
    if combat_login: L.execute("COMBAT=true")
    L.execute("fire('PLAYER_LOGIN')"); return L
L = fresh(""); L.execute("COMBAT=true ns.Toggle()")
ck("premiere ouverture EN COMBAT : tout s'affiche, utilisable", (L.eval("live()"), L.eval("ro()")), (17, 0))
L = fresh("", True); L.execute("ns.Toggle()")
ck("connexion en plein combat : objets visibles quand meme", (L.eval("live()"), L.eval("ro()")), (0, 17))
L.execute("COMBAT=false fire('PLAYER_REGEN_ENABLED') tick(1)")
ck("... et utilisables des la fin du combat", (L.eval("live()"), L.eval("ro()")), (17, 0))
L = fresh("BagshuiDB={columns=11,chars={['Mainchar-Octo']={name='Mainchar',bank={{id=1,name='X'}}}}}")
ck("donnees de Bagshui reprises", (L.eval("StockostDB.columns"), L.eval("#ns.Me().bank"), L.eval("BagshuiDB==nil")), (11, 1, True))
L = fresh("C_AddOns={IsAddOnLoaded=function(n) return n=='Bagshui' end}")
ck("ancien dossier encore la : prevenu", L.eval("table.concat(CHAT):find('supprime%-le')~=nil"))

print("\n=== Fenetre ouverte : rien ne bouge ===")
L = fresh("")
L.execute(r"""ns.Toggle()
function pos() local t = {} for _, f in ipairs(FRAMES) do if f._shown and f._tpl == "ContainerFrameItemButtonTemplate" and f.bsRecord then t[f._name] = f._x .. "," .. f._y end end return t end
function moved(a, b) local n = 0 for k, v in pairs(a) do if b[k] ~= v then n = n + 1 end end return n end
function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
function free() for _, f in ipairs(FRAMES) do if f._shown and f.bsRecord and f.bsRecord.emptyCount then return tonumber(f.Count.text) end end end
function upd() fire('BAG_UPDATE_DELAYED') tick(0.01) end
P = pos() BAGS[0][2] = nil BAGS[1][3] = nil upd() Q = pos()""")
ck("deux objets vendus : aucune case ne bouge", (L.eval("moved(P,Q)"), L.eval("size(Q)")), (0, 17))
ck("... et le compteur de places suit", L.eval("free()"), 58)
L.execute("BAGS[0][9] = 1210 upd() R = pos()")
ck("un butin arrive : ajoute, le reste ne bouge pas", (L.eval("moved(P,R) <= 1"), L.eval("size(R)")), (True, 18))
L.execute("BAGS[0][2] = 1210 upd() S = pos()")
ck("un objet revient dans un trou : il prend sa place", (L.eval("moved(R,S)"), L.eval("size(S)")), (0, 18))
L.execute("BAGS[0][9] = nil upd() ns.Toggle() ns.Toggle()")
ck("ferme puis rouvre : tout est range, plus de trou", L.eval("size(pos())"), 16)
L.execute("for b=0,4 do for i=1,16 do BAGS[b][i] = BAGS[b][i] or 2589 end end upd()"); ck("sacs pleins : rien ne casse", (L.eval("free()"), L.eval("#ns.dressErrors")), (0, 0))

print("\n=== Deux comptes ===")
def sauve(L):   # ce que le jeu ecrit dans WTF
    L.execute(r"""function ser(v) if type(v)=="table" then local o={} for k,x in pairs(v) do o[#o+1]="["..ser(k).."] = "..ser(x) end return "{\n"..table.concat(o,",\n").."\n}" end return type(v)=="string" and string.format("%q",v) or tostring(v) end""")
    return "\nStockostDB = " + L.eval("ser(StockostDB)") + "\nBagshuiDB = nil\n"
def lanceur(*comptes):   # la meme recette que Jouer.bat
    return "local _, ns = ...\r\nns.others = {}\r\n" + "".join("do local StockostDB, BagshuiDB\r\n" + c + "\r\nns.others[#ns.others + 1] = StockostDB end\r\n" for c in comptes)
def compte(nom, avant="", others=None):
    L = fresh("WHO='%s' math.randomseed(%d) %s" % (nom, sum(map(ord, nom)), avant))
    if others is not None: L.eval("function(s) return assert(loadstring(s)) end")(others)("Stockost", L.eval("ns"))
    L.execute("tick(6)"); return L
A = compte("Main"); A.execute("BANK_OPEN=true fire('BANKFRAME_OPENED') BANK_OPEN=false fire('BANKFRAME_CLOSED')")
sa = sauve(A); Bc = compte("Banquier"); sb = sauve(Bc)
A2 = compte("Main", sa.replace("\n", " "), lanceur(sa, sb))
ck("les persos des deux comptes, les miens d'abord", A2.eval("(function() local t={} for _,e in ipairs(ns.CharList()) do t[#t+1]=e.char.name..(ns.IsForeign(e.key) and '*' or '') end return table.concat(t,' ') end)()"), "Main Banquier*")
B2 = compte("Banquier", sb.replace("\n", " "), lanceur(sa, sb)); B2.execute("ns.Toggle() ns.SetView('chars')")
ck("la banque du main vue depuis l'autre compte", (B2.eval("ns.charKey"), B2.eval("#ns.items")), ("Main-Octo", 3))
ck("recherche dans les deux comptes", B2.eval("(function() local o={} for _,s in ipairs(ns.SearchChars('cloth')) do o[#o+1]=s.category.name end return table.concat(o,'|') end)()"), "Banquier - Sacs|Main - Banque|Main - Sacs")
ck("rien de l'autre compte n'entre dans la sauvegarde", B2.eval("StockostDB.chars['Main-Octo']==nil"))
B2.execute("CHAT={} SlashCmdList['STOCKOST']('supprimer main')"); ck("supprimer : renvoie vers l'autre compte", B2.eval("table.concat(CHAT):find('autre compte')~=nil"))
C = compte("Main", sa.replace("\n", " "), lanceur(sa)); C.execute("ns.db.chars['Vieux-Octo']=nil"); ck("un seul compte : pas de doublon", C.eval("#ns.CharList()"), 1)

print("\n=== Argent ===")
A = compte("Main"); A.execute("function GetMoney() return 555 end fire('PLAYER_MONEY') function GetMoney() return 0 end fire('PLAYER_LOGOUT')")
ck("deconnexion : le jeu repond 0, l'or est garde", A.eval("ns.db.chars['Main-Octo'].money"), 555)
Bm = compte("Banquier"); Bm.execute("function GetMoney() return 2000000 end fire('PLAYER_MONEY')"); m2 = sauve(Bm)
C = compte("Main", "", lanceur(m2)); C.execute("function GetMoney() return 1000000 end fire('PLAYER_MONEY') ns.Toggle() ns.SetView('chars')")
txt = C.eval("(function() local o={} for _,t in ipairs(FS) do if t.text and t.shown~=false then o[#o+1]=t.text end end return table.concat(o,'\\n') end)()")
ck("total des deux comptes : 300 pieces d'or", any("Or de tous" in l and "300|T" in l for l in txt.split("\n")))
ck("or affiche a cote de chaque nom", "Banquier|r  200|T" in txt and "Main|r  100|T" in txt)

print()
if fails:
    print("=== ECHEC ===")
    for x in fails: print("  - " + x)
    sys.exit(1)
print("=== STOCKOST v1.3.0 VALIDE ===")
