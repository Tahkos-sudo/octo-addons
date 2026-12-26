--[[-------------------------------------------------------------------------
  Stockost / Rules - l'evaluateur de regles

  Les categories portent des regles ecrites en Lua, telles que Bagshui les
  ecrivait :

      Type("Consumable")
      Type("Recipe") and Subtype("Book") and RequiresClass(character.localizedClass)
      Tooltip("Must remain seated while eating") and Tooltip("well fed")

  Chaque regle est compilee une fois, puis evaluee dans un environnement ou
  ces fonctions lisent l'objet en cours d'examen. C'est la meme approche que
  l'original, et c'est ce qui permet de reprendre ses 41 categories sans en
  reecrire une seule.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local item          -- l'objet en cours d'examen, lu par les fonctions de regles
local env = {}      -- environnement d'execution des regles
local compiled = {} -- regle (texte) -> fonction, ou false si elle n'a pas compile

ns.ruleErrors = {}

--[[-------------------------------------------------------------------------
  Outils
---------------------------------------------------------------------------]]

local function lower(s)
  return type(s) == "string" and s:lower() or nil
end

-- Vrai si `haystack` contient l'un des textes donnes, casse ignoree.
local function containsAny(haystack, ...)
  if type(haystack) ~= "string" then return false end
  local h = haystack:lower()
  for i = 1, select("#", ...) do
    local needle = select(i, ...)
    if type(needle) == "string" and needle ~= ""
       and h:find(needle:lower(), 1, true) then
      return true
    end
  end
  return false
end

-- Vrai si la valeur egale l'un des arguments, casse ignoree.
local function equalsAny(value, ...)
  local v = lower(value)
  if not v then return false end
  for i = 1, select("#", ...) do
    local a = select(i, ...)
    if type(a) == "string" and v == a:lower() then return true end
    if type(a) == "number" and value == a then return true end
  end
  return false
end

--[[-------------------------------------------------------------------------
  Infobulles

  Neuf categories de Bagshui reposent dessus, parce qu'en vanilla la
  nourriture et les boissons sont toutes "Consumable / Consumable" : seul le
  texte de l'infobulle les distingue. Le client expose C_TooltipInfo, donc on
  peut le faire proprement, sans infobulle cachee a gratter.
---------------------------------------------------------------------------]]

local tipCache = {}

local function TooltipText(it)
  if not it or not it.id then return "" end
  local key = it.link or it.id
  local cached = tipCache[key]
  if cached ~= nil then return cached end

  local text = ""
  -- Un objet garde en memoire n'est plus dans ce sac : lire la case donnerait
  -- l'infobulle d'un AUTRE objet. On passe alors par son lien.
  local read, a, b
  if C_TooltipInfo and it.offline then
    read, a = C_TooltipInfo.GetHyperlink, it.link
  elseif C_TooltipInfo and it.bag and it.slot then
    read, a, b = C_TooltipInfo.GetBagItem, it.bag, it.slot
  end
  if read and a then
    local ok, data = pcall(read, a, b)
    if ok and type(data) == "table" and data.lines then
      local parts = {}
      for _, line in ipairs(data.lines) do
        if type(line) == "table" then
          if line.leftText  then parts[#parts + 1] = line.leftText  end
          if line.rightText then parts[#parts + 1] = line.rightText end
        end
      end
      text = table.concat(parts, "\n"):lower()
    end
  end

  -- On ne retient que ce qui a vraiment ete lu : une infobulle vide peut
  -- simplement vouloir dire que l'objet n'est pas encore en cache.
  if text ~= "" then tipCache[key] = text end
  return text
end

function ns.ClearTooltipCache()
  tipCache = {}
end

--[[-------------------------------------------------------------------------
  Les fonctions de regles
---------------------------------------------------------------------------]]

function env.Type(...)        return equalsAny(item and item.type, ...) end
function env.Subtype(...)     return equalsAny(item and item.subtype, ...) end
function env.Name(...)        return containsAny(item and item.name, ...) end
function env.EquipLocation(...) return equalsAny(item and item.equipLoc, ...) end

function env.Quality(...)
  if not item or item.quality == nil then return false end
  for i = 1, select("#", ...) do
    if item.quality == select(i, ...) then return true end
  end
  return false
end

function env.EmptySlot()
  return item ~= nil and item.empty == true
end

function env.Id(...)
  if not item or not item.id then return false end
  for i = 1, select("#", ...) do
    if item.id == select(i, ...) then return true end
  end
  return false
end

function env.Tooltip(...)
  return containsAny(TooltipText(item), ...)
end

function env.Soulbound()
  if not item then return false end
  if item.isBound ~= nil then return item.isBound == true end
  return containsAny(TooltipText(item), "soulbound")
end

function env.BindsOnEquip()
  return containsAny(TooltipText(item), "binds when equipped")
end

function env.Equipped()
  return item ~= nil and item.equipped == true
end

function env.ActiveQuest()
  return item ~= nil and item.questActive == true
end

function env.RequiresClass(...)
  local tip = TooltipText(item)
  if tip == "" then return false end
  for i = 1, select("#", ...) do
    local class = select(i, ...)
    if type(class) == "string" and class ~= ""
       and tip:find("classes: " .. class:lower(), 1, true) then
      return true
    end
  end
  return false
end

-- Type de sac : un conteneur specialise (carquois, sacoche d'herbes...).
function env.BagType(...)
  return equalsAny(item and item.subtype, ...)
end
env.ContainerType = env.BagType

-- Non encore implementees : elles demandent les tables de metiers et
-- PeriodicTable de l'original. Elles renvoient faux plutot que de planter,
-- donc les categories concernees restent simplement vides.
function env.PeriodicTable()     return false end
function env.ProfessionCraft()   return false end
function env.ProfessionReagent() return false end

ns.unimplementedRules = { "PeriodicTable", "ProfessionCraft", "ProfessionReagent" }

--[[-------------------------------------------------------------------------
  Compilation et evaluation
---------------------------------------------------------------------------]]

-- Le personnage, utilise par certaines regles (ClassBooks).
local function Character()
  local localized, token = UnitClass("player")
  return {
    localizedClass = localized,
    class = token,
    name = UnitName("player"),
    level = UnitLevel("player"),
  }
end

local function Environment()
  if not env.character then env.character = Character() end
  return env
end

-- Compile une regle, une seule fois. Renvoie nil si elle est inutilisable.
local ALWAYS = function() return true end

local function Compile(rule)
  local c = compiled[rule]
  if c ~= nil then return c or nil end

  -- "*" est l'expression de Bagshui qui accepte tout, pas du Lua.
  if rule == "*" then
    compiled[rule] = ALWAYS
    return ALWAYS
  end

  if type(loadstring) ~= "function" or type(setfenv) ~= "function" then
    compiled[rule] = false
    ns.ruleErrors[rule] = "loadstring/setfenv indisponibles sur ce client"
    return nil
  end

  local fn, err = loadstring("return (" .. rule .. ")")
  if not fn then
    compiled[rule] = false
    ns.ruleErrors[rule] = tostring(err)
    return nil
  end

  setfenv(fn, Environment())
  compiled[rule] = fn
  return fn
end

-- Cet objet correspond-il a cette categorie ?
function ns.Matches(category, candidate)
  -- Liste explicite d'identifiants : elle prime, c'est ainsi que Bagshui
  -- rattrape les objets que la regle ne peut pas deviner.
  if category.list and candidate and candidate.id then
    for _, id in ipairs(category.list) do
      if id == candidate.id then return true end
    end
  end

  if not category.rule then return false end

  local fn = Compile(category.rule)
  if not fn then return false end

  item = candidate
  local ok, result = pcall(fn)
  item = nil

  if not ok then
    ns.ruleErrors[category.rule] = tostring(result)
    return false
  end
  return result and true or false
end

-- Les categories triees par ordre d'evaluation : la premiere qui accepte gagne.
local sorted

function ns.SortedCategories()
  if sorted then return sorted end
  sorted = {}
  for _, c in ipairs(ns.categories or {}) do sorted[#sorted + 1] = c end
  table.sort(sorted, function(a, b)
    if a.sequence ~= b.sequence then return (a.sequence or 999) < (b.sequence or 999) end
    return tostring(a.id) < tostring(b.id)
  end)
  return sorted
end

-- Dans quelle categorie ranger cet objet ?
function ns.Categorize(candidate)
  for _, category in ipairs(ns.SortedCategories()) do
    if ns.Matches(category, candidate) then return category end
  end
  return nil
end
