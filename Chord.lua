local addonName, ns = ...

-- Binding chords: readable names ("CTRL-BUTTON2" -> "Ctrl + Right Mouse") and capturing a new chord.
-- Capture shows a full-screen overlay that takes every key and mouse button: the chord is the modifiers held
-- plus the first other key or button, confirmed when anything is released. Esc, or 5 seconds without a
-- press, cancels.

local MODIFIERS = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", META = "Cmd" }
local MOUSE = {
	BUTTON1 = "Left Mouse", BUTTON2 = "Right Mouse", BUTTON3 = "Middle Mouse",
	MOUSEWHEELUP = "Mouse Wheel Up", MOUSEWHEELDOWN = "Mouse Wheel Down",
}
local TIMEOUT = 5

-- "ALT-CTRL--" -> { "ALT", "CTRL" }, "-"
function ns.SplitChord(chord)
	local mods, rest = {}, chord
	while true do
		local mod, tail = rest:match("^(%u+)%-(.+)$")
		if not (mod and MODIFIERS[mod]) then
			break
		end
		mods[#mods + 1] = mod
		rest = tail
	end
	return mods, rest
end

function ns.ChordText(chord)
	if not chord or chord == "" then
		return NONE or "None"
	end
	local mods, base = ns.SplitChord(chord)
	local parts = {}
	for _, mod in ipairs(mods) do
		parts[#parts + 1] = MODIFIERS[mod]
	end
	local number = base:match("^BUTTON(%d+)$")
	parts[#parts + 1] = MOUSE[base] or (number and "Mouse " .. number) or GetBindingText(base, "KEY_")
	return table.concat(parts, " + ")
end

-- Left/right click without a modifier would take over ordinary clicking.
local function Problem(chord)
	local mods, base = ns.SplitChord(chord)
	if #mods == 0 and (base == "BUTTON1" or base == "BUTTON2") then
		return "Left and right click need a modifier"
	end
end

-- capture overlay ---------------------------------------------------------------------------------------

local overlay = CreateFrame("Frame", nil, UIParent)
overlay:SetAllPoints()
overlay:SetFrameStrata("FULLSCREEN_DIALOG")
overlay:SetToplevel(true)
overlay:EnableMouse(true)
overlay:EnableMouseWheel(true)
overlay:EnableKeyboard(true)
overlay:Hide()

local shade = overlay:CreateTexture(nil, "BACKGROUND")
shade:SetAllPoints()
shade:SetColorTexture(0, 0, 0, 0.55)

local title = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
title:SetPoint("CENTER", 0, 40)
local prompt = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
prompt:SetPoint("TOP", title, "BOTTOM", 0, -16)
local hint = overlay:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
hint:SetPoint("TOP", prompt, "BOTTOM", 0, -12)

local active -- { onDone = function(chord|nil), chord = string|nil, timer = handle }

local function StartTimer()
	if active.timer then
		active.timer:Cancel()
	end
	active.timer = C_Timer.NewTimer(TIMEOUT, function()
		ns.CancelChordCapture()
	end)
end

local function StopTimer()
	if active.timer then
		active.timer:Cancel()
		active.timer = nil
	end
end

local function Finish(chord)
	if not active then
		return
	end
	local onDone = active.onDone
	StopTimer()
	active = nil
	overlay:Hide()
	onDone(chord)
end

function ns.CancelChordCapture()
	Finish(nil)
end

-- what: label of the chord being set; onDone(chord) gets the new chord, or nil if cancelled
function ns.CaptureChord(what, onDone)
	if active then
		Finish(nil)
	end
	if InCombatLockdown() then
		onDone(nil)
		return false
	end
	active = { onDone = onDone }
	title:SetText(what)
	prompt:SetText("Hold any modifiers, then press a key or mouse button")
	hint:SetText(("Esc or %d seconds without a press cancels"):format(TIMEOUT))
	overlay:Show()
	overlay:SetPropagateKeyboardInput(false)
	StartTimer()
	return true
end

-- key is a binding key name ("Q", "BUTTON2", "LSHIFT", ...)
local function OnPress(key)
	if not active then
		return
	end
	if key == "ESCAPE" then
		Finish(nil)
		return
	end
	StopTimer()
	if IsMetaKey(key) or active.chord then
		return
	end
	local chord = CreateKeyChordStringUsingMetaKeyState(key)
	local problem = Problem(chord)
	if problem then
		prompt:SetText(problem)
		return
	end
	active.chord = chord
	prompt:SetText(ns.ChordText(chord))
	hint:SetText("Release to confirm")
end

local function OnRelease()
	if not active then
		return
	end
	if active.chord then
		Finish(active.chord)
	elseif not IsModifierKeyDown() then
		StartTimer() -- only modifiers were pressed; keep listening
	end
end

overlay:SetScript("OnKeyDown", function(_, key)
	OnPress(key)
end)
overlay:SetScript("OnKeyUp", function()
	OnRelease()
end)
overlay:SetScript("OnMouseDown", function(_, button)
	OnPress(GetConvertedKeyOrButton(button))
end)
overlay:SetScript("OnMouseUp", function()
	OnRelease()
end)
overlay:SetScript("OnMouseWheel", function(_, delta)
	OnPress(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
	OnRelease() -- a wheel step has no release
end)
overlay:SetScript("OnHide", function()
	if active then
		Finish(nil)
	end
end)
