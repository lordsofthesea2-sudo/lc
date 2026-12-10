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
