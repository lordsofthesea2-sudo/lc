-- olliE / blox fruits autofarm - generated bundle, do not edit
-- source of truth: src/*.lua   regenerate with build.ps1
local __mods, __cache = {}, {}
local function require(name)
    if __cache[name] ~= nil then return __cache[name] end
    local f = __mods[name]
    if not f then error("module not bundled: " .. tostring(name), 2) end
    local v = f()
    __cache[name] = (v == nil) and true or v
    return __cache[name]
end

__mods["config"] = function()
--!nonstrict
-- config.lua
-- Build-dependent values live here and nowhere else.
-- Provenance tag format: [kind | build | source | verified-live]
-- Tiers:
--   confirmed = read from a dump of the running build and checked live
--   derived   = computed from a confirmed structure
--   unknown   = no input supplied; the feature that needs it is gated at runtime
--
-- Nothing in this file was guessed into a real value. Every slot that is still
-- empty is empty on purpose and has a resolver or a capture step behind it.

local Config = {}

Config.meta = {
	-- [unknown | no dump supplied | filled from game.PlaceId at runtime]
	placeId    = 0,
	buildStamp = "unresolved",
	dumpDate   = "",
}

Config.remote = {
	-- Exact instance name of the remote the game uses for NPC / quest traffic.
	-- [unknown | no remote dump supplied | Resolver + Capture fill this]
	explicitName = "",

	-- Optional name hints for the resolver. Left empty so the resolver ranks
	-- real observed traffic instead of trusting a name that may not exist on
	-- this build. Add exact strings here only after you have seen them.
	-- [hypothesis | operator must confirm against the running build]
	nameHints = {},

	containerName = "ReplicatedStorage",

	-- Argument tuple the game expects to accept a quest, as captured.
	-- [unknown | Capture writes this after one manual quest accept]
	questArgs = nil,

	-- Which index of questArgs carries the quest name and the level.
	-- 0 means unset. [unknown | read off the capture dump]
	questArgSlots = { questName = 0, level = 0 },
}

Config.world = {
	-- Folder holding live mob models. [unknown | Resolver scans Workspace]
	mobFolderName = "",

	-- Plausibility bounds for any position read or written.
	-- [derived | generic Roblox float sanity, not a measurement of this map]
	posAbsLimit = 30000,
	minMobs     = 1,
	maxScan     = 400,
	rescanAfter = 5.0,
}

-- questId -> { minLevel = n, maxLevel = n, mobName = "", npcCFrame = CFrame|nil }
-- [unknown | no quest dump supplied | Capture appends entries you confirm]
Config.quests = {}

Config.defaults = {
	farm = {
		mode           = "nearest", -- "nearest" | "quest"
		manualLevel    = 1,
		heightOffset   = 18,
		distanceOffset = 0,
		reacquireAfter = 4.0,
		attackInterval = 0.12,
		hitboxEnabled  = false,
		hitboxSize     = 30,
		respawnWait    = 1.5,
		tickBudget     = 1 / 60,
		maxRange       = 2500,
	},
	move = {
		holdCFrame   = true,
		platform     = false,
		zeroVelocity = true,
	},
	misc = {
		antiAfk     = true,
		captureHook = false,
		verbose     = false,
	},
	cfg = {
		fileName = "olliE_bf_autofarm.json",
	},
}

Config.ui = {
	toggleKey = Enum.KeyCode.Insert,
	farmKey   = Enum.KeyCode.F,
	unloadKey = Enum.KeyCode.End,

	accent = Color3.fromRGB(235, 130, 60),
	bg     = Color3.fromRGB(16, 16, 18),
	panel  = Color3.fromRGB(26, 26, 30),
	row    = Color3.fromRGB(34, 34, 39),
	text   = Color3.fromRGB(228, 228, 232),
	dim    = Color3.fromRGB(140, 140, 150),
	ok     = Color3.fromRGB(110, 200, 120),
	bad    = Color3.fromRGB(215, 95, 95),

	-- Desktop panel is fixed; touch panel is derived from the viewport every
	-- time the screen size changes, so a rotation or a split view cannot leave
	-- the panel half off the display.
	size = Vector2.new(540, 360),

	touch = {
		widthFrac  = 0.94,
		heightFrac = 0.80,
		minSize    = Vector2.new(280, 240),
		maxSize    = Vector2.new(560, 470),
		scale      = 1.28, -- row heights and text on a phone
		stripWidth = 86,
		fabSize    = 52,
		fabInset   = Vector2.new(14, 96),
		dragSlop   = 8, -- px of movement before a tap counts as a drag
	},
}

return Config

end

__mods["util"] = function()
--!nonstrict
-- util.lua
-- Capability probes, plausibility checks, logging, JSON, connection bags.
-- Pure helpers only. No game knowledge, no build-dependent values.

local Config = require("config")

local HttpService = game:GetService("HttpService")

local Util = {}

Util.verbose = false
Util.name    = "olliE/bf-autofarm"

-------------------------------------------------------------------- capabilities

local function probe(id)
	local ok, v = pcall(function()
		local genv = (type(getgenv) == "function") and getgenv() or nil
		if genv and genv[id] ~= nil then
			return genv[id]
		end
		return (_G :: any)[id]
	end)
	if ok and type(v) == "function" then
		return v
	end
	return nil
end

Util.caps = {
	hookmetamethod    = probe("hookmetamethod"),
	getnamecallmethod = probe("getnamecallmethod"),
	getrawmetatable   = probe("getrawmetatable"),
	setreadonly       = probe("setreadonly"),
	checkcaller       = probe("checkcaller"),
	writefile         = probe("writefile"),
	readfile          = probe("readfile"),
	isfile            = probe("isfile"),
	makefolder        = probe("makefolder"),
	isfolder          = probe("isfolder"),
	gethui            = probe("gethui"),
	firetouchinterest = probe("firetouchinterest"),
	setclipboard      = probe("setclipboard"),
	identifyexecutor  = probe("identifyexecutor"),
}

function Util.capList()
	local present, missing = {}, {}
	for k, v in pairs(Util.caps) do
		if v then
			table.insert(present, k)
		else
			table.insert(missing, k)
		end
	end
	table.sort(present)
	table.sort(missing)
	return present, missing
end

-------------------------------------------------------------------------- logging

Util.lines = {}
Util.onLog = nil

local gates = {}

local function push(level, msg)
	local line = string.format("[%s] %s", level, msg)
	table.insert(Util.lines, line)
	if #Util.lines > 200 then
		table.remove(Util.lines, 1)
	end
	if Util.onLog then
		pcall(Util.onLog, line)
	end
	print(string.format("[%s][%s] %s", Util.name, level, msg))
end

function Util.log(level, msg)
	if level == "dbg" and not Util.verbose then
		return
	end
	push(level, tostring(msg))
end

-- Prints exactly once per key for the whole session. This is how a gated
-- feature announces itself without spamming the loop it sits in.
function Util.gate(key, msg)
	if gates[key] then
		return false
	end
	gates[key] = true
	push("gate", tostring(msg))
	return true
end

function Util.gateReset(key)
	gates[key] = nil
end

function Util.try(label, fn, ...)
	local ok, res = pcall(fn, ...)
	if not ok then
		Util.log("dbg", label .. ": " .. tostring(res))
		return false, res
	end
	return true, res
end

------------------------------------------------------------------- plausibility

local LIMIT = Config.world.posAbsLimit

function Util.finite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Util.vecSane(v)
	if typeof(v) ~= "Vector3" then
		return false
	end
	if not (Util.finite(v.X) and Util.finite(v.Y) and Util.finite(v.Z)) then
		return false
	end
	return math.abs(v.X) < LIMIT and math.abs(v.Y) < LIMIT and math.abs(v.Z) < LIMIT
end

function Util.cfSane(cf)
	return typeof(cf) == "CFrame" and Util.vecSane(cf.Position)
end

-- A model counts as alive only if the read actually succeeded. A partial read
-- is failure, not zero.
function Util.alive(model)
	if typeof(model) ~= "Instance" then
		return false
	end
	if not model.Parent then
		return false
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	local ok, hp = pcall(function()
		return hum.Health
	end)
	if not ok or not Util.finite(hp) then
		return false
	end
	return hp > 0
end

function Util.anchorOf(model)
	if typeof(model) ~= "Instance" then
		return nil
	end
	local p = model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Head")
	if p and p:IsA("BasePart") and Util.vecSane(p.Position) then
		return p
	end
	return nil
end

------------------------------------------------------------------------- JSON

function Util.encode(t)
	local ok, s = pcall(function()
		return HttpService:JSONEncode(t)
	end)
	return ok and s or nil
end

function Util.decode(s)
	if type(s) ~= "string" or #s == 0 then
		return nil
	end
	local ok, t = pcall(function()
		return HttpService:JSONDecode(s)
	end)
	return ok and t or nil
end

function Util.writeJson(path, t)
	if not Util.caps.writefile then
		Util.gate("nowrite", "writefile not exposed by this executor - config save disabled")
		return false
	end
	local s = Util.encode(t)
	if not s then
		Util.log("warn", "encode failed, nothing written")
		return false
	end
	local ok = Util.try("writefile", Util.caps.writefile, path, s)
	return ok
end

function Util.readJson(path)
	if not (Util.caps.readfile and Util.caps.isfile) then
		Util.gate("noread", "readfile/isfile not exposed - config load disabled")
		return nil
	end
	local okExists, exists = pcall(Util.caps.isfile, path)
	if not okExists or not exists then
		return nil
	end
	local okRead, raw = pcall(Util.caps.readfile, path)
	if not okRead then
		return nil
	end
	return Util.decode(raw)
end

------------------------------------------------------------------------- misc

function Util.deepCopy(t)
	local out = {}
	for k, v in pairs(t) do
		if type(v) == "table" then
			out[k] = Util.deepCopy(v)
		else
			out[k] = v
		end
	end
	return out
end

function Util.merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" and type(dst[k]) == "table" then
			Util.merge(dst[k], v)
		elseif dst[k] ~= nil and type(dst[k]) == type(v) then
			dst[k] = v
		end
	end
	return dst
end

function Util.clamp(n, lo, hi)
	if not Util.finite(n) then
		return lo
	end
	return math.max(lo, math.min(hi, n))
end

function Util.bag()
	local bag = { items = {} }

	function bag:add(conn)
		if conn then
			table.insert(self.items, conn)
		end
		return conn
	end

	function bag:clear()
		for i = #self.items, 1, -1 do
			local c = self.items[i]
			pcall(function()
				if typeof(c) == "RBXScriptConnection" then
					c:Disconnect()
				elseif typeof(c) == "Instance" then
					c:Destroy()
				elseif type(c) == "function" then
					c()
				end
			end)
			self.items[i] = nil
		end
	end

	return bag
end

function Util.waitFor(parent, name, timeout)
	local t0 = os.clock()
	while os.clock() - t0 < (timeout or 5) do
		local inst = parent and parent:FindFirstChild(name)
		if inst then
			return inst
		end
		task.wait(0.1)
	end
	return nil
end

function Util.describe(v)
	local ty = typeof(v)
	if ty == "Instance" then
		return string.format("Instance(%s:%s)", v.ClassName, v.Name)
	elseif ty == "table" then
		local n = 0
		for _ in pairs(v) do
			n += 1
		end
		return string.format("table(%d)", n)
	elseif ty == "string" then
		return string.format("%q", v)
	end
	return string.format("%s(%s)", ty, tostring(v))
end

return Util

end

__mods["state"] = function()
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

end

__mods["capture"] = function()
--!nonstrict
-- capture.lua
-- Observes outbound remote traffic so the real remote and the real quest
-- argument tuple come off the running build instead of out of a guess.
--
-- Install it, walk up to a quest NPC, accept one quest by hand. The call you
-- made is now in the dump with its exact arguments. That dump is the only
-- source this module trusts.

local Util = require("util")

local Capture = {}

Capture.active    = false
Capture.installed = false
Capture.counts    = {}  -- Instance -> call count
Capture.samples   = {}  -- Instance -> { { method, args = {described...} } }
Capture.maxSample = 8

local function record(inst, method, ...)
	local n = (Capture.counts[inst] or 0) + 1
	Capture.counts[inst] = n

	local list = Capture.samples[inst]
	if not list then
		list = {}
		Capture.samples[inst] = list
	end
	if #list >= Capture.maxSample then
		return
	end

	local packed = table.pack(...)
	local described = {}
	for i = 1, packed.n do
		described[i] = Util.describe(packed[i])
	end
	table.insert(list, { method = method, args = described })
end

function Capture.install()
	if Capture.installed then
		Capture.active = true
		return true
	end

	local hook = Util.caps.hookmetamethod
	local getmethod = Util.caps.getnamecallmethod
	if not (hook and getmethod) then
		Util.gate(
			"nocapture",
			"hookmetamethod/getnamecallmethod not exposed - remote capture unavailable on this executor"
		)
		return false
	end

	local checkcaller = Util.caps.checkcaller
	local old
	local okHook = select(1, Util.try("install capture", function()
		old = hook(game, "__namecall", function(self, ...)
			if Capture.active and typeof(self) == "Instance" then
				local okm, method = pcall(getmethod)
				if okm and (method == "FireServer" or method == "InvokeServer") then
					-- Skip calls this script made itself; we want the game's shape.
					local mine = false
					if checkcaller then
						local okc, res = pcall(checkcaller)
						mine = okc and res == true
					end
					if not mine then
						pcall(record, self, method, ...)
					end
				end
			end
			return old(self, ...)
		end)
	end))

	if not okHook then
		return false
	end

	Capture.installed = true
	Capture.active = true
	Util.log("info", "remote capture installed")
	-- The hook cannot be lifted cleanly once placed; the flag is the off switch.
	Util.gate("capturesticky", "capture hook stays installed for the session - the toggle only gates recording")
	return true
end

function Capture.setActive(on)
	if on then
		return Capture.install()
	end
	Capture.active = false
	return true
end

function Capture.clear()
	Capture.counts = {}
	Capture.samples = {}
	Util.log("info", "capture buffers cleared")
end

-- Busiest remote seen. Traffic is evidence; a name is not.
function Capture.top()
	local best, bestN = nil, 0
	for inst, n in pairs(Capture.counts) do
		if inst.Parent and n > bestN then
			best, bestN = inst, n
		end
	end
	return best, bestN
end

function Capture.ranked()
	local out = {}
	for inst, n in pairs(Capture.counts) do
		if inst.Parent then
			table.insert(out, { inst = inst, count = n })
		end
	end
	table.sort(out, function(a, b)
		return a.count > b.count
	end)
	return out
end

function Capture.dump()
	local out = { entries = {} }
	for _, row in ipairs(Capture.ranked()) do
		local inst = row.inst
		local okPath, path = pcall(function()
			return inst:GetFullName()
		end)
		table.insert(out.entries, {
			path    = okPath and path or inst.Name,
			name    = inst.Name,
			class   = inst.ClassName,
			calls   = row.count,
			samples = Capture.samples[inst] or {},
		})
	end
	return out
end

function Capture.writeDump(path)
	local blob = Capture.dump()
	if #blob.entries == 0 then
		Util.log("warn", "nothing captured yet - enable the hook, then accept one quest by hand")
		return false
	end
	local ok = Util.writeJson(path, blob)
	if ok then
		Util.log("info", "capture dump written to " .. path)
	end
	if Util.caps.setclipboard then
		pcall(Util.caps.setclipboard, Util.encode(blob) or "")
	end
	return ok
end

return Capture

end

__mods["resolver"] = function()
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

end

__mods["char"] = function()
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

end

__mods["combat"] = function()
--!nonstrict
-- combat.lua
-- Weapon equip, swing pacing, optional target hitbox scaling with restore.
--
-- The swing path is client-side tool activation. Whether this build's weapon
-- damage is driven by Tool:Activate(), by a separate remote, or by both is a
-- property of the running build; if activation alone does nothing, the capture
-- dump will show the call the game makes when you swing by hand, and that call
-- goes in Config.remote as a confirmed value.

local Util = require("util")
local State = require("state")
local Char = require("char")

local VirtualUser = nil
do
	local ok, svc = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if ok then
		VirtualUser = svc
	end
end

local Combat = {}

Combat.lastSwing = 0
Combat.toolName  = ""

local hitboxOriginals = {}  -- BasePart -> { Size, Transparency, CanCollide, Massless }

----------------------------------------------------------------------- equip

function Combat.backpack()
	local plr = Char.player
	return plr and plr:FindFirstChildOfClass("Backpack") or nil
end

function Combat.equippedTool()
	local c = Char.character()
	return c and c:FindFirstChildOfClass("Tool") or nil
end

-- Equips the first Tool found, or the one named in Combat.toolName if present.
function Combat.equip()
	local held = Combat.equippedTool()
	if held and (#Combat.toolName == 0 or held.Name == Combat.toolName) then
		return held
	end

	local pack = Combat.backpack()
	local c = Char.character()
	if not (pack and c) then
		return nil
	end

	local pick = nil
	if #Combat.toolName > 0 then
		local byName = pack:FindFirstChild(Combat.toolName)
		if byName and byName:IsA("Tool") then
			pick = byName
		end
	end
	if not pick then
		for _, item in ipairs(pack:GetChildren()) do
			if item:IsA("Tool") then
				pick = item
				break
			end
		end
	end

	if not pick then
		Util.gate("notool", "no Tool in Backpack - swing path disabled, movement and ESP unaffected")
		return nil
	end

	local ok = select(1, Util.try("equip", function()
		pick.Parent = c
	end))
	if not ok then
		return nil
	end
	return pick
end

function Combat.toolList()
	local out = {}
	local pack = Combat.backpack()
	if pack then
		for _, item in ipairs(pack:GetChildren()) do
			if item:IsA("Tool") then
				table.insert(out, item.Name)
			end
		end
	end
	local held = Combat.equippedTool()
	if held then
		table.insert(out, held.Name)
	end
	table.sort(out)
	return out
end

----------------------------------------------------------------------- swing

function Combat.swing(force)
	local now = os.clock()
	local gap = Util.clamp(State.settings.farm.attackInterval, 0.02, 2.0)
	if not force and (now - Combat.lastSwing) < gap then
		return false
	end
	Combat.lastSwing = now

	local tool = Combat.equip()
	if not tool then
		return false
	end

	local ok = select(1, Util.try("activate", function()
		tool:Activate()
	end))

	if VirtualUser then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton1(Vector2.new(0, 0))
		end)
	end

	if ok then
		State.runtime.swings += 1
	end
	return ok
end

---------------------------------------------------------------------- hitbox

local function partsOf(model)
	local out = {}
	local anchor = Util.anchorOf(model)
	if anchor then
		table.insert(out, anchor)
	end
	return out
end

function Combat.applyHitbox(model)
	if not State.settings.farm.hitboxEnabled then
		return
	end
	local size = Util.clamp(State.settings.farm.hitboxSize, 1, 200)
	for _, part in ipairs(partsOf(model)) do
		if not hitboxOriginals[part] then
			hitboxOriginals[part] = {
				Size = part.Size,
				Transparency = part.Transparency,
				CanCollide = part.CanCollide,
				Massless = part.Massless,
			}
		end
		Util.try("hitbox", function()
			part.Size = Vector3.new(size, size, size)
			part.Transparency = 0.8
			part.CanCollide = false
			part.Massless = true
		end)
	end
end

function Combat.restoreHitboxes()
	for part, orig in pairs(hitboxOriginals) do
		if part and part.Parent then
			Util.try("hitbox restore", function()
				part.Size = orig.Size
				part.Transparency = orig.Transparency
				part.CanCollide = orig.CanCollide
				part.Massless = orig.Massless
			end)
		end
		hitboxOriginals[part] = nil
	end
end

function Combat.shutdown()
	Combat.restoreHitboxes()
end

return Combat

end

__mods["quest"] = function()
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

end

__mods["farm"] = function()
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

end

__mods["ui"] = function()
--!nonstrict
-- ui.lua
-- Menu: draggable, tabbed, four pages (FARM / MOVE / MISC / CONFIG).
--
-- Buttons listen on MouseButton1Click, which Roblox also raises for a touch
-- tap, so there is one handler per control on both clients.
--
-- Two input worlds, one panel. On a keyboard client INSERT toggles it. On a
-- touch client there is no INSERT, so a draggable round button does the same
-- job and the header carries its own FARM and close controls. Row heights and
-- text scale up on touch; the panel is sized off the viewport and re-laid out
-- whenever the screen size changes.

local Config = require("config")
local Util = require("util")
local State = require("state")
local Resolver = require("resolver")
local Capture = require("capture")
local Combat = require("combat")
local Quest = require("quest")
local Farm = require("farm")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local UI = {}

local C = Config.ui
local T = Config.ui.touch
local bag = Util.bag()

UI.gui = nil
UI.root = nil
UI.fab = nil
UI.pages = {}
UI.tabButtons = {}
UI.active = ""
UI.logBox = nil
UI.statusLabels = {}

-- Touch client: fingers and no hardware keyboard. A tablet with a keyboard
-- attached reports both, and then the desktop layout is the better one.
UI.touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local K = UI.touch and T.scale or 1

local function px(n)
	return math.floor(n * K + 0.5)
end

local function ts(n)
	return math.floor(n * (UI.touch and 1.15 or 1) + 0.5)
end

------------------------------------------------------------------ primitives

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(inst, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, inst)
	return inst
end

local function label(parent, text, height, color)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, px(height or 20)),
		Font = Enum.Font.Gotham,
		TextSize = ts(12),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color or C.text,
		Text = text,
	}, parent)
end

local function rowFrame(parent, height)
	local f = new("Frame", {
		BackgroundColor3 = C.row,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -12, 0, px(height or 30)),
	}, parent)
	return corner(f, 5)
end

-- One shared press/drag tracker. Mouse and touch arrive on the same events,
-- so every widget below works on both without a second code path.
local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
end

------------------------------------------------------------------- widgets

local function widgetToggle(page, text, get, set)
	local f = rowFrame(page, 32)
	local boxSize = px(16)

	local box = new("Frame", {
		BackgroundColor3 = get() and C.accent or Color3.fromRGB(60, 60, 68),
		BorderSizePixel = 0,
		Size = UDim2.new(0, boxSize, 0, boxSize),
		Position = UDim2.new(0, 8, 0.5, -boxSize / 2),
	}, f)
	corner(box, 4)

	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, boxSize + 18, 0, 0),
		Size = UDim2.new(1, -(boxSize + 26), 1, 0),
		Font = Enum.Font.Gotham,
		TextSize = ts(13),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = text,
	}, f)

	local btn = new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Text = "",
	}, f)

	bag:add(btn.MouseButton1Click:Connect(function()
		local v = not get()
		set(v)
		box.BackgroundColor3 = v and C.accent or Color3.fromRGB(60, 60, 68)
	end))

	return f
end

local function widgetSlider(page, text, min, max, step, get, set)
	local f = rowFrame(page, 50)
	local trackH = px(10)

	local caption = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 2),
		Size = UDim2.new(1, -16, 0, px(18)),
		Font = Enum.Font.Gotham,
		TextSize = ts(13),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		Text = text,
	}, f)

	local track = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(52, 52, 60),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 8, 1, -(trackH + px(8))),
		Size = UDim2.new(1, -16, 0, trackH),
	}, f)
	corner(track, 5)

	local fill = new("Frame", {
		BackgroundColor3 = C.accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 1, 0),
	}, track)
	corner(fill, 5)

	local knob = new("Frame", {
		BackgroundColor3 = C.text,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, px(14), 0, px(14)),
		Position = UDim2.new(0, 0, 0.5, 0),
	}, track)
	corner(knob, px(7))

	-- A finger is wider than a 10px bar; the hit area is taller than the bar.
	local pad = new("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 1, px(UI.touch and 18 or 6)),
	}, track)

	local function redraw()
		local v = Util.clamp(get(), min, max)
		local a = (max > min) and ((v - min) / (max - min)) or 0
		fill.Size = UDim2.new(a, 0, 1, 0)
		knob.Position = UDim2.new(a, 0, 0.5, 0)
		local fmt = (step < 1) and "%s   %.3f" or "%s   %d"
		caption.Text = string.format(fmt, text, v)
	end

	local dragging = false

	local function setFromX(x)
		local left = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local a = Util.clamp((x - left) / width, 0, 1)
		local raw = min + a * (max - min)
		local snapped = math.floor(raw / step + 0.5) * step
		set(Util.clamp(snapped, min, max))
		redraw()
	end

	bag:add(pad.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			setFromX(input.Position.X)
		end
	end))

	bag:add(UserInputService.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			setFromX(input.Position.X)
		end
	end))

	bag:add(UserInputService.InputEnded:Connect(function(input)
		if isPress(input) then
			dragging = false
		end
	end))

	redraw()
	return f
end

local function widgetButton(page, text, onClick)
	local f = rowFrame(page, 32)
	local btn = new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Font = Enum.Font.GothamMedium,
		TextSize = ts(13),
		TextColor3 = C.accent,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = text,
	}, f)
	bag:add(btn.MouseButton1Click:Connect(function()
		Util.try("ui button " .. text, onClick)
	end))
	return f
end

-- Cycles through whatever the supplier returns at press time, so the list is
-- always the live one rather than a snapshot from load.
local function widgetCycler(page, text, supplier, get, set)
	local f = rowFrame(page, 32)

	local caption = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 0),
		Size = UDim2.new(1, -16, 1, 0),
		Font = Enum.Font.Gotham,
		TextSize = ts(13),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = string.format("%s   %s", text, tostring(get())),
	}, f)

	local btn = new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Text = "",
	}, f)

	bag:add(btn.MouseButton1Click:Connect(function()
		local list = supplier()
		if #list == 0 then
			caption.Text = string.format("%s   (none)", text)
			return
		end
		local cur = tostring(get())
		local idx = 1
		for i, v in ipairs(list) do
			if tostring(v) == cur then
				idx = i
				break
			end
		end
		local nxt = list[(idx % #list) + 1]
		set(nxt)
		caption.Text = string.format("%s   %s", text, tostring(nxt))
	end))

	return f
end

local function widgetTextBox(page, text, get, set)
	local f = rowFrame(page, 32)

	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 0),
		Size = UDim2.new(0.42, -8, 1, 0),
		Font = Enum.Font.Gotham,
		TextSize = ts(13),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		Text = text,
	}, f)

	local box = new("TextBox", {
		BackgroundColor3 = Color3.fromRGB(20, 20, 24),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.42, 0, 0.5, 0),
		Size = UDim2.new(0.58, -8, 0, px(22)),
		Font = Enum.Font.Code,
		TextSize = ts(12),
		TextColor3 = C.text,
		ClearTextOnFocus = false,
		Text = tostring(get()),
	}, f)
	corner(box, 4)

	bag:add(box.FocusLost:Connect(function()
		set(box.Text)
		box.Text = tostring(get())
	end))

	return f
end

local function widgetStatus(page, key, caption)
	local f = rowFrame(page, 24)
	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 0),
		Size = UDim2.new(0.45, 0, 1, 0),
		Font = Enum.Font.Gotham,
		TextSize = ts(12),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.dim,
		Text = caption,
	}, f)
	local val = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0.45, 0, 0, 0),
		Size = UDim2.new(0.55, -8, 1, 0),
		Font = Enum.Font.Code,
		TextSize = ts(12),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "-",
	}, f)
	UI.statusLabels[key] = val
	return f
end

---------------------------------------------------------------------- frame

local function makePage(name, container)
	local page = new("ScrollingFrame", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = UI.touch and 3 or 4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
	}, container)

	new("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, page)

	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 12) }, page)

	UI.pages[name] = page
	return page
end

function UI.show(name)
	for pname, page in pairs(UI.pages) do
		page.Visible = (pname == name)
	end
	for pname, btn in pairs(UI.tabButtons) do
		btn.TextColor3 = (pname == name) and C.accent or C.dim
	end
	UI.active = name
end

local function makeTab(name, strip, order)
	local btn = new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, px(30)),
		LayoutOrder = order,
		Font = Enum.Font.GothamMedium,
		TextSize = ts(13),
		TextColor3 = C.dim,
		Text = name,
	}, strip)
	UI.tabButtons[name] = btn
	bag:add(btn.MouseButton1Click:Connect(function()
		UI.show(name)
	end))
	return btn
end

-- Drag that also reports whether the press moved, so one handler can serve a
-- draggable panel header and a button that must still register a tap.
local function dragify(handle, frame, onTap)
	local dragging, startPos, startInput, moved = false, nil, nil, false

	bag:add(handle.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			moved = false
			startPos = frame.Position
			startInput = input.Position
		end
	end))

	bag:add(UserInputService.InputChanged:Connect(function(input)
		if not (dragging and startPos and isMove(input)) then
			return
		end
		local delta = input.Position - startInput
		if math.abs(delta.X) + math.abs(delta.Y) > T.dragSlop then
			moved = true
		end
		frame.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end))

	bag:add(UserInputService.InputEnded:Connect(function(input)
		if not (isPress(input) and dragging) then
			return
		end
		dragging = false
		if not moved and onTap then
			Util.try("ui tap", onTap)
		end
	end))
end

------------------------------------------------------------------ responsive

-- Recomputed on every viewport change: rotation, keyboard opening, split view.
function UI.layout()
	local gui, root = UI.gui, UI.root
	if not (gui and root) then
		return
	end
	local vp = gui.AbsoluteSize
	if vp.X <= 0 or vp.Y <= 0 then
		return
	end

	local w, h
	if UI.touch then
		w = Util.clamp(vp.X * T.widthFrac, T.minSize.X, T.maxSize.X)
		h = Util.clamp(vp.Y * T.heightFrac, T.minSize.Y, T.maxSize.Y)
	else
		w = math.min(C.size.X, vp.X - 20)
		h = math.min(C.size.Y, vp.Y - 20)
	end
	w, h = math.floor(w), math.floor(h)
	root.Size = UDim2.fromOffset(w, h)

	-- Keep it on screen after a resize instead of letting it hang off an edge.
	local x = Util.clamp(root.Position.X.Offset, 0, math.max(0, vp.X - w))
	local y = Util.clamp(root.Position.Y.Offset, 0, math.max(0, vp.Y - h))
	if root.Position.X.Scale ~= 0 or root.Position.Y.Scale ~= 0 then
		x = math.floor((vp.X - w) / 2)
		y = math.floor((vp.Y - h) / 2)
	end
	root.Position = UDim2.fromOffset(x, y)

	if UI.fab then
		local fx = Util.clamp(UI.fab.Position.X.Offset, 0, math.max(0, vp.X - T.fabSize))
		local fy = Util.clamp(UI.fab.Position.Y.Offset, 0, math.max(0, vp.Y - T.fabSize))
		UI.fab.Position = UDim2.fromOffset(fx, fy)
	end
end

local function makeFab(gui)
	local size = T.fabSize
	local fab = new("TextButton", {
		Name = "olliE_fab",
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.fromOffset(T.fabInset.X, T.fabInset.Y),
		Font = Enum.Font.GothamBold,
		TextSize = ts(13),
		TextColor3 = C.accent,
		Text = "ollE",
		ZIndex = 2,
	}, gui)
	corner(fab, math.floor(size / 2))
	new("UIStroke", { Color = Color3.fromRGB(48, 48, 56), Thickness = 1 }, fab)

	-- Tap toggles, drag relocates. The slop check tells them apart.
	dragify(fab, fab, function()
		UI.toggle()
	end)

	UI.fab = fab
	return fab
end

----------------------------------------------------------------------- build

function UI.build()
	if UI.gui then
		return UI.gui
	end

	local parent = nil
	if Util.caps.gethui then
		local ok, hui = pcall(Util.caps.gethui)
		if ok and hui then
			parent = hui
		end
	end
	if not parent then
		local ok, cg = pcall(function()
			return game:GetService("CoreGui")
		end)
		if ok and cg then
			parent = cg
		end
	end
	if not parent then
		parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end

	local gui = new("ScreenGui", {
		Name = "olliE_bf_autofarm",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 9999,
	}, parent)
	UI.gui = gui

	local root = new("Frame", {
		Name = "panel",
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(C.size.X, C.size.Y),
		Position = UDim2.new(0.5, -C.size.X / 2, 0.5, -C.size.Y / 2),
		Visible = true,
	}, gui)
	corner(root, 8)
	new("UIStroke", { Color = Color3.fromRGB(48, 48, 56), Thickness = 1 }, root)
	UI.root = root

	local headerH = px(34)

	local header = new("Frame", {
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, headerH),
	}, root)
	corner(header, 8)

	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 12, 0, 0),
		Size = UDim2.new(1, -px(160), 1, 0),
		Font = Enum.Font.GothamBold,
		TextSize = ts(13),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "olliE  ·  bf autofarm",
	}, header)

	-- Header FARM button and close button exist because a phone has no F and
	-- no INSERT; on desktop they are simply the same controls under the mouse.
	local closeBtn = new("TextButton", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(px(28), px(24)),
		Font = Enum.Font.GothamBold,
		TextSize = ts(14),
		TextColor3 = C.dim,
		Text = "X",
	}, header)

	local farmBtn = new("TextButton", {
		BackgroundColor3 = Color3.fromRGB(44, 44, 52),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -(px(28) + 14), 0.5, 0),
		Size = UDim2.fromOffset(px(70), px(24)),
		Font = Enum.Font.GothamBold,
		TextSize = ts(12),
		TextColor3 = C.text,
		Text = "FARM",
	}, header)
	corner(farmBtn, 5)

	bag:add(closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
	end))

	bag:add(farmBtn.MouseButton1Click:Connect(function()
		local on = Farm.toggle()
		farmBtn.BackgroundColor3 = on and C.accent or Color3.fromRGB(44, 44, 52)
		farmBtn.Text = on and "STOP" or "FARM"
	end))

	-- Dragging by the title strip only, so the two buttons stay tappable.
	local dragStrip = new("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, -px(120), 1, 0),
	}, header)
	dragify(dragStrip, root, nil)

	local stripW = UI.touch and T.stripWidth or 96

	local strip = new("Frame", {
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, headerH),
		Size = UDim2.new(0, stripW, 1, -headerH),
	}, root)
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, strip)
	new("UIPadding", { PaddingTop = UDim.new(0, 8) }, strip)

	local body = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, stripW, 0, headerH),
		Size = UDim2.new(1, -stripW, 1, -headerH),
	}, root)

	local S = State.settings

	---------------------------------------------------------------- FARM page
	local farmPage = makePage("FARM", body)
	makeTab("FARM", strip, 1)

	widgetButton(farmPage, UI.touch and "TOGGLE FARM" or "TOGGLE FARM   [F]", function()
		local on = Farm.toggle()
		farmBtn.BackgroundColor3 = on and C.accent or Color3.fromRGB(44, 44, 52)
		farmBtn.Text = on and "STOP" or "FARM"
	end)

	widgetCycler(farmPage, "mode", function()
		return { "nearest", "quest" }
	end, function()
		return S.farm.mode
	end, function(v)
		S.farm.mode = v
	end)

	widgetCycler(farmPage, "weapon", function()
		local list = Combat.toolList()
		table.insert(list, 1, "(first found)")
		return list
	end, function()
		return #Combat.toolName > 0 and Combat.toolName or "(first found)"
	end, function(v)
		Combat.toolName = (v == "(first found)") and "" or tostring(v)
	end)

	widgetSlider(farmPage, "height offset", -50, 200, 1, function()
		return S.farm.heightOffset
	end, function(v)
		S.farm.heightOffset = v
	end)

	widgetSlider(farmPage, "distance offset", -100, 100, 1, function()
		return S.farm.distanceOffset
	end, function(v)
		S.farm.distanceOffset = v
	end)

	widgetSlider(farmPage, "attack interval", 0.02, 1.0, 0.01, function()
		return S.farm.attackInterval
	end, function(v)
		S.farm.attackInterval = v
	end)

	widgetSlider(farmPage, "reacquire after", 0.5, 30, 0.5, function()
		return S.farm.reacquireAfter
	end, function(v)
		S.farm.reacquireAfter = v
	end)

	widgetSlider(farmPage, "max range", 50, 5000, 50, function()
		return S.farm.maxRange
	end, function(v)
		S.farm.maxRange = v
	end)

	widgetToggle(farmPage, "hitbox expand", function()
		return S.farm.hitboxEnabled
	end, function(v)
		S.farm.hitboxEnabled = v
		if not v then
			Combat.restoreHitboxes()
		end
	end)

	widgetSlider(farmPage, "hitbox size", 1, 120, 1, function()
		return S.farm.hitboxSize
	end, function(v)
		S.farm.hitboxSize = v
	end)

	widgetSlider(farmPage, "quest level (manual)", 1, 2600, 1, function()
		return S.farm.manualLevel
	end, function(v)
		S.farm.manualLevel = v
	end)

	---------------------------------------------------------------- MOVE page
	local movePage = makePage("MOVE", body)
	makeTab("MOVE", strip, 2)

	widgetToggle(movePage, "hold CFrame on target", function()
		return S.move.holdCFrame
	end, function(v)
		S.move.holdCFrame = v
	end)

	widgetToggle(movePage, "zero velocity while held", function()
		return S.move.zeroVelocity
	end, function(v)
		S.move.zeroVelocity = v
	end)

	widgetToggle(movePage, "invisible platform", function()
		return S.move.platform
	end, function(v)
		S.move.platform = v
	end)

	widgetSlider(movePage, "respawn wait", 0.1, 10, 0.1, function()
		return S.farm.respawnWait
	end, function(v)
		S.farm.respawnWait = v
	end)

	widgetSlider(movePage, "tick budget (s)", 1 / 240, 0.5, 0.005, function()
		return S.farm.tickBudget
	end, function(v)
		S.farm.tickBudget = v
	end)

	label(movePage, "en movil, subir el tick budget baja el consumo", 20, C.dim)

	---------------------------------------------------------------- MISC page
	local miscPage = makePage("MISC", body)
	makeTab("MISC", strip, 3)

	widgetToggle(miscPage, "anti-afk", function()
		return S.misc.antiAfk
	end, function(v)
		S.misc.antiAfk = v
	end)

	widgetToggle(miscPage, "verbose log", function()
		return S.misc.verbose
	end, function(v)
		S.misc.verbose = v
		State.applyVerbose()
	end)

	widgetToggle(miscPage, "capture hook", function()
		return S.misc.captureHook
	end, function(v)
		S.misc.captureHook = v
		Capture.setActive(v)
	end)

	widgetButton(miscPage, "RESOLVE remote + mobs", function()
		Resolver.resolveAll()
		for _, line in ipairs(Resolver.report()) do
			Util.log("info", line)
		end
	end)

	widgetCycler(miscPage, "remote", function()
		local out = {}
		for _, inst in ipairs(Resolver.candidates()) do
			table.insert(out, inst.Name)
		end
		return out
	end, function()
		return State.runtime.remote
	end, function(v)
		local list = Resolver.candidates()
		for i, inst in ipairs(list) do
			if inst.Name == v then
				Resolver.setRemoteByIndex(i)
				return
			end
		end
	end)

	widgetButton(miscPage, "DUMP CAPTURE -> json", function()
		Quest.dumpCapture()
	end)

	widgetButton(miscPage, "CLEAR CAPTURE BUFFER", function()
		Capture.clear()
	end)

	widgetButton(miscPage, "PRINT CAPABILITIES", function()
		local present, missing = Util.capList()
		Util.log("info", "present: " .. table.concat(present, ", "))
		Util.log("info", "missing: " .. table.concat(missing, ", "))
	end)

	widgetButton(miscPage, "UNLOAD", function()
		local genv = (type(getgenv) == "function") and getgenv() or nil
		if genv and type(genv.olliE_bf_unload) == "function" then
			genv.olliE_bf_unload()
		end
	end)

	widgetStatus(miscPage, "status", "status")
	widgetStatus(miscPage, "remote", "remote")
	widgetStatus(miscPage, "mobFolder", "mob folder")
	widgetStatus(miscPage, "mobCount", "live mobs")
	widgetStatus(miscPage, "targetName", "target")
	widgetStatus(miscPage, "targetDist", "distance")
	widgetStatus(miscPage, "questId", "quest")
	widgetStatus(miscPage, "swings", "swings")
	widgetStatus(miscPage, "deaths", "deaths")

	-------------------------------------------------------------- CONFIG page
	local cfgPage = makePage("CONFIG", body)
	makeTab("CONFIG", strip, 4)

	widgetTextBox(cfgPage, "file name", function()
		return S.cfg.fileName
	end, function(v)
		v = tostring(v)
		if #v > 0 then
			S.cfg.fileName = v
		end
	end)

	widgetButton(cfgPage, "SAVE JSON", function()
		State.save()
	end)

	widgetButton(cfgPage, "LOAD JSON", function()
		State.load()
		UI.rebuildNote()
	end)

	widgetButton(cfgPage, "RESET DEFAULTS", function()
		State.reset()
		UI.rebuildNote()
	end)

	label(cfgPage, "quest table y quest args viven en src/config.lua", 20, C.dim)

	local logFrame = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(12, 12, 14),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -12, 0, px(118)),
	}, cfgPage)
	corner(logFrame, 5)

	UI.logBox = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 6),
		Size = UDim2.new(1, -16, 1, -12),
		Font = Enum.Font.Code,
		TextSize = ts(11),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.dim,
		Text = "",
	}, logFrame)

	Util.onLog = function()
		if not UI.logBox then
			return
		end
		local lines = {}
		local total = #Util.lines
		for i = math.max(1, total - 7), total do
			table.insert(lines, Util.lines[i])
		end
		UI.logBox.Text = table.concat(lines, "\n")
	end

	UI.show("FARM")

	if UI.touch then
		makeFab(gui)
		root.Visible = false
	end

	UI.layout()
	bag:add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(UI.layout))

	----------------------------------------------------------- status pumping
	local lastPump = 0
	bag:add(RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now - lastPump < 0.2 then
			return
		end
		lastPump = now

		local r = State.runtime
		if UI.fab then
			UI.fab.TextColor3 = r.farming and C.ok or C.accent
		end
		if not root.Visible then
			return
		end

		local vals = {
			status = r.status,
			remote = r.remote,
			mobFolder = r.mobFolder,
			mobCount = tostring(r.mobCount),
			targetName = r.targetName,
			targetDist = tostring(r.targetDist),
			questId = r.questId,
			swings = tostring(r.swings),
			deaths = tostring(r.deaths),
		}
		for key, lbl in pairs(UI.statusLabels) do
			if lbl and lbl.Parent then
				lbl.Text = tostring(vals[key] or "-")
			end
		end
	end))

	bag:add(gui)
	Util.log("info", UI.touch and "menu built - toca el boton redondo para abrirlo" or "menu built - INSERT toggles, F farm")
	return gui
end

-- Values changed outside the widgets (a JSON load, a reset) are not pushed back
-- into every widget's visual; the panel says so rather than showing stale text.
function UI.rebuildNote()
	Util.log("info", "settings replaced - reabre las pestanas para ver los valores nuevos")
end

function UI.toggle()
	if UI.root then
		UI.root.Visible = not UI.root.Visible
		if UI.root.Visible then
			UI.layout()
		end
	end
end

function UI.shutdown()
	Util.onLog = nil
	UI.statusLabels = {}
	UI.pages = {}
	UI.tabButtons = {}
	UI.logBox = nil
	UI.fab = nil
	bag:clear()
	if UI.gui then
		pcall(function()
			UI.gui:Destroy()
		end)
	end
	UI.gui = nil
	UI.root = nil
end

return UI

end

__mods["main"] = function()
--!nonstrict
-- main.lua
-- Entry point. Unload guard, keybinds, anti-afk, module wiring.

local Config = require("config")
local Util = require("util")
local State = require("state")
local Capture = require("capture")
local Resolver = require("resolver")
local Char = require("char")
local Combat = require("combat")
local Quest = require("quest")
local Farm = require("farm")
local UI = require("ui")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Main = {}

local bag = Util.bag()

local VirtualUser = nil
do
	local ok, svc = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if ok then
		VirtualUser = svc
	end
end

function Main.unload()
	Util.log("info", "unloading")
	Farm.stop()
	Farm.cleanup()
	Combat.shutdown()
	Char.shutdown()
	UI.shutdown()
	bag:clear()
	Capture.active = false
	local genv = (type(getgenv) == "function") and getgenv() or nil
	if genv then
		genv.olliE_bf_unload = nil
		genv.olliE_bf_loaded = nil
	end
end

-- Keys are bound only where there is a keyboard to press them. On a touch
-- client the round button opens the panel and the header carries FARM and
-- UNLOAD, so nothing is reachable by key alone.
local function bindKeys()
	if not UserInputService.KeyboardEnabled then
		Util.log("info", "sin teclado - menu por boton flotante, FARM y UNLOAD en el panel")
		return
	end

	bag:add(UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Config.ui.toggleKey then
			UI.toggle()
		elseif input.KeyCode == Config.ui.farmKey then
			Farm.toggle()
		elseif input.KeyCode == Config.ui.unloadKey then
			Main.unload()
		end
	end))
end

local function bindAntiAfk()
	local plr = Players.LocalPlayer
	if not plr then
		return
	end
	bag:add(plr.Idled:Connect(function()
		if not State.settings.misc.antiAfk then
			return
		end
		if not VirtualUser then
			Util.gate("noafk", "VirtualUser unavailable - anti-afk inert")
			return
		end
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
		Util.log("dbg", "anti-afk nudge")
	end))
end

function Main.start()
	local genv = (type(getgenv) == "function") and getgenv() or nil
	if genv and type(genv.olliE_bf_unload) == "function" then
		pcall(genv.olliE_bf_unload)
	end

	State.applyVerbose()
	Config.meta.placeId = game.PlaceId

	local present, missing = Util.capList()
	Util.log("info", "executor caps present: " .. table.concat(present, ", "))
	if #missing > 0 then
		Util.log("info", "executor caps missing: " .. table.concat(missing, ", "))
	end

	State.load()

	Char.init()
	if State.settings.misc.captureHook then
		Capture.setActive(true)
	end

	UI.build()
	bindKeys()
	bindAntiAfk()

	Resolver.resolveAll()
	for _, line in ipairs(Resolver.report()) do
		Util.log("info", line)
	end

	if not Quest.hasTable() then
		Util.log(
			"info",
			"quest table empty - mode 'quest' will hold in nearest mode until src/config.lua Config.quests has entries"
		)
	end

	if genv then
		genv.olliE_bf_unload = Main.unload
		genv.olliE_bf_loaded = true
	end

	if UserInputService.KeyboardEnabled then
		Util.log("info", "ready - INSERT menu, F farm, END unload")
	else
		Util.log("info", "ready - boton redondo abre el menu, FARM en el header, UNLOAD en MISC")
	end
	return Main
end

return Main.start()

end

return require("main")
