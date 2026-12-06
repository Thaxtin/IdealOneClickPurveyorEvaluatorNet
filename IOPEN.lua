-- Ideal One-Click Purveyor, Evaluator & Net (IOPEN)
-- One window, three sections -- disenchant items, lockboxes, Comprehension
-- scrolls -- listing what is in your bags right now. A plain left click on
-- a row does the deed: one click, one item. Beside each item sits ONE
-- comparison number: its average auction price (Auctionator's mean), with
-- the vendor price as a quiet fallback when there is no auction data.
-- Disenchant rows also show the expected value of what the disenchant
-- yields, where verified yield data exists (see Data.lua).
--
-- Build pattern (verified in the 2026-12-05 virtual-container research):
-- SecureActionButtonTemplate buttons, attributes armed out of combat
-- only, refresh on BAG_UPDATE_DELAYED, deferred rebuild on
-- PLAYER_REGEN_ENABLED, and a stale-slot check on every click (copied
-- from Disenchant Helper) so a click can never hit the wrong item.
local ADDON, IOPEN = ...

IOPEN.VERSION = "0.1.3"
IOPEN.FULLNAME = "Ideal One-Click Purveyor, Evaluator & Net"
IOPEN.WHATSNEW = "Fixed: clicking an item in the window now works -- the buttons were armed with spell numbers instead of spell names."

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
-- Bag-click modifier names (used by the window's options strip, the
-- in-bag fallback and the slash command alike).
--------------------------------------------------------------------------
local MODIFIER_PREFIX = { ALT = "alt-", CTRL = "ctrl-", SHIFT = "shift-", CTRLALT = "alt-ctrl-" }
local MODIFIER_LABEL = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", CTRLALT = "Ctrl+Alt" }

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
local function ItemInfo(itemID)
	if not itemID then return nil end
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not getInfo then return nil end
	local name, _, quality, ilvl, _, _, _, _, equipLoc, texture, sellPrice, classID = getInfo(itemID)
	if not name then return nil end
	return name, quality, ilvl, sellPrice, classID, equipLoc, texture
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

local function Money(copper)
	if not copper or copper <= 0 then return nil end
	if GetCoinTextureString then return GetCoinTextureString(copper) end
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
		if ok and type(result) == "number" and result > 0 then value = result end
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
-- Returns an action table or nil. Only actions the player can actually
-- perform are returned -- the window never offers a click that cannot
-- work.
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
	if SpellKnown(SPELL_DISENCHANT) then
		if IOPEN.DisenchantableExtra[itemID] then
			return { section = "disenchant", kind = "spell", spell = SPELL_DISENCHANT }
		end
		if IOPEN.NoDisenchant[itemID] then return nil end
		local _, quality, ilvl, _, classID, equipLoc, _ = ItemInfo(itemID)
		if not quality then return nil end
		local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
		local armorClass = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
		if quality < 2 or quality > 4 then return nil end
		if classID ~= weaponClass and classID ~= armorClass then return nil end
		if equipLoc == "INVTYPE_BODY" then return nil end -- shirts
		if C_Item and C_Item.IsCosmeticItem and C_Item.IsCosmeticItem(itemID) then return nil end
		return { section = "disenchant", kind = "spell", spell = SPELL_DISENCHANT }
	end

	return nil
end

--------------------------------------------------------------------------
-- Row text: the comparison, in one short line.
--------------------------------------------------------------------------
local function RowText(itemID, action)
	local price, isAverage = ComparisonPrice(itemID)
	local parts = {}
	if action.section == "disenchant" then
		local _, quality, ilvl, _, classID = ItemInfo(itemID)
		local deValue = quality and ExpectedDisenchantValue(itemID, quality, ilvl, classID)
		if price then parts[#parts + 1] = (isAverage and "AH " or "Vendor ") .. Money(price) end
		if deValue then parts[#parts + 1] = "DE ~" .. Money(deValue) end
		if quality == 3 and itemID >= 200000 then
			parts[#parts + 1] = "DE value unknown"
		end
	elseif action.section == "lockboxes" then
		if price then parts[#parts + 1] = (isAverage and "AH " or "Vendor ") .. Money(price) end
		if action.kind == "spell" then
			parts[#parts + 1] = "Pick Lock " .. action.required
		elseif action.kind == "key" then
			local keyName = ItemInfo(action.keyID)
			parts[#parts + 1] = "Key: " .. (keyName or "key")
		else
			parts[#parts + 1] = "Click to open"
		end
	elseif action.section == "scrolls" then
		if price then parts[#parts + 1] = (isAverage and "AH " or "Vendor ") .. Money(price) end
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
				GameTooltip:AddLine("Expected disenchant value: ~" .. Money(deValue), 1, 0.82, 0)
			elseif quality == 3 and itemID >= 200000 then
				GameTooltip:AddLine("This Forever rare has no verified disenchant yield data.", 1, 0.65, 0.2)
			end
			GameTooltip:AddLine("Click to disenchant.", 0.6, 0.6, 0.6)
		elseif action.section == "lockboxes" then
			local price, isAverage = ComparisonPrice(itemID)
			if price then
				GameTooltip:AddLine((isAverage and "Average auction price (unopened): " or "Vendor price (no auction data): ") .. Money(price), 1, 0.82, 0)
			end
			GameTooltip:AddLine("Lockpicking skill needed: " .. action.required, 1, 1, 1)
			if action.kind == "key" then
				local keyName = ItemInfo(action.keyID)
				GameTooltip:AddLine("Click to use " .. (keyName or "your key") .. " on this box.", 0.6, 0.6, 0.6)
			elseif action.kind == "itemself" then
				GameTooltip:AddLine("Unlocked -- click to open.", 0.6, 0.6, 0.6)
			else
				GameTooltip:AddLine("Click to pick the lock.", 0.6, 0.6, 0.6)
			end
		elseif action.section == "scrolls" then
			local price, isAverage = ComparisonPrice(itemID)
			if price then
				GameTooltip:AddLine((isAverage and "Average auction price: " or "Vendor price (no auction data): ") .. Money(price), 1, 0.82, 0)
			end
			GameTooltip:AddLine("Deciphering turns this into a random scroll of its tier (rank " .. action.tier .. ").", 1, 1, 1)
			GameTooltip:AddLine("Click to comprehend.", 0.6, 0.6, 0.6)
		end
	end
	GameTooltip:Show()
end

--------------------------------------------------------------------------
-- Arming a secure button. Attributes are set ONLY out of combat.
-- The stale-slot PreClick check (Disenchant Helper's pattern): the click
-- first re-reads the bag slot; if it no longer holds the item the button
-- was armed for, the click is swallowed and the button disarmed.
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
			DisarmButton(button)
			return false
		end
		button:SetAttribute("type", "spell")
		button:SetAttribute("type1", "spell")
		button:SetAttribute("spell", spellName)
		button:SetAttribute("item", nil)
	elseif action.kind == "key" then
		button:SetAttribute("type", "item")
		button:SetAttribute("type1", "item")
		button:SetAttribute("item", "item:" .. action.keyID)
		button:SetAttribute("spell", nil)
	elseif action.kind == "itemself" then
		button:SetAttribute("type", "item")
		button:SetAttribute("type1", "item")
		button:SetAttribute("item", bag .. " " .. slot)
		button:SetAttribute("spell", nil)
	end
	button:SetAttribute("target-bag", bag)
	button:SetAttribute("target-slot", slot)
	button:SetAttribute("target-item", bag .. " " .. slot)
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
	button._bag, button._slot, button._itemID, button._action = nil, nil, nil, nil
end

local function StaleCheck(self)
	local bag, slot, itemID = self._bag, self._slot, self._itemID
	if not bag then return end
	local link = BagItemLink(bag, slot)
	if ItemIDFromLink(link) ~= itemID then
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
-- The window: one frame, three sections.
--------------------------------------------------------------------------
local SECTIONS = {
	{ key = "disenchant", title = "Disenchant" },
	{ key = "lockboxes", title = "Lockboxes" },
	{ key = "scrolls", title = "Comprehension scrolls" },
}

local window, rows = nil, {}
local headers = {}

local function GetRow(index)
	if rows[index] then return rows[index] end
	local button = CreateFrame("Button", "IOPENRow" .. index, window, "SecureActionButtonTemplate")
	button:SetHeight(22)
	button:RegisterForClicks("AnyUp")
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
				local action = Classify(bag, slot, itemID)
				if action then
					local name, quality, _, _, _, _, texture = ItemInfo(itemID)
					if name then
						local count = BagItemCount(bag, slot)
						found[action.section][#found[action.section] + 1] = {
							bag = bag, slot = slot, itemID = itemID, action = action,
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
	-- Keep the options strip honest: it always shows the saved state.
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
	local y = -34
	local rowIndex = 0
	local anyRows = false
	for _, section in ipairs(SECTIONS) do
		local list = found[section.key]
		local header = headers[section.key]
		if #list > 0 then
			anyRows = true
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", window, "TOPLEFT", 12, y)
			header:SetText(section.title)
			header:Show()
			y = y - 16
			for _, entry in ipairs(list) do
				rowIndex = rowIndex + 1
				local button = GetRow(rowIndex)
				button:ClearAllPoints()
				button:SetPoint("TOPLEFT", window, "TOPLEFT", 10, y)
				button:SetPoint("TOPRIGHT", window, "TOPRIGHT", -10, y)
				local armed = ArmButton(button, entry.bag, entry.slot, entry.itemID, entry.action)
				button._icon:SetTexture(entry.texture or 134400)
				local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
				-- A row ArmButton refused to arm (no spell name) shows
				-- greyed, with no action text: it must not look clickable.
				local hex = armed and (color and color.hex or "|cffffffff") or "|cff808080"
				local countText = entry.count and entry.count > 1 and (" x" .. entry.count) or ""
				local right = armed and RowText(entry.itemID, entry.action) or ""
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
		window._emptyText:SetPoint("TOPLEFT", window, "TOPLEFT", 12, y)
		window._emptyText:Show()
		y = y - 18
	else
		window._emptyText:Hide()
	end
	-- +30 over the content height leaves room for the options strip
	-- anchored to the bottom of the window.
	window:SetHeight(math.max(100, -y + 42))
end

local ApplyMinimapVisibility -- forward declaration (minimap section below)

local function CreateWindow()
	window = CreateFrame("Frame", "IOPENFrame", UIParent, "BackdropTemplate")
	window:SetSize(360, 120)
	window:SetPoint("CENTER")
	window:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 8, right = 8, top = 8, bottom = 8 },
	})
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", function(self) self:StartMoving() end)
	window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	window:Hide()
	tinsert(UISpecialFrames, "IOPENFrame")

	local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -12)
	title:SetText(IOPEN.FULLNAME .. " (IOPEN)")

	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	for _, section in ipairs(SECTIONS) do
		local header = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		header:SetText(section.title)
		header:Hide()
		headers[section.key] = header
	end

	local empty = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	empty:SetText("Nothing to process right now.")
	empty:Hide()
	window._emptyText = empty

	-- Options strip (v0.1.1): the smallest honest options spot, at the
	-- bottom of the window. Two controls, both wired: the minimap
	-- button tick (house rule, 2026-12-05: every Ideal minimap button
	-- can be hidden from the options; /iopen is the way back in) and
	-- a button stepping the bag-click modifier through Alt, Ctrl,
	-- Shift and Ctrl+Alt -- the same choice the /iopen slash
	-- commands make.
	local options = CreateFrame("Frame", nil, window)
	options:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 10, 8)
	options:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -10, 8)
	options:SetHeight(24)

	local minimapCheck = CreateFrame("CheckButton", "IOPENMinimapCheck", options, "UICheckButtonTemplate")
	minimapCheck:SetSize(24, 24)
	minimapCheck:SetPoint("LEFT", options, "LEFT", 0, 0)
	minimapCheck:SetChecked(DB().minimapShow)
	minimapCheck:SetScript("OnClick", function(self)
		DB().minimapShow = self:GetChecked() and true or false
		ApplyMinimapVisibility()
	end)
	local minimapLabel = options:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	minimapLabel:SetPoint("LEFT", minimapCheck, "RIGHT", 2, 0)
	minimapLabel:SetText("Show the minimap button")
	window._minimapCheck = minimapCheck

	local modButton = CreateFrame("Button", "IOPENModifierButton", options, "UIPanelButtonTemplate")
	modButton:SetSize(118, 22)
	modButton:SetPoint("RIGHT", options, "RIGHT", 0, 1)
	modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[DB().modifier])
	modButton:SetScript("OnClick", function(self)
		local order = { "ALT", "CTRL", "SHIFT", "CTRLALT" }
		for i, key in ipairs(order) do
			if key == DB().modifier then
				DB().modifier = order[i % #order + 1]
				break
			end
		end
		self:SetText("Bag clicks: " .. MODIFIER_LABEL[DB().modifier])
		Print("Bag clicks now use " .. MODIFIER_LABEL[DB().modifier] .. " + click.")
	end)
	window._modButton = modButton

	window:SetScript("OnShow", RefreshWindow)
	return window
end

local function ToggleWindow()
	if not window then CreateWindow() end
	if window:IsShown() then window:Hide() else window:Show() end
end

--------------------------------------------------------------------------
-- What's New & About (v0.1.2; Jason's low-GUI rule, HQ 2026-12-05):
-- a low-GUI addon with no real panel carries its What's New and
-- About tabs in a small two-tab window of its own, opened by MIDDLE
-- or RIGHT click on the minimap button. Left click keeps its family
-- job (open/close the container window above). The family shape
-- follows IRS/IDLE: crimson-and-gold house colours (gold edge
-- 0.85/0.65/0.25, deep red-brown faces), gold version headings,
-- flowing GameFontNormal text, static text only on the About page.
--------------------------------------------------------------------------

-- What's New entries: newest first, capped at what fits the page.
-- The words match the CHANGELOG.md section for each version, so the
-- two never drift (house rule: same words).
local WHATS_NEW = {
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
		.. "One window that gathers the disenchant items, lockboxes and Comprehension scrolls in your bags and processes each with a single click, showing its average auction price for WoW Forever.\n\n"
		.. "MIT License — Copyright (c) 2026 Thaxtin\n\n"
		.. "Questions or bugs: leave a comment on this addon's CurseForge page.\n\n"
		.. "|cffffd200Other Ideal addons:|r\n"
		.. "Ideal Reminder System (IRS) — Lightweight buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.\n\n"
		.. "Ideal Dungeon Level Explorer (IDLE) — dungeon timing at a glance: the level you can pick up all of its quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).\n\n"
		.. "|cffffd200Notes:|r\n"
		.. "Open the window with /iopen or the golden key minimap button. In the window, a plain click on an item disenchants it, opens it, or comprehends it — one click, one item. Hold Alt and click an item in your bags to do the same without opening the window (/iopen alt, ctrl, shift or ctrlalt changes the modifier).\n\n"
		.. "What changed in each build: see the What's New tab."
end

local infoWindow = nil

local function CreateInfoWindow()
	infoWindow = CreateFrame("Frame", "IOPENInfoFrame", UIParent, "BackdropTemplate")
	infoWindow:SetSize(380, 330)
	infoWindow:SetPoint("CENTER")
	infoWindow:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 8, right = 8, top = 8, bottom = 8 },
	})
	-- Family colours: Cavaliers crimson body, gold edge.
	infoWindow:SetBackdropColor(0.23, 0.06, 0.05, 0.95)
	infoWindow:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
	infoWindow:SetMovable(true)
	infoWindow:EnableMouse(true)
	infoWindow:RegisterForDrag("LeftButton")
	infoWindow:SetScript("OnDragStart", function(self) self:StartMoving() end)
	infoWindow:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	infoWindow:Hide()
	tinsert(UISpecialFrames, "IOPENInfoFrame")

	local title = infoWindow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -12)
	title:SetText(IOPEN.FULLNAME)
	title:SetTextColor(1, 0.82, 0)

	local version = infoWindow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	version:SetPoint("TOP", title, "BOTTOM", 0, -2)
	version:SetText("Version " .. IOPEN.VERSION)
	version:SetTextColor(0.75, 0.72, 0.62)

	local close = CreateFrame("Button", nil, infoWindow, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	local function MakePage()
		local page = CreateFrame("Frame", nil, infoWindow)
		page:SetPoint("TOPLEFT", 22, -54)
		page:SetPoint("BOTTOMRIGHT", -22, 42)
		local text = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		text:SetPoint("TOPLEFT", 0, 0)
		text:SetWidth(336)
		text:SetJustifyH("LEFT")
		text:SetTextColor(0.92, 0.90, 0.84)
		page._text = text
		page:Hide()
		return page
	end
	local newsPage = MakePage()
	local aboutPage = MakePage()
	do
		local parts = {}
		for _, e in ipairs(WHATS_NEW) do
			parts[#parts + 1] = "|cffffd200" .. e[1] .. "|r  " .. e[2]
		end
		newsPage._text:SetText(table.concat(parts, "\n\n"))
	end
	aboutPage._text:SetText(BuildAboutText())
	infoWindow._newsPage = newsPage
	infoWindow._aboutPage = aboutPage

	-- Tabs in IDLE's house tab shape: hairline gold edge, deep
	-- red-brown face, pale-gold label, brighter gold when selected.
	local function InfoTabButton(text, x, name)
		local b = CreateFrame("Button", name, infoWindow, "BackdropTemplate")
		b:SetSize(118, 22)
		b:SetPoint("BOTTOMLEFT", infoWindow, "BOTTOMLEFT", x, 10)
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
	local newsTab = InfoTabButton("What's New", 30, "IOPENInfoWhatsNewTab")
	local aboutTab = InfoTabButton("About", 152, "IOPENInfoAboutTab")
	infoWindow._newsTab = newsTab
	infoWindow._aboutTab = aboutTab

	local function ShowInfoTab(which)
		local news = (which == "news")
		if news then newsPage:Show() else newsPage:Hide() end
		if news then aboutPage:Hide() else aboutPage:Show() end
		newsTab.label:SetTextColor(0.75, 0.72, 0.62)
		aboutTab.label:SetTextColor(0.75, 0.72, 0.62)
		if news then
			newsTab.label:SetTextColor(1, 0.87, 0.60)
		else
			aboutTab.label:SetTextColor(1, 0.87, 0.60)
		end
		infoWindow._tab = which
	end
	infoWindow._ShowTab = ShowInfoTab
	newsTab:SetScript("OnClick", function() ShowInfoTab("news") end)
	aboutTab:SetScript("OnClick", function() ShowInfoTab("about") end)
	ShowInfoTab("news")
	return infoWindow
end

local function ToggleInfoWindow()
	if not infoWindow then CreateInfoWindow() end
	if infoWindow:IsShown() then
		infoWindow:Hide()
	else
		infoWindow._ShowTab("news")
		infoWindow:Show()
	end
end
IOPEN.ToggleInfoWindow = ToggleInfoWindow

--------------------------------------------------------------------------
-- Minimap button (v0.1.1; the IRS/IDLE family pattern, hand-rolled,
-- no libraries): left click opens/closes the window (v0.1.2: middle
-- or right click opens the What's New & About window); drag moves
-- the button around the minimap edge; the angle is saved
-- account-wide.
-- The icon is the game's golden key (INV_Misc_Key_04 -- the same art
-- the .toc names, and the tooltip names the addon in full, so there
-- is no keyring confusion); the family seal is never button art.
-- Hideable from the options strip in the window (house rule,
-- 2026-12-05); /iopen is the way back in while it is hidden.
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

local function CreateMinimapButton()
	if minimapButton then return minimapButton end
	minimapButton = CreateFrame("Button", "IOPENMinimapButton", Minimap)
	minimapButton:SetSize(32, 32)
	minimapButton:SetFrameStrata("MEDIUM")
	minimapButton:SetFrameLevel(8)
	minimapButton:RegisterForDrag("LeftButton")
	minimapButton:RegisterForClicks("LeftButtonUp", "MiddleButtonUp", "RightButtonUp")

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
		GameTooltip:SetText(IOPEN.FULLNAME)
		GameTooltip:AddLine("Left-click: open or close the window", 1, 1, 1)
		GameTooltip:AddLine("Middle-click: What's New & About", 1, 1, 1)
		GameTooltip:AddLine("Drag: move button", 1, 1, 1)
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
	end)
	minimapButton:SetScript("OnClick", function(self, button)
		if button == "MiddleButton" or button == "RightButton" then
			-- Low-GUI rule (2026-12-05): middle/right click opens
			-- the What's New & About window.
			ToggleInfoWindow()
			return
		end
		-- A drag that actually moved the button is not a click.
		if minimapDragMoved then minimapDragMoved = false; return end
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
-- (MODIFIER_PREFIX / MODIFIER_LABEL are declared near the top of the
-- file -- the window's options strip uses them too.)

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
	overlay:RegisterForClicks("AnyUp")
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

local function ArmOverlay(bag, slot, itemID, action)
	if InCombatLockdown() then return end
	local prefix = MODIFIER_PREFIX[DB().modifier] or "alt-"
	for _, p in pairs(MODIFIER_PREFIX) do
		overlay:SetAttribute(p .. "type1", nil)
	end
	ArmButton(overlay, bag, slot, itemID, action)
	-- ArmButton sets the plain type1; the overlay fires on the modified
	-- click instead, so move the action onto the modifier attribute.
	-- If ArmButton disarmed instead (no spell name), type1 is nil and
	-- there is nothing to move: leave the overlay unarmed.
	local kind = overlay:GetAttribute("type1")
	if not kind then return end
	overlay:SetAttribute("type", nil)
	overlay:SetAttribute("type1", nil)
	overlay:SetAttribute(prefix .. "type1", kind)
	overlayTarget = bag .. ":" .. slot .. ":" .. itemID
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
	local focus = GetMouseFocus and GetMouseFocus()
	local bag, slot
	if focus and focus.GetName and focus.GetParent then
		local name = focus:GetName() or ""
		if name:match("^ContainerFrame%d+Item%d+$") then
			bag = focus:GetParent():GetID()
			slot = focus:GetID()
		end
	end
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
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		RefreshSkills()
		CreateMinimapButton()
		local db = DB()
		-- What's New pattern (IRS shape): ONE chat line on the first
		-- login after an update, account-wide, fresh installs silent.
		if db.seenVersion == nil then
			db.seenVersion = IOPEN.VERSION
		elseif db.seenVersion ~= IOPEN.VERSION then
			Print("updated to " .. IOPEN.VERSION .. " -- " .. IOPEN.WHATSNEW)
			db.seenVersion = IOPEN.VERSION
		end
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
		db.modifier = msg:upper()
		Print("Bag clicks now use " .. MODIFIER_LABEL[db.modifier] .. " + click.")
		if window and window._modButton then
			window._modButton:SetText("Bag clicks: " .. MODIFIER_LABEL[db.modifier])
		end
	elseif msg == "help" then
		Print(IOPEN.FULLNAME .. " (IOPEN) " .. IOPEN.VERSION)
		Print("/iopen -- show or hide the window.")
		Print("/iopen alt, ctrl, shift or ctrlalt -- choose the modifier for clicking items in your bags (now: " .. MODIFIER_LABEL[db.modifier] .. ").")
		Print("Minimap button: the golden key opens or closes the window; middle-click or right-click it for What's New & About; hide it with 'Show the minimap button' in the options at the bottom of the window.")
		Print("In the window, a plain click on an item disenchants it, opens it, or comprehends it -- one click, one item.")
	else
		Print("Unknown option. /iopen help lists the options.")
	end
end
