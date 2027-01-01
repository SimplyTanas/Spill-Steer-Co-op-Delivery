--!strict
-- ServerScriptService/VehicleServer.server.luau
-- Realistic arcade motorbike physics:
--   * Longitudinal torque curve + aero drag + Shift Turbo Boost (with BoostFuel)
--   * Space Handbrake: hard stop when straight, juicy tail-out Drift + smoke + lean when steering!
--   * Animated 3D Kickstand ("Chân chống"): toggle via [K] when slow, auto-retracts cleanly on [W]
--   * Front/rear raycast suspension, puddle hydroplaning, centripetal lean, squat/dive pitch
--   * Prevents Spacebar from ejecting the driver while seated in DriverSeat!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()

local bike = workspace:WaitForChild("DeliveryBike") :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local driverSeat = bike:WaitForChild("DriverSeat") :: VehicleSeat
local passengerSeat = bike:WaitForChild("PassengerSeat") :: Seat
local uprightStabilizer = chassis:WaitForChild("UprightStabilizer") :: AlignOrientation

local frontKnuckle = bike:WaitForChild("FrontKnuckle") :: BasePart
local steerHinge = frontKnuckle:WaitForChild("SteerHinge") :: HingeConstraint
local frontWheel = bike:WaitForChild("FrontWheel") :: BasePart
local frontWheelHinge = frontWheel:WaitForChild("FrontWheelHinge") :: HingeConstraint
local rearWheel = bike:WaitForChild("RearWheel") :: BasePart
local rearWheelHinge = rearWheel:WaitForChild("RearWheelHinge") :: HingeConstraint
local hornPlayer = chassis:WaitForChild("HornPlayer") :: AudioPlayer
local driveVel = chassis:FindFirstChild("DrivePlaneVelocity") :: LinearVelocity?
local steerAng = chassis:FindFirstChild("SteerAngularVelocity") :: AngularVelocity?

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local vForward = 0
local vLateral = 0
local prevVForward = 0
local smoothedLeanRad = 0
local smoothedPitchRad = 0
local lastYawRate = 0
local lastHornTime = 0
local lastResetTime = 0
local lastResetByPlayer: { [number]: number } = {}
local HORN_COOLDOWN = 0.25
local RESET_COOLDOWN = 1.0

-- New driving controls state
local handbrakeHeld = false
local boostHeld = false
local kickstandDown = true -- starts swung out/down on spawn!
local kickstandAlpha = 1.0 -- 1 = deployed down, 0 = folded up
local boostFuel = 100.0
local prevDriverHum: Humanoid? = nil

local function refreshRayFilter()
	local exclude: { Instance } = { bike }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	rayParams.FilterDescendantsInstances = exclude
end

local function updateSoloMode()
	gameState:SetAttribute(NetContract.GameStateAttributes.SoloModeActive, #Players:GetPlayers() <= 1)
	refreshRayFilter()
end

Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function()
		task.defer(refreshRayFilter)
	end)
	updateSoloMode()
end)
Players.PlayerRemoving:Connect(function(p)
	lastResetByPlayer[p.UserId] = nil
	task.defer(updateSoloMode)
end)
updateSoloMode()

local function getPlayerFromHumanoid(hum: Humanoid?): Player?
	if not hum or not hum.Parent then return nil end
	return Players:GetPlayerFromCharacter(hum.Parent)
end

local function onDriverOccupantChanged()
	local hum = driverSeat.Occupant
	-- Restore jumping for previous driver; disable jumping for active driver so Space = Handbrake/Drift!
	if prevDriverHum and prevDriverHum ~= hum then
		pcall(function() prevDriverHum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true) end)
	end
	prevDriverHum = hum
	if hum then
		pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false) end)
	else
		handbrakeHeld = false
		boostHeld = false
	end

	local driverPlayer = getPlayerFromHumanoid(hum)
	bike:SetAttribute(NetContract.BikeAttributes.DriverUserId, if driverPlayer then driverPlayer.UserId else 0)
	pcall(function() chassis:SetNetworkOwner(driverPlayer) end)
	refreshRayFilter()
end

local function onPassengerOccupantChanged()
	local passengerPlayer = getPlayerFromHumanoid(passengerSeat.Occupant)
	bike:SetAttribute(NetContract.BikeAttributes.PassengerUserId, if passengerPlayer then passengerPlayer.UserId else 0)
	refreshRayFilter()
end

driverSeat:GetPropertyChangedSignal("Occupant"):Connect(onDriverOccupantChanged)
passengerSeat:GetPropertyChangedSignal("Occupant"):Connect(onPassengerOccupantChanged)
onDriverOccupantChanged()
onPassengerOccupantChanged()

for attrKey, defaultVal in pairs(NetContract.BikeDefaults) do
	if bike:GetAttribute(attrKey) == nil then bike:SetAttribute(attrKey, defaultVal) end
end
bike:SetAttribute("BikeLean", 0)
bike:SetAttribute("BikePitch", 0)
bike:SetAttribute("WheelCompressionF", 0)
bike:SetAttribute("WheelCompressionR", 0)
bike:SetAttribute("OnPuddle", false)
bike:SetAttribute("LongAccel", 0)
bike:SetAttribute("LatAccel", 0)
bike:SetAttribute("SpeedKmh", 0)
bike:SetAttribute("IsBraking", false)
bike:SetAttribute("IsDrifting", false)
bike:SetAttribute("IsBoosting", false)
bike:SetAttribute("BoostFuel", 100)
bike:SetAttribute("KickstandDown", true)

-- Handle Horn + Vehicle Controls (Handbrake / Boost / Kickstand) via DriverHorn remote (keeps RemoteSpecs == 8!)
remotes.DriverHorn.OnServerEvent:Connect(function(player: Player, payload: any)
	if type(payload) ~= "table" then return end
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	if not soloActive and driverUid ~= 0 and player.UserId ~= driverUid then return end

	if type(payload.control) == "string" then
		if payload.control == "Handbrake" then
			handbrakeHeld = payload.state == true
		elseif payload.control == "Boost" then
			boostHeld = payload.state == true
		elseif payload.control == "Kickstand" then
			local curSpeed = (bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number
			if type(payload.state) == "boolean" then
				if payload.state == false or curSpeed < 8 then
					kickstandDown = payload.state
				end
			else
				if kickstandDown then
					kickstandDown = false
				elseif curSpeed < 8 then
					kickstandDown = true
				end
			end
		end
		return
	end

	if type(payload.active) ~= "boolean" then return end
	if payload.active then
		local now = os.clock()
		if now - lastHornTime < HORN_COOLDOWN then return end
		lastHornTime = now
		pcall(function() hornPlayer.TimePosition = 0; hornPlayer:Play() end)
	else
		pcall(function() hornPlayer:Stop() end)
	end
end)

local function resetBikeUprightAtCurrentPos()
	local cf = chassis.CFrame
	local look = cf.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	local targetPos = Vector3.new(cf.Position.X, math.max(cf.Position.Y, 0.2) + GameConfig.RESET_UPRIGHT_HEIGHT_OFFSET, cf.Position.Z)
	bike:PivotTo(CFrame.lookAt(targetPos, targetPos + flatLook, Vector3.yAxis))
	for _, desc in ipairs(bike:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
	vForward, vLateral, prevVForward, smoothedLeanRad, smoothedPitchRad, lastYawRate = 0, 0, 0, 0, 0, 0
	handbrakeHeld, boostHeld, boostFuel = false, false, 100
	rearWheelHinge.AngularVelocity = 0
	frontWheelHinge.AngularVelocity = 0
	steerHinge.TargetAngle = 0
	if driveVel then driveVel.Enabled = false; driveVel.PlaneVelocity = Vector2.zero end
	if steerAng then steerAng.Enabled = false; steerAng.AngularVelocity = Vector3.zero end
end

remotes.ResetBikeUpright.OnServerEvent:Connect(function(player: Player, _payload: any)
	local now = os.clock()
	local prev = lastResetByPlayer[player.UserId] or 0
	if now - prev < RESET_COOLDOWN or now - lastResetTime < 0.5 then return end
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if not soloActive and driverUid ~= 0 and player.UserId ~= driverUid and player.UserId ~= passengerUid then return end
	lastResetByPlayer[player.UserId] = now
	lastResetTime = now
	resetBikeUprightAtCurrentPos()
end)

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.clamp(dt, 1 / 240, 0.08)
	local hasDriver = driverSeat.Occupant ~= nil
	local throttle = if hasDriver then driverSeat.ThrottleFloat else 0
	local steer = if hasDriver then driverSeat.SteerFloat else 0

	local cf = chassis.CFrame
	local look = cf.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	local flatRight = flatLook:Cross(Vector3.yAxis).Unit

	-- 1) Front & Rear Suspension Raycasts + Puddle Hydroplane Detection
	local restLen = GameConfig.SUSPENSION_REST_LENGTH or 2.0
	local frontOrigin = cf:PointToWorldSpace(Vector3.new(0, 0.4, -2.35))
	local rearOrigin = cf:PointToWorldSpace(Vector3.new(0, 0.4, 2.15))
	local rayDir = Vector3.new(0, -(restLen + 1.2), 0)

	local hitF = workspace:Raycast(frontOrigin, rayDir, rayParams)
	local hitR = workspace:Raycast(rearOrigin, rayDir, rayParams)
	local compF = if hitF then math.clamp(restLen + 0.4 - hitF.Distance, 0, 1.1) else 0
	local compR = if hitR then math.clamp(restLen + 0.4 - hitR.Distance, 0, 1.1) else 0
	local onPuddle = (hitF and hitF.Instance.Name:find("Puddle") ~= nil)
		or (hitR and hitR.Instance.Name:find("Puddle") ~= nil)

	-- 2) Decompose true chassis horizontal velocity into forward & lateral slip
	local vel = chassis.AssemblyLinearVelocity
	local realFwd = vel:Dot(flatLook)
	local realLat = vel:Dot(flatRight)
	local curPlanar = math.sqrt(vForward * vForward + vLateral * vLateral)

	local isBraking = false
	local isDrifting = false
	local isBoosting = false

	if hasDriver then
		-- Auto-retract kickstand cleanly when hitting gas!
		if kickstandDown and math.abs(throttle) > 0.1 then
			kickstandDown = false
		end

		if math.abs(realFwd - vForward) > 10 then
			vForward = vForward + (realFwd - vForward) * 0.65
		end
		if math.abs(realLat - vLateral) > 8 then
			vLateral = realLat
		end

		-- Determine Boost (Shift) & Handbrake/Drift (Space)
		isBoosting = boostHeld and throttle > 0.05 and boostFuel > 1 and not handbrakeHeld and not kickstandDown
		if isBoosting then
			boostFuel = math.max(0, boostFuel - (GameConfig.BOOST_DRAIN_PER_SEC or 34) * clampedDt)
		else
			boostFuel = math.min(100, boostFuel + (GameConfig.BOOST_REGEN_PER_SEC or 18) * clampedDt)
		end

		local maxSpd = GameConfig.MAX_SPEED * (if isBoosting then (GameConfig.BOOST_SPEED_MULT or 1.50) else 1.0)
		local accelMult = if isBoosting then (GameConfig.BOOST_ACCEL_MULT or 1.65) else 1.0
		local drag = (GameConfig.AERO_DRAG_COEFF or 0.0045) * vForward * math.abs(vForward)

		local driftMin = GameConfig.DRIFT_MIN_SPEED or 10.0
		if handbrakeHeld and math.abs(steer) > 0.08 and curPlanar >= driftMin then
			isDrifting = true
			isBraking = true
		elseif handbrakeHeld then
			isBraking = true
		elseif (throttle < -0.05 and vForward > 0.8) or (throttle > 0.05 and vForward < -0.8) then
			isBraking = true
		end

		if isDrifting then
			-- Gentle bleed while drifting so players can sweep around alley corners!
			local driftDecel = (GameConfig.DRIFT_DECEL or 22.0) * (if onPuddle then 0.65 else 1.0)
			if vForward > 0 then
				vForward = math.max(0, vForward - driftDecel * clampedDt)
			elseif vForward < 0 then
				vForward = math.min(0, vForward + driftDecel * clampedDt)
			end
		elseif handbrakeHeld then
			-- Space straight: HARD STOP right down to 0!
			local hbDecel = (GameConfig.HANDBRAKE_DECEL or 118.0) * (if onPuddle then 0.65 else 1.0)
			if vForward > 0 then
				vForward = math.max(0, vForward - hbDecel * clampedDt)
			elseif vForward < 0 then
				vForward = math.min(0, vForward + hbDecel * clampedDt)
			end
			vLateral *= math.exp(-12 * clampedDt)
		elseif throttle > 0.05 then
			if vForward < -0.5 then
				vForward = math.min(0, vForward + (GameConfig.BRAKE_DECELERATION * (if onPuddle then 0.62 else 1.0)) * clampedDt)
			else
				local torqueScale = math.clamp(1.15 - (vForward / maxSpd) * 0.55, 0.38, 1.18)
				vForward += (GameConfig.ACCELERATION * accelMult * throttle * torqueScale - drag) * clampedDt
				vForward = math.min(maxSpd, vForward)
			end
		elseif throttle < -0.05 then
			if vForward > 0.5 then
				vForward = math.max(0, vForward - (GameConfig.BRAKE_DECELERATION * (if onPuddle then 0.62 else 1.0)) * clampedDt)
			else
				vForward = math.max(-GameConfig.REVERSE_MAX_SPEED, vForward - GameConfig.ACCELERATION * 0.65 * (-throttle) * clampedDt)
			end
		else
			local rollRes = GameConfig.COAST_DECELERATION + math.abs(drag)
			if vForward > 0 then vForward = math.max(0, vForward - rollRes * clampedDt)
			elseif vForward < 0 then vForward = math.min(0, vForward + rollRes * clampedDt) end
		end

		-- Lateral tire grip (super low during Space+Steer drift!)
		local grip = if isDrifting then (GameConfig.DRIFT_GRIP or 2.0)
			elseif onPuddle then (GameConfig.TIRE_WET_GRIP or 3.8)
			else (GameConfig.TIRE_LATERAL_GRIP or 9.5)
		if isBraking and not isDrifting then grip *= (GameConfig.TIRE_BRAKE_GRIP_SCALE or 0.72) end
		vLateral *= math.exp(-grip * clampedDt)

		local planarSpeed = math.sqrt(vForward * vForward + vLateral * vLateral)
		local speedFrac = math.clamp(planarSpeed / GameConfig.MAX_SPEED, 0, 1)
		local steerScale = 1 - speedFrac * (1 - GameConfig.HIGH_SPEED_STEER_SCALE)
		steerHinge.TargetAngle = -steer * GameConfig.MAX_STEER_ANGLE_DEG * (if isDrifting then 1.15 else steerScale)

		local forwardSign = if vForward >= -0.5 then 1 else -1
		local yawMult = if isDrifting then (GameConfig.DRIFT_YAW_MULT or 1.55) else 1.0
		local targetYawRate = if math.abs(steer) > 0.05 and planarSpeed > 0.8
			then -steer * 2.25 * yawMult * math.clamp(planarSpeed / 11, 0.35, 1.0) * steerScale * forwardSign
			else 0
		lastYawRate += (targetYawRate - lastYawRate) * math.min(1, clampedDt * (if isDrifting then 15 else 12))

		if math.abs(lastYawRate) > 0.1 and math.abs(vForward) > 8 then
			local slipGain = if isDrifting then 0.42 elseif onPuddle then 0.24 else 0.10
			vLateral += (-lastYawRate * vForward * slipGain) * clampedDt
		end

		if driveVel then
			local driveActive = math.abs(throttle) > 0.05 or planarSpeed > 0.35 or handbrakeHeld
			driveVel.Enabled = driveActive
			if driveActive then
				local worldHoriz = flatLook * vForward + flatRight * vLateral
				driveVel.PlaneVelocity = Vector2.new(worldHoriz.X, worldHoriz.Z)
			end
		end
		if steerAng then
			local turnActive = math.abs(lastYawRate) > 0.03
			steerAng.Enabled = turnActive
			if turnActive then
				steerAng.AngularVelocity = Vector3.new(0, lastYawRate, 0)
			end
		end
	else
		boostFuel = math.min(100, boostFuel + (GameConfig.BOOST_REGEN_PER_SEC or 18) * clampedDt)
		vForward = realFwd
		vLateral = realLat
		lastYawRate = chassis.AssemblyAngularVelocity.Y
		steerHinge.TargetAngle = 0
		if driveVel then driveVel.Enabled = false end
		if steerAng then steerAng.Enabled = false end
	end

	-- Smoothly animate 3D Kickstand ("Chân chống") swing OUT/DOWN vs FOLDED UP!
	kickstandAlpha += ((if kickstandDown then 1 else 0) - kickstandAlpha) * math.min(1, clampedDt * 12)
	local ksArm = bike:FindFirstChild("KickstandArm") :: BasePart?
	local ksWeld = ksArm and ksArm:FindFirstChild("KickstandWeld") :: Weld?
	if ksWeld then
		-- Deployed: angled down/out touching asphalt on left (-X); Retracted: folded neatly flat back along chassis!
		local deployCF = CFrame.new(-0.98, -0.82, 0.35) * CFrame.Angles(math.rad(-14), 0, math.rad(-26))
		local retractCF = CFrame.new(-1.02, -0.28, 1.05) * CFrame.Angles(math.rad(-82), 0, math.rad(-6))
		ksWeld.C0 = retractCF:Lerp(deployCF, kickstandAlpha)
	end

	-- Visual Drift smoke & Boost exhaust flame emitters
	local driftSmoke = bike:FindFirstChild("DriftSmoke", true) :: ParticleEmitter?
	if driftSmoke then driftSmoke.Enabled = isDrifting end
	local boostFlame = bike:FindFirstChild("BoostFlame", true) :: ParticleEmitter?
	if boostFlame then boostFlame.Enabled = isBoosting end

	local wheelAng = if handbrakeHeld and not isDrifting then 0 else -vForward / GameConfig.WHEEL_RADIUS
	rearWheelHinge.AngularVelocity = wheelAng
	frontWheelHinge.AngularVelocity = if handbrakeHeld then 0 else wheelAng

	-- 3) Real Dynamic Banking Roll Lean + Squat/Dive/Bump Pitch!
	local longAccel = (vForward - prevVForward) / clampedDt
	prevVForward = vForward
	local latAccel = -vForward * lastYawRate

	local maxLeanDeg = (GameConfig.MAX_TURN_LEAN_DEG or 24) + (if isDrifting then (GameConfig.DRIFT_EXTRA_LEAN_DEG or 8) else 0)
	local maxLeanRad = math.rad(maxLeanDeg)
	local driftLeanBonus = if isDrifting then math.sign(-lastYawRate) * math.rad(6) else 0
	local targetLeanRad = math.clamp(math.atan2(latAccel, GameConfig.GRAVITY_LEAN_DIVISOR or 58) + driftLeanBonus, -maxLeanRad, maxLeanRad)

	local bumpPitchDeg = math.deg(math.atan2(compF - compR, 4.5)) * 1.1
	local accelPitchDeg = math.clamp(longAccel * (GameConfig.CHASSIS_PITCH_ACCEL_GAIN or 0.14), -8.5, 7)
	local maxPitchDeg = GameConfig.MAX_CHASSIS_PITCH_DEG or 10
	local targetPitchRad = math.rad(math.clamp(accelPitchDeg + bumpPitchDeg, -maxPitchDeg, maxPitchDeg))

	smoothedLeanRad += (targetLeanRad - smoothedLeanRad) * math.min(1, clampedDt * 9)
	smoothedPitchRad += (targetPitchRad - smoothedPitchRad) * math.min(1, clampedDt * 12)

	local desiredUp = (
		Vector3.yAxis * math.cos(smoothedLeanRad) * math.cos(smoothedPitchRad)
		+ flatRight * math.sin(smoothedLeanRad)
		- flatLook * math.sin(smoothedPitchRad)
	).Unit
	uprightStabilizer.PrimaryAxis = desiredUp

	local planarSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local speedKmh = math.floor(planarSpeed * (GameConfig.SPEED_TO_KMH or 1.45) + 0.5)
	bike:SetAttribute(NetContract.BikeAttributes.CurrentSpeed, math.floor(planarSpeed * 10 + 0.5) / 10)
	bike:SetAttribute("SpeedKmh", speedKmh)
	bike:SetAttribute("BikeLean", math.floor(math.deg(smoothedLeanRad) * 10 + 0.5) / 10)
	bike:SetAttribute("BikePitch", math.floor(math.deg(smoothedPitchRad) * 10 + 0.5) / 10)
	bike:SetAttribute("WheelCompressionF", math.floor(compF * 100 + 0.5) / 100)
	bike:SetAttribute("WheelCompressionR", math.floor(compR * 100 + 0.5) / 100)
	bike:SetAttribute("OnPuddle", onPuddle == true)
	bike:SetAttribute("LongAccel", math.floor(longAccel * 10 + 0.5) / 10)
	bike:SetAttribute("LatAccel", math.floor(latAccel * 10 + 0.5) / 10)
	bike:SetAttribute("IsBraking", isBraking)
	bike:SetAttribute("IsDrifting", isDrifting)
	bike:SetAttribute("IsBoosting", isBoosting)
	bike:SetAttribute("BoostFuel", math.floor(boostFuel + 0.5))
	bike:SetAttribute("KickstandDown", kickstandDown)
end)
