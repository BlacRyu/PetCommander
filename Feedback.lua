local addonName, ns = ...

-- Feedback when an order goes out: floating text at the cursor or above the pet, and the bookkeeping that
-- keeps pings under the game's limit (about 3 every 5 seconds) while that can still be enforced.

local LABELS = { attack = "Attack", move = "Move", follow = "Follow" }
local COLORS = {
	attack = CreateColor(1, 0.35, 0.3),
	move = CreateColor(0.45, 1, 0.45),
	follow = CreateColor(0.45, 0.75, 1),
}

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
	local anim = text:CreateAnimationGroup()
	local rise = anim:CreateAnimation("Translation")
	rise:SetOffset(0, 40)
	rise:SetDuration(1.2)
	rise:SetSmoothing("OUT")
	local fade = anim:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetStartDelay(0.7)
	fade:SetDuration(0.5)
	anim:SetScript("OnFinished", function()
		text:Hide()
	end)
	text.anim = anim
	pool[#pool + 1] = text
	return text
end

-- Anchor above the pet's nameplate (only exists when friendly pet nameplates are enabled), else nil.
local function PetPlate()
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "pet")
	if ok and plate and plate:IsVisible() then
		return plate
	end
end

-- kind: "attack" | "move" | "follow"; name: the target's name for attacks (secret names are left out)
function ns.ShowOrder(kind, name)
	local where = ns.db.orderText
	local label = LABELS[kind]
	if where == "off" or not label then
		return
	end
	local text = AcquireText()
	text:ClearAllPoints()
	local plate = where == "pet" and PetPlate()
	if not (plate and pcall(text.SetPoint, text, "BOTTOM", plate, "TOP", 0, 2)) then
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		text:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x / scale, y / scale + 14)
	end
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
