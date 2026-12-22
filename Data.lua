-- Ideal One-Click Purveyor, Evaluator & Net (IOPEN) -- data tables.
-- Every table here comes from research on file, with the source named per
-- table. Anything the research marked single-source / TBD is NOT turned
-- into a shipped number: where a yield is not verified, the addon shows
-- no value at all rather than inventing one.
local _, IOPEN = ...

-- Lockboxes: itemID -> lockpicking skill required.
-- Source: Molinari 120100.152, data/Camelot/openable.lua (verified-in-code;
-- machine-recounted in the 2026-12-04 hotspot sweep: 26 entries).
-- Note: Puzzle Box (227937) and [DNT] Super Strong Lockbox (241233) are
-- single-source for existing in game at all (TBD in the sweep); their skill
-- values are Molinari's shipped data and are harmless if the box is real.
IOPEN.Openable = {
	[4632] = 1,    -- Ornate Bronze Lockbox
	[4633] = 25,   -- Heavy Bronze Lockbox
	[4634] = 70,   -- Iron Lockbox
	[4636] = 125,  -- Strong Iron Lockbox
	[4637] = 175,  -- Steel Lockbox
	[4638] = 225,  -- Reinforced Steel Lockbox
	[5046] = 70,   -- Locked Gift
	[5758] = 225,  -- Mithril Lockbox
	[5759] = 225,  -- Thorium Lockbox
	[5760] = 225,  -- Eternium Lockbox
	[6354] = 1,    -- Small Locked Chest
	[6355] = 70,   -- Sturdy Locked Chest
	[6712] = 1,    -- Practice Lock
	[7209] = 1,    -- Tazan's Satchel
	[7869] = 70,   -- Lucius's Lockbox
	[12033] = 275, -- Thaurissan Family Jewels
	[13875] = 175, -- Ironbound Locked Chest
	[13918] = 250, -- Reinforced Locked Chest
	[16882] = 1,   -- Battered Junkbox
	[16883] = 70,  -- Worn Junkbox
	[16884] = 175, -- Sturdy Junkbox
	[16885] = 250, -- Heavy Junkbox
	[24282] = 5000, -- Rogue's Diary
	[208838] = 1,  -- Dark Iron Lockbox
	[227937] = 175, -- Puzzle Box
	[241233] = 305, -- [DNT] Super Strong Lockbox
}

-- Comprehension scrolls: itemID -> Comprehension rank required.
-- The action is the Comprehend Scroll spell (1296017) cast on the scroll;
-- skill line 3012. Source: Molinari 120100.152, data/Camelot/
-- comprehensible.lua (verified-in-code; 17 entries, rank gates exactly
-- 1 / 15 / 50 / 175, corroborated by ShatterBar's independent DB2 pass and
-- by WowHandbook's "all 17" statement in the 2026-12-04 sweep).
IOPEN.Comprehensible = {
	[211780] = 1,   -- Scroll: KWYJIBO
	[211785] = 1,   -- Scroll: CWAL
	[211786] = 1,   -- Scroll: CHAP BALK WELLES
	[211787] = 1,   -- Scroll: LOWER PING WHOMEVER
	[211784] = 15,  -- Scroll: WUBBA WUBBA
	[211853] = 15,  -- Scroll: VOCE WELL
	[211854] = 15,  -- Scroll: OMIT KESA
	[211855] = 15,  -- Scroll: STHENIC LUNATE
	[213543] = 50,  -- Scroll: UPDOG
	[213544] = 50,  -- Scroll: TOPAZ YORAK
	[213545] = 50,  -- Scroll: PEATCHY ATTAX
	[213546] = 50,  -- Scroll: SHOOBEEDOOP
	[213547] = 50,  -- Scroll: THAW WORDS
	[281015] = 175, -- Scroll: DOST OREM
	[281016] = 175, -- Scroll: FORGOT HOOF THUD
	[281017] = 175, -- Scroll: KEEP CLEF FOCI
	[281018] = 175, -- Scroll: RARE SERVICHI RADAR
}

-- Key items that open lockboxes: itemID -> {strength, profession skill ID,
-- profession skill required, player level required}.
-- Source: Molinari 120100.152, data/Camelot/keys.lua (verified-in-code;
-- the Scroll of Khadgar's Unlocking tuple {125, 0, 0, 25} was corroborated
-- against the published item tooltip in the 2026-12-04 sweep).
-- Profession 164 is Blacksmithing (skeleton keys); 0 means no profession.
IOPEN.Keys = {
	[15869] = {25, 164, 75, 0},   -- Silver Skeleton Key
	[15870] = {125, 164, 125, 0}, -- Golden Skeleton Key
	[15871] = {200, 164, 175, 0}, -- Truesilver Skeleton Key
	[15872] = {300, 164, 250, 0}, -- Arcanite Skeleton Key
	[277492] = {125, 0, 0, 25},   -- Scroll of Khadgar's Unlocking
}

-- Forever items the generic disenchant rules miss but which ARE
-- disenchantable. Source: Molinari 120100.152, data/Camelot/
-- disenchantable.lua (verified-in-code; the whole 7-item list).
IOPEN.DisenchantableExtra = {
	[242266] = true, -- World of Wardcraft
	[242267] = true, -- From Arcanist to Archmage
	[242268] = true, -- If You Give a Crusader an Enchant
	[242363] = true, -- Who, What, Where, When, and Die!
	[247883] = true, -- Crude Wax Effigy
	[275724] = true, -- Hexed Pendant
	[279258] = true, -- Wild Leather Armor Kit
}

-- Enchanter-crafted wands are never disenchantable.
-- The four Classic wands are in Disenchantry 1.2.7's base exclusion list;
-- the five Forever wands are corroborated by TWO independent addons
-- (Disenchantry's Forever list + Molinari's Camelot list, 2026-12-04
-- sweep). Novice's Practice Wand (247789) needs no entry here: it was
-- verified Common quality on 2026-12-19, so the quality gate already
-- refuses it before any exclusion list is consulted.
IOPEN.NoDisenchant = {
	[11287] = true, -- Lesser Magic Wand
	[11288] = true, -- Greater Magic Wand
	[11289] = true, -- Lesser Mystic Wand
	[11290] = true, -- Greater Mystic Wand
	[249144] = true, -- Twisted Nether Wand
	[249232] = true, -- Lesser Eternal Wand
	[249234] = true, -- Dreambough Wand
	[249237] = true, -- Greater Eternal Wand
	[249385] = true, -- Brilliant Wand
}

-- Disenchant yield tables, original-era item levels (Forever is an
-- original-era client; the Outland/Northrend rows other addons carry are
-- for other flavours and are not shipped here).
-- Structure: quality x armor/weapon x item level, per warcraft.wiki.gg's
-- disenchanting tables; the bracket structure is corroborated by Buddy,
-- Disenchantry and Disenchant Helper (2026-12-04 sweep, section 1.2).
-- Table form copied from Disenchantry 1.2.7's DisenchantResults.lua
-- (positional rows, read in full for the 2026-12-02 research pass).
--
-- Uncommon row: {minIlvl, maxIlvl, dustID, essenceID, shardID,
--   armorDustChance, weaponDustChance, armorEssenceChance,
--   weaponEssenceChance, dustMinQty, dustMaxQty, essenceMinQty,
--   essenceMaxQty}  -- shards always yield 1 at the remaining chance.
IOPEN.YieldUncommon = {
	{5, 15, 10940, 10938, nil, 80, 20, 20, 80, 1, 2, 1, 2},
	{16, 20, 10940, 10939, 10978, 75, 20, 20, 75, 2, 3, 1, 2},
	{21, 25, 10940, 10998, 10978, 75, 15, 15, 75, 4, 6, 1, 2},
	{26, 30, 11083, 11082, 11084, 75, 20, 20, 75, 1, 2, 1, 2},
	{31, 35, 11083, 11134, 11138, 75, 20, 20, 75, 2, 5, 1, 2},
	{36, 40, 11137, 11135, 11139, 75, 20, 20, 75, 1, 2, 1, 2},
	{41, 45, 11137, 11174, 11177, 75, 20, 20, 75, 2, 5, 1, 2},
	{46, 50, 11176, 11175, 11178, 75, 20, 20, 75, 1, 2, 1, 2},
	{51, 55, 11176, 16202, 14343, 75, 20, 22, 75, 2, 5, 1, 2},
	{56, 60, 16204, 16203, 14344, 75, 20, 22, 75, 1, 2, 1, 2},
	{61, 65, 16204, 16203, 14344, 75, 20, 22, 75, 2, 5, 2, 3},
}

-- FOREVER OVERRIDE (corroborated by 2+ independent sources, 2026-12-04
-- sweep section 1.1: forever-bugs #351 loot-recorded disenchants +
-- Disenchantry's code + Buddy's Forever branch): uncommon WEAPONS at
-- item level 21-30 yield Greater Magic Essence (10939) on Forever,
-- not the Astral essences the Classic table gives. Armor is unchanged.
IOPEN.ForeverWeaponEssenceOverride = { minIlvl = 21, maxIlvl = 30, essenceID = 10939 }

-- Rare row: {minIlvl, maxIlvl, shardID} at 100%, or
-- {minIlvl, maxIlvl, shardID, secondID} at 99.5% / 0.5%. Quantity 1.
IOPEN.YieldRare = {
	{1, 25, 10978}, {26, 30, 11084}, {31, 35, 11138}, {36, 40, 11139},
	{41, 45, 11177}, {46, 50, 11178}, {51, 55, 14343}, {56, 80, 14344, 20725},
}

-- Epic row: {minIlvl, maxIlvl, materialID, minQty, maxQty} at 100%.
IOPEN.YieldEpic = {
	{40, 45, 11177, 2, 4}, {46, 50, 11178, 2, 4}, {51, 55, 14343, 2, 4},
	{56, 60, 20725, 1, 1}, {61, 88, 20725, 1, 2},
}

-- Forever rares (quality 3, item ID >= 200000) have NO verified yield
-- data anywhere (2026-12-04 sweep section 1.4). IOPEN shows no disenchant
-- value for them. That rule lives in IOPEN.lua, not in a table, so it can
-- never drift into a guessed number.
