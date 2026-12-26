--[[-------------------------------------------------------------------------
  TigerWatch v5.2 - Tiger's Fury, Rake et Rip, pour OctoForever (interface 16001)

  Sur ce client, un addon ne peut lire ni les auras en combat ("valeurs
  secretes"), ni le journal de combat. Deux moteurs superposes :

  1. LE JEU (chiffres normaux). Blizzard fournit aux addons un cadre,
     CustomAuraContainerTemplate, a qui l'on dit : "montre MON Rake sur la
     cible". C'est le jeu qui dessine l'icone et le temps restant, en combat
     aussi. Le filtre HARMFUL|PLAYER ne retient que tes debuffs : ceux des
     autres druides n'apparaissent pas. L'addon ne sait rien de ce qu'il
     affiche, et n'en a pas besoin.

  2. LE CHRONO (chiffres orange avec un ~). Dessous, un chrono lance par tes
     propres sorts, qui restent lisibles. Il reste cache tant que le cadre
     du jeu est en place : il sert de secours (/tw chrono pour le forcer).

  RIP est un cas a part : Octo n'envoie pas sa duree au client. Le jeu dessine
  bien l'icone, sans aucun chiffre. On pose donc le chrono par-dessus : l'icone
  en couleur vient du jeu, les chiffres viennent de l'addon.

  /tw pour les commandes.
---------------------------------------------------------------------------]]

local ADDON = ...

local SPELLS = {
  tf   = { ids = { 5217, 6793, 9845, 9846 },             fallback = "Tiger's Fury", dur = 6 },
  rake = { ids = { 1822, 1823, 1824, 9904 },             fallback = "Rake",         dur = 9 },
  rip  = { ids = { 1079, 9492, 9493, 9752, 9894, 9896 }, fallback = "Rip" },   -- 8 s + 2 s par point
}

local SLOTS = {
  { key = "tf",   label = "TF", path = "Interface\\Icons\\Ability_Mount_JungleTiger", unit = "player", filter = "HELPFUL|PLAYER" },
  { key = "rake", label = "Rk", path = "Interface\\Icons\\Ability_Druid_Disembowel",  unit = "target", filter = "HARMFUL|PLAYER" },
  { key = "rip",  label = "Rp", path = "Interface\\Icons\\Ability_GhoulFrenzy",       unit = "target", filter = "HARMFUL|PLAYER", ownText = true },
}

local SIZE, GAP = 44, 4
local unlocked = false
local db

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffaa00TigerWatch|r : " .. tostring(msg))
end

--[[-------------------------------------------------------------------------
  Lire sans risque : une valeur secrete ne se compare pas et ne sert pas de
  cle. Safe() rend la valeur si elle est lisible, sinon nil.
---------------------------------------------------------------------------]]

local function IsSecret(v)
  return (issecretvalue and issecretvalue(v)) and true or false
end

local function Safe(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if ok and not IsSecret(v) then return v end
  return nil
end

--[[-------------------------------------------------------------------------
  Les sorts
---------------------------------------------------------------------------]]

local function SpellName(id)
  return Safe(C_Spell and C_Spell.GetSpellName, id)
end

local function ResolveSpells()
  for key, s in pairs(SPELLS) do
    s.set = {}
    for _, id in ipairs(s.ids) do
      s.set[id] = true
      s.name = s.name or SpellName(id)
    end
    s.name = s.name or s.fallback
    -- Rang propre a Octo : celui de ton grimoire, et ceux deja vus en jeu.
    local info = Safe(C_Spell and C_Spell.GetSpellInfo, s.name)
    if type(info) == "table" and type(info.spellID) == "number" then s.set[info.spellID] = true end
    for id in pairs(db.ids and db.ids[key] or {}) do s.set[id] = true end
  end
end

local function KeyFor(spellID)
  if type(spellID) ~= "number" or IsSecret(spellID) then return nil end
  for key, s in pairs(SPELLS) do
    if s.set[spellID] then return key end
  end
  local name = SpellName(spellID)
  if name then
    for key, s in pairs(SPELLS) do
      if s.name == name then return key, true end
    end
  end
end

--[[-------------------------------------------------------------------------
  Cadre
---------------------------------------------------------------------------]]

local f = CreateFrame("Frame", "TigerWatchFrame", UIParent)
f:SetSize(SIZE * 3 + GAP * 2, SIZE)
f:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
f:SetMovable(true)
f:SetClampedToScreen(true)

for i, s in ipairs(SLOTS) do
  s.f = CreateFrame("Frame", nil, f)
  s.f:SetSize(SIZE, SIZE)
  s.f:SetPoint("LEFT", f, "LEFT", (i - 1) * (SIZE + GAP), 0)
  s.icon = s.f:CreateTexture(nil, "ARTWORK")
  s.icon:SetAllPoints(s.f)
  s.icon:SetTexture(s.path)
  -- ownText : les chiffres passent devant l'icone dessinee par le jeu.
  local holder = s.f
  if s.ownText then
    holder = CreateFrame("Frame", nil, s.f)
    holder:SetAllPoints(s.f)
    holder:SetFrameLevel(f:GetFrameLevel() + 40)
  end
  s.txt = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  s.txt:SetPoint("CENTER")
  s.f:Hide()
end

-- La poignee de deplacement passe au-dessus de tout, et n'existe que deverrouille.
local grip = CreateFrame("Frame", nil, f)
grip:SetAllPoints(f)
grip:SetFrameLevel(f:GetFrameLevel() + 60)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function() f:StartMoving() end)
grip:SetScript("OnDragStop", function()
  f:StopMovingOrSizing()
  local point, _, relPoint, x, y = f:GetPoint()
  db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end)
grip:Hide()

local function ApplySettings()
  f:ClearAllPoints()
  f:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
  f:SetScale(db.scale)
end

--[[-------------------------------------------------------------------------
  Moteur 1 : le jeu dessine
---------------------------------------------------------------------------]]

local native = { containers = {}, state = {} }

local function Short(err)
  if IsSecret(err) then return "refuse" end
  return (tostring(err):gsub("^.-:%d+: ", ""):sub(1, 110))
end

-- "12.3", rouge sous le seuil d'alerte. Sans ces options (client different),
-- le jeu utilise son propre format.
local function TextOptions()
  local ok, options = pcall(function()
    local fmt = C_StringUtil.CreateNumericRuleFormatter()
    fmt:SetBreakpoints({ { threshold = 0, step = 0.1, format = "%.1f" } })
    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, CreateColor(1, 0.2, 0.2, 1))
    curve:AddPoint(db.warn, CreateColor(1, 1, 1, 1))
    return {
      textFormatter = fmt,
      textColor = { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration },
    }
  end)
  if ok then return options end
  return nil, Short(options)
end

local function DressButton(s, button)
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", s.f, "TOPLEFT")
  button:SetPoint("BOTTOMRIGHT", s.f, "BOTTOMRIGHT")
  -- Un clic sur l'icone doit atteindre le monde derriere.
  pcall(button.SetMouseClickEnabled, button, false)
  pcall(button.EnableMouseMotion, button, false)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(button)
  icon:SetTexture(s.path)
  button:SetIcon(icon)
  if s.ownText then return end
  local txt = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  txt:SetPoint("CENTER")
  local options, why = TextOptions()
  local ok, err = pcall(button.SetDurationText, button, txt, options)
  if not ok then
    why = Short(err)
    button:SetDurationText(txt)
  end
  native.text = why and ("format du jeu (" .. why .. ")") or "12.3, rouge sous " .. db.warn .. " s"
end

local function BuildNative()
  if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
  for _, unit in ipairs({ "player", "target" }) do
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, f, "CustomAuraContainerTemplate")
    if not ok or not c then
      native.error = Short(c)
      return
    end
    c:SetSize(1, 1)
    c:SetPoint("CENTER", f, "CENTER")
    pcall(c.SetFrameLevel, c, f:GetFrameLevel() + 20)
    native.containers[unit] = c
    for _, s in ipairs(SLOTS) do
      if s.unit == unit then
        local dressed, dressErr
        local okS, err = pcall(c.AddAuraSlot, c, s.key, s.filter, {
          candidateFilters = { includeSpellIDs = SPELLS[s.key].set },
          initializeFrame = function(button)
            dressed, dressErr = pcall(DressButton, s, button)
          end,
        })
        native.state[s.key] = (not okS and Short(err)) or (not dressed and Short(dressErr)) or "ok"
      end
    end
    pcall(c.SetUnit, c, unit)
    pcall(c.SetEnabled, c, true)
  end
end

-- Le cadre du jeu suit les changements d'auras, pas les changements de cible.
local function RefreshNative(unit)
  local c = native.containers[unit]
  if not c then return end
  pcall(c.SetEnabled, c, unit == "player" or (UnitExists(unit) and true or false))
  pcall(c.UpdateAllAuras, c)
end

-- Un rang inconnu lance pour la premiere fois : on l'ajoute au filtre.
local function LearnID(key, spellID)
  if SPELLS[key].set[spellID] then return end
  SPELLS[key].set[spellID] = true
  db.ids = db.ids or {}
  db.ids[key] = db.ids[key] or {}
  db.ids[key][spellID] = true
  for _, s in ipairs(SLOTS) do
    local c = s.key == key and native.containers[s.unit]
    if c then pcall(c.SetAuraSlotCandidateFilters, c, key, { includeSpellIDs = SPELLS[key].set }) end
  end
end

--[[-------------------------------------------------------------------------
  La cible : son identifiant s'il est lisible, sinon (en instance) un numero
  qui change a chaque changement de cible.
---------------------------------------------------------------------------]]

local targetSerial = 0

local function TargetKey()
  if not UnitExists("target") then return nil end
  local guid = Safe(UnitGUID, "target")
  if type(guid) == "string" and guid ~= "" then return guid end
  return "cible" .. targetSerial
end

-- "Creature-0-serveur-instance-zone-ID-numero" -> ID : le type de mob.
local function MobType(key)
  return key and key:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") or key
end

--[[-------------------------------------------------------------------------
  Moteur 2 : le chrono
---------------------------------------------------------------------------]]

local timers = { rake = {}, rip = {} }   -- [sort][cible] = { expires, at }
local tfExpires
local sent = {}                          -- [identifiant du lancer] = { target, combo }
local lastCombo, lastComboAt = 0, 0
local lastCast                           -- le dernier Rake / Rip, tant que son resultat peut arriver
local lastAvoid
local stats = { casts = 0, unread = 0 }

local function ReadCombo()
  local n = Safe(GetComboPoints, "player", "target")
  if type(n) == "number" and n > 0 then lastCombo, lastComboAt = n, GetTime() end
end

-- Idol of Savagery (Octo) : Rake et Rip durent 10 % de moins. On lit
-- l'infobulle de l'idole equipee ; une version qui parle de degats ne change rien.
local idol = { cut = 0 }

local function ReadIdol()
  if InCombatLockdown and InCombatLockdown() then return end   -- on garde la derniere lecture
  idol.cut, idol.name = 0, nil
  local link = Safe(GetInventoryItemLink, "player", 18)
  if type(link) ~= "string" then return end
  idol.name = link:match("%[(.-)%]")
  local data = Safe(C_TooltipInfo and C_TooltipInfo.GetInventoryItem, "player", 18)
  local read
  for _, line in ipairs(type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
    local text = line.leftText
    if type(text) == "string" and not IsSecret(text) and text:find("Rip") and text:find("Rake") then
      read = true
      local pct = text:lower():find("duration") and text:match("(%d+)%s*%%")
      if pct and text:lower():find("reduc") then idol.cut = tonumber(pct) / 100 end
    end
  end
  if not read and idol.name == "Idol of Savagery" then idol.cut = 0.1 end
end

-- Duree : ton reglage, puis l'infobulle du sort, puis la valeur de la v2.
local function BaseDuration(key, spellID, combo)
  if db.dur and db.dur[key] then return db.dur[key], "reglage" end
  local text = Safe(C_Spell and C_Spell.GetSpellDescription, spellID or SPELLS[key].ids[1])
  if type(text) == "string" then
    local n
    if key == "rip" then
      n = text:match("%f[%d]" .. combo .. " points?%s*:[^\n]-over (%d+) sec")
      -- Le Rip d'Octo s'allonge avec les points : une ligne de moins de 6 s est mal lue.
      if n and tonumber(n) < 6 then n = nil end
    elseif key == "rake" then
      n = text:match("over (%d+) sec")
    else
      n = text:match("[Ll]asts (%d+) sec") or text:match("for (%d+) sec")
    end
    if n then return tonumber(n), "infobulle" end
  end
  if key == "rip" then return 8 + 2 * combo, "defaut" end
  return SPELLS[key].dur, "defaut"
end

local function Duration(key, spellID, combo)
  local d, how = BaseDuration(key, spellID, combo)
  if key == "tf" or how == "reglage" or idol.cut == 0 then return d, how end
  -- Une infobulle deja sous la duree normale tient deja compte de l'idole.
  local normal = key == "rip" and 8 + 2 * combo or SPELLS[key].dur
  if d < normal then return d, how end
  return d * (1 - idol.cut), how .. ", idole -" .. math.floor(idol.cut * 100 + 0.5) .. " %"
end

local function OnSent(castGUID)
  ReadCombo()
  if castGUID ~= nil and not IsSecret(castGUID) then
    sent[castGUID] = { target = TargetKey(), combo = GetTime() - lastComboAt < 3 and lastCombo or 5, at = GetTime() }
  end
end

local function OnCast(castGUID, spellID)
  if spellID == nil or IsSecret(spellID) then stats.unread = stats.unread + 1 return end
  local info
  if castGUID ~= nil and not IsSecret(castGUID) then info, sent[castGUID] = sent[castGUID], nil end
  local key, new = KeyFor(spellID)
  if not key then return end
  stats.casts = stats.casts + 1
  stats.last = SPELLS[key].name .. " (" .. spellID .. ")"
  if new then LearnID(key, spellID) end

  local now = GetTime()
  local combo = info and info.combo or 5
  local dur = Duration(key, spellID, combo)
  if key == "tf" then tfExpires = now + dur return end

  local target = info and info.target or TargetKey()
  if not target then return end
  -- Une esquive annoncee juste avant le lancer lui appartient.
  if lastAvoid and lastAvoid.target == target and now - lastAvoid.at <= 0.25 then
    local action = lastAvoid.action
    lastAvoid = nil
    if action ~= "IMMUNE" then
      if key ~= "rip" then return end
      lastCast = { key = key, target = target, at = now, previous = timers[key][target], combo = combo, doubt = true }
      timers[key][target] = { expires = now + dur }
      return
    end
    lastCast = { key = key, target = target, at = now }
    TigerWatch_OnImmune(lastCast)
    return
  end
  lastCast = { key = key, target = target, at = now, previous = timers[key][target], combo = combo }
  timers[key][target] = { expires = now + dur }
  if key == "rip" then lastCombo = 0 end
end

-- En raid, l'esquive annoncee peut etre celle d'un autre joueur. Un Rip rate ne
-- consomme pas les points de combo : ce sont eux qui tranchent.
local function SettleDoubt()
  local cast = lastCast
  if not cast or not cast.doubt or GetTime() - cast.at < 0.4 then return end
  cast.doubt = nil
  local n = Safe(GetComboPoints, "player", "target")
  if type(n) == "number" and n > 0 and n >= cast.combo then
    timers[cast.key][cast.target] = cast.previous
  end
end

-- Menage : les chronos finis et les lancers sans suite.
local function Sweep()
  local now = GetTime()
  for _, list in pairs(timers) do
    for target, t in pairs(list) do if t.expires <= now then list[target] = nil end end
  end
  for guid, s in pairs(sent) do if now - s.at > 10 then sent[guid] = nil end end
end

--[[-------------------------------------------------------------------------
  Cibles insensibles aux saignements

  Le jeu annonce "IMMUNE" sur la cible (UNIT_COMBAT) dans l'instant qui suit
  ton sort. La cible est notee tout de suite ; son type de mob, apres deux
  cibles, pour ne pas condamner tous ses semblables sur une bulle passagere.
---------------------------------------------------------------------------]]

local immune = { rake = {}, rip = {} }

function TigerWatch_OnImmune(cast)
  local list, mob = immune[cast.key], MobType(cast.target)
  timers[cast.key][cast.target] = nil
  if list[cast.target] == true then return end
  list[cast.target] = true
  if mob ~= cast.target then
    list[mob] = (type(list[mob]) == "number" and list[mob] or 0) + 1
  end
  Print(("cible |cffff6060insensible|r a %s."):format(SPELLS[cast.key].name))
end

local function IsImmune(key, target)
  if not target then return false end
  local list, mob = immune[key], MobType(target)
  return list[target] == true or (mob ~= target and (list[mob] or 0) >= 2)
end

local AVOIDS = { MISS = true, DODGE = true, PARRY = true, EVADE = true, DEFLECT = true, IMMUNE = true }

local function OnUnitCombat(action, school)
  if action == nil or IsSecret(action) or not AVOIDS[action] then return end
  -- Un sort de feu resiste n'est pas un saignement.
  if type(school) == "number" and not IsSecret(school) and school ~= 1 and school ~= 0 then return end
  local target, now = TargetKey(), GetTime()
  local cast = lastCast
  if cast and cast.target == target and now - cast.at <= 0.4 then
    if action ~= "IMMUNE" and cast.key == "rip" then cast.doubt = true return end
    lastCast = nil
    if action == "IMMUNE" then
      TigerWatch_OnImmune(cast)
    else
      timers[cast.key][target] = cast.previous
    end
  else
    lastAvoid = { target = target, at = now, action = action }
  end
end

--[[-------------------------------------------------------------------------
  Affichage de la couche du dessous : gris, IMM, ou chrono de secours
---------------------------------------------------------------------------]]

local function ShowGrey(s, label, r, g, b)
  s.icon:SetVertexColor(0.35, 0.35, 0.35)
  s.txt:SetTextColor(r or 1, g or 1, b or 0)
  s.txt:SetText(label or "")
  s.f:Show()
end

local function ShowChrono(s, left)
  s.icon:SetVertexColor(1, 1, 1)
  local main = s.ownText and native.state[s.key] == "ok"   -- chiffres normaux, pas un secours
  if left <= db.warn then s.txt:SetTextColor(1, 0.2, 0.2)
  elseif main then s.txt:SetTextColor(1, 1, 1)
  else s.txt:SetTextColor(1, 0.7, 0.2) end
  s.txt:SetText((main and "%.1f" or "~%.1f"):format(left))
  s.f:Show()
end

-- Forme de chat = la ressource est l'energie.
local function InCatForm()
  local ok, _, token = pcall(UnitPowerType, "player")
  if not ok or token == nil or IsSecret(token) then return true end
  return token == "ENERGY"
end

local function Update()
  SettleDoubt()
  if db.catonly and not unlocked and not InCatForm() then
    f:SetAlpha(0)            -- les boutons du jeu ne se cachent pas en combat : on les rend transparents
    return
  end
  f:SetAlpha(1)

  local now, target = GetTime(), TargetKey()
  local dead = target and Safe(UnitIsDead, "target")
  local fighting = UnitAffectingCombat("player")
  local hostile = target and not dead and Safe(UnitCanAttack, "player", "target")

  for _, s in ipairs(SLOTS) do
    local left
    if s.key == "tf" then
      left = tfExpires and tfExpires - now
    elseif target and not dead then
      local t = timers[s.key][target]
      left = t and t.expires - now
    end
    if unlocked then
      ShowGrey(s, s.label)
    elseif s.key ~= "tf" and hostile and IsImmune(s.key, target) then
      ShowGrey(s, "IMM", 1, 0.2, 0.2)
    elseif left and left > 0 and (s.ownText or db.chrono or native.error or native.state[s.key] ~= "ok") then
      ShowChrono(s, left)
    elseif db.missing and fighting and (s.key == "tf" or hostile) then
      ShowGrey(s, "")
    else
      s.f:Hide()
    end
  end
end

--[[-------------------------------------------------------------------------
  Evenements
---------------------------------------------------------------------------]]

local ev = CreateFrame("Frame")
local missing, blocked = {}, {}

local function Register(event, unit)
  local ok
  if unit then ok = pcall(ev.RegisterUnitEvent, ev, event, unit) else ok = pcall(ev.RegisterEvent, ev, event) end
  if not ok then missing[#missing + 1] = event end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  TigerWatchDB = TigerWatchDB or {}
  db = TigerWatchDB
  if not db.point then db.point, db.relPoint, db.x, db.y = "CENTER", "CENTER", 0, -120 end
  db.scale = db.scale or 1
  db.warn = db.warn or 2
  if db.missing == nil then db.missing = true end
  -- La v3 et la v4 coupaient l'option "cat" d'elles-memes et stockaient des durees douteuses.
  if (db.schema or 0) < 5 then
    db.catonly, db.durations, db.dur, db.schema = true, nil, nil, 5
  end
  -- 5.1 : le chrono ne double plus l'affichage du jeu, sauf demande.
  if db.schema < 5.1 then db.chrono, db.schema = false, 5.1 end
  ApplySettings()
end

function handlers.PLAYER_LOGIN()
  if not db then handlers.ADDON_LOADED(ADDON) end
  ResolveSpells()
  BuildNative()
  RefreshNative("player")
  RefreshNative("target")
  local good = not native.error and native.state.tf == "ok" and native.state.rake == "ok" and native.state.rip == "ok"
  Print(good and "v5.2 charge, affichage par le jeu. /tw pour les commandes."
              or "v5.2 charge en mode |cffffb040chrono|r. Tape /tw debug et envoie le resultat.")
end

function handlers.PLAYER_ENTERING_WORLD()
  ReadIdol()
  RefreshNative("player")
  RefreshNative("target")
end

function handlers.PLAYER_TARGET_CHANGED()
  targetSerial = targetSerial + 1
  lastCast, lastAvoid, lastCombo = nil, nil, 0
  ReadCombo()
  RefreshNative("target")
  Sweep()
  if db then Update() end
end

function handlers.UNIT_SPELLCAST_SENT(unit, _, castGUID) if unit == "player" then OnSent(castGUID) end end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, spellID) if unit == "player" then OnCast(castGUID, spellID) end end
function handlers.UNIT_COMBAT(unit, action, _, _, school) if unit == "target" then OnUnitCombat(action, school) end end
function handlers.PLAYER_EQUIPMENT_CHANGED() ReadIdol() end
function handlers.PLAYER_REGEN_ENABLED() ReadIdol() end
function handlers.UNIT_POWER_UPDATE() ReadCombo() end
function handlers.ADDON_ACTION_FORBIDDEN(addon, func) if addon == ADDON then blocked[#blocked + 1] = tostring(func) end end
handlers.ADDON_ACTION_BLOCKED = handlers.ADDON_ACTION_FORBIDDEN

ev:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)

Register("ADDON_LOADED")
Register("PLAYER_LOGIN")
Register("PLAYER_ENTERING_WORLD")
Register("PLAYER_TARGET_CHANGED")
Register("PLAYER_EQUIPMENT_CHANGED")
Register("PLAYER_REGEN_ENABLED")
Register("UNIT_SPELLCAST_SENT", "player")
Register("UNIT_SPELLCAST_SUCCEEDED", "player")
Register("UNIT_POWER_UPDATE", "player")
Register("UNIT_COMBAT", "target")
Register("ADDON_ACTION_FORBIDDEN")
Register("ADDON_ACTION_BLOCKED")

local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + (elapsed or 0)
  if acc < 0.1 then return end
  acc = 0
  if db then Update() end
end)

--[[-------------------------------------------------------------------------
  Commandes
---------------------------------------------------------------------------]]

local function OnOff(v) return v and "ON" or "OFF" end

local commands = {}

function commands.unlock() unlocked = true grip:Show() Update() Print("deverrouille : fais glisser les icones, puis /tw lock.") end
function commands.lock() unlocked = false grip:Hide() Update() Print("verrouille.") end

function commands.scale(val)
  local n = tonumber(val)
  if not n or n < 0.3 or n > 5 then return Print("usage : /tw scale 1.5") end
  db.scale = n ApplySettings() Print("taille " .. n)
end

function commands.warn(val)
  local n = tonumber(val)
  if not n or n <= 0 then return Print("usage : /tw warn 2") end
  db.warn = n Print("chiffres rouges sous " .. n .. " s. Fais /reload pour l'appliquer.")
end

function commands.missing() db.missing = not db.missing Print("icones grises quand il manque un effet : " .. OnOff(db.missing)) end
function commands.cat() db.catonly = not db.catonly Print("seulement en forme de chat : " .. OnOff(db.catonly)) end
function commands.chrono() db.chrono = not db.chrono Print("chrono (~) toujours visible : " .. OnOff(db.chrono)) end
function commands.immune() immune = { rake = {}, rip = {} } Print("cibles insensibles oubliees.") end

function commands.duree(val)
  local key, n = val:match("^(%a+)%s+([%d%.]+)$")
  if SPELLS[key or ""] and tonumber(n) then
    db.dur = db.dur or {}
    db.dur[key] = tonumber(n) > 0 and tonumber(n) or nil
    return Print(("chrono de %s : %s"):format(SPELLS[key].name, tonumber(n) > 0 and n .. " s" or "automatique"))
  end
  Print("usage : /tw duree rake 9 (0 = automatique)")
end

function commands.reset()
  db.point, db.relPoint, db.x, db.y, db.scale = "CENTER", "CENTER", 0, -120, 1
  ApplySettings() Print("position et taille remises a zero.")
end

function commands.debug()
  Print("v5.2 | cadre du jeu : " .. (native.error or "present"))
  Print(("  TF %s | Rake %s | Rip %s"):format(tostring(native.state.tf), tostring(native.state.rake), tostring(native.state.rip)))
  Print("  texte : " .. tostring(native.text))
  Print(("chrono : %d sorts vus, dernier %s, illisibles %d"):format(stats.casts, tostring(stats.last), stats.unread))
  for _, key in ipairs({ "tf", "rake", "rip" }) do
    local d, how = Duration(key, nil, 5)
    Print(("  %s : %s s (%s)%s"):format(SPELLS[key].name, ("%.1f"):format(d), how, key == "rip" and " a 5 points" or ""))
  end
  Print("  idole : " .. (idol.name or "aucune") .. (idol.cut > 0 and (" (durees -%d %%)"):format(idol.cut * 100 + 0.5) or ""))
  local target = TargetKey()
  Print(("cible : %s | points lus : %d | chat : %s"):format(
    target and (target:find("^cible") and "identite cachee" or "lisible") or "aucune", lastCombo, tostring(InCatForm())))
  Print("evenements absents : " .. (#missing > 0 and table.concat(missing, ", ") or "aucun")
    .. " | blocages : " .. (#blocked > 0 and table.concat(blocked, ", ") or "aucun"))
end

SLASH_TIGERWATCH1 = "/tw"
SlashCmdList["TIGERWATCH"] = function(msg)
  local cmd, val = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
  if not db then return end
  if commands[cmd] then return commands[cmd](val) end
  Print("/tw unlock | lock | scale 1.5 | warn 2 | missing | cat | chrono | duree rake 9 | immune | debug | reset")
end
