--!nonstrict
-- resolver.lua
-- Finds the remote and the mob folder on the build that is actually running.
-- Nothing here is hardcoded to a path; every result carries why it was picked
-- and is re-validated before use.

local Config = require("config")
local Util = require("util")
local State = require("state")
local Capture = require("capture")

local Workspace = game:GetService("Workspace")

local Resolver = {}

Resolver.remoteInst  = nil
Resolver.remoteWhy   = "unresolved"
Resolver.remotePick  = 0      -- index into the candidate list, for the UI cycler
Resolver.mobFolder   = nil
Resolver.mobWhy      = "unresolved"
Resolver.mobCount    = 0
Resolver.lastMobScan = 0

------------------------------------------------------------------------ remotes

function Resolver.container()
	local ok, c = pcall(function()
		return game:GetService(Config.remote.containerName)
	end)
	if ok and c then
		return c
	end
	return nil
end

function Resolver.candidates()
	local out = {}
	local c = Resolver.container()
	if not c then
		Util.gate("nocontainer", "container " .. tostring(Config.remote.containerName) .. " not reachable")
		return out
	end
	local ok, desc = pcall(function()
		return c:GetDescendants()
	end)
	if not ok then
		return out
	end
	for _, d in ipairs(desc) do
		if d:IsA("RemoteFunction") or d:IsA("RemoteEvent") then
			table.insert(out, d)
		end
	end
	table.sort(out, function(a, b)
		return a.Name < b.Name
	end)
	return out
end

local function byExactName(list, name)
	if type(name) ~= "string" or #name == 0 then
		return nil
	end
	for _, inst in ipairs(list) do
		if inst.Name == name then
			return inst
		end
	end
	return nil
end

local function byHints(list, hints)
	if type(hints) ~= "table" or #hints == 0 then
		return nil
	end
	for _, pattern in ipairs(hints) do
		for _, inst in ipairs(list) do
			local ok, hit = pcall(string.find, inst.Name, pattern)
			if ok and hit then
				return inst, pattern
			end
		end
	end
	return nil
end

-- Resolution order, strongest evidence first:
--   1. explicit name set in config by the operator
--   2. the remote the game itself called most, as recorded by Capture
--   3. a name hint the operator added by hand
--   4. exactly one candidate exists
-- No match leaves it unresolved and gated. It never falls through to a guess.
function Resolver.resolveRemote(force)
	if Resolver.remoteInst and Resolver.remoteInst.Parent and not force then
		return Resolver.remoteInst
	end

	local list = Resolver.candidates()
	if #list == 0 then
		Resolver.remoteInst, Resolver.remoteWhy = nil, "no remotes found"
		State.runtime.remote = "-"
		return nil
	end

	local hit = byExactName(list, Config.remote.explicitName)
	local why = "config.remote.explicitName"

	if not hit then
		local top, n = Capture.top()
		if top then
			hit = top
			why = string.format("captured traffic (%d calls)", n)
		end
	end

	if not hit then
		local h, pattern = byHints(list, Config.remote.nameHints)
		if h then
			hit, why = h, "name hint " .. tostring(pattern)
		end
	end

	if not hit and #list == 1 then
		hit, why = list[1], "only candidate in container"
	end

	if not hit then
		Resolver.remoteInst = nil
		Resolver.remoteWhy = string.format("%d candidates, no evidence", #list)
		State.runtime.remote = "-"
		Util.gate(
			"remoteunresolved",
			string.format(
				"remote unresolved: %d candidates and nothing to pick on. Turn on MISC > capture hook, accept one quest by hand, then hit RESOLVE.",
				#list
			)
		)
		return nil
	end

	Resolver.remoteInst = hit
	Resolver.remoteWhy = why
	State.runtime.remote = hit.Name
	Util.log("info", string.format("remote = %s (%s) via %s", hit.Name, hit.ClassName, why))
	return hit
end

function Resolver.setRemoteByIndex(i)
	local list = Resolver.candidates()
	if #list == 0 then
		return nil
	end
	i = ((i - 1) % #list) + 1
	Resolver.remotePick = i
	Resolver.remoteInst = list[i]
	Resolver.remoteWhy = "picked by hand in UI"
	Config.remote.explicitName = list[i].Name
	State.runtime.remote = list[i].Name
	Util.log("info", "remote set by hand: " .. list[i].Name)
	return list[i]
end

function Resolver.fire(...)
	local inst = Resolver.resolveRemote(false)
	if not inst then
		return false, "remote unresolved"
	end
	if inst:IsA("RemoteFunction") then
		local ok, res = pcall(function(...)
			return inst:InvokeServer(...)
		end, ...)
		return ok, res
	end
	local ok, res = pcall(function(...)
		inst:FireServer(...)
	end, ...)
	return ok, res
end

--------------------------------------------------------------------- mob folder

local function scoreFolder(inst, limit)
	local okChildren, children = pcall(function()
		return inst:GetChildren()
	end)
	if not okChildren then
		return 0
	end
	local n = 0
	local scanned = 0
	for _, child in ipairs(children) do
		scanned += 1
		if scanned > limit then
			break
		end
		if child:IsA("Model") and Util.alive(child) and Util.anchorOf(child) then
			n += 1
		end
	end
	return n
end

-- Picks the Workspace child holding the most live, positionable Humanoid models.
-- The player character folder is excluded by name match against the local player.
function Resolver.resolveMobFolder(force)
	local now = os.clock()
	if
		not force
		and Resolver.mobFolder
		and Resolver.mobFolder.Parent
		and (now - Resolver.lastMobScan) < Config.world.rescanAfter
	then
		return Resolver.mobFolder
	end
	Resolver.lastMobScan = now

	local explicit = Config.world.mobFolderName
	if type(explicit) == "string" and #explicit > 0 then
		local inst = Workspace:FindFirstChild(explicit)
		if inst then
			Resolver.mobFolder = inst
			Resolver.mobCount = scoreFolder(inst, Config.world.maxScan)
			Resolver.mobWhy = "config.world.mobFolderName"
			State.runtime.mobFolder = inst.Name
			State.runtime.mobCount = Resolver.mobCount
			return inst
		end
		Util.gate("badmobfolder", "config mob folder " .. explicit .. " not in Workspace - falling back to scan")
	end

	local lp = game:GetService("Players").LocalPlayer
	local myName = lp and lp.Name or ""

	local best, bestN, bestWhy = nil, 0, ""
	local okChildren, children = pcall(function()
		return Workspace:GetChildren()
	end)
	if not okChildren then
		return nil
	end

	for _, child in ipairs(children) do
		if child.Name ~= myName and (child:IsA("Folder") or child:IsA("Model")) then
			local n = scoreFolder(child, Config.world.maxScan)
			if n > bestN then
				best, bestN = child, n
				bestWhy = string.format("scan: %d live humanoid models", n)
			end
		end
	end

	if not best or bestN < Config.world.minMobs then
		Resolver.mobFolder = nil
		Resolver.mobCount = 0
		Resolver.mobWhy = "scan found nothing"
		State.runtime.mobFolder = "-"
		State.runtime.mobCount = 0
		Util.gate("nomobs", "no Workspace folder with live humanoid models - stand near mobs and hit RESOLVE")
		return nil
	end

	Resolver.mobFolder = best
	Resolver.mobCount = bestN
	Resolver.mobWhy = bestWhy
	State.runtime.mobFolder = best.Name
	State.runtime.mobCount = bestN
	Util.log("info", string.format("mob folder = %s (%s)", best.Name, bestWhy))
	return best
end

---------------------------------------------------------------------- reporting

function Resolver.resolveAll()
	Config.meta.placeId = game.PlaceId
	Resolver.resolveRemote(true)
	Resolver.resolveMobFolder(true)
end

function Resolver.report()
	local list = Resolver.candidates()
	local lines = {
		string.format("placeId        %d", game.PlaceId),
		string.format("remotes found  %d", #list),
		string.format("remote         %s (%s)", State.runtime.remote, Resolver.remoteWhy),
		string.format("mob folder     %s (%s)", State.runtime.mobFolder, Resolver.mobWhy),
		string.format("mob count      %d", Resolver.mobCount),
		string.format("quest table    %d entries", (function()
			local n = 0
			for _ in pairs(Config.quests) do
				n += 1
			end
			return n
		end)()),
		string.format("quest args     %s", Config.remote.questArgs ~= nil and "captured" or "unset"),
	}
	return lines
end

return Resolver
