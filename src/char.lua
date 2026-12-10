--!nonstrict
-- char.lua
-- Local character access, CFrame hold, platform, respawn handling.
-- Every write is bounds-checked before it reaches the engine.

local Util = require("util")
local State = require("state")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Char = {}

Char.player     = Players.LocalPlayer
Char.holdTarget = nil
Char.platformPart = nil

local bag = Util.bag()
local holdConn = nil

function Char.character()
	return Char.player and Char.player.Character or nil
end

function Char.root()
	local c = Char.character()
	if not c then
		return nil
	end
	local r = c:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

function Char.hum()
	local c = Char.character()
	return c and c:FindFirstChildOfClass("Humanoid") or nil
end

function Char.alive()
	local hum = Char.hum()
	if not hum then
		return false
	end
	local ok, hp = pcall(function()
		return hum.Health
	end)
	if not ok or not Util.finite(hp) then
		return false
	end
	return hp > 0 and Char.root() ~= nil
end

function Char.position()
	local r = Char.root()
	if not r then
		return nil
	end
	local p = r.Position
	if not Util.vecSane(p) then
		return nil
	end
	return p
end

------------------------------------------------------------------------- hold

local function applyHold()
	if not State.settings.move.holdCFrame then
		return
	end
	local cf = Char.holdTarget
	if not cf then
		return
	end
	local root = Char.root()
	if not root then
		return
	end
	if not Util.cfSane(cf) then
		Util.gate("badhold", "hold target failed the plausibility check - dropped")
		Char.holdTarget = nil
		return
	end
	root.CFrame = cf
	if State.settings.move.zeroVelocity then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

function Char.hold(cf)
	Char.holdTarget = cf
end

function Char.release()
	Char.holdTarget = nil
end

---------------------------------------------------------------------- platform

function Char.setPlatform(on)
	if not on then
		if Char.platformPart then
			pcall(function()
				Char.platformPart:Destroy()
			end)
			Char.platformPart = nil
		end
		return
	end

	if Char.platformPart and Char.platformPart.Parent then
		return
	end

	local root = Char.root()
	if not root then
		return
	end

	local part = Instance.new("Part")
	part.Name = "olliE_platform"
	part.Size = Vector3.new(14, 1, 14)
	part.Anchored = true
	part.CanCollide = true
	part.Transparency = 1
	part.CFrame = root.CFrame * CFrame.new(0, -4, 0)
	part.Parent = workspace
	Char.platformPart = part
end

function Char.movePlatform()
	local part = Char.platformPart
	if not (part and part.Parent) then
		return
	end
	local root = Char.root()
	if not root then
		return
	end
	part.CFrame = root.CFrame * CFrame.new(0, -4, 0)
end

------------------------------------------------------------------------- init

function Char.init()
	if holdConn then
		return
	end

	holdConn = bag:add(RunService.Stepped:Connect(function()
		local ok, err = pcall(function()
			applyHold()
			if State.settings.move.platform then
				Char.setPlatform(true)
				Char.movePlatform()
			elseif Char.platformPart then
				Char.setPlatform(false)
			end
		end)
		if not ok then
			Util.log("dbg", "hold step: " .. tostring(err))
		end
	end))

	bag:add(Char.player.CharacterAdded:Connect(function()
		Char.holdTarget = nil
		State.runtime.deaths += 1
		State.runtime.status = "respawned"
		Util.log("info", "character respawned - hold dropped")
	end))

	Util.log("info", "character module armed")
end

function Char.shutdown()
	Char.release()
	Char.setPlatform(false)
	bag:clear()
	holdConn = nil
end

return Char
