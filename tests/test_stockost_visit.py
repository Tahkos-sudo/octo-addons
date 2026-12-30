"""Stockost chez un marchand, a la banque, a l'HV : ouverture, fermeture, bilan. L'ordre des evenements du jeu varie."""
import itertools, pathlib, sys
from lupa.lua51 import LuaRuntime
D = pathlib.Path(__file__).resolve().parents[1] / 'addons/Stockost'
M = r"""
NOW, MONEY, SHOWN, CHAT, FR, HOOK, FLIPS = 0, 10000, false, {}, {}, {}, 0 function GetTime() return NOW end function GetMoney() return MONEY end function time() return 0 end
DEFAULT_CHAT_FRAME = {AddMessage=function(_, m) CHAT[#CHAT+1] = m end} SlashCmdList = {} function InCombatLockdown() return false end
function CreateFrame() local f = {e={}, s={}} function f:RegisterEvent(e) f.e[e] = 1 end function f:SetScript(n, h) f.s[n] = h end FR[#FR+1] = f return f end
function hooksecurefunc(n, h) HOOK[n] = h end function OpenAllBags() end function CloseAllBags() end
-- une fenetre de sacs du jeu : son OnShow est accroche
ContainerFrame1 = {Hide=function() end, IsShown=function() return false end, HookScript=function(_, _, h) BAG = h end}
local nop = function() end
ns = {IsShown=function() return SHOWN end, Toggle=function() SHOWN = not SHOWN FLIPS = FLIPS + 1 end, SetView=function(v) ns.view = v end, view="chars", MoneyText=function(m) return tostring(m) end, DiscoverBank=function() return {} end, CacheBank=function() return 0 end}
for _, n in ipairs{"Prepare","CacheMoney","CacheBags","CacheLast","Update","Refresh"} do ns[n] = nop end
function Fire(e, a) local o = REV and {#FR, 1, -1} or {1, #FR, 1} for i = o[1], o[2], o[3] do local f = FR[i] if f.e[e] then f.s.OnEvent(f, e, a) end end end
function Frame(n) for _ = 1, n or 1 do NOW = NOW + 0.02 for _, f in ipairs(FR) do if f.s.OnUpdate then f.s.OnUpdate(f, 0.02) end end end end
function GameOpens() BAG(ContainerFrame1) HOOK.OpenAllBags(NPC) end NPC = {}
function Open(ev, first) if first then GameOpens() Fire(ev) else Fire(ev) GameOpens() end Frame(30) end
function Close(ev, first, late, frame) if first then HOOK.CloseAllBags(frame) Frame(late) Fire(ev) else Fire(ev) Frame(late) HOOK.CloseAllBags(frame) end Frame(60) end
"""
fails = []
def ck(n, g, w=True):
    ok = g == w
    if not ok: fails.append(n)
    print("ok   " if ok else "ECHEC", n, "" if ok else (g, w))
def client(pre=""):
    L = LuaRuntime(); L.execute(M + pre)
    for f in ("Visit.lua", "Core.lua"): L.eval("function(s) return assert(loadstring(s)) end")((D / f).read_text(encoding='utf-8'))("Stockost", L.eval("ns"))
    L.execute('Fire("ADDON_LOADED", "Stockost") Fire("PLAYER_LOGIN") Frame(200) CHAT = {}'); return L
PLACES = {"marchand": ("MERCHANT_SHOW", "MERCHANT_CLOSED"), "banque": ("BANKFRAME_OPENED", "BANKFRAME_CLOSED"), "hv": ("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"), "courrier": ("MAIL_SHOW", "MAIL_CLOSED"), "echange": ("TRADE_SHOW", "TRADE_CLOSED")}
orders = list(itertools.product(("true", "false"), ("true", "false"), (0, 1, 5), ("NPC", "nil"), ("true", "false")))
for place, (a, b) in PLACES.items():
    good = mine = off = 0
    for o, c, late, frame, rev in orders:
        L = client("REV = %s" % rev); L.execute(f"Open('{a}', {o})"); r = L.eval("SHOWN and FLIPS == 1 and ns.view == 'bags'"); L.execute(f"Close('{b}', {c}, {late}, {frame})"); good += bool(r and not L.eval("SHOWN"))
        L = client("REV = %s" % rev); L.execute(f"ns.Toggle() Frame(5) Open('{a}', {o})"); r = L.eval("SHOWN"); L.execute(f"Close('{b}', {c}, {late}, {frame})"); mine += bool(r and L.eval("SHOWN and ns.view == 'chars'")) if frame == "NPC" else bool(r and L.eval("SHOWN"))
        L = client("REV = %s" % rev); L.execute(f"SlashCmdList.STOCKOST('auto {place}') Open('{a}', {o})"); r = not L.eval("SHOWN"); L.execute(f"Close('{b}', {c}, {late}, {frame})"); off += bool(r and not L.eval("SHOWN"))
    ck(f"{place} : s'ouvre une fois, puis se ferme, dans tous les ordres", good, len(orders))
    ck(f"{place} : deja ouverte par toi, elle reste", mine, len(orders)); ck(f"{place} : coupe avec /bs auto", off, len(orders))
L = client(); L.execute("Open('MERCHANT_SHOW', true) ns.Toggle() Frame(5)"); ck("fermee a la main chez le marchand : pas rouverte", L.eval("SHOWN"), False); L.execute("Close('MERCHANT_CLOSED', true, 1, NPC)"); ck("... ni en partant", L.eval("SHOWN"), False)
L = client(); L.execute("Fire('AUCTION_HOUSE_SHOW') Frame(30) Fire('AUCTION_HOUSE_CLOSED') Frame(60)"); ck("le jeu n'ouvre pas ses sacs : pareil", (L.eval("SHOWN"), L.eval("FLIPS")), (False, 2))
L = client(); L.execute("BAG(ContainerFrame1) Frame(3)"); a = L.eval("SHOWN"); L.execute("BAG(ContainerFrame1) Frame(3)"); ck("clic sur un sac : bascule comme avant", (a, L.eval("SHOWN")), (True, False))
L = client(); L.execute("ns.db.replaceBags = false Open('MERCHANT_SHOW', true)"); ck("sacs du jeu gardes : on ne s'en mele pas", L.eval("SHOWN"), False)
def visit(steps, pre=""):
    L = client(); L.execute(pre + " Fire('MERCHANT_SHOW') Frame(5) " + steps); return L.eval("table.concat(CHAT, '|')").replace("|cff33ff99Stockost|r : ", "").replace("|cff40ff40", "").replace("|cffff6060", "").replace("|r", "")
pay = lambda n: f"MONEY = MONEY + ({n}) Fire('PLAYER_MONEY') Frame(2) "
END = "Fire('MERCHANT_CLOSED') Frame(3) "
ck("bilan : vente", visit(pay(500) + pay(20) + END + "Frame(60)"), "chez le marchand : +520")
ck("bilan : vente et reparation", visit(pay(500) + pay(-800) + END + "Frame(60)"), "chez le marchand : -300  (gagne 500, depense 800)")
ck("bilan : derniere vente arrivee apres", visit(pay(500) + END + pay(40) + "Frame(60)"), "chez le marchand : +540")
ck("bilan : rien", visit(END + "Frame(60)"), ""); ck("bilan : coupe", visit(pay(5) + END + "Frame(60)", "ns.db.report = false"), "")
ck("bilan : or ramasse ensuite pas compte", visit(pay(5) + END + "Frame(60) " + pay(900) + "Frame(60)"), "chez le marchand : +5")
ck("bilan : deux marchands de suite", visit(pay(5) + END + "Fire('MERCHANT_SHOW') " + pay(7) + END + "Frame(60)"), "chez le marchand : +5|chez le marchand : +7")
print("TOUT PASSE" if not fails else "ECHECS"); sys.exit(bool(fails))
