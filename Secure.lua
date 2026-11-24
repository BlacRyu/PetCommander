local addonName, ns = ...

-- Every pet order goes through one secure macro button. An override binding on the configured chord
-- (default ALT-BUTTON1) clicks it; bindings only fire for clicks on the 3D world, never on UI frames.
-- Pet commands are protected, so this is the only way to issue them, and it keeps working in combat.

local BUTTON_NAME = "PetCommanderButton"

local controller = CreateFrame("Frame", "PetCommanderController", UIParent, "SecureHandlerStateTemplate")
local button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
ns.controller, ns.button = controller, button

button:SetAttribute("type", "macro")
button:SetAttribute("macrotext", "")
-- Act on mouse down, so a move order is already pending when the mouse button is released.
button:SetAttribute("useOnKeyDown", true)
button:RegisterForClicks("AnyDown", "AnyUp")

-- (Re)bind the chord to the button unless the state is "off". Runs in the restricted environment.
controller:SetAttribute("pc-bind", [[
	local state = ...
	self:ClearBindings()
	local key = self:GetAttribute("pc-key")
	if key and state ~= "off" then
		self:SetBindingClick(true, key, "PetCommanderButton", "LeftButton")
	end
]])

-- The state driver changes "state-pc" when the pet, the modifier or the mouseover changes. Rebinding then
-- also restores the chord after a move order temporarily handed it to CAMERAORSELECTORMOVE.
controller:SetAttribute("_onstate-pc", [[
	self:RunAttribute("pc-bind", newstate)
]])

-- Decide the order at click time. Out of combat, Core.lua's PreClick leaves a richer decision in
-- "pc-override"; in combat only macro conditionals are available: attack what's hostile, else move.
SecureHandlerWrapScript(button, "OnClick", controller, [[
	if not down then
		return -- with useOnKeyDown the order already went out on the down event; leave the release alone
	end
	local mode = self:GetAttribute("pc-override")
	self:SetAttribute("pc-override", nil)
	if not mode then
		mode = SecureCmdOptionParse("[@mouseover,harm,nodead] attack; move")
	end
	if mode == "attack" then
		self:SetAttribute("macrotext", "/petattack [@mouseover]")
	elseif mode == "follow" then
		self:SetAttribute("macrotext", "/petfollow")
	elseif mode == "move" then
		self:SetAttribute("macrotext", "/petmoveto")
	else
		return false
	end
	self:SetAttribute("pc-last", mode)
	return nil, mode
]], [[
	-- /petmoveto only starts a pending order that a world click must confirm. Hand the chord to the
	-- normal left-click action so this click's release (or the next click) can place it.
	if message == "move" then
		local key = owner:GetAttribute("pc-key")
		local confirm = owner:GetAttribute("pc-confirm")
		if confirm == "rebind" then
			owner:SetBinding(true, key, "CAMERAORSELECTORMOVE")
		elseif confirm == "clear" then
			owner:ClearBinding(key)
		end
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

-- Push the saved settings into the secure frames. Only possible outside combat lockdown; returns false
-- (and retries after combat) otherwise.
function ns.ApplySecureSettings()
	if InCombatLockdown() then
		ns.applyAfterCombat = true
		return false
	end
	ns.applyAfterCombat = nil
	local db = ns.db
	controller:SetAttribute("pc-key", db.key)
	controller:SetAttribute("pc-confirm", db.confirm)

	local driver = "off"
	if db.enabled then
		local off = "[nopet][petbattle][vehicleui][overridebar][possessbar] off; "
		local mods = ModifierConditions(db.key)
		if mods ~= "" then
			driver = ("%s[@mouseover,exists,%s] unit; [%s] held; idle"):format(off, mods, mods)
		else
			driver = off .. "[@mouseover,exists] unit; idle"
		end
	end
	RegisterStateDriver(controller, "pc", driver)
	SecureHandlerExecute(controller, REBIND) -- the state may not have changed, so rebind explicitly
	return true
end

-- Restore the chord binding right away (out of combat only; in combat the state driver does it).
function ns.RestoreBinding()
	if not InCombatLockdown() then
		SecureHandlerExecute(controller, REBIND)
	end
end
