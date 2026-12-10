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
