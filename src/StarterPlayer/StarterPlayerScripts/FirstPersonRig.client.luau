--!strict
-- StarterPlayerScripts/FirstPersonRig.client.luau
-- First-Person camera & dual-hand viewmodel system:
--   * PassengerFP: RIGHT hand holds live 3D dish (PHO / BOBA 8 cups / PIZZA 6 boxes / CAKE 4 tiers / HOTPOT),
--                  LEFT hand raises a live 3D Smartphone with SurfaceGui GPS Minimap when PhoneOpen == true!
--                  Right hand visibly droops & trembles while looking at the phone!
--   * DriverFP:    Driver eye-level behind Cub handlebars, mirrors, basket & green-sleeved hands (ZERO map!).
--   * Combined:    3rd-person Classic view showing full motorbike, rack & both HUDs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))

local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local testCourse = workspace:WaitForChild(GameConfig.ZONES.CourseFolder)
local roadSegments = testCourse:WaitForChild(GameConfig.ZONES.RoadSegmentsFolder)
local speedBumps = testCourse:WaitForChild(GameConfig.ZONES.SpeedBumpsFolder)
local pickupZone = testCourse:WaitForChild(GameConfig.ZONES.PickupPart) :: BasePart
local dropoffZone = testCourse:WaitForChild(GameConfig.ZONES.DropoffPart) :: BasePart

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Clean any leftover viewmodel on respawn
local function getOrCreateVM(name: string): Model
	local ex = camera:FindFirstChild(name)
	if ex then ex:Destroy() end
	local m = Instance.new("Model")
	m.Name = name
	return m
end

local function mkPart(parent: Instance, name: string, size: Vector3, color: Color3, mat: Enum.Material, shape: Enum.PartType?, transp: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat
	if shape then p.Shape = shape end
	p.Transparency = transp or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

--// 1. Build PASSENGER First-Person Dual-Hand Viewmodel
local passVM = getOrCreateVM("PassengerFPVM")
local skinColor = Color3.fromRGB(252, 214, 72) -- Classic playful Roblox yellow hands!
local whiteShirt = Color3.fromRGB(244, 246, 250)
local grabGreen = Color3.fromRGB(30, 168, 76)

-- Right Arm + Metal Serving Tray
local rArm = mkPart(passVM, "RightArm", Vector3.new(0.42, 0.42, 1.35), whiteShirt, Enum.Material.SmoothPlastic)
local rHand = mkPart(passVM, "RightHand", Vector3.new(0.44, 0.40, 0.44), skinColor, Enum.Material.SmoothPlastic)
local trayBase = mkPart(passVM, "TrayBase", Vector3.new(1.55, 0.08, 1.25), Color3.fromRGB(168, 178, 188), Enum.Material.Metal)
local trayRimF = mkPart(passVM, "TrayRimF", Vector3.new(1.62, 0.14, 0.08), Color3.fromRGB(215, 222, 230), Enum.Material.Metal)
local trayRimB = mkPart(passVM, "TrayRimB", Vector3.new(1.62, 0.14, 0.08), Color3.fromRGB(215, 222, 230), Enum.Material.Metal)
local trayRimL = mkPart(passVM, "TrayRimL", Vector3.new(0.08, 0.14, 1.28), Color3.fromRGB(215, 222, 230), Enum.Material.Metal)
local trayRimR = mkPart(passVM, "TrayRimR", Vector3.new(0.08, 0.14, 1.28), Color3.fromRGB(215, 222, 230), Enum.Material.Metal)

-- 5 Custom 3D Dish Groups (attached dynamically to trayBase CFrame!)
local dishModels: { [string]: Folder } = {}
local function makeDishFolder(id: string): Folder
	local f = Instance.new("Folder")
	f.Name = "Dish_" .. id
	f.Parent = passVM
	dishModels[id] = f
	return f
end

-- (A) PHO: Porcelain bowl + blue rim + golden broth + herbs + beef + noodles + chopsticks + steam
local fPho = makeDishFolder("PHO")
local phoBowl = mkPart(fPho, "Bowl", Vector3.new(0.48, 1.06, 1.06), Color3.fromRGB(248, 246, 238), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local phoRim = mkPart(fPho, "Rim", Vector3.new(0.10, 1.12, 1.12), Color3.fromRGB(48, 92, 165), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local phoBroth = mkPart(fPho, "Broth", Vector3.new(0.06, 0.96, 0.96), Color3.fromRGB(232, 168, 52), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local phoNoodles = mkPart(fPho, "Noodles", Vector3.new(0.54, 0.08, 0.36), Color3.fromRGB(252, 244, 212), Enum.Material.SmoothPlastic)
local phoHerbs = mkPart(fPho, "Herbs", Vector3.new(0.08, 0.42, 0.42), Color3.fromRGB(64, 184, 72), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local phoBeef = mkPart(fPho, "Beef", Vector3.new(0.36, 0.08, 0.28), Color3.fromRGB(138, 68, 44), Enum.Material.SmoothPlastic)
local phoStick1 = mkPart(fPho, "Stick1", Vector3.new(0.04, 0.04, 1.32), Color3.fromRGB(178, 124, 68), Enum.Material.Wood)
local phoStick2 = mkPart(fPho, "Stick2", Vector3.new(0.04, 0.04, 1.32), Color3.fromRGB(178, 124, 68), Enum.Material.Wood)
local phoSteam = Instance.new("ParticleEmitter")
phoSteam.Color = ColorSequence.new(Color3.fromRGB(255, 252, 240))
phoSteam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1.0) })
phoSteam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.85) })
phoSteam.Lifetime = NumberRange.new(0.6, 1.1)
phoSteam.Rate = 10
phoSteam.Speed = NumberRange.new(0.8, 1.6)
phoSteam.EmissionDirection = Enum.NormalId.Right
phoSteam.SpreadAngle = Vector2.new(18, 18)
phoSteam.Parent = phoBroth

-- (B) BOBA: 8 individual milk-tea cups with pearls, lids & colorful straws!
local fBoba = makeDishFolder("BOBA")
local bobaCups: { { cup: Part, lid: Part, straw: Part, pearls: Part, baseOff: Vector3 } } = {}
local strawColors = {
	Color3.fromRGB(239, 68, 68), Color3.fromRGB(56, 189, 248),
	Color3.fromRGB(34, 197, 94), Color3.fromRGB(250, 204, 21),
}
local teaColors = {
	Color3.fromRGB(205, 152, 102), Color3.fromRGB(244, 168, 192),
	Color3.fromRGB(168, 208, 140), Color3.fromRGB(218, 178, 118),
}
for i = 1, 8 do
	local col = (i - 1) % 4
	local row = math.floor((i - 1) / 4)
	local bx = -0.52 + col * 0.345
	local bz = -0.26 + row * 0.52
	local cup = mkPart(fBoba, "Cup" .. i, Vector3.new(0.42, 0.25, 0.25), teaColors[((i - 1) % #teaColors) + 1], Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local pearls = mkPart(fBoba, "Pearls" .. i, Vector3.new(0.10, 0.22, 0.22), Color3.fromRGB(38, 26, 22), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local lid = mkPart(fBoba, "Lid" .. i, Vector3.new(0.05, 0.27, 0.27), Color3.fromRGB(248, 248, 250), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local straw = mkPart(fBoba, "Straw" .. i, Vector3.new(0.24, 0.04, 0.04), strawColors[((i - 1) % #strawColors) + 1], Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	table.insert(bobaCups, { cup = cup, lid = lid, straw = straw, pearls = pearls, baseOff = Vector3.new(bx, 0.25, bz) })
end

-- (C) PIZZA: 6 giant stacked cardboard boxes (whip-sway curve!)
local fPizza = makeDishFolder("PIZZA")
local pizzaBoxes: { { box: Part, stripe: Part } } = {}
for i = 1, 6 do
	local shade = if i % 2 == 0 then Color3.fromRGB(224, 182, 128) else Color3.fromRGB(212, 168, 114)
	local b = mkPart(fPizza, "Box" .. i, Vector3.new(1.18, 0.14, 1.18), shade, Enum.Material.Cardboard)
	local s = mkPart(fPizza, "Stripe" .. i, Vector3.new(1.20, 0.04, 0.36), Color3.fromRGB(210, 48, 42), Enum.Material.SmoothPlastic)
	table.insert(pizzaBoxes, { box = b, stripe = s })
end

-- (D) CAKE: 4-tier pink & cream birthday cake with flickering candles!
local fCake = makeDishFolder("CAKE")
local cakeTiers: { { body: Part, frost: Part, diam: number, h: number } } = {}
local tierDefs = {
	{ d = 1.08, h = 0.28, c = Color3.fromRGB(252, 232, 206), fc = Color3.fromRGB(255, 248, 242) },
	{ d = 0.84, h = 0.26, c = Color3.fromRGB(252, 178, 204), fc = Color3.fromRGB(255, 242, 248) },
	{ d = 0.62, h = 0.24, c = Color3.fromRGB(252, 232, 206), fc = Color3.fromRGB(248, 152, 188) },
	{ d = 0.42, h = 0.22, c = Color3.fromRGB(252, 168, 198), fc = Color3.fromRGB(255, 250, 242) },
}
for i, td in ipairs(tierDefs) do
	local body = mkPart(fCake, "Tier" .. i, Vector3.new(td.h, td.d, td.d), td.c, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local frost = mkPart(fCake, "Frost" .. i, Vector3.new(0.05, td.d + 0.05, td.d + 0.05), td.fc, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	table.insert(cakeTiers, { body = body, frost = frost, diam = td.d, h = td.h })
end
local candle = mkPart(fCake, "Candle", Vector3.new(0.20, 0.06, 0.06), Color3.fromRGB(56, 189, 248), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local flame = mkPart(fCake, "Flame", Vector3.new(0.09, 0.09, 0.09), Color3.fromRGB(255, 208, 52), Enum.Material.Neon, Enum.PartType.Ball)

-- (E) HOTPOT: Glowing flame burner + red spicy bubbling pot!
local fHotpot = makeDishFolder("HOTPOT")
local hpBurner = mkPart(fHotpot, "Burner", Vector3.new(0.18, 0.96, 0.96), Color3.fromRGB(48, 52, 60), Enum.Material.Metal, Enum.PartType.Cylinder)
local hpFlame = mkPart(fHotpot, "Flame", Vector3.new(0.12, 0.62, 0.62), Color3.fromRGB(255, 118, 28), Enum.Material.Neon, Enum.PartType.Cylinder)
local hpPot = mkPart(fHotpot, "Pot", Vector3.new(0.46, 1.12, 1.12), Color3.fromRGB(168, 174, 182), Enum.Material.Metal, Enum.PartType.Cylinder)
local hpRim = mkPart(fHotpot, "Rim", Vector3.new(0.07, 1.20, 1.20), Color3.fromRGB(190, 38, 32), Enum.Material.Metal, Enum.PartType.Cylinder)
local hpBroth = mkPart(fHotpot, "Broth", Vector3.new(0.06, 1.00, 1.00), Color3.fromRGB(220, 56, 32), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local hpChili1 = mkPart(fHotpot, "Chili1", Vector3.new(0.07, 0.24, 0.24), Color3.fromRGB(250, 204, 21), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local hpChili2 = mkPart(fHotpot, "Chili2", Vector3.new(0.07, 0.28, 0.28), Color3.fromRGB(238, 232, 222), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
local hpSteam = Instance.new("ParticleEmitter")
hpSteam.Color = ColorSequence.new(Color3.fromRGB(255, 228, 212))
hpSteam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1.0) })
hpSteam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 1.1) })
hpSteam.Lifetime = NumberRange.new(0.65, 1.2)
hpSteam.Rate = 18
hpSteam.Speed = NumberRange.new(1.2, 2.2)
hpSteam.EmissionDirection = Enum.NormalId.Right
hpSteam.SpreadAngle = Vector2.new(24, 24)
hpSteam.Parent = hpBroth

-- Left Arm + 3D Smartphone with LIVE SurfaceGui GPS Minimap!
local lArm = mkPart(passVM, "LeftArm", Vector3.new(0.40, 0.40, 1.25), whiteShirt, Enum.Material.SmoothPlastic)
local lHand = mkPart(passVM, "LeftHand", Vector3.new(0.42, 0.38, 0.42), skinColor, Enum.Material.SmoothPlastic)
local phoneBody = mkPart(passVM, "PhoneBody", Vector3.new(0.68, 1.20, 0.08), Color3.fromRGB(22, 26, 36), Enum.Material.SmoothPlastic)
local phoneScreen = mkPart(passVM, "PhoneScreen", Vector3.new(0.60, 1.08, 0.02), Color3.fromRGB(32, 42, 56), Enum.Material.Neon)
phoneScreen.Reflectance = 0.05

-- SurfaceGui on Back face (+Z faces camera when phone is oriented toward player!)
local sgui = Instance.new("SurfaceGui")
sgui.Name = "Phone3DMapGui"
sgui.Face = Enum.NormalId.Back
sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
sgui.PixelsPerStud = 360
sgui.LightInfluence = 0
sgui.AlwaysOnTop = false
sgui.Adornee = phoneScreen
sgui.Parent = phoneScreen

local pBg = Instance.new("Frame")
pBg.Size = UDim2.fromScale(1, 1)
pBg.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
pBg.BorderSizePixel = 0
pBg.Parent = sgui

local pTitle = Instance.new("TextLabel")
pTitle.Size = UDim2.new(1, 0, 0.11, 0)
pTitle.BackgroundColor3 = Color3.fromRGB(28, 38, 56)
pTitle.BorderSizePixel = 0
pTitle.Font = Enum.Font.GothamBlack
pTitle.TextScaled = true
pTitle.TextColor3 = Color3.fromRGB(255, 232, 148)
pTitle.Text = "BẢN ĐỒ GIAO HÀNG"
pTitle.Parent = pBg

local pWarn = Instance.new("TextLabel")
pWarn.Size = UDim2.new(1, -8, 0.09, 0)
pWarn.Position = UDim2.new(0, 4, 0.12, 0)
pWarn.BackgroundColor3 = Color3.fromRGB(205, 42, 42)
pWarn.Font = Enum.Font.GothamBlack
pWarn.TextScaled = true
pWarn.TextColor3 = Color3.new(1, 1, 1)
pWarn.Text = "! TAY YẾU — DỄ ĐỔ !"
pWarn.Parent = pBg
Instance.new("UICorner", pWarn).CornerRadius = UDim.new(0, 6)

local pCanvas = Instance.new("Frame")
pCanvas.Size = UDim2.new(1, -12, 0.70, 0)
pCanvas.Position = UDim2.new(0, 6, 0.22, 0)
pCanvas.BackgroundColor3 = Color3.fromRGB(40, 48, 58)
pCanvas.ClipsDescendants = true
pCanvas.Parent = pBg
Instance.new("UICorner", pCanvas).CornerRadius = UDim.new(0, 8)

local boundsMin = (testCourse:GetAttribute("CourseBoundsMin") or GameConfig.COURSE_BOUNDS_MIN) :: Vector3
local boundsMax = (testCourse:GetAttribute("CourseBoundsMax") or GameConfig.COURSE_BOUNDS_MAX) :: Vector3
local spanX = math.max(1, boundsMax.X - boundsMin.X)
local spanZ = math.max(1, boundsMax.Z - boundsMin.Z)
local function worldToMap(pos: Vector3): (number, number)
	return math.clamp((pos.X - boundsMin.X) / spanX, 0, 1), math.clamp((pos.Z - boundsMin.Z) / spanZ, 0, 1)
end

for _, seg in ipairs(roadSegments:GetChildren()) do
	if seg:IsA("BasePart") then
		local u, v = worldToMap(seg.Position)
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(u, v)
		r.Size = UDim2.fromScale(math.max(0.035, seg.Size.X / spanX), math.max(0.035, seg.Size.Z / spanZ))
		r.BackgroundColor3 = Color3.fromRGB(112, 124, 138)
		r.BorderSizePixel = 0
		r.Parent = pCanvas
	end
end
for _, bump in ipairs(speedBumps:GetChildren()) do
	local bp = if bump:IsA("Model") then bump:GetBoundingBox().Position elseif bump:IsA("BasePart") then bump.Position else nil
	if bp then
		local u, v = worldToMap(bp)
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5); d.Position = UDim2.fromScale(u, v)
		d.Size = UDim2.fromOffset(10, 4); d.BackgroundColor3 = Color3.fromRGB(250, 204, 21); d.BorderSizePixel = 0; d.Parent = pCanvas
	end
end

local function mk3DMarker(pos: Vector3, col: Color3, lbl: string)
	local u, v = worldToMap(pos)
	local m = Instance.new("Frame")
	m.AnchorPoint = Vector2.new(0.5, 0.5); m.Position = UDim2.fromScale(u, v)
	m.Size = UDim2.fromOffset(14, 14); m.BackgroundColor3 = col; m.ZIndex = 3; m.Parent = pCanvas
	Instance.new("UICorner", m).CornerRadius = UDim.new(1, 0)
	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 1); t.Position = UDim2.fromScale(0.5, -0.05); t.Size = UDim2.fromOffset(62, 14)
	t.BackgroundTransparency = 1; t.Font = Enum.Font.GothamBlack; t.TextSize = 9
	t.TextColor3 = col; t.TextStrokeTransparency = 0; t.Text = lbl; t.ZIndex = 4; t.Parent = m
end
mk3DMarker(pickupZone.Position, Color3.fromRGB(74, 222, 128), "QUÁN")
mk3DMarker(dropoffZone.Position, Color3.fromRGB(250, 204, 21), "KHÁCH")

local pBikeDot = Instance.new("TextLabel")
pBikeDot.AnchorPoint = Vector2.new(0.5, 0.5); pBikeDot.Size = UDim2.fromOffset(20, 20)
pBikeDot.BackgroundColor3 = Color3.fromRGB(239, 68, 68); pBikeDot.Font = Enum.Font.GothamBlack
pBikeDot.TextSize = 12; pBikeDot.TextColor3 = Color3.new(1, 1, 1); pBikeDot.Text = "▲"; pBikeDot.ZIndex = 5; pBikeDot.Parent = pCanvas
Instance.new("UICorner", pBikeDot).CornerRadius = UDim.new(1, 0)

local pFooter = Instance.new("TextLabel")
pFooter.Size = UDim2.new(1, 0, 0.07, 0); pFooter.Position = UDim2.new(0, 0, 0.93, 0)
pFooter.BackgroundTransparency = 1; pFooter.Font = Enum.Font.GothamBold; pFooter.TextScaled = true
pFooter.TextColor3 = Color3.fromRGB(185, 200, 220); pFooter.Text = "[M] Hạ điện thoại"
pFooter.Parent = pBg

--// 2. Build DRIVER First-Person Handlebar Hands Viewmodel (NO MAP!)
local drvVM = getOrCreateVM("DriverFPVM")
local dArmL = mkPart(drvVM, "LeftArm", Vector3.new(0.38, 0.38, 1.15), grabGreen, Enum.Material.SmoothPlastic)
local dHandL = mkPart(drvVM, "LeftHand", Vector3.new(0.40, 0.38, 0.40), skinColor, Enum.Material.SmoothPlastic)
local dArmR = mkPart(drvVM, "RightArm", Vector3.new(0.38, 0.38, 1.15), grabGreen, Enum.Material.SmoothPlastic)
local dHandR = mkPart(drvVM, "RightHand", Vector3.new(0.40, 0.38, 0.40), skinColor, Enum.Material.SmoothPlastic)

-- Helper: toggle model visibility cleanly
local function setFolderVisible(folder: Folder, vis: boolean)
	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("BasePart") then
			if vis then
				d.Transparency = if d:GetAttribute("HiddenByDamage") then 1 else 0
			else
				d.Transparency = 1
			end
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = vis
		end
	end
end

local function setModelVisible(model: Model, vis: boolean)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if not vis then d.Transparency = 1 end
		elseif d:IsA("ParticleEmitter") then
			if not vis then d.Enabled = false end
		end
	end
end

local function setLocalCharHidden(hidden: boolean)
	local char = localPlayer.Character
	if not char then return end
	local val = if hidden then 1 else 0
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = val
		end
	end
end

local function getActiveViewMode(): string
	local solo = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	if solo then
		return (localPlayer:GetAttribute("SoloViewMode") or "PassengerFP") :: string
	end
	local dUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
	local pUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if pUid == localPlayer.UserId and dUid ~= localPlayer.UserId then
		return "PassengerFP"
	elseif dUid == localPlayer.UserId then
		return "DriverFP"
	end
	return "Combined"
end

-- Set initial awesome showcase mode in Solo Test Mode: Passenger First-Person!
if gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true then
	localPlayer:SetAttribute("SoloViewMode", "PassengerFP")
end

local phoneLiftAlpha = 0 -- 0 = tucked low, 1 = raised right in front of face
local visRoll, visPitch, visSloshX, visSloshZ, visBounce = 0, 0, 0, 0, 0
local lastViewMode = ""
local targetFov = 70

local function update3DSpeedometer()
	local dashPart = bike:FindFirstChild("SpeedometerScreen")
	local dashGui = dashPart and dashPart:FindFirstChild("SpeedoSurfaceGui") :: SurfaceGui?
	if not dashGui then return end
	local bg = dashGui:FindFirstChild("Bg")
	if not bg then return end
	local kmhLbl = bg:FindFirstChild("KmhValue") :: TextLabel?
	local stateLbl = bg:FindFirstChild("StateTag") :: TextLabel?
	local kickLbl = bg:FindFirstChild("KickTag") :: TextLabel?
	local barFill = bg:FindFirstChild("NitroTrack") and bg.NitroTrack:FindFirstChild("NitroFill") :: Frame?

	local kmh = (bike:GetAttribute("SpeedKmh") or math.floor(((bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number) * 1.45 + 0.5)) :: number
	local isDrifting = bike:GetAttribute("IsDrifting") == true
	local isBoosting = bike:GetAttribute("IsBoosting") == true
	local isBraking = bike:GetAttribute("IsBraking") == true
	local kickDown = bike:GetAttribute("KickstandDown") == true
	local fuel = (bike:GetAttribute("BoostFuel") or 100) :: number

	if kmhLbl then
		kmhLbl.Text = string.format("%03d", math.clamp(math.floor(kmh + 0.5), 0, 999))
		kmhLbl.TextColor3 = if isBoosting then Color3.fromRGB(251, 146, 60)
			elseif isDrifting then Color3.fromRGB(250, 204, 21)
			else Color3.fromRGB(112, 246, 178)
	end
	if stateLbl then
		if isDrifting then stateLbl.Text = "DRIFT!"; stateLbl.TextColor3 = Color3.fromRGB(251, 146, 60)
		elseif isBoosting then stateLbl.Text = "BOOST!"; stateLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
		elseif isBraking then stateLbl.Text = "PHANH"; stateLbl.TextColor3 = Color3.fromRGB(248, 113, 113)
		else stateLbl.Text = "SẴN SÀNG"; stateLbl.TextColor3 = Color3.fromRGB(168, 224, 198) end
	end
	if kickLbl then
		kickLbl.Text = if kickDown then "CHỐNG: HẠ" else "CHỐNG: LÊN"
		kickLbl.TextColor3 = if kickDown then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(134, 239, 172)
	end
	if barFill then
		barFill.Size = UDim2.fromScale(math.clamp(fuel / 100, 0, 1), 1)
		barFill.BackgroundColor3 = if isBoosting then Color3.fromRGB(251, 146, 60) else Color3.fromRGB(56, 189, 248)
	end
end

RunService:BindToRenderStep("SpillSteerFirstPerson", Enum.RenderPriority.Camera.Value + 5, function(dt: number)
	local cDt = math.min(dt, 0.08)
	update3DSpeedometer()
	camera = workspace.CurrentCamera
	if not camera then return end
	if passVM.Parent ~= camera then passVM.Parent = camera end
	if drvVM.Parent ~= camera then drvVM.Parent = camera end

	local mode = getActiveViewMode()
	local menuOpen = localPlayer:GetAttribute("MenuOpen") == true
	if menuOpen then
		-- Hide FP viewmodels while MainMenu displays the live cinematic 3D alley camera
		setModelVisible(passVM, false)
		setModelVisible(drvVM, false)
		sgui.Enabled = false
		setLocalCharHidden(false)
		lastViewMode = "Menu"
		return
	end
	local isPassFP = (mode == "PassengerFP" or mode == "Passenger")
	local isDrvFP = (mode == "DriverFP" or mode == "Driver")

	-- Smoothly switch CameraType between First-Person (Scriptable) and 3rd-Person (Custom)
	if isPassFP or isDrvFP then
		camera.CameraType = Enum.CameraType.Scriptable
		setLocalCharHidden(true)
	elseif lastViewMode == "PassengerFP" or lastViewMode == "Passenger" or lastViewMode == "DriverFP" or lastViewMode == "Driver" then
		camera.CameraType = Enum.CameraType.Custom
		setLocalCharHidden(false)
	end
	lastViewMode = mode

	local speed = (bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number
	local roll = (bike:GetAttribute("TrayRoll") or bike:GetAttribute(NetContract.BikeAttributes.TrayTilt) or 0) :: number
	local pitch = (bike:GetAttribute("TrayPitch") or 0) :: number
	local sloshX = (bike:GetAttribute("SloshX") or roll) :: number
	local sloshZ = (bike:GetAttribute("SloshZ") or 0) :: number
	local bounceY = (bike:GetAttribute("TrayBounce") or 0) :: number
	local integrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
	local temp = (bike:GetAttribute(NetContract.BikeAttributes.PhoTemperature) or 100) :: number
	local phoneOpen = bike:GetAttribute(NetContract.BikeAttributes.PhoneOpen) == true
	local dishId = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	local spec = DishCatalog.get(dishId)

	local alpha = math.min(1, cDt * 16)
	visRoll += (roll - visRoll) * alpha
	visPitch += (pitch - visPitch) * alpha
	visSloshX += (sloshX - visSloshX) * alpha
	visSloshZ += (sloshZ - visSloshZ) * alpha
	visBounce += (bounceY - visBounce) * alpha
	phoneLiftAlpha += ((if phoneOpen then 1 else 0) - phoneLiftAlpha) * math.min(1, cDt * 10)

	local now = os.clock()
	local cf = chassis.CFrame
	local bobY = math.sin(now * 9.5) * math.clamp(speed / 50, 0, 1) * 0.045

	if isPassFP then
		-- Passenger eye-level behind Driver shoulder looking straight forward!
		local camCF = cf * CFrame.new(0.0, 3.65 + bobY, 1.35) * CFrame.Angles(math.rad(-7), 0, 0)
		camera.CFrame = camCF

		-- Show Passenger hands & tray, hide Driver hands
		setModelVisible(drvVM, false)
		rArm.Transparency = 0; rHand.Transparency = 0
		trayBase.Transparency = 0; trayRimF.Transparency = 0; trayRimB.Transparency = 0
		trayRimL.Transparency = 0; trayRimR.Transparency = 0
		lArm.Transparency = 0; lHand.Transparency = 0
		phoneBody.Transparency = 0; phoneScreen.Transparency = 0
		sgui.Enabled = true

		-- Right Hand holding tray (droops & trembles when PhoneOpen!)
		local droopY = -phoneLiftAlpha * 0.24
		local droopX = phoneLiftAlpha * 0.14
		local shakeX = if phoneOpen then math.sin(now * 24) * 0.025 else 0
		local shakeZ = if phoneOpen then math.cos(now * 19) * 0.020 else 0
		local scaldJolt = if spec.isScalding and math.sqrt(sloshX^2 + sloshZ^2) >= spec.spillThreshold
			then math.sin(now * 38) * 0.05 else 0

		local trayCF = camCF
			* CFrame.new(0.76 + droopX + shakeX + scaldJolt, -0.44 + droopY + visBounce * 0.35 + shakeZ, -2.18)
			* CFrame.Angles(math.rad(-visPitch * 20), math.rad(-10), math.rad(-visRoll * 26))

		trayBase.CFrame = trayCF
		trayRimF.CFrame = trayCF * CFrame.new(0, 0.08, -0.62)
		trayRimB.CFrame = trayCF * CFrame.new(0, 0.08, 0.62)
		trayRimL.CFrame = trayCF * CFrame.new(-0.77, 0.08, 0)
		trayRimR.CFrame = trayCF * CFrame.new(0.77, 0.08, 0)

		rHand.CFrame = trayCF * CFrame.new(-0.18, -0.14, 0.52)
		rArm.CFrame = CFrame.lookAt((camCF * CFrame.new(1.38, -1.35 + droopY, -0.45)).Position, rHand.Position) * CFrame.new(0, 0, -0.65)

		-- Animate ONLY the active 3D dish model!
		for id, folder in pairs(dishModels) do
			setFolderVisible(folder, id == dishId)
		end

		local integFrac = math.clamp(integrity / 100, 0, 1)
		local tempFrac = math.clamp((temp - 40) / 60, 0, 1)

		if dishId == "PHO" then
			phoBowl.CFrame = trayCF * CFrame.new(0, 0.28, 0) * CFrame.Angles(0, 0, math.rad(90))
			phoRim.CFrame = trayCF * CFrame.new(0, 0.44, 0) * CFrame.Angles(0, 0, math.rad(90))
			local brothCF = trayCF * CFrame.new(visSloshX * 0.09, 0.52 - (1 - integFrac) * 0.28, visSloshZ * 0.09)
				* CFrame.Angles(math.rad(-visSloshZ * 20), 0, math.rad(-visSloshX * 20))
			phoBroth.CFrame = brothCF * CFrame.Angles(0, 0, math.rad(90))
			phoBroth.Color = spec.brothColorCold:Lerp(spec.brothColorHot, tempFrac)
			phoBroth.Transparency = if integFrac <= 0.02 then 1 else 0
			phoNoodles.CFrame = brothCF * CFrame.new(0.02, 0.04, -0.10)
			phoHerbs.CFrame = brothCF * CFrame.new(-0.16, 0.05, 0.08) * CFrame.Angles(0, 0, math.rad(90))
			phoBeef.CFrame = brothCF * CFrame.new(0.18, 0.05, 0.12)
			phoStick1.CFrame = trayCF * CFrame.new(0.24, 0.60, 0) * CFrame.Angles(0, math.rad(28), math.rad(3))
			phoStick2.CFrame = trayCF * CFrame.new(0.32, 0.60, 0) * CFrame.Angles(0, math.rad(28), math.rad(3))
			phoSteam.Enabled = integFrac > 0.05
			phoSteam.Rate = math.floor(2 + tempFrac * 12)
		elseif dishId == "BOBA" then
			local cupsAlive = math.ceil(integFrac * 8)
			for i, bc in ipairs(bobaCups) do
				local alive = i <= cupsAlive
				local slideX = visSloshX * 0.22
				local slideZ = visSloshZ * 0.20
				local cupCF = trayCF * CFrame.new(bc.baseOff.X + slideX, bc.baseOff.Y, bc.baseOff.Z + slideZ)
					* CFrame.Angles(math.rad(-visSloshZ * 8), 0, math.rad(-visSloshX * 8))
				local tr = if alive then 0 else 1
				bc.cup.Transparency = tr; bc.pearls.Transparency = tr; bc.lid.Transparency = tr; bc.straw.Transparency = tr
				bc.cup.CFrame = cupCF * CFrame.Angles(0, 0, math.rad(90))
				bc.pearls.CFrame = cupCF * CFrame.new(0, -0.15, 0) * CFrame.Angles(0, 0, math.rad(90))
				bc.lid.CFrame = cupCF * CFrame.new(0, 0.21, 0) * CFrame.Angles(0, 0, math.rad(90))
				bc.straw.CFrame = cupCF * CFrame.new(0, 0.34, 0) * CFrame.Angles(0, 0, math.rad(90))
			end
		elseif dishId == "PIZZA" then
			local boxesAlive = math.ceil(integFrac * 6)
			local curY = 0.12
			for i, pb in ipairs(pizzaBoxes) do
				local alive = i <= boxesAlive
				local tr = if alive then 0 else 1
				pb.box.Transparency = tr; pb.stripe.Transparency = tr
				-- Tall whip-sway: upper boxes bend WAY further than lower boxes!
				local sway = (i / 6) ^ 1.5
				local bxCF = trayCF * CFrame.new(visSloshX * 0.35 * sway, curY, visSloshZ * 0.28 * sway)
					* CFrame.Angles(math.rad(-visSloshZ * 14 * sway), 0, math.rad(-visSloshX * 16 * sway))
				pb.box.CFrame = bxCF
				pb.stripe.CFrame = bxCF * CFrame.new(0, 0.06, 0)
				curY += 0.145
			end
		elseif dishId == "CAKE" then
			local tiersAlive = math.ceil(integFrac * 4)
			local curY = 0.06
			for i, ct in ipairs(cakeTiers) do
				local alive = i <= tiersAlive
				local tr = if alive then 0 else 1
				ct.body.Transparency = tr; ct.frost.Transparency = tr
				local sway = (i / 4) ^ 1.4
				local tCF = trayCF * CFrame.new(visSloshX * 0.24 * sway, curY + ct.h * 0.5, visSloshZ * 0.20 * sway)
					* CFrame.Angles(math.rad(-visSloshZ * 12 * sway), 0, math.rad(-visSloshX * 14 * sway))
				ct.body.CFrame = tCF * CFrame.Angles(0, 0, math.rad(90))
				ct.frost.CFrame = tCF * CFrame.new(0, ct.h * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
				if i == tiersAlive then
					candle.Transparency = 0; flame.Transparency = 0
					candle.CFrame = tCF * CFrame.new(0, ct.h * 0.5 + 0.12, 0) * CFrame.Angles(0, 0, math.rad(90))
					local flicker = 0.08 + math.sin(now * 28) * 0.015
					flame.Size = Vector3.new(flicker, flicker * 1.4, flicker)
					flame.CFrame = tCF * CFrame.new(0, ct.h * 0.5 + 0.26, 0)
				end
				curY += ct.h
			end
			if tiersAlive == 0 then candle.Transparency = 1; flame.Transparency = 1 end
		elseif dishId == "HOTPOT" then
			hpBurner.CFrame = trayCF * CFrame.new(0, 0.13, 0) * CFrame.Angles(0, 0, math.rad(90))
			hpFlame.CFrame = trayCF * CFrame.new(0, 0.20, 0) * CFrame.Angles(0, 0, math.rad(90))
			hpFlame.Color = if math.sin(now * 22) > 0 then Color3.fromRGB(255, 138, 32) else Color3.fromRGB(255, 86, 22)
			hpPot.CFrame = trayCF * CFrame.new(0, 0.42, 0) * CFrame.Angles(0, 0, math.rad(90))
			hpRim.CFrame = trayCF * CFrame.new(0, 0.62, 0) * CFrame.Angles(0, 0, math.rad(90))
			local bubble = math.sin(now * 16) * 0.015
			local hpCF = trayCF * CFrame.new(visSloshX * 0.10, 0.63 + bubble - (1 - integFrac) * 0.24, visSloshZ * 0.10)
				* CFrame.Angles(math.rad(-visSloshZ * 22), 0, math.rad(-visSloshX * 22))
			hpBroth.CFrame = hpCF * CFrame.Angles(0, 0, math.rad(90))
			hpBroth.Color = spec.brothColorCold:Lerp(spec.brothColorHot, tempFrac)
			hpBroth.Transparency = if integFrac <= 0.02 then 1 else 0
			hpChili1.CFrame = hpCF * CFrame.new(-0.18, 0.04, 0.10) * CFrame.Angles(0, 0, math.rad(90))
			hpChili2.CFrame = hpCF * CFrame.new(0.20, 0.04, -0.14) * CFrame.Angles(0, 0, math.rad(90))
			hpSteam.Enabled = integFrac > 0.05
			hpSteam.Rate = math.floor(6 + tempFrac * 18)
		end

		-- Left Hand raising 3D Smartphone GPS right into view!
		local lowPhoneCF = camCF * CFrame.new(-1.12, -1.28, -1.55) * CFrame.Angles(math.rad(-48), math.rad(28), math.rad(16))
		local highPhoneCF = camCF * CFrame.new(-0.84, -0.14, -1.48) * CFrame.Angles(math.rad(-6), math.rad(18), math.rad(2))
		local pCF = lowPhoneCF:Lerp(highPhoneCF, phoneLiftAlpha)
		phoneBody.CFrame = pCF
		phoneScreen.CFrame = pCF * CFrame.new(0, 0, 0.042)
		lHand.CFrame = pCF * CFrame.new(-0.37, -0.28, 0.03)
		lArm.CFrame = CFrame.lookAt((camCF * CFrame.new(-1.38, -1.42, -0.35)).Position, lHand.Position) * CFrame.new(0, 0, -0.62)

		-- Update 3D Phone Screen live bike arrow & pulsing warning!
		local u, v = worldToMap(chassis.Position)
		pBikeDot.Position = UDim2.fromScale(u, v)
		pBikeDot.Rotation = math.deg(math.atan2(cf.LookVector.X, -cf.LookVector.Z))
		pWarn.BackgroundTransparency = if phoneOpen then (math.sin(now * 10) + 1) * 0.25 else 0.5
	elseif isDrvFP then
		-- Driver First-Person behind Cub handlebars + live 3D LCD Speedometer (NO MAP, NO PHONE!)
		local isBoost = bike:GetAttribute("IsBoosting") == true
		local speed = (bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number
		local wantFov = if isBoost then 82 else (70 + math.clamp(speed / 52, 0, 1) * 5)
		targetFov += (wantFov - targetFov) * math.min(1, cDt * 8)
		camera.FieldOfView = targetFov

		local camCF = cf * CFrame.new(0, 3.68 + bobY, -0.35) * CFrame.Angles(math.rad(-14), 0, 0)
		camera.CFrame = camCF

		setModelVisible(passVM, false)
		sgui.Enabled = false
		dArmL.Transparency = 0; dHandL.Transparency = 0; dArmR.Transparency = 0; dHandR.Transparency = 0

		local steerDeg = bike.FrontKnuckle.SteerHinge.CurrentAngle
		local steerRad = math.rad(steerDeg * 0.45)
		local barCF = cf * CFrame.new(0, 2.65, -1.65) * CFrame.Angles(0, steerRad, 0)
		dHandL.CFrame = barCF * CFrame.new(-1.32, 0.05, 0.08)
		dHandR.CFrame = barCF * CFrame.new(1.32, 0.05, 0.08)
		dArmL.CFrame = CFrame.lookAt((camCF * CFrame.new(-1.0, -0.95, -0.1)).Position, dHandL.Position) * CFrame.new(0, 0, -0.58)
		dArmR.CFrame = CFrame.lookAt((camCF * CFrame.new(1.0, -0.95, -0.1)).Position, dHandR.Position) * CFrame.new(0, 0, -0.58)
	else
		-- 3rd-person Combined Mode: hide viewmodels cleanly
		setModelVisible(passVM, false)
		setModelVisible(drvVM, false)
		sgui.Enabled = false
	end
end)
