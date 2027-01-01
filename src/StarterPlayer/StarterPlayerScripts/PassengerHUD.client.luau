--!strict
-- StarterPlayerScripts/PassengerHUD.client.luau
-- Passenger HUD: Tray balance gauge/slider (Q/E + Mouse), Phone/Minimap toggle (M) with drain warning,
-- 4 Vietnamese Quick Callout buttons, and 1-5 Star Delivery Result modal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))
local AudioClient = require(script.Parent:WaitForChild("AudioClient"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local testCourse = workspace:WaitForChild(GameConfig.ZONES.CourseFolder)
local roadSegments = testCourse:WaitForChild(GameConfig.ZONES.RoadSegmentsFolder)
local speedBumps = testCourse:WaitForChild(GameConfig.ZONES.SpeedBumpsFolder)
local pickupZone = testCourse:WaitForChild(GameConfig.ZONES.PickupPart) :: BasePart
local dropoffZone = testCourse:WaitForChild(GameConfig.ZONES.DropoffPart) :: BasePart

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "PassengerHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 12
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

local REASON_LABELS = {
	None = "Ổn định",
	HardBrake = "Phanh gấp!",
	SharpTurn = "Cua gắt!",
	SpeedBump = "Gờ giảm tốc!",
	Collision = "Va chạm!",
}

-- Container for Passenger-only controls (hidden during Driver View in Solo Mode)
local passRoot = Instance.new("Frame")
passRoot.Name = "PassengerRoot"
passRoot.Size = UDim2.fromScale(1, 1)
passRoot.BackgroundTransparency = 1
passRoot.Parent = gui

--// 1. Bottom-Center Tray Balance Gauge + Interactive Slider + Pho Metrics
local trayPanel = Instance.new("Frame")
trayPanel.Name = "TrayBalancePanel"
trayPanel.AnchorPoint = Vector2.new(0.5, 1)
trayPanel.Position = UDim2.new(0.5, 0, 1, -16)
trayPanel.Size = UDim2.fromOffset(370, 128)
trayPanel.BackgroundColor3 = Color3.fromRGB(28, 26, 32)
trayPanel.BackgroundTransparency = 0.08
trayPanel.Parent = passRoot
addCorner(trayPanel, 14)
addStroke(trayPanel, Color3.fromRGB(238, 178, 66), 2.5)

local trayHeader = Instance.new("TextLabel")
trayHeader.Name = "TrayHeader"
trayHeader.Size = UDim2.new(1, -20, 0, 22)
trayHeader.Position = UDim2.fromOffset(10, 6)
trayHeader.BackgroundTransparency = 1
trayHeader.Font = Enum.Font.GothamBold
trayHeader.TextSize = 13
trayHeader.TextColor3 = Color3.fromRGB(255, 224, 142)
trayHeader.TextXAlignment = Enum.TextXAlignment.Left
trayHeader.Text = "CÂN BẰNG TÔ PHỞ  [Q / E / Kéo chuột]"
trayHeader.Parent = trayPanel

local reasonBadge = Instance.new("TextLabel")
reasonBadge.Name = "DisturbanceBadge"
reasonBadge.AnchorPoint = Vector2.new(1, 0)
reasonBadge.Position = UDim2.new(1, -10, 0, 7)
reasonBadge.Size = UDim2.fromOffset(102, 20)
reasonBadge.BackgroundColor3 = Color3.fromRGB(64, 70, 84)
reasonBadge.Font = Enum.Font.GothamBold
reasonBadge.TextSize = 11
reasonBadge.TextColor3 = Color3.fromRGB(235, 240, 250)
reasonBadge.Text = "Ổn định"
reasonBadge.Parent = trayPanel
addCorner(reasonBadge, 6)

-- Balance track with red spill zones on left/right (|tilt| >= 0.75)
local track = Instance.new("Frame")
track.Name = "BalanceTrack"
track.Position = UDim2.fromOffset(48, 36)
track.Size = UDim2.fromOffset(274, 24)
track.BackgroundColor3 = Color3.fromRGB(52, 56, 66)
track.Parent = trayPanel
addCorner(track, 10)

local leftDanger = Instance.new("Frame")
leftDanger.Size = UDim2.new(0.125, 0, 1, 0)
leftDanger.BackgroundColor3 = Color3.fromRGB(220, 52, 52)
leftDanger.Parent = track
addCorner(leftDanger, 8)

local rightDanger = Instance.new("Frame")
rightDanger.AnchorPoint = Vector2.new(1, 0)
rightDanger.Position = UDim2.fromScale(1, 0)
rightDanger.Size = UDim2.new(0.125, 0, 1, 0)
rightDanger.BackgroundColor3 = Color3.fromRGB(220, 52, 52)
rightDanger.Parent = track
addCorner(rightDanger, 8)

local centerLine = Instance.new("Frame")
centerLine.AnchorPoint = Vector2.new(0.5, 0)
centerLine.Position = UDim2.fromScale(0.5, 0)
centerLine.Size = UDim2.new(0, 3, 1, 0)
centerLine.BackgroundColor3 = Color3.fromRGB(110, 240, 150)
centerLine.Parent = track

local tiltNeedle = Instance.new("Frame")
tiltNeedle.Name = "TiltNeedle"
tiltNeedle.AnchorPoint = Vector2.new(0.5, 0.5)
tiltNeedle.Position = UDim2.fromScale(0.5, 0.5)
tiltNeedle.Size = UDim2.fromOffset(18, 30)
tiltNeedle.BackgroundColor3 = Color3.fromRGB(255, 212, 92)
tiltNeedle.Parent = track
addCorner(tiltNeedle, 6)
addStroke(tiltNeedle, Color3.fromRGB(40, 28, 8), 2)

-- Tilt buttons Q / E (mouse click or touch)
local leftBtn = Instance.new("TextButton")
leftBtn.Name = "TiltLeftButton"
leftBtn.Position = UDim2.fromOffset(10, 34)
leftBtn.Size = UDim2.fromOffset(32, 28)
leftBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 220)
leftBtn.Font = Enum.Font.GothamBlack
leftBtn.TextSize = 14
leftBtn.TextColor3 = Color3.new(1, 1, 1)
leftBtn.Text = "Q"
leftBtn.Parent = trayPanel
addCorner(leftBtn, 7)

local rightBtn = Instance.new("TextButton")
rightBtn.Name = "TiltRightButton"
rightBtn.Position = UDim2.fromOffset(328, 34)
rightBtn.Size = UDim2.fromOffset(32, 28)
rightBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 220)
rightBtn.Font = Enum.Font.GothamBlack
rightBtn.TextSize = 14
rightBtn.TextColor3 = Color3.new(1, 1, 1)
rightBtn.Text = "E"
rightBtn.Parent = trayPanel
addCorner(rightBtn, 7)

-- Interactive draggable slider bar for mouse counter-inertia
local sliderBar = Instance.new("TextButton")
sliderBar.Name = "BalanceSlider"
sliderBar.Position = UDim2.fromOffset(48, 66)
sliderBar.Size = UDim2.fromOffset(274, 16)
sliderBar.BackgroundColor3 = Color3.fromRGB(42, 46, 56)
sliderBar.Text = ""
sliderBar.AutoButtonColor = false
sliderBar.Parent = trayPanel
addCorner(sliderBar, 8)

local sliderKnob = Instance.new("Frame")
sliderKnob.Name = "SliderKnob"
sliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
sliderKnob.Position = UDim2.fromScale(0.5, 0.5)
sliderKnob.Size = UDim2.fromOffset(34, 18)
sliderKnob.BackgroundColor3 = Color3.fromRGB(112, 204, 255)
sliderKnob.Parent = sliderBar
addCorner(sliderKnob, 9)

local draggingSlider = false
local function updateSliderFromX(absX: number)
	local rel = math.clamp((absX - sliderBar.AbsolutePosition.X) / math.max(1, sliderBar.AbsoluteSize.X), 0, 1)
	local axis = rel * 2 - 1
	sliderKnob.Position = UDim2.fromScale(rel, 0.5)
	localPlayer:SetAttribute("TraySliderAxis", axis)
end

sliderBar.InputBegan:Connect(function(inp: InputObject)
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		draggingSlider = true
		updateSliderFromX(inp.Position.X)
	end
end)
UserInputService.InputChanged:Connect(function(inp: InputObject)
	if draggingSlider and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
		updateSliderFromX(inp.Position.X)
	end
end)
UserInputService.InputEnded:Connect(function(inp: InputObject)
	if draggingSlider and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
		draggingSlider = false
		sliderKnob.Position = UDim2.fromScale(0.5, 0.5)
		localPlayer:SetAttribute("TraySliderAxis", 0)
	end
end)

leftBtn.MouseButton1Down:Connect(function() localPlayer:SetAttribute("TraySliderAxis", -1) end)
leftBtn.MouseButton1Up:Connect(function() localPlayer:SetAttribute("TraySliderAxis", 0) end)
rightBtn.MouseButton1Down:Connect(function() localPlayer:SetAttribute("TraySliderAxis", 1) end)
rightBtn.MouseButton1Up:Connect(function() localPlayer:SetAttribute("TraySliderAxis", 0) end)

-- Integrity & Temperature Labels
local integrityLabel = Instance.new("TextLabel")
integrityLabel.Name = "PhoIntegrityLabel"
integrityLabel.Position = UDim2.fromOffset(12, 92)
integrityLabel.Size = UDim2.fromOffset(170, 26)
integrityLabel.BackgroundTransparency = 1
integrityLabel.Font = Enum.Font.GothamBold
integrityLabel.TextXAlignment = Enum.TextXAlignment.Left
integrityLabel.TextColor3 = Color3.fromRGB(255, 226, 130)
integrityLabel.TextSize = 15
integrityLabel.Text = "Tô Phở: 100%"
integrityLabel.Parent = trayPanel

local tempLabel = Instance.new("TextLabel")
tempLabel.Name = "PhoTempLabel"
tempLabel.AnchorPoint = Vector2.new(1, 0)
tempLabel.Position = UDim2.new(1, -12, 0, 92)
tempLabel.Size = UDim2.fromOffset(170, 26)
tempLabel.BackgroundTransparency = 1
tempLabel.Font = Enum.Font.GothamBold
tempLabel.TextXAlignment = Enum.TextXAlignment.Right
tempLabel.TextColor3 = Color3.fromRGB(255, 138, 92)
tempLabel.TextSize = 15
tempLabel.Text = "Nhiệt độ: 100°C"
tempLabel.Parent = trayPanel

-- Live 2D Circular Broth Slosh Spirit Level (floats cleanly right above TrayBalancePanel!)
local sloshRadar = Instance.new("Frame")
sloshRadar.Name = "SloshRadar2D"
sloshRadar.AnchorPoint = Vector2.new(0, 1)
sloshRadar.Position = UDim2.new(0, 16, 1, -156)
sloshRadar.Size = UDim2.fromOffset(92, 92)
sloshRadar.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
sloshRadar.BackgroundTransparency = 0.08
sloshRadar.Parent = passRoot
addCorner(sloshRadar, 46)
addStroke(sloshRadar, Color3.fromRGB(248, 246, 238), 2.5)

local spillRing = Instance.new("Frame")
spillRing.Name = "SpillThresholdRing"
spillRing.AnchorPoint = Vector2.new(0.5, 0.5)
spillRing.Position = UDim2.fromScale(0.5, 0.5)
spillRing.Size = UDim2.fromOffset(69, 69) -- 0.75 * 92
spillRing.BackgroundTransparency = 1
spillRing.Parent = sloshRadar
addCorner(spillRing, 35)
local spillRingStroke = Instance.new("UIStroke")
spillRingStroke.Color = Color3.fromRGB(239, 68, 68)
spillRingStroke.Thickness = 2
spillRingStroke.Transparency = 0.25
spillRingStroke.Parent = spillRing

local gForceDot = Instance.new("Frame")
gForceDot.Name = "InertiaGForceDot"
gForceDot.AnchorPoint = Vector2.new(0.5, 0.5)
gForceDot.Position = UDim2.fromScale(0.5, 0.5)
gForceDot.Size = UDim2.fromOffset(10, 10)
gForceDot.BackgroundColor3 = Color3.fromRGB(248, 250, 252)
gForceDot.BackgroundTransparency = 0.2
gForceDot.ZIndex = 2
gForceDot.Parent = sloshRadar
addCorner(gForceDot, 5)

local brothBlob = Instance.new("Frame")
brothBlob.Name = "BrothWaveBlob"
brothBlob.AnchorPoint = Vector2.new(0.5, 0.5)
brothBlob.Position = UDim2.fromScale(0.5, 0.5)
brothBlob.Size = UDim2.fromOffset(22, 22)
brothBlob.BackgroundColor3 = Color3.fromRGB(232, 168, 52)
brothBlob.ZIndex = 3
brothBlob.Parent = sloshRadar
addCorner(brothBlob, 11)
addStroke(brothBlob, Color3.fromRGB(255, 240, 190), 1.5)

local radarLbl = Instance.new("TextLabel")
radarLbl.AnchorPoint = Vector2.new(0.5, 1)
radarLbl.Position = UDim2.new(0.5, 0, 1, -2)
radarLbl.Size = UDim2.fromOffset(80, 14)
radarLbl.BackgroundTransparency = 1
radarLbl.Font = Enum.Font.GothamBold
radarLbl.TextSize = 8
radarLbl.TextColor3 = Color3.fromRGB(210, 218, 232)
radarLbl.Text = "SÓNG 2D [↑↓]"
radarLbl.ZIndex = 4
radarLbl.Parent = sloshRadar

--// 2. Bottom-Right 4 Vietnamese Quick Callouts + Phone/Minimap Toggle
local calloutPanel = Instance.new("Frame")
calloutPanel.Name = "CalloutPanel"
calloutPanel.AnchorPoint = Vector2.new(1, 1)
calloutPanel.Position = UDim2.new(1, -16, 1, -16)
calloutPanel.Size = UDim2.fromOffset(252, 162)
calloutPanel.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
calloutPanel.BackgroundTransparency = 0.08
calloutPanel.Parent = passRoot
addCorner(calloutPanel, 14)
addStroke(calloutPanel, Color3.fromRGB(96, 165, 250), 2)

local phoneToggleBtn = Instance.new("TextButton")
phoneToggleBtn.Name = "PhoneToggleButton"
phoneToggleBtn.Position = UDim2.fromOffset(10, 8)
phoneToggleBtn.Size = UDim2.fromOffset(232, 34)
phoneToggleBtn.BackgroundColor3 = Color3.fromRGB(38, 98, 200)
phoneToggleBtn.Font = Enum.Font.GothamBold
phoneToggleBtn.TextSize = 13
phoneToggleBtn.TextColor3 = Color3.new(1, 1, 1)
phoneToggleBtn.Text = "[M] Điện thoại / Bản đồ"
phoneToggleBtn.Parent = calloutPanel
addCorner(phoneToggleBtn, 8)

phoneToggleBtn.Activated:Connect(function()
	local curOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	remotes.TogglePhone:FireServer({ isOpen = not curOpen })
end)

for idx, cid in ipairs(GameConfig.CALLOUT_ORDER) do
	local def = GameConfig.CALLOUTS[cid]
	local col = (idx - 1) % 2
	local row = math.floor((idx - 1) / 2)
	local b = Instance.new("TextButton")
	b.Name = "CalloutBtn_" .. cid
	b.Position = UDim2.fromOffset(10 + col * 119, 50 + row * 52)
	b.Size = UDim2.fromOffset(113, 44)
	b.BackgroundColor3 = def.color
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextWrapped = true
	b.TextColor3 = if cid == "SPILL" then Color3.new(1, 1, 1) else Color3.fromRGB(20, 24, 34)
	b.Text = string.format("[%s] %s", def.keyLabel, def.text)
	b.Parent = calloutPanel
	addCorner(b, 9)

	b.Activated:Connect(function()
		remotes.TriggerCallout:FireServer({ calloutId = cid })
	end)
end

--// 3. Smartphone Minimap Popup (Passenger-only! Visible when PhoneOpen == true)
local phoneFrame = Instance.new("Frame")
phoneFrame.Name = "PhoneMinimap"
phoneFrame.AnchorPoint = Vector2.new(1, 1)
phoneFrame.Position = UDim2.new(1, -16, 1, -188)
phoneFrame.Size = UDim2.fromOffset(224, 310)
phoneFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
phoneFrame.Visible = false
phoneFrame.Parent = passRoot
addCorner(phoneFrame, 22)
addStroke(phoneFrame, Color3.fromRGB(148, 163, 184), 3)

local phoneTitle = Instance.new("TextLabel")
phoneTitle.Size = UDim2.new(1, -20, 0, 26)
phoneTitle.Position = UDim2.fromOffset(10, 8)
phoneTitle.BackgroundTransparency = 1
phoneTitle.Font = Enum.Font.GothamBold
phoneTitle.TextSize = 13
phoneTitle.TextColor3 = Color3.fromRGB(240, 246, 255)
phoneTitle.Text = "BẢN ĐỒ GIAO HÀNG"
phoneTitle.Parent = phoneFrame

local drainWarn = Instance.new("TextLabel")
drainWarn.Name = "InstabilityWarning"
drainWarn.Size = UDim2.new(1, -18, 0, 24)
drainWarn.Position = UDim2.fromOffset(9, 34)
drainWarn.BackgroundColor3 = Color3.fromRGB(190, 42, 42)
drainWarn.Font = Enum.Font.GothamBold
drainWarn.TextSize = 10
drainWarn.TextColor3 = Color3.new(1, 1, 1)
drainWarn.Text = "! Đang mở ĐT — Khay dễ đổ !"
drainWarn.Parent = phoneFrame
addCorner(drainWarn, 6)

local mapCanvas = Instance.new("Frame")
mapCanvas.Name = "MapCanvas"
mapCanvas.Position = UDim2.fromOffset(12, 66)
mapCanvas.Size = UDim2.fromOffset(200, 212)
mapCanvas.BackgroundColor3 = Color3.fromRGB(38, 46, 54)
mapCanvas.ClipsDescendants = true
mapCanvas.Parent = phoneFrame
addCorner(mapCanvas, 10)

local boundsMin = (testCourse:GetAttribute("CourseBoundsMin") or GameConfig.COURSE_BOUNDS_MIN) :: Vector3
local boundsMax = (testCourse:GetAttribute("CourseBoundsMax") or GameConfig.COURSE_BOUNDS_MAX) :: Vector3
local spanX = math.max(1, boundsMax.X - boundsMin.X)
local spanZ = math.max(1, boundsMax.Z - boundsMin.Z)

local function worldToMap(pos: Vector3): (number, number)
	local u = math.clamp((pos.X - boundsMin.X) / spanX, 0, 1)
	local v = math.clamp((pos.Z - boundsMin.Z) / spanZ, 0, 1)
	return u, v
end

-- Project all RoadSegments onto the Minimap
for _, seg in ipairs(roadSegments:GetChildren()) do
	if seg:IsA("BasePart") then
		local u, v = worldToMap(seg.Position)
		local sw = math.max(0.03, seg.Size.X / spanX)
		local sh = math.max(0.03, seg.Size.Z / spanZ)
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(u, v)
		r.Size = UDim2.fromScale(sw, sh)
		r.BackgroundColor3 = Color3.fromRGB(92, 102, 114)
		r.BorderSizePixel = 0
		r.Parent = mapCanvas
	end
end

-- Project SpeedBumps onto Minimap
for _, bump in ipairs(speedBumps:GetChildren()) do
	local bp: Vector3? = nil
	if bump:IsA("Model") then
		bp = bump:GetBoundingBox().Position
	elseif bump:IsA("BasePart") then
		bp = bump.Position
	end
	if bp then
		local u, v = worldToMap(bp)
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(u, v)
		dot.Size = UDim2.fromOffset(10, 4)
		dot.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
		dot.BorderSizePixel = 0
		dot.Parent = mapCanvas
	end
end

-- Pickup & Customer Dropoff Markers
local function makeMarker(name: string, pos: Vector3, color: Color3, lblText: string)
	local u, v = worldToMap(pos)
	local m = Instance.new("Frame")
	m.Name = name
	m.AnchorPoint = Vector2.new(0.5, 0.5)
	m.Position = UDim2.fromScale(u, v)
	m.Size = UDim2.fromOffset(16, 16)
	m.BackgroundColor3 = color
	m.ZIndex = 3
	m.Parent = mapCanvas
	addCorner(m, 8)
	addStroke(m, Color3.new(1, 1, 1), 1.5)

	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.fromScale(0.5, -0.1)
	t.Size = UDim2.fromOffset(72, 14)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextSize = 9
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.2
	t.Text = lblText
	t.ZIndex = 4
	t.Parent = m
end

makeMarker("PickupMarker", pickupZone.Position, Color3.fromRGB(74, 222, 128), "Quán Phở")
makeMarker("DropoffMarker", dropoffZone.Position, Color3.fromRGB(250, 204, 21), "Khách Hàng")

-- Live Bike Heading Indicator
local bikeDot = Instance.new("TextLabel")
bikeDot.Name = "BikeMarker"
bikeDot.AnchorPoint = Vector2.new(0.5, 0.5)
bikeDot.Size = UDim2.fromOffset(20, 20)
bikeDot.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
bikeDot.Font = Enum.Font.GothamBlack
bikeDot.TextSize = 12
bikeDot.TextColor3 = Color3.new(1, 1, 1)
bikeDot.Text = "▲"
bikeDot.ZIndex = 5
bikeDot.Parent = mapCanvas
addCorner(bikeDot, 10)
addStroke(bikeDot, Color3.new(1, 1, 1), 1.5)

local phoneLegend = Instance.new("TextLabel")
phoneLegend.Size = UDim2.new(1, -16, 0, 20)
phoneLegend.Position = UDim2.fromOffset(8, 282)
phoneLegend.BackgroundTransparency = 1
phoneLegend.Font = Enum.Font.GothamMedium
phoneLegend.TextSize = 10
phoneLegend.TextColor3 = Color3.fromRGB(190, 202, 220)
phoneLegend.Text = "Xanh: Quán • Vàng: Khách • [M] Đóng"
phoneLegend.Parent = phoneFrame

--// 4. 1-5 Star Delivery Result Modal (Visible for all players on Delivered)
local modal = Instance.new("Frame")
modal.Name = "DeliveryResultModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.48)
modal.Size = UDim2.fromOffset(360, 280)
modal.BackgroundColor3 = Color3.fromRGB(24, 26, 36)
modal.Visible = false
modal.ZIndex = 20
modal.Parent = gui
addCorner(modal, 18)
addStroke(modal, Color3.fromRGB(250, 204, 21), 3.5)

local modalTitle = Instance.new("TextLabel")
modalTitle.Size = UDim2.new(1, -24, 0, 34)
modalTitle.Position = UDim2.fromOffset(12, 14)
modalTitle.BackgroundTransparency = 1
modalTitle.Font = Enum.Font.GothamBlack
modalTitle.TextSize = 20
modalTitle.TextColor3 = Color3.fromRGB(255, 240, 178)
modalTitle.Text = "GIAO HÀNG HOÀN TẤT!"
modalTitle.ZIndex = 21
modalTitle.Parent = modal

local starsLabel = Instance.new("TextLabel")
starsLabel.Name = "StarsLabel"
starsLabel.Size = UDim2.new(1, -24, 0, 48)
starsLabel.Position = UDim2.fromOffset(12, 48)
starsLabel.BackgroundTransparency = 1
starsLabel.Font = Enum.Font.GothamBlack
starsLabel.TextSize = 36
starsLabel.TextColor3 = Color3.fromRGB(250, 204, 21)
starsLabel.Text = "★★★★★"
starsLabel.ZIndex = 21
starsLabel.Parent = modal

local breakdownLabel = Instance.new("TextLabel")
breakdownLabel.Name = "BreakdownLabel"
breakdownLabel.Size = UDim2.new(1, -40, 0, 102)
breakdownLabel.Position = UDim2.fromOffset(20, 102)
breakdownLabel.BackgroundColor3 = Color3.fromRGB(36, 40, 54)
breakdownLabel.Font = Enum.Font.GothamMedium
breakdownLabel.TextSize = 15
breakdownLabel.TextColor3 = Color3.fromRGB(238, 242, 252)
breakdownLabel.Text = ""
breakdownLabel.ZIndex = 21
breakdownLabel.Parent = modal
addCorner(breakdownLabel, 10)

local restartBtn = Instance.new("TextButton")
restartBtn.Name = "RestartRunButton"
restartBtn.AnchorPoint = Vector2.new(0.5, 1)
restartBtn.Position = UDim2.new(0.5, 0, 1, -18)
restartBtn.Size = UDim2.fromOffset(240, 44)
restartBtn.BackgroundColor3 = Color3.fromRGB(34, 178, 86)
restartBtn.Font = Enum.Font.GothamBlack
restartBtn.TextSize = 15
restartBtn.TextColor3 = Color3.new(1, 1, 1)
restartBtn.Text = "GIAO ĐƠN TIẾP THEO"
restartBtn.ZIndex = 21
restartBtn.Parent = modal
addCorner(restartBtn, 10)

restartBtn.Activated:Connect(function()
	modal.Visible = false
	remotes.OrderAction:FireServer({ action = NetContract.OrderActionType.RestartRun, advanceDish = true })
end)

remotes.DeliveryResult.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local stars = math.clamp(math.floor((payload.stars or 1) + 0.5), 1, 5)
	starsLabel.Text = string.rep("★", stars) .. string.rep("☆", 5 - stars)
	local dName = payload.dishName or "Tô Phở Nóng"
	local payout = payload.payout or math.floor((payload.totalScore or 0) * 100)
	breakdownLabel.Text = string.format(
		"Món: %s\nĐiểm: %.1f/100 • Nguyên vẹn: %.1f%%\nThời gian: %.1fs • Nhiệt: %.1f°C\nThưởng: +%dđ",
		dName,
		payload.totalScore or 0,
		payload.integrity or 0,
		payload.elapsedSeconds or 0,
		payload.temperature or 40,
		payout
	)
	modal.Visible = true
	AudioClient.Play("DeliveryComplete")
end)

-- Play subtle ding when order starts
local lastPhase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
gameState:GetAttributeChangedSignal(NetContract.GameStateAttributes.OrderPhase):Connect(function()
	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	if phase == NetContract.OrderPhase.InTransit and lastPhase ~= NetContract.OrderPhase.InTransit then
		modal.Visible = false
		AudioClient.Play("OrderAccept")
	elseif phase == NetContract.OrderPhase.Idle then
		modal.Visible = false
	end
	lastPhase = phase
end)

local function shouldShowPassengerHud(): boolean
	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	if soloActive then
		local mode = localPlayer:GetAttribute("SoloViewMode")
		return mode ~= "Driver" and mode ~= "DriverFP"
	end
	local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if driverUid == localPlayer.UserId and passengerUid ~= localPlayer.UserId then
		return false
	end
	return true
end

RunService.RenderStepped:Connect(function()
	local menuOpen = localPlayer:GetAttribute("MenuOpen") == true
	local show = (not menuOpen) and shouldShowPassengerHud()
	passRoot.Visible = show
	if menuOpen then
		phoneFrame.Visible = false
		return
	end

	local tilt = (bike:GetAttribute(NetContract.BikeAttributes.TrayTilt) or 0) :: number
	local sloshX = (bike:GetAttribute("SloshX") or tilt) :: number
	local sloshZ = (bike:GetAttribute("SloshZ") or 0) :: number
	local inX = (bike:GetAttribute("InertiaX") or 0) :: number
	local inZ = (bike:GetAttribute("InertiaZ") or 0) :: number
	local integrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
	local temp = (bike:GetAttribute(NetContract.BikeAttributes.PhoTemperature) or 100) :: number
	local phoneOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	local reason = (bike:GetAttribute(NetContract.BikeAttributes.LastDisturbanceReason) or "None") :: string

	local dishId = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	local spec = DishCatalog.get(dishId)
	local waveAmp = math.sqrt(sloshX * sloshX + sloshZ * sloshZ)
	local frac = (math.clamp(tilt, -1, 1) + 1) * 0.5
	tiltNeedle.Position = UDim2.fromScale(frac, 0.5)
	local needleColor = if waveAmp >= spec.spillThreshold
		then Color3.fromRGB(255, 62, 62)
		elseif waveAmp >= spec.spillThreshold * 0.65 then Color3.fromRGB(255, 178, 56)
		else Color3.fromRGB(112, 240, 152)
	tiltNeedle.BackgroundColor3 = needleColor

	-- Update 2D circular broth wave crest & G-force inertia dot!
	local rx = math.clamp(sloshX, -1, 1) * 0.40
	local rz = math.clamp(sloshZ, -1, 1) * 0.40
	brothBlob.Position = UDim2.fromScale(0.5 + rx, 0.5 + rz)
	brothBlob.BackgroundColor3 = if waveAmp >= spec.spillThreshold
		then Color3.fromRGB(239, 68, 68)
		else spec.brothColorHot
	spillRing.Size = UDim2.fromOffset(math.floor(92 * spec.spillThreshold), math.floor(92 * spec.spillThreshold))
	gForceDot.Position = UDim2.fromScale(0.5 + math.clamp(inX, -1, 1) * 0.36, 0.5 + math.clamp(inZ, -1, 1) * 0.36)

	if spec.isDiscreteUnits then
		local left = math.ceil(math.clamp(integrity / 100, 0, 1) * spec.unitCount)
		local unitWord = if spec.id == "BOBA" then "ly" elseif spec.id == "PIZZA" then "hộp" else "tầng"
		integrityLabel.Text = string.format("%s: %d/%d %s", spec.shortName, left, spec.unitCount, unitWord)
	else
		integrityLabel.Text = string.format("%s: %.0f%%", spec.shortName, integrity)
	end
	trayHeader.Text = string.format("GIỮ %s (%s) [Q/E/↑↓]", string.upper(spec.shortName), string.rep("★", spec.difficultyStars))
	tempLabel.Text = string.format("Nhiệt độ: %.0f°C", temp)
	if spec.isScalding and waveAmp >= spec.spillThreshold then
		reasonBadge.Text = "! BỎNG NÓNG !"
		reasonBadge.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
	else
		reasonBadge.Text = REASON_LABELS[reason] or reason
		reasonBadge.BackgroundColor3 = if reason == "None" then Color3.fromRGB(64, 70, 84) else Color3.fromRGB(210, 74, 52)
	end

	-- In PassengerFP, the LIVE 3D Smartphone in your LEFT hand IS the GPS minimap!
	-- Keep the 2D popup only for 3rd-person Combined mode.
	local mode = (localPlayer:GetAttribute("SoloViewMode") or "PassengerFP") :: string
	local isFP = (mode == "PassengerFP" or mode == "Passenger")
	phoneFrame.Visible = show and phoneOpen and not isFP
	phoneToggleBtn.Text = if phoneOpen then "[M] Đóng ĐT / Bản đồ" else "[M] Điện thoại / Bản đồ"
	phoneToggleBtn.BackgroundColor3 = if phoneOpen then Color3.fromRGB(205, 58, 58) else Color3.fromRGB(38, 98, 200)

	if phoneFrame.Visible then
		local u, v = worldToMap(chassis.Position)
		bikeDot.Position = UDim2.fromScale(u, v)
		local look = chassis.CFrame.LookVector
		local headingDeg = math.deg(math.atan2(look.X, -look.Z))
		bikeDot.Rotation = headingDeg
		drainWarn.BackgroundTransparency = (math.sin(os.clock() * 10) + 1) * 0.25
	end
end)
