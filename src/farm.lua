--!nonstrict
-- farm.lua
-- The farm state machine. One thread, one flag, every exit path through cleanup.
--
-- States: idle -> acquire -> travel+attack -> reacquire
-- Nothing in here assumes a path, a folder name or a remote. It asks Resolver
-- each cycle and degrades visibly when a resolution fails.

local Config = require("config")
local Util = require("util")
local State = require("state")
local Resolver = require("resolver")
local Char = require("char")
local Combat = require("combat")
local Quest = require("quest")

local Players = game:GetService("Players")

local Farm = {}

Farm.running    = false
Farm.thread     = nil
Farm.target     = nil
Farm.acquiredAt = 0

local function playerNames()
	local set = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		set[plr.Name] = true
	end
	return set
end

-- Nearest live mob in the resolved folder, optionally filtered by name.
-- The loop is bounded by Config.world.maxScan; a folder with a pathological
-- child count cannot stall the tick.
function Farm.pickTarget(nameFilter)
	local folder = Resolver.resolveMobFolder(false)
	if not folder then
		return nil
	end

	local myPos = Char.position()
	if not myPos then
		return nil
	end

	local mine = playerNames()
	local maxRange = Util.clamp(State.settings.farm.maxRange, 10, Config.world.posAbsLimit)

	local okChildren, children = pcall(function()
		return folder:GetChildren()
	end)
	if not okChildren then
		return nil
	end

	local best, bestDist = nil, math.huge
	local scanned = 0

	for _, model in ipairs(children) do
		scanned += 1
		if scanned > Config.world.maxScan then
			break
		end
		if model:IsA("Model") and not mine[model.Name] then
			if (not nameFilter) or model.Name == nameFilter then
				if Util.alive(model) then
					local anchor = Util.anchorOf(model)
					if anchor then
						local d = (anchor.Position - myPos).Magnitude
						if Util.finite(d) and d < bestDist and d <= maxRange then
							best, bestDist = model, d
						end
					end
				end
			end
		end
	end

	if best then
		State.runtime.targetName = best.Name
		State.runtime.targetDist = math.floor(bestDist)
	end
	return best, bestDist
end

function Farm.holdOn(model)
	local anchor = Util.anchorOf(model)
	if not anchor then
		return false
	end
	local p = anchor.Position
	local h = Util.clamp(State.settings.farm.heightOffset, -200, 500)
	local d = Util.clamp(State.settings.farm.distanceOffset, -200, 200)
	local eye = p + Vector3.new(d, h, 0)
	if not Util.vecSane(eye) then
		return false
	end
	Char.hold(CFrame.new(eye, p))
	return true
end

function Farm.step()
	if not Char.alive() then
		Char.release()
		State.runtime.status = "dead - waiting respawn"
		task.wait(Util.clamp(State.settings.farm.respawnWait, 0.1, 30))
		return
	end

	local nameFilter = nil
	if State.settings.farm.mode == "quest" then
		nameFilter = Quest.maintain()
	else
		State.runtime.questId = "-"
	end

	local now = os.clock()
	local stale = (now - Farm.acquiredAt) > Util.clamp(State.settings.farm.reacquireAfter, 0.5, 60)
	local target = Farm.target

	if not (target and Util.alive(target) and Util.anchorOf(target)) or stale then
		local fresh = Farm.pickTarget(nameFilter)
		if fresh ~= Farm.target then
			Combat.restoreHitboxes()
		end
		Farm.target = fresh
		Farm.acquiredAt = now
		target = fresh
	end

	if not target then
		Char.release()
		State.runtime.targetName = "-"
		State.runtime.targetDist = 0
		State.runtime.status = nameFilter and ("no " .. nameFilter .. " in range") or "no target in range"
		task.wait(0.25)
		return
	end

	if not Farm.holdOn(target) then
		Farm.target = nil
		State.runtime.status = "target position rejected"
		return
	end

	Combat.applyHitbox(target)
	Combat.swing(false)
	State.runtime.status = "farming"
end

function Farm.loop()
	while Farm.running do
		local ok, err = pcall(Farm.step)
		if not ok then
			Util.log("warn", "farm step: " .. tostring(err))
			task.wait(0.25)
		end
		task.wait(Util.clamp(State.settings.farm.tickBudget, 1 / 240, 1))
	end
	Farm.cleanup()
end

function Farm.cleanup()
	Char.release()
	Combat.restoreHitboxes()
	Farm.target = nil
	State.runtime.farming = false
	State.runtime.targetName = "-"
	State.runtime.targetDist = 0
	State.runtime.status = "stopped"
	Util.log("info", "farm stopped, hitboxes restored, hold released")
end

function Farm.start()
	if Farm.running then
		return
	end
	Resolver.resolveAll()
	Char.init()
	Farm.running = true
	Farm.target = nil
	Farm.acquiredAt = 0
	State.runtime.farming = true
	State.runtime.startedAt = os.clock()
	State.runtime.status = "starting"
	Util.log("info", "farm started")
	Farm.thread = task.spawn(Farm.loop)
end

function Farm.stop()
	if not Farm.running then
		Farm.cleanup()
		return
	end
	Farm.running = false
	-- cleanup runs on the loop's own exit path; this covers a dead thread too.
	task.delay(0.5, function()
		if not Farm.running then
			Farm.cleanup()
		end
	end)
end

function Farm.toggle()
	if Farm.running then
		Farm.stop()
	else
		Farm.start()
	end
	return Farm.running
end

return Farm
