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
		attack = { atlas = "Crosshair_Attack_64", size = 24 },
		move = { atlas = "NPE_ArrowDown", size = 24 },
		follow = { square = true, size = 12 },
	},
	exclamation = { atlas = "NPE_ExclamationPoint", size = 24 },
}

local overhead = CreateFrame("Frame", nil, UIParent)
overhead:SetAllPoints()
overhead:SetFrameStrata("HIGH")
overhead:EnableMouse(false)

local symbol = overhead:CreateTexture(nil, "OVERLAY")
symbol:Hide()
symbol.anim = AddFade(symbol, SYMBOL_DURATION, function()
	symbol:Hide()
end)

local speech = overhead:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
speech:SetShadowOffset(1, -1)
speech:Hide()
speech.anim = AddFade(speech, SPEECH_DURATION, function()
	speech:Hide()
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
	if db.overhead ~= "off" then
		local spec = SYMBOLS[db.overhead]
		spec = spec[kind] or spec
		symbol:ClearAllPoints()
		symbol:SetPoint("BOTTOM", plate, "TOP", 0, offset)
		symbol:SetSize(spec.size, spec.size)
		symbol:SetVertexColor(1, 1, 1)
		if spec.square then
			symbol:SetColorTexture(r, g, b, 0.95)
			symbol:SetDesaturated(false)
		else
			symbol:SetAtlas(spec.atlas)
			symbol:SetDesaturated(true)
			symbol:SetVertexColor(r, g, b)
		end
		Restart(symbol)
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
			symbol:Hide()
			speech:Hide()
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
