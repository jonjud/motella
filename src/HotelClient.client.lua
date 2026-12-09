local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local plr = Players.LocalPlayer

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

-- Create a visible bootstrap before waiting for server-created dependencies.
-- This prevents a missing RemoteEvent from silently leaving the player with no HUD.
local playerGui = plr:WaitForChild("PlayerGui", 15)
if not playerGui then
	warn("[Motella UI] PlayerGui did not become available")
	return
end

local gui = mk("ScreenGui", {
	Name = "HotelUI",
	ResetOnSpawn = false,
	Enabled = true,
	IgnoreGuiInset = true,
	DisplayOrder = 1000,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)
local bootLabel = mk("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(360, 64),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35),
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 18,
	TextWrapped = true,
	Text = "กำลังโหลด Motella UI...",
}, gui)

local function bootFailure(message)
	warn("[Motella UI] " .. message)
	bootLabel.Text = "Motella UI โหลดไม่สำเร็จ\n" .. message
	bootLabel.BackgroundColor3 = Color3.fromRGB(120, 35, 35)
end

local configOk, Config = pcall(function()
	local module = RS:WaitForChild("Config", 15)
	if not module then error("ไม่พบ ReplicatedStorage.Config") end
	return require(module)
end)
if not configOk then
	bootFailure("Config: " .. tostring(Config))
	return
end

local Remotes = RS:WaitForChild("Remotes", 15)
if not Remotes then
	bootFailure("ไม่พบ ReplicatedStorage.Remotes — ตรวจสอบ HotelServer")
	return
end
local Action = Remotes:WaitForChild("Action", 10)
local Sync = Remotes:WaitForChild("Sync", 10)
if not Action or not Sync then
	bootFailure("ไม่พบ RemoteEvent Action/Sync — ตรวจสอบ HotelServer")
	return
end
bootLabel:Destroy()

local GOLD = Config.GoldIcon or "💰"
local C, G = Config.CellSize, Config.GridSize
local PLOT = C * G

local state = { gold = 0, gems = 0, income = 0, stars = 0, rooms = 0, staff = 0, rate = Config.RateStart }
local boostAt = 0
local mode = nil
local rotation = 0
local level = 0

local function fmt(n)
	local s = tostring(math.floor(n))
	s = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	s = s:gsub("^,", "")
	return s
end

local DARK = Color3.fromRGB(40, 40, 55)
local GREEN = Color3.fromRGB(60, 140, 80)

local function button(parent, text, size, pos, cb)
	local b = mk("TextButton", {
		Size = size, Position = pos, Text = text, TextSize = 16,
		TextWrapped = true, TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = DARK, AutoButtonColor = true,
	}, parent)
	mk("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	if cb then b.Activated:Connect(cb) end
	return b
end

local info = mk("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.fromOffset(340, 58), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.35, TextColor3 = Color3.new(1, 1, 1), TextSize = 18,
}, gui)
mk("UICorner", { CornerRadius = UDim.new(0, 10) }, info)

local hint = mk("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74),
	Size = UDim2.fromOffset(340, 30), BackgroundColor3 = Color3.fromRGB(255, 200, 60),
	BackgroundTransparency = 0.1, TextColor3 = Color3.fromRGB(30, 30, 30),
	TextSize = 16, TextWrapped = true, Visible = false,
}, gui)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, hint)

local plotBtn

local function updateHint()
	if state.rooms > 0 then
		hint.Visible = false
		return
	end
	hint.Visible = true
	hint.Text = mode and ("แตะเพื่อวาง • ชั้น " .. (level + 1) .. " • หมุน " .. (rotation * 90) .. "°") or "เริ่มต้น: เลือกสิ่งปลูกสร้างจากแถบด้านล่างก่อน"
end

local function refresh()
	local boost = math.max(0, math.floor(boostAt - os.clock()))
	local boostTxt = boost > 0 and string.format("  🚀 x2 %d:%02d", boost // 60, boost % 60) or ""
	info.Text = GOLD .. " " .. fmt(state.gold) .. "   💎 " .. state.gems
		.. "\n⭐" .. state.stars .. "  🏠" .. state.rooms .. "  👤" .. state.staff
		.. "  🗺" .. #(state.plots or {})
		.. "  +" .. string.format("%.1f", state.income) .. "/วิ" .. boostTxt
	plotBtn.Text = "🗺 แปลง " .. (state.plot or "?") .. " (" .. #(state.plots or {}) .. ")"
	updateHint()
end

local bar = mk("ScrollingFrame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.new(0.95, 0, 0, 74), BackgroundTransparency = 0.4,
	BackgroundColor3 = Color3.new(0, 0, 0), ScrollBarThickness = 4,
	AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new(),
}, gui)
mk("UICorner", { CornerRadius = UDim.new(0, 10) }, bar)
mk("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center,
}, bar)
mk("UIPadding", { PaddingLeft = UDim.new(0, 6) }, bar)

local modeButtons = {}
local function setMode(m)
	mode = (mode == m) and nil or m
	for k, b in pairs(modeButtons) do
		b.BackgroundColor3 = (k == mode) and GREEN or DARK
	end
	updateHint()
end

local order = 0
local function addModeButton(id, text)
	order += 1
	local b = button(bar, text, UDim2.fromOffset(96, 60), UDim2.new(), function() setMode(id) end)
	b.LayoutOrder = order
	modeButtons[id] = b
end
for _, id in ipairs(Config.Order) do
	local def = Config.Rooms[id]
	addModeButton(id, def.Name .. "\n" .. def.Cost .. (def.Currency == "gems" and "💎" or GOLD))
end

local pieceIds = {}
for id in pairs(Config.Pieces) do
	table.insert(pieceIds, id)
end
table.sort(pieceIds)
for _, id in ipairs(pieceIds) do
	local def = Config.Pieces[id]
	addModeButton(id, def.Name .. "\n" .. def.Cost .. (def.Currency == "gems" and "💎" or GOLD))
end

addModeButton("upgrade", "⬆ อัปเกรด\n(แตะชิ้นส่วน)")
addModeButton("remove", "🗑 รื้อ\n(คืน 50%)")

local rotateButton
local floorButton
local function cycleFloor(delta)
	level = (level + delta) % Config.MaxFloors
	if floorButton then
		floorButton.Text = "↥ ชั้น " .. (level + 1)
	end
	updateHint()
end

order += 1
rotateButton = button(bar, "↻ หมุน 0°", UDim2.fromOffset(96, 60), UDim2.new(), function()
	rotation = (rotation + 1) % 4
	rotateButton.Text = "↻ หมุน " .. (rotation * 90) .. "°"
	updateHint()
end)
rotateButton.LayoutOrder = order

order += 1
floorButton = button(bar, "↥ ชั้น 1", UDim2.fromOffset(96, 60), UDim2.new(), function()
	cycleFloor(1)
end)
floorButton.LayoutOrder = order

button(gui, "🏨 โรงแรมฉัน", UDim2.fromOffset(120, 36), UDim2.new(1, -130, 0, 10), function()
	Action:FireServer("tp", "home")
end)
button(gui, "🏙 ศูนย์กลาง", UDim2.fromOffset(120, 36), UDim2.new(1, -130, 0, 52), function()
	Action:FireServer("tp", "hub")
end)
plotBtn = button(gui, "🗺 แปลง 1", UDim2.fromOffset(120, 36), UDim2.new(1, -130, 0, 94), function()
	local plots = state.plots or {}
	if #plots > 1 then
		local cur = table.find(plots, state.plot) or 1
		Action:FireServer("selectplot", plots[cur % #plots + 1])
	end
end)

local toastLabel = mk("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.fromOffset(300, 34), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1, TextTransparency = 1,
	TextColor3 = Color3.new(1, 1, 1), TextSize = 18,
}, gui)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, toastLabel)
local toastId = 0
local function toast(msg)
	toastId += 1
	local my = toastId
	toastLabel.Text = msg
	toastLabel.BackgroundTransparency = 0.3
	toastLabel.TextTransparency = 0
	task.delay(2, function()
		if my == toastId then
			toastLabel.BackgroundTransparency = 1
			toastLabel.TextTransparency = 1
		end
	end)
end

local panels = {}
local function makePanel(name, title)
	local f = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(300, 270), BackgroundColor3 = Color3.fromRGB(25, 25, 35),
		Visible = false,
	}, gui)
	mk("UICorner", { CornerRadius = UDim.new(0, 12) }, f)
	mk("TextLabel", {
		Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
		Text = title, TextSize = 22, TextColor3 = Color3.new(1, 1, 1),
	}, f)
	button(f, "✕", UDim2.fromOffset(34, 34), UDim2.new(1, -40, 0, 4), function() f.Visible = false end)
	panels[name] = f
	return f
end

local ex = makePanel("exchange", "แลก ทอง → เพชร")
local rateLabel = mk("TextLabel", {
	Position = UDim2.new(0, 10, 0, 46), Size = UDim2.new(1, -20, 0, 36),
	BackgroundTransparency = 1, TextSize = 20, TextColor3 = Color3.fromRGB(255, 220, 90),
}, ex)
for idx, n in ipairs({ 1, 5, 10 }) do
	button(ex, "แลก " .. n .. " 💎", UDim2.new(1, -40, 0, 46),
		UDim2.new(0, 20, 0, 90 + (idx - 1) * 56), function()
			Action:FireServer("exchange", n)
		end)
end

local shop = makePanel("shop", "ร้านค้า")
local staffBtn = button(shop, "", UDim2.new(1, -40, 0, 70), UDim2.new(0, 20, 0, 54), function()
	Action:FireServer("buy", "staff")
end)
button(shop, "🚀 บูสต์รายได้ x2 (10 นาที)\n" .. Config.BoostGems .. "💎", UDim2.new(1, -40, 0, 70),
	UDim2.new(0, 20, 0, 136), function()
		Action:FireServer("buy", "boost")
	end)

-- Keep the shop and exchange panels reachable from the main HUD.
button(gui, "🛒 ร้านค้า", UDim2.fromOffset(112, 36), UDim2.new(0, 10, 0, 10), function()
	panels.shop.Visible = true
	panels.exchange.Visible = false
end)
button(gui, "💱 แลกเพชร", UDim2.fromOffset(112, 36), UDim2.new(0, 10, 0, 52), function()
	panels.exchange.Visible = true
	panels.shop.Visible = false
end)

local function refreshPanels()
	rateLabel.Text = "1 💎 = " .. fmt(state.rate) .. " " .. GOLD
	if state.staff >= Config.MaxStaff then
		staffBtn.Text = "👤 พนักงาน (เต็มแล้ว)"
	else
		local cost = Config.StaffBaseCost * 2 ^ state.staff
		staffBtn.Text = "👤 จ้างพนักงาน (" .. state.staff .. "/" .. Config.MaxStaff
			.. ")\n+" .. math.floor(Config.StaffBonus * 100) .. "% รายได้ • " .. fmt(cost) .. GOLD
	end
end

Sync.OnClientEvent:Connect(function(kind, data)
	if kind == "state" then
		state = data
		boostAt = os.clock() + data.boostLeft
		refresh()
		refreshPanels()
	elseif kind == "plotselect" then
		state.plot = data
		refresh()
	elseif kind == "msg" then
		toast(data)
	elseif kind == "open" then
		for _, p in pairs(panels) do p.Visible = false end
		if panels[data] then panels[data].Visible = true end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		refresh()
	end
end)

local ghost = Instance.new("Part")
ghost.Name = "Ghost"
ghost.Anchored = true
ghost.CanCollide = false
ghost.CanQuery = false
ghost.CanTouch = false
ghost.Material = Enum.Material.Neon
ghost.Transparency = 0.55

local function castFromRay(ray)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if plr.Character then
		params.FilterDescendantsInstances = { plr.Character }
	end
	return workspace:Raycast(ray.Origin, ray.Direction * 600, params)
end

local function doTap(ray)
	if not mode then return end
	local res = castFromRay(ray)
	if res then
		Action:FireServer("tap", mode, res.Position, rotation, level)
	end
end

UIS.TouchTapInWorld:Connect(function(pos, processed)
	if processed then return end
	doTap(workspace.CurrentCamera:ScreenPointToRay(pos.X, pos.Y))
end)

UIS.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.R then
		rotation = (rotation + 1) % 4
		rotateButton.Text = "↻ หมุน " .. (rotation * 90) .. "°"
		updateHint()
		return
	elseif input.KeyCode == Enum.KeyCode.PageUp then
		cycleFloor(1)
		return
	elseif input.KeyCode == Enum.KeyCode.PageDown then
		cycleFloor(-1)
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local loc = UIS:GetMouseLocation()
		doTap(workspace.CurrentCamera:ViewportPointToRay(loc.X, loc.Y))
	end
end)

RunService.RenderStepped:Connect(function()
	local plotsFolder = workspace:FindFirstChild("LandPlots")
	local plotModel = state.plot and plotsFolder and plotsFolder:FindFirstChild("Plot" .. state.plot)
	local plotPart = plotModel and plotModel:FindFirstChild("Ground")
	if not mode or not plotPart then
		ghost.Parent = nil
		return
	end

	local loc = UIS:GetMouseLocation()
	local res = castFromRay(workspace.CurrentCamera:ViewportPointToRay(loc.X, loc.Y))
	if not res then
		ghost.Parent = nil
		return
	end

	local origin = plotPart.Position - Vector3.new(PLOT / 2, 0, PLOT / 2)
	local rel = res.Position - origin
	local x, z = math.floor(rel.X / C), math.floor(rel.Z / C)
	if x < 0 or z < 0 or x >= G or z >= G then
		ghost.Parent = nil
		return
	end

	local def = Config.Rooms[mode] or Config.Pieces[mode]
	local footprint = def and def.Footprint or Vector2.new(1, 1)
	local footprintX, footprintZ = footprint.X, footprint.Y
	if rotation % 2 == 1 then
		footprintX, footprintZ = footprintZ, footprintX
	end
	local h = def and def.Height or 0.4
	if Config.Rooms[mode] and mode ~= "garden" then
		h = math.max(h, 5.7)
	end
	if def and def.Color then
		ghost.Color = def.Color
	elseif mode == "upgrade" then
		ghost.Color = Color3.fromRGB(255, 220, 60)
	elseif mode == "remove" then
		ghost.Color = Color3.fromRGB(255, 80, 80)
	else
		ghost.Color = Color3.fromRGB(80, 190, 220)
	end
	ghost.Size = Vector3.new(
		math.max(0.2, footprint.X * C - 0.4),
		h,
		math.max(0.2, footprint.Y * C - 0.4)
	)
	local top = plotPart.Position.Y + plotPart.Size.Y / 2
	local ghostCenter = Vector3.new(
		origin.X + (x + footprintX / 2) * C,
		top + level * Config.FloorHeight + h / 2,
		origin.Z + (z + footprintZ / 2) * C
	)
	ghost.CFrame = CFrame.new(ghostCenter) * CFrame.Angles(0, rotation * math.pi / 2, 0)
	ghost.Parent = workspace
end)

refresh()
refreshPanels()
