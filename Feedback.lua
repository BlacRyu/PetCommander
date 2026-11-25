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
	move = { "On my way.", "Yes Sir!", "Moving.", "As you wish." },
	follow = { "By your side.", "Yes Sir!", "Right behind you.", "Coming!" },
}
local BATTLE_CRIES = { Alliance = "For the Alliance!", Horde = "For the Horde!" }
local BATTLE_CRY_CHANCE = 0.25 -- when attacking an enemy player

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

local SYMBOLS = {
	icons = {
		attack = { atlas = "Crosshair_Attack_64", size = 24, tint = true },
		move = { arrow = true, size = 26 }, -- drawn with lines: the game's arrows are chevrons without a tail
		follow = { square = true, size = 12 },
	},
	petbar = { -- the pet action bar's own icons
		attack = { texture = PET_ATTACK_TEXTURE or "Interface/Icons/Ability_GhoulFrenzy", size = 24 },
		move = { texture = PET_MOVE_TO_TEXTURE or "Interface/Icons/Ability_Hunter_Pet_Goto", size = 24 },
		follow = { texture = PET_FOLLOW_TEXTURE or "Interface/Icons/Ability_Tracking", size = 24 },
	},
	exclamation = { atlas = "NPE_ExclamationPoint", size = 24, tint = true },
}
local ARROW_THICKNESS = 6

local overhead = CreateFrame("Frame", nil, UIParent)
overhead:SetAllPoints()
overhead:SetFrameStrata("HIGH")
overhead:EnableMouse(false)

-- The symbol (a texture, or the arrow's lines) lives on its own frame so one fade covers all its parts.
local symbolFrame = CreateFrame("Frame", nil, overhead)
symbolFrame:SetAllPoints()
symbolFrame:Hide()
symbolFrame.anim = AddFade(symbolFrame, SYMBOL_DURATION, function()
	symbolFrame:Hide()
end)
local symbol = symbolFrame:CreateTexture(nil, "OVERLAY")
local arrow = {}
for i = 1, 3 do
	local line = symbolFrame:CreateLine(nil, "OVERLAY")
	line:SetThickness(ARROW_THICKNESS)
	arrow[i] = line
end

local speech = overhead:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
speech:SetShadowOffset(1, -1)
speech:Hide()
speech.anim = AddFade(speech, SPEECH_DURATION, function()
	speech:Hide()
end)

local anchoredPlate -- the nameplate the overhead feedback is anchored to

-- A thick downward arrow with a tail, its tip `bottom` above the nameplate. Lines anchored with both ends to
-- the nameplate depend on nothing else, so they are allowed.
local function DrawArrow(plate, bottom, size, r, g, b)
	local head = size * 0.42
	local segments = {
		{ 0, bottom + size, 0, bottom + ARROW_THICKNESS / 2 }, -- tail
		{ 0, bottom, -head * 0.8, bottom + head },             -- left half of the head
		{ 0, bottom, head * 0.8, bottom + head },              -- right half
	}
	for i, segment in ipairs(segments) do
		local line = arrow[i]
		line:ClearAllPoints()
		line:SetStartPoint("TOP", plate, segment[1], segment[2])
		line:SetEndPoint("TOP", plate, segment[3], segment[4])
		line:SetColorTexture(r, g, b, 0.95)
		line:Show()
	end
end

local function HideOverhead()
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

local function ShowOverhead(plate, kind, enemyPlayer)
	local db = ns.db
	local r, g, b = COLORS[kind]:GetRGB()
	local offset = 2
	anchoredPlate = plate
	if db.overhead ~= "off" then
		local spec = SYMBOLS[db.overhead]
		spec = spec[kind] or spec
		for _, line in ipairs(arrow) do
			line:Hide()
		end
		symbol:Hide()
		if spec.arrow then
			DrawArrow(plate, offset, spec.size, r, g, b)
		else
			symbol:ClearAllPoints()
			symbol:SetPoint("BOTTOM", plate, "TOP", 0, offset)
			symbol:SetSize(spec.size, spec.size)
			symbol:SetVertexColor(1, 1, 1)
			symbol:SetDesaturated(false)
			if spec.square then
				symbol:SetColorTexture(r, g, b, 0.95)
			elseif spec.atlas then
				symbol:SetAtlas(spec.atlas)
			else
				symbol:SetTexture(spec.texture)
				symbol:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the icon border
			end
			if spec.tint then
				symbol:SetDesaturated(true)
				symbol:SetVertexColor(r, g, b)
			end
			symbol:Show()
		end
		Restart(symbolFrame)
		offset = offset + spec.size + 2
	end
	if db.petSpeech then
		speech:ClearAllPoints()
		speech:SetPoint("BOTTOM", plate, "TOP", 0, offset)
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
