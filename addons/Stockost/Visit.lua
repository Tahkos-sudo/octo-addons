--[[-------------------------------------------------------------------------
  Stockost / Visit - ouvrir la fenetre chez un marchand, a la banque, a l'hotel
  des ventes, au courrier et pendant un echange ; bilan en quittant le marchand

  Le jeu ouvre et ferme lui-meme ses sacs a ces moments-la, un peu avant ou un
  peu apres nous. Plutot que de lui courir apres, on decide de l'etat voulu et
  on le tient quelques instants (Settle).
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local HOLD = 0.3
local KINDS = {
  marchand = { "MERCHANT_SHOW", "MERCHANT_CLOSED" },
  banque   = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" },
  hv       = { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" },
  courrier = { "MAIL_SHOW", "MAIL_CLOSED" },
  echange  = { "TRADE_SHOW", "TRADE_CLOSED" },
}
ns.VISITS = { "marchand", "banque", "hv", "courrier", "echange" }

local near = {}          -- ce qui est ouvert en ce moment
local stable = false     -- la fenetre etait-elle ouverte a l'image precedente
local auto = false       -- ouverte par nous, donc a refermer
local target, untilAt    -- etat a tenir, et jusqu'a quand
local lostAt, lostState  -- le jeu vient de la fermer

local function Hold(state)
  target, untilAt = state, GetTime() + HOLD
end

local function Enforce()
  if (ns.IsShown() and true or false) ~= target then pcall(ns.Toggle) end
end

-- A chaque image. Vrai : on tient un etat, les demandes du jeu sont ignorees.
function ns.Settle()
  if target == nil then
    stable = ns.IsShown() and true or false
    return false
  end
  Enforce()
  stable = target
  if GetTime() >= untilAt then target = nil end
  return true
end

-- CloseAllBags : le jeu ferme les sacs en quittant un PNJ. C'est nous qui decidons alors.
function ns.GameCloses(frame)
  if frame ~= nil and next(near) then return true end
  lostAt, lostState = GetTime(), stable
  return false
end

--[[ Bilan ]]---------------------------------------------------------------

local purse, won, spent, closing

local function Money()
  local ok, money = pcall(GetMoney)
  return ok and type(money) == "number" and money or nil
end

local function Count()
  local now = purse and Money()
  if not now then return end
  if now > purse then won = won + now - purse else spent = spent + purse - now end
  purse = now
end

local function Report()
  closing = nil
  if not purse then return end
  Count()
  purse = nil
  if not ns.db.report or (won == 0 and spent == 0) then return end
  local total = won - spent
  local text = "chez le marchand : " .. (total < 0 and "|cffff6060-|r" or "|cff40ff40+|r") .. ns.MoneyText(math.abs(total))
  if won > 0 and spent > 0 then
    text = text .. ("  (gagne %s, depense %s)"):format(ns.MoneyText(won), ns.MoneyText(spent))
  end
  ns.Print(text)
end

--[[ Evenements ]]----------------------------------------------------------

local function Arrive(kind)
  if kind == "marchand" and not near[kind] then
    if closing then Report() end
    purse, won, spent = Money(), 0, 0
  end
  if near[kind] then return end
  local first = not next(near)
  near[kind] = true
  if not ns.db.replaceBags then return end
  if ns.db.auto[kind] == false then
    if first then auto = false end
    Hold(stable)                      -- le jeu ouvre ses sacs quand meme : on ne bouge pas
    return
  end
  if not stable then
    auto = true
    if ns.view ~= "bags" then pcall(ns.SetView, "bags") end
  elseif first then
    auto = false
  end
  Hold(true)
end

local function Leave(kind)
  if not near[kind] then return end
  near[kind] = nil
  if kind == "marchand" then closing = GetTime() + 0.7 end    -- les dernieres ventes arrivent un peu apres
  if not ns.db.replaceBags or next(near) then return end
  local before = stable
  if lostAt and GetTime() - lostAt < 0.5 then before = lostState end
  lostAt = nil
  Hold(not auto and before)
  auto = false
end

local f, events = CreateFrame("Frame"), {}
for kind, pair in pairs(KINDS) do
  events[pair[1]] = function() Arrive(kind) end
  events[pair[2]] = function() Leave(kind) end
end
events.PLAYER_MONEY = function() if purse then Count() end end
for event in pairs(events) do pcall(f.RegisterEvent, f, event) end
f:SetScript("OnEvent", function(_, event)
  if ns.db and events[event] then events[event]() end
end)
f:SetScript("OnUpdate", function()
  if closing and GetTime() >= closing then Report() end
end)

-- /bs auto [lieu]
function ns.AutoCommand(kind)
  if kind ~= "" and not KINDS[kind] then
    ns.Print("choisis parmi : " .. table.concat(ns.VISITS, ", ") .. ". Par exemple /bs auto hv")
    return
  end
  if kind ~= "" then ns.db.auto[kind] = ns.db.auto[kind] == false end
  local parts = {}
  for _, k in ipairs(ns.VISITS) do parts[#parts + 1] = k .. (ns.db.auto[k] == false and " |cffff6060non|r" or " |cff40ff40oui|r") end
  ns.Print("ouverture automatique : " .. table.concat(parts, ", "))
end
