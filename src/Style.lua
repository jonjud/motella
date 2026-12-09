local Style = {}

Style.GridUnit = 4
Style.FloorHeight = 12
Style.MaxFloors = 3
Style.PlotCells = 24 -- Legacy setting; currently not referenced by the runtime scripts.

Style.Palette = {
	WallCream = Color3.fromRGB(240, 230, 205),
	WallCreamDark = Color3.fromRGB(215, 202, 175),
	Turquoise = Color3.fromRGB(64, 200, 190),
	TurquoiseDark = Color3.fromRGB(42, 150, 145),
	Coral = Color3.fromRGB(255, 106, 90),
	CoralDark = Color3.fromRGB(200, 80, 68),
	RoofDark = Color3.fromRGB(55, 55, 60),
	RoofEdge = Color3.fromRGB(40, 40, 44),
	NeonPink = Color3.fromRGB(255, 90, 190),
	NeonCyan = Color3.fromRGB(90, 220, 255),
	DoorWood = Color3.fromRGB(96, 60, 36),
	TrimWhite = Color3.fromRGB(250, 248, 240),
	Glass = Color3.fromRGB(170, 215, 240),
	Asphalt = Color3.fromRGB(45, 45, 48),
	Concrete = Color3.fromRGB(170, 170, 165),
	MetalDark = Color3.fromRGB(70, 70, 78),
	Grass = Color3.fromRGB(120, 175, 110),
	PoolWater = Color3.fromRGB(80, 190, 220),
	PoolTile = Color3.fromRGB(235, 235, 230),
}

return Style
