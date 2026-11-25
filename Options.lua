local addonName, ns = ...

-- Options > AddOns > Pet Commander. Standard checkboxes and dropdowns use proxy settings over
-- PetCommanderDB; the binding rows use our own template (Options.xml) with a chord-capture button.

-- chord row -----------------------------------------------------------------------------------------------

PetCommanderChordControlMixin = CreateFromMixins(SettingsListElementMixin)
local ChordControl = PetCommanderChordControlMixin

-- [ chord button ][ Clear ][ Default ]
function ChordControl:OnLoad()
	SettingsListElementMixin.OnLoad(self)
	local function NewButton(width, text, onClick)
		local button = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
		button:SetSize(width, 26)
		if text then
			button:SetText(text)
		end
		button:SetScript("OnClick", onClick)
		return button
	end
	self.Button = NewButton(160, nil, function()
		self:Capture()
	end)
	self.Button:SetPoint("LEFT", self, "CENTER", -40, 0)
	self.ClearButton = NewButton(60, "Clear", function()
		self:SetChord("")
	end)
	self.ClearButton:SetPoint("LEFT", self.Button, "RIGHT", 4, 0)
	self.DefaultButton = NewButton(70, DEFAULT or "Default", function()
		self:SetChord(self.data.default)
	end)
	self.DefaultButton:SetPoint("LEFT", self.ClearButton, "RIGHT", 4, 0)
end

function ChordControl:Init(initializer)
	SettingsListElementMixin.Init(self, initializer)
	self.setting = initializer.data.setting
	self.cbrHandles:SetOnValueChangedCallback(self.setting:GetVariable(), self.Refresh, self)
	self:EvaluateState()
end

-- Grayed out while a modify predicate (e.g. "Pet Commander is enabled") fails.
function ChordControl:EvaluateState()
	SettingsListElementMixin.EvaluateState(self)
	self.enabled = self:GetElementData():EvaluateModifyPredicates()
	self:DisplayEnabled(self.enabled)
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
	if not self.setting then
		return
	end
	local value = self.setting:GetValue()
	self.Button:SetText(ns.ChordText(value))
	self.Button:SetEnabled(self.enabled)
	self.ClearButton:SetEnabled(self.enabled and value ~= "")
	self.DefaultButton:SetEnabled(self.enabled and value ~= self.data.default)
end

function ChordControl:SetChord(chord)
	if InCombatLockdown() then
		ns.Print("bindings can't be changed in combat")
		return
	end
	self.setting:SetValue(chord)
end

function ChordControl:Capture()
	if InCombatLockdown() then
		ns.Print("bindings can't be changed in combat")
		return
	end
	local setting = self.setting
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
	local String, Boolean, Number = Settings.VarType.String, Settings.VarType.Boolean, Settings.VarType.Number
	local ENABLED_VARIABLE = "PetCommander_enabled"

	-- Every row but "Enable" grays out while Pet Commander is disabled. AddEvaluateStateCVar re-evaluates the
	-- row when any setting variable changes, not only CVars.
	local function Gate(initializer)
		initializer:AddModifyPredicate(function()
			return db.enabled
		end)
		initializer:AddEvaluateStateCVar(ENABLED_VARIABLE)
		return initializer
	end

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

	local function Checkbox(setting, tooltip)
		return Gate(Settings.CreateCheckbox(category, setting, tooltip))
	end

	local function Dropdown(setting, list, tooltip)
		return Gate(Settings.CreateDropdown(category, setting, Choices(list), tooltip))
	end

	local function ChordRow(key, setting, label, tooltip)
		local initializer = Settings.CreateElementInitializer("PetCommanderChordControlTemplate",
			{ name = label, tooltip = tooltip, setting = setting, default = defaults[key] })
		initializer:AddSearchTags(label)
		layout:AddInitializer(initializer)
		return Gate(initializer)
	end

	Settings.CreateCheckbox(category, Setting("enabled", Boolean, "Enable Pet Commander", true),
		"Turn the order and follow bindings on or off.")

	Header("Bindings")
	local followSetting
	local keySetting = Setting("key", String, "Order", true, function(value)
		if value ~= "" and value == db.followKey and followSetting then
			followSetting:SetValue("") -- one chord can't do both
		end
	end)
	followSetting = Setting("followKey", String, "Follow me key", true, function(value)
		if value ~= "" and value == db.key then
			db.followKey = ""
			ns.Print("that chord already gives orders")
		end
	end)
	ChordRow("key", keySetting, "Order",
		"Click, then press the chord. Over an attackable unit the pet attacks it; anywhere else it moves to that "
			.. "spot and stays. The binding only sees clicks on the game world, never on the interface.")
	local doubleTap = Checkbox(Setting("followDoubleTap", Boolean, "Double-tap to follow", true),
		"Tap the order chord twice without moving the cursor (keep the modifier held) to make the pet follow you. "
			.. "The first tap still gives its order.")
	local windowOptions = Settings.CreateSliderOptions(0.2, 1, 0.05)
	windowOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return ("%.2f s"):format(value)
	end)
	local window = Gate(Settings.CreateSlider(category, Setting("doubleTapWindow", Number, "Double-tap window"),
		windowOptions, "How soon the second tap must follow the first. Out of combat this is exact. In combat "
			.. "Blizzard's secure code has no clock, so there a double-tap is any second tap with the modifier held "
			.. "throughout and the cursor not moved."))
	window:SetParentInitializer(doubleTap, function()
		return db.followDoubleTap
	end)
	ChordRow("followKey", followSetting, "Follow me key",
		"A separate chord that makes the pet follow you. Click, then press the chord.")

	Header("Orders")
	Dropdown(Setting("neutral", String, "Neutral units"), {
		{ "attack", "Attack", "Neutral (yellow) units are attacked like hostile ones." },
		{ "ignore", "Ignore", "Clicking a neutral unit does nothing." },
		{ "move", "Move there", "Clicking a neutral unit moves the pet to that spot." },
	}, "What an order click on a neutral unit, such as a critter, does. In combat Blizzard's secure code can't "
		.. "tell neutral from hostile, so neutral units are always attacked then.")
	Checkbox(Setting("autoTarget", Boolean, "Target what the pet attacks", true),
		"Attack orders also make the unit your target.")
	Dropdown(Setting("afterFight", String, "After a fight", true), {
		{ "stay", "Go back to its last move spot", "The game's default: the pet returns to where you last sent it." },
		{ "return", "Come back to me", "Each attack order starts with a follow order, so after the fight the pet "
			.. "comes back to you instead of to its last move spot." },
	}, "Where the pet goes when its target dies or the fight ends. A follow order can't be sent automatically "
		.. "when combat ends, because pet orders need a key press or click.")

	Header("Feedback")
	Dropdown(Setting("ping", String, "Pings", true), {
		{ "off", "Off" },
		{ "solo", "Only when not in a group", "Pings are visible to your whole party or raid." },
		{ "always", "Always", "Pings are visible to your whole party or raid." },
	}, "Ping the attacked unit (Attack) or the move spot (On My Way). The game allows about 3 pings every "
		.. "5 seconds; outside combat Pet Commander skips pings that would exceed it.")
	Checkbox(Setting("orderText", Boolean, "Order text at the cursor"),
		"A short floating \"Attack\", \"Move\" or \"Follow\" where you clicked.")
	local platesSetting = Settings.RegisterProxySetting(category, "PetCommander_petNameplates", Boolean,
		"Show pet nameplates", ns.PetNameplatesEnabled(),
		function()
			return ns.PetNameplatesEnabled()
		end,
		function(value)
			if InCombatLockdown() then
				ns.Print("nameplate settings can't be changed in combat")
				return
			end
			C_CVar.SetCVar(ns.PET_NAMEPLATE_CVAR, value and "1" or "0")
		end)
	local plates = Checkbox(platesSetting,
		"The game's friendly pet nameplates (the " .. ns.PET_NAMEPLATE_CVAR .. " setting), which the symbol and "
			.. "speech below appear above.")
	local function NeedsNameplates(initializer)
		initializer:SetParentInitializer(plates, function()
			return ns.PetNameplatesEnabled()
		end)
	end
	NeedsNameplates(Dropdown(Setting("overhead", String, "Symbol above the pet"), {
		{ "ping", "Ping icons", "The ping wheel's Attack, On My Way and Assist icons in red, green and blue." },
		{ "pinganimated", "Animated ping markers", "The ping markers' own animations." },
		{ "wc3", "Warcraft III", "Warcraft III's Attack, Move and Stop command icons." },
		{ "petbar", "Pet bar icons", "The pet action bar's Attack, Move To and Follow icons." },
		{ "exclamation", "Exclamation mark", "An exclamation mark in the order's colour." },
		{ "off", "Off" },
	}, "Flash a symbol above your pet's nameplate when it gets an order. Needs pet nameplates."))
	NeedsNameplates(Checkbox(Setting("petSpeech", Boolean, "Pet speech"),
		"Your pet answers above its nameplate (\"Yes Sir!\", \"On my way.\", ...). Attacking an enemy player "
			.. "sometimes gets a battle cry instead. Needs pet nameplates."))

	Header("Debugging")
	Checkbox(Setting("debug", Boolean, "Debug log", false, function(value)
		if value and db.debugOutput == "tab" then
			ns.OpenLogTab()
		end
	end), "Log every click, binding change and order. The log is kept in Pet Commander's saved variables.")
	Dropdown(Setting("debugOutput", String, "Debug output", false, function(value)
		if value == "tab" then
			ns.OpenLogTab()
		end
	end), {
		{ "tab", "PetCmd chat tab" },
		{ "chat", "Main chat window" },
		{ "none", "Saved variables only" },
	}, "Where debug lines are shown.")

	Settings.RegisterAddOnCategory(category)
	ns.category = category
end

function ns.OpenOptions()
	if ns.category then
		Settings.OpenToCategory(ns.category:GetID())
	end
end
