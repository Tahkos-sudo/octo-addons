--[[-------------------------------------------------------------------------
  Cursive Octo - your DoTs on every enemy, for OctoForever (interface 16001)

  After Cursive by Shagu, Pepopo, Wayoff333 and OEVG (MIT, see LICENSE): same
  look, same Dark Harvest maths. New engine, as this client hides auras and
  the combat log from addons in combat:

    - WHO: enemies come from their nameplates. Each one keeps its row until it
      is gone. This engine refuses to target a nameplate's enemy from an
      addon button, but it lets us say WHERE a nameplate can be clicked:
      while the mouse is on a row, that spot is the row. When an enemy leaves the screen, its
      nameplate is gone but its row stays: icons and timers then come from
      your own casts, until it dies, comes back, or the fight ends.
    - WHAT: the GAME draws your debuffs on each row (Blizzard's
      CustomAuraContainerTemplate, filter HARMFUL|PLAYER). We never read them.
    - WHEN: haste shortens Affliction DoTs (Rapid Deterioration), so their
      timers are ours, from your own casts. If we did not see the cast, the
      game's timer shows instead.
---------------------------------------------------------------------------]]

local ADDON = ...
local db

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffb48cffCursive|r: " .. tostring(msg)) end
local function IsSecret(v) return (issecretvalue and issecretvalue(v)) and true or false end

-- First value of fn(...), or nil if it fails or may not be read.
local function Safe(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if ok and not IsSecret(v) then return v end
end

local errors = {}
local function Note(what, err) errors[what] = IsSecret(err) and "refused" or tostring(err):gsub("^.-:%d+: ", ""):sub(1, 110) end
local function Try(what, fn, ...)
  if not fn then errors[what] = "missing" return false end
  local ok, err = pcall(fn, ...)
  if not ok then Note(what, err) end
  return ok
end

--[[-------------------------------------------------------------------------
  Spells: one column each. haste = shortened by Rapid Deterioration.
---------------------------------------------------------------------------]]

local COLUMNS = {
  { key = "corruption", icon = "Spell_Shadow_AbominationExplosion", haste = true, tick = 3, base = 18, name = "Corruption",
    ids = { [172] = 12, [6222] = 15, [6223] = 18, [7648] = 18, [11671] = 18, [11672] = 18, [25311] = 18 } },
  { key = "agony", icon = "Spell_Shadow_CurseOfSargeras", haste = true, tick = 2, base = 24, name = "Curse of Agony",
    ids = { [980] = 24, [1014] = 24, [6217] = 24, [11711] = 24, [11712] = 24, [11713] = 24 } },
  { key = "siphon", icon = "Spell_Shadow_Requiem", haste = true, tick = 3, base = 30, name = "Siphon Life",
    ids = { [18265] = 30, [18879] = 30, [18880] = 30, [18881] = 30 } },
  { key = "curse", icon = "Spell_Shadow_CurseOfAchimonde", base = 300, name = "Other curses",
    ids = { [17862] = 300, [17937] = 300, [1490] = 300, [11721] = 300, [11722] = 300,       -- Shadow, Elements
            [704] = 120, [7658] = 120, [7659] = 120, [11717] = 120,                         -- Recklessness
            [1714] = 30, [11719] = 30, [603] = 60, [18223] = 12,                            -- Tongues, Doom, Exhaustion
            [702] = 120, [1108] = 120, [6205] = 120, [7646] = 120, [11707] = 120, [11708] = 120 } },   -- Weakness
  { key = "immolate", icon = "Spell_Fire_Immolation", base = 15, name = "Immolate",
    ids = { [348] = 15, [707] = 15, [1094] = 15, [2941] = 15, [11665] = 15, [11667] = 15, [11668] = 15, [25309] = 15 } },
}
local HARVEST = { [52550] = true, [52551] = true, [52552] = true }
local TOKENS, MAX_ROWS = 40, 20

local function SpellName(id) return Safe(C_Spell and C_Spell.GetSpellName, id) end

local function ResolveSpells()
  for _, col in ipairs(COLUMNS) do
    col.set, col.names = {}, {}
    for id in pairs(col.ids) do
      col.set[id] = true
      local name = SpellName(id)
      if name then col.names[name] = true end
    end
    for id in pairs(db.learned[col.key] or {}) do col.set[id] = true end
  end
end

--[[-------------------------------------------------------------------------
  Who is who: the enemy's GUID when readable, else its nameplate, with a
  counter that changes when the nameplate is given to someone else.
---------------------------------------------------------------------------]]

local serial = {}
local function KeyOf(token)
  local guid = Safe(UnitGUID, token)
  if type(guid) == "string" and guid ~= "" then return guid end
  return token .. ":" .. (serial[token] or 0)
end

local function IsTarget(token)
  local same = Safe(UnitIsUnit, "target", token)
  if same ~= nil then return same end
  local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
  local mine = Safe(get, "target")
  return mine ~= nil and mine == Safe(get, token)
end

local function TargetKey()
  if not UnitExists("target") then return nil end
  local guid = Safe(UnitGUID, "target")
  if type(guid) == "string" and guid ~= "" then return guid end
  for i = 1, TOKENS do
    if UnitExists("nameplate" .. i) and IsTarget("nameplate" .. i) then return KeyOf("nameplate" .. i) end
  end
end

--[[-------------------------------------------------------------------------
  Our timers
---------------------------------------------------------------------------]]

local records = {}       -- [enemy][column key] = { start, dur, tick, bank, harvest }
local sent = {}
local lastCast, channel
local haste
local stats = { casts = 0 }

local function ReadHaste()
  local h = Safe(UnitSpellHaste, "player")
  if type(h) == "number" then haste = h end
end

local function Duration(col, id)
  local base = col.ids[id] or col.base
  local text = Safe(C_Spell and C_Spell.GetSpellDescription, id)
  local shown = type(text) == "string" and tonumber(text:match("over ([%d%.]+) sec"))
  -- The spell's own text is shorter than normal: haste is already in it.
  if shown and shown < base - 0.05 then return shown, "spell text" end
  base = shown or base
  if col.haste and db.haste then
    ReadHaste()
    local h = (1 + (haste or 0) / 100) * 1.06
    return base / h, ("haste %.1f%%"):format((h - 1) * 100)
  end
  return base, "normal"
end

-- Dark Harvest: ticks come 30% faster, starting with the one in progress.
local function Remaining(rec, now)
  local gone = rec.bank
  if rec.harvest then gone = gone + (now - rec.harvest) * 0.3 end
  return rec.dur - (now - rec.start) - gone
end

local function StartHarvest()
  channel = TargetKey()
  local now = GetTime()
  for _, rec in pairs(channel and records[channel] or {}) do
    if rec.tick then rec.harvest = rec.start + math.floor((now - rec.start) / rec.tick) * rec.tick end
  end
end

local function StopHarvest()
  local now = GetTime()
  for _, rec in pairs(channel and records[channel] or {}) do
    if rec.harvest then rec.bank = rec.bank + (now - rec.harvest) * 0.3 rec.harvest = nil end
  end
  channel = nil
end

local LearnSpell      -- below, with the display

local function OnCast(castGUID, id)
  if id == nil or IsSecret(id) then return end
  local target
  if castGUID ~= nil and not IsSecret(castGUID) then target, sent[castGUID] = sent[castGUID], nil end
  local col
  for _, c in ipairs(COLUMNS) do if c.set and c.set[id] then col = c end end
  if not col then
    local name = SpellName(id)
    for _, c in ipairs(COLUMNS) do if name and c.names and c.names[name] then col = c LearnSpell(c, id) end end
  end
  if not col then return end
  target = target or TargetKey()
  local dur, how = Duration(col, id)
  stats.casts, stats.last = stats.casts + 1, ("%s %.1fs (%s)"):format(SpellName(id) or col.name, dur, how)
  if not target then return end
  local now = GetTime()
  records[target] = records[target] or {}
  lastCast = { target = target, key = col.key, at = now, previous = records[target][col.key] }
  records[target][col.key] = { start = now, dur = dur, tick = col.haste and dur * col.tick / (col.ids[id] or col.base), bank = 0 }
end

-- A resist announced on the target just after our cast is ours. If it was
-- someone else's, no harm done: the game's own timer takes over.
local AVOIDS = { MISS = true, RESIST = true, IMMUNE = true, EVADE = true, REFLECT = true, DEFLECT = true }
local function OnUnitCombat(action, school)
  if action == nil or IsSecret(action) or not AVOIDS[action] or not lastCast then return end
  if type(school) == "number" and not IsSecret(school) and school ~= 0 and school ~= 32 and school ~= 4 then return end
  if GetTime() - lastCast.at > 0.4 or lastCast.target ~= TargetKey() then return end
  records[lastCast.target][lastCast.key] = lastCast.previous
  lastCast = nil
end

--[[-------------------------------------------------------------------------
  Rows
---------------------------------------------------------------------------]]

local root = CreateFrame("Frame", "CursiveOctoFrame", UIParent)
root:SetSize(150, 14)
root:SetPoint("CENTER", UIParent, "CENTER", -240, 120)
root:SetMovable(true)
root:SetClampedToScreen(true)
root:EnableMouse(true)
root:RegisterForDrag("LeftButton")
local title = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
title:SetPoint("LEFT", root, "LEFT", 0, 0)
title:SetText("Cursive")

local moving = false
local function StopMoving()
  if not moving then return end
  moving = false
  root:StopMovingOrSizing()
  local x, y = root:GetLeft(), root:GetTop()
  if type(x) == "number" and type(y) == "number" and not IsSecret(x) and not IsSecret(y) then db.x, db.y = x, y end
end
root:SetScript("OnDragStart", function()
  if db.locked then return end
  moving = true
  root:StartMoving()
end)
root:SetScript("OnDragStop", StopMoving)

local rows, hovered = {}, nil
local died = {}         -- [guid] = when the game said so
local order = {}        -- columns on screen, left to right
local ready, testing, compare = false, false, false

--[[-------------------------------------------------------------------------
  What the game draws
---------------------------------------------------------------------------]]

local native = { built = 0 }

local function NumberOptions()
  local ok, options = pcall(function()
    local fmt = C_StringUtil.CreateNumericRuleFormatter()
    fmt:SetBreakpoints({ { threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Up, format = "%.0f" } })
    return { textFormatter = fmt }
  end)
  if ok then return options end
  Note("format", options)
end

local function Dress(what, at, button, fill)
  local ok, err = pcall(function()
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", at, "TOPLEFT")
    button:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT")
    pcall(button.SetMouseClickEnabled, button, false)
    pcall(button.EnableMouseMotion, button, false)
    fill(button)
  end)
  if ok then native.built = native.built + 1 else Note(what, err) end
end

local function NewContainer(parent)
  local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
  if not ok or not c then Note("aura container", c) return nil end
  c:SetSize(1, 1)
  c:SetPoint("CENTER", parent, "CENTER")
  return c
end

local function SetFont(fs, size) fs:SetFont("Fonts\\FRIZQT__.TTF", size, "OUTLINE") end

local function BuildCell(row, i, col)
  local cell = { col = col }
  cell.f = CreateFrame("Frame", nil, row.vis)

  cell.ghost = cell.f:CreateTexture(nil, "BACKGROUND")
  cell.ghost:SetAllPoints(cell.f)
  cell.ghost:SetTexture("Interface\\Icons\\" .. col.icon)
  cell.ghost:SetDesaturated(true)
  cell.ghost:SetAlpha(0.3)

  if row.icons then
    Try("icon slot", row.icons.AddAuraSlot, row.icons, col.key, "HARMFUL|PLAYER", {
      candidateFilters = { includeSpellIDs = col.set },
      initializeFrame = function(button)
        Dress("icon", cell.f, button, function(b)
          local icon = b:CreateTexture(nil, "ARTWORK")
          icon:SetAllPoints(cell.f)
          icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          b:SetIcon(icon)
        end)
      end,
    })
  end

  -- The game's number has a frame of its own, to fade it out when we have ours.
  cell.game = CreateFrame("Frame", nil, cell.f)
  cell.game:SetFrameLevel(row.level + 20)
  cell.number = NewContainer(cell.game)
  if cell.number then
    Try("number slot", cell.number.AddAuraSlot, cell.number, col.key, "HARMFUL|PLAYER", {
      candidateFilters = { includeSpellIDs = col.set },
      initializeFrame = function(button)
        Dress("number", cell.game, button, function(b)
          cell.gameText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
          cell.gameText:SetPoint("CENTER", cell.game, "CENTER")
          SetFont(cell.gameText, db.timersize)
          if not pcall(b.SetDurationText, b, cell.gameText, NumberOptions()) then b:SetDurationText(cell.gameText) end
        end)
      end,
    })
  end

  cell.over = CreateFrame("Frame", nil, cell.f)
  cell.over:SetAllPoints(cell.f)
  cell.over:SetFrameLevel(row.level + 30)
  cell.flash = cell.over:CreateTexture(nil, "ARTWORK")
  cell.flash:SetAllPoints(cell.over)
  cell.flash:SetColorTexture(1, 1, 1, 0.45)
  cell.flash:Hide()
  cell.demo = cell.over:CreateTexture(nil, "BACKGROUND")
  cell.demo:SetAllPoints(cell.over)
  cell.demo:SetTexture("Interface\\Icons\\" .. col.icon)
  cell.demo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  cell.demo:Hide()
  cell.text = cell.over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  cell.text:SetPoint("CENTER", cell.over, "CENTER")
  SetFont(cell.text, db.timersize)
  row.cells[i] = cell
end

local function Containers(row, fn)
  if row.icons then fn(row.icons) end
  for _, cell in ipairs(row.cells) do if cell.number then fn(cell.number) end end
end

-- A row was given to another enemy, or its nameplate was. The game draws the
-- icons only while the enemy has a nameplate.
local function RefreshRow(row)
  local unit = not row.away and row.unit or nil
  Containers(row, function(c)
    pcall(c.SetAlpha, c, unit and 1 or 0)
    if unit then
      Try("unit", c.SetUnit, c, unit)
      Try("enable", c.SetEnabled, c, true)
      Try("update", c.UpdateAllAuras, c)
    else
      Try("enable", c.SetEnabled, c, false)
    end
  end)
  if not unit then return end
  row.name:SetText("")
  if db.names then pcall(function() row.name:SetText((UnitName(unit))) end) end
end

local function BuildRow(p)
  local row = { cells = {} }
  local btn = CreateFrame("Frame", nil, root)
  row.btn = btn
  btn:Hide()
  row.level = btn:GetFrameLevel()
  btn:EnableMouse(false)   -- the clicks are for the game

  row.vis = CreateFrame("Frame", nil, btn)
  row.vis:SetAllPoints(btn)
  row.arrow = row.vis:CreateTexture(nil, "OVERLAY")
  row.arrow:SetTexture("Interface\\AddOns\\Cursive\\img\\target-left")
  row.arrow:SetSize(8, 8)
  row.arrow:SetPoint("LEFT", row.vis, "LEFT")
  row.arrow:SetAlpha(0)
  row.mark = row.vis:CreateTexture(nil, "OVERLAY")
  row.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  row.mark:Hide()

  row.border = row.vis:CreateTexture(nil, "BACKGROUND")
  row.bar = CreateFrame("StatusBar", nil, row.vis)
  row.border:SetPoint("TOPLEFT", row.bar, "TOPLEFT", -1, 1)
  row.border:SetPoint("BOTTOMRIGHT", row.bar, "BOTTOMRIGHT", 1, -1)
  row.border:SetColorTexture(0.8, 0.2, 0.2, 1)
  local bg = row.bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(row.bar)
  bg:SetColorTexture(0.05, 0.02, 0.02, 1)
  row.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  row.bar:SetStatusBarColor(0.85, 0.05, 0.05)
  row.hp = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.hp:SetPoint("RIGHT", row.bar, "RIGHT", -3, 0)
  row.hp:SetJustifyH("RIGHT")
  row.name = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", row.bar, "LEFT", 3, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)

  row.icons = NewContainer(row.vis)
  if row.icons then row.icons:SetFrameLevel(row.level + 10) end
  for i, col in ipairs(COLUMNS) do BuildCell(row, i, col) end

  rows[p] = row
end

--[[-------------------------------------------------------------------------
  Who gets a row
---------------------------------------------------------------------------]]

-- An answer we may not read counts as "maybe": better a row too many.
local function Wanted(unit, fight)
  if not UnitExists(unit) or Safe(UnitIsDead, unit) == true or died[KeyOf(unit)] then return false end
  if Safe(UnitCanAttack, "player", unit) == false then return false end
  if db.target and IsTarget(unit) then return true end
  if not fight then return false end
  return db.all or records[KeyOf(unit)] ~= nil or Safe(UnitAffectingCombat, unit) ~= false
end

-- Another way to look at an enemy that has no nameplate now.
local ALIASES = { "target", "focus", "mouseover", "pettarget", "targettarget" }
for i = 1, 4 do ALIASES[#ALIASES + 1] = "party" .. i .. "target" end
for i = 1, 40 do ALIASES[#ALIASES + 1] = "raid" .. i .. "target" end
local function AliasOf(key)
  for _, unit in ipairs(ALIASES) do
    if UnitExists(unit) and Safe(UnitGUID, unit) == key then return unit end
  end
end

local function Release(row)
  row.unit, row.key, row.away, row.alias, row.engaged = nil, nil, nil, nil, nil
  row.btn:Hide()
  if row.plate then row.plate:Hide() end
  if hovered == row then hovered = nil end
  RefreshRow(row)
end

-- An enemy keeps its row until it is gone; a new one takes the first free row.
local function Arrange()
  if not ready or testing then return end
  local fight, wanted = InCombatLockdown() and true or false, {}
  for t = 1, TOKENS do
    local unit = "nameplate" .. t
    if Wanted(unit, fight) then wanted[KeyOf(unit)] = unit end
  end
  for p, row in ipairs(rows) do
    if row.key then
      local unit = wanted[row.key]
      if p > db.maxrow then Release(row)
      elseif unit then
        wanted[row.key] = nil
        if row.away or unit ~= row.unit then
          row.unit, row.away, row.alias = unit, nil, nil
          RefreshRow(row)
        end
        row.engaged = records[row.key] ~= nil or Safe(UnitAffectingCombat, unit) ~= false
      else
        -- No nameplate for it any more. Only a real identity can be kept.
        local gone = not row.away and UnitExists(row.unit) and KeyOf(row.unit) == row.key
        local keep = db.keep and fight and row.engaged and not gone and not died[row.key] and not row.key:find("^nameplate")
        row.alias = keep and AliasOf(row.key) or nil
        if row.alias and Safe(UnitIsDead, row.alias) == true then keep = false end
        if not keep then Release(row)
        elseif not row.away then
          row.away = GetTime()
          if row.plate then row.plate:Hide() end
          RefreshRow(row)
        end
      end
    end
  end
  for t = 1, TOKENS do
    local unit = "nameplate" .. t
    local key = UnitExists(unit) and KeyOf(unit)
    if key and wanted[key] == unit then
      local free, oldest
      for p = 1, db.maxrow do
        local row = rows[p]
        if not row.key then free = free or row
        elseif row.away and (not oldest or row.away < oldest.away) then oldest = row end
      end
      -- Full: an enemy on screen comes before the one out of sight longest.
      if not free and oldest then Release(oldest) free = oldest end
      if free then
        wanted[key] = nil
        free.unit, free.key = unit, key
        free.engaged = records[key] ~= nil or Safe(UnitAffectingCombat, unit) ~= false
        RefreshRow(free)
        free.btn:Show()
      end
    end
  end
end

--[[-------------------------------------------------------------------------
  On the enemies themselves: DoTs above the nameplate, light when a row is
  pointed at
---------------------------------------------------------------------------]]

local function PlateOf(row)
  return row.unit and not row.away and Safe(C_NamePlate and C_NamePlate.GetNamePlateForUnit, row.unit) or nil
end

local function PlateIcons(row)
  local f = row.plate
  if f then return f end
  f = CreateFrame("Frame", nil, UIParent)
  f:SetFrameStrata("MEDIUM")
  f.icons = {}
  for i, col in ipairs(COLUMNS) do
    local c = CreateFrame("Frame", nil, f)
    c.tex = c:CreateTexture(nil, "ARTWORK")
    c.tex:SetAllPoints(c)
    c.tex:SetTexture("Interface\\Icons\\" .. col.icon)
    c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = c:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    c.text:SetPoint("CENTER", c, "CENTER")
    f.icons[i] = c
  end
  f:Hide()
  row.plate = f
  return f
end

local function LayoutPlate(row)
  local f, size = PlateIcons(row), db.plateicon
  f:SetSize(math.max(#order * (size + 2) - 2, 1), size)
  for _, c in ipairs(f.icons) do c:Hide() end
  for n, i in ipairs(order) do
    local c = f.icons[i]
    c:SetSize(size, size)
    c:ClearAllPoints()
    c:SetPoint("LEFT", f, "LEFT", (n - 1) * (size + 2), 0)
    SetFont(c.text, math.max(math.floor(size * 0.55), 7))
  end
end

local function PaintPlate(row, recs, now)
  local at = db.plates and PlateOf(row)
  local f = row.plate
  if not at then if f then f:Hide() end return end
  if not f then LayoutPlate(row) f = row.plate end
  f:ClearAllPoints()
  if not pcall(f.SetPoint, f, "BOTTOM", at, "TOP", 0, db.platey) then f:Hide() return end
  for _, i in ipairs(order) do
    local c, rec = f.icons[i], recs and recs[COLUMNS[i].key]
    local left = rec and Remaining(rec, now) or 0
    if left > 0 then
      c.tex:SetDesaturated(false)
      c:SetAlpha(1)
      c.text:SetText(left < 10 and db.decimals and ("%.1f"):format(left) or ("%d"):format(math.ceil(left)))
      c:Show()
    elseif db.ghosts then
      c.tex:SetDesaturated(true)
      c:SetAlpha(0.4)
      c.text:SetText("")
      c:Show()
    else c:Hide() end
  end
  f:Show()
end

local beacon
local function PaintBeacon(now)
  local at = db.beacon and hovered and PlateOf(hovered)
  if not at then if beacon then beacon:Hide() end return end
  if not beacon then
    beacon = CreateFrame("Frame", nil, UIParent)
    beacon:SetFrameStrata("HIGH")
    local fill = beacon:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(beacon)
    fill:SetColorTexture(1, 0.82, 0.1, 0.25)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
      local t = beacon:CreateTexture(nil, "OVERLAY")
      t:SetColorTexture(1, 0.82, 0.1, 1)
      t:SetPoint(e[1], beacon, e[1])
      t:SetPoint(e[2], beacon, e[2])
      if e[1]:sub(1, 3) == e[2]:sub(1, 3) then t:SetHeight(2) else t:SetWidth(2) end
    end
  end
  beacon:ClearAllPoints()
  if not pcall(function()
    beacon:SetPoint("TOPLEFT", at, "TOPLEFT", -6, 6)
    beacon:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", 6, -6)
  end) then beacon:Hide() return end
  beacon:SetAlpha(0.65 + 0.35 * math.sin(now * 8))
  beacon:Show()
end

--[[-------------------------------------------------------------------------
  Clicking a row

  The game targets an enemy when its nameplate is clicked, and an addon may
  say where that is (SetAllHitTestPoints). In combat it may do so only the
  moment a nameplate appears. So every nameplate gets a "spot" of ours once,
  and we move the spot: at rest it lies exactly where the game had put it,
  and goes to the row while the mouse is on the list.
---------------------------------------------------------------------------]]

local spots, mine = {}, false
local clicks = { stuck = false }

local function MoveSpot(spot, row)
  if spot.on == (row or "home") then return end
  if InCombatLockdown() and Safe(spot.frame.IsProtected, spot.frame) then clicks.stuck = true return end
  local ok, err = pcall(function()
    spot.frame:ClearAllPoints()
    if row then spot.frame:SetAllPoints(row.btn) return end
    for _, a in ipairs(spot.home) do
      spot.frame:SetPoint(a.point, a.relativeTo or spot.plate, a.relativePoint or a.point, a.offsetX or 0, a.offsetY or 0)
    end
  end)
  if ok then spot.on = row or "home" else spot.on = nil Note("click spot", err) end
end

-- Give the nameplate our spot, if the game allows it now.
local function TakeSpot(spot)
  if not db.rowclick or not spot.home or #spot.home == 0 or mine then return end
  if Safe(spot.plate.CanChangeHitTestPoints, spot.plate) == false then return end
  spot.on = nil
  MoveSpot(spot)
  if spot.on ~= "home" then return end   -- never leave an enemy without a place to click
  mine = true
  spot.taken = Try("click area", spot.plate.SetAllHitTestPoints, spot.plate, spot.frame)
  mine = false
end

local function Adopt(token)
  local plate = Safe(C_NamePlate and C_NamePlate.GetNamePlateForUnit, token)
  if not plate or not plate.SetAllHitTestPoints then return end
  local spot = spots[plate]
  if not spot then
    spot = { plate = plate, frame = CreateFrame("Frame", nil, UIParent) }
    spot.frame:EnableMouse(false)
    spots[plate] = spot
    -- The game, or a nameplate addon, sets its own area: that is the new
    -- place at rest, and we take over again.
    local function Follow(anchors)
      if mine then return end
      spot.home, spot.taken = anchors, false
      TakeSpot(spot)
    end
    pcall(hooksecurefunc, plate, "SetHitTestPoints", function(_, anchors) Follow(anchors) end)
    pcall(hooksecurefunc, plate, "SetAllHitTestPoints", function(_, to)
      Follow({ { point = "TOPLEFT", relativeTo = to }, { point = "BOTTOMRIGHT", relativeTo = to } })
    end)
    pcall(hooksecurefunc, plate, "ClearAllHitTestPoints", function() Follow(nil) end)
  end
  spot.token = token
  if not spot.home then
    local anchors = Safe(plate.GetHitTestPoints, plate)
    if type(anchors) == "table" and anchors[1] and anchors[1].relativeTo ~= spot.frame then spot.home = anchors end
  end
  if not spot.taken then TakeSpot(spot) end
end

local function AdoptAll()
  if not ready or not db.rowclick then return end
  for t = 1, TOKENS do if UnitExists("nameplate" .. t) then Adopt("nameplate" .. t) end end
end

-- Hands the nameplates back as they were.
local function DropSpots()
  for _, spot in pairs(spots) do
    if spot.taken then
      MoveSpot(spot)
      if Safe(spot.plate.CanChangeHitTestPoints, spot.plate) ~= false then
        mine = true
        if pcall(spot.plate.SetHitTestPoints, spot.plate, spot.home) then spot.taken = false end
        mine = false
      end
    end
  end
end

local function RowUnderMouse()
  for p = 1, db.maxrow do
    local row = rows[p]
    if row.key and row.btn:IsShown() and Safe(row.btn.IsMouseOver, row.btn) then return row end
  end
end

-- Every frame: the spots follow the mouse on and off the list.
local onList = false
local function PaintSpots()
  hovered = RowUnderMouse()
  if not hovered and not onList then return end
  onList = hovered ~= nil and db.rowclick
  local byToken = {}
  if onList then for _, row in ipairs(rows) do if row.key and not row.away then byToken[row.unit] = row end end end
  for _, spot in pairs(spots) do
    if spot.taken then MoveSpot(spot, spot.token and byToken[spot.token]) end
  end
end

--[[-------------------------------------------------------------------------
  Setup and layout
---------------------------------------------------------------------------]]

-- The player's order; anything it does not mention goes last.
local function ReadOrder()
  local index, list = {}, {}
  for i, col in ipairs(COLUMNS) do index[col.key] = i end
  for _, key in ipairs(db.order or {}) do
    if index[key] then list[#list + 1] = key index[key] = nil end
  end
  for _, col in ipairs(COLUMNS) do if index[col.key] then list[#list + 1] = col.key end end
  db.order = list
  order = {}
  for _, key in ipairs(list) do
    for i, col in ipairs(COLUMNS) do if col.key == key and db.show[key] then order[#order + 1] = i end end
  end
end

local function Layout()
  if not ready then return end
  local size = math.max(db.height, db.icon)
  local step = size + db.spacing + (compare and db.timersize + 2 or 0)
  local left = 10 + (db.marks and db.mark + 2 or 0)
  ReadOrder()
  local columns = order
  local width = left + db.width + 3 + #columns * (db.icon + 2)

  root:SetScale(db.scale)
  root:SetSize(math.max(width, 60), 14)
  if db.x then
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.x, db.y)
  end
  title:SetText(db.title and "Cursive" or "")

  for p, row in ipairs(rows) do
    row.btn:ClearAllPoints()
    row.btn:SetPoint("TOPLEFT", root, "BOTTOMLEFT", 0, -4 - (p - 1) * step)
    row.btn:SetSize(width, size)
    row.mark:SetSize(db.mark, db.mark)
    row.mark:SetPoint("LEFT", row.vis, "LEFT", 10, 0)
    row.bar:SetSize(db.width, db.height - 2)
    row.bar:SetPoint("LEFT", row.vis, "LEFT", left, 0)
    row.name:SetWidth(math.max(db.width - (db.hp and db.textsize * 3.2 or 0) - 6, 10))
    SetFont(row.name, db.textsize)
    SetFont(row.hp, db.textsize)
    for _, cell in ipairs(row.cells) do cell.f:Hide() end
    for n, i in ipairs(columns) do
      local cell = row.cells[i]
      cell.f:ClearAllPoints()
      cell.f:SetPoint("LEFT", row.vis, "LEFT", left + db.width + 3 + (n - 1) * (db.icon + 2), 0)
      cell.f:SetSize(db.icon, db.icon)
      cell.game:ClearAllPoints()
      cell.game:SetSize(db.icon, compare and db.timersize or db.icon)
      if compare then cell.game:SetPoint("TOP", cell.f, "BOTTOM", 0, -1) else cell.game:SetPoint("CENTER", cell.f, "CENTER") end
      if cell.gameText then pcall(SetFont, cell.gameText, db.timersize) end
      SetFont(cell.text, db.timersize)
      if db.ghosts then cell.ghost:Show() else cell.ghost:Hide() end
      cell.f:Show()
    end
    if row.plate then LayoutPlate(row) end
    if testing then
      if row.key then Release(row) end
      if p <= math.min(5, db.maxrow) then row.btn:Show() else row.btn:Hide() end
    elseif row.key then row.btn:Show() RefreshRow(row) else row.btn:Hide() end
  end
  Arrange()
end

local function Setup()
  if ready or InCombatLockdown() then return end
  if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
  ResolveSpells()
  for p = 1, MAX_ROWS do BuildRow(p) end
  ready = true
  Layout()
  AdoptAll()
end

function LearnSpell(col, id)
  col.set[id] = true
  db.learned[col.key] = db.learned[col.key] or {}
  db.learned[col.key][id] = true
  for _, row in ipairs(rows) do
    Containers(row, function(c)
      if not c.HasAuraSlot or c:HasAuraSlot(col.key) then
        pcall(c.SetAuraSlotCandidateFilters, c, col.key, { includeSpellIDs = col.set })
      end
    end)
  end
end

--[[-------------------------------------------------------------------------
  Drawing, ten times a second
---------------------------------------------------------------------------]]

local function PaintCell(cell, rec, now, away)
  local left = rec and Remaining(rec, now)
  -- Out of sight, everything comes from our own casts, icon included.
  if away and left and left > 0 then cell.demo:Show() else cell.demo:Hide() end
  -- "auto": ours for the DoTs that haste shortens, the game's for the rest.
  local ours = left and left > 0 and (db.timers == "ours" or (db.timers == "auto" and cell.col.haste)) and db.timers ~= "game"
  if compare or away then ours = left and left > 0 end
  if ours then
    cell.text:SetText((left < 10 and (db.decimals or compare)) and ("%.1f"):format(left) or ("%d"):format(math.ceil(left)))
    if db.flash and left <= 3 and now * 4 % 2 < 1 then cell.flash:Show() else cell.flash:Hide() end
  else
    cell.text:SetText("")
    cell.flash:Hide()
  end
  cell.game:SetAlpha((away or (ours and not compare)) and 0 or 1)
end

local function PaintHealth(row, unit)
  pcall(row.bar.SetMinMaxValues, row.bar, 0, UnitHealthMax(unit))
  pcall(row.bar.SetValue, row.bar, UnitHealth(unit))
  if db.hp then
    -- The number may be secret: the game writes it, we never see it.
    if not pcall(function() row.hp:SetText((AbbreviateNumbers or AbbreviateLargeNumbers)(UnitHealth(unit))) end) then row.hp:SetText("") end
  else
    row.hp:SetText("")
  end
end

local function PaintRow(row, now)
  if not row.key then return end
  local recs = records[row.key]
  if row.away then
    -- Its health is only known while someone we can see through looks at it.
    if row.alias then PaintHealth(row, row.alias) end
    row.arrow:SetAlpha(db.arrow and row.alias == "target" and 1 or 0)
    row.vis:SetAlpha(1)
    for _, cell in ipairs(row.cells) do PaintCell(cell, recs and recs[cell.col.key], now, true) end
    return
  end
  local unit = row.unit
  PaintHealth(row, unit)

  local ok, same = pcall(UnitIsUnit, "target", unit)
  if not db.arrow then row.arrow:SetAlpha(0)
  elseif ok and IsSecret(same) and row.arrow.SetAlphaFromBoolean then pcall(row.arrow.SetAlphaFromBoolean, row.arrow, same, 1, 0)
  else row.arrow:SetAlpha(IsTarget(unit) and 1 or 0) end

  local index = db.marks and GetRaidTargetIndex and GetRaidTargetIndex(unit)
  if index and (IsSecret(index) or index) and pcall(row.mark.SetSpriteSheetCell, row.mark, index, 4, 4) then row.mark:Show() else row.mark:Hide() end

  -- Attackable but not fighting: pale.
  row.vis:SetAlpha((InCombatLockdown() and Safe(UnitAffectingCombat, unit) == false) and 0.4 or 1)
  for _, cell in ipairs(row.cells) do PaintCell(cell, recs and recs[cell.col.key], now) end
  PaintPlate(row, recs, now)
end

local DEMO = { { "Defias Raider", 100, 12, 15, 23, 296 }, { "Twilight Avenger", 20, 2, 4, 12, 285 }, { "Stonelash Scorpid", 86, 15 },
  { "Sand Skitterer", 100 }, { "Core Hound", 55, 9, nil, 28 } }

local function PaintDemo()
  for p, row in ipairs(rows) do
    local d = testing and DEMO[p]
    for i, cell in ipairs(row.cells) do
      local n = d and d[i + 2]
      if n then cell.demo:Show() cell.text:SetText(n) else cell.demo:Hide() cell.text:SetText("") end
      cell.flash:Hide()
      cell.game:SetAlpha(testing and 0 or 1)
    end
    if d then
      row.bar:SetMinMaxValues(0, 100)
      row.bar:SetValue(d[2])
      row.name:SetText(db.names and d[1] or "")
      row.hp:SetText(db.hp and d[2] * 40 or "")
      row.arrow:SetAlpha(p == 1 and db.arrow and 1 or 0)
      row.vis:SetAlpha(1)
      row.mark:Hide()
    end
  end
end

local function SetTest(on)
  if InCombatLockdown() and on then return Print("not in combat.") end
  testing = on
  Layout()
  PaintDemo()
end

--[[-------------------------------------------------------------------------
  Options
---------------------------------------------------------------------------]]

local panel
local widgets = {}

local function Apply()
  Layout()
  if testing then PaintDemo() end
  if db.rowclick then AdoptAll() else DropSpots() end
end

local function RefreshPanel() for _, fn in ipairs(widgets) do fn() end end

local function Check(label, key, x, y)
  local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
  local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("LEFT", c, "RIGHT", 2, 0)
  text:SetText(label)
  c:SetScript("OnClick", function() db[key] = not db[key] Apply() RefreshPanel() end)
  widgets[#widgets + 1] = function() c:SetChecked(db[key] and true or false) end
end

local function Button(label, x, y, w, fn)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(w, 20)
  b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
  b:SetText(label)
  b:SetScript("OnClick", function() fn() RefreshPanel() end)
  return b
end

local function Stepper(label, key, x, y, low, high, step)
  local function Change(by)
    local new = math.floor(math.max(low, math.min(high, db[key] + by)) * 10 + 0.5) / 10
    if key == "scale" and db.x then db.x, db.y = db.x * db.scale / new, db.y * db.scale / new end
    db[key] = new
    Apply()
  end
  local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y - 4)
  Button("-", x + 170, y, 24, function() Change(-step) end)
  Button("+", x + 196, y, 24, function() Change(step) end)
  widgets[#widgets + 1] = function() text:SetText(label .. ": |cffb48cff" .. db[key] .. "|r") end
end

local TIMER_TEXT = { auto = "Timers: with haste", game = "Timers: the game's", ours = "Timers: all ours" }
local NEXT = { auto = "game", game = "ours", ours = "auto" }

local function BuildPanel()
  panel = CreateFrame("Frame", "CursiveOctoOptions", UIParent, "BackdropTemplate")
  panel:SetSize(500, 545)
  panel:SetPoint("CENTER")
  panel:SetFrameStrata("DIALOG")
  panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  panel:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
  panel:SetBackdropBorderColor(0.25, 0.25, 0.35, 1)
  panel:SetMovable(true)
  panel:SetClampedToScreen(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  tinsert(UISpecialFrames, "CursiveOctoOptions")
  local bar = panel:CreateTexture(nil, "ARTWORK")
  bar:SetColorTexture(0.22, 0.08, 0.38, 1)
  bar:SetPoint("TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", -1, -1)
  bar:SetHeight(28)
  local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head:SetPoint("TOPLEFT", 12, -9)
  head:SetText("Cursive Octo - Settings (v2.4)")
  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)

  local left = { { "Show title", "title" }, { "Lock position", "locked" }, { "Click a row to target", "rowclick" }, { "Keep enemies out of sight", "keep" }, { "Also enemies not fighting", "all" },
    { "Always show current target", "target" }, { "Targeting arrow", "arrow" }, { "Raid icons", "marks" },
    { "Unit name", "names" }, { "Health number", "hp" }, { "Flash when expiring", "flash" }, { "Decimals under 10 s", "decimals" },
    { "Ghost icon when missing", "ghosts" } }
  for i, o in ipairs(left) do Check(o[1], o[2], 14, -14 - i * 24) end
  local right = { { "Scale", "scale", 0.5, 2, 0.1 }, { "Bar width", "width", 30, 200, 5 }, { "Bar height", "height", 10, 30, 1 },
    { "Icon size", "icon", 10, 32, 1 }, { "Raid icon size", "mark", 10, 30, 1 }, { "Spacing", "spacing", 0, 10, 1 },
    { "Name/HP text", "textsize", 8, 20, 1 }, { "Timer text", "timersize", 6, 20, 1 }, { "Max rows", "maxrow", 1, MAX_ROWS, 1 } }
  for i, o in ipairs(right) do Stepper(o[1], o[2], 256, -14 - i * 24, o[3], o[4], o[5]) end
  for i, o in ipairs({ { "Pointing at a row lights its enemy", "beacon" }, { "Rapid Deterioration (haste)", "haste" }, { "DoTs above the enemies", "plates" } }) do Check(o[1], o[2], 256, -290 - i * 24) end
  Stepper("  Their size", "plateicon", 256, -388, 10, 40, 1)
  Stepper("  Their height", "platey", 256, -412, -80, 120, 2)

  local head2 = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head2:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -360)
  head2:SetText("Spells, from left to right")
  for n = 1, #COLUMNS do
    local y = -358 - n * 24
    local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    c:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
    c:SetScript("OnClick", function() local k = db.order[n] db.show[k] = not db.show[k] Apply() RefreshPanel() end)
    local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", c, "RIGHT", 2, 0)
    local function Move(by)
      local to = n + by
      if to < 1 or to > #db.order then return end
      db.order[n], db.order[to] = db.order[to], db.order[n]
      Apply()
    end
    Button("Up", 150, y, 34, function() Move(-1) end)
    Button("Down", 186, y, 46, function() Move(1) end)
    widgets[#widgets + 1] = function()
      local k = db.order[n]
      c:SetChecked(db.show[k] and true or false)
      for _, col in ipairs(COLUMNS) do if col.key == k then text:SetText(n .. ". " .. col.name) end end
    end
  end

  local timers = Button("", 256, -262, 220, function() db.timers = NEXT[db.timers] end)
  widgets[#widgets + 1] = function() timers:SetText(TIMER_TEXT[db.timers]) end
  Button("Test mode", 256, -286, 108, function() SetTest(not testing) end)
  Button("Compare timers", 368, -286, 108, function() SlashCmdList.CURSIVE("compare") end)
  local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 14, 12)
  hint:SetText("Enemies are found through their nameplates: keep them on (V).")
  panel:Hide()
end

--[[-------------------------------------------------------------------------
  Events
---------------------------------------------------------------------------]]

local ev = CreateFrame("Frame")
local handlers, missing, blocked = {}, {}, {}

-- The settings of the guild's warlock, as on his screenshots.
local DEFAULTS = { scale = 1.2, width = 105, height = 16, icon = 19, mark = 16, spacing = 4, textsize = 9, timersize = 8, maxrow = 10,
  title = true, locked = false, all = false, keep = true, rowclick = true, beacon = true, plates = false, plateicon = 18, platey = 4, target = true, arrow = true, marks = true, names = true, hp = true, flash = true,
  decimals = false, ghosts = false, haste = true, immolate = false, timers = "auto" }

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  CursiveOctoDB = CursiveOctoDB or {}
  db = CursiveOctoDB
  for key, value in pairs(DEFAULTS) do if db[key] == nil then db[key] = value end end
  db.learned = db.learned or {}
  if type(db.show) ~= "table" then
    db.show = { corruption = true, agony = true, siphon = true, curse = true, immolate = db.immolate and true or false }
  end
  ReadOrder()
end

function handlers.PLAYER_LOGIN()
  if not db then handlers.ADDON_LOADED(ADDON) end
  ReadHaste()
  if InCombatLockdown() then Print("starts when combat ends.") else Setup() end
  if errors["aura container"] then Print("|cffff6060display problem|r: type /cursive debug and send the result.")
  else Print("Octo v2.4 loaded. /cursive for options.") end
end

function handlers.PLAYER_REGEN_DISABLED()
  StopMoving()
  if testing then testing = false Layout() PaintDemo() end
end

function handlers.PLAYER_REGEN_ENABLED()
  if not ready then Setup() end
  Arrange()
  clicks.stuck = false
  AdoptAll()
end

handlers.PLAYER_TARGET_CHANGED = Arrange

function handlers.NAME_PLATE_UNIT_ADDED(token)
  if ready and type(token) == "string" and not IsSecret(token) then Adopt(token) end
  Arrange()
  for _, row in ipairs(rows) do if row.unit == token and not row.away then RefreshRow(row) end end
end

function handlers.NAME_PLATE_UNIT_REMOVED(token)
  if type(token) ~= "string" or IsSecret(token) then return end
  for _, spot in pairs(spots) do if spot.token == token then spot.token = nil MoveSpot(spot) end end
  records[token .. ":" .. (serial[token] or 0)] = nil
  serial[token] = (serial[token] or 0) + 1
end

-- The game names the dead, on screen or not.
local function Dead(guid)
  if type(guid) ~= "string" or IsSecret(guid) then return end
  died[guid], records[guid] = GetTime(), nil
  for _, row in ipairs(rows) do if row.key == guid then Release(row) end end
end
function handlers.UNIT_DIED(guid) Dead(guid) end
function handlers.PARTY_KILL(_, guid) Dead(guid) end

function handlers.UNIT_SPELLCAST_SENT(unit, _, castGUID)
  if unit == "player" and castGUID ~= nil and not IsSecret(castGUID) then sent[castGUID] = TargetKey() end
end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, id) if unit == "player" and ready then OnCast(castGUID, id) end end
function handlers.UNIT_SPELLCAST_CHANNEL_START(unit, _, id)
  if unit ~= "player" or id == nil or IsSecret(id) then return end
  if HARVEST[id] or SpellName(id) == "Dark Harvest" then StartHarvest() end
end
function handlers.UNIT_SPELLCAST_CHANNEL_STOP(unit) if unit == "player" and channel then StopHarvest() end end
function handlers.UNIT_COMBAT(unit, action, _, _, school) if unit == "target" then OnUnitCombat(action, school) end end
handlers.UNIT_SPELL_HASTE = function(unit) if unit == "player" then ReadHaste() end end
function handlers.ADDON_ACTION_FORBIDDEN(addon, func) if addon == ADDON then blocked[#blocked + 1] = tostring(func) end end
handlers.ADDON_ACTION_BLOCKED = handlers.ADDON_ACTION_FORBIDDEN

ev:SetScript("OnEvent", function(_, event, ...)
  if db or event == "ADDON_LOADED" then handlers[event](...) end
end)
local PLAYER_ONLY = { UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_CHANNEL_START = true,
  UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_SPELL_HASTE = true }
for event in pairs(handlers) do
  local ok
  if PLAYER_ONLY[event] then ok = pcall(ev.RegisterUnitEvent, ev, event, "player")
  elseif event == "UNIT_COMBAT" then ok = pcall(ev.RegisterUnitEvent, ev, event, "target")
  else ok = pcall(ev.RegisterEvent, ev, event) end
  if not ok then missing[#missing + 1] = event end
end

local acc, sweep = 0, 0
ev:SetScript("OnUpdate", function(_, elapsed)
  if ready and not testing then PaintSpots() end
  acc = acc + (elapsed or 0)
  if acc < 0.1 or not ready then return end
  acc = 0
  local now = GetTime()
  if not testing then
    Arrange()
    for p = 1, db.maxrow do if rows[p].btn:IsShown() then PaintRow(rows[p], now) end end
    PaintBeacon(now)
  end
  if now - sweep > 5 then
    sweep = now
    for guid, at in pairs(died) do if now - at > 60 then died[guid] = nil end end
    for enemy, recs in pairs(records) do
      for key, rec in pairs(recs) do if Remaining(rec, now) <= 0 then recs[key] = nil end end
      if next(recs) == nil then records[enemy] = nil end
    end
    if not InCombatLockdown() then sent = {} end
  end
end)

SLASH_CURSIVE1 = "/cursive"
SlashCmdList["CURSIVE"] = function(msg)
  if not db then return end
  local cmd = (msg or ""):lower():match("^%s*(%S*)")
  if cmd == "" or cmd == "options" then
    if not panel then BuildPanel() end
    if panel:IsShown() then panel:Hide() else RefreshPanel() panel:Show() end
  elseif cmd == "test" then
    SetTest(not testing)
  elseif cmd == "compare" then
    compare = not compare
    Apply()
    Print(compare and "ours on the icon, the game's below it. The right one reaches 0 when the icon disappears." or "compare off.")
  elseif cmd == "reset" then
    db.x, db.y = nil, nil
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", -240, 120)
    Print("position reset.")
  elseif cmd == "debug" then
    local shown = 0
    for _, row in ipairs(rows) do if row.btn:IsShown() then shown = shown + 1 end end
    Print(("v2.4 | ready %s | rows %d | drawn by the game %d of %d"):format(tostring(ready), shown, native.built, MAX_ROWS * #COLUMNS * 2))
    local plates, foes, fighting, tests = 0, 0, 0, 0
    for i = 1, TOKENS do
      local unit = "nameplate" .. i
      if UnitExists(unit) then
        plates = plates + 1
        if Safe(UnitCanAttack, "player", unit) ~= false then foes = foes + 1 end
        if Safe(UnitAffectingCombat, unit) ~= false then fighting = fighting + 1 end
        if Wanted(unit, InCombatLockdown()) then tests = tests + 1 end
      end
    end
    local away, alias = 0, 0
    for _, row in ipairs(rows) do if row.away then away = away + 1 if row.alias then alias = alias + 1 end end end
    local taken, all = 0, 0
    for _, spot in pairs(spots) do if spot.token then all = all + 1 if spot.taken then taken = taken + 1 end end end
    Print(("  click on rows: %s | nameplates ready %d of %d | moves in combat: %s"):format(db.rowclick and "on" or "off", taken, all, clicks.stuck and "REFUSED" or "ok"))
    Print(("  out of sight: %d, health known for %d"):format(away, alias))
    Print(("  nameplates %d | attackable %d | fighting %d | wanted %d | you fight: %s"):format(plates, foes, fighting, tests, tostring(InCombatLockdown())))
    Print(("  spell haste read: %s | timers: %s"):format(haste and ("%.1f%%"):format(haste) or "no", db.timers))
    for i = 1, 3 do
      local col, top = COLUMNS[i], 0
      for id in pairs(col.set or {}) do
        if type(Safe(C_SpellBook and C_SpellBook.IsSpellKnown, id)) == "boolean" and Safe(C_SpellBook.IsSpellKnown, id) and id > top then top = id end
      end
      if top > 0 then Print(("  %s (%d): %.1f s, %s"):format(col.name, top, Duration(col, top))) else Print("  " .. col.name .. ": not known") end
    end
    Print(("  casts seen: %d, last: %s | target %s"):format(stats.casts, stats.last or "none",
      not UnitExists("target") and "none" or (type(Safe(UnitGUID, "target")) == "string" and "readable" or "hidden")))
    local list = {}
    for what, err in pairs(errors) do list[#list + 1] = what .. ": " .. err end
    Print("  errors: " .. (#list > 0 and table.concat(list, "; ") or "none"))
    Print("  missing events: " .. (#missing > 0 and table.concat(missing, ", ") or "none")
      .. " | blocked: " .. (#blocked > 0 and table.concat(blocked, ", ") or "none"))
  else
    Print("/cursive | test | compare | reset | debug")
  end
end
