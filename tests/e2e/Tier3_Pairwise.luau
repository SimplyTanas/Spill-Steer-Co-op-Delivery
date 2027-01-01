--[[
	Tier3_Pairwise.luau — Opaque-Box Cross-Feature Pairwise E2E Suite ("Spill & Steer: Co-op Delivery")
	Pure Luau module (no script.Parent, no external require, no internal module coupling).
	Covers all 45/45 (C(10,2)) unordered pairs across GF1..GF10 via 27 tests (T3-01 .. T3-27).

	Explicit 45/45 Pairwise Coverage Map:
	- GF1+GF2: T3-09            - GF2+GF7: T3-02, T3-04     - GF4+GF8: T3-27
	- GF1+GF3: T3-10            - GF2+GF8: T3-14            - GF4+GF9: T3-01
	- GF1+GF4: T3-11            - GF2+GF9: T3-15            - GF4+GF10: T3-23
	- GF1+GF5: T3-07            - GF2+GF10: T3-16           - GF5+GF6: T3-03
	- GF1+GF6: T3-06            - GF3+GF4: T3-17            - GF5+GF7: T3-24
	- GF1+GF7: T3-08            - GF3+GF5: T3-18            - GF5+GF8: T3-24
	- GF1+GF8: T3-12            - GF3+GF6: T3-19            - GF5+GF9: T3-24
	- GF1+GF9: T3-13            - GF3+GF7: T3-04            - GF5+GF10: T3-24
	- GF1+GF10: T3-06, T3-08    - GF3+GF8: T3-20            - GF6+GF7: T3-25
	- GF2+GF3: T3-04            - GF3+GF9: T3-26            - GF6+GF8: T3-25
	- GF2+GF4: T3-02            - GF3+GF10: T3-21           - GF6+GF9: T3-25
	- GF2+GF5: T3-03            - GF4+GF5: T3-22            - GF6+GF10: T3-06, T3-23
	- GF2+GF6: T3-03            - GF4+GF6: T3-23            - GF7+GF8: T3-05, T3-24, T3-25
	- GF7+GF9: T3-01, T3-24, T3-25
	- GF7+GF10: T3-05, T3-08, T3-24
	- GF8+GF9: T3-24, T3-25
	- GF8+GF10: T3-05, T3-24
	- GF9+GF10: T3-24
]]

local PAIR_COVERAGE = {
	["GF1+GF2"] = { "T3-09" },
	["GF1+GF3"] = { "T3-10" },
	["GF1+GF4"] = { "T3-11" },
	["GF1+GF5"] = { "T3-07" },
	["GF1+GF6"] = { "T3-06" },
	["GF1+GF7"] = { "T3-08" },
	["GF1+GF8"] = { "T3-12" },
	["GF1+GF9"] = { "T3-13" },
	["GF1+GF10"] = { "T3-06", "T3-08" },
	["GF2+GF3"] = { "T3-04" },
	["GF2+GF4"] = { "T3-02" },
	["GF2+GF5"] = { "T3-03" },
	["GF2+GF6"] = { "T3-03" },
	["GF2+GF7"] = { "T3-02", "T3-04" },
	["GF2+GF8"] = { "T3-14" },
	["GF2+GF9"] = { "T3-15" },
	["GF2+GF10"] = { "T3-16" },
	["GF3+GF4"] = { "T3-17" },
	["GF3+GF5"] = { "T3-18" },
	["GF3+GF6"] = { "T3-19" },
	["GF3+GF7"] = { "T3-04" },
	["GF3+GF8"] = { "T3-20" },
	["GF3+GF9"] = { "T3-26" },
	["GF3+GF10"] = { "T3-21" },
	["GF4+GF5"] = { "T3-22" },
	["GF4+GF6"] = { "T3-23" },
	["GF4+GF7"] = { "T3-01", "T3-02" },
	["GF4+GF8"] = { "T3-27" },
	["GF4+GF9"] = { "T3-01" },
	["GF4+GF10"] = { "T3-23" },
	["GF5+GF6"] = { "T3-03" },
	["GF5+GF7"] = { "T3-24" },
	["GF5+GF8"] = { "T3-24" },
	["GF5+GF9"] = { "T3-24" },
	["GF5+GF10"] = { "T3-24" },
	["GF6+GF7"] = { "T3-25" },
	["GF6+GF8"] = { "T3-25" },
	["GF6+GF9"] = { "T3-25" },
	["GF6+GF10"] = { "T3-06", "T3-23" },
	["GF7+GF8"] = { "T3-05", "T3-24", "T3-25" },
	["GF7+GF9"] = { "T3-01", "T3-24", "T3-25" },
	["GF7+GF10"] = { "T3-05", "T3-08", "T3-24" },
	["GF8+GF9"] = { "T3-24", "T3-25" },
	["GF8+GF10"] = { "T3-05", "T3-24" },
	["GF9+GF10"] = { "T3-24" },
}

local CALLOUT_TEXT = {
	LEFT = "Rẽ trái!",
	RIGHT = "Rẽ phải!",
	SLOW = "Đi chậm lại!",
	SPILL = "Sắp đổ rồi!",
}

local VALID_DISTURBANCE_REASONS = {
	None = true,
	HardBrake = true,
	SharpTurn = true,
	SpeedBump = true,
	Collision = true,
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
	local nameLower = string.lower(inst.Name or "")
	local textLower = ""
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		textLower = string.lower(inst.Text or "")
	end
	return nameLower, textLower
end

local function getDriverHud(ctx)
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	local direct = pg:FindFirstChild("DriverHUD")
	if direct then
		return direct
	end
	return ctx.findGuiByPattern(pg, { "driverhud", "driver", "tai xe" })
end

local function getPassengerHud(ctx)
	local pg = ctx.getPlayerGui()
	if not pg then
		return nil
	end
	local direct = pg:FindFirstChild("PassengerHUD")
	if direct then
		return direct
	end
	return ctx.findGuiByPattern(pg, { "passengerhud", "passenger", "hanh khach" })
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
				table.insert(hits, desc:GetFullName() .. " (ViewportFrame)")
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
			if (string.find(n, "callout", 1, true) or string.find(n, "arrow", 1, true)) and (desc:IsA("TextLabel") or desc:IsA("ImageLabel") or desc:IsA("Frame")) then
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

local function findBalanceGaugeUi(passengerHud)
	if not passengerHud then
		return nil
	end
	for _, desc in ipairs(passengerHud:GetDescendants()) do
		if desc:IsA("GuiObject") then
			local n = string.lower(desc.Name or "")
			if string.find(n, "tilt", 1, true) or string.find(n, "needle", 1, true) or string.find(n, "indicator", 1, true) or string.find(n, "balance", 1, true) or string.find(n, "gauge", 1, true) then
				if desc:IsA("Frame") or desc:IsA("ImageLabel") or desc:IsA("TextLabel") then
					return desc
				end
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
	end, 4, 0.05, "Timed out waiting for OrderPhase == Idle after reset")
	ctx.waitFor(function()
		local tilt = ctx.getBikeAttr("TrayTilt")
		return typeof(tilt) == "number" and math.abs(tilt) < 0.15
	end, 3, 0.05, "Timed out waiting for TrayTilt to settle near 0")
	if acceptOrder then
		ctx.fireServer("OrderAction", { action = "AcceptOrder" })
		ctx.waitFor(function()
			return ctx.getGameAttr("OrderPhase") == "InTransit"
		end, 4, 0.05, "Timed out waiting for OrderPhase == InTransit after AcceptOrder")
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
	local ok, err = pcall(function()
		local vim = game:GetService("VirtualInputManager")
		vim:SendKeyEvent(true, Enum.KeyCode.Tab, false, game)
		task.wait(0.05)
		vim:SendKeyEvent(false, Enum.KeyCode.Tab, false, game)
	end)
	return ok, err
end

local function cycleToSoloView(ctx, targetView)
	if detectSoloViewState(ctx) == targetView then
		return true
	end
	for _ = 1, 4 do
		local ok = pressTabViaVim()
		if not ok then
			return false
		end
		ctx.sleep(0.2)
		if detectSoloViewState(ctx) == targetView then
			return true
		end
	end
	return detectSoloViewState(ctx) == targetView
end

local function sampleBikeDuringBridge(ctx, bridgeCmd, bridgePayload, sampleDuration)
	local peakTilt = 0
	local peakSignedTilt = 0
	local minIntegrity = ctx.getBikeAttr("PhoIntegrity") or 100
	local reasons = {}
	local done = false

	task.spawn(function()
		ctx.serverBridge(bridgeCmd, bridgePayload)
		done = true
	end)

	local deadline = os.clock() + (sampleDuration or 3.0)
	while not done and os.clock() < deadline do
		local tilt = ctx.getBikeAttr("TrayTilt") or 0
		if math.abs(tilt) > peakTilt then
			peakTilt = math.abs(tilt)
			peakSignedTilt = tilt
		end
		local integ = ctx.getBikeAttr("PhoIntegrity")
		if typeof(integ) == "number" and integ < minIntegrity then
			minIntegrity = integ
		end
		local reason = ctx.getBikeAttr("LastDisturbanceReason")
		if typeof(reason) == "string" and reason ~= "None" then
			reasons[reason] = true
		end
		task.wait(0.05)
	end
	-- Final settle sample
	local finalTilt = ctx.getBikeAttr("TrayTilt") or 0
	if math.abs(finalTilt) > peakTilt then
		peakTilt = math.abs(finalTilt)
		peakSignedTilt = finalTilt
	end
	local finalInteg = ctx.getBikeAttr("PhoIntegrity")
	if typeof(finalInteg) == "number" and finalInteg < minIntegrity then
		minIntegrity = finalInteg
	end
	local finalReason = ctx.getBikeAttr("LastDisturbanceReason")
	if typeof(finalReason) == "string" and finalReason ~= "None" then
		reasons[finalReason] = true
	end

	return {
		peakTilt = peakTilt,
		peakSignedTilt = peakSignedTilt,
		minIntegrity = minIntegrity,
		loss = 100 - minIntegrity,
		reasons = reasons,
		lastReason = finalReason,
	}
end

local function hasAudioChain(root)
	if not root then
		return false
	end
	local hasPlayer = false
	local hasWire = false
	local hasOutputOrEmitter = false
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("AudioPlayer") then
			hasPlayer = true
		elseif d:IsA("Wire") then
			hasWire = true
		elseif d:IsA("AudioDeviceOutput") or d:IsA("AudioEmitter") then
			hasOutputOrEmitter = true
		end
	end
	return hasPlayer and hasWire and hasOutputOrEmitter
end

-- ============================================================================
-- 27 Pairwise Tests (T3-01 .. T3-27)
-- ============================================================================

local tests = {
	-- ------------------------------------------------------------------------
	-- Critical High-Risk Pairwise Tests (T3-01 .. T3-08)
	-- ------------------------------------------------------------------------
	{
		id = "T3-01",
		tier = "Tier3",
		name = "Phone/Minimap Drain Penalty Over Physical SpeedBump",
		features = { "GF4", "GF7", "GF9" },
		pairs = { "GF4+GF7", "GF4+GF9", "GF7+GF9" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)

			-- Pass A: Phone closed across SpeedBump[1]
			resetClientStateToPickup(ctx, true)
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == false
			end, 2, 0.05, "PhoneOpen should be false in Pass A")

			local resClosed = sampleBikeDuringBridge(ctx, "CrossSpeedBump", { index = 1, speed = 30 }, 4.5)

			-- Pass B: Phone open across SpeedBump[1]
			resetClientStateToPickup(ctx, true)
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function()
				return ctx.getBikeAttr("PhoneOpen") == true
			end, 2, 0.05, "PhoneOpen should be true in Pass B")

			local minimap = findMinimapFrame(ctx)
			ctx.assertTrue(minimap ~= nil and isEffectivelyVisible(minimap), "Minimap frame must be visible when PhoneOpen == true")
			local hasCourseUi = ctx.findGuiByPattern(minimap, { "road", "segment", "bump", "pickup", "dropoff", "bike" })
			ctx.assertTrue(hasCourseUi ~= nil, "Phone Minimap must render TestCourse / marker graphics")

			local resOpen = sampleBikeDuringBridge(ctx, "CrossSpeedBump", { index = 1, speed = 30 }, 4.5)

			ctx.assertTrue(
				resClosed.reasons["SpeedBump"] or resOpen.reasons["SpeedBump"] or resOpen.lastReason == "SpeedBump" or resClosed.lastReason == "SpeedBump",
				"Crossing SpeedBump[1] at 30 studs/s must record LastDisturbanceReason == 'SpeedBump'"
			)
			ctx.assertTrue(
				(resOpen.peakTilt > resClosed.peakTilt + 0.01) or (resOpen.loss > resClosed.loss + 0.05),
				string.format(
					"PhoneOpen must measurably worsen SpeedBump tilt/spill (closed peak=%.3f loss=%.2f, open peak=%.3f loss=%.2f)",
					resClosed.peakTilt, resClosed.loss, resOpen.peakTilt, resOpen.loss
				)
			)
		end,
	},

	{
		id = "T3-02",
		tier = "Tier3",
		name = "Driver Sharp Turn + Phone Open Penalty + Driver No-Minimap Isolation",
		features = { "GF2", "GF4", "GF7" },
		pairs = { "GF2+GF4", "GF2+GF7", "GF4+GF7" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)

			-- Pass A: Phone closed, sharp turn at 35 studs/s
			resetClientStateToPickup(ctx, true)
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == false end, 2, 0.05)

			local resClosed = sampleBikeDuringBridge(ctx, "DriveVelocity", { forwardSpeed = 35, yawRate = 2.0, durationSec = 1.2 }, 3.0)

			-- Pass B: Phone open, sharp turn at 35 studs/s + DriverHUD isolation audit
			resetClientStateToPickup(ctx, true)
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			local dhud = getDriverHud(ctx)
			ctx.assertTrue(dhud ~= nil, "DriverHUD must exist")
			local leakedMaps = findVisibleMinimapElements(dhud)
			local leakedMarkers = findVisibleCustomerMarkerElements(dhud)
			ctx.assertEqual(#leakedMaps, 0, "DriverHUD must have zero minimap elements even when PhoneOpen == true")
			ctx.assertEqual(#leakedMarkers, 0, "DriverHUD must have zero customer marker elements even when PhoneOpen == true")

			local resOpen = sampleBikeDuringBridge(ctx, "DriveVelocity", { forwardSpeed = 35, yawRate = 2.0, durationSec = 1.2 }, 3.0)

			ctx.assertTrue(
				resClosed.reasons["SharpTurn"] or resOpen.reasons["SharpTurn"],
				"High-speed sharp turn must trigger LastDisturbanceReason == 'SharpTurn'"
			)
			ctx.assertTrue(
				(resOpen.peakTilt > resClosed.peakTilt + 0.01) or (resOpen.loss > resClosed.loss + 0.05),
				string.format(
					"PhoneOpen must increase turn instability (closed peak=%.3f loss=%.2f, open peak=%.3f loss=%.2f)",
					resClosed.peakTilt, resClosed.loss, resOpen.peakTilt, resOpen.loss
				)
			)
		end,
	},

	{
		id = "T3-03",
		tier = "Tier3",
		name = "Solo Driver View Isolation + All 4 Vietnamese Quick Callouts & Audio",
		features = { "GF2", "GF5", "GF6" },
		pairs = { "GF2+GF5", "GF2+GF6", "GF5+GF6" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true in Play Solo")

			local switched = cycleToSoloView(ctx, "Driver")
			ctx.assertTrue(switched, "Tab must cycle Solo view to Driver View")
			ctx.onCleanup(function()
				cycleToSoloView(ctx, "Combined")
			end)

			local dhud = getDriverHud(ctx)
			local phud = getPassengerHud(ctx)
			ctx.assertTrue(dhud ~= nil and dhud.Enabled, "DriverHUD must remain enabled in Driver View")
			if phud and phud:IsA("ScreenGui") then
				ctx.assertFalse(phud.Enabled, "PassengerHUD must be hidden in Driver View")
			end
			ctx.assertEqual(#findVisibleMinimapElements(ctx.getPlayerGui()), 0, "Zero minimap UI visible in Driver View")

			local received = {}
			local conn = ctx.listenRemote("CalloutBroadcast", function(payload)
				if typeof(payload) == "table" and payload.calloutId then
					received[payload.calloutId] = payload
				end
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			local order = { "LEFT", "RIGHT", "SLOW", "SPILL" }
			for _, id in ipairs(order) do
				ctx.fireServer("TriggerCallout", { calloutId = id })
				ctx.waitFor(function()
					return received[id] ~= nil
				end, 2.0, 0.05, "CalloutBroadcast not received for " .. id)

				ctx.assertEqual(received[id].text, CALLOUT_TEXT[id], "Callout text mismatch for " .. id)
				local bannerHit = findCalloutUiHit(dhud, CALLOUT_TEXT[id])
				ctx.assertTrue(bannerHit ~= nil, "DriverHUD must display callout banner/arrow for " .. CALLOUT_TEXT[id])
				ctx.sleep(0.65)
			end

			local soundSvc = game:GetService("SoundService")
			local hasClientAudio = hasAudioChain(soundSvc) or hasAudioChain(ctx.getPlayerGui()) or hasAudioChain(ctx.getLocalPlayer())
			ctx.assertTrue(hasClientAudio, "Modern Audio API chain (AudioPlayer -> Wire -> AudioDeviceOutput/Emitter) must exist for callouts")
		end,
	},

	{
		id = "T3-04",
		tier = "Tier3",
		name = "Driver Hard Brake Spill vs Passenger Counter-Inertia Stabilization",
		features = { "GF2", "GF3", "GF7" },
		pairs = { "GF2+GF3", "GF2+GF7", "GF3+GF7" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)

			-- Pass A: Accelerate >= 40 studs/s then hard brake with zero counter-inertia
			resetClientStateToPickup(ctx, true)
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 42, yawRate = 0, durationSec = 1.0 })
			local resA = sampleBikeDuringBridge(ctx, "DriveVelocity", { forwardSpeed = -18, yawRate = 0, durationSec = 0.8 }, 2.0)

			ctx.assertTrue(
				resA.reasons["HardBrake"] == true or resA.lastReason == "HardBrake",
				"Uncompensated hard brake from >=40 studs/s must record LastDisturbanceReason == 'HardBrake'"
			)
			ctx.assertTrue(resA.peakTilt >= 0.25, string.format("Hard brake must spike |TrayTilt| (got %.3f)", resA.peakTilt))

			local counterSign = (resA.peakSignedTilt >= 0) and -1 or 1

			-- Pass B: Identical hard brake with opposing PassengerBalanceInput
			resetClientStateToPickup(ctx, true)
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 42, yawRate = 0, durationSec = 1.0 })

			local brakeDone = false
			task.spawn(function()
				ctx.serverBridge("DriveVelocity", { forwardSpeed = -18, yawRate = 0, durationSec = 0.8 })
				brakeDone = true
			end)

			local peakTiltB = 0
			local minIntegB = ctx.getBikeAttr("PhoIntegrity") or 100
			local deadline = os.clock() + 2.0
			while not brakeDone and os.clock() < deadline do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = counterSign })
				local tilt = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if tilt > peakTiltB then peakTiltB = tilt end
				local integ = ctx.getBikeAttr("PhoIntegrity") or 100
				if integ < minIntegB then minIntegB = integ end
				task.wait(0.05)
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			ctx.assertTrue(
				(peakTiltB < resA.peakTilt - 0.03) or (minIntegB > resA.minIntegrity),
				string.format(
					"Opposing PassengerBalanceInput must reduce peak tilt or preserve PhoIntegrity (A peak=%.3f integ=%.2f vs B peak=%.3f integ=%.2f)",
					resA.peakTilt, resA.minIntegrity, peakTiltB, minIntegB
				)
			)
		end,
	},

	{
		id = "T3-05",
		tier = "Tier3",
		name = "Severe Spill + Cooled Pho Yields Low 1-2 Star Delivery Rating",
		features = { "GF7", "GF8", "GF10" },
		pairs = { "GF7+GF8", "GF7+GF10", "GF8+GF10" },
		context = "Client",
		timeoutSec = 90,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local startTemp = ctx.getBikeAttr("PhoTemperature") or 100
			-- Induce heavy spills until PhoIntegrity <= 40
			local attempts = 0
			while (ctx.getBikeAttr("PhoIntegrity") or 100) > 40 and attempts < 8 do
				attempts += 1
				ctx.serverBridge("CollideObstacle", { speed = 35 })
				if (ctx.getBikeAttr("PhoIntegrity") or 100) > 40 then
					ctx.serverBridge("DriveVelocity", { forwardSpeed = 35, yawRate = 2.2, durationSec = 1.0 })
				end
				ctx.sleep(0.2)
			end
			ctx.assertTrue((ctx.getBikeAttr("PhoIntegrity") or 100) <= 40, "Failed to spill PhoIntegrity <= 40 for low-rating scenario")

			-- Wait for cooling toward <= 55°C (capped at 55s elapsed so suite remains deterministic)
			local coolStart = os.clock()
			while (ctx.getBikeAttr("PhoTemperature") or 100) > 55 and (os.clock() - coolStart) < 55 do
				ctx.sleep(0.5)
			end
			local tempBeforeDeliver = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.assertTrue(tempBeforeDeliver < startTemp, "PhoTemperature must cool during InTransit")

			local deliveryPayload = nil
			local conn = ctx.listenRemote("DeliveryResult", function(payload)
				deliveryPayload = payload
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })

			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and deliveryPayload ~= nil
			end, 5, 0.05, "DeliveryResult / OrderPhase == Delivered did not complete")

			ctx.assertTrue(deliveryPayload.integrity <= 40, "DeliveryResult.integrity must reflect heavy spill (<= 40)")
			ctx.assertTrue(deliveryPayload.elapsedSeconds > 0, "DeliveryResult.elapsedSeconds must be > 0")
			ctx.assertRange(deliveryPayload.stars, 1, 2, "Severe spill + cooled Pho must yield 1 or 2 stars")
		end,
	},

	{
		id = "T3-06",
		tier = "Tier3",
		name = "Solo Mode Full RestartRun Reset After Messy Delivery",
		features = { "GF1", "GF6", "GF10" },
		pairs = { "GF1+GF6", "GF1+GF10", "GF6+GF10" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true")

			-- Make a messy run and deliver
			ctx.serverBridge("CollideObstacle", { speed = 32 })
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered"
			end, 5, 0.05, "First delivery did not complete")

			-- Fire RestartRun
			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Idle"
			end, 5, 0.05, "OrderPhase did not reset to Idle on RestartRun")

			ctx.assertEqual(ctx.getBikeAttr("PhoIntegrity"), 100, "PhoIntegrity must reset to 100")
			ctx.assertEqual(ctx.getBikeAttr("PhoTemperature"), 100, "PhoTemperature must reset to 100")
			ctx.assertTrue(math.abs(ctx.getBikeAttr("TrayTilt") or 1) < 0.05, "TrayTilt must reset near 0")
			ctx.assertEqual(ctx.getGameAttr("ElapsedTime") or 0, 0, "ElapsedTime must reset to 0")
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must remain true after RestartRun")

			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local pickupPos = getZonePosition(ctx, "PickupZone")
			ctx.assertTrue(chassis ~= nil and chassis.CFrame.UpVector.Y >= 0.85, "DeliveryBike must be upright after RestartRun")
			if pickupPos then
				local dist = (Vector3.new(chassis.Position.X, 0, chassis.Position.Z) - Vector3.new(pickupPos.X, 0, pickupPos.Z)).Magnitude
				ctx.assertTrue(dist <= 35, string.format("DeliveryBike must reset near PickupZone (dist=%.1f)", dist))
			end

			-- Verify Solo controls still responsive
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0.8 })
			ctx.waitFor(function()
				return math.abs(ctx.getBikeAttr("TrayTilt") or 0) > 0.08
			end, 2, 0.05, "PassengerBalanceInput must remain responsive in Solo Mode after RestartRun")
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
		end,
	},

	{
		id = "T3-07",
		tier = "Tier3",
		name = "Bike Horn + Concurrent Vietnamese Quick Callouts Audio Isolation",
		features = { "GF1", "GF5" },
		pairs = { "GF1+GF5" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)

			local bike = ctx.getBike()
			local hornEmitter = bike:FindFirstChild("HornEmitter", true)
			ctx.assertTrue(hornEmitter ~= nil and hornEmitter:IsA("AudioEmitter"), "DeliveryBike must have HornEmitter (AudioEmitter)")

			local broadcasts = {}
			local conn = ctx.listenRemote("CalloutBroadcast", function(payload)
				if typeof(payload) == "table" and payload.calloutId then
					table.insert(broadcasts, payload)
				end
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			ctx.fireServer("DriverHorn", { active = true })
			ctx.sleep(0.05)
			ctx.fireServer("TriggerCallout", { calloutId = "SPILL" })
			ctx.sleep(0.65)
			ctx.fireServer("TriggerCallout", { calloutId = "LEFT" })
			ctx.sleep(0.25)
			ctx.fireServer("DriverHorn", { active = false })

			ctx.waitFor(function()
				return #broadcasts >= 2
			end, 3, 0.05, "Both CalloutBroadcasts should arrive while horn was active")

			ctx.assertEqual(broadcasts[1].text, "Sắp đổ rồi!", "First concurrent callout text mismatch")
			ctx.assertEqual(broadcasts[2].text, "Rẽ trái!", "Second concurrent callout text mismatch")
		end,
	},

	{
		id = "T3-08",
		tier = "Tier3",
		name = "ResetBikeUpright Mid-Transit Recovers Bike Without Refilling Pho or Teleporting",
		features = { "GF1", "GF7", "GF10" },
		pairs = { "GF1+GF7", "GF1+GF10", "GF7+GF10" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			-- Drive mid-course and induce spill + minor cooling
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 30, yawRate = 1.6, durationSec = 1.5 })
			ctx.serverBridge("CollideObstacle", { speed = 28 })
			ctx.sleep(2.0)

			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local dropPos = getZonePosition(ctx, "DropoffZone")
			local integBefore = ctx.getBikeAttr("PhoIntegrity") or 100
			local tempBefore = ctx.getBikeAttr("PhoTemperature") or 100
			local posBefore = chassis.Position

			if dropPos then
				ctx.assertTrue((posBefore - dropPos).Magnitude > 25, "Bike should be mid-course away from DropoffZone before flip test")
			end

			ctx.serverBridge("TiltBike", { degrees = 82 })
			ctx.sleep(0.35)
			ctx.assertTrue(chassis.CFrame.UpVector.Y < 0.65, "Bike should be tilted before ResetBikeUpright")

			ctx.fireServer("ResetBikeUpright", {})
			ctx.waitFor(function()
				return chassis.CFrame.UpVector.Y >= 0.85
			end, 2.5, 0.05, "ResetBikeUpright must restore bike upright (UpVector.Y >= 0.85)")

			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "InTransit", "OrderPhase must remain InTransit after ResetBikeUpright")
			ctx.assertTrue((ctx.getBikeAttr("PhoIntegrity") or 0) <= integBefore + 0.01, "ResetBikeUpright must NOT refill PhoIntegrity")
			ctx.assertTrue((ctx.getBikeAttr("PhoTemperature") or 0) <= tempBefore + 0.01, "ResetBikeUpright must NOT reheat PhoTemperature")
			if dropPos then
				ctx.assertTrue((chassis.Position - dropPos).Magnitude > 20, "ResetBikeUpright must NOT teleport bike to DropoffZone")
			end
		end,
	},

	-- ------------------------------------------------------------------------
	-- Remaining Pairwise Tests (T3-09 .. T3-27)
	-- ------------------------------------------------------------------------
	{
		id = "T3-09",
		tier = "Tier3",
		name = "Server DriverSeat Ownership, Driving/Steering/Braking & Unseat Cleanup",
		features = { "GF1", "GF2" },
		pairs = { "GF1+GF2" },
		context = "Server",
		timeoutSec = 30,
		run = function(ctx)
			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local driverSeat = bike:FindFirstChild("DriverSeat", true)
			ctx.assertTrue(driverSeat ~= nil and driverSeat:IsA("VehicleSeat"), "DeliveryBike.DriverSeat (VehicleSeat) required")

			local player = ctx.players:GetPlayers()[1]
			ctx.assertTrue(player ~= nil and player.Character ~= nil, "Play Solo player character required")
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			ctx.assertTrue(humanoid ~= nil, "Player Humanoid required")

			local startCF = bike:GetPivot()
			ctx.onCleanup(function()
				driverSeat.ThrottleFloat = 0
				driverSeat.SteerFloat = 0
				pcall(function() humanoid.Sit = false end)
				chassis.AssemblyLinearVelocity = Vector3.zero
				chassis.AssemblyAngularVelocity = Vector3.zero
				bike:PivotTo(startCF)
			end)

			-- Unseat first, then seat Driver
			humanoid.Sit = false
			ctx.waitFor(function() return ctx.getBikeAttr("DriverUserId") == 0 end, 2, 0.05)

			driverSeat:Sit(humanoid)
			ctx.waitFor(function()
				return driverSeat.Occupant == humanoid and ctx.getBikeAttr("DriverUserId") == player.UserId
			end, 2.5, 0.05, "DriverSeat.Occupant and DriverUserId must update when seated")

			ctx.waitFor(function()
				local ok, owner = pcall(function() return chassis:GetNetworkOwner() end)
				return ok and owner == player
			end, 2.0, 0.05, "Chassis network owner should be assigned to Driver player")

			-- Drive forward, steer, and brake/reverse
			local yaw0 = math.atan2(-chassis.CFrame.LookVector.X, -chassis.CFrame.LookVector.Z)
			driverSeat.ThrottleFloat = 1
			ctx.sleep(0.8)
			local speedFwd = math.max(ctx.getBikeAttr("CurrentSpeed") or 0, chassis.AssemblyLinearVelocity.Magnitude)
			ctx.assertTrue(speedFwd > 3, string.format("Forward throttle must move bike (speed=%.2f)", speedFwd))

			driverSeat.SteerFloat = 1
			ctx.sleep(0.7)
			local yaw1 = math.atan2(-chassis.CFrame.LookVector.X, -chassis.CFrame.LookVector.Z)
			local dYaw = math.abs(math.atan2(math.sin(yaw1 - yaw0), math.cos(yaw1 - yaw0)))
			ctx.assertTrue(dYaw >= math.rad(8), string.format("Steering must turn chassis yaw (dYaw=%.1f deg)", math.deg(dYaw)))

			driverSeat.SteerFloat = 0
			driverSeat.ThrottleFloat = -1
			ctx.sleep(0.9)
			local signedFwdAfterBrake = chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector)
			ctx.assertTrue(signedFwdAfterBrake < speedFwd, "Braking/reverse throttle must reduce forward velocity")
			driverSeat.ThrottleFloat = 0

			-- Unseat clears DriverUserId
			humanoid.Sit = false
			ctx.waitFor(function() return ctx.getBikeAttr("DriverUserId") == 0 end, 2.5, 0.05, "Unseating must clear DriverUserId to 0")
		end,
	},

	{
		id = "T3-10",
		tier = "Tier3",
		name = "Moving Bike Stability With Bidirectional Passenger Counter-Inertia & HUD Gauge",
		features = { "GF1", "GF3" },
		pairs = { "GF1+GF3" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local bike = ctx.getBike()
			local passengerSeat = bike:FindFirstChild("PassengerSeat", true)
			ctx.assertTrue(passengerSeat ~= nil and passengerSeat:IsA("Seat"), "DeliveryBike.PassengerSeat (Seat) required")
			local chassis = getChassis(bike)

			local phud = getPassengerHud(ctx)
			local gauge = findBalanceGaugeUi(phud)
			local initPos = gauge and gauge.Position or nil
			local initRot = gauge and gauge.Rotation or nil

			local driving = true
			task.spawn(function()
				ctx.serverBridge("DriveVelocity", { forwardSpeed = 20, yawRate = 0, durationSec = 1.6 })
				driving = false
			end)

			for _ = 1, 12 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0.85 })
				task.wait(0.05)
			end
			local tiltPos = ctx.getBikeAttr("TrayTilt") or 0
			local gaugeMovedPos = gauge and (gauge.Position ~= initPos or gauge.Rotation ~= initRot)

			for _ = 1, 14 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = -0.85 })
				task.wait(0.05)
			end
			local tiltNeg = ctx.getBikeAttr("TrayTilt") or 0
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			ctx.waitFor(function() return not driving end, 3, 0.05)

			ctx.assertTrue(math.abs(tiltPos - tiltNeg) > 0.15, string.format("TrayTilt must respond bidirectionally while moving (pos=%.3f, neg=%.3f)", tiltPos, tiltNeg))
			ctx.assertTrue((passengerSeat.Position - chassis.Position).Magnitude < 12, "PassengerSeat must remain rigidly attached to DeliveryBike while moving")
			if gauge then
				ctx.assertTrue(gaugeMovedPos or gauge.Position ~= initPos or gauge.Rotation ~= initRot, "PassengerHUD balance gauge must reflect TrayTilt")
			end
		end,
	},

	{
		id = "T3-11",
		tier = "Tier3",
		name = "Phone Minimap Live Bike Position & Heading Tracking During Driving",
		features = { "GF1", "GF4" },
		pairs = { "GF1+GF4" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)

			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			local minimap = findMinimapFrame(ctx)
			ctx.assertTrue(minimap ~= nil and isEffectivelyVisible(minimap), "Minimap must be visible")

			local bikeMarker = ctx.findGuiByPattern(minimap, { "bike", "player", "arrow", "heading", "xe" })
			ctx.assertTrue(bikeMarker ~= nil and bikeMarker:IsA("GuiObject"), "Minimap must contain a bike position/heading marker")

			local pos1 = bikeMarker.AbsolutePosition
			local rot1 = bikeMarker.Rotation

			ctx.serverBridge("DriveVelocity", { forwardSpeed = 30, yawRate = 1.6, durationSec = 1.5 })
			ctx.sleep(0.25)

			local pos2 = bikeMarker.AbsolutePosition
			local rot2 = bikeMarker.Rotation

			ctx.assertTrue(
				(pos2 - pos1).Magnitude > 1.0 or math.abs(rot2 - rot1) > 5.0,
				string.format("Minimap bike marker must update position/heading when driving (dPos=%.2f, dRot=%.2f)", (pos2 - pos1).Magnitude, math.abs(rot2 - rot1))
			)
		end,
	},

	{
		id = "T3-12",
		tier = "Tier3",
		name = "Pho Cooling Continues Monotonically Both Parked and Driving",
		features = { "GF1", "GF8" },
		pairs = { "GF1+GF8" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			-- Phase 1: Parked
			local t0 = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.sleep(4.0)
			local t1 = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.assertTrue(t1 < t0, string.format("PhoTemperature must cool while parked in InTransit (t0=%.2f -> t1=%.2f)", t0, t1))

			-- Phase 2: Moving
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 24, yawRate = 0, durationSec = 4.0 })
			local t2 = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.assertTrue(t2 < t1, string.format("PhoTemperature must continue cooling while driving (t1=%.2f -> t2=%.2f)", t1, t2))
			ctx.assertRange(t2, 40, 100, "PhoTemperature must remain within [40, 100]")
		end,
	},

	{
		id = "T3-13",
		tier = "Tier3",
		name = "Server Bike Traverses Multiple Physical SpeedBumps and Alley Turn Without Flipping",
		features = { "GF1", "GF9" },
		pairs = { "GF1+GF9" },
		context = "Server",
		timeoutSec = 35,
		run = function(ctx)
			local bike = ctx.getBike()
			local chassis = getChassis(bike)
			local course = ctx.getTestCourse()
			local bumpsFolder = course:FindFirstChild("SpeedBumps")
			ctx.assertTrue(bumpsFolder ~= nil, "TestCourse.SpeedBumps required")
			local bumps = bumpsFolder:GetChildren()
			ctx.assertTrue(#bumps >= 2, "At least 2 SpeedBumps required for T3-13")

			local startCF = bike:GetPivot()
			ctx.onCleanup(function()
				chassis.AssemblyLinearVelocity = Vector3.zero
				chassis.AssemblyAngularVelocity = Vector3.zero
				bike:PivotTo(startCF)
			end)

			for i = 1, math.min(2, #bumps) do
				local bump = bumps[i]
				local bumpPos = bump:IsA("BasePart") and bump.Position or bump:GetPivot().Position
				local roadDir = bump:IsA("BasePart") and bump.CFrame.LookVector or bump:GetPivot().LookVector
				roadDir = Vector3.new(roadDir.X, 0, roadDir.Z).Unit
				local approachPos = bumpPos - roadDir * 16 + Vector3.new(0, 2, 0)
				chassis.AssemblyLinearVelocity = Vector3.zero
				chassis.AssemblyAngularVelocity = Vector3.zero
				bike:PivotTo(CFrame.lookAt(approachPos, bumpPos + Vector3.new(0, 2, 0)))

				for _ = 1, 28 do
					local dir = Vector3.new(chassis.CFrame.LookVector.X, 0, chassis.CFrame.LookVector.Z).Unit
					chassis.AssemblyLinearVelocity = Vector3.new(dir.X * 22, chassis.AssemblyLinearVelocity.Y, dir.Z * 22)
					task.wait(0.05)
					ctx.assertTrue(chassis.CFrame.UpVector.Y > 0.65, "Bike flipped while crossing SpeedBump #" .. tostring(i))
				end
				ctx.assertTrue(chassis.AssemblyLinearVelocity.Magnitude > 5, "Bike snagged on SpeedBump #" .. tostring(i))
			end
		end,
	},

	{
		id = "T3-14",
		tier = "Tier3",
		name = "Faster Driving Speed Preserves Higher PhoTemperature Over Fixed Time/Distance",
		features = { "GF2", "GF8" },
		pairs = { "GF2+GF8" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)

			-- Slow run covering ~120 studs at ~15 studs/s (8s)
			resetClientStateToPickup(ctx, true)
			local tStartSlow = os.clock()
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 15, yawRate = 0, durationSec = 7.5 })
			local elapsedSlow = ctx.getGameAttr("ElapsedTime") or (os.clock() - tStartSlow)
			local tempSlow = ctx.getBikeAttr("PhoTemperature") or 100

			-- Fast run covering ~120 studs at ~40 studs/s (3s)
			resetClientStateToPickup(ctx, true)
			local tStartFast = os.clock()
			ctx.serverBridge("DriveVelocity", { forwardSpeed = 40, yawRate = 0, durationSec = 3.0 })
			local elapsedFast = ctx.getGameAttr("ElapsedTime") or (os.clock() - tStartFast)
			local tempFast = ctx.getBikeAttr("PhoTemperature") or 100

			ctx.assertTrue(elapsedFast < elapsedSlow, string.format("Fast run elapsed (%.2fs) must be < slow run (%.2fs)", elapsedFast, elapsedSlow))
			ctx.assertTrue(tempFast > tempSlow, string.format("Fast run PhoTemperature (%.2fC) must be > slow run (%.2fC)", tempFast, tempSlow))
		end,
	},

	{
		id = "T3-15",
		tier = "Tier3",
		name = "Driver View No-Map Isolation Across Obstacle Collision & DropoffZone Arrival",
		features = { "GF2", "GF9" },
		pairs = { "GF2+GF9" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local dhud = getDriverHud(ctx)
			ctx.assertTrue(dhud ~= nil, "DriverHUD required")
			ctx.assertEqual(#findVisibleMinimapElements(dhud), 0, "DriverHUD must have zero minimap elements at start")
			ctx.assertEqual(#findVisibleCustomerMarkerElements(dhud), 0, "DriverHUD must have zero customer marker elements at start")

			local resHit = sampleBikeDuringBridge(ctx, "CollideObstacle", { speed = 28 }, 3.0)
			ctx.assertTrue(
				resHit.reasons["Collision"] == true or resHit.lastReason == "Collision",
				"Hitting TestCourse.Obstacles at 28 studs/s must record LastDisturbanceReason == 'Collision'"
			)

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)

			ctx.assertEqual(#findVisibleMinimapElements(dhud), 0, "DriverHUD must still have zero minimap at DropoffZone")
			ctx.assertEqual(#findVisibleCustomerMarkerElements(dhud), 0, "DriverHUD must still have zero customer markers at DropoffZone")
		end,
	},

	{
		id = "T3-16",
		tier = "Tier3",
		name = "Driving State Lifecycle Transition Idle -> InTransit -> Delivered",
		features = { "GF2", "GF10" },
		pairs = { "GF2+GF10" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, false)

			ctx.assertEqual(ctx.getGameAttr("OrderPhase"), "Idle", "Initial OrderPhase must be Idle")

			local resultReceived = nil
			local conn = ctx.listenRemote("DeliveryResult", function(payload)
				resultReceived = payload
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			ctx.fireServer("OrderAction", { action = "AcceptOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "InTransit" end, 3, 0.05, "AcceptOrder must enter InTransit")

			ctx.serverBridge("DriveVelocity", { forwardSpeed = 24, yawRate = 0, durationSec = 1.5 })
			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)

			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function()
				return ctx.getGameAttr("OrderPhase") == "Delivered" and resultReceived ~= nil
			end, 4, 0.05, "DeliverOrder at DropoffZone must transition to Delivered and fire DeliveryResult")

			ctx.assertRange(resultReceived.stars, 1, 5, "DeliveryResult.stars must be in [1, 5]")
		end,
	},

	{
		id = "T3-17",
		tier = "Tier3",
		name = "Passenger Counter-Inertia Recovery Degraded When Phone/Minimap Is Open",
		features = { "GF3", "GF4" },
		pairs = { "GF3+GF4" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)

			local function runRecoveryPass(phoneOpen)
				resetClientStateToPickup(ctx, true)
				ctx.fireServer("TogglePhone", { isOpen = phoneOpen })
				ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == phoneOpen end, 2, 0.05)

				local turnRes = sampleBikeDuringBridge(ctx, "DriveVelocity", { forwardSpeed = 30, yawRate = 1.7, durationSec = 0.9 }, 2.5)
				local startTilt = ctx.getBikeAttr("TrayTilt") or turnRes.peakSignedTilt
				local oppAxis = (startTilt >= 0) and -1 or 1

				for _ = 1, 16 do
					ctx.fireServer("PassengerBalanceInput", { inputAxis = oppAxis })
					task.wait(0.05)
				end
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
				local endTiltAbs = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				return turnRes.peakTilt, endTiltAbs, (ctx.getBikeAttr("PhoIntegrity") or 100)
			end

			local peakClosed, endClosed, integClosed = runRecoveryPass(false)
			local peakOpen, endOpen, integOpen = runRecoveryPass(true)

			ctx.assertTrue(
				(peakOpen > peakClosed) or (endOpen > endClosed) or (integOpen < integClosed),
				string.format(
					"PhoneOpen must degrade stability/recovery (closed peak=%.3f end=%.3f integ=%.1f vs open peak=%.3f end=%.3f integ=%.1f)",
					peakClosed, endClosed, integClosed, peakOpen, endOpen, integOpen
				)
			)
		end,
	},

	{
		id = "T3-18",
		tier = "Tier3",
		name = "Simultaneous Passenger Counter-Inertia Stream + Quick Callout Fire",
		features = { "GF3", "GF5" },
		pairs = { "GF3+GF5" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local spillPayload = nil
			local conn = ctx.listenRemote("CalloutBroadcast", function(payload)
				if typeof(payload) == "table" and payload.calloutId == "SPILL" then
					spillPayload = payload
				end
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			for i = 1, 20 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0.75 })
				if i == 8 then
					ctx.fireServer("TriggerCallout", { calloutId = "SPILL" })
				end
				task.wait(0.05)
			end
			local tiltDuringStream = ctx.getBikeAttr("TrayTilt") or 0
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			ctx.waitFor(function() return spillPayload ~= nil end, 2, 0.05, "SPILL CalloutBroadcast must arrive mid-balance stream")
			ctx.assertEqual(spillPayload.text, "Sắp đổ rồi!", "Callout text mismatch")
			ctx.assertTrue(math.abs(tiltDuringStream) > 0.08, string.format("TrayTilt must continue responding during callout (tilt=%.3f)", tiltDuringStream))
		end,
	},

	{
		id = "T3-19",
		tier = "Tier3",
		name = "Solo Combined Simultaneous Driving & Counter-Inertia Balance Input",
		features = { "GF3", "GF6" },
		pairs = { "GF3+GF6" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true")

			local phud = getPassengerHud(ctx)
			ctx.assertTrue(phud ~= nil and phud.Enabled, "PassengerHUD must be enabled in Solo Combined")
			local sliderOrGauge = ctx.findGuiByPattern(phud, { "slider", "balance", "tilt", "gauge" })
			ctx.assertTrue(sliderOrGauge ~= nil, "PassengerHUD must expose balance slider/gauge in Solo Mode")

			local driving = true
			task.spawn(function()
				ctx.serverBridge("DriveVelocity", { forwardSpeed = 22, yawRate = 0, durationSec = 1.2 })
				driving = false
			end)

			local maxTilt = 0
			local maxSpeed = 0
			for _ = 1, 20 do
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0.8 })
				local tilt = math.abs(ctx.getBikeAttr("TrayTilt") or 0)
				if tilt > maxTilt then maxTilt = tilt end
				local spd = ctx.getBikeAttr("CurrentSpeed") or 0
				if spd > maxSpeed then maxSpeed = spd end
				task.wait(0.05)
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
			ctx.waitFor(function() return not driving end, 3, 0.05)

			ctx.assertTrue(maxSpeed > 8, string.format("Bike must drive in Solo Mode during balance input (maxSpeed=%.2f)", maxSpeed))
			ctx.assertTrue(maxTilt > 0.08, string.format("TrayTilt must respond in Solo Mode while driving (maxTilt=%.3f)", maxTilt))
		end,
	},

	{
		id = "T3-20",
		tier = "Tier3",
		name = "Preventing Spill With Active Counter-Inertia Still Allows Monotonic Cooling",
		features = { "GF3", "GF8" },
		pairs = { "GF3+GF8" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local tempStart = ctx.getBikeAttr("PhoTemperature") or 100
			for i = 1, 80 do -- 4.0s
				local tilt = ctx.getBikeAttr("TrayTilt") or 0
				local axis = 0
				if math.abs(tilt) > 0.05 then
					axis = (tilt > 0) and -0.5 or 0.5
				else
					axis = (i % 2 == 0) and 0.1 or -0.1
				end
				ctx.fireServer("PassengerBalanceInput", { inputAxis = axis })
				task.wait(0.05)
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			local integEnd = ctx.getBikeAttr("PhoIntegrity") or 0
			local tempEnd = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.assertTrue(integEnd >= 95, string.format("Balanced tray must prevent spill (PhoIntegrity=%.2f)", integEnd))
			ctx.assertTrue(tempEnd < tempStart, string.format("PhoTemperature must still cool monotonically (%.2f -> %.2f)", tempStart, tempEnd))
		end,
	},

	{
		id = "T3-21",
		tier = "Tier3",
		name = "Active Counter-Inertia Throughout Route Improves Delivered Integrity & Rating",
		features = { "GF3", "GF10" },
		pairs = { "GF3+GF10" },
		context = "Client",
		timeoutSec = 45,
		run = function(ctx)
			registerClientCleanup(ctx)

			local latestResult = nil
			local conn = ctx.listenRemote("DeliveryResult", function(payload)
				latestResult = payload
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			local function runRoute(useCounter)
				latestResult = nil
				resetClientStateToPickup(ctx, true)

				local bumpDone = false
				task.spawn(function()
					ctx.serverBridge("CrossSpeedBump", { index = 1, speed = 32 })
					ctx.serverBridge("DriveVelocity", { forwardSpeed = 32, yawRate = 1.9, durationSec = 1.2 })
					bumpDone = true
				end)

				local deadline = os.clock() + 6.0
				while not bumpDone and os.clock() < deadline do
					if useCounter then
						local tilt = ctx.getBikeAttr("TrayTilt") or 0
						local axis = (tilt > 0.02) and -1 or ((tilt < -0.02) and 1 or 0)
						ctx.fireServer("PassengerBalanceInput", { inputAxis = axis })
					else
						ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })
					end
					task.wait(0.05)
				end
				ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

				ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
				ctx.sleep(0.2)
				ctx.fireServer("OrderAction", { action = "DeliverOrder" })

				ctx.waitFor(function() return latestResult ~= nil end, 5, 0.05, "DeliveryResult did not fire")
				return latestResult
			end

			local resA = runRoute(false)
			local resB = runRoute(true)

			ctx.assertTrue(
				resB.integrity >= resA.integrity and resB.totalScore >= resA.totalScore and resB.stars >= resA.stars,
				string.format(
					"Counter-inertia route must yield >= integrity/score (NoCounter: integ=%.1f score=%.1f stars=%d vs Counter: integ=%.1f score=%.1f stars=%d)",
					resA.integrity, resA.totalScore, resA.stars, resB.integrity, resB.totalScore, resB.stars
				)
			)
		end,
	},

	{
		id = "T3-22",
		tier = "Tier3",
		name = "Phone/Minimap Open Does Not Block LEFT/RIGHT Quick Callouts",
		features = { "GF4", "GF5" },
		pairs = { "GF4+GF5" },
		context = "Client",
		timeoutSec = 25,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			local minimap = findMinimapFrame(ctx)
			ctx.assertTrue(minimap ~= nil and isEffectivelyVisible(minimap), "Minimap must be visible")

			local gotLeft, gotRight = nil, nil
			local conn = ctx.listenRemote("CalloutBroadcast", function(payload)
				if typeof(payload) == "table" then
					if payload.calloutId == "LEFT" then gotLeft = payload end
					if payload.calloutId == "RIGHT" then gotRight = payload end
				end
			end)
			ctx.onCleanup(function()
				if conn then conn:Disconnect() end
			end)

			ctx.fireServer("TriggerCallout", { calloutId = "LEFT" })
			ctx.waitFor(function() return gotLeft ~= nil end, 2, 0.05, "LEFT callout failed while Phone open")
			ctx.sleep(0.65)
			ctx.fireServer("TriggerCallout", { calloutId = "RIGHT" })
			ctx.waitFor(function() return gotRight ~= nil end, 2, 0.05, "RIGHT callout failed while Phone open")

			ctx.assertEqual(gotLeft.text, "Rẽ trái!", "LEFT text mismatch")
			ctx.assertEqual(gotRight.text, "Rẽ phải!", "RIGHT text mismatch")
			ctx.assertEqual(ctx.getBikeAttr("PhoneOpen"), true, "PhoneOpen must remain true during callouts")
			ctx.assertTrue(isEffectivelyVisible(minimap), "Minimap must remain open during callouts")
		end,
	},

	{
		id = "T3-23",
		tier = "Tier3",
		name = "Solo View Cycling Hides Phone/Minimap in Driver View & RestartRun Closes Phone",
		features = { "GF4", "GF6", "GF10" },
		pairs = { "GF4+GF6", "GF4+GF10", "GF6+GF10" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)

			ctx.assertTrue(cycleToSoloView(ctx, "Driver"), "Tab must switch to Driver View")
			ctx.onCleanup(function()
				cycleToSoloView(ctx, "Combined")
			end)
			ctx.assertEqual(#findVisibleMinimapElements(ctx.getPlayerGui()), 0, "Driver View must hide Phone/Minimap even when PhoneOpen == true")

			ctx.assertTrue(cycleToSoloView(ctx, "Passenger"), "Tab must switch to Passenger View")
			local minimapPass = findMinimapFrame(ctx)
			ctx.assertTrue(minimapPass ~= nil and isEffectivelyVisible(minimapPass), "Passenger View must show Phone/Minimap when PhoneOpen == true")

			ctx.assertTrue(cycleToSoloView(ctx, "Combined"), "Tab must cycle back to Solo Combined")

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "Delivered" end, 4, 0.05)

			ctx.fireServer("OrderAction", { action = "RestartRun" })
			ctx.waitFor(function() return ctx.getGameAttr("OrderPhase") == "Idle" end, 4, 0.05)
			ctx.assertEqual(ctx.getBikeAttr("PhoneOpen"), false, "RestartRun must reset PhoneOpen to false")
		end,
	},

	{
		id = "T3-24",
		tier = "Tier3",
		name = "Obstacle Collision Spill + SLOW/SPILL Callouts + Cooling + Delivery",
		features = { "GF5", "GF7", "GF8", "GF9", "GF10" },
		pairs = {
			"GF5+GF7", "GF5+GF8", "GF5+GF9", "GF5+GF10",
			"GF7+GF8", "GF7+GF9", "GF7+GF10",
			"GF8+GF9", "GF8+GF10", "GF9+GF10",
		},
		context = "Client",
		timeoutSec = 40,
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

			ctx.fireServer("TriggerCallout", { calloutId = "SLOW" })
			ctx.waitFor(function() return callouts["SLOW"] ~= nil end, 2, 0.05)
			ctx.assertEqual(callouts["SLOW"].text, "Đi chậm lại!", "SLOW text mismatch")

			local hitRes = sampleBikeDuringBridge(ctx, "CollideObstacle", { speed = 32 }, 3.0)
			ctx.assertTrue(
				hitRes.reasons["Collision"] == true or hitRes.lastReason == "Collision",
				"Obstacle impact must trigger LastDisturbanceReason == 'Collision'"
			)

			ctx.sleep(0.65)
			ctx.fireServer("TriggerCallout", { calloutId = "SPILL" })
			ctx.waitFor(function() return callouts["SPILL"] ~= nil end, 2, 0.05)
			ctx.assertEqual(callouts["SPILL"].text, "Sắp đổ rồi!", "SPILL text mismatch")

			ctx.sleep(1.5)
			local tempBeforeDeliver = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.assertTrue(tempBeforeDeliver < 100, "PhoTemperature must cool monotonically")

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			ctx.sleep(0.2)
			ctx.fireServer("OrderAction", { action = "DeliverOrder" })
			ctx.waitFor(function() return deliveryRes ~= nil end, 4, 0.05, "DeliveryResult expected")

			ctx.assertRange(deliveryRes.stars, 1, 5, "DeliveryResult.stars valid")
			ctx.assertTrue(deliveryRes.elapsedSeconds > 0, "DeliveryResult.elapsedSeconds > 0")
		end,
	},

	{
		id = "T3-25",
		tier = "Tier3",
		name = "Solo Mode Course Traversal (SpeedBump + Turn -> Spill, Cooling, Dropoff Arrival)",
		features = { "GF6", "GF7", "GF8", "GF9" },
		pairs = { "GF6+GF7", "GF6+GF8", "GF6+GF9", "GF7+GF8", "GF7+GF9", "GF8+GF9" },
		context = "Client",
		timeoutSec = 40,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)
			ctx.assertEqual(ctx.getGameAttr("SoloModeActive"), true, "SoloModeActive must be true")

			local temp0 = ctx.getBikeAttr("PhoTemperature") or 100
			local bumpRes = sampleBikeDuringBridge(ctx, "CrossSpeedBump", { index = 1, speed = 30 }, 4.0)
			local turnRes = sampleBikeDuringBridge(ctx, "DriveVelocity", { forwardSpeed = 32, yawRate = 2.0, durationSec = 1.2 }, 3.0)

			local peak = math.max(bumpRes.peakTilt, turnRes.peakTilt)
			local integ = ctx.getBikeAttr("PhoIntegrity") or 100
			local temp1 = ctx.getBikeAttr("PhoTemperature") or 100

			ctx.assertTrue(peak >= 0.25, string.format("Solo traversal without counter-balance must spike |TrayTilt| (peak=%.3f)", peak))
			ctx.assertTrue(temp1 < temp0, string.format("PhoTemperature must cool during Solo traversal (%.2f -> %.2f)", temp0, temp1))
			ctx.assertTrue(integ >= 0 and integ <= 100, "PhoIntegrity must stay in [0, 100]")

			ctx.serverBridge("TeleportNearZone", { zoneName = "DropoffZone", offset = { x = 0, y = 2, z = 0 } })
			local dropPos = getZonePosition(ctx, "DropoffZone")
			local chassis = getChassis(ctx.getBike())
			if dropPos and chassis then
				ctx.assertTrue((chassis.Position - dropPos).Magnitude < 25, "Bike should reach DropoffZone cleanly")
			end
		end,
	},

	{
		id = "T3-26",
		tier = "Tier3",
		name = "Active Passenger Counter-Inertia Keeps Tray Below Spill Over Course Bump & Curve",
		features = { "GF3", "GF9" },
		pairs = { "GF3+GF9" },
		context = "Client",
		timeoutSec = 35,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			local done = false
			task.spawn(function()
				ctx.serverBridge("CrossSpeedBump", { index = 1, speed = 22 })
				ctx.serverBridge("DriveVelocity", { forwardSpeed = 20, yawRate = 0.8, durationSec = 1.2 })
				done = true
			end)

			local deadline = os.clock() + 6.0
			while not done and os.clock() < deadline do
				local tilt = ctx.getBikeAttr("TrayTilt") or 0
				local axis = 0
				if tilt > 0.03 then
					axis = -0.9
				elseif tilt < -0.03 then
					axis = 0.9
				end
				ctx.fireServer("PassengerBalanceInput", { inputAxis = axis })
				task.wait(0.05)
			end
			ctx.fireServer("PassengerBalanceInput", { inputAxis = 0 })

			local integ = ctx.getBikeAttr("PhoIntegrity") or 0
			ctx.assertTrue(integ >= 95, string.format("Active counter-inertia over bump+curve must prevent major spill (PhoIntegrity=%.2f)", integ))
		end,
	},

	{
		id = "T3-27",
		tier = "Tier3",
		name = "Pho Cooling Monotonicity Unaffected by PhoneOpen State",
		features = { "GF4", "GF8" },
		pairs = { "GF4+GF8" },
		context = "Client",
		timeoutSec = 30,
		run = function(ctx)
			registerClientCleanup(ctx)
			resetClientStateToPickup(ctx, true)

			-- PhoneOpen = false for 4s
			ctx.fireServer("TogglePhone", { isOpen = false })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == false end, 2, 0.05)
			local tA0 = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.sleep(4.0)
			local tA1 = ctx.getBikeAttr("PhoTemperature") or 100
			local dropClosed = tA0 - tA1

			-- PhoneOpen = true for 4s
			ctx.fireServer("TogglePhone", { isOpen = true })
			ctx.waitFor(function() return ctx.getBikeAttr("PhoneOpen") == true end, 2, 0.05)
			local tB0 = ctx.getBikeAttr("PhoTemperature") or 100
			ctx.sleep(4.0)
			local tB1 = ctx.getBikeAttr("PhoTemperature") or 100
			local dropOpen = tB0 - tB1

			ctx.assertTrue(dropClosed > 0, string.format("Cooling must proceed with Phone closed (drop=%.3f)", dropClosed))
			ctx.assertTrue(dropOpen > 0, string.format("Cooling must proceed with Phone open (drop=%.3f)", dropOpen))
			ctx.assertRange(tB1, 40, 100, "PhoTemperature must remain within [40, 100]")
		end,
	},
}

return {
	tier = "Tier3",
	pairCoverage = PAIR_COVERAGE,
	tests = tests,
}
