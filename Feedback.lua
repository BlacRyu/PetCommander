local addonName, ns = ...

-- Feedback when an order goes out: floating text at the cursor, a line with an arrowhead from the pet's
-- nameplate to the cursor, and the bookkeeping that keeps pings under the game's limit (about 3 every 5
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
local ARROW_LENGTH, ARROW_ANGLE = 14, math.rad(150)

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

-- One pointer (shaft + two arrowhead strokes) on its own frame, faded as a whole and restarted by each order.
local pointerFrame = CreateFrame("Frame", nil, UIParent)
pointerFrame:SetAllPoints()
pointerFrame:SetFrameStrata("HIGH")
pointerFrame:EnableMouse(false)
local pointer = {}
for _, key in ipairs({ "shaft", "left", "right" }) do
	local line = pointerFrame:CreateLine(nil, "ARTWORK")
	line:SetThickness(LINE_THICKNESS)
	line:Hide()
	pointer[key] = line
end
local pointerAnim = AddFade(pointerFrame, function()
	for _, line in pairs(pointer) do
		line:Hide()
	end
end)

-- The pet's nameplate, if it is shown (friendly pet nameplates on, and not hidden by the game).
function ns.PetNameplate()
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "pet")
	if ok and plate and plate:IsVisible() then
		return plate
	end
end

function ns.PetNameplatesEnabled()
	return C_CVar.GetCVarBool(ns.PET_NAMEPLATE_CVAR)
end

-- Draw from the pet's nameplate to (x, y) in UIParent coordinates. Returns false if there is no nameplate.
local function DrawPointer(kind, x, y)
	local plate = ns.PetNameplate()
	if not plate then
		return false
	end
	local ok, px, py = pcall(plate.GetCenter, plate)
	if not (ok and px and not issecretvalue(px)) then
		return false
	end
	local scale = plate:GetEffectiveScale() / UIParent:GetEffectiveScale()
	px, py = px * scale, py * scale

	local r, g, b = COLORS[kind]:GetRGB()
	local shaft = pointer.shaft
	shaft:ClearAllPoints()
	shaft:SetStartPoint("BOTTOMLEFT", UIParent, px, py)
	shaft:SetEndPoint("BOTTOMLEFT", UIParent, x, y)
	local angle = math.atan2(y - py, x - px)
	for side, line in pairs({ left = pointer.left, right = pointer.right }) do
		local a = angle + (side == "left" and ARROW_ANGLE or -ARROW_ANGLE)
		line:ClearAllPoints()
		line:SetStartPoint("BOTTOMLEFT", UIParent, x, y)
		line:SetEndPoint("BOTTOMLEFT", UIParent, x + ARROW_LENGTH * math.cos(a), y + ARROW_LENGTH * math.sin(a))
	end
	for _, line in pairs(pointer) do
		line:SetColorTexture(r, g, b, 0.9)
		line:Show()
	end
	return true
end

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

	if db.orderLine and kind ~= "follow" then
		local drawn = DrawPointer(kind, x, y)
		if drawn then
			pointerAnim:Stop()
			pointerAnim:Play()
		end
		ns.Log("order line: %s", drawn and "drawn" or "no pet nameplate")
	end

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
