--!strict
-- ReplicatedStorage/Shared/PhoPhysics.luau
-- Pure, deterministic math for Pho bowl ("Tô Phở") tray tilt, counter-inertia,
-- Phone-open instability/drain penalty, broth slosh/spill, and temperature cooling.

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

export type TrayState = {
	tilt: number, -- [-1, 1]
	tiltVel: number, -- tilt units / sec
	integrity: number, -- [0, 100]
	temperature: number, -- [TEMP_MIN, TEMP_START] degrees C
	lastReason: string, -- "None" | "HardBrake" | "SharpTurn" | "SpeedBump" | "Collision"
}

export type StepInput = {
	dt: number,
	inTransit: boolean,
	passengerInput: number, -- [-1, 1]
	phoneOpen: boolean,
	disturbanceImpulse: number?, -- signed tilt velocity impulse
	disturbanceReason: string?,
}

export type StepResult = {
	state: TrayState,
	spilledThisStep: number,
	isSpilling: boolean,
	cooledThisStep: number,
}

local PhoPhysics = {}

function PhoPhysics.newState(): TrayState
	return {
		tilt = 0,
		tiltVel = 0,
		integrity = GameConfig.INTEGRITY_START,
		temperature = GameConfig.TEMP_START,
		lastReason = "None",
	}
end

function PhoPhysics.clampTilt(tilt: number): number
	return math.clamp(tilt, GameConfig.TRAY_TILT_MIN, GameConfig.TRAY_TILT_MAX)
end

function PhoPhysics.clampInput(inputAxis: number): number
	if inputAxis ~= inputAxis or inputAxis == math.huge or inputAxis == -math.huge then
		return 0
	end
	return math.clamp(inputAxis, -1, 1)
end

function PhoPhysics.computeSpillRate(tilt: number): number
	local absTilt = math.abs(tilt)
	if absTilt < GameConfig.SPILL_THRESHOLD then
		return 0
	end
	local denom = math.max(1e-4, GameConfig.TRAY_TILT_MAX - GameConfig.SPILL_THRESHOLD)
	local frac = math.clamp((absTilt - GameConfig.SPILL_THRESHOLD) / denom, 0, 1)
	return GameConfig.SPILL_RATE_PER_SEC + frac * (GameConfig.MAX_SPILL_RATE_PER_SEC - GameConfig.SPILL_RATE_PER_SEC)
end

function PhoPhysics.detectDisturbance(
	forwardAccel: number,
	speed: number,
	yawRate: number,
	verticalDelta: number,
	velocityDelta: number,
	prevSideSign: number
): (number, string)
	local thresh = GameConfig.DISTURBANCE_THRESHOLDS
	local gains = GameConfig.DISTURBANCE_GAINS

	local absVelDelta = math.abs(velocityDelta)
	local lateralAccel = speed * yawRate -- signed

	-- Priority: Collision > SpeedBump > HardBrake > SharpTurn
	if absVelDelta >= thresh.CollisionImpulse then
		local sign = if prevSideSign ~= 0 then prevSideSign else 1
		local scale = math.clamp(absVelDelta / thresh.CollisionImpulse, 1.0, 2.2)
		return sign * gains.Collision * scale, "Collision"
	end

	if math.abs(verticalDelta) >= thresh.SpeedBumpVerticalDelta then
		local sign = if prevSideSign ~= 0 then prevSideSign else 1
		local scale = math.clamp(math.abs(verticalDelta) / thresh.SpeedBumpVerticalDelta, 1.0, 1.8)
		return sign * gains.SpeedBump * scale, "SpeedBump"
	end

	if forwardAccel <= -thresh.HardBrakeDecel then
		local sign = if prevSideSign ~= 0 then prevSideSign else 1
		local scale = math.clamp((-forwardAccel) / thresh.HardBrakeDecel, 1.0, 1.8)
		return sign * gains.HardBrake * scale, "HardBrake"
	end

	if math.abs(lateralAccel) >= thresh.SharpTurnLateral then
		-- Centrifugal push opposes the yaw turn sign
		local sign = if lateralAccel >= 0 then -1 else 1
		local scale = math.clamp(math.abs(lateralAccel) / thresh.SharpTurnLateral, 1.0, 1.8)
		return sign * gains.SharpTurn * scale, "SharpTurn"
	end

	return 0, "None"
end

function PhoPhysics.step(prev: TrayState, input: StepInput): StepResult
	local dt = math.clamp(input.dt, 0, 0.1)
	if dt <= 0 then
		return {
			state = {
				tilt = prev.tilt,
				tiltVel = prev.tiltVel,
				integrity = prev.integrity,
				temperature = prev.temperature,
				lastReason = prev.lastReason,
			},
			spilledThisStep = 0,
			isSpilling = math.abs(prev.tilt) >= GameConfig.SPILL_THRESHOLD,
			cooledThisStep = 0,
		}
	end

	local tilt = prev.tilt
	local tiltVel = prev.tiltVel
	local integrity = prev.integrity
	local temperature = prev.temperature
	local lastReason = prev.lastReason

	local playerAxis = PhoPhysics.clampInput(input.passengerInput)
	local phoneOpen = input.phoneOpen == true

	-- Incoming disturbance impulse (amplified while Phone/Minimap is open)
	local impulse = input.disturbanceImpulse or 0
	if impulse ~= 0 and impulse == impulse then
		if phoneOpen then
			impulse *= GameConfig.PHONE_OPEN_DISTURBANCE_MULTIPLIER
		end
		tiltVel += impulse
		if input.disturbanceReason and input.disturbanceReason ~= "None" then
			lastReason = input.disturbanceReason
		end
	end

	-- Stabilizing spring-damper weakened while Phone is open
	local stabScale = if phoneOpen then GameConfig.PHONE_OPEN_COUNTER_SCALE else 1.0
	local springAccel = -GameConfig.TRAY_SPRING_STIFFNESS * stabScale * tilt
	local dampAccel = -GameConfig.TRAY_DAMPER * tiltVel
	local counterAccel = playerAxis * GameConfig.PASSENGER_COUNTER_FORCE * stabScale

		-- Continuous outward instability / balance drain while Phone is open
	local phoneDrainAccel = 0
	if phoneOpen then
		local drainSign = if tilt >= 0 then 1 else -1
		-- When near zero, push gently rightward so holding phone always creates visible instability
		if math.abs(tilt) < 0.02 then
			drainSign = 1
		end
		-- Strong enough to drift past SPILL_THRESHOLD when passenger ignores the tray to read the map
		phoneDrainAccel = drainSign * (GameConfig.PHONE_OPEN_DRAIN_RATE * 10.8)
	end

	tiltVel += (springAccel + dampAccel + counterAccel + phoneDrainAccel) * dt
	tilt += tiltVel * dt

	-- Clamp tilt to physical rim [-1, 1]; damp outward velocity at stops
	if tilt > GameConfig.TRAY_TILT_MAX then
		tilt = GameConfig.TRAY_TILT_MAX
		if tiltVel > 0 then
			tiltVel *= -0.15
		end
	elseif tilt < GameConfig.TRAY_TILT_MIN then
		tilt = GameConfig.TRAY_TILT_MIN
		if tiltVel < 0 then
			tiltVel *= -0.15
		end
	end

	-- Spill broth when |tilt| >= SPILL_THRESHOLD
	local spillRate = PhoPhysics.computeSpillRate(tilt)
	local spilled = 0
	local isSpilling = spillRate > 0
	if isSpilling and integrity > GameConfig.INTEGRITY_MIN then
		-- Phone open also slightly worsens spill rate (sloppy grip)
		local effectiveRate = spillRate * (if phoneOpen then 1.25 else 1.0)
		local nextIntegrity = math.max(GameConfig.INTEGRITY_MIN, integrity - effectiveRate * dt)
		spilled = integrity - nextIntegrity
		integrity = nextIntegrity
	end

	-- Monotonic cooling while InTransit
	local cooled = 0
	if input.inTransit and temperature > GameConfig.TEMP_MIN then
		local nextTemp = math.max(GameConfig.TEMP_MIN, temperature - GameConfig.TEMP_COOL_RATE_PER_SEC * dt)
		cooled = temperature - nextTemp
		temperature = nextTemp
	end

	return {
		state = {
			tilt = tilt,
			tiltVel = tiltVel,
			integrity = integrity,
			temperature = temperature,
			lastReason = lastReason,
		},
		spilledThisStep = spilled,
		isSpilling = isSpilling,
		cooledThisStep = cooled,
	}
end

return PhoPhysics
