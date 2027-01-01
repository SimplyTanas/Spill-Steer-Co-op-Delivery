--!strict
-- ServerScriptService/VehicleServer.server.luau
-- Manages 2-seat DeliveryBike seating, network ownership, HingeConstraint drive/steer, Horn, and Reset Upright.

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

local currentForwardSpeed = 0
local lastHornTime = 0
local lastResetTime = 0
local lastResetByPlayer: { [number]: number } = {}
local HORN_COOLDOWN = 0.25
local RESET_COOLDOWN = 1.0

local function updateSoloMode()
	local count = #Players:GetPlayers()
	gameState:SetAttribute(NetContract.GameStateAttributes.SoloModeActive, count <= 1)
end

Players.PlayerAdded:Connect(updateSoloMode)
Players.PlayerRemoving:Connect(function(player)
	lastResetByPlayer[player.UserId] = nil
	task.defer(updateSoloMode)
end)
updateSoloMode()

local function getPlayerFromHumanoid(hum: Humanoid?): Player?
	if not hum or not hum.Parent then
		return nil
	end
	return Players:GetPlayerFromCharacter(hum.Parent)
end

local function onDriverOccupantChanged()
	local driverPlayer = getPlayerFromHumanoid(driverSeat.Occupant)
	local uid = if driverPlayer then driverPlayer.UserId else 0
	bike:SetAttribute(NetContract.BikeAttributes.DriverUserId, uid)
	pcall(function()
		chassis:SetNetworkOwner(driverPlayer)
	end)
end

local function onPassengerOccupantChanged()
	local passengerPlayer = getPlayerFromHumanoid(passengerSeat.Occupant)
	local uid = if passengerPlayer then passengerPlayer.UserId else 0
	bike:SetAttribute(NetContract.BikeAttributes.PassengerUserId, uid)
end

driverSeat:GetPropertyChangedSignal("Occupant"):Connect(onDriverOccupantChanged)
passengerSeat:GetPropertyChangedSignal("Occupant"):Connect(onPassengerOccupantChanged)
onDriverOccupantChanged()
onPassengerOccupantChanged()

-- Ensure bike attributes have canonical defaults
for attrKey, defaultVal in pairs(NetContract.BikeDefaults) do
	if bike:GetAttribute(attrKey) == nil then
		bike:SetAttribute(attrKey, defaultVal)
	end
end

-- Driver Horn remote (modern Audio API: AudioPlayer -> Wire -> AudioEmitter)
remotes.DriverHorn.OnServerEvent:Connect(function(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.active) ~= "boolean" then
		return
	end
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	if not soloActive and driverUid ~= 0 and player.UserId ~= driverUid then
		return
	end

	if payload.active then
		local now = os.clock()
		if now - lastHornTime < HORN_COOLDOWN then
			return
		end
		lastHornTime = now
		pcall(function()
			hornPlayer.TimePosition = 0
			hornPlayer:Play()
		end)
	else
		pcall(function()
			hornPlayer:Stop()
		end)
	end
end)

-- Reset Bike Upright (recovers flipped bike without resetting Pho integrity, temperature, or timer)
local function resetBikeUprightAtCurrentPos()
	local cf = chassis.CFrame
	local look = cf.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end
	local targetPos = Vector3.new(cf.Position.X, math.max(cf.Position.Y, 0.2) + GameConfig.RESET_UPRIGHT_HEIGHT_OFFSET, cf.Position.Z)
	local targetCF = CFrame.lookAt(targetPos, targetPos + flatLook, Vector3.yAxis)
	bike:PivotTo(targetCF)
	for _, desc in ipairs(bike:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
	currentForwardSpeed = 0
	rearWheelHinge.AngularVelocity = 0
	frontWheelHinge.AngularVelocity = 0
	steerHinge.TargetAngle = 0
end

remotes.ResetBikeUpright.OnServerEvent:Connect(function(player: Player, _payload: any)
	local now = os.clock()
	local prev = lastResetByPlayer[player.UserId] or 0
	if now - prev < RESET_COOLDOWN or now - lastResetTime < 0.5 then
		return
	end
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if not soloActive and driverUid ~= 0 and player.UserId ~= driverUid and player.UserId ~= passengerUid then
		return
	end
	lastResetByPlayer[player.UserId] = now
	lastResetTime = now
	resetBikeUprightAtCurrentPos()
end)

-- Physics Heartbeat: Drive motors, servo steer, lean feel, and replicate CurrentSpeed
RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.1)
	local hasDriver = driverSeat.Occupant ~= nil
	local throttle = if hasDriver then driverSeat.ThrottleFloat else 0
	local steer = if hasDriver then driverSeat.SteerFloat else 0

	-- Smooth arcade longitudinal velocity target
	if throttle > 0.05 then
		if currentForwardSpeed < 0 then
			currentForwardSpeed = math.min(0, currentForwardSpeed + GameConfig.BRAKE_DECELERATION * clampedDt)
		else
			currentForwardSpeed = math.min(GameConfig.MAX_SPEED * throttle, currentForwardSpeed + GameConfig.ACCELERATION * clampedDt)
		end
	elseif throttle < -0.05 then
		if currentForwardSpeed > 0.5 then
			currentForwardSpeed = math.max(0, currentForwardSpeed - GameConfig.BRAKE_DECELERATION * clampedDt)
		else
			currentForwardSpeed = math.max(-GameConfig.REVERSE_MAX_SPEED * (-throttle), currentForwardSpeed - GameConfig.ACCELERATION * 0.7 * clampedDt)
		end
	else
		if currentForwardSpeed > 0 then
			currentForwardSpeed = math.max(0, currentForwardSpeed - GameConfig.COAST_DECELERATION * clampedDt)
		elseif currentForwardSpeed < 0 then
			currentForwardSpeed = math.min(0, currentForwardSpeed + GameConfig.COAST_DECELERATION * clampedDt)
		end
	end

	-- Cylinder axis is +X -> negative angular velocity spins forward (-Z)
	local angularVel = -currentForwardSpeed / GameConfig.WHEEL_RADIUS
	rearWheelHinge.AngularVelocity = angularVel
	frontWheelHinge.AngularVelocity = angularVel

	local look = chassis.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 0.01 then
		flatLook = flatLook.Unit
	else
		flatLook = Vector3.new(0, 0, -1)
	end

	-- Bulletproof arcade DrivePlaneVelocity (Y axis free for gravity & beveled SpeedBump hops!)
	if driveVel then
		local driveActive = hasDriver and (math.abs(throttle) > 0.05 or math.abs(currentForwardSpeed) > 0.35)
		driveVel.Enabled = driveActive
		if driveActive then
			driveVel.PlaneVelocity = Vector2.new(flatLook.X * currentForwardSpeed, flatLook.Z * currentForwardSpeed)
		end
	end

	-- Speed-sensitive servo steering + clean Y-axis yaw angular velocity
	local vel = chassis.AssemblyLinearVelocity
	local planarSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local speedFrac = math.clamp(planarSpeed / GameConfig.MAX_SPEED, 0, 1)
	local steerScale = 1 - speedFrac * (1 - GameConfig.HIGH_SPEED_STEER_SCALE)
	steerHinge.TargetAngle = -steer * GameConfig.MAX_STEER_ANGLE_DEG * steerScale

	if steerAng then
		local turnActive = hasDriver and math.abs(steer) > 0.05 and planarSpeed > 0.8
		steerAng.Enabled = turnActive
		if turnActive then
			local forwardSign = if vel:Dot(flatLook) >= -0.5 then 1 else -1
			local turnRate = -steer * 2.15 * math.clamp(planarSpeed / 12, 0.35, 1.0) * steerScale * forwardSign
			steerAng.AngularVelocity = Vector3.new(0, turnRate, 0)
		end
	end

	-- Subtle leaning into turns while staying firmly upright
	local leanRad = math.rad(-steer * GameConfig.MAX_TURN_LEAN_DEG * speedFrac)
	local right = flatLook:Cross(Vector3.yAxis)
	local leanUp = (Vector3.yAxis * math.cos(leanRad) + right * math.sin(leanRad)).Unit
	uprightStabilizer.PrimaryAxis = leanUp

	-- Sync planar CurrentSpeed attribute for HUDs & tests
	bike:SetAttribute(NetContract.BikeAttributes.CurrentSpeed, math.floor(planarSpeed * 10 + 0.5) / 10)
end)
