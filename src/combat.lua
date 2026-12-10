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
