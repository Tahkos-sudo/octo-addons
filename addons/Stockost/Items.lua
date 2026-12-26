--[[-------------------------------------------------------------------------
  Stockost / Items - lecture des sacs

  Tout passe par C_Container : la sonde a montre que ce client n'expose aucun
  des anciens globaux (GetContainerItemInfo et compagnie sont absents), et que
  GetContainerItemInfo renvoie une table, pas une suite de valeurs.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local C = C_Container
local I = C_Item

ns.items = {}       -- la liste a plat, reconstruite a chaque balayage
ns.freeSlots = 0
ns.totalSlots = 0
ns.view = "bags"    -- bags | keyring | bank
ns.bankLive = false -- la banque est-elle ouverte en ce moment

--[[-------------------------------------------------------------------------
  Quels sacs lire
---------------------------------------------------------------------------]]

-- Sac a dos, sacs equipes, sac a composants s'il y en a un, et le porte-cles.
-- On verifie l'existence de chacun plutot que de supposer : la sonde a montre
-- que le porte-cles est en -1 sur ce client, la ou d'autres y mettent la banque.
-- Les sacs portes : sac a dos, sacs equipes, sac a composants.
local function CarriedBags()
  local bags = { 0 }
  local n = NUM_BAG_SLOTS or 4
  for i = 1, n do bags[#bags + 1] = i end
  local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if reagent then bags[#bags + 1] = reagent end
  return bags
end

function ns.KeyringBag()
  return KEYRING_CONTAINER or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)
end

--[[-------------------------------------------------------------------------
  La banque

  Son numero de conteneur n'est pas le meme partout, et la sonde a montre que
  BANK_CONTAINER n'existe pas sur ce client. Plutot que de deviner, on
  decouvre : quand la banque s'ouvre, on balaie les numeros et on retient
  ceux qui repondent et qui ne sont pas des sacs portes.
---------------------------------------------------------------------------]]

function ns.DiscoverBank()
  local carried = {}
  for _, b in ipairs(CarriedBags()) do carried[b] = true end
  local key = ns.KeyringBag()
  if key then carried[key] = true end

  local found = {}
  for bag = -8, 24 do
    if not carried[bag] then
      local ok, slots = pcall(C.GetContainerNumSlots, bag)
      if ok and slots and slots > 0 then found[#found + 1] = bag end
    end
  end

  ns.db.bankBags = found
  return found
end

-- Tous les conteneurs qu'on pourrait devoir afficher, quelle que soit la vue.
function ns.AllBags()
  local bags = CarriedBags()
  local key = ns.KeyringBag()
  if key then bags[#bags + 1] = key end
  if ns.bankLive then
    for _, b in ipairs(ns.db and ns.db.bankBags or {}) do bags[#bags + 1] = b end
  end
  return bags
end

function ns.BagList()
  local bags

  if ns.view == "keyring" then
    -- Le porte-cles PLUS les sacs portes : sur ce client il repond 32 cases
    -- mais reste vide, les cles sont rangees comme des objets ordinaires.
    -- On les cherche donc partout et on filtre ensuite.
    bags = {}
    local key = ns.KeyringBag()
    if key then bags[#bags + 1] = key end
    for _, b in ipairs(CarriedBags()) do bags[#bags + 1] = b end
  elseif ns.view == "bank" then
    bags = ns.db and ns.db.bankBags or {}
  else
    bags = CarriedBags()
    if ns.db and ns.db.showKeyring then
      local key = ns.KeyringBag()
      if key then bags[#bags + 1] = key end
    end
  end

  -- On ne garde que ceux qui repondent vraiment.
  local live = {}
  for _, bag in ipairs(bags) do
    local ok, slots = pcall(C.GetContainerNumSlots, bag)
    if ok and slots and slots > 0 then live[#live + 1] = bag end
  end
  return live
end

--[[-------------------------------------------------------------------------
  Lecture d'un emplacement
---------------------------------------------------------------------------]]

-- Les champs de GetItemInfo, dans l'ordre que la sonde a releve (18 valeurs).
local function ItemDetails(record, link)
  if not link or not I or not I.GetItemInfo then return end
  local ok, name, _, quality, ilvl, minLevel, itemType, subType,
        stackMax, equipLoc, icon, sellPrice, classID, subClassID = pcall(I.GetItemInfo, link)
  if not ok or not name then return end

  record.name       = record.name or name
  record.quality    = record.quality or quality
  record.ilvl       = ilvl
  record.minLevel   = minLevel
  record.type       = itemType
  record.subtype    = subType
  record.stackMax   = stackMax
  record.equipLoc   = equipLoc
  record.icon       = record.icon or icon
  record.sellPrice  = sellPrice
  record.classID    = classID
  record.subClassID = subClassID
end

local function ReadSlot(bag, slot)
  local ok, info = pcall(C.GetContainerItemInfo, bag, slot)
  if not ok then return nil end

  local record = { bag = bag, slot = slot }

  if type(info) ~= "table" or not info.itemID then
    record.empty = true
    return record
  end

  record.id       = info.itemID
  record.link     = info.hyperlink
  record.name     = info.itemName
  record.count    = info.stackCount or 1
  record.quality  = info.quality
  record.icon     = info.iconFileID
  record.locked   = info.isLocked
  record.isBound  = info.isBound
  record.hasLoot  = info.hasLoot
  record.noValue  = info.hasNoValue
  record.readable = info.isReadable

  ItemDetails(record, record.link or record.id)

  if C.GetContainerItemQuestInfo then
    local okQ, q = pcall(C.GetContainerItemQuestInfo, bag, slot)
    if okQ and type(q) == "table" then
      record.questItem   = q.isQuestItem
      record.questActive = q.isActive
      record.questID     = q.questID
    end
  end

  return record
end

--[[-------------------------------------------------------------------------
  Balayage complet
---------------------------------------------------------------------------]]

--[[-------------------------------------------------------------------------
  Un carnet par personnage : sa banque, ses sacs, son or, et les objets qu'il
  a deja vus (pour ne signaler que les vraies nouveautes).
---------------------------------------------------------------------------]]

function ns.CharKey()
  if ns.charKeySelf then return ns.charKeySelf end
  local name = UnitName("player")
  if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return nil end
  local realm = type(GetRealmName) == "function" and GetRealmName() or "?"
  ns.charKeySelf = name .. "-" .. tostring(realm)
  return ns.charKeySelf
end

-- La fiche du personnage connecte, creee au besoin.
function ns.Me()
  local key = ns.CharKey()
  if not key or not ns.db then return nil end
  ns.db.chars = ns.db.chars or {}
  local me = ns.db.chars[key]
  if not me then
    me = { name = UnitName("player") }
    ns.db.chars[key] = me
  end
  return me
end

local function Now() return time and time() or 0 end

local function Snapshot(bags)
  local out, answered = {}, 0
  for _, bag in ipairs(bags) do
    local okS, slots = pcall(C.GetContainerNumSlots, bag)
    if okS and slots and slots > 0 then answered = answered + 1 end
    for slot = 1, (okS and slots or 0) do
      local r = ReadSlot(bag, slot)
      if r and not r.empty then
        out[#out + 1] = {
          bag = bag, slot = slot, id = r.id, link = r.link,
          name = r.name, count = r.count, quality = r.quality,
          icon = r.icon, type = r.type, subtype = r.subtype,
          equipLoc = r.equipLoc, classID = r.classID, isBound = r.isBound,
        }
      end
    end
  end
  return out, answered
end

function ns.CacheBank()
  local me = ns.Me()
  if not me then return 0 end
  local list, answered = Snapshot(ns.db.bankBags or {})
  -- Banque deja refermee : ses conteneurs ne repondent plus. Ne surtout pas
  -- remplacer ce qu'on sait par du vide.
  if answered == 0 then return me.bank and #me.bank or 0 end
  me.bank, me.bankAt = list, Now()
  -- Ce qui sort de la banque n'est pas une nouveaute.
  if me.seen then
    for _, r in ipairs(list) do me.seen[r.id] = true end
  end
  return #list
end

-- closing : le jeu se ferme et peut repondre 0 a tort, on garde ce qu'on sait.
local closing = false
function ns.CacheMoney()
  local me = ns.Me()
  if not me or closing or type(GetMoney) ~= "function" then return end
  local ok, money = pcall(GetMoney)
  if ok and type(money) == "number" then me.money = money end
end

function ns.CacheLast()
  closing = true
  ns.CacheBags()
end

function ns.CacheBags()
  local me = ns.Me()
  if not me then return end
  local bags = CarriedBags()
  local key = ns.KeyringBag()
  if key then bags[#bags + 1] = key end
  local list, answered = Snapshot(bags)
  if answered > 0 and (#list > 0 or not me.bags) then
    me.bags, me.bagsAt = list, Now()
  end

  local _, token = UnitClass("player")
  me.class = token
  me.level = UnitLevel("player")
  ns.CacheMoney()

  -- Premiere fois : tout ce qui est deja la est considere comme connu.
  if not me.seen and #list > 0 then ns.MarkAllSeen() end
end

function ns.MarkAllSeen()
  local me = ns.Me()
  if not me then return end
  me.seen = me.seen or {}
  for _, part in ipairs({ me.bags or {}, me.bank or {} }) do
    for _, r in ipairs(part) do me.seen[r.id] = true end
  end
end

function ns.MarkSeen(id)
  local me = ns.Me()
  if me and me.seen and id then me.seen[id] = true end
end

-- Les fiches de ce compte, plus celles des autres comptes que le lanceur
-- (Jouer.bat) a rassemblees dans Accounts.lua. Les secondes ne sont jamais
-- recopiees dans la sauvegarde de ce compte.
local allChars, allFrom
function ns.Chars()
  local mine = ns.db and ns.db.chars or {}
  if not ns.others or #ns.others == 0 then return mine end
  allChars, allFrom = {}, {}
  for key, c in pairs(mine) do allChars[key] = c end
  for _, other in ipairs(ns.others) do
    -- Notre propre compte est dans le lot : on l'ignore, ici est plus frais.
    if type(other) == "table" and type(other.chars) == "table" and other.uid and other.uid ~= ns.db.uid then
      for key, c in pairs(other.chars) do
        local known = allChars[key]
        if type(c) == "table" and (not known or (allFrom[key] and (c.bagsAt or 0) > (known.bagsAt or 0))) then
          allChars[key], allFrom[key] = c, true
        end
      end
    end
  end
  return allChars
end

function ns.IsForeign(key) return allFrom ~= nil and allFrom[key] == true and not (ns.db.chars or {})[key] end

-- Les personnages connus : soi d'abord, puis par ordre alphabetique.
function ns.CharList()
  local mine, out = ns.CharKey(), {}
  for key, c in pairs(ns.Chars()) do out[#out + 1] = { key = key, char = c } end
  table.sort(out, function(a, b)
    if (a.key == mine) ~= (b.key == mine) then return a.key == mine end
    local fa, fb = ns.IsForeign(a.key), ns.IsForeign(b.key)
    if fa ~= fb then return fb end
    return a.key < b.key
  end)
  return out
end

function ns.SelectedChar()
  local chars = ns.Chars()
  if not (ns.charKey and chars[ns.charKey]) then
    -- Par defaut, un autre que soi : c'est pour ca qu'on ouvre cet onglet.
    local list = ns.CharList()
    local pick = list[2] or list[1]
    ns.charKey = pick and pick.key
  end
  return ns.charKey and chars[ns.charKey], ns.charKey
end

-- Copies marquees "offline" : elles sont affichees par des boutons en lecture
-- seule, jamais par ceux qui agissent sur les sacs du personnage connecte.
local function Offline(list)
  local copy = {}
  for i, r in ipairs(list or {}) do
    local o = { offline = true }
    for k, v in pairs(r) do o[k] = v end
    copy[i] = o
  end
  return copy
end

local function Found(record, needle)
  for _, field in ipairs({ record.name, record.type, record.subtype }) do
    if type(field) == "string" and field:lower():find(needle, 1, true) then return true end
  end
  return false
end

-- Recherche dans l'onglet Persos : tous les personnages, une section chacun.
function ns.SearchChars(search)
  local needle, out, total = search:lower(), {}, 0
  for _, e in ipairs(ns.CharList()) do
    for _, part in ipairs({ { "bank", "Banque" }, { "bags", "Sacs" } }) do
      local hits = {}
      for _, r in ipairs(Offline(e.char[part[1]])) do
        if Found(r, needle) then hits[#hits + 1] = r end
      end
      if #hits > 0 then
        table.sort(hits, function(x, y) return tostring(x.name) < tostring(y.name) end)
        total = total + #hits
        out[#out + 1] = { category = { id = e.key .. part[1],
          name = (e.char.name or e.key) .. " - " .. part[2] }, items = hits, wide = true }
      end
    end
  end
  return out, total
end

-- Cet objet est-il une cle ? classID 13 d'apres le releve de la sonde, avec
-- repli sur le type traduit si l'identifiant n'est pas remonte.
local function IsKey(record)
  if record.classID == 13 then return true end
  local t = record.type
  return type(t) == "string" and t:lower() == "key"
end

function ns.Scan()
  -- Banque fermee, ou autre personnage : on montre ce qu'on en a garde.
  if ns.view == "chars" or (ns.view == "bank" and not ns.bankLive) then
    local copy
    if ns.view == "chars" then
      local char = ns.SelectedChar()
      copy = Offline(char and char[ns.charPart or "bank"])
    else
      local me = ns.Me()
      copy = Offline(me and me.bank)
    end
    ns.items = copy
    ns.freeSlots, ns.totalSlots = 0, #copy
    return copy
  end

  local slotsNow, empties = {}, {}
  local items, free, total = {}, 0, 0
  local firstEmpty
  local me = ns.Me()
  local seen = ns.view == "bags" and me and me.seen

  for _, bag in ipairs(ns.BagList()) do
    local okS, slots = pcall(C.GetContainerNumSlots, bag)
    for slot = 1, (okS and slots or 0) do
      total = total + 1
      local record = ReadSlot(bag, slot)
      if record then
        slotsNow[bag .. ":" .. slot] = record
        if record.empty then
          free = free + 1
          empties[#empties + 1] = record
          -- Regroupees : l'original n'affiche qu'une case vide portant leur
          -- nombre, au lieu d'en etaler cinquante. On garde la premiere, qui
          -- reste une vraie case ou l'on peut deposer un objet.
          if ns.db and ns.db.showEmpty then
            if ns.db.stackEmpty == false then
              items[#items + 1] = record
            elseif not firstEmpty then
              firstEmpty = record
              items[#items + 1] = record
            end
          end
        else
          record.isNew = seen and not seen[record.id] or false
          items[#items + 1] = record
        end
      end
    end
  end

  if firstEmpty then firstEmpty.emptyCount = free end

  -- Vue Cles : on ne garde que les cles, et les cases du porte-cles lui-meme.
  if ns.view == "keyring" then
    local key = ns.KeyringBag()
    local kept = {}
    for _, r in ipairs(items) do
      if r.bag == key or (not r.empty and IsKey(r)) then kept[#kept + 1] = r end
    end
    items = kept
  end

  ns.slotsNow, ns.empties = slotsNow, empties
  ns.items = items
  ns.freeSlots = free
  ns.totalSlots = total
  return items
end

--[[-------------------------------------------------------------------------
  Ne rien deplacer tant que la fenetre est ouverte

  Le rangement se fait a l'ouverture. Ensuite chaque emplacement garde sa
  place a l'ecran : un objet vendu laisse un trou, un objet recu apparait
  dans une section a part, tout en bas.
---------------------------------------------------------------------------]]

local frozen

-- Retient quelle case du sac occupe quelle case de l'ecran.
function ns.Freeze(sections, search)
  frozen = { view = ns.view, search = search, live = ns.bankLive, sections = {} }
  for _, section in ipairs(sections) do
    local keep = { category = section.category, cells = {} }
    for i, r in ipairs(section.items) do
      if r.offline then frozen = nil return end      -- memoire : rien ne bouge
      keep.cells[i] = r.emptyCount and "vides" or (r.bag .. ":" .. r.slot)
    end
    frozen.sections[#frozen.sections + 1] = keep
  end
  if #sections == 0 then frozen = nil end
end

-- Les memes cases, avec leur contenu du moment. nil s'il faut tout ranger.
function ns.Thaw(search)
  if not frozen or frozen.view ~= ns.view or frozen.search ~= search or frozen.live ~= ns.bankLive then return nil end
  local placed = {}
  for _, s in ipairs(frozen.sections) do
    for _, key in ipairs(s.cells) do
      if key ~= "vides" then
        if not ns.slotsNow[key] then return nil end  -- un sac a change
        placed[key] = true
      end
    end
  end

  -- Ce qui vient d'arriver.
  local needle = search ~= "" and search:lower() or nil
  local last = frozen.sections[#frozen.sections]
  for _, r in ipairs(ns.items) do
    local key = not r.empty and (r.bag .. ":" .. r.slot)
    if key and not placed[key] and (not needle or Found(r, needle)) then
      if not last.added then
        last = { category = { id = "JustIn", name = "New" }, cells = {}, added = true }
        frozen.sections[#frozen.sections + 1] = last
      end
      last.cells[#last.cells + 1] = key
      placed[key] = true
    end
  end

  local out = {}
  for _, s in ipairs(frozen.sections) do
    local items = {}
    for i, key in ipairs(s.cells) do
      if key == "vides" then
        -- La case des emplacements libres : n'importe lequel qui ne soit pas
        -- deja un trou affiche ailleurs.
        local r = { empty = true, offline = true }
        for _, e in ipairs(ns.empties) do
          if not placed[e.bag .. ":" .. e.slot] then r = e break end
        end
        r.emptyCount = ns.freeSlots
        items[i] = r
      else
        items[i] = ns.slotsNow[key]
        items[i].emptyCount = nil
      end
    end
    out[#out + 1] = { category = s.category, items = items }
  end
  return out
end

--[[-------------------------------------------------------------------------
  Regroupement par categorie
---------------------------------------------------------------------------]]

-- Renvoie une liste de sections : { category = ..., items = { ... } },
-- dans l'ordre d'affichage.
function ns.Group(search)
  local needle = (search and search ~= "") and search:lower() or nil
  local buckets, order = {}, {}

  local other = { id = "Uncategorized", name = "Other", sequence = 1000 }

  for _, record in ipairs(ns.items) do
    local keep = true
    if needle and not record.empty then
      keep = Found(record, needle)
    elseif needle and record.empty then
      keep = false
    end

    if keep then
      -- Une categorie cachee (le fourre-tout de l'original) ne doit pas faire
      -- DISPARAITRE l'objet : on le bascule dans la section visible.
      local category = ns.Categorize(record)
      if not category or category.hidden then category = other end

      local bucket = buckets[category.id]
      if not bucket then
        bucket = { category = category, items = {} }
        buckets[category.id] = bucket
        order[#order + 1] = bucket
      end
      bucket.items[#bucket.items + 1] = record
    end
  end

  -- Sections dans l'ordre de leur categorie, objets tries par nom.
  table.sort(order, function(a, b)
    local sa, sb = a.category.sequence or 999, b.category.sequence or 999
    if sa ~= sb then return sa < sb end
    return tostring(a.category.nameSort or a.category.name)
         < tostring(b.category.nameSort or b.category.name)
  end)

  for _, bucket in ipairs(order) do
    table.sort(bucket.items, function(x, y)
      if (x.quality or 0) ~= (y.quality or 0) then return (x.quality or 0) > (y.quality or 0) end
      return tostring(x.name or "") < tostring(y.name or "")
    end)
  end

  return order
end
