--[[-------------------------------------------------------------------------
  OctoFarm / Panel - bouton minimap et panneau de filtres

  Volontairement sans dependance : les cases a cocher et la liste deroulante
  sont faites a la main, avec des textures de base du jeu. Aucun modele
  d'interface (UICheckButtonTemplate et compagnie) n'est utilise, pour ne rien
  supposer de ce que ce client expose.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local HERB, ORE, CHEST = 1, 2, 3

local KIND = {
  [HERB]  = { label = "Herbes & fleurs",    key = "herb",  color = { 0.25, 0.90, 0.30 } },
  [ORE]   = { label = "Mines & minerais",   key = "ore",   color = { 0.95, 0.60, 0.15 } },
  [CHEST] = { label = "Coffres & tresors",  key = "chest", color = { 1.00, 0.85, 0.25 } },
}
local ORDER = { HERB, ORE, CHEST }

local ROWS = 14          -- lignes visibles dans la liste
local ROW_H = 18

local db                 -- raccourci vers OctoFarmDB, pose par Init
local panel, button
local rows, offset = {}, 0
local filtered = {}      -- la liste affichee, recalculee a chaque changement
local search = ""

--[[-------------------------------------------------------------------------
  Petits elements d'interface
---------------------------------------------------------------------------]]

local function MakeCheck(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)

  local box = b:CreateTexture(nil, "ARTWORK")
  box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
  box:SetAllPoints(b)

  local tick = b:CreateTexture(nil, "OVERLAY")
  tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  tick:SetAllPoints(b)
  b.tick = tick

  function b:SetChecked(v) if v then tick:Show() else tick:Hide() end end
  b:SetChecked(false)
  return b
end

local function MakeButton(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bg:SetVertexColor(0.25, 0.25, 0.28, 0.9)
  bg:SetAllPoints(b)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(text)
  b:SetScript("OnEnter", function() bg:SetVertexColor(0.35, 0.35, 0.40, 0.95) end)
  b:SetScript("OnLeave", function() bg:SetVertexColor(0.25, 0.25, 0.28, 0.9) end)
  return b
end

--[[-------------------------------------------------------------------------
  La liste des types de noeuds
---------------------------------------------------------------------------]]

local function Rebuild()
  filtered = {}
  local byKind = ns.NamesByKind()
  local needle = search:lower()

  for _, kind in ipairs(ORDER) do
    if db[KIND[kind].key] then
      for _, entry in ipairs(byKind[kind] or {}) do
        if needle == "" or entry.name:lower():find(needle, 1, true) then
          filtered[#filtered + 1] = { name = entry.name, kind = kind }
        end
      end
    end
  end

  if offset > math.max(0, #filtered - ROWS) then
    offset = math.max(0, #filtered - ROWS)
  end
end

local function RefreshRows()
  for i = 1, ROWS do
    local row = rows[i]
    local entry = filtered[i + offset]
    if entry then
      local c = KIND[entry.kind].color
      row.dot:SetVertexColor(c[1], c[2], c[3])
      row.label:SetText(entry.name)
      row.check:SetChecked(not db.hidden[entry.name])
      row.entry = entry
      row:Show()
    else
      row.entry = nil
      row:Hide()
    end
  end

  if panel.scrollInfo then
    if #filtered > ROWS then
      panel.scrollInfo:SetText(("%d-%d / %d"):format(offset + 1,
        math.min(offset + ROWS, #filtered), #filtered))
    else
      panel.scrollInfo:SetText(("%d type(s)"):format(#filtered))
    end
  end
end

local function Redraw()
  Rebuild()
  RefreshRows()
  for _, kind in ipairs(ORDER) do
    if panel.kindChecks[kind] then
      panel.kindChecks[kind]:SetChecked(db[KIND[kind].key])
    end
  end
  if panel.placeChecks then
    for key, c in pairs(panel.placeChecks) do c:SetChecked(db[key]) end
  end
end
ns.PanelRedraw = function() if panel then Redraw() end end

--[[-------------------------------------------------------------------------
  Le panneau
---------------------------------------------------------------------------]]

local function BuildPanel()
  local f = CreateFrame("Frame", "OctoFarmPanel", UIParent)
  f:SetSize(268, 198 + ROWS * ROW_H)
  f:SetPoint("CENTER", UIParent, "CENTER", 240, 0)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetClampedToScreen(true)
  f:Hide()

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bg:SetVertexColor(0.05, 0.05, 0.07, 0.94)
  bg:SetAllPoints(f)

  local top = f:CreateTexture(nil, "BORDER")
  top:SetTexture("Interface\\Buttons\\WHITE8X8")
  top:SetVertexColor(0.20, 1.00, 0.60, 0.55)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(2)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -12)
  title:SetText("|cff33ff99Octo|rFarm")

  local close = MakeButton(f, "X", 20, 18)
  close:SetPoint("TOPRIGHT", -8, -10)
  close:SetScript("OnClick", function() f:Hide() end)

  -- Les trois categories
  f.kindChecks = {}
  local y = -38
  for _, kind in ipairs(ORDER) do
    local info = KIND[kind]
    local c = MakeCheck(f, 20)
    c:SetPoint("TOPLEFT", 10, y)
    c:SetScript("OnClick", function()
      db[info.key] = not db[info.key]
      Redraw()
      ns.RefreshAll()
    end)
    f.kindChecks[kind] = c

    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", c, "RIGHT", 4, 0)
    fs:SetText(info.label)
    fs:SetTextColor(info.color[1], info.color[2], info.color[3])
    y = y - 22
  end

  -- Ou afficher les marqueurs
  y = y - 6
  local sep = f:CreateTexture(nil, "BORDER")
  sep:SetTexture("Interface\\Buttons\\WHITE8X8")
  sep:SetVertexColor(1, 1, 1, 0.12)
  sep:SetPoint("TOPLEFT", 10, y)
  sep:SetPoint("TOPRIGHT", -10, y)
  sep:SetHeight(1)
  y = y - 8

  f.placeChecks = {}
  for _, place in ipairs({ { key = "minimap",  label = "Minimap" },
                           { key = "worldmap", label = "Carte du monde" } }) do
    local c = MakeCheck(f, 20)
    c:SetPoint("TOPLEFT", 10, y)
    c:SetScript("OnClick", function()
      db[place.key] = not db[place.key]
      Redraw()
      ns.RefreshAll()
    end)
    f.placeChecks[place.key] = c

    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", c, "RIGHT", 4, 0)
    fs:SetText(place.label)
    y = y - 22
  end

  -- Recherche
  local box = CreateFrame("EditBox", nil, f)
  box:SetSize(174, 20)
  box:SetPoint("TOPLEFT", 12, y - 6)
  box:SetAutoFocus(false)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetTextInsets(6, 6, 0, 0)
  local bbg = box:CreateTexture(nil, "BACKGROUND")
  bbg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bbg:SetVertexColor(0.16, 0.16, 0.20, 1)
  bbg:SetAllPoints(box)
  local hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("LEFT", 7, 0)
  hint:SetText("filtrer par nom...")
  box:SetScript("OnTextChanged", function(self)
    search = self:GetText() or ""
    if search == "" then hint:Show() else hint:Hide() end
    offset = 0
    Redraw()
  end)
  box:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  local all = MakeButton(f, "Tout", 36, 20)
  all:SetPoint("LEFT", box, "RIGHT", 6, 0)
  all:SetScript("OnClick", function()
    for _, e in ipairs(filtered) do db.hidden[e.name] = nil end
    Redraw()
    ns.RefreshAll()
  end)

  local none = MakeButton(f, "Rien", 36, 20)
  none:SetPoint("LEFT", all, "RIGHT", 4, 0)
  none:SetScript("OnClick", function()
    for _, e in ipairs(filtered) do db.hidden[e.name] = true end
    Redraw()
    ns.RefreshAll()
  end)

  -- La liste
  local listTop = y - 32
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, f)
    row:SetSize(244, ROW_H)
    row:SetPoint("TOPLEFT", 12, listTop - (i - 1) * ROW_H)

    local check = MakeCheck(row, 16)
    check:SetPoint("LEFT", 0, 0)
    row.check = check

    local dot = row:CreateTexture(nil, "ARTWORK")
    dot:SetTexture("Interface\\Buttons\\WHITE8X8")
    dot:SetSize(6, 6)
    dot:SetPoint("LEFT", check, "RIGHT", 6, 0)
    row.dot = dot

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", dot, "RIGHT", 6, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local function toggle()
      local e = row.entry
      if not e then return end
      db.hidden[e.name] = (not db.hidden[e.name]) or nil
      RefreshRows()
      ns.RefreshAll()
    end
    row:SetScript("OnClick", toggle)
    check:SetScript("OnClick", toggle)

    rows[i] = row
  end

  f.scrollInfo = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.scrollInfo:SetPoint("BOTTOMLEFT", 12, 10)

  local hintScroll = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hintScroll:SetPoint("BOTTOMRIGHT", -12, 10)
  hintScroll:SetText("molette pour defiler")

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta)
    local maxOff = math.max(0, #filtered - ROWS)
    offset = math.min(maxOff, math.max(0, offset - delta * 3))
    RefreshRows()
  end)

  f:SetScript("OnShow", Redraw)
  return f
end

--[[-------------------------------------------------------------------------
  Le bouton autour de la minimap
---------------------------------------------------------------------------]]

local function PlaceButton()
  if not button or not Minimap then return end
  local angle = math.rad(db.minimapAngle or 212)
  local r = (Minimap:GetWidth() / 2) + 10
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function BuildButton()
  if not Minimap then return end

  local b = CreateFrame("Button", "OctoFarmMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(Minimap:GetFrameLevel() + 8)

  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture("Interface\\Icons\\INV_Misc_Herb_07")
  icon:SetSize(19, 19)
  icon:SetPoint("CENTER", -1, 1)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")

  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, click)
    if click == "RightButton" then
      db.minimap = not db.minimap
      ns.RefreshAll()
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OctoFarm|r : affichage minimap "
        .. (db.minimap and "|cff40ff40ON|r" or "|cffff4040OFF|r"))
    else
      ns.TogglePanel()
    end
  end)

  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cff33ff99Octo|rFarm")
    GameTooltip:AddLine("Clic gauche : panneau de filtres", 1, 1, 1)
    GameTooltip:AddLine("Clic droit : afficher ou masquer sur la minimap", 1, 1, 1)
    GameTooltip:AddLine("Glisser : deplacer le bouton", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Deplacement le long du cercle de la minimap
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    self.dragging = true
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      cx, cy = cx / scale, cy / scale
      db.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
      PlaceButton()
    end)
  end)
  b:SetScript("OnDragStop", function(self)
    self.dragging = false
    self:SetScript("OnUpdate", nil)
  end)

  button = b
  PlaceButton()
  return b
end

--[[-------------------------------------------------------------------------
  Mise en place
---------------------------------------------------------------------------]]

function ns.TogglePanel()
  if not panel then panel = BuildPanel() end
  if panel:IsShown() then panel:Hide() else panel:Show() end
end

function ns.PanelInit(database)
  db = database
  if not button then BuildButton() end
  if button then
    PlaceButton()
    button:Show()
  end
end
