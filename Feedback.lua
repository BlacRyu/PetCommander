local addonName, ns = ...

-- Feedback when an order goes out: floating text at the cursor, a symbol and optional speech above the pet's
-- nameplate, and the bookkeeping that keeps pings under the game's limit (about 3 every 5 seconds) while that
-- can still be enforced.

local LABELS = { attack = "Attack", move = "Move", follow = "Follow" }
local COLORS = {
	attack = CreateColor(1, 0.3, 0.25),
	move = CreateColor(0.35, 1, 0.35),
	follow = CreateColor(0.35, 0.65, 1),
}
local FADE = 0.4             -- seconds of fading at the end of each element
local TEXT_DURATION = 0.5    -- cursor text: short, it loses meaning when the camera turns
local SYMBOL_DURATION = 0.8  -- overhead elements follow the pet, so they can stay a little longer
local SPEECH_DURATION = 1.6

local SPEECH = {
	attack = { "Attacking!", "Yes Sir!", "Charge!", "Leave this one to me!", "Grrr!" },
	move = { "On my way.", "Yes Sir!", "Moving.", "As you wish.", "Right away." },
	follow = { "By your side.", "Yes Sir!", "Right behind you.", "Coming!", "Falling back." },
}
local BATTLE_CRIES = { Alliance = "For the Alliance!", Horde = "For the Horde!" }
local BATTLE_CRY_CHANCE = 0.05 -- when attacking an enemy player

-- The CVar behind friendly player pet nameplates, which include your own pet's.
ns.PET_NAMEPLATE_CVAR = "nameplateShowFriendlyPlayerPets"

local function AddFade(region, duration, onFinished)
	local anim = region:CreateAnimationGroup()
	local fade = anim:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetStartDelay(duration - FADE)
	fade:SetDuration(FADE)
	anim:SetScript("OnFinished", onFinished)
	return anim
end

local function Restart(region)
	region:SetAlpha(1)
	region:Show()
	region.anim:Stop()
	region.anim:Play()
end

-- order text at the cursor --------------------------------------------------------------------------------

local holder = CreateFrame("Frame", nil, UIParent)
holder:SetAllPoints()
holder:SetFrameStrata("HIGH")
holder:EnableMouse(false)

local pool = {}

local function AcquireText()
	for _, text in ipairs(pool) do
		if not text.anim:IsPlaying() then
			return text
		end
	end
	local text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	text:SetShadowOffset(1, -1)
	text.anim = AddFade(text, TEXT_DURATION, function()
		text:Hide()
	end)
	local rise = text.anim:CreateAnimation("Translation")
	rise:SetOffset(0, 40)
	rise:SetDuration(TEXT_DURATION)
	rise:SetSmoothing("OUT")
	pool[#pool + 1] = text
	return text
end

local function ShowCursorText(kind, name, x, y)
	local text = AcquireText()
	text:ClearAllPoints()
	text:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, y + 14)
	local label = LABELS[kind]
	if name and not issecretvalue(name) then
		label = label .. ": " .. name
	end
	text:SetText(label)
	text:SetTextColor(COLORS[kind]:GetRGB())
	Restart(text)
end

-- above the pet ---------------------------------------------------------------------------------------------

-- Nameplate positions are secret in 12.x, and a region anchored to a nameplate may not depend on any other
-- frame ("Not allowed to depend on UIParent / WorldFrame / Frame"), so nothing can connect the pet to the
-- click. The symbol and speech are anchored to nothing but the nameplate (their parent doesn't matter).

local TEXTURES = "Interface/AddOns/" .. addonName .. "/textures/"
local SYMBOLS = {
	ping = { -- the ping wheel's icons (grayscale), tinted with the order colour
		attack = { atlas = "Ping_Wheel_Icon_Attack_Glow", size = 30, tint = true },
		move = { atlas = "Ping_Wheel_Icon_OnMyWay_Glow", size = 30, tint = true },
		follow = { atlas = "Ping_Wheel_Icon_Assist_Glow", size = 30, tint = true },
	},
	pinganimated = { -- the ping markers' own coloured animations; frame size and x offset from Blizzard_PingUI
		attack = { flipbook = "Ping_Marker_FlipBook_Attack", width = 55, height = 70, x = -12.2 },
		move = { flipbook = "Ping_Marker_FlipBook_OnMyWay", width = 50, height = 68, x = 0 },
		follow = { flipbook = "Ping_Marker_FlipBook_Assist", width = 81, height = 48, x = -17.5 },
	},
	wc3 = { -- Warcraft III command card icons, converted to TGA in textures/
		attack = { texture = TEXTURES .. "BTNAttack", size = 26 },
		move = { texture = TEXTURES .. "BTNMove", size = 26 },
		follow = { texture = TEXTURES .. "BTNStop", size = 26 },
	},
	petbar = { -- the pet action bar's own icons, their borders trimmed
		attack = { texture = PET_ATTACK_TEXTURE or "Interface/Icons/Ability_GhoulFrenzy", size = 24, crop = true },
		move = { texture = PET_MOVE_TO_TEXTURE or "Interface/Icons/Ability_Hunter_Pet_Goto", size = 24, crop = true },
		follow = { texture = PET_FOLLOW_TEXTURE or "Interface/Icons/Ability_Tracking", size = 24, crop = true },
	},
	exclamation = { atlas = "NPE_ExclamationPoint", size = 24, tint = true },
}
-- The ping marker flipbooks: 21 frames in a 4 x 6 grid over 0.7 s (Blizzard_PingUI.xml), shown at this scale.
local FLIPBOOK_ROWS, FLIPBOOK_COLUMNS, FLIPBOOK_FRAMES, FLIPBOOK_DURATION = 4, 6, 21, 0.7
local FLIPBOOK_SCALE = 0.55
-- Between the nameplate and the symbol below it / the speech above it. Negative because the nameplate frame
-- has invisible padding around its name and health bar (tuned in game).
local SYMBOL_GAP = -5

local overhead = CreateFrame("Frame", nil, UIParent)
overhead:SetAllPoints()
overhead:SetFrameStrata("HIGH")
overhead:EnableMouse(false)

-- The symbol lives on its own frame so one fade covers whichever texture shows it.
local symbolFrame = CreateFrame("Frame", nil, overhead)
symbolFrame:SetAllPoints()
symbolFrame:Hide()
symbolFrame.anim = AddFade(symbolFrame, SYMBOL_DURATION, function()
	symbolFrame:Hide()
end)
local symbol = symbolFrame:CreateTexture(nil, "OVERLAY")

-- A separate texture for the flipbooks, so their texture coordinates never leak into the static symbol.
local flipSymbol = symbolFrame:CreateTexture(nil, "OVERLAY")
flipSymbol:Hide()
local flipAnim = flipSymbol:CreateAnimationGroup()
local flip = flipAnim:CreateAnimation("FlipBook")
flip:SetFlipBookRows(FLIPBOOK_ROWS)
flip:SetFlipBookColumns(FLIPBOOK_COLUMNS)
flip:SetFlipBookFrames(FLIPBOOK_FRAMES)
flip:SetFlipBookFrameWidth(0)
flip:SetFlipBookFrameHeight(0)
flip:SetDuration(FLIPBOOK_DURATION)
flipAnim:SetScript("OnFinished", function()
	flipSymbol:Hide() -- after the last frame the texture would show the whole sheet
end)

local speech = overhead:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
speech:SetShadowOffset(1, -1)
speech:Hide()
speech.anim = AddFade(speech, SPEECH_DURATION, function()
	speech:Hide()
end)

local anchoredPlate -- the nameplate the overhead feedback is anchored to

local function HideOverhead()
	flipAnim:Stop()
	flipSymbol:Hide()
	symbolFrame.anim:Stop()
	symbolFrame:Hide()
	speech.anim:Stop()
	speech:Hide()
	anchoredPlate = nil
end

-- When the pet's nameplate goes away (out of range, hidden), drop the feedback instead of leaving it frozen
-- where the nameplate last was.
local events = CreateFrame("Frame")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:SetScript("OnEvent", function(_, _, unitToken)
	if not anchoredPlate then
		return
	end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unitToken)
	if ok and plate == anchoredPlate then
		HideOverhead()
	end
end)

local lastLine = {}

local function PickLine(kind, enemyPlayer)
	if enemyPlayer and math.random() < BATTLE_CRY_CHANCE then
		local cry = BATTLE_CRIES[UnitFactionGroup("player")]
		if cry then
			return cry
		end
	end
	local lines = SPEECH[kind]
	local index = math.random(#lines)
	if index == lastLine[kind] and #lines > 1 then
		index = index % #lines + 1 -- don't say the same thing twice in a row
	end
	lastLine[kind] = index
	return lines[index]
end

local function TrueOrSecret(v)
	return issecretvalue(v) or v
end

-- The pet's nameplate frame, or nil and why not.
function ns.PetNameplate()
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "pet")
	if not ok then
		return nil, "GetNamePlateForUnit failed: " .. tostring(plate)
	end
	if not plate then
		return nil, "the pet has no nameplate"
	end
	if not TrueOrSecret(plate:IsVisible()) then -- a secret "shown" counts as shown
		return nil, "the pet's nameplate is hidden"
	end
	return plate
end

function ns.PetNameplatesEnabled()
	return C_CVar.GetCVarBool(ns.PET_NAMEPLATE_CVAR)
end

-- Show the style's symbol for this order just below the nameplate, between it and the pet's head.
local function ShowSymbol(plate, spec, r, g, b)
	symbol:Hide()
	flipAnim:Stop()
	flipSymbol:Hide()
	if spec.flipbook then
		local width, height = spec.width * FLIPBOOK_SCALE, spec.height * FLIPBOOK_SCALE
		flipSymbol:SetAtlas(spec.flipbook, false)
		flipSymbol:SetSize(width, height)
		flipSymbol:ClearAllPoints()
		flipSymbol:SetPoint("TOP", plate, "BOTTOM", spec.x * FLIPBOOK_SCALE, -SYMBOL_GAP)
		flipSymbol:Show()
		flipAnim:Play()
		return
	end
	symbol:ClearAllPoints()
	symbol:SetPoint("TOP", plate, "BOTTOM", 0, -SYMBOL_GAP)
	symbol:SetSize(spec.size, spec.size)
	symbol:SetVertexColor(1, 1, 1)
	symbol:SetDesaturated(false)
	if spec.atlas then
		symbol:SetAtlas(spec.atlas)
	else
		symbol:SetTexture(spec.texture)
		if spec.crop then
			symbol:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		else
			symbol:SetTexCoord(0, 1, 0, 1)
		end
	end
	if spec.tint then
		symbol:SetDesaturated(true)
		symbol:SetVertexColor(r, g, b)
	end
	symbol:Show()
end

-- The symbol goes below the nameplate, the speech above it.
local function ShowOverhead(plate, kind, enemyPlayer)
	local db = ns.db
	anchoredPlate = plate
	local style = SYMBOLS[db.overhead]
	if style then
		ShowSymbol(plate, style[kind] or style, COLORS[kind]:GetRGB())
		Restart(symbolFrame)
	end
	if db.petSpeech then
		speech:ClearAllPoints()
		speech:SetPoint("BOTTOM", plate, "TOP", 0, SYMBOL_GAP)
		speech:SetText("\"" .. PickLine(kind, enemyPlayer) .. "\"")
		Restart(speech)
	end
end

-- shown when an order goes out ---------------------------------------------------------------------------

local reported -- first overhead error of the session, printed once so it can be reported

-- kind: "attack" | "move" | "follow"; name: the target's name for attacks (secret names are left out);
-- enemyPlayer: the attack target is an enemy player (for battle cries)
function ns.ShowOrder(kind, name, enemyPlayer)
	local db = ns.db
	if not LABELS[kind] then
		return
	end
	if db.orderText then
		local cx, cy = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		ShowCursorText(kind, name, cx / scale, cy / scale)
	end
	if db.overhead == "off" and not db.petSpeech then
		return
	end
	local plate, why = ns.PetNameplate()
	if plate then
		local ok, problem = pcall(ShowOverhead, plate, kind, enemyPlayer)
		if not ok then
			why = "error: " .. tostring(problem)
			HideOverhead()
			if not reported then
				reported = true
				ns.Print("couldn't show the overhead feedback: %s", problem)
			end
		end
	end
	ns.Log("overhead: %s", why or "shown")
end

-- pings -------------------------------------------------------------------------------------------------

local PING_LIMIT, PING_WINDOW = 3, 5
local pingTimes = {}

local function RecentPings()
	local now, count = GetTime(), 0
	for i = #pingTimes, 1, -1 do
		if now - pingTimes[i] < PING_WINDOW then
			count = count + 1
		else
			table.remove(pingTimes, i)
		end
	end
	return count
end

-- Whether the order macro's /ping line would fire with the current settings and group.
function ns.PingWanted()
	local mode = ns.db.ping
	return mode == "always" or (mode == "solo" and not IsInGroup())
end

-- Out of combat the click can leave the ping out instead of hitting the game's spam limit.
function ns.PingThrottled()
	return RecentPings() >= PING_LIMIT
end

function ns.RecordPing()
	pingTimes[#pingTimes + 1] = GetTime()
end
