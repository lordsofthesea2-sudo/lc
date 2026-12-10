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
