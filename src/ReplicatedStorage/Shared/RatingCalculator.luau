--!strict
-- ReplicatedStorage/Shared/RatingCalculator.luau
-- Pure deterministic 1-5 star delivery rating calculator based on integrity, delivery time, and temperature.

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

export type RatingResult = {
	stars: number, -- integer 1..5
	totalScore: number, -- 0..100 rounded to 1 decimal
	integrity: number, -- clamped 0..100
	elapsedSeconds: number, -- >= 0
	temperature: number, -- clamped TEMP_MIN..TEMP_START
	integrityScore: number,
	timeScore: number,
	tempScore: number,
}

local RatingCalculator = {}

function RatingCalculator.calculate(
	integrity: number,
	elapsedSeconds: number,
	temperature: number
): RatingResult
	local safeIntegrity = if integrity == integrity then math.clamp(integrity, GameConfig.INTEGRITY_MIN, GameConfig.INTEGRITY_START) else 0
	local safeElapsed = if elapsedSeconds == elapsedSeconds then math.max(0, elapsedSeconds) else GameConfig.MAX_DELIVERY_TIME_SEC
	local safeTemp = if temperature == temperature then math.clamp(temperature, GameConfig.TEMP_MIN, GameConfig.TEMP_START) else GameConfig.TEMP_MIN

	-- Sub-scores in [0, 100]
	local integrityScore = (safeIntegrity / GameConfig.INTEGRITY_START) * 100

	local timeRange = math.max(1, GameConfig.MAX_DELIVERY_TIME_SEC - GameConfig.TARGET_DELIVERY_TIME_SEC)
	local timeScore = 100
	if safeElapsed > GameConfig.TARGET_DELIVERY_TIME_SEC then
		timeScore = math.clamp(100 * (1 - (safeElapsed - GameConfig.TARGET_DELIVERY_TIME_SEC) / timeRange), 0, 100)
	end

	local tempRange = math.max(1, GameConfig.TEMP_OPTIMAL_C - GameConfig.TEMP_MIN)
	local tempScore = 100
	if safeTemp < GameConfig.TEMP_OPTIMAL_C then
		tempScore = math.clamp(100 * ((safeTemp - GameConfig.TEMP_MIN) / tempRange), 0, 100)
	end

	local w = GameConfig.RATING_WEIGHTS
	local rawTotal = integrityScore * w.Integrity + timeScore * w.Time + tempScore * w.Temperature
	local totalScore = math.floor(math.clamp(rawTotal, 0, 100) * 10 + 0.5) / 10

	local st = GameConfig.STAR_THRESHOLDS
	local stars = 1
	if totalScore >= st.Five then
		stars = 5
	elseif totalScore >= st.Four then
		stars = 4
	elseif totalScore >= st.Three then
		stars = 3
	elseif totalScore >= st.Two then
		stars = 2
	else
		stars = 1
	end

	return {
		stars = stars,
		totalScore = totalScore,
		integrity = math.floor(safeIntegrity * 10 + 0.5) / 10,
		elapsedSeconds = math.floor(safeElapsed * 10 + 0.5) / 10,
		temperature = math.floor(safeTemp * 10 + 0.5) / 10,
		integrityScore = math.floor(integrityScore * 10 + 0.5) / 10,
		timeScore = math.floor(timeScore * 10 + 0.5) / 10,
		tempScore = math.floor(tempScore * 10 + 0.5) / 10,
	}
end

return RatingCalculator
