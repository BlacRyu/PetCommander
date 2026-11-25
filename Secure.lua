local addonName, ns = ...

-- Every pet order goes through secure macro buttons clicked by override bindings: the order chord and an
-- optional follow chord. Bindings only fire for clicks on the 3D world, never on UI frames. Pet commands are
-- protected, so this is the only way to issue them, and it keeps working in combat.

local controller = CreateFrame("Frame", "PetCommanderController", UIParent, "SecureHandlerStateTemplate")
local button = CreateFrame("Button", "PetCommanderButton", UIParent, "SecureActionButtonTemplate")
local followButton = CreateFrame("Button", "PetCommanderFollowButton", UIParent, "SecureActionButtonTemplate")
ns.controller, ns.button, ns.followButton = controller, button, followButton

for _, b in ipairs({ button, followButton }) do
	b:SetAttribute("type", "macro")
	-- Act on mouse down, so a move order is already pending when the mouse button is released.
	b:SetAttribute("useOnKeyDown", true)
	b:RegisterForClicks("AnyDown", "AnyUp")
end
button:SetAttribute("macrotext", "")
followButton:SetAttribute("macrotext", "/petfollow")

-- Double-tap detection in combat. Secure code has no clock, but it can read the cursor through a protected
-- full-screen frame. Each order shows a small "tap zone" around the cursor, registered to hide the moment the
-- cursor leaves it; the zone is also hidden when the chord's modifier is released. A tap while the zone is
-- still shown is the second tap of a double-tap. (Out of combat, Core.lua also applies the time window.)
ns.TAP_SLOP = 6 -- how far (in cursor units, about pixels) the cursor may drift between the two taps
local screen = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
screen:SetAllPoints(UIParent)
local zone = CreateFrame("Frame", nil, screen, "SecureFrameTemplate")
zone:Hide()
controller:SetFrameRef("screen", screen)
controller:SetFrameRef("zone", zone)

-- (Re)bind the chords unless the state is "off". Runs in the restricted environment.
controller:SetAttribute("pc-bind", [[
	local state = ...
	self:ClearBindings()
	if state == "off" then
		return
	end
	local key, followKey = self:GetAttribute("pc-key"), self:GetAttribute("pc-followkey")
	if key then
		self:SetBindingClick(true, key, "PetCommanderButton", "LeftButton")
	end
	if followKey then
		self:SetBindingClick(true, followKey, "PetCommanderFollowButton", "LeftButton")
	end
]])

-- The state driver changes "state-pc" when the pet, the modifier or the mouseover changes. Rebinding then
-- also restores the chord after a "rebind" move order temporarily handed it to CAMERAORSELECTORMOVE.
-- "idle"/"off" mean the modifier was released (or the pet is gone), which ends a double-tap.
controller:SetAttribute("_onstate-pc", [[
	if newstate == "idle" or newstate == "off" then
		self:GetFrameRef("zone"):Hide()
	end
	self:RunAttribute("pc-bind", newstate)
]])

-- Decide the order at click time. Out of combat, Core.lua's PreClick leaves the full decision in
-- "pc-override" (and "pc-noping" when pings would be throttled); in combat only macro conditionals and the
-- tap zone are available: follow on a double-tap, else attack what's hostile, else move.
--
-- /petmoveto only starts a pending order that a world click must confirm (start + stop of the left-click
-- action). "gamepad" confirms it within the same macro by tapping the Camelot gamepad bar's interact button,
-- whose tap handler does exactly that when a move order is pending. "rebind" hands the chord to the
-- left-click action so the next click places the order.
--
-- Pings use the numeric /ping types, which don't depend on the client language: 1 = Attack, 3 = On My Way.
SecureHandlerWrapScript(button, "OnClick", controller, [[
	if not down then
		return -- with useOnKeyDown the order already went out on the down event; leave the release alone
	end
	local mode = self:GetAttribute("pc-override")
	local noPing = self:GetAttribute("pc-noping")
	self:SetAttribute("pc-override", nil)
	self:SetAttribute("pc-noping", nil)

	local doubleTap = owner:GetAttribute("pc-doubletap")
	local zone, screen = owner:GetFrameRef("zone"), owner:GetFrameRef("screen")
	local fx, fy = screen:GetMousePosition()
	local x = fx and fx * screen:GetWidth()
	local y = fy and fy * screen:GetHeight()
	if not mode and doubleTap and x and zone:IsShown() then
		-- the zone hides when the cursor leaves it; the distance check also covers a cursor that left
		-- before the hover driver's first update
		local slop = zone:GetWidth() / 2
		if abs(x - (zone:GetAttribute("pc-x") or -1e6)) <= slop and abs(y - (zone:GetAttribute("pc-y") or -1e6)) <= slop then
			mode = "follow"
		end
	end
	if not mode then
		mode = SecureCmdOptionParse("[@mouseover,harm,nodead] attack; move")
	end

	-- every tap but the second of a double-tap opens a new tap zone around the cursor
	if mode == "follow" then
		zone:Hide()
	elseif doubleTap and x then
		zone:SetAttribute("pc-x", x)
		zone:SetAttribute("pc-y", y)
		zone:ClearAllPoints()
		zone:SetPoint("CENTER", screen, "BOTTOMLEFT", x, y)
		zone:Show()
		zone:RegisterAutoHide(0)
	end

	local pingMode = owner:GetAttribute("pc-ping")
	local ping = not noPing and pingMode ~= "off"
	local pingSuffix = (pingMode == "solo") and ",nogroup] " or "] "

	local message = mode
	local macro
	if mode == "follow" then
		macro = "/petfollow"
	elseif mode == "attack" then
		macro = "/petattack [@mouseover]"
		if owner:GetAttribute("pc-autotarget") then
			macro = "/target [@mouseover]\n" .. macro
		end
		if owner:GetAttribute("pc-afterfight") == "return" then
			macro = "/petfollow\n" .. macro -- after the kill the pet returns to its last order: following you
		end
		if ping then
			macro = macro .. "\n/ping [@mouseover" .. pingSuffix .. "1"
		end
	elseif mode == "move" then
		macro = "/petmoveto"
		local tap = owner:GetAttribute("pc-confirm") == "gamepad" and owner:GetAttribute("pc-gpbutton")
		if tap then
			local click = "/click [@pet,exists,nodead] " .. tap .. " LeftButton"
			macro = macro .. "\n" .. click .. " true\n" .. click
			message = "move-tap"
		end
		if ping then
			macro = macro .. "\n/ping [@cursor" .. pingSuffix .. "3"
		end
	else
		self:SetAttribute("pc-last", "ignore")
		return false -- "ignore", or anything unexpected: no order
	end
	self:SetAttribute("macrotext", macro)
	self:SetAttribute("pc-last", message)
	return nil, message
]], [[
	local key = owner:GetAttribute("pc-key")
	if message == "move" and key then
		owner:SetBinding(true, key, "CAMERAORSELECTORMOVE")
	end
]])

local REBIND = [[ self:RunAttribute("pc-bind", self:GetAttribute("state-pc")) ]]

-- "ALT-CTRL-BUTTON1" -> "mod:alt,mod:ctrl"
local function ModifierConditions(key)
	local mods = {}
	for mod in key:gmatch("(%u+)%-") do
		mods[#mods + 1] = "mod:" .. mod:lower()
	end
	return table.concat(mods, ",")
end

-- The Camelot gamepad action bar's interact button. Its OnClick (Blizzard code) confirms a pending pet move
-- order with a simulated world click. Returns its name if a secure /click can reach it.
local function FindGamepadInteractButton()
	local ok, interact = pcall(function()
		return GamepadMainActionBarFrame.PageUnit.actionBars.topBar.Right.ActionButton1
	end)
	if not (ok and interact) then
		return nil, "not found"
	end
	local name = interact:GetName()
	if not name then
		return nil, "has no global name"
	end
	if _G[name] ~= interact then
		return nil, ("global %s is a different frame"):format(name)
	end
	if interact:HasAccessConstraints() or interact:HasAnyForbiddenAspects(Enum.ForbiddenAspect.ScriptedInput) then
		return nil, "is protected against scripted clicks"
	end
	return name
end

-- Size the tap zone so the cursor may drift ns.TAP_SLOP cursor units (about pixels) either way.
local function SizeZone()
	local size = 2 * ns.TAP_SLOP / zone:GetEffectiveScale()
	zone:SetSize(size, size)
end

-- Push the saved settings into the secure frames. Only possible outside combat lockdown; returns false
-- (and retries after combat) otherwise.
function ns.ApplySecureSettings()
	if InCombatLockdown() then
		ns.applyAfterCombat = true
		return false
	end
	ns.applyAfterCombat = nil
	local db = ns.db
	local gpName, gpProblem = FindGamepadInteractButton()
	ns.Log("gamepad interact button: %s", gpName or gpProblem)
	controller:SetAttribute("pc-key", db.key ~= "" and db.key or nil)
	controller:SetAttribute("pc-followkey", db.followKey ~= "" and db.followKey or nil)
	controller:SetAttribute("pc-confirm", db.confirm)
	controller:SetAttribute("pc-gpbutton", gpName)
	controller:SetAttribute("pc-autotarget", db.autoTarget)
	controller:SetAttribute("pc-afterfight", db.afterFight)
	controller:SetAttribute("pc-doubletap", db.followDoubleTap)
	controller:SetAttribute("pc-ping", C_Ping.IsPingSystemEnabled() and db.ping or "off")
	SizeZone()
	zone:Hide()

	local driver = "off"
	if db.enabled then
		local off = "[nopet][@pet,dead][petbattle][vehicleui][overridebar][possessbar] off; "
		local mods = ModifierConditions(db.key)
		if mods ~= "" then
			driver = ("%s[@mouseover,exists,%s] unit; [%s] held; idle"):format(off, mods, mods)
		else
			driver = off .. "[@mouseover,exists] unit; idle"
		end
	end
	RegisterStateDriver(controller, "pc", driver)
	SecureHandlerExecute(controller, REBIND) -- the state may not have changed, so rebind explicitly
	return true, gpName
end

-- Restore the chord binding right away (out of combat only; in combat the state driver does it).
function ns.RestoreBinding()
	if not InCombatLockdown() then
		SecureHandlerExecute(controller, REBIND)
	end
end

-- The UI scale changes the tap zone's size in screen pixels.
function ns.OnUIScaleChanged()
	if not InCombatLockdown() then
		SizeZone()
	end
end
