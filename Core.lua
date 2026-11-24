local addonName, ns = ...

local defaults = {
	enabled = true,
	key = "ALT-BUTTON1",   -- chord that issues the order (bindings only see clicks on the 3D world)
	-- followKey = nil,    -- optional chord that makes the pet follow you
	ignoreNeutral = false, -- clicking a neutral (yellow) unit: move there instead of attacking (out of combat only)
	confirm = "gamepad",   -- how a move order gets placed: gamepad (same click) | rebind (next click)
	debug = true,
	debugOutput = "tab",   -- tab (own "PetCmd" chat tab) | chat (default chat frame) | none (SavedVariables only)
}

local CONFIRM_MODES = { gamepad = true, rebind = true }
local OUTPUT_MODES = { tab = true, chat = true, none = true }

local function known(v)
	return v ~= nil and not issecretvalue(v)
end

-- The full decision, used outside combat lockdown (insecure code may not reconfigure the secure button in
-- combat). Returns nil whenever something is secret, leaving the decision to the secure fallback.
-- Your own character never becomes the mouseover unit, so there is no "clicked myself" case.
function ns.ChooseMode()
	local exists = UnitExists("mouseover")
	if not known(exists) then
		return nil
	end
	if not exists then
		return "move"
	end
	local canAttack, dead = UnitCanAttack("player", "mouseover"), UnitIsDeadOrGhost("mouseover")
	if not (known(canAttack) and known(dead)) then
		return nil
	end
	if canAttack and not dead then
		if ns.db.ignoreNeutral then
			local reaction = UnitReaction("mouseover", "player")
			if not known(reaction) then
				return nil
			end
			if reaction == 4 then
				return "move"
			end
		end
		return "attack"
	end
	return "move" -- friendlies are ignored
end

ns.button:SetScript("PreClick", function(self, mouseButton, down)
	if not down then
		return
	end
	if InCombatLockdown() then
		ns.Log("click: in combat, secure fallback decides (mouseover exists=%s)", UnitExists("mouseover"))
		return
	end
	local mode = ns.ChooseMode()
	self:SetAttribute("pc-override", mode)
	ns.Log("click: chose %s (mouseover=%s canAttack=%s reaction=%s)", mode, UnitName("mouseover"),
		UnitCanAttack("player", "mouseover"), UnitReaction("mouseover", "player"))
end)

local function BindingAction()
	return GetBindingAction(ns.db.key, true)
end

-- debug instrumentation -----------------------------------------------------------------------------------

local function LogPostClick(self, mouseButton, down)
	ns.Log("PostClick %s %s down=%s order=%s macro=%s pending=%s binding=%s", self:GetName(), mouseButton, down,
		self:GetAttribute("pc-last"), self:GetAttribute("macrotext"), C_PetInfo.IsPetOrderMoveToPending(),
		BindingAction())
end
ns.button:HookScript("PostClick", LogPostClick)
ns.followButton:HookScript("PostClick", LogPostClick)

ns.controller:HookScript("OnAttributeChanged", function(self, name, value)
	if name == "state-pc" then
		ns.Log("state -> %s, binding=%s", value, BindingAction())
	end
end)

-- events --------------------------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local handlers = {}

function handlers.ADDON_LOADED(name)
	if name ~= addonName then
		return
	end
	PetCommanderDB = PetCommanderDB or {}
	local db = PetCommanderDB
	-- settings from the first prototype
	db.followOnSelf, db.debugChat = nil, nil
	if db.confirm and not CONFIRM_MODES[db.confirm] then
		db.confirm = nil
	end
	for k, v in pairs(defaults) do
		if db[k] == nil then
			db[k] = v
		end
	end
	db.log = db.log or {}
	ns.db = db
	frame:UnregisterEvent("ADDON_LOADED")
end

function handlers.PLAYER_LOGIN()
	local version, build = GetBuildInfo()
	ns.Log("=== session start: client %s.%s, key=%s followKey=%s confirm=%s combat=%s", version, build, ns.db.key,
		ns.db.followKey, ns.db.confirm, InCombatLockdown())
	ns.ApplySecureSettings()
end

function handlers.PLAYER_ENTERING_WORLD(isInitialLogin, isReload)
	if not (isInitialLogin or isReload) then
		return
	end
	if ns.db.debug and ns.db.debugOutput == "tab" then
		ns.OpenLogTab()
	end
	-- the gamepad bar finishes setting up after the saved variables load; look for its button again
	if not ns.controller:GetAttribute("pc-gpbutton") then
		ns.ApplySecureSettings()
	end
end

function handlers.PLAYER_REGEN_DISABLED()
	ns.Log("combat start")
end

function handlers.PLAYER_REGEN_ENABLED()
	ns.Log("combat end")
	if ns.applyAfterCombat then
		ns.ApplySecureSettings()
	end
	ns.RestoreBinding()
end

function handlers.PET_ORDER_MOVE_TO_PENDING_CHANGED(isPending)
	ns.Log("move order pending=%s, binding=%s", isPending, BindingAction())
	if not isPending then
		ns.RestoreBinding()
	end
end

function handlers.PET_ATTACK_START()
	ns.Log("pet attack start")
end

function handlers.PET_ATTACK_STOP()
	ns.Log("pet attack stop")
end

function handlers.GLOBAL_MOUSE_DOWN(mouseButton)
	ns.Log("mouse down %s, binding=%s pending=%s mouseover=%s", mouseButton, BindingAction(),
		C_PetInfo.IsPetOrderMoveToPending(), UnitExists("mouseover"))
end

function handlers.GLOBAL_MOUSE_UP(mouseButton)
	ns.Log("mouse up %s, binding=%s pending=%s", mouseButton, BindingAction(), C_PetInfo.IsPetOrderMoveToPending())
end

frame:SetScript("OnEvent", function(self, event, ...)
	handlers[event](...)
end)
for event in pairs(handlers) do
	frame:RegisterEvent(event)
end

-- slash command -------------------------------------------------------------------------------------------

local function Print(fmt, ...)
	print("|cff33ff99Pet Commander|r: " .. fmt:format(...))
end

local function Status()
	local db = ns.db
	Print("%s | key %s | follow key %s | ignore neutral %s | confirm %s | debug %s (%s)",
		db.enabled and "on" or "off", db.key, db.followKey or "none", tostring(db.ignoreNeutral), db.confirm,
		db.debug and "on" or "off", db.debugOutput)
	Print("binding now: %s, state %s, gamepad interact button %s", tostring(BindingAction()),
		tostring(ns.controller:GetAttribute("state-pc")), tostring(ns.controller:GetAttribute("pc-gpbutton")))
end

local function Apply()
	if not ns.ApplySecureSettings() then
		Print("in combat - the change will apply when combat ends")
	end
end

-- "alt-button2" -> "ALT-BUTTON2", or nil if it doesn't look like a binding chord
local function ParseChord(text)
	local key = strtrim(text or ""):upper()
	if key:match("^[%u%-]*%w+$") then
		return key
	end
end

local function Help()
	Print("commands (/pcmd or /petcommander):")
	print("  on | off - enable or disable")
	print("  key <chord> - order chord, e.g. ALT-BUTTON1, ALT-BUTTON2, CTRL-BUTTON1, SHIFT-BUTTON3, BUTTON4")
	print("  followkey <chord> | none - chord that makes the pet follow you")
	print("  neutral - toggle: neutral (yellow) units are moved to instead of attacked")
	print("  confirm gamepad | rebind - place move orders with the same click, or the next click")
	print("  debug - toggle debug logging")
	print("  output tab | chat | none - where debug lines go (always kept in SavedVariables)")
	print("  log [clear] - show the last 20 log lines, or clear the log")
	print("  status")
end

SLASH_PETCOMMANDER1 = "/petcommander"
SLASH_PETCOMMANDER2 = "/pcmd"
SlashCmdList.PETCOMMANDER = function(msg)
	local db = ns.db
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = cmd:lower()
	if cmd == "" or cmd == "status" then
		Status()
	elseif cmd == "on" or cmd == "off" then
		db.enabled = cmd == "on"
		Apply()
		Status()
	elseif cmd == "key" then
		local key = ParseChord(rest)
		if not key then
			Print("usage: /pcmd key ALT-BUTTON1")
			return
		end
		db.key = key
		Apply()
		Status()
	elseif cmd == "followkey" then
		if rest:lower() == "none" then
			db.followKey = nil
		else
			local key = ParseChord(rest)
			if not key then
				Print("usage: /pcmd followkey ALT-BUTTON3 (or none)")
				return
			end
			db.followKey = key
		end
		Apply()
		Status()
	elseif cmd == "neutral" then
		db.ignoreNeutral = not db.ignoreNeutral
		Status()
	elseif cmd == "confirm" then
		local mode = rest:lower()
		if not CONFIRM_MODES[mode] then
			Print("usage: /pcmd confirm gamepad | rebind")
			return
		end
		db.confirm = mode
		Apply()
		Status()
	elseif cmd == "debug" then
		db.debug = not db.debug
		if db.debug and db.debugOutput == "tab" then
			ns.OpenLogTab()
		end
		Status()
	elseif cmd == "output" then
		local mode = rest:lower()
		if not OUTPUT_MODES[mode] then
			Print("usage: /pcmd output tab | chat | none")
			return
		end
		db.debugOutput = mode
		if mode == "tab" then
			ns.OpenLogTab()
		end
		Status()
	elseif cmd == "log" then
		if rest:lower() == "clear" then
			wipe(db.log)
			Print("log cleared")
		else
			for i = math.max(1, #db.log - 19), #db.log do
				print(db.log[i])
			end
		end
	else
		Help()
	end
end
