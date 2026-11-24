local addonName, ns = ...

-- Every pet order goes through secure macro buttons clicked by override bindings: the order chord
-- (default ALT-BUTTON1) and an optional follow chord. Bindings only fire for clicks on the 3D world, never on
-- UI frames. Pet commands are protected, so this is the only way to issue them, and it keeps working in combat.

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
controller:SetAttribute("_onstate-pc", [[
	self:RunAttribute("pc-bind", newstate)
]])

-- Decide the order at click time. Out of combat, Core.lua's PreClick leaves a richer decision in
-- "pc-override"; in combat only macro conditionals are available: attack what's hostile, else move.
--
-- /petmoveto only starts a pending order that a world click must confirm (start + stop of the left-click
-- action). "gamepad" confirms it within the same macro by tapping the Camelot gamepad bar's interact button,
-- whose tap handler does exactly that when a move order is pending. "rebind" hands the chord to the
-- left-click action so the next click places the order.
SecureHandlerWrapScript(button, "OnClick", controller, [[
	if not down then
		return -- with useOnKeyDown the order already went out on the down event; leave the release alone
	end
	local mode = self:GetAttribute("pc-override")
	self:SetAttribute("pc-override", nil)
	if not mode then
		mode = SecureCmdOptionParse("[@mouseover,harm,nodead] attack; move")
	end
	local message = mode
	if mode == "attack" then
		self:SetAttribute("macrotext", "/petattack [@mouseover]")
	elseif mode == "follow" then
		self:SetAttribute("macrotext", "/petfollow")
	elseif mode == "move" then
		local tap = owner:GetAttribute("pc-confirm") == "gamepad" and owner:GetAttribute("pc-gpbutton")
		if tap then
			local click = "/click [@pet,exists,nodead] " .. tap .. " LeftButton"
			self:SetAttribute("macrotext", "/petmoveto\n" .. click .. " true\n" .. click)
			message = "move-tap"
		else
			self:SetAttribute("macrotext", "/petmoveto")
		end
	else
		return false
	end
	self:SetAttribute("pc-last", message)
	return nil, message
]], [[
	if message == "move" then
		owner:SetBinding(true, owner:GetAttribute("pc-key"), "CAMERAORSELECTORMOVE")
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
	controller:SetAttribute("pc-key", db.key)
	controller:SetAttribute("pc-followkey", db.followKey)
	controller:SetAttribute("pc-confirm", db.confirm)
	controller:SetAttribute("pc-gpbutton", gpName)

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
