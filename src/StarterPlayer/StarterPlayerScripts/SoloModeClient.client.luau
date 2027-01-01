--!strict
-- StarterPlayerScripts/SoloModeClient.client.luau
-- Top-left Solo View Switcher (PassengerFP / DriverFP / Combined) + Top-right 5-Dish Selector Bar!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local DishCatalog = require(Shared:WaitForChild("DishCatalog"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

if localPlayer:GetAttribute("SoloViewMode") == nil then
	localPlayer:SetAttribute("SoloViewMode", "PassengerFP")
end

local gui = Instance.new("ScreenGui")
gui.Name = "SoloModeHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 15
gui.Parent = playerGui

local function addCorner(inst: GuiObject, r: number)
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = inst
end
local function addStroke(inst: GuiObject, col: Color3, thick: number)
	local s = Instance.new("UIStroke"); s.Color = col; s.Thickness = thick; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = inst
end

-- Top-Left View Switcher Pill
local panel = Instance.new("Frame")
panel.Name = "SoloModePanel"
panel.Position = UDim2.fromOffset(14, 12)
panel.Size = UDim2.fromOffset(252, 62)
panel.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
panel.BackgroundTransparency = 0.12
panel.Parent = gui
addCorner(panel, 11); addStroke(panel, Color3.fromRGB(168, 85, 247), 2)

local viewBtn = Instance.new("TextButton")
viewBtn.Name = "SoloViewSwitchButton"
viewBtn.Position = UDim2.fromOffset(8, 7)
viewBtn.Size = UDim2.fromOffset(236, 25)
viewBtn.BackgroundColor3 = Color3.fromRGB(126, 34, 206)
viewBtn.Font = Enum.Font.GothamBold; viewBtn.TextSize = 11; viewBtn.TextColor3 = Color3.new(1, 1, 1)
viewBtn.Text = "[Tab] Phụ Xe (Góc 1)"
viewBtn.Parent = panel
addCorner(viewBtn, 7)

local hintLabel = Instance.new("TextLabel")
hintLabel.Position = UDim2.fromOffset(8, 35); hintLabel.Size = UDim2.fromOffset(236, 20)
hintLabel.BackgroundTransparency = 1; hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 10; hintLabel.TextColor3 = Color3.fromRGB(216, 204, 242)
hintLabel.Text = "Q/E/↑↓ cân • M ĐT • N đổi món • 1-4 hô"
hintLabel.Parent = panel

local MODE_TEXT = {
	PassengerFP = "[Tab] Phụ Xe Góc 1 (Món + ĐT)",
	Passenger = "[Tab] Phụ Xe Góc 1 (Món + ĐT)",
	DriverFP = "[Tab] Tài Xế Góc 1 (Mù Map)",
	Driver = "[Tab] Tài Xế Góc 1 (Mù Map)",
	Combined = "[Tab] Solo Kết Hợp (Góc 3)",
}

viewBtn.Activated:Connect(function()
	local cur = localPlayer:GetAttribute("SoloViewMode")
	local nextMode = if cur == "PassengerFP" or cur == "Passenger" then "DriverFP"
		elseif cur == "DriverFP" or cur == "Driver" then "Combined"
		else "PassengerFP"
	localPlayer:SetAttribute("SoloViewMode", nextMode)
end)

-- Top-Right 5-Dish Selector Strip (pick dish anytime in Solo or before order start!)
local dishBar = Instance.new("Frame")
dishBar.Name = "DishSelectorBar"
dishBar.AnchorPoint = Vector2.new(1, 0)
dishBar.Position = UDim2.new(1, -14, 0, 12)
dishBar.Size = UDim2.fromOffset(366, 62)
dishBar.BackgroundColor3 = Color3.fromRGB(24, 26, 36)
dishBar.BackgroundTransparency = 0.1
dishBar.Parent = gui
addCorner(dishBar, 11); addStroke(dishBar, Color3.fromRGB(250, 204, 21), 2)

local dishHeader = Instance.new("TextLabel")
dishHeader.Name = "ActiveDishHeader"
dishHeader.Position = UDim2.fromOffset(10, 4)
dishHeader.Size = UDim2.new(1, -20, 0, 18)
dishHeader.BackgroundTransparency = 1
dishHeader.Font = Enum.Font.GothamBold; dishHeader.TextSize = 11
dishHeader.TextXAlignment = Enum.TextXAlignment.Left
dishHeader.TextColor3 = Color3.fromRGB(255, 232, 142)
dishHeader.Text = "CHỌN MÓN [N]: Tô Phở Nóng (★☆☆☆☆ • x1.0)"
dishHeader.Parent = dishBar

local dishBtns: { [string]: TextButton } = {}
local btnW = 67
for i, did in ipairs(DishCatalog.ORDER) do
	local spec = DishCatalog.get(did)
	local b = Instance.new("TextButton")
	b.Name = "DishBtn_" .. did
	b.Position = UDim2.fromOffset(8 + (i - 1) * (btnW + 4), 25)
	b.Size = UDim2.fromOffset(btnW, 30)
	b.BackgroundColor3 = Color3.fromRGB(48, 52, 66)
	b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.TextColor3 = Color3.new(1, 1, 1)
	b.TextWrapped = true
	b.Text = string.format("%s\n%s", spec.shortName, string.rep("★", spec.difficultyStars))
	b.Parent = dishBar
	addCorner(b, 7)
	dishBtns[did] = b

	b.Activated:Connect(function()
		remotes.OrderAction:FireServer({ action = "SelectDish", dishId = did })
	end)
end

local menuBtn = Instance.new("TextButton")
menuBtn.Name = "OpenMenuButton"
menuBtn.Position = UDim2.fromOffset(14, 80)
menuBtn.Size = UDim2.fromOffset(88, 26)
menuBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
menuBtn.Font = Enum.Font.GothamBold
menuBtn.TextSize = 11
menuBtn.TextColor3 = Color3.fromRGB(255, 232, 142)
menuBtn.Text = "[P] MENU"
menuBtn.Parent = gui
addCorner(menuBtn, 7)
addStroke(menuBtn, Color3.fromRGB(245, 198, 72), 1.5)
menuBtn.Activated:Connect(function()
	localPlayer:SetAttribute("MenuOpen", true)
end)

RunService.RenderStepped:Connect(function()
	local menuOpen = localPlayer:GetAttribute("MenuOpen") == true
	local solo = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	panel.Visible = solo and not menuOpen
	menuBtn.Visible = not menuOpen
	local mode = (localPlayer:GetAttribute("SoloViewMode") or "PassengerFP") :: string
	viewBtn.Text = MODE_TEXT[mode] or MODE_TEXT.PassengerFP

	local phase = gameState:GetAttribute(NetContract.GameStateAttributes.OrderPhase)
	dishBar.Visible = (not menuOpen) and (solo or phase ~= NetContract.OrderPhase.InTransit)
	local curDish = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	local spec = DishCatalog.get(curDish)
	dishHeader.Text = string.format(
		"MÓN [N]: %s (%s • x%.1f • %s)",
		spec.name, string.rep("★", spec.difficultyStars), spec.rewardMultiplier, spec.difficultyLabel
	)
	for did, b in pairs(dishBtns) do
		local ds = DishCatalog.get(did)
		if did == curDish then
			b.BackgroundColor3 = ds.badgeColor
			b.TextColor3 = Color3.fromRGB(16, 20, 28)
		else
			b.BackgroundColor3 = Color3.fromRGB(48, 52, 66)
			b.TextColor3 = Color3.fromRGB(224, 232, 244)
		end
	end
end)
