--[[-------------------------------------------------------------------------
  Rinse Octo - dispell de groupe et de raid pour OctoForever (interface 16001)

  D'apres Rinse 2.9 de Spit / Otari (licence MIT, voir LICENSE). Le coeur est
  reecrit : sur ce client un addon ne lit pas les debuffs en combat, et ne
  choisit pas sur qui lancer un sort.

    - Chaque joueur a une case fixe. Le JEU y dessine le debuff (cadre
      CustomAuraContainerTemplate de Blizzard), trie par type de dispell.
      L'addon ne sait pas ce qui est affiche.
    - Par-dessus, un bouton securise invisible lance le sort sur ce joueur.
      Ses reglages ne changent que hors combat.
---------------------------------------------------------------------------]]

local ADDON = ...
local db

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff3399ffRinse|r : " .. tostring(msg))
end

local function IsSecret(v) return (issecretvalue and issecretvalue(v)) and true or false end

-- La valeur si elle est lisible, sinon nil.
local function Safe(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if ok and not IsSecret(v) then return v end
end

local function Short(err)
  if IsSecret(err) then return "refuse" end
  return (tostring(err):gsub("^.-:%d+: ", ""):sub(1, 110))
end

--[[-------------------------------------------------------------------------
  Les sorts : une action par bouton de souris (gauche, droit)
---------------------------------------------------------------------------]]

-- Dans chaque action, le premier sort connu gagne.
local CLASS_SPELLS = {
  DRUID   = { { types = { "Curse" },  { "Remove Curse", 2782 } },
              { types = { "Poison" }, { "Abolish Poison", 2893 }, { "Cure Poison", 8946 } } },
  PALADIN = { { { "Cleanse", 4987, types = { "Magic", "Poison", "Disease" } }, { "Purify", 1152, types = { "Poison", "Disease" } } } },
  PRIEST  = { { types = { "Magic" },   { "Dispel Magic", 988, 527 } },
              { types = { "Disease" }, { "Abolish Disease", 552 }, { "Cure Disease", 528 } } },
  SHAMAN  = { { types = { "Poison" },  { "Cure Poison", 526 } },
              { types = { "Disease" }, { "Cure Disease", 2870 } } },
  MAGE    = { { types = { "Curse" },   { "Remove Lesser Curse", 475 } } },
  WARLOCK = { { types = { "Magic" },   { "Devour Magic", 19736, 19734, 19731, 19505 } } },
}

local TYPES = { "Curse", "Poison", "Magic", "Disease" }
local COLORS = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.65, 0.1, 1 }, Poison = { 0, 0.75, 0.1 }, Disease = { 0.7, 0.45, 0 } }

local playerClass
local actions = {}   -- [1] = clic gauche, [2] = clic droit : { spell, types }

local function Knows(entry)
  local bank = Enum and Enum.SpellBookSpellBank
  for i = 2, #entry do
    if Safe(C_SpellBook and C_SpellBook.IsSpellKnown, entry[i]) then return true end
    if playerClass == "WARLOCK" and bank and Safe(C_SpellBook and C_SpellBook.IsSpellKnown, entry[i], bank.Pet) then return true end
  end
  -- Par son nom, le client ne trouve que les sorts du grimoire.
  return type(Safe(C_Spell and C_Spell.GetSpellInfo, entry[1])) == "table"
end

local function ResolveSpells()
  actions = {}
  for _, action in ipairs(CLASS_SPELLS[playerClass] or {}) do
    for _, entry in ipairs(action) do
      if Knows(entry) then
        actions[#actions + 1] = {
          spell = Safe(C_Spell and C_Spell.GetSpellName, entry[2]) or entry[1],
          types = entry.types or action.types,
        }
        break
      end
    end
  end
end

-- Les types affiches : ceux que ta classe enleve, moins ceux que tu as coches "cacher".
local function ShownTypes()
  local set = {}
  for _, action in ipairs(actions) do
    for _, t in ipairs(action.types) do
      if not db.hide[t] then set[t] = true end
    end
  end
  return set
end

-- [condition] : allie vivant. En druide, on sort de la forme d'abord ; si la
-- cible n'est pas valable, on reste en forme.
local function MacroFor(unit, spell)
  local text = "/cast [@" .. unit .. ",help,nodead] " .. spell
  if playerClass == "DRUID" and db.unshift then
    text = "/cancelform [@" .. unit .. ",help,nodead,form:1/2/3/4]\n" .. text
  end
  return text
end

--[[-------------------------------------------------------------------------
  La fenetre
---------------------------------------------------------------------------]]

local root = CreateFrame("Frame", "RinseOctoFrame", UIParent)
root:SetSize(22, 22)
root:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
root:SetMovable(true)
root:SetClampedToScreen(true)

local grip = CreateFrame("Frame", nil, root)
grip:SetHeight(16)
grip:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 0, 2)
grip:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 0, 2)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
local gripBg = grip:CreateTexture(nil, "BACKGROUND")
gripBg:SetAllPoints(grip)
gripBg:SetColorTexture(0.2, 0.6, 1, 0.7)
local gripText = grip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
gripText:SetPoint("CENTER")
gripText:SetText("Rinse")
grip:Hide()

local function SavePosition()
  local x, y = root:GetLeft(), root:GetTop()
  if type(x) == "number" and type(y) == "number" and not IsSecret(x) and not IsSecret(y) then db.x, db.y = x, y end
end

local moving = false
local function StopMoving()
  if not moving then return end
  moving = false
  root:StopMovingOrSizing()
  SavePosition()
end
grip:SetScript("OnDragStart", function()
  if InCombatLockdown() then return end
  moving = true
  root:StartMoving()
end)
grip:SetScript("OnDragStop", StopMoving)

-- Le pseudo et les sorts, au survol d'une case.
local tip = CreateFrame("Frame", nil, UIParent)
tip:SetSize(10, 10)
tip:SetFrameStrata("TOOLTIP")
tip.name = tip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
tip.name:SetPoint("BOTTOM", tip, "BOTTOM", 0, 12)
tip.help = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
tip.help:SetPoint("BOTTOM", tip, "BOTTOM", 0, 0)
tip:Hide()

--[[-------------------------------------------------------------------------
  Les cases
---------------------------------------------------------------------------]]

local cells = {}      -- [unite] = case
local active = {}     -- les cases affichees, dans l'ordre
local native = { built = 0 }
local testing, unlocked = false, false

local function TimeFormatter()
  local ok, options = pcall(function()
    local fmt = C_StringUtil.CreateNumericRuleFormatter()
    fmt:SetBreakpoints({
      { threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Up, format = "%.0f" },
      { threshold = 60, format = "%.0fm", components = { { div = 60, step = 1, rounding = Enum.NumericRuleFormatRounding.Up } } },
    })
    return { textFormatter = fmt }
  end)
  if ok then return options end
  native.text = Short(options)
end

local function BorderOptions()
  local map = {}
  for t, c in pairs(COLORS) do map[t] = CreateColor(c[1], c[2], c[3], 1) end
  return { style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset, customDispelColorMap = map }
end

-- Ce que le jeu remplit. Tout s'accroche a des cadres a nous (iconAt, nameAt,
-- timeAt) : on change la disposition sans toucher au bouton du jeu.
local function DressButton(cell, button)
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", cell.f, "TOPLEFT")
  button:SetPoint("BOTTOMRIGHT", cell.f, "BOTTOMRIGHT")
  pcall(button.SetMouseClickEnabled, button, false)
  pcall(button.EnableMouseMotion, button, false)

  local border = button:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(cell.iconAt)
  border:SetTexture("Interface\\Buttons\\WHITE8X8")
  local ok, err = pcall(function() button:AddDispelTypeTexture(border, BorderOptions()) end)
  if not ok then border:Hide() native.border = Short(err) end

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", cell.iconAt, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", cell.iconAt, "BOTTOMRIGHT", -2, 2)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button:SetIcon(icon)

  local time = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  time:SetPoint("CENTER", cell.timeAt, "CENTER")
  if not pcall(button.SetDurationText, button, time, TimeFormatter()) then pcall(button.SetDurationText, button, time) end

  local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  count:SetPoint("BOTTOMRIGHT", cell.iconAt, "BOTTOMRIGHT", 2, -2)
  pcall(button.SetApplicationCount, button, count)

  cell.name = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.name:SetPoint("LEFT", cell.nameAt, "LEFT")
  cell.name:SetPoint("RIGHT", cell.nameAt, "RIGHT")
  cell.name:SetJustifyH("LEFT")
  cell.name:SetWordWrap(false)
end

local function CreateCell(unit)
  local cell = { unit = unit }
  cell.f = CreateFrame("Frame", nil, root)
  cell.bg = cell.f:CreateTexture(nil, "BACKGROUND")
  cell.bg:SetAllPoints(cell.f)
  cell.iconAt = CreateFrame("Frame", nil, cell.f)
  cell.iconAt:SetPoint("TOPLEFT")
  cell.timeAt = CreateFrame("Frame", nil, cell.f)
  cell.nameAt = CreateFrame("Frame", nil, cell.f)
  cell.nameAt:SetPoint("TOPLEFT", cell.iconAt, "TOPRIGHT", 4, 0)

  -- vis porte ce qui se voit : on le rend transparent hors de portee.
  cell.vis = CreateFrame("Frame", nil, cell.f)
  cell.vis:SetAllPoints(cell.f)

  -- Exemple, pour les modes test et deverrouille.
  cell.demo = CreateFrame("Frame", nil, cell.f)
  cell.demo:SetAllPoints(cell.f)
  cell.demo.border = cell.demo:CreateTexture(nil, "BACKGROUND")
  cell.demo.border:SetAllPoints(cell.iconAt)
  cell.demo.icon = cell.demo:CreateTexture(nil, "ARTWORK")
  cell.demo.icon:SetPoint("TOPLEFT", cell.iconAt, "TOPLEFT", 2, -2)
  cell.demo.icon:SetPoint("BOTTOMRIGHT", cell.iconAt, "BOTTOMRIGHT", -2, 2)
  cell.demo.time = cell.demo:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  cell.demo.time:SetPoint("CENTER", cell.timeAt, "CENTER")
  cell.demo.name = cell.demo:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.demo.name:SetPoint("LEFT", cell.nameAt, "LEFT")
  cell.demo:Hide()

  local ok, c = pcall(CreateFrame, "AuraContainer", nil, cell.vis, "CustomAuraContainerTemplate")
  if ok and c then
    cell.container = c
    c:SetSize(1, 1)
    c:SetPoint("CENTER", cell.vis, "CENTER")
    local dressed, dressErr
    local okS, err = pcall(c.AddAuraSlot, c, "debuff", "HARMFUL", {
      candidateFilters = { includeDispelTypes = ShownTypes() },
      initializeFrame = function(button) dressed, dressErr = pcall(DressButton, cell, button) end,
    })
    if not okS then native.error = Short(err) elseif not dressed then native.error = Short(dressErr) else native.built = native.built + 1 end
    pcall(c.SetUnit, c, unit)
  else
    native.error = Short(c)
  end

  -- Le bouton securise, devant tout le reste, sans aucun dessin.
  local btn = CreateFrame("Button", nil, cell.f, "SecureActionButtonTemplate")
  btn:SetAllPoints(cell.f)
  btn:SetFrameLevel(cell.f:GetFrameLevel() + 30)
  btn:RegisterForClicks("AnyUp")
  btn:SetAttribute("useOnKeyDown", false)
  btn:SetAttribute("unit", unit)     -- pour que le jeu voie ce joueur "sous la souris"
  btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  btn:HookScript("OnEnter", function()
    tip.name:SetText(testing and (cell.demoName or unit) or UnitName(unit))
    tip.help:SetText(cell.help or "")
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOM", btn, "TOP", 0, 4)
    tip:Show()
  end)
  btn:HookScript("OnLeave", function() tip:Hide() end)
  cell.btn = btn

  cells[unit] = cell
  return cell
end

local MOUSE = { "Clic gauche", "Clic droit" }

local function ArmButton(cell)
  local help = {}
  for i = 1, 2 do
    local action = actions[i]
    cell.btn:SetAttribute("type" .. i, action and "macro" or nil)
    cell.btn:SetAttribute("macrotext" .. i, action and MacroFor(cell.unit, action.spell) or nil)
    if action then help[#help + 1] = MOUSE[i] .. " : " .. action.spell end
  end
  cell.help = table.concat(help, "   ")
end

-- Les deux touches "sous la souris" : cases de Rinse et cadres du jeu.
local hover = {}
for i = 1, 2 do
  local b = CreateFrame("Button", "RinseHover" .. i, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyDown")
  b:SetAttribute("useOnKeyDown", true)
  hover[i] = b
end

local function ArmHover()
  for i, b in ipairs(hover) do
    local action = actions[i]
    b:SetAttribute("type", action and "macro" or nil)
    b:SetAttribute("macrotext", action and MacroFor("mouseover", action.spell) or nil)
    _G["BINDING_NAME_CLICK RinseHover" .. i .. ":LeftButton"] =
      "Sous la souris : " .. (action and action.spell or "(aucun sort)")
  end
end

--[[-------------------------------------------------------------------------
  Qui va ou
---------------------------------------------------------------------------]]

local function InRaid() return Safe(IsInRaid) and true or false end

local function Skipped(unit)
  local name = Safe(UnitName, unit)
  return type(name) == "string" and db.skip[name:lower()] or false
end

-- Une liste de colonnes, chacune une liste d'unites.
local function Roster()
  local columns = {}
  if testing then
    for g = 1, 8 do
      columns[g] = {}
      for i = 1, 5 do columns[g][i] = "raid" .. ((g - 1) * 5 + i) end
    end
    return columns, true
  end

  local raid, pets = InRaid(), {}
  if raid then
    local groups = {}
    for i = 1, 40 do
      local unit = "raid" .. i
      if UnitExists(unit) then
        local ok, _, _, subgroup = pcall(GetRaidRosterInfo, i)
        if not ok or type(subgroup) ~= "number" or IsSecret(subgroup) then subgroup = math.ceil(i / 5) end
        groups[subgroup] = groups[subgroup] or {}
        if not Skipped(unit) then table.insert(groups[subgroup], unit) end
        if UnitExists("raidpet" .. i) then pets[#pets + 1] = "raidpet" .. i end
      end
    end
    for g = 1, 8 do if groups[g] and #groups[g] > 0 then columns[#columns + 1] = groups[g] end end
  else
    local column = {}
    for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
      if UnitExists(unit) then
        if not Skipped(unit) then column[#column + 1] = unit end
        local pet = unit == "player" and "pet" or unit:gsub("party", "partypet")
        if UnitExists(pet) then pets[#pets + 1] = pet end
      end
    end
    columns[1] = column
  end

  if db.pets then
    for i, pet in ipairs(pets) do
      if (i - 1) % 5 == 0 then columns[#columns + 1] = {} end
      table.insert(columns[#columns], pet)
    end
  end
  return columns, raid
end

local DEMO = {
  { "Curse", "Interface\\Icons\\Spell_Shadow_CurseOfTounges" },
  { "Poison", "Interface\\Icons\\Spell_Nature_CorrosiveBreath" },
  { "Magic", "Interface\\Icons\\Spell_Frost_FrostNova" },
  { "Disease", "Interface\\Icons\\Spell_Shadow_CallofBone" },
}

local function SetName(cell, named)
  if not cell.name then return end
  if not named then pcall(cell.name.SetText, cell.name, "") return end
  pcall(cell.name.SetText, cell.name, UnitName(cell.unit))
  local ok, _, class = pcall(UnitClass, cell.unit)
  local color = ok and class and not IsSecret(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if color then pcall(cell.name.SetTextColor, cell.name, color.r, color.g, color.b)
  else pcall(cell.name.SetTextColor, cell.name, 1, 1, 1) end
end

local function RefreshAuras(cell)
  if not cell.container then return end
  pcall(cell.container.SetEnabled, cell.container, not testing and UnitExists(cell.unit) and true or false)
  pcall(cell.container.UpdateAllAuras, cell.container)
end

local pending = false

local function Layout()
  if not db then return end
  if InCombatLockdown() then
    pending = true
    -- Rien ne bouge en combat, mais les debuffs et les noms restent justes.
    for _, cell in ipairs(active) do RefreshAuras(cell) SetName(cell, cell.named) end
    return
  end
  pending = false

  local columns, raid = Roster()
  local named = not raid or db.raidnames
  local h, gap = 22, 2
  local w = named and 120 or h
  local shown, rows = {}, 1
  local types = ShownTypes()
  active = {}

  for x, column in ipairs(columns) do
    rows = math.max(rows, #column)
    for y, unit in ipairs(column) do
      local cell = cells[unit] or CreateCell(unit)
      shown[unit] = true
      active[#active + 1] = cell
      cell.named = named

      cell.f:ClearAllPoints()
      cell.f:SetPoint("TOPLEFT", root, "TOPLEFT", (x - 1) * (w + gap), -(y - 1) * (h + gap))
      cell.f:SetSize(w, h)
      cell.iconAt:SetSize(h, h)
      cell.nameAt:SetSize(math.max(w - h - 32, 1), h)
      cell.timeAt:ClearAllPoints()
      cell.timeAt:SetSize(h, h)
      if named then cell.timeAt:SetPoint("RIGHT", cell.f, "RIGHT", -2, 0) else cell.timeAt:SetPoint("CENTER", cell.iconAt, "CENTER") end
      cell.bg:SetColorTexture(0, 0, 0, (unlocked or testing) and 0.6 or (db.background and 0.3 or 0))

      if cell.container then
        pcall(cell.container.SetAuraSlotCandidateFilters, cell.container, "debuff", { includeDispelTypes = types })
      end
      ArmButton(cell)
      SetName(cell, named)
      RefreshAuras(cell)

      -- En test, un joueur sur quatre ; deverrouille, tout le monde.
      local n = (x - 1) * 5 + y
      if (testing and (n * 7) % 4 == 0) or (unlocked and not testing) then
        local d = DEMO[n % 4 + 1]
        local c = COLORS[d[1]]
        cell.demoName = testing and ("Joueur" .. n) or nil
        cell.demo.border:SetColorTexture(c[1], c[2], c[3], 1)
        cell.demo.icon:SetTexture(d[2])
        cell.demo.time:SetText(tostring(n % 9 + 3))
        if named then cell.demo.name:SetText(cell.demoName or UnitName(unit)) else cell.demo.name:SetText("") end
        cell.demo:Show()
      else
        cell.demoName = testing and ("Joueur" .. n) or nil
        cell.demo:Hide()
      end
      cell.f:Show()
    end
  end

  for unit, cell in pairs(cells) do
    if not shown[unit] then
      cell.f:Hide()
      if cell.container then pcall(cell.container.SetEnabled, cell.container, false) end
    end
  end

  root:SetScale(db.scale)
  root:SetSize(math.max(#columns, 1) * (w + gap) - gap, rows * (h + gap) - gap)
  if db.x then
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.x, db.y)
  end
  if unlocked or testing then grip:Show() else grip:Hide() end
  if (db.window or unlocked or testing) and #actions > 0 then root:Show() else root:Hide() end
  ArmHover()
end

-- Hors de portee, mort ou deconnecte : la case palit.
local function UpdateRange()
  if #actions == 0 then return end
  for _, cell in ipairs(active) do
    local far = Safe(C_Spell and C_Spell.IsSpellInRange, actions[1].spell, cell.unit) == false
      or Safe(UnitIsDeadOrGhost, cell.unit) == true
      or Safe(UnitIsConnected, cell.unit) == false
    if far ~= cell.far then
      cell.far = far
      cell.vis:SetAlpha(far and 0.35 or 1)
    end
  end
end

--[[-------------------------------------------------------------------------
  Options
---------------------------------------------------------------------------]]

local function Locked()
  if InCombatLockdown() then Print("pas en combat : le jeu bloque les boutons. Ce sera applique juste apres.") end
end
local function Apply() Locked() Layout() end

local panel
local checks = {}
local TYPE_FR = { Curse = "Curse (malediction)", Poison = "Poison", Magic = "Magic (magie)", Disease = "Disease (maladie)" }

local function SetScale(n)
  n = math.floor(math.max(0.5, math.min(3, n)) * 10 + 0.5) / 10
  if db.x then db.x, db.y = db.x * db.scale / n, db.y * db.scale / n end
  db.scale = n
  Apply()
end

local function RefreshPanel()
  if not panel then return end
  for _, c in ipairs(checks) do c:SetChecked(c.get() and true or false) end
  panel.scale:SetText(("Taille : %.1f"):format(db.scale))
  local names = {}
  for _, name in pairs(db.skip) do names[#names + 1] = name end
  table.sort(names)
  panel.skip:SetText("Ignores : " .. (#names > 0 and table.concat(names, ", ") or "personne"))
end

local function AddCheck(label, x, y, get, set)
  local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  c:SetSize(24, 24)
  c:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
  local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("LEFT", c, "RIGHT", 2, 0)
  text:SetText(label)
  c.get = get
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) Apply() RefreshPanel() end)
  checks[#checks + 1] = c
end

local function AddButton(label, x, y, w, fn)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
  b:SetText(label)
  b:SetScript("OnClick", function() fn() RefreshPanel() end)
end

local function SkipName(name)
  if type(name) ~= "string" or name == "" then return end
  local key = name:lower()
  if db.skip[key] then db.skip[key] = nil Print(name .. " n'est plus ignore.")
  else db.skip[key] = name Print(name .. " est ignore.") end
  Apply()
end

local function SkipTarget()
  local name = Safe(UnitName, "target")
  if type(name) ~= "string" then return Print("prends d'abord un joueur en cible.") end
  SkipName(name)
end

local function SetTest(on) testing = on unlocked = unlocked or on if not on then unlocked = false end Layout() end

local function BuildPanel()
  panel = CreateFrame("Frame", "RinseOctoOptions", UIParent, "BackdropTemplate")
  panel:SetSize(400, 330)
  panel:SetPoint("CENTER")
  panel:SetFrameStrata("DIALOG")
  panel:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -12)
  title:SetText("Rinse Octo")
  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  tinsert(UISpecialFrames, "RinseOctoOptions")

  for i, t in ipairs(TYPES) do
    AddCheck(TYPE_FR[t], 16, -16 - i * 26, function() return not db.hide[t] end, function(v) db.hide[t] = not v or nil end)
  end
  local function Bind(key) return function() return db[key] end, function(v) db[key] = v end end
  AddCheck("Afficher la fenetre", 200, -42, Bind("window"))
  AddCheck("Pseudos en raid", 200, -68, Bind("raidnames"))
  AddCheck("Familiers", 200, -94, Bind("pets"))
  AddCheck("Fond des cases", 200, -120, Bind("background"))
  AddCheck("Druide : quitter la forme", 200, -146, Bind("unshift"))

  AddButton("Deplacer / verrouiller", 16, -182, 170, function() SlashCmdList.RINSE(unlocked and "lock" or "unlock") end)
  AddButton("Test raid 40", 200, -182, 110, function() SlashCmdList.RINSE("test") end)
  panel.scale = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  panel.scale:SetPoint("TOPLEFT", 20, -217)
  AddButton("-", 110, -212, 30, function() SetScale(db.scale - 0.1) end)
  AddButton("+", 145, -212, 30, function() SetScale(db.scale + 0.1) end)
  AddButton("Ignorer ma cible", 16, -242, 170, SkipTarget)
  AddButton("Vider la liste", 200, -242, 110, function() db.skip = {} Apply() end)
  panel.skip = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.skip:SetPoint("TOPLEFT", 20, -272)
  panel.skip:SetWidth(360)
  panel.skip:SetJustifyH("LEFT")
  local keys = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  keys:SetPoint("BOTTOMLEFT", 20, 14)
  keys:SetText("Touches de dispell sous la souris : Echap > Raccourcis > Rinse")
  panel:Hide()
end

--[[-------------------------------------------------------------------------
  Evenements
---------------------------------------------------------------------------]]

local ev = CreateFrame("Frame")
local handlers, missing, blocked = {}, {}, {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  RinseOctoDB = RinseOctoDB or {}
  db = RinseOctoDB
  db.scale = db.scale or 1
  db.hide = db.hide or {}
  db.skip = db.skip or {}
  for key, default in pairs({ window = true, raidnames = false, pets = false, background = true, unshift = true }) do
    if db[key] == nil then db[key] = default end
  end
end

local function Refresh() ResolveSpells() Layout() end

function handlers.PLAYER_LOGIN()
  if not db then handlers.ADDON_LOADED(ADDON) end
  playerClass = select(2, UnitClass("player"))
  if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
  Refresh()
  if native.error then Print("|cffff6060probleme d'affichage|r : tape /rinse debug et envoie le resultat.")
  else Print("v3.0 charge. /rinse pour les options.") end
end

handlers.PLAYER_ENTERING_WORLD = function() Refresh() end
handlers.GROUP_ROSTER_UPDATE = function() Layout() end
handlers.SPELLS_CHANGED = function() if playerClass and db and not InCombatLockdown() then Refresh() end end
handlers.UNIT_PET = function() if db and db.pets and playerClass then Layout() end end
handlers.PLAYER_REGEN_ENABLED = function() if pending then Refresh() end end
-- Arrive juste avant le verrouillage : derniere occasion de quitter le mode test.
handlers.PLAYER_REGEN_DISABLED = function()
  StopMoving()
  if testing or unlocked then testing, unlocked = false, false Layout() end
end
handlers.ADDON_ACTION_FORBIDDEN = function(addon, func) if addon == ADDON then blocked[#blocked + 1] = tostring(func) end end
handlers.ADDON_ACTION_BLOCKED = handlers.ADDON_ACTION_FORBIDDEN

ev:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
for event in pairs(handlers) do
  if not pcall(ev.RegisterEvent, ev, event) then missing[#missing + 1] = event end
end

local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + (elapsed or 0)
  if acc < 0.25 then return end
  acc = 0
  if db and not testing and root:IsShown() then UpdateRange() end
end)

--[[-------------------------------------------------------------------------
  Commandes
---------------------------------------------------------------------------]]

local commands = {}

function commands.options()
  if not panel then BuildPanel() end
  if panel:IsShown() then panel:Hide() else RefreshPanel() panel:Show() end
end
commands[""] = commands.options

function commands.unlock()
  if InCombatLockdown() then return Print("pas en combat.") end
  unlocked = true Layout() Print("glisse la barre bleue, puis /rinse lock.")
end
function commands.lock() testing, unlocked = false, false Apply() Print("verrouille.") end
function commands.test()
  if InCombatLockdown() then return Print("pas en combat.") end
  SetTest(not testing) Print(testing and "raid de 40 fictif. /rinse test pour l'enlever." or "test termine.")
end
function commands.scale(val)
  if not tonumber(val) then return Print("usage : /rinse scale 1.2") end
  SetScale(tonumber(val)) Print("taille " .. db.scale)
end
function commands.skip(val) if val ~= "" then SkipName(val:sub(1, 1):upper() .. val:sub(2)) else SkipTarget() end end
function commands.reset()
  if InCombatLockdown() then return Print("pas en combat.") end
  db.x, db.y, db.scale = nil, nil, 1
  root:ClearAllPoints()
  root:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
  Layout() Print("position et taille remises a zero.")
end

function commands.debug()
  Print(("v3.0 | %s | cases %d, dessinees par le jeu %d | erreur : %s"):format(tostring(playerClass), #active, native.built, native.error or "aucune"))
  for i, a in ipairs(actions) do Print(("  %s : %s (%s)"):format(MOUSE[i] or i, a.spell, table.concat(a.types, ", "))) end
  if #actions == 0 then Print("  aucun sort de dispell connu") end
  if native.border or native.text then Print("  bordure : " .. (native.border or "ok") .. " | texte : " .. (native.text or "ok")) end
  Print(("  raid %s | combat %s | en attente %s"):format(tostring(InRaid()), tostring(InCombatLockdown()), tostring(pending)))
  Print("  evenements absents : " .. (#missing > 0 and table.concat(missing, ", ") or "aucun")
    .. " | blocages : " .. (#blocked > 0 and table.concat(blocked, ", ") or "aucun"))
end

SLASH_RINSE1 = "/rinse"
SlashCmdList["RINSE"] = function(msg)
  if not db then return end
  local cmd, val = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
  if commands[cmd] then commands[cmd](val) if panel and panel:IsShown() then RefreshPanel() end return end
  Print("/rinse | unlock | lock | test | scale 1.2 | skip Pseudo | reset | debug")
end
