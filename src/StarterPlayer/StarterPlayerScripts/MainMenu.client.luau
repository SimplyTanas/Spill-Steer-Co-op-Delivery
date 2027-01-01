--!strict
-- StarterPlayerScripts/MainMenu.client.luau
-- Vibrant Vietnamese street-food Main Menu UI for "ĐỪNG LÀM ĐỔ PHỞ! / Spill & Steer: Co-op Delivery"
-- Features: Live cinematic orbiting 3D camera around the alley & Cub bike,
--   * Role Picker (Phụ Xe Góc 1 / Tài Xế Góc 1 / Solo Kết Hợp)
--   * 5-Dish Showcase Cards with stars, multipliers & physics tips
--   * Play Now button, How-to-Play Guide modal, live Settings modal (SFX, Camera Shake, Sensitivity)
--   * Session earnings & deliveries counter chip, quick toggle via P or [MENU] button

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
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Initialize Menu & Settings attributes cleanly
localPlayer:SetAttribute("MenuOpen", true)
if localPlayer:GetAttribute("SfxMuted") == nil then localPlayer:SetAttribute("SfxMuted", false) end
if localPlayer:GetAttribute("CamShakeEnabled") == nil then localPlayer:SetAttribute("CamShakeEnabled", true) end
if localPlayer:GetAttribute("GraphicsQuality") == nil then localPlayer:SetAttribute("GraphicsQuality", "Cao") end
if localPlayer:GetAttribute("TimeOfDayPreset") == nil then localPlayer:SetAttribute("TimeOfDayPreset", "Chiều vàng") end
if localPlayer:GetAttribute("MouseSensScale") == nil then localPlayer:SetAttribute("MouseSensScale", 1.0) end
if localPlayer:GetAttribute("SoloViewMode") == nil then localPlayer:SetAttribute("SoloViewMode", "PassengerFP") end

local DISH_BLURBS = {
	PHO = "Nước lèo sóng sánh 2D, đọng vũng đường",
	BOBA = "8 ly rời trượt trên khay, rớt từng ly",
	PIZZA = "Xếp cao che mắt, lắc gió khi chạy nhanh",
	CAKE = "4 tầng lung lay, rất sợ gờ giảm tốc",
	HOTPOT = "Sôi đỏ rực, tràn là BỎNG giật tay!",
}

local totalEarned = 0
local totalOrders = 0

local gui = Instance.new("ScreenGui")
gui.Name = "MainMenuGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.Parent = playerGui

local function addCorner(i: GuiObject, r: number)
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = i
end
local function addStroke(i: GuiObject, col: Color3, thick: number)
	local s = Instance.new("UIStroke"); s.Color = col; s.Thickness = thick; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = i
end

-- Subtle warm-dark cinematic vignette backing (keeps live 3D alley crisp and bright!)
local root = Instance.new("Frame")
root.Name = "MenuRoot"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
root.BackgroundTransparency = 0.42
root.BorderSizePixel = 0
root.Parent = gui

local bgGrad = Instance.new("UIGradient")
bgGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 20, 30)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(28, 24, 18)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 22, 32)),
})
bgGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.12),
	NumberSequenceKeypoint.new(0.5, 0.65),
	NumberSequenceKeypoint.new(1, 0.18),
})
bgGrad.Parent = root

--// Top-Right Session Stats Chip
local statsChip = Instance.new("Frame")
statsChip.Name = "SessionStatsChip"
statsChip.AnchorPoint = Vector2.new(1, 0)
statsChip.Position = UDim2.new(1, -28, 0, 24)
statsChip.Size = UDim2.fromOffset(270, 42)
statsChip.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
statsChip.BackgroundTransparency = 0.12
statsChip.Parent = root
addCorner(statsChip, 12); addStroke(statsChip, Color3.fromRGB(245, 198, 72), 2)

local statsLbl = Instance.new("TextLabel")
statsLbl.Size = UDim2.new(1, -18, 1, 0); statsLbl.Position = UDim2.fromOffset(9, 0)
statsLbl.BackgroundTransparency = 1; statsLbl.Font = Enum.Font.GothamBold; statsLbl.TextSize = 13
statsLbl.TextColor3 = Color3.fromRGB(255, 234, 158)
statsLbl.Text = "Thưởng: 0đ  •  Đơn giao: 0"
statsLbl.Parent = statsChip

--// Left Hero Column (Logo + Role Picker + Play Button + Guide/Settings)
local leftCol = Instance.new("Frame")
leftCol.Name = "HeroLeftColumn"
leftCol.Position = UDim2.fromOffset(38, 42)
leftCol.Size = UDim2.fromOffset(396, 540)
leftCol.BackgroundTransparency = 1
leftCol.Parent = root

local badge = Instance.new("TextLabel")
badge.Size = UDim2.fromOffset(210, 28)
badge.Position = UDim2.fromOffset(0, 0)
badge.BackgroundColor3 = Color3.fromRGB(224, 62, 48)
badge.Font = Enum.Font.GothamBlack; badge.TextSize = 12; badge.TextColor3 = Color3.fromRGB(255, 248, 224)
badge.Text = "CO-OP BẤT ĐỐI XỨNG • ROBLOX"
badge.Parent = leftCol
addCorner(badge, 8)

local title = Instance.new("TextLabel")
title.Name = "GameTitle"
title.Position = UDim2.fromOffset(0, 34)
title.Size = UDim2.fromOffset(420, 62)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBlack; title.TextSize = 42; title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(255, 224, 102)
title.TextStrokeColor3 = Color3.fromRGB(36, 20, 10); title.TextStrokeTransparency = 0
title.Text = "ĐỪNG LÀM ĐỔ PHỞ!"
title.Parent = leftCol

local subTitle = Instance.new("TextLabel")
subTitle.Position = UDim2.fromOffset(2, 92)
subTitle.Size = UDim2.fromOffset(390, 24)
subTitle.BackgroundTransparency = 1
subTitle.Font = Enum.Font.GothamBold; subTitle.TextSize = 14; subTitle.TextXAlignment = Enum.TextXAlignment.Left
subTitle.TextColor3 = Color3.fromRGB(244, 246, 250)
subTitle.TextStrokeTransparency = 0.4
subTitle.Text = "Spill & Steer • Giao Hàng Bất Ổn"
subTitle.Parent = leftCol

-- Role Selector Card
local roleCard = Instance.new("Frame")
roleCard.Name = "RoleCard"
roleCard.Position = UDim2.fromOffset(0, 138)
roleCard.Size = UDim2.fromOffset(380, 96)
roleCard.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
roleCard.BackgroundTransparency = 0.1
roleCard.Parent = leftCol
addCorner(roleCard, 14); addStroke(roleCard, Color3.fromRGB(168, 85, 247), 2)

local roleTitle = Instance.new("TextLabel")
roleTitle.Position = UDim2.fromOffset(14, 8); roleTitle.Size = UDim2.fromOffset(350, 20)
roleTitle.BackgroundTransparency = 1; roleTitle.Font = Enum.Font.GothamBold; roleTitle.TextSize = 12
roleTitle.TextXAlignment = Enum.TextXAlignment.Left; roleTitle.TextColor3 = Color3.fromRGB(216, 198, 250)
roleTitle.Text = "CHỌN VAI TRÒ BẮT ĐẦU"
roleTitle.Parent = roleCard

local roleDefs = {
	{ id = "PassengerFP", label = "Phụ Xe\n(Góc 1 • Món+ĐT)", col = Color3.fromRGB(56, 189, 248) },
	{ id = "DriverFP", label = "Tài Xế\n(Góc 1 • Mù Map)", col = Color3.fromRGB(52, 211, 153) },
	{ id = "Combined", label = "Solo Cả 2\n(Góc nhìn 3)", col = Color3.fromRGB(192, 132, 252) },
}
local roleBtns: { [string]: TextButton } = {}
for i, rd in ipairs(roleDefs) do
	local b = Instance.new("TextButton")
	b.Name = "RoleBtn_" .. rd.id
	b.Position = UDim2.fromOffset(12 + (i - 1) * 120, 34)
	b.Size = UDim2.fromOffset(114, 50)
	b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
	b.Font = Enum.Font.GothamBold; b.TextSize = 11; b.TextWrapped = true
	b.TextColor3 = Color3.fromRGB(238, 242, 252)
	b.Text = rd.label
	b.Parent = roleCard
	addCorner(b, 9)
	roleBtns[rd.id] = b
	b.Activated:Connect(function()
		localPlayer:SetAttribute("SoloViewMode", rd.id)
	end)
end

-- BIG Glossy Emerald PLAY NOW Button
local playBtn = Instance.new("TextButton")
playBtn.Name = "PlayNowButton"
playBtn.Position = UDim2.fromOffset(0, 254)
playBtn.Size = UDim2.fromOffset(380, 66)
playBtn.BackgroundColor3 = Color3.fromRGB(34, 188, 92)
playBtn.Font = Enum.Font.GothamBlack; playBtn.TextSize = 24
playBtn.TextColor3 = Color3.new(1, 1, 1)
playBtn.Text = "CHƠI NGAY!"
playBtn.Parent = leftCol
addCorner(playBtn, 16); addStroke(playBtn, Color3.fromRGB(255, 255, 255), 3)

playBtn.Activated:Connect(function()
	localPlayer:SetAttribute("MenuOpen", false)
end)

-- Secondary Action Row: Guide + Settings
local guideBtn = Instance.new("TextButton")
guideBtn.Name = "GuideButton"
guideBtn.Position = UDim2.fromOffset(0, 336)
guideBtn.Size = UDim2.fromOffset(184, 48)
guideBtn.BackgroundColor3 = Color3.fromRGB(42, 52, 72)
guideBtn.Font = Enum.Font.GothamBold; guideBtn.TextSize = 14; guideBtn.TextColor3 = Color3.fromRGB(244, 248, 255)
guideBtn.Text = "HƯỚNG DẪN"
guideBtn.Parent = leftCol
addCorner(guideBtn, 12); addStroke(guideBtn, Color3.fromRGB(96, 165, 250), 2)

local settingsBtn = Instance.new("TextButton")
settingsBtn.Name = "SettingsButton"
settingsBtn.Position = UDim2.fromOffset(196, 336)
settingsBtn.Size = UDim2.fromOffset(184, 48)
settingsBtn.BackgroundColor3 = Color3.fromRGB(42, 52, 72)
settingsBtn.Font = Enum.Font.GothamBold; settingsBtn.TextSize = 14; settingsBtn.TextColor3 = Color3.fromRGB(244, 248, 255)
settingsBtn.Text = "CÀI ĐẶT"
settingsBtn.Parent = leftCol
addCorner(settingsBtn, 12); addStroke(settingsBtn, Color3.fromRGB(250, 204, 21), 2)

-- Mini Tip Strip
local tipStrip = Instance.new("TextLabel")
tipStrip.Position = UDim2.fromOffset(0, 400)
tipStrip.Size = UDim2.fromOffset(380, 48)
tipStrip.BackgroundColor3 = Color3.fromRGB(22, 26, 36); tipStrip.BackgroundTransparency = 0.25
tipStrip.Font = Enum.Font.GothamMedium; tipStrip.TextSize = 12; tipStrip.TextWrapped = true
tipStrip.TextColor3 = Color3.fromRGB(224, 232, 246)
tipStrip.Text = "Mẹo: Người ngồi sau mở ĐT [M] chỉ đường nhưng tay giữ đồ sẽ yếu đi — liếc nhanh rồi tắt!"
tipStrip.Parent = leftCol
addCorner(tipStrip, 10)

--// Right Panel: 5-Dish Showcase Selector Card
local dishCard = Instance.new("Frame")
dishCard.Name = "MenuDishPanel"
dishCard.AnchorPoint = Vector2.new(1, 0)
dishCard.Position = UDim2.new(1, -28, 0, 82)
dishCard.Size = UDim2.fromOffset(358, 434)
dishCard.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
dishCard.BackgroundTransparency = 0.1
dishCard.Parent = root
addCorner(dishCard, 16); addStroke(dishCard, Color3.fromRGB(250, 204, 21), 2.5)

local dishPanelTitle = Instance.new("TextLabel")
dishPanelTitle.Position = UDim2.fromOffset(16, 12); dishPanelTitle.Size = UDim2.fromOffset(326, 26)
dishPanelTitle.BackgroundTransparency = 1; dishPanelTitle.Font = Enum.Font.GothamBlack; dishPanelTitle.TextSize = 16
dishPanelTitle.TextXAlignment = Enum.TextXAlignment.Left; dishPanelTitle.TextColor3 = Color3.fromRGB(255, 226, 122)
dishPanelTitle.Text = "CHỌN MÓN GIAO HÀNG"
dishPanelTitle.Parent = dishCard

local dishCards: { [string]: { btn: TextButton, stroke: UIStroke } } = {}
for i, did in ipairs(DishCatalog.ORDER) do
	local spec = DishCatalog.get(did)
	local b = Instance.new("TextButton")
	b.Name = "MenuDish_" .. did
	b.Position = UDim2.fromOffset(14, 48 + (i - 1) * 75)
	b.Size = UDim2.fromOffset(330, 66)
	b.BackgroundColor3 = Color3.fromRGB(36, 40, 54)
	b.AutoButtonColor = true
	b.Text = ""
	b.Parent = dishCard
	addCorner(b, 12)
	local st = Instance.new("UIStroke")
	st.Color = spec.badgeColor; st.Thickness = 2; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = b

	local pill = Instance.new("Frame")
	pill.Position = UDim2.fromOffset(10, 11); pill.Size = UDim2.fromOffset(12, 44)
	pill.BackgroundColor3 = spec.badgeColor; pill.Parent = b; addCorner(pill, 6)

	local nm = Instance.new("TextLabel")
	nm.Position = UDim2.fromOffset(32, 8); nm.Size = UDim2.fromOffset(210, 24)
	nm.BackgroundTransparency = 1; nm.Font = Enum.Font.GothamBlack; nm.TextSize = 14
	nm.TextXAlignment = Enum.TextXAlignment.Left; nm.TextColor3 = Color3.new(1, 1, 1)
	nm.Text = spec.name; nm.Parent = b

	local desc = Instance.new("TextLabel")
	desc.Position = UDim2.fromOffset(32, 34); desc.Size = UDim2.fromOffset(220, 22)
	desc.BackgroundTransparency = 1; desc.Font = Enum.Font.GothamMedium; desc.TextSize = 11
	desc.TextXAlignment = Enum.TextXAlignment.Left; desc.TextColor3 = Color3.fromRGB(198, 208, 224)
	desc.Text = DISH_BLURBS[did] or spec.difficultyLabel; desc.Parent = b

	local meta = Instance.new("TextLabel")
	meta.AnchorPoint = Vector2.new(1, 0); meta.Position = UDim2.new(1, -10, 0, 10)
	meta.Size = UDim2.fromOffset(92, 44); meta.BackgroundTransparency = 1
	meta.Font = Enum.Font.GothamBold; meta.TextSize = 11; meta.TextXAlignment = Enum.TextXAlignment.Right
	meta.TextColor3 = Color3.fromRGB(255, 224, 112)
	meta.Text = string.format("%s\nx%.1f • %s", string.rep("★", spec.difficultyStars), spec.rewardMultiplier, spec.difficultyLabel)
	meta.Parent = b

	dishCards[did] = { btn = b, stroke = st }
	b.Activated:Connect(function()
		remotes.OrderAction:FireServer({ action = "SelectDish", dishId = did })
	end)
end

--// Bottom-Center 5-Bike Selector Pill Bar (switch detailed drivable Honda model!)
local bikeBar = Instance.new("Frame")
bikeBar.Name = "MenuBikeSelector"
bikeBar.AnchorPoint = Vector2.new(0.5, 1)
bikeBar.Position = UDim2.new(0.5, 0, 1, -20)
bikeBar.Size = UDim2.fromOffset(632, 68)
bikeBar.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
bikeBar.BackgroundTransparency = 0.08
bikeBar.Parent = root
addCorner(bikeBar, 14); addStroke(bikeBar, Color3.fromRGB(56, 189, 248), 2)

local bikeBarTitle = Instance.new("TextLabel")
bikeBarTitle.Position = UDim2.fromOffset(14, 4); bikeBarTitle.Size = UDim2.fromOffset(604, 18)
bikeBarTitle.BackgroundTransparency = 1; bikeBarTitle.Font = Enum.Font.GothamBlack; bikeBarTitle.TextSize = 11
bikeBarTitle.TextXAlignment = Enum.TextXAlignment.Left; bikeBarTitle.TextColor3 = Color3.fromRGB(186, 230, 253)
bikeBarTitle.Text = "CHỌN XE GIAO HÀNG [B] — MỖI XE ĐỘNG CƠ & ĐỒNG HỒ RIÊNG!"
bikeBarTitle.Parent = bikeBar

local bikeBtns: { [string]: { btn: TextButton, col: Color3 } } = {}
for i, bid in ipairs(BikeCatalog.ORDER) do
	local bs = BikeCatalog.get(bid)
	local b = Instance.new("TextButton")
	b.Name = "BikeBtn_" .. bid
	b.Position = UDim2.fromOffset(12 + (i - 1) * 123, 25)
	b.Size = UDim2.fromOffset(115, 36)
	b.BackgroundColor3 = Color3.fromRGB(40, 46, 62)
	b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.TextWrapped = true
	b.TextColor3 = Color3.fromRGB(238, 242, 252)
	b.Text = string.format("%s\n~%dkm/h", bs.shortName, math.floor(bs.maxSpeed * bs.speedToKmh + 0.5))
	b.Parent = bikeBar
	addCorner(b, 8)
	bikeBtns[bid] = { btn = b, col = bs.badgeColor }
	b.Activated:Connect(function()
		remotes.OrderAction:FireServer({ action = "SelectBike", bikeId = bid })
	end)
end

--// Modal Overlay: Guide (Hướng dẫn)
local guideModal = Instance.new("Frame")
guideModal.Name = "GuideModal"
guideModal.AnchorPoint = Vector2.new(0.5, 0.5); guideModal.Position = UDim2.fromScale(0.5, 0.5)
guideModal.Size = UDim2.fromOffset(520, 380); guideModal.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
guideModal.Visible = false; guideModal.ZIndex = 30; guideModal.Parent = root
addCorner(guideModal, 18); addStroke(guideModal, Color3.fromRGB(96, 165, 250), 3)

local gTitle = Instance.new("TextLabel")
gTitle.Position = UDim2.fromOffset(20, 14); gTitle.Size = UDim2.fromOffset(420, 32)
gTitle.BackgroundTransparency = 1; gTitle.Font = Enum.Font.GothamBlack; gTitle.TextSize = 20
gTitle.TextXAlignment = Enum.TextXAlignment.Left; gTitle.TextColor3 = Color3.fromRGB(255, 232, 148)
gTitle.Text = "HƯỚNG DẪN CHƠI"; gTitle.ZIndex = 31; gTitle.Parent = guideModal

local gBody = Instance.new("TextLabel")
gBody.Position = UDim2.fromOffset(22, 56); gBody.Size = UDim2.fromOffset(476, 250)
gBody.BackgroundColor3 = Color3.fromRGB(32, 38, 52); gBody.Font = Enum.Font.GothamMedium; gBody.TextSize = 14
gBody.TextXAlignment = Enum.TextXAlignment.Left; gBody.TextYAlignment = Enum.TextYAlignment.Top; gBody.TextWrapped = true
gBody.TextColor3 = Color3.fromRGB(238, 242, 252); gBody.ZIndex = 31
gBody.Text = "\n  TÀI XẾ (NGỒI TRƯỚC - KHÔNG CÓ MAP):\n  • W / A / S / D : Tăng ga, bẻ lái, phanh / lùi xe\n  • H : Bấm còi xe 3D  |  R : Dựng xe nếu lật\n\n  PHỤ XE (NGỒI SAU - GIỮ MÓN & XEM MAP):\n  • Q / E  hoặc  ↑ / ↓  hoặc  Giữ chuột phải rê : Giữ cân bằng khay 2D\n  • M : Giơ / Hạ Điện thoại GPS 3D (Mở ĐT = tay phải yếu đi!)\n  • 1: Rẽ trái!   2: Rẽ phải!   3: Đi chậm lại!   4: Sắp đổ rồi!\n\n  CHUNG:\n  • F : Nhận đơn tại Quán Phở / Giao tại Khách Hàng\n  • N : Đổi nhanh giữa 5 món ăn  |  Tab : Đổi góc nhìn Solo"
gBody.Parent = guideModal; addCorner(gBody, 12)

local gClose = Instance.new("TextButton")
gClose.AnchorPoint = Vector2.new(0.5, 1); gClose.Position = UDim2.new(0.5, 0, 1, -18)
gClose.Size = UDim2.fromOffset(180, 40); gClose.BackgroundColor3 = Color3.fromRGB(34, 188, 92)
gClose.Font = Enum.Font.GothamBlack; gClose.TextSize = 14; gClose.TextColor3 = Color3.new(1, 1, 1)
gClose.Text = "ĐÃ HIỂU!"; gClose.ZIndex = 31; gClose.Parent = guideModal; addCorner(gClose, 10)
gClose.Activated:Connect(function() guideModal.Visible = false end)

--// Modal Overlay: Settings (Cài đặt)
local setModal = Instance.new("Frame")
setModal.Name = "SettingsModal"
setModal.AnchorPoint = Vector2.new(0.5, 0.5); setModal.Position = UDim2.fromScale(0.5, 0.5)
setModal.Size = UDim2.fromOffset(468, 438); setModal.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
setModal.Visible = false; setModal.ZIndex = 30; setModal.Parent = root
addCorner(setModal, 18); addStroke(setModal, Color3.fromRGB(250, 204, 21), 3)

local sTitle = Instance.new("TextLabel")
sTitle.Position = UDim2.fromOffset(20, 14); sTitle.Size = UDim2.fromOffset(428, 32)
sTitle.BackgroundTransparency = 1; sTitle.Font = Enum.Font.GothamBlack; sTitle.TextSize = 20
sTitle.TextColor3 = Color3.fromRGB(255, 232, 148); sTitle.Text = "CÀI ĐẶT"; sTitle.ZIndex = 31; sTitle.Parent = setModal

local sfxBtn = Instance.new("TextButton")
sfxBtn.Name = "ToggleSfxButton"
sfxBtn.Position = UDim2.fromOffset(28, 58); sfxBtn.Size = UDim2.fromOffset(412, 40)
sfxBtn.BackgroundColor3 = Color3.fromRGB(34, 178, 86); sfxBtn.Font = Enum.Font.GothamBold; sfxBtn.TextSize = 14
sfxBtn.TextColor3 = Color3.new(1, 1, 1); sfxBtn.Text = "Âm thanh hiệu ứng (SFX): BẬT"; sfxBtn.ZIndex = 31; sfxBtn.Parent = setModal
addCorner(sfxBtn, 10)
sfxBtn.Activated:Connect(function()
	localPlayer:SetAttribute("SfxMuted", not (localPlayer:GetAttribute("SfxMuted") == true))
end)

local shakeBtn = Instance.new("TextButton")
shakeBtn.Name = "ToggleShakeButton"
shakeBtn.Position = UDim2.fromOffset(28, 108); shakeBtn.Size = UDim2.fromOffset(412, 40)
shakeBtn.BackgroundColor3 = Color3.fromRGB(34, 178, 86); shakeBtn.Font = Enum.Font.GothamBold; shakeBtn.TextSize = 14
shakeBtn.TextColor3 = Color3.new(1, 1, 1); shakeBtn.Text = "Rung camera va chạm: BẬT"; shakeBtn.ZIndex = 31; shakeBtn.Parent = setModal
addCorner(shakeBtn, 10)
shakeBtn.Activated:Connect(function()
	localPlayer:SetAttribute("CamShakeEnabled", localPlayer:GetAttribute("CamShakeEnabled") == false)
end)

-- Graphics Quality Selector
local gfxLabel = Instance.new("TextLabel")
gfxLabel.Position = UDim2.fromOffset(28, 162); gfxLabel.Size = UDim2.fromOffset(412, 22)
gfxLabel.BackgroundTransparency = 1; gfxLabel.Font = Enum.Font.GothamBold; gfxLabel.TextSize = 12
gfxLabel.TextXAlignment = Enum.TextXAlignment.Left; gfxLabel.TextColor3 = Color3.fromRGB(255, 224, 122)
gfxLabel.Text = "CHẤT LƯỢNG ĐỒ HỌA & ÁNH SÁNG"; gfxLabel.ZIndex = 31; gfxLabel.Parent = setModal

local GFX_DESCS: { [string]: string } = {
	["Thấp"] = "Tăng FPS tối đa — tắt bóng đổ, mây, tia nắng & bloom",
	["Trung bình"] = "Cân bằng mượt — bật bóng đổ & đèn lồng (tắt tia nắng)",
	["Cao"] = "Đẹp chân thật — bóng mềm, phản xạ PBR, tia nắng & mây 3D",
	["Rất cao"] = "Siêu nét điện ảnh — tăng bloom, độ sâu trường ảnh & mây dày",
}
local GFX_OPTIONS = {
	{ id = "Thấp", label = "Thấp", col = Color3.fromRGB(148, 163, 184) },
	{ id = "Trung bình", label = "Trung bình", col = Color3.fromRGB(56, 189, 248) },
	{ id = "Cao", label = "Cao", col = Color3.fromRGB(52, 211, 153) },
	{ id = "Rất cao", label = "Rất cao", col = Color3.fromRGB(251, 191, 36) },
}
local gfxBtns: { [string]: TextButton } = {}
for i, opt in ipairs(GFX_OPTIONS) do
	local b = Instance.new("TextButton")
	b.Name = "GfxBtn_" .. tostring(i)
	b.Position = UDim2.fromOffset(28 + (i - 1) * 105, 188)
	b.Size = UDim2.fromOffset(97, 38)
	b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
	b.Font = Enum.Font.GothamBold; b.TextSize = 12; b.TextColor3 = Color3.fromRGB(238, 242, 252)
	b.Text = opt.label; b.ZIndex = 31; b.Parent = setModal
	addCorner(b, 9)
	gfxBtns[opt.id] = b
	b.Activated:Connect(function()
		localPlayer:SetAttribute("GraphicsQuality", opt.id)
	end)
end

local gfxDescLbl = Instance.new("TextLabel")
gfxDescLbl.Name = "GraphicsDescLabel"
gfxDescLbl.Position = UDim2.fromOffset(28, 232); gfxDescLbl.Size = UDim2.fromOffset(412, 22)
gfxDescLbl.BackgroundTransparency = 1; gfxDescLbl.Font = Enum.Font.GothamMedium; gfxDescLbl.TextSize = 11
gfxDescLbl.TextXAlignment = Enum.TextXAlignment.Left; gfxDescLbl.TextColor3 = Color3.fromRGB(196, 208, 228)
gfxDescLbl.Text = GFX_DESCS["Cao"]; gfxDescLbl.ZIndex = 31; gfxDescLbl.Parent = setModal

-- Time-of-Day / Lighting Mood Selector
local todLabel = Instance.new("TextLabel")
todLabel.Position = UDim2.fromOffset(28, 266); todLabel.Size = UDim2.fromOffset(412, 22)
todLabel.BackgroundTransparency = 1; todLabel.Font = Enum.Font.GothamBold; todLabel.TextSize = 12
todLabel.TextXAlignment = Enum.TextXAlignment.Left; todLabel.TextColor3 = Color3.fromRGB(255, 224, 122)
todLabel.Text = "BẦU KHÔNG KHÍ / THỜI GIAN"; todLabel.ZIndex = 31; todLabel.Parent = setModal

local TOD_OPTIONS = {
	{ id = "Chiều vàng", label = "Chiều vàng", col = Color3.fromRGB(251, 146, 60) },
	{ id = "Ban ngày", label = "Ban ngày", col = Color3.fromRGB(96, 165, 250) },
	{ id = "Buổi tối", label = "Buổi tối", col = Color3.fromRGB(167, 139, 250) },
}
local todBtns: { [string]: TextButton } = {}
for i, opt in ipairs(TOD_OPTIONS) do
	local b = Instance.new("TextButton")
	b.Name = "TodBtn_" .. tostring(i)
	b.Position = UDim2.fromOffset(28 + (i - 1) * 140, 292)
	b.Size = UDim2.fromOffset(132, 38)
	b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
	b.Font = Enum.Font.GothamBold; b.TextSize = 12; b.TextColor3 = Color3.fromRGB(238, 242, 252)
	b.Text = opt.label; b.ZIndex = 31; b.Parent = setModal
	addCorner(b, 9)
	todBtns[opt.id] = b
	b.Activated:Connect(function()
		localPlayer:SetAttribute("TimeOfDayPreset", opt.id)
	end)
end

local sClose = Instance.new("TextButton")
sClose.AnchorPoint = Vector2.new(0.5, 1); sClose.Position = UDim2.new(0.5, 0, 1, -20)
sClose.Size = UDim2.fromOffset(190, 42); sClose.BackgroundColor3 = Color3.fromRGB(56, 132, 228)
sClose.Font = Enum.Font.GothamBlack; sClose.TextSize = 14; sClose.TextColor3 = Color3.new(1, 1, 1)
sClose.Text = "ĐÓNG"; sClose.ZIndex = 31; sClose.Parent = setModal; addCorner(sClose, 10)
sClose.Activated:Connect(function() setModal.Visible = false end)

guideBtn.Activated:Connect(function() setModal.Visible = false; guideModal.Visible = true end)
settingsBtn.Activated:Connect(function() guideModal.Visible = false; setModal.Visible = true end)

-- Track cumulative earnings cleanly!
remotes.DeliveryResult.OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" then
		totalOrders += 1
		totalEarned += (payload.payout or math.floor((payload.totalScore or 0) * 100))
	end
end)

-- Allow quick toggle with P or Esc-like hotkey
UserInputService.InputBegan:Connect(function(inp: InputObject, gp: boolean)
	if not gp and inp.KeyCode == Enum.KeyCode.P then
		localPlayer:SetAttribute("MenuOpen", not (localPlayer:GetAttribute("MenuOpen") == true))
	end
end)

-- Live Cinematic Orbit Camera around the Cub bike & Quán Phở while MenuOpen == true!
RunService.RenderStepped:Connect(function()
	local isOpen = localPlayer:GetAttribute("MenuOpen") == true
	root.Visible = isOpen
	if not isOpen then return end

	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
		local t = os.clock()
		local focus = bike.PrimaryPart.Position + Vector3.new(0, 1.8, -4.0)
		local swayX = math.sin(t * 0.35) * 3.8
		local camPos = focus + Vector3.new(swayX, 3.6 + math.sin(t * 0.5) * 0.35, 11.5)
		cam.CFrame = CFrame.lookAt(camPos, focus + Vector3.new(0, 0.2, -3.5))
		cam.FieldOfView = 62
	end

	-- Sync active Role highlights
	local curMode = (localPlayer:GetAttribute("SoloViewMode") or "PassengerFP") :: string
	for _, rd in ipairs(roleDefs) do
		local b = roleBtns[rd.id]
		if curMode == rd.id then
			b.BackgroundColor3 = rd.col
			b.TextColor3 = Color3.fromRGB(16, 20, 28)
		else
			b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
			b.TextColor3 = Color3.fromRGB(238, 242, 252)
		end
	end

	-- Sync active Dish card highlight
	local curDish = (bike:GetAttribute("CurrentDishId") or gameState:GetAttribute("CurrentDishId") or "PHO") :: string
	for did, entry in pairs(dishCards) do
		local spec = DishCatalog.get(did)
		if did == curDish then
			entry.btn.BackgroundColor3 = Color3.fromRGB(62, 54, 34)
			entry.stroke.Color = Color3.fromRGB(255, 224, 92)
			entry.stroke.Thickness = 3
		else
			entry.btn.BackgroundColor3 = Color3.fromRGB(36, 40, 54)
			entry.stroke.Color = spec.badgeColor
			entry.stroke.Thickness = 1.5
		end
	end

	-- Sync Settings & Session Stats
	local muted = localPlayer:GetAttribute("SfxMuted") == true
	sfxBtn.Text = if muted then "Âm thanh hiệu ứng (SFX): TẮT" else "Âm thanh hiệu ứng (SFX): BẬT"
	sfxBtn.BackgroundColor3 = if muted then Color3.fromRGB(190, 54, 54) else Color3.fromRGB(34, 178, 86)
	local shakeOn = localPlayer:GetAttribute("CamShakeEnabled") ~= false
	shakeBtn.Text = if shakeOn then "Rung camera va chạm: BẬT" else "Rung camera va chạm: TẮT"
	shakeBtn.BackgroundColor3 = if shakeOn then Color3.fromRGB(34, 178, 86) else Color3.fromRGB(190, 54, 54)

	local curGfx = tostring(localPlayer:GetAttribute("GraphicsQuality") or "Cao")
	for _, opt in ipairs(GFX_OPTIONS) do
		local b = gfxBtns[opt.id]
		if curGfx == opt.id then
			b.BackgroundColor3 = opt.col
			b.TextColor3 = Color3.fromRGB(16, 20, 28)
		else
			b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
			b.TextColor3 = Color3.fromRGB(238, 242, 252)
		end
	end
	gfxDescLbl.Text = GFX_DESCS[curGfx] or GFX_DESCS["Cao"]

	local curTod = tostring(localPlayer:GetAttribute("TimeOfDayPreset") or "Chiều vàng")
	for _, opt in ipairs(TOD_OPTIONS) do
		local b = todBtns[opt.id]
		if curTod == opt.id then
			b.BackgroundColor3 = opt.col
			b.TextColor3 = Color3.fromRGB(16, 20, 28)
		else
			b.BackgroundColor3 = Color3.fromRGB(44, 50, 64)
			b.TextColor3 = Color3.fromRGB(238, 242, 252)
		end
	end

	local curBike = tostring(bike:GetAttribute("ActiveBikeId") or "DREAM")
	for bid, entry in pairs(bikeBtns) do
		if curBike == bid then
			entry.btn.BackgroundColor3 = entry.col
			entry.btn.TextColor3 = Color3.fromRGB(16, 20, 28)
		else
			entry.btn.BackgroundColor3 = Color3.fromRGB(40, 46, 62)
			entry.btn.TextColor3 = Color3.fromRGB(238, 242, 252)
		end
	end

	statsLbl.Text = string.format("Thưởng: %dđ  •  Đơn giao: %d", totalEarned, totalOrders)
end)
