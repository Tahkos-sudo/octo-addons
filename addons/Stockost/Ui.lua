--[[-------------------------------------------------------------------------
  Stockost / Ui - la fenetre

  Une fenetre unique, des sections avec en-tete, une grille compacte. Les
  boutons d'objets sont des ContainerFrameItemButtonTemplate, le modele de
  Blizzard : la sonde a confirme qu'il est utilisable sur ce client, donc clic
  gauche, clic droit, glisser et infobulles suivent le comportement natif
  sans qu'on ait a le reecrire.

  Une contrainte qui dicte la structure : ce modele lit le numero du sac dans
  le PARENT du bouton (`self:GetParent():GetID()`). Chaque sac a donc sa frame
  porteuse invisible, et les boutons y sont rattaches ; le placement, lui, se
  fait par rapport au contenu.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local SIZE, GAP = 37, 2          -- taille native d'une case, espace entre cases
local PAD = 10                   -- marge interieure
local HEADER_H = 15              -- hauteur d'un en-tete de section
local SEC_GAP_X = 10             -- espace entre deux sections d'une meme ligne
local SEC_GAP_Y = 8              -- espace entre deux lignes de sections
local CHROME = 90                -- titre, onglets et pied de fenetre
local SEC_PAD = 3                -- marge du cadre autour d'une section

local win, content, scroll, searchBox, statusText, moneyText
local tabs = {}
local PaintTabs   -- declaree ici : Build s'en sert avant sa definition

local VIEWS = {
  { id = "bags",    label = "Sacs" },
  { id = "keyring", label = "Cles" },
  { id = "bank",    label = "Banque" },
  { id = "chars",   label = "Persos" },
}
local bagFrames = {}             -- numero de sac -> frame porteuse
local buttons = {}               -- "sac:emplacement" -> bouton
local plain, plainCount = {}, 0  -- boutons en lecture seule (objets en memoire)
local headers, headerCount = {}, 0
local boxes, boxCount = {}, 0
local search = ""

--[[-------------------------------------------------------------------------
  Briques
---------------------------------------------------------------------------]]

local function BagFrame(bag)
  local f = bagFrames[bag]
  if not f then
    f = CreateFrame("Frame", "StockostBag" .. (bag < 0 and ("m" .. -bag) or bag), content)
    f:SetID(bag)
    f:SetAllPoints(content)
    bagFrames[bag] = f
  end
  return f
end

local function ItemButton(bag, slot)
  local key = bag .. ":" .. slot
  local b = buttons[key]
  if b then return b end

  if InCombatLockdown and InCombatLockdown() then return nil end

  local parent = BagFrame(bag)
  local name = "StockostItem" .. (bag < 0 and ("m" .. -bag) or bag) .. "_" .. slot
  local ok, created = pcall(CreateFrame, "Button", name, parent, "ContainerFrameItemButtonTemplate")
  if not ok or not created then return nil end

  created:SetID(slot)
  created:SetSize(SIZE, SIZE)
  created:Hide()
  -- Passer la souris sur un objet nouveau suffit a le connaitre.
  if created.HookScript then
    pcall(created.HookScript, created, "OnEnter", function(self)
      local r = self.bsRecord
      if r and r.isNew then
        r.isNew = false
        ns.MarkSeen(r.id)
        if self.bsNew then self.bsNew:Hide() end
      end
    end)
  end
  buttons[key] = created
  return created
end

-- Objet garde en memoire (banque fermee, autre personnage). Surtout pas un
-- bouton du jeu : un clic agirait sur la case de MEME numero du personnage
-- connecte.
local function PlainButton()
  plainCount = plainCount + 1
  local b = plain[plainCount]
  if b then return b end
  b = CreateFrame("Button", nil, content)
  b:SetSize(SIZE, SIZE)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bg:SetVertexColor(0, 0, 0, 0.6)
  bg:SetAllPoints(b)
  b:SetScript("OnEnter", function(self)
    local r = self.bsRecord
    if not (GameTooltip and r and r.link) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetHyperlink, GameTooltip, r.link)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", function(self)
    local r = self.bsRecord
    if r and r.link and HandleModifiedItemClick then pcall(HandleModifiedItemClick, r.link) end
  end)
  plain[plainCount] = b
  return b
end

local function Header(index)
  local h = headers[index]
  if not h then
    h = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetJustifyH("LEFT")
    headers[index] = h
  end
  return h
end

-- Le cadre discret derriere chaque section : c'est lui qui fait lire les
-- groupes d'un coup d'oeil quand ils sont cote a cote.
local function Box(index)
  local b = boxes[index]
  if not b then
    b = { bg = content:CreateTexture(nil, "BACKGROUND") }
    b.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
      local t = content:CreateTexture(nil, "BORDER")
      t:SetTexture("Interface\\Buttons\\WHITE8X8")
      b[side] = t
    end
    boxes[index] = b
  end
  return b
end

local function PlaceBox(b, x, y, w, h)
  b.bg:ClearAllPoints()
  b.bg:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
  b.bg:SetSize(w, h)
  b.bg:SetVertexColor(0, 0, 0, 0.45)
  b.bg:Show()
  for _, side in ipairs({ "top", "bottom", "left", "right" }) do
    local t = b[side]
    t:ClearAllPoints()
    t:SetVertexColor(1, 1, 1, 0.20)
    if side == "top" or side == "bottom" then
      t:SetPoint("TOPLEFT", b.bg, side == "top" and "TOPLEFT" or "BOTTOMLEFT", 0, 0)
      t:SetPoint("TOPRIGHT", b.bg, side == "top" and "TOPRIGHT" or "BOTTOMRIGHT", 0, 0)
      t:SetHeight(1)
    else
      t:SetPoint("TOPLEFT", b.bg, side == "left" and "TOPLEFT" or "TOPRIGHT", 0, 0)
      t:SetPoint("BOTTOMLEFT", b.bg, side == "left" and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, 0)
      t:SetWidth(1)
    end
    t:Show()
  end
end

local function HideBox(b)
  b.bg:Hide()
  for _, side in ipairs({ "top", "bottom", "left", "right" }) do b[side]:Hide() end
end

--[[-------------------------------------------------------------------------
  Habillage d'un bouton

  On n'utilise PAS les aides de Blizzard (SetItemButtonTexture, Count...) :
  elles supposent une structure interne precise, et sur ce client elles
  plantent parce que le sous-element Count n'existe pas sur nos boutons
  (ItemButtonTemplate.lua:28, "attempt to index local 'countString'").

  On pose donc les regions nous-memes, en les trouvant par membre ou par nom,
  et en creant celles qui manquent. Plus de dependance a leurs internes.
---------------------------------------------------------------------------]]

local QUALITY = {
  [0] = { 0.62, 0.62, 0.62 }, [1] = { 1.00, 1.00, 1.00 },
  [2] = { 0.12, 1.00, 0.00 }, [3] = { 0.00, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1.00, 0.50, 0.00 },
  [6] = { 0.90, 0.80, 0.50 }, [7] = { 0.00, 0.80, 1.00 },
}

-- Cherche une region, par membre puis par nom, sinon la cree.
local function Region(button, members, suffix, make)
  for _, m in ipairs(members) do
    if button[m] then return button[m] end
  end
  local name = button.GetName and button:GetName()
  if name and suffix and _G[name .. suffix] then return _G[name .. suffix] end
  if make then
    local created = make(button)
    button[members[1]] = created
    return created
  end
end

local function IconOf(button)
  return Region(button, { "icon", "Icon", "IconTexture" }, "IconTexture", function(b)
    local t = b:CreateTexture(nil, "BORDER")
    t:SetPoint("TOPLEFT", 2, -2)
    t:SetPoint("BOTTOMRIGHT", -2, 2)
    return t
  end)
end

local function CountOf(button)
  return Region(button, { "Count", "count" }, "Count", function(b)
    local fs = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    fs:SetPoint("BOTTOMRIGHT", -3, 3)
    fs:SetJustifyH("RIGHT")
    return fs
  end)
end

-- Bordure de qualite : quatre traits fins, nets, comme l'original. Le halo
-- additif precedent bavait sur les cases voisines.
local function BorderOf(button)
  if button.bsEdges then return button.bsEdges end
  local e = {}
  for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local t = button:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    if side == "TOP" or side == "BOTTOM" then
      t:SetPoint(side .. "LEFT")
      t:SetPoint(side .. "RIGHT")
      t:SetHeight(1.5)
    else
      t:SetPoint("TOP" .. side)
      t:SetPoint("BOTTOM" .. side)
      t:SetWidth(1.5)
    end
    e[#e + 1] = t
  end
  button.bsEdges = e
  return e
end

-- Le marqueur de quete. Un objet qui DEMARRE une quete porte un "!" jaune :
-- c'est une action a faire, et ca doit se voir du premier coup d'oeil. Un
-- objet qui SERT a une quete en cours porte un "?".
local BANG   = "Interface\\ContainerFrame\\UI-Icon-QuestBang"
local BORDER = "Interface\\ContainerFrame\\UI-Icon-QuestBorder"

local function QuestMarkOf(button)
  -- Le modele de Blizzard en fournit une : on la reutilise si elle est la.
  if button.IconQuestTexture then return button.IconQuestTexture end
  local name = button.GetName and button:GetName()
  if name and _G[name .. "IconQuestTexture"] then return _G[name .. "IconQuestTexture"] end
  if button.bsQuest then return button.bsQuest end
  local t = button:CreateTexture(nil, "OVERLAY")
  t:SetPoint("TOPLEFT", 1, -1)
  t:SetSize(SIZE * 0.55, SIZE * 0.55)
  button.bsQuest = t
  return t
end

local function Quest(button, record)
  local mark = QuestMarkOf(button)
  if not mark then return end

  -- Demarre une quete : le client donne un questID sans quete active.
  local starts = record.questID ~= nil and record.questActive ~= true
  local belongs = record.questItem == true or record.questActive == true

  if starts then
    mark:SetTexture(BANG)
    mark:Show()
  elseif belongs then
    mark:SetTexture(BORDER)
    mark:Show()
  else
    mark:Hide()
  end
end

-- Le modele du jeu nait avec le halo de sa BOUTIQUE allume, et ne l'eteint
-- qu'au passage de la souris : d'ou tous les objets en surbrillance apres
-- chaque chargement. On l'eteint, et on pose le notre, sur les vraies
-- nouveautes seulement.
local function Glow(button, isNew)
  for _, k in ipairs({ "BattlepayItemTexture", "NewItemTexture" }) do
    if button[k] then button[k]:Hide() end
  end
  for _, k in ipairs({ "newitemglowAnim", "flashAnim" }) do
    if button[k] and button[k].Stop then pcall(button[k].Stop, button[k]) end
  end
  if isNew and not button.bsNew then
    local t = button:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetBlendMode("ADD")
    t:SetVertexColor(1, 0.82, 0.25, 0.35)
    t:SetAllPoints(button)
    button.bsNew = t
  end
  if button.bsNew then
    if isNew then button.bsNew:Show() else button.bsNew:Hide() end
  end
end

local function Dress(button, record)
  button.bsRecord = record
  Glow(button, record.isNew)

  -- Une case vide reste un bouton (on peut y deposer un objet), mais nue.
  if record.empty then
    local icon = IconOf(button)
    if icon then icon:SetTexture(nil) icon:Hide() end
    local count = CountOf(button)
    -- Les cases vides sont regroupees en une seule, qui porte leur nombre.
    if count then count:SetText(record.emptyCount and record.emptyCount ~= 1
      and tostring(record.emptyCount) or "") end
    if button.bsEdges then for _, t in ipairs(button.bsEdges) do t:Hide() end end
    local mark = QuestMarkOf(button)
    if mark then mark:Hide() end
    button:Show()
    return
  end

  local icon = IconOf(button)
  if icon then
    icon:SetTexture(record.icon)
    icon:SetDesaturated(record.locked and true or false)
    icon:Show()
  end

  local count = CountOf(button)
  if count then
    local n = record.count or 1
    count:SetText(n > 1 and tostring(n) or "")
    count:Show()
  end

  local edges = BorderOf(button)
  local q = record.quality or 1
  local c = QUALITY[q]
  for _, t in ipairs(edges) do
    if c and q > 1 then
      t:SetVertexColor(c[1], c[2], c[3], 1)
      t:Show()
    else
      t:Hide()
    end
  end

  Quest(button, record)
  button:Show()
end

--[[-------------------------------------------------------------------------
  Disposition
---------------------------------------------------------------------------]]

-- Largeur d'un texte, mesuree a part pour ne pas etre faussee par la largeur
-- imposee aux en-tetes.
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t"
local ruler
local function TextWidth(text)
  if not ruler then
    ruler = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ruler:Hide()
  end
  ruler:SetText(text)
  local w = ruler.GetStringWidth and ruler:GetStringWidth()
  return type(w) == "number" and w or #text * 6
end

-- Date courte d'un releve.
local function When(at)
  if not at or at == 0 or not date then return "?" end
  return date("%d/%m %H:%M", at)
end

--[[-------------------------------------------------------------------------
  L'onglet Persos : un bouton par personnage, puis Banque ou Sacs
---------------------------------------------------------------------------]]

local chips, chipCount = {}, 0
local infoLine

local function Chip(x, y, w, text, on, onClick, tip)
  chipCount = chipCount + 1
  local c = chips[chipCount]
  if not c then
    c = CreateFrame("Button", nil, content)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    c.bg:SetAllPoints(c)
    c.fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.fs:SetPoint("CENTER")
    c:SetScript("OnClick", function(self) self.click() end)
    c:SetScript("OnEnter", function(self)
      if not (GameTooltip and self.tip) then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      for _, l in ipairs(self.tip) do GameTooltip:AddLine(l) end
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    chips[chipCount] = c
  end
  c.click, c.tip, c.label = onClick, tip, text
  c:SetSize(w, 20)
  c:ClearAllPoints()
  c:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
  c.bg:SetVertexColor(on and 0.30 or 0.15, on and 0.26 or 0.15, on and 0.12 or 0.18, 0.95)
  c.fs:SetText(text)
  c:Show()
end

local function CharBar(totalW, y)
  local _, selected = ns.SelectedChar()
  local x, w, all = PAD, 132, 0
  for _, e in ipairs(ns.CharList()) do
    if x > PAD and x + w > PAD + totalW then x, y = PAD, y - 24 end
    local c = e.char
    all = all + (c.money or 0)
    local color = RAID_CLASS_COLORS and c.class and RAID_CLASS_COLORS[c.class]
    local hex = color and ("|cff%02x%02x%02x"):format(color.r * 255, color.g * 255, color.b * 255) or "|cffffffff"
    Chip(x, y, w, hex .. (c.name or e.key) .. "|r" .. (c.money and "  " .. math.floor(c.money / 10000) .. GOLD or ""), e.key == selected,
      function() ns.charKey = e.key ns.Refresh() end,
      { hex .. e.key .. "|r", "Niveau " .. tostring(c.level or "?") .. (ns.IsForeign(e.key) and "  (autre compte)" or ""), ns.MoneyText(c.money or 0),
        c.bank and ("Banque : " .. #c.bank .. " objets, vue le " .. When(c.bankAt))
          or "Banque jamais vue : ouvre-la une fois avec ce perso",
        "Sacs : " .. #(c.bags or {}) .. " objets, vus le " .. When(c.bagsAt) })
    x = x + w + 4
  end
  y = y - 26

  local part = ns.charPart or "bank"
  Chip(PAD, y, 62, "Banque", part == "bank", function() ns.charPart = "bank" ns.Refresh() end)
  Chip(PAD + 66, y, 62, "Sacs", part == "bags", function() ns.charPart = "bags" ns.Refresh() end)

  if not infoLine then
    infoLine = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    infoLine:SetJustifyH("RIGHT")
  end
  infoLine:ClearAllPoints()
  infoLine:SetPoint("TOPRIGHT", content, "TOPLEFT", PAD + totalW, y - 4)
  infoLine:SetText("Or de tous les persos : " .. (ns.MoneyText(all) or "?"))
  infoLine:Show()
  return y - 30
end

local lastHeight

-- Ou vont certaines categories : cases libres en haut a droite, quetes en
-- bas, nouveautes tout en bas.
local LOW = { ActiveQuest = 1, Quest = 1, JustIn = 2 }

-- keep : la fenetre etait deja ouverte, on ne deplace rien.
local function Layout(keep)
  if not win or not win:IsShown() then return end

  for _, b in pairs(buttons) do b:Hide() end
  for _, b in ipairs(plain) do b:Hide() end
  for _, c in ipairs(chips) do c:Hide() end
  if infoLine then infoLine:Hide() end
  for i = 1, headerCount do headers[i]:Hide() end
  for i = 1, boxCount do HideBox(boxes[i]) end
  headerCount, boxCount, plainCount, chipCount = 0, 0, 0, 0
  ns.dressErrors = {}

  local searching = ns.view == "chars" and search ~= ""
  local sections, hits
  if searching then
    sections, hits = ns.SearchChars(search)
  else
    ns.Scan()
    sections = keep == true and ns.Thaw(search)
    if not sections then
      sections = ns.Group(search)
      ns.Freeze(sections, search)
    end
  end

  local maxCols = (ns.db and ns.db.columns) or 14
  local size = (ns.db and ns.db.size) or SIZE
  -- On agrandit le bouton entier : cadre, marqueurs et chiffres suivent.
  local scale = size / SIZE
  local cell = size + GAP
  local totalW = maxCols * cell - GAP

  -- 1. Mesurer chaque section.
  local measured = {}
  for _, section in ipairs(sections) do
    local n = #section.items
    local cols = math.max(math.min(n, maxCols), 1)
    local rows = math.ceil(n / cols)
    local w = cols * cell - GAP
    local text = math.ceil(TextWidth(section.category.name)) + 2
    -- Resultats de recherche : le nom du perso doit se lire en entier.
    if section.wide and text > w then w = math.min(text, totalW) end
    measured[#measured + 1] = {
      section = section, cols = cols, rows = rows, w = w, text = text,
      h = HEADER_H + rows * cell - GAP,
    }
  end

  -- 2. Les repartir en lignes : chaque section va dans la PREMIERE ligne ou
  --    elle tient. Une petite categorie remonte donc boucher un trou, au
  --    lieu d'occuper une ligne a elle seule.
  local lines, corner = {}, nil
  for _, m in ipairs(measured) do
    if m.section.category.id == "EmptySlot" and ns.view ~= "chars" then corner = m end
  end
  if corner then lines[1] = { items = {}, width = corner.w } end

  for level = 0, 2 do
    local from = level == 0 and 1 or #lines + 1   -- un etage ne remonte pas dans un autre
    for _, m in ipairs(measured) do
      if m ~= corner and (LOW[m.section.category.id] or 0) == level then
        local home
        for i = from, #lines do
          if lines[i].width + SEC_GAP_X + m.w <= totalW then home = lines[i] break end
        end
        if home then
          home.width = home.width + SEC_GAP_X + m.w
        else
          home = { items = {}, width = m.w }
          lines[#lines + 1] = home
        end
        home.items[#home.items + 1] = m
      end
    end
  end
  if corner then table.insert(lines[1].items, corner) end

  -- La place qui reste sert a lire les titres tronques ("Trad...").
  for _, line in ipairs(lines) do
    for _, m in ipairs(line.items) do
      local grow = math.min(m.text - m.w, totalW - line.width)
      if grow > 0 then
        m.w = m.w + grow
        line.width = line.width + grow
      end
    end
  end

  -- 3. Poser. Les lignes sont alignees a DROITE, comme dans l'original.
  local y = -PAD
  if ns.view == "chars" then y = CharBar(totalW, y) end
  local missing = 0

  for _, row in ipairs(lines) do
    local height = 0
    for _, m in ipairs(row.items) do
      if m.h > height then height = m.h end
    end

    local x = PAD + (totalW - row.width)
    for _, m in ipairs(row.items) do
      local box = Box(boxCount + 1)
      boxCount = boxCount + 1
      PlaceBox(box, x - SEC_PAD, y + SEC_PAD, m.w + SEC_PAD * 2, m.h + SEC_PAD * 2)

      local h = Header(headerCount + 1)
      headerCount = headerCount + 1
      h:SetText("|cffffd100" .. m.section.category.name .. "|r")
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
      h:SetWidth(m.w)
      if h.SetWordWrap then pcall(h.SetWordWrap, h, false) end
      h:Show()

      local col, iy = 0, y - HEADER_H
      for _, record in ipairs(m.section.items) do
        local b
        if not record.offline then
          b = ItemButton(record.bag, record.slot)
          if not b then missing = missing + 1 end
        end
        -- Le jeu interdit de creer un vrai bouton en combat : on montre au
        -- moins l'objet, et le vrai prend sa place des la fin du combat.
        b = b or PlainButton()
        if b then
          b:SetScale(scale)
          b:ClearAllPoints()
          -- Les decalages se comptent dans l'echelle du bouton.
          b:SetPoint("TOPLEFT", content, "TOPLEFT", (x + col * cell) / scale, iy / scale)
          local ok, err = pcall(Dress, b, record)
          if not ok then ns.dressErrors[#ns.dressErrors + 1] = tostring(err) end
          col = col + 1
          if col >= m.cols then col, iy = 0, iy - cell end
        end
      end

      x = x + m.w + SEC_GAP_X
    end

    y = y - height - SEC_GAP_Y
  end

  local height = math.max(-y + PAD, 40)
  content:SetSize(totalW + PAD * 2, height)
  win:SetWidth(totalW + PAD * 2 + 36)

  -- La fenetre epouse son contenu, sans depasser l'ecran. On la tient par son
  -- coin haut gauche pour qu'elle grandisse vers le bas sans se deplacer.
  local screen = UIParent.GetHeight and UIParent:GetHeight()
  local wanted = height + CHROME
  if type(screen) == "number" and screen > 0 then wanted = math.min(wanted, screen * 0.85) end
  if wanted ~= lastHeight then
    lastHeight = wanted
    ns.PinTopLeft()
    win:SetHeight(wanted)
  end

  if statusText then
    local text, money
    if searching then
      text = ("%d resultat(s) chez tous tes persos"):format(hits)
    elseif ns.view == "chars" then
      local char = ns.SelectedChar()
      local bank = (ns.charPart or "bank") == "bank"
      money = char and char.money or 0
      if not char then
        text = "aucun perso connu"
      elseif bank and not char.bank then
        text = "banque jamais vue : ouvre-la une fois avec ce perso"
      else
        text = ("%s de %s : %d objets, le %s"):format(bank and "banque" or "sacs",
          char.name or "?", ns.totalSlots, When(bank and char.bankAt or char.bagsAt))
      end
    elseif ns.view == "bank" and not ns.bankLive then
      local me = ns.Me()
      text = me and me.bank and ("banque en memoire : %d objets, le %s"):format(ns.totalSlots, When(me.bankAt))
        or "banque jamais vue : ouvre-la une fois"
    else
      text = ("%d/%d libres"):format(ns.freeSlots, ns.totalSlots)
    end
    if moneyText then moneyText:SetText(ns.MoneyText(money) or "") end
    if missing > 0 then
      text = text .. ("  |cffff6060%d objet(s) a consulter seulement jusqu'a la fin du combat|r"):format(missing)
    end
    if #ns.dressErrors > 0 then
      text = text .. ("  |cffff6060%d erreur(s) d'affichage|r"):format(#ns.dressErrors)
    end
    statusText:SetText(text)
  end
end

ns.Layout = Layout

-- L'argent du joueur. GetCoinTextureString n'existe pas partout, alors on
-- compose nous-memes avec les icones de piece plutot que de ne rien afficher.
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t"

-- Sans argument : celui du personnage connecte.
function ns.MoneyText(money)
  if money == nil then
    if type(GetMoney) ~= "function" then return nil end
    local ok
    ok, money = pcall(GetMoney)
    if not ok then return nil end
  end
  if type(money) ~= "number" then return nil end

  if type(GetCoinTextureString) == "function" then
    local okC, text = pcall(GetCoinTextureString, money)
    if okC and type(text) == "string" and text ~= "" then return text end
  end

  local g = math.floor(money / 10000)
  local sv = math.floor((money % 10000) / 100)
  local c = money % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. GOLD end
  if g > 0 or sv > 0 then parts[#parts + 1] = sv .. SILVER end
  parts[#parts + 1] = c .. COPPER
  return table.concat(parts, " ")
end

--[[-------------------------------------------------------------------------
  La fenetre
---------------------------------------------------------------------------]]

-- Accroche la fenetre par son coin haut gauche, la ou elle est, et retient
-- la position.
function ns.PinTopLeft()
  local left, top = win.GetLeft and win:GetLeft(), win.GetTop and win:GetTop()
  if type(left) ~= "number" or type(top) ~= "number" then return end
  win:ClearAllPoints()
  win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  if ns.db then ns.db.pos = { "TOPLEFT", "BOTTOMLEFT", left, top } end
end

local function Build()
  win = CreateFrame("Frame", "StockostFrame", UIParent)
  win:SetSize(520, 560)
  win:SetPoint("CENTER", UIParent, "CENTER", 200, 0)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    ns.PinTopLeft()
  end)
  win:SetClampedToScreen(true)
  win:SetFrameStrata("HIGH")
  win:Hide()

  local bg = win:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  bg:SetVertexColor(0.11, 0.12, 0.15, 0.93)
  bg:SetAllPoints(win)

  -- Liseré doré tout autour, comme l'original.
  for _, side in ipairs({ "top", "bottom", "left", "right" }) do
    local t = win:CreateTexture(nil, "BORDER")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetVertexColor(0.72, 0.58, 0.26, 0.9)
    if side == "top" or side == "bottom" then
      t:SetPoint(side == "top" and "TOPLEFT" or "BOTTOMLEFT")
      t:SetPoint(side == "top" and "TOPRIGHT" or "BOTTOMRIGHT")
      t:SetHeight(1.5)
    else
      t:SetPoint("TOP" .. side:upper())
      t:SetPoint("BOTTOM" .. side:upper())
      t:SetWidth(1.5)
    end
  end

  -- Bandeau de titre
  local bar = win:CreateTexture(nil, "BORDER")
  bar:SetTexture("Interface\\Buttons\\WHITE8X8")
  bar:SetVertexColor(0.17, 0.15, 0.11, 0.95)
  bar:SetPoint("TOPLEFT", 2, -2)
  bar:SetPoint("TOPRIGHT", -2, -2)
  bar:SetHeight(28)

  local rule = win:CreateTexture(nil, "ARTWORK")
  rule:SetTexture("Interface\\Buttons\\WHITE8X8")
  rule:SetVertexColor(0.72, 0.58, 0.26, 0.6)
  rule:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
  rule:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
  rule:SetHeight(1)

  local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -11)
  title:SetText("|cff33ff99Stock|rost")

  local close = CreateFrame("Button", nil, win)
  close:SetSize(22, 20)
  close:SetPoint("TOPRIGHT", -8, -9)
  local cbg = close:CreateTexture(nil, "BACKGROUND")
  cbg:SetTexture("Interface\\Buttons\\WHITE8X8")
  cbg:SetVertexColor(0.3, 0.1, 0.1, 0.9)
  cbg:SetAllPoints(close)
  local cfs = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  cfs:SetPoint("CENTER")
  cfs:SetText("X")
  close:SetScript("OnClick", function() win:Hide() end)

  -- Recherche
  searchBox = CreateFrame("EditBox", nil, win)
  searchBox:SetSize(200, 20)
  searchBox:SetPoint("TOPRIGHT", close, "TOPLEFT", -8, 0)
  searchBox:SetAutoFocus(false)
  searchBox:SetFontObject("GameFontHighlightSmall")
  searchBox:SetTextInsets(6, 6, 0, 0)
  local sbg = searchBox:CreateTexture(nil, "BACKGROUND")
  sbg:SetTexture("Interface\\Buttons\\WHITE8X8")
  sbg:SetVertexColor(0.14, 0.14, 0.18, 1)
  sbg:SetAllPoints(searchBox)
  local hint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("LEFT", 7, 0)
  hint:SetText("Rechercher...")
  searchBox:SetScript("OnTextChanged", function(self)
    search = self:GetText() or ""
    if search == "" then hint:Show() else hint:Hide() end
    Layout()
  end)
  searchBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
  searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  -- Onglets
  local tx = 10
  for _, v in ipairs(VIEWS) do
    local tab = CreateFrame("Button", nil, win)
    tab:SetSize(62, 20)
    tab:SetPoint("TOPLEFT", tx, -32)
    local tbg = tab:CreateTexture(nil, "BACKGROUND")
    tbg:SetTexture("Interface\\Buttons\\WHITE8X8")
    tbg:SetAllPoints(tab)
    local tfs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tfs:SetPoint("CENTER")
    tfs:SetText(v.label)
    tab.bg, tab.fs, tab.id = tbg, tfs, v.id
    tab:SetScript("OnClick", function() ns.SetView(v.id) end)
    tabs[#tabs + 1] = tab
    tx = tx + 64
  end

  -- Zone defilante
  scroll = CreateFrame("ScrollFrame", "StockostScroll", win, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 8, -58)
  scroll:SetPoint("BOTTOMRIGHT", -28, 28)

  scroll.scrollBarHideable = true   -- pas de barre quand tout tient

  content = CreateFrame("Frame", "StockostContent", scroll)
  content:SetSize(480, 10)
  scroll:SetScrollChild(content)

  statusText = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  statusText:SetPoint("BOTTOMLEFT", 12, 9)

  moneyText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  moneyText:SetPoint("BOTTOMRIGHT", -12, 9)
  moneyText:SetJustifyH("RIGHT")

  win:SetScript("OnShow", function() PaintTabs() Layout() end)
  return win
end

-- Le client refuse de creer les boutons d'objets en combat. Sans ca, ouvrir
-- les sacs pour la premiere fois en plein combat montrait des cases vides.
function ns.Prepare()
  if InCombatLockdown and InCombatLockdown() then return end
  if not win then Build() end
  for _, bag in ipairs(ns.AllBags()) do
    local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
    for slot = 1, (ok and slots or 0) do ItemButton(bag, slot) end
  end
end

PaintTabs = function()
  for _, tab in ipairs(tabs) do
    local on = (tab.id == ns.view)
    tab.bg:SetVertexColor(on and 0.30 or 0.15, on and 0.26 or 0.15,
                          on and 0.12 or 0.18, 0.95)
    tab.fs:SetTextColor(on and 1 or 0.6, on and 0.84 or 0.6, on and 0.3 or 0.6)
  end
end
ns.PaintTabs = PaintTabs

function ns.SetView(id)
  ns.view = id
  if ns.bankLive then ns.CacheBank() end
  if id == "chars" then ns.CacheBags() end
  if scroll and scroll.SetVerticalScroll then pcall(scroll.SetVerticalScroll, scroll, 0) end
  PaintTabs()
  ns.Refresh()
  if id == "bank" and not ns.bankLive then
    local me = ns.Me()
    if not (me and me.bank) then
      ns.Print("banque jamais vue. Ouvre-la une fois chez un banquier et je la retiens.")
    end
  end
end

function ns.Toggle()
  if not win then Build() end
  if win:IsShown() then
    win:Hide()
  else
    if ns.db and ns.db.pos then
      local point, rel, x, y = unpack(ns.db.pos)
      if point then
        win:ClearAllPoints()
        win:SetPoint(point, UIParent, rel or point, x or 0, y or 0)
      end
    end
    win:Show()
  end
end

function ns.IsShown()
  return win and win:IsShown()
end

-- Le contenu a change (vente, butin...) : meme disposition.
function ns.Update()
  if win and win:IsShown() then Layout(true) end
end

-- Tout ranger de nouveau.
function ns.Refresh()
  if win and win:IsShown() then Layout() end
end
