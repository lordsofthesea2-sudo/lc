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
