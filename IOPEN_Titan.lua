-- Ideal One-Click Purveyor, Evaluator & Net (IOPEN) -- Titan Panel piece.
-- IOPEN_Titan.lua
--
-- The Titan Panel / LibDataBroker integration lives in its own file
-- (family rule, 2026-12-15; split out of IOPEN.lua in v0.3.6, the
-- IGOLD <Addon>_Titan.lua shape). It is NOT a load-on-demand addon:
-- this file sits in the same addon folder, is listed in IdealOneClickPurveyorEvaluatorNet.toc
-- like any other file, and loads with the addon at login -- the
-- addon still shows as ONE line in the AddOns list. The separation
-- is organisation: if a fault has nothing to do with Titan, it is
-- not in this file; if it does, this is exactly the file it is in.
--
-- This file reads no game state of its own: the bar label, tooltip
-- content and click behaviour all pull from the core's functions
-- (IOPEN.ToggleWindow, IOPEN.ToggleModifierMenu, IOPEN.SetModifier,
-- IOPEN.HeaderVersion, IOPEN.CurrentModifier, IOPEN.MODIFIER_LABEL,
-- IOPEN.CountsLine, IOPEN.MINIMAP_ICON), so there is one source of
-- truth and the two
-- surfaces can never disagree. It is self-guarded: when LibStub /
-- LibDataBroker (or Titan) is absent, RegisterTitan registers
-- nothing and no code path runs -- the guard is the plain presence
-- check plus the pcall acquisition, exactly as shipped since
-- v0.3.0. LibStub is a callable table on this client, never a
-- function, so no type(LibStub) check belongs here.

local ADDON, IOPEN = ...

--------------------------------------------------------------------------
-- Titan Panel plugin (v0.3.0, optional; menu fixes v0.3.1;
-- label field swap v0.3.2; split into this file in v0.3.6): a
-- LibDataBroker object in the IGOLD family shape -- the same
-- guarded LibStub acquisition and NewDataObject registration
-- IGOLD's feed uses, so IOPEN loads and works identically when
-- Titan (or LDB) is absent: no object is created, nothing errors,
-- BugSack stays empty either way.
-- Jason's spec (settled 2026-12-13): the bar shows "IOPEN"; the
-- icon is the golden key, the SAME texture the minimap button uses
-- (IOPEN.MINIMAP_ICON) -- never the seal; LEFT click opens the window on
-- At a Glance through IOPEN.ToggleWindow, the very path the minimap
-- button's left click uses. The hover tooltip OPENS with the
-- short name and the version read from the .toc (v0.3.5: the
-- family mirror rule -- both button tooltips open that way, so
-- the Titan button and the minimap button read as two faces of
-- the one addon; the full name still leads in Titan's plugin
-- list via FixTitanMenuText below). v0.3.15 (Thaxtin's call,
-- 2026-12-19): below the opening line the tooltip carries the
-- container's headline -- the At a Glance section counts from
-- the same scan the panel runs -- and the left/right click
-- instructions, so the button says what it does and what your
-- bags hold before you ever click. The full priced list stays
-- the panel's job, one left click away.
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
-- IOPEN's generator adds its Open entry and the four modifier
-- radios (restored 2026-12-22 on Thaxtin's ruling: the 1.0.1
-- conformance removal was never approved), and Titan appends
-- its standard block after them.
-- Before the menu opens, the hover tooltip is hidden (IGOLD
-- v0.2.3's live fix): Titan shows LDB hovers in its own
-- TitanPanelTooltip frame, and an unhidden tooltip sits over
-- the menu. Where Titan_Menu is absent (an older Titan, another
-- LDB display), right click hides the hover and does nothing
-- else, the core's own tick menu opens under the clicked
-- frame instead, so right click always reaches the options.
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
-- the family.
--
-- The category (v0.3.10): the .toc carries NO X-Category line --
-- TitanLDB resolves the registry category as (the .toc
-- X-Category, mapped) OR the LDB object's own category field,
-- so a .toc line would win over the object. The object below is
-- born with category = "Ideal", the family's own heading, and
-- EnsureIdealCategory gives that heading a home in Titan's
-- plugin menu.
--------------------------------------------------------------------------
local titanObject = nil

local function BuildTitanTooltip(tooltip)
	if not tooltip or not tooltip.AddLine then return end
	tooltip:AddLine("|cffffd200IOPEN " .. IOPEN.HeaderVersion() .. "|r")
	-- The information block (SOP §19) is the core's one shared
	-- construction, so this tooltip and the minimap button's
	-- carry the same counts in the same words.
	if IOPEN.CountsLine then
		tooltip:AddLine(IOPEN.CountsLine())
	end
	tooltip:AddLine("|cffb3b3b3Left click: toggle panel|r")
	tooltip:AddLine("|cffb3b3b3Right click: Options|r") -- Thaxtin's standard wording (2026-12-19): the hover is on the button, so the line names neither Titan nor the button -- the menu that opens IS the options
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
-- frame and the menu's root description: our entries only --
-- Titan appends its standard control vars after us. One radio
-- per modifier, ticked on the
-- current one, each selecting through IOPEN.SetModifier
-- exactly as the minimap menu's rows do -- the same own
-- entries on both buttons.
local function TitanMenuGenerator(frame, root)
	if not root then return end
	local titanMenu = Titan_Menu
	if titanMenu and type(titanMenu.AddText) == "function" then
		titanMenu.AddText(root, "Bag clicks use:")
	end
	if type(root.CreateRadio) ~= "function" then return end
	for _, key in ipairs(TITAN_MODIFIER_ORDER) do
		root:CreateRadio(IOPEN.MODIFIER_LABEL[key],
			function() return IOPEN.CurrentModifier() == key end,
			function() IOPEN.SetModifier(key) end)
	end
	if type(root.CreateCheckbox) == "function" then
		root:CreateCheckbox("Show bar",
			function() return IOPEN.BarShown() end,
			function() IOPEN.SetBarShown(not IOPEN.BarShown()) end)
		root:CreateCheckbox("Snap to other Ideal bars",
			function() return IOPEN.BarSnapOn() end,
			function() IOPEN.SetBarSnap(not IOPEN.BarSnapOn()) end)
		root:CreateCheckbox("Lock bar",
			function() return IOPEN.BarLocked() end,
			function() IOPEN.SetBarLocked() end)
		if type(root.CreateDivider) == "function" then root:CreateDivider() end
		root:CreateCheckbox("Show Icon",
			function() return IOPEN.BarDisplay("barShowIcon") end,
			function() IOPEN.SetBarDisplay("barShowIcon") end)
		root:CreateCheckbox("Show Label Text",
			function() return IOPEN.BarDisplay("barShowLabel") end,
			function() IOPEN.SetBarDisplay("barShowLabel") end)
		root:CreateCheckbox("Show Colored Text",
			function() return IOPEN.BarDisplay("barShowColored") end,
			function() IOPEN.SetBarDisplay("barShowColored") end)
	end
	if type(root.CreateCheckbox) == "function" then
		root:CreateCheckbox("Hide", function() return false end, function() IOPEN.SetBarShown(false) end)
	end
end
IOPEN.TitanMenuGenerator = TitanMenuGenerator

function IOPEN.HideFromMenu()
	-- Titan Hide hides the Titan plugin (Titan standard),
	-- not the standalone bar.
	if type(_G.TitanPanelRightClickMenu_Hide) == "function" then
		pcall(_G.TitanPanelRightClickMenu_Hide, IOPEN.FULLNAME)
	else
		IOPEN.SetBarShown(false)
	end
end

local function OnTitanClick(frame, button)
	if button == "RightButton" then
		HideHoverTooltips()
		-- SOP appearance: default tick-line dropdown,
		-- same as bar/minimap (boxed MenuUtil is IGROW
		-- exception only). Own menu under Titan frame.
		if IOPEN.ToggleModifierMenu then IOPEN.ToggleModifierMenu(frame, true) end
	elseif button == "LeftButton" then
		IOPEN.ToggleWindow()
	end
	-- Middle click (and anything else) does nothing: middle
	-- click is not used by default family-wide (SOP §19) and no
	-- use for it here has been discussed with Thaxtin.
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

-- The "Ideal" category (v0.3.10; the IGOLD family pilot -- its
-- v0.3.2 build, the v0.3.3 fix, live-proven on IGOLD): Titan's
-- plugin menu files a plugin under a heading only when its
-- category matches an entry in TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY,
-- with the heading text read from the same index of the
-- menu-categories list (Titan.lua's menu build pairs the two
-- lists by index). The catch -- the pilot's v0.3.2 fault, proven
-- live: that display list is NOT a global. It lives as a field
-- of Titan's AceLocale locale table, and Titan's own
-- TitanGlobal.lua documents adding a category by table.insert
-- into the category global AND into that locale field, reached
-- via LibStub("AceLocale-3.0"):GetLocale(TITAN_ID, true).
-- v0.3.2 read a bare global that does not exist on the real
-- client, got nil, and its coupled guard aborted before EITHER
-- insert -- so "Ideal" never became a heading and the plugin,
-- filed under a category with no heading, appeared nowhere in
-- the menu. The two inserts below are INDEPENDENTLY guarded,
-- never coupled: either route missing skips only its own
-- insert, silently. The not-already-present check IS the
-- one-time rule -- another Ideal addon may have inserted it
-- first, and a /reload must never duplicate it. No saved state.
local function EnsureIdealCategory()
	-- (a) The internal category list: a plain Titan global.
	local cats = TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY
	if type(cats) == "table" then
		local present = false
		for _, c in ipairs(cats) do
			if c == "Ideal" then present = true break end
		end
		if not present then table.insert(cats, "Ideal") end
	end
	-- (b) The display list: a field of Titan's AceLocale locale
	-- table, reached by Titan's documented route. LibStub on this
	-- client is a callable table, so the lookup goes through pcall
	-- exactly as the LibDataBroker lookup below does; silent (true)
	-- so a missing AceLocale yields nil, not an error.
	if LibStub then
		local ok, AceLocale = pcall(LibStub, "AceLocale-3.0", true)
		if ok and AceLocale and type(AceLocale.GetLocale) == "function" then
			local okLocale, locale = pcall(AceLocale.GetLocale, AceLocale,
				_G.TITAN_ID or "Titan", true)
			if okLocale and type(locale) == "table" then
				local menu = locale["TITAN_PANEL_MENU_CATEGORIES"]
				if type(menu) == "table" then
					local present = false
					for _, c in ipairs(menu) do
						if c == "Ideal" then present = true break end
					end
					if not present then table.insert(menu, "Ideal") end
				end
			end
		end
	end
end

local function RegisterTitan()
	if titanObject then return titanObject end
	if not LibStub then return end -- LibStub is a callable table, not a function
	local ok, LDB = pcall(LibStub, "LibDataBroker-1.1", true)
	if not ok or not LDB or not LDB.NewDataObject then return end
	-- The category inserts land BEFORE the object is registered
	-- (and before the adopt check), so the heading exists by the
	-- time Titan files the plugin under it.
	EnsureIdealCategory()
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
		-- TitanLDB resolves the registry category as (the .toc
		-- X-Category, mapped) OR this field OR "General". The .toc
		-- carries no X-Category, so this field is what files the
		-- plugin under the "Ideal" heading EnsureIdealCategory adds.
		category = "Ideal",
		label = "IOPEN",
		text = "0 \194\183 Alt",
		icon = IOPEN.MINIMAP_ICON,
		OnClick = function(frame, button) OnTitanClick(frame, button) end,
		OnTooltipShow = function(tooltip) BuildTitanTooltip(tooltip) end,
	})
	if okObj and obj then titanObject = obj end
	if titanObject then FixTitanMenuText() end
	return titanObject
end
IOPEN.RegisterTitan = RegisterTitan

-- Titan readout: count waiting + current modifier, e.g.
-- "7 \194\183 Alt" after the IOPEN label (Thaxtin 2026-12-26).
local function RefreshTitanText()
	if not titanObject then return end
	local count = IOPEN.BagCount and IOPEN.BagCount() or 0
	local label = IOPEN.MODIFIER_LABEL[IOPEN.CurrentModifier()] or "Alt"
	local badge = (IOPEN.IsTestBuild and IOPEN.IsTestBuild()) and "|cffff0000T|r " or ""
	titanObject.text = badge .. count .. " \194\183 " .. label
end
IOPEN.RefreshTitanText = RefreshTitanText
