local addonName, ns = ...

-- Debug log. Lines go to a dedicated "PetCmd" chat tab (or the default chat frame, or nowhere) and are
-- always kept in PetCommanderDB.log, so a test session can be read back from
-- WTF/Account/<account>/SavedVariables/PetCommander.lua after a /reload or logout.

local MAX_LINES = 1500
local TAB_NAME = "PetCmd"
local startTime = debugprofilestop()
local tabFrame
local unprinted = {} -- lines logged before the chat tab could be opened

-- tostring that never touches a secret value
local function str(v)
	if issecretvalue(v) then
		return "<secret>"
	end
	return tostring(v)
end
ns.str = str

local function FindTab()
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
		if name == TAB_NAME and (shown or docked) then
			return _G["ChatFrame" .. i]
		end
	end
end

-- Find the debug tab, creating it (with no message groups, so it only shows our lines) if needed.
-- Call only after PLAYER_ENTERING_WORLD, when the chat windows are set up.
function ns.OpenLogTab()
	tabFrame = FindTab() or FCF_OpenNewWindow(TAB_NAME, true)
	if tabFrame then
		for _, line in ipairs(unprinted) do
			tabFrame:AddMessage(line)
		end
		wipe(unprinted)
	end
	return tabFrame
end

local function Output(line)
	local mode = ns.db.debugOutput
	if mode == "chat" then
		print("|cff33ff99PetCmd|r " .. line)
	elseif mode == "tab" then
		if tabFrame then
			tabFrame:AddMessage(line)
		else
			unprinted[#unprinted + 1] = line
		end
	end
end

-- ns.Log("format with %s only", ...) - every argument is converted with str() first
function ns.Log(fmt, ...)
	local db = ns.db
	if not (db and db.debug) then
		return
	end
	local n = select("#", ...)
	local args = { ... }
	for i = 1, n do
		args[i] = str(args[i])
	end
	local line = ("%9.1f %s"):format(debugprofilestop() - startTime, fmt:format(unpack(args, 1, n)))
	local log = db.log
	log[#log + 1] = line
	while #log > MAX_LINES do
		table.remove(log, 1)
	end
	Output(line)
end
