--!strict
-- ReplicatedStorage/Tests/CoreTests.luau
-- Unit tests for Shared modules (GameConfig, NetContract, PhoPhysics, RatingCalculator).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local PhoPhysics = require(Shared:WaitForChild("PhoPhysics"))
local RatingCalculator = require(Shared:WaitForChild("RatingCalculator"))

local CoreTests = {}

local function runTest(name: string, fn: () -> ()): (boolean, string?)
	local ok, err = pcall(fn)
	if ok then
		return true, nil
	end
	return false, name .. ": " .. tostring(err)
end

function CoreTests.RunAll(): { passed: number, failed: number, failures: { string } }
	local tests: { { name: string, fn: () -> () } } = {
		{
			name = "CalloutDefinitionsExact",
			fn = function()
				assert(GameConfig.CALLOUTS.LEFT.text == "Rẽ trái!", "LEFT callout mismatch")
				assert(GameConfig.CALLOUTS.RIGHT.text == "Rẽ phải!", "RIGHT callout mismatch")
				assert(GameConfig.CALLOUTS.SLOW.text == "Đi chậm lại!", "SLOW callout mismatch")
				assert(GameConfig.CALLOUTS.SPILL.text == "Sắp đổ rồi!", "SPILL callout mismatch")
				assert(#GameConfig.CALLOUT_ORDER == 4, "Expected 4 callouts")
			end,
		},
		{
			name = "PhoPhysics_NoDisturbanceRemainsStable",
			fn = function()
				local s = PhoPhysics.newState()
				for _ = 1, 60 do
					s = PhoPhysics.step(s, {
						dt = 1 / 60,
						inTransit = false,
						passengerInput = 0,
						phoneOpen = false,
					}).state
				end
				assert(math.abs(s.tilt) < 0.01, "Expected neutral tilt")
				assert(s.integrity == 100, "Expected 100% integrity")
				assert(s.temperature == 100, "Expected 100C when not in transit")
			end,
		},
		{
			name = "PhoPhysics_DisturbanceSpillsWhenUncompensated",
			fn = function()
				local s = PhoPhysics.newState()
				local maxTilt = 0
				for i = 1, 90 do
					local res = PhoPhysics.step(s, {
						dt = 1 / 60,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = false,
						disturbanceImpulse = if i % 15 == 1 then 4.5 else 0,
						disturbanceReason = "SpeedBump",
					})
					s = res.state
					maxTilt = math.max(maxTilt, math.abs(s.tilt))
				end
				assert(maxTilt >= GameConfig.SPILL_THRESHOLD, "Expected tilt >= spill threshold, got " .. maxTilt)
				assert(s.integrity < 100, "Expected integrity drop from spilling, got " .. s.integrity)
				assert(s.lastReason == "SpeedBump", "Expected lastReason SpeedBump")
			end,
		},
		{
			name = "PhoPhysics_CounterInertiaReducesTilt",
			fn = function()
				local sUncomp = PhoPhysics.newState()
				local sComp = PhoPhysics.newState()
				for i = 1, 45 do
					local imp = if i == 1 then 6.0 else 0
					sUncomp = PhoPhysics.step(sUncomp, {
						dt = 1 / 60,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = false,
						disturbanceImpulse = imp,
						disturbanceReason = "HardBrake",
					}).state
					sComp = PhoPhysics.step(sComp, {
						dt = 1 / 60,
						inTransit = true,
						passengerInput = -1,
						phoneOpen = false,
						disturbanceImpulse = imp,
						disturbanceReason = "HardBrake",
					}).state
				end
				assert(sComp.tilt < sUncomp.tilt, "Counter-inertia should reduce tilt")
			end,
		},
		{
			name = "PhoPhysics_PhoneOpenIncreasesInstability",
			fn = function()
				local sClosed = PhoPhysics.newState()
				local sOpen = PhoPhysics.newState()
				for i = 1, 90 do
					local imp = if i == 1 then 3.2 else 0
					sClosed = PhoPhysics.step(sClosed, {
						dt = 1 / 60,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = false,
						disturbanceImpulse = imp,
						disturbanceReason = "SharpTurn",
					}).state
					sOpen = PhoPhysics.step(sOpen, {
						dt = 1 / 60,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = true,
						disturbanceImpulse = imp,
						disturbanceReason = "SharpTurn",
					}).state
				end
				assert(math.abs(sOpen.tilt) > math.abs(sClosed.tilt) or sOpen.integrity < sClosed.integrity,
					"PhoneOpen must measurably worsen tilt or integrity")
			end,
		},
		{
			name = "PhoPhysics_TemperatureCoolsMonotonicallyAndClamps",
			fn = function()
				local s = PhoPhysics.newState()
				local prevT = s.temperature
				for _ = 1, 200 do
					s = PhoPhysics.step(s, {
						dt = 0.1,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = false,
					}).state
					assert(s.temperature <= prevT, "Temp must not rise during cooling")
					prevT = s.temperature
				end
				assert(s.temperature < 100, "Temp must cool below 100")
				for _ = 1, 2000 do
					s = PhoPhysics.step(s, {
						dt = 0.1,
						inTransit = true,
						passengerInput = 0,
						phoneOpen = false,
					}).state
				end
				assert(s.temperature == GameConfig.TEMP_MIN, "Temp must clamp at TEMP_MIN")
			end,
		},
		{
			name = "PhoPhysics_ClampsInvalidInputs",
			fn = function()
				assert(PhoPhysics.clampInput(999) == 1, "Upper clamp failed")
				assert(PhoPhysics.clampInput(-999) == -1, "Lower clamp failed")
				assert(PhoPhysics.clampInput(0 / 0) == 0, "NaN clamp failed")
			end,
		},
		{
			name = "RatingCalculator_StarBandsAndBounds",
			fn = function()
				local r5 = RatingCalculator.calculate(100, 30, 96)
				assert(r5.stars == 5, "Expected 5 stars, got " .. r5.stars)
				assert(r5.totalScore >= 95, "Expected high score")

				local rMid = RatingCalculator.calculate(60, 80, 68)
				assert(rMid.stars >= 2 and rMid.stars <= 4, "Expected mid stars, got " .. rMid.stars)

				local r1 = RatingCalculator.calculate(0, 200, 40)
				assert(r1.stars == 1, "Expected 1 star, got " .. r1.stars)
				assert(r1.totalScore == 0, "Expected 0 score, got " .. r1.totalScore)
			end,
		},
		{
			name = "NetContract_RemoteSpecsDefined",
			fn = function()
				assert(#NetContract.RemoteSpecs == 8, "Expected 8 remotes")
				assert(NetContract.OrderPhase.Idle == "Idle", "Idle enum mismatch")
				assert(NetContract.OrderPhase.InTransit == "InTransit", "InTransit enum mismatch")
				assert(NetContract.OrderPhase.Delivered == "Delivered", "Delivered enum mismatch")
			end,
		},
	}

	local passed = 0
	local failed = 0
	local failures: { string } = {}

	for _, t in ipairs(tests) do
		local ok, err = runTest(t.name, t.fn)
		if ok then
			passed += 1
		else
			failed += 1
			table.insert(failures, err :: string)
		end
	end

	return {
		passed = passed,
		failed = failed,
		failures = failures,
	}
end

return CoreTests
