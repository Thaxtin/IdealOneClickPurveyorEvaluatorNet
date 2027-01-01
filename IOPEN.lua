-- Ideal One-Click Purveyor, Evaluator & Net (IOPEN)
-- Bag-item tooltips carry the decision: hover an item in your bags
-- and IOPEN appends what disenchanting it should yield (the
-- breakdown, from verified yield tables -- see Data.lua) and what
-- that is worth on average, set against the item's average auction
-- price with the better figure lit gold; lockboxes show their
-- unopened price and the skill they need, scrolls their price and
-- tier. One window with three tabs gathers the same items in an
-- At a Glance list (Disenchant / Lockboxes / Comprehension scrolls)
-- beside What's New and About. A click on a row starts the deed and
-- a click on the item in your bags finishes it (two clicks);
-- holding the chosen modifier and clicking an item in your bags
-- does it in ONE click. Every price comes from ONE price add-on --
-- Auctionator's average, AuctionMaster's median, Auctioneer's
-- market value or TradeSkillMaster's realm value, tried in that
-- order (v0.3.8, the provider layer) -- and is labelled with the
-- add-on it came from; prices are never blended across add-ons.
-- The vendor price is the quiet fallback when no price add-on has
-- a number -- a value that is not known is never invented.
--
-- Build pattern (verified in the 2026-12-05 virtual-container research;
-- the click recipes record-proven on Jason's live client by the
-- Add-on Testing Lab's iopen.clicks probe, rounds 1-2, 2026-12-12/13):
-- the WINDOW ROWS are SecureActionButtonTemplate buttons armed with
-- type="spell" + the spell NAME + target-item "bag slot", registered
-- for AnyDown -- this client's ActionButtonUseKeyDown is 1, so the
-- press-down is the only edge that fires (all four AnyUp recipes
-- recorded nothing). target-item parks the spell in targeting mode,
-- so a row click is honestly two clicks: the row, then the item.
-- The IN-BAG OVERLAY arms the Molinari shape instead (see
-- ArmOverlayButton): a button sitting ON the bag slot, carrying the
-- modified type attribute, target-bag/target-slot and the numeric
-- spell ID -- the only one-click completion the probe ever recorded.
-- Attributes are armed out of combat only, refresh on
-- BAG_UPDATE_DELAYED, deferred rebuild on PLAYER_REGEN_ENABLED, and
-- a stale-slot check on every click (copied from Disenchant Helper)
-- so a click can never hit the wrong item.
local ADDON, IOPEN = ...

IOPEN.VERSION = "1.4.0"
-- Test-build tell (SOP §27, copied IRS IsTestBuild shape):
-- publish identity (no -T, no T prefix) goes dark.
function IOPEN.IsTestBuild()
	return (type(IOPEN.VERSION) == "string" and IOPEN.VERSION:sub(-2) == "-T")
end
IOPEN.FULLNAME = "Ideal One-Click Purveyor, Evaluator & Net"

local SPELL_DISENCHANT = 13262
local SPELL_PICK_LOCK = 1804
local SPELL_COMPREHEND = 1296017
local SKILL_COMPREHENSION = 3012
local SKILL_BLACKSMITHING = 164

--------------------------------------------------------------------------
-- Output: test builds talk to the chat frame named "Test" when it exists
-- (house convention), falling back to the default chat frame.
--------------------------------------------------------------------------
local function Print(msg)
	local frame = DEFAULT_CHAT_FRAME
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		local name = GetChatWindowInfo and GetChatWindowInfo(i)
		if name == "Test" then
			frame = _G["ChatFrame" .. i] or frame
			break
		end
	end
	frame:AddMessage("|cff66ccff" .. IOPEN.FULLNAME .. ":|r " .. tostring(msg))
end
IOPEN.Print = Print

--------------------------------------------------------------------------
-- Settings (account-wide)
--------------------------------------------------------------------------
-- One-time copy-over migration (v0.3.7; family rule 2026-12-15 --
-- SavedVariables globals carry the addon's full name): settings used
-- to live in the IOPENDB global; they now live in
-- IdealOneClickPurveyorEvaluatorNetDB. On first load, if the new
-- global is empty and the old one holds data, the data moves across
-- BEFORE anything else reads it, so no existing setting is orphaned
-- by the rename. Runs at file scope: SavedVariables are already in
-- memory when this file executes, and nothing above this point has
-- touched either global.
if type(IOPENDB) == "table" and next(IOPENDB) ~= nil
	and (type(IdealOneClickPurveyorEvaluatorNetDB) ~= "table"
		or next(IdealOneClickPurveyorEvaluatorNetDB) == nil) then
	IdealOneClickPurveyorEvaluatorNetDB = IOPENDB
end

local function DB()
	IdealOneClickPurveyorEvaluatorNetDB = IdealOneClickPurveyorEvaluatorNetDB or {}
	local db = IdealOneClickPurveyorEvaluatorNetDB
	if db.modifier ~= "ALT" and db.modifier ~= "CTRL"
		and db.modifier ~= "SHIFT" and db.modifier ~= "CTRLALT" then
		db.modifier = "ALT"
	end
	if type(db.minimapAngle) ~= "number" then db.minimapAngle = 200 end
	if type(db.minimapShow) ~= "boolean" then db.minimapShow = true end
	if type(db.barShow) ~= "boolean" then db.barShow = true end
	if type(db.barSnap) ~= "boolean" then db.barSnap = true end
	if type(db.barShowIcon) ~= "boolean" then db.barShowIcon = true end
	if type(db.barShowLabel) ~= "boolean" then db.barShowLabel = true end
	if type(db.barShowColored) ~= "boolean" then db.barShowColored = true end
	-- The pre-publish anomaly log is stripped in this shipping
	-- build (v0.3.8): a log a test build saved is dropped here, so
	-- the shipped SavedVariables carry no log footprint at all.
	if db.log ~= nil then db.log = nil end
	return db
end

--------------------------------------------------------------------------
-- (The pre-publish anomaly log that lived here was stripped for
-- the shipping build, v0.3.8: no diagnostic logging of any kind
-- ships. Its old call sites are plain control flow now -- a guard
-- hit or a failed read is an ordinary outcome with an ordinary
-- fallback, never an error and never a note.)
--------------------------------------------------------------------------

-- Secret-value check (family lesson, 2026-12-14): on this client
-- ANY value the game API hands an addon is secret until proven
-- plain, and the check comes before every use -- indexing,
-- storing, AND comparing; even comparing a secret value throws.
-- The checker itself may not exist on every build of the client,
-- so its absence (or its own failure) reads as "not proven
-- secret" and the caller carries on as before.
local function IsSecretValue(value)
	if type(issecretvalue) ~= "function" then return false end
	local ok, secret = pcall(issecretvalue, value)
	return ok and secret == true
end

--------------------------------------------------------------------------
-- Bag-click modifier names (used by the At a Glance cycle button,
-- the bag-tooltip hint line, the in-bag fallback and the slash
-- command alike). The overlay routes
-- its click through the MODIFIED type attribute for the chosen
-- modifier ("alt-type1" and kin) -- Molinari's shape, record-proven
-- in the Lab's probe round 2 (2026-12-13); see ArmOverlayButton.
-- DisarmButton clears every routed attribute, plain and prefixed
-- alike, so no stale route survives a modifier switch or an upgrade.
--------------------------------------------------------------------------
local MODIFIER_LABEL = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", CTRLALT = "Ctrl+Alt" }
IOPEN.MODIFIER_LABEL = MODIFIER_LABEL -- the Titan file's menu radios read the same labels
local MODIFIER_TYPE_ATTRIBUTE = { ALT = "alt-type1", CTRL = "ctrl-type1", SHIFT = "shift-type1", CTRLALT = "alt-ctrl-type1" }

--------------------------------------------------------------------------
-- Compatibility helpers (Forever is a 3.3.5a-based client, interface
-- 16001; every helper prefers the C_ namespace the shipped Forever addons
-- use and falls back to the classic globals).
--------------------------------------------------------------------------
local function BagItemLink(bag, slot)
	if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	if C_Container and C_Container.GetContainerItemLink then
		return C_Container.GetContainerItemLink(bag, slot)
	end
	return GetContainerItemLink and GetContainerItemLink(bag, slot)
end

local function BagNumSlots(bag)
	if C_Container and C_Container.GetContainerNumSlots then
		return C_Container.GetContainerNumSlots(bag) or 0
	end
	return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function BagItemCount(bag, slot)
	if GetContainerItemInfo then
		local _, count = GetContainerItemInfo(bag, slot)
		if count then return count end
	end
	if C_Container and C_Container.GetContainerItemInfo then
		local info = C_Container.GetContainerItemInfo(bag, slot)
		if type(info) == "table" then return info.stackCount or 1 end
	end
	return 1
end

local function ItemIDFromLink(link)
	if not link then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

-- Returns name, quality, itemLevel, sellPrice, classID, equipLoc, texture
-- The read is pcall-isolated (v0.3.5): classification leans on
-- this helper everywhere, so a throwing item API must read as "no
-- information" (the callers' ordinary nil path), never as an error
-- escaping into a tooltip or a scan. A value the secrecy check
-- flags is treated the same way: a secret name/quality/price
-- cannot be compared or stored, so the item reads as unknown
-- rather than poisoning its callers.
local function ItemInfo(itemID)
	if not itemID then return nil end
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return nil end
	local ok, name, _, quality, ilvl, _, _, _, _, equipLoc, texture, sellPrice, classID = pcall(getInfo, itemID)
	if not ok then
		return nil
	end
	if IsSecretValue(name) or IsSecretValue(quality) or IsSecretValue(sellPrice) then
		return nil
	end
	if not name then return nil end
	return name, quality, ilvl, sellPrice, classID, equipLoc, texture
end

-- Soulbound (v0.3.4): GetItemInfo's fourteenth return is the item's
-- bind type -- the same modern layout ItemInfo above already relies
-- on for classID at position 12 -- and 1 is bind-on-acquire, which
-- is what soulbound means for an item sitting in the bags. Jason's
-- amendment when he ruled the values-for-everyone design: the
-- soulbound exclusion is a refinement, not a requirement, so this
-- read stays deliberately small -- no tooltip scanning, no second
-- source. If the read is unavailable or fails, the item counts as
-- NOT soulbound: the knowledge errs open, never invents a bind.
local function IsSoulboundItem(itemID)
	if not itemID then return false end
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return false end
	local ok, bindType = pcall(function() return select(14, getInfo(itemID)) end)
	if not ok then
		-- The read failing open is by design (see above): the
		-- exclusion simply does not apply to this item.
		return false
	end
	return bindType == 1
end

-- The icon texture for an item ID (v0.2.2, for the material lines
-- in the bag-tooltip breakdown): the client's dedicated icon
-- lookup first (C_Item.GetItemIconByID, then the old global),
-- the item-info texture as the last resort, every call
-- pcall-isolated. An ID whose icon cannot be resolved returns
-- nil and the caller prints the line WITHOUT an icon -- never a
-- blank or question-mark texture.
local function ItemIconTexture(itemID)
	if not itemID then return nil end
	if C_Item and C_Item.GetItemIconByID then
		local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
		if ok and icon then return icon end
	end
	if GetItemIcon then
		local ok, icon = pcall(GetItemIcon, itemID)
		if ok and icon then return icon end
	end
	local _, _, _, _, _, _, texture = ItemInfo(itemID)
	return texture
end

-- The bag tooltip's line height, for sizing inline icons to the
-- text they sit beside: the normal font's own size, read once.
local tooltipIconSize
local function TooltipIconSize()
	if tooltipIconSize then return tooltipIconSize end
	local size = 12
	if GameFontNormal and GameFontNormal.GetFont then
		local ok, _, fontSize = pcall(GameFontNormal.GetFont, GameFontNormal)
		if ok and type(fontSize) == "number" and fontSize > 0 then
			size = math.floor(fontSize)
		end
	end
	tooltipIconSize = size
	return size
end

local function ItemCount(itemID)
	if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID) or 0 end
	return GetItemCount and GetItemCount(itemID) or 0
end

local function SpellKnown(spellID)
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		return C_SpellBook.IsSpellKnown(spellID) and true or false
	end
	if IsSpellKnown then return IsSpellKnown(spellID) and true or false end
	return false
end

local function SpellName(spellID)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
	local name = GetSpellInfo and GetSpellInfo(spellID)
	return name
end

-- The version the window header shows comes from the .toc Version
-- field (IRS's HeaderVersion pattern): the .toc is the single source
-- of truth, so the displayed number can never drift from the build.
-- The in-code IOPEN.VERSION is only the fallback if the read fails.
local function HeaderVersion()
	local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	if getMeta then
		local ok, v = pcall(getMeta, ADDON, "Version")
		if ok and type(v) == "string" and v ~= "" then return v end
	end
	return IOPEN.VERSION
end
IOPEN.HeaderVersion = HeaderVersion -- the Titan file's tooltip pulls the version from here

-- Skill rank by skill-line ID (3012 Comprehension, 164 Blacksmithing).
-- Forever moved skill lines into C_SkillInfo (ShatterBar / Molinari).
local skillCache = {}
local function RefreshSkills()
	wipe(skillCache)
	if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
		for _, id in ipairs({ SKILL_COMPREHENSION, SKILL_BLACKSMITHING }) do
			local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
			if ok and type(info) == "table" and info.rank then
				skillCache[id] = info.rank
			end
		end
		if skillCache[SKILL_COMPREHENSION] ~= nil or skillCache[SKILL_BLACKSMITHING] ~= nil then
			return
		end
	end
	if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
		for i = 1, C_SkillInfo.GetNumSkillLines() do
			local info = C_SkillInfo.GetSkillLineInfo(i)
			if info and info.skillID and info.rank then
				skillCache[info.skillID] = info.rank
			end
		end
	end
end
local function SkillRank(skillID)
	return skillCache[skillID] or 0
end

local function Money(copper, fontHeight)
	if not copper or copper <= 0 then return nil end
	-- Coin icons: the namespaced formatter is the one this client
	-- generation carries (WhatsTraining's Forever build calls
	-- C_CurrencyInfo.GetCoinTextureString). v0.2.0 checked only the
	-- old global, which is NOT on Jason's client, so every figure
	-- fell back to plain "3s 94c" text and no icon ever showed --
	-- his smoke verdict was "no coins". The global stays as the
	-- fallback where it exists, plain text as the last resort, and
	-- the call is pcall-isolated like every other outside call.
	local coinString = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
		or GetCoinTextureString
	if coinString then
		local ok, text = pcall(coinString, copper, fontHeight)
		if ok and type(text) == "string" then return text end
	end
	local gold = math.floor(copper / 10000)
	local silver = math.floor((copper % 10000) / 100)
	local cop = copper % 100
	local parts = {}
	if gold > 0 then parts[#parts + 1] = gold .. "g" end
	if silver > 0 then parts[#parts + 1] = silver .. "s" end
	if cop > 0 or #parts == 0 then parts[#parts + 1] = cop .. "c" end
	return table.concat(parts, " ")
end

--------------------------------------------------------------------------
-- Prices (v0.3.8: the provider layer, ledger L39). ONE comparison
-- number per item, from ONE price add-on: the engines are tried in
-- a fixed order and the first that yields a number wins -- nothing
-- is ever blended or averaged across engines. Every price carries
-- its engine's label (SOURCE_LABEL below), and the disenchant
-- expected value is priced by the SAME engine that priced the item
-- (see ExpectedDisenchantValue). The vendor price is the labelled
-- floor when no engine yields a number. All four engines are
-- OPTIONAL dependencies: with none installed, or no data, the
-- vendor price is used and the addon still works.
-- An engine counts as present only if its API surface actually
-- exists at call time; every route is guarded and pcall-isolated,
-- so a listed-but-broken engine falls through to the next and can
-- never break this addon. A provider failure is ordinary
-- fall-through, not an anomaly.
-- The shapes below are the studied Forever builds' own surfaces
-- (files/plumbing-tables.md, Area 3, verified against the shipped
-- code of each engine, 2026-12-18):
--  * Auctionator: the internal Database:GetMeanPrice route, as
--    before (verified in Disenchantry's shipped code, 2026-12-04
--    sweep, section 2.2); the window length is Auctionator's own
--    AUCTION_MEAN_DAYS_LIMIT (default 21).
--  * AuctionMaster: AuctionMaster.API.GetUsualPrice, the author's
--    documented API (API.md in the shipped build), existence-
--    checked the author's own way; the item may be an ID, a link
--    or an item string -- a link is passed when the caller has
--    one, because equipment is priced per item level there.
--    GetMarketPrice is the same function's pre-11.10.0 name and
--    is accepted as API.md directs.
--  * Auctioneer: AucAdvanced.API.GetMarketValue under pcall (it
--    can error on its internal guards); it takes an item link
--    (a bare item ID is converted by Auctioneer itself).
--  * TradeSkillMaster: TSM_API.GetCustomPriceValue("DBMarket",
--    itemString) under pcall, the item string from
--    TSM_API.ToItemString(link), or the plain "i:<id>" form the
--    shipped consumers use when no link is at hand. DBMarket is
--    TSM's realm market value from its desktop app's feed.
--------------------------------------------------------------------------
local function AuctionatorPrice(itemID)
	local db = Auctionator and Auctionator.Database
	if not (db and type(db.GetMeanPrice) == "function") then return nil end
	local days = 21
	local config = Auctionator.Config
	if config and type(config.Get) == "function" and config.Options
		and config.Options.AUCTION_MEAN_DAYS_LIMIT then
		local ok, configured = pcall(config.Get, config.Options.AUCTION_MEAN_DAYS_LIMIT)
		if ok and type(configured) == "number" and configured >= 1 then
			days = math.floor(configured)
		end
	end
	local ok, result = pcall(function()
		return db:GetMeanPrice(tostring(itemID), days)
	end)
	if ok and type(result) == "number" and result > 0 then return result end
	return nil
end

local function AuctionMasterPrice(itemID, itemLink)
	local api = AuctionMaster and AuctionMaster.API
	local fn = api and (api.GetUsualPrice or api.GetMarketPrice)
	if type(fn) ~= "function" then return nil end
	local ok, result = pcall(fn, itemLink or itemID)
	if ok and type(result) == "number" and result > 0 then return result end
	return nil
end

local function AuctioneerPrice(itemID, itemLink)
	local api = AucAdvanced and AucAdvanced.API
	if not api or type(api.GetMarketValue) ~= "function" then return nil end
	local ok, result = pcall(api.GetMarketValue, itemLink or itemID)
	if ok and type(result) == "number" and result > 0 then return result end
	return nil
end

local function TSMPrice(itemID, itemLink)
	if type(TSM_API) ~= "table" or type(TSM_API.GetCustomPriceValue) ~= "function" then return nil end
	local itemString
	if itemLink and type(TSM_API.ToItemString) == "function" then
		local ok, converted = pcall(TSM_API.ToItemString, itemLink)
		if ok and type(converted) == "string" then itemString = converted end
	end
	if not itemString then itemString = "i:" .. itemID end
	local ok, result = pcall(TSM_API.GetCustomPriceValue, "DBMarket", itemString)
	if ok and type(result) == "number" and result > 0 then return result end
	return nil
end

-- The fixed preference order: the first engine that yields a
-- number wins. Labels are the exact words every surface prints.
local PROVIDERS = {
	{ key = "auctionator", label = "Auctionator average", get = AuctionatorPrice },
	{ key = "auctionmaster", label = "AuctionMaster median", get = AuctionMasterPrice },
	{ key = "auctioneer", label = "Auctioneer market", get = AuctioneerPrice },
	{ key = "tsm", label = "TSM realm value (desktop feed)", get = TSMPrice },
}
local SOURCE_LABEL = { vendor = "Vendor" }
for _, provider in ipairs(PROVIDERS) do SOURCE_LABEL[provider.key] = provider.label end
IOPEN.SOURCE_LABEL = SOURCE_LABEL

-- Price lookups are cached for 60 seconds, as the old single-route
-- cache was: chain results under the item ID, single-source
-- results (the disenchant materials) under ID@source.
local priceCache = {}
local function CacheHit(key)
	local cached = priceCache[key]
	if cached and GetTime() - cached.at < 60 then return cached end
	return nil
end

-- ProviderPrice(itemID, itemLink [, forcedSource]) -> value, source
-- Without forcedSource, the chain runs in preference order. With
-- one, ONLY that source is consulted ("vendor" prices at the
-- item's vendor sell price): the disenchant side prices its
-- materials through the item's own source, so one figure never
-- mixes two engines' numbers.
local function ProviderPrice(itemID, itemLink, forcedSource)
	if forcedSource then
		local hit = CacheHit(itemID .. "@" .. forcedSource)
		if hit then return hit.value, forcedSource end
		local value
		if forcedSource == "vendor" then
			local _, _, _, sellPrice = ItemInfo(itemID)
			if sellPrice and sellPrice > 0 then value = sellPrice end
		else
			for _, provider in ipairs(PROVIDERS) do
				if provider.key == forcedSource then
					value = provider.get(itemID, itemLink)
					break
				end
			end
		end
		priceCache[itemID .. "@" .. forcedSource] = { value = value, at = GetTime() }
		return value, forcedSource
	end
	local hit = CacheHit(itemID)
	if hit then return hit.value, hit.source end
	local value, source
	for _, provider in ipairs(PROVIDERS) do
		value = provider.get(itemID, itemLink)
		if value then
			source = provider.key
			break
		end
	end
	priceCache[itemID] = { value = value, source = source, at = GetTime() }
	return value, source
end
IOPEN.ProviderPrice = ProviderPrice

-- The comparison number for an item: the winning engine's price,
-- else the vendor floor. Returns value, source (a SOURCE_LABEL
-- key: "auctionator", "auctionmaster", "auctioneer", "tsm" or
-- "vendor"); value nil when no source has a number at all.
local function ComparisonPrice(itemID, itemLink)
	local value, source = ProviderPrice(itemID, itemLink)
	if value then return value, source end
	local vendor = ProviderPrice(itemID, nil, "vendor")
	if vendor then return vendor, "vendor" end
	return nil, nil
end
IOPEN.ComparisonPrice = ComparisonPrice

--------------------------------------------------------------------------
-- Expected disenchant value from the verified yield tables in Data.lua.
-- Honesty rules (from the research, non-negotiable):
--  * Forever rares (item ID >= 200000, quality 3) have NO verified yield
--    data anywhere -- no value is shown for them.
--  * If any material in the yield has no price from the figure's
--    own source, no value is shown (an unpriced material is never
--    silently counted as 0, and no other engine's price is
--    borrowed to fill the gap -- v0.3.8: one source per figure,
--    nothing blended). Callers pass the source ComparisonPrice
--    returned for the item: an engine-priced item pins the figure
--    to that same engine; an item on the vendor floor (or with no
--    price at all) takes the first engine that prices the whole
--    yield, else the vendor floor prices the materials.
--  * No table row for the item's quality/level -- no value.
--------------------------------------------------------------------------
local function YieldOutcomes(quality, ilvl, classID)
	if not ilvl then return nil end
	local weapon = classID == ((Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2)
	if quality == 2 then
		for _, row in ipairs(IOPEN.YieldUncommon) do
			if ilvl >= row[1] and ilvl <= row[2] then
				local essenceID = row[4]
				local override = IOPEN.ForeverWeaponEssenceOverride
				if weapon and ilvl >= override.minIlvl and ilvl <= override.maxIlvl then
					essenceID = override.essenceID
				end
				local dustChance = weapon and row[8] or row[6]
				local essenceChance = weapon and row[9] or row[7]
				local outcomes = {
					{ id = row[3], chance = dustChance, min = row[10], max = row[11] },
					{ id = essenceID, chance = essenceChance, min = row[12], max = row[13] },
				}
				if row[5] then
					outcomes[#outcomes + 1] = { id = row[5], chance = 100 - dustChance - essenceChance, min = 1, max = 1 }
				end
				return outcomes
			end
		end
	elseif quality == 3 then
		for _, row in ipairs(IOPEN.YieldRare) do
			if ilvl >= row[1] and ilvl <= row[2] then
				if row[4] then
					return {
						{ id = row[3], chance = 99.5, min = 1, max = 1 },
						{ id = row[4], chance = 0.5, min = 1, max = 1 },
					}
				end
				return { { id = row[3], chance = 100, min = 1, max = 1 } }
			end
		end
	elseif quality == 4 then
		for _, row in ipairs(IOPEN.YieldEpic) do
			if ilvl >= row[1] and ilvl <= row[2] then
				return { { id = row[3], chance = 100, min = row[4], max = row[5] } }
			end
		end
	end
	return nil
end

-- Returns value, source: the source that priced the materials is
-- returned with the figure, so callers label the figure with the
-- engine that actually supplied it.
local function ExpectedDisenchantValue(itemID, quality, ilvl, classID, source)
	if quality == 3 and itemID >= 200000 then return nil end -- no verified yields
	local outcomes = YieldOutcomes(quality, ilvl, classID)
	if not outcomes then return nil end
	local function totalFor(src)
		local total = 0
		for _, outcome in ipairs(outcomes) do
			local price = ProviderPrice(outcome.id, nil, src)
			if not price then return nil end
			total = total + (outcome.chance / 100) * ((outcome.min + outcome.max) / 2) * price
		end
		if total <= 0 then return nil end
		return math.floor(total + 0.5)
	end
	if source and source ~= "vendor" then
		-- An engine priced the item: the same engine prices the
		-- yield, or there is no figure -- another engine's prices
		-- are never borrowed into the comparison.
		local value = totalFor(source)
		if value then return value, source end
		return nil
	end
	-- The item sits on the vendor floor (or has no price at all):
	-- the first engine that prices the WHOLE yield supplies the
	-- figure (never a mix), else the vendor floor prices it.
	for _, provider in ipairs(PROVIDERS) do
		local value = totalFor(provider.key)
		if value then return value, provider.key end
	end
	local value = totalFor("vendor")
	if value then return value, "vendor" end
	return nil
end

--------------------------------------------------------------------------
-- Classification: what can be done with the item in this bag slot?
-- Classify returns an action table or nil. Only actions the player
-- can actually perform are returned -- the window never offers a
-- click that cannot work.
-- ClassifyEntry (v0.3.4) layers INFORMATION on top of Classify:
-- Jason's ruling -- values are knowledge, only actions are
-- capability-gated. An item this character cannot act on can still
-- be LISTED and VALUED (the auction / vendor / mail-to-an-enchanter
-- decision belongs to everyone), so ClassifyEntry returns an entry
-- whose action is nil and whose display table carries what the row
-- text and tooltips may say about it. The one exclusion: a
-- disenchant item that is soulbound shows nothing to a
-- non-enchanter -- it cannot be sold or mailed, so there is no
-- decision for its numbers to inform.
--------------------------------------------------------------------------
local unlockedMarks = {} -- "bag:slot:itemID" -> true, set after a pick/key click

local function FindKeyFor(requiredSkill)
	local playerLevel = UnitLevel("player")
	local best
	for keyID, info in pairs(IOPEN.Keys) do
		local strength, profID, profSkill, levelReq = info[1], info[2], info[3], info[4]
		if strength >= requiredSkill
			and (profID == 0 or SkillRank(profID) >= profSkill)
			and levelReq <= playerLevel
			and ItemCount(keyID) > 0 then
			if not best or strength < best.strength then
				best = { keyID = keyID, strength = strength }
			end
		end
	end
	return best
end

-- Could this item be disenchanted at all, by anyone? The generic
-- rules Classify always applied, minus the spell-known gate:
-- the verified extras list, the wand exclusions, and the
-- quality / class / equip-slot shape of a disenchantable.
local function DisenchantEligible(itemID)
	if IOPEN.DisenchantableExtra[itemID] then return true end
	if IOPEN.NoDisenchant[itemID] then return false end
	local _, quality, ilvl, _, classID, equipLoc, _ = ItemInfo(itemID)
	if not quality then return false end
	local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
	local armorClass = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
	if quality < 2 or quality > 4 then return false end
	if classID ~= weaponClass and classID ~= armorClass then return false end
	if equipLoc == "INVTYPE_BODY" then return false end -- shirts
	if C_Item and C_Item.IsCosmeticItem and C_Item.IsCosmeticItem(itemID) then return false end
	return true
end

local function Classify(bag, slot, itemID)
	-- Comprehension scrolls (Mages): Comprehend Scroll cast on the scroll.
	local tier = IOPEN.Comprehensible[itemID]
	if tier then
		if SpellKnown(SPELL_COMPREHEND) and SkillRank(SKILL_COMPREHENSION) >= tier then
			return { section = "scrolls", kind = "spell", spell = SPELL_COMPREHEND, tier = tier }
		end
		return nil
	end

	-- Lockboxes.
	local required = IOPEN.Openable[itemID]
	if required then
		if unlockedMarks[bag .. ":" .. slot .. ":" .. itemID] then
			-- Already picked/opened with a key: this click opens the box.
			return { section = "lockboxes", kind = "itemself", required = required }
		end
		if SpellKnown(SPELL_PICK_LOCK) and required <= UnitLevel("player") * 5 then
			return { section = "lockboxes", kind = "spell", spell = SPELL_PICK_LOCK, required = required }
		end
		local key = FindKeyFor(required)
		if key then
			return { section = "lockboxes", kind = "key", keyID = key.keyID, required = required }
		end
		return nil
	end

	-- Disenchanting.
	if SpellKnown(SPELL_DISENCHANT) and DisenchantEligible(itemID) then
		return { section = "disenchant", kind = "spell", spell = SPELL_DISENCHANT }
	end

	return nil
end

-- The entry for a bag slot (v0.3.4): { section, action, display }.
-- When Classify found an action, action and display are that
-- action. When it did not -- this character cannot do the deed --
-- the item can still be information: action is nil, and display
-- carries the section's facts (a scroll's tier, a lockbox's skill)
-- for RowText and the tooltips to present WITHOUT any action
-- wording. The checks mirror Classify's own order (scrolls,
-- lockboxes, disenchant), and the disenchant branch carries the
-- soulbound exclusion for non-enchanters (see the section header).
local function ClassifyEntry(bag, slot, itemID)
	local action = Classify(bag, slot, itemID)
	if action then
		return { section = action.section, action = action, display = action }
	end
	local tier = IOPEN.Comprehensible[itemID]
	if tier then
		return { section = "scrolls", display = { section = "scrolls", tier = tier } }
	end
	local required = IOPEN.Openable[itemID]
	if required then
		return { section = "lockboxes", display = { section = "lockboxes", required = required } }
	end
	if not SpellKnown(SPELL_DISENCHANT) and DisenchantEligible(itemID)
		and not IsSoulboundItem(itemID) then
		return { section = "disenchant", display = { section = "disenchant" } }
	end
	return nil
end

--------------------------------------------------------------------------
-- Row text: the comparison, in one short line.
--------------------------------------------------------------------------
local function RowText(itemID, action, fontHeight, itemLink)
	local price, source = ComparisonPrice(itemID, itemLink)
	local parts = {}
	if action.section == "disenchant" then
		local _, quality, ilvl, _, classID = ItemInfo(itemID)
		local deValue = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID, source)
		-- v0.2.2: when BOTH figures exist the row reads as the
		-- comparison it is -- price, a spaced "Vs", the disenchant
		-- value (Jason's dictated shape: "AH 10s 98c  Vs  DE 12s
		-- 88c"). A single figure keeps its plain form, no Vs. The
		-- "~" that used to mark the DE figure is gone everywhere:
		-- the expected-value meaning is carried by the At a Glance
		-- footnote's words instead.
		-- The row stays compact (v0.3.8): "AH" for any engine's
		-- price, "Vendor" for the floor -- the row's tooltip and
		-- the At a Glance footnote name the exact source.
		local priceText = price and (((source == "vendor") and "Vendor " or "AH ") .. Money(price, fontHeight))
		local deText = deValue and ("DE " .. Money(deValue, fontHeight))
		if priceText and deText then
			parts[#parts + 1] = priceText .. "  Vs  " .. deText
		elseif priceText then
			parts[#parts + 1] = priceText
		elseif deText then
			parts[#parts + 1] = deText
		end
		if quality == 3 and itemID >= 200000 then
			parts[#parts + 1] = "DE value unknown"
		end
	elseif action.section == "lockboxes" then
		if price then parts[#parts + 1] = ((source == "vendor") and "Vendor " or "AH ") .. Money(price, fontHeight) end
		if action.kind == "spell" then
			parts[#parts + 1] = "Pick Lock " .. action.required
		elseif action.kind == "key" then
			local keyName = ItemInfo(action.keyID)
			parts[#parts + 1] = "Key: " .. (keyName or "key")
		elseif action.kind == "itemself" then
			parts[#parts + 1] = "Click to open"
		elseif action.required then
			-- Informational row (v0.3.4): this character cannot
			-- open the box, so the row states the skill it takes
			-- and nothing that sounds like an action.
			parts[#parts + 1] = "Skill " .. action.required
		end
	elseif action.section == "scrolls" then
		if price then parts[#parts + 1] = ((source == "vendor") and "Vendor " or "AH ") .. Money(price, fontHeight) end
		parts[#parts + 1] = "Tier " .. action.tier
	end
	return table.concat(parts, "  ")
end

local function RowTooltip(self)
	local bag, slot, itemID, action = self._bag, self._slot, self._itemID, self._action
	if not bag then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetBagItem(bag, slot)
	if action then
		if action.section == "disenchant" then
			local price, source = ComparisonPrice(itemID, itemLink or (bag and BagItemLink(bag, slot)))
			if price then
				GameTooltip:AddLine(((source == "vendor") and "Vendor price (no auction data): " or (SOURCE_LABEL[source] .. ": ")) .. Money(price), 1, 0.82, 0)
			end
			local _, quality, ilvl, _, classID = ItemInfo(itemID)
			local deValue, deSource = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID, source)
			if deValue then
				if deSource and deSource ~= source then
					GameTooltip:AddLine("Expected disenchant value (" .. SOURCE_LABEL[deSource] .. "): " .. Money(deValue), 1, 0.82, 0)
				else
					GameTooltip:AddLine("Expected disenchant value: " .. Money(deValue), 1, 0.82, 0)
				end
			elseif quality == 3 and itemID >= 200000 then
				GameTooltip:AddLine("This Forever rare has no verified disenchant yield data.", 1, 0.65, 0.2)
			end
			if not self._info then
				GameTooltip:AddLine("Click, then click the item in your bags.", 0.6, 0.6, 0.6)
			end
		elseif action.section == "lockboxes" then
			local price, source = ComparisonPrice(itemID, itemLink or (bag and BagItemLink(bag, slot)))
			if price then
				GameTooltip:AddLine(((source == "vendor") and "Vendor price (no auction data): " or (SOURCE_LABEL[source] .. " (unopened): ")) .. Money(price), 1, 0.82, 0)
			end
			GameTooltip:AddLine("Lockpicking skill needed: " .. action.required, 1, 1, 1)
			-- Informational rows (v0.3.4) carry no click wording:
			-- this character cannot open the box, so its tooltip
			-- states the facts and stops there.
			if not self._info then
				if action.kind == "key" then
					GameTooltip:AddLine("Click, then click the lockbox in your bags.", 0.6, 0.6, 0.6)
				elseif action.kind == "itemself" then
					GameTooltip:AddLine("Unlocked -- click to open.", 0.6, 0.6, 0.6)
				else
					GameTooltip:AddLine("Click, then click the lockbox in your bags.", 0.6, 0.6, 0.6)
				end
			end
		elseif action.section == "scrolls" then
			local price, source = ComparisonPrice(itemID, BagItemLink(bag, slot))
			if price then
				GameTooltip:AddLine(((source == "vendor") and "Vendor price (no auction data): " or (SOURCE_LABEL[source] .. ": ")) .. Money(price), 1, 0.82, 0)
			end
			GameTooltip:AddLine("Deciphering turns this into a random scroll of its tier (rank " .. action.tier .. ").", 1, 1, 1)
			if not self._info then
				GameTooltip:AddLine("Click, then click the scroll in your bags.", 0.6, 0.6, 0.6)
			end
		end
	end
	GameTooltip:Show()
end

--------------------------------------------------------------------------
-- Bag-item tooltip values (v0.2.0): when the item tooltip shows an
-- item in the player's bags, IOPEN appends its decision lines --
-- the same numbers the At a Glance rows carry, on the tooltip the
-- player is already reading. The hook is Molinari's shipped
-- pattern for this client generation: hooksecurefunc on
-- GameTooltip:SetBagItem, whose own arguments ARE the bag and
-- slot, gated to the player's bags (0..NUM_BAG_SLOTS) -- bank,
-- auction, mail and merchant tooltips never call it with a player
-- bag, and Bagnon's bag buttons call it exactly like the stock
-- ones. The item is resolved from bag/slot by this addon's own
-- container helpers, never from the button (the IRS probe lesson:
-- a button's GetItemLink can return nil). Row tooltips are left
-- alone: their owner is a row, and RowTooltip writes its own lines.
-- Honesty rules are the rows' rules: a value that is not known is
-- never invented -- the figure, or the whole line, is simply
-- absent. Auctionator already prints its own disenchant figure on
-- bag items, worked out on a different basis, so IOPEN's figures
-- carry their basis in their labels: "(average)" is the mean, the
-- same basis as every other IOPEN number.
-- Dedupe (v0.3.10): mark-before-render, DisenchantHelper's shipped
-- pattern (plumbing tables, Area 2 -- the adopted upgrade over the
-- old scan of the rendered lines). The handler marks the tooltip in
-- a weak-keyed table BEFORE AppendBagTooltip runs and returns at
-- once when the mark is already there, so a second hook fire on
-- the same render adds nothing -- and the mark doubles as the
-- reentrancy guard against the tooltip:Show() re-render at the end
-- of AppendBagTooltip. The mark clears on OnTooltipCleared, so the
-- next hover renders fresh. The old line scan (the hint verbs plus
-- the block's distinctive lines) is gone with the tables it read.
-- v0.2.1 layout (presentation only -- values, labels and honesty
-- rules unchanged): a blank separator above the block, then the
-- tooltip's two-column form throughout -- materials and totals
-- are AddDoubleLine (fact left, figure right, coin icons via
-- Money), and the block still ends with the hint and the explicit
-- re-render (tooltip:Show(), Molinari's care) so the appended
-- lines land in the frame the player sees.
-- v0.2.2 (presentation only again, Jason's live notes on 0.2.1):
-- every material line carries that material's own icon inline at
-- its left, sized to the line's text height, resolved by
-- ItemIconTexture (an unresolvable ID prints the line bare, never
-- a placeholder texture); the totals labels are "(average*)" --
-- the asterisk after the word, inside the parenthesis, Jason's
-- ruled placement -- pointing at the At a Glance footnote that
-- states the basis in words; and the "~" approximation marker is
-- gone from every figure, its meaning carried by that footnote
-- and the word "expected" instead. The "Vendor:" label is not an
-- average and gets NO asterisk.
-- v0.3.4 (Jason's ruling): the block is KNOWLEDGE, and knowledge
-- is for everyone -- a non-enchanter deciding whether to auction,
-- vendor or mail a find to an enchanter alt gets the same figures
-- an enchanter gets, on any item that is not soulbound (a
-- soulbound item on a non-enchanter has no such decision). Only
-- the hint line -- the action -- stays with the characters who
-- can perform it. ClassifyEntry makes the call; AppendBagTooltip
-- prints the block either way and the hint only with an action.
-- v0.3.8 (the provider layer): the "(average*)" totals labels are
-- gone -- they named Auctionator's basis, and Auctionator is now
-- one of four engines. The totals carry the winning source's own
-- label instead (the price line is the label itself; the
-- disenchant line names its source in brackets), and the At a
-- Glance footnote is the legend that explains the labels.
--------------------------------------------------------------------------
-- Chances and expected counts print plainly: whole numbers bare,
-- fractions with their fraction (75, 1.5, 99.5).
local function FormatPlain(value)
	return string.format("%g", value)
end

local function AppendBagTooltip(tooltip, bag, slot, itemID, itemLink, valuesOnly)
	local entry
	if valuesOnly then
		-- Outside bags (crafting, vendor, auction, mail, bank,
		-- loot, quest): the figures are the decision, whoever
		-- holds the item; no action exists to hint at.
		local tier = IOPEN.Comprehensible[itemID]
		local required = IOPEN.Openable[itemID]
		if tier then entry = { section = "scrolls", display = { section = "scrolls", tier = tier } }
		elseif required then entry = { section = "lockboxes", display = { section = "lockboxes", required = required } }
		elseif DisenchantEligible(itemID) then entry = { section = "disenchant", display = { section = "disenchant" } } end
	else
		entry = ClassifyEntry(bag, slot, itemID)
	end
	if not entry then return end
	-- v0.3.4: the block prints for an informational entry too;
	-- only the hint at the bottom is gated on a real action.
	local action = entry.action
	-- A blank separator above the block, so IOPEN's lines never
	-- fuse with whatever another addon printed above them (the
	-- v0.2.0 block ran straight on, cramped -- Jason's smoke read).
	tooltip:AddLine(" ")
	-- The item's own price and source, resolved once: the
	-- breakdown's material prices and the disenchant total are
	-- priced by this same source (v0.3.8, one source per figure).
	local price, source = ComparisonPrice(itemID, BagItemLink(bag, slot))
	if entry.section == "disenchant" then
		local _, quality, ilvl, _, classID = ItemInfo(itemID)
		-- Forever rares have NO verified yield data (the rule in
		-- ExpectedDisenchantValue): no breakdown and no total for
		-- them, only the note -- the classic tables are not theirs
		-- to borrow.
		local noVerifiedYield = quality == 3 and itemID >= 200000
		local outcomes
		if quality and not noVerifiedYield then
			outcomes = YieldOutcomes(quality, ilvl, classID)
		end
		-- The disenchant total, computed before the breakdown so
		-- the breakdown's unit prices come from the same source
		-- that priced the total (deSource).
		local deValue, deSource
		if quality then
			deValue, deSource = ExpectedDisenchantValue(itemID, quality, ilvl, classID, source)
		end
		if outcomes then
			-- The breakdown, one double line per expected material:
			-- chance, name and expected count on the left, its
			-- average unit price (coin icons) on the right. An
			-- unpriced material prints its left side alone -- the
			-- price is absent, never invented.
			for _, outcome in ipairs(outcomes) do
				local materialName = ItemInfo(outcome.id)
				if materialName then
					local left = FormatPlain(outcome.chance) .. "% " .. materialName
						.. " x" .. FormatPlain((outcome.min + outcome.max) / 2)
					-- v0.2.2: the material's own icon inline at
					-- the line's left, sized to the text height.
					-- No resolvable icon -> the line prints bare.
					local icon = ItemIconTexture(outcome.id)
					if icon then
						local size = TooltipIconSize()
						left = "|T" .. icon .. ":" .. size .. ":" .. size .. "|t " .. left
					end
					local unitSource = deSource or source
					local unitPrice = unitSource and ProviderPrice(outcome.id, nil, unitSource)
					if unitPrice then
						tooltip:AddDoubleLine(left, Money(unitPrice), 1, 1, 1, 1, 1, 1)
					else
						tooltip:AddLine(left, 1, 1, 1)
					end
				end
			end
		end
		-- The totals: expected disenchant value against the item's
		-- price, each on its OWN double line (label left, figure
		-- right), both labelled with their basis, the better
		-- figure's whole line -- both sides -- in the family gold.
		-- v0.2.0 fused both figures into a single AddLine with
		-- plain-text money, and the comparison never reached the
		-- eye: Jason's live read was "doesn't show price
		-- comparison", though the line was emitted in-pass, in
		-- order, and re-shown. If the disenchant value cannot be
		-- computed (a material has no price), the totals carry the
		-- item's price alone -- never an invented total.
		-- v0.3.8: the totals carry the winning source's own label
		-- -- the price line IS the label, the disenchant line names
		-- its own source in brackets -- so no figure ever wears
		-- another engine's name. (The "(average*)" marker of
		-- earlier builds was Auctionator-shaped and is gone.)
		local priceLabel = source and (SOURCE_LABEL[source] .. ":")
		local deLabel = deValue and ("Disenchant (" .. SOURCE_LABEL[deSource or source] .. "):")
		if price and deValue then
			if deValue > price then
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
				tooltip:AddDoubleLine(deLabel, Money(deValue), 1, 0.82, 0, 1, 0.82, 0)
			elseif price > deValue then
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 0.82, 0, 1, 0.82, 0)
				tooltip:AddDoubleLine(deLabel, Money(deValue), 1, 1, 1, 1, 1, 1)
			else
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
				tooltip:AddDoubleLine(deLabel, Money(deValue), 1, 1, 1, 1, 1, 1)
			end
		elseif price then
			tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
		elseif deValue then
			tooltip:AddDoubleLine(deLabel, Money(deValue), 1, 1, 1, 1, 1, 1)
		end
		if noVerifiedYield then
			tooltip:AddLine("This Forever rare has no verified disenchant yield data.", 1, 0.65, 0.2)
		end
	elseif entry.section == "lockboxes" then
		if price then
			tooltip:AddDoubleLine((source == "vendor") and "Vendor price (no auction data):" or (SOURCE_LABEL[source] .. " (unopened):"), Money(price), 1, 1, 1, 1, 1, 1)
		end
		tooltip:AddLine("Lockpicking skill needed: " .. entry.display.required, 1, 1, 1)
	elseif entry.section == "scrolls" then
		if price then
			tooltip:AddDoubleLine((source == "vendor") and "Vendor price (no auction data):" or (SOURCE_LABEL[source] .. ":"), Money(price), 1, 1, 1, 1, 1, 1)
		end
		tooltip:AddLine("Comprehension tier: " .. entry.display.tier, 1, 1, 1)
	end
	-- The hint: the one-click that acts on this item, named with
	-- the modifier currently chosen (Molinari's tooltip hint
	-- shape). ACTIONABLE items only (v0.3.4): an informational
	-- block ends with its figures -- a hint for a deed this
	-- character cannot do would be a promise the click can't keep.
	if action and not valuesOnly then
		local verb
		if action.section == "disenchant" then
			verb = "disenchant"
		elseif action.section == "scrolls" then
			verb = "comprehend"
		elseif action.kind == "spell" then
			verb = "pick the lock"
		elseif action.kind == "key" then
			verb = "unlock"
		else
			verb = "open"
		end
		tooltip:AddLine(MODIFIER_LABEL[DB().modifier] .. "-click to " .. verb, 0.6, 0.6, 0.6)
	end
	tooltip:Show() -- re-render with the added lines (Molinari's care)
end

-- The dedupe mark (v0.3.10, see the section header): weak-keyed,
-- so a tooltip the client discards takes its mark with it.
local tooltipMarks = setmetatable({}, { __mode = "k" })

if hooksecurefunc then
	hooksecurefunc(GameTooltip, "SetBagItem", function(tooltip, bag, slot)
		-- The mark lands FIRST, before rendering -- and before
		-- every other check, so even a fire this handler would
		-- refuse still counts as the render it interrupted (the
		-- reentrancy guard; see the section header's Dedupe note).
		if tooltipMarks[tooltip] then return end
		tooltipMarks[tooltip] = true
		if tooltip ~= GameTooltip then return end
		if tooltip.IsForbidden and tooltip:IsForbidden() then return end
		if type(bag) ~= "number" or type(slot) ~= "number" then return end
		if bag < 0 or bag > (NUM_BAG_SLOTS or 4) then return end
		local owner = tooltip.GetOwner and tooltip:GetOwner()
		if owner and owner._iopenRow then return end
		local itemID = ItemIDFromLink(BagItemLink(bag, slot))
		if not itemID then return end
		AppendBagTooltip(tooltip, bag, slot, itemID)
	end)
	-- The mark clears when the tooltip does, so the next hover
	-- renders fresh (DisenchantHelper's OnTooltipCleared clear).
	if GameTooltip.HookScript then
		pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", function(t) tooltipMarks[t] = nil end)
	end
end

-- Every item tooltip (1.3.0, Thaxtin 2026-12-27): crafting
-- results, vendor, auction, mail, bank, loot and quest items
-- carry the same figures, values only. Construction copied
-- from IGUI Core.lua InstallTooltipHook (TooltipDataProcessor
-- post-call, quest setters alongside); the shared mark keeps
-- bag tooltips to the one full block whichever hook fires first.
local function AppendAnyTooltip(tooltip)
	if tooltipMarks[tooltip] then return end
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
	if tooltip.IsForbidden and tooltip:IsForbidden() then return end
	local owner = tooltip.GetOwner and tooltip:GetOwner()
	if owner and owner._iopenRow then return end
	if not tooltip.GetItem then return end
	local _, link = tooltip:GetItem()
	local itemID = ItemIDFromLink(link)
	if not itemID then return end
	-- A bag button owner means the full bag block (with hint),
	-- even when this hook beats SetBagItem to the render.
	local bag, slot
	if owner and owner.GetBagID and owner.GetID then
		local okB, b = pcall(owner.GetBagID, owner)
		local okS, sl = pcall(owner.GetID, owner)
		if okB and okS and type(b) == "number" and type(sl) == "number"
			and b >= 0 and b <= (NUM_BAG_SLOTS or 4)
			and ItemIDFromLink(BagItemLink(b, sl)) == itemID then
			bag, slot = b, sl
		end
	end
	tooltipMarks[tooltip] = true
	if bag then
		AppendBagTooltip(tooltip, bag, slot, itemID, link, false)
	else
		AppendBagTooltip(tooltip, nil, nil, itemID, link, true)
	end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
	and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AppendAnyTooltip)
end
-- Trainer recipe tooltips (Thaxtin 2026-12-27): the tooltip
-- item is the recipe; the figures belong to its result item,
-- resolved by GetTrainerServiceItemLink for that service.
if hooksecurefunc and GameTooltip.SetTrainerService then
	hooksecurefunc(GameTooltip, "SetTrainerService", function(self, index)
		if tooltipMarks[self] then return end
		if not GetTrainerServiceItemLink or type(index) ~= "number" then return end
		local ok, link = pcall(GetTrainerServiceItemLink, index)
		if not ok then return end
		local itemID = ItemIDFromLink(link)
		if not itemID then return end
		tooltipMarks[self] = true
		AppendBagTooltip(self, nil, nil, itemID, link, true)
	end)
end
if hooksecurefunc then
	for _, setter in ipairs({ "SetQuestItem", "SetQuestLogItem", "SetMerchantItem", "SetTradeSkillItem", "SetAuctionItem", "SetInboxItem", "SetLootItem", "SetHyperlink" }) do
		if GameTooltip[setter] then
			hooksecurefunc(GameTooltip, setter, function(self) AppendAnyTooltip(self) end)
		end
	end
end

--------------------------------------------------------------------------
-- Arming a secure button -- this section arms the WINDOW ROWS. (The
-- in-bag overlay has its own arming, ArmOverlayButton below: the
-- Molinari shape the probe's round 2 proved is the one-click form.)
-- Attributes are set ONLY out of combat. The stale-slot PreClick
-- check (Disenchant Helper's pattern): the click first re-reads the
-- bag slot; if it no longer holds the item the button was armed for,
-- the click is swallowed and the button disarmed.
--
-- THE ROW CLICK RECIPE (v0.1.5, unchanged in v0.1.6) is the one the
-- Add-on Testing Lab's iopen.clicks probe record-proved on Jason's
-- live client (2026-12-12, FINDINGS-2026-12-12-jason-1837):
-- type="spell" (NOT type1), the spell NAME, target-item "bag slot"
-- as the ONLY target attribute, and the button registered
-- RegisterForClicks("AnyDown"). The client's ActionButtonUseKeyDown
-- CVar reads 1, so the press-down is the only edge that fires: all
-- four AnyUp variants the probe tried (including this addon's old
-- type1 + target-bag/target-slot arming) recorded no cast and no
-- targeting -- the click fell through and merely picked the item up.
-- That was the dead-click bug of v0.1.2-v0.1.4. Probe round 2
-- (2026-12-13) settled what this recipe DOES: target-item parks the
-- spell in targeting mode, so a row click is a two-click action --
-- the row, then the item in the bags -- and no remote-button recipe
-- completes in one click on this client. The rows keep the recipe
-- and their wording now says the two clicks plainly.
-- Key-item opens (type="item") were NOT probed; they ride the same
-- AnyDown registration for consistency, and their proof is still owed
-- in the in-game smoke test.
--------------------------------------------------------------------------
local pendingRefresh = false

local DisarmButton -- forward declaration; ArmButton needs it below

local function ArmButton(button, bag, slot, itemID, action)
	button._bag, button._slot, button._itemID, button._action = bag, slot, itemID, action
	if action.kind == "spell" then
		-- The secure "spell" attribute takes the spell NAME, not the
		-- spell ID: every Forever-proven addon on file passes a name
		-- (Breakables, Disenchant Helper, Disenchantry, ShatterBar).
		-- Arming the numeric ID produced a button that silently did
		-- nothing -- the v0.1.2 bug Jason reported (rows listed with
		-- prices, clicks dead).
		local spellName = SpellName(action.spell)
		if not spellName then
			-- No name, no arm: a row that cannot act must not look
			-- clickable (house rule: if it can be clicked, it works).
			-- Classification only offers spells it believes are
			-- known, so a nameless one here simply refuses.
			DisarmButton(button)
			return false
		end
		button:SetAttribute("type", "spell")
		button:SetAttribute("spell", spellName)
		button:SetAttribute("item", nil)
	elseif action.kind == "key" then
		button:SetAttribute("type", "item")
		button:SetAttribute("item", "item:" .. action.keyID)
		button:SetAttribute("spell", nil)
	elseif action.kind == "itemself" then
		button:SetAttribute("type", "item")
		button:SetAttribute("item", bag .. " " .. slot)
		button:SetAttribute("spell", nil)
	end
	-- The proven recipe carries target-item ONLY: no type1, and the
	-- target-bag/target-slot pair the dead recipes carried is gone.
	button:SetAttribute("type1", nil)
	button:SetAttribute("target-item", bag .. " " .. slot)
	button:SetAttribute("target-bag", nil)
	button:SetAttribute("target-slot", nil)
	return true
end

DisarmButton = function(button)
	button:SetAttribute("type", nil)
	button:SetAttribute("type1", nil)
	button:SetAttribute("alt-type1", nil)
	button:SetAttribute("ctrl-type1", nil)
	button:SetAttribute("shift-type1", nil)
	button:SetAttribute("alt-ctrl-type1", nil)
	button:SetAttribute("spell", nil)
	button:SetAttribute("item", nil)
	button:SetAttribute("target-item", nil)
	button:SetAttribute("target-bag", nil)
	button:SetAttribute("target-slot", nil)
	button._bag, button._slot, button._itemID, button._action = nil, nil, nil, nil
end

local function StaleCheck(self)
	local bag, slot, itemID = self._bag, self._slot, self._itemID
	if not bag then return end
	local link = BagItemLink(bag, slot)
	if ItemIDFromLink(link) ~= itemID then
		-- The stale-slot guard fired: the slot no longer holds
		-- the item this button was armed for. The guard working
		-- is ordinary -- swallow the click and disarm.
		DisarmButton(self)
		pendingRefresh = true
	end
end

local function AfterClick(self)
	local action = self._action
	if action and action.section == "lockboxes" and (action.kind == "spell" or action.kind == "key")
		and self._bag and self._slot and self._itemID then
		-- The box is now unlocked; the next click on its row opens it.
		unlockedMarks[self._bag .. ":" .. self._slot .. ":" .. self._itemID] = true
	end
	pendingRefresh = true
end

--------------------------------------------------------------------------
-- The window (v0.2.0): ONE frame, THREE tabs, family panel skin.
-- The old separate container window and the old What's New & About
-- window are one window now (Jason's design, settled 2026-12-13):
-- tabs left to right are "At a Glance" | "What's New" | "About",
-- and the window OPENS on At a Glance every time. At a Glance is
-- the old container's content -- the three sections with their
-- numbers -- with the two settings at its top: the bag-click
-- modifier cycle button and the "Show the minimap button" tick
-- (the old options strip at the
-- container's bottom is gone with the container). What's New
-- starts at publish (v0.3.10, SOP §11: one "Published <date>"
-- line, growing from there); About follows SOP §9. The skin is the container's
-- family panel (v0.1.5): IRS's marble background under IDLE's gold
-- border, the WHITE8X8 opacity underlay, and (v0.3.2) the drawn
-- family banner plate with the version read from the .toc, over
-- the Ideal seal watermark.
--------------------------------------------------------------------------
local SECTIONS = {
	{ key = "disenchant", title = "Disenchant" },
	{ key = "lockboxes", title = "Lockboxes" },
	{ key = "scrolls", title = "Comprehension scrolls" },
}

-- Window geometry: title block at the top, the tab row under it,
-- then one bounded page region down to the bottom edge. The height
-- is a floor (the family size the What's New page was fitted to in
-- v0.1.4); RefreshWindow grows the window past it when the At a
-- Glance list runs longer, so no row ever spills off the bottom.
local INFO_W, INFO_H = 560, 580
local INFO_TAB_Y = -68        -- tab row top offset (SOP §8's row anchor; the banner plate spans -8..-60)
local INFO_TEXT_TOP = -100    -- page region top offset (below tabs)
local INFO_TEXT_BOTTOM = 40   -- page region bottom margin (v0.3.14: IMOB's footer strip, adopted on Thaxtin's direction -- the views end at +40 and the footer owns the strip below; it was 14 at first, then 30 in v0.3.13, still too low)
local INFO_TEXT_W = INFO_W - 44
local INFO_TEXT_H = INFO_H + INFO_TEXT_TOP - INFO_TEXT_BOTTOM

-- What's New (v0.3.10, SOP §11): the page starts at publish with a
-- single "Published <date>" line and grows from there -- five
-- versions at most, version in landmark gold over body cream. The
-- pre-publish build history that used to sit in a table here lives
-- in CHANGELOG.md now; the page itself is set in CreateWindow.

-- About page, built to SOP §9's settled shape: nothing on the
-- page describes the addon itself. Heading with the version read
-- from the build at runtime, author line, open line, the merged
-- CurseForge pointer with its copyable address, licence, the
-- family section listing the OTHER published Ideal addons (never
-- itself) under the copyable author-page address, and the What's
-- New pointer. The canonical family lines live in SOP §9 and
-- nowhere else; about-tab-master.md is struck as a source.
-- The page is SEPARATE wrapped blocks at measured positions with
-- real gaps between them -- never one string packed line to
-- line. The heading wears GameFontNormalLarge, the prose
-- GameFontNormal in body cream (0.92, 0.90, 0.84), the section
-- headings landmark gold, copyable addresses pale gold, and each
-- family entry's name rides in landmark gold inline while its
-- description stays cream.
local function BuildAbout(page)
	local version = IOPEN.VERSION
	local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	if getMeta then
		local ok, v = pcall(getMeta, ADDON, "Version")
		if ok and type(v) == "string" and v ~= "" then version = v end
	end
	-- The About SCROLLS (v0.3.17; HQ's hook from the 0.3.10 gate:
	-- the scroll rides the build that first grows the family
	-- section -- this one, four entries). The construction is
	-- IGUI's MakeScrollText (its Options.lua, the family's
	-- scrolling-page precedent), adapted from one long text to
	-- measured blocks: a plain ScrollFrame inset into the page,
	-- the blocks on the scroll child, and the family scrollbar --
	-- a plain Slider wearing a WHITE8X8 thumb in muted gold
	-- (0.55, 0.48, 0.3), IRS's pattern via SOP §8 -- which hides
	-- when the content fits whole. The page opens at its top:
	-- ShowTab and the window's OnShow both reset the scroll.
	local scroll = CreateFrame("ScrollFrame", nil, page)
	scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
	scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -28, 0)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(INFO_TEXT_W - 28, 1)
	scroll:SetScrollChild(child)
	local bar = CreateFrame("Slider", nil, page)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(10)
	bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, 0)
	bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -14, 0)
	bar:SetMinMaxValues(0, 0)
	bar:SetValueStep(1)
	bar:SetValue(0)
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
	thumb:SetVertexColor(0.55, 0.48, 0.3)
	thumb:SetSize(10, 36)
	bar:SetThumbTexture(thumb)
	bar:Hide()
	local function RefreshScrollBar()
		local range = math.max(0, (child:GetHeight() or 0) - (scroll:GetHeight() or 0))
		bar:SetMinMaxValues(0, range)
		local v = scroll:GetVerticalScroll() or 0
		if v > range then
			v = range
			scroll:SetVerticalScroll(v)
		end
		page._barSync = true
		bar:SetValue(v)
		page._barSync = false
		bar:SetShown(range > 0)
	end
	bar:SetScript("OnValueChanged", function(_, value)
		if page._barSync then return end
		scroll:SetVerticalScroll(value or 0)
	end)
	local function Wheel(delta)
		local range = scroll:GetVerticalScrollRange() or 0
		local new = (scroll:GetVerticalScroll() or 0) - (delta or 0) * 24
		if new < 0 then new = 0 end
		if new > range then new = range end
		scroll:SetVerticalScroll(new)
		RefreshScrollBar()
	end
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
	bar:EnableMouseWheel(true)
	bar:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
	scroll:SetScript("OnShow", function() RefreshScrollBar() end)
	page._scroll = scroll
	page._scrollChild = child
	page._scrollBar = bar
	page._refreshScrollBar = RefreshScrollBar
	page._resetScroll = function()
		scroll:SetVerticalScroll(0)
		RefreshScrollBar()
	end

	local blocks, plain = {}, {}
	local offset = 0
	local function Block(text, font, r, g, b, gap)
		local fs = child:CreateFontString(nil, "OVERLAY", font)
		fs:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -offset)
		fs:SetWidth(INFO_TEXT_W - 28)
		fs:SetJustifyH("LEFT")
		fs:SetTextColor(r, g, b)
		fs:SetText(text)
		blocks[#blocks + 1] = fs
		plain[#plain + 1] = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		offset = offset + fs:GetStringHeight() + (gap or 14)
		return fs
	end
	-- A copyable address reads as page text, not a form field:
	-- no backdrop, pale gold, and clicking it highlights the
	-- whole address for copy (the client cannot open browser
	-- links). Any edit is reverted, so the address on the page
	-- can never be changed.
	local function Copyable(address, gap)
		-- Multi-line (1.1.0, Carol's catch on 1.0.1): a
		-- single-line EditBox scrolls sideways instead of
		-- wrapping, so the 71-character CurseForge address
		-- showed only its tail. Multi-line wraps the whole
		-- address at the family font size; the height allows
		-- two lines for a long address, one for a short one,
		-- and the cursor is homed so the start shows first.
		local lines = math.max(1, math.ceil(#address / 60))
		local height = lines * 16
		local box = CreateFrame("EditBox", nil, child, "BackdropTemplate")
		-- Gold-box field (family standard, Thaxtin 2026-12-26):
		-- gold border, dark face, click selects for copy.
		if box.SetBackdrop then
			box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
				edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
				insets = { left = 4, right = 4, top = 2, bottom = 2 } })
			box:SetBackdropColor(0.05, 0.04, 0.03, 0.9)
			box:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
		end
		box:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -offset)
		box:SetSize(INFO_TEXT_W - 28, height)
		box:SetMultiLine(true)
		box:SetFontObject("GameFontNormal")
		box:SetJustifyH("LEFT")
		box:SetTextColor(1, 0.87, 0.60)
		box:SetAutoFocus(false)
		box:EnableMouse(true)
		box:SetText(address)
		box:SetCursorPosition(0)
		box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
		box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
		box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
		box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		box:SetScript("OnTextChanged", function(self)
			if self:GetText() ~= address then
				self:SetText(address)
				self:SetCursorPosition(0)
			end
		end)
		blocks[#blocks + 1] = box
		plain[#plain + 1] = address
		offset = offset + height + (gap or 14)
		return box
	end
	Block(IOPEN.FULLNAME .. " " .. version, "GameFontNormalLarge", 1, 0.82, 0, 10)
	-- The one-liner sits directly under the title in About
	-- itself (family rule, 2026-12-22), never in the banner.
	Block("Stop vendoring gold.", "GameFontNormal", 1, 0.82, 0)
	Block("Thaxtin, author of the Ideal addons", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("Open with /iopen, the golden-key minimap button, or the Titan Panel button.", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("For full instructions, questions, or to report a problem, see this addon's page on CurseForge:", "GameFontNormal", 0.92, 0.90, 0.84)
	Copyable("https://www.curseforge.com/wow/addons/ideal-one-click-purveyor-evaluator-net")
	Block("MIT License — Copyright (c) 2026 Thaxtin", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("Other Ideal addons:", "GameFontNormal", 1, 0.82, 0)
	Copyable("https://www.curseforge.com/members/IdealThaxtin")
	Block("|cffffd200" .. "Ideal Reminder System (IRS)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Dungeon Level Explorer (IDLE)" .. "|r" .. "|cffEBE6D6" .. " — " .. "dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye)." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Monster Observation Bank (IMOB)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Quietly learns the truth about WoW Forever mobs — what they cast, what they drop, and whether they run — from real fights, and banks it for your tooltips." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Talent Comparison Helper (ITCH)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Shows you, in plain English, exactly what a talent or Legacy build does — every effect, with real numbers — and compares two builds side by side so you can see what you would gain and what you would lose." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Gold Overview, Live Display (IGOLD)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Goblin-grade accounting. Today's net, yesterday, this week and this month, every character's balance and the all-characters total." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Detailed Analysis & Threat Analyzer (IDATA)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Damage, threat and loot-roll meters, with threat on every nameplate." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("|cffffd200" .. "Ideal Echoed Chat History, On Return (IECHO)" .. "|r" .. "|cffEBE6D6" .. " — " .. "Restores your chat history in the chat window after a reload or relog — in colour, with a gold divider marking where restored lines end and live chat begins." .. "|r", "GameFontNormal", 0.92, 0.90, 0.84)
	Block("What changed in each build: see the What's New tab.", "GameFontNormal", 0.92, 0.90, 0.84)
	page._blocks = blocks
	page._plainText = table.concat(plain, "\n\n")
	-- The child is exactly as tall as the flow (less the last
	-- block's trailing gap, plus IGUI's small bottom pad), and
	-- the bar learns whether it is needed.
	child:SetHeight(math.max(offset - 14 + 8, 1))
	RefreshScrollBar()
end

local window, rows = nil, {}
local headers = {}
local glancePage = nil

-- One door for changing the bag-click modifier: the At a Glance
-- cycle button, both buttons' right-click menus and the /iopen
-- slash commands all come through here, so the saved value and
-- the cycle button's face can never drift apart. No chat
-- confirmation prints (Thaxtin's ruling, 2026-12-21: no general
-- chat chatter; the panel shows the current modifier).
local function SetModifier(key)
	DB().modifier = key
	if window and window._modButton then
		window._modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[key])
	end
	if IOPEN.RefreshTitanText then IOPEN.RefreshTitanText() end
end
IOPEN.SetModifier = SetModifier -- the Titan file's menu radios select through here

-- The current bag-click modifier, read-only: the Titan file's
-- menu generator ticks its radios against this.
local function CurrentModifier()
	return DB().modifier
end
IOPEN.CurrentModifier = CurrentModifier
local ApplyMinimapVisibility -- forward declaration (minimap section below)

local function GetRow(index)
	if rows[index] then return rows[index] end
	local button = CreateFrame("Button", "IOPENRow" .. index, glancePage, "SecureActionButtonTemplate")
	button._iopenRow = true -- the bag-tooltip hook leaves row tooltips alone
	button:SetHeight(22)
	-- AnyDown, per the Lab-proven recipe (see ArmButton): this
	-- client's ActionButtonUseKeyDown is 1, so a secure action
	-- fires on the press-down or not at all.
	button:RegisterForClicks("AnyDown")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("LEFT", 2, 0)
	button._icon = icon
	local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("LEFT", icon, "RIGHT", 5, 0)
	label:SetPoint("RIGHT", button, "RIGHT", -4, 0)
	label:SetJustifyH("LEFT")
	button._label = label
	button:SetScript("PreClick", StaleCheck)
	button:SetScript("PostClick", AfterClick)
	button:SetScript("OnEnter", RowTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rows[index] = button
	return button
end

local function ScanBags()
	local found = { disenchant = {}, lockboxes = {}, scrolls = {} }
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, BagNumSlots(bag) do
			local link = BagItemLink(bag, slot)
			local itemID = ItemIDFromLink(link)
			if itemID then
				local entry = ClassifyEntry(bag, slot, itemID)
				if entry then
					local name, quality, _, _, _, _, texture = ItemInfo(itemID)
					if name then
						local count = BagItemCount(bag, slot)
						found[entry.section][#found[entry.section] + 1] = {
							bag = bag, slot = slot, itemID = itemID,
							action = entry.action, display = entry.display,
							info = entry.action == nil,
							name = name, quality = quality, texture = texture,
							count = count,
						}
					end
				end
			end
		end
	end
	for _, list in pairs(found) do
		table.sort(list, function(a, b) return a.name < b.name end)
	end
	return found
end

-- The button tooltips' information block (SOP §19): the same
-- scan the At a Glance list runs, counted per section -- rows,
-- actionable and informational alike, exactly what the panel
-- would list. One construction serves both buttons, so the
-- minimap and Titan tooltips can never drift apart; exported
-- for IOPEN_Titan.lua's tooltip builder.
local function CountsLine()
	local found = ScanBags()
	local de, lockboxes, scrolls = #found.disenchant, #found.lockboxes, #found.scrolls
	if de + lockboxes + scrolls == 0 then
		return "|cffebe6d6Nothing in your bags for IOPEN right now|r"
	end
	local parts = {}
	if de > 0 then parts[#parts + 1] = "Disenchant: " .. de end
	if lockboxes > 0 then parts[#parts + 1] = "Lockboxes: " .. lockboxes end
	if scrolls > 0 then parts[#parts + 1] = "Scrolls: " .. scrolls end
	return "|cffebe6d6" .. table.concat(parts, " \194\183 ") .. "|r"
end
IOPEN.CountsLine = CountsLine

-- Total waiting in bags, for the Titan readout (Thaxtin
-- 2026-12-26: the button shows count + current modifier).
local function BagCount()
	local found = ScanBags()
	return #found.disenchant + #found.lockboxes + #found.scrolls
end
IOPEN.BagCount = BagCount

local function RefreshWindow()
	if not window then return end
	-- Keep the At a Glance controls honest: they always show the
	-- saved state.
	if window._minimapCheck then window._minimapCheck:SetChecked(DB().minimapShow) end
	if window._modButton then
		window._modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[DB().modifier])
	end
	if InCombatLockdown() then
		pendingRefresh = true
		return
	end
	pendingRefresh = false
	-- Drop unlock marks whose slot no longer holds that box.
	for mark in pairs(unlockedMarks) do
		local bag, slot, itemID = mark:match("^(%d+):(%d+):(%d+)$")
		if BagItemLink(tonumber(bag), tonumber(slot)) == nil
			or ItemIDFromLink(BagItemLink(tonumber(bag), tonumber(slot))) ~= tonumber(itemID) then
			unlockedMarks[mark] = nil
		end
	end
	local found = ScanBags()
	local y = -88 -- below the At a Glance controls at the page top
	local rowIndex = 0
	local anyRows = false
	for _, section in ipairs(SECTIONS) do
		local list = found[section.key]
		local header = headers[section.key]
		if #list > 0 then
			anyRows = true
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", glancePage, "TOPLEFT", -10, y)
			header:SetText(section.title)
			header:Show()
			y = y - 16
			for _, entry in ipairs(list) do
				rowIndex = rowIndex + 1
				local button = GetRow(rowIndex)
				button:ClearAllPoints()
				button:SetPoint("TOPLEFT", glancePage, "TOPLEFT", -12, y)
				button:SetPoint("TOPRIGHT", glancePage, "TOPRIGHT", 12, y)
				-- Actionable rows arm exactly as always.
				-- Informational rows (v0.3.4) are DISARMED -- any
				-- arming a recycled row carried is cleared -- and
				-- keep only their slot fields and display table for
				-- the row tooltip, flagged _info so no action
				-- wording reaches them; they show their figures in
				-- the item's own colour, like any listed row.
				local showText
				if entry.action then
					showText = ArmButton(button, entry.bag, entry.slot, entry.itemID, entry.action)
					button._info = false
				else
					DisarmButton(button)
					button._bag, button._slot, button._itemID = entry.bag, entry.slot, entry.itemID
					button._action = entry.display
					button._info = true
					showText = true
				end
				button._icon:SetTexture(entry.texture or 134400)
				local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
				-- A row ArmButton refused to arm (no spell name) shows
				-- greyed, with no action text: it must not look clickable.
				local hex = showText and (color and color.hex or "|cffffffff") or "|cff808080"
				local countText = entry.count and entry.count > 1 and (" x" .. entry.count) or ""
				-- The row figures carry coin icons sized to the
				-- row's own font, so they sit in the line instead
				-- of towering over it (the formatter's fontHeight).
				local _, labelSize = button._label:GetFont()
				local right = showText and RowText(entry.itemID, entry.display, labelSize, BagItemLink(entry.bag, entry.slot)) or ""
				button._label:SetText(hex .. entry.name .. countText .. "|r"
					.. (right ~= "" and ("   |cffffd100" .. right .. "|r") or ""))
				button:Show()
				y = y - 23
			end
		else
			header:Hide()
		end
	end
	for i = rowIndex + 1, #rows do
		DisarmButton(rows[i])
		rows[i]:Hide()
	end
	if not anyRows then
		window._emptyText:ClearAllPoints()
		window._emptyText:SetPoint("TOPLEFT", glancePage, "TOPLEFT", -10, y)
		window._emptyText:Show()
		y = y - 18
	else
		window._emptyText:Hide()
	end
	-- The window is INFO_H tall at least; a longer At a Glance list
	-- grows it (page content + the header band above the page + the
	-- bottom margin + room for the footnote under the list -- the
	-- reserve grew in v0.3.8, when the footnote became the longer
	-- source legend), so nothing ever renders past the bottom edge.
	window:SetHeight(math.max(INFO_H, -y - INFO_TEXT_TOP + INFO_TEXT_BOTTOM + 46)) -- v0.3.13: the footnote reserve is 46 (was 32) -- the source legend wraps to three lines live, not two
end

-- The house button kit (v0.3.10, SOP §7; IRS's MakeButton, read at
-- source): every button on the panel -- tabs included -- wears the
-- same face: WHITE8X8 on WHITE8X8 with a 1px edge, the deep
-- red-brown face (0.23, 0.06, 0.05), the house gold edge
-- (0.85, 0.65, 0.25), and the family's highlight / pushed pair.
-- No bare buttons, no stock button templates, anywhere on the
-- panel (SOP §6 retires the stock close button with them).
local function HouseBackdrop(b)
	b:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
	})
	b:SetBackdropColor(0.23, 0.06, 0.05, 1)
	b:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
end

local function KitTextures(b)
	local hi = b:CreateTexture()
	hi:SetAllPoints(b)
	hi:SetColorTexture(1, 0.85, 0.4, 0.16)
	b:SetHighlightTexture(hi)
	local pu = b:CreateTexture()
	pu:SetAllPoints(b)
	pu:SetColorTexture(0, 0, 0, 0.28)
	b:SetPushedTexture(pu)
end

local function CreateWindow()
	window = CreateFrame("Frame", "IOPENFrame", UIParent, "BackdropTemplate")
	window:SetSize(INFO_W, INFO_H)
	window:SetPoint("CENTER")
	-- Family panel dressing (v0.1.5; IRS's and IDLE's panel recipe,
	-- copied from their code): the marble stone background tiled at
	-- 128 under IDLE's gold border, tinted to charcoal at FULL alpha.
	-- Jason's word on the old plain translucent panel: "a bit bland
	-- and too transparent -- doesnt even need to be a transparent
	-- frame." Frame style settled with him 2026-12-06: the family
	-- panel look, like IRS and IDLE, solid and opaque.
	window:SetBackdrop({
		bgFile = "Interface\\FrameGeneral\\UI-Background-Marble",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
		tile = true, tileSize = 128, edgeSize = 32,
		insets = { left = 8, right = 8, top = 8, bottom = 8 },
	})
	window:SetBackdropColor(0.38, 0.38, 0.38, 1.0)
	-- The opacity guarantee (IRS 1.6.7's lesson, copied): backdrop
	-- textures in this client can carry baked-in alpha below 1.0,
	-- which multiplies with the tint, so no tint alone can promise
	-- opaque. A flat WHITE8X8 underlay (that texture's alpha is
	-- full) sits one frame level below the window, tinted
	-- near-black, and the marble blends over it instead of over the
	-- world. It never takes the mouse and shows/hides in lockstep
	-- with the window.
	local underlay = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	underlay:SetFrameLevel(math.max(0, window:GetFrameLevel() - 1))
	underlay:SetAllPoints(window)
	underlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
	underlay:SetBackdropColor(0.02, 0.02, 0.02, 1.0)
	underlay:EnableMouse(false)
	underlay:Hide()
	window._underlay = underlay
	window:SetMovable(true)
	window:SetClampedToScreen(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", function(self) self:StartMoving() end)
	window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	window:SetScript("OnHide", function(self)
		if self._underlay then self._underlay:Hide() end
	end)
	window:Hide()
	tinsert(UISpecialFrames, "IOPENFrame")

	-- The watermark (v0.3.2; IRS 1.6.19/1.6.20 and IDLE's identical
	-- assembly, copied exactly): the purpose-drawn Ideal seal
	-- (IdealMark.tga, the bolder v2 drawing) ghosting behind the
	-- panel's content over the backing -- 300x300 centred at
	-- (0,-20), gold-tinted by vertex colour, alpha 0.14, at
	-- ARTWORK sublevel 7, the layer IRS's live probes proved
	-- paints over this client's backdrop stack while the OVERLAY
	-- text and the child-frame pages stay above it.
	local watermark = window:CreateTexture(nil, "ARTWORK")
	watermark:SetSize(300, 300)
	watermark:SetPoint("CENTER", 0, -20)
	watermark:SetTexture("Interface\\AddOns\\IdealOneClickPurveyorEvaluatorNet\\IdealMark")
	watermark:SetVertexColor(1, 0.82, 0.35)
	watermark:SetAlpha(0.14)
	watermark:SetDrawLayer("ARTWORK", 7)
	window._watermark = watermark

	-- Header (v0.3.2): the family's DRAWN banner plate replaces
	-- the flat colour band -- IdealBanner.tga (royal red, gold
	-- pinstripes, diamond medallions in the caps), copied
	-- byte-for-byte from IdealBranding, shown through the twins'
	-- three texcoord slices at their exact geometry (IRS 1.6.23,
	-- IDLE 1.4.1): fixed 104px caps carry the medallions, the
	-- plain centre stretches between them, so resizing can never
	-- distort the ornaments. No live centre diamonds and no
	-- corner stamp -- both removed in the twins on Jason's
	-- screenshot catches, not re-added here. IdealBanner.tga is
	-- a NEW file: this build needs a full client restart on
	-- install to catalogue it (a /reload is not enough).
	local bannerPath = "Interface\\AddOns\\IdealOneClickPurveyorEvaluatorNet\\IdealBanner"
	local function BannerSlice(l, r)
		local t = window:CreateTexture(nil, "ARTWORK")
		t:SetTexture(bannerPath)
		t:SetTexCoord(l, r, 0, 1)
		t:SetHeight(52)
		return t
	end
	local bLeft = BannerSlice(0, 0.125)
	bLeft:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -8)
	bLeft:SetWidth(104)
	local bRight = BannerSlice(0.875, 1)
	bRight:SetPoint("TOPRIGHT", window, "TOPRIGHT", -20, -8)
	bRight:SetWidth(104)
	local bCenter = BannerSlice(0.125, 0.875)
	bCenter:SetPoint("TOPLEFT", bLeft, "TOPRIGHT", 0, 0)
	bCenter:SetPoint("TOPRIGHT", bRight, "TOPLEFT", 0, 0)
	window._bannerSlices = { left = bLeft, center = bCenter, right = bRight }

	-- The title rides OVER the plate (the art carries no text):
	-- the full name + the version read from the .toc (IRS's
	-- header practice; HQ basics-pass rule, 2026-12-12: every
	-- family window header shows its version, read from the
	-- .toc Version field so it can never drift from the build),
	-- in Cinzel Bold -- the family's title font (IRS 1.6.29,
	-- IDLE 1.4.6), shipped in the folder -- metallic gold
	-- (0.83, 0.69, 0.22). v0.3.3, from Jason's live catches on
	-- 0.3.2: (1) the "(IOPEN)" parenthetical is OUT -- the
	-- family title form is name + version, nothing else (his
	-- "take IOPEN out of the banner" meant exactly this
	-- string). (2) The title is CENTRED ON THE PLATE and
	-- FITTED to it: the twins anchor TOP (0,-17) because
	-- their names are short on their panels; IOPEN's title
	-- at size 20 measures wider than this window, so
	-- 0.3.2's title rode the frame's top edge and spilled
	-- past its left side. Here the title anchors by its
	-- CENTRE to the plate's centre (the plate spans
	-- -8..-60, so its centre is -34) and takes the largest
	-- size, 20 down, whose measured width fits the plate's
	-- span with margin to spare. Defensive, the twins'
	-- pattern: if the font file ever fails to load, SetFont
	-- returns false and the title falls back to the stock
	-- large font instead of going blank -- and the fallback
	-- is fitted by the same loop.
	-- v0.3.9: the fit is its own function because it runs TWICE --
	-- once at creation, where the inline loop used to live, and
	-- again on every window show (the OnShow script below). The
	-- creation pass measures in the same tick the font and text
	-- are set, before the string has ever been laid out, and on
	-- this client that measurement reads narrower than the title
	-- really renders: 0.3.8's title passed this loop and still
	-- spilled past both sides of the pane on Thaxtin's screen.
	-- By the first show the string has been laid out and
	-- GetStringWidth tells the truth, so the show pass lands the
	-- size that actually fits. Idempotent and cheap: it starts
	-- from the current size and only ever shrinks, so repeat
	-- shows settle at once.
	local function FitTitle()
		local t = window._title
		if not t then return end
		local fontPath, fontSize, fontFlags = t:GetFont()
		local titleSize = fontSize or 20
		local titleMaxW = INFO_W - 40 - 16 -- plate span (20px margins) less a small margin
		while titleSize > 10 and t:GetStringWidth() > titleMaxW do
			titleSize = titleSize - 1
			if not (fontPath and t:SetFont(fontPath, titleSize, fontFlags or "")) then
				break
			end
		end
		window._titleSize = titleSize
	end

	local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	window._titleCinzel = title:SetFont(
		"Interface\\AddOns\\IdealOneClickPurveyorEvaluatorNet\\CinzelBold.ttf", 20, "")
	if not window._titleCinzel then
		title:SetFontObject("GameFontNormalLarge")
	end
	title:SetText(IOPEN.FULLNAME .. " v" .. HeaderVersion())
	window._title = title
	FitTitle()
	title:SetPoint("CENTER", window, "TOP", 0, -34)
	title:SetTextColor(0.83, 0.69, 0.22)

	-- The subtitle (v0.3.10, SOP §5): the functional fact line under
	-- the title, GameFontNormalSmall in the label gold
	-- (1, 0.87, 0.60), anchored to the title's BOTTOM (0, -2) --
	-- the slot is always filled; it is what fills the banner
	-- plate out. The SOP's title anchor is TOP (0, -17), which
	-- presumes the twins' short names at 20pt; IOPEN's title
	-- keeps its settled CENTRE (0, -34) anchor and the FitTitle
	-- loop above -- the settled deviation for the family's
	-- longest name -- and the subtitle hangs off the title
	-- wherever the fit lands it.
	local subtitle = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	subtitle:SetPoint("TOP", title, "BOTTOM", 0, -2)
	subtitle:SetText("Every price comes from one source, never blended.")
	subtitle:SetTextColor(1, 0.87, 0.60)
	window._subtitle = subtitle

	-- The house X (v0.3.10, SOP §6): a BackdropTemplate button in
	-- the house kit, 24x24 at TOPRIGHT (-6, -6), the letter X in
	-- GameFontNormalLarge label gold -- NOT the stock
	-- UIPanelCloseButton, which is retired family-wide. The X is
	-- the only close on the panel; Esc still closes it too, via
	-- UISpecialFrames above.
	local close = CreateFrame("Button", nil, window, "BackdropTemplate")
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -6)
	HouseBackdrop(close)
	KitTextures(close)
	local closeLabel = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	closeLabel:SetAllPoints(close)
	closeLabel:SetText("X")
	closeLabel:SetTextColor(1, 0.87, 0.60)
	close:SetFontString(closeLabel)
	close:SetScript("OnClick", function() window:Hide() end)
	window._closeButton = close

	-- Tabs in the house kit (v0.3.10, SOP §§7-8): 104 wide, 24
	-- high, pitch 110 from TOPLEFT (16, -68) -- IRS's tab row --
	-- in a row at the TOP of the frame under the title block,
	-- fully clear of the page region below them. Selection is
	-- marked by the PAIR (SOP §8): the gold underline (tabW - 4
	-- by 2 at BOTTOM (0, 2), (1, 0.82, 0.35)) shown only on the
	-- active tab, AND the label contrast ShowTab drives. At a
	-- Glance is the first tab and the front-facing one (Jason's
	-- ruling, 2026-12-13); What's New and About sit one click
	-- over.
	local function TabButton(text, x, name)
		local b = CreateFrame("Button", name, window, "BackdropTemplate")
		b:SetSize(104, 24)
		b:SetPoint("TOPLEFT", window, "TOPLEFT", x, INFO_TAB_Y)
		HouseBackdrop(b)
		KitTextures(b)
		local u = b:CreateTexture()
		u:SetSize(100, 2)
		u:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
		u:SetColorTexture(1, 0.82, 0.35, 1)
		u:Hide()
		b._underline = u
		local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetAllPoints(b)
		fs:SetText(text)
		fs:SetTextColor(0.70, 0.64, 0.55)
		b:SetFontString(fs)
		b.label = fs
		return b
	end
	local glanceTab = TabButton("At a Glance", 16, "IOPENGlanceTab")
	local newsTab = TabButton("What's New", 126, "IOPENWhatsNewTab")
	local aboutTab = TabButton("About", 236, "IOPENAboutTab")
	window._glanceTab = glanceTab
	window._newsTab = newsTab
	window._aboutTab = aboutTab

	-- Pages: one bounded region under the tab row. At a Glance is a
	-- plain frame (its children are the controls, headers and rows
	-- RefreshWindow lays out); What's New and About are text pages
	-- in the v0.1.4 shape.
	local function MakePage()
		local page = CreateFrame("Frame", nil, window)
		page:SetPoint("TOPLEFT", 22, INFO_TEXT_TOP)
		page:SetPoint("BOTTOMRIGHT", -22, INFO_TEXT_BOTTOM)
		page:Hide()
		return page
	end
	glancePage = MakePage()
	local newsPage = MakePage()
	local aboutPage = MakePage()
	local function MakeTextPage(page)
		local text = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		text:SetPoint("TOPLEFT", 0, 0)
		text:SetWidth(INFO_TEXT_W)
		text:SetHeight(INFO_TEXT_H)
		text:SetJustifyH("LEFT")
		text:SetJustifyV("TOP")
		text:SetTextColor(0.92, 0.90, 0.84)
		page._text = text
		return page
	end
	MakeTextPage(newsPage)
	-- The About page is NOT a MakeTextPage any more (v0.3.10,
	-- SOP §9): BuildAbout lays it out as separate blocks below.
	window._glancePage = glancePage
	window._newsPage = newsPage
	window._aboutPage = aboutPage

	-- At a Glance controls, at the TOP of the tab (Jason's design):
	-- the "Show the minimap button" tick (house rule, 2026-12-05:
	-- every Ideal minimap button can be hidden from the options;
	-- /iopen is the way back in) and the family-coloured cycle
	-- button stepping the bag-click
	-- modifier through Alt, Ctrl, Shift and Ctrl+Alt -- the same
	-- choice the /iopen slash commands make.
	local minimapCheck = CreateFrame("CheckButton", "IOPENMinimapCheck", glancePage, "UICheckButtonTemplate")
	minimapCheck:SetSize(24, 24)
	minimapCheck:SetPoint("TOPLEFT", glancePage, "TOPLEFT", 0, 0)
	minimapCheck:SetChecked(DB().minimapShow)
	minimapCheck:SetScript("OnClick", function(self)
		DB().minimapShow = self:GetChecked() and true or false
		ApplyMinimapVisibility()
	end)
	local minimapLabel = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	minimapLabel:SetPoint("LEFT", minimapCheck, "RIGHT", 2, 0)
	minimapLabel:SetText("Show the minimap button")
	window._minimapCheck = minimapCheck
	window._minimapLabel = minimapLabel
	local barCheck = CreateFrame("CheckButton", "IOPENBarCheck", glancePage, "UICheckButtonTemplate")
	barCheck:SetSize(24, 24); barCheck:SetPoint("TOPLEFT", glancePage, "TOPLEFT", 0, -26)
	barCheck:SetChecked(DB().barShow)
	barCheck:SetScript("OnClick", function(self) DB().barShow = self:GetChecked() and true or false; IOPEN.RefreshBarVisibility() end)
	local barLabel = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	barLabel:SetPoint("LEFT", barCheck, "RIGHT", 2, 0); barLabel:SetText("Show bar")
	local snapCheck = CreateFrame("CheckButton", "IOPENSnapCheck", glancePage, "UICheckButtonTemplate")
	snapCheck:SetSize(24, 24); snapCheck:SetPoint("TOPLEFT", glancePage, "TOPLEFT", 180, -26)
	snapCheck:SetChecked(DB().barSnap)
	snapCheck:SetScript("OnClick", function(self) DB().barSnap = self:GetChecked() and true or false; IOPEN.ApplyBarSnap() end)
	local snapLabel = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	snapLabel:SetPoint("LEFT", snapCheck, "RIGHT", 2, 0); snapLabel:SetText("Snap to other Ideal bars")
	local lockCheck = CreateFrame("CheckButton", "IOPENLockCheck", glancePage, "UICheckButtonTemplate")
	lockCheck:SetSize(24, 24); lockCheck:SetPoint("TOPLEFT", glancePage, "TOPLEFT", 0, -50)
	lockCheck:SetChecked(DB().barLocked == true)
	lockCheck:SetScript("OnClick", function(self) DB().barLocked = self:GetChecked() and true or false end)
	local lockLabel = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	lockLabel:SetPoint("LEFT", lockCheck, "RIGHT", 2, 0); lockLabel:SetText("Lock bar")
	window._barCheck, window._snapCheck, window._lockCheck = barCheck, snapCheck, lockCheck

	-- The cycle button wears the house kit too (v0.3.10, SOP
	-- §7: every button on the panel, no exceptions).
	local modButton = CreateFrame("Button", "IOPENModifierButton", glancePage, "BackdropTemplate")
	modButton:SetSize(150, 22)
	modButton:SetPoint("TOPRIGHT", glancePage, "TOPRIGHT", 0, 1)
	HouseBackdrop(modButton)
	KitTextures(modButton)
	local modLabel = modButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	modLabel:SetAllPoints(modButton)
	modLabel:SetTextColor(1, 0.87, 0.60)
	modButton:SetFontString(modLabel)
	modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[DB().modifier])
	modButton:SetScript("OnClick", function(self)
		local order = { "ALT", "CTRL", "SHIFT", "CTRLALT" }
		for i, key in ipairs(order) do
			if key == DB().modifier then
				SetModifier(order[i % #order + 1])
				break
			end
		end
	end)
	modButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Click to cycle the bag-click modifier.")
		GameTooltip:Show()
	end)
	modButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
	window._modButton = modButton

	for _, section in ipairs(SECTIONS) do
		local header = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		header:SetText(section.title)
		header:Hide()
		headers[section.key] = header
	end

	local empty = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	empty:SetText("Nothing to process right now.")
	empty:Hide()
	window._emptyText = empty

	-- The footnote, at the bottom of the At a Glance tab and
	-- nowhere else: the legend for every price label in the addon
	-- (v0.3.8 -- it began in v0.2.2 as the statement of what
	-- "average" meant, when Auctionator was the only source; the
	-- provider layer made it a source legend instead). Small and
	-- muted. RefreshWindow reserves room under the list for it,
	-- so a long list grows the window instead of overrunning it.
	local footnote = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	footnote:SetPoint("BOTTOMLEFT", glancePage, "BOTTOMLEFT", 0, 2) -- v0.3.11: inside its page (it started 10px outside it)
	footnote:SetWidth(INFO_TEXT_W)
	footnote:SetJustifyH("LEFT")
	footnote:SetTextColor(0.92, 0.90, 0.84) -- v0.3.10: body cream (SOP §10); the muted grey-brown is retired
	footnote:SetText("Prices are labelled by their source: Auctionator average, AuctionMaster median, Auctioneer market, TSM realm value (desktop feed), or Vendor. Disenchant values are priced by a single source, never blended.")
	window._footnote = footnote

	-- The footer (v0.3.10, SOP §12; FINAL form v0.3.12, settled
	-- by Thaxtin himself 2026-12-19): the credit, then this
	-- addon's own name and slash -- and nothing else. The About
	-- page already lists the other addons; the footer does not
	-- repeat them. This supersedes both of 2026-12-19's earlier
	-- forms (the Also-segments line and the own-name-first
	-- line). GameFontNormalSmall, signature dim gold
	-- (0.62, 0.53, 0.36), bottom centre. Present and on-brand,
	-- deliberately quiet.
	-- Containment (v0.3.11, Thaxtin's live catch on 0.3.10):
	-- the string is width-limited to the panel and centred,
	-- so no footer form can ever run past its edges again.
	local footer = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	footer:SetPoint("BOTTOM", window, "BOTTOM", 0, 14) -- IMOB's exact anchor (its panel.lua footer, live-approved by Thaxtin 2026-12-19): clear of the border art, clear of the footnote above it
	footer:SetWidth(INFO_W - 32)
	footer:SetJustifyH("CENTER")
	footer:SetText("An Ideal addon by Thaxtin — Ideal One-Click Purveyor, Evaluator & Net (/iopen)")
	footer:SetTextColor(0.62, 0.53, 0.36)
	window._footer = footer

	-- What's New starts at publish (v0.3.10, SOP §11): the
	-- newest entry sits above the "Published <date>" line, five
	-- versions at most, the version in landmark gold over body
	-- cream. Pre-publish build history never appears here; it
	-- lives in CHANGELOG.md.
	newsPage._text:SetText("|cffffd2001.4.0|r\nNew standalone bar showing what is waiting in your bags, updating live. It snaps end to end with other Ideal bars and moves with them as one strip; shift-drag moves it, right click for options including Show bar and Snap to other Ideal bars.\n\n|cffffd2001.3.0|r\nIOPEN figures now show on item tooltips everywhere they matter — crafting results, vendor, auction, mail, bank, loot and quest items — so you can judge a craft or a purchase before it lands in your bags. Bag tooltips keep the click hint; everywhere else shows the numbers only.\n\n|cffffd2001.2.0|r\nThe Titan button now shows how much is waiting in your bags and which modifier is armed, like IOPEN: 7 \194\183 Alt, updating as your bags change. The About page addresses sit in gold boxes, ready to click and copy.\n\n|cffffd2001.1.0|r\nThe right-click menus are back on both buttons: right-click the minimap or Titan button to choose the bag-click modifier without opening the panel. The About page addresses now wrap so the whole address shows, ready to copy, and the add-on's line sits under its title there.\n\n|cffffd2001.0.1|r\nQuieter: IOPEN no longer prints update notices or modifier changes to chat — the What's New tab carries what changed, and the panel shows the current modifier. The minimap button's right-click menu is gone — the bag-click modifier lives on the panel's cycle button and /iopen. Both button tooltips now show what your bags hold, and the About page carries the CurseForge addresses, ready to copy.\n\nPublished December 19, 2026")
	BuildAbout(aboutPage)

	local function ShowTab(which)
		local pages = { glance = glancePage, news = newsPage, about = aboutPage }
		local tabs = { glance = glanceTab, news = newsTab, about = aboutTab }
		for key, page in pairs(pages) do
			if key == which then page:Show() else page:Hide() end
		end
		-- The About opens at its top (SOP §9): its scroll resets
		-- on every tab select, as IGUI's pages do.
		if which == "about" and aboutPage._resetScroll then aboutPage._resetScroll() end
		-- Selection is the PAIR (v0.3.10, SOP §8; IRS's ShowTab
		-- values): the active tab's label goes bright AND its
		-- gold underline shows; the others dim and hide theirs.
		for key, tab in pairs(tabs) do
			if key == which then
				tab.label:SetTextColor(1, 0.87, 0.60)
				tab._underline:Show()
			else
				tab.label:SetTextColor(0.70, 0.64, 0.55)
				tab._underline:Hide()
			end
		end
		window._tab = which
	end
	window._ShowTab = ShowTab
	glanceTab:SetScript("OnClick", function() ShowTab("glance") end)
	newsTab:SetScript("OnClick", function() ShowTab("news") end)
	aboutTab:SetScript("OnClick", function() ShowTab("about") end)
	ShowTab("glance")

	window:SetScript("OnShow", function(self)
		if self._underlay then self._underlay:Show() end
		FitTitle() -- v0.3.9: re-fit now the title has been laid out
		RefreshWindow()
		-- The About opens at its top whenever the panel does.
		if window._tab == "about" and aboutPage._resetScroll then aboutPage._resetScroll() end
	end)
	return window
end

local function ToggleWindow()
	if not window then CreateWindow() end
	if window:IsShown() then
		window:Hide()
	else
		-- Jason's ruling (2026-12-13): the window opens on At a
		-- Glance EVERY time, even if another tab was showing when
		-- it was closed.
		if window._lockCheck then window._lockCheck:SetChecked(DB().barLocked == true) end
		if window._barCheck then window._barCheck:SetChecked(DB().barShow) end
		if window._snapCheck then window._snapCheck:SetChecked(DB().barSnap) end
		window._ShowTab("glance")
		window:Show()
	end
end
IOPEN.ToggleWindow = ToggleWindow -- the Titan button's left click opens the window through here

--------------------------------------------------------------------------
-- Minimap button (v0.1.1; the IRS/IDLE family pattern, hand-rolled,
-- no libraries). Three jobs: LEFT click toggles the panel;
-- LEFT-press-and-hold-drag is the move handle (v0.3.19, the
-- family drag standard, SOP §15) -- the button is registered
-- for drag on the left button, and the drag guard in the click
-- (IRS's dragMoved shape) keeps a drag from ever firing the
-- click; RIGHT click opens the modifier menu (restored
-- 2026-12-22 on Thaxtin's ruling: its removal in the 1.0.1
-- conformance pass was never approved -- he likes switching
-- the modifier from the button without opening the panel).
-- The angle is saved account-wide, as before.
-- The icon is the game's golden key (INV_Misc_Key_04 -- the same art
-- the .toc names, and the tooltip leads with the addon's short name
-- and version, so there is no keyring confusion); the family seal
-- is never button art.
-- Hideable from the At a Glance tab's tick (house rule, 2026-12-05);
-- /iopen is the way back in while it is hidden.
--------------------------------------------------------------------------
local MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Key_04"
IOPEN.MINIMAP_ICON = MINIMAP_ICON -- the Titan button wears the same golden key

local minimapButton, minimapDragMoved = nil, false

local function UpdateMinimapPosition()
	if not minimapButton then return end
	local angle = math.rad(DB().minimapAngle or 200)
	-- Radius from the minimap's real width (the IRS 1.4.0 fix):
	-- Forever's minimap is wider than the classic one the old fixed
	-- radius was tuned for, so derive it -- the button's centre then
	-- sits ON the outer ring, at any minimap size.
	local radius = (Minimap:GetWidth() or 0) / 2
	if radius <= 0 then radius = 80 end
	local x = math.cos(angle) * radius
	local y = math.sin(angle) * radius
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

ApplyMinimapVisibility = function()
	if not minimapButton then return end
	if DB().minimapShow == false then minimapButton:Hide()
	else minimapButton:Show() end
end
IOPEN.ApplyMinimapVisibility = ApplyMinimapVisibility

local function MinimapAngleFromCursor()
	local mx, my = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	cx, cy = cx / scale, cy / scale
	return math.deg((math.atan2 or math.atan)(cy - my, cx - mx))
end


--------------------------------------------------------------------------
-- The right-click menu (restored 1.1.0; the pre-1.0.1 tick menu
-- brought back on Thaxtin's ruling, 2026-12-22): the four
-- bag-click modifiers in a small family-coloured list, a tick
-- on the current one -- the same own entries the Titan menu
-- carries, so
-- the two buttons are one menu on two surfaces (Titan appends
-- its own standard block on its side). Picking a modifier sets
-- it through SetModifier, the one door; every pick closes the
-- menu, as does right-clicking the button again or Escape
-- (UISpecialFrames). No hide entry: the panel's "Show the
-- minimap button" tick is the only hide.
--------------------------------------------------------------------------
local modifierMenu

-- The family menu construction (IMOB's shipped shape, IDLE and
-- IGOLD adopted it; black menus, crimson panels -- Jason,
-- 2026-12-24): a lazily built UIDropDownMenuTemplate frame,
-- entries added inside UIDropDownMenu_Initialize, which the
-- client re-runs on every open, so the tick always reads the
-- saved modifier. Blizzard's own dropdown frame carries the
-- black background and click-away dismissal; a hand-drawn menu
-- matched neither (Thaxtin live catches, 2026-12-24).
local menuFromTitan = false
local function AddModifierEntries()
	local info = UIDropDownMenu_CreateInfo()
	info.text = "Bag clicks use:"
	info.isTitle = true
	info.notCheckable = true
	UIDropDownMenu_AddButton(info)
	for _, key in ipairs({ "ALT", "CTRL", "SHIFT", "CTRLALT" }) do
		info = UIDropDownMenu_CreateInfo()
		info.text = MODIFIER_LABEL[key]
		info.checked = (DB().modifier == key)
		info.func = function() SetModifier(key) end
		UIDropDownMenu_AddButton(info)
	end
	info = UIDropDownMenu_CreateInfo()
	info.text = "Show bar"
	info.checked = DB().barShow
	info.func = function() DB().barShow = not DB().barShow; if IOPEN.RefreshBarVisibility then IOPEN.RefreshBarVisibility() end end
	UIDropDownMenu_AddButton(info)
	info = UIDropDownMenu_CreateInfo()
	info.text = "Snap to other Ideal bars"
	info.checked = DB().barSnap
	info.func = function() DB().barSnap = not DB().barSnap; if IOPEN.ApplyBarSnap then IOPEN.ApplyBarSnap() end end
	UIDropDownMenu_AddButton(info)
	info = UIDropDownMenu_CreateInfo()
	info.text = "Lock bar"; info.checked = DB().barLocked == true
	info.func = function() DB().barLocked = DB().barLocked ~= true end
	UIDropDownMenu_AddButton(info)
	-- Titan standard display block (copied IMOB tBar.lua
	-- AddBarDisplayEntries): separator, Show Icon, Show
	-- Label Text, Show Colored Text, Hide.
	info = UIDropDownMenu_CreateInfo()
	info.text = ""; info.disabled = true; info.notCheckable = true
	UIDropDownMenu_AddButton(info)
	local function dtick(label, key)
		info = UIDropDownMenu_CreateInfo()
		info.text = "|cffebe6d6" .. label .. "|r"
		info.checked = DB()[key] ~= false
		info.func = function() local d=DB(); d[key] = not (d[key] ~= false); if IOPEN.RefreshBar then IOPEN.RefreshBar() end end
		UIDropDownMenu_AddButton(info)
	end
	dtick("Show Icon", "barShowIcon")
	dtick("Show Label Text", "barShowLabel")
	dtick("Show Colored Text", "barShowColored")
	info = UIDropDownMenu_CreateInfo()
	info.text = "|cffebe6d6Hide|r"; info.notCheckable = true
	info.func = function() if menuFromTitan and IOPEN.HideFromMenu then IOPEN.HideFromMenu() else DB().barShow = false; IOPEN.RefreshBarVisibility() end end
	UIDropDownMenu_AddButton(info)
end

-- The anchor follows the door used: the minimap button's own
-- right click passes nothing and the menu hangs at the minimap
-- button; a caller with its own frame (the Titan fallback
-- path) passes it and the menu hangs at that frame.

-- Menu timeout SOP (Copied: IDATA Broker.lua WatchMenu,
-- IGROW ShowFamilyMenu): stays over menu/anchor, no
-- timeout, closes mouse gone both.
local menuWatcher, menuAnchor = nil, nil
local function StopMenuCounting(list)
	if type(_G.UIDropDownMenu_StopCounting) == "function" then
		pcall(_G.UIDropDownMenu_StopCounting, list)
	end
	list.isCounting = nil
	list.showTimer = nil
end
local function WatchMenu(anchor)
	menuAnchor = anchor
	for level = 1, 3 do
		local list = _G["DropDownList" .. level]
		if list and list.IsShown and list:IsShown() then StopMenuCounting(list) end
	end
	if not menuWatcher then
		menuWatcher = CreateFrame("Frame")
		local acc = 0
		menuWatcher:SetScript("OnUpdate", function(self, elapsed)
			acc = acc + (elapsed or 0)
			if acc < 0.1 then return end
			acc = 0
			local anyShown, anyOver = false, false
			for level = 1, 3 do
				local list = _G["DropDownList" .. level]
				if list and list.IsShown and list:IsShown() then
					anyShown = true
					StopMenuCounting(list)
					local ok, over = pcall(list.IsMouseOver, list)
					if not ok or over ~= false then anyOver = true end
					if list.SetAlpha then list:SetAlpha(1) end
				end
			end
			if not anyShown then self:Hide() return end
			local aok, aover = false, false
			if menuAnchor and menuAnchor.IsMouseOver then
				aok, aover = pcall(menuAnchor.IsMouseOver, menuAnchor)
			end
			if not anyOver and aok and aover == false then
				self:Hide()
				if CloseDropDownMenus then CloseDropDownMenus() end
			end
		end)
	end
	menuWatcher:Show()
end

IOPEN.WatchMenu = WatchMenu

local function ToggleModifierMenu(anchor, fromTitan)
	menuFromTitan = fromTitan == true
	if not modifierMenu then
		modifierMenu = CreateFrame("Frame", "IOPENModifierMenu", UIParent, "UIDropDownMenuTemplate")
		UIDropDownMenu_Initialize(modifierMenu, AddModifierEntries)
	end
	ToggleDropDownMenu(1, nil, modifierMenu, anchor or minimapButton, 0, 0)
	WatchMenu(anchor or minimapButton)
end
IOPEN.ToggleModifierMenu = ToggleModifierMenu -- the Titan button's fallback menu hangs through here

-- Close our own menu if it is up: the Titan button's right
-- click calls this before Titan's own menu opens, so the two
-- menus never sit open at once.
local function HideModifierMenu()
	if CloseDropDownMenus then CloseDropDownMenus() end
end
IOPEN.HideModifierMenu = HideModifierMenu

local function CreateMinimapButton()
	if minimapButton then return minimapButton end
	minimapButton = CreateFrame("Button", "IOPENMinimapButton", Minimap)
	minimapButton:SetSize(32, 32)
	minimapButton:SetFrameStrata("MEDIUM")
	minimapButton:SetFrameLevel(8)
	-- The move handle is the LEFT button's press-and-hold drag
	-- (the family drag standard, SOP §15); clicks are left
	-- (toggle panel) and right (modifier menu), and the drag
	-- guard in the click keeps a drag from firing the toggle.
	minimapButton:RegisterForDrag("LeftButton")
	minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local icon = minimapButton:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER", minimapButton, "CENTER", 0, 0)
	icon:SetTexture(MINIMAP_ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	minimapButton.icon = icon

	local border = minimapButton:CreateTexture(nil, "OVERLAY")
	border:SetSize(54, 54)
	-- The ring artwork inside MiniMap-TrackingBorder is NOT centred
	-- in its texture canvas (the IRS 1.4.0 fix): anchoring the 54x54
	-- border at the button's TOPLEFT puts the ring's centre on the
	-- button's centre, around the icon.
	border:SetPoint("TOPLEFT", minimapButton, "TOPLEFT", 0, 0)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	-- Hover highlight (SOP §22 geometry, 2026-12-26).
	local highlight = minimapButton:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetSize(32, 32)
	highlight:SetPoint("CENTER", minimapButton, "CENTER", 0, 0)
	highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	highlight:SetBlendMode("ADD")
	if IOPEN.IsTestBuild() then
		local badge = minimapButton:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		badge:SetPoint("BOTTOMLEFT", minimapButton, "BOTTOMLEFT", 2, -2)
		badge:SetText("|cffff0000T|r")
	end

	minimapButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("|cffffd200IOPEN " .. HeaderVersion() .. "|r")
		GameTooltip:AddLine(CountsLine())
		GameTooltip:AddLine("|cffb3b3b3Left click: toggle panel|r")
		GameTooltip:AddLine("|cffb3b3b3Left click and hold: drag|r")
		GameTooltip:AddLine("|cffb3b3b3Right click: Options|r")
		GameTooltip:Show()
	end)
	minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

	minimapButton:SetScript("OnDragStart", function(self)
		minimapDragMoved = false
		self:SetScript("OnUpdate", function()
			local angle = MinimapAngleFromCursor()
			if math.abs(angle - (DB().minimapAngle or 200)) > 1 then
				minimapDragMoved = true
			end
			DB().minimapAngle = angle
			UpdateMinimapPosition()
		end)
	end)
	minimapButton:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		-- The moved flag is NOT cleared here (IRS's shape): the
		-- click that follows the drag's release consumes it, in
		-- the guard at the top of the left-click path.
	end)
	minimapButton:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			-- The hover tooltip closes as the menu opens, so
			-- the menu never sits under it.
			if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
			ToggleModifierMenu()
			return
		end
		if button ~= "LeftButton" then return end
		-- A left drag that actually moved the button is not a
		-- click (IRS's dragMoved guard, SOP §15): consume the
		-- flag and do nothing.
		if minimapDragMoved then
			minimapDragMoved = false
			return
		end
		-- Left click: the window. An open tick menu closes first.
		if modifierMenu and modifierMenu:IsShown() then modifierMenu:Hide() end
		ToggleWindow()
	end)

	UpdateMinimapPosition()
	ApplyMinimapVisibility()
	return minimapButton
end

--------------------------------------------------------------------------
-- In-bag modifier-click fallback (Molinari-style): hold the chosen
-- modifier and hover a bag item; a secure overlay arms over it and the
-- modified click does the deed. Default Alt; /iopen ctrl, /iopen shift
-- or /iopen ctrlalt changes it. The overlay only exists while the
-- modifier is held, out of combat.
--------------------------------------------------------------------------
-- (MODIFIER_LABEL is declared near the top of the file -- the At a
-- Glance cycle button and the tooltip hint use it too.)

local overlay, overlayTarget = nil, nil

local function ModifierDown()
	local modifier = DB().modifier
	if modifier == "ALT" then return IsAltKeyDown() end
	if modifier == "CTRL" then return IsControlKeyDown() end
	if modifier == "SHIFT" then return IsShiftKeyDown() end
	if modifier == "CTRLALT" then return IsAltKeyDown() and IsControlKeyDown() end
	return false
end

local function CreateOverlay()
	overlay = CreateFrame("Button", "IOPENOverlay", UIParent, "SecureActionButtonTemplate")
	-- AnyDown, the Lab-proven registration (see ArmOverlayButton) --
	-- the overlay fires on the press-down like the window rows do.
	overlay:RegisterForClicks("AnyDown")
	overlay:SetFrameStrata("TOOLTIP")
	local highlight = overlay:CreateTexture(nil, "OVERLAY")
	highlight:SetAllPoints()
	highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	highlight:SetBlendMode("ADD")
	overlay:SetScript("PreClick", StaleCheck)
	overlay:SetScript("PostClick", AfterClick)
	overlay:Hide()
	return overlay
end

--------------------------------------------------------------------------
-- Arming the OVERLAY (v0.1.6) -- the Molinari shape, and the proof
-- behind it: the Add-on Testing Lab's iopen.clicks probe, round 2
-- (2026-12-13, Jason's live client). No button sitting somewhere
-- else completes in one click on this client: type="spell" +
-- target-item (the rows' recipe) parks the spell in targeting mode
-- for a second click, and plain type + target-bag/target-slot makes
-- the game attempt the cast and refuse it outright
-- (SPELLCAST_FAILED) -- even Molinari's own attributes refused when
-- fired from a remote panel button (c8). The ONLY one-click
-- completion in the records was Molinari's overlay: a button sitting
-- ON the bag slot, Alt-clicked, cast started and succeeded with no
-- targeting phase. So: on-slot geometry + Molinari's attribute set
-- is the one-click shape this client honours. The watcher supplies
-- the geometry (the overlay sits on the hovered slot); this arming
-- supplies the attributes, copied from Molinari's shipped code:
-- target-bag/target-slot, the NUMERIC spell ID in "spell", the
-- click routed through the MODIFIED type attribute for the chosen
-- modifier -- and target-item NEVER set. Every arm clears the full
-- routed set first (DisarmButton), so no stale route survives a
-- modifier switch or a target change.
--------------------------------------------------------------------------
local function ArmOverlayButton(button, bag, slot, itemID, action)
	DisarmButton(button)
	button._bag, button._slot, button._itemID, button._action = bag, slot, itemID, action
	local typeAttribute = MODIFIER_TYPE_ATTRIBUTE[DB().modifier] or "alt-type1"
	if action.kind == "spell" then
		-- The numeric ID, gated on it being a number and the spell
		-- being known: no proof the cast exists, no arm -- the same
		-- honesty the rows apply when a spell name cannot be found.
		-- Classification gates on the same facts, so a refusal
		-- here means the world changed between the two reads.
		if type(action.spell) ~= "number" or not SpellKnown(action.spell) then
			DisarmButton(button)
			return false
		end
		button:SetAttribute("target-bag", bag)
		button:SetAttribute("target-slot", slot)
		button:SetAttribute("spell", SpellName(action.spell) or action.spell)
		button:SetAttribute(typeAttribute, "spell")
	elseif action.kind == "key" then
		button:SetAttribute("target-bag", bag)
		button:SetAttribute("target-slot", slot)
		button:SetAttribute("item", "item:" .. action.keyID)
		button:SetAttribute(typeAttribute, "item")
	elseif action.kind == "itemself" then
		-- An already-unlocked box: the click uses the item itself.
		-- Molinari has no such case; it rides the same routed item
		-- form, aimed by the "bag slot" item value, as the rows aim
		-- theirs -- no target-bag/target-slot pair.
		button:SetAttribute("item", bag .. " " .. slot)
		button:SetAttribute(typeAttribute, "item")
	else
		-- An action kind this arming does not know: Classify
		-- only ever returns spell / key / itemself, so reaching
		-- here means the classification shape changed under it.
		DisarmButton(button)
		return false
	end
	return true
end

local function ArmOverlay(bag, slot, itemID, action)
	if InCombatLockdown() then return end
	-- If ArmOverlayButton refused (no usable spell ID) there is
	-- nothing to fire: leave no target.
	if not ArmOverlayButton(overlay, bag, slot, itemID, action) then
		overlayTarget = nil
		return
	end
	overlayTarget = bag .. ":" .. slot .. ":" .. itemID
end

-- Which bag slot is the mouse over? Returns bag, slot, focusFrame.
-- The hover read follows IRS's shipped Bagnon pattern (IRS 1.6.30;
-- Jason's IRS-channel probes, 2026-11-28, verified three ways):
--  * The mouse read is GetMouseFoci() -- the old GetMouseFocus()
--    is retired on this client (nil), which is one reason the
--    pre-0.1.5 watcher never armed at all.
--  * A bag button names its own place: GetBagID() gives the bag,
--    GetID() the slot, and the pair resolves through the container
--    APIs to the item the button displays. That is how Bagnon's
--    buttons (living under BagnonInventory1 / BagnonBank1) report
--    themselves, and stock buttons answer the same way; where a
--    button has no GetBagID, the stock ContainerFrame shape is
--    the fallback (parent frame's ID is the bag, button ID the
--    slot). The button's GetItemLink is NOT used -- the probes
--    showed it can return nil; the item is resolved from bag/slot
--    by the container APIs, as the rest of this addon already does.
-- Every foreign read is pcall-guarded, IRS-style: a button whose
-- methods throw or answer nonsense is simply not a bag button.
local function HoveredBagSlot()
	local focus
	if GetMouseFoci then
		local foci = GetMouseFoci()
		focus = type(foci) == "table" and foci[1] or nil
	end
	if not focus and GetMouseFocus then focus = GetMouseFocus() end
	if not focus then return nil end
	if focus == overlay then
		-- The overlay itself is under the mouse: it is already
		-- sitting on the hovered slot. Report it so the watcher
		-- leaves the current arming untouched (no flicker).
		return overlay._bag, overlay._slot, focus
	end
	local bag, slot
	if type(focus.GetBagID) == "function" then
		local ok, b = pcall(focus.GetBagID, focus)
		if ok then bag = b end
	end
	if bag == nil and type(focus.GetParent) == "function" then
		local name = type(focus.GetName) == "function" and focus:GetName() or ""
		if type(name) == "string" and name:match("^ContainerFrame%d+Item%d+$") then
			local parent = focus:GetParent()
			if parent and type(parent.GetID) == "function" then
				local ok, b = pcall(parent.GetID, parent)
				if ok then bag = b end
			end
		end
	end
	if type(focus.GetID) == "function" then
		local ok, s = pcall(focus.GetID, focus)
		if ok then slot = s end
	end
	if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	return bag, slot, focus
end

local watcher = CreateFrame("Frame")
watcher.elapsed = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
	self.elapsed = self.elapsed + elapsed
	if self.elapsed < 0.05 then return end
	self.elapsed = 0
	if not overlay then CreateOverlay() end
	if InCombatLockdown() or not ModifierDown() then
		if overlay:IsShown() then overlay:Hide() end
		overlayTarget = nil
		return
	end
	local bag, slot, focus = HoveredBagSlot()
	if not bag then
		if overlay:IsShown() then overlay:Hide() end
		overlayTarget = nil
		return
	end
	local link = BagItemLink(bag, slot)
	local itemID = ItemIDFromLink(link)
	local action = itemID and Classify(bag, slot, itemID)
	if not action then
		if overlay:IsShown() then overlay:Hide() end
		overlayTarget = nil
		return
	end
	local target = bag .. ":" .. slot .. ":" .. itemID
	if overlayTarget ~= target or not overlay:IsShown() then
		ArmOverlay(bag, slot, itemID, action)
		overlay:ClearAllPoints()
		overlay:SetAllPoints(focus)
		overlay:Show()
	end
end)

--------------------------------------------------------------------------
-- Standalone bar (1.4.0, SOP section 28). Copied: IDATA
-- Bar.lua + Logic.lua verbatim-adapted (middle-drop
-- insert re-copy 2026-12-30).
--------------------------------------------------------------------------
local B = {}
function B.Readable(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end

-- Standalone role bar + snap strip (1.0.6, SOP section 28,
-- Thaxtin 2026-12-30): height 24, width auto-grows, shows
-- the resolved role. Bars snap end to end (LEFT/RIGHT only,
-- flush seam) into one strip via a shared registry; no
-- host addon, subset installs work alone.
-- Copied: snap scoring from B.SnapSide / B.BestSnap above
-- (Logic.lua SnapSide/BestSnap, ForeverMeter mechanism
-- widened after Thaxtin live "finicky": edge within 24,
-- alignment within 48, nearest side scored), restricted
-- to LEFT/RIGHT with a flush seam (no 2px gap).
B.BAR_H = 24
B.BAR_SNAP_EDGE = 24
B.BAR_SNAP_ALIGN = 48
-- Break-loose distance (plain drag, no modifier --
-- Thaxtin simpler ruling 2026-12-30, Alt route
-- dropped): dragging a follower piece this far from
-- its seat breaks it loose to rearrange; under it the
-- strip moves as one / the piece springs back. The
-- head (left end) is the strip handle: plain drag
-- moves the whole strip any distance, never breaks.
-- Tooltip teaches both gestures. Copied: Bazooka
-- bar-vs-plugin drag split (Bar.OnDragStart moves the
-- bar, Plugin.OnDragStart detaches the plugin,
-- Bazooka.lua:457/1449) -- head = bar, follower =
-- plugin, no modifier.
B.BAR_BREAK_DIST = 40
-- Rejoin hysteresis: a broken piece must come back
-- well inside the break distance to rejoin. One shared
-- threshold flickered break/rejoin/break on cursor
-- jitter at the boundary, each flip re-laying the
-- strip and waking every peer watcher (desk simulation
-- 2026-12-30: 6 transitions on a 39/41 jitter path).
B.BAR_REJOIN_DIST = 24
B.BAR_SCALE_MIN = 0.6
B.BAR_SCALE_MAX = 1.6
-- Layering (SOP section 28, Thaxtin 2026-12-30, peer
-- Titan FULLSCREEN plugins): all bars HIGH strata,
-- frame level by strip order (head lowest, follower
-- +1), dragged bar raises above the strip while
-- dragging. Same-strata no-level bars hide under each
-- other on overlap.
B.BAR_BASE_LEVEL = 10
B.BAR_DRAG_RAISE = 100

-- Width auto-grows to content: icon 16 at x6, text at x27,
-- 8 right padding; never narrower than the house feel.
function B.BarWidth(textWidth, showIcon)
  if type(textWidth) ~= "number" or textWidth ~= textWidth
    or textWidth <= 0 then
    return showIcon == false and 80 or 110
  end
  if showIcon == false then
    return math.max(60, math.ceil(textWidth) + 14)
  end
  return math.max(110, math.ceil(textWidth) + 35)
end
function B.ClampBarScale(v)
  if type(v) ~= "number" or v ~= v then return 1 end
  if v < B.BAR_SCALE_MIN then return B.BAR_SCALE_MIN end
  if v > B.BAR_SCALE_MAX then return B.BAR_SCALE_MAX end
  return v
end
-- Saved bar state, normalized in place: shown default ON,
-- scale clamped, arrangement (prev/next neighbour ids,
-- loose flag, arranged flag) junk-proofed. barArranged
-- false = never placed: first run pre-snaps onto the end
-- of any strip already standing (John Proof discovery).
function B.NormalizeBarState(db)
  db = type(db) == "table" and db or {}
  if type(db.barShow) ~= "boolean" then db.barShow = true end
  -- Snap tick (Thaxtin amendment): default ON; OFF the
  -- bar never snaps or joins the strip.
  if type(db.barSnap) ~= "boolean" then db.barSnap = true end
  -- Lock bar tick (SOP section 28 Option B): default
  -- OFF; junk saved state reads unlocked everywhere
  -- (Copied: IMOB Bar.lua:186 normalize line).
  if type(db.barLocked) ~= "boolean" then
    db.barLocked = false end
  -- Display-block ticks (SOP 28 mirror): default ON.
  if type(db.barShowIcon) ~= "boolean" then
    db.barShowIcon = true end
  if type(db.barShowLabel) ~= "boolean" then
    db.barShowLabel = true end
  if type(db.barShowColored) ~= "boolean" then
    db.barShowColored = true end
  db.barScale = B.ClampBarScale(db.barScale)
  if type(db.barPrev) ~= "string" or db.barPrev == ""
    or db.barPrev == "IOPEN" then db.barPrev = nil end
  if type(db.barNext) ~= "string" or db.barNext == ""
    or db.barNext == "IOPEN" then db.barNext = nil end
  if db.barPrev and db.barPrev == db.barNext then
    db.barNext = nil
  end
  -- Remembered slot: where the bar sat before Snap was
  -- turned off, so turning it back on slots it home.
  if type(db.barSlotPrev) ~= "string"
    or db.barSlotPrev == "" or db.barSlotPrev == "IOPEN" then
    db.barSlotPrev = nil
  end
  if type(db.barSlotNext) ~= "string"
    or db.barSlotNext == "" or db.barSlotNext == "IOPEN" then
    db.barSlotNext = nil
  end
  if db.barSlotPrev and db.barSlotPrev == db.barSlotNext then
    db.barSlotNext = nil
  end
  db.barLoose = db.barLoose == true
  db.barArranged = db.barArranged == true
  if db.barLoose then db.barPrev, db.barNext = nil, nil end
  local points = { TOPLEFT = true, TOP = true,
    TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true,
    BOTTOMRIGHT = true }
  if not points[db.barPoint] or not points[db.barRelPoint]
    or type(db.barX) ~= "number" or db.barX ~= db.barX
    or type(db.barY) ~= "number" or db.barY ~= db.barY then
    db.barPoint, db.barRelPoint = nil, nil
    db.barX, db.barY = nil, nil
  end
  return db
end

-- Side of `other` a dropped bar rect snapped against,
-- LEFT/RIGHT only (end to end), flush seam. Rects are
-- { left, right, bottom, top } (frame GetRect order).
-- Copied scoring: B.SnapSide above, sides restricted.
function B.BarSnapSide(rect, other, edge, align)
  edge = edge or B.BAR_SNAP_EDGE
  align = align or B.BAR_SNAP_ALIGN
  if type(rect) ~= "table" or type(other) ~= "table" then
    return nil
  end
  for i = 1, 4 do
    if type(rect[i]) ~= "number"
      or type(other[i]) ~= "number" then
      return nil
    end
  end
  local crossV = math.min(math.abs(rect[3] - other[3]),
    math.abs(rect[4] - other[4]))
  if crossV > align then return nil end
  -- Approach side gates the candidate: a piece coming
  -- from the left can only seat LEFT, from the right
  -- only RIGHT. Ungated, a piece overlapping a narrow
  -- bar from the left scores its right edge against
  -- the bar's right edge and seats INSIDE the strip
  -- instead of on its left end -- left snap read hard
  -- live while right snap worked (Thaxtin 2026-12-30).
  local centre = (rect[1] + rect[2]) / 2
  local otherCentre = (other[1] + other[2]) / 2
  local candidates = {}
  if centre >= otherCentre then
    candidates[#candidates + 1] = { side = "RIGHT",
      edge = math.abs(rect[1] - other[2]) }
  end
  if centre <= otherCentre then
    candidates[#candidates + 1] = { side = "LEFT",
      edge = math.abs(rect[2] - other[1]) }
  end
  local best, bestScore = nil, nil
  for _, c in ipairs(candidates) do
    if c.edge <= edge then
      local score = c.edge + crossV
      if bestScore == nil or score < bestScore then
        best, bestScore = c.side, score
      end
    end
  end
  return best
end
-- Nearest bar snap among registry others ({ id =, rect = });
-- returns id, side, score or nil. Copied: B.BestSnap
-- nearest-scored shape, LEFT/RIGHT only.
function B.BestBarSnap(rect, others)
  local bestId, bestSide, bestScore = nil, nil, nil
  for _, other in ipairs(others or {}) do
    local side = B.BarSnapSide(rect, other.rect)
    if side then
      local o = other.rect
      local crossV = math.min(math.abs(rect[3] - o[3]),
        math.abs(rect[4] - o[4]))
      local edge = side == "RIGHT"
        and math.abs(rect[1] - o[2])
        or math.abs(rect[2] - o[1])
      local score = edge + crossV
      if bestScore == nil or score < bestScore then
        bestId, bestSide, bestScore = other.id, side, score
      end
    end
  end
  return bestId, bestSide, bestScore
end

-- Strip chain model (pure): nodes is an array of
-- { id =, shown =, prev = id|nil, next = id|nil } in
-- registry order. A strip is one chain; a loose bar is a
-- chain of one. Hidden pieces keep their slot in the
-- chain: the visible list closes the gap, and reshowing
-- slots the piece back where it was.
local function BarNode(nodes, id)
  for _, n in ipairs(nodes or {}) do
    if n.id == id then return n end
  end
  return nil
end
-- All chains, each an ordered id list (hidden included).
-- Registry order breaks ties; cycles and dangling links
-- can never loop or drop a bar.
function B.BarStripChains(nodes)
  nodes = type(nodes) == "table" and nodes or {}
  local seen, chains = {}, {}
  local function walk(start)
    local chain, node = {}, start
    while node and not seen[node.id] do
      seen[node.id] = true
      chain[#chain + 1] = node.id
      node = node.next and BarNode(nodes, node.next) or nil
    end
    if #chain > 0 then chains[#chains + 1] = chain end
  end
  for _, n in ipairs(nodes) do
    if not n.prev or not BarNode(nodes, n.prev) then
      walk(n)
    end
  end
  for _, n in ipairs(nodes) do
    if not seen[n.id] then walk(n) end
  end
  return chains
end
-- Heal conflicting chain claims into one consistent
-- chain per connected strip. Peer bars seat themselves
-- by writing only their own stripAnchor (IDLE
-- AnchorToStrip shape): two pieces can claim the same
-- prev, a LEFT claim can contradict a prev claim, or
-- claims can cycle. Derived naively, the extra piece
-- orphans into its own chain -- LayoutStrip never
-- anchors it, ChainOf calls it loose/head, and the
-- strip falls apart on drag (Thaxtin live 2026-12-30,
-- despite the head handle). A conflicted component is
-- re-ordered by physical left (node.left, registry
-- order breaking ties) -- the strip the player sees --
-- and relinked prev/next consistently. A consistent
-- chain is never touched, so a normal drag/rearrange
-- cannot be re-ordered under the cursor.
-- Copied: none -- new, peer-checked IDLE AnchorToStrip
-- (own-anchor-only writes), ITIME Surfaces.lua and
-- IMOB/IOPEN Bar.lua Nodes derivation (same conflict
-- hole in every copy).
function B.BarStripCanonicalize(nodes)
  nodes = type(nodes) == "table" and nodes or {}
  local byId = {}
  for i, n in ipairs(nodes) do
    n.index = n.index or i
    byId[n.id] = n
  end
  -- Undirected adjacency from every claim, plus the
  -- conflict census: duplicate prev/next claimants or
  -- a prev/next pair that does not answer each other.
  local adj, conflict = {}, {}
  local function link(a, b)
    if not byId[a] or not byId[b] or a == b then
      return
    end
    adj[a] = adj[a] or {}
    adj[b] = adj[b] or {}
    adj[a][b] = true
    adj[b][a] = true
  end
  local prevClaims, nextClaims = {}, {}
  for _, n in ipairs(nodes) do
    if n.prev and byId[n.prev] then
      link(n.id, n.prev)
      prevClaims[n.prev] = (prevClaims[n.prev] or 0) + 1
      if byId[n.prev].next ~= n.id then
        conflict[n.id] = true
        conflict[n.prev] = true
      end
    end
    if n.next and byId[n.next] then
      link(n.id, n.next)
      nextClaims[n.next] = (nextClaims[n.next] or 0) + 1
      if byId[n.next].prev ~= n.id then
        conflict[n.id] = true
        conflict[n.next] = true
      end
    end
  end
  for id, c in pairs(prevClaims) do
    if c > 1 then conflict[id] = true end
  end
  for id, c in pairs(nextClaims) do
    if c > 1 then conflict[id] = true end
  end
  local seen = {}
  for _, start in ipairs(nodes) do
    if not seen[start.id] and adj[start.id] then
      local comp, stack = {}, { start.id }
      seen[start.id] = true
      local bad = false
      while #stack > 0 do
        local id = table.remove(stack)
        comp[#comp + 1] = byId[id]
        if conflict[id] then bad = true end
        for nb in pairs(adj[id] or {}) do
          if not seen[nb] then
            seen[nb] = true
            stack[#stack + 1] = nb
          end
        end
      end
      -- A claim cycle answers itself pairwise, so no
      -- conflict above fires; it shows as at least as
      -- many undirected edges as pieces.
      local edges = 0
      for _, n in ipairs(comp) do
        for _ in pairs(adj[n.id] or {}) do
          edges = edges + 1
        end
      end
      if edges / 2 >= #comp then bad = true end
      if bad and #comp > 1 then
        table.sort(comp, function(a, b)
          local la = type(a.left) == "number"
            and a.left or nil
          local lb = type(b.left) == "number"
            and b.left or nil
          if la and lb and la ~= lb then
            return la < lb
          end
          if la and not lb then return true end
          if lb and not la then return false end
          return (a.index or 0) < (b.index or 0)
        end)
        for i, n in ipairs(comp) do
          n.prev = comp[i - 1] and comp[i - 1].id
            or nil
          n.next = comp[i + 1] and comp[i + 1].id
            or nil
        end
      end
    end
  end
  return nodes
end
-- Visible ids of one chain, in order: hiding a middle
-- piece closes the gap in this list.
function B.BarStripVisible(nodes, chain)
  local out = {}
  for _, id in ipairs(chain or {}) do
    local n = BarNode(nodes, id)
    if n and n.shown ~= false then out[#out + 1] = id end
  end
  return out
end
-- Detach a piece: its neighbours link to each other (gap
-- closes), the piece stands loose. Returns true if the
-- piece was in a chain.
function B.BarStripDetach(nodes, id)
  local node = BarNode(nodes, id)
  if not node then return false end
  local was = node.prev ~= nil or node.next ~= nil
  local prev = node.prev and BarNode(nodes, node.prev)
  local nxt = node.next and BarNode(nodes, node.next)
  if prev then prev.next = node.next end
  if nxt then nxt.prev = node.prev end
  node.prev, node.next = nil, nil
  return was
end
-- Insert a piece beside a target: side "RIGHT" seats it
-- on the target's right, "LEFT" on its left, relinking
-- the chain (rearrange / snap-on / slot-back all land
-- here). The piece's old neighbours close their gap.
function B.BarStripInsert(nodes, id, targetId, side)
  if id == targetId then return false end
  local node = BarNode(nodes, id)
  local target = BarNode(nodes, targetId)
  if not node or not target then return false end
  if side ~= "LEFT" and side ~= "RIGHT" then return false end
  B.BarStripDetach(nodes, id)
  if side == "RIGHT" then
    local nxt = target.next and BarNode(nodes, target.next)
    node.prev, node.next = targetId, target.next
    target.next = id
    if nxt then nxt.prev = id end
  else
    local prev = target.prev and BarNode(nodes, target.prev)
    node.next, node.prev = targetId, target.prev
    target.prev = id
    if prev then prev.next = id end
  end
  return true
end
-- Insert a whole chain beside a target (combo attach,
-- Thaxtin live 2026-12-30: IDATA+IGOLD pair would not
-- attach to the main strip -- plain drag of an in-strip
-- piece never evaluated a drop seat, and inserting the
-- grabbed piece alone would tear the pair's order).
-- Side "LEFT" seats the chain before the target,
-- "RIGHT" after it; both chains keep their internal
-- order. The chain must be a whole chain (head prev
-- and tail next nil in the model); a target inside the
-- chain or junk shapes refuse.
-- Copied: BarStripInsert relink shape above, widened
-- from one piece to the chain ends.
function B.BarStripInsertChain(nodes, chain, targetId,
    side)
  if type(chain) ~= "table" or #chain == 0 then
    return false
  end
  if side ~= "LEFT" and side ~= "RIGHT" then
    return false
  end
  local target = BarNode(nodes, targetId)
  if not target then return false end
  local head = BarNode(nodes, chain[1])
  local tail = BarNode(nodes, chain[#chain])
  if not head or not tail then return false end
  for _, id in ipairs(chain) do
    if id == targetId or not BarNode(nodes, id) then
      return false
    end
  end
  if head.prev ~= nil or tail.next ~= nil then
    return false
  end
  if side == "LEFT" then
    local prev = target.prev
      and BarNode(nodes, target.prev)
    head.prev = target.prev
    if prev then prev.next = chain[1] end
    tail.next = targetId
    target.prev = chain[#chain]
  else
    local nxt = target.next
      and BarNode(nodes, target.next)
    tail.next = target.next
    if nxt then nxt.prev = chain[#chain] end
    head.prev = targetId
    target.next = chain[1]
  end
  return true
end
-- Pre-snap: a new bar seats on the end of the strip --
-- right of the last piece of the longest chain standing
-- (registry order alone when every bar is loose). A bar
-- alone in the registry stays loose at its default spot.
function B.BarStripAppendEnd(nodes, id)
  local node = BarNode(nodes, id)
  if not node or #(nodes or {}) < 2 then return false end
  local best = nil
  for _, chain in ipairs(B.BarStripChains(nodes)) do
    local hasSelf = false
    for _, cid in ipairs(chain) do
      if cid == id then hasSelf = true end
    end
    if not hasSelf
      and (not best or #chain > #best) then
      best = chain
    end
  end
  if not best then return false end
  return B.BarStripInsert(nodes, id, best[#best], "RIGHT")
end
-- Drag state machine (no modifier): plain drag on
-- the head (left end) moves the strip as one any
-- distance; plain drag on a follower under the break
-- distance moves the strip, past it breaks the piece
-- loose to rearrange (dragged back under the rejoin
-- distance it rejoins its slot -- springs back); the
-- drop seats it in the slot chosen, or loose. Loose
-- bar moves alone. Thaxtin simpler ruling 2026-12-30
-- replaced the Alt detach route; tooltip names the
-- head handle so the middle-piece break reads as
-- rearrange, not a broken strip drag.
-- Copied: Bazooka Bar.OnDragStart (bar moves whole)
-- vs Plugin.OnDragStart detachPlugin (plugin detaches
-- to rearrange), Bazooka.lua:457/1449/924.
function B.BarDragDecision(distance, broke, inStrip,
    isHead)
  if not inStrip then return "loose" end
  if isHead then return "strip" end
  if type(distance) ~= "number" or distance ~= distance then
    return broke and "break" or "strip"
  end
  if broke then
    return distance <= B.BAR_REJOIN_DIST
      and "rejoin" or "break"
  end
  if distance <= B.BAR_BREAK_DIST then
    return "strip"
  end
  return "break"
end
-- Elected owner (SOP section 28 Option B, Thaxtin
-- 2026-12-30): peer host model without a host addon --
-- Bazooka/Titan have one host frame owning the ordered
-- plugin list and every layout write; here the FIRST
-- bar to register is elected owner and is the sole
-- layout writer, every other bar only registers its
-- entry and requests layout. Election is registry
-- order (load order): deterministic, no negotiation,
-- no heartbeat. Takeover: if the owner entry leaves
-- the registry (addon disabled/removed, frame gone),
-- the next entry in order is owner from that moment;
-- its watcher sees the owner id change and lays out.
-- A hidden owner still owns: management runs on a
-- dedicated frame, never the bar frame itself (a
-- hidden frame's OnUpdate stops). Pure: entries are
-- plain tables, junk in -> nil out.
function B.BarStripOwnerId(entries)
  if type(entries) ~= "table" then return nil end
  local first = entries[1]
  if type(first) ~= "table" then return nil end
  if type(first.id) ~= "string" or first.id == "" then
    return nil
  end
  return first.id
end
function B.BarIsStripOwner(entries, id)
  return id ~= nil and B.BarStripOwnerId(entries) == id
end
-- Drop seat by nearest slot edge (Bazooka Plugin
-- getDropPlace shape, research igrow-full-peer-sweep
-- Bazooka.lua:1665: nearest of each piece's left/right
-- edge-centres to the drop centre decides the slot).
-- Edge-distance scoring alone (BestBarSnap) misses a
-- wide piece dropped overlapping narrow pieces -- both
-- its edges land past the catch -- so rearrange drops
-- read finicky. Gate stays ours: vertical alignment
-- within BAR_SNAP_ALIGN and the rect overlapping or
-- within BAR_SNAP_EDGE horizontally, so a far drop
-- never teleports into the strip.
function B.BarStripDropSeat(rect, others)
  if type(rect) ~= "table" then return nil end
  for i = 1, 4 do
    if type(rect[i]) ~= "number" then return nil end
  end
  local cx = (rect[1] + rect[2]) / 2
  local cy = (rect[3] + rect[4]) / 2
  local bestId, bestSide, bestDist = nil, nil, nil
  for _, other in ipairs(others or {}) do
    local o = other.rect
    if type(o) == "table" and type(o[1]) == "number" then
      local crossV = math.min(math.abs(rect[3] - o[3]),
        math.abs(rect[4] - o[4]))
      local nearX = rect[1] <= o[2] + B.BAR_SNAP_EDGE
        and rect[2] >= o[1] - B.BAR_SNAP_EDGE
      if crossV <= B.BAR_SNAP_ALIGN and nearX then
        local midY = (o[3] + o[4]) / 2
        local ld = (cx - o[1]) ^ 2 + (cy - midY) ^ 2
        local rd = (cx - o[2]) ^ 2 + (cy - midY) ^ 2
        local side, dist = "LEFT", ld
        if rd < ld then side, dist = "RIGHT", rd end
        if bestDist == nil or dist < bestDist then
          bestId, bestSide, bestDist =
            other.id, side, dist
        end
      end
    end
  end
  return bestId, bestSide
end
-- Watcher seat gate: seat ourselves only when the
-- neighbour we remember has newly registered (load
-- order), on first run, or when forced (Snap tick on,
-- init, reset). A deliberate detach -- ours or a
-- peer's -- leaves the neighbour standing and known;
-- reseating then is the strip reforming under the
-- player's hand, and every desk copy doing it is the
-- mechanism war that tore the strip live. Titan/
-- Bazooka never reseat: one host owns the bar and a
-- detached plugin stays detached until dropped back.
function B.BarSeatGate(wantPrev, wantNext, known,
    present, force)
  if force then return true end
  known = type(known) == "table" and known or {}
  present = type(present) == "table" and present or {}
  if wantPrev or wantNext then
    local w = wantPrev or wantNext
    return present[w] == true and not known[w]
  end
  for id in pairs(present) do
    if not known[id] then return true end
  end
  return false
end
-- Pending saved claim: a remembered neighbour that
-- cannot seat yet -- absent from the registry (addon
-- off / not yet registered) or standing with its Snap
-- tick off. A passive save (peer SaveAll on its drop,
-- scale slider, append-end SaveChain) while the claim
-- is pending must preserve it: SaveOwn reading live
-- links alone saw loose, wiped prev/next/slot and
-- saved the stale PlaceOwn spot, so the strip place
-- was lost for good when the neighbour returned
-- (placement audit 2026-12-30, reload orders simulated
-- head/follower/loose x neighbour early/late/absent).
-- Deliberate loose drops clear the claim explicitly in
-- DragStop, so preservation never resurrects a piece
-- the player placed loose on purpose.
-- Copied: none -- new, peer-checked IMOB/IGOLD SaveOwn
-- (follower point fixed there; claim wipe still in
-- every copy: IDATA/ITIME/IOPEN/IGROW/IMOB/IGOLD).
function B.BarPendingClaim(wantPrev, wantNext, present,
    snapOn)
  present = type(present) == "table" and present or {}
  snapOn = type(snapOn) == "table" and snapOn or {}
  local function pending(want)
    if type(want) ~= "string" or want == "" then
      return nil
    end
    if not present[want] or snapOn[want] == false then
      return want
    end
    return nil
  end
  return pending(wantPrev), pending(wantNext)
end
-- Physical point save decision: loose/head saves its
-- UIParent spot; a follower anchored to its prev by
-- layout saves its physical spot too (IMOB Bar.lua
-- SaveOwn / IGOLD identical: arrangement alone reseats
-- only while the neighbour stands -- peer off/late on
-- reload dropped the follower at its stale pre-strip
-- point). A pending claim standing at the stale
-- PlaceOwn spot (UIParent anchor, not yet seated)
-- saves nothing: overwriting the follower's physical
-- point with the stale spot is the placement loss.
function B.BarSavePointDecision(loose, ownPrev,
    relIsPeer, pending)
  if relIsPeer then return true end
  if pending then return false end
  return loose == true or ownPrev == nil
end
-- Watcher gate with snap flips: known ids stay known
-- (deliberate detach never reseats), except a
-- neighbour whose Snap tick flipped off -> on since
-- the last tick -- its return is a new registration
-- for seat purposes, or a pending claim behind a
-- snap-off neighbour never seats when it comes back.
-- Returns a fresh known set; peer seat callbacks read
-- it as the plain known set (protocol-compatible).
function B.BarWatcherGate(known, wasSnap, nowSnap)
  known = type(known) == "table" and known or {}
  wasSnap = type(wasSnap) == "table" and wasSnap or {}
  nowSnap = type(nowSnap) == "table" and nowSnap or {}
  local gate = {}
  for id in pairs(known) do gate[id] = true end
  for id, on in pairs(nowSnap) do
    if on and wasSnap[id] == false then
      gate[id] = nil
    end
  end
  return gate
end
-- Saved head/loose point: only a UIParent-relative
-- anchor may be stored raw. A head anchored to a peer
-- (LEFT to prev RIGHT, 0/0 -- layout inherit or a
-- relinked head) stored raw replays against UIParent
-- on reload and the bar jumps to the screen edge,
-- tearing the strip (desk simulation 2026-12-30).
-- Peer-anchored heads save their physical spot as
-- TOPLEFT against UIParent BOTTOMLEFT instead.
-- Copied: none -- new, peer-checked Bazooka
-- detachPlugin (host owns list + neighbours atomically;
-- our per-addon claims need the same atomic save).
function B.BarSavedPoint(point, relIsUIParent, relPoint,
    x, y, left, top, scale)
  if relIsUIParent and type(point) == "string"
    and type(relPoint) == "string"
    and type(x) == "number" and x == x
    and type(y) == "number" and y == y then
    return point, relPoint, x, y
  end
  if type(left) == "number" and left == left
    and type(top) == "number" and top == top then
    if type(scale) ~= "number" or scale <= 0 then
      scale = 1
    end
    return "TOPLEFT", "BOTTOMLEFT",
      left / scale, top / scale
  end
  return nil
end



local barFrame, barEntry = nil, nil
local pendingLayout = false
local drag = nil

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
    and true or false
end

-- One registry list under both names, whichever a peer
-- created first; never two lists.
local function Registry()
  local reg = _G.IdealBarStrip or _G.IdealBarRegistry
  if type(reg) ~= "table" then reg = {} end
  _G.IdealBarStrip = reg
  _G.IdealBarRegistry = reg
  -- Peer shape audit (2026-12-30): shipped IDLE/ITIME
  -- entries are { id =, frame = }; a peer entry without
  -- id (name/key only, or bare frame) crashed the watcher
  -- signature concat at Bar.lua:692. Normalize in place:
  -- derive id from name/key/frame name, drop entries with
  -- no frame to drive. Never trust shared-table shape.
  for i = #reg, 1, -1 do
    local e = reg[i]
    if type(e) ~= "table" or not e.frame then
      table.remove(reg, i)
    elseif type(e.id) ~= "string" or e.id == "" then
      local nm = e.name or e.key
        or (e.frame.GetName and e.frame:GetName())
      e.id = (type(nm) == "string" and nm ~= ""
        and nm) or ("BAR" .. i)
    end
  end
  -- One entry per id, newest wins: a peer that
  -- re-registers without removing its stale entry
  -- leaves two frames claiming one slot, and every
  -- chain derivation after that is guesswork.
  local seenId = {}
  for i = #reg, 1, -1 do
    if seenId[reg[i].id] then
      table.remove(reg, i)
    else
      seenId[reg[i].id] = true
    end
  end
  return reg
end
B.BarRegistry = Registry

local function EntryById(reg, id)
  for _, e in ipairs(reg) do
    if e.id == id then return e end
  end
  return nil
end
local function EntryShown(e)
  if type(e.shown) == "function" then
    local ok, v = pcall(e.shown, e)
    if ok then return v ~= false end
  end
  return e.frame and e.frame:IsShown() and true or false
end
-- Snap tick on a peer entry: function on IDATA/IDLE/
-- IMOB/IOPEN entries, BOOLEAN on shipped bars (SOP
-- section 28 registry protocol -- never call it as a
-- function). Guard every shape; unknown means on.
local function EntrySnapOn(e)
  if e.snap == false then return false end
  if type(e.snap) == "function" then
    local ok, v = pcall(e.snap, e)
    if ok then return v ~= false end
  end
  return true
end

-- Derive chain nodes from the peer stripAnchor shape:
-- frame.stripAnchor = entry (or frame) this bar sits
-- right of, stripSide "RIGHT" (LEFT = sits left of it).
-- Copied: IDLE AnchorToStrip stripAnchor/stripSide
-- write shape; ITIME Surfaces.lua dependent scan
-- accepting stripAnchor as entry or frame.
local function AnchorId(reg, e)
  local f = e.frame
  local a = f and f.stripAnchor
  if type(a) ~= "table" or a == e or a == f then
    return nil
  end
  if a.id and a.id ~= e.id and EntryById(reg, a.id) then
    return a.id
  end
  for _, o in ipairs(reg) do
    if o.frame == a and o.id ~= e.id then return o.id end
  end
  return nil
end
local ownPrev, ownNext = nil, nil
local function Nodes(reg)
  local nodes, byId = {}, {}
  for i, e in ipairs(reg) do
    local n = { id = e.id, shown = EntryShown(e),
      index = i }
    -- Physical left, for healing conflicted claims
    -- into the order the player actually sees.
    if e.frame and e.frame.GetLeft then
      local ok, l = pcall(e.frame.GetLeft, e.frame)
      if ok and type(l) == "number" then
        local k = 1
        if e.frame.GetEffectiveScale and UIParent
            and UIParent.GetEffectiveScale then
          local okS, es = pcall(
            e.frame.GetEffectiveScale, e.frame)
          local us = UIParent:GetEffectiveScale()
          if okS and type(es) == "number"
              and type(us) == "number" and us > 0 then
            k = es / us
          end
        end
        n.left = l * k
      end
    end
    nodes[#nodes + 1] = n
    byId[e.id] = n
  end
  for _, e in ipairs(reg) do
    local aid = AnchorId(reg, e)
    if aid and byId[aid] then
      if e.frame.stripSide == "LEFT" then
        byId[e.id].next = aid
        if byId[aid].prev == nil then
          byId[aid].prev = e.id
        end
      else
        byId[e.id].prev = aid
        if byId[aid].next == nil then
          byId[aid].next = e.id
        end
      end
    end
  end
  -- Heal duplicate/contradicting/cycling claims into
  -- one chain in on-screen order; a consistent chain
  -- passes through untouched.
  B.BarStripCanonicalize(nodes)
  -- Snap off = never grabs or is grabbed (SOP section
  -- 28): a snap-off piece still claiming (or claimed
  -- by) a slot leaves the chain model here, its
  -- neighbours linking across it, so no layout or
  -- strip drag can carry it. ApplyNodes then writes
  -- its stripAnchor away for real.
  for _, e in ipairs(reg) do
    if not EntrySnapOn(e) and byId[e.id] then
      B.BarStripDetach(nodes, e.id)
    end
  end
  return nodes
end
-- Write nodes back ONLY as stripAnchor/stripSide and
-- scrub any prev/next a peer (or older IDATA) left on
-- shared entries, so no peer misreads them.
local function ApplyNodes(reg, nodes)
  for _, n in ipairs(nodes) do
    local e = EntryById(reg, n.id)
    if e then
      e.prev, e.next = nil, nil
      if e.frame then
        local prev = n.prev and EntryById(reg, n.prev)
        e.frame.stripAnchor = prev or nil
        e.frame.stripSide = prev and "RIGHT" or nil
      end
      if n.id == "IOPEN" then
        ownPrev, ownNext = n.prev, n.next
      end
    end
  end
end
local function RefreshOwnLinks(reg)
  for _, n in ipairs(Nodes(reg)) do
    if n.id == "IOPEN" then
      ownPrev, ownNext = n.prev, n.next
    end
  end
  return ownPrev, ownNext
end
local function ChainOf(reg, id)
  local nodes = Nodes(reg)
  for _, chain in ipairs(B.BarStripChains(nodes)) do
    for _, cid in ipairs(chain) do
      if cid == id then return chain, nodes end
    end
  end
  return { id }, nodes
end

local function SaveEntry(e)
  if type(e.save) == "function" then pcall(e.save, e) end
end
local function SaveChain(reg, chain)
  for _, id in ipairs(chain or {}) do
    local e = EntryById(reg, id)
    if e then SaveEntry(e) end
  end
end
-- Atomic arrangement save (Bazooka detachPlugin shape:
-- host removes from its list and relinks neighbours in
-- one call). Our arrangement lives as per-addon saved
-- neighbour claims; saving only the dragged piece left
-- neighbours claiming it, and forced seat at init
-- resurrected the old chain on reload -- strip reforms
-- at the loose piece, or jumps (simulation 2026-12-30).
-- Deliberate player actions only (drop, Snap tick,
-- reset): at init a pending peer's claim must not be
-- cleared before its neighbour registers.
local function SaveAll(reg)
  for _, e in ipairs(reg or {}) do SaveEntry(e) end
  -- Own entry may carry no save callback peer-side;
  -- ours does, but never rely on registry shape.
  if barEntry and EntryById(reg, "IOPEN") == nil then
    SaveEntry(barEntry)
  end
end

-- Frame position helpers in UIParent coordinates.
local function FrameLeftTop(f)
  local l, t = f:GetLeft(), f:GetTop()
  if not l or not t then return nil end
  local k = f:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  return l * k, t * k
end
local function PlaceAt(f, left, top)
  local scale = f:GetScale() or 1
  if scale <= 0 then scale = 1 end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
    left / scale, top / scale)
end
-- Seat our bar flush against a target's left edge,
-- tops aligned. A RIGHT seat gets this free from
-- LayoutStrip anchoring; a LEFT-of-head seat makes
-- our bar the head, and the head keeps its spot -- so
-- without this the dropped gap (up to the 24 catch)
-- and vertical offset (up to the 48 align) stayed in
-- the strip for good. Left snap read hard/broken
-- live while right snap seated flush (2026-12-30).
local function PlaceFlushLeftOf(targetEntry, tl, tt)
  if not barFrame or not targetEntry
      or not targetEntry.frame then
    return
  end
  if not tl then
    tl, tt = FrameLeftTop(targetEntry.frame)
  end
  if not tl then return end
  local k = barFrame:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  PlaceAt(barFrame, tl - barFrame:GetWidth() * k, tt)
end
-- Would anchoring to `frame` cycle? Walk actual
-- GetPoint relatives (peer may anchor opposite our
-- registry chain: IGROW dependent on IDATA while chain
-- IGROW->IDATA, Bar.lua:208 live). Copied: ITIME
-- Surfaces.lua ChainsToUs cycle-walk shape.
local function DependsOn(frame, target)
  -- Every anchor point, not just point 1: a cycle
  -- through a second point errors SetPoint exactly
  -- the same and aborts the layout mid-chain.
  local seen, stack = {}, { frame }
  while #stack > 0 do
    local cur = table.remove(stack)
    if cur == target then return true end
    if cur and cur ~= UIParent and not seen[cur] then
      seen[cur] = true
      local n = 1
      if cur.GetNumPoints then
        local ok, v = pcall(cur.GetNumPoints, cur)
        if ok and type(v) == "number" and v > 0 then
          n = v
        end
      end
      for i = 1, n do
        local _, rel = cur:GetPoint(i)
        if rel then stack[#stack + 1] = rel end
      end
    end
  end
  return false
end
local function PinIfCycle(anchorFrame, frame)
  if anchorFrame and frame
      and DependsOn(anchorFrame, frame) then
    local l, t = FrameLeftTop(anchorFrame)
    if l then
      PlaceAt(anchorFrame, l, t)
      return true
    end
  end
  return false
end
-- Pin a chain's first visible piece at its current
-- spot when its physical anchor is stale: anchored to
-- a peer that is no longer its prev (head piece
-- dragged loose / snap off -- the follower kept its LEFT-to-
-- head anchor and followed the head wherever it went,
-- combo could not separate, Thaxtin live 2026-12-30;
-- IGOLD follower-detach worked because the head
-- springs/pins, head-detach had no pin). LayoutStrip
-- never anchors a chain head, so without this pin the
-- stale anchor survives every layout. The hidden-head
-- inherit anchor (first visible LEFT to the hidden
-- head) is live, not stale: strip drag moves the head
-- and the follower must follow. Acting-bar detach
-- paths call this too, so separation holds even when
-- a peer owner copy lacks the pin.
-- Copied: PinIfCycle/PlaceAt pin shape above.
local function PinStaleChainHeads(reg, nodes)
  for _, chain in ipairs(B.BarStripChains(nodes)) do
    local visible = B.BarStripVisible(nodes, chain)
    local first = visible[1]
      and EntryById(reg, visible[1])
    if first and first.frame
        and first.frame.GetPoint then
      local _, rel = first.frame:GetPoint(1)
      local head = EntryById(reg, chain[1])
      local inherit = first.id ~= chain[1] and head
        and rel == head.frame
      if rel and rel ~= UIParent and not inherit then
        local l, t = FrameLeftTop(first.frame)
        if l then PlaceAt(first.frame, l, t) end
      end
    end
  end
end
-- Layering (SOP section 28): HIGH strata on every bar
-- in the registry, frame level by strip order -- head
-- lowest (BAR_BASE_LEVEL), each follower +1, hidden
-- pieces keep their order slot. The dragged bar raises
-- above the whole strip while dragging; layout during
-- the drag re-applies the raise, drop restores order.
-- A peer bar mid-drag (frame.dragging, the IDLE/IMOB
-- shape) keeps its raise through our layout too.
-- Copied: IMOB Bar.lua ApplyBarLayering (family copy
-- of this construction, layering aligned first there).
local function ApplyBarLayering(reg, nodes)
  reg = reg or Registry()
  nodes = nodes or Nodes(reg)
  for _, chain in ipairs(B.BarStripChains(nodes)) do
    for i, id in ipairs(chain) do
      local e = EntryById(reg, id)
      if e and e.frame then
        if e.frame.SetFrameStrata then
          pcall(e.frame.SetFrameStrata, e.frame, "HIGH")
        end
        if e.frame.SetFrameLevel then
          local level = B.BAR_BASE_LEVEL + i - 1
          if (drag and barFrame and e.frame == barFrame)
              or e.frame.dragging then
            level = B.BAR_BASE_LEVEL + B.BAR_DRAG_RAISE
          end
          pcall(e.frame.SetFrameLevel, e.frame, level)
        end
      end
    end
  end
end
B.ApplyBarLayering = ApplyBarLayering

-- Lay every chain out flush: head keeps its spot, each
-- visible follower anchors LEFT to the previous visible
-- bar's RIGHT (flush seam, no gap). Hidden pieces keep
-- their chain slot; the visible list closes the gap.
-- A hidden head's spot is inherited by the first visible
-- piece so the strip does not jump. Combat defers.
-- OWNER ONLY: non-owner copies delegate, never write.
local function LayoutStrip()
  local reg = Registry()
  if not B.BarIsStripOwner(reg, "IOPEN") then
    -- Not the elected owner: never write layout here.
    local ownerId = B.BarStripOwnerId(reg)
    local owner = ownerId and EntryById(reg, ownerId)
    if owner and type(owner.layout) == "function" then
      pcall(owner.layout)
    end
    return
  end
  local nodes = Nodes(reg)
  ApplyBarLayering(reg, nodes)
  if InCombat() then pendingLayout = true return end
  pendingLayout = false
  -- Write the healed chain back before laying out, so
  -- every peer reads the same stripAnchor links this
  -- layout anchors by (a conflicted claim left in a
  -- peer frame re-orphans its piece on the next read).
  ApplyNodes(reg, nodes)
  PinStaleChainHeads(reg, nodes)
  -- Two passes at most: pinning a cycle breaks the
  -- pinned frame's own anchor to its prev, and that
  -- prev was already laid out this pass -- without a
  -- second pass the pinned piece stays torn off the
  -- strip (its stripAnchor never changed, so the
  -- watcher signature never re-runs layout).
  for _ = 1, 2 do
    local pinned = false
    for _, chain in ipairs(B.BarStripChains(nodes)) do
      local visible = B.BarStripVisible(nodes, chain)
      local prevVisible = nil
      for _, id in ipairs(visible) do
        local e = EntryById(reg, id)
        if e and e.frame then
          if prevVisible and prevVisible.frame ~= e.frame then
            if PinIfCycle(prevVisible.frame, e.frame) then
              pinned = true
            end
            e.frame:ClearAllPoints()
            e.frame:SetPoint("LEFT", prevVisible.frame,
              "RIGHT", 0, 0)
          elseif id ~= chain[1] then
            local head = EntryById(reg, chain[1])
            if head and head.frame and head.frame ~= e.frame then
              if PinIfCycle(head.frame, e.frame) then
                pinned = true
              end
              e.frame:ClearAllPoints()
              e.frame:SetPoint("LEFT", head.frame, "LEFT", 0, 0)
            end
          end
          prevVisible = e
        end
      end
    end
    if not pinned then break end
  end
end
-- Sole layout writer enforcement (Option B): a layout
-- call from a non-owner copy delegates to the elected
-- owner's entry.layout and writes nothing itself; a
-- legacy owner without a layout callback lays out
-- from its own watcher on the signature change.
local function OwnerEntry(reg)
  reg = reg or Registry()
  local id = B.BarStripOwnerId(reg)
  return id and EntryById(reg, id) or nil
end
local function IsOwner(reg)
  return B.BarIsStripOwner(reg or Registry(), "IOPEN")
end
local function RequestLayout()
  local reg = Registry()
  if IsOwner(reg) then
    LayoutStrip()
    return
  end
  local owner = OwnerEntry(reg)
  if owner and type(owner.layout) == "function" then
    pcall(owner.layout)
  end
  -- Legacy owner: its watcher owns layout; defer.
end
B.LayoutBarStrip = RequestLayout
B.BarStripOwner = function()
  local owner = OwnerEntry()
  return owner and owner.id or nil
end

-- Scale the whole strip together (loose bar alone):
-- every chain piece takes the scale, callbacks persist
-- it in each addon's own SavedVariables.
local function ApplyStripScale(entry, scale)
  scale = B.ClampBarScale(scale)
  local reg = Registry()
  local chain = ChainOf(reg, entry.id)
  for _, id in ipairs(chain) do
    local e = EntryById(reg, id)
    if e and e.frame then
      if type(e.setScale) == "function" then
        pcall(e.setScale, e, scale)
      else
        e.frame:SetScale(scale)
      end
    end
  end
  if not InCombat() then RequestLayout() end
  return scale
end

-- Our own persistence: arrangement + position + scale,
-- across reload. Position saves for a follower too,
-- and a pending saved claim (neighbour absent or
-- snap-off, not yet seated) survives a passive save --
-- see Logic.lua BarPendingClaim / BarSavePointDecision
-- (placement audit 2026-12-30: peer SaveAll while
-- IDATA waited on a late/off neighbour wiped the claim
-- and saved the stale spot; follower point copied
-- IMOB Bar.lua SaveOwn, IGOLD identical).
local function SaveOwn()
  if not barEntry then return end
  local reg = Registry()
  RefreshOwnLinks(reg)
  local db = DB()
  local present, snapOn = {}, {}
  for _, e in ipairs(reg) do
    present[e.id] = true
    snapOn[e.id] = EntrySnapOn(e)
  end
  local pendPrev, pendNext = B.BarPendingClaim(
    db.barPrev, db.barNext, present, snapOn)
  if ownPrev then pendPrev = nil end
  if ownNext then pendNext = nil end
  db.barPrev = ownPrev or pendPrev
  db.barNext = ownNext or pendNext
  db.barLoose = db.barPrev == nil
    and db.barNext == nil
  if db.barPrev or db.barNext then
    db.barSlotPrev, db.barSlotNext =
      db.barPrev, db.barNext
  elseif db.barSnap ~= false then
    -- Deliberately loose with snap on: no old spot to
    -- return to. Snap off keeps the remembered slot.
    db.barSlotPrev, db.barSlotNext = nil, nil
  end
  db.barArranged = true
  db.barScale = B.ClampBarScale(barFrame:GetScale())
  local point, rel, relPoint, x, y =
    barFrame:GetPoint(1)
  if B.BarSavePointDecision(db.barLoose, ownPrev,
      rel ~= nil and rel ~= UIParent,
      pendPrev ~= nil or pendNext ~= nil) then
    local left, top = FrameLeftTop(barFrame)
    local p, rp, px, py = B.BarSavedPoint(point,
      rel == UIParent, relPoint,
      B.Readable(x) and x or nil,
      B.Readable(y) and y or nil,
      left, top, barFrame:GetScale())
    if p then
      db.barPoint, db.barRelPoint = p, rp
      db.barX, db.barY = px, py
    end
  end
end

local function RefreshBarText()
  if not barFrame then return end
  local db = DB()
  local found = ScanBags()
  local parts = {}
  if #found.disenchant>0 then parts[#parts+1]="DE "..#found.disenchant end
  if #found.lockboxes>0 then parts[#parts+1]="Boxes "..#found.lockboxes end
  if #found.scrolls>0 then parts[#parts+1]="Scrolls "..#found.scrolls end
  local text = (db.barShowLabel~=false and "IOPEN" or "") .. (#parts>0 and "  "..table.concat(parts," \194\183 ") or "  clear")
  if IOPEN.IsTestBuild() then text="|cffff0000T|r "..text end
  if barFrame.readout:GetText() ~= text then barFrame.readout:SetText(text) end
  if barFrame.icon then
    if db.barShowIcon==false then barFrame.icon:Hide() else barFrame.icon:Show() end
    barFrame.readout:ClearAllPoints()
    if db.barShowIcon==false then barFrame.readout:SetPoint("LEFT",barFrame,"LEFT",6,0)
    else barFrame.readout:SetPoint("LEFT",barFrame.icon,"RIGHT",5,0) end
  end
  if db.barShowColored==false then barFrame.readout:SetTextColor(1,1,1)
  else barFrame.readout:SetTextColor(0.92,0.90,0.84) end
  local w=nil; local ok,sw=pcall(function() return barFrame.readout:GetStringWidth() end)
  if ok and type(sw)=="number" then w=B.BarWidth(sw, db.barShowIcon) end
  if w and math.abs((barFrame:GetWidth() or 0)-w)>0.5 then barFrame:SetWidth(w); if LayoutStrip then LayoutStrip() end end
end
function B.RefreshBar() RefreshBarText() end
IOPEN.RefreshBar = B.RefreshBar

function B.ApplyBarVisibility()
  if not barFrame then return end
  if DB().barShow == false then
    barFrame:Hide()
  else
    barFrame:Show()
    RefreshBarText()
  end
  RequestLayout()
end

local function CursorUI()
  local cx, cy = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  return cx / s, cy / s
end
local function FrameRect(f)
  local l, b, w, h = f:GetRect()
  if not l then return nil end
  local k = f:GetEffectiveScale()
    / UIParent:GetEffectiveScale()
  return { l * k, (l + w) * k, b * k, (b + h) * k }
end

-- Drag: plain left drag, no modifier (Thaxtin
-- simpler ruling 2026-12-30, Alt route dropped),
-- clicks preserved by the drag-moved guard (IDLE
-- shape). The head (left end) is the strip handle:
-- plain drag moves the strip as one any distance.
-- Plain drag on a follower under the break distance
-- moves the strip; past it the piece breaks loose
-- and follows the cursor, the strip springs back to
-- its seat with the gap closed; dragged back under
-- the rejoin distance it rejoins its slot. On drop a
-- loose/broken piece snaps flush into the slot
-- chosen (rearrange) or stays loose where dropped.
-- Tooltip names both gestures so a middle-piece
-- break reads as rearrange, not a broken strip drag.
-- Copied: Bazooka bar-vs-plugin drag split
-- (Bar.OnDragStart moves bar whole, Plugin.OnDragStart
-- detachPlugin rearranges, Bazooka.lua:457/1449/924).
local function DragStart(self)
  if InCombat() then return end
  -- Lock bar tick (SOP section 28 Option B): locked
  -- bar cannot be dragged or broken loose. Clicks and
  -- menus still work (dragMoved never sets); a plain
  -- drag on another piece still carries the whole
  -- strip, lock is per-piece against its own
  -- drag/break only.
  if DB().barLocked == true then return end
  local reg = Registry()
  RefreshOwnLinks(reg)
  local chain = ChainOf(reg, "IOPEN")
  local cx, cy = CursorUI()
  local left, top = FrameLeftTop(self)
  local head = EntryById(reg, chain[1])
  local headLeft, headTop = nil, nil
  if head and head.frame then
    headLeft, headTop = FrameLeftTop(head.frame)
  end
  drag = {
    cx = cx, cy = cy, left = left, top = top,
    headLeft = headLeft, headTop = headTop,
    chain = chain, inStrip = #chain > 1
      and DB().barSnap ~= false,
    -- Head grab carries the strip whole; follower
    -- grab breaks loose past the break distance.
    isHead = chain[1] == "IOPEN",
    prev = ownPrev, next = ownNext,
    broke = false, moved = false,
  }
  self.dragging = true
  -- Dragged bar raises above the strip (SOP section
  -- 28): owner layout applies layering (frame.dragging
  -- raise), requested, never written here if not owner.
  RequestLayout()
end
local function DragUpdate(self)
  if not drag or not self.dragging then return end
  if InCombat() then return end
  local cx, cy = CursorUI()
  local dx, dy = cx - drag.cx, cy - drag.cy
  local dist = math.sqrt(dx * dx + dy * dy)
  if dist > 2 then drag.moved = true end
  local decision = B.BarDragDecision(dist, drag.broke,
    drag.inStrip, drag.isHead)
  local reg = Registry()
  if decision == "strip" then
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft then
      PlaceAt(head.frame, drag.headLeft + dx,
        drag.headTop + dy)
      RequestLayout()
    end
  elseif decision == "break" and not drag.broke then
    drag.broke = true
    -- Remaining strip springs back to its pre-drag seat:
    -- restore the head to where the drag started (the
    -- strip had followed the cursor under the break
    -- distance), detach, gap closes in LayoutStrip.
    local nodes = Nodes(reg)
    B.BarStripDetach(nodes, "IOPEN")
    ApplyNodes(reg, nodes)
    -- Head-detach pin: remaining piece was anchored to
    -- us; pin it where it stands or it follows us.
    PinStaleChainHeads(reg, nodes)
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft
        and drag.chain[1] ~= "IOPEN" then
      PlaceAt(head.frame, drag.headLeft, drag.headTop)
    end
    RequestLayout()
    PlaceAt(self, drag.left + dx, drag.top + dy)
  elseif decision == "rejoin" then
    drag.broke = false
    local nodes = Nodes(reg)
    if drag.prev then
      B.BarStripInsert(nodes, "IOPEN", drag.prev, "RIGHT")
    elseif drag.next then
      B.BarStripInsert(nodes, "IOPEN", drag.next, "LEFT")
    end
    ApplyNodes(reg, nodes)
    local head = EntryById(reg, drag.chain[1])
    if head and head.frame and drag.headLeft then
      PlaceAt(head.frame, drag.headLeft + dx,
        drag.headTop + dy)
    end
    RequestLayout()
  else -- loose / broken piece follows the cursor
    PlaceAt(self, drag.left + dx, drag.top + dy)
  end
end
local function DragStop(self)
  if not drag then return end
  local wasDrag, broke = drag, drag.broke
  drag = nil
  self.dragging = false
  self.dragMoved = wasDrag.moved
  local reg = Registry()
  if InCombat() then
    -- Combat started mid-drag: arrangement/move locked,
    -- restore the seat and chain as they were.
    local nodes = Nodes(reg)
    B.BarStripDetach(nodes, "IOPEN")
    if wasDrag.prev then
      B.BarStripInsert(nodes, "IOPEN", wasDrag.prev, "RIGHT")
    elseif wasDrag.next then
      B.BarStripInsert(nodes, "IOPEN", wasDrag.next, "LEFT")
    end
    ApplyNodes(reg, nodes)
    local head = EntryById(reg, wasDrag.chain[1])
    if head and head.frame and wasDrag.headLeft
      and wasDrag.chain[1] ~= "IOPEN" then
      PlaceAt(head.frame, wasDrag.headLeft, wasDrag.headTop)
    elseif wasDrag.left then
      PlaceAt(self, wasDrag.left, wasDrag.top)
    end
    pendingLayout = true
    RequestLayout() -- raise ends with the drag
    return
  end
  if wasDrag.inStrip and not broke then
    -- Combo attach (Thaxtin live 2026-12-30): a plain
    -- drag moves the strip as one, but dropping the
    -- whole combo flush against another strip must
    -- attach it -- this branch used to save and return
    -- without ever evaluating a seat, so a pair could
    -- neither attach to the main strip nor separate
    -- by its head. Seat reads the combo ends: tail
    -- against a target's left, head against a target's
    -- right; the chain inserts whole, order kept.
    -- Head drag only: a follower nudge under the
    -- break distance springs back, never merges.
    if wasDrag.isHead
        and DB().barSnap ~= false then
      local chain, nodes0 = ChainOf(reg, "IOPEN")
      local inChain = {}
      for _, id in ipairs(chain) do inChain[id] = true end
      local others = {}
      for _, e in ipairs(reg) do
        if not inChain[e.id] and EntryShown(e)
          and e.frame and EntrySnapOn(e) then
          local r = FrameRect(e.frame)
          if r then
            others[#others + 1] = { id = e.id, rect = r }
          end
        end
      end
      local visible = B.BarStripVisible(nodes0, chain)
      local headE = visible[1]
        and EntryById(reg, visible[1])
      local tailE = visible[#visible]
        and EntryById(reg, visible[#visible])
      local targetId, side = nil, nil
      if tailE and tailE.frame then
        local id, s = B.BarStripDropSeat(
          FrameRect(tailE.frame), others)
        if id and s == "LEFT" then
          targetId, side = id, s
        end
      end
      if not targetId and headE and headE.frame then
        local id, s = B.BarStripDropSeat(
          FrameRect(headE.frame), others)
        if id and s == "RIGHT" then
          targetId, side = id, s
        end
      end
      if targetId then
        local targetEntry = EntryById(reg, targetId)
        -- Pre-reads before insert/scale/layout move
        -- the target (ITIME DragStop shape, left-seat
        -- lesson): flush seat and scale adopt both
        -- read the standing strip, not the moved one.
        local targetLeft, targetTop = nil, nil
        if targetEntry and targetEntry.frame then
          targetLeft, targetTop =
            FrameLeftTop(targetEntry.frame)
        end
        local tChain = ChainOf(reg, targetId)
        local tHead = EntryById(reg, tChain[1])
        local targetScale = tHead and tHead.frame
          and tHead.frame:GetScale() or nil
        local nodes = Nodes(reg)
        if B.BarStripInsertChain(nodes, chain,
            targetId, side) then
          ApplyNodes(reg, nodes)
          if targetScale then
            ApplyStripScale(barEntry, targetScale)
          end
          if side == "LEFT" and targetLeft then
            -- Combo becomes the head end: layout keeps
            -- the head's spot, so seat it flush --
            -- target left minus the combo's visible
            -- width at the adopted scale.
            local width = 0
            for _, id in ipairs(visible) do
              local e = EntryById(reg, id)
              if e and e.frame then
                width = width + e.frame:GetWidth()
                  * e.frame:GetEffectiveScale()
                  / UIParent:GetEffectiveScale()
              end
            end
            local chainHead = EntryById(reg, chain[1])
            if chainHead and chainHead.frame then
              PlaceAt(chainHead.frame,
                targetLeft - width, targetTop)
            end
          end
          RequestLayout()
          SaveAll(reg)
          return
        end
      end
    end
    -- Strip moved as one: every piece saves its part.
    RequestLayout()
    SaveAll(reg)
    return
  end
  -- Loose or broken piece dropped: snap flush to the
  -- nearest strip side in catch range, else stay loose.
  local rect = FrameRect(self)
  local others = {}
  for _, e in ipairs(reg) do
    if e.id ~= "IOPEN" and EntryShown(e) and e.frame
      and EntrySnapOn(e) then
      local r = FrameRect(e.frame)
      if r then others[#others + 1] = { id = e.id, rect = r } end
    end
  end
  local targetId, side = nil, nil
  if rect and DB().barSnap ~= false then
    targetId, side = B.BarStripDropSeat(rect, others)
  end
  local nodes = Nodes(reg)
  local targetEntry = targetId
    and EntryById(reg, targetId) or nil
  -- Joining a strip adopts its scale (whole strip one
  -- scale): read the target's scale BEFORE inserting,
  -- because a LEFT seat makes our bar the head and
  -- head-scale-as-truth would then push our scale
  -- onto the strip instead of adopting theirs.
  local targetScale = targetEntry and targetEntry.frame
    and targetEntry.frame:GetScale() or nil
  -- Same pre-read for the flush seat (ITIME Surfaces.lua
  -- DragStop, desk catch 2026-12-30): ApplyStripScale
  -- below lays the strip out, anchoring the target
  -- flush to our dropped spot; flushing against the
  -- target AFTER that reads its moved edge and puts us
  -- back exactly where we dropped -- gap and vertical
  -- offset intact, strip shifted to the piece instead
  -- of the piece snapping to the strip. A RIGHT seat
  -- never showed it: layout anchors us flush to the
  -- unmoved target. Left attach read broken live
  -- while right attach worked (Thaxtin 2026-12-30).
  local targetLeft, targetTop = nil, nil
  if targetEntry and targetEntry.frame then
    targetLeft, targetTop =
      FrameLeftTop(targetEntry.frame)
  end
  if targetId and B.BarStripInsert(nodes, "IOPEN",
      targetId, side) then
    ApplyNodes(reg, nodes)
    local chain = ChainOf(reg, "IOPEN")
    if targetScale then
      ApplyStripScale(barEntry, targetScale)
    end
    if side == "LEFT" then
      PlaceFlushLeftOf(targetEntry,
        targetLeft, targetTop)
    end
    RequestLayout()
  else
    B.BarStripDetach(nodes, "IOPEN")
    ApplyNodes(reg, nodes)
    PinStaleChainHeads(reg, nodes)
    RequestLayout()
    -- Deliberate loose drop clears any pending saved
    -- claim explicitly (snap on): SaveOwn preserves a
    -- claim whose neighbour is absent/snap-off against
    -- passive saves, and a piece the player just placed
    -- loose must not reseat when that neighbour returns.
    -- Snap off keeps the remembered slot for snap-on.
    if DB().barSnap ~= false then
      local db = DB()
      db.barPrev, db.barNext = nil, nil
      db.barSlotPrev, db.barSlotNext = nil, nil
    end
  end
  -- Atomic: neighbours' saved claims update with ours,
  -- or reload resurrects the pre-drop chain.
  SaveAll(reg)
end

-- First placement: saved spot, else default top centre
-- below a Titan top bar (IDLE default); arrangement
-- restore / pre-snap then decides the final seat.
local function PlaceOwn()
  local db = DB()
  barFrame:ClearAllPoints()
  if db.barPoint and db.barX then
    barFrame:SetPoint(db.barPoint, UIParent,
      db.barRelPoint, db.barX, db.barY)
  else
    barFrame:SetPoint("TOP", UIParent, "TOP", 0, -28)
  end
end

-- Seat ourselves from saved arrangement, or pre-snap
-- onto the strip end on first run. Neighbours not yet
-- registered (load order) are picked up by the watcher.
-- `gate` is true (forced: init, Snap tick on, reset)
-- or the watcher's known-id set: the watcher seats us
-- only when our remembered neighbour newly registers.
-- Ungated, every signature change reseated a piece a
-- peer had just deliberately detached -- the strip
-- reformed under the player's hand within a watcher
-- tick, and seven desk copies doing it tore the strip
-- apart live (mechanism audit 2026-12-30).
local function SeatOwn(gate)
  RefreshOwnLinks(Registry())
  if ownPrev and ownNext then return true end
  local db = DB()
  if db.barSnap == false then return true end -- never joins
  local reg = Registry()
  local nodes = Nodes(reg)
  -- One-side seat: a peer may have seated beside us
  -- (or we hold one live link) while the other side's
  -- saved claim was still pending its neighbour.
  -- Returning settled on any live link orphaned that
  -- claim for good (placement audit 2026-12-30).
  local wantPrev = ownPrev == nil
    and (db.barPrev or db.barSlotPrev) or nil
  local wantNext = ownNext == nil
    and (db.barNext or db.barSlotNext) or nil
  if wantPrev and wantPrev == ownNext then
    wantPrev = nil
  end
  if wantNext and wantNext == ownPrev then
    wantNext = nil
  end
  if not wantPrev and not wantNext
      and (ownPrev or ownNext) then
    return true -- seated, no pending side
  end
  if gate ~= true then
    local present = {}
    for _, e in ipairs(reg) do present[e.id] = true end
    if not B.BarSeatGate(wantPrev, wantNext,
        type(gate) == "table" and gate or {}, present,
        false) then
      -- Neighbour standing and known: the detach was
      -- deliberate, stay loose. Neighbour absent: still
      -- pending its registration.
      if (wantPrev and present[wantPrev])
        or (wantNext and present[wantNext])
        or not (wantPrev or wantNext) then
        return true
      end
      return false
    end
  end
  if (db.barArranged and not db.barLoose)
    or wantPrev or wantNext then
    if wantPrev and EntryById(reg, wantPrev)
      and EntrySnapOn(EntryById(reg, wantPrev)) then
      -- Follower restore: layout anchors us flush to
      -- prev; strip scale is the head's, adopt it
      -- instead of pushing our saved scale strip-wide.
      local chain0 = ChainOf(reg, wantPrev)
      local head0 = EntryById(reg, chain0[1])
      local headScale = head0 and head0.frame
        and head0.frame:GetScale() or nil
      B.BarStripInsert(nodes, "IOPEN", wantPrev, "RIGHT")
      ApplyNodes(reg, nodes)
      if headScale then
        ApplyStripScale(barEntry, headScale)
      end
      RequestLayout()
      SaveOwn()
      return true
    elseif wantNext and EntryById(reg, wantNext)
      and EntrySnapOn(EntryById(reg, wantNext)) then
      local nextEntry = EntryById(reg, wantNext)
      local nextScale = nextEntry.frame
        and nextEntry.frame:GetScale() or nil
      B.BarStripInsert(nodes, "IOPEN", wantNext, "LEFT")
      ApplyNodes(reg, nodes)
      if ownPrev == nil
          and (db.barLoose or not db.barPoint) then
        -- Rejoining a standing strip (Snap back on) or
        -- no saved spot: flush against the neighbour,
        -- never drag the standing strip to our spot.
        PlaceFlushLeftOf(nextEntry)
      end
      -- Reload head restore (barLoose false, saved
      -- point standing): PlaceOwn already put us at
      -- the strip's saved spot -- keep it. Flush-left
      -- here seated us against the follower's stale
      -- pre-seat spot when the follower registered
      -- first, jumping the strip and overwriting the
      -- saved point with the jumped spot (placement
      -- audit 2026-12-30). Layout pulls the follower
      -- flush to us instead.
      if nextScale and db.barLoose then
        ApplyStripScale(barEntry, nextScale)
      end
      RequestLayout()
      SaveOwn()
      return true
    elseif wantPrev or wantNext then
      -- Old spot remembered but neighbour not standing:
      -- watcher seats us when it registers; if a strip
      -- stands without it, the end is the fallback only
      -- on the Snap tick turning back on (SetBarSnap).
      return false
    end
  elseif not db.barArranged then
    if B.BarStripAppendEnd(nodes, "IOPEN") then
      ApplyNodes(reg, nodes)
      local chain = ChainOf(reg, "IOPEN")
      local head = EntryById(reg, chain[1])
      if head and head.frame then
        ApplyStripScale(barEntry, head.frame:GetScale())
      end
      RequestLayout()
      SaveChain(reg, chain)
      SaveOwn()
      return true
    end
    return false -- alone for now; a later bar joins us,
    -- or the watcher seats us when a strip appears
  end
  return true -- deliberately loose
end

local barInitialized = false
local function CreateBar()
  if barInitialized then
    B.ApplyBarVisibility()
    return
  end
  if barFrame then
    -- Partial init retry (gone-after-reload): frame
    -- stands but seat/visibility/layout never landed;
    -- finish them instead of assuming initialized.
    RefreshBarText()
    B.ApplyBarVisibility()
    SeatOwn(true)
    RequestLayout()
    barInitialized = true
    return
  end
  local db = B.NormalizeBarState(DB())
  barFrame = CreateFrame("Button", "IOPENBar",
    UIParent, "BackdropTemplate")
  barFrame:SetSize(110, B.BAR_H)
  barFrame:SetFrameStrata("HIGH")
  barFrame:SetClampedToScreen(true)
  barFrame:SetMovable(true)
  barFrame:EnableMouse(true)
  barFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  barFrame:RegisterForDrag("LeftButton")
  barFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  barFrame:SetBackdropColor(0.23, 0.06, 0.05, 1)
  barFrame:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)

  local icon = barFrame:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 6, 0)
  icon:SetTexture(MINIMAP_ICON)
  local readout = barFrame:CreateFontString(nil,
    "OVERLAY", "GameFontNormal")
  readout:SetPoint("LEFT", icon, "RIGHT", 5, 0)
  readout:SetJustifyH("LEFT")
  readout:SetTextColor(0.92, 0.90, 0.84)
  barFrame.icon = icon
  barFrame.readout = readout
  local hi = barFrame:CreateTexture()
  hi:SetAllPoints(barFrame)
  hi:SetColorTexture(1, 0.85, 0.4, 0.16)
  barFrame:SetHighlightTexture(hi)
  local pu = barFrame:CreateTexture()
  pu:SetAllPoints(barFrame)
  pu:SetColorTexture(0, 0, 0, 0.28)
  barFrame:SetPushedTexture(pu)

  barFrame:SetScript("OnDragStart", DragStart)
  barFrame:SetScript("OnDragStop", DragStop)
  barFrame:SetScript("OnClick", function(self, button)
    if self.dragMoved then self.dragMoved = false return end
    if button == "RightButton" then
      if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
      if true then
        -- SOP 28: all three menus read the same
        -- (title + same choices incl. Show bar, Snap
        -- and display block; no Titan-only placement).
        ToggleModifierMenu(barFrame)
      end
    else
      ToggleWindow()
    end
  end)
  barFrame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("|cffffd200IOPEN "..HeaderVersion().."|r")
    GameTooltip:AddLine(CountsLine())
    GameTooltip:AddLine("|cffb3b3b3Left click: toggle panel|r")
    GameTooltip:AddLine("|cffb3b3b3Drag left end: move strip|r")
    GameTooltip:AddLine("|cffb3b3b3Drag a bar away: break loose|r")
    GameTooltip:AddLine("|cffb3b3b3Right click: Options|r")
    GameTooltip:Show()
  end)

  -- Sign into the shared registry (replace a stale own
  -- entry if one somehow stands).
  local reg = Registry()
  for i = #reg, 1, -1 do
    if reg[i].id == "IOPEN" then table.remove(reg, i) end
  end
  ownPrev, ownNext = nil, nil
  barEntry = {
    id = "IOPEN", frame = barFrame,
    shown = function() return DB().barShow ~= false end,
    snap = function() return DB().barSnap ~= false end,
    save = function() SaveOwn() end,
    setScale = function(_, scale)
      barFrame:SetScale(B.ClampBarScale(scale))
      DB().barScale = B.ClampBarScale(scale)
    end,
    -- Option B callbacks: the elected owner seats
    -- pending pieces and is called for every layout.
    seat = function(gate) return SeatOwn(gate) end,
    layout = function() LayoutStrip() end,
  }
  reg[#reg + 1] = barEntry

  barFrame:SetScale(B.ClampBarScale(db.barScale))
  PlaceOwn()
  if db.barSnap == false then
    local nodes = Nodes(reg)
    B.BarStripDetach(nodes, "IOPEN")
    ApplyNodes(reg, nodes)
  end
  RefreshBarText()
  B.ApplyBarVisibility()
  SeatOwn(true)
  -- Saved scale applies strip-wide once seated --
  -- head/loose only. A follower's saved scale may be
  -- stale (strip rescaled while we were absent);
  -- pushing it overwrote every peer's saved scale
  -- before the watcher's head-wins settle could run.
  -- Follower adopts the head's scale (SeatOwn does
  -- this on insert; already-seated peers healed us).
  -- Pending follower (saved prev not yet seated) is
  -- not the head either: pushing its stale scale onto
  -- a subchain that seated beside it overwrote peers.
  if ownPrev == nil and not DB().barPrev then
    ApplyStripScale(barEntry, DB().barScale)
  end
  RequestLayout()

  -- Watcher: role text stays live; registry changes
  -- (a peer bar registering, hiding, reshowing, scale
  -- drift) re-lay the strip -- gap closes, reshow slots
  -- back, pending neighbours seat, one scale strip-wide.
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:RegisterEvent("PLAYER_LOGOUT")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
      -- Placement final word (copied IMOB Bar.lua
      -- PLAYER_LOGOUT, Thaxtin live 2026-12-30): every
      -- other save rides a deliberate action -- drop,
      -- seat, snap, scale. A strip moved by a peer head
      -- drag (legacy copy saving only itself), a width
      -- change, or a watcher scale heal moves this bar
      -- with no IDATA save, so reload restored the stale
      -- point/scale. Save where we actually stand at
      -- logout/reload, whatever moved us; SaveOwn's
      -- pending guard keeps the claim and old point if
      -- layout never seated us.
      SaveOwn()
    elseif event == "PLAYER_REGEN_ENABLED" then
      if pendingLayout then
        pendingLayout = false
        B.ApplyBarSnap()
        ApplyStripScale(barEntry, DB().barScale)
        RequestLayout()
      end
    else
      RefreshBarText()
    end
  end)
  -- Manager watcher (Option B): runs on the dedicated
  -- event frame, never the bar frame -- a hidden bar's
  -- OnUpdate stops, and a hidden owner still owns.
  -- Only the elected owner manages: on a registry
  -- signature change it seats pending pieces (each
  -- entry's seat callback, gate = ids known before the
  -- change), settles scale drift head-wins per chain,
  -- and lays out once. Non-owners only track the
  -- signature/owner so takeover is instant: owner
  -- entry leaves -> next in order manages from that
  -- tick. Watcher never re-seats/re-lays mid-drag --
  -- ours or a peer's (frame.dragging, IDLE/IMOB shape):
  -- a signature change during a drag fights the
  -- cursor; it runs next tick after drop (lastSig and
  -- knownIds untouched while any piece is dragged).
  local acc, lastSig, knownIds = 0, nil, {}
  local lastSnap = {}
  local lastOwner = B.BarStripOwnerId(Registry())
  local function ManageStrip(r, gate)
    for _, e in ipairs(r) do
      if type(e.seat) == "function" then
        pcall(e.seat, gate)
      elseif e.id == "IOPEN" then
        SeatOwn(gate)
      end
      -- Legacy entry without seat: seats itself from
      -- its own watcher (transition only).
    end
    -- One scale strip-wide: head scale wins drift.
    local nodes = Nodes(r)
    for _, chain in ipairs(B.BarStripChains(nodes)) do
      if #chain > 1 then
        local head = EntryById(r, chain[1])
        if head and head.frame then
          local hs = head.frame:GetScale()
          for _, id in ipairs(chain) do
            local e = EntryById(r, id)
            if e and e.frame and math.abs(
                e.frame:GetScale() - hs) > 0.001 then
              ApplyStripScale(head, hs)
              break
            end
          end
        end
      end
    end
    LayoutStrip()
  end
  barFrame:SetScript("OnUpdate", function(self)
    if self.dragging then DragUpdate(self) end
  end)
  ev:SetScript("OnUpdate", function(_, elapsed)
    if barFrame.dragging then return end
    acc = acc + (elapsed or 0)
    if acc < 0.25 then return end
    acc = 0
    RefreshBarText()
    local r = Registry()
    for _, e in ipairs(r) do
      if e.frame and e.frame.dragging then return end
    end
    local parts = {}
    for _, e in ipairs(r) do
      parts[#parts + 1] = tostring(e.id)
        .. (EntryShown(e) and ":1" or ":0")
        .. ":" .. tostring(e.frame
          and type(e.frame.stripAnchor) == "table"
          and e.frame.stripAnchor.id or nil)
        .. ":" .. tostring(e.frame
          and e.frame.stripSide or nil)
        .. ":" .. (EntrySnapOn(e) and "1" or "0")
        .. ":" .. string.format("%.3f",
          e.frame and e.frame:GetScale() or 1)
    end
    local sig = table.concat(parts, "|")
    local owner = B.BarStripOwnerId(r)
    if sig ~= lastSig or owner ~= lastOwner then
      -- First tick included (reload race, Thaxtin live
      -- 2026-12-30, IGOLD identical fix): every bar
      -- inits inside the 0.25s watcher window, so a
      -- peer that registered after us is already
      -- standing at our first tick. Skipping that tick
      -- marked it known and the pending saved claim
      -- never seated -- strip position lost on reload.
      -- Gate is the empty known set then, so
      -- BarSeatGate seats pending claims; a deliberate
      -- detach before first tick already cleared its
      -- claim in SaveOwn.
      -- Combat: do not consume the signature/known set
      -- (copied IMOB Bar.lua watcher). A neighbour
      -- registering, flipping Snap on, or owner changing
      -- during combat was swallowed for good -- pending
      -- saved seat never retried after regen, placement
      -- lost. Next tick after combat retries same gate.
      if InCombat() then return end
      local nowSnap = {}
      for _, e in ipairs(r) do
        nowSnap[e.id] = EntrySnapOn(e)
      end
      local gate = B.BarWatcherGate(knownIds, lastSnap,
        nowSnap)
      lastSig, lastOwner = sig, owner
      if owner == "IOPEN" then
        ManageStrip(r, gate)
      else
        -- Non-owner: seat only our own pending saved
        -- claim; layout stays the owner's write,
        -- pre-snap stays the owner's call.
        local db = DB()
        if db.barPrev or db.barNext
            or db.barSlotPrev or db.barSlotNext then
          SeatOwn(gate)
        end
      end
      knownIds = {}
      for _, e in ipairs(r) do knownIds[e.id] = true end
      lastSnap = nowSnap
    end
  end)
  barInitialized = true
end

-- Snap tick (Thaxtin amendment): OFF detaches the bar
-- (strip closes the gap), it drags loose alone and never
-- snaps; the old slot is remembered. ON re-snaps into
-- the old spot when its neighbour stands, else onto the
-- strip end. Combat defers the rearrangement.
function B.ApplyBarSnap()
  if not barEntry then return end
  if InCombat() then pendingLayout = true return end
  local db = DB()
  local reg = Registry()
  if db.barSnap == false then
    RefreshOwnLinks(reg)
    if ownPrev or ownNext then
      db.barSlotPrev, db.barSlotNext =
        ownPrev, ownNext
    end
    local nodes = Nodes(reg)
    B.BarStripDetach(nodes, "IOPEN")
    ApplyNodes(reg, nodes)
    PinStaleChainHeads(reg, nodes)
    RequestLayout()
    SaveAll(reg)
  else
    if not SeatOwn(true) then
      -- Old neighbour absent: strip end fallback, only
      -- from loose -- append-end would tear a one-side
      -- seated piece off its standing link.
      RefreshOwnLinks(reg)
      local nodes = Nodes(reg)
      if ownPrev == nil and ownNext == nil
          and B.BarStripAppendEnd(nodes, "IOPEN") then
        ApplyNodes(reg, nodes)
        local chain = ChainOf(reg, "IOPEN")
        local head = EntryById(reg, chain[1])
        if head and head.frame then
          ApplyStripScale(barEntry, head.frame:GetScale())
        end
        RequestLayout()
      end
    end
    SaveAll(reg)
  end
end

-- Scale entry point (panel slider): whole strip when
-- snapped, alone when loose; combat locked.
function B.SetBarScale(scale)
  scale = B.ClampBarScale(scale)
  DB().barScale = scale
  if barEntry and InCombat() then
    pendingLayout = true
  elseif barEntry then
    ApplyStripScale(barEntry, scale)
    local reg = Registry()
    SaveChain(reg, ChainOf(reg, "IOPEN"))
    SaveOwn()
  end
  if IOPEN.RefreshPanel then IOPEN.RefreshPanel() end
end

-- Factory RESET: fresh defaults (shown, scale 1, never
-- arranged) re-seat without a reload.
function B.ResetBarAfterFactoryReset()
  if not barFrame then return end
  local reg = Registry()
  local nodes = Nodes(reg)
  B.BarStripDetach(nodes, "IOPEN")
  ApplyNodes(reg, nodes)
  barFrame:SetScale(1)
  PlaceOwn()
  RefreshBarText()
  B.ApplyBarVisibility()
  SeatOwn(true)
  RequestLayout()
  SaveAll(reg)
end

IOPEN.CreateBar = CreateBar
IOPEN.ApplyBarSnap = B.ApplyBarSnap
IOPEN.RefreshBarVisibility = B.ApplyBarVisibility
function IOPEN.BarShown() return DB().barShow end
function IOPEN.SetBarShown(v) DB().barShow = v and true or false; B.ApplyBarVisibility() end
function IOPEN.BarDisplay(key) return DB()[key] ~= false end
function IOPEN.SetBarDisplay(key) local d=DB(); d[key] = not (d[key] ~= false); B.RefreshBar() end
function IOPEN.BarLocked() return DB().barLocked == true end
function IOPEN.SetBarLocked() DB().barLocked = DB().barLocked ~= true end
function IOPEN.BarSnapOn() return DB().barSnap end

--------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		RefreshSkills()
		CreateMinimapButton()
		CreateBar()
		-- The Titan/LDB registration lives in IOPEN_Titan.lua
		-- (v0.3.6); the call stays here, at PLAYER_LOGIN, so the
		-- timing is exactly as shipped -- guarded, so a build
		-- without the Titan file loaded would simply skip it.
		if IOPEN.RegisterTitan then IOPEN.RegisterTitan() end
		local db = DB()
		-- No update line prints to chat (Thaxtin's ruling,
		-- 2026-12-21: no general chat chatter; the What's New tab
		-- carries what changed). The seen version still advances
		-- silently, account-wide.
		if IOPEN.IsTestBuild() and DEFAULT_CHAT_FRAME then
			DEFAULT_CHAT_FRAME:AddMessage("|cffffd200TEST BUILD RUNNING: IOPEN " .. IOPEN.VERSION .. "|r")
		end
		if db.seenVersion ~= IOPEN.VERSION then
			db.seenVersion = IOPEN.VERSION
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		-- Titan registers its plugins around its own world entry;
		-- with Titan in our OptionalDeps its handlers are in place
		-- before ours, so by now the registry exists to be renamed.
		-- Guarded and idempotent -- see FixTitanMenuText in
		-- IOPEN_Titan.lua, where the Titan surface now lives.
		if IOPEN.FixTitanMenuText then IOPEN.FixTitanMenuText() end
	elseif event == "SKILL_LINES_CHANGED" then
		RefreshSkills()
		if window and window:IsShown() then RefreshWindow() end
	elseif event == "BAG_UPDATE_DELAYED" then
		if IOPEN.RefreshTitanText then IOPEN.RefreshTitanText() end
		IOPEN.RefreshBar()
		if window and window:IsShown() then RefreshWindow() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pendingRefresh and window and window:IsShown() then RefreshWindow() end
	end
end)

--------------------------------------------------------------------------
-- Slash command: /iopen (the acronym, per house rule)
--------------------------------------------------------------------------
SLASH_IOPEN1 = "/iopen"
SlashCmdList.IOPEN = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local db = DB()
	if msg == "" then
		ToggleWindow()
	elseif msg == "alt" or msg == "ctrl" or msg == "shift" or msg == "ctrlalt" then
		SetModifier(msg:upper())
	elseif msg == "help" then
		Print(IOPEN.FULLNAME .. " (IOPEN) " .. HeaderVersion())
		Print("/iopen -- show or hide the window (it opens on At a Glance).")
		Print("/iopen alt, ctrl, shift or ctrlalt -- choose the modifier for clicking items in your bags (now: " .. MODIFIER_LABEL[db.modifier] .. ").")
		Print("Minimap button: left-click it for the window, left-drag it to move it, right-click it for the modifier menu; a hidden button comes back with 'Show the minimap button' at the top of the At a Glance tab. Change the bag-click modifier from either button's right-click menu, the cycle button at the top of At a Glance, or /iopen alt, ctrl, shift or ctrlalt.")
		Print("Hover an item in your bags to see its numbers on its tooltip. In the At a Glance tab, click a row, then click the item in your bags. In your bags, hold your chosen modifier and click an item once to do it in one click.")
	else
		Print("Unknown option. /iopen help lists the options.")
	end
end
