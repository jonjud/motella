local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DSS = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Config = require(RS:WaitForChild("Config"))

local store = DSS:GetDataStore("HotelStarter_v2")
local sessionStore = DSS:GetDataStore("HotelSessionLocks_v1")
local SESSION_TTL = 180
local serverSessionId = game.JobId ~= "" and game.JobId or HttpService:GenerateGUID(false)
local C, G = Config.CellSize, Config.GridSize
local FH = Config.FloorHeight
local MF = Config.MaxFloors

-- Create remotes before waiting on optional catalog assets so the client can start.
local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = RS
local Action = Instance.new("RemoteEvent")
Action.Name = "Action"
Action.Parent = Remotes
local Sync = Instance.new("RemoteEvent")
Sync.Name = "Sync"
Sync.Parent = Remotes

local PiecesLib = RS:WaitForChild("Pieces", 10)
if not PiecesLib then
	warn("[Motella] ReplicatedStorage.Pieces หายไป วางชิ้นส่วนแคตตาล็อกไม่ได้ (ห้องยังใช้ได้)")
	PiecesLib = Instance.new("Folder")
	PiecesLib.Name = "Pieces"
	PiecesLib.Parent = RS
end

local Data = {}
local PlotOwner = {}
local PlotPart = {}
local PlotSign = {}
local PlotPrompt = {}
local PieceFolder = {}
local pieceParts = {}
local occ = {}
local currentRate = Config.RateStart
local plotIndices = {}
local saveBusy = {}
local sessionState = {}
local actionBuckets = {}

local ACTION_BUCKET_CAPACITY = 14
local ACTION_REFILL_PER_SECOND = 8

local function sessionKey(plr)
	return "u_" .. plr.UserId
end

local function acquireSession(plr)
	local now = os.time()
	local ok, lock = pcall(function()
		return sessionStore:UpdateAsync(sessionKey(plr), function(current)
			local expiresAt = typeof(current) == "table" and tonumber(current.expiresAt) or nil
			if expiresAt and expiresAt > now and current.sessionId ~= serverSessionId then
				return current
			end
			return {
				sessionId = serverSessionId,
				expiresAt = now + SESSION_TTL,
			}
		end)
	end)

	if not ok then
		return false, "session lock storage unavailable"
	end
	if typeof(lock) ~= "table" or lock.sessionId ~= serverSessionId then
		return false, "player already has an active session"
	end

	sessionState[plr] = true
	return true
end

local function renewSession(plr)
	if not sessionState[plr] then return false end
	local now = os.time()
	local ok, lock = pcall(function()
		return sessionStore:UpdateAsync(sessionKey(plr), function(current)
			if typeof(current) == "table" and current.sessionId == serverSessionId then
				return {
					sessionId = serverSessionId,
					expiresAt = now + SESSION_TTL,
				}
			end
			return current
		end)
	end)

	if not ok then return false end
	if typeof(lock) ~= "table" or lock.sessionId ~= serverSessionId then
		sessionState[plr] = nil
		return false
	end
	return true
end

local function releaseSession(plr)
	if not sessionState[plr] then return end
	pcall(function()
		sessionStore:UpdateAsync(sessionKey(plr), function(current)
			if typeof(current) == "table" and current.sessionId == serverSessionId then
				return { sessionId = "", expiresAt = 0 }
			end
			return current
		end)
	end)
	sessionState[plr] = nil
end

local function allowAction(plr)
	local now = os.clock()
	local bucket = actionBuckets[plr]
	if not bucket then
		bucket = { tokens = ACTION_BUCKET_CAPACITY, updatedAt = now }
		actionBuckets[plr] = bucket
	end

	local elapsed = math.max(0, now - bucket.updatedAt)
	bucket.tokens = math.min(
		ACTION_BUCKET_CAPACITY,
		bucket.tokens + elapsed * ACTION_REFILL_PER_SECOND
	)
	bucket.updatedAt = now

	if bucket.tokens < 1 then return false end
	bucket.tokens -= 1
	return true
end

local function isFiniteNumber(value)
	return value == value and value > -math.huge and value < math.huge
end

local buyPlot
local toast
local sync

-- Discover plots from Workspace.LandPlots without blocking server startup forever.
local landPlots = workspace:WaitForChild("LandPlots", 15)
if not landPlots then
	warn("[Motella] ไม่พบ Workspace.LandPlots")
	landPlots = Instance.new("Folder")
	landPlots.Name = "LandPlots"
	landPlots.Parent = workspace
end
for _, m in ipairs(landPlots:GetChildren()) do
	local idx = tonumber(string.match(m.Name, "^Plot(%d+)$"))
	if idx and m:FindFirstChild("Ground") then
		table.insert(plotIndices, idx)
	end
end

table.sort(plotIndices)
for _, i in ipairs(plotIndices) do
	local m = landPlots["Plot" .. i]
	PlotPart[i] = m:FindFirstChild("Ground")
	local board = m:FindFirstChild("SignBoard")
	local sg = board and board:FindFirstChildOfClass("SurfaceGui")
	PlotSign[i] = sg and sg:FindFirstChildOfClass("TextLabel") or nil

	local rf = Instance.new("Folder")
	rf.Name = "PlotPieces"
	rf.Parent = m
	PieceFolder[i] = rf

	if board then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "BuyPrompt"
		prompt.ActionText = "ซื้อที่ดิน"
		prompt.ObjectText = "Plot " .. i
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 24
		prompt.RequiresLineOfSight = false
		prompt.Parent = board
		PlotPrompt[i] = prompt
		prompt.Triggered:Connect(function(plr)
			buyPlot(plr, i)
		end)
	end
end

local function getDef(id)
	local r = Config.Rooms[id]
	if r then
		return {
			Name = r.Name,
			Cost = r.Cost,
			Currency = r.Currency or "gold",
			Income = r.Income or 0,
			Upgrade = r.Upgrade,
			Height = r.Height or 4,
			Color = r.Color,
			Footprint = Vector2.new(1, 1),
			IsSupport = true,
		}
	end
	return Config.Pieces[id]
end

local function updateSign(i)
	local owner = PlotOwner[i]
	if PlotSign[i] then
		PlotSign[i].Text = owner
			and ("Plot " .. i .. " — " .. owner.DisplayName)
			or ("Plot " .. i .. " — ว่าง")
	end
	if PlotPrompt[i] then
		PlotPrompt[i].Enabled = not owner
	end
end

for _, i in ipairs(plotIndices) do
	updateSign(i)
end

local function landCost(plr)
	return math.floor(Config.LandBaseCost * Config.LandCostMult ^ #Data[plr].plots)
end

buyPlot = function(plr, i)
	local d = Data[plr]
	if not d or not PlotPart[i] then return end
	if PlotOwner[i] and PlotOwner[i] ~= plr then return end
	if PlotOwner[i] == plr then return end
	if table.find(d.plots, i) then return end
	if #d.plots >= Config.MaxPlotsPerPlayer then
		return toast(plr, "ถือครองที่ดินสูงสุดแล้ว (" .. Config.MaxPlotsPerPlayer .. " แปลง)")
	end

	local cost = landCost(plr)
	if d.gold < cost then
		return toast(plr, "ทองไม่พอ (ต้องใช้ " .. cost .. ")")
	end

	d.gold -= cost
	PlotOwner[i] = plr
	table.insert(d.plots, i)
	occ[plr][i] = occ[plr][i] or {}
	updateSign(i)
	toast(plr, "ซื้อที่ดิน Plot " .. i .. " สำเร็จ!")
	sync(plr)
end

local function starInfo(count)
	local stars, mult = 0, 1
	for i, s in ipairs(Config.Stars) do
		if count >= s.need then
			stars = i
			mult = s.mult
		end
	end
	return stars, mult
end

local function calcIncome(plr)
	local d = Data[plr]
	local total, count, pieceCount = 0, 0, 0
	for _, p in pairs(d.pieces) do
		pieceCount += 1
		local def = getDef(p.id)
		if def and def.Income > 0 then
			count += 1
			total += def.Income * (1 + 0.5 * (p.lv - 1))
		end
	end
	local stars, mult = starInfo(count)
	total *= mult * (1 + Config.StaffBonus * d.staff)
	if d.boostEnd > os.time() then total *= 2 end
	return total, stars, count, pieceCount
end

sync = function(plr)
	local d = Data[plr]
	if not d then return end
	local inc, stars, count, pieceCount = calcIncome(plr)
	Sync:FireClient(plr, "state", {
		gold = math.floor(d.gold),
		gems = d.gems,
		income = inc,
		stars = stars,
		rooms = count,
		pieces = pieceCount,
		staff = d.staff,
		boostLeft = math.max(0, d.boostEnd - os.time()),
		rate = currentRate,
		plots = d.plots,
		plot = d.activePlot or d.plots[1],
		landCost = #d.plots >= Config.MaxPlotsPerPlayer and 0 or landCost(plr),
	})
end

toast = function(plr, msg)
	Sync:FireClient(plr, "msg", msg)
end

local function rotFootprint(fp, rot)
	if rot % 2 == 0 then return fp.X, fp.Y end
	return fp.Y, fp.X
end

local function footprintCells(p, def)
	local w, depth = rotFootprint(def.Footprint, p.rot)
	local cells = {}
	for dx = 0, w - 1 do
		for dz = 0, depth - 1 do
			table.insert(cells, (p.cx + dx) .. "," .. (p.cz + dz) .. "," .. p.level)
		end
	end
	return cells
end

local function clearOcc(plr, guid)
	local p = Data[plr].pieces[guid]
	if not p then return end
	local map = occ[plr][p.plot]
	if not map then return end
	local def = getDef(p.id)
	if not def then return end
	for _, key in ipairs(footprintCells(p, def)) do
		if map[key] == guid then map[key] = nil end
	end
end

local function setOcc(plr, guid)
	local p = Data[plr].pieces[guid]
	if not p then return end
	local map = occ[plr][p.plot]
	if not map then return end
	local def = getDef(p.id)
	if not def then return end
	for _, key in ipairs(footprintCells(p, def)) do
		map[key] = guid
	end
end

local function validatePlacement(plr, p, ignoreGuid)
	local d = Data[plr]
	local def = getDef(p.id)
	if not def then return nil, "ไม่มีชิ้นส่วนนี้" end
	if not table.find(d.plots, p.plot) then return nil, "คุณไม่ได้เป็นเจ้าของที่ดินนี้" end
	if typeof(p.rot) ~= "number" or p.rot ~= math.floor(p.rot) or p.rot < 0 or p.rot > 3 then
		return nil, "มุมหมุนไม่ถูกต้อง"
	end
	if typeof(p.cx) ~= "number" or typeof(p.cz) ~= "number" or typeof(p.level) ~= "number"
		or p.cx ~= math.floor(p.cx) or p.cz ~= math.floor(p.cz) or p.level ~= math.floor(p.level) then
		return nil, "ตำแหน่งไม่ถูกต้อง"
	end
	if p.level < 0 or p.level >= MF then return nil, "ชั้นไม่ถูกต้อง" end

	local w, depth = rotFootprint(def.Footprint, p.rot)
	if p.cx < 0 or p.cz < 0 or p.cx + w > G or p.cz + depth > G then
		return nil, "ออกนอกแปลง"
	end

	local map = occ[plr][p.plot]
	if map then
		for _, key in ipairs(footprintCells(p, def)) do
			local guid = map[key]
			if guid and guid ~= ignoreGuid then
				return nil, "ทับชิ้นส่วนอื่น"
			end
		end

		if p.level > 0 then
			local supported = false
			for dx = 0, w - 1 do
				for dz = 0, depth - 1 do
					local below = map[(p.cx + dx) .. "," .. (p.cz + dz) .. "," .. (p.level - 1)]
					if below and d.pieces[below] then
						local belowDef = getDef(d.pieces[below].id)
						if belowDef and belowDef.IsSupport then
							supported = true
							break
						end
					end
				end
				if supported then break end
			end
			if not supported then
				return nil, "ต้องวางบนชิ้นส่วนรองรับ (พื้น/ห้อง/ทางเดิน) ก่อน"
			end
		end
	end

	return def
end

local function countPieces(plr)
	local n = 0
	for _ in pairs(Data[plr].pieces) do n += 1 end
	return n
end

local function spawnPiece(plr, guid)
	local d = Data[plr]
	local info = d.pieces[guid]
	if not info then return end
	local def = getDef(info.id)
	if not def then return end
	local category = def.Category and PiecesLib:FindFirstChild(def.Category)
	local template = category and category:FindFirstChild(info.id)
	if not template then
		warn("[Motella] ไม่มี template: " .. tostring(def.Category) .. "." .. tostring(info.id))
		return
	end

	local old = pieceParts[plr][guid]
	if old then old:Destroy() end

	local plot = PlotPart[info.plot]
	if not plot then return end
	local top = plot.Position.Y + plot.Size.Y / 2
	local origin = plot.Position - Vector3.new(plot.Size.X / 2, 0, plot.Size.Z / 2)
	local w, depth = rotFootprint(def.Footprint, info.rot)
	local worldPos = Vector3.new(
		origin.X + (info.cx + w / 2) * C,
		top + info.level * FH,
		origin.Z + (info.cz + depth / 2) * C
	)

	local model = template:Clone()
	model.Name = info.id
	model:SetAttribute("PieceId", guid)
	model:SetAttribute("Level", info.lv)
	model:PivotTo(CFrame.new(worldPos) * CFrame.Angles(0, info.rot * math.pi / 2, 0))
	model.Parent = PieceFolder[info.plot]
	pieceParts[plr][guid] = model
end

local function buildRoom(plr, guid)
	local d = Data[plr]
	local info = d.pieces[guid]
	if not info then return end
	local def = getDef(info.id)
	if not def then return end

	local old = pieceParts[plr][guid]
	if old then old:Destroy() end

	local plot = PlotPart[info.plot]
	if not plot then return end

	local top = plot.Position.Y + plot.Size.Y / 2
	local origin = plot.Position - Vector3.new(plot.Size.X / 2, 0, plot.Size.Z / 2)
	local roomSize = C - 0.4
	local floorY = top + info.level * FH
	local center = Vector3.new(
		origin.X + (info.cx + 0.5) * C,
		floorY,
		origin.Z + (info.cz + 0.5) * C
	)

	local model = Instance.new("Model")
	model.Name = info.id
	model:SetAttribute("PieceId", guid)
	model:SetAttribute("Level", info.lv)

	local roomRotation = CFrame.Angles(0, (info.rot or 0) * math.pi / 2, 0)

	local function makePart(name, size, position, color, material, transparency, canCollide)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = CFrame.new(center) * roomRotation * CFrame.new(position - center)
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		part.CanCollide = canCollide ~= false
		part:SetAttribute("PieceId", guid)
		part:SetAttribute("Level", info.lv)
		part.Parent = model
		return part
	end

	local floorThickness = 0.2
	local floorColor = info.id == "garden"
		and Color3.fromRGB(105, 155, 85)
		or Color3.fromRGB(190, 180, 155)
	local floorMaterial = info.id == "garden" and Enum.Material.Grass or Enum.Material.Wood
	local floor = makePart(
		"Floor",
		Vector3.new(roomSize, floorThickness, roomSize),
		center + Vector3.new(0, floorThickness / 2, 0),
		floorColor,
		floorMaterial
	)
	model.PrimaryPart = floor

	if info.id == "garden" then
		for index = 1, 3 do
			local offsetX = (index - 2) * 1.05
			local planter = makePart(
				"Planter",
				Vector3.new(0.62, 0.3, 0.62),
				center + Vector3.new(offsetX, 0.35, -0.2),
				Color3.fromRGB(105, 75, 52),
				Enum.Material.Wood
			)
			local shrub = makePart(
				"Shrub",
				Vector3.new(0.7, 0.75, 0.7),
				center + Vector3.new(offsetX, 0.82, -0.2),
				Color3.fromRGB(65, 135, 65),
				Enum.Material.Grass
			)
			shrub.Shape = Enum.PartType.Ball
		end
		model.Parent = PieceFolder[info.plot]
		pieceParts[plr][guid] = model
		return
	end

	-- Rooms are built as a floor and separate walls, leaving a real doorway
	-- and side windows so players can walk inside and see the interior.
	local wallThickness = 0.18
	local wallHeight = math.max((def.Height or 4) - floorThickness, 5.5)
	local wallBaseY = floorY + floorThickness
	local wallCenterY = wallBaseY + wallHeight / 2
	local wallColor = Color3.fromRGB(235, 228, 210)
	local trimColor = Color3.fromRGB(95, 62, 42)
	local accentColor = def.Color or Color3.fromRGB(200, 200, 200)
	local half = roomSize / 2

	-- Back wall.
	makePart(
		"BackWall",
		Vector3.new(roomSize, wallHeight, wallThickness),
		Vector3.new(center.X, wallCenterY, center.Z - half + wallThickness / 2),
		wallColor
	)

	-- Side walls are split around a glass window opening.
	local windowWidth = 1.05
	local windowHeight = math.min(1.15, wallHeight - 2.0)
	local windowSill = 1.25
	local windowCenterZ = center.Z - 0.15
	local segmentLength = (roomSize - windowWidth) / 2
	local upperHeight = wallHeight - windowSill - windowHeight

	for _, side in ipairs({ -1, 1 }) do
		local wallX = center.X + side * (half - wallThickness / 2)
		for _, direction in ipairs({ -1, 1 }) do
			makePart(
				"SideWall",
				Vector3.new(wallThickness, wallHeight, segmentLength),
				Vector3.new(wallX, wallCenterY, windowCenterZ + direction * (windowWidth / 2 + segmentLength / 2)),
				wallColor
			)
		end

		makePart(
			"WindowLowerWall",
			Vector3.new(wallThickness, windowSill, windowWidth),
			Vector3.new(wallX, wallBaseY + windowSill / 2, windowCenterZ),
			wallColor
		)
		makePart(
			"WindowUpperWall",
			Vector3.new(wallThickness, upperHeight, windowWidth),
			Vector3.new(wallX, wallBaseY + windowSill + windowHeight + upperHeight / 2, windowCenterZ),
			wallColor
		)

		local glassX = center.X + side * (half - wallThickness / 2)
		makePart(
			"WindowGlass",
			Vector3.new(0.06, windowHeight, windowWidth),
			Vector3.new(glassX, wallBaseY + windowSill + windowHeight / 2, windowCenterZ),
			Color3.fromRGB(145, 205, 225),
			Enum.Material.Glass,
			0.35,
			false
		)
	end

	-- Front wall with a centered, unobstructed doorway.
	local doorWidth = 2.2
	local doorHeight = math.min(5.2, wallHeight - 0.25)
	local frontZ = center.Z + half - wallThickness / 2
	local frontSegmentWidth = (roomSize - doorWidth) / 2
	for _, side in ipairs({ -1, 1 }) do
		makePart(
			"FrontWall",
			Vector3.new(frontSegmentWidth, wallHeight, wallThickness),
			Vector3.new(
				center.X + side * (doorWidth / 2 + frontSegmentWidth / 2),
				wallCenterY,
				frontZ
			),
			wallColor
		)
		makePart(
			"DoorFrame",
			Vector3.new(0.12, doorHeight, wallThickness + 0.08),
			Vector3.new(center.X + side * (doorWidth / 2), wallBaseY + doorHeight / 2, frontZ),
			trimColor,
			Enum.Material.Wood
		)
	end

	local lintelHeight = wallHeight - doorHeight
	makePart(
		"DoorLintel",
		Vector3.new(doorWidth, lintelHeight, wallThickness),
		Vector3.new(center.X, wallBaseY + doorHeight + lintelHeight / 2, frontZ),
		accentColor
	)

	-- Simple furnishings make the interior readable at a glance.
	if info.id == "restaurant" then
		local tableZ = center.Z - 0.2
		local tableTopY = floorY + 0.82
		makePart(
			"DiningTable",
			Vector3.new(1.45, 0.14, 1.0),
			Vector3.new(center.X, tableTopY, tableZ),
			Color3.fromRGB(125, 82, 52),
			Enum.Material.Wood
		)
		for _, xSide in ipairs({ -0.52, 0.52 }) do
			for _, zSide in ipairs({ -0.32, 0.32 }) do
				makePart(
					"TableLeg",
					Vector3.new(0.1, 0.72, 0.1),
					Vector3.new(center.X + xSide, floorY + 0.36, tableZ + zSide),
					trimColor,
					Enum.Material.Wood
				)
			end
		end
		for _, zSide in ipairs({ -1.05, 0.72 }) do
			makePart(
					"DiningSeat",
					Vector3.new(0.65, 0.15, 0.55),
					Vector3.new(center.X, floorY + 0.48, center.Z + zSide),
					Color3.fromRGB(170, 125, 80),
					Enum.Material.Wood
				)
		end
	else
		local bedWidth = (info.id == "double" or info.id == "suite") and 1.85 or 1.4
		local bedZ = center.Z - 0.38
		makePart(
			"BedBase",
			Vector3.new(bedWidth, 0.3, 2.0),
			Vector3.new(center.X, floorY + 0.35, bedZ),
			Color3.fromRGB(105, 72, 48),
			Enum.Material.Wood
		)
		makePart(
			"Mattress",
			Vector3.new(bedWidth - 0.08, 0.18, 1.92),
			Vector3.new(center.X, floorY + 0.59, bedZ),
			Color3.fromRGB(238, 235, 225),
			Enum.Material.Fabric
		)
		makePart(
			"Headboard",
			Vector3.new(bedWidth, 0.72, 0.12),
			Vector3.new(center.X, floorY + 0.71, center.Z - half + wallThickness + 0.1),
			trimColor,
			Enum.Material.Wood
		)
		local nightstandX = center.X + bedWidth / 2 + 0.25
		makePart(
			"Nightstand",
			Vector3.new(0.42, 0.48, 0.42),
			Vector3.new(nightstandX, floorY + 0.34, bedZ - 0.45),
			trimColor,
			Enum.Material.Wood
		)
	end

	model.Parent = PieceFolder[info.plot]
	pieceParts[plr][guid] = model
end

local function spawnAny(plr, guid)
	local info = Data[plr].pieces[guid]
	if not info then return end
	if Config.Rooms[info.id] then
		buildRoom(plr, guid)
	else
		spawnPiece(plr, guid)
	end
end

local function tpTo(plr, pos)
	local char = plr.Character
	if char then
		char:PivotTo(CFrame.new(pos + Vector3.new(0, 6, 0)))
	end
end

local function isNearPlot(plr, plotIndex)
	local plot = PlotPart[plotIndex]
	local character = plr.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not plot or not root or not root:IsA("BasePart") then
		return false
	end

	local offset = root.Position - plot.Position
	local horizontalDistance = Vector3.new(offset.X, 0, offset.Z).Magnitude
	local plotReach = math.sqrt((plot.Size.X / 2) ^ 2 + (plot.Size.Z / 2) ^ 2) + 20
	return horizontalDistance <= plotReach
end

local function isNearPiece(plr, guid)
	local model = pieceParts[plr] and pieceParts[plr][guid]
	local character = plr.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not model or not root or not root:IsA("BasePart") then
		return false
	end

	local targetPosition
	if model:IsA("BasePart") then
		targetPosition = model.Position
	elseif model:IsA("Model") then
		targetPosition = model:GetPivot().Position
	else
		return false
	end

	return (root.Position - targetPosition).Magnitude <= 32
end

Action.OnServerEvent:Connect(function(plr, act, a, b, rot, level)
	local d = Data[plr]
	if not d or typeof(act) ~= "string" then return end
	if not allowAction(plr) then return end

	if act == "tap" then
		if typeof(a) ~= "string" or typeof(b) ~= "Vector3" then return end
		if not isFiniteNumber(b.X) or not isFiniteNumber(b.Y) or not isFiniteNumber(b.Z) then return end
		local pos = b

		if a == "upgrade" or a == "remove" then
			local target
			for guid, model in pairs(pieceParts[plr]) do
				if model:IsA("BasePart") then
					if (model.Position - pos).Magnitude < C then
						target = guid
						break
					end
				elseif model:IsA("Model") and model.PrimaryPart then
					if (model.PrimaryPart.Position - pos).Magnitude < C then
						target = guid
						break
					end
				end
				if not target then
					for _, part in ipairs(model:GetDescendants()) do
						if part:IsA("BasePart") and (part.Position - pos).Magnitude < C then
							target = guid
							break
						end
					end
				end
				if target then break end
			end
			if not target then
				return toast(plr, "ไม่พบชิ้นส่วนที่ตำแหน่งนั้น")
			end
			local targetInfo = d.pieces[target]
			if not targetInfo or not isNearPlot(plr, targetInfo.plot) or not isNearPiece(plr, target) then
				return toast(plr, "เข้าใกล้สิ่งปลูกสร้างก่อนจึงจะจัดการได้")
			end
			if a == "remove" then
				a = "piece"
				b = { action = "remove", guid = target }
			else
				a = "piece"
				b = { action = "upgrade", guid = target }
			end
		end

		if a == "piece" and typeof(b) == "table" then
			local action = b.action
			if action == "remove" then
				local guid = b.guid
				local info = typeof(guid) == "string" and d.pieces[guid] or nil
				if not info then return end
				local def = getDef(info.id)
				local refund = def and math.floor(def.Cost * Config.RefundRate) or 0
				if def and def.Currency == "gems" then
					d.gems += refund
				else
					d.gold += refund
				end
				clearOcc(plr, guid)
				d.pieces[guid] = nil
				if pieceParts[plr][guid] then
					pieceParts[plr][guid]:Destroy()
					pieceParts[plr][guid] = nil
				end
				toast(plr, "รื้อชิ้นส่วนแล้ว คืน " .. math.floor(Config.RefundRate * 100) .. "%")
				sync(plr)
				return
			elseif action == "upgrade" then
				local guid = b.guid
				local info = typeof(guid) == "string" and d.pieces[guid] or nil
				if not info then return end
				local def = getDef(info.id)
				if not def then return end
				local maxLv = def.MaxLevel or Config.MaxLevel
				if info.lv >= maxLv then return toast(plr, "ระดับสูงสุดแล้ว") end
				local cost = math.floor((def.Upgrade or 0) * Config.UpgradeMult ^ (info.lv - 1))
				if not cost or d.gold < cost then
					return toast(plr, "ทองไม่พอ (ต้องใช้ " .. tostring(cost) .. ")")
				end
				d.gold -= cost
				info.lv += 1
				spawnAny(plr, guid)
				sync(plr)
				return
			end
		end

		if typeof(b) ~= "Vector3" then return end
		local id = a
		local def = getDef(id)
		if not def then return end
		if not Config.Rooms[id] then
			local cat = def.Category and PiecesLib:FindFirstChild(def.Category)
			if not (cat and cat:FindFirstChild(id)) then
				return toast(plr, "ชิ้นส่วนนี้ยังไม่มีโมเดลในเกม")
			end
		end

		local plotIdx
		for _, i in ipairs(d.plots) do
			local plot = PlotPart[i]
			local origin = plot.Position - Vector3.new(plot.Size.X / 2, 0, plot.Size.Z / 2)
			local rel = pos - origin
			local cx, cz = math.floor(rel.X / C), math.floor(rel.Z / C)
			if cx >= 0 and cz >= 0 and cx < G and cz < G then
				if math.abs(pos.Y - (plot.Position.Y + plot.Size.Y / 2)) < FH then
					plotIdx = i
					break
				end
			end
		end
		if not plotIdx then return toast(plr, "แตะบนที่ดินของคุณเท่านั้น") end
		if not isNearPlot(plr, plotIdx) then
			return toast(plr, "เข้าใกล้แปลงที่ต้องการก่อสร้างก่อน")
		end

		local plot = PlotPart[plotIdx]
		local origin = plot.Position - Vector3.new(plot.Size.X / 2, 0, plot.Size.Z / 2)
		local rel = pos - origin
		local cx, cz = math.floor(rel.X / C), math.floor(rel.Z / C)
		local currency = def.Currency == "gems" and "gems" or "gold"
		if d[currency] < def.Cost then
			return toast(plr, "ทรัพยากรไม่พอ (ต้องใช้ " .. def.Cost .. ")")
		end

		local piece = { id = id, cx = cx, cz = cz, level = level == nil and 0 or level, rot = rot == nil and 0 or rot, lv = 1, plot = plotIdx }
		local validDef, err = validatePlacement(plr, piece, nil)
		if not validDef then return toast(plr, err) end
		if countPieces(plr) >= Config.MaxPieces then
			return toast(plr, "ชิ้นส่วนเต็มแปลงแล้ว (สูงสุด " .. Config.MaxPieces .. ")")
		end

		d[currency] -= def.Cost
		local guid = HttpService:GenerateGUID(false)
		d.pieces[guid] = piece
		setOcc(plr, guid)
		spawnAny(plr, guid)
		sync(plr)

	elseif act == "exchange" then
		local n = tonumber(a)
		if not n then return end
		n = math.clamp(math.floor(n), 1, 100)
		local cost = n * currentRate
		if d.gold < cost then return toast(plr, "ทองไม่พอ (ต้องใช้ " .. cost .. ")") end
		d.gold -= cost
		d.gems += n
		toast(plr, "แลกได้ " .. n .. " 💎")
		sync(plr)

	elseif act == "buy" then
		if a == "staff" then
			if d.staff >= Config.MaxStaff then return toast(plr, "พนักงานเต็มแล้ว") end
			local cost = Config.StaffBaseCost * 2 ^ d.staff
			if d.gold < cost then return toast(plr, "ทองไม่พอ") end
			d.gold -= cost
			d.staff += 1
			toast(plr, "จ้างพนักงานแล้ว!")
		elseif a == "boost" then
			if d.gems < Config.BoostGems then return toast(plr, "เพชรไม่พอ") end
			d.gems -= Config.BoostGems
			d.boostEnd = math.max(os.time(), d.boostEnd) + Config.BoostSeconds
			toast(plr, "เปิดบูสต์ x2 แล้ว!")
		end
		sync(plr)

	elseif act == "tp" then
		if a == "home" then
			local i = d.activePlot or d.plots[1]
			if i and PlotPart[i] then
				tpTo(plr, PlotPart[i].Position + Vector3.new(0, 0.5, 0))
			end
		elseif a == "hub" then
			local spawnLocation = workspace:FindFirstChildOfClass("SpawnLocation")
			if spawnLocation then
				tpTo(plr, spawnLocation.Position)
			end
		end

	elseif act == "selectplot" then
		local n = tonumber(a)
		if n and table.find(d.plots, n) then
			d.activePlot = n
			Sync:FireClient(plr, "plotselect", n)
		end
	end
end)

-- Persist player data. Serialize concurrent saves and retry transient failures.
local function save(plr)
	while saveBusy[plr] do
		task.wait(0.1)
	end

	local d = Data[plr]
	if not d or d.failed then return false end

	saveBusy[plr] = true
	if not renewSession(plr) then
		saveBusy[plr] = nil
		warn(("[Motella] Refusing to save %s because its session lock is no longer valid."):format(plr.Name))
		if plr.Parent == Players then
			plr:Kick("Your data session expired. Please rejoin.")
		end
		return false
	end

	local payload = {
		gold = d.gold,
		gems = d.gems,
		staff = d.staff,
		boostEnd = d.boostEnd,
		pieces = d.pieces,
		plots = d.plots,
		activePlot = d.activePlot,
	}

	local ok, err
	for attempt = 1, 3 do
		ok, err = pcall(function()
			store:SetAsync("p_" .. plr.UserId, payload)
		end)
		if ok then break end
		warn(("[Motella] Save failed for %s (attempt %d/3): %s")
			:format(plr.Name, attempt, tostring(err)))
		if attempt < 3 then task.wait(attempt) end
	end

	saveBusy[plr] = nil
	return ok
end

local function onJoin(plr)
	pieceParts[plr] = {}
	occ[plr] = {}

	local locked, lockError = acquireSession(plr)
	if not locked then
		warn(("[Motella] Session lock refused for %s: %s"):format(plr.Name, tostring(lockError)))
		pieceParts[plr] = nil
		occ[plr] = nil
		if plr.Parent == Players then
			plr:Kick("Your data is already active in another server. Please try again shortly.")
		end
		return
	end

	local ok, saved = pcall(function()
		return store:GetAsync("p_" .. plr.UserId)
	end)

	-- The player may leave while GetAsync is yielding. Do not allocate a plot
	-- or create session data for a player who is no longer connected.
	if plr.Parent ~= Players then
		releaseSession(plr)
		pieceParts[plr] = nil
		occ[plr] = nil
		return
	end

	if not ok then
		warn(("[Motella] Data load failed for %s: %s"):format(plr.Name, tostring(saved)))
		releaseSession(plr)
		pieceParts[plr] = nil
		occ[plr] = nil
		plr:Kick("Your data could not be loaded. Please rejoin in a moment.")
		return
	end

	local d = typeof(saved) == "table" and saved or {
		gold = Config.StartGold,
		gems = Config.StartGems,
		staff = 0,
		boostEnd = 0,
		pieces = {},
		plots = {},
	}

	d.gold = tonumber(d.gold) or Config.StartGold
	d.gems = tonumber(d.gems) or Config.StartGems
	d.staff = tonumber(d.staff) or 0
	d.boostEnd = tonumber(d.boostEnd) or 0
	d.pieces = typeof(d.pieces) == "table" and d.pieces or {}
	d.plots = typeof(d.plots) == "table" and d.plots or {}

	-- Restore every saved plot. If another player claimed a saved plot while
	-- this player's GetAsync was yielding, remap it to a free plot instead of
	-- silently dropping the returning player's buildings.
	local savedPlots = d.plots
	local savedActivePlot = d.activePlot
	local plotRemap = {}
	local seenPlots = {}
	d.plots = {}

	for _, savedIndex in ipairs(savedPlots) do
		if typeof(savedIndex) == "number"
			and not seenPlots[savedIndex]
			and #d.plots < Config.MaxPlotsPerPlayer then
			seenPlots[savedIndex] = true

			local targetIndex = PlotPart[savedIndex] and savedIndex or nil
			if targetIndex and PlotOwner[targetIndex] then
				targetIndex = nil
			end

			if not targetIndex then
				for _, candidate in ipairs(plotIndices) do
					if not PlotOwner[candidate] then
						targetIndex = candidate
						break
					end
				end
			end

			if targetIndex then
				plotRemap[savedIndex] = targetIndex
				table.insert(d.plots, targetIndex)
				PlotOwner[targetIndex] = plr
				updateSign(targetIndex)
			end
		end
	end

	if #d.plots == 0 then
		local freePlot
		for _, i in ipairs(plotIndices) do
			if not PlotOwner[i] then
				freePlot = i
				break
			end
		end

		if not freePlot then
			releaseSession(plr)
			pieceParts[plr] = nil
			occ[plr] = nil
			plr:Kick("The server is full. Please try another server.")
			return
		end

		table.insert(d.plots, freePlot)
		PlotOwner[freePlot] = plr
		updateSign(freePlot)
	end

	d.activePlot = plotRemap[savedActivePlot]
		or (table.find(d.plots, savedActivePlot) and savedActivePlot)
		or d.plots[1]

	for _, i in ipairs(d.plots) do
		occ[plr][i] = {}
	end

	Data[plr] = d

	for guid, piece in pairs(d.pieces) do
		local mappedPlot = typeof(piece) == "table" and plotRemap[piece.plot] or nil
		if typeof(piece) == "table" and getDef(piece.id) and mappedPlot then
			piece.plot = mappedPlot
			if typeof(piece.rot) ~= "number" or piece.rot ~= math.floor(piece.rot) then
				piece.rot = 0
			else
				piece.rot = piece.rot % 4
			end
			setOcc(plr, guid)
			spawnAny(plr, guid)
		else
			d.pieces[guid] = nil
		end
	end

	sync(plr)
end

local function onLeave(plr)
	local saved = save(plr)
	if saved or not Data[plr] then
		releaseSession(plr)
	else
		-- Keep the datastore lease until expiry after a failed save, but do not
		-- retain the departed Player instance in this server's memory.
		sessionState[plr] = nil
	end
	actionBuckets[plr] = nil

	for _, i in ipairs(Data[plr] and Data[plr].plots or {}) do
		PlotOwner[i] = nil
		PieceFolder[i]:ClearAllChildren()
		updateSign(i)
	end

	if Data[plr] then
		for guid in pairs(Data[plr].pieces) do
			if pieceParts[plr][guid] then
				pieceParts[plr][guid]:Destroy()
			end
		end
	end

	Data[plr] = nil
	pieceParts[plr] = nil
	occ[plr] = nil
	saveBusy[plr] = nil
end

Players.PlayerAdded:Connect(onJoin)
Players.PlayerRemoving:Connect(onLeave)

for _, plr in ipairs(Players:GetPlayers()) do
	task.spawn(onJoin, plr)
end

game:BindToClose(function()
	local pending = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			if save(plr) then
				releaseSession(plr)
			end
			pending -= 1
		end)
	end

	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

task.spawn(function()
	while true do
		task.wait(Config.IncomeTick)
		for plr, d in pairs(Data) do
			d.gold += calcIncome(plr) * Config.IncomeTick
			sync(plr)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(Config.RateChangeEvery)
		currentRate = math.clamp(
			currentRate + math.random(-12, 12) * 10,
			Config.RateMin,
			Config.RateMax
		)
		for plr in pairs(Data) do
			sync(plr)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(60)
		for plr in pairs(Data) do
			save(plr)
		end
	end
end)
