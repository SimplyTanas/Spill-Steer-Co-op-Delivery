--!strict
-- StarterPlayerScripts/InputSetup.client.luau
-- Input Action System + 2D counter-inertia (Q/E roll, Up/Down pitch, Right-Mouse 2D X+Y drag, HUD slider)
-- + Horn, Phone toggle, Reset Upright, 4 Quick Callouts, Interact, and Solo Tab View Switch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))
local BikeCatalog = require(Shared:WaitForChild("BikeCatalog"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local localPlayer = Players.LocalPlayer

if localPlayer:GetAttribute("TraySliderAxis") == nil then
	localPlayer:SetAttribute("TraySliderAxis", 0)
end
if localPlayer:GetAttribute("TraySliderAxisZ") == nil then
	localPlayer:SetAttribute("TraySliderAxisZ", 0)
end
if localPlayer:GetAttribute("SoloViewMode") == nil then
	localPlayer:SetAttribute("SoloViewMode", "PassengerFP")
end

local function isSoloMode(): boolean
	return gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
end
local function isDriver(): boolean
	if isSoloMode() then return true end
	return (bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0) == localPlayer.UserId
end
local function isPassenger(): boolean
	if isSoloMode() then return true end
	return (bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0) == localPlayer.UserId
end

local lastCycleTime, lastPhoneToggleTime, lastOrderActionTime, lastDishTime = 0, 0, 0, 0

local function cycleSoloView()
	if not isSoloMode() then return end
	local now = os.clock()
	if now - lastCycleTime < 0.15 then return end
	lastCycleTime = now
	local cur = localPlayer:GetAttribute("SoloViewMode")
	local nextMode = "PassengerFP"
	if cur == "PassengerFP" or cur == "Passenger" then
		nextMode = "DriverFP"
	elseif cur == "DriverFP" or cur == "Driver" then
		nextMode = "Combined"
	else
		nextMode = "PassengerFP"
	end
	localPlayer:SetAttribute("SoloViewMode", nextMode)
end

local lastBikeTime = 0
local function cycleBike()
	local now = os.clock()
	if now - lastBikeTime < 0.25 then return end
	lastBikeTime = now
	local cur = tostring(bike:GetAttribute("ActiveBikeId") or "DREAM")
	remotes.OrderAction:FireServer({ action = "SelectBike", bikeId = BikeCatalog.nextId(cur) })
end

local function cycleDish()
	local now = os.clock()
	if now - lastDishTime < 0.2 then return end
	lastDishTime = now
	local cur = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	local nextId = DishCatalog.nextId(cur)
	remotes.OrderAction:FireServer({ action = "SelectDish", dishId = nextId })
end

local function togglePhone()
	if not isPassenger() then return end
	local now = os.clock()
	if now - lastPhoneToggleTime < 0.15 then return end
	lastPhoneToggleTime = now
	local curOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	remotes.TogglePhone:FireServer({ isOpen = not curOpen })
end

local function fireCallout(id: string)
	if not isPassenger() then return end
	remotes.TriggerCallout:FireServer({ calloutId = id })
end

local function fireHorn(active: boolean)
	if not isDriver() then return end
	remotes.DriverHorn:FireServer({ active = active })
end

local lastKickstandTime = 0
local function fireVehicleControl(control: string, state: boolean?)
	if not isDriver() then return end
	if control == "Kickstand" then
		local now = os.clock()
		if now - lastKickstandTime < 0.2 then return end
		lastKickstandTime = now
	end
	remotes.DriverHorn:FireServer({ control = control, state = state })
end

local function fireReset()
	if not isDriver() and not isPassenger() then return end
	remotes.ResetBikeUpright:FireServer({})
end

local function fireNearestOrderAction()
	local now = os.clock()
	if now - lastOrderActionTime < 0.25 then return end
	lastOrderActionTime = now
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase == NetContract.OrderPhase.Idle or phase == NetContract.OrderPhase.Delivered then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.AcceptOrder })
	elseif phase == NetContract.OrderPhase.InTransit then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.DeliverOrder })
	end
end

local oldCtx = localPlayer:FindFirstChild("SpillSteerInputs")
if oldCtx then oldCtx:Destroy() end
local okCtx, ctx = pcall(function()
	local c = Instance.new("InputContext")
	c.Name = "SpillSteerInputs"
	c.Parent = localPlayer
	return c
end)

local qHeld, eHeld, upHeld, downHeld = false, false, false, false

local function bindAction(name: string, keyCode: Enum.KeyCode, onPressed: () -> (), onReleased: (() -> ())?)
	if okCtx and ctx then
		pcall(function()
			local action = Instance.new("InputAction")
			action.Name = name
			action.Type = Enum.InputActionType.Bool
			action.Parent = ctx
			local binding = Instance.new("InputBinding")
			binding.KeyCode = keyCode
			binding.Parent = action
			action.Pressed:Connect(onPressed)
			if onReleased then action.Released:Connect(onReleased) end
		end)
	end
end

bindAction("Horn", GameConfig.KEYBINDS.Horn, function() fireHorn(true) end, function() fireHorn(false) end)
bindAction("TogglePhone", GameConfig.KEYBINDS.TogglePhone, togglePhone)
bindAction("ResetBike", GameConfig.KEYBINDS.ResetBike, fireReset)
bindAction("SwitchSoloView", GameConfig.KEYBINDS.SwitchSoloView, cycleSoloView)
bindAction("InteractOrder", GameConfig.KEYBINDS.Interact, fireNearestOrderAction)
bindAction("Callout1", GameConfig.CALLOUTS.LEFT.keybind, function() fireCallout("LEFT") end)
bindAction("Callout2", GameConfig.CALLOUTS.RIGHT.keybind, function() fireCallout("RIGHT") end)
bindAction("Callout3", GameConfig.CALLOUTS.SLOW.keybind, function() fireCallout("SLOW") end)
bindAction("Callout4", GameConfig.CALLOUTS.SPILL.keybind, function() fireCallout("SPILL") end)
bindAction("BalanceLeft", GameConfig.KEYBINDS.BalanceLeft, function() qHeld = true end, function() qHeld = false end)
bindAction("BalanceRight", GameConfig.KEYBINDS.BalanceRight, function() eHeld = true end, function() eHeld = false end)
bindAction("BalanceForward", Enum.KeyCode.Up, function() upHeld = true end, function() upHeld = false end)
bindAction("BalanceBack", Enum.KeyCode.Down, function() downHeld = true end, function() downHeld = false end)
bindAction("Handbrake", GameConfig.KEYBINDS.Handbrake or Enum.KeyCode.Space, function() fireVehicleControl("Handbrake", true) end, function() fireVehicleControl("Handbrake", false) end)
bindAction("Boost", GameConfig.KEYBINDS.Boost or Enum.KeyCode.LeftShift, function() fireVehicleControl("Boost", true) end, function() fireVehicleControl("Boost", false) end)
bindAction("Kickstand", GameConfig.KEYBINDS.Kickstand or Enum.KeyCode.K, function() fireVehicleControl("Kickstand", nil) end)

-- Ensure Spacebar NEVER ejects local player from DriverSeat (Space = Handbrake / Drift!)
local driverSeat = bike:WaitForChild("DriverSeat") :: VehicleSeat
local function syncJumpDisabled()
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, driverSeat.Occupant ~= hum)
	end
end
driverSeat:GetPropertyChangedSignal("Occupant"):Connect(syncJumpDisabled)
localPlayer.CharacterAdded:Connect(function() task.defer(syncJumpDisabled) end)
syncJumpDisabled()

UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	local kc = input.KeyCode
	if kc == GameConfig.KEYBINDS.SwitchSoloView then
		if not UserInputService:GetFocusedTextBox() then cycleSoloView() end
		return
	end
	if kc == Enum.KeyCode.Space and not UserInputService:GetFocusedTextBox() then
		fireVehicleControl("Handbrake", true)
		return
	end
	if gp then return end
	if kc == GameConfig.KEYBINDS.BalanceLeft then qHeld = true
	elseif kc == GameConfig.KEYBINDS.BalanceRight then eHeld = true
	elseif kc == Enum.KeyCode.Up then upHeld = true
	elseif kc == Enum.KeyCode.Down then downHeld = true
	elseif kc == Enum.KeyCode.LeftShift or kc == Enum.KeyCode.RightShift then fireVehicleControl("Boost", true)
	elseif kc == Enum.KeyCode.K then fireVehicleControl("Kickstand", nil)
	elseif kc == GameConfig.KEYBINDS.Horn then fireHorn(true)
	elseif kc == GameConfig.KEYBINDS.TogglePhone then togglePhone()
	elseif kc == GameConfig.KEYBINDS.ResetBike then fireReset()
	elseif kc == Enum.KeyCode.N then cycleDish()
	elseif kc == Enum.KeyCode.B then cycleBike()
	elseif kc == GameConfig.KEYBINDS.Interact then fireNearestOrderAction()
	elseif kc == GameConfig.CALLOUTS.LEFT.keybind then fireCallout("LEFT")
	elseif kc == GameConfig.CALLOUTS.RIGHT.keybind then fireCallout("RIGHT")
	elseif kc == GameConfig.CALLOUTS.SLOW.keybind then fireCallout("SLOW")
	elseif kc == GameConfig.CALLOUTS.SPILL.keybind then fireCallout("SPILL") end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	local kc = input.KeyCode
	if kc == GameConfig.KEYBINDS.BalanceLeft then qHeld = false
	elseif kc == GameConfig.KEYBINDS.BalanceRight then eHeld = false
	elseif kc == Enum.KeyCode.Up then upHeld = false
	elseif kc == Enum.KeyCode.Down then downHeld = false
	elseif kc == Enum.KeyCode.Space then fireVehicleControl("Handbrake", false)
	elseif kc == Enum.KeyCode.LeftShift or kc == Enum.KeyCode.RightShift then fireVehicleControl("Boost", false)
	elseif kc == GameConfig.KEYBINDS.Horn then fireHorn(false) end
end)

local sendAccum = 0
RunService.RenderStepped:Connect(function(dt: number)
	if not isPassenger() then return end
	sendAccum += dt
	if sendAccum < 1 / 30 then return end
	sendAccum = 0

	local kbX, kbZ = 0, 0
	if qHeld or UserInputService:IsKeyDown(GameConfig.KEYBINDS.BalanceLeft) then kbX -= 1 end
	if eHeld or UserInputService:IsKeyDown(GameConfig.KEYBINDS.BalanceRight) then kbX += 1 end
	if upHeld or UserInputService:IsKeyDown(Enum.KeyCode.Up) then kbZ -= 1 end
	if downHeld or UserInputService:IsKeyDown(Enum.KeyCode.Down) then kbZ += 1 end

	local sliderX = (localPlayer:GetAttribute("TraySliderAxis") or 0) :: number
	local sliderZ = (localPlayer:GetAttribute("TraySliderAxisZ") or 0) :: number
	local mouseX, mouseZ = 0, 0
	if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local md = UserInputService:GetMouseDelta()
		mouseX = math.clamp(md.X * GameConfig.MOUSE_DELTA_SENSITIVITY * 4, -1, 1)
		mouseZ = math.clamp(md.Y * GameConfig.MOUSE_DELTA_SENSITIVITY * 4, -1, 1)
	end

	local totalX = math.clamp(kbX + sliderX + mouseX, -1, 1)
	local totalZ = math.clamp(kbZ + sliderZ + mouseZ, -1, 1)
	if math.abs(totalX) > 0.005 or math.abs(totalZ) > 0.005 then
		remotes.PassengerBalanceInput:FireServer({ inputAxis = totalX, inputAxisZ = totalZ })
	end
end)
