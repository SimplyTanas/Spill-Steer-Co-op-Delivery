--!strict
-- StarterPlayerScripts/DriverHUD.client.luau
-- Driver HUD: Speed, Horn, Reset, Order Status, Quick Callout flashing arrows & banners.
-- STRICT ASYMMETRIC RULE: NO minimap, NO radar, NO customer marker, NO navigation arrows to destination!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local AudioClient = require(script.Parent:WaitForChild("AudioClient"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local testCourse = workspace:WaitForChild(GameConfig.ZONES.CourseFolder)
local pickupZone = testCourse:WaitForChild(GameConfig.ZONES.PickupPart) :: BasePart
local dropoffZone = testCourse:WaitForChild(GameConfig.ZONES.DropoffPart) :: BasePart
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "DriverHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 10
gui.Parent = playerGui

local function addCorner(inst: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thick: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

-- Top-Center Order Status Chip (Phase & Timer only — ZERO destination directions!)
local statusBar = Instance.new("Frame")
statusBar.Name = "OrderStatusBar"
statusBar.AnchorPoint = Vector2.new(0.5, 0)
statusBar.Position = UDim2.new(0.41, 0, 0, 12)
statusBar.Size = UDim2.fromOffset(232, 42)
statusBar.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
statusBar.BackgroundTransparency = 0.12
statusBar.Parent = gui
addCorner(statusBar, 12)
addStroke(statusBar, Color3.fromRGB(245, 200, 95), 2)

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "OrderStatusLabel"
statusLabel.Size = UDim2.new(1, -16, 1, 0)
statusLabel.Position = UDim2.fromOffset(8, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextColor3 = Color3.fromRGB(255, 248, 224)
statusLabel.TextSize = 15
statusLabel.Text = "Chờ nhận đơn • 0.0s"
statusLabel.Parent = statusBar

-- Bottom-Left Driver Instrument Cluster (Speed + Horn + Reset)
local dash = Instance.new("Frame")
dash.Name = "DriverDashboard"
dash.AnchorPoint = Vector2.new(0, 1)
dash.Position = UDim2.new(0, 16, 1, -16)
dash.Size = UDim2.fromOffset(240, 128)
dash.BackgroundColor3 = Color3.fromRGB(26, 28, 34)
dash.BackgroundTransparency = 0.1
dash.Parent = gui
addCorner(dash, 14)
addStroke(dash, Color3.fromRGB(52, 199, 105), 2.5)

local roleTag = Instance.new("TextLabel")
roleTag.Name = "DriverRoleBadge"
roleTag.Size = UDim2.fromOffset(108, 22)
roleTag.Position = UDim2.fromOffset(10, 8)
roleTag.BackgroundColor3 = Color3.fromRGB(34, 168, 84)
roleTag.Font = Enum.Font.GothamBold
roleTag.TextSize = 11
roleTag.TextColor3 = Color3.new(1, 1, 1)
roleTag.Text = "TÀI XẾ (NO MAP)"
roleTag.Parent = dash
addCorner(roleTag, 6)

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "SpeedLabel"
speedLabel.Size = UDim2.fromOffset(120, 44)
speedLabel.Position = UDim2.fromOffset(12, 34)
speedLabel.BackgroundTransparency = 1
speedLabel.Font = Enum.Font.GothamBlack
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.TextColor3 = Color3.fromRGB(255, 232, 140)
speedLabel.TextSize = 32
speedLabel.Text = "0"
speedLabel.Parent = dash

local speedUnit = Instance.new("TextLabel")
speedUnit.Size = UDim2.fromOffset(110, 22)
speedUnit.Position = UDim2.fromOffset(92, 42)
speedUnit.BackgroundTransparency = 1
speedUnit.Font = Enum.Font.GothamMedium
speedUnit.TextXAlignment = Enum.TextXAlignment.Left
speedUnit.TextColor3 = Color3.fromRGB(190, 196, 208)
speedUnit.TextSize = 12
speedUnit.Text = "studs/s"
speedUnit.Parent = dash

local leanLabel = Instance.new("TextLabel")
leanLabel.Name = "BikeLeanLabel"
leanLabel.Size = UDim2.fromOffset(132, 18)
leanLabel.Position = UDim2.fromOffset(92, 62)
leanLabel.BackgroundTransparency = 1
leanLabel.Font = Enum.Font.GothamBold
leanLabel.TextXAlignment = Enum.TextXAlignment.Left
leanLabel.TextColor3 = Color3.fromRGB(125, 211, 252)
leanLabel.TextSize = 11
leanLabel.Text = "Nghiêng: 0°"
leanLabel.Parent = dash

local puddleWarn = Instance.new("TextLabel")
puddleWarn.Name = "HydroplaneBadge"
puddleWarn.AnchorPoint = Vector2.new(1, 0)
puddleWarn.Position = UDim2.new(1, -10, 0, 8)
puddleWarn.Size = UDim2.fromOffset(94, 22)
puddleWarn.BackgroundColor3 = Color3.fromRGB(14, 165, 233)
puddleWarn.Font = Enum.Font.GothamBlack
puddleWarn.TextSize = 10
puddleWarn.TextColor3 = Color3.new(1, 1, 1)
puddleWarn.Text = "TRƠN TRƯỢT!"
puddleWarn.Visible = false
puddleWarn.Parent = dash
addCorner(puddleWarn, 6)

local hornBtn = Instance.new("TextButton")
hornBtn.Name = "HornButton"
hornBtn.Size = UDim2.fromOffset(104, 34)
hornBtn.Position = UDim2.fromOffset(12, 84)
hornBtn.BackgroundColor3 = Color3.fromRGB(245, 166, 35)
hornBtn.Font = Enum.Font.GothamBold
hornBtn.TextSize = 13
hornBtn.TextColor3 = Color3.fromRGB(32, 22, 10)
hornBtn.Text = "CÒI [H]"
hornBtn.Parent = dash
addCorner(hornBtn, 8)

local resetBtn = Instance.new("TextButton")
resetBtn.Name = "ResetBikeButton"
resetBtn.Size = UDim2.fromOffset(104, 34)
resetBtn.Position = UDim2.fromOffset(124, 84)
resetBtn.BackgroundColor3 = Color3.fromRGB(78, 86, 104)
resetBtn.Font = Enum.Font.GothamBold
resetBtn.TextSize = 12
resetBtn.TextColor3 = Color3.new(1, 1, 1)
resetBtn.Text = "DỰNG XE [R]"
resetBtn.Parent = dash
addCorner(resetBtn, 8)

-- Contextual Pickup / Dropoff Action Button (only shown when physically inside zone!)
local actionBtn = Instance.new("TextButton")
actionBtn.Name = "ZoneOrderButton"
actionBtn.AnchorPoint = Vector2.new(0.5, 1)
actionBtn.Position = UDim2.new(0.5, 0, 1, -156)
actionBtn.Size = UDim2.fromOffset(220, 42)
actionBtn.BackgroundColor3 = Color3.fromRGB(34, 178, 86)
actionBtn.Font = Enum.Font.GothamBlack
actionBtn.TextSize = 15
actionBtn.TextColor3 = Color3.new(1, 1, 1)
actionBtn.Text = "[F] NHẬN ĐƠN PHỞ!"
actionBtn.Visible = false
actionBtn.Parent = gui
addCorner(actionBtn, 10)
addStroke(actionBtn, Color3.new(1, 1, 1), 2)

-- Flashing Quick Callout Banner & Big Directional Arrow (from Passenger)
local calloutBanner = Instance.new("Frame")
calloutBanner.Name = "CalloutBanner"
calloutBanner.AnchorPoint = Vector2.new(0.5, 0)
calloutBanner.Position = UDim2.new(0.5, 0, 0, 68)
calloutBanner.Size = UDim2.fromOffset(360, 74)
calloutBanner.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
calloutBanner.Visible = false
calloutBanner.Parent = gui
addCorner(calloutBanner, 16)
local calloutStroke = Instance.new("UIStroke")
calloutStroke.Color = Color3.new(1, 1, 1)
calloutStroke.Thickness = 3.5
calloutStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
calloutStroke.Parent = calloutBanner

local calloutArrow = Instance.new("TextLabel")
calloutArrow.Name = "CalloutArrow"
calloutArrow.Size = UDim2.fromOffset(64, 64)
calloutArrow.Position = UDim2.fromOffset(10, 5)
calloutArrow.BackgroundTransparency = 1
calloutArrow.Font = Enum.Font.GothamBlack
calloutArrow.TextColor3 = Color3.new(1, 1, 1)
calloutArrow.TextSize = 44
calloutArrow.Text = "◄"
calloutArrow.Parent = calloutBanner

local calloutText = Instance.new("TextLabel")
calloutText.Name = "CalloutText"
calloutText.Size = UDim2.new(1, -86, 1, -8)
calloutText.Position = UDim2.fromOffset(76, 4)
calloutText.BackgroundTransparency = 1
calloutText.Font = Enum.Font.GothamBlack
calloutText.TextColor3 = Color3.new(1, 1, 1)
calloutText.TextSize = 26
calloutText.TextXAlignment = Enum.TextXAlignment.Left
calloutText.Text = ""
calloutText.Parent = calloutBanner

-- Big Side Flashing Arrows for LEFT / RIGHT
local leftFlashArrow = Instance.new("TextLabel")
leftFlashArrow.Name = "LeftFlashArrow"
leftFlashArrow.AnchorPoint = Vector2.new(0, 0.5)
leftFlashArrow.Position = UDim2.new(0, 24, 0.45, 0)
leftFlashArrow.Size = UDim2.fromOffset(100, 100)
leftFlashArrow.BackgroundTransparency = 1
leftFlashArrow.Font = Enum.Font.GothamBlack
leftFlashArrow.TextColor3 = Color3.fromRGB(56, 189, 248)
leftFlashArrow.TextStrokeTransparency = 0
leftFlashArrow.TextSize = 86
leftFlashArrow.Text = "⬅"
leftFlashArrow.Visible = false
leftFlashArrow.Parent = gui

local rightFlashArrow = Instance.new("TextLabel")
rightFlashArrow.Name = "RightFlashArrow"
rightFlashArrow.AnchorPoint = Vector2.new(1, 0.5)
rightFlashArrow.Position = UDim2.new(1, -24, 0.45, 0)
rightFlashArrow.Size = UDim2.fromOffset(100, 100)
rightFlashArrow.BackgroundTransparency = 1
rightFlashArrow.Font = Enum.Font.GothamBlack
rightFlashArrow.TextColor3 = Color3.fromRGB(56, 189, 248)
rightFlashArrow.TextStrokeTransparency = 0
rightFlashArrow.TextSize = 86
rightFlashArrow.Text = "➡"
rightFlashArrow.Visible = false
rightFlashArrow.Parent = gui

-- Wire button actions
hornBtn.MouseButton1Down:Connect(function()
	remotes.DriverHorn:FireServer({ active = true })
end)
hornBtn.MouseButton1Up:Connect(function()
	remotes.DriverHorn:FireServer({ active = false })
end)
resetBtn.Activated:Connect(function()
	remotes.ResetBikeUpright:FireServer({})
end)
actionBtn.Activated:Connect(function()
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase == NetContract.OrderPhase.Idle or phase == NetContract.OrderPhase.Delivered then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.AcceptOrder })
	elseif phase == NetContract.OrderPhase.InTransit then
		remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.DeliverOrder })
	end
end)

-- Receive CalloutBroadcast -> Flash banner + arrows + play AudioClient SFX!
local activeCalloutEnd = 0
local activeCalloutId = ""

remotes.CalloutBroadcast.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" or type(payload.calloutId) ~= "string" then
		return
	end
	local def = GameConfig.CALLOUTS[payload.calloutId]
	if not def then
		return
	end

	activeCalloutId = def.id
	activeCalloutEnd = os.clock() + def.duration

	calloutBanner.BackgroundColor3 = def.color
	calloutText.Text = payload.text or def.text
	if def.id == "LEFT" then
		calloutArrow.Text = "⬅"
		calloutText.TextColor3 = Color3.fromRGB(15, 23, 42)
		calloutArrow.TextColor3 = Color3.fromRGB(15, 23, 42)
	elseif def.id == "RIGHT" then
		calloutArrow.Text = "➡"
		calloutText.TextColor3 = Color3.fromRGB(15, 23, 42)
		calloutArrow.TextColor3 = Color3.fromRGB(15, 23, 42)
	elseif def.id == "SLOW" then
		calloutArrow.Text = "⬇"
		calloutText.TextColor3 = Color3.fromRGB(30, 24, 8)
		calloutArrow.TextColor3 = Color3.fromRGB(30, 24, 8)
	else
		calloutArrow.Text = "⚠"
		calloutText.TextColor3 = Color3.new(1, 1, 1)
		calloutArrow.TextColor3 = Color3.new(1, 1, 1)
	end
	calloutBanner.Visible = true
	leftFlashArrow.Visible = (def.id == "LEFT")
	rightFlashArrow.Visible = (def.id == "RIGHT")

	AudioClient.PlayCallout(def.id)
end)

local function shouldShowDriverHud(): boolean
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	if soloActive then
		local mode = localPlayer:GetAttribute("SoloViewMode")
		return mode ~= "Passenger" and mode ~= "PassengerFP"
	end
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if passengerUid == localPlayer.UserId and driverUid ~= localPlayer.UserId then
		return false
	end
	return true
end

RunService.RenderStepped:Connect(function()
	local menuOpen = localPlayer:GetAttribute("MenuOpen") == true
	local visible = (not menuOpen) and shouldShowDriverHud()
	dash.Visible = visible
	statusBar.Visible = not menuOpen
	if menuOpen then
		actionBtn.Visible = false
		calloutBanner.Visible = false
		leftFlashArrow.Visible = false
		rightFlashArrow.Visible = false
		return
	end -- compact order phase header visible for everyone

	local spd = (bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number
	speedLabel.Text = string.format("%.0f", spd)
	local leanDeg = (bike:GetAttribute("BikeLean") or 0) :: number
	local onPuddle = bike:GetAttribute("OnPuddle") == true
	leanLabel.Text = string.format("Nghiêng: %+.0f°", leanDeg)
	puddleWarn.Visible = onPuddle

	local phase = (gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase) or "Idle") :: string
	local elapsed = (gameState:GetAttribute(NetContract.GameStateAttributes.ElapsedTime) or 0) :: number
	if phase == NetContract.OrderPhase.Idle then
		statusLabel.Text = "Chờ nhận đơn • Đến Quán Phở"
		statusLabel.TextColor3 = Color3.fromRGB(162, 245, 190)
	elseif phase == NetContract.OrderPhase.InTransit then
		statusLabel.Text = string.format("Đang giao Phở! • %.1fs", elapsed)
		statusLabel.TextColor3 = Color3.fromRGB(255, 232, 128)
	else
		statusLabel.Text = string.format("Đã giao xong! • %.1fs", elapsed)
		statusLabel.TextColor3 = Color3.fromRGB(125, 211, 252)
	end

	-- Contextual zone prompt button (only visible when bike is right at the zone)
	if phase == NetContract.OrderPhase.Idle or phase == NetContract.OrderPhase.Delivered then
		local dist = (chassis.Position - pickupZone.Position).Magnitude
		actionBtn.Visible = visible and dist <= GameConfig.ZONE_INTERACT_RADIUS + 4
		actionBtn.Text = "[F] NHẬN ĐƠN PHỞ!"
		actionBtn.BackgroundColor3 = Color3.fromRGB(34, 178, 86)
	elseif phase == NetContract.OrderPhase.InTransit then
		local dist = (chassis.Position - dropoffZone.Position).Magnitude
		actionBtn.Visible = visible and dist <= GameConfig.ZONE_INTERACT_RADIUS + 4
		actionBtn.Text = "[F] GIAO PHỞ!"
		actionBtn.BackgroundColor3 = Color3.fromRGB(234, 165, 28)
	else
		actionBtn.Visible = false
	end

	-- Flash & auto-clear callout banner/arrows
	local now = os.clock()
	if activeCalloutEnd > now then
		local pulse = (math.sin(now * 16) + 1) * 0.5
		calloutStroke.Transparency = pulse * 0.65
		if activeCalloutId == "LEFT" then
			leftFlashArrow.TextTransparency = pulse * 0.55
		elseif activeCalloutId == "RIGHT" then
			rightFlashArrow.TextTransparency = pulse * 0.55
		end
	elseif calloutBanner.Visible then
		calloutBanner.Visible = false
		leftFlashArrow.Visible = false
		rightFlashArrow.Visible = false
	end
end)
