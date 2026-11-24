local addonName, ns = ...

-- Options > AddOns > Pet Commander. Standard checkboxes and dropdowns use proxy settings over
-- PetCommanderDB; the binding rows use our own template (Options.xml) with a chord-capture button.

-- chord row -----------------------------------------------------------------------------------------------

PetCommanderChordControlMixin = CreateFromMixins(SettingsListElementMixin)
local ChordControl = PetCommanderChordControlMixin

function ChordControl:OnLoad()
	SettingsListElementMixin.OnLoad(self)
	local button = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
	button:SetSize(200, 26)
	button:SetPoint("LEFT", self, "CENTER", -40, 0)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", function(_, mouseButton)
		self:OnButtonClick(mouseButton)
	end)
	self.Button = button
end

function ChordControl:Init(initializer)
	SettingsListElementMixin.Init(self, initializer)
	self.setting = initializer.data.setting
	self.cbrHandles:SetOnValueChangedCallback(self.setting:GetVariable(), self.Refresh, self)
	self:Refresh()
end

function ChordControl:Release()
	if self.capturing then
		ns.CancelChordCapture()
	end
	self.setting = nil
	SettingsListElementMixin.Release(self)
end

function ChordControl:Refresh()
	if self.setting then
		self.Button:SetText(ns.ChordText(self.setting:GetValue()))
	end
end

function ChordControl:OnButtonClick(mouseButton)
	local setting = self.setting
	if mouseButton == "RightButton" then
		if self.data.clearable then
			setting:SetValue("")
		end
		return
	end
	if InCombatLockdown() then
		ns.Print("bindings can't be changed in combat")
		return
	end
	self.capturing = true
	self.Button:SetText("Press a chord...")
	ns.CaptureChord(self.data.name, function(chord)
		self.capturing = nil
		if chord and setting then
			setting:SetValue(chord)
		end
		self:Refresh()
	end)
end

-- panel ---------------------------------------------------------------------------------------------------

local function Choices(list)
	return function()
		local container = Settings.CreateControlTextContainer()
		for _, entry in ipairs(list) do
			container:Add(entry[1], entry[2], entry[3])
		end
		return container:GetData()
	end
end

function ns.CreateOptions()
	if ns.category then
		return
	end
	local db, defaults = ns.db, ns.defaults
	local category, layout = Settings.RegisterVerticalLayoutCategory("Pet Commander")
	local String, Boolean = Settings.VarType.String, Settings.VarType.Boolean

	local function Header(text)
		layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
	end

	-- a setting stored directly in db[key]; apply = push to the secure frames after a change
	local function Setting(key, varType, label, apply, onSet)
		return Settings.RegisterProxySetting(category, "PetCommander_" .. key, varType, label, defaults[key],
			function()
				return db[key]
			end,
			function(value)
				db[key] = value
				if onSet then
					onSet(value)
				end
				if apply then
					ns.Apply()
				end
			end)
	end

	local function ChordRow(setting, label, tooltip, clearable)
		local initializer = Settings.CreateElementInitializer("PetCommanderChordControlTemplate",
			{ name = label, tooltip = tooltip, setting = setting, clearable = clearable })
		initializer:AddSearchTags(label)
		layout:AddInitializer(initializer)
	end

	Settings.CreateCheckbox(category, Setting("enabled", Boolean, "Enable Pet Commander", true),
		"Turn the order and follow bindings on or off.")

	Header("Bindings")
	local followSetting
	local keySetting = Setting("key", String, "Order", true, function(value)
		if value == db.followKey and followSetting then
			followSetting:SetValue("") -- one chord can't do both
		end
	end)
	followSetting = Setting("followKey", String, "Follow me", true, function(value)
		if value ~= "" and value == db.key then
			db.followKey = ""
			ns.Print("that chord already gives orders")
		end
	end)
	ChordRow(keySetting, "Order",
		"Click, then press the chord. Over an attackable unit the pet attacks it; anywhere else it moves to that "
			.. "spot and stays. The binding only sees clicks on the game world, never on the interface.", false)
	ChordRow(followSetting, "Follow me",
		"Click, then press the chord that makes the pet follow you. Right-click the button to remove it.", true)

	Header("Orders")
	Settings.CreateDropdown(category, Setting("neutral", String, "Neutral units"), Choices({
		{ "attack", "Attack", "Neutral (yellow) units are attacked like hostile ones." },
		{ "ignore", "Ignore", "Clicking a neutral unit does nothing." },
		{ "move", "Move there", "Clicking a neutral unit moves the pet to that spot." },
	}), "What an order click on a neutral unit, such as a critter, does. In combat Blizzard's secure code can't "
		.. "tell neutral from hostile, so neutral units are always attacked then.")
	Settings.CreateCheckbox(category, Setting("autoTarget", Boolean, "Target what the pet attacks", true),
		"Attack orders also make the unit your target.")

	Header("Feedback")
	Settings.CreateDropdown(category, Setting("ping", String, "Pings", true), Choices({
		{ "off", "Off" },
		{ "solo", "Only when not in a group", "Pings are visible to your whole party or raid." },
		{ "always", "Always", "Pings are visible to your whole party or raid." },
	}), "Ping the attacked unit (Attack) or the move spot (On My Way). The game allows about 3 pings every "
		.. "5 seconds; outside combat Pet Commander skips pings that would exceed it.")
	Settings.CreateDropdown(category, Setting("orderText", String, "Order text"), Choices({
		{ "off", "Off" },
		{ "cursor", "At the cursor" },
		{ "pet", "Above the pet", "Needs friendly pet nameplates; otherwise shown at the cursor." },
	}), "A short floating message when an order goes out.")

	Header("Debugging")
	Settings.CreateCheckbox(category, Setting("debug", Boolean, "Debug log", false, function(value)
		if value and db.debugOutput == "tab" then
			ns.OpenLogTab()
		end
	end), "Log every click, binding change and order. The log is kept in Pet Commander's saved variables.")
	Settings.CreateDropdown(category, Setting("debugOutput", String, "Debug output", false, function(value)
		if value == "tab" then
			ns.OpenLogTab()
		end
	end), Choices({
		{ "tab", "PetCmd chat tab" },
		{ "chat", "Main chat window" },
		{ "none", "Saved variables only" },
	}), "Where debug lines are shown.")

	Settings.RegisterAddOnCategory(category)
	ns.category = category
end

function ns.OpenOptions()
	if ns.category then
		Settings.OpenToCategory(ns.category:GetID())
	end
end
