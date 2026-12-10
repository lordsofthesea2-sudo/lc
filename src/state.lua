--!nonstrict
-- state.lua
-- Runtime settings (mutable, saved to JSON) and live status the UI reads.

local Config = require("config")
local Util = require("util")

local State = {}

State.settings = Util.deepCopy(Config.defaults)

State.runtime = {
	status      = "idle",
	farming     = false,
	targetName  = "-",
	targetDist  = 0,
	mobFolder   = "-",
	mobCount    = 0,
	remote      = "-",
	questId     = "-",
	swings      = 0,
	deaths      = 0,
	startedAt   = 0,
}

function State.applyVerbose()
	Util.verbose = State.settings.misc.verbose == true
end

function State.save()
	local path = State.settings.cfg.fileName
	local blob = {
		version  = 1,
		settings = State.settings,
	}
	local ok = Util.writeJson(path, blob)
	if ok then
		Util.log("info", "config saved to " .. path)
	end
	return ok
end

function State.load()
	local path = State.settings.cfg.fileName
	local blob = Util.readJson(path)
	if type(blob) ~= "table" or type(blob.settings) ~= "table" then
		Util.log("info", "no usable config at " .. path)
		return false
	end
	Util.merge(State.settings, blob.settings)
	State.applyVerbose()
	Util.log("info", "config loaded from " .. path)
	return true
end

function State.reset()
	State.settings = Util.deepCopy(Config.defaults)
	State.applyVerbose()
	Util.log("info", "settings back to defaults")
end

return State
