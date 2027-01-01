--!strict
-- ServerScriptService/PhoBalanceServer.server.luau
-- Runs real 2D coupled rigid-body tray + damped liquid slosh wave physics driven by
-- genuine bike local horizontal acceleration (braking, launch, cornering), vertical SpeedBump jounce,
-- wall collisions, and passenger 2D roll+pitch counter-tilting.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local PhoPhysics = require(Shared:WaitForChild("PhoPhysics"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()

local bike = workspace:WaitForChild("DeliveryBike") :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart

local resetEvent = ServerScriptService:FindFirstChild("ResetPhoState")
if not resetEvent then
	resetEvent = Instance.new("BindableEvent")
	resetEvent.Name = "ResetPhoState"
	resetEvent.Parent = ServerScriptService
end

local state: PhoPhysics.TrayState = PhoPhysics.newState()
local inputAxisX, inputAxisZ = 0, 0
local lastInputTime = 0
local INPUT_TIMEOUT_SEC = 0.35

local prevVel = Vector3.zero
local prevForwardSpeed = 0
local prevLook = chassis.CFrame.LookVector
local lastReasonTime: { [string]: number } = {}
local lastBumpModelHit: { [Instance]: number } = {}
local altSideSign = 1
local initialized = false
local graceUntil = os.clock() + 0.7

local speedBumpsFolder: Instance? = nil
local tc = workspace:FindFirstChild(GameConfig.ZONES.CourseFolder)
if tc then
	speedBumpsFolder = tc:FindFirstChild(GameConfig.ZONES.SpeedBumpsFolder)
end

local function publishAttributes()
	local r = function(v: number) return math.floor(v * 1000 + 0.5) / 1000 end
	bike:SetAttribute(NetContract.BikeAttributes.TrayTilt, r(state.tilt))
	bike:SetAttribute(NetContract.BikeAttributes.PhoIntegrity, math.floor(state.integrity * 10 + 0.5) / 10)
	bike:SetAttribute(NetContract.BikeAttributes.PhoTemperature, math.floor(state.temperature * 10 + 0.5) / 10)
	bike:SetAttribute(NetContract.BikeAttributes.LastDisturbanceReason, state.lastReason)
	-- Extended 2D coupled liquid physics telemetry
	bike:SetAttribute("TrayRoll", r(state.roll))
	bike:SetAttribute("TrayPitch", r(state.pitch))
	bike:SetAttribute("SloshX", r(state.sloshX))
	bike:SetAttribute("SloshZ", r(state.sloshZ))
	bike:SetAttribute("TrayBounce", r(state.bounceY))
	bike:SetAttribute("SpillDirX", r(state.spillDirX))
	bike:SetAttribute("SpillDirZ", r(state.spillDirZ))
	bike:SetAttribute("InertiaX", r(state.inertiaX))
	bike:SetAttribute("InertiaZ", r(state.inertiaZ))
end

local function resetPhoState()
	state = PhoPhysics.newState()
	inputAxisX, inputAxisZ = 0, 0
	prevVel = chassis.AssemblyLinearVelocity
	prevForwardSpeed = 0
	prevLook = chassis.CFrame.LookVector
	lastReasonTime = {}
	lastBumpModelHit = {}
	initialized = false
	graceUntil = os.clock() + 0.7
	bike:SetAttribute(NetContract.BikeAttributes.PhoneOpen, false)
	publishAttributes()
end

(resetEvent :: BindableEvent).Event:Connect(resetPhoState)
publishAttributes()

local function canControlPassenger(player: Player): boolean
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	if soloActive then return true end
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	return passengerUid == 0 or player.UserId == passengerUid
end

remotes.PassengerBalanceInput.OnServerEvent:Connect(function(player: Player, payload: any)
	if not canControlPassenger(player) then return end
	if type(payload) ~= "table" or type(payload.inputAxis) ~= "number" then return end
	inputAxisX = PhoPhysics.clampInput(payload.inputAxis)
	if type(payload.inputAxisZ) == "number" then
		inputAxisZ = PhoPhysics.clampInput(payload.inputAxisZ)
	else
		inputAxisZ = 0
	end
	lastInputTime = os.clock()
end)

remotes.TogglePhone.OnServerEvent:Connect(function(player: Player, payload: any)
	if not canControlPassenger(player) then return end
	if type(payload) ~= "table" or type(payload.isOpen) ~= "boolean" then return end
	bike:SetAttribute(NetContract.BikeAttributes.PhoneOpen, payload.isOpen)
end)

local function checkSpeedBumpProximity(pos: Vector3, planarSpeed: number, now: number): boolean
	if not speedBumpsFolder or planarSpeed < 9 then return false end
	for _, bump in ipairs(speedBumpsFolder:GetChildren()) do
		local hitTime = lastBumpModelHit[bump] or 0
		if now - hitTime > 0.75 then
			if bump:IsA("Model") then
				local cf, sz = bump:GetBoundingBox()
				local half = sz * 0.5 + Vector3.new(0.5, 2.5, 1.0)
				local rel = cf:PointToObjectSpace(pos)
				if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
					lastBumpModelHit[bump] = now
					return true
				end
			elseif bump:IsA("BasePart") then
				local rel = bump.CFrame:PointToObjectSpace(pos)
				local half = bump.Size * 0.5 + Vector3.new(0.5, 2.5, 1.0)
				if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
					lastBumpModelHit[bump] = now
					return true
				end
			end
		end
	end
	return false
end

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.clamp(dt, 1 / 240, 0.08)
	local now = os.clock()

	if not initialized then
		initialized = true
		prevVel = chassis.AssemblyLinearVelocity
		prevLook = chassis.CFrame.LookVector
		local fl0 = Vector3.new(prevLook.X, 0, prevLook.Z)
		prevForwardSpeed = if fl0.Magnitude > 0.01 then prevVel:Dot(fl0.Unit) else 0
		return
	end

	local activeX = if (now - lastInputTime <= INPUT_TIMEOUT_SEC) then inputAxisX else 0
	local activeZ = if (now - lastInputTime <= INPUT_TIMEOUT_SEC) then inputAxisZ else 0

	local vel = chassis.AssemblyLinearVelocity
	local look = chassis.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	local flatRight = flatLook:Cross(Vector3.yAxis).Unit

	local forwardSpeed = vel:Dot(flatLook)
	local planarSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local worldAccel = (vel - prevVel) / clampedDt
	local forwardAccel = (forwardSpeed - prevForwardSpeed) / clampedDt
	local velDelta = (vel - prevVel).Magnitude
	local verticalDelta = vel.Y - prevVel.Y

	-- Real local acceleration components for D'Alembert broth sloshing!
	local rawAccelX = worldAccel:Dot(flatRight) -- +right
	local rawAccelZ = -forwardAccel -- +backward (positive during hard braking so broth surges -Z forward!)

	local flatPrevLook = Vector3.new(prevLook.X, 0, prevLook.Z)
	flatPrevLook = if flatPrevLook.Magnitude > 0.01 then flatPrevLook.Unit else flatLook
	local crossY = flatPrevLook:Cross(flatLook).Y
	local dotL = math.clamp(flatPrevLook:Dot(flatLook), -1, 1)
	local yawRate = math.atan2(crossY, dotL) / clampedDt

	local impulseX, impulseZ, verticalImp = 0, 0, 0
	local reason = "None"
	local accelX, accelZ = 0, 0

	if now >= graceUntil then
		accelX = math.clamp(rawAccelX, -65, 65)
		accelZ = math.clamp(rawAccelZ, -65, 65)

		local imp, detReason = PhoPhysics.detectDisturbance(
			forwardAccel, planarSpeed, yawRate, verticalDelta, velDelta, altSideSign
		)
		reason = detReason
		if detReason == "Collision" then
			impulseX = altSideSign * math.abs(imp) * 0.75
			impulseZ = -math.abs(imp) * 0.85
			verticalImp = 4.2
		elseif detReason == "SpeedBump" then
			impulseX = altSideSign * math.abs(imp) * 0.55
			impulseZ = -math.abs(imp) * 0.90
			verticalImp = 5.5
		elseif detReason == "HardBrake" then
			impulseX = altSideSign * math.abs(imp) * 0.30
			impulseZ = -math.abs(imp) * 0.85 -- broth surges FORWARD toward driver!
		elseif detReason == "SharpTurn" then
			impulseX = imp * 0.85
		end

		if reason == "None" and checkSpeedBumpProximity(chassis.Position, planarSpeed, now) then
			local scale = math.clamp(planarSpeed / 20, 0.85, 1.65)
			impulseX = altSideSign * GameConfig.DISTURBANCE_GAINS.SpeedBump * 0.55 * scale
			impulseZ = -GameConfig.DISTURBANCE_GAINS.SpeedBump * 0.85 * scale
			verticalImp = 4.8 * scale
			reason = "SpeedBump"
		end

		if reason ~= "None" then
			local lastT = lastReasonTime[reason] or 0
			if now - lastT < GameConfig.DISTURBANCE_THRESHOLDS.CooldownSec then
				impulseX, impulseZ, verticalImp = 0, 0, 0
				reason = "None"
			else
				lastReasonTime[reason] = now
				altSideSign = -altSideSign
			end
		end
	end

	local inTransit = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase) == NetContract.OrderPhase.InTransit
	local phoneOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	local dishId = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	local dishSpec = DishCatalog.get(dishId)

	local res = PhoPhysics.step(state, {
		dt = clampedDt,
		inTransit = inTransit,
		passengerInput = activeX,
		passengerInputZ = activeZ,
		phoneOpen = phoneOpen,
		dish = dishSpec,
		bikeSpeed = planarSpeed,
		simTime = now,
		accelX = accelX,
		accelZ = accelZ,
		verticalImpulse = verticalImp,
		disturbanceImpulse = impulseX,
		disturbanceImpulseZ = impulseZ,
		disturbanceReason = reason,
	})
	state = res.state

	prevVel = vel
	prevForwardSpeed = forwardSpeed
	prevLook = look

	publishAttributes()
end)
