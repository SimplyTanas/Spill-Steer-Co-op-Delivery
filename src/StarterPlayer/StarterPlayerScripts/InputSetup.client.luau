--!strict
-- StarterPlayerScripts/InputSetup.client.luau
-- Wires Input Action System (InputContext/InputAction/InputBinding) + keyboard/mouse counter-inertia
-- and sends validated actions to the server via NetContract remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local localPlayer = Players.LocalPlayer

-- Exposed UI/client bridge via Attribute on Player so HUD buttons & InputSetup stay decoupled
local function ensureSharedInputAttrs()
	if localPlayer:GetAttribute("TraySliderAxis") == nil then
		localPlayer:SetAttribute("TraySliderAxis", 0)
	end
	if localPlayer:GetAttribute("SoloViewMode") == nil then
		localPlayer:SetAttribute("SoloViewMode", "Combined") -- "Combined" | "Driver" | "Passenger"
	end
end
ensureSharedInputAttrs()

local function isSoloMode(): boolean
	return gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
end

local function isDriver(): boolean
	if isSoloMode() then
		return true
	end
	local uid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	return uid == localPlayer.UserId
end

local function isPassenger(): boolean
	if isSoloMode() then
		return true
	end
	local uid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	return uid == localPlayer.UserId
end

local lastCycleTime = 0
local lastPhoneToggleTime = 0
local lastOrderActionTime = 0

local function cycleSoloView()
	if not isSoloMode() then
		return
	end
	local now = os.clock()
	if now - lastCycleTime < 0.15 then
		return
	end
	lastCycleTime = now
	local cur = localPlayer:GetAttribute("SoloViewMode")
	local nextMode = "Combined"
	if cur == "Combined" then
		nextMode = "Driver"
	elseif cur == "Driver" then
		nextMode = "Passenger"
	else
		nextMode = "Combined"
	end
	localPlayer:SetAttribute("SoloViewMode", nextMode)
end

local function togglePhone()
	if not isPassenger() then
		return
	end
	local now = os.clock()
	if now - lastPhoneToggleTime < 0.15 then
		return
	end
	lastPhoneToggleTime = now
	local curOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	remotes.TogglePhone:FireServer({ isOpen = not curOpen })
end

local function fireCallout(id: string)
	if not isPassenger() then
		return
	end
	remotes.TriggerCallout:FireServer({ calloutId = id })
end

local function fireHorn(active: boolean)
	if not isDriver() then
		return
	end
	remotes.DriverHorn:FireServer({ active = active })
end

local function fireReset()
	if not isDriver() and not isPassenger() then
		return
	end
	remotes.ResetBikeUpright:FireServer({})
end

local function fireNearestOrderAction()
	local now = os.clock()
	if now - lastOrderActionTime < 0.25 then
		return
	end
	lastOrderActionTime = now
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase == NetContract.OrderPhase.Idle or phase == NetContract.OrderPhase.Delivered then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.AcceptOrder })
	elseif phase == NetContract.OrderPhase.InTransit then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.DeliverOrder })
	end
end

-- Create InputContext + InputActions + InputBindings (modern Input Action System)
local inputFolder = localPlayer:FindFirstChild("SpillSteerInputs")
if inputFolder then
	inputFolder:Destroy()
end
local okCtx, ctx = pcall(function()
	local c = Instance.new("InputContext")
	c.Name = "SpillSteerInputs"
	c.Parent = localPlayer
	return c
end)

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
			if onReleased then
				action.Released:Connect(onReleased)
			end
		end)
	end
end

-- Track Q/E & Mouse hold safely for continuous balance control
local qHeld = false
local eHeld = false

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

-- Keyboard fallback ensures keys respond immediately even if PlayerScriptsUseInputActionSystem isn't Enabled in Place Properties
UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	local kc = input.KeyCode
	if kc == GameConfig.KEYBINDS.SwitchSoloView then
		if not UserInputService:GetFocusedTextBox() then
			cycleSoloView()
		end
		return
	end
	if gp then
		return
	end
	if kc == GameConfig.KEYBINDS.BalanceLeft then
		qHeld = true
	elseif kc == GameConfig.KEYBINDS.BalanceRight then
		eHeld = true
	elseif kc == GameConfig.KEYBINDS.Horn then
		fireHorn(true)
	elseif kc == GameConfig.KEYBINDS.TogglePhone then
		togglePhone()
	elseif kc == GameConfig.KEYBINDS.ResetBike then
		fireReset()
	elseif kc == GameConfig.KEYBINDS.Interact then
		fireNearestOrderAction()
	elseif kc == GameConfig.CALLOUTS.LEFT.keybind then
		fireCallout("LEFT")
	elseif kc == GameConfig.CALLOUTS.RIGHT.keybind then
		fireCallout("RIGHT")
	elseif kc == GameConfig.CALLOUTS.SLOW.keybind then
		fireCallout("SLOW")
	elseif kc == GameConfig.CALLOUTS.SPILL.keybind then
		fireCallout("SPILL")
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	local kc = input.KeyCode
	if kc == GameConfig.KEYBINDS.BalanceLeft then
		qHeld = false
	elseif kc == GameConfig.KEYBINDS.BalanceRight then
		eHeld = false
	elseif kc == GameConfig.KEYBINDS.Horn then
		fireHorn(false)
	end
end)

-- Continuous balance stream (~30 Hz) combining Q/E keys, HUD slider attribute, and right-mouse/delta sway
local sendAccum = 0
RunService.RenderStepped:Connect(function(dt: number)
	if not isPassenger() then
		return
	end
	sendAccum += dt
	if sendAccum < 1 / 30 then
		return
	end
	sendAccum = 0

	local kbAxis = 0
	if qHeld or UserInputService:IsKeyDown(GameConfig.KEYBINDS.BalanceLeft) then
		kbAxis -= 1
	end
	if eHeld or UserInputService:IsKeyDown(GameConfig.KEYBINDS.BalanceRight) then
		kbAxis += 1
	end

	local sliderAxis = (localPlayer:GetAttribute("TraySliderAxis") or 0) :: number
	local mouseAxis = 0
	if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		mouseAxis = math.clamp(UserInputService:GetMouseDelta().X * GameConfig.MOUSE_DELTA_SENSITIVITY * 4, -1, 1)
	end

	local totalAxis = math.clamp(kbAxis + sliderAxis + mouseAxis, -1, 1)
	if math.abs(totalAxis) > 0.005 then
		remotes.PassengerBalanceInput:FireServer({ inputAxis = totalAxis })
	end
end)
