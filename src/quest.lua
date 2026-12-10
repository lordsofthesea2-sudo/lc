--!nonstrict
-- quest.lua
-- Quest selection and accept, driven entirely by captured data.
--
-- Config.quests is empty until you fill it, and Config.remote.questArgs is nil
-- until Capture records one real accept. Until both exist, quest mode gates
-- itself and the farm keeps running in nearest mode. Nothing else stops.

local Config = require("config")
local Util = require("util")
local State = require("state")
local Resolver = require("resolver")
local Capture = require("capture")

local Quest = {}

Quest.lastAccept = 0
Quest.current    = nil
Quest.acceptGap  = 10.0

function Quest.count()
	local n = 0
	for _ in pairs(Config.quests) do
		n += 1
	end
	return n
end

function Quest.hasTable()
	return Quest.count() > 0
end

function Quest.hasArgs()
	local args = Config.remote.questArgs
	local slots = Config.remote.questArgSlots
	return type(args) == "table"
		and #args > 0
		and type(slots) == "table"
		and type(slots.questName) == "number"
		and slots.questName >= 1
end

-- Level comes from the UI, not from a memory path. Reading the player's level
-- off this build is a confirmed-value job and there is no dump for it yet.
function Quest.level()
	return math.floor(Util.clamp(State.settings.farm.manualLevel, 1, 100000))
end

function Quest.entryForLevel(level)
	local best, bestId = nil, nil
	for id, entry in pairs(Config.quests) do
		local lo = tonumber(entry.minLevel) or 0
		local hi = tonumber(entry.maxLevel) or math.huge
		if level >= lo and level <= hi then
			if not best or lo > (tonumber(best.minLevel) or 0) then
				best, bestId = entry, id
			end
		end
	end
	return best, bestId
end

-- Builds the argument tuple from the captured shape, substituting the quest id
-- and level into the slots the operator identified in the dump.
function Quest.buildArgs(questId, level)
	local shape = Config.remote.questArgs
	local slots = Config.remote.questArgSlots
	local args = {}
	for i = 1, #shape do
		args[i] = shape[i]
	end
	if slots.questName >= 1 then
		args[slots.questName] = questId
	end
	if type(slots.level) == "number" and slots.level >= 1 then
		args[slots.level] = level
	end
	return args
end

function Quest.accept(questId, entry)
	if not Quest.hasArgs() then
		Util.gate(
			"noquestargs",
			"quest accept gated: Config.remote.questArgs unset. MISC > capture hook ON, accept one quest by hand, MISC > dump capture, then paste the tuple into src/config.lua."
		)
		return false
	end

	local inst = Resolver.resolveRemote(false)
	if not inst then
		return false
	end

	local level = Quest.level()
	local args = Quest.buildArgs(questId, level)

	local ok = Resolver.fire(table.unpack(args))
	if ok then
		Quest.lastAccept = os.clock()
		Quest.current = questId
		State.runtime.questId = tostring(questId)
		Util.log("info", string.format("quest sent: %s (level %d)", tostring(questId), level))
	else
		Util.log("warn", "quest send failed on " .. inst.Name)
	end
	return ok
end

-- Called every farm tick while mode == "quest". Returns the mob name to filter
-- targets by, or nil when there is nothing confirmed to filter on.
function Quest.maintain()
	if not Quest.hasTable() then
		Util.gate(
			"noquesttable",
			"quest table empty: Config.quests has 0 entries. Farm stays in nearest mode until you add entries."
		)
		State.runtime.questId = "none"
		return nil
	end

	local level = Quest.level()
	local entry, id = Quest.entryForLevel(level)
	if not entry then
		Util.gate("noquestforlevel", string.format("no quest entry covers level %d", level))
		State.runtime.questId = "none"
		return nil
	end

	State.runtime.questId = tostring(id)

	local now = os.clock()
	if (now - Quest.lastAccept) > Quest.acceptGap then
		Quest.accept(id, entry)
	end

	local mob = entry.mobName
	if type(mob) == "string" and #mob > 0 then
		return mob
	end
	return nil
end

-- Convenience: writes whatever the capture buffer holds so the quest tuple can
-- be read off disk instead of off the console.
function Quest.dumpCapture()
	return Capture.writeDump("olliE_bf_capture.json")
end

return Quest
