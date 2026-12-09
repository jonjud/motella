--!strict
-- MotelAtmosphere: applies the dusk atmosphere and neon glow to signs and windows.

local Lighting = game:GetService("Lighting")

Lighting.ClockTime = 19
Lighting.Brightness = 1.5
Lighting.Ambient = Color3.fromRGB(70, 50, 90)
Lighting.OutdoorAmbient = Color3.fromRGB(90, 70, 110)

local atmosphere = Lighting:FindFirstChild("Atmosphere")
if atmosphere and atmosphere:IsA("Atmosphere") then
	atmosphere.Color = Color3.fromRGB(199, 140, 95)
	atmosphere.Decay = Color3.fromRGB(106, 70, 130)
	atmosphere.Density = 0.35
	atmosphere.Haze = 1.8
	atmosphere.Glare = 0.3
end

local bloom = Lighting:FindFirstChild("Bloom")
if bloom and bloom:IsA("BloomEffect") then
	bloom.Enabled = true
	bloom.Intensity = 1.2
	bloom.Size = 32
	bloom.Threshold = 1.5
end

local colorCorrection = Lighting:FindFirstChild("ColorCorrection")
if colorCorrection and colorCorrection:IsA("ColorCorrectionEffect") then
	colorCorrection.Enabled = true
	colorCorrection.Saturation = 0.15
	colorCorrection.Contrast = 0.12
	colorCorrection.TintColor = Color3.fromRGB(255, 220, 235)
end

local SIGN_COLOR = Color3.fromRGB(255, 120, 180)
local WINDOW_COLOR = Color3.fromRGB(255, 200, 130)
local SIGN_KEYWORDS = { "sign", "neon" }
local WINDOW_KEYWORDS = { "window", "win", "room" }

local function matchesKeywords(name: string, keywords: {string}): boolean
	local lower = string.lower(name)
	for _, keyword in keywords do
		if string.find(lower, keyword, 1, true) then
			return true
		end
	end
	return false
end

local function isSignPart(part: BasePart): boolean
	return matchesKeywords(part.Name, SIGN_KEYWORDS)
end

local function isWindowPart(part: BasePart): boolean
	return matchesKeywords(part.Name, WINDOW_KEYWORDS)
end

local glowApplied = {} :: { [BasePart]: boolean }

local function applyGlow(part: BasePart)
	if glowApplied[part] then return end
	glowApplied[part] = true

	if isSignPart(part) then
		part.Material = Enum.Material.Neon
		if part.Color ~= SIGN_COLOR and part.Transparency >= 0.5 then
			part.Color = SIGN_COLOR
		end
	elseif isWindowPart(part) then
		part.Material = Enum.Material.Neon
		part.Color = WINDOW_COLOR
		part.Transparency = 0.35
	else
		glowApplied[part] = nil
		return
	end

	if not part:FindFirstChildOfClass("PointLight") then
		local light = Instance.new("PointLight")
		light.Name = "GlowLight"
		light.Color = part.Color
		light.Brightness = 1.5
		light.Range = 12
		light.Shadows = false
		light.Parent = part
	end
end

local function scanPart(instance: Instance)
	if instance:IsA("BasePart") then
		applyGlow(instance)
	end
end

for _, descendant in workspace:GetDescendants() do
	scanPart(descendant)
end

workspace.DescendantAdded:Connect(scanPart)

print("[MotelAtmosphere] Neon sign and window glow active.")
