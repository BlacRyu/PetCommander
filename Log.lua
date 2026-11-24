local addonName, ns = ...

-- Debug log. Lines are echoed to chat and kept in PetCommanderDB.log, so a test session can be read back
-- from WTF/Account/<account>/SavedVariables/PetCommander.lua after a /reload or logout.

local MAX_LINES = 1500
local startTime = debugprofilestop()

-- tostring that never touches a secret value
local function str(v)
	if issecretvalue(v) then
		return "<secret>"
	end
	return tostring(v)
end
ns.str = str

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
	if db.debugChat then
		print("|cff33ff99PetCmd|r " .. line)
	end
end
