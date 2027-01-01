--!strict
-- ServerScriptService/DeliveryLoopServer.server.luau
-- Manages Pickup -> InTransit -> Dropoff -> 1-5 Star Rating -> RestartRun loop.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local RatingCalculator = require(Shared:WaitForChild("RatingCalculator"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))
local BikeCatalog = require(Shared:WaitForChild("BikeCatalog"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()

local bike = workspace:WaitForChild("DeliveryBike") :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local testCourse = workspace:WaitForChild(GameConfig.ZONES.CourseFolder)
local pickupZone = testCourse:WaitForChild(GameConfig.ZONES.PickupPart) :: BasePart
local dropoffZone = testCourse:WaitForChild(GameConfig.ZONES.DropoffPart) :: BasePart
local pickupPrompt = pickupZone:FindFirstChildOfClass("ProximityPrompt")
local dropoffPrompt = dropoffZone:FindFirstChildOfClass("ProximityPrompt")

local resetPhoEvent = ServerScriptService:WaitForChild("ResetPhoState") :: BindableEvent

local BIKE_SPAWN_CF = CFrame.new(0, 2.0, -4)
local orderStartClock = 0

local function setDish(dishId: string)
	local spec = DishCatalog.get(dishId)
	gameState:SetAttribute("CurrentDishId", spec.id)
	gameState:SetAttribute("DishName", spec.name)
	gameState:SetAttribute("DishDifficulty", spec.difficultyStars)
	bike:SetAttribute("CurrentDishId", spec.id)
	bike:SetAttribute("DishName", spec.name)
	bike:SetAttribute("DishDifficulty", spec.difficultyStars)
end

setDish("PHO")

local function setBike(bikeId: string)
	local bSpec = BikeCatalog.get(bikeId)
	gameState:SetAttribute("ActiveBikeId", bSpec.id)
	bike:SetAttribute("ActiveBikeId", bSpec.id)
	bike:SetAttribute("ActiveBikeName", bSpec.name)
	bike:SetAttribute("ActiveBikeEngine", bSpec.engineLabel)
end

setBike("DREAM")

-- Hook Showroom ProximityPrompts so walking up to any of the 5 bikes switches immediately!
local showroom = workspace:FindFirstChild("BikeShowroom")
if showroom then
	for _, d in ipairs(showroom:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Name == "SelectBikePrompt" then
			d.Triggered:Connect(function(_player)
				local bid = d:GetAttribute("BikeId")
				if type(bid) == "string" then
					setBike(bid)
				end
			end)
		end
	end
end

local function setPhase(phase: string)
	gameState:SetAttribute(NetContract.GameStateAttributes.OrderPhase, phase)
	if pickupPrompt then
		pickupPrompt.Enabled = (phase == NetContract.OrderPhase.Idle or phase == NetContract.OrderPhase.Delivered)
	end
	if dropoffPrompt then
		dropoffPrompt.Enabled = (phase == NetContract.OrderPhase.InTransit)
	end
end

local function isWithinZone(player: Player?, zone: BasePart): boolean
	local maxDist = GameConfig.ZONE_INTERACT_RADIUS + 4 -- generous for motorbike chassis
	if (chassis.Position - zone.Position).Magnitude <= maxDist then
		return true
	end
	if player and player.Character and player.Character.PrimaryPart then
		if (player.Character.PrimaryPart.Position - zone.Position).Magnitude <= maxDist then
			return true
		end
	end
	return false
end

local function acceptOrder(player: Player?, bypassRangeCheck: boolean?)
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase == NetContract.OrderPhase.InTransit then
		return
	end
	if not bypassRangeCheck and not isWithinZone(player, pickupZone) then
		return
	end

	resetPhoEvent:Fire()
	orderStartClock = os.clock()
	gameState:SetAttribute(NetContract.GameStateAttributes.OrderStartTime, orderStartClock)
	gameState:SetAttribute(NetContract.GameStateAttributes.ElapsedTime, 0)
	setPhase(NetContract.OrderPhase.InTransit)
end

local function deliverOrder(player: Player?, bypassRangeCheck: boolean?)
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase ~= NetContract.OrderPhase.InTransit then
		return
	end
	if not bypassRangeCheck and not isWithinZone(player, dropoffZone) then
		return
	end

	local speed = bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0
	if speed > GameConfig.DROPOFF_MAX_SPEED + 15 then
		-- Ask driver to slow slightly before handing off hot Pho
		return
	end

	local elapsed = math.max(0, os.clock() - orderStartClock)
	local integrity = bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or GameConfig.INTEGRITY_START
	local temperature = bike:GetAttribute(NetContract.BikeAttributes.PhoTemperature) or GameConfig.TEMP_START

	local rating = RatingCalculator.calculate(integrity, elapsed, temperature)
	local spec = DishCatalog.get(bike:GetAttribute("CurrentDishId") :: string?)
	local payout = math.floor(rating.totalScore * 100 * spec.rewardMultiplier + 0.5)
	gameState:SetAttribute(NetContract.GameStateAttributes.ElapsedTime, rating.elapsedSeconds)
	setPhase(NetContract.OrderPhase.Delivered)

	remotes.DeliveryResult:FireAllClients({
		stars = rating.stars,
		totalScore = rating.totalScore,
		integrity = rating.integrity,
		elapsedSeconds = rating.elapsedSeconds,
		temperature = rating.temperature,
		integrityScore = rating.integrityScore,
		timeScore = rating.timeScore,
		tempScore = rating.tempScore,
		dishId = spec.id,
		dishName = spec.name,
		difficultyStars = spec.difficultyStars,
		payout = payout,
		rewardMultiplier = spec.rewardMultiplier,
	})
end

local function restartRun(advanceDish: boolean?)
	-- Reset bike back to start lane facing PickupZone and refill dish
	bike:PivotTo(BIKE_SPAWN_CF)
	for _, desc in ipairs(bike:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
	if advanceDish then
		setDish(DishCatalog.nextId(bike:GetAttribute("CurrentDishId") :: string?))
	end
	bike:SetAttribute(NetContract.BikeAttributes.CurrentSpeed, 0)
	bike:SetAttribute(NetContract.BikeAttributes.PhoneOpen, false)
	resetPhoEvent:Fire()
	orderStartClock = 0
	gameState:SetAttribute(NetContract.GameStateAttributes.OrderStartTime, 0)
	gameState:SetAttribute(NetContract.GameStateAttributes.ElapsedTime, 0)
	setPhase(NetContract.OrderPhase.Idle)
end

-- Initialize state
setPhase(NetContract.OrderPhase.Idle)
gameState:SetAttribute(NetContract.GameStateAttributes.OrderStartTime, 0)
gameState:SetAttribute(NetContract.GameStateAttributes.ElapsedTime, 0)

if pickupPrompt then
	pickupPrompt.Triggered:Connect(function(player)
		acceptOrder(player, true)
	end)
end

if dropoffPrompt then
	dropoffPrompt.Triggered:Connect(function(player)
		deliverOrder(player, true)
	end)
end

remotes.OrderAction.OnServerEvent:Connect(function(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return
	end
	local action = payload.action
	if action == NetContract.OrderActionType.AcceptOrder then
		if type(payload.dishId) == "string" then
			setDish(payload.dishId)
		end
		acceptOrder(player, false)
	elseif action == NetContract.OrderActionType.DeliverOrder then
		deliverOrder(player, false)
	elseif action == NetContract.OrderActionType.RestartRun then
		restartRun(payload.advanceDish == true)
	elseif action == "SelectDish" and type(payload.dishId) == "string" then
		setDish(payload.dishId)
		resetPhoEvent:Fire()
	elseif action == "SelectBike" and type(payload.bikeId) == "string" then
		setBike(payload.bikeId)
	end
end)

RunService.Heartbeat:Connect(function(_dt: number)
	if gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase) == NetContract.OrderPhase.InTransit then
		local elapsed = math.max(0, os.clock() - orderStartClock)
		gameState:SetAttribute(NetContract.GameStateAttributes.ElapsedTime, math.floor(elapsed * 10 + 0.5) / 10)
	end
end)
