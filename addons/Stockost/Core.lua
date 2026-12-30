--[[-------------------------------------------------------------------------
  Stockost - inventaire par categories pour OctoForever

  Reecriture moderne de Bagshui (veechs), ecrite pour l'API de ce client
  plutot que portee depuis le Lua 5.0. Les 41 categories et leurs regles
  viennent de l'original, portees en evaluant son fichier de configuration :
  sa curation est conservee intacte.

  /bs         ouvrir ou fermer
  /bs etat    diagnostic
---------------------------------------------------------------------------]]

local ADDON, ns = ...

local DEFAULTS = {
  columns = 14,
  size = 42,           -- cote d'une case (37 = taille d'origine)
  showEmpty = true,
  stackEmpty = true,   -- une seule case vide, portant le nombre
  showKeyring = false,
  replaceBags = true,   -- remplacer les sacs de Blizzard
  auto = {},            -- lieu -> false : ne pas ouvrir la fenetre la
  report = true,        -- bilan en quittant un marchand
  bankBags = {},
  chars = {},          -- une fiche par personnage : banque, sacs, or
  schema = 0,
}

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Stockost|r : " .. tostring(msg))
end
ns.Print = Print

--[[-------------------------------------------------------------------------
  Evenements
---------------------------------------------------------------------------]]

local dirty = false

local cacheAt          -- quand relire les sacs pour la fiche du personnage

local function CacheSoon(delay)
  local at = GetTime() + delay
  if not cacheAt or at < cacheAt then cacheAt = at end
end

local function MarkDirty()
  if not ns.IsShown() then return end
  dirty = true
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("ITEM_LOCK_CHANGED")
f:RegisterEvent("QUEST_ACCEPTED")
f:RegisterEvent("QUEST_REMOVED")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
f:RegisterEvent("PLAYER_MONEY")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("PLAYER_REGEN_ENABLED")

f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    -- L'addon s'appelait Bagshui : on reprend ses donnees si elles sont la.
    StockostDB = StockostDB or BagshuiDB or {}
    BagshuiDB = nil
    ns.db = StockostDB
    for k, v in pairs(DEFAULTS) do
      if ns.db[k] == nil then ns.db[k] = v end
    end

    -- Pour reconnaitre ce compte parmi ceux que le lanceur rassemble.
    if not ns.db.uid then
      ns.db.uid = ("%d-%d"):format(time and time() or 0, math.random(1, 999999999))
    end

    -- Les premieres versions enregistraient showEmpty = false. Les valeurs
    -- par defaut ne reecrivent jamais l'existant, donc la case des emplacements
    -- libres restait invisible : on corrige une fois.
    if (ns.db.schema or 0) < 2 then
      ns.db.showEmpty = true
      ns.db.stackEmpty = true
      ns.db.schema = 2
    end
    -- 0.9 : la banque etait commune a tout le compte, sans dire a qui. On ne
    -- peut l'attribuer a personne : chacun rouvrira la sienne une fois.
    if ns.db.schema < 3 then
      ns.db.bankCache, ns.db.bankCacheAt = nil, nil
      ns.db.schema = 3
    end

  elseif event == "PLAYER_LOGIN" then
    if ns.db.replaceBags then ns.HookBlizzardBags() end
    ns.Prepare()   -- avant le premier combat
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Bagshui") then
      Print("|cffff6060l'ancien dossier Bagshui est encore la|r : supprime-le, les deux se genent.")
    end
    CacheSoon(5)   -- le temps que le serveur envoie les sacs
    local n = 0
    for _ in pairs(ns.blizzFrames) do n = n + 1 end
    Print(("charge (v%s). |cffffd100/bs|r pour ouvrir. %d fenetre(s) de sacs detectee(s).")
      :format(GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version") or "?", n))

  elseif event == "BANKFRAME_OPENED" then
    ns.bankLive = true
    local found = ns.DiscoverBank()
    ns.Prepare()
    local n = ns.CacheBank()
    Print(("banque ouverte : %d conteneur(s), %d objets retenus.")
      :format(#found, n))
    CacheSoon(1)   -- certains objets arrivent un instant apres l'ouverture
    MarkDirty()

  elseif event == "BANKFRAME_CLOSED" then
    ns.bankLive = false
    MarkDirty()

  elseif event == "PLAYERBANKSLOTS_CHANGED" then
    if ns.bankLive then ns.CacheBank() end
    MarkDirty()

  elseif event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
    -- Les objets de quete active changent de categorie.
    MarkDirty()

  elseif event == "PLAYER_REGEN_ENABLED" then
    ns.Prepare()
    MarkDirty()

  elseif event == "PLAYER_LOGOUT" then
    ns.CacheLast()

  elseif event == "PLAYER_MONEY" then
    ns.CacheMoney()
    MarkDirty()

  else
    -- Banque ouverte : on note tout de suite, elle peut se fermer d'un instant a l'autre.
    if event == "BAG_UPDATE_DELAYED" and ns.bankLive then ns.CacheBank() end
    CacheSoon(2)
    MarkDirty()
  end
end)

-- Un seul redessin par image, meme si dix evenements arrivent ensemble.
f:SetScript("OnUpdate", function()
  ns.ConsumeWantOpen()
  if ns.Learning and ns.Learning() then ns.LearnTick() end
  if cacheAt and GetTime() >= cacheAt and not (InCombatLockdown and InCombatLockdown()) then
    cacheAt = nil
    if ns.bankLive then ns.CacheBank() end
    ns.CacheBags()
    ns.Prepare()
  end
  if dirty then
    dirty = false
    ns.Update()
  end
end)

--[[-------------------------------------------------------------------------
  Remplacer les sacs de Blizzard

  hooksecurefunc AJOUTE du comportement, il n'empeche rien : accrocher
  OpenAllBags ne suffit pas, la fenetre de Blizzard s'ouvre quand meme. Il
  faut masquer ses frames quand elles s'affichent.

  On ne suppose aucun nom : on essaie une liste de candidats et on note ceux
  qui existent vraiment, consultables par /bs frames.
---------------------------------------------------------------------------]]

local CANDIDATES = {
  "ContainerFrameCombinedBags",
  "ContainerFrame1", "ContainerFrame2", "ContainerFrame3", "ContainerFrame4",
  "ContainerFrame5", "ContainerFrame6", "ContainerFrame7", "ContainerFrame8",
  "ContainerFrame9", "ContainerFrame10", "ContainerFrame11", "ContainerFrame12",
  "ContainerFrame13",
  "BackpackFrame", "BagnonFrameinventory",
}

ns.blizzFrames = {}   -- nom -> true si la frame existe sur ce client
ns.hooked = {}        -- nom -> true si on a pu l'accrocher

-- Ouvrir notre fenetre DEPUIS le OnShow de Blizzard, c'est rentrer dans son
-- code pendant qu'il construit le sien : la trace d'erreur passait par
-- ContainerFrame_GenerateFrame. On se contente de noter, et on ouvre a
-- l'image suivante.
local wantToggle = false

function ns.Swallow(frame, name)
  if ns.hooked[name] then return end
  if type(frame.HookScript) ~= "function" then return end
  local ok = pcall(frame.HookScript, frame, "OnShow", function(self)
    if not (ns.db and ns.db.replaceBags) then return end
    pcall(self.Hide, self)
    -- Une BASCULE, pas une ouverture : le jeu voit sa fenetre masquee, donc
    -- il la rouvre a chaque clic sur un sac. Sans ca, recliquer n'a jamais
    -- ferme la notre et il fallait passer par la croix.
    wantToggle = true
  end)
  if ok then ns.hooked[name] = true end
end

function ns.ConsumeWantOpen()
  if ns.Settle() then wantToggle = false return end
  if not wantToggle then return end
  wantToggle = false
  pcall(ns.Toggle)
end

function ns.HookBlizzardBags()
  for _, name in ipairs(CANDIDATES) do
    local frame = _G[name]
    if type(frame) == "table" and type(frame.Hide) == "function" then
      ns.blizzFrames[name] = true
      ns.Swallow(frame, name)
      -- Si elle est deja ouverte au moment du branchement.
      if ns.db.replaceBags and frame.IsShown and frame:IsShown() then
        pcall(frame.Hide, frame)
      end
    end
  end

  -- Ce que l'apprentissage a retenu des sessions precedentes.
  if ns.HookLearned then ns.HookLearned() end

  -- Et on garde la synchronisation par les fonctions globales, quand elles
  -- existent : elles couvrent l'ouverture au clic sur un sac.
  local function open()
    if ns.db.replaceBags and not ns.IsShown() then pcall(ns.Toggle) end
  end
  local function close(frame)
    if ns.GameCloses(frame) then return end
    if ns.db.replaceBags and ns.IsShown() then pcall(ns.Toggle) end
  end
  if type(OpenAllBags) == "function" then hooksecurefunc("OpenAllBags", open) end
  if type(CloseAllBags) == "function" then hooksecurefunc("CloseAllBags", close) end
end

--[[-------------------------------------------------------------------------
  Commandes
---------------------------------------------------------------------------]]

SLASH_STOCKOST1 = "/bs"
SLASH_STOCKOST2 = "/stockost"
SlashCmdList["STOCKOST"] = function(msg)
  local cmd, val = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")

  if cmd == "" or cmd == "toggle" then
    local ok, err = pcall(ns.Toggle)
    if not ok then
      Print("|cffff6060la fenetre n'a pas pu s'ouvrir|r : " .. tostring(err))
    else
      Print(ns.IsShown() and "fenetre ouverte." or "fenetre fermee.")
    end

  elseif cmd == "auto" then
    ns.AutoCommand(val)

  elseif cmd == "bilan" or cmd == "report" then
    ns.db.report = not ns.db.report
    Print("bilan en quittant un marchand : " .. (ns.db.report and "oui" or "non"))

  elseif cmd == "apprendre" or cmd == "learn" then
    ns.LearnStart()

  elseif cmd == "balayage" or cmd == "scan" then
    local list = ns.ScanFrames()
    if #list == 0 then
      Print("aucune frame au nom evoquant un conteneur parmi les filles de UIParent.")
    else
      Print(("%d frame(s) repere(s) par leur nom :"):format(#list))
      for _, e in ipairs(list) do
        Print(("   %-34s %s"):format(e.name, e.shown and "|cff40ff40affichee|r" or "masquee"))
      end
      Print("Je ne masque rien sur la foi d'un nom. Utilise |cffffd100/bs apprendre|r,")
      Print("ou |cffffd100/bs avaler <nom>|r pour en designer une explicitement.")
    end

  elseif cmd == "avaler" or cmd == "swallow" then
    local name = val and val:match("^(%S+)")
    local frame = name and _G[name]
    if type(frame) ~= "table" or type(frame.Hide) ~= "function" then
      Print("frame introuvable : " .. tostring(name))
    else
      ns.db.learned = ns.db.learned or {}
      ns.db.learned[name] = true
      ns.blizzFrames[name] = true
      ns.Swallow(frame, name)
      pcall(frame.Hide, frame)
      Print(name .. " retenue et masquee.")
    end

  elseif cmd == "oublier" or cmd == "forget" then
    ns.db.learned = {}
    Print("fenetres apprises oubliees. /reload pour repartir de zero.")

  elseif cmd == "frames" then
    local found, hooked = {}, {}
    for name in pairs(ns.blizzFrames) do found[#found + 1] = name end
    for name in pairs(ns.hooked) do hooked[#hooked + 1] = name end
    table.sort(found) table.sort(hooked)
    Print(("frames de sacs trouvees (%d) : %s"):format(#found,
      #found > 0 and table.concat(found, ", ") or "aucune"))
    Print(("accrochees (%d) : %s"):format(#hooked,
      #hooked > 0 and table.concat(hooked, ", ") or "aucune"))
    local learned = {}
    for name in pairs(ns.db.learned or {}) do learned[#learned + 1] = name end
    table.sort(learned)
    Print(("apprises (%d) : %s"):format(#learned,
      #learned > 0 and table.concat(learned, ", ") or "aucune"))
    Print("remplacement des sacs : " .. (ns.db.replaceBags and "ON" or "off"))

  elseif cmd == "remplacer" or cmd == "replace" then
    ns.db.replaceBags = not ns.db.replaceBags
    Print("remplacer les sacs de Blizzard : " .. (ns.db.replaceBags and "ON" or "off"))

  elseif cmd == "colonnes" or cmd == "columns" then
    local n = tonumber(val)
    if n and n >= 4 and n <= 24 then
      ns.db.columns = n
      Print("colonnes : " .. n)
      ns.Refresh()
    else
      Print("entre 4 et 24. Exemple : /bs colonnes 14")
    end

  elseif cmd == "taille" or cmd == "size" then
    local n = tonumber(val)
    if n and n >= 28 and n <= 60 then
      ns.db.size = n
      Print("taille des cases : " .. n)
      ns.Refresh()
    else
      Print("entre 28 et 60. Exemple : /bs taille 42 (actuelle : " .. tostring(ns.db.size) .. ")")
    end

  elseif cmd == "vu" or cmd == "seen" then
    ns.CacheBags()
    ns.MarkAllSeen()
    Print("tous les objets sont marques comme vus.")
    ns.Refresh()

  elseif cmd == "persos" or cmd == "chars" then
    ns.SetView("chars")
    for _, e in ipairs(ns.CharList()) do
      Print(("  %s : banque %s, sacs %d, %s"):format(e.char.name or e.key,
        e.char.bank and (#e.char.bank .. " objets") or "jamais vue",
        #(e.char.bags or {}), ns.MoneyText(e.char.money or 0)))
    end

  elseif cmd == "supprimer" or cmd == "delete" then
    local gone
    for key, c in pairs(ns.db.chars or {}) do
      if val ~= "" and (key:lower() == val or (c.name or ""):lower() == val) then gone = key end
    end
    for key, c in pairs(ns.Chars()) do
      if not gone and val ~= "" and ns.IsForeign(key) and (key:lower() == val or (c.name or ""):lower() == val) then
        return Print("ce perso est sur ton autre compte : supprime-le depuis la-bas.")
      end
    end
    if not gone then
      Print("perso inconnu. Exemple : /bs supprimer Nom")
    elseif gone == ns.CharKey() then
      Print("c'est le perso connecte, je le garde.")
    else
      ns.db.chars[gone] = nil
      Print(gone .. " supprime de la liste.")
      ns.Refresh()
    end

  elseif cmd == "vides" or cmd == "empty" then
    ns.db.showEmpty = not ns.db.showEmpty
    Print("cases vides : " .. (ns.db.showEmpty and "affichees" or "masquees"))
    ns.Refresh()

  elseif cmd == "sacs" or cmd == "bags" then
    ns.SetView("bags")
  elseif cmd == "banque" or cmd == "bank" then
    ns.SetView("bank")
    local me = ns.Me()
    local n = me and me.bank and #me.bank or 0
    Print(("banque : %d objets en memoire, conteneurs connus : %s"):format(n,
      #(ns.db.bankBags or {}) > 0 and table.concat(ns.db.bankBags, ", ") or "aucun"))
  elseif cmd == "cles2" then
    ns.SetView("keyring")

  elseif cmd == "etaler" or cmd == "spread" then
    ns.db.stackEmpty = not ns.db.stackEmpty
    Print("cases vides : " .. (ns.db.stackEmpty and "regroupees en une" or "toutes affichees"))
    ns.Refresh()

  elseif cmd == "cles" or cmd == "keyring" then
    ns.db.showKeyring = not ns.db.showKeyring
    Print("porte-cles : " .. (ns.db.showKeyring and "inclus" or "exclu"))
    ns.Refresh()

  elseif cmd == "etat" or cmd == "status" then
    ns.Scan()
    local bags = {}
    for _, b in ipairs(ns.BagList()) do bags[#bags + 1] = tostring(b) end
    Print(("sacs lus : %s"):format(table.concat(bags, ", ")))
    Print(("%d objets, %d/%d cases libres"):format(#ns.items, ns.freeSlots, ns.totalSlots))
    Print(("%d categories chargees"):format(#(ns.categories or {})))

    local sections = ns.Group(nil)
    Print(("%d sections a l'affichage"):format(#sections))
    for i = 1, math.min(#sections, 8) do
      Print(("   %-28s %d"):format(sections[i].category.name, #sections[i].items))
    end

    local errs = 0
    for rule, err in pairs(ns.ruleErrors) do
      errs = errs + 1
      if errs <= 3 then Print("|cffff6060regle en echec|r : " .. rule .. " -> " .. err) end
    end
    if errs == 0 then Print("aucune regle en echec.") end
    local de = ns.dressErrors or {}
    if #de > 0 then
      Print(("|cffff6060%d erreur(s) d'affichage|r, la premiere : %s"):format(#de, de[1]))
    else
      Print("aucune erreur d'affichage.")
    end
    Print("non implementees : " .. table.concat(ns.unimplementedRules, ", "))

  else
    Print("commandes :")
    Print("  /bs                 ouvrir ou fermer")
    Print("  /bs colonnes 14     largeur de la grille (4-24)")
    Print("  /bs taille 42       taille des cases (28-60)")
    Print("  /bs vu              eteindre le halo de tous les objets nouveaux")
    Print("  /bs persos          sacs, banque et or de tous tes persos")
    Print("  /bs supprimer Nom   retirer un perso de la liste")
    Print("  /bs auto hv         ouvrir ou non la fenetre a cet endroit")
    Print("  /bs bilan           bilan en quittant un marchand, ou non")
    Print("  /bs vides           afficher ou non les cases vides")
    Print("  /bs etaler          regrouper les cases vides ou les etaler")
    Print("  /bs cles            inclure le porte-cles")
    Print("  /bs apprendre       trouver tes sacs en te regardant les ouvrir")
    Print("  /bs balayage        lister les frames au nom de conteneur")
    Print("  /bs avaler <nom>    designer une fenetre a masquer")
    Print("  /bs oublier         effacer ce qui a ete appris")
    Print("  /bs frames          ce qui est trouve, appris, accroche")
    Print("  /bs remplacer       remplacer ou non les sacs de Blizzard")
    Print("  /bs sacs | banque   changer de vue")
    Print("  /bs etat            diagnostic")
  end
end
