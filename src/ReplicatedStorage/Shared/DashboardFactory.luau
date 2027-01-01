--!strict
-- ReplicatedStorage/Shared/DashboardFactory.luau
-- Builds 5 authentic, high-DPI animated Honda instrument clusters matching real-world layouts:
--   * DREAM_ANALOG:  Warm amber retro analog 0-140 dial, rotating needle, roller ODO, N-1-2-3-4 grid
--   * WAVE_ANALOG:   Sporty red-accented curved analog 0-160 dial, redline zone, N-4 strip, fuel arc
--   * VISION_HYBRID: Analog 0-140 dial above + recessed lower dark LCD (ODO, fuel bars, ISS, Key)
--   * VARIO_DIGITAL: Full negative-LCD digital cockpit (giant cyan digits, volt, trip, ABS/ISS/Key)
--   * SH_LUXURY:     Flagship dual-zone TFT/LCD cockpit (HSTC, ABS, RoadSync, 28°C, 12.8V, boost)

local BikeCatalog = require(script.Parent:WaitForChild("BikeCatalog"))

local DashboardFactory = {}

export type DashState = {
	kmh: number,
	rpmFrac: number,
	boostFuel: number,
	isBoosting: boolean,
	isDrifting: boolean,
	isBraking: boolean,
	kickDown: boolean,
	steer: number, -- -1 left, +1 right
	time: number,
}

local function mkFrame(parent: Instance, name: string, pos: UDim2, sz: UDim2, bg: Color3, transp: number?, z: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = sz
	f.BackgroundColor3 = bg
	f.BackgroundTransparency = transp or 0
	f.BorderSizePixel = 0
	f.ZIndex = z or 1
	f.Parent = parent
	return f
end

local function mkCorner(parent: GuiObject, r: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = parent
end

local function mkStroke(parent: GuiObject, col: Color3, thick: number)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function mkLabel(parent: Instance, name: string, pos: UDim2, sz: UDim2, text: string, col: Color3, font: Enum.Font?, z: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = pos
	l.Size = sz
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.GothamBold
	l.TextScaled = true
	l.TextColor3 = col
	l.Text = text
	l.ZIndex = z or 3
	l.Parent = parent
	return l
end

-- Build radial dial tick marks + numbers + rotating needle anchor!
local function buildAnalogDial(
	parent: Frame,
	centerScale: Vector2,
	radiusScale: number,
	maxKmh: number,
	tickColor: Color3,
	redZoneStart: number,
	needleColor: Color3
): Frame
	local dial = mkFrame(parent, "DialCircle", UDim2.fromScale(centerScale.X - radiusScale, centerScale.Y - radiusScale), UDim2.fromScale(radiusScale * 2, radiusScale * 2), Color3.fromRGB(16, 18, 22), 0.15, 2)
	dial.SizeConstraint = Enum.SizeConstraint.RelativeYY
	dial.AnchorPoint = Vector2.new(0.5, 0.5)
	dial.Position = UDim2.fromScale(centerScale.X, centerScale.Y)
	dial.Size = UDim2.fromScale(radiusScale * 2, radiusScale * 2)
	mkCorner(dial, UDim.new(1, 0))
	mkStroke(dial, tickColor, 2.5)

	local startDeg = -130
	local sweepDeg = 260
	local step = 20
	for kmh = 0, maxKmh, step do
		local frac = kmh / maxKmh
		local angDeg = startDeg + frac * sweepDeg
		local angRad = math.rad(angDeg - 90)
		local isRed = kmh >= redZoneStart
		local tCol = if isRed then Color3.fromRGB(239, 68, 68) else tickColor

		local tx = 0.5 + math.cos(angRad) * 0.42
		local ty = 0.5 + math.sin(angRad) * 0.42
		local tick = mkFrame(dial, "Tick_" .. kmh, UDim2.fromScale(tx, ty), UDim2.fromScale(0.03, 0.11), tCol, 0, 3)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Rotation = angDeg

		if kmh % 40 == 0 or kmh == 20 or kmh == maxKmh then
			local lx = 0.5 + math.cos(angRad) * 0.29
			local ly = 0.5 + math.sin(angRad) * 0.29
			local lbl = mkLabel(dial, "Lbl_" .. kmh, UDim2.fromScale(lx - 0.1, ly - 0.08), UDim2.fromScale(0.20, 0.16), tostring(kmh), tCol, Enum.Font.GothamBlack, 4)
			lbl.TextXAlignment = Enum.TextXAlignment.Center
		end
	end

	-- Needle pivot right at center (rotates -130..+130 deg!)
	local pivot = mkFrame(dial, "NeedlePivot", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.1, 0.1), Color3.new(0, 0, 0), 1, 6)
	pivot.AnchorPoint = Vector2.new(0.5, 0.5)
	pivot.Rotation = startDeg
	local arm = mkFrame(pivot, "NeedleArm", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.45, 3.8), needleColor, 0, 7)
	arm.AnchorPoint = Vector2.new(0.5, 0.88)
	mkCorner(arm, UDim.new(1, 0))
	local cap = mkFrame(dial, "NeedleCap", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.16, 0.16), Color3.fromRGB(32, 36, 42), 0, 8)
	cap.AnchorPoint = Vector2.new(0.5, 0.5)
	mkCorner(cap, UDim.new(1, 0))
	mkStroke(cap, Color3.fromRGB(160, 170, 182), 1.5)

	return pivot
end

local function buildGearRow(parent: Frame, pos: UDim2, sz: UDim2)
	local box = mkFrame(parent, "GearGrid", pos, sz, Color3.fromRGB(12, 14, 18), 0.1, 4)
	mkCorner(box, UDim.new(0.15, 0))
	local gears = { "N", "1", "2", "3", "4" }
	for i, g in ipairs(gears) do
		local cell = mkFrame(box, "Gear_" .. g, UDim2.fromScale((i - 1) * 0.2 + 0.015, 0.08), UDim2.fromScale(0.17, 0.84), Color3.fromRGB(28, 32, 38), 0, 5)
		mkCorner(cell, UDim.new(0.2, 0))
		mkLabel(cell, "GText", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), g, Color3.fromRGB(110, 120, 130), Enum.Font.GothamBlack, 6)
	end
end

local function buildTurnSignals(parent: Frame)
	local l = mkLabel(parent, "TurnL", UDim2.fromScale(0.03, 0.05), UDim2.fromScale(0.09, 0.16), "◄", Color3.fromRGB(34, 70, 44), Enum.Font.GothamBlack, 6)
	l.TextXAlignment = Enum.TextXAlignment.Left
	local r = mkLabel(parent, "TurnR", UDim2.fromScale(0.88, 0.05), UDim2.fromScale(0.09, 0.16), "►", Color3.fromRGB(34, 70, 44), Enum.Font.GothamBlack, 6)
	r.TextXAlignment = Enum.TextXAlignment.Right
end

function DashboardFactory.buildSurfaceGui(screenPart: BasePart, spec: BikeCatalog.BikeSpec): SurfaceGui
	local old = screenPart:FindFirstChild("DashGui")
	if old then old:Destroy() end

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "DashGui"
	sgui.Face = Enum.NormalId.Back -- +Z faces driver eyes!
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sgui.PixelsPerStud = 420
	sgui.LightInfluence = 0.05
	sgui.Adornee = screenPart
	sgui.Parent = screenPart

	local bg = mkFrame(sgui, "Root", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(14, 16, 20), 0, 1)
	bg:SetAttribute("DashType", spec.dashType)
	bg:SetAttribute("MaxDisplayKmh", spec.maxDisplayKmh)
	bg:SetAttribute("IsSemiAuto", spec.isSemiAuto)
	mkCorner(bg, UDim.new(0.08, 0))
	buildTurnSignals(bg)

	if spec.dashType == "DREAM_ANALOG" then
		-- Retro Honda Dream II warm amber analog cluster
		bg.BackgroundColor3 = Color3.fromRGB(28, 20, 16)
		mkStroke(bg, Color3.fromRGB(148, 108, 68), 3)
		buildAnalogDial(bg, Vector2.new(0.37, 0.50), 0.44, spec.maxDisplayKmh, Color3.fromRGB(255, 224, 160), 100, Color3.fromRGB(255, 118, 38))
		mkLabel(bg, "BrandTag", UDim2.fromScale(0.65, 0.08), UDim2.fromScale(0.30, 0.14), "DREAM II", Color3.fromRGB(255, 214, 132), Enum.Font.GothamBlack, 4)
		local odo = mkFrame(bg, "OdoBox", UDim2.fromScale(0.65, 0.24), UDim2.fromScale(0.30, 0.15), Color3.fromRGB(8, 8, 10), 0, 3)
		mkCorner(odo, UDim.new(0.15, 0))
		mkLabel(odo, "OdoVal", UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.88, 0.88), "048215", Color3.fromRGB(244, 240, 224), Enum.Font.Code, 4)
		buildGearRow(bg, UDim2.fromScale(0.64, 0.43), UDim2.fromScale(0.33, 0.19))
		mkLabel(bg, "DigitalKmh", UDim2.fromScale(0.65, 0.65), UDim2.fromScale(0.30, 0.16), "000 km/h", Color3.fromRGB(255, 210, 120), Enum.Font.GothamBlack, 4)

	elseif spec.dashType == "WAVE_ANALOG" then
		-- Sporty Honda Wave Alpha red-trimmed cluster
		bg.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
		mkStroke(bg, Color3.fromRGB(220, 46, 46), 3.5)
		buildAnalogDial(bg, Vector2.new(0.36, 0.50), 0.44, spec.maxDisplayKmh, Color3.fromRGB(248, 250, 252), 100, Color3.fromRGB(239, 68, 68))
		mkLabel(bg, "BrandTag", UDim2.fromScale(0.65, 0.08), UDim2.fromScale(0.30, 0.14), "WAVE α", Color3.fromRGB(248, 113, 113), Enum.Font.GothamBlack, 4)
		local odo = mkFrame(bg, "OdoBox", UDim2.fromScale(0.65, 0.24), UDim2.fromScale(0.30, 0.15), Color3.fromRGB(10, 10, 14), 0, 3)
		mkCorner(odo, UDim.new(0.15, 0))
		mkLabel(odo, "OdoVal", UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.88, 0.88), "012480", Color3.fromRGB(248, 250, 252), Enum.Font.Code, 4)
		buildGearRow(bg, UDim2.fromScale(0.64, 0.43), UDim2.fromScale(0.33, 0.19))
		mkLabel(bg, "DigitalKmh", UDim2.fromScale(0.65, 0.65), UDim2.fromScale(0.30, 0.16), "000 km/h", Color3.fromRGB(255, 220, 110), Enum.Font.GothamBlack, 4)

	elseif spec.dashType == "VISION_HYBRID" then
		-- Modern Honda Vision analog top + recessed LCD bottom
		bg.BackgroundColor3 = Color3.fromRGB(24, 30, 38)
		mkStroke(bg, Color3.fromRGB(190, 206, 224), 3)
		buildAnalogDial(bg, Vector2.new(0.36, 0.47), 0.42, spec.maxDisplayKmh, Color3.fromRGB(224, 242, 254), 100, Color3.fromRGB(56, 189, 248))
		mkLabel(bg, "BrandTag", UDim2.fromScale(0.64, 0.08), UDim2.fromScale(0.31, 0.14), "VISION eSP", Color3.fromRGB(186, 230, 253), Enum.Font.GothamBlack, 4)
		local lcd = mkFrame(bg, "LowerLCD", UDim2.fromScale(0.62, 0.24), UDim2.fromScale(0.34, 0.56), Color3.fromRGB(132, 162, 152), 0, 3)
		mkCorner(lcd, UDim.new(0.12, 0))
		mkStroke(lcd, Color3.fromRGB(48, 62, 58), 2)
		mkLabel(lcd, "DigitalKmh", UDim2.fromScale(0.06, 0.04), UDim2.fromScale(0.88, 0.34), "000", Color3.fromRGB(18, 28, 26), Enum.Font.Code, 4)
		mkLabel(lcd, "LcdMeta", UDim2.fromScale(0.06, 0.40), UDim2.fromScale(0.88, 0.24), "ODO 008342", Color3.fromRGB(24, 36, 32), Enum.Font.Code, 4)
		mkLabel(lcd, "LcdIcons", UDim2.fromScale(0.06, 0.66), UDim2.fromScale(0.88, 0.28), "ISS [A] • KEY", Color3.fromRGB(14, 92, 48), Enum.Font.GothamBlack, 4)

	elseif spec.dashType == "VARIO_DIGITAL" then
		-- Aggressive angular Honda Vario negative-LCD full digital cockpit
		bg.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
		mkStroke(bg, Color3.fromRGB(56, 189, 248), 3)
		mkLabel(bg, "BrandTag", UDim2.fromScale(0.14, 0.05), UDim2.fromScale(0.42, 0.14), "VARIO 150 eSP+", Color3.fromRGB(56, 189, 248), Enum.Font.GothamBlack, 4)
		mkLabel(bg, "VoltTag", UDim2.fromScale(0.58, 0.05), UDim2.fromScale(0.28, 0.14), "12.6V  •  ABS", Color3.fromRGB(250, 204, 21), Enum.Font.Code, 4)
		local dig = mkLabel(bg, "DigitalKmh", UDim2.fromScale(0.06, 0.20), UDim2.fromScale(0.62, 0.50), "000", Color3.fromRGB(224, 248, 255), Enum.Font.Code, 4)
		dig.TextXAlignment = Enum.TextXAlignment.Right
		mkLabel(bg, "UnitKmh", UDim2.fromScale(0.70, 0.26), UDim2.fromScale(0.24, 0.20), "KM/H", Color3.fromRGB(56, 189, 248), Enum.Font.GothamBlack, 4)
		mkLabel(bg, "TripMeta", UDim2.fromScale(0.70, 0.48), UDim2.fromScale(0.26, 0.18), "TRIP 24.6", Color3.fromRGB(162, 186, 210), Enum.Font.Code, 4)
		local rpmTrack = mkFrame(bg, "RpmTrack", UDim2.fromScale(0.06, 0.72), UDim2.fromScale(0.88, 0.08), Color3.fromRGB(24, 34, 48), 0, 3)
		mkCorner(rpmTrack, UDim.new(1, 0))
		local rpmFill = mkFrame(rpmTrack, "RpmFill", UDim2.fromScale(0, 0), UDim2.fromScale(0.08, 1), Color3.fromRGB(56, 189, 248), 0, 4)
		mkCorner(rpmFill, UDim.new(1, 0))

	else -- SH_LUXURY
		-- Flagship Honda SH 160i dual-zone TFT/negative-LCD luxury dash
		bg.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
		mkStroke(bg, Color3.fromRGB(226, 232, 240), 3.5)
		mkLabel(bg, "BrandTag", UDim2.fromScale(0.14, 0.05), UDim2.fromScale(0.40, 0.13), "HONDA SH 160i", Color3.fromRGB(250, 204, 21), Enum.Font.GothamBlack, 4)
		mkLabel(bg, "SysTag", UDim2.fromScale(0.56, 0.05), UDim2.fromScale(0.30, 0.13), "HSTC • ABS • 28°C", Color3.fromRGB(125, 211, 252), Enum.Font.GothamBold, 4)
		local divider = mkFrame(bg, "Div", UDim2.fromScale(0.54, 0.22), UDim2.fromScale(0.01, 0.54), Color3.fromRGB(148, 163, 184), 0.3, 3)
		local dig = mkLabel(bg, "DigitalKmh", UDim2.fromScale(0.04, 0.22), UDim2.fromScale(0.48, 0.48), "000", Color3.fromRGB(248, 252, 255), Enum.Font.GothamBlack, 4)
		dig.TextXAlignment = Enum.TextXAlignment.Center
		mkLabel(bg, "UnitKmh", UDim2.fromScale(0.04, 0.66), UDim2.fromScale(0.48, 0.12), "KM/H  •  ROADSYNC", Color3.fromRGB(186, 230, 253), Enum.Font.GothamBold, 4)
		mkLabel(bg, "MidInfo", UDim2.fromScale(0.58, 0.24), UDim2.fromScale(0.38, 0.22), "12.8V  •  44.8 km/L", Color3.fromRGB(224, 232, 244), Enum.Font.Code, 4)
		mkLabel(bg, "OdoVal", UDim2.fromScale(0.58, 0.48), UDim2.fromScale(0.38, 0.20), "ODO 003190 km", Color3.fromRGB(148, 163, 184), Enum.Font.Code, 4)
		local rpmTrack = mkFrame(bg, "RpmTrack", UDim2.fromScale(0.58, 0.70), UDim2.fromScale(0.36, 0.08), Color3.fromRGB(30, 40, 58), 0, 3)
		mkCorner(rpmTrack, UDim.new(1, 0))
		local rpmFill = mkFrame(rpmTrack, "RpmFill", UDim2.fromScale(0, 0), UDim2.fromScale(0.08, 1), Color3.fromRGB(250, 204, 21), 0, 4)
		mkCorner(rpmFill, UDim.new(1, 0))
	end

	-- Shared bottom status strip: Kickstand badge + Boost energy bar + Drift/Brake state!
	local statusRow = mkFrame(bg, "StatusRow", UDim2.fromScale(0.04, 0.83), UDim2.fromScale(0.92, 0.14), Color3.fromRGB(12, 16, 22), 0.15, 5)
	mkCorner(statusRow, UDim.new(0.25, 0))
	mkLabel(statusRow, "KickTag", UDim2.fromScale(0.02, 0.06), UDim2.fromScale(0.28, 0.88), "CHỐNG: HẠ", Color3.fromRGB(251, 191, 36), Enum.Font.GothamBlack, 6)
	mkLabel(statusRow, "StateTag", UDim2.fromScale(0.31, 0.06), UDim2.fromScale(0.28, 0.88), "SẴN SÀNG", Color3.fromRGB(134, 239, 172), Enum.Font.GothamBlack, 6)
	local bTrack = mkFrame(statusRow, "BoostTrack", UDim2.fromScale(0.61, 0.22), UDim2.fromScale(0.37, 0.56), Color3.fromRGB(34, 42, 56), 0, 6)
	mkCorner(bTrack, UDim.new(1, 0))
	local bFill = mkFrame(bTrack, "BoostFill", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(56, 189, 248), 0, 7)
	mkCorner(bFill, UDim.new(1, 0))

	return sgui
end

function DashboardFactory.mountOnHandlebar(model: Model, spec: BikeCatalog.BikeSpec, handlebar: BasePart): (BasePart, BasePart, SurfaceGui)
	for _, n in ipairs({ "BikeDashHousing", "BikeDashScreen" }) do
		local old = model:FindFirstChild(n)
		if old then old:Destroy() end
	end

	local hCF = handlebar.CFrame * spec.dashOffsetFromHandlebar
	local housing = Instance.new("Part")
	housing.Name = "BikeDashHousing"
	housing.Size = spec.dashSize
	housing.Color = Color3.fromRGB(18, 22, 28)
	housing.Material = Enum.Material.SmoothPlastic
	housing.CanCollide = false
	housing.CanQuery = false
	housing.Massless = true
	housing.Anchored = handlebar.Anchored
	housing.CFrame = hCF
	housing.Parent = model

	local screen = Instance.new("Part")
	screen.Name = "BikeDashScreen"
	screen.Size = Vector3.new(spec.dashSize.X - 0.07, spec.dashSize.Y - 0.07, 0.025)
	screen.Color = Color3.fromRGB(12, 16, 22)
	screen.Material = Enum.Material.Neon
	screen.CanCollide = false
	screen.CanQuery = false
	screen.Massless = true
	screen.Anchored = handlebar.Anchored
	screen.CFrame = hCF * CFrame.new(0, 0, spec.dashSize.Z * 0.5 + 0.01)
	screen.Parent = model

	if not handlebar.Anchored then
		local wh = Instance.new("WeldConstraint")
		wh.Part0 = handlebar; wh.Part1 = housing; wh.Parent = housing
		local ws = Instance.new("WeldConstraint")
		ws.Part0 = housing; ws.Part1 = screen; ws.Parent = screen
	end

	local sgui = DashboardFactory.buildSurfaceGui(screen, spec)
	return housing, screen, sgui
end

function DashboardFactory.update(sgui: SurfaceGui?, st: DashState)
	if not sgui then return end
	local bg = sgui:FindFirstChild("Root") :: Frame?
	if not bg then return end

	local maxKmh = (bg:GetAttribute("MaxDisplayKmh") or 140) :: number
	local isSemi = bg:GetAttribute("IsSemiAuto") == true
	local kmh = math.clamp(math.floor(st.kmh + 0.5), 0, maxKmh)

	-- Rotate analog needle if present
	local dial = bg:FindFirstChild("DialCircle")
	local piv = dial and dial:FindFirstChild("NeedlePivot") :: Frame?
	if piv then
		piv.Rotation = -130 + (kmh / maxKmh) * 260
	end

	-- Update digital KM/H readout (either inside Root or LowerLCD)
	local dig = (bg:FindFirstChild("DigitalKmh", true)) :: TextLabel?
	if dig then
		if bg:GetAttribute("DashType") == "DREAM_ANALOG" or bg:GetAttribute("DashType") == "WAVE_ANALOG" then
			dig.Text = string.format("%03d km/h", kmh)
		else
			dig.Text = string.format("%03d", kmh)
		end
	end

	-- Gear box highlights (N, 1, 2, 3, 4) for semi-auto Dream / Wave
	if isSemi then
		local gearIdx = if kmh < 3 then 1 elseif kmh < 22 then 2 elseif kmh < 42 then 3 elseif kmh < 62 then 4 else 5
		local gNames = { "N", "1", "2", "3", "4" }
		local grid = bg:FindFirstChild("GearGrid")
		if grid then
			for i, gn in ipairs(gNames) do
				local cell = grid:FindFirstChild("Gear_" .. gn) :: Frame?
				local lbl = cell and cell:FindFirstChild("GText") :: TextLabel?
				if cell and lbl then
					if i == gearIdx then
						cell.BackgroundColor3 = if i == 1 then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(250, 204, 21)
						lbl.TextColor3 = Color3.fromRGB(16, 20, 28)
					else
						cell.BackgroundColor3 = Color3.fromRGB(28, 32, 38)
						lbl.TextColor3 = Color3.fromRGB(100, 110, 122)
					end
				end
			end
		end
	end

	-- RPM bar (Vario / SH)
	local rpmFill = bg:FindFirstChild("RpmFill", true) :: Frame?
	if rpmFill then
		rpmFill.Size = UDim2.fromScale(math.clamp(st.rpmFrac, 0.06, 1), 1)
		rpmFill.BackgroundColor3 = if st.isBoosting then Color3.fromRGB(251, 146, 60)
			elseif st.isDrifting then Color3.fromRGB(239, 68, 68)
			elseif bg:GetAttribute("DashType") == "SH_LUXURY" then Color3.fromRGB(250, 204, 21)
			else Color3.fromRGB(56, 189, 248)
	end

	-- Blinking Turn Signals when steering left/right
	local blink = math.sin(st.time * 12) > 0
	local tl = bg:FindFirstChild("TurnL") :: TextLabel?
	local tr = bg:FindFirstChild("TurnR") :: TextLabel?
	if tl then tl.TextColor3 = if st.steer < -0.15 and blink then Color3.fromRGB(74, 222, 128) else Color3.fromRGB(30, 56, 38) end
	if tr then tr.TextColor3 = if st.steer > 0.15 and blink then Color3.fromRGB(74, 222, 128) else Color3.fromRGB(30, 56, 38) end

	-- Shared Status Row
	local row = bg:FindFirstChild("StatusRow")
	if row then
		local kickLbl = row:FindFirstChild("KickTag") :: TextLabel?
		if kickLbl then
			kickLbl.Text = if st.kickDown then "CHỐNG: HẠ" else "CHỐNG: LÊN"
			kickLbl.TextColor3 = if st.kickDown then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(134, 239, 172)
		end
		local stateLbl = row:FindFirstChild("StateTag") :: TextLabel?
		if stateLbl then
			if st.isDrifting then stateLbl.Text = "DRIFT!"; stateLbl.TextColor3 = Color3.fromRGB(251, 146, 60)
			elseif st.isBoosting then stateLbl.Text = "BOOST!"; stateLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
			elseif st.isBraking then stateLbl.Text = "PHANH"; stateLbl.TextColor3 = Color3.fromRGB(248, 113, 113)
			else stateLbl.Text = "SẴN SÀNG"; stateLbl.TextColor3 = Color3.fromRGB(134, 239, 172) end
		end
		local bTrack = row:FindFirstChild("BoostTrack")
		local bFill = bTrack and bTrack:FindFirstChild("BoostFill") :: Frame?
		if bFill then
			bFill.Size = UDim2.fromScale(math.clamp(st.boostFuel / 100, 0, 1), 1)
			bFill.BackgroundColor3 = if st.isBoosting then Color3.fromRGB(251, 146, 60) else Color3.fromRGB(56, 189, 248)
		end
	end
end

return DashboardFactory
