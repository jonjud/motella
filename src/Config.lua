local Config = {}

-- Map
Config.GoldIcon = "G"
Config.CellSize = 4
Config.GridSize = 37
Config.PlotCount = 12
Config.PlotRadius = 230
Config.FloorHeight = 12
Config.MaxFloors = 3
Config.MaxPieces = 200
Config.RefundRate = 0.5

-- Economy
Config.StartGold = 500
Config.StartGems = 5
Config.IncomeTick = 5
Config.MaxLevel = 5
Config.UpgradeMult = 1.8

Config.RateStart = 1000
Config.RateMin = 800
Config.RateMax = 1500
Config.RateChangeEvery = 60

-- Land
Config.LandBaseCost = 2000
Config.LandCostMult = 1.5
Config.MaxPlotsPerPlayer = 3

-- Shop
Config.MaxStaff = 5
Config.StaffBaseCost = 1000
Config.StaffBonus = 0.10
Config.BoostGems = 5
Config.BoostSeconds = 600

Config.Order = { "single", "double", "restaurant", "garden", "suite" }

Config.Rooms = {
	single = {
		Name = "ห้องเดี่ยว", Cost = 100, Currency = "gold",
		Income = 2, Boost = 0, Upgrade = 80, Height = 6,
		Color = Color3.fromRGB(120, 170, 255),
	},
	double = {
		Name = "ห้องคู่", Cost = 300, Currency = "gold",
		Income = 7, Boost = 0, Upgrade = 250, Height = 7,
		Color = Color3.fromRGB(170, 130, 255),
	},
	restaurant = {
		Name = "ร้านอาหาร", Cost = 500, Currency = "gold",
		Income = 5, Boost = 0.15, Upgrade = 400, Height = 5,
		Color = Color3.fromRGB(255, 160, 80),
	},
	garden = {
		Name = "สวน", Cost = 150, Currency = "gold",
		Income = 0, Boost = 0.25, Upgrade = 120, Height = 1.5,
		Color = Color3.fromRGB(90, 200, 100),
	},
	suite = {
		Name = "ห้องสวีท", Cost = 15, Currency = "gems",
		Income = 40, Boost = 0, Upgrade = 3000, Height = 9,
		Color = Color3.fromRGB(255, 205, 60),
	},
}

Config.Pieces = {
	["Motel Sign"] = {
		Name = "ป้ายโมเทล", Category = "Signs", Footprint = Vector2.new(6, 1),
		Cost = 400, Currency = "gold", Income = 0, Upgrade = 300, IsSupport = false,
	},
	["Neon Sign Open"] = {
		Name = "ป้ายนีออน OPEN", Category = "Signs", Footprint = Vector2.new(1, 1),
		Cost = 150, Currency = "gold", Income = 0, Upgrade = 100, IsSupport = false,
	},
	["Exterior Staircase"] = {
		Name = "บันไดภายนอก", Category = "Structure", Footprint = Vector2.new(3, 3),
		Cost = 250, Currency = "gold", Income = 0, Upgrade = 200, IsSupport = true,
	},
	["Balcony Railing"] = {
		Name = "ราวกั้นระเบียง", Category = "Structure", Footprint = Vector2.new(3, 1),
		Cost = 100, Currency = "gold", Income = 0, Upgrade = 80, IsSupport = false,
	},
	["Window AC Unit"] = {
		Name = "แอร์หน้าต่าง", Category = "Decor", Footprint = Vector2.new(1, 1),
		Cost = 80, Currency = "gold", Income = 1, Upgrade = 60, IsSupport = false,
	},
}

Config.Stars = {
	{ need = 1, mult = 1.0 },
	{ need = 4, mult = 1.15 },
	{ need = 8, mult = 1.3 },
	{ need = 14, mult = 1.6 },
	{ need = 20, mult = 2.0 },
}

return Config
