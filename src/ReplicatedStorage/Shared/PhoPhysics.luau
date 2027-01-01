--!strict
-- ReplicatedStorage/Shared/PhoPhysics.luau
-- 2D coupled rigid-body tray + damped liquid slosh wave physics for Pho bowl ("Tô Phở").
-- Implements D'Alembert inertial forcing from bike acceleration/turning/bumps/collisions,
-- tray roll & pitch counter-tilting, Phone-open one-hand instability, radial rim spilling,
-- vertical jounce bounce, and monotonic cooling temperature.

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

export type TrayState = {
	tilt: number, -- primary signed indicator [-1, 1] for 1D gauges & backwards compatibility
	tiltVel: number,
	roll: number, -- tray angle X (left/right) [-1, 1]
	rollVel: number,
	pitch: number, -- tray angle Z (forward=-1 / back=+1) [-1, 1]
	pitchVel: number,
	sloshX: number, -- liquid wave crest X (left/right) [-1, 1]
	sloshZ: number, -- liquid wave crest Z (forward=-1 / back=+1) [-1, 1]
	sloshVelX: number,
	sloshVelZ: number,
	bounceY: number, -- vertical displacement relative to rack (studs)
	bounceVel: number,
	spillDirX: number, -- unit polar direction of latest spill over rim
	spillDirZ: number,
	inertiaX: number, -- current local inertial G-force felt by broth (-1..1 normalized)
	inertiaZ: number,
	integrity: number, -- [0, 100]
	temperature: number, -- [TEMP_MIN, TEMP_START] degrees C
	lastReason: string, -- "None" | "HardBrake" | "SharpTurn" | "SpeedBump" | "Collision"
}

export type StepInput = {
	dt: number,
	inTransit: boolean,
	passengerInput: number, -- X roll counter-input [-1, 1]
	passengerInputZ: number?, -- Z pitch counter-input [-1, 1] (optional)
	phoneOpen: boolean,
	dish: any?, -- optional DishCatalog.DishSpec overriding physics constants
	bikeSpeed: number?, -- studs/s for aerodynamic wind sway (Pizza/Cake!)
	simTime: number?, -- clock time for deterministic wind oscillation
	accelX: number?, -- bike local lateral accel (studs/s^2, +right)
	accelZ: number?, -- bike local longitudinal accel (studs/s^2, +backward/braking)
	verticalImpulse: number?, -- upward jounce velocity kick from bumps (studs/s)
	disturbanceImpulse: number?, -- legacy/discrete X impulse
	disturbanceImpulseZ: number?, -- discrete Z impulse
	disturbanceReason: string?,
}

export type StepResult = {
	state: TrayState,
	spilledThisStep: number,
	isSpilling: boolean,
	cooledThisStep: number,
	waveAmp: number,
}

local PhoPhysics = {}

function PhoPhysics.newState(): TrayState
	return {
		tilt = 0,
		tiltVel = 0,
		roll = 0,
		rollVel = 0,
		pitch = 0,
		pitchVel = 0,
		sloshX = 0,
		sloshZ = 0,
		sloshVelX = 0,
		sloshVelZ = 0,
		bounceY = 0,
		bounceVel = 0,
		spillDirX = 0,
		spillDirZ = 0,
		inertiaX = 0,
		inertiaZ = 0,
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

function PhoPhysics.computeSpillRate(waveAmp: number, dish: any?): number
	local thresh = if dish and dish.spillThreshold then dish.spillThreshold else GameConfig.SPILL_THRESHOLD
	local baseRate = if dish and dish.spillRatePerSec then dish.spillRatePerSec else GameConfig.SPILL_RATE_PER_SEC
	local maxRate = if dish and dish.maxSpillRatePerSec then dish.maxSpillRatePerSec else GameConfig.MAX_SPILL_RATE_PER_SEC
	local absAmp = math.abs(waveAmp)
	if absAmp < thresh then
		return 0
	end
	local denom = math.max(1e-4, GameConfig.TRAY_TILT_MAX - thresh)
	local frac = math.clamp((absAmp - thresh) / denom, 0, 1)
	return baseRate + frac * (maxRate - baseRate)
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
	local lateralAccel = speed * yawRate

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
		local sign = if lateralAccel >= 0 then -1 else 1
		local scale = math.clamp(math.abs(lateralAccel) / thresh.SharpTurnLateral, 1.0, 1.8)
		return sign * gains.SharpTurn * scale, "SharpTurn"
	end

	return 0, "None"
end

function PhoPhysics.step(prev: TrayState, input: StepInput): StepResult
	local dt = math.clamp(input.dt, 0, 0.1)
	if dt <= 0 then
		local wAmp = math.sqrt((prev.sloshX or prev.tilt) ^ 2 + (prev.sloshZ or 0) ^ 2)
		return {
			state = table.clone(prev),
			spilledThisStep = 0,
			isSpilling = wAmp >= GameConfig.SPILL_THRESHOLD,
			cooledThisStep = 0,
			waveAmp = wAmp,
		}
	end

	-- Backfill 2D fields cleanly if caller passes minimal legacy state
	local roll = prev.roll or prev.tilt or 0
	local rollVel = prev.rollVel or prev.tiltVel or 0
	local pitch = prev.pitch or 0
	local pitchVel = prev.pitchVel or 0
	local sloshX = prev.sloshX or prev.tilt or 0
	local sloshZ = prev.sloshZ or 0
	local sloshVelX = prev.sloshVelX or prev.tiltVel or 0
	local sloshVelZ = prev.sloshVelZ or 0
	local bounceY = prev.bounceY or 0
	local bounceVel = prev.bounceVel or 0
	local integrity = prev.integrity
	local temperature = prev.temperature
	local lastReason = prev.lastReason

	local dish = input.dish
	local playerX = PhoPhysics.clampInput(input.passengerInput)
	local playerZ = PhoPhysics.clampInput(input.passengerInputZ or 0)
	local phoneOpen = input.phoneOpen == true

	local accelX = input.accelX or 0
	local accelZ = input.accelZ or 0
	local gEff = (dish and dish.sloshGravityEff) or GameConfig.SLOSH_GRAVITY_EFF or 54.0
	local impScale = (if phoneOpen then GameConfig.PHONE_OPEN_DISTURBANCE_MULTIPLIER else 1.0)
	local bumpScale = if input.disturbanceReason == "SpeedBump" and dish and dish.bumpScale then dish.bumpScale else 1.0

	-- Discrete impulse kicks (SpeedBumps, HardBrake spike, Collisions)
	local impX = (input.disturbanceImpulse or 0) * bumpScale
	local impZ = (input.disturbanceImpulseZ or 0) * bumpScale
	if (impX ~= 0 or impZ ~= 0) and impX == impX and impZ == impZ then
		sloshVelX += impX * impScale
		sloshVelZ += impZ * impScale
		-- Also physically jar the tray itself!
		rollVel += impX * 0.55 * impScale
		pitchVel += impZ * 0.55 * impScale
		if input.disturbanceReason and input.disturbanceReason ~= "None" then
			lastReason = input.disturbanceReason
		end
	end

	-- Vertical bump bounce (spring-damper) couples into slosh splashing!
	local vertImp = (input.verticalImpulse or 0) * bumpScale
	if vertImp ~= 0 and vertImp == vertImp then
		bounceVel += vertImp
	end
	local kB = GameConfig.TRAY_BOUNCE_STIFFNESS or 46.0
	local cB = GameConfig.TRAY_BOUNCE_DAMPER or 6.2
	bounceVel += (-kB * bounceY - cB * bounceVel) * dt
	bounceY = math.clamp(bounceY + bounceVel * dt, -0.35, 0.75)

	-- Effective gravity reduction while airborne / cresting a bump amplifies liquid slosh!
	local bounceAmp = 1 + math.clamp(math.abs(bounceVel) * 0.08, 0, 0.65)

	-- 1) Tray Rigid-Body Orientation (passenger hands tilt tray against inertia)
	local stabScale = if phoneOpen then GameConfig.PHONE_OPEN_COUNTER_SCALE else 1.0
	local kTray = ((dish and dish.traySpringStiffness) or GameConfig.TRAY_SPRING_STIFFNESS) * stabScale
	local cTray = GameConfig.TRAY_DAMPER
	local fCounter = ((dish and dish.passengerCounterForce) or GameConfig.PASSENGER_COUNTER_FORCE) * stabScale

	-- Holding Phone leaves only 1 hand -> tray drifts steadily outward!
	local phoneDrainX = 0
	if phoneOpen then
		local drainSign = if roll >= 0 then 1 else -1
		if math.abs(roll) < 0.02 and math.abs(sloshX) < 0.02 then
			drainSign = 1
		elseif math.abs(roll) < 0.02 then
			drainSign = if sloshX >= 0 then 1 else -1
		end
		phoneDrainX = drainSign * (GameConfig.PHONE_OPEN_DRAIN_RATE * 10.8)
	end

	-- Slight automatic pitch-assist stabilization if player only uses Q/E (keeps solo fun!)
	local effectiveCounterZ = playerZ * fCounter
	rollVel += (-kTray * roll - cTray * rollVel + playerX * fCounter + phoneDrainX) * dt
	pitchVel += (-kTray * pitch - cTray * pitchVel + effectiveCounterZ) * dt

	roll += rollVel * dt
	pitch += pitchVel * dt

	if roll > 1 then roll = 1; if rollVel > 0 then rollVel *= -0.18 end
	elseif roll < -1 then roll = -1; if rollVel < 0 then rollVel *= -0.18 end end
	if pitch > 1 then pitch = 1; if pitchVel > 0 then pitchVel *= -0.18 end
	elseif pitch < -1 then pitch = -1; if pitchVel < 0 then pitchVel *= -0.18 end end

	-- 2) D'Alembert Inertial Force on Liquid Broth inside the bowl
	-- Positive accelX (turning right) pushes liquid LEFT (-X)
	-- Positive accelZ (hard braking) pushes liquid FORWARD (-Z)
	local inertiaX = math.clamp(-accelX / gEff, -1.5, 1.5)
	local inertiaZ = math.clamp(-accelZ / gEff, -1.5, 1.5)

	-- Couple tray tilt angle into liquid: tilting tray +X slides liquid toward +X
	local tiltCouple = GameConfig.TRAY_GRAVITY_COUPLING or 1.35
	local omega = (dish and dish.sloshNaturalFreq) or GameConfig.SLOSH_NATURAL_FREQ or 4.6
	local zeta = (dish and dish.sloshDampingRatio) or GameConfig.SLOSH_DAMPING_RATIO or 0.36
	local omega2 = omega * omega
	local damp = 2 * zeta * omega

	-- Aerodynamic wind sway on tall stacks (Pizza / Cake!) above 20 studs/s
	local windGain = (dish and dish.windSwayGain) or 0
	local windX = 0
	local bikeSpd = input.bikeSpeed or 0
	if windGain > 0 and bikeSpd > 20 then
		local windFrac = math.clamp((bikeSpd - 20) / 32, 0, 1)
		local t = input.simTime or 0
		windX = math.sin(t * 5.2) * windGain * windFrac * 0.95
	end

	-- Driving term: liquid responds to inertial acceleration + bowl tilt gravity + wind sway
	local forceX = (inertiaX * bounceAmp + roll * tiltCouple + windX) * omega2
	local forceZ = (inertiaZ * bounceAmp + pitch * tiltCouple) * omega2

	-- Phone open also injects micro-hand-tremor wobble
	if phoneOpen then
		forceX += phoneDrainX * 1.45
	end

	sloshVelX += (-omega2 * sloshX - damp * sloshVelX + forceX) * dt
	sloshVelZ += (-omega2 * sloshZ - damp * sloshVelZ + forceZ) * dt

	sloshX += sloshVelX * dt
	sloshZ += sloshVelZ * dt

	-- Clamp liquid crest to radial bowl rim (radius = 1.0)
	local waveAmp = math.sqrt(sloshX * sloshX + sloshZ * sloshZ)
	local spillDirX = prev.spillDirX or 0
	local spillDirZ = prev.spillDirZ or 0
	if waveAmp > 1.0 then
		local nx = sloshX / waveAmp
		local nz = sloshZ / waveAmp
		sloshX = nx
		sloshZ = nz
		-- Splash energy dissipates outward velocity along rim normal
		local vn = sloshVelX * nx + sloshVelZ * nz
		if vn > 0 then
			sloshVelX -= 1.2 * vn * nx
			sloshVelZ -= 1.2 * vn * nz
		end
		waveAmp = 1.0
	end

	-- Mirror primary signed tilt indicator for 1D HUD bar & CoreTests
	local domTilt = if math.abs(sloshX) >= math.abs(sloshZ) then sloshX else sloshZ
	local domVel = if math.abs(sloshX) >= math.abs(sloshZ) then sloshVelX else sloshVelZ

	-- 3) Polar Rim-Overtop Spilling (uses DishCatalog difficulty curve!)
	local spillRate = PhoPhysics.computeSpillRate(waveAmp, dish)
	local spilled = 0
	local isSpilling = spillRate > 0
	if isSpilling then
		if waveAmp > 0.01 then
			spillDirX = sloshX / waveAmp
			spillDirZ = sloshZ / waveAmp
		end
		if integrity > GameConfig.INTEGRITY_MIN then
			local effectiveRate = spillRate * (if phoneOpen then 1.25 else 1.0)
			local nextIntegrity = math.max(GameConfig.INTEGRITY_MIN, integrity - effectiveRate * dt)
			spilled = integrity - nextIntegrity
			integrity = nextIntegrity
			-- Scalding Hotpot ("Nồi Lẩu") jolts the passenger's hand slightly when splashing!
			if dish and dish.isScalding and spilled > 0.2 then
				sloshVelX += (if spillDirX >= 0 then -1 else 1) * 0.55
			end
		end
	end

	-- 4) Monotonic Cooling Temperature (per-dish cooling rate!)
	local coolRate = (dish and dish.tempCoolRatePerSec) or GameConfig.TEMP_COOL_RATE_PER_SEC
	local cooled = 0
	if input.inTransit and temperature > GameConfig.TEMP_MIN then
		local nextTemp = math.max(GameConfig.TEMP_MIN, temperature - coolRate * dt)
		cooled = temperature - nextTemp
		temperature = nextTemp
	end

	return {
		state = {
			tilt = math.clamp(domTilt, -1, 1),
			tiltVel = domVel,
			roll = roll,
			rollVel = rollVel,
			pitch = pitch,
			pitchVel = pitchVel,
			sloshX = sloshX,
			sloshZ = sloshZ,
			sloshVelX = sloshVelX,
			sloshVelZ = sloshVelZ,
			bounceY = bounceY,
			bounceVel = bounceVel,
			spillDirX = spillDirX,
			spillDirZ = spillDirZ,
			inertiaX = math.clamp(inertiaX, -1, 1),
			inertiaZ = math.clamp(inertiaZ, -1, 1),
			integrity = integrity,
			temperature = temperature,
			lastReason = lastReason,
		},
		spilledThisStep = spilled,
		isSpilling = isSpilling,
		cooledThisStep = cooled,
		waveAmp = waveAmp,
	}
end

return PhoPhysics
