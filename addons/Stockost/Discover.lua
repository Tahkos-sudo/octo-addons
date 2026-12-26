--[[-------------------------------------------------------------------------
  Stockost / Discover - trouver les fenetres de sacs du client en REGARDANT

  Deviner les noms des frames de Blizzard ne marche pas : chaque client a les
  siens, et celui-ci est une construction maison. Plutot que d'allonger une
  liste de candidats, on observe.

  Deux moyens, du plus sur au moins sur :

  1. L'APPRENTISSAGE. On note ce qui est visible, le joueur ouvre ses sacs
     normalement, on note ce qui est apparu. La difference EST la fenetre de
     sacs, quel que soit son nom. Le resultat est retenu entre deux sessions.

  2. LE BALAYAGE. On parcourt les frames filles de UIParent et on signale
     celles dont le nom evoque un conteneur. Informatif, jamais applique tout
     seul : on ne masque pas une frame sur la foi de son nom.
---------------------------------------------------------------------------]]

local ADDON, ns = ...

ns.discovered = {}     -- nom -> true : trouve par apprentissage cette session
ns.candidates = {}     -- nom -> true : repere par balayage, non applique

local watching, watchUntil, before = false, 0, nil

--[[-------------------------------------------------------------------------
  Outils
---------------------------------------------------------------------------]]

-- Toutes les frames filles de UIParent actuellement visibles.
local function VisibleChildren()
  local set = {}
  if not UIParent or type(UIParent.GetChildren) ~= "function" then return set end
  local ok, children = pcall(function() return { UIParent:GetChildren() } end)
  if not ok then return set end
  for _, child in ipairs(children) do
    if type(child) == "table" and child.IsShown then
      local okS, shown = pcall(child.IsShown, child)
      if okS and shown then set[child] = true end
    end
  end
  return set
end

local function NameOf(frame)
  if type(frame) ~= "table" or type(frame.GetName) ~= "function" then return nil end
  local ok, name = pcall(frame.GetName, frame)
  return ok and name or nil
end

--[[-------------------------------------------------------------------------
  1. Apprentissage
---------------------------------------------------------------------------]]

function ns.LearnStart()
  before = VisibleChildren()
  watching = true
  watchUntil = GetTime() + 20
  ns.Print("|cffffd100Etape 1|r : j'ai note ce qui est affiche a l'ecran.")
  ns.Print("|cffffd100Etape 2|r : ouvre tes sacs maintenant, comme d'habitude (touche B).")
  ns.Print("J'attends 20 secondes, puis je te dis ce qui est apparu.")
end

-- Appelee a chaque image tant qu'on observe.
function ns.LearnTick()
  if not watching then return end

  local now = VisibleChildren()
  local found = {}
  for frame in pairs(now) do
    if not before[frame] then
      local name = NameOf(frame)
      if name then found[#found + 1] = name end
    end
  end

  if #found > 0 then
    watching = false
    table.sort(found)
    ns.Print(("|cffffd100Etape 3|r : %d fenetre(s) apparue(s) : %s")
      :format(#found, table.concat(found, ", ")))

    ns.db.learned = ns.db.learned or {}
    local added = 0
    for _, name in ipairs(found) do
      if not ns.db.learned[name] then
        ns.db.learned[name] = true
        added = added + 1
      end
      ns.discovered[name] = true
    end

    ns.Print(("%d retenue(s) pour les prochaines sessions."):format(added))
    ns.HookLearned()
    ns.Print("Referme et rouvre tes sacs : les miens devraient prendre la place.")
    return
  end

  if GetTime() > watchUntil then
    watching = false
    ns.Print("Rien n'est apparu. Soit tes sacs etaient deja ouverts, soit leur")
    ns.Print("fenetre n'est pas fille de UIParent. Essaie |cffffd100/bs balayage|r.")
  end
end

function ns.Learning()
  return watching
end

--[[-------------------------------------------------------------------------
  2. Balayage : informatif seulement
---------------------------------------------------------------------------]]

local HINTS = { "container", "backpack", "bagframe", "bankframe", "combinedbag" }

function ns.ScanFrames()
  ns.candidates = {}
  local list = {}

  if not UIParent or type(UIParent.GetChildren) ~= "function" then return list end
  local ok, children = pcall(function() return { UIParent:GetChildren() } end)
  if not ok then return list end

  for _, child in ipairs(children) do
    local name = NameOf(child)
    if name then
      local lower = name:lower()
      for _, hint in ipairs(HINTS) do
        if lower:find(hint, 1, true) then
          ns.candidates[name] = true
          local shown = false
          local okS, s = pcall(child.IsShown, child)
          shown = okS and s or false
          list[#list + 1] = { name = name, shown = shown }
          break
        end
      end
    end
  end

  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

--[[-------------------------------------------------------------------------
  Accrochage de ce qu'on a appris
---------------------------------------------------------------------------]]

function ns.HookLearned()
  if not ns.db or not ns.db.learned then return end
  for name in pairs(ns.db.learned) do
    local frame = _G[name]
    if type(frame) == "table" and type(frame.Hide) == "function" then
      ns.blizzFrames[name] = true
      ns.Swallow(frame, name)
      if ns.db.replaceBags and frame.IsShown and frame:IsShown() then
        pcall(frame.Hide, frame)
      end
    end
  end
end
