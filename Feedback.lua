local addonName, ns = ...

-- Feedback when an order goes out: floating text at the cursor, a line from the pet's nameplate to the
-- cursor, and the bookkeeping that keeps pings under the game's limit (about 3 every 5
-- seconds) while that can still be enforced.

local LABELS = { attack = "Attack", move = "Move", follow = "Follow" }
local COLORS = {
	attack = CreateColor(1, 0.35, 0.3),
	move = CreateColor(0.45, 1, 0.45),
	follow = CreateColor(0.45, 0.75, 1),
}
local DURATION = 0.5          -- seconds the text and the line stay up
local FADE_DELAY = 0.1
local LINE_THICKNESS = 3
local MARKER_SIZE = 9
local PET_MARKER_SIZE = 14

-- The CVar behind friendly player pet nameplates, which include your own pet's.
ns.PET_NAMEPLATE_CVAR = "nameplateShowFriendlyPlayerPets"

local holder = CreateFrame("Frame", nil, UIParent)
holder:SetAllPoints()
holder:SetFrameStrata("HIGH")
holder:EnableMouse(false)

local function AddFade(region, onFinished)
	local anim = region:CreateAnimationGroup()
	local fade = anim:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetStartDelay(FADE_DELAY)
	fade:SetDuration(DURATION - FADE_DELAY)
	anim:SetScript("OnFinished", onFinished)
	return anim
end

-- order text ----------------------------------------------------------------------------------------------

local pool = {}

local function AcquireText()
	for _, text in ipairs(pool) do
		if not text.anim:IsPlaying() then
			return text
		end
	end
	local text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	text:SetShadowOffset(1, -1)
	local anim = AddFade(text, function()
		text:Hide()
	end)
	local rise = anim:CreateAnimation("Translation")
	rise:SetOffset(0, 40)
	rise:SetDuration(DURATION)
	rise:SetSmoothing("OUT")
	text.anim = anim
	pool[#pool + 1] = text
	return text
end

-- pointer line --------------------------------------------------------------------------------------------

-- Nameplate positions are secret in 12.x (GetCenter/GetRect are SecretWhenAnchoringSecret), so the line is
-- anchored to the nameplate instead of drawn from coordinates. Without the angle there's no arrowhead; the
-- line fades in along its length (a gradient follows the line's own direction) and ends in a diamond marker.
--
-- A region anchored to a nameplate may not also depend on UIParent or WorldFrame ("Not allowed to depend on
-- ..."). So the click end is a parentless frame placed in screen coordinates (its scale is 1, the units of
-- GetCursorPosition). If the game refuses that too, a diamond flashes on the pet's nameplate instead,
-- anchored to nothing but the nameplate.
local clickFrame = CreateFrame("Frame")
clickFrame:SetSize(1, 1)
clickFrame:SetFrameStrata("HIGH")
clickFrame:EnableMouse(false)
local shaft = clickFrame:CreateLine(nil, "ARTWORK")
shaft:SetThickness(LINE_THICKNESS)
shaft:SetColorTexture(1, 1, 1, 1)
shaft:Hide()
local clickMarker = clickFrame:CreateTexture(nil, "OVERLAY")
clickMarker:SetSize(MARKER_SIZE, MARKER_SIZE)
clickMarker:SetPoint("CENTER")
clickMarker:SetRotation(math.rad(45))
clickMarker:Hide()
local lineAnim = AddFade(clickFrame, function()
	shaft:Hide()
	clickMarker:Hide()
end)

local petMarkerFrame = CreateFrame("Frame", nil, UIParent)
petMarkerFrame:SetAllPoints()
petMarkerFrame:SetFrameStrata("HIGH")
petMarkerFrame:EnableMouse(false)
local petMarker = petMarkerFrame:CreateTexture(nil, "OVERLAY")
petMarker:SetSize(PET_MARKER_SIZE, PET_MARKER_SIZE)
petMarker:SetRotation(math.rad(45))
petMarker:Hide()
local petMarkerAnim = AddFade(petMarkerFrame, function()
	petMarker:Hide()
end)

local lineRefused -- why the game refused the line this session; then only the nameplate marker is used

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

local function DrawLine(plate, r, g, b, cx, cy)
	local steps = {
		{ "click point", function()
			clickFrame:ClearAllPoints()
			clickFrame:SetPoint("CENTER", nil, "BOTTOMLEFT", cx, cy)
			clickMarker:SetColorTexture(r, g, b, 0.95)
		end },
		{ "clear points", shaft.ClearAllPoints, shaft },
		{ "start point", shaft.SetStartPoint, shaft, "CENTER", plate, 0, 0 },
		{ "end point", shaft.SetEndPoint, shaft, "CENTER", clickFrame, 0, 0 },
	}
	for _, step in ipairs(steps) do
		local ok, problem = pcall(step[2], unpack(step, 3))
		if not ok then
			shaft:ClearAllPoints()
			return false, ("%s: %s"):format(step[1], tostring(problem))
		end
	end
	-- the gradient is a nicety; fall back to a plain colour if lines don't take one
	if not pcall(shaft.SetGradient, shaft, "HORIZONTAL", CreateColor(r, g, b, 0.15), CreateColor(r, g, b, 0.95)) then
		shaft:SetColorTexture(r, g, b, 0.9)
	end
	shaft:Show()
	clickMarker:Show()
	lineAnim:Stop()
	lineAnim:Play()
	return true
end

local function FlashPetMarker(plate, r, g, b)
	petMarker:ClearAllPoints()
	petMarker:SetPoint("BOTTOM", plate, "TOP", 0, 2)
	petMarker:SetColorTexture(r, g, b, 0.95)
	petMarker:Show()
	petMarkerAnim:Stop()
	petMarkerAnim:Play()
end

-- Point from the pet to the order at the cursor (cx, cy from GetCursorPosition): a line if the game allows
-- it, else a marker on the pet's nameplate. Returns true and what was shown, or false and why not.
local function PointAtOrder(kind, cx, cy)
	local plate, why = ns.PetNameplate()
	if not plate then
		return false, why
	end
	local r, g, b = COLORS[kind]:GetRGB()
	if not lineRefused then
		local ok, problem = DrawLine(plate, r, g, b, cx, cy)
		if ok then
			return true, "line"
		end
		lineRefused = problem
		ns.Print("the game doesn't allow a line from the pet's nameplate (%s); flashing a marker on it instead",
			problem)
	end
	FlashPetMarker(plate, r, g, b)
	return true, "nameplate marker (line refused: " .. lineRefused .. ")"
end

local reported -- first line problem of the session, printed once so it can be reported

-- kind: "attack" | "move" | "follow"; name: the target's name for attacks (secret names are left out)
function ns.ShowOrder(kind, name)
	local db = ns.db
	local label = LABELS[kind]
	if not label then
		return
	end
	local cx, cy = GetCursorPosition()
	local uiScale = UIParent:GetEffectiveScale()
	local x, y = cx / uiScale, cy / uiScale

	if db.orderText then
		local text = AcquireText()
		text:ClearAllPoints()
		text:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, y + 14)
		if name and not issecretvalue(name) then
			label = label .. ": " .. name
		end
		text:SetText(label)
		text:SetTextColor(COLORS[kind]:GetRGB())
		text:SetAlpha(1)
		text:Show()
		text.anim:Stop()
		text.anim:Play()
	end

	if db.orderLine and kind ~= "follow" then
		local ok, shown, how = pcall(PointAtOrder, kind, cx, cy)
		if not ok then
			shown, how = false, "error: " .. tostring(shown)
		end
		if not shown then
			shaft:Hide()
			clickMarker:Hide()
			petMarker:Hide()
			db.lastLineProblem = how
			if not reported and tostring(how):find("^error") then
				reported = true
				ns.Print("couldn't point at the order: %s", how)
			end
		end
		ns.Log("order line: %s", how)
	end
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
