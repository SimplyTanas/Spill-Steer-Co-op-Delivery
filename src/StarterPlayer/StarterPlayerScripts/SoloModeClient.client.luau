--!strict
-- StarterPlayerScripts/SoloModeClient.client.luau
-- Displays Solo Test Mode view switcher badge (Tab: Combined / Driver / Passenger) and quick seat button.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))

local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local driverSeat = bike:WaitForChild("DriverSeat") :: VehicleSeat
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

if localPlayer:GetAttribute("SoloViewMode") == nil then
	localPlayer:SetAttribute("SoloViewMode", "Combined")
end

local gui = Instance.new("ScreenGui")
gui.Name = "SoloModeHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 15
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "SoloModePanel"
panel.Position = UDim2.fromOffset(14, 12)
panel.Size = UDim2.fromOffset(230, 62)
panel.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
panel.BackgroundTransparency = 0.12
panel.Parent = gui

local c = Instance.new("UICorner")
c.CornerRadius = UDim.new(0, 11)
c.Parent = panel
local s = Instance.new("UIStroke")
s.Color = Color3.fromRGB(168, 85, 247)
s.Thickness = 2
s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
s.Parent = panel

local viewBtn = Instance.new("TextButton")
viewBtn.Name = "SoloViewSwitchButton"
viewBtn.Position = UDim2.fromOffset(8, 7)
viewBtn.Size = UDim2.fromOffset(214, 24)
viewBtn.BackgroundColor3 = Color3.fromRGB(126, 34, 206)
viewBtn.Font = Enum.Font.GothamBold
viewBtn.TextSize = 12
viewBtn.TextColor3 = Color3.new(1, 1, 1)
viewBtn.Text = "[Tab] Solo Kết Hợp"
viewBtn.Parent = panel
local vc = Instance.new("UICorner")
vc.CornerRadius = UDim.new(0, 7)
vc.Parent = viewBtn

local hintLabel = Instance.new("TextLabel")
hintLabel.Position = UDim2.fromOffset(8, 34)
hintLabel.Size = UDim2.fromOffset(214, 22)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 11
hintLabel.TextColor3 = Color3.fromRGB(216, 204, 242)
hintLabel.Text = "WASD lái • Q/E cân • M ĐT • 1-4 hô"
hintLabel.Parent = panel

local MODE_TEXT = {
	Combined = "[Tab] Solo Kết Hợp",
	Driver = "[Tab] Góc Tài Xế (Mù Map)",
	Passenger = "[Tab] Góc Phụ Xe",
}

viewBtn.Activated:Connect(function()
	local cur = localPlayer:GetAttribute("SoloViewMode")
	local nextMode = if cur == "Combined" then "Driver" elseif cur == "Driver" then "Passenger" else "Combined"
	localPlayer:SetAttribute("SoloViewMode", nextMode)
end)

RunService.RenderStepped:Connect(function()
	local solo = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	panel.Visible = solo
	local mode = (localPlayer:GetAttribute("SoloViewMode") or "Combined") :: string
	viewBtn.Text = MODE_TEXT[mode] or MODE_TEXT.Combined
end)

-- Friendly note: if player spawns right next to bike in Edit/Play Solo, DriverSeat works automatically on touch
driverSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
	if driverSeat.Occupant and localPlayer.Character and driverSeat.Occupant.Parent == localPlayer.Character then
		hintLabel.Text = "WASD lái • Q/E cân • M ĐT • 1-4 hô"
	end
end)
