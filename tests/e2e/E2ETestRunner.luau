--!strict
-- E2ETestRunner.luau
-- Opaque-box Dual-VM (Server + Client) E2E test runner and ephemeral __E2E_ServerHelper bridge
-- Pure Luau module: ZERO script.Parent, ZERO filesystem require() coupling.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LogService = game:GetService("LogService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local BRIDGE_NAME = "__E2E_ServerHelper"

local E2ETestRunner = {}

local cachedInitialBikeCFrame: CFrame? = nil

-- ============================================================================
-- Internal Geometry & Utility Helpers (Public Workspace/Seat APIs only)
-- ============================================================================

local function getBike(): Model?
	local bike = Workspace:FindFirstChild("DeliveryBike")
	if bike and bike:IsA("Model") then
		return bike
	end
	return nil
end

local function getTestCourse(): Instance?
	return Workspace:FindFirstChild("TestCourse")
end

local function getGameState(): Instance?
	return ReplicatedStorage:FindFirstChild("GameState")
end

local function getRemotes(): Instance?
	return ReplicatedStorage:FindFirstChild("Remotes")
end

local function getChassis(bike: Model?): BasePart?
	if not bike then
		return nil
	end
	if bike.PrimaryPart and bike.PrimaryPart:IsA("BasePart") then
		return bike.PrimaryPart
	end
	local c = bike:FindFirstChild("Chassis")
	if c and c:IsA("BasePart") then
		return c
	end
	return nil
end

local function getDriverSeat(bike: Model?): VehicleSeat?
	if not bike then
		return nil
	end
	local s = bike:FindFirstChild("DriverSeat", true)
	if s and s:IsA("VehicleSeat") then
		return s
	end
	return bike:FindFirstChildWhichIsA("VehicleSeat", true)
end

local function getPassengerSeat(bike: Model?): Seat?
	if not bike then
		return nil
	end
	local s = bike:FindFirstChild("PassengerSeat", true)
	if s and s:IsA("Seat") then
		return s
	end
	for _, desc in ipairs(bike:GetDescendants()) do
		if desc:IsA("Seat") and not desc:IsA("VehicleSeat") then
			return desc
		end
	end
	return nil
end

local function zeroBikePhysics(bike: Model)
	local driverSeat = getDriverSeat(bike)
	if driverSeat then
		driverSeat.Throttle = 0
		driverSeat.Steer = 0
		driverSeat.ThrottleFloat = 0
		driverSeat.SteerFloat = 0
	end
	for _, desc in ipairs(bike:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function getInstancePosition(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		local cf = inst:GetBoundingBox()
		return cf.Position
	end
	return nil
end

local function getSortedBasePartsOrModels(folder: Instance?): { Instance }
	local items = {}
	if not folder then
		return items
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") or child:IsA("Model") then
			table.insert(items, child)
		end
	end
	table.sort(items, function(a, b)
		return a.Name < b.Name
	end)
	return items
end

local function findNearestRoadPart(pos: Vector3): BasePart?
	local tc = getTestCourse()
	if not tc then
		return nil
	end
	local roadFolder = tc:FindFirstChild("RoadSegments")
	if not roadFolder then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = math.huge
	for _, desc in ipairs(roadFolder:GetDescendants()) do
		if desc:IsA("BasePart") then
			local d = (Vector3.new(desc.Position.X, 0, desc.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
			if d < bestDist then
				bestDist = d
				best = desc
			end
		end
	end
	return best
end

local function computePickupCFrame(): CFrame
	if cachedInitialBikeCFrame and cachedInitialBikeCFrame.UpVector.Y > 0.75 then
		return cachedInitialBikeCFrame
	end
	local tc = getTestCourse()
	if tc then
		local pickup = tc:FindFirstChild("PickupZone", true)
		local dropoff = tc:FindFirstChild("DropoffZone", true)
		if pickup then
			local pPos = getInstancePosition(pickup)
			if pPos then
				local road = findNearestRoadPart(pPos)
				local basePos = if road
					then Vector3.new(pPos.X, road.Position.Y + road.Size.Y * 0.5 + 3.2, pPos.Z)
					else pPos + Vector3.new(0, 3.2, 0)
				if road then
					-- Snap XZ onto road if pickup is slightly off the road edge
					local rel = road.CFrame:PointToObjectSpace(basePos)
					local clampedX = math.clamp(rel.X, -road.Size.X * 0.35, road.Size.X * 0.35)
					local clampedZ = math.clamp(rel.Z, -road.Size.Z * 0.35, road.Size.Z * 0.35)
					local snappedWorld = road.CFrame:PointToWorldSpace(Vector3.new(clampedX, road.Size.Y * 0.5 + 3.2, clampedZ))
					basePos = snappedWorld
				end
				if dropoff then
					local dPos = getInstancePosition(dropoff)
					if dPos then
						local lookTarget = Vector3.new(dPos.X, basePos.Y, dPos.Z)
						if (lookTarget - basePos).Magnitude > 1 then
							return CFrame.lookAt(basePos, lookTarget)
						end
					end
				end
				return CFrame.new(basePos)
			end
		end
	end
	return CFrame.new(0, 5, 0)
end

local function isEffectivelyVisible(gui: Instance): boolean
	local cur: Instance? = gui
	while cur do
		if cur:IsA("PlayerGui") then
			return true
		elseif cur:IsA("ScreenGui") then
			if not cur.Enabled then
				return false
			end
			return true
		elseif cur:IsA("GuiObject") then
			if not cur.Visible then
				return false
			end
		end
		cur = cur.Parent
	end
	return false
end

local function matchesAnyPattern(inst: Instance, patterns: { string }): boolean
	local nameLower = string.lower(inst.Name)
	local textLower = ""
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		textLower = string.lower(inst.Text)
	end
	for _, pat in ipairs(patterns) do
		local p = string.lower(pat)
		if string.find(nameLower, p, 1, true) then
			return true
		end
		if #textLower > 0 and string.find(textLower, p, 1, true) then
			return true
		end
	end
	return false
end

local function resolveKeyCode(key: any): Enum.KeyCode?
	if typeof(key) == "EnumItem" and key.EnumType == Enum.KeyCode then
		return key :: Enum.KeyCode
	end
	if type(key) == "string" then
		local aliases: { [string]: Enum.KeyCode } = {
			["1"] = Enum.KeyCode.One,
			["2"] = Enum.KeyCode.Two,
			["3"] = Enum.KeyCode.Three,
			["4"] = Enum.KeyCode.Four,
			["W"] = Enum.KeyCode.W,
			["A"] = Enum.KeyCode.A,
			["S"] = Enum.KeyCode.S,
			["D"] = Enum.KeyCode.D,
			["Q"] = Enum.KeyCode.Q,
			["E"] = Enum.KeyCode.E,
			["M"] = Enum.KeyCode.M,
			["H"] = Enum.KeyCode.H,
			["R"] = Enum.KeyCode.R,
			["Tab"] = Enum.KeyCode.Tab,
			["One"] = Enum.KeyCode.One,
			["Two"] = Enum.KeyCode.Two,
			["Three"] = Enum.KeyCode.Three,
			["Four"] = Enum.KeyCode.Four,
		}
		if aliases[key] then
			return aliases[key]
		end
		local ok, item = pcall(function()
			return (Enum.KeyCode :: any)[key]
		end)
		if ok and typeof(item) == "EnumItem" then
			return item :: Enum.KeyCode
		end
	end
	return nil
end

local function getVirtualInputManager(): any?
	local ok, vim = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if ok and vim then
		return vim
	end
	return nil
end

-- ============================================================================
-- Server Bridge Implementation (Opaque-Box Commands Only)
-- ============================================================================

local function handleServerBridgeCommand(requestingPlayer: Player?, cmd: string, payload: any): any
	local args = if type(payload) == "table" then payload else {}
	local bike = getBike()
	local tc = getTestCourse()
	local gs = getGameState()

	if cmd == "GetStateSnapshot" then
		local chassis = getChassis(bike)
		local driverSeat = getDriverSeat(bike)
		local passengerSeat = getPassengerSeat(bike)
		local ownerId = 0
		if chassis and RunService:IsServer() then
			local okOwner, owner = pcall(function()
				return chassis:GetNetworkOwner()
			end)
			if okOwner and owner and owner:IsA("Player") then
				ownerId = owner.UserId
			end
		end
		return {
			gameState = if gs
				then {
					OrderPhase = gs:GetAttribute("OrderPhase"),
					OrderStartTime = gs:GetAttribute("OrderStartTime"),
					ElapsedTime = gs:GetAttribute("ElapsedTime"),
					SoloModeActive = gs:GetAttribute("SoloModeActive"),
				}
				else {},
			bike = if bike
				then {
					DriverUserId = bike:GetAttribute("DriverUserId"),
					PassengerUserId = bike:GetAttribute("PassengerUserId"),
					TrayTilt = bike:GetAttribute("TrayTilt"),
					PhoIntegrity = bike:GetAttribute("PhoIntegrity"),
					PhoTemperature = bike:GetAttribute("PhoTemperature"),
					PhoneOpen = bike:GetAttribute("PhoneOpen"),
					CurrentSpeed = bike:GetAttribute("CurrentSpeed"),
					LastDisturbanceReason = bike:GetAttribute("LastDisturbanceReason"),
				}
				else {},
			physics = if chassis
				then {
					position = { chassis.Position.X, chassis.Position.Y, chassis.Position.Z },
					upY = chassis.CFrame.UpVector.Y,
					lookVector = { chassis.CFrame.LookVector.X, chassis.CFrame.LookVector.Y, chassis.CFrame.LookVector.Z },
					rightVector = { chassis.CFrame.RightVector.X, chassis.CFrame.RightVector.Y, chassis.CFrame.RightVector.Z },
					linearSpeed = chassis.AssemblyLinearVelocity.Magnitude,
					angularSpeed = chassis.AssemblyAngularVelocity.Magnitude,
					networkOwnerUserId = ownerId,
				}
				else {},
			seats = {
				driverOccupied = driverSeat ~= nil and driverSeat.Occupant ~= nil,
				passengerOccupied = passengerSeat ~= nil and passengerSeat.Occupant ~= nil,
				driverUserId = if bike then bike:GetAttribute("DriverUserId") else 0,
				passengerUserId = if bike then bike:GetAttribute("PassengerUserId") else 0,
			},
			playerCount = #Players:GetPlayers(),
		}
	end

	if not bike then
		return { ok = false, error = "Workspace.DeliveryBike not found" }
	end

	local chassis = getChassis(bike)
	local driverSeat = getDriverSeat(bike)
	local passengerSeat = getPassengerSeat(bike)

	if cmd == "UnseatAll" then
		local bikeCF = bike:GetPivot()
		local offsetIdx = 0
		for _, seat in ipairs({ driverSeat :: Seat?, passengerSeat }) do
			if seat and seat.Occupant then
				local hum = seat.Occupant
				local char = hum.Parent
				hum.Sit = false
				hum.Jump = true
				task.wait(0.08)
				if char and char:IsA("Model") then
					offsetIdx += 1
					char:PivotTo(bikeCF * CFrame.new(6 + offsetIdx * 2, 2.5, 0))
				end
			end
		end
		local deadline = os.clock() + 1.2
		while os.clock() < deadline do
			local dEmpty = not driverSeat or driverSeat.Occupant == nil
			local pEmpty = not passengerSeat or passengerSeat.Occupant == nil
			local dAttr = bike:GetAttribute("DriverUserId")
			local pAttr = bike:GetAttribute("PassengerUserId")
			if dEmpty and pEmpty and (dAttr == 0 or dAttr == nil) and (pAttr == 0 or pAttr == nil) then
				break
			end
			task.wait(0.05)
		end
		return {
			ok = true,
			driverUserId = bike:GetAttribute("DriverUserId"),
			passengerUserId = bike:GetAttribute("PassengerUserId"),
		}
	end

	if cmd == "SeatDriver" or cmd == "SeatPassenger" then
		local targetSeat: Seat? = if cmd == "SeatDriver" then driverSeat :: Seat? else passengerSeat
		if not targetSeat then
			return { ok = false, error = "Target seat not found" }
		end
		local targetPlayer: Player? = nil
		if type(args.userId) == "number" then
			targetPlayer = Players:GetPlayerByUserId(args.userId)
		end
		targetPlayer = targetPlayer or requestingPlayer or Players:GetPlayers()[1]
		if not targetPlayer then
			return { ok = false, error = "No player available to seat" }
		end
		local char = targetPlayer.Character or targetPlayer.CharacterAdded:Wait()
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum then
			return { ok = false, error = "Player character has no Humanoid" }
		end
		if hum.Sit then
			hum.Sit = false
			task.wait(0.1)
		end
		targetSeat:Sit(hum)
		local deadline = os.clock() + 1.5
		while os.clock() < deadline do
			if targetSeat.Occupant == hum then
				break
			end
			task.wait(0.05)
		end
		return {
			ok = targetSeat.Occupant == hum,
			userId = targetPlayer.UserId,
			driverUserId = bike:GetAttribute("DriverUserId"),
			passengerUserId = bike:GetAttribute("PassengerUserId"),
		}
	end

	if cmd == "ResetToPickup" then
		zeroBikePhysics(bike)
		local targetCF = if args.usePickupZone
			then (function()
				local saved = cachedInitialBikeCFrame
				cachedInitialBikeCFrame = nil
				local cf = computePickupCFrame()
				cachedInitialBikeCFrame = saved
				return cf
			end)()
			else computePickupCFrame()
		bike:PivotTo(targetCF)
		zeroBikePhysics(bike)
		task.wait(0.1)
		if args.seatDriver ~= false then
			local targetPlayer = requestingPlayer or Players:GetPlayers()[1]
			if targetPlayer and driverSeat then
				local char = targetPlayer.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum then
					if hum.Sit and driverSeat.Occupant ~= hum then
						hum.Sit = false
						task.wait(0.08)
					end
					if driverSeat.Occupant ~= hum then
						driverSeat:Sit(hum)
						task.wait(0.15)
					end
				end
			end
		end
		return { ok = true, position = { targetCF.Position.X, targetCF.Position.Y, targetCF.Position.Z } }
	end

	if cmd == "TeleportNearZone" then
		local targetPos: Vector3? = nil
		local targetLook: Vector3? = nil
		if args.zoneName == "Position" and type(args.position) == "table" then
			targetPos = Vector3.new(args.position[1] or 0, args.position[2] or 5, args.position[3] or 0)
		elseif tc then
			local inst: Instance? = nil
			if args.zoneName == "PickupZone" or args.zoneName == "DropoffZone" then
				inst = tc:FindFirstChild(args.zoneName, true)
			elseif args.zoneName == "SpeedBump" then
				local list = getSortedBasePartsOrModels(tc:FindFirstChild("SpeedBumps"))
				inst = list[args.index or 1]
			elseif args.zoneName == "Obstacle" then
				local list = getSortedBasePartsOrModels(tc:FindFirstChild("Obstacles"))
				inst = list[args.index or 1]
			elseif args.zoneName == "RoadSegment" then
				local list = getSortedBasePartsOrModels(tc:FindFirstChild("RoadSegments"))
				inst = list[args.index or 1]
			end
			if inst then
				targetPos = getInstancePosition(inst)
				if inst:IsA("BasePart") then
					targetLook = inst.CFrame.LookVector
				elseif inst:IsA("Model") then
					targetLook = inst:GetPivot().LookVector
				end
			end
		end
		if not targetPos then
			return { ok = false, error = "Target zone not found: " .. tostring(args.zoneName) }
		end
		local offset = Vector3.new(0, 3.0, 0)
		if type(args.offset) == "table" then
			offset = Vector3.new(args.offset[1] or 0, args.offset[2] or 3.0, args.offset[3] or 0)
		end
		local destPos = targetPos + offset
		if args.snapToRoad then
			local road = findNearestRoadPart(destPos)
			if road then
				destPos = Vector3.new(destPos.X, road.Position.Y + road.Size.Y * 0.5 + 3.0, destPos.Z)
			end
		end
		local cf: CFrame
		if args.faceTarget and (targetPos - destPos).Magnitude > 0.5 then
			local lookAtPos = Vector3.new(targetPos.X, destPos.Y, targetPos.Z)
			cf = CFrame.lookAt(destPos, lookAtPos)
		elseif type(args.yawDeg) == "number" then
			cf = CFrame.new(destPos) * CFrame.Angles(0, math.rad(args.yawDeg), 0)
		elseif targetLook then
			local flatLook = Vector3.new(targetLook.X, 0, targetLook.Z)
			if flatLook.Magnitude > 0.01 then
				cf = CFrame.lookAt(destPos, destPos + flatLook.Unit)
			else
				cf = CFrame.new(destPos)
			end
		else
			cf = CFrame.new(destPos)
		end
		zeroBikePhysics(bike)
		bike:PivotTo(cf)
		zeroBikePhysics(bike)
		task.wait(0.08)
		return { ok = true, position = { destPos.X, destPos.Y, destPos.Z } }
	end

	if cmd == "DriveVelocity" then
		if not chassis then
			return { ok = false, error = "Bike Chassis not found" }
		end
		local duration = math.clamp(tonumber(args.durationSec) or 0.8, 0.05, 10)
		local forwardSpeed = tonumber(args.forwardSpeed)
		local throttle = tonumber(args.throttle)
		local steer = tonumber(args.steer) or 0
		local yawRate = tonumber(args.yawRate) or 0

		local prevOwner: Player? = nil
		local temporarilyOwned = false
		if forwardSpeed ~= nil and RunService:IsServer() then
			local okOwn, own = pcall(function()
				return chassis:GetNetworkOwner()
			end)
			if okOwn and own and own:IsA("Player") then
				prevOwner = own
			end
			pcall(function()
				chassis:SetNetworkOwner(nil)
				temporarilyOwned = true
			end)
		end

		local peakSpeed = 0
		local peakTilt = 0
		local started = os.clock()
		while os.clock() - started < duration do
			if driverSeat then
				if throttle ~= nil then
					driverSeat.Throttle = math.clamp(throttle, -1, 1)
					driverSeat.ThrottleFloat = math.clamp(throttle, -1, 1)
				elseif forwardSpeed ~= nil then
					driverSeat.Throttle = if forwardSpeed >= 0 then 1 else -1
					driverSeat.ThrottleFloat = if forwardSpeed >= 0 then 1 else -1
				end
				driverSeat.Steer = math.clamp(steer, -1, 1)
				driverSeat.SteerFloat = math.clamp(steer, -1, 1)
			end
			if forwardSpeed ~= nil and temporarilyOwned then
				local dir = chassis.CFrame.LookVector
				local flatDir = Vector3.new(dir.X, 0, dir.Z)
				if flatDir.Magnitude > 0.01 then
					flatDir = flatDir.Unit
				else
					flatDir = Vector3.new(0, 0, -1)
				end
				local curY = chassis.AssemblyLinearVelocity.Y
				chassis.AssemblyLinearVelocity = flatDir * forwardSpeed + Vector3.new(0, math.min(curY, 0), 0)
				if math.abs(yawRate) > 0.001 then
					chassis.AssemblyAngularVelocity = Vector3.new(0, yawRate, 0)
				end
			end
			local spd = tonumber(bike:GetAttribute("CurrentSpeed")) or chassis.AssemblyLinearVelocity.Magnitude
			local tilt = math.abs(tonumber(bike:GetAttribute("TrayTilt")) or 0)
			if spd > peakSpeed then
				peakSpeed = spd
			end
			if tilt > peakTilt then
				peakTilt = tilt
			end
			task.wait(0.05)
		end

		if args.stopAtEnd ~= false then
			zeroBikePhysics(bike)
		elseif driverSeat then
			driverSeat.Throttle = 0
			driverSeat.Steer = 0
			driverSeat.ThrottleFloat = 0
			driverSeat.SteerFloat = 0
		end
		if temporarilyOwned and prevOwner and driverSeat and driverSeat.Occupant then
			pcall(function()
				chassis:SetNetworkOwner(prevOwner)
			end)
		end
		return {
			ok = true,
			peakSpeed = peakSpeed,
			finalSpeed = bike:GetAttribute("CurrentSpeed"),
			peakTilt = peakTilt,
			lastReason = bike:GetAttribute("LastDisturbanceReason"),
		}
	end

	if cmd == "CrossSpeedBump" then
		if not chassis or not tc then
			return { ok = false, error = "Chassis or TestCourse missing" }
		end
		local bumps = getSortedBasePartsOrModels(tc:FindFirstChild("SpeedBumps"))
		local bump = bumps[args.index or 1]
		if not bump then
			return { ok = false, error = "No SpeedBump found at index " .. tostring(args.index or 1) }
		end
		local bumpPart: BasePart? = if bump:IsA("BasePart")
			then bump
			else (bump :: Model).PrimaryPart or bump:FindFirstChildWhichIsA("BasePart", true)
		if not bumpPart then
			return { ok = false, error = "SpeedBump has no BasePart" }
		end
		local size = bumpPart.Size
		-- Crossing vector is perpendicular to the longest horizontal dimension of the bump
		local crossAxis = if size.X >= size.Z then bumpPart.CFrame.LookVector else bumpPart.CFrame.RightVector
		crossAxis = Vector3.new(crossAxis.X, 0, crossAxis.Z)
		if crossAxis.Magnitude < 0.01 then
			crossAxis = Vector3.new(0, 0, -1)
		else
			crossAxis = crossAxis.Unit
		end

		local distAhead = tonumber(args.distanceAhead) or 18
		local speed = tonumber(args.speed) or 30
		local startPos = bumpPart.Position - crossAxis * distAhead
		local road = findNearestRoadPart(startPos)
		local startY = if road then road.Position.Y + road.Size.Y * 0.5 + 3.0 else bumpPart.Position.Y + 2.8
		startPos = Vector3.new(startPos.X, startY, startPos.Z)
		local lookTarget = Vector3.new(bumpPart.Position.X, startY, bumpPart.Position.Z)

		zeroBikePhysics(bike)
		bike:PivotTo(CFrame.lookAt(startPos, lookTarget))
		zeroBikePhysics(bike)
		task.wait(0.08)

		local prevOwner: Player? = nil
		local tookOwner = false
		if RunService:IsServer() then
			local okOwn, own = pcall(function()
				return chassis:GetNetworkOwner()
			end)
			if okOwn and own and own:IsA("Player") then
				prevOwner = own
			end
			pcall(function()
				chassis:SetNetworkOwner(nil)
				tookOwner = true
			end)
		end

		local peakTilt = 0
		local sawBumpReason = false
		local started = os.clock()
		local pastTarget = bumpPart.Position + crossAxis * 12
		while os.clock() - started < 2.5 do
			if driverSeat then
				driverSeat.Throttle = 1
				driverSeat.ThrottleFloat = 1
				driverSeat.Steer = 0
				driverSeat.SteerFloat = 0
			end
			if tookOwner then
				local curY = chassis.AssemblyLinearVelocity.Y
				chassis.AssemblyLinearVelocity = crossAxis * speed + Vector3.new(0, math.min(curY, 0), 0)
			end
			local tilt = math.abs(tonumber(bike:GetAttribute("TrayTilt")) or 0)
			if tilt > peakTilt then
				peakTilt = tilt
			end
			if bike:GetAttribute("LastDisturbanceReason") == "SpeedBump" then
				sawBumpReason = true
			end
			local toPast = Vector3.new(chassis.Position.X - pastTarget.X, 0, chassis.Position.Z - pastTarget.Z)
			if toPast:Dot(crossAxis) > 0 then
				break
			end
			task.wait(0.05)
		end

		zeroBikePhysics(bike)
		if tookOwner and prevOwner and driverSeat and driverSeat.Occupant then
			pcall(function()
				chassis:SetNetworkOwner(prevOwner)
			end)
		end
		return {
			ok = true,
			crossed = true,
			sawBumpReason = sawBumpReason,
			peakTilt = peakTilt,
			lastReason = bike:GetAttribute("LastDisturbanceReason"),
			integrity = bike:GetAttribute("PhoIntegrity"),
		}
	end

	if cmd == "CollideObstacle" then
		if not chassis or not tc then
			return { ok = false, error = "Chassis or TestCourse missing" }
		end
		local obsFolder = tc:FindFirstChild("Obstacles")
		local candidates: { BasePart } = {}
		if obsFolder then
			for _, desc in ipairs(obsFolder:GetDescendants()) do
				if desc:IsA("BasePart") and desc.CanCollide then
					table.insert(candidates, desc)
				end
			end
		end
		table.sort(candidates, function(a, b)
			-- Prefer tall barriers/walls near road level over thin ground strips
			local aScore = math.min(a.Size.Y, 10)
			local bScore = math.min(b.Size.Y, 10)
			if aScore ~= bScore then
				return aScore > bScore
			end
			return a.Name < b.Name
		end)
		local targetObs = candidates[args.index or 1]
		if not targetObs then
			return { ok = false, error = "No collidable obstacle found in TestCourse.Obstacles" }
		end

		local obsPos = targetObs.Position
		local road = findNearestRoadPart(obsPos)
		local approachFrom = if road then road.Position else computePickupCFrame().Position
		local approachDir = Vector3.new(obsPos.X - approachFrom.X, 0, obsPos.Z - approachFrom.Z)
		if approachDir.Magnitude < 0.5 then
			approachDir = Vector3.new(0, 0, -1)
		else
			approachDir = approachDir.Unit
		end

		local distAhead = tonumber(args.distanceAhead) or 16
		local speed = tonumber(args.speed) or 28
		local startPos = obsPos - approachDir * distAhead
		local startY = if road then road.Position.Y + road.Size.Y * 0.5 + 3.0 else obsPos.Y
		startPos = Vector3.new(startPos.X, startY, startPos.Z)
		local lookTarget = Vector3.new(obsPos.X, startY, obsPos.Z)

		zeroBikePhysics(bike)
		bike:PivotTo(CFrame.lookAt(startPos, lookTarget))
		zeroBikePhysics(bike)
		task.wait(0.08)

		local prevOwner: Player? = nil
		local tookOwner = false
		if RunService:IsServer() then
			local okOwn, own = pcall(function()
				return chassis:GetNetworkOwner()
			end)
			if okOwn and own and own:IsA("Player") then
				prevOwner = own
			end
			pcall(function()
				chassis:SetNetworkOwner(nil)
				tookOwner = true
			end)
		end

		local peakTilt = 0
		local sawCollision = false
		local started = os.clock()
		while os.clock() - started < 1.8 do
			if driverSeat then
				driverSeat.Throttle = 1
				driverSeat.ThrottleFloat = 1
			end
			if tookOwner then
				local curY = chassis.AssemblyLinearVelocity.Y
				chassis.AssemblyLinearVelocity = approachDir * speed + Vector3.new(0, math.min(curY, 0), 0)
			end
			local tilt = math.abs(tonumber(bike:GetAttribute("TrayTilt")) or 0)
			if tilt > peakTilt then
				peakTilt = tilt
			end
			if bike:GetAttribute("LastDisturbanceReason") == "Collision" then
				sawCollision = true
				if os.clock() - started > 0.35 then
					break
				end
			end
			task.wait(0.05)
		end

		zeroBikePhysics(bike)
		if tookOwner and prevOwner and driverSeat and driverSeat.Occupant then
			pcall(function()
				chassis:SetNetworkOwner(prevOwner)
			end)
		end
		return {
			ok = true,
			sawCollision = sawCollision,
			peakTilt = peakTilt,
			lastReason = bike:GetAttribute("LastDisturbanceReason"),
			integrity = bike:GetAttribute("PhoIntegrity"),
		}
	end

	if cmd == "TiltBike" then
		if not chassis then
			return { ok = false, error = "Chassis not found" }
		end
		local degrees = tonumber(args.degrees) or 180
		local curCF = bike:GetPivot()
		local lifted = CFrame.new(curCF.Position + Vector3.new(0, 2.5, 0)) * (curCF - curCF.Position)
		local tilted = lifted * CFrame.Angles(0, 0, math.rad(degrees))
		zeroBikePhysics(bike)
		bike:PivotTo(tilted)
		task.wait(0.15)
		return { ok = true, upY = chassis.CFrame.UpVector.Y }
	end

	if cmd == "WaitForCondition" then
		local target: Instance? = if args.attrTarget == "GameState" then gs else bike
		if not target then
			return { ok = false, error = "Attribute target missing" }
		end
		local attrName = tostring(args.attrName)
		local op = tostring(args.op or "==")
		local expected = args.value
		local timeout = tonumber(args.timeoutSec) or 5
		local deadline = os.clock() + timeout
		while os.clock() < deadline do
			local actual = target:GetAttribute(attrName)
			local matched = false
			if op == "==" then
				matched = actual == expected
			elseif op == "~=" then
				matched = actual ~= expected
			elseif type(actual) == "number" and type(expected) == "number" then
				if op == ">" then
					matched = actual > expected
				elseif op == ">=" then
					matched = actual >= expected
				elseif op == "<" then
					matched = actual < expected
				elseif op == "<=" then
					matched = actual <= expected
				end
			end
			if matched then
				return { ok = true, actual = actual }
			end
			task.wait(0.05)
		end
		return { ok = false, actual = target:GetAttribute(attrName) }
	end

	return { ok = false, error = "Unknown __E2E_ServerHelper command: " .. tostring(cmd) }
end

function E2ETestRunner.MountServerBridge(): RemoteFunction
	if not RunService:IsServer() then
		error("E2ETestRunner.MountServerBridge() must be called on Server DataModel")
	end
	local existing = ReplicatedStorage:FindFirstChild(BRIDGE_NAME)
	if existing then
		existing:Destroy()
	end
	local bike = getBike()
	if bike then
		local cf = bike:GetPivot()
		if cf.UpVector.Y > 0.75 then
			cachedInitialBikeCFrame = cf
		end
	end
	local rf = Instance.new("RemoteFunction")
	rf.Name = BRIDGE_NAME
	rf.OnServerInvoke = function(player: Player, cmd: string, payload: any)
		return handleServerBridgeCommand(player, cmd, payload)
	end
	rf.Parent = ReplicatedStorage
	return rf
end

function E2ETestRunner.UnmountServerBridge()
	local existing = ReplicatedStorage:FindFirstChild(BRIDGE_NAME)
	if existing then
		existing:Destroy()
	end
end

-- ============================================================================
-- Context Factory
-- ============================================================================

function E2ETestRunner.CreateContext(vmContext: string?)
	local resolvedVM = vmContext or (if RunService:IsServer() then "Server" else "Client")
	local cleanups: { () -> () } = {}
	local heldKeys: { [Enum.KeyCode]: boolean } = {}
	local testDeadline = os.clock() + 300

	local ctx: { [string]: any } = {
		workspace = Workspace,
		replicatedStorage = ReplicatedStorage,
		players = Players,
		logService = LogService,
		httpService = HttpService,
		runService = RunService,
		context = resolvedVM,
	}

	function ctx._setDeadline(deadline: number)
		testDeadline = deadline
	end

	function ctx._runCleanups()
		for k, isHeld in pairs(heldKeys) do
			if isHeld then
				pcall(function()
					local vim = getVirtualInputManager()
					if vim then
						vim:SendKeyEvent(false, k, false, game)
					end
				end)
				heldKeys[k] = nil
			end
		end
		for i = #cleanups, 1, -1 do
			local ok, err = pcall(cleanups[i])
			if not ok then
				warn("[E2E Cleanup Warning] " .. tostring(err))
			end
		end
		table.clear(cleanups)
	end

	function ctx.getBike(): Model?
		return getBike()
	end

	function ctx.getTestCourse(): Instance?
		return getTestCourse()
	end

	function ctx.getGameState(): Instance?
		return getGameState()
	end

	function ctx.getRemotes(): Instance?
		return getRemotes()
	end

	function ctx.getRemote(name: string): Instance?
		local remotes = getRemotes()
		return if remotes then remotes:FindFirstChild(name) else nil
	end

	function ctx.getBikeAttr(name: string): any
		local bike = getBike()
		return if bike then bike:GetAttribute(name) else nil
	end

	function ctx.getGameAttr(name: string): any
		local gs = getGameState()
		return if gs then gs:GetAttribute(name) else nil
	end

	function ctx.getLocalPlayer(): Player?
		if Players.LocalPlayer then
			return Players.LocalPlayer
		end
		return Players:GetPlayers()[1]
	end

	function ctx.getPlayerGui(): PlayerGui?
		local lp = ctx.getLocalPlayer()
		if not lp then
			return nil
		end
		return lp:FindFirstChildOfClass("PlayerGui")
	end

	function ctx.isGuiVisible(gui: Instance?): boolean
		if not gui then
			return false
		end
		return isEffectivelyVisible(gui)
	end

	function ctx.findAllGuisByPattern(root: Instance?, patterns: { string } | string, onlyVisible: boolean?): { Instance }
		local searchRoot = root or ctx.getPlayerGui()
		local results: { Instance } = {}
		if not searchRoot then
			return results
		end
		local patList = if type(patterns) == "string" then { patterns } else patterns
		for _, desc in ipairs(searchRoot:GetDescendants()) do
			if desc:IsA("GuiObject") or desc:IsA("ScreenGui") then
				if matchesAnyPattern(desc, patList) then
					if not onlyVisible or isEffectivelyVisible(desc) then
						table.insert(results, desc)
					end
				end
			end
		end
		return results
	end

	function ctx.findGuiByPattern(root: Instance?, patterns: { string } | string, onlyVisible: boolean?): Instance?
		local all = ctx.findAllGuisByPattern(root, patterns, onlyVisible)
		return all[1]
	end

	function ctx.serverBridge(cmd: string, payload: any): any
		if RunService:IsServer() then
			return handleServerBridgeCommand(Players:GetPlayers()[1], cmd, payload)
		end
		local bridge = ReplicatedStorage:FindFirstChild(BRIDGE_NAME)
		if not bridge then
			bridge = ReplicatedStorage:WaitForChild(BRIDGE_NAME, 5)
		end
		if not bridge or not bridge:IsA("RemoteFunction") then
			error("[BRIDGE] ReplicatedStorage." .. BRIDGE_NAME .. " is not mounted on Server")
		end
		return bridge:InvokeServer(cmd, payload)
	end

	function ctx.assert(cond: any, msg: string?)
		if not cond then
			error("[ASSERT] " .. tostring(msg or "Assertion failed"), 2)
		end
	end

	function ctx.assertTrue(cond: any, msg: string?)
		if not cond then
			error("[ASSERT_TRUE] " .. tostring(msg or "Expected truthy value"), 2)
		end
	end

	function ctx.assertFalse(cond: any, msg: string?)
		if cond then
			error("[ASSERT_FALSE] " .. tostring(msg or "Expected falsy value, got " .. tostring(cond)), 2)
		end
	end

	function ctx.assertEqual(actual: any, expected: any, msg: string?)
		if actual ~= expected then
			error(
				string.format(
					"[ASSERT_EQ] %s (expected=%s, actual=%s)",
					tostring(msg or "Values not equal"),
					tostring(expected),
					tostring(actual)
				),
				2
			)
		end
	end

	function ctx.assertNear(actual: any, expected: number, tol: number?, msg: string?)
		local tolerance = tol or 1e-3
		if type(actual) ~= "number" or actual ~= actual then
			error(
				string.format(
					"[ASSERT_NEAR] %s (actual is not finite number: %s)",
					tostring(msg or "Invalid number"),
					tostring(actual)
				),
				2
			)
		end
		if math.abs(actual - expected) > tolerance then
			error(
				string.format(
					"[ASSERT_NEAR] %s (expected=%s +- %s, actual=%s)",
					tostring(msg or "Value out of tolerance"),
					tostring(expected),
					tostring(tolerance),
					tostring(actual)
				),
				2
			)
		end
	end

	function ctx.assertRange(val: any, minV: number, maxV: number, msg: string?)
		if type(val) ~= "number" or val ~= val then
			error(
				string.format(
					"[ASSERT_RANGE] %s (value is not finite number: %s)",
					tostring(msg or "Invalid number"),
					tostring(val)
				),
				2
			)
		end
		if val < minV or val > maxV then
			error(
				string.format(
					"[ASSERT_RANGE] %s (expected in [%s, %s], actual=%s)",
					tostring(msg or "Value out of range"),
					tostring(minV),
					tostring(maxV),
					tostring(val)
				),
				2
			)
		end
	end

	function ctx.sleep(seconds: number?)
		local dur = seconds or 0.05
		local targetEnd = math.min(os.clock() + dur, testDeadline)
		while os.clock() < targetEnd do
			task.wait(math.min(0.05, math.max(0.01, targetEnd - os.clock())))
		end
	end

	function ctx.waitFor(predicateFn: () -> any, timeoutSec: number?, intervalSec: number?, msg: string?): any
		local interval = intervalSec or 0.05
		local limit = math.min(os.clock() + (timeoutSec or 5), testDeadline)
		while true do
			local result = predicateFn()
			if result then
				return result
			end
			if os.clock() >= limit then
				error("[TIMEOUT] " .. tostring(msg or "waitFor condition timed out"), 2)
			end
			task.wait(interval)
		end
	end

	function ctx.fireServer(remoteName: string, ...: any)
		local remote = ctx.getRemote(remoteName)
		if not remote then
			error("[REMOTE] Missing ReplicatedStorage.Remotes." .. tostring(remoteName), 2)
		end
		if remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent") then
			(remote :: any):FireServer(...)
		else
			error("[REMOTE] " .. tostring(remoteName) .. " is not a RemoteEvent", 2)
		end
	end

	function ctx.listenRemote(remoteName: string, callback: (...any) -> ()): RBXScriptConnection
		local remote = ctx.getRemote(remoteName)
		if not remote or not remote:IsA("RemoteEvent") then
			error("[REMOTE] Missing RemoteEvent " .. tostring(remoteName), 2)
		end
		local conn: RBXScriptConnection
		if RunService:IsServer() then
			conn = (remote :: RemoteEvent).OnServerEvent:Connect(callback)
		else
			conn = (remote :: RemoteEvent).OnClientEvent:Connect(callback)
		end
		ctx.onCleanup(function()
			if conn.Connected then
				conn:Disconnect()
			end
		end)
		return conn
	end

	function ctx.onCleanup(fn: () -> ())
		table.insert(cleanups, fn)
	end

	function ctx.skip(reason: string?)
		error({
			__e2eSkip = true,
			reason = tostring(reason or "Skipped"),
		}, 0)
	end

	function ctx.keyDown(key: any): boolean
		local kc = resolveKeyCode(key)
		local vim = getVirtualInputManager()
		if not kc or not vim then
			return false
		end
		local ok = pcall(function()
			vim:SendKeyEvent(true, kc, false, game)
		end)
		if ok then
			heldKeys[kc] = true
		end
		return ok
	end

	function ctx.keyUp(key: any): boolean
		local kc = resolveKeyCode(key)
		local vim = getVirtualInputManager()
		if not kc or not vim then
			return false
		end
		heldKeys[kc] = nil
		local ok = pcall(function()
			vim:SendKeyEvent(false, kc, false, game)
		end)
		return ok
	end

	function ctx.keyPress(key: any, holdSec: number?): boolean
		if not ctx.keyDown(key) then
			return false
		end
		ctx.sleep(holdSec or 0.08)
		return ctx.keyUp(key)
	end

	function ctx.dragSlider(guiObj: GuiObject, startRelX: number, endRelX: number, holdSec: number?): boolean
		local vim = getVirtualInputManager()
		if not vim or not guiObj then
			return false
		end
		local pos = guiObj.AbsolutePosition
		local size = guiObj.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return false
		end
		local y = pos.Y + size.Y * 0.5
		local x0 = pos.X + size.X * math.clamp(startRelX, 0.05, 0.95)
		local x1 = pos.X + size.X * math.clamp(endRelX, 0.05, 0.95)
		local ok = pcall(function()
			vim:SendMouseMoveEvent(x0, y, game)
			task.wait(0.03)
			vim:SendMouseButtonEvent(x0, y, 0, true, game, 1)
			local steps = 6
			for i = 1, steps do
				local alpha = i / steps
				local xi = x0 + (x1 - x0) * alpha
				vim:SendMouseMoveEvent(xi, y, game)
				task.wait(0.03)
			end
		end)
		if holdSec and holdSec > 0 then
			ctx.sleep(holdSec)
		end
		pcall(function()
			vim:SendMouseButtonEvent(x1, y, 0, false, game, 1)
		end)
		return ok
	end

	return ctx
end

-- ============================================================================
-- Suite Execution & JSON Reporting
-- ============================================================================

local function buildIdSet(ids: { string }?): { [string]: boolean }?
	if not ids then
		return nil
	end
	local set: { [string]: boolean } = {}
	for _, id in ipairs(ids) do
		set[id] = true
	end
	return set
end

function E2ETestRunner.RunSuites(suites: any, options: {
	tier: string?,
	context: string?,
	ids: { string }?,
	stopOnFailure: boolean?,
}?): string
	local opts = options or {}
	local vmContext = if RunService:IsServer() then "Server" else "Client"
	local targetContext = opts.context or vmContext
	local idFilter = buildIdSet(opts.ids)

	-- Normalize single suite vs array of suites
	local suiteList: { any } = {}
	if type(suites) == "table" then
		if type(suites.tests) == "table" then
			table.insert(suiteList, suites)
		else
			for _, s in ipairs(suites) do
				if type(s) == "table" and type(s.tests) == "table" then
					table.insert(suiteList, s)
				end
			end
		end
	end

	local activeTestId: string? = nil
	local activeTestConsoleErrors: { string } = {}
	local allErrors: { { testId: string, message: string, timestamp: number } } = {}
	local totalConsoleErrors = 0

	local logConn = LogService.MessageOut:Connect(function(message: string, messageType: Enum.MessageType)
		if messageType == Enum.MessageType.MessageError then
			totalConsoleErrors += 1
			local tid = activeTestId or "GLOBAL"
			table.insert(allErrors, {
				testId = tid,
				message = message,
				timestamp = os.clock(),
			})
			if activeTestId then
				table.insert(activeTestConsoleErrors, message)
			end
		end
	end)

	local runStart = os.clock()
	local results: { any } = {}
	local passedCount = 0
	local failedCount = 0
	local skippedCount = 0
	local totalCount = 0

	local aborted = false
	for _, suite in ipairs(suiteList) do
		if aborted then
			break
		end
		for _, test in ipairs(suite.tests) do
			if aborted then
				break
			end
			local testTier = test.tier or suite.tier or "Unknown"
			local testCtx = test.context or "Server"
			local matchesTier = (not opts.tier) or (testTier == opts.tier)
			local matchesCtx = (targetContext == "All") or (testCtx == targetContext)
			local matchesId = (not idFilter) or (idFilter[test.id] == true)

			if matchesTier and matchesCtx and matchesId then
				totalCount += 1
				activeTestId = test.id
				table.clear(activeTestConsoleErrors)

				local ctx = E2ETestRunner.CreateContext(vmContext)
				local timeoutSec = tonumber(test.timeoutSec) or 25
				ctx._setDeadline(os.clock() + timeoutSec)

				local testStart = os.clock()
				local status = "PASS"
				local errMsg: string? = nil

				local ok, rawErr = xpcall(function()
					test.run(ctx)
				end, function(err)
					if type(err) == "table" and err.__e2eSkip then
						return err
					end
					return debug.traceback(tostring(err), 2)
				end)

				ctx._runCleanups()
				task.wait(0.05) -- flush any immediate async LogService errors

				if not ok then
					if type(rawErr) == "table" and rawErr.__e2eSkip then
						status = "SKIP"
						errMsg = rawErr.reason
					else
						status = "FAIL"
						errMsg = tostring(rawErr)
					end
				elseif #activeTestConsoleErrors > 0 then
					status = "FAIL"
					errMsg = "Console error(s) during test: " .. table.concat(activeTestConsoleErrors, " | ")
				end

				if status == "PASS" then
					passedCount += 1
				elseif status == "SKIP" then
					skippedCount += 1
				else
					failedCount += 1
					table.insert(allErrors, {
						testId = test.id,
						message = errMsg or "Test failed",
						timestamp = os.clock(),
					})
				end

				table.insert(results, {
					id = test.id,
					tier = testTier,
					name = test.name,
					features = test.features,
					context = testCtx,
					status = status,
					durationMs = math.floor((os.clock() - testStart) * 1000),
					error = errMsg,
					consoleErrorCount = #activeTestConsoleErrors,
				})

				activeTestId = nil
				if status == "FAIL" and opts.stopOnFailure then
					aborted = true
				end
			end
		end
	end

	if logConn.Connected then
		logConn:Disconnect()
	end

	local report = {
		context = vmContext,
		targetContext = targetContext,
		summary = {
			total = totalCount,
			passed = passedCount,
			failed = failedCount,
			skipped = skippedCount,
			consoleErrors = totalConsoleErrors,
			durationMs = math.floor((os.clock() - runStart) * 1000),
		},
		results = results,
		errors = allErrors,
	}

	return HttpService:JSONEncode(report)
end

return E2ETestRunner
