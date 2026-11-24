local addonName, ns = ...

local DB_VERSION = 2

local defaults = {
	enabled = true,
	key = "CTRL-BUTTON2",  -- order chord (bindings only see clicks on the 3D world)
	followKey = "",        -- follow chord, "" = none
	neutral = "attack",    -- order click on a neutral unit: attack | ignore | move (out of combat only)
	autoTarget = false,    -- attack orders also target the unit
	ping = "solo",         -- off | solo | always
	orderText = "cursor",  -- off | cursor | pet
	confirm = "gamepad",   -- how a move order gets placed: gamepad (same click) | rebind (next click)
	debug = true,
	debugOutput = "tab",   -- tab (own "PetCmd" chat tab) | chat (default chat frame) | none (SavedVariables only)
}
ns.defaults = defaults

local CONFIRM_MODES = { gamepad = true, rebind = true }

function ns.Print(fmt, ...)
	print("|cff33ff99Pet Commander|r: " .. fmt:format(...))
end

function ns.Apply()
	if not ns.ApplySecureSettings() then
		ns.Print("in combat - the change applies when combat ends")
	end
end

local function Migrate(db)
	if (db.version or 1) < 2 then
		if db.ignoreNeutral ~= nil then
			db.neutral = db.ignoreNeutral and "move" or "attack"
		end
		if db.key == "ALT-BUTTON1" then
			db.key = nil -- the old default; take the new one
		end
		db.ignoreNeutral, db.followOnSelf, db.debugChat = nil, nil, nil
	end
	if db.confirm and not CONFIRM_MODES[db.confirm] then
		db.confirm = nil
	end
	db.version = DB_VERSION
end

local function known(v)
	return v ~= nil and not issecretvalue(v)
end

-- The full decision, used outside combat lockdown (insecure code may not reconfigure the secure button in
-- combat). Returns nil whenever something is secret, leaving the decision to the secure fallback.
-- Your own character never becomes the mouseover unit, so following has its own chord.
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
	if not canAttack or dead then
		return "move" -- friendlies are ignored as units
	end
	local neutral = ns.db.neutral
	if neutral ~= "attack" then
		local reaction = UnitReaction("mouseover", "player")
		if not known(reaction) then
			return nil
		end
		if reaction == 4 then
			return neutral -- "ignore" or "move"
		end
	end
	return "attack"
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
	local throttled = ns.PingWanted() and ns.PingThrottled()
	self:SetAttribute("pc-override", mode)
	self:SetAttribute("pc-noping", throttled or nil)
	ns.Log("click: chose %s (mouseover=%s canAttack=%s reaction=%s pingThrottled=%s)", mode, UnitName("mouseover"),
		UnitCanAttack("player", "mouseover"), UnitReaction("mouseover", "player"), throttled)
end)

local function BindingAction()
	return GetBindingAction(ns.db.key, true)
end

-- After an order went out (PostClick runs in combat too): feedback, ping bookkeeping and the debug log.
ns.button:HookScript("PostClick", function(self, mouseButton, down)
	if not down then
		return
	end
	local order = self:GetAttribute("pc-last")
	local macro = self:GetAttribute("macrotext")
	if order == "ignore" then
		ns.Log("PostClick: ignored (neutral unit)")
		return
	end
	if macro:find("/ping", 1, true) and ns.PingWanted() then
		ns.RecordPing()
	end
	if order == "attack" then
		ns.ShowOrder("attack", UnitName("mouseover"))
	elseif order == "move" or order == "move-tap" then
		ns.ShowOrder("move")
	end
	ns.Log("PostClick order=%s macro=%s pending=%s binding=%s", order, (macro:gsub("\n", " | ")),
		C_PetInfo.IsPetOrderMoveToPending(), BindingAction())
end)

ns.followButton:HookScript("PostClick", function(self, mouseButton, down)
	if down then
		ns.ShowOrder("follow")
		ns.Log("PostClick follow")
	end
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
	Migrate(db)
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
	local ok, problem = pcall(ns.CreateOptions)
	if not ok then
		geterrorhandler()(problem)
	end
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

frame:SetScript("OnEvent", function(self, event, ...)
	handlers[event](...)
end)
for event in pairs(handlers) do
	frame:RegisterEvent(event)
end

-- slash command -------------------------------------------------------------------------------------------

local function Status()
	local db = ns.db
	ns.Print("%s | order %s | follow %s | neutral %s | target %s | ping %s | text %s | confirm %s",
		db.enabled and "on" or "off", ns.ChordText(db.key), ns.ChordText(db.followKey), db.neutral,
		tostring(db.autoTarget), db.ping, db.orderText, db.confirm)
	ns.Print("binding now: %s, state %s, gamepad interact button %s, debug %s (%s)", tostring(BindingAction()),
		tostring(ns.controller:GetAttribute("state-pc")), tostring(ns.controller:GetAttribute("pc-gpbutton")),
		db.debug and "on" or "off", db.debugOutput)
end

local function Help()
	ns.Print("/pcmd opens the options. Other commands:")
	print("  status - settings and the current binding")
	print("  confirm gamepad | rebind - place move orders with the same click, or the next click")
	print("  log [clear] - show the last 20 log lines, or clear the log")
end

SLASH_PETCOMMANDER1 = "/petcommander"
SLASH_PETCOMMANDER2 = "/pcmd"
SlashCmdList.PETCOMMANDER = function(msg)
	local db = ns.db
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = cmd:lower()
	if cmd == "" or cmd == "options" then
		ns.OpenOptions()
	elseif cmd == "status" then
		Status()
	elseif cmd == "confirm" then
		local mode = rest:lower()
		if not CONFIRM_MODES[mode] then
			ns.Print("usage: /pcmd confirm gamepad | rebind")
			return
		end
		db.confirm = mode
		ns.Apply()
		Status()
	elseif cmd == "log" then
		if rest:lower() == "clear" then
			wipe(db.log)
			ns.Print("log cleared")
		else
			for i = math.max(1, #db.log - 19), #db.log do
				print(db.log[i])
			end
		end
	else
		Help()
	end
end
