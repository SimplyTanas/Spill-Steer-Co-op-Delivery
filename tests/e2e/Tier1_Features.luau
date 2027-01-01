--!strict
-- Tier1_Features.luau
-- 57 Opaque-Box Feature Coverage Tests (GF1-GF10) for "Spill & Steer: Co-op Delivery"
-- Pure Luau module: ZERO script.Parent, ZERO require(), ZERO private module coupling.

local CALLOUT_TEXTS: { [string]: string } = {
	LEFT = "Rẽ trái!",
	RIGHT = "Rẽ phải!",
	SLOW = "Đi chậm lại!",
	SPILL = "Sắp đổ rồi!",
}

local MINIMAP_FORBIDDEN_PATTERNS = {
	"minimap",
	"radar",
	"mapframe",
	"coursemap",
	"phonemap",
	"phoneframe",
	"bản đồ",
	"dropoffmarker",
	"customermarker",
	"destinationmarker",
	"waypoint",
}

-- ============================================================================
-- Local Opaque-Box Helpers (Public Workspace / PlayerGui / Remote APIs only)
-- ============================================================================

local function getChassis(bike: Model): BasePart?
	if bike.PrimaryPart and bike.PrimaryPart:IsA("BasePart") then
		return bike.PrimaryPart
	end
	local c = bike:FindFirstChild("Chassis")
	return if c and c:IsA("BasePart") then c else nil
end

local function getDriverSeat(bike: Model): VehicleSeat?
	local s = bike:FindFirstChild("DriverSeat", true)
	if s and s:IsA("VehicleSeat") then
		return s
	end
	return bike:FindFirstChildWhichIsA("VehicleSeat", true)
end

local function getPassengerSeat(bike: Model): Seat?
	local s = bike:FindFirstChild("PassengerSeat", true)
	if s and s:IsA("Seat") then
		return s
	end
	for _, d in ipairs(bike:GetDescendants()) do
		if d:IsA("Seat") and not d:IsA("VehicleSeat") then
			return d
		end
	end
	return nil
end

local function extractFirstNumber(text: string?): number?
	if type(text) ~= "string" then
		return nil
	end
	local m = string.match(text, "[-+]?%d+%.?%d*")
	return if m then tonumber(m) else nil
end

local function getHudContainer(ctx: any, patterns: { string }): Instance?
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	for _, child in ipairs(pg:GetChildren()) do
		if child:IsA("ScreenGui") then
			local lower = string.lower(child.Name)
			for _, p in ipairs(patterns) do
				if string.find(lower, string.lower(p), 1, true) then
					return child
				end
			end
		end
	end
	return ctx.findGuiByPattern(pg, patterns, false)
end

local function collectVisibleForbiddenMapOrMarkers(ctx: any, root: Instance): { string }
	local violations: { string } = {}
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("GuiObject") and ctx.isGuiVisible(desc) then
			if desc:IsA("ViewportFrame") then
				table.insert(violations, "Visible ViewportFrame: " .. desc:GetFullName())
			else
				local nameLower = string.lower(desc.Name)
				local textLower = ""
				if desc:IsA("TextLabel") or desc:IsA("TextButton") or desc:IsA("TextBox") then
					textLower = string.lower(desc.Text)
				end
				for _, pat in ipairs(MINIMAP_FORBIDDEN_PATTERNS) do
					if string.find(nameLower, pat, 1, true) or (#textLower > 0 and string.find(textLower, pat, 1, true)) then
						table.insert(violations, "Visible forbidden UI (" .. pat .. "): " .. desc:GetFullName())
						break
					end
				end
			end
		end
	end
	return violations
end

local function ensureSoloViewMode(ctx: any, desiredMode: string)
	-- desiredMode: "Combined" | "Driver" | "Passenger"
	local pg = ctx.getPlayerGui()
	ctx.assertTrue(pg ~= nil, "PlayerGui missing")

	local function matchesMode(): boolean
		local dHud = getHudContainer(ctx, { "driverhud", "driver" })
		local pHud = getHudContainer(ctx, { "passengerhud", "passenger" })
		local dVis = false
		local pVis = false
		if dHud then
			if dHud:IsA("ScreenGui") then
				for _, ch in ipairs(dHud:GetDescendants()) do
					if ch:IsA("GuiObject") and ctx.isGuiVisible(ch) then
						dVis = true
						break
					end
				end
			else
				dVis = ctx.isGuiVisible(dHud)
			end
		end
		if pHud then
			if pHud:IsA("ScreenGui") then
				for _, ch in ipairs(pHud:GetDescendants()) do
					if ch:IsA("GuiObject") and ctx.isGuiVisible(ch) then
						pVis = true
						break
					end
				end
			else
				pVis = ctx.isGuiVisible(pHud)
			end
		end

		local modeInd = ctx.findGuiByPattern(pg, { "soloview", "viewmode", "chế độ" }, true)
		local indText = ""
		if modeInd and (modeInd:IsA("TextLabel") or modeInd:IsA("TextButton")) then
			indText = string.lower(modeInd.Text)
		end

		if desiredMode == "Driver" then
			if string.find(indText, "driver", 1, true) or string.find(indText, "tài xế", 1, true) then
				return dVis and not pVis
			end
			return dVis and not pVis
		elseif desiredMode == "Passenger" then
			if string.find(indText, "passenger", 1, true) or string.find(indText, "phụ", 1, true) then
				return pVis
			end
			return pVis and not dVis
		else
			return dVis and pVis
		end
	end

	if matchesMode() then
		return
	end
	for _ = 1, 4 do
		ctx.keyPress("Tab", 0.08)
		ctx.sleep(0.25)
		if matchesMode() then
			return
		end
	end
end

local function ensureIdleOrderAndReset(ctx: any, seatDriver: boolean?)
	local phase = ctx.getGameAttr("OrderPhase")
	if phase ~= "Idle" then
		pcall(function()
			ctx.fireServer("OrderAction", { action = "RestartRun" })
		end)
		ctx.sleep(0.25)
	end
	ctx.fireServer("TogglePhone", { isOpen = false })
	ctx.fireServer("DriverHorn", { active = false })
	ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
	ctx.serverBridge("ResetToPickup", { seatDriver = seatDriver ~= false })
	ctx.waitFor(function()
		return ctx.getGameAttr("OrderPhase") == "Idle"
	end, 3, 0.05, "OrderPhase should reset to Idle")
end

local function ensureInTransitAtPickup(ctx: any)
	ensureIdleOrderAndReset(ctx, true)
	ctx.serverBridge("TeleportNearZone", { zoneName = "PickupZone", offset = { 0, 3, 0 }, snapToRoad = true })
	ctx.sleep(0.15)
	ctx.fireServer("OrderAction", { action = "AcceptOrder" })
	ctx.waitFor(function()
		return ctx.getGameAttr("OrderPhase") == "InTransit"
	end, 3, 0.05, "OrderPhase should transition to InTransit")
end

local function findHornAudioPlayer(ctx: any): AudioPlayer?
	local bike = ctx.getBike()
	local hornEmitter = bike and bike:FindFirstChild("HornEmitter", true)
	local roots: { Instance } = {}
	if bike then
		table.insert(roots, bike)
	end
	table.insert(roots, game:GetService("SoundService"))
	local pg = ctx.getPlayerGui()
	if pg then
		table.insert(roots, pg)
	end
	local lp = ctx.getLocalPlayer()
	if lp then
		table.insert(roots, lp)
	end

	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Wire") and hornEmitter and desc.TargetInstance == hornEmitter then
				if desc.SourceInstance and desc.SourceInstance:IsA("AudioPlayer") then
					return desc.SourceInstance
				end
			end
		end
	end
	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("AudioPlayer") and string.find(string.lower(desc.Name), "horn", 1, true) then
				return desc
			end
		end
	end
	return nil
end

local function getZonePos(inst: Instance): Vector3
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetBoundingBox().Position
	end
	return Vector3.zero
end

local function findTextInZoneOrNearby(tc: Instance, zone: Instance, needle: string): boolean
	local needleLower = string.lower(needle)
	if string.find(string.lower(zone.Name), needleLower, 1, true) then
		return true
	end
	local function checkInst(root: Instance): boolean
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("ProximityPrompt") then
				if string.find(string.lower(d.ObjectText), needleLower, 1, true)
					or string.find(string.lower(d.ActionText), needleLower, 1, true) then
					return true
				end
			elseif d:IsA("TextLabel") or d:IsA("TextButton") then
				if string.find(string.lower(d.Text), needleLower, 1, true) then
					return true
				end
			elseif d:IsA("StringValue") then
				if string.find(string.lower(d.Value), needleLower, 1, true) then
					return true
				end
			end
		end
		return false
	end
	if checkInst(zone) then
		return true
	end
	local zPos = getZonePos(zone)
	for _, d in ipairs(tc:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("ProximityPrompt") then
			local anchor = d:FindFirstAncestorWhichIsA("BasePart") or d:FindFirstAncestorWhichIsA("Model")
			if anchor then
				local p = getZonePos(anchor)
				if (p - zPos).Magnitude <= 30 then
					if d:IsA("TextLabel") and string.find(string.lower(d.Text), needleLower, 1, true) then
						return true
					elseif d:IsA("ProximityPrompt") and (
						string.find(string.lower(d.ObjectText), needleLower, 1, true)
						or string.find(string.lower(d.ActionText), needleLower, 1, true)
					) then
						return true
					end
				end
			end
		end
	end
	return false
end

local function measureBowlState(bike: Model): { tiltVec: Vector3?, brothHeight: number?, brothSize: Vector3? }
	local tray = bike:FindFirstChild("TrayPivot", true) or bike:FindFirstChild("PhoBowl", true)
	local broth = bike:FindFirstChild("BrothSurface", true)
	local tiltVec: Vector3? = nil
	if tray and tray:IsA("BasePart") then
		tiltVec = tray.CFrame.UpVector
	elseif tray and tray:IsA("Model") then
		tiltVec = tray:GetPivot().UpVector
	end
	local brothHeight: number? = nil
	local brothSize: Vector3? = nil
	if broth and broth:IsA("BasePart") then
		brothHeight = broth.Position.Y
		brothSize = broth.Size
	end
	return { tiltVec = tiltVec, brothHeight = brothHeight, brothSize = brothSize }
end

-- ============================================================================
-- Tier 1 Test Suite (57 Tests: 28 GF1-GF5 + 29 GF6-GF10)
-- ============================================================================

local tests = {
	-- ------------------------------------------------------------------------
	-- GF1: 2-Seat Delivery Motorbike & Horn (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF1_01",
		tier = "Tier1",
		name = "DeliveryBike structure, seats, HornEmitter, and initial attributes",
		features = { "GF1" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local bike = ctx.getBike()
			ctx.assertTrue(bike ~= nil and bike:IsA("Model"), "Workspace.DeliveryBike must be a Model")
			local chassis = getChassis(bike)
			ctx.assertTrue(chassis ~= nil and chassis.Name == "Chassis", "DeliveryBike PrimaryPart/Chassis must exist")
			local driverSeat = getDriverSeat(bike)
			local passengerSeat = getPassengerSeat(bike)
			ctx.assertTrue(driverSeat ~= nil and driverSeat:IsA("VehicleSeat"), "DriverSeat VehicleSeat must exist")
			ctx.assertTrue(passengerSeat ~= nil and passengerSeat:IsA("Seat"), "PassengerSeat Seat must exist")
			ctx.assertTrue(driverSeat ~= passengerSeat, "DriverSeat and PassengerSeat must be distinct")

			local hornEmitter = bike:FindFirstChild("HornEmitter", true)
			ctx.assertTrue(hornEmitter ~= nil and hornEmitter:IsA("AudioEmitter"), "HornEmitter AudioEmitter must exist")

			ctx.assertEqual(ctx.getBikeAttr("DriverUserId"), 0, "Initial DriverUserId should be 0")
			ctx.assertEqual(ctx.getBikeAttr("PassengerUserId"), 0, "Initial PassengerUserId should be 0")
			ctx.assertTrue(type(ctx.getBikeAttr("CurrentSpeed")) == "number", "CurrentSpeed attribute must be a number")
		end,
	},
	{
		id = "T1_GF1_02",
		tier = "Tier1",
		name = "Seating player in DriverSeat updates DriverUserId and assigns NetworkOwner",
		features = { "GF1" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.serverBridge("UnseatAll", {})
				ctx.serverBridge("ResetToPickup", { seatDriver = false })
			end)
			ctx.serverBridge("UnseatAll", {})
			ctx.serverBridge("ResetToPickup", { seatDriver = false })

			local lp = ctx.getLocalPlayer()
			ctx.assertTrue(lp ~= nil, "A player must be present")
			local res = ctx.serverBridge("SeatDriver", { userId = lp.UserId })
			ctx.assertTrue(res.ok, "DriverSeat:Sit should seat player")

			local bike = ctx.getBike()
			local driverSeat = getDriverSeat(bike)
			local chassis = getChassis(bike)
			ctx.waitFor(function()
				return ctx.getBikeAttr("DriverUserId") == lp.UserId
			end, 1.5, 0.05, "DriverUserId should match seated player")

			ctx.assertTrue(driverSeat and driverSeat.Occupant ~= nil, "DriverSeat.Occupant must be set")
			local owner = chassis:GetNetworkOwner()
			ctx.assertEqual(owner, lp, "DeliveryBike PrimaryPart NetworkOwner must be Driver")
		end,
	},
	{
		id = "T1_GF1_03",
		tier = "Tier1",
		name = "Seating in PassengerSeat updates PassengerUserId independently of DriverSeat",
		features = { "GF1" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.serverBridge("UnseatAll", {})
			end)
			ctx.serverBridge("UnseatAll", {})

			local lp = ctx.getLocalPlayer()
			ctx.assertTrue(lp ~= nil, "A player must be present")
			local res = ctx.serverBridge("SeatPassenger", { userId = lp.UserId })
			ctx.assertTrue(res.ok, "PassengerSeat:Sit should seat player")

			local bike = ctx.getBike()
			local driverSeat = getDriverSeat(bike)
			local passengerSeat = getPassengerSeat(bike)
			ctx.waitFor(function()
				return ctx.getBikeAttr("PassengerUserId") == lp.UserId
			end, 1.5, 0.05, "PassengerUserId should update")

			ctx.assertTrue(passengerSeat and passengerSeat.Occupant ~= nil, "PassengerSeat.Occupant must be set")
			ctx.assertTrue(driverSeat and driverSeat.Occupant == nil, "DriverSeat must remain unoccupied")
			ctx.assertEqual(ctx.getBikeAttr("DriverUserId"), 0, "DriverUserId must remain 0")
		end,
	},
	{
		id = "T1_GF1_04",
		tier = "Tier1",
		name = "Driver forward acceleration (W), braking (S), and reverse (S)",
		features = { "GF1" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("S")
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ctx.waitFor(function()
				return (ctx.getBikeAttr("CurrentSpeed") or 0) < 2
			end, 2, 0.05, "Bike should start stationary")

			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local p0 = chassis.Position
			local f0 = Vector3.new(chassis.CFrame.LookVector.X, 0, chassis.CFrame.LookVector.Z).Unit

			ctx.keyDown("W")
			ctx.sleep(1.4)
			ctx.keyUp("W")
			local p1 = chassis.Position
			local speed1 = ctx.getBikeAttr("CurrentSpeed") or 0
			local forwardDisp = (p1 - p0):Dot(f0)
			ctx.assertTrue(speed1 > 5, "Forward speed with W should exceed 5 studs/s, got " .. tostring(speed1))
			ctx.assertTrue(forwardDisp > 4, "Bike should move forward along LookVector, got " .. tostring(forwardDisp))

			ctx.keyDown("S")
			ctx.sleep(0.8)
			local speedBrake = ctx.getBikeAttr("CurrentSpeed") or 0
			ctx.assertTrue(speedBrake < speed1, "Braking with S should reduce speed from " .. tostring(speed1) .. " to " .. tostring(speedBrake))

			ctx.sleep(1.5)
			ctx.keyUp("S")
			local p2 = chassis.Position
			local reverseDisp = (p2 - p1):Dot(f0)
			ctx.assertTrue(reverseDisp < -0.5, "Sustained S should reverse bike along -LookVector, got " .. tostring(reverseDisp))
		end,
	},
	{
		id = "T1_GF1_05",
		tier = "Tier1",
		name = "Driver left (W+A) and right (W+D) steering change heading in opposite directions",
		features = { "GF1" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("A")
				ctx.keyUp("D")
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)

			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local r0 = Vector3.new(chassis.CFrame.RightVector.X, 0, chassis.CFrame.RightVector.Z).Unit

			ctx.keyDown("W")
			ctx.keyDown("A")
			ctx.sleep(1.3)
			ctx.keyUp("A")
			ctx.keyUp("W")
			local fLeft = Vector3.new(chassis.CFrame.LookVector.X, 0, chassis.CFrame.LookVector.Z).Unit
			local leftDot = r0:Dot(fLeft)
			ctx.assertTrue(leftDot < -0.15, "W+A should turn heading left (r0:Dot(fLeft) < -0.15), got " .. tostring(leftDot))

			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			r0 = Vector3.new(chassis.CFrame.RightVector.X, 0, chassis.CFrame.RightVector.Z).Unit
			ctx.keyDown("W")
			ctx.keyDown("D")
			ctx.sleep(1.3)
			ctx.keyUp("D")
			ctx.keyUp("W")
			local fRight = Vector3.new(chassis.CFrame.LookVector.X, 0, chassis.CFrame.LookVector.Z).Unit
			local rightDot = r0:Dot(fRight)
			ctx.assertTrue(rightDot > 0.15, "W+D should turn heading right (r0:Dot(fRight) > 0.15), got " .. tostring(rightDot))
		end,
	},
	{
		id = "T1_GF1_06",
		tier = "Tier1",
		name = "Driver horn (H / DriverHorn) triggers AudioPlayer -> Wire -> HornEmitter cleanly",
		features = { "GF1" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("H")
				ctx.fireServer("DriverHorn", { active = false })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ctx.fireServer("DriverHorn", { active = true })
			ctx.sleep(0.25)

			local ap = findHornAudioPlayer(ctx)
			ctx.assertTrue(ap ~= nil, "AudioPlayer wired to HornEmitter (or named horn) must exist")
			local tStart = ap.TimePosition
			local wasPlaying = ap.IsPlaying
			ctx.sleep(0.2)
			ctx.assertTrue(wasPlaying or ap.IsPlaying or ap.TimePosition > tStart, "Horn AudioPlayer should play while active")

			ctx.fireServer("DriverHorn", { active = false })
			ctx.waitFor(function()
				return not ap.IsPlaying
			end, 1.5, 0.05, "Horn AudioPlayer should stop when DriverHorn active=false")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF2: Driver Controls & Strictly NO Minimap / NO Customer Marker (5 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF2_01",
		tier = "Tier1",
		name = "DriverHUD displays visible speed, horn prompt, and order status",
		features = { "GF2" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ensureSoloViewMode(ctx, "Combined")
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			if ctx.getGameAttr("SoloModeActive") then
				ensureSoloViewMode(ctx, "Driver")
			end

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			ctx.assertTrue(driverHud ~= nil, "DriverHUD must exist in PlayerGui")
			local speedGui = ctx.findGuiByPattern(driverHud, { "speed", "tốc độ", "studs", "km/h" }, true)
			local hornGui = ctx.findGuiByPattern(driverHud, { "horn", "còi", "[h]" }, true)
			local orderGui = ctx.findGuiByPattern(driverHud, { "order", "đơn", "phase", "trạng thái", "chờ", "nhận", "giao" }, true)

			ctx.assertTrue(speedGui ~= nil, "DriverHUD must show visible speed readout")
			ctx.assertTrue(hornGui ~= nil, "DriverHUD must show visible horn indicator/button")
			ctx.assertTrue(orderGui ~= nil, "DriverHUD must show visible order phase/status label")
		end,
	},
	{
		id = "T1_GF2_02",
		tier = "Tier1",
		name = "DriverHUD and Driver View contain strictly zero visible minimap or radar UI",
		features = { "GF2" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ensureSoloViewMode(ctx, "Combined")
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			if ctx.getGameAttr("SoloModeActive") then
				ensureSoloViewMode(ctx, "Driver")
			end

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			ctx.assertTrue(driverHud ~= nil, "DriverHUD must exist")
			local v1 = collectVisibleForbiddenMapOrMarkers(ctx, driverHud)
			ctx.assertEqual(#v1, 0, "DriverHUD must have zero minimap/marker UI: " .. table.concat(v1, "; "))

			local pg = ctx.getPlayerGui()
			local v2 = collectVisibleForbiddenMapOrMarkers(ctx, pg)
			ctx.assertEqual(#v2, 0, "Driver View PlayerGui must have zero visible minimap/marker UI: " .. table.concat(v2, "; "))
		end,
	},
	{
		id = "T1_GF2_03",
		tier = "Tier1",
		name = "Driver has zero HUD or world-space destination markers guiding to DropoffZone",
		features = { "GF2" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ensureSoloViewMode(ctx, "Combined")
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			if ctx.getGameAttr("SoloModeActive") then
				ensureSoloViewMode(ctx, "Driver")
			end

			local pg = ctx.getPlayerGui()
			local uiViolations = collectVisibleForbiddenMapOrMarkers(ctx, pg)
			ctx.assertEqual(#uiViolations, 0, "Driver View must show zero destination markers in PlayerGui: " .. table.concat(uiViolations, "; "))

			local tc = ctx.getTestCourse()
			local dropoff = tc and tc:FindFirstChild("DropoffZone", true)
			local dropPos = dropoff and getZonePos(dropoff)
			for _, desc in ipairs(ctx.workspace:GetDescendants()) do
				if desc:IsA("Beam") or desc:IsA("Trail") then
					local nameL = string.lower(desc.Name)
					if string.find(nameL, "guide", 1, true) or string.find(nameL, "dest", 1, true) or string.find(nameL, "dropoff", 1, true) or string.find(nameL, "waypoint", 1, true) then
						ctx.assertFalse(desc.Enabled, "Navigation Beam/Trail forbidden for Driver: " .. desc:GetFullName())
					end
				elseif desc:IsA("BillboardGui") and desc.Enabled then
					local isNearDropoff = false
					if dropPos then
						local anchor = desc.Adornee or desc:FindFirstAncestorWhichIsA("BasePart")
						if anchor and anchor:IsA("BasePart") then
							isNearDropoff = (anchor.Position - dropPos).Magnitude < 35
						end
					end
					if isNearDropoff or string.find(string.lower(desc.Name), "dest", 1, true) or string.find(string.lower(desc.Name), "dropoff", 1, true) then
						ctx.assertFalse(desc.AlwaysOnTop, "Dropoff BillboardGui must not have AlwaysOnTop=true")
						ctx.assertTrue(desc.MaxDistance <= 120 and desc.MaxDistance ~= math.huge, "Dropoff BillboardGui MaxDistance must be short-range (<=120), got " .. tostring(desc.MaxDistance))
					end
				end
			end
		end,
	},
	{
		id = "T1_GF2_04",
		tier = "Tier1",
		name = "DriverHUD speed readout updates live as DeliveryBike accelerates",
		features = { "GF2" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ctx.waitFor(function()
				return (ctx.getBikeAttr("CurrentSpeed") or 0) < 2
			end, 2, 0.05, "Bike should start near rest")

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local speedLabel = ctx.findGuiByPattern(driverHud, { "speed", "tốc độ", "studs", "km/h" }, true)
			ctx.assertTrue(speedLabel ~= nil and speedLabel:IsA("TextLabel"), "Speed TextLabel must exist in DriverHUD")
			local s0 = extractFirstNumber(speedLabel.Text) or 0

			ctx.keyDown("W")
			ctx.waitFor(function()
				return (ctx.getBikeAttr("CurrentSpeed") or 0) > 6
			end, 3, 0.05, "Bike should accelerate above 6 studs/s")
			ctx.sleep(0.15)
			local s1 = extractFirstNumber(speedLabel.Text)
			ctx.keyUp("W")

			ctx.assertTrue(s1 ~= nil, "Speed TextLabel must display numeric speed")
			ctx.assertTrue(s1 > s0, "Displayed speed must increase on acceleration (" .. tostring(s0) .. " -> " .. tostring(s1) .. ")")
		end,
	},
	{
		id = "T1_GF2_05",
		tier = "Tier1",
		name = "Driver horn control works without revealing minimap or destination marker",
		features = { "GF2" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("H")
				ctx.fireServer("DriverHorn", { active = false })
				ensureSoloViewMode(ctx, "Combined")
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			if ctx.getGameAttr("SoloModeActive") then
				ensureSoloViewMode(ctx, "Driver")
			end

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local hornUi = ctx.findGuiByPattern(driverHud, { "horn", "còi", "[h]" }, true)
			ctx.assertTrue(hornUi ~= nil, "Visible horn indicator/button required in DriverHUD")

			ctx.keyDown("H")
			ctx.sleep(0.3)
			local ap = findHornAudioPlayer(ctx)
			ctx.assertTrue(ap ~= nil and (ap.IsPlaying or ap.TimePosition > 0), "Pressing H should play Horn audio")
			ctx.keyUp("H")

			local v = collectVisibleForbiddenMapOrMarkers(ctx, ctx.getPlayerGui())
			ctx.assertEqual(#v, 0, "Activating horn must not leak minimap or markers")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF3: Passenger Counter-Inertia (Q/E & Mouse Slider) (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF3_01",
		tier = "Tier1",
		name = "PassengerHUD shows Tray Balance gauge/slider, PhoIntegrity %, and PhoTemperature C",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ensureSoloViewMode(ctx, "Combined")
			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			ctx.assertTrue(passHud ~= nil, "PassengerHUD must exist in PlayerGui")

			local balanceUi = ctx.findGuiByPattern(passHud, { "balance", "tilt", "tray", "cân bằng", "nghiêng", "slider" }, true)
			local integrityUi = ctx.findGuiByPattern(passHud, { "integrity", "broth", "nước dùng", "phở", "%" }, true)
			local tempUi = ctx.findGuiByPattern(passHud, { "temp", "nhiệt", "°c", "độ" }, true)

			ctx.assertTrue(balanceUi ~= nil, "PassengerHUD must display visible Tray Balance gauge/slider")
			ctx.assertTrue(integrityUi ~= nil, "PassengerHUD must display visible PhoIntegrity readout")
			ctx.assertTrue(tempUi ~= nil, "PassengerHUD must display visible PhoTemperature readout")
		end,
	},
	{
		id = "T1_GF3_02",
		tier = "Tier1",
		name = "PassengerBalanceInput drives TrayTilt bidirectionally via server",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.waitFor(function()
				return math.abs(ctx.getBikeAttr("TrayTilt") or 0) < 0.1
			end, 2, 0.05, "TrayTilt should settle near 0")

			for _ = 1, 12 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 1 })
				ctx.sleep(0.05)
			end
			local tiltPos = ctx.getBikeAttr("TrayTilt") or 0

			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.sleep(0.8)

			for _ = 1, 12 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = -1 })
				ctx.sleep(0.05)
			end
			local tiltNeg = ctx.getBikeAttr("TrayTilt") or 0
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			ctx.assertTrue(math.abs(tiltPos) > 0.10, "inputAxis=+1 should shift |TrayTilt| > 0.10, got " .. tostring(tiltPos))
			ctx.assertTrue(math.abs(tiltNeg) > 0.10, "inputAxis=-1 should shift |TrayTilt| > 0.10, got " .. tostring(tiltNeg))
			ctx.assertTrue(tiltPos * tiltNeg < 0, "Positive and negative inputAxis must tilt in opposite signs")
		end,
	},
	{
		id = "T1_GF3_03",
		tier = "Tier1",
		name = "Keyboard Q and E bindings drive Passenger counter-inertia in opposite directions",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("Q")
				ctx.keyUp("E")
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.waitFor(function()
				return math.abs(ctx.getBikeAttr("TrayTilt") or 0) < 0.1
			end, 2, 0.05, "TrayTilt should start near 0")

			ctx.keyDown("Q")
			ctx.sleep(0.55)
			local tiltQ = ctx.getBikeAttr("TrayTilt") or 0
			ctx.keyUp("Q")
			ctx.sleep(0.8)

			ctx.keyDown("E")
			ctx.sleep(0.55)
			local tiltE = ctx.getBikeAttr("TrayTilt") or 0
			ctx.keyUp("E")

			ctx.assertTrue(math.abs(tiltQ) > 0.08, "Q key must move TrayTilt, got " .. tostring(tiltQ))
			ctx.assertTrue(math.abs(tiltE) > 0.08, "E key must move TrayTilt, got " .. tostring(tiltE))
			ctx.assertTrue(tiltQ * tiltE < 0, "Q and E must drive TrayTilt in opposite directions")
		end,
	},
	{
		id = "T1_GF3_04",
		tier = "Tier1",
		name = "Mouse HUD balance slider drag moves TrayTilt bidirectionally",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local slider = ctx.findGuiByPattern(passHud, { "slider", "balancebar", "balancepad", "traypad", "balance" }, true)
			ctx.assertTrue(slider ~= nil and slider:IsA("GuiObject"), "Interactive balance slider/bar must exist in PassengerHUD")

			ctx.dragSlider(slider :: GuiObject, 0.5, 0.1, 0.45)
			local tiltLeft = ctx.getBikeAttr("TrayTilt") or 0
			ctx.sleep(0.75)

			ctx.dragSlider(slider :: GuiObject, 0.5, 0.9, 0.45)
			local tiltRight = ctx.getBikeAttr("TrayTilt") or 0

			ctx.assertTrue(math.abs(tiltLeft) > 0.08, "Dragging slider left must move TrayTilt, got " .. tostring(tiltLeft))
			ctx.assertTrue(math.abs(tiltRight) > 0.08, "Dragging slider right must move TrayTilt, got " .. tostring(tiltRight))
			ctx.assertTrue(tiltLeft * tiltRight < 0, "Left and right slider drags must produce opposite tilt signs")
		end,
	},
	{
		id = "T1_GF3_05",
		tier = "Tier1",
		name = "Active counter-inertia measurably reduces TrayTilt peak and spill during sharp turn",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("A")
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)

			-- Run A: uncompensated sharp turn
			ensureInTransitAtPickup(ctx)
			ctx.fireServer("TogglePhone", { isOpen = false })
			local peakA = 0
			local signedTilt = 0
			ctx.keyDown("W")
			ctx.sleep(1.0)
			ctx.keyDown("A")
			local tA = os.clock()
			while os.clock() - tA < 1.1 do
				local raw = ctx.getBikeAttr("TrayTilt") or 0
				if math.abs(raw) > peakA then
					peakA = math.abs(raw)
					signedTilt = raw
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("A")
			ctx.keyUp("W")
			local lossA = 100 - (ctx.getBikeAttr("PhoIntegrity") or 100)

			-- Run B: identical maneuver with opposing counter-inertia
			ensureInTransitAtPickup(ctx)
			ctx.fireServer("TogglePhone", { isOpen = false })
			local opposeAxis = if signedTilt >= 0 then -1 else 1
			local peakB = 0
			ctx.keyDown("W")
			ctx.sleep(1.0)
			ctx.keyDown("A")
			local tB = os.clock()
			while os.clock() - tB < 1.1 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = opposeAxis })
				local raw = ctx.getBikeAttr("TrayTilt") or 0
				if math.abs(raw) > peakB then
					peakB = math.abs(raw)
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("A")
			ctx.keyUp("W")
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			local lossB = 100 - (ctx.getBikeAttr("PhoIntegrity") or 100)

			ctx.assertTrue(peakB < peakA - 0.05 or lossB < lossA, string.format(
				"Counter-inertia must reduce peak tilt or spill (peakA=%.3f lossA=%.1f vs peakB=%.3f lossB=%.1f)",
				peakA, lossA, peakB, lossB
			))
		end,
	},
	{
		id = "T1_GF3_06",
		tier = "Tier1",
		name = "TrayTilt visually updates PassengerHUD balance indicator and 3D PhoBowl/TrayPivot tilt",
		features = { "GF3" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")

			local bike = ctx.getBike()
			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local needle = ctx.findGuiByPattern(passHud, { "needle", "indicator", "marker", "knob", "thumb", "pointer" }, true)
			ctx.assertTrue(needle ~= nil and needle:IsA("GuiObject"), "Balance indicator needle/knob must exist in PassengerHUD")

			for _ = 1, 10 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 1 })
				ctx.sleep(0.05)
			end
			local ui1Pos = (needle :: GuiObject).AbsolutePosition
			local ui1Rot = (needle :: GuiObject).Rotation
			local bowl1 = measureBowlState(bike)

			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.sleep(0.7)

			for _ = 1, 10 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = -1 })
				ctx.sleep(0.05)
			end
			local ui2Pos = (needle :: GuiObject).AbsolutePosition
			local ui2Rot = (needle :: GuiObject).Rotation
			local bowl2 = measureBowlState(bike)
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			local uiChanged = (ui2Pos - ui1Pos).Magnitude > 1 or math.abs(ui2Rot - ui1Rot) > 1
			ctx.assertTrue(uiChanged, "HUD balance indicator Position or Rotation must reflect TrayTilt")

			ctx.assertTrue(bowl1.tiltVec ~= nil and bowl2.tiltVec ~= nil, "3D TrayPivot/PhoBowl must exist on DeliveryBike")
			local angleRad = math.acos(math.clamp((bowl1.tiltVec :: Vector3):Dot(bowl2.tiltVec :: Vector3), -1, 1))
			ctx.assertTrue(angleRad > math.rad(2), "3D TrayPivot/PhoBowl orientation must tilt (> 2 deg), got " .. tostring(math.deg(angleRad)))
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF4: Phone/Minimap Toggle & Drain Penalty (5 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF4_01",
		tier = "Tier1",
		name = "M key toggles PhoneOpen attribute and PassengerHUD Minimap frame visibility",
		features = { "GF4" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("TogglePhone", { isOpen = false })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == false
			end, 1.5, 0.05, "PhoneOpen should start false")

			ctx.keyPress("M", 0.08)
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 1.5, 0.05, "Pressing M should set PhoneOpen=true")

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local minimap = ctx.findGuiByPattern(passHud, { "minimap", "phonemap", "phoneframe", "coursemap", "bản đồ" }, true)
			ctx.assertTrue(minimap ~= nil, "Minimap frame must become visible when PhoneOpen=true")

			ctx.keyPress("M", 0.08)
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == false
			end, 1.5, 0.05, "Pressing M again should set PhoneOpen=false")
			ctx.sleep(0.15)
			ctx.assertFalse(ctx.isGuiVisible(minimap), "Minimap frame must hide when PhoneOpen=false")
		end,
	},
	{
		id = "T1_GF4_02",
		tier = "Tier1",
		name = "Open Phone Minimap renders course road geometry, Pickup marker, and Dropoff marker",
		features = { "GF4" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("TogglePhone", { isOpen = false })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 1.5, 0.05, "PhoneOpen should become true")

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local minimap = ctx.findGuiByPattern(passHud, { "minimap", "phonemap", "phoneframe", "coursemap", "bản đồ" }, true)
			ctx.assertTrue(minimap ~= nil and minimap:IsA("GuiObject"), "Minimap frame must be visible")

			local pickupMarker = ctx.findGuiByPattern(minimap, { "pickup", "quán", "start" }, true)
			local dropoffMarker = ctx.findGuiByPattern(minimap, { "dropoff", "customer", "khách", "dest", "goal" }, true)
			local roadEl = ctx.findGuiByPattern(minimap, { "road", "segment", "đường", "track" }, true)

			ctx.assertTrue(pickupMarker ~= nil and (pickupMarker :: GuiObject).AbsoluteSize.Magnitude > 0, "Minimap must render visible Pickup marker")
			ctx.assertTrue(dropoffMarker ~= nil and (dropoffMarker :: GuiObject).AbsoluteSize.Magnitude > 0, "Minimap must render visible Customer Dropoff marker")
			ctx.assertTrue(roadEl ~= nil, "Minimap must render course road segment graphic(s)")
		end,
	},
	{
		id = "T1_GF4_03",
		tier = "Tier1",
		name = "Open Phone Minimap updates bike marker position and heading rotation live",
		features = { "GF4" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("D")
				ctx.fireServer("TogglePhone", { isOpen = false })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 1.5, 0.05, "PhoneOpen should be true")

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local minimap = ctx.findGuiByPattern(passHud, { "minimap", "phonemap", "phoneframe", "coursemap", "bản đồ" }, true)
			local bikeIcon = ctx.findGuiByPattern(minimap, { "bike", "player", "arrow", "xe", "heading" }, true)
			ctx.assertTrue(bikeIcon ~= nil and bikeIcon:IsA("GuiObject"), "Minimap must show bike position/heading marker")

			local pos1 = (bikeIcon :: GuiObject).AbsolutePosition
			local rot1 = (bikeIcon :: GuiObject).Rotation

			ctx.keyDown("W")
			ctx.sleep(1.1)
			ctx.keyDown("D")
			ctx.sleep(0.9)
			ctx.keyUp("D")
			ctx.keyUp("W")
			ctx.sleep(0.15)

			local pos2 = (bikeIcon :: GuiObject).AbsolutePosition
			local rot2 = (bikeIcon :: GuiObject).Rotation
			ctx.assertTrue((pos2 - pos1).Magnitude > 1, "Minimap bike marker position must update on movement")
			ctx.assertTrue(math.abs(rot2 - rot1) > 5, "Minimap bike marker heading rotation must update on turn")
		end,
	},
	{
		id = "T1_GF4_04",
		tier = "Tier1",
		name = "Opening Phone measurably increases tray instability and balance drain",
		features = { "GF4" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("A")
				ctx.fireServer("TogglePhone", { isOpen = false })
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)

			-- Trial A: PhoneOpen = false
			ensureInTransitAtPickup(ctx)
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.sleep(0.15)
			local peakA = 0
			local tiltAt05A = 0
			ctx.keyDown("W")
			ctx.sleep(0.8)
			ctx.keyDown("A")
			local tA = os.clock()
			while os.clock() - tA < 1.0 do
				local t = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if t > peakA then
					peakA = t
				end
				if os.clock() - tA >= 0.45 and tiltAt05A == 0 then
					tiltAt05A = t
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("A")
			ctx.keyUp("W")
			local lossA = 100 - (ctx.getBikeAttr("PhoIntegrity") or 100)

			-- Trial B: PhoneOpen = true
			ensureInTransitAtPickup(ctx)
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 1.5, 0.05, "PhoneOpen should be true")
			local peakB = 0
			local tiltAt05B = 0
			ctx.keyDown("W")
			ctx.sleep(0.8)
			ctx.keyDown("A")
			local tB = os.clock()
			while os.clock() - tB < 1.0 do
				local t = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if t > peakB then
					peakB = t
				end
				if os.clock() - tB >= 0.45 and tiltAt05B == 0 then
					tiltAt05B = t
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("A")
			ctx.keyUp("W")
			local lossB = 100 - (ctx.getBikeAttr("PhoIntegrity") or 100)

			ctx.assertTrue(
				peakB > peakA or lossB > lossA or tiltAt05B > tiltAt05A,
				string.format("PhoneOpen=true must increase instability/drain (A: peak=%.3f loss=%.1f vs B: peak=%.3f loss=%.1f)", peakA, lossA, peakB, lossB)
			)
		end,
	},
	{
		id = "T1_GF4_05",
		tier = "Tier1",
		name = "PassengerHUD shows instability/distraction warning indicator when Phone is open",
		features = { "GF4" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("TogglePhone", { isOpen = false })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.sleep(0.15)

			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 1.5, 0.05, "PhoneOpen should be true")
			ctx.sleep(0.15)

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local warnBadge = ctx.findGuiByPattern(passHud, { "warning", "distract", "instab", "drain", "mất tập trung", "cảnh báo", "yếu" }, true)
			ctx.assertTrue(warnBadge ~= nil, "Distraction/instability warning badge must be visible while PhoneOpen=true")

			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == false
			end, 1.5, 0.05, "PhoneOpen should be false")
			ctx.sleep(0.15)
			ctx.assertFalse(ctx.isGuiVisible(warnBadge), "Warning badge must hide when PhoneOpen=false")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF5: 4 Vietnamese Quick Callouts & Audio + Driver Arrows (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF5_01",
		tier = "Tier1",
		name = "Quick Callout LEFT (1) broadcasts 'Rẽ trái!' and flashes Driver arrow",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.sleep(1.0)
			end)
			ensureSoloViewMode(ctx, "Combined")
			local received: any = nil
			ctx.listenRemote("CalloutBroadcast", function(payload)
				if type(payload) == "table" and payload.calloutId == "LEFT" then
					received = payload
				end
			end)

			if not ctx.keyPress("1", 0.08) then
				ctx.fireServer("TriggerCallout", { calloutId = "LEFT" })
			end
			ctx.waitFor(function()
				return received ~= nil
			end, 1.5, 0.05, "CalloutBroadcast should deliver LEFT callout")

			ctx.assertEqual(received.calloutId, "LEFT")
			ctx.assertEqual(received.text, CALLOUT_TEXTS.LEFT)
			ctx.assertTrue(type(received.senderName) == "string" and #received.senderName > 0, "senderName must be non-empty string")
			ctx.assertTrue(type(received.timestamp) == "number", "timestamp must be numeric")

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local banner = ctx.findGuiByPattern(driverHud, { "Rẽ trái!" }, true)
			ctx.assertTrue(banner ~= nil, "DriverHUD must visibly flash 'Rẽ trái!' banner")
		end,
	},
	{
		id = "T1_GF5_02",
		tier = "Tier1",
		name = "Quick Callout RIGHT (2) broadcasts 'Rẽ phải!' and flashes Driver arrow",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.sleep(1.0)
			end)
			ensureSoloViewMode(ctx, "Combined")
			ctx.sleep(0.8)
			local received: any = nil
			ctx.listenRemote("CalloutBroadcast", function(payload)
				if type(payload) == "table" and payload.calloutId == "RIGHT" then
					received = payload
				end
			end)

			if not ctx.keyPress("2", 0.08) then
				ctx.fireServer("TriggerCallout", { calloutId = "RIGHT" })
			end
			ctx.waitFor(function()
				return received ~= nil
			end, 1.5, 0.05, "CalloutBroadcast should deliver RIGHT callout")

			ctx.assertEqual(received.text, CALLOUT_TEXTS.RIGHT)
			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local banner = ctx.findGuiByPattern(driverHud, { "Rẽ phải!" }, true)
			ctx.assertTrue(banner ~= nil, "DriverHUD must visibly flash 'Rẽ phải!' banner")
		end,
	},
	{
		id = "T1_GF5_03",
		tier = "Tier1",
		name = "Quick Callout SLOW (3) broadcasts 'Đi chậm lại!' and flashes Driver caution",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.sleep(1.0)
			end)
			ensureSoloViewMode(ctx, "Combined")
			ctx.sleep(0.8)
			local received: any = nil
			ctx.listenRemote("CalloutBroadcast", function(payload)
				if type(payload) == "table" and payload.calloutId == "SLOW" then
					received = payload
				end
			end)

			if not ctx.keyPress("3", 0.08) then
				ctx.fireServer("TriggerCallout", { calloutId = "SLOW" })
			end
			ctx.waitFor(function()
				return received ~= nil
			end, 1.5, 0.05, "CalloutBroadcast should deliver SLOW callout")

			ctx.assertEqual(received.text, CALLOUT_TEXTS.SLOW)
			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local banner = ctx.findGuiByPattern(driverHud, { "Đi chậm lại!" }, true)
			ctx.assertTrue(banner ~= nil, "DriverHUD must visibly flash 'Đi chậm lại!' banner")
		end,
	},
	{
		id = "T1_GF5_04",
		tier = "Tier1",
		name = "Quick Callout SPILL (4) broadcasts 'Sắp đổ rồi!' and flashes urgent Driver cue",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.sleep(1.0)
			end)
			ensureSoloViewMode(ctx, "Combined")
			ctx.sleep(0.8)
			local received: any = nil
			ctx.listenRemote("CalloutBroadcast", function(payload)
				if type(payload) == "table" and payload.calloutId == "SPILL" then
					received = payload
				end
			end)

			if not ctx.keyPress("4", 0.08) then
				ctx.fireServer("TriggerCallout", { calloutId = "SPILL" })
			end
			ctx.waitFor(function()
				return received ~= nil
			end, 1.5, 0.05, "CalloutBroadcast should deliver SPILL callout")

			ctx.assertEqual(received.text, CALLOUT_TEXTS.SPILL)
			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local banner = ctx.findGuiByPattern(driverHud, { "Sắp đổ rồi!" }, true)
			ctx.assertTrue(banner ~= nil, "DriverHUD must visibly flash 'Sắp đổ rồi!' banner")
		end,
	},
	{
		id = "T1_GF5_05",
		tier = "Tier1",
		name = "Callout audio plays through modern Audio API graph with zero asset errors",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.sleep(0.8)
			local audioOutputs = 0
			local wiredPlayers: { AudioPlayer } = {}
			local roots = { game:GetService("SoundService"), ctx.getLocalPlayer(), ctx.getPlayerGui(), ctx.workspace }
			for _, root in ipairs(roots) do
				if root then
					for _, d in ipairs(root:GetDescendants()) do
						if d:IsA("AudioDeviceOutput") then
							audioOutputs += 1
						elseif d:IsA("Wire") and d.SourceInstance and d.SourceInstance:IsA("AudioPlayer") then
							table.insert(wiredPlayers, d.SourceInstance)
						end
					end
				end
			end
			ctx.assertTrue(audioOutputs >= 1, "Client must have at least 1 AudioDeviceOutput")
			ctx.assertTrue(#wiredPlayers >= 1, "Client/Workspace must have at least 1 AudioPlayer wired via Wire")

			local anyPlayed = false
			for _, id in ipairs({ "LEFT", "RIGHT", "SLOW", "SPILL" }) do
				ctx.fireServer("TriggerCallout", { calloutId = id })
				ctx.sleep(0.2)
				for _, ap in ipairs(wiredPlayers) do
					if ap.IsPlaying or ap.TimePosition > 0 then
						anyPlayed = true
					end
				end
				ctx.sleep(0.65)
			end
			ctx.assertTrue(anyPlayed, "At least one wired AudioPlayer should play/advance on callout trigger")
		end,
	},
	{
		id = "T1_GF5_06",
		tier = "Tier1",
		name = "Driver callout banner appears on trigger and auto-clears within 4.0s",
		features = { "GF5" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ensureSoloViewMode(ctx, "Combined")
			ctx.sleep(0.8)
			ctx.fireServer("TriggerCallout", { calloutId = "LEFT" })

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local banner = ctx.waitFor(function()
				return ctx.findGuiByPattern(driverHud, { "Rẽ trái!" }, true)
			end, 1.5, 0.05, "Driver callout banner should appear within 1.5s")

			ctx.waitFor(function()
				if not ctx.isGuiVisible(banner) then
					return true
				end
				if banner:IsA("TextLabel") and banner.TextTransparency >= 0.98 then
					return true
				end
				return false
			end, 4.5, 0.1, "Driver callout banner should auto-clear within 4.5s")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF6: Solo Test Mode (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF6_01",
		tier = "Tier1",
		name = "SoloModeActive auto-activates when #Players == 1",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			if #ctx.players:GetPlayers() ~= 1 then
				ctx.skip("Play Solo single-player check skipped because #Players ~= 1")
			end
			ctx.waitFor(function()
				return ctx.getGameAttr("SoloModeActive") == true
			end, 3, 0.05, "GameState.SoloModeActive must be true when #Players == 1")
		end,
	},
	{
		id = "T1_GF6_02",
		tier = "Tier1",
		name = "Single player in Solo Mode simultaneously drives, honks, and counter-balances",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.fireServer("DriverHorn", { active = false })
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true")
			ctx.assertEqual(ctx.getBikeAttr("PassengerUserId"), 0, "PassengerSeat should be empty in Solo Mode")

			ctx.keyDown("W")
			ctx.fireServer("DriverHorn", { active = true })
			for _ = 1, 12 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 1 })
				ctx.sleep(0.05)
			end
			local speed = ctx.getBikeAttr("CurrentSpeed") or 0
			local tilt = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
			ctx.keyUp("W")
			ctx.fireServer("DriverHorn", { active = false })
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			ctx.assertTrue(speed > 3, "Solo player must drive bike (CurrentSpeed > 3), got " .. tostring(speed))
			ctx.assertTrue(tilt > 0.08, "Solo player must control TrayTilt without PassengerSeat occupant, got " .. tostring(tilt))
		end,
	},
	{
		id = "T1_GF6_03",
		tier = "Tier1",
		name = "Single player in Solo Mode toggles Phone/Minimap and fires Quick Callouts",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("TogglePhone", { isOpen = false })
				ctx.sleep(0.8)
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")
			ctx.sleep(0.8)

			local gotCallout = nil
			ctx.listenRemote("CalloutBroadcast", function(p)
				if type(p) == "table" and p.calloutId == "LEFT" then
					gotCallout = p
				end
			end)

			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.fireServer("TriggerCallout", { calloutId = "LEFT" })

			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true and gotCallout ~= nil
			end, 2, 0.05, "Solo player must toggle Phone and receive CalloutBroadcast")
			ctx.assertEqual(gotCallout.text, CALLOUT_TEXTS.LEFT)
		end,
	},
	{
		id = "T1_GF6_04",
		tier = "Tier1",
		name = "Tab key cycles cleanly through 3 distinct Solo view modes",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ensureSoloViewMode(ctx, "Combined")
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")

			local function snapshotView(): string
				local dHud = getHudContainer(ctx, { "driverhud", "driver" })
				local pHud = getHudContainer(ctx, { "passengerhud", "passenger" })
				local dVis = false
				local pVis = false
				if dHud then
					for _, ch in ipairs(dHud:GetDescendants()) do
						if ch:IsA("GuiObject") and ctx.isGuiVisible(ch) then
							dVis = true
							break
						end
					end
				end
				if pHud then
					for _, ch in ipairs(pHud:GetDescendants()) do
						if ch:IsA("GuiObject") and ctx.isGuiVisible(ch) then
							pVis = true
							break
						end
					end
				end
				local modeLabel = ctx.findGuiByPattern(ctx.getPlayerGui(), { "soloview", "viewmode", "chế độ" }, true)
				local labelText = if modeLabel and modeLabel:IsA("TextLabel") then modeLabel.Text else ""
				return tostring(dVis) .. ":" .. tostring(pVis) .. ":" .. labelText
			end

			local s0 = snapshotView()
			ctx.keyPress("Tab", 0.08)
			ctx.sleep(0.28)
			local s1 = snapshotView()

			ctx.keyPress("Tab", 0.08)
			ctx.sleep(0.28)
			local s2 = snapshotView()

			ctx.keyPress("Tab", 0.08)
			ctx.sleep(0.28)
			local s3 = snapshotView()

			ctx.assertTrue(s1 ~= s0, "1st Tab press must change view state (" .. s0 .. " -> " .. s1 .. ")")
			ctx.assertTrue(s2 ~= s1 and s2 ~= s0, "2nd Tab press must enter 3rd distinct view state (" .. s2 .. ")")
			ctx.assertEqual(s3, s0, "3rd Tab press must wrap back to initial view state")
		end,
	},
	{
		id = "T1_GF6_05",
		tier = "Tier1",
		name = "Driver View hides Passenger minimap/markers; Passenger View exposes balance/phone/callouts",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ensureSoloViewMode(ctx, "Combined")
			end)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })

			ensureSoloViewMode(ctx, "Driver")
			local driverViolations = collectVisibleForbiddenMapOrMarkers(ctx, ctx.getPlayerGui())
			ctx.assertEqual(#driverViolations, 0, "Driver View must hide minimap/customer markers")

			ensureSoloViewMode(ctx, "Passenger")
			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			ctx.assertTrue(ctx.findGuiByPattern(passHud, { "balance", "tilt", "slider", "cân bằng" }, true) ~= nil, "Passenger View must show balance gauge")
			ctx.assertTrue(ctx.findGuiByPattern(passHud, { "Rẽ trái!" }, true) ~= nil, "Passenger View must show Quick Callout 'Rẽ trái!'")
			ctx.assertTrue(ctx.findGuiByPattern(passHud, { "Sắp đổ rồi!" }, true) ~= nil, "Passenger View must show Quick Callout 'Sắp đổ rồi!'")
		end,
	},
	{
		id = "T1_GF6_06",
		tier = "Tier1",
		name = "Solo Combined view exposes both Driver and Passenger HUD controls simultaneously",
		features = { "GF6" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.serverBridge("ResetToPickup", { seatDriver = true })
			ensureSoloViewMode(ctx, "Combined")

			local driverHud = getHudContainer(ctx, { "driverhud", "driver" })
			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			ctx.assertTrue(ctx.findGuiByPattern(driverHud, { "speed", "tốc độ", "studs", "km/h" }, true) ~= nil, "Driver speed visible in Solo Combined")
			ctx.assertTrue(ctx.findGuiByPattern(passHud, { "balance", "tilt", "slider", "cân bằng" }, true) ~= nil, "Passenger balance visible in Solo Combined")
			ctx.assertTrue(ctx.findGuiByPattern(passHud, { "Rẽ trái!" }, true) ~= nil, "Passenger callouts visible in Solo Combined")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF7: Pho Bowl Spill Physics (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF7_01",
		tier = "Tier1",
		name = "Stationary bike on flat ground maintains stable TrayTilt, 100% integrity, and None disturbance",
		features = { "GF7" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			ctx.serverBridge("ResetToPickup", { seatDriver = false })
			ctx.sleep(2.0)

			ctx.assertRange(ctx.getBikeAttr("TrayTilt"), -0.1, 0.1, "Stationary TrayTilt must stay in [-0.1, 0.1]")
			ctx.assertEqual(ctx.getBikeAttr("PhoIntegrity"), 100, "Stationary PhoIntegrity must remain 100")
			ctx.assertEqual(ctx.getBikeAttr("LastDisturbanceReason"), "None", "Stationary LastDisturbanceReason must be 'None'")
		end,
	},
	{
		id = "T1_GF7_02",
		tier = "Tier1",
		name = "Hard braking from driving speed induces HardBrake TrayTilt spike and broth spill",
		features = { "GF7" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("S")
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)

			local peakTilt = 0
			local sawHardBrake = false
			ctx.keyDown("W")
			ctx.waitFor(function()
				return (ctx.getBikeAttr("CurrentSpeed") or 0) >= 22
			end, 4, 0.05, "Bike should accelerate to >= 22 studs/s before hard brake")
			ctx.keyUp("W")
			ctx.keyDown("S")
			local t0 = os.clock()
			while os.clock() - t0 < 1.3 do
				local tilt = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if tilt > peakTilt then
					peakTilt = tilt
				end
				if ctx.getBikeAttr("LastDisturbanceReason") == "HardBrake" then
					sawHardBrake = true
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("S")

			ctx.assertTrue(peakTilt >= 0.35, "Hard braking must spike |TrayTilt| >= 0.35, got " .. tostring(peakTilt))
			ctx.assertTrue(sawHardBrake or ctx.getBikeAttr("LastDisturbanceReason") == "HardBrake", "LastDisturbanceReason should record 'HardBrake'")
			if peakTilt >= 0.75 then
				ctx.assertTrue((ctx.getBikeAttr("PhoIntegrity") or 100) < 100, "Crossing |TrayTilt| >= 0.75 must spill broth")
			end
		end,
	},
	{
		id = "T1_GF7_03",
		tier = "Tier1",
		name = "Sustained sharp turning at speed induces SharpTurn TrayTilt spike and broth spill",
		features = { "GF7" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.keyUp("A")
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)

			local peakTilt = 0
			local sawSharpTurn = false
			ctx.keyDown("W")
			ctx.waitFor(function()
				return (ctx.getBikeAttr("CurrentSpeed") or 0) >= 20
			end, 4, 0.05, "Bike should accelerate >= 20 studs/s")
			ctx.keyDown("A")
			local t0 = os.clock()
			while os.clock() - t0 < 1.4 do
				local tilt = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if tilt > peakTilt then
					peakTilt = tilt
				end
				if ctx.getBikeAttr("LastDisturbanceReason") == "SharpTurn" then
					sawSharpTurn = true
				end
				ctx.sleep(0.05)
			end
			ctx.keyUp("A")
			ctx.keyUp("W")

			ctx.assertTrue(peakTilt >= 0.30, "Sharp turn must raise |TrayTilt| >= 0.30, got " .. tostring(peakTilt))
			ctx.assertTrue(sawSharpTurn or ctx.getBikeAttr("LastDisturbanceReason") == "SharpTurn", "LastDisturbanceReason should record 'SharpTurn'")
			if peakTilt >= 0.75 then
				ctx.assertTrue((ctx.getBikeAttr("PhoIntegrity") or 100) < 100, "Crossing |TrayTilt| >= 0.75 must reduce PhoIntegrity")
			end
		end,
	},
	{
		id = "T1_GF7_04",
		tier = "Tier1",
		name = "Crossing physical SpeedBump at brisk speed triggers SpeedBump TrayTilt spike",
		features = { "GF7" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local res = ctx.serverBridge("CrossSpeedBump", { index = 1, speed = 32 })
			ctx.assertTrue(res.ok, "CrossSpeedBump should execute cleanly")
			ctx.assertTrue((res.peakTilt or 0) >= 0.25, "Crossing SpeedBump must spike |TrayTilt| >= 0.25, got " .. tostring(res.peakTilt))
			ctx.assertTrue(res.sawBumpReason or res.lastReason == "SpeedBump", "LastDisturbanceReason must record 'SpeedBump', got " .. tostring(res.lastReason))
		end,
	},
	{
		id = "T1_GF7_05",
		tier = "Tier1",
		name = "Colliding with obstacle triggers Collision TrayTilt spike and integrity loss",
		features = { "GF7" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local res = ctx.serverBridge("CollideObstacle", { index = 1, speed = 30 })
			ctx.assertTrue(res.ok, "CollideObstacle should execute cleanly")
			ctx.assertTrue((res.peakTilt or 0) >= 0.35, "Obstacle collision must spike |TrayTilt| >= 0.35, got " .. tostring(res.peakTilt))
			ctx.assertTrue(res.sawCollision or res.lastReason == "Collision", "LastDisturbanceReason must record 'Collision', got " .. tostring(res.lastReason))
			if (res.peakTilt or 0) >= 0.75 then
				ctx.assertTrue((res.integrity or 100) < 100, "Collision spill must reduce PhoIntegrity")
			end
		end,
	},
	{
		id = "T1_GF7_06",
		tier = "Tier1",
		name = "3D TrayPivot/PhoBowl tilts and BrothSurface lowers/shrinks upon broth spill",
		features = { "GF7" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local bike = ctx.getBike()
			local base = measureBowlState(bike)
			ctx.assertTrue(base.tiltVec ~= nil and base.brothSize ~= nil, "TrayPivot/PhoBowl and BrothSurface must exist")

			for i = 1, 3 do
				if (ctx.getBikeAttr("PhoIntegrity") or 100) <= 65 then
					break
				end
				ctx.serverBridge("CollideObstacle", { index = 1, speed = 36 })
				ctx.sleep(0.1)
			end
			local integrityAfter = ctx.getBikeAttr("PhoIntegrity") or 100
			ctx.assertTrue(integrityAfter < 100, "PhoIntegrity must drop after heavy impacts, got " .. tostring(integrityAfter))

			-- Also apply tilt to verify live 3D orientation delta
			for _ = 1, 8 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 1 })
				ctx.sleep(0.05)
			end
			local spilled = measureBowlState(bike)
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			local angleRad = math.acos(math.clamp((base.tiltVec :: Vector3):Dot(spilled.tiltVec :: Vector3), -1, 1))
			ctx.assertTrue(angleRad > math.rad(2), "3D PhoBowl/TrayPivot must visibly tilt")
			local brothReduced = (spilled.brothSize :: Vector3).Y < (base.brothSize :: Vector3).Y - 0.005
				or (spilled.brothSize :: Vector3).Magnitude < (base.brothSize :: Vector3).Magnitude - 0.005
				or (spilled.brothHeight :: number) < (base.brothHeight :: number) - 0.005
			ctx.assertTrue(brothReduced, "BrothSurface must shrink or lower as PhoIntegrity decreases")

			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoIntegrity") == 100
			end, 3, 0.05, "RestartRun should refill PhoIntegrity to 100")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF8: Pho Cooling Temperature (5 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF8_01",
		tier = "Tier1",
		name = "Accepting order initializes PhoTemperature at 100C in InTransit phase",
		features = { "GF8" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "InTransit")
			ctx.assertRange(ctx.getBikeAttr("PhoTemperature"), 98.5, 100.0, "PhoTemperature should start at ~100C")
		end,
	},
	{
		id = "T1_GF8_02",
		tier = "Tier1",
		name = "PhoTemperature decreases strictly monotonically over elapsed InTransit time",
		features = { "GF8" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local t0 = ctx.getBikeAttr("PhoTemperature") :: number
			ctx.sleep(5.0)
			local t1 = ctx.getBikeAttr("PhoTemperature") :: number
			ctx.sleep(5.0)
			local t2 = ctx.getBikeAttr("PhoTemperature") :: number

			ctx.assertTrue(100 >= t0 and t0 > t1 and t1 > t2 and t2 >= 40, string.format(
				"PhoTemperature must cool strictly monotonically (t0=%.2f, t1=%.2f, t2=%.2f)", t0, t1, t2
			))
		end,
	},
	{
		id = "T1_GF8_03",
		tier = "Tier1",
		name = "PhoTemperature samples stay finite, in [40, 100], and non-increasing over 15s",
		features = { "GF8" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.keyUp("W")
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local prev = ctx.getBikeAttr("PhoTemperature") :: number
			for i = 1, 15 do
				ctx.sleep(1.0)
				local cur = ctx.getBikeAttr("PhoTemperature")
				ctx.assertRange(cur, 40, 100, "Sample " .. tostring(i) .. " out of [40, 100]")
				ctx.assertTrue((cur :: number) <= prev + 0.001, "Sample " .. tostring(i) .. " must not rise (" .. tostring(prev) .. " -> " .. tostring(cur) .. ")")
				prev = cur :: number
			end
		end,
	},
	{
		id = "T1_GF8_04",
		tier = "Tier1",
		name = "HUD temperature indicator displays current PhoTemperature and updates downward",
		features = { "GF8" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureSoloViewMode(ctx, "Combined")
			ensureInTransitAtPickup(ctx)

			local passHud = getHudContainer(ctx, { "passengerhud", "passenger" })
			local tempLabel = ctx.findGuiByPattern(passHud, { "temp", "nhiệt", "°c" }, true)
			ctx.assertTrue(tempLabel ~= nil and tempLabel:IsA("TextLabel"), "Visible temperature TextLabel required")

			local startAttr = ctx.getBikeAttr("PhoTemperature") :: number
			local ui0 = extractFirstNumber(tempLabel.Text)
			ctx.assertTrue(ui0 ~= nil, "Temperature label must display numeric value")
			ctx.assertNear(ui0, startAttr, 1.5, "Initial HUD temperature must match PhoTemperature attribute")

			ctx.waitFor(function()
				return (ctx.getBikeAttr("PhoTemperature") or 100) <= startAttr - 2.0
			end, 15, 0.25, "PhoTemperature should drop by >= 2C within 15s")
			ctx.sleep(0.1)

			local endAttr = ctx.getBikeAttr("PhoTemperature") :: number
			local ui1 = extractFirstNumber(tempLabel.Text)
			ctx.assertTrue(ui1 ~= nil and ui1 < (ui0 :: number), "HUD temperature readout must decrease over time")
			ctx.assertNear(ui1, endAttr, 1.5, "Updated HUD temperature must match PhoTemperature attribute")
		end,
	},
	{
		id = "T1_GF8_05",
		tier = "Tier1",
		name = "PhoTemperature stays at 100C while OrderPhase == Idle (no pre-cooling)",
		features = { "GF8" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "Idle", "OrderPhase must be Idle")
			local t0 = ctx.getBikeAttr("PhoTemperature")
			ctx.sleep(5.0)
			local t1 = ctx.getBikeAttr("PhoTemperature")
			ctx.assertEqual(t0, 100, "Idle PhoTemperature should start at 100")
			ctx.assertEqual(t1, 100, "Idle PhoTemperature must not pre-cool before AcceptOrder")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF9: Playable Test Course ("Hem") (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF9_01",
		tier = "Tier1",
		name = "TestCourse contains required folders/zones and valid CourseBoundsMin/Max",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local tc = ctx.getTestCourse()
			ctx.assertTrue(tc ~= nil, "Workspace.TestCourse must exist")
			for _, name in ipairs({ "PickupZone", "DropoffZone", "SpeedBumps", "RoadSegments", "Obstacles" }) do
				ctx.assertTrue(tc:FindFirstChild(name) ~= nil, "TestCourse missing child: " .. name)
			end
			local bMin = tc:GetAttribute("CourseBoundsMin")
			local bMax = tc:GetAttribute("CourseBoundsMax")
			ctx.assertTrue(typeof(bMin) == "Vector3" or typeof(bMin) == "Vector2", "CourseBoundsMin must be Vector3 or Vector2")
			ctx.assertTrue(typeof(bMax) == "Vector3" or typeof(bMax) == "Vector2", "CourseBoundsMax must be Vector3 or Vector2")
			if typeof(bMin) == "Vector3" and typeof(bMax) == "Vector3" then
				ctx.assertTrue(bMax.X > bMin.X and bMax.Z > bMin.Z, "CourseBoundsMax X/Z must exceed CourseBoundsMin X/Z")
			elseif typeof(bMin) == "Vector2" and typeof(bMax) == "Vector2" then
				ctx.assertTrue(bMax.X > bMin.X and bMax.Y > bMin.Y, "CourseBoundsMax must exceed CourseBoundsMin")
			end
		end,
	},
	{
		id = "T1_GF9_02",
		tier = "Tier1",
		name = "PickupZone has enabled ProximityPrompt, 'Quán Phở' signage, and road adjacency",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local tc = ctx.getTestCourse()
			local pickup = tc and tc:FindFirstChild("PickupZone")
			ctx.assertTrue(pickup ~= nil, "PickupZone must exist")
			local prompt = pickup:FindFirstChildWhichIsA("ProximityPrompt", true)
			ctx.assertTrue(prompt ~= nil and prompt.Enabled, "PickupZone must have an enabled ProximityPrompt")
			ctx.assertTrue(findTextInZoneOrNearby(tc, pickup, "Quán Phở"), "PickupZone must display 'Quán Phở' signage/text")

			local pPos = getZonePos(pickup)
			local roads = tc:FindFirstChild("RoadSegments")
			local minDist = math.huge
			for _, d in ipairs(roads:GetDescendants()) do
				if d:IsA("BasePart") then
					local dist = (Vector3.new(d.Position.X, 0, d.Position.Z) - Vector3.new(pPos.X, 0, pPos.Z)).Magnitude
					if dist < minDist then
						minDist = dist
					end
				end
			end
			ctx.assertTrue(minDist <= 40, "PickupZone must be adjacent to RoadSegments (dist=" .. tostring(minDist) .. ")")
		end,
	},
	{
		id = "T1_GF9_03",
		tier = "Tier1",
		name = "DropoffZone has enabled ProximityPrompt, 'Khách Hàng' signage, and >= 50 studs separation",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local tc = ctx.getTestCourse()
			local pickup = tc and tc:FindFirstChild("PickupZone")
			local dropoff = tc and tc:FindFirstChild("DropoffZone")
			ctx.assertTrue(pickup ~= nil and dropoff ~= nil, "PickupZone and DropoffZone must exist")

			local prompt = dropoff:FindFirstChildWhichIsA("ProximityPrompt", true)
			ctx.assertTrue(prompt ~= nil and prompt.Enabled, "DropoffZone must have an enabled ProximityPrompt")
			ctx.assertTrue(findTextInZoneOrNearby(tc, dropoff, "Khách Hàng"), "DropoffZone must display 'Khách Hàng' signage/text")

			local pPos = getZonePos(pickup)
			local dPos = getZonePos(dropoff)
			local horizDist = (Vector3.new(dPos.X, 0, dPos.Z) - Vector3.new(pPos.X, 0, pPos.Z)).Magnitude
			ctx.assertTrue(horizDist >= 50, "DropoffZone must be >= 50 studs from PickupZone, got " .. tostring(horizDist))
		end,
	},
	{
		id = "T1_GF9_04",
		tier = "Tier1",
		name = "TestCourse.SpeedBumps contains >= 3 collidable protruding speed bumps",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local tc = ctx.getTestCourse()
			local bumpsFolder = tc and tc:FindFirstChild("SpeedBumps")
			ctx.assertTrue(bumpsFolder ~= nil, "SpeedBumps folder must exist")
			local bumps = bumpsFolder:GetChildren()
			ctx.assertTrue(#bumps >= 3, "At least 3 SpeedBumps required, found " .. tostring(#bumps))

			local collidableCount = 0
			for _, b in ipairs(bumps) do
				local part: BasePart? = if b:IsA("BasePart") then b else b:FindFirstChildWhichIsA("BasePart", true)
				if part and part.CanCollide and part.Size.Y > 0.1 then
					collidableCount += 1
				end
			end
			ctx.assertTrue(collidableCount >= 3, "At least 3 SpeedBumps must have CanCollide=true and non-zero height")
		end,
	},
	{
		id = "T1_GF9_05",
		tier = "Tier1",
		name = "TestCourse.RoadSegments includes drivable roads with both ~90 deg turn and S-curve geometry",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 15,
		run = function(ctx)
			local tc = ctx.getTestCourse()
			local roadsFolder = tc and tc:FindFirstChild("RoadSegments")
			ctx.assertTrue(roadsFolder ~= nil, "RoadSegments folder must exist")

			local segments: { { pos: Vector3, dir: Vector3 } } = {}
			for _, d in ipairs(roadsFolder:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					local dir = if d.Size.Z >= d.Size.X then d.CFrame.LookVector else d.CFrame.RightVector
					local flat = Vector3.new(dir.X, 0, dir.Z)
					if flat.Magnitude > 0.01 then
						table.insert(segments, { pos = d.Position, dir = flat.Unit })
					end
				end
			end
			ctx.assertTrue(#segments >= 4, "RoadSegments must contain >= 4 collidable road segments, got " .. tostring(#segments))

			-- Order segments greedily starting near PickupZone to inspect consecutive turn angles
			local pickup = tc:FindFirstChild("PickupZone")
			local startPos = if pickup then getZonePos(pickup) else segments[1].pos
			local used: { [number]: boolean } = {}
			local ordered: { { pos: Vector3, dir: Vector3 } } = {}
			local curPos = startPos
			for _ = 1, #segments do
				local bestIdx = nil
				local bestDist = math.huge
				for i, seg in ipairs(segments) do
					if not used[i] then
						local dist = (Vector3.new(seg.pos.X, 0, seg.pos.Z) - Vector3.new(curPos.X, 0, curPos.Z)).Magnitude
						if dist < bestDist then
							bestDist = dist
							bestIdx = i
						end
					end
				end
				if bestIdx then
					used[bestIdx] = true
					table.insert(ordered, segments[bestIdx])
					curPos = segments[bestIdx].pos
				end
			end

			local hasSharp90 = false
			local hasPosTurn = false
			local hasNegTurn = false
			for i = 2, #ordered do
				local d1 = ordered[i - 1].dir
				local d2 = ordered[i].dir
				-- Align d2 orientation modulo 180 deg because road parts may face +/- along segment axis
				if d1:Dot(d2) < 0 then
					d2 = -d2
				end
				local crossY = d1.X * d2.Z - d1.Z * d2.X
				local dot = math.clamp(d1:Dot(d2), -1, 1)
				local signedDeg = math.deg(math.atan2(crossY, dot))
				local absDeg = math.abs(signedDeg)
				if absDeg >= 45 and absDeg <= 135 then
					hasSharp90 = true
				end
				if signedDeg >= 15 then
					hasPosTurn = true
				elseif signedDeg <= -15 then
					hasNegTurn = true
				end
			end

			ctx.assertTrue(hasSharp90, "RoadSegments must include at least one ~90-degree alley turn")
			ctx.assertTrue(hasPosTurn and hasNegTurn, "RoadSegments must include opposing turns forming an S-curve")
		end,
	},
	{
		id = "T1_GF9_06",
		tier = "Tier1",
		name = "TestCourse.Obstacles has collidable hazards/walls that physically block the bike",
		features = { "GF9" },
		context = "Server",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.serverBridge("ResetToPickup", { seatDriver = false })
			end)
			local tc = ctx.getTestCourse()
			local obsFolder = tc and tc:FindFirstChild("Obstacles")
			ctx.assertTrue(obsFolder ~= nil, "Obstacles folder must exist")

			local collidableCount = 0
			for _, d in ipairs(obsFolder:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					collidableCount += 1
				end
			end
			ctx.assertTrue(collidableCount >= 1, "Obstacles must contain >= 1 CanCollide=true part")

			local res = ctx.serverBridge("CollideObstacle", { index = 1, speed = 24 })
			ctx.assertTrue(res.ok, "CollideObstacle must succeed")
			ctx.assertTrue(res.sawCollision or res.lastReason == "Collision", "Driving into obstacle must register physical Collision")
		end,
	},

	-- ------------------------------------------------------------------------
	-- GF10: Complete Delivery Loop, 1-5 Star Rating & Restart (6 Tests)
	-- ------------------------------------------------------------------------
	{
		id = "T1_GF10_01",
		tier = "Tier1",
		name = "AcceptOrder transitions Idle -> InTransit with fresh timer, integrity=100, temp=100",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 15,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			ctx.sleep(0.5)

			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "InTransit")
			ctx.assertTrue((ctx.getGameAttr("OrderStartTime") or 0) > 0, "OrderStartTime must be > 0")
			ctx.assertTrue((ctx.getGameAttr("ElapsedTime") or 0) > 0, "ElapsedTime must advance")
			ctx.assertEqual(ctx.getBikeAttr("PhoIntegrity"), 100)
			ctx.assertRange(ctx.getBikeAttr("PhoTemperature"), 97, 100, "PhoTemperature should start near 100C")
		end,
	},
	{
		id = "T1_GF10_02",
		tier = "Tier1",
		name = "DeliverOrder at DropoffZone transitions InTransit -> Delivered and fires DeliveryResult",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local result: any = nil
			ctx.listenRemote("DeliveryResult", function(p)
				result = p
			end)

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and result ~= nil
			end, 3, 0.05, "DeliverOrder at DropoffZone must set Delivered and fire DeliveryResult")

			ctx.assertTrue(type(result) == "table", "DeliveryResult payload must be a table")
			ctx.assertTrue(type(result.stars) == "number", "DeliveryResult.stars required")
			ctx.assertTrue(type(result.totalScore) == "number", "DeliveryResult.totalScore required")
			ctx.assertTrue(type(result.integrity) == "number", "DeliveryResult.integrity required")
			ctx.assertTrue(type(result.elapsedSeconds) == "number", "DeliveryResult.elapsedSeconds required")
			ctx.assertTrue(type(result.temperature) == "number", "DeliveryResult.temperature required")
		end,
	},
	{
		id = "T1_GF10_03",
		tier = "Tier1",
		name = "DeliveryResult payload is valid 1-5 stars and Result modal displays rating + Restart button",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 20,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			local result: any = nil
			ctx.listenRemote("DeliveryResult", function(p)
				result = p
			end)

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return result ~= nil
			end, 3, 0.05, "DeliveryResult should fire")

			ctx.assertRange(result.stars, 1, 5, "stars must be in [1, 5]")
			ctx.assertEqual(math.floor(result.stars), result.stars, "stars must be integer")
			ctx.assertTrue(result.totalScore >= 0, "totalScore must be >= 0")

			local pg = ctx.getPlayerGui()
			local modal = ctx.waitFor(function()
				return ctx.findGuiByPattern(pg, { "deliveryresult", "resultmodal", "hoàn thành", "đánh giá", "restart", "giao lại", "đơn mới" }, true)
			end, 2, 0.05, "Delivery Result modal must appear in PlayerGui")
			ctx.assertTrue(modal ~= nil, "Result modal must be visible")

			local restartBtn = ctx.findGuiByPattern(pg, { "restart", "chơi lại", "đơn mới", "new order", "tiếp tục" }, true)
			ctx.assertTrue(restartBtn ~= nil, "Result modal must include visible Restart control")
		end,
	},
	{
		id = "T1_GF10_04",
		tier = "Tier1",
		name = "Rating calculation responds monotonically to integrity, delivery time, and temperature",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)

			-- Run A: clean, fast, hot delivery
			ensureInTransitAtPickup(ctx)
			local resA: any = nil
			ctx.listenRemote("DeliveryResult", function(p)
				resA = p
			end)
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return resA ~= nil
			end, 3, 0.05, "Run A DeliveryResult should fire")

			-- Run B: heavy spill + cooled broth + slower delivery
			ensureInTransitAtPickup(ctx)
			local resB: any = nil
			ctx.listenRemote("DeliveryResult", function(p)
				resB = p
			end)
			for _ = 1, 5 do
				if (ctx.getBikeAttr("PhoIntegrity") or 100) <= 35 then
					break
				end
				ctx.serverBridge("CollideObstacle", { index = 1, speed = 38 })
				ctx.sleep(0.1)
			end
			ctx.waitFor(function()
				return (ctx.getBikeAttr("PhoTemperature") or 100) <= 82
			end, 35, 0.25, "Wait for PhoTemperature to cool <= 82C for degraded Run B")
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return resB ~= nil
			end, 3, 0.05, "Run B DeliveryResult should fire")

			ctx.assertTrue(resA.totalScore > resB.totalScore, string.format(
				"Clean fast delivery must score higher than spilled/cooled delivery (%.2f vs %.2f)",
				resA.totalScore, resB.totalScore
			))
			ctx.assertTrue(resA.stars >= resB.stars and resA.stars >= 4, "Clean Run A must award >= 4 stars and >= Run B stars")
		end,
	},
	{
		id = "T1_GF10_05",
		tier = "Tier1",
		name = "RestartRun after Delivered resets OrderPhase, PhoIntegrity, PhoTemperature, TrayTilt, and bike position",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)
			ensureInTransitAtPickup(ctx)
			ctx.serverBridge("CollideObstacle", { index = 1, speed = 34 })
			ctx.sleep(1.5)
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered"
			end, 3, 0.05, "Should enter Delivered state")

			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Idle"
			end, 3, 0.05, "RestartRun should reset OrderPhase to Idle")

			ctx.assertEqual(ctx.getGameAttr("ElapsedTime"), 0, "ElapsedTime must reset to 0")
			ctx.assertEqual(ctx.getBikeAttr("PhoIntegrity"), 100, "PhoIntegrity must refill to 100")
			ctx.assertEqual(ctx.getBikeAttr("PhoTemperature"), 100, "PhoTemperature must reset to 100")
			ctx.assertNear(ctx.getBikeAttr("TrayTilt"), 0, 0.1, "TrayTilt must reset near 0")
			ctx.assertEqual(ctx.getBikeAttr("LastDisturbanceReason"), "None", "LastDisturbanceReason must reset to None")
			local chassis = getChassis(ctx.getBike())
			ctx.assertTrue(chassis ~= nil and chassis.CFrame.UpVector.Y >= 0.85, "Bike must be upright after RestartRun")
		end,
	},
	{
		id = "T1_GF10_06",
		tier = "Tier1",
		name = "Consecutive second delivery run completes with fresh metrics (no stale Run 1 state)",
		features = { "GF10" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			ctx.onCleanup(function()
				ctx.fireServer("OrderAction", { action = "RestartRun" })
				ctx.serverBridge("ResetToPickup", { seatDriver = true })
			end)

			local results: { any } = {}
			ctx.listenRemote("DeliveryResult", function(p)
				table.insert(results, p)
			end)

			-- Run 1 (with some damage)
			ensureInTransitAtPickup(ctx)
			ctx.serverBridge("CollideObstacle", { index = 1, speed = 34 })
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return #results >= 1
			end, 3, 0.05, "Run 1 DeliveryResult required")

			-- Restart and Run 2 (clean)
			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Idle"
			end, 3, 0.05, "Reset to Idle")
			ctx.serverBridge("TeleportNearZone", { zoneName = "PickupZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "InTransit"
			end, 3, 0.05, "Run 2 InTransit")
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { 0, 3, 0 }, snapToRoad = true })
			ctx.sleep(0.15)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return #results >= 2
			end, 3, 0.05, "Run 2 DeliveryResult required")

			ctx.assertTrue(results[2].integrity >= results[1].integrity, "Run 2 integrity must reflect fresh clean run")
			ctx.assertTrue(results[2].integrity >= 95, "Run 2 should have >= 95 integrity")
			ctx.assertRange(results[2].stars, 1, 5, "Run 2 stars valid")
		end,
	},
}

return {
	tier = "Tier1",
	tests = tests,
}
