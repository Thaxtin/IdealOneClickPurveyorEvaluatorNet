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
-- does it in ONE click. Every price is Auctionator's average (the
-- mean), with the vendor price as a quiet fallback when there is
-- no auction data -- a value that is not known is never invented.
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

IOPEN.VERSION = "0.3.5-T"
IOPEN.FULLNAME = "Ideal One-Click Purveyor, Evaluator & Net"
IOPEN.WHATSNEW = "A small tidy on the buttons: the golden key minimap button and the Titan Panel button now open their hover tips the same way — the short name, IOPEN, and the version — so the two buttons read as two faces of the one addon, whichever one you use."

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
-- Settings (account-wide, so the What's New line fires once per account)
--------------------------------------------------------------------------
local function DB()
	IOPENDB = IOPENDB or {}
	if IOPENDB.modifier ~= "ALT" and IOPENDB.modifier ~= "CTRL"
		and IOPENDB.modifier ~= "SHIFT" and IOPENDB.modifier ~= "CTRLALT" then
		IOPENDB.modifier = "ALT"
	end
	if type(IOPENDB.minimapAngle) ~= "number" then IOPENDB.minimapAngle = 200 end
	if type(IOPENDB.minimapShow) ~= "boolean" then IOPENDB.minimapShow = true end
	return IOPENDB
end

--------------------------------------------------------------------------
-- Anomaly log (v0.3.5-T, TEST builds only -- stripped at release):
-- the family rule is that a test build keeps quiet diagnostic notes
-- BY DEFAULT, recording only anomalies -- guard hits, errors,
-- secret or unreadable values, readings that surprise the addon --
-- never a running commentary of ordinary events. The store is
-- BOUNDED: IOPENDB.log holds at most LOG_CAP entries and the
-- oldest fall off, because several addons can be test-logging on
-- one machine at once and the real cost is SavedVariables file
-- size, not play-time speed. The helper never throws, never
-- prints, and touches no UI: a logging failure must never become
-- the failure it was trying to record. Detail strings stay short
-- (an item ID, a seam name) -- no dumps.
--------------------------------------------------------------------------
local LOG_CAP = 50
local function NoteAnomaly(kind, detail)
	local ok = pcall(function()
		if type(IOPENDB) ~= "table" then return end
		if type(IOPENDB.log) ~= "table" then IOPENDB.log = {} end
		local log = IOPENDB.log
		log[#log + 1] = {
			t = (type(time) == "function" and time()) or 0,
			k = tostring(kind),
			d = tostring(detail):sub(1, 80),
		}
		while #log > LOG_CAP do table.remove(log, 1) end
	end)
	return ok
end
IOPEN.NoteAnomaly = NoteAnomaly
IOPEN.LOG_CAP = LOG_CAP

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
-- the minimap button's tick menu, the bag-tooltip hint line, the
-- in-bag fallback and the slash command alike). The overlay routes
-- its click through the MODIFIED type attribute for the chosen
-- modifier ("alt-type1" and kin) -- Molinari's shape, record-proven
-- in the Lab's probe round 2 (2026-12-13); see ArmOverlayButton.
-- DisarmButton clears every routed attribute, plain and prefixed
-- alike, so no stale route survives a modifier switch or an upgrade.
--------------------------------------------------------------------------
local MODIFIER_LABEL = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", CTRLALT = "Ctrl+Alt" }
local MODIFIER_TYPE_ATTRIBUTE = { ALT = "alt-type1", CTRL = "ctrl-type1", SHIFT = "shift-type1", CTRLALT = "alt-ctrl-type1" }

--------------------------------------------------------------------------
-- Compatibility helpers (Forever is a 3.3.5a-based client, interface
-- 16001; every helper prefers the C_ namespace the shipped Forever addons
-- use and falls back to the classic globals).
--------------------------------------------------------------------------
local function BagItemLink(bag, slot)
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
-- The read is pcall-isolated (v0.3.5-T): classification leans on
-- this helper everywhere, so a throwing item API must read as "no
-- information" (the callers' ordinary nil path), never as an error
-- escaping into a tooltip or a scan -- and the failure is noted in
-- the anomaly log, as is any value the secrecy check flags: a
-- secret name/quality/price cannot be compared or stored, so the
-- item reads as unknown rather than poisoning its callers.
local function ItemInfo(itemID)
	if not itemID then return nil end
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return nil end
	local ok, name, _, quality, ilvl, _, _, _, _, equipLoc, texture, sellPrice, classID = pcall(getInfo, itemID)
	if not ok then
		NoteAnomaly("iteminfo-error", tostring(itemID))
		return nil
	end
	if IsSecretValue(name) or IsSecretValue(quality) or IsSecretValue(sellPrice) then
		NoteAnomaly("secret-iteminfo", tostring(itemID))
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
		-- The read failing open is by design (see above), but it
		-- is still an anomaly: the exclusion silently did not
		-- apply to this item, and the log is how that surfaces.
		NoteAnomaly("soulbound-read-failed", tostring(itemID))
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
-- Prices. ONE comparison number per item: Auctionator's average (mean)
-- price; the vendor price is only a quiet fallback, never a second
-- column. Auctionator is an OPTIONAL dependency -- without it, or
-- without scan data, the vendor price is used and the addon still works.
-- The mean route is Auctionator's internal Database:GetMeanPrice, as
-- verified in Disenchantry's shipped code (2026-12-04 sweep, section
-- 2.2); the window length is Auctionator's own AUCTION_MEAN_DAYS_LIMIT
-- (default 21). Every call is pcall-isolated: a broken price addon can
-- never break this one.
--------------------------------------------------------------------------
local priceCache = {}
local function AveragePrice(itemID)
	local now = GetTime()
	local cached = priceCache[itemID]
	if cached and now - cached.at < 60 then return cached.value end
	local value
	local db = Auctionator and Auctionator.Database
	if db and type(db.GetMeanPrice) == "function" then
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
		if not ok then
			-- Auctionator's mean route throwing is an anomaly
			-- (a nil result is not -- it just means no scan
			-- data, the ordinary vendor-fallback case).
			NoteAnomaly("meanprice-error", tostring(itemID))
		elseif type(result) == "number" and result > 0 then
			value = result
		elseif result ~= nil then
			-- A non-nil answer that is not a usable number:
			-- the price is treated as unknown, as always, but
			-- the shape is unexpected and gets noted.
			NoteAnomaly("meanprice-nonnumber", tostring(itemID) .. ":" .. type(result))
		end
	end
	priceCache[itemID] = { value = value, at = now }
	return value
end

-- The comparison number for an item: average auction price, else vendor.
-- Returns value, isAverage.
local function ComparisonPrice(itemID)
	local average = AveragePrice(itemID)
	if average then return average, true end
	local _, _, _, sellPrice = ItemInfo(itemID)
	if sellPrice and sellPrice > 0 then return sellPrice, false end
	return nil, false
end

--------------------------------------------------------------------------
-- Expected disenchant value from the verified yield tables in Data.lua.
-- Honesty rules (from the research, non-negotiable):
--  * Forever rares (item ID >= 200000, quality 3) have NO verified yield
--    data anywhere -- no value is shown for them.
--  * If any material in the yield has no average price, no value is
--    shown (an unpriced material is never silently counted as 0).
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

local function ExpectedDisenchantValue(itemID, quality, ilvl, classID)
	if quality == 3 and itemID >= 200000 then return nil end -- no verified yields
	local outcomes = YieldOutcomes(quality, ilvl, classID)
	if not outcomes then return nil end
	local total = 0
	for _, outcome in ipairs(outcomes) do
		local price = AveragePrice(outcome.id)
		if not price then return nil end
		total = total + (outcome.chance / 100) * ((outcome.min + outcome.max) / 2) * price
	end
	if total <= 0 then return nil end
	return math.floor(total + 0.5)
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
local function RowText(itemID, action, fontHeight)
	local price, isAverage = ComparisonPrice(itemID)
	local parts = {}
	if action.section == "disenchant" then
		local _, quality, ilvl, _, classID = ItemInfo(itemID)
		local deValue = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID)
		-- v0.2.2: when BOTH figures exist the row reads as the
		-- comparison it is -- price, a spaced "Vs", the disenchant
		-- value (Jason's dictated shape: "AH 10s 98c  Vs  DE 12s
		-- 88c"). A single figure keeps its plain form, no Vs. The
		-- "~" that used to mark the DE figure is gone everywhere:
		-- the expected-value meaning is carried by the At a Glance
		-- footnote's words instead.
		local priceText = price and ((isAverage and "AH " or "Vendor ") .. Money(price, fontHeight))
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
		if price then parts[#parts + 1] = (isAverage and "AH " or "Vendor ") .. Money(price, fontHeight) end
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
		if price then parts[#parts + 1] = (isAverage and "AH " or "Vendor ") .. Money(price, fontHeight) end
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
			local price, isAverage = ComparisonPrice(itemID)
			if price then
				GameTooltip:AddLine((isAverage and "Average auction price: " or "Vendor price (no auction data): ") .. Money(price), 1, 0.82, 0)
			end
			local _, quality, ilvl, _, classID = ItemInfo(itemID)
			local deValue = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID)
			if deValue then
				GameTooltip:AddLine("Expected disenchant value: " .. Money(deValue), 1, 0.82, 0)
			elseif quality == 3 and itemID >= 200000 then
				GameTooltip:AddLine("This Forever rare has no verified disenchant yield data.", 1, 0.65, 0.2)
			end
			if not self._info then
				GameTooltip:AddLine("Click, then click the item in your bags.", 0.6, 0.6, 0.6)
			end
		elseif action.section == "lockboxes" then
			local price, isAverage = ComparisonPrice(itemID)
			if price then
				GameTooltip:AddLine((isAverage and "Average auction price (unopened): " or "Vendor price (no auction data): ") .. Money(price), 1, 0.82, 0)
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
			local price, isAverage = ComparisonPrice(itemID)
			if price then
				GameTooltip:AddLine((isAverage and "Average auction price: " or "Vendor price (no auction data): ") .. Money(price), 1, 0.82, 0)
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
-- Dedupe: the handler scans the lines already on the tooltip for
-- IOPEN's hint line before adding anything, so a second hook fire
-- on the same render adds nothing. v0.3.4's informational blocks
-- carry no hint line, so the scan also recognises the block's own
-- distinctive lines (TOOLTIP_BLOCK_MARKERS below).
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
--------------------------------------------------------------------------
local TOOLTIP_HINT_VERBS = { "disenchant", "pick the lock", "unlock", "open", "comprehend" }

-- Lines only IOPEN's block prints, for dedupe when the block
-- carries no hint (informational blocks, v0.3.4).
local TOOLTIP_BLOCK_MARKERS = {
	"(average*)",
	"This Forever rare has no verified disenchant yield data.",
	"Comprehension tier:",
	"Lockpicking skill needed:",
}

local function TooltipAlreadyAnnotated(tooltip)
	local name = tooltip.GetName and tooltip:GetName()
	if not name then return false end
	for i = 1, tooltip:NumLines() do
		local line = _G[name .. "TextLeft" .. i]
		local text = line and line.GetText and line:GetText()
		if text then
			for _, verb in ipairs(TOOLTIP_HINT_VERBS) do
				if text:find("%-click to " .. verb) then return true end
			end
			for _, marker in ipairs(TOOLTIP_BLOCK_MARKERS) do
				if text:find(marker, 1, true) then return true end
			end
		end
	end
	return false
end

-- Chances and expected counts print plainly: whole numbers bare,
-- fractions with their fraction (75, 1.5, 99.5).
local function FormatPlain(value)
	return string.format("%g", value)
end

local function AppendBagTooltip(tooltip, bag, slot, itemID)
	local entry = ClassifyEntry(bag, slot, itemID)
	if not entry then return end
	-- v0.3.4: the block prints for an informational entry too;
	-- only the hint at the bottom is gated on a real action.
	local action = entry.action
	-- A blank separator above the block, so IOPEN's lines never
	-- fuse with whatever another addon printed above them (the
	-- v0.2.0 block ran straight on, cramped -- Jason's smoke read).
	tooltip:AddLine(" ")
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
					local unitPrice = AveragePrice(outcome.id)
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
		local price, isAverage = ComparisonPrice(itemID)
		local deValue = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID)
		local priceLabel = isAverage and "Auction (average*):" or "Vendor:"
		if price and deValue then
			if deValue > price then
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
				tooltip:AddDoubleLine("Disenchant (average*):", Money(deValue), 1, 0.82, 0, 1, 0.82, 0)
			elseif price > deValue then
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 0.82, 0, 1, 0.82, 0)
				tooltip:AddDoubleLine("Disenchant (average*):", Money(deValue), 1, 1, 1, 1, 1, 1)
			else
				tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
				tooltip:AddDoubleLine("Disenchant (average*):", Money(deValue), 1, 1, 1, 1, 1, 1)
			end
		elseif price then
			tooltip:AddDoubleLine(priceLabel, Money(price), 1, 1, 1, 1, 1, 1)
		elseif deValue then
			tooltip:AddDoubleLine("Disenchant (average*):", Money(deValue), 1, 1, 1, 1, 1, 1)
		end
		if noVerifiedYield then
			tooltip:AddLine("This Forever rare has no verified disenchant yield data.", 1, 0.65, 0.2)
		end
	elseif entry.section == "lockboxes" then
		local price, isAverage = ComparisonPrice(itemID)
		if price then
			tooltip:AddDoubleLine(isAverage and "Average auction price (unopened):" or "Vendor price (no auction data):", Money(price), 1, 1, 1, 1, 1, 1)
		end
		tooltip:AddLine("Lockpicking skill needed: " .. entry.display.required, 1, 1, 1)
	elseif entry.section == "scrolls" then
		local price, isAverage = ComparisonPrice(itemID)
		if price then
			tooltip:AddDoubleLine(isAverage and "Average auction price:" or "Vendor price (no auction data):", Money(price), 1, 1, 1, 1, 1, 1)
		end
		tooltip:AddLine("Comprehension tier: " .. entry.display.tier, 1, 1, 1)
	end
	-- The hint: the one-click that acts on this item, named with
	-- the modifier currently chosen (Molinari's tooltip hint
	-- shape). ACTIONABLE items only (v0.3.4): an informational
	-- block ends with its figures -- a hint for a deed this
	-- character cannot do would be a promise the click can't keep.
	if action then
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

if hooksecurefunc then
	hooksecurefunc(GameTooltip, "SetBagItem", function(tooltip, bag, slot)
		if tooltip ~= GameTooltip then return end
		if tooltip.IsForbidden and tooltip:IsForbidden() then return end
		if type(bag) ~= "number" or type(slot) ~= "number" then return end
		if bag < 0 or bag > (NUM_BAG_SLOTS or 4) then return end
		local owner = tooltip.GetOwner and tooltip:GetOwner()
		if owner and owner._iopenRow then return end
		if TooltipAlreadyAnnotated(tooltip) then return end
		local itemID = ItemIDFromLink(BagItemLink(bag, slot))
		if not itemID then return end
		AppendBagTooltip(tooltip, bag, slot, itemID)
	end)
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
			-- known, so a nameless one here is an anomaly.
			NoteAnomaly("arm-no-spellname", tostring(action.spell))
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
		-- is ordinary; how often it has to work is worth a note.
		NoteAnomaly("stale-slot", bag .. ":" .. slot .. ":" .. itemID)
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
-- (the old options strip at the container's bottom is gone with
-- the container). What's New keeps the family rule (a finite list,
-- capped at what fits the page, oldest dropping off); About is
-- built to the family master copy. The skin is the container's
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
local INFO_W, INFO_H = 500, 580
local INFO_TAB_Y = -66        -- tab row top offset (below the banner plate, v0.3.2: the plate spans -8..-60)
local INFO_TEXT_TOP = -100    -- page region top offset (below tabs)
local INFO_TEXT_BOTTOM = 14   -- page region bottom margin
local INFO_TEXT_W = INFO_W - 44
local INFO_TEXT_H = INFO_H + INFO_TEXT_TOP - INFO_TEXT_BOTTOM

-- What's New entries: newest first, capped at what fits the page.
-- The words match the CHANGELOG.md section for each version, so the
-- two never drift (house rule: same words).
local WHATS_NEW = {
	{ "0.3.5", "A small tidy on the buttons: the golden key minimap button and the Titan Panel button now open their hover tips the same way — the short name, IOPEN, and the version — so the two buttons read as two faces of the one addon, whichever one you use." },
	{ "0.3.4", "The numbers are for everyone now: hover an item in your bags and its disenchant values show whether or not you are an enchanter — on anything that isn't soulbound — so the whole table can decide whether to sell it, vendor it or send it to an enchanter. The At a Glance list likewise shows everything for every character: disenchant items, lockboxes and scrolls, all at once. The clicks themselves still belong to the characters who can do the deed." },
	{ "0.3.3", "The banner title now sits on the banner where it belongs — centred over the red plate, in letters sized to fit the window — and reads as the addon's name and version, nothing more." },
	{ "0.3.2", "The window now wears the family banner — the royal-red and gold plate across the top, with the addon's name in gold letters over it — and the Ideal seal ghosts faintly behind the panel, the same as on its sister addons. On Titan Panel, the button's name is now carried as its label, so Titan's Show Label Text option governs it properly. One install note: this build adds new art files, so restart the game once after updating — a /reload alone will not catalogue them." },
	{ "0.3.1", "Titan Panel polish: IOPEN now sits under Information in Titan's plugin list, under its full name, its name shows just once on the bar, and its right-click menu opens at the Titan button itself, with Titan's own display options in it alongside the bag-click choices. If you don't run Titan Panel, nothing changes." },
	{ "0.3.0", "IOPEN now has a Titan Panel button, for players who run Titan Panel: it wears the golden key, a left click opens the window on At a Glance, and a right click chooses your bag-click modifier — the same menu as the golden key minimap button's. If you don't run Titan Panel, nothing changes." },
	{ "0.2.2", "Your At a Glance rows now read as a comparison — the auction price, a Vs, and the disenchant value — and a footnote at the bottom of the tab explains the averages: every price is an average over the last 21 days, and disenchant values are expected values from the likely yields. The ~ is gone. On bag tooltips, every material in the disenchant breakdown now carries its own little icon, and the totals' (average*) asterisk points to that same footnote." },
	{ "0.2.1", "The numbers on your bag tooltips now wear proper coin icons and sit in a tidier layout — each material an item yields on the left with its price on the right, and the auction-versus-disenchant totals on their own lines so the comparison is easy to read. The figures in the At a Glance list carry the same coin icons." },
	{ "0.2.0", "Your bag tooltips now carry the numbers: hover an item in your bags and a disenchantable shows what it should yield and what that is worth on average, set against its average auction price with the better one lit gold — lockboxes show their unopened price and the skill they need, and scrolls their price and tier. The list now lives in the new At a Glance tab of the one window, beside What's New and About, and the window opens on it. The golden key minimap button now has three clicks: left opens the window, right chooses your bag-click modifier, and a middle-drag moves the button. Bag clicks still work in one click, just as before." },
	{ "0.1.6", "Bag clicks now work in one click: hold your chosen modifier and click the item once to disenchant it, pick its lock, use a key on it or read its scroll. The window's rows still take two clicks — click the row, then click the item in your bags." },
	{ "0.1.5", "The click works now — one click in the window disenchants, opens or deciphers the item, fired on the press, and holding the modifier and clicking an item in your bags works with Bagnon too. The window now wears the family panel: solid crimson and gold, no see-through, with the version in its header — and the Ideal seal now marks the addon in the AddOns list." },
	{ "0.1.4", "Fixed: the What's New & About window — the text now fits inside it and the tabs sit where they belong." },
	{ "0.1.3", "Fixed: clicking an item in the window now works — the buttons were armed with spell numbers instead of spell names." },
	{ "0.1.2", "Middle-click or right-click the golden key minimap button to open a small What's New & About window: What's New lists what changed in each build, and About says what the addon is, who made it, and the other Ideal addons. Left-click still opens and closes the window." },
	{ "0.1.1", "A golden key minimap button opens and closes the window — drag it around the minimap edge to move it, and untick 'Show the minimap button' in the window's options to hide it; /iopen works either way. A small options strip sits at the bottom of the window: the 'Show the minimap button' tick, and a button that steps the bag-click modifier through Alt, Ctrl, Shift and Ctrl+Alt." },
	{ "0.1.0", "First build: one window with three sections — Disenchant, Lockboxes, Comprehension scrolls — listing the matching items in your bags. A plain left click on a row processes that item, one click, one item, with its average auction price beside it; disenchant rows also show the expected disenchant value where verified yield data exists. Alt-click does the same straight from your normal bags. Safety: every click re-checks the bag slot before it fires, crafted wands are never offered, and nothing arms during combat." },
}

-- About page text, built to the family master copy
-- (~/workspace/addons/about-tab-master.md): heading with the version
-- read from the build at runtime, author, this addon's own
-- description paragraph, licence, the shared help line, the family
-- section listing the OTHER Ideal addons (never itself), this
-- addon's own brief notes, and the pointer line. Shared lines are
-- word-for-word the master's.
local function BuildAboutText()
	local version = IOPEN.VERSION
	local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	if getMeta then
		local ok, v = pcall(getMeta, ADDON, "Version")
		if ok and type(v) == "string" and v ~= "" then version = v end
	end
	return "|cffffd200" .. IOPEN.FULLNAME .. " " .. version .. "|r\n"
		.. "Author: Thaxtin\n\n"
		.. "Bag tooltips and one At a Glance list for the disenchant items, lockboxes and Comprehension scrolls in your bags — each with its average auction price — and a modifier-click in your bags that processes each in one click, for WoW Forever.\n\n"
		.. "MIT License — Copyright (c) 2026 Thaxtin\n\n"
		.. "Questions or bugs: leave a comment on this addon's CurseForge page.\n\n"
		.. "|cffffd200Other Ideal addons:|r\n"
		.. "Ideal Reminder System (IRS) — Lightweight buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.\n\n"
		.. "Ideal Dungeon Level Explorer (IDLE) — dungeon timing at a glance: the level you can pick up all of its quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).\n\n"
		.. "|cffffd200Notes:|r\n"
		.. "Open the window with /iopen or by left-clicking the golden key minimap button (right-click it to choose the bag-click modifier; middle-drag it to move it). Hover an item in your bags to see its numbers on its tooltip. Hold Alt and click an item in your bags to disenchant it, open it, or comprehend it in one click (/iopen alt, ctrl, shift or ctrlalt changes the modifier). The At a Glance tab lists everything in your bags with its numbers — click a row there, then click the item in your bags.\n\n"
		.. "What changed in each build: see the What's New tab."
end

local window, rows = nil, {}
local headers = {}
local glancePage = nil

-- One door for changing the bag-click modifier: the At a Glance
-- cycle button, the minimap button's right-click tick menu and the
-- /iopen slash commands all come through here, so the saved value,
-- the cycle button's face and the chat line can never drift apart.
local function SetModifier(key)
	DB().modifier = key
	if window and window._modButton then
		window._modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[key])
	end
	Print("Bag clicks now use " .. MODIFIER_LABEL[key] .. " + click.")
end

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
	local y = -36 -- below the At a Glance controls at the page top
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
				local right = showText and RowText(entry.itemID, entry.display, labelSize) or ""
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
	-- bottom margin + room for the footnote under the list), so
	-- nothing ever renders past the bottom edge.
	window:SetHeight(math.max(INFO_H, -y - INFO_TEXT_TOP + INFO_TEXT_BOTTOM + 18))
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
	watermark:SetTexture("Interface\\AddOns\\IOPEN\\IdealMark")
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
	local bannerPath = "Interface\\AddOns\\IOPEN\\IdealBanner"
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
	-- at size 20 measures wider than this 500px window, so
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
	local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	window._titleCinzel = title:SetFont(
		"Interface\\AddOns\\IOPEN\\CinzelBold.ttf", 20, "")
	if not window._titleCinzel then
		title:SetFontObject("GameFontNormalLarge")
	end
	title:SetText(IOPEN.FULLNAME .. " v" .. HeaderVersion())
	local fontPath, fontSize, fontFlags = title:GetFont()
	local titleSize = fontSize or 20
	local titleMaxW = INFO_W - 40 - 16 -- plate span (20px margins) less a small margin
	while titleSize > 10 and title:GetStringWidth() > titleMaxW do
		titleSize = titleSize - 1
		if not (fontPath and title:SetFont(fontPath, titleSize, fontFlags or "")) then
			break
		end
	end
	window._titleSize = titleSize
	title:SetPoint("CENTER", window, "TOP", 0, -34)
	title:SetTextColor(0.83, 0.69, 0.22)
	window._title = title

	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	-- Tabs in the family house shape (hairline gold edge, deep
	-- red-brown face, pale-gold label, brighter gold when
	-- selected), in a row at the TOP of the frame under the title
	-- block -- IRS's tab-row placement -- fully clear of the page
	-- region below them. At a Glance is the first tab and the
	-- front-facing one (Jason's ruling, 2026-12-13); What's New
	-- and About sit one click over.
	local function TabButton(text, x, name)
		local b = CreateFrame("Button", name, window, "BackdropTemplate")
		b:SetSize(118, 22)
		b:SetPoint("TOPLEFT", window, "TOPLEFT", x, INFO_TAB_Y)
		b:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
		})
		b:SetBackdropColor(0.10, 0.10, 0.11, 1)
		b:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
		local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetAllPoints(b)
		fs:SetText(text)
		fs:SetTextColor(0.75, 0.72, 0.62)
		b:SetFontString(fs)
		b.label = fs
		return b
	end
	local glanceTab = TabButton("At a Glance", 30, "IOPENGlanceTab")
	local newsTab = TabButton("What's New", 152, "IOPENWhatsNewTab")
	local aboutTab = TabButton("About", 274, "IOPENAboutTab")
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
	MakeTextPage(aboutPage)
	window._glancePage = glancePage
	window._newsPage = newsPage
	window._aboutPage = aboutPage

	-- At a Glance controls, at the TOP of the tab (Jason's design):
	-- the "Show the minimap button" tick (house rule, 2026-12-05:
	-- every Ideal minimap button can be hidden from the options;
	-- /iopen is the way back in) and the family-coloured cycle
	-- button stepping the bag-click modifier through Alt, Ctrl,
	-- Shift and Ctrl+Alt -- the same choice the minimap button's
	-- right-click tick menu and the /iopen slash commands make.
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

	local modButton = CreateFrame("Button", "IOPENModifierButton", glancePage, "BackdropTemplate")
	modButton:SetSize(150, 22)
	modButton:SetPoint("TOPRIGHT", glancePage, "TOPRIGHT", 0, 1)
	modButton:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
	})
	modButton:SetBackdropColor(0.10, 0.10, 0.11, 1)
	modButton:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
	local modLabel = modButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	modLabel:SetAllPoints(modButton)
	modLabel:SetTextColor(0.75, 0.72, 0.62)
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

	-- The footnote (v0.2.2), at the bottom of the At a Glance tab
	-- and nowhere else: the one statement that sums up what
	-- "average" means everywhere in the addon -- the rows on this
	-- tab and the bag tooltips' "(average*)" totals alike. Small
	-- and muted; it begins with "* " because the tooltips' asterisk
	-- points here. RefreshWindow reserves room under the list for
	-- it, so a long list grows the window instead of overrunning
	-- the footnote.
	local footnote = glancePage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	footnote:SetPoint("BOTTOMLEFT", glancePage, "BOTTOMLEFT", -10, 2)
	footnote:SetWidth(INFO_TEXT_W)
	footnote:SetJustifyH("LEFT")
	footnote:SetTextColor(0.62, 0.60, 0.52)
	footnote:SetText("* All prices are averages over the last 21 days. Disenchant values are expected values from the likely yields.")
	window._footnote = footnote

	do
		-- Measure the rendered text and drop the OLDEST entry until
		-- it fits the bounded region -- the list stays newest-first
		-- and nothing ever spills past the bottom edge.
		local parts = {}
		for _, e in ipairs(WHATS_NEW) do
			parts[#parts + 1] = "|cffffd200" .. e[1] .. "|r  " .. e[2]
		end
		while true do
			newsPage._text:SetText(table.concat(parts, "\n\n"))
			local h = newsPage._text:GetStringHeight()
			if not h or h == 0 or h <= INFO_TEXT_H or #parts <= 1 then break end
			parts[#parts] = nil
		end
		window._newsShown = #parts
	end
	aboutPage._text:SetText(BuildAboutText())

	local function ShowTab(which)
		local pages = { glance = glancePage, news = newsPage, about = aboutPage }
		local tabs = { glance = glanceTab, news = newsTab, about = aboutTab }
		for key, page in pairs(pages) do
			if key == which then page:Show() else page:Hide() end
		end
		for key, tab in pairs(tabs) do
			if key == which then
				tab.label:SetTextColor(1, 0.87, 0.60)
			else
				tab.label:SetTextColor(0.75, 0.72, 0.62)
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
		RefreshWindow()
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
		window._ShowTab("glance")
		window:Show()
	end
end

--------------------------------------------------------------------------
-- Minimap button (v0.1.1; the IRS/IDLE family pattern, hand-rolled,
-- no libraries). Three jobs (v0.2.0, Jason's design, settled
-- 2026-12-13): LEFT click opens/closes the window (on At a
-- Glance); RIGHT click opens a small tick menu choosing the
-- bag-click modifier; MIDDLE-press-and-drag is the move handle --
-- the button is registered for drag on the middle button only, so
-- a left drag can neither move it nor be mistaken for a click.
-- The angle is saved account-wide, as before.
-- The icon is the game's golden key (INV_Misc_Key_04 -- the same art
-- the .toc names, and the tooltip leads with the addon's short name
-- and version, so there is no keyring confusion); the family seal
-- is never button art.
-- Hideable from the At a Glance tab's tick (house rule, 2026-12-05);
-- /iopen is the way back in while it is hidden.
--------------------------------------------------------------------------
local MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Key_04"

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
-- The right-click tick menu: the four bag-click modifiers in a
-- small family-coloured list, a tick on the current one. Picking a
-- row sets the modifier through SetModifier (the same door the
-- cycle button and the slash commands use) and closes the menu;
-- right-clicking the button again, or Escape (UISpecialFrames),
-- closes it without a change.
--------------------------------------------------------------------------
local modifierMenu, modifierMenuRows = nil, {}

local function RefreshModifierMenu()
	if not modifierMenu then return end
	for key, row in pairs(modifierMenuRows) do
		if key == DB().modifier then row._check:Show() else row._check:Hide() end
	end
end

local function CreateModifierMenu()
	modifierMenu = CreateFrame("Frame", "IOPENModifierMenu", UIParent, "BackdropTemplate")
	modifierMenu:SetSize(180, 110)
	modifierMenu:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 8, right = 8, top = 8, bottom = 8 },
	})
	-- Family colours: Cavaliers crimson body, gold edge.
	modifierMenu:SetBackdropColor(0.23, 0.06, 0.05, 0.98)
	modifierMenu:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
	modifierMenu:SetFrameStrata("HIGH")
	modifierMenu:EnableMouse(true)
	modifierMenu:Hide()
	tinsert(UISpecialFrames, "IOPENModifierMenu")

	local menuTitle = modifierMenu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	menuTitle:SetPoint("TOPLEFT", 14, -10)
	menuTitle:SetText("Bag clicks use:")
	menuTitle:SetTextColor(1, 0.82, 0)

	local order = { "ALT", "CTRL", "SHIFT", "CTRLALT" }
	for i, key in ipairs(order) do
		local row = CreateFrame("Button", "IOPENModifierMenuRow" .. i, modifierMenu)
		row:SetSize(156, 18)
		row:SetPoint("TOPLEFT", 12, -28 - (i - 1) * 18)
		local check = row:CreateTexture(nil, "ARTWORK")
		check:SetSize(14, 14)
		check:SetPoint("LEFT", 0, 0)
		check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
		row._check = check
		local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		label:SetPoint("LEFT", check, "RIGHT", 4, 0)
		label:SetText(MODIFIER_LABEL[key])
		label:SetTextColor(0.92, 0.90, 0.84)
		row:SetScript("OnClick", function()
			SetModifier(key)
			modifierMenu:Hide()
		end)
		modifierMenuRows[key] = row
	end
	return modifierMenu
end

-- The anchor follows the door used: the minimap button's own
-- right click passes nothing and the menu hangs under the minimap
-- button, as always; a caller with its own frame (the Titan
-- fallback path) passes it and the menu hangs under that frame.
local function ToggleModifierMenu(anchor)
	if not modifierMenu then CreateModifierMenu() end
	if modifierMenu:IsShown() then
		modifierMenu:Hide()
	else
		RefreshModifierMenu()
		modifierMenu:ClearAllPoints()
		modifierMenu:SetPoint("TOPLEFT", anchor or minimapButton, "BOTTOMLEFT", -10, 0)
		modifierMenu:Show()
	end
end

local function CreateMinimapButton()
	if minimapButton then return minimapButton end
	minimapButton = CreateFrame("Button", "IOPENMinimapButton", Minimap)
	minimapButton:SetSize(32, 32)
	minimapButton:SetFrameStrata("MEDIUM")
	minimapButton:SetFrameLevel(8)
	-- The move handle is the MIDDLE button's drag; clicks are left
	-- (window) and right (tick menu) only.
	minimapButton:RegisterForDrag("MiddleButton")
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

	minimapButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("IOPEN " .. HeaderVersion())
		GameTooltip:AddLine("Left click: At a Glance", 1, 1, 1)
		GameTooltip:AddLine("Right click: choose bag-click modifier", 1, 1, 1)
		GameTooltip:AddLine("Middle-drag: move this button", 1, 1, 1)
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
		-- Settle at the final angle and clear the moved flag HERE,
		-- at the end of the drag itself: a middle drag's release can
		-- never produce a left click, so no later left click may
		-- inherit the flag and be swallowed as a "drag" (the care
		-- the old left-drag guard existed for, kept by construction
		-- now that left cannot drag at all).
		if minimapDragMoved then
			minimapDragMoved = false
			UpdateMinimapPosition()
		end
	end)
	minimapButton:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			-- The hover tooltip closes as the menu opens, so the
			-- menu never sits under it (Jason's hint, 2026-12-13).
			if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
			ToggleModifierMenu()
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
-- Titan Panel plugin (v0.3.0, optional; menu fixes v0.3.1;
-- label field swap v0.3.2): a
-- LibDataBroker object in the IGOLD family shape -- the same
-- guarded LibStub acquisition and NewDataObject registration
-- IGOLD's feed uses, so IOPEN loads and works identically when
-- Titan (or LDB) is absent: no object is created, nothing errors,
-- BugSack stays empty either way.
-- Jason's spec (settled 2026-12-13): the bar shows "IOPEN"; the
-- icon is the golden key, the SAME texture the minimap button uses
-- (MINIMAP_ICON) -- never the seal; LEFT click opens the window on
-- At a Glance through ToggleWindow, the very path the minimap
-- button's left click uses. The hover tooltip carries ONLY what
-- the addon is and its version: the short name and the version
-- read from the .toc, nothing else (v0.3.5-T: the family mirror
-- rule -- both button tooltips open with the short name + the
-- version, so the Titan button and the minimap button read as
-- two faces of the one addon; the full name still leads in
-- Titan's plugin list via FixTitanMenuText below).
--
-- RIGHT click (v0.3.1, after Jason's live smoke of 0.3.0 -- the
-- desk study read Titan Panel 9.3.7's own source, the version he
-- runs, beside IGOLD's shipped code):
-- Titan leaves LDB plugins to control their own menus, and its
-- current scheme is Titan_Menu.AddContextMenu(frame, generator)
-- (TitanMenu.lua): the menu opens AT the frame passed in -- the
-- Titan button itself, not up by the minimap -- the generator adds
-- the plugin's own items, and Titan then appends its standard
-- control vars itself (Show Icon / Show Label Text / Show Plugin
-- Text / Show Colored Text, Display on Right Side, Hide). IGOLD's
-- right click has run exactly this shape since its v0.2.2/v0.2.3;
-- IOPEN's generator adds the four bag-click modifiers as radios
-- (root:CreateRadio, the same call Titan's own selector helpers
-- make), each wired to SetModifier, the one door every modifier
-- surface uses. Before the menu opens, the hover tooltip is
-- hidden (IGOLD v0.2.3's live fix): Titan shows LDB hovers in its
-- own TitanPanelTooltip frame, and an unhidden tooltip sits over
-- the menu. Where Titan_Menu is absent (an older Titan, another
-- LDB display), the fallback is IOPEN's own tick menu, anchored
-- to the clicked frame -- the anchor follows the door used.
--
-- The plugin LIST entry (v0.3.1; field swap v0.3.2):
-- TitanLDB.lua builds the registry with menuText = obj.label
-- or the object name. With the label restored (see
-- RegisterTitan), the entry is born as the short name, and
-- FixTitanMenuText below rewrites the registry
-- Titan keeps (Titan_G.plugins.info[id], the very table the
-- button frame holds) to the full name whenever it is found
-- carrying anything else -- attempted after registration and on
-- every PLAYER_ENTERING_WORLD, so no build of the registry can
-- leave the short name in Titan's plugin list, its config page
-- or the right-click menu's title. The bar itself never reads
-- menuText (it renders the object's label), so the lists carry
-- the full name while the bar shows the label, like the rest of
-- the family. The category comes from the .toc's
-- X-Category (TitanLDB reads it via the tocname lookup; IGOLD
-- carries "Information" there) -- see IOPEN.toc.
--------------------------------------------------------------------------
local titanObject = nil

local function BuildTitanTooltip(tooltip)
	if not tooltip or not tooltip.AddLine then return end
	tooltip:AddLine("IOPEN " .. HeaderVersion())
end
IOPEN.BuildTitanTooltip = BuildTitanTooltip

-- IGOLD v0.2.3's exact pair of hides, guarded the same way: Titan's
-- own hover frame first, then the plain GameTooltip other LDB
-- displays use.
local function HideHoverTooltips()
	local titanTooltip = TitanPanelTooltip
	if titanTooltip and type(titanTooltip.Hide) == "function" then
		titanTooltip:Hide()
	end
	local gameTooltip = GameTooltip
	if gameTooltip and type(gameTooltip.Hide) == "function" then
		gameTooltip:Hide()
	end
end

local TITAN_MODIFIER_ORDER = { "ALT", "CTRL", "SHIFT", "CTRLALT" }

-- The generator Titan_Menu.AddContextMenu calls with the plugin
-- frame and the menu's root description: our items only -- Titan
-- appends its standard control vars after us. One radio per
-- modifier, ticked on the current one, each selecting through
-- SetModifier exactly as the minimap tick menu's rows do.
local function TitanMenuGenerator(frame, root)
	if not root then return end
	local titanMenu = Titan_Menu
	if titanMenu and type(titanMenu.AddText) == "function" then
		titanMenu.AddText(root, "Bag clicks use:")
	end
	if type(root.CreateRadio) ~= "function" then return end
	for _, key in ipairs(TITAN_MODIFIER_ORDER) do
		root:CreateRadio(MODIFIER_LABEL[key],
			function() return DB().modifier == key end,
			function() SetModifier(key) end)
	end
end
IOPEN.TitanMenuGenerator = TitanMenuGenerator

local function OnTitanClick(frame, button)
	if button == "RightButton" then
		HideHoverTooltips()
		local titanMenu = Titan_Menu
		if type(titanMenu) == "table" and type(titanMenu.AddContextMenu) == "function" then
			-- Never two menus at once: our own tick menu closes
			-- as Titan's opens.
			if modifierMenu and modifierMenu:IsShown() then modifierMenu:Hide() end
			titanMenu.AddContextMenu(frame, TitanMenuGenerator)
			return
		end
		-- Fallback: our own tick menu under the clicked frame.
		ToggleModifierMenu(frame)
	else
		ToggleWindow()
	end
end

-- Rewrite the menu entry Titan registered for this plugin to the
-- full name (see the section header). Fully guarded: a silent
-- no-op wherever Titan or its registry is not there yet, so it is
-- safe to attempt at registration time and on every world entry;
-- the first attempt that finds the registry lands it, and later
-- attempts find it already correct.
local function FixTitanMenuText()
	local plugins = Titan_G and Titan_G.plugins
	local info = plugins and plugins.info
	local registry = info and info[IOPEN.FULLNAME]
	if type(registry) ~= "table" then return end
	if registry.menuText ~= IOPEN.FULLNAME then
		registry.menuText = IOPEN.FULLNAME
	end
	if registry.menuText_NC ~= IOPEN.FULLNAME then
		registry.menuText_NC = IOPEN.FULLNAME
	end
end
IOPEN.FixTitanMenuText = FixTitanMenuText

local function RegisterTitan()
	if titanObject then return titanObject end
	if not LibStub then return end -- LibStub is a callable table, not a function
	local ok, LDB = pcall(LibStub, "LibDataBroker-1.1", true)
	if not ok or not LDB or not LDB.NewDataObject then return end
	local existing = LDB.GetDataObjectByName and LDB:GetDataObjectByName(IOPEN.FULLNAME)
	if existing then
		titanObject = existing
		FixTitanMenuText()
		return titanObject
	end
	-- TitanLDB looks up this plugin's .toc metadata (Version,
	-- Notes) under obj.tocname or the object name; the object name
	-- is the full display name, not the folder name, so without
	-- tocname every lookup misses (the IGOLD lesson).
	-- The name rides in the LABEL, with NO text field (v0.3.2,
	-- reversing v0.3.1 on Jason's root-cause: "builder took out
	-- the wrong IOPEN"). v0.3.1 removed the label to kill the
	-- doubled bar name -- but the label is the field Titan's
	-- Show Label Text control governs, and with no label the
	-- control had nothing to attach to: its tick sat ticked in
	-- one of Jason's screenshots and unticked in the other, same
	-- menu, same session. The desk check against Titan 9.3.7's
	-- composer (TitanLDB.lua's UpdateButton, read in source)
	-- settles what the fields render: the ": " separator is
	-- appended to ANY non-empty label without ever consulting
	-- the text, so a label with the text absent and a label
	-- with text = "" render identically -- the field is
	-- therefore ABSENT, the minimal honest form the composer
	-- supports -- and the bar shows the label followed by
	-- Titan's separator with nothing after it: the same ": "
	-- every label-carrying plugin wears (IGOLD renders
	-- "IGOLD: <its gold figure>"; IOPEN has no figure, its
	-- name is the whole content). What the swap buys back:
	-- Show Label Text ticks honestly against a real label
	-- (unticked, the bar shows the golden key alone), and
	-- TitanLDB's menuText = obj.label or name is born as the
	-- short name -- exactly the case FixTitanMenuText exists
	-- to correct, the IGOLD-channel mechanism, unchanged.
	local okObj, obj = pcall(LDB.NewDataObject, LDB, IOPEN.FULLNAME, {
		type = "data source",
		tocname = ADDON,
		label = "IOPEN",
		icon = MINIMAP_ICON,
		OnClick = function(frame, button) OnTitanClick(frame, button) end,
		OnTooltipShow = function(tooltip) BuildTitanTooltip(tooltip) end,
	})
	if okObj and obj then titanObject = obj end
	if titanObject then FixTitanMenuText() end
	return titanObject
end
IOPEN.RegisterTitan = RegisterTitan

--------------------------------------------------------------------------
-- In-bag modifier-click fallback (Molinari-style): hold the chosen
-- modifier and hover a bag item; a secure overlay arms over it and the
-- modified click does the deed. Default Alt; /iopen ctrl, /iopen shift
-- or /iopen ctrlalt changes it. The overlay only exists while the
-- modifier is held, out of combat.
--------------------------------------------------------------------------
-- (MODIFIER_LABEL is declared near the top of the file -- the At a
-- Glance cycle button, the tick menu and the tooltip hint use it too.)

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
		-- here means the world changed between the two reads --
		-- an anomaly, noted as such.
		if type(action.spell) ~= "number" or not SpellKnown(action.spell) then
			NoteAnomaly("overlay-arm-refused", tostring(action.spell))
			DisarmButton(button)
			return false
		end
		button:SetAttribute("target-bag", bag)
		button:SetAttribute("target-slot", slot)
		button:SetAttribute("spell", action.spell)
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
		NoteAnomaly("overlay-arm-unknown-kind", tostring(action.kind))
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
		RegisterTitan()
		local db = DB()
		-- What's New pattern (IRS shape): ONE chat line on the first
		-- login after an update, account-wide, fresh installs silent.
		if db.seenVersion == nil then
			db.seenVersion = IOPEN.VERSION
		elseif db.seenVersion ~= IOPEN.VERSION then
			Print("updated to " .. IOPEN.VERSION .. " -- " .. IOPEN.WHATSNEW)
			db.seenVersion = IOPEN.VERSION
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		-- Titan registers its plugins around its own world entry;
		-- with Titan in our OptionalDeps its handlers are in place
		-- before ours, so by now the registry exists to be renamed.
		-- Guarded and idempotent -- see FixTitanMenuText.
		FixTitanMenuText()
	elseif event == "SKILL_LINES_CHANGED" then
		RefreshSkills()
		if window and window:IsShown() then RefreshWindow() end
	elseif event == "BAG_UPDATE_DELAYED" then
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
		Print(IOPEN.FULLNAME .. " (IOPEN) " .. IOPEN.VERSION)
		Print("/iopen -- show or hide the window (it opens on At a Glance).")
		Print("/iopen alt, ctrl, shift or ctrlalt -- choose the modifier for clicking items in your bags (now: " .. MODIFIER_LABEL[db.modifier] .. ").")
		Print("Minimap button: left-click it for the window, right-click it to choose the bag-click modifier, middle-drag it to move it; hide it with 'Show the minimap button' at the top of the At a Glance tab.")
		Print("Hover an item in your bags to see its numbers on its tooltip. In the At a Glance tab, click a row, then click the item in your bags. In your bags, hold your chosen modifier and click an item once to do it in one click.")
	else
		Print("Unknown option. /iopen help lists the options.")
	end
end
