--[[
	Tier4_Scenarios.luau — Opaque-Box End-to-End Play Solo Scenarios ("Spill & Steer: Co-op Delivery")
	Pure Luau module (no script.Parent, no external require, no internal module coupling).
	Implements 7 complete end-to-end delivery scenarios (T4-01 .. T4-07) across PickupZone -> TestCourse -> DropoffZone -> RestartRun.
]]

local CALLOUT_TEXT = {
	LEFT = "Rẽ trái!",
	RIGHT = "Rẽ phải!",
	SLOW = "Đi chậm lại!",
	SPILL = "Sắp đổ rồi!",
}

-- ============================================================================
-- Local Opaque-Box Helpers
-- ============================================================================

local function isEffectivelyVisible(inst)
	if not inst then
		return false
	end
	local curr = inst
	while curr do
		if curr:IsA("LayerCollector") then
			return curr.Enabled == true
		end
		if curr:IsA("GuiObject") then
			if not curr.Visible then
				return false
			end
		end
		curr = curr.Parent
	end
	return false
end

local function getTextLower(inst)
	local n = string.lower(inst.Name or "")
	local t = ""
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		t = string.lower(inst.Text or "")
	end
	return n, t
end

local function getDriverHud(ctx)
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	return pg:FindFirstChild("DriverHUD") or ctx.findGuiByPattern(pg, { "driverhud", "driver", "tai xe" })
end

local function getPassengerHud(ctx)
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	return pg:FindFirstChild("PassengerHUD") or ctx.findGuiByPattern(pg, { "passengerhud", "passenger", "hanh khach" })
end

local function findVisibleMinimapElements(root)
	local hits = {}
	if not root then
		return hits
	end
	local patterns = { "minimap", "radar", "coursemap", "mapframe", "ban do", "bản đồ" }
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("GuiObject") and isEffectivelyVisible(desc) then
			if desc:IsA("ViewportFrame") then
				table.insert(hits, desc:GetFullName())
			else
				local n, t = getTextLower(desc)
				for _, pat in ipairs(patterns) do
					if string.find(n, pat, 1, true) or string.find(t, pat, 1, true) then
						table.insert(hits, desc:GetFullName())
						break
					end
				end
			end
		end
	end
	return hits
end

local function findVisibleCustomerMarkerElements(root)
	local hits = {}
	if not root then
		return hits
	end
	local patterns = { "dropoff", "customer", "khach hang", "khách hàng", "destination", "waypoint" }
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("GuiObject") and isEffectivelyVisible(desc) then
			local n, t = getTextLower(desc)
			for _, pat in ipairs(patterns) do
				if string.find(n, pat, 1, true) or string.find(t, pat, 1, true) then
					table.insert(hits, desc:GetFullName())
					break
				end
			end
		end
	end
	return hits
end

local function findMinimapFrame(ctx)
	local phud = getPassengerHud(ctx)
	local root = phud or ctx.getPlayerGui()
	if not root then
		return nil
	end
	return ctx.findGuiByPattern(root, { "minimap", "coursemap", "mapframe", "radar" })
end

local function findCalloutUiHit(driverHud, expectedText)
	if not driverHud then
		return nil
	end
	local targetLower = string.lower(expectedText)
	for _, desc in ipairs(driverHud:GetDescendants()) do
		if desc:IsA("GuiObject") and isEffectivelyVisible(desc) then
			local n, t = getTextLower(desc)
			if string.find(t, targetLower, 1, true) then
				return desc
			end
			if (string.find(n, "callout", 1, true) or string.find(n, "arrow", 1, true)) and (desc:IsA("TextLabel") or desc:IsA("ImageLabel")) then
				if desc:IsA("TextLabel") and #(desc.Text or "") > 0 then
					return desc
				elseif desc:IsA("ImageLabel") and (desc.ImageTransparency or 0) < 0.95 then
					return desc
				end
			end
		end
	end
	return nil
end

local function findDeliveryResultModal(ctx)
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	for _, gui in ipairs(pg:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled then
			local hit = ctx.findGuiByPattern(gui, { "deliveryresult", "resultmodal", "rating", "sao", "star", "restart", "choi lai", "chơi lại" })
			if hit and isEffectivelyVisible(hit) then
				return hit
			end
		end
	end
	return nil
end

local function getChassis(bike)
	if not bike then
		return nil
	end
	return bike.PrimaryPart or bike:FindFirstChild("Chassis")
end

local function getZonePosition(ctx, zoneName)
	local course = ctx.getTestCourse()
	if not course then
		return nil
	end
	local zone = course:FindFirstChild(zoneName)
	if not zone then
		return nil
	end
	if zone:IsA("BasePart") then
		return zone.Position
	elseif zone:IsA("Model") then
		return zone:GetPivot().Position
	end
	return nil
end

local function resetClientStateToPickup(ctx, acceptOrder)
	pcall(function()
		ctx.fireServer("DriverHorn", { active = false })
		ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
		ctx.fireServer("TogglePhone", { isOpen = false })
		ctx.fireServer("OrderAction", { action = "RestartRun" })
	end)
	ctx.serverBridge("ResetToPickup", {})
	ctx.waitFor(function()
		return ctx.getGameAttr("OrderPhase") == "Idle"
	end, 4, 0.05, "Timed out waiting for OrderPhase == Idle")
	ctx.waitFor(function()
		local tilt = ctx.getBikeAttr("TrayTilt")
		return typeof(tilt) == "number" and math.abs(tilt) < 0.15
	end, 3, 0.05, "Timed out waiting for TrayTilt near 0")
	if acceptOrder then
		ctx.fireServer("OrderAction", { action = "AcceptOrder" })
		ctx.waitFor(function()
			return ctx.getGameAttr("OrderPhase") == "InTransit"
		end, 4, 0.05, "Timed out waiting for OrderPhase == InTransit")
	end
end

local function registerClientCleanup(ctx)
	ctx.onCleanup(function()
		pcall(function()
			ctx.fireServer("DriverHorn", { active = false })
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.fireServer("OrderAction", { action = "RestartRun" })
		end)
		pcall(function()
			ctx.serverBridge("ResetToPickup", {})
		end)
	end)
end

local function detectSoloViewState(ctx)
	local pg = ctx.getPlayerGui()
	local dhud = getDriverHud(ctx)
	local phud = getPassengerHud(ctx)
	if pg then
		for _, desc in ipairs(pg:GetDescendants()) do
			if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isEffectivelyVisible(desc) then
				local txt = string.lower(desc.Text or "")
				if string.find(txt, "driver view", 1, true) or string.find(txt, "góc nhìn tài xế", 1, true) then
					return "Driver"
				elseif string.find(txt, "passenger view", 1, true) or string.find(txt, "góc nhìn hành khách", 1, true) then
					return "Passenger"
				elseif string.find(txt, "solo combined", 1, true) or string.find(txt, "kết hợp", 1, true) then
					return "Combined"
				end
			end
		end
	end
	local dVis = dhud and dhud:IsA("ScreenGui") and dhud.Enabled
	local pVis = phud and phud:IsA("ScreenGui") and phud.Enabled
	if dVis and pVis then
		return "Combined"
	elseif dVis and not pVis then
		return "Driver"
	elseif pVis and not dVis then
		return "Passenger"
	end
	return "Unknown"
end

local function pressTabViaVim()
	local ok = pcall(function()
		local vim = game:GetService("VirtualInputManager")
		vim:SendKeyEvent(true, Enum.KeyCode.Tab, false, game)
		task.wait(0.05)
		vim:SendKeyEvent(false, Enum.KeyCode.Tab, false, game)
	end)
	return ok
end

local function cycleToSoloView(ctx, targetView)
	if detectSoloViewState(ctx) == targetView then
		return true
	end
	for _ = 1, 4 do
		if not pressTabViaVim() then
			return false
		end
		ctx.sleep(0.2)
		if detectSoloViewState(ctx) == targetView then
			return true
		end
	end
	return detectSoloViewState(ctx) == targetView
end

local function hasAudioChain(root)
	if not root then
		return false
	end
	local hasPlayer, hasWire, hasTarget = false, false, false
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("AudioPlayer") then hasPlayer = true
		elseif d:IsA("Wire") then hasWire = true
		elseif d:IsA("AudioDeviceOutput") or d:IsA("AudioEmitter") then hasTarget = true
		end
	end
	return hasPlayer and hasWire and hasTarget
end

local function driveWithActiveBalance(ctx, bridgeCmd, bridgePayload, gain)
	local done = false
	task.spawn(function()
		ctx.serverBridge(bridgeCmd, bridgePayload)
		done = true
	end)
	local deadline = os.clock() + 6.0
	local k = gain or 1.0
	while not done and os.clock() < deadline do
		local tilt = ctx.getBikeAttr("TrayTilt") or 0
		local axis = 0
		if tilt > 0.02 then
			axis = -k
		elseif tilt < -0.02 then
			axis = k
		end
		ctx.fireServer("PassengerBalanceInput", { inputAxis = axis })
		task.wait(0.05)
	end
	ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
end

-- ============================================================================
-- 7 End-to-End Play Solo Scenarios (T4-01 .. T4-07)
-- ============================================================================

local tests = {
	{
		id = "T4-01",
		tier = "Tier4",
		name = "Clean 5-Star Careful Delivery Run (Pickup -> Course -> Dropoff -> Rating Modal)",
		features = { "GF1", "GF2", "GF3", "GF4", "GF5", "GF6", "GF7", "GF8", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)

			local deliveryRes = nil
			local c1 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
			end)

			-- Accept order at PickupZone
			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "InTransit" end, 4, 0.05, "AcceptOrder failed")

			-- Brief Phone check then close cleanly to avoid drain penalty
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)
			local minimap = findMinimapFrame(ctx)
			ctx.assertTrue(minimap ~= nil and isEffectivelyVisible(minimap), "Minimap must open for quick navigation check")
			ctx.sleep(0.2)
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == false end, 2, 0.05)

			-- Traverse SpeedBump & alley turn smoothly with active counter-inertia
			driveWithActiveBalance(ctx, "CrossSpeedBump", { index = 1, speed = 22 }, 0.95)
			driveWithActiveBalance(ctx, "DriveVelocity", { forwardSpeed = 24, yawRate = 0.7, durationSec = 1.2 }, 0.95)

			-- Arrive at DropoffZone, slow cleanly, and deliver
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and deliveryRes ~= nil
			end, 5, 0.05, "Clean delivery failed to complete")

			ctx.assertTrue(deliveryRes.integrity >= 90, string.format("Clean run integrity must be >= 90 (got %.2f)", deliveryRes.integrity))
			ctx.assertTrue(deliveryRes.temperature >= 80, string.format("Clean run temperature must be >= 80C (got %.2f)", deliveryRes.temperature))
			ctx.assertRange(deliveryRes.stars, 4, 5, "Clean careful run must earn 4-5 stars (target 5)")

			ctx.waitFor(function()
				return findDeliveryResultModal(ctx) ~= nil
			end, 3, 0.05, "DeliveryResult rating modal must display in PlayerGui")
		end,
	},

	{
		id = "T4-02",
		tier = "Tier4",
		name = "Chaotic Phone-Open High-Speed Uncompensated Run (Low 1-2 Star Rating)",
		features = { "GF1", "GF2", "GF4", "GF7", "GF8", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local deliveryRes = nil
			local c1 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
			end)

			-- Keep PhoneOpen == true for the entire chaotic trip
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			-- Floor throttle into bump, sharp turns, hard brake, and obstacle collisions with zero counter-inertia
			ctx.serverBridge("CrossSpeedBump", { index = 1, speed = 38 })
			local rounds = 0
			while (ctx.getBikeAttr("PhoIntegrity") or 100) > 50 and rounds < 8 do
				rounds += 1
				ctx.serverBridge("DriveVelocity", { forwardSpeed = 40, yawRate = 2.2, durationSec = 0.9 })
				ctx.serverBridge("DriveVelocity", { forwardSpeed = -18, yawRate = 0, durationSec = 0.6 })
				if (ctx.getBikeAttr("PhoIntegrity") or 100) > 50 then
					ctx.serverBridge("CollideObstacle", { speed = 34 })
				end
			end

			ctx.assertEqual(ctx.getBikeAttr("PhoneOpen"), true, "PhoneOpen must remain true throughout chaotic run")
			ctx.assertTrue((ctx.getBikeAttr("PhoIntegrity") or 100) <= 50, "Chaotic uncompensated run must spill PhoIntegrity <= 50")

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and deliveryRes ~= nil
			end, 5, 0.05, "Chaotic delivery did not complete")

			ctx.assertTrue(deliveryRes.integrity <= 50, "DeliveryResult.integrity must reflect heavy spill")
			ctx.assertRange(deliveryRes.stars, 1, 2, "Chaotic run must yield 1 or 2 stars")
			ctx.waitFor(function() return findDeliveryResultModal(ctx) ~= nil end, 3, 0.05, "DeliveryResult modal must appear")
		end,
	},

	{
		id = "T4-03",
		tier = "Tier4",
		name = "Speed-Bump Spill -> Quick Callouts -> Active Counter-Inertia Recovery -> Delivery",
		features = { "GF1", "GF2", "GF3", "GF5", "GF7", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local callouts = {}
			local deliveryRes = nil
			local c1 = ctx.listenRemote("CalloutBroadcast", function(p)
				if typeof(p) == "table" and p.calloutId then callouts[p.calloutId] = p end
			end)
			local c2 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
				if c2 then c2:Disconnect() end
			end)

			-- Hit SpeedBump[1] fast uncompensated to cause initial spill
			ctx.serverBridge("CrossSpeedBump", { index = 1, speed = 35 })
			if (ctx.getBikeAttr("PhoIntegrity") or 100) >= 100 then
				ctx.serverBridge("DriveVelocity", { forwardSpeed = 36, yawRate = 2.0, durationSec = 0.9 })
			end
			local integAfterSpill = ctx.getBikeAttr("PhoIntegrity") or 100
			ctx.assertTrue(integAfterSpill < 100, string.format("Initial uncompensated bump/turn must spill Pho (integrity=%.2f)", integAfterSpill))

			-- Passenger fires SPILL + SLOW callouts
			ctx.fireServer("TriggerCallout", { calloutId = "SPILL" })
			ctx.waitFor(function() return callouts["SPILL"] ~= nil end, 2, 0.05)
			ctx.assertEqual(callouts["SPILL"].text, "Sắp đổ rồi!", "SPILL text mismatch")

			local dhud = getDriverHud(ctx)
			ctx.assertTrue(findCalloutUiHit(dhud, "Sắp đổ rồi!") ~= nil, "DriverHUD must flash SPILL banner")

			ctx.sleep(0.65)
			ctx.fireServer("TriggerCallout", { calloutId = "SLOW" })
			ctx.waitFor(function() return callouts["SLOW"] ~= nil end, 2, 0.05)
			ctx.assertEqual(callouts["SLOW"].text, "Đi chậm lại!", "SLOW text mismatch")

			-- Driver slows down & Passenger stabilizes |TrayTilt| < 0.35 for >= 1.5s
			local stableDuration = 0
			for _ = 1, 50 do -- up to 2.5s
				local tilt = ctx.getBikeAttr("TrayTilt") or 0
				local axis = 0
				if tilt > 0.03 then axis = -1 elseif tilt < -0.03 then axis = 1 end
				ctx.fireServer("PassengerBalanceInput", { inputAxis = axis })
				task.wait(0.05)
				if math.abs(ctx.getBikeAttr("TrayTilt") or 1) < 0.35 then
					stableDuration += 0.05
				else
					stableDuration = 0
				end
				if stableDuration >= 1.5 then
					break
				end
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.assertTrue(stableDuration >= 1.5, string.format("TrayTilt must recover and hold < 0.35 for >= 1.5s (held %.2fs)", stableDuration))

			-- Complete turn gently and deliver
			driveWithActiveBalance(ctx, "DriveVelocity", { forwardSpeed = 18, yawRate = 0.6, durationSec = 1.0 }, 0.9)
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function() return deliveryRes ~= nil end, 5, 0.05, "DeliveryResult expected")
			ctx.assertRange(deliveryRes.stars, 1, 5, "Valid star rating after recovery")
		end,
	},

	{
		id = "T4-04",
		tier = "Tier4",
		name = "Co-op Simulated Driver + Passenger Dual-Input Isolation & All 4 Callouts Run",
		features = { "GF1", "GF2", "GF3", "GF4", "GF5", "GF7", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local dhud = getDriverHud(ctx)
			ctx.assertTrue(dhud ~= nil, "DriverHUD required")

			local receivedCallouts = {}
			local deliveryRes = nil
			local c1 = ctx.listenRemote("CalloutBroadcast", function(p)
				if typeof(p) == "table" and p.calloutId then receivedCallouts[p.calloutId] = p end
			end)
			local c2 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
				if c2 then c2:Disconnect() end
			end)

			-- Simultaneously toggle Phone, drive, balance, and fire all 4 Vietnamese callouts while checking DriverHUD never leaks map/customer markers
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			local calloutIds = { "LEFT", "RIGHT", "SLOW", "SPILL" }
			for idx, id in ipairs(calloutIds) do
				ctx.assertEqual(#findVisibleMinimapElements(dhud), 0, "DriverHUD must NEVER show minimap (step " .. id .. ")")
				ctx.assertEqual(#findVisibleCustomerMarkerElements(dhud), 0, "DriverHUD must NEVER show customer marker (step " .. id .. ")")

				ctx.fireServer("TriggerCallout", { calloutId = id })
				ctx.waitFor(function() return receivedCallouts[id] ~= nil end, 2, 0.05, "Missing CalloutBroadcast for " .. id)
				ctx.assertEqual(receivedCallouts[id].text, CALLOUT_TEXT[id], "Callout text mismatch for " .. id)
				ctx.assertTrue(findCalloutUiHit(dhud, CALLOUT_TEXT[id]) ~= nil, "DriverHUD arrow/banner missing for " .. CALLOUT_TEXT[id])

				if idx == 2 then
					driveWithActiveBalance(ctx, "DriveVelocity", { forwardSpeed = 24, yawRate = 0.8, durationSec = 0.8 }, 0.85)
				else
					ctx.sleep(0.65)
				end
			end

			local soundSvc = game:GetService("SoundService")
			ctx.assertTrue(
				hasAudioChain(soundSvc) or hasAudioChain(ctx.getPlayerGui()) or hasAudioChain(ctx.getLocalPlayer()),
				"Modern Audio API chain must exist for callout audio"
			)

			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function() return deliveryRes ~= nil end, 5, 0.05, "DeliveryResult expected")
			ctx.assertEqual(#findVisibleMinimapElements(dhud), 0, "DriverHUD must still have zero minimap after delivery")
		end,
	},

	{
		id = "T4-05",
		tier = "Tier4",
		name = "Consecutive Multi-Order Run (Messy Order 1 -> RestartRun Reset -> Clean Order 2)",
		features = { "GF1", "GF6", "GF7", "GF8", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 65,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)

			local latestRes = nil
			local c1 = ctx.listenRemote("DeliveryResult", function(p)
				latestRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
			end)

			-- Order 1: Intentional messy spill + delay
			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "InTransit" end, 4, 0.05)

			ctx.fireServer("TogglePhone", { isOpen = true })
			local tries = 0
			while (ctx.getBikeAttr("PhoIntegrity") or 100) > 45 and tries < 7 do
				tries += 1
				ctx.serverBridge("CollideObstacle", { speed = 35 })
			end
			ctx.sleep(3.0)

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and latestRes ~= nil
			end, 5, 0.05, "Order 1 delivery failed")
			local res1 = latestRes

			-- RestartRun and verify zero state bleed
			latestRes = nil
			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "Idle" end, 4, 0.05, "RestartRun failed to enter Idle")

			ctx.assertEqual(ctx.getBikeAttr("PhoIntegrity"), 100, "RestartRun must refill PhoIntegrity to 100")
			ctx.assertEqual(ctx.getBikeAttr("PhoTemperature"), 100, "RestartRun must reheat PhoTemperature to 100")
			ctx.assertTrue(math.abs(ctx.getBikeAttr("TrayTilt") or 1) < 0.05, "RestartRun must center TrayTilt")
			ctx.assertEqual(ctx.getGameAttr("ElapsedTime") or 0, 0, "RestartRun must reset ElapsedTime to 0")
			ctx.assertEqual(ctx.getBikeAttr("PhoneOpen"), false, "RestartRun must close PhoneOpen")

			local chassis = getChassis(ctx.getBike())
			local pickupPos = getZonePosition(ctx, "PickupZone")
			ctx.assertTrue(chassis ~= nil and chassis.CFrame.UpVector.Y >= 0.85, "Bike must be upright after RestartRun")
			if pickupPos then
				local d = (Vector3.new(chassis.Position.X, 0, chassis.Position.Z) - Vector3.new(pickupPos.X, 0, pickupPos.Z)).Magnitude
				ctx.assertTrue(d <= 35, "Bike must return near PickupZone after RestartRun")
			end

			-- Order 2: Clean fast run
			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "InTransit" end, 4, 0.05)

			driveWithActiveBalance(ctx, "DriveVelocity", { forwardSpeed = 24, yawRate = 0, durationSec = 1.0 }, 0.95)
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and latestRes ~= nil
			end, 5, 0.05, "Order 2 delivery failed")
			local res2 = latestRes

			ctx.assertTrue(res2.totalScore > res1.totalScore, string.format("Clean Order 2 score (%.1f) must exceed messy Order 1 (%.1f)", res2.totalScore, res1.totalScore))
			ctx.assertTrue(res2.stars > res1.stars, string.format("Clean Order 2 stars (%d) must exceed messy Order 1 (%d)", res2.stars, res1.stars))
		end,
	},

	{
		id = "T4-06",
		tier = "Tier4",
		name = "Flipped/Collision Recovery + Late Cool Soup Floor Clamp Delivery",
		features = { "GF1", "GF7", "GF8", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 95,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local deliveryRes = nil
			local c1 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
			end)

			-- Collide & flip bike mid-course
			ctx.serverBridge("CollideObstacle", { speed = 30 })
			ctx.serverBridge("TiltBike", { degrees = 82 })
			ctx.sleep(0.35)

			local chassis = getChassis(ctx.getBike())
			local dropPos = getZonePosition(ctx, "DropoffZone")
			ctx.assertTrue(chassis.CFrame.UpVector.Y < 0.65, "Bike must be flipped prior to ResetBikeUpright")

			ctx.fireServer("ResetBikeUpright", {})
			ctx.waitFor(function() return chassis.CFrame.UpVector.Y >= 0.85 end, 2.5, 0.05, "ResetBikeUpright must right bike")
			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "InTransit", "OrderPhase must remain InTransit after ResetBikeUpright")
			if dropPos then
				ctx.assertTrue((chassis.Position - dropPos).Magnitude > 20, "ResetBikeUpright must not teleport bike to DropoffZone")
			end

			-- Cruise/wait while verifying monotonic temperature decay and >= 40C floor
			local prevTemp = ctx.getBikeAttr("PhoTemperature") or 100
			local coolStart = os.clock()
			while (ctx.getBikeAttr("PhoTemperature") or 100) > 55 and (os.clock() - coolStart) < 55 do
				ctx.sleep(1.0)
				local currTemp = ctx.getBikeAttr("PhoTemperature") or 100
				ctx.assertTrue(currTemp <= prevTemp + 0.01, "PhoTemperature must never increase during InTransit")
				ctx.assertTrue(currTemp >= 40, "PhoTemperature must never drop below 40C floor")
				prevTemp = currTemp
			end

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and deliveryRes ~= nil
			end, 5, 0.05, "Late/cool delivery failed")

			ctx.assertRange(deliveryRes.temperature, 40, 100, "DeliveryResult.temperature must respect [40, 100] floor")
			ctx.assertRange(deliveryRes.stars, 1, 3, "Collision + late cool soup run must earn <= 3 stars")
		end,
	},

	{
		id = "T4-07",
		tier = "Tier4",
		name = "Solo Mode Full Tab View-Cycle Loop (Combined -> Driver -> Passenger -> Combined -> Deliver)",
		features = { "GF2", "GF3", "GF4", "GF5", "GF6", "GF9", "GF10" },
		context = "Client",
		timeoutSec = 60,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true")

			local gotRight = nil
			local deliveryRes = nil
			local c1 = ctx.listenRemote("CalloutBroadcast", function(p)
				if typeof(p) == "table" and p.calloutId == "RIGHT" then gotRight = p end
			end)
			local c2 = ctx.listenRemote("DeliveryResult", function(p)
				deliveryRes = p
			end)
			ctx.onCleanup(function()
				if c1 then c1:Disconnect() end
				if c2 then c2:Disconnect() end
				cycleToSoloView(ctx, "Combined")
			end)

			-- Start in Solo Combined and AcceptOrder
			ctx.assertTrue(cycleToSoloView(ctx, "Combined"), "Must start in Solo Combined view")
			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "InTransit" end, 4, 0.05)

			-- 1) Tab -> Driver View: verify PassengerHUD/Minimap hidden, receive "Rẽ phải!" callout
			ctx.assertTrue(cycleToSoloView(ctx, "Driver"), "Tab must switch to Driver View")
			local dhud = getDriverHud(ctx)
			local phud = getPassengerHud(ctx)
			ctx.assertTrue(dhud ~= nil and dhud.Enabled, "DriverHUD must be enabled in Driver View")
			if phud and phud:IsA("ScreenGui") then
				ctx.assertFalse(phud.Enabled, "PassengerHUD must be hidden in Driver View")
			end
			ctx.assertEqual(#findVisibleMinimapElements(ctx.getPlayerGui()), 0, "Zero minimap visible in Driver View")

			ctx.fireServer("TriggerCallout", { calloutId = "RIGHT" })
			ctx.waitFor(function() return gotRight ~= nil end, 2, 0.05, "RIGHT callout not received in Driver View")
			ctx.assertEqual(gotRight.text, "Rẽ phải!", "RIGHT text mismatch")
			ctx.assertTrue(findCalloutUiHit(dhud, "Rẽ phải!") ~= nil, "DriverHUD must display Rẽ phải! indicator")

			-- 2) Tab -> Passenger View: toggle Phone & apply counter-inertia
			ctx.assertTrue(cycleToSoloView(ctx, "Passenger"), "Tab must switch to Passenger View")
			ctx.assertTrue(phud ~= nil and phud.Enabled, "PassengerHUD must be enabled in Passenger View")
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)
			local minimap = findMinimapFrame(ctx)
			ctx.assertTrue(minimap ~= nil and isEffectivelyVisible(minimap), "Minimap must show in Passenger View")

			for _ = 1, 10 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0.7 })
				task.wait(0.05)
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.fireServer("TogglePhone", { isOpen = false })

			-- 3) Tab -> Solo Combined & complete delivery
			ctx.assertTrue(cycleToSoloView(ctx, "Combined"), "Tab must cycle back to Solo Combined")
			ctx.assertTrue(dhud.Enabled and phud.Enabled, "Both DriverHUD and PassengerHUD must be active in Solo Combined")

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and deliveryRes ~= nil
			end, 5, 0.05, "Delivery failed in Solo Combined")

			ctx.assertRange(deliveryRes.stars, 1, 5, "DeliveryResult.stars valid")
			ctx.waitFor(function() return findDeliveryResultModal(ctx) ~= nil end, 3, 0.05, "DeliveryResult modal must render")
		end,
	},
}

return {
	tier = "Tier4",
	tests = tests,
}
