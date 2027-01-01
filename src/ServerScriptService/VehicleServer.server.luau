--!strict
-- ServerScriptService/VehicleServer.server.luau
-- Realistic articulated 5-bike fleet physics:
--   * Dynamic swap of detailed segmented MeshPart body/wheels/handlebar from ReplicatedStorage.BikeTemplates
--   * Unique engine displacement, top speed, accel, braking, drift grip & lean per bike (BikeCatalog)
--   * Real steering neck turn (Handlebar + FrontWheel yaw!) & rolling wheels (Front/Rear spin, locked on Space!)
--   * Unique Dashboard gauge mounted on Handlebar + Shift Boost + Space Handbrake/Drift + Kickstand [K]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local BikeCatalog = require(Shared:WaitForChild("BikeCatalog"))
local DashboardFactory = require(Shared:WaitForChild("DashboardFactory"))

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
local bikeTemplates = ReplicatedStorage:WaitForChild("BikeTemplates") :: Folder

-- Hide old blocky placeholder visuals while keeping Chassis, Seats, Tray/Pho, Kickstand & physics colliders intact!
local HIDE_LEGACY_PARTS = {
	BodyShell = true, LegShield = true, FrontApron = true, FrontBasket = true,
	FrontFender = true, RearFender = true, HeadlightHousing = true, Headlight = true,
	TailLight = true, HandlebarStem = true, Handlebar = true, Grip = true,
	MirrorStem = true, Mirror = true, ExhaustPipe = true, RearRack = true,
	Footrest = true, FrontWheel = true, FrontRim = true, RearWheel = true,
	RearRim = true, SpeedometerHousing = true, SpeedometerScreen = true,
}
for _, ch in ipairs(bike:GetChildren()) do
	if ch:IsA("BasePart") and HIDE_LEGACY_PARTS[ch.Name] then
		ch.Transparency = 1
		if ch.Name == "SpeedometerScreen" then
			local sg = ch:FindFirstChildOfClass("SurfaceGui")
			if sg then sg.Enabled = false end
		end
	end
end

-- Articulated active bike visual rig handles
local visModel: Model? = nil
local visBody: BasePart? = nil
local visHb: BasePart? = nil
local visFW: BasePart? = nil
local visRW: BasePart? = nil
local visHbWeld: Weld? = nil
local visFwWeld: Weld? = nil
local visRwWeld: Weld? = nil
local hbBaseLocalCF = CFrame.new()
local fwBaseLocalCF = CFrame.new()
local rwBaseLocalCF = CFrame.new()
local steerNeckLocalPos = Vector3.new(0, 1.0, -1.3)
local activeSpec = BikeCatalog.get("DREAM")

local function applyBikeVisual(bikeId: string)
	local spec = BikeCatalog.get(bikeId)
	activeSpec = spec
	local tpl = bikeTemplates:FindFirstChild(spec.id) :: Model?
	if not tpl then return end

	if visModel then visModel:Destroy(); visModel = nil end
	local container = Instance.new("Model")
	container.Name = "ActiveBikeVisuals"
	container.Parent = bike

	local groundOffY = -1.80 -- Chassis center y=2.0 -> asphalt y=0.20!
	local function clonePart(pName: string): BasePart?
		local src = tpl:FindFirstChild(pName) :: BasePart?
		if not src then return nil end
		local c = src:Clone()
		c.Anchored = false
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.Massless = true
		c.CastShadow = true
		c.Parent = container
		return c
	end

	visBody = clonePart("Body")
	visHb = clonePart("Handlebar")
	visFW = clonePart("FrontWheel")
	visRW = clonePart("RearWheel")
	if not (visBody and visHb and visFW and visRW) then return end

	local function groundCF(p: BasePart): CFrame
		return CFrame.new(0, groundOffY, 0) * p.CFrame
	end
	local bCF = groundCF(visBody)
	hbBaseLocalCF = groundCF(visHb)
	fwBaseLocalCF = groundCF(visFW)
	rwBaseLocalCF = groundCF(visRW)
	steerNeckLocalPos = hbBaseLocalCF.Position + spec.handlebarSteerPivotOffset

	local bw = Instance.new("Weld"); bw.Name = "VisBodyWeld"; bw.Part0 = chassis; bw.Part1 = visBody; bw.C0 = bCF; bw.Parent = visBody
	visHbWeld = Instance.new("Weld"); visHbWeld.Name = "VisHandlebarWeld"; visHbWeld.Part0 = chassis; visHbWeld.Part1 = visHb; visHbWeld.C0 = hbBaseLocalCF; visHbWeld.Parent = visHb
	visFwWeld = Instance.new("Weld"); visFwWeld.Name = "VisFrontWheelWeld"; visFwWeld.Part0 = chassis; visFwWeld.Part1 = visFW; visFwWeld.C0 = fwBaseLocalCF; visFwWeld.Parent = visFW
	visRwWeld = Instance.new("Weld"); visRwWeld.Name = "VisRearWheelWeld"; visRwWeld.Part0 = chassis; visRwWeld.Part1 = visRW; visRwWeld.C0 = rwBaseLocalCF; visRwWeld.Parent = visRW

	-- Place unique Honda Dashboard cleanly welded to visHb so it TURNS with the handlebars!
	visHb.CFrame = chassis.CFrame * hbBaseLocalCF
	DashboardFactory.mountOnHandlebar(container, spec, visHb)

	visModel = container
	bike:SetAttribute("ActiveBikeId", spec.id)
	bike:SetAttribute("ActiveBikeName", spec.name)
	bike:SetAttribute("ActiveBikeEngine", spec.engineLabel)
end

if bike:GetAttribute("ActiveBikeId") == nil then
	bike:SetAttribute("ActiveBikeId", "DREAM")
end
applyBikeVisual(tostring(bike:GetAttribute("ActiveBikeId")))
bike:GetAttributeChangedSignal("ActiveBikeId"):Connect(function()
	local id = tostring(bike:GetAttribute("ActiveBikeId") or "DREAM")
	if id ~= activeSpec.id then
		applyBikeVisual(id)
	end
end)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local vForward, vLateral, prevVForward = 0, 0, 0
local smoothedLeanRad, smoothedPitchRad, lastYawRate = 0, 0, 0
local visSteerRad = 0
local wheelSpinRad = 0
local lastHornTime, lastResetTime = 0, 0
local lastResetByPlayer: { [number]: number } = {}
local HORN_COOLDOWN, RESET_COOLDOWN = 0.25, 1.0

local handbrakeHeld = false
local boostHeld = false
local kickstandDown = true
local kickstandAlpha = 1.0
local boostFuel = 100.0
local prevDriverHum: Humanoid? = nil

local function refreshRayFilter()
	local exclude: { Instance } = { bike }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(exclude, p.Character) end
	end
	rayParams.FilterDescendantsInstances = exclude
end

local function updateSoloMode()
	gameState:SetAttribute(NetContract.GameStateAttributes.SoloModeActive, #Players:GetPlayers() <= 1)
	refreshRayFilter()
end

Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function() task.defer(refreshRayFilter) end)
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
bike:SetAttribute("SteerAngleDeg", 0)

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
				if payload.state == false or curSpeed < 8 then kickstandDown = payload.state end
			else
				if kickstandDown then kickstandDown = false
				elseif curSpeed < 8 then kickstandDown = true end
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
	vForward, vLateral, prevVForward, smoothedLeanRad, smoothedPitchRad, lastYawRate, visSteerRad = 0, 0, 0, 0, 0, 0, 0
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
	local spec = activeSpec
	local hasDriver = driverSeat.Occupant ~= nil
	local throttle = if hasDriver then driverSeat.ThrottleFloat else 0
	local steer = if hasDriver then driverSeat.SteerFloat else 0

	local cf = chassis.CFrame
	local look = cf.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	local flatRight = flatLook:Cross(Vector3.yAxis).Unit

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

	local vel = chassis.AssemblyLinearVelocity
	local realFwd = vel:Dot(flatLook)
	local realLat = vel:Dot(flatRight)
	local curPlanar = math.sqrt(vForward * vForward + vLateral * vLateral)

	local isBraking = false
	local isDrifting = false
	local isBoosting = false

	if hasDriver then
		if kickstandDown and math.abs(throttle) > 0.1 then
			kickstandDown = false
		end
		if math.abs(realFwd - vForward) > 10 then vForward = vForward + (realFwd - vForward) * 0.65 end
		if math.abs(realLat - vLateral) > 8 then vLateral = realLat end

		isBoosting = boostHeld and throttle > 0.05 and boostFuel > 1 and not handbrakeHeld and not kickstandDown
		if isBoosting then
			boostFuel = math.max(0, boostFuel - (GameConfig.BOOST_DRAIN_PER_SEC or 34) * clampedDt)
		else
			boostFuel = math.min(100, boostFuel + (GameConfig.BOOST_REGEN_PER_SEC or 18) * clampedDt)
		end

		local maxSpd = spec.maxSpeed * (if isBoosting then spec.boostSpeedMult else 1.0)
		local accelMult = if isBoosting then spec.boostAccelMult else 1.0
		local drag = (GameConfig.AERO_DRAG_COEFF or 0.0045) * vForward * math.abs(vForward)

		local driftMin = GameConfig.DRIFT_MIN_SPEED or 10.0
		if handbrakeHeld and math.abs(steer) > 0.08 and curPlanar >= driftMin then
			isDrifting = true; isBraking = true
		elseif handbrakeHeld then
			isBraking = true
		elseif (throttle < -0.05 and vForward > 0.8) or (throttle > 0.05 and vForward < -0.8) then
			isBraking = true
		end

		if isDrifting then
			local driftDecel = (GameConfig.DRIFT_DECEL or 22.0) * (if onPuddle then 0.65 else 1.0)
			if vForward > 0 then vForward = math.max(0, vForward - driftDecel * clampedDt)
			elseif vForward < 0 then vForward = math.min(0, vForward + driftDecel * clampedDt) end
		elseif handbrakeHeld then
			local hbDecel = spec.handbrakeDecel * (if onPuddle then 0.65 else 1.0)
			if vForward > 0 then vForward = math.max(0, vForward - hbDecel * clampedDt)
			elseif vForward < 0 then vForward = math.min(0, vForward + hbDecel * clampedDt) end
			vLateral *= math.exp(-12 * clampedDt)
		elseif throttle > 0.05 then
			if vForward < -0.5 then
				vForward = math.min(0, vForward + (spec.brakeDecel * (if onPuddle then 0.62 else 1.0)) * clampedDt)
			else
				local torqueScale = math.clamp(1.15 - (vForward / maxSpd) * 0.55, 0.38, 1.18)
				vForward += (spec.accel * accelMult * throttle * torqueScale - drag) * clampedDt
				vForward = math.min(maxSpd, vForward)
			end
		elseif throttle < -0.05 then
			if vForward > 0.5 then
				vForward = math.max(0, vForward - (spec.brakeDecel * (if onPuddle then 0.62 else 1.0)) * clampedDt)
			else
				vForward = math.max(-GameConfig.REVERSE_MAX_SPEED, vForward - spec.accel * 0.65 * (-throttle) * clampedDt)
			end
		else
			local rollRes = GameConfig.COAST_DECELERATION + math.abs(drag)
			if vForward > 0 then vForward = math.max(0, vForward - rollRes * clampedDt)
			elseif vForward < 0 then vForward = math.min(0, vForward + rollRes * clampedDt) end
		end

		local grip = if isDrifting then spec.driftGrip
			elseif onPuddle then (GameConfig.TIRE_WET_GRIP or 3.8)
			else spec.lateralGrip
		if isBraking and not isDrifting then grip *= (GameConfig.TIRE_BRAKE_GRIP_SCALE or 0.72) end
		vLateral *= math.exp(-grip * clampedDt)

		local planarSpeed = math.sqrt(vForward * vForward + vLateral * vLateral)
		local speedFrac = math.clamp(planarSpeed / spec.maxSpeed, 0, 1)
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
			if turnActive then steerAng.AngularVelocity = Vector3.new(0, lastYawRate, 0) end
		end
	else
		boostFuel = math.min(100, boostFuel + (GameConfig.BOOST_REGEN_PER_SEC or 18) * clampedDt)
		vForward = realFwd; vLateral = realLat
		lastYawRate = chassis.AssemblyAngularVelocity.Y
		steerHinge.TargetAngle = 0
		if driveVel then driveVel.Enabled = false end
		if steerAng then steerAng.Enabled = false end
	end

	-- Articulated Steering Neck (bẻ cổ qua lại theo tay!) & Rolling Wheels (lăn bánh!)
	local targetSteerRad = math.rad(-steer * 28 * (if isDrifting then 1.15 else 1.0))
	visSteerRad += (targetSteerRad - visSteerRad) * math.min(1, clampedDt * 14)

	local wheelAng = if handbrakeHeld and not isDrifting then 0 else -vForward / spec.wheelRadius
	rearWheelHinge.AngularVelocity = wheelAng
	frontWheelHinge.AngularVelocity = if handbrakeHeld then 0 else wheelAng
	wheelSpinRad = (wheelSpinRad + wheelAng * clampedDt) % (math.pi * 2)

	if visHbWeld and visFwWeld and visRwWeld then
		local neckPivotCF = CFrame.new(steerNeckLocalPos) * CFrame.Angles(0, visSteerRad, 0) * CFrame.new(-steerNeckLocalPos)
		visHbWeld.C0 = neckPivotCF * hbBaseLocalCF

		-- Front wheel steers with handlebars around steering neck AND spins around its own X axle!
		local fwCenter = fwBaseLocalCF.Position
		local fwSteer = if spec.frontWheelSteers then neckPivotCF else CFrame.identity
		visFwWeld.C0 = fwSteer * CFrame.new(fwCenter) * CFrame.Angles(wheelSpinRad, 0, 0) * CFrame.new(-fwCenter) * fwBaseLocalCF

		-- Rear wheel spins cleanly around its own X axle!
		local rwCenter = rwBaseLocalCF.Position
		visRwWeld.C0 = CFrame.new(rwCenter) * CFrame.Angles(wheelSpinRad, 0, 0) * CFrame.new(-rwCenter) * rwBaseLocalCF
	end

	-- Animated 3D Kickstand ("Chân chống") swing OUT/DOWN vs FOLDED UP!
	kickstandAlpha += ((if kickstandDown then 1 else 0) - kickstandAlpha) * math.min(1, clampedDt * 12)
	local ksArm = bike:FindFirstChild("KickstandArm") :: BasePart?
	local ksWeld = ksArm and ksArm:FindFirstChild("KickstandWeld") :: Weld?
	if ksWeld then
		local deployCF = CFrame.new(-1.02, -0.96, 0.35) * CFrame.Angles(math.rad(-14), 0, math.rad(-26))
		local retractCF = CFrame.new(-1.02, -0.28, 1.05) * CFrame.Angles(math.rad(-82), 0, math.rad(-6))
		ksWeld.C0 = retractCF:Lerp(deployCF, kickstandAlpha)
	end

	local driftSmoke = bike:FindFirstChild("DriftSmoke", true) :: ParticleEmitter?
	if driftSmoke then driftSmoke.Enabled = isDrifting end
	local boostFlame = bike:FindFirstChild("BoostFlame", true) :: ParticleEmitter?
	if boostFlame then boostFlame.Enabled = isBoosting end

	local longAccel = (vForward - prevVForward) / clampedDt
	prevVForward = vForward
	local latAccel = -vForward * lastYawRate

	local maxLeanDeg = spec.maxLeanDeg + (if isDrifting then (GameConfig.DRIFT_EXTRA_LEAN_DEG or 8) else 0)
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
	local speedKmh = math.floor(planarSpeed * spec.speedToKmh + 0.5)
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
	bike:SetAttribute("SteerAngleDeg", math.floor(math.deg(visSteerRad) * 10 + 0.5) / 10)
end)
