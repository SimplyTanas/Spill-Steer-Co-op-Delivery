--!strict
-- ServerScriptService/PhoBalanceServer.server.luau
-- Authoritative Pho bowl ("Tô Phở") physics, disturbance detection, Phone-open instability, and cooling.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local PhoPhysics = require(Shared:WaitForChild("PhoPhysics"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()

local bike = workspace:WaitForChild("DeliveryBike") :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart

-- Server-only BindableEvent so DeliveryLoopServer can cleanly refill/reset Pho state
local resetEvent = ServerScriptService:FindFirstChild("ResetPhoState")
if not resetEvent then
	resetEvent = Instance.new("BindableEvent")
	resetEvent.Name = "ResetPhoState"
	resetEvent.Parent = ServerScriptService
end

local state: PhoPhysics.TrayState = PhoPhysics.newState()
local passengerInputAxis = 0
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
	bike:SetAttribute(NetContract.BikeAttributes.TrayTilt, math.floor(state.tilt * 1000 + 0.5) / 1000)
	bike:SetAttribute(NetContract.BikeAttributes.PhoIntegrity, math.floor(state.integrity * 10 + 0.5) / 10)
	bike:SetAttribute(NetContract.BikeAttributes.PhoTemperature, math.floor(state.temperature * 10 + 0.5) / 10)
	bike:SetAttribute(NetContract.BikeAttributes.LastDisturbanceReason, state.lastReason)
end

local function resetPhoState()
	state = PhoPhysics.newState()
	passengerInputAxis = 0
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
	if soloActive then
		return true
	end
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	return passengerUid == 0 or player.UserId == passengerUid
end

remotes.PassengerBalanceInput.OnServerEvent:Connect(function(player: Player, payload: any)
	if not canControlPassenger(player) then
		return
	end
	if type(payload) ~= "table" or type(payload.inputAxis) ~= "number" then
		return
	end
	passengerInputAxis = PhoPhysics.clampInput(payload.inputAxis)
	lastInputTime = os.clock()
end)

remotes.TogglePhone.OnServerEvent:Connect(function(player: Player, payload: any)
	if not canControlPassenger(player) then
		return
	end
	if type(payload) ~= "table" or type(payload.isOpen) ~= "boolean" then
		return
	end
	bike:SetAttribute(NetContract.BikeAttributes.PhoneOpen, payload.isOpen)
end)

local function checkSpeedBumpProximity(pos: Vector3, planarSpeed: number, now: number): boolean
	if not speedBumpsFolder or planarSpeed < 10 then
		return false
	end
	for _, bump in ipairs(speedBumpsFolder:GetChildren()) do
		local hitTime = lastBumpModelHit[bump] or 0
		if now - hitTime > 0.8 then
			local bumpPos: Vector3? = nil
			local bumpHalfSize = Vector3.new(8.5, 2.0, 2.2)
			if bump:IsA("Model") then
				local cf, sz = bump:GetBoundingBox()
				bumpPos = cf.Position
				bumpHalfSize = sz * 0.5 + Vector3.new(0.5, 2.2, 0.8)
				local rel = cf:PointToObjectSpace(pos)
				if math.abs(rel.X) <= bumpHalfSize.X and math.abs(rel.Y) <= bumpHalfSize.Y and math.abs(rel.Z) <= bumpHalfSize.Z then
					lastBumpModelHit[bump] = now
					return true
				end
			elseif bump:IsA("BasePart") then
				local rel = bump.CFrame:PointToObjectSpace(pos)
				bumpHalfSize = bump.Size * 0.5 + Vector3.new(0.5, 2.2, 0.8)
				if math.abs(rel.X) <= bumpHalfSize.X and math.abs(rel.Y) <= bumpHalfSize.Y and math.abs(rel.Z) <= bumpHalfSize.Z then
					lastBumpModelHit[bump] = now
					return true
				end
			end
		end
	end
	return false
end

RunService.Heartbeat:Connect(function(dt: number)
	local clampedDt = math.clamp(dt, 1 / 240, 0.1)
	local now = os.clock()

	if not initialized then
		initialized = true
		prevVel = chassis.AssemblyLinearVelocity
		prevLook = chassis.CFrame.LookVector
		local fl0 = Vector3.new(prevLook.X, 0, prevLook.Z)
		prevForwardSpeed = if fl0.Magnitude > 0.01 then prevVel:Dot(fl0.Unit) else 0
		return
	end

	-- Expire stale input if client stops sending
	local activeInput = if (now - lastInputTime <= INPUT_TIMEOUT_SEC) then passengerInputAxis else 0

	local vel = chassis.AssemblyLinearVelocity
	local look = chassis.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 0.01 then
		flatLook = flatLook.Unit
	else
		flatLook = Vector3.new(0, 0, -1)
	end

	local forwardSpeed = vel:Dot(flatLook)
	local planarSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local forwardAccel = (forwardSpeed - prevForwardSpeed) / clampedDt
	local velDelta = (vel - prevVel).Magnitude
	local verticalDelta = vel.Y - prevVel.Y

	-- Signed yaw rate around Y axis
	local flatPrevLook = Vector3.new(prevLook.X, 0, prevLook.Z)
	if flatPrevLook.Magnitude < 0.01 then
		flatPrevLook = flatLook
	else
		flatPrevLook = flatPrevLook.Unit
	end
	local crossY = flatPrevLook:Cross(flatLook).Y
	local dotL = math.clamp(flatPrevLook:Dot(flatLook), -1, 1)
	local yawDelta = math.atan2(crossY, dotL)
	local yawRate = yawDelta / clampedDt

	local impulse, reason = 0, "None"
	if now >= graceUntil then
		impulse, reason = PhoPhysics.detectDisturbance(
			forwardAccel,
			planarSpeed,
			yawRate,
			verticalDelta,
			velDelta,
			altSideSign
		)
	end

	-- Guaranteed crisp SpeedBump impulse when driving fast over beveled bumps
	if now >= graceUntil and reason == "None" and checkSpeedBumpProximity(chassis.Position, planarSpeed, now) then
		local scale = math.clamp(planarSpeed / 22, 0.85, 1.55)
		impulse = altSideSign * GameConfig.DISTURBANCE_GAINS.SpeedBump * scale
		reason = "SpeedBump"
	end

	-- Per-category cooldown so a single bump/collision doesn't over-stack
	if reason ~= "None" then
		local lastT = lastReasonTime[reason] or 0
		if now - lastT < GameConfig.DISTURBANCE_THRESHOLDS.CooldownSec then
			impulse = 0
			reason = "None"
		else
			lastReasonTime[reason] = now
			altSideSign = -altSideSign -- alternate slosh direction playfully
		end
	end

	local inTransit = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase) == NetContract.OrderPhase.InTransit
	local phoneOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true

	local res = PhoPhysics.step(state, {
		dt = clampedDt,
		inTransit = inTransit,
		passengerInput = activeInput,
		phoneOpen = phoneOpen,
		disturbanceImpulse = impulse,
		disturbanceReason = reason,
	})
	state = res.state

	prevVel = vel
	prevForwardSpeed = forwardSpeed
	prevLook = look

	publishAttributes()
end)
