--!strict
-- StarterPlayerScripts/GraphicsController.client.luau
-- Applies live Graphics Quality & Time-of-Day lighting presets driven by LocalPlayer attributes:
--   * GraphicsQuality: "Thấp" | "Trung bình" | "Cao" | "Rất cao"
--   * TimeOfDayPreset: "Chiều vàng" | "Ban ngày" | "Buổi tối"

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Terrain = workspace.Terrain

local localPlayer = Players.LocalPlayer

if localPlayer:GetAttribute("GraphicsQuality") == nil then
	localPlayer:SetAttribute("GraphicsQuality", "Cao")
end
if localPlayer:GetAttribute("TimeOfDayPreset") == nil then
	localPlayer:SetAttribute("TimeOfDayPreset", "Chiều vàng")
end

type TimeConfig = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	shiftTop: Color3,
	shiftBot: Color3,
	atmoColor: Color3,
	atmoDecay: Color3,
	atmoGlare: number,
	atmoHaze: number,
	gradeContrast: number,
	gradeSat: number,
	gradeTint: Color3,
	lanternBright: number,
	headlightBright: number,
	skyStars: number,
	cloudColor: Color3,
}

local TIME_PRESETS: { [string]: TimeConfig } = {
	["Chiều vàng"] = {
		clockTime = 16.55,
		brightness = 2.15,
		exposure = 0.0,
		ambient = Color3.fromRGB(72, 78, 96),
		outdoorAmbient = Color3.fromRGB(116, 122, 138),
		shiftTop = Color3.fromRGB(255, 238, 212),
		shiftBot = Color3.fromRGB(64, 70, 84),
		atmoColor = Color3.fromRGB(236, 222, 206),
		atmoDecay = Color3.fromRGB(184, 154, 136),
		atmoGlare = 0.25,
		atmoHaze = 1.0,
		gradeContrast = 0.08,
		gradeSat = 0.04,
		gradeTint = Color3.fromRGB(255, 250, 242),
		lanternBright = 1.15,
		headlightBright = 1.8,
		skyStars = 0,
		cloudColor = Color3.fromRGB(255, 242, 228),
	},
	["Ban ngày"] = {
		clockTime = 12.2,
		brightness = 2.45,
		exposure = -0.04,
		ambient = Color3.fromRGB(92, 102, 118),
		outdoorAmbient = Color3.fromRGB(136, 144, 158),
		shiftTop = Color3.fromRGB(244, 248, 255),
		shiftBot = Color3.fromRGB(82, 92, 104),
		atmoColor = Color3.fromRGB(202, 224, 248),
		atmoDecay = Color3.fromRGB(138, 178, 224),
		atmoGlare = 0.14,
		atmoHaze = 0.7,
		gradeContrast = 0.05,
		gradeSat = 0.02,
		gradeTint = Color3.fromRGB(255, 255, 255),
		lanternBright = 0.25,
		headlightBright = 0.8,
		skyStars = 0,
		cloudColor = Color3.fromRGB(252, 252, 255),
	},
	["Buổi tối"] = {
		clockTime = 20.4,
		brightness = 0.85,
		exposure = 0.14,
		ambient = Color3.fromRGB(26, 30, 50),
		outdoorAmbient = Color3.fromRGB(46, 52, 78),
		shiftTop = Color3.fromRGB(84, 106, 168),
		shiftBot = Color3.fromRGB(28, 24, 34),
		atmoColor = Color3.fromRGB(42, 48, 76),
		atmoDecay = Color3.fromRGB(24, 26, 44),
		atmoGlare = 0.08,
		atmoHaze = 1.4,
		gradeContrast = 0.14,
		gradeSat = 0.08,
		gradeTint = Color3.fromRGB(232, 238, 255),
		lanternBright = 2.65,
		headlightBright = 4.5,
		skyStars = 1200,
		cloudColor = Color3.fromRGB(92, 98, 128),
	},
}

type QualityConfig = {
	globalShadows: boolean,
	shadowSoftness: number,
	envDiffuse: number,
	envSpecular: number,
	atmoDensityScale: number,
	bloomEnabled: boolean,
	bloomIntensity: number,
	bloomSize: number,
	bloomThreshold: number,
	raysEnabled: boolean,
	raysIntensity: number,
	raysSpread: number,
	dofEnabled: boolean,
	dofNear: number,
	dofFar: number,
	cloudsEnabled: boolean,
	cloudCover: number,
	cloudDensity: number,
	lanternsEnabled: boolean,
	lanternShadows: boolean,
}

local QUALITY_PRESETS: { [string]: QualityConfig } = {
	["Thấp"] = {
		globalShadows = false,
		shadowSoftness = 0.5,
		envDiffuse = 0.0,
		envSpecular = 0.0,
		atmoDensityScale = 0.35,
		bloomEnabled = false,
		bloomIntensity = 0,
		bloomSize = 12,
		bloomThreshold = 2.0,
		raysEnabled = false,
		raysIntensity = 0,
		raysSpread = 0.4,
		dofEnabled = false,
		dofNear = 0,
		dofFar = 0,
		cloudsEnabled = false,
		cloudCover = 0.3,
		cloudDensity = 0.3,
		lanternsEnabled = false,
		lanternShadows = false,
	},
	["Trung bình"] = {
		globalShadows = true,
		shadowSoftness = 0.4,
		envDiffuse = 0.45,
		envSpecular = 0.45,
		atmoDensityScale = 0.75,
		bloomEnabled = true,
		bloomIntensity = 0.18,
		bloomSize = 18,
		bloomThreshold = 1.6,
		raysEnabled = false,
		raysIntensity = 0,
		raysSpread = 0.5,
		dofEnabled = false,
		dofNear = 0,
		dofFar = 0,
		cloudsEnabled = false,
		cloudCover = 0.38,
		cloudDensity = 0.45,
		lanternsEnabled = true,
		lanternShadows = false,
	},
	["Cao"] = {
		globalShadows = true,
		shadowSoftness = 0.30,
		envDiffuse = 0.9,
		envSpecular = 1.0,
		atmoDensityScale = 1.0,
		bloomEnabled = true,
		bloomIntensity = 0.28,
		bloomSize = 24,
		bloomThreshold = 1.45,
		raysEnabled = true,
		raysIntensity = 0.10,
		raysSpread = 0.55,
		dofEnabled = true,
		dofNear = 0.04,
		dofFar = 0.10,
		cloudsEnabled = true,
		cloudCover = 0.42,
		cloudDensity = 0.58,
		lanternsEnabled = true,
		lanternShadows = true,
	},
	["Rất cao"] = {
		globalShadows = true,
		shadowSoftness = 0.18,
		envDiffuse = 1.0,
		envSpecular = 1.0,
		atmoDensityScale = 1.25,
		bloomEnabled = true,
		bloomIntensity = 0.42,
		bloomSize = 36,
		bloomThreshold = 1.25,
		raysEnabled = true,
		raysIntensity = 0.18,
		raysSpread = 0.72,
		dofEnabled = true,
		dofNear = 0.06,
		dofFar = 0.18,
		cloudsEnabled = true,
		cloudCover = 0.52,
		cloudDensity = 0.72,
		lanternsEnabled = true,
		lanternShadows = true,
	},
}

local function applySettings()
	local qName = tostring(localPlayer:GetAttribute("GraphicsQuality") or "Cao")
	local tName = tostring(localPlayer:GetAttribute("TimeOfDayPreset") or "Chiều vàng")
	local q = QUALITY_PRESETS[qName] or QUALITY_PRESETS["Cao"]
	local t = TIME_PRESETS[tName] or TIME_PRESETS["Chiều vàng"]

	Lighting.ClockTime = t.clockTime
	Lighting.Brightness = t.brightness
	Lighting.ExposureCompensation = t.exposure
	Lighting.GlobalShadows = q.globalShadows
	Lighting.ShadowSoftness = q.shadowSoftness
	Lighting.Ambient = t.ambient
	Lighting.OutdoorAmbient = t.outdoorAmbient
	Lighting.ColorShift_Top = t.shiftTop
	Lighting.ColorShift_Bottom = t.shiftBot
	Lighting.EnvironmentDiffuseScale = q.envDiffuse
	Lighting.EnvironmentSpecularScale = q.envSpecular

	local sky = Lighting:FindFirstChild("RealisticSunsetSky") or Lighting:FindFirstChildOfClass("Sky")
	if sky and sky:IsA("Sky") then
		sky.StarCount = t.skyStars
	end

	local atmo = Lighting:FindFirstChild("GoldenAtmosphere") or Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo and atmo:IsA("Atmosphere") then
		atmo.Density = math.clamp(0.22 * q.atmoDensityScale, 0.04, 0.45)
		atmo.Color = t.atmoColor
		atmo.Decay = t.atmoDecay
		atmo.Glare = t.atmoGlare
		atmo.Haze = t.atmoHaze
	end

	local cc = Lighting:FindFirstChild("CinematicGrade") or Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc and cc:IsA("ColorCorrectionEffect") then
		cc.Enabled = qName ~= "Thấp"
		cc.Contrast = t.gradeContrast
		cc.Saturation = t.gradeSat
		cc.TintColor = t.gradeTint
	end

	local bloom = Lighting:FindFirstChild("Bloom") or Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom and bloom:IsA("BloomEffect") then
		bloom.Enabled = q.bloomEnabled
		bloom.Intensity = q.bloomIntensity
		bloom.Size = q.bloomSize
		bloom.Threshold = q.bloomThreshold
	end

	local rays = Lighting:FindFirstChild("GoldenSunRays") or Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays and rays:IsA("SunRaysEffect") then
		rays.Enabled = q.raysEnabled and (tName ~= "Buổi tối")
		rays.Intensity = q.raysIntensity
		rays.Spread = q.raysSpread
	end

	local dof = Lighting:FindFirstChild("CinematicDOF") or Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof and dof:IsA("DepthOfFieldEffect") then
		dof.Enabled = q.dofEnabled
		dof.NearIntensity = q.dofNear
		dof.FarIntensity = q.dofFar
	end

	local clouds = Terrain:FindFirstChild("VolumetricClouds") or Terrain:FindFirstChildOfClass("Clouds")
	if clouds and clouds:IsA("Clouds") then
		clouds.Enabled = q.cloudsEnabled
		clouds.Cover = q.cloudCover
		clouds.Density = q.cloudDensity
		clouds.Color = t.cloudColor
	end

	-- Update practical alley lanterns
	local tc = workspace:FindFirstChild("TestCourse")
	local props = tc and tc:FindFirstChild("AlleyLightingProps")
	if props then
		for _, d in ipairs(props:GetDescendants()) do
			if d:IsA("PointLight") then
				d.Enabled = q.lanternsEnabled
				d.Brightness = t.lanternBright
				d.Shadows = q.lanternShadows
			end
		end
	end

	-- Update bike headlight for Night visibility
	local bike = workspace:FindFirstChild("DeliveryBike")
	local hl = bike and bike:FindFirstChild("Headlight")
	local spot = hl and hl:FindFirstChildOfClass("SpotLight")
	if spot then
		spot.Brightness = t.headlightBright
		spot.Shadows = q.globalShadows
	end
end

localPlayer:GetAttributeChangedSignal("GraphicsQuality"):Connect(applySettings)
localPlayer:GetAttributeChangedSignal("TimeOfDayPreset"):Connect(applySettings)
applySettings()
