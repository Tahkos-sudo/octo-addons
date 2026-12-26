-- Genere par scripts/port_categories.py + gen_categories.py.
--
-- Les categories de Bagshui, portees en EVALUANT son Config/Categories.lua
-- avec sa traduction anglaise, pas en le recopiant : la curation d'origine
-- est conservee telle quelle, regles comprises.
--
-- sequence : ordre d'evaluation, du plus petit au plus grand. La premiere
-- regle qui accepte l'objet gagne.

local ADDON, ns = ...

-- 41 categories.
ns.categories = {
  { id = "ActiveQuest", name = "Active Quest Items", sequence = 61, nameSort = "Quest Items", rule = "ActiveQuest()" },
  { id = "Disguises", name = "Disguises", sequence = 64, rule = "Name(\"Hallowed Wand\")",
    list = { 6657, 8529, 17712, 18258, 20557, 21212, 21213, 50744 } },
  { id = "ClassBooks", name = "Class Books", sequence = 65, rule = "Type(\"Recipe\") and Subtype(\"Book\") and RequiresClass(character.localizedClass)" },
  { id = "ProfessionCrafts", name = "Profession Crafts (Learned Recipes)", sequence = 66, nameSort = "Profession Crafts", rule = "ProfessionCraft()" },
  { id = "Recipes", name = "Recipes", sequence = 66, rule = "Type(\"Recipe\")" },
  { id = "FoodBuffs", name = "Food Buffs", sequence = 67, nameSort = "Consumables - Buffs - Food Buffs", rule = "Tooltip(\"Must remain seated while eating\") and Tooltip(\"well fed\", \"also increases your\")" },
  { id = "TradeTools", name = "Trade Tools", sequence = 67,
    list = { 2901, 4471, 5956, 6218, 6219, 6339, 7005, 9149, 11130, 11145, 16207 } },
  { id = "ClassReagents", name = "Class Reagents", sequence = 68 },
  { id = "Elixirs", name = "Elixirs", sequence = 68, nameSort = "Consumables - Buffs - Elixirs", rule = "Name(\"Elixir\")",
    list = { 3388, 3826, 8410, 8411, 8412, 8423, 8424, 9088, 13506, 13510, 13511, 13512, 13513, 20004, 20007, 20079, 20080, 20081 } },
  { id = "Food", name = "Food", sequence = 68, nameSort = "Consumables - Food/Drink - Food", rule = "Tooltip(\"Must remain seated while eating\")" },
  { id = "Juju", name = "Juju", sequence = 68, nameSort = "Consumables - Buffs - Juju", rule = "Type(\"Quest\") and Name(\"Juju\")",
    list = { 12820 } },
  { id = "ProfessionBags", name = "Profession Bags (Trained)", sequence = 68, rule = "BagType(ProfessionBag)" },
  { id = "ProfessionReagents", name = "Profession Reagents (Learned Recipes)", sequence = 68, nameSort = "Profession Reagents", rule = "ProfessionReagent()" },
  { id = "Runes", name = "Runes", sequence = 68, nameSort = "Consumables - Potions - Runes",
    list = { 5509, 5510, 5511, 5512, 5513, 5514, 8007, 8008, 9421, 11562, 11951, 11952, 12662, 15723, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013, 20520, 22682 } },
  { id = "ClassItems", name = "Class Items", sequence = 69 },
  { id = "Drink", name = "Drink", sequence = 69, nameSort = "Consumables - Food/Drink - Drink", rule = "Tooltip(\"Must remain seated while drinking\")" },
  { id = "PotionsHealth", name = "Health Potions", sequence = 69, nameSort = "Consumables - Potions - Health", rule = "Tooltip(\"/Restores [%d.]+ to [%d.]+ health\\./\")" },
  { id = "PotionsMana", name = "Mana Potions", sequence = 69, nameSort = "Consumables - Potions - Mana", rule = "Tooltip(\"/Restores [%d.]+ to [%d.]+ mana\\./\")" },
  { id = "Scrolls", name = "Scrolls", sequence = 69, nameSort = "Consumables - Buffs - Juju", rule = "Name(\"^Scroll of\")" },
  { id = "TWGlyphs", name = "Glyphs (Turtle WoW)", sequence = 69, rule = "Type(\"Key\") and Name(\"Glyph\")" },
  { id = "Quest", name = "Quest Items", sequence = 75, rule = "Type(\"Quest\") or Tooltip(\"Quest Item\")" },
  { id = "EquippedGear", name = "Equipped Gear", sequence = 87, nameSort = "Gear - My Gear - Equipped Gear", rule = "Equipped()" },
  { id = "Teleports", name = "Teleports", sequence = 87,
    list = { 6948, 18984, 18986, 51313, 61000 } },
  { id = "Bags", name = "Bags", sequence = 88, rule = "Type(\"Container\", \"Quiver\")" },
  { id = "SoulboundGear", name = "Soulbound Gear", sequence = 88, nameSort = "Gear - My Gear - Soulbound Gear", rule = "Soulbound() and Type(\"Armor\", \"Weapon\")" },
  { id = "BOE", name = "Bind on Equip", sequence = 89, nameSort = "Gear - Bind on Equip", rule = "BindsOnEquip()" },
  { id = "Explosives", name = "Explosives", sequence = 89, rule = "Subtype(\"Explosives\")" },
  { id = "AllProfessionBags", name = "Profession Bags (All)", sequence = 90, rule = "BagType(AllProfessionBags)" },
  { id = "Armor", name = "Armor", sequence = 90, nameSort = "Gear - Other - Armor", rule = "Type(\"Armor\")" },
  { id = "Consumables", name = "Consumables", sequence = 90, rule = "Type(\"Consumable\")" },
  { id = "TradeGoods", name = "Trade Goods", sequence = 90, rule = "Type(\"Trade Goods\") or BagType(AllProfessionBags)" },
  { id = "Weapons", name = "Weapons", sequence = 90, nameSort = "Gear - Other - Weapons", rule = "Type(\"Weapon\")" },
  { id = "QualGray", name = "Gray Items", sequence = 99, nameSort = "_Gray Items", rule = "Quality(0)" },
  { id = "EmptySlot", name = "Empty Slots", sequence = 100, rule = "EmptySlot()" },
  { id = "Uncategorized", name = "Uncategorized", sequence = 102, rule = "*", hidden = true },
  { id = "Bandages", name = "First Aid", sequence = 999, rule = "(Subtype(\"Consumables\") and Name(\"Bandage\", \"Anti-Venom\")) or PeriodicTable(\"Consumable.Bandage\", \"Misc.Antivenom\")" },
  { id = "Companions", name = "Companions", sequence = 999, rule = "Tooltip(\"Right Click to summon and dismiss your\")" },
  { id = "KeyAndKeyLike", name = "Keys", sequence = 999, rule = "Type(\"Key\")",
    list = { 9240, 12344, 15138, 16309, 17191, 17333, 18266, 18268, 21986, 22014, 22754 } },
  { id = "Mounts", name = "Mounts", sequence = 999, rule = "Tooltip(\"Use: Summons and dismisses a rideable\", \"Use: Emits a high frequency sound\")" },
  { id = "Potions", name = "Potions", sequence = 999, nameSort = "Consumables - Potions", rule = "Name(\"Potion\")" },
  { id = "WeaponBuffs", name = "Weapon Buffs", sequence = 999, nameSort = "Consumables - Buffs - Weapon Buffs", rule = "Name(\"Frost Oil\", \"Mana Oil\", \"Shadow Oil\", \"Sharpening Stone\", \"Weightstone\", \"Wizard Oil\")" },
}
