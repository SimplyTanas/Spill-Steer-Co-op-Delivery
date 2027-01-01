--!strict
-- ReplicatedStorage/Shared/DishCatalog.luau
-- Defines 5 delivery dishes with distinct physics fragility, slosh/sway dynamics,
-- cooling rates, difficulty tiers, and reward multipliers.

export type DishId = "PHO" | "BOBA" | "PIZZA" | "CAKE" | "HOTPOT"

export type DishSpec = {
	id: DishId,
	name: string,
	shortName: string,
	difficultyStars: number, -- 1..5
	difficultyLabel: string,
	badgeColor: Color3,
	rewardMultiplier: number,
	-- Physics parameters (override PhoPhysics defaults cleanly)
	sloshNaturalFreq: number, -- rad/s
	sloshDampingRatio: number, -- lower = wobblier
	sloshGravityEff: number, -- lower = more sensitive to acceleration/turns
	traySpringStiffness: number, -- passenger hand stability
	passengerCounterForce: number,
	spillThreshold: number, -- wave radius R where damage/drop starts (0..1)
	spillRatePerSec: number, -- base integrity %/s lost
	maxSpillRatePerSec: number, -- max integrity %/s lost
	bumpScale: number, -- vertical speed-bump sensitivity multiplier
	windSwayGain: number, -- extra oscillation when bike speed > 22 studs/s (Pizza!)
	tempCoolRatePerSec: number, -- degrees C lost per sec
	tempOptimalC: number, -- >= yields 100% temp score
	isScalding: boolean, -- Hotpot causes brief jolt on active spill!
	isDiscreteUnits: boolean, -- Boba (8 cups) / Cake (4 tiers) / Pizza (6 boxes)
	unitCount: number,
	brothColorHot: Color3,
	brothColorCold: Color3,
	hasSteam: boolean,
}

local DishCatalog = {}

DishCatalog.ORDER = { "PHO", "BOBA", "PIZZA", "CAKE", "HOTPOT" } :: { DishId }

DishCatalog.DISHES = {
	PHO = {
		id = "PHO",
		name = "Tô Phở Nóng",
		shortName = "Phở",
		difficultyStars = 1,
		difficultyLabel = "Dễ",
		badgeColor = Color3.fromRGB(234, 179, 8),
		rewardMultiplier = 1.0,
		sloshNaturalFreq = 4.6,
		sloshDampingRatio = 0.36,
		sloshGravityEff = 54.0,
		traySpringStiffness = 6.5,
		passengerCounterForce = 10.5,
		spillThreshold = 0.75,
		spillRatePerSec = 18.0,
		maxSpillRatePerSec = 36.0,
		bumpScale = 1.0,
		windSwayGain = 0.0,
		tempCoolRatePerSec = 0.5,
		tempOptimalC = 90,
		isScalding = false,
		isDiscreteUnits = false,
		unitCount = 1,
		brothColorHot = Color3.fromRGB(232, 168, 52),
		brothColorCold = Color3.fromRGB(168, 128, 72),
		hasSteam = true,
	},
	BOBA = {
		id = "BOBA",
		name = "Khay Trà Sữa 8 Ly",
		shortName = "Trà Sữa",
		difficultyStars = 2,
		difficultyLabel = "Vừa",
		badgeColor = Color3.fromRGB(244, 114, 182),
		rewardMultiplier = 1.25,
		sloshNaturalFreq = 5.4,
		sloshDampingRatio = 0.24, -- slippery cups keep sliding!
		sloshGravityEff = 46.0,
		traySpringStiffness = 6.2,
		passengerCounterForce = 11.2,
		spillThreshold = 0.70,
		spillRatePerSec = 20.0,
		maxSpillRatePerSec = 42.0,
		bumpScale = 1.15,
		windSwayGain = 0.05,
		tempCoolRatePerSec = 0.15, -- cold drink stays chill longer
		tempOptimalC = 82,
		isScalding = false,
		isDiscreteUnits = true,
		unitCount = 8,
		brothColorHot = Color3.fromRGB(198, 146, 98),
		brothColorCold = Color3.fromRGB(172, 128, 86),
		hasSteam = false,
	},
	PIZZA = {
		id = "PIZZA",
		name = "Chồng 6 Hộp Pizza",
		shortName = "Pizza",
		difficultyStars = 3,
		difficultyLabel = "Khó",
		badgeColor = Color3.fromRGB(249, 115, 22),
		rewardMultiplier = 1.5,
		sloshNaturalFreq = 3.8, -- slower heavy whip sway
		sloshDampingRatio = 0.26,
		sloshGravityEff = 42.0,
		traySpringStiffness = 5.6,
		passengerCounterForce = 10.2,
		spillThreshold = 0.66,
		spillRatePerSec = 22.0,
		maxSpillRatePerSec = 44.0,
		bumpScale = 1.2,
		windSwayGain = 0.85, -- strong wind sway at high speed!
		tempCoolRatePerSec = 0.65,
		tempOptimalC = 88,
		isScalding = false,
		isDiscreteUnits = true,
		unitCount = 6,
		brothColorHot = Color3.fromRGB(224, 178, 118),
		brothColorCold = Color3.fromRGB(192, 152, 102),
		hasSteam = true,
	},
	CAKE = {
		id = "CAKE",
		name = "Tháp Bánh Kem 4 Tầng",
		shortName = "Bánh Kem",
		difficultyStars = 4,
		difficultyLabel = "Rất Khó",
		badgeColor = Color3.fromRGB(236, 72, 153),
		rewardMultiplier = 1.75,
		sloshNaturalFreq = 3.5, -- tall top-heavy inverted pendulum
		sloshDampingRatio = 0.22,
		sloshGravityEff = 37.0,
		traySpringStiffness = 5.0,
		passengerCounterForce = 9.8,
		spillThreshold = 0.60,
		spillRatePerSec = 25.0,
		maxSpillRatePerSec = 50.0,
		bumpScale = 1.48, -- speed bumps wreck tall cake tiers!
		windSwayGain = 0.35,
		tempCoolRatePerSec = 0.20,
		tempOptimalC = 80,
		isScalding = false,
		isDiscreteUnits = true,
		unitCount = 4,
		brothColorHot = Color3.fromRGB(255, 198, 218),
		brothColorCold = Color3.fromRGB(232, 178, 198),
		hasSteam = false,
	},
	HOTPOT = {
		id = "HOTPOT",
		name = "Nồi Lẩu Đang Sôi VIP",
		shortName = "Lẩu VIP",
		difficultyStars = 5,
		difficultyLabel = "Ác Mộng",
		badgeColor = Color3.fromRGB(239, 68, 68),
		rewardMultiplier = 2.0,
		sloshNaturalFreq = 5.0,
		sloshDampingRatio = 0.20, -- violent boiling chili oil slosh!
		sloshGravityEff = 33.0,
		traySpringStiffness = 4.6,
		passengerCounterForce = 9.5,
		spillThreshold = 0.54,
		spillRatePerSec = 28.0,
		maxSpillRatePerSec = 56.0,
		bumpScale = 1.35,
		windSwayGain = 0.15,
		tempCoolRatePerSec = 0.85, -- cools fast if delayed!
		tempOptimalC = 92,
		isScalding = true, -- spilling jolts passenger hand!
		isDiscreteUnits = false,
		unitCount = 1,
		brothColorHot = Color3.fromRGB(220, 56, 32),
		brothColorCold = Color3.fromRGB(148, 52, 38),
		hasSteam = true,
	},
} :: { [DishId]: DishSpec }

function DishCatalog.get(dishId: string?): DishSpec
	if dishId and DishCatalog.DISHES[dishId :: DishId] then
		return DishCatalog.DISHES[dishId :: DishId]
	end
	return DishCatalog.DISHES.PHO
end

function DishCatalog.nextId(currentId: string?): DishId
	local idx = 1
	for i, id in ipairs(DishCatalog.ORDER) do
		if id == currentId then
			idx = i
			break
		end
	end
	local nextIdx = (idx % #DishCatalog.ORDER) + 1
	return DishCatalog.ORDER[nextIdx]
end

return DishCatalog
