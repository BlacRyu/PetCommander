local addonName, ns = ...

local defaults = {
	enabled = true,
	key = "ALT-BUTTON1",   -- chord that issues the order (bindings only see clicks on the 3D world)
	followOnSelf = true,   -- clicking your own character: pet follows you (out of combat only)
	ignoreNeutral = false, -- clicking a neutral (yellow) unit: move there instead of attacking (out of combat only)
	confirm = "rebind",    -- EXPERIMENTAL, how a move order gets placed: rebind | clear | none
	debug = true,
	debugChat = true,
}

local CONFIRM_MODES = { rebind = true, clear = true, none = true }

local function known(v)
	return v ~= nil and not issecretvalue(v)
end

-- The full decision, used outside combat lockdown (insecure code may not reconfigure the secure button in
-- combat). Returns nil whenever something is secret, leaving the decision to the secure fallback.
function ns.ChooseMode()
	local db = ns.db
	local exists = UnitExists("mouseover")
	if not known(exists) then
		return nil
	end
	if not exists then
		return "move"
	end
	local isSelf = UnitIsUnit("mouseover", "player")
	if not known(isSelf) then
		return nil
	end
	if isSelf then
		return db.followOnSelf and "follow" or "move"
	end
	local canAttack, dead = UnitCanAttack("player", "mouseover"), UnitIsDeadOrGhost("mouseover")
	if not (known(canAttack) and known(dead)) then
		return nil
	end
	if canAttack and not dead then
		if db.ignoreNeutral then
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
	return "move" -- other friendlies are ignored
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
	ns.Log("click: chose %s (self=%s canAttack=%s reaction=%s)", mode, UnitIsUnit("mouseover", "player"),
		UnitCanAttack("player", "mouseover"), UnitReaction("mouseover", "player"))
end)

local function BindingAction()
	return GetBindingAction(ns.db.key, true)
end

-- debug instrumentation -----------------------------------------------------------------------------------

ns.button:HookScript("PostClick", function(self, mouseButton, down)
	ns.Log("PostClick %s down=%s order=%s macro=%s pending=%s binding=%s", mouseButton, down,
		self:GetAttribute("pc-last"), self:GetAttribute("macrotext"), C_PetInfo.IsPetOrderMoveToPending(),
		BindingAction())
end)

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
	ns.Log("=== session start: client %s.%s, key=%s confirm=%s combat=%s", version, build, ns.db.key,
		ns.db.confirm, InCombatLockdown())
	ns.ApplySecureSettings()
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
	Print("%s | key %s | follow on self %s | ignore neutral %s | confirm %s | debug %s",
		db.enabled and "on" or "off", db.key, tostring(db.followOnSelf), tostring(db.ignoreNeutral), db.confirm,
		tostring(db.debug))
	Print("binding now: %s, state %s", tostring(BindingAction()), tostring(ns.controller:GetAttribute("state-pc")))
end

local function Apply()
	if not ns.ApplySecureSettings() then
		Print("in combat - the change will apply when combat ends")
	end
end

local function Help()
	Print("commands (/pcmd or /petcommander):")
	print("  on | off - enable or disable")
	print("  key <chord> - e.g. ALT-BUTTON1, CTRL-BUTTON1, SHIFT-BUTTON3, BUTTON4")
	print("  follow - toggle: clicking yourself makes the pet follow you")
	print("  neutral - toggle: neutral (yellow) units are moved to instead of attacked")
	print("  confirm rebind | clear | none - experimental move-order placement")
	print("  debug | chat - toggle debug logging / echoing it to chat")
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
		local key = rest:upper()
		if not key:match("^[%u%-]*%w+$") then
			Print("usage: /pcmd key ALT-BUTTON1")
			return
		end
		db.key = key
		Apply()
		Status()
	elseif cmd == "follow" then
		db.followOnSelf = not db.followOnSelf
		Status()
	elseif cmd == "neutral" then
		db.ignoreNeutral = not db.ignoreNeutral
		Status()
	elseif cmd == "confirm" then
		local mode = rest:lower()
		if not CONFIRM_MODES[mode] then
			Print("usage: /pcmd confirm rebind | clear | none")
			return
		end
		db.confirm = mode
		Apply()
		Status()
	elseif cmd == "debug" then
		db.debug = not db.debug
		Status()
	elseif cmd == "chat" then
		db.debugChat = not db.debugChat
		Print("debug chat echo %s", db.debugChat and "on" or "off")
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
