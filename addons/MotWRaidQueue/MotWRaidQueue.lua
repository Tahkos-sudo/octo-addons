--[[-------------------------------------------------------------------------
  MotW Raid Queue Octo (OctoForever, interface 16001)

  Une touche : Epines sur les tanks de la liste, puis Marque sur le raid.
  Hors combat les buffs sont lisibles : juste avant chaque appui, l'addon
  choisit le prochain joueur et prepare un bouton securise, que ta touche
  actionne. En combat le jeu interdit de lire et de choisir : la meme touche
  lance alors la Marque sur le joueur sous la souris.
---------------------------------------------------------------------------]]

local ADDON = ...
local db

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00MotW|r : " .. tostring(msg)) end
local function IsSecret(v) return (issecretvalue and issecretvalue(v)) and true or false end
local function Safe(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if ok and not IsSecret(v) then return v end
end

local KINDS = {
  thorns = { label = "Epines", fallback = "Thorns", ids = { 467, 782, 1075, 8914, 9756, 9910 } },
  mark = { label = "Marque", fallback = "Mark of the Wild", ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 },
    also = { 21849, 21850 } },     -- Gift of the Wild suffit, mais n'est jamais lance
}

local function Resolve()
  for _, k in pairs(KINDS) do
    k.set, k.names = {}, { [k.fallback] = true }
    for _, list in ipairs({ k.ids, k.also or {} }) do
      for _, id in ipairs(list) do
        k.set[id] = true
        local name = Safe(C_Spell and C_Spell.GetSpellName, id)
        if name then k.names[name] = true end
      end
    end
    k.spell = Safe(C_Spell and C_Spell.GetSpellName, k.ids[1]) or k.fallback
    k.known = type(Safe(C_Spell and C_Spell.GetSpellInfo, k.spell)) == "table"
    for _, id in ipairs(k.ids) do if Safe(C_SpellBook and C_SpellBook.IsSpellKnown, id) then k.known = true end end
  end
  KINDS.mark.names["Gift of the Wild"] = true
end

--[[-------------------------------------------------------------------------
  Qui a quoi
---------------------------------------------------------------------------]]

local done = {}      -- [buff:joueur] = nos lancers reussis, quand les buffs sont illisibles
local tried = {}     -- [buff:joueur] = dernier essai
local blind = false

-- true / false, ou nil si le jeu cache les buffs. Puis le temps restant, s'il est connu.
local function HasBuff(unit, kind)
  if Safe(C_Secrets and C_Secrets.ShouldAurasBeSecret) then return nil end
  for i = 1, 60 do
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
    if not ok or IsSecret(aura) then return nil end
    if not aura then return false end
    if IsSecret(aura.name) or IsSecret(aura.spellId) then return nil end
    if kind.set[aura.spellId] or kind.names[aura.name] then
      local ends = aura.expirationTime
      return true, not IsSecret(ends) and type(ends) == "number" and ends > 0 and ends - GetTime() or nil
    end
  end
  return false
end

local function Needs(unit, name, key)
  local has, left = HasBuff(unit, KINDS[key])
  -- Epines : on relance meme s'il l'a deja, pour repartir sur 10 minutes. Une
  -- fois par tank (plus de 9 min restantes = fait), sinon la Marque n'aurait jamais son tour.
  if key == "thorns" and has then
    if left then return left < 540 end
    local at = done[key .. ":" .. name]
    return not (at and GetTime() - at < 60)
  end
  if has == nil then
    blind = true
    local at = done[key .. ":" .. name]
    return not (at and GetTime() - at < 1500)
  end
  return not has
end

local function Units()
  local list = {}
  if Safe(IsInRaid) then
    for i = 1, 40 do if UnitExists("raid" .. i) then list[#list + 1] = "raid" .. i end end
  else
    list[1] = "player"
    for i = 1, 4 do if UnitExists("party" .. i) then list[#list + 1] = "party" .. i end end
  end
  return list
end

local queue = { thorns = {}, mark = {} }
local tanksHere = 0

local function Scan()
  queue.thorns, queue.mark, tanksHere, blind = {}, {}, 0, false
  for _, unit in ipairs(Units()) do
    local name = Safe(UnitName, unit)
    if type(name) == "string" and not Safe(UnitIsDeadOrGhost, unit) and Safe(UnitIsConnected, unit) ~= false then
      if db.tanks[name:lower()] then
        tanksHere = tanksHere + 1
        if KINDS.thorns.known and Needs(unit, name, "thorns") then table.insert(queue.thorns, { unit = unit, name = name, key = "thorns" }) end
      end
      if KINDS.mark.known and Needs(unit, name, "mark") then table.insert(queue.mark, { unit = unit, name = name, key = "mark" }) end
    end
  end
end

local function InRange(entry)
  local near = Safe(C_Spell and C_Spell.IsSpellInRange, KINDS[entry.key].spell, entry.unit)
  if near ~= nil then return near end
  return Safe(UnitIsVisible, entry.unit) ~= false
end

-- Un joueur essaye sans succes (pas en vue...) passe son tour trois secondes.
local function Next()
  for _, key in ipairs({ "thorns", "mark" }) do
    for _, entry in ipairs(queue[key]) do
      local at = tried[key .. ":" .. entry.name]
      if not (at and GetTime() - at < 3) and InRange(entry) then return entry end
    end
  end
end

--[[-------------------------------------------------------------------------
  Fenetre et bouton
---------------------------------------------------------------------------]]

local frame = CreateFrame("Frame", "MotWRaidQueueFrame", UIParent)
frame:SetSize(190, 62)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
local bg = frame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(frame)
bg:SetColorTexture(0, 0, 0, 0.7)
local counts = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
counts:SetPoint("TOP", frame, "TOP", 0, -7)
local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("BOTTOM", frame, "BOTTOM", 0, 7)

local key = CreateFrame("Button", "MotWRaidQueueKey", UIParent, "SecureActionButtonTemplate")
key:RegisterForClicks("AnyDown")
key:SetAttribute("useOnKeyDown", true)
local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
label:SetPoint("CENTER", frame, "CENTER")

local moving = false
local function StopMoving()
  if not moving then return end
  moving = false
  frame:StopMovingOrSizing()
  local point, _, rel, x, y = frame:GetPoint()
  db.point, db.rel, db.x, db.y = point, rel, x, y
end
frame:SetScript("OnDragStart", function() if not InCombatLockdown() then moving = true frame:StartMoving() end end)
frame:SetScript("OnDragStop", StopMoving)

local FORM = "/cancelform [form:1/2/3/4]\n"
local prepared

-- Hors combat seulement.
local function Prepare()
  prepared = Next()
  if prepared then
    key:SetAttribute("type", "macro")
    key:SetAttribute("macrotext", FORM .. "/cast [@" .. prepared.unit .. "] " .. KINDS[prepared.key].spell)
  else
    key:SetAttribute("type", nil)
  end
end

local function PrepareCombat()
  prepared = nil
  key:SetAttribute("type", "macro")
  key:SetAttribute("macrotext", "/cancelform [@mouseover,help,nodead,form:1/2/3/4]\n/cast [@mouseover,help,nodead] " .. KINDS.mark.spell)
end

local function Display()
  if InCombatLockdown() then
    label:SetText("Marque sous la souris")
    status:SetText("En combat : survole un joueur")
    return
  end
  counts:SetText(("Epines %d/%d   Marque %d"):format(#queue.thorns, tanksHere, #queue.mark))
  if not KINDS.mark.known and not KINDS.thorns.known then
    label:SetText("Aucun sort connu") status:SetText("")
  elseif prepared then
    label:SetText(KINDS[prepared.key].label .. " : " .. prepared.name)
    status:SetText(blind and "buffs caches : je suis tes lancers" or "")
  elseif #queue.thorns + #queue.mark > 0 then
    label:SetText("Hors de portee") status:SetText("rapproche-toi du raid")
  else
    label:SetText("Buffs a jour") status:SetText("")
  end
end

local function Refresh()
  if not db or not KINDS.mark.set then return end
  if not InCombatLockdown() then Scan() Prepare() end
  Display()
end

local function OnCooldown()
  local ok, info = pcall(C_Spell.GetSpellCooldown, 61304)     -- le temps de recharge global
  if not ok or type(info) ~= "table" or IsSecret(info.duration) then return false end
  return type(info.duration) == "number" and info.duration > 0
end

local pressed
key:SetScript("PreClick", function()
  if InCombatLockdown() then return end
  Scan() Prepare()
  pressed = prepared and not OnCooldown() and prepared or nil
end)
key:SetScript("PostClick", function()
  if not InCombatLockdown() and not frame:IsShown() and UIErrorsFrame then
    -- Pas de fenetre : un mot au milieu de l'ecran.
    local text = prepared and KINDS[prepared.key].label .. " : " .. prepared.name
      or (#queue.thorns + #queue.mark > 0 and "Buffs : le reste est hors de portee") or "Buffs a jour"
    UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
  end
  if pressed then tried[pressed.key .. ":" .. pressed.name] = GetTime() end
  if not InCombatLockdown() then Refresh() end
end)

--[[-------------------------------------------------------------------------
  Evenements et commandes
---------------------------------------------------------------------------]]

_G["BINDING_NAME_CLICK MotWRaidQueueKey:LeftButton"] = "Buff suivant : Epines / Marque"

local ev = CreateFrame("Frame")
local handlers, blocked = {}, {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  MotWRaidQueueDB = MotWRaidQueueDB or {}
  db = MotWRaidQueueDB
  db.tanks = db.tanks or {}
end
function handlers.PLAYER_LOGIN()
  if not db then handlers.ADDON_LOADED(ADDON) end
  Resolve()
  if db.point and not InCombatLockdown() then
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.rel, db.x, db.y)
  end
  if db.window then frame:Show() else frame:Hide() end
  Refresh()
  Print("v1.1.1 charge. /motw touche F8 pour choisir ta touche, /motw pour l'aide.")
  if next(db.tanks) == nil then Print("aucun tank pour Epines : prends-en un en cible et tape /motw tank.") end
end
function handlers.PLAYER_REGEN_DISABLED() StopMoving() if db and KINDS.mark.spell then PrepareCombat() end end
handlers.PLAYER_REGEN_ENABLED = Refresh
handlers.GROUP_ROSTER_UPDATE = Refresh
handlers.SPELLS_CHANGED = function() if db then Resolve() end end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, id)
  if unit ~= "player" or IsSecret(id) or not pressed then return end
  if KINDS[pressed.key].set[id] then done[pressed.key .. ":" .. pressed.name] = GetTime() end
end
function handlers.ADDON_ACTION_FORBIDDEN(addon, func) if addon == ADDON then blocked[#blocked + 1] = tostring(func) end end
handlers.ADDON_ACTION_BLOCKED = handlers.ADDON_ACTION_FORBIDDEN
ev:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
for event in pairs(handlers) do pcall(ev.RegisterEvent, ev, event) end

local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + (elapsed or 0)
  if acc < 0.6 then return end
  acc = 0
  Refresh()
end)

SLASH_MOTWRAIDQUEUE1 = "/motw"
SlashCmdList["MOTWRAIDQUEUE"] = function(msg)
  if not db then return end
  local cmd, val = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "touche" or cmd == "key" then
    if val == "" then return Print("exemple : /motw touche F8, ou /motw touche SHIFT-E") end
    if InCombatLockdown() then return Print("pas en combat.") end
    if SetBindingClick(val:upper(), "MotWRaidQueueKey", "LeftButton") then
      pcall(function() (SaveBindings or C_KeyBindings.SaveBindings)((GetCurrentBindingSet or C_KeyBindings.GetCurrentBindingSet)()) end)
      Print("touche " .. val:upper() .. " prete.")
    else
      Print("le jeu refuse la touche " .. val:upper() .. ".")
    end
  elseif cmd == "tank" then
    local name = val ~= "" and val or Safe(UnitName, "target")
    if type(name) ~= "string" then return Print("prends un tank en cible, ou /motw tank Pseudo") end
    local low = name:lower()
    db.tanks[low] = not db.tanks[low] and name or nil
    Print(name .. (db.tanks[low] and " recevra Epines." or " retire des tanks."))
    Refresh()
  elseif cmd == "tanks" then
    local list = {}
    for _, name in pairs(db.tanks) do list[#list + 1] = name end
    table.sort(list)
    Print("tanks : " .. (#list > 0 and table.concat(list, ", ") or "aucun"))
  elseif cmd == "show" or cmd == "hide" then
    db.window = cmd == "show" or nil
    if db.window then frame:Show() else frame:Hide() end
  elseif cmd == "debug" then
    Print(("v1.1 | Marque connue %s | Epines connues %s | buffs lisibles %s"):format(tostring(KINDS.mark.known), tostring(KINDS.thorns.known), tostring(not blind)))
    Print(("  a faire : %d Epines, %d Marques | prochain : %s | bloque : %s"):format(#queue.thorns, #queue.mark,
      prepared and prepared.name or "personne", #blocked > 0 and table.concat(blocked, ", ") or "aucun"))
  else
    Print("/motw touche F8 | tank (cible ou pseudo) | tanks | show | hide | debug")
  end
end
