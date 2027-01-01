--!strict
-- ReplicatedStorage/Shared/BikeCatalog.luau
-- 5 authentic Vietnamese motorbikes matching Pic/ turnarounds, each with its own engine stats,
-- handling profile, wheel radius, steering offset, and unique instrument dashboard layout.

export type DashType = "DREAM_ANALOG" | "WAVE_ANALOG" | "VISION_HYBRID" | "VARIO_DIGITAL" | "SH_LUXURY"

export type BikeSpec = {
	id: string,
	name: string,
	shortName: string,
	templateName: string,
	engineLabel: string,
	dashType: DashType,
	maxSpeed: number, -- studs/s forward top speed
	accel: number, -- studs/s^2 launch accel
	brakeDecel: number, -- studs/s^2 normal brake force
	handbrakeDecel: number, -- studs/s^2 Space brake force
	lateralGrip: number, -- tire lateral grip
	driftGrip: number, -- grip during Space+Steer drift
	boostSpeedMult: number, -- Shift turbo top speed mult
	boostAccelMult: number, -- Shift turbo accel mult
	sloshScale: number, -- suspension smoothness (lower = calmer Pho!)
	maxLeanDeg: number,
	maxDisplayKmh: number, -- gauge max dial / redline scale
	speedToKmh: number, -- studs/s -> km/h visual conversion
	isSemiAuto: boolean, -- true = N-1-2-3-4 gear indicator; false = CVT scooter
	wheelRadius: number, -- studs
	frontWheelSteers: boolean, -- false when mesh handlebar already includes front fork (Dream!)
	handlebarSteerPivotOffset: Vector3, -- local offset from Handlebar center to steering head pivot
	dashOffsetFromHandlebar: CFrame, -- dashboard mount offset relative to Handlebar MeshPart center
	dashSize: Vector3, -- physical housing size (x, y, z)
	badgeColor: Color3,
}

local BikeCatalog = {}

BikeCatalog.ORDER = { "DREAM", "WAVE", "VISION", "VARIO", "SH" }

BikeCatalog.BIKES = {
	DREAM = {
		id = "DREAM",
		name = "Honda Dream II Nâu",
		shortName = "Dream 100",
		templateName = "XeDreamNau_Replica",
		engineLabel = "100cc • Bền bỉ, dễ cân phở",
		dashType = "DREAM_ANALOG",
		maxSpeed = 46,
		accel = 36,
		brakeDecel = 68,
		handbrakeDecel = 112,
		lateralGrip = 9.2,
		driftGrip = 2.2,
		boostSpeedMult = 1.38,
		boostAccelMult = 1.48,
		sloshScale = 0.96,
		maxLeanDeg = 22,
		maxDisplayKmh = 140,
		speedToKmh = 1.45,
		isSemiAuto = true,
		wheelRadius = 0.99,
		frontWheelSteers = true,
		handlebarSteerPivotOffset = Vector3.new(0, 0.25, 0.44),
		dashOffsetFromHandlebar = CFrame.new(0, 1.48, 0.22) * CFrame.Angles(math.rad(-32), 0, 0),
		dashSize = Vector3.new(0.84, 0.44, 0.10),
		badgeColor = Color3.fromRGB(168, 92, 68),
	},
	WAVE = {
		id = "WAVE",
		name = "Honda Wave Alpha Đỏ",
		shortName = "Wave 110",
		templateName = "XeWaveDo_Replica",
		engineLabel = "110cc • Bốc, cân bằng toàn diện",
		dashType = "WAVE_ANALOG",
		maxSpeed = 54,
		accel = 45,
		brakeDecel = 72,
		handbrakeDecel = 118,
		lateralGrip = 9.8,
		driftGrip = 2.0,
		boostSpeedMult = 1.44,
		boostAccelMult = 1.56,
		sloshScale = 0.98,
		maxLeanDeg = 25,
		maxDisplayKmh = 160,
		speedToKmh = 1.45,
		isSemiAuto = true,
		wheelRadius = 1.01,
		frontWheelSteers = true,
		handlebarSteerPivotOffset = Vector3.new(0, -0.1, 0.18),
		dashOffsetFromHandlebar = CFrame.new(0, 0.26, 0.26) * CFrame.Angles(math.rad(-30), 0, 0),
		dashSize = Vector3.new(0.86, 0.44, 0.10),
		badgeColor = Color3.fromRGB(239, 68, 68),
	},
	VISION = {
		id = "VISION",
		name = "Honda Vision Trắng",
		shortName = "Vision 110",
		templateName = "XeVisionTrang_Replica",
		engineLabel = "110cc eSP • Êm ái, dễ cua",
		dashType = "VISION_HYBRID",
		maxSpeed = 58,
		accel = 48,
		brakeDecel = 78,
		handbrakeDecel = 122,
		lateralGrip = 11.0,
		driftGrip = 2.1,
		boostSpeedMult = 1.46,
		boostAccelMult = 1.60,
		sloshScale = 0.86,
		maxLeanDeg = 24,
		maxDisplayKmh = 140,
		speedToKmh = 1.45,
		isSemiAuto = false,
		wheelRadius = 0.96,
		frontWheelSteers = true,
		handlebarSteerPivotOffset = Vector3.new(0, -0.1, 0.18),
		dashOffsetFromHandlebar = CFrame.new(0, 0.30, 0.26) * CFrame.Angles(math.rad(-28), 0, 0),
		dashSize = Vector3.new(0.86, 0.46, 0.10),
		badgeColor = Color3.fromRGB(226, 232, 240),
	},
	VARIO = {
		id = "VARIO",
		name = "Honda Vario Đen Nhám",
		shortName = "Vario 150",
		templateName = "XeVarioDen_Replica",
		engineLabel = "150cc eSP+ • Cực bốc, chuyên Drift",
		dashType = "VARIO_DIGITAL",
		maxSpeed = 68,
		accel = 60,
		brakeDecel = 84,
		handbrakeDecel = 128,
		lateralGrip = 10.2,
		driftGrip = 1.75,
		boostSpeedMult = 1.56,
		boostAccelMult = 1.75,
		sloshScale = 1.08,
		maxLeanDeg = 29,
		maxDisplayKmh = 160,
		speedToKmh = 1.45,
		isSemiAuto = false,
		wheelRadius = 0.93,
		frontWheelSteers = true,
		handlebarSteerPivotOffset = Vector3.new(0, -0.1, 0.18),
		dashOffsetFromHandlebar = CFrame.new(0, 0.32, 0.26) * CFrame.Angles(math.rad(-28), 0, 0),
		dashSize = Vector3.new(0.88, 0.46, 0.10),
		badgeColor = Color3.fromRGB(56, 189, 248),
	},
	SH = {
		id = "SH",
		name = "Honda SH Trắng",
		shortName = "SH 160i",
		templateName = "XeSHTrang_Replica",
		engineLabel = "160i ABS • Nhanh nhất, siêu đầm",
		dashType = "SH_LUXURY",
		maxSpeed = 74,
		accel = 56,
		brakeDecel = 94,
		handbrakeDecel = 136,
		lateralGrip = 11.8,
		driftGrip = 2.1,
		boostSpeedMult = 1.58,
		boostAccelMult = 1.70,
		sloshScale = 0.80,
		maxLeanDeg = 26,
		maxDisplayKmh = 180,
		speedToKmh = 1.45,
		isSemiAuto = false,
		wheelRadius = 1.04,
		frontWheelSteers = true,
		handlebarSteerPivotOffset = Vector3.new(0, -0.1, 0.20),
		dashOffsetFromHandlebar = CFrame.new(0, 0.32, 0.29) * CFrame.Angles(math.rad(-28), 0, 0),
		dashSize = Vector3.new(0.92, 0.48, 0.10),
		badgeColor = Color3.fromRGB(250, 204, 21),
	},
} :: { [string]: BikeSpec }

function BikeCatalog.get(id: string?): BikeSpec
	if id and BikeCatalog.BIKES[id] then
		return BikeCatalog.BIKES[id]
	end
	return BikeCatalog.BIKES.DREAM
end

function BikeCatalog.nextId(cur: string?): string
	for i, id in ipairs(BikeCatalog.ORDER) do
		if id == cur then
			return BikeCatalog.ORDER[(i % #BikeCatalog.ORDER) + 1]
		end
	end
	return BikeCatalog.ORDER[1]
end

return BikeCatalog
