--!strict
-- StarterPlayerScripts/BowlVisuals.client.luau
-- Realistic 3D visual physics:
--   * 2D Tray roll + pitch + vertical SpeedBump jounce bounce
--   * Independent liquid broth slosh wave tilting inside the bowl
--   * Wind-swept steam opposite bike velocity
--   * Ballistic golden broth droplets flying over spill rim -> wet Pho puddles on road
--   * Water spray behind rear wheel on wet puddles (hydroplaning!)
--   * Dynamic camera FOV & micro-shake on speed/bumps/collisions/spills

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local AudioClient = require(script.Parent:WaitForChild("AudioClient"))

local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local chassis = bike:WaitForChild("Chassis") :: BasePart
local trayPivot = bike:WaitForChild("TrayPivot") :: BasePart
local trayWeld = trayPivot:WaitForChild("TrayWeld") :: Weld
local brothSurface = bike:WaitForChild("BrothSurface") :: BasePart
local brothWeld = brothSurface:WaitForChild("BrothWeld") :: Weld
local steamEmitter = brothSurface:WaitForChild("SteamEmitter") :: ParticleEmitter
local splashEmitter = brothSurface:WaitForChild("SplashEmitter") :: ParticleEmitter

-- Rear-wheel puddle hydroplane spray emitter
local rearWheel = bike:FindFirstChild("RearWheel") :: BasePart?
local sprayEmitter: ParticleEmitter? = nil
if rearWheel then
	local existingSpray = rearWheel:FindFirstChild("HydroSprayEmitter")
	if existingSpray and existingSpray:IsA("ParticleEmitter") then
		sprayEmitter = existingSpray
	else
		local sp = Instance.new("ParticleEmitter")
		sp.Name = "HydroSprayEmitter"
		sp.Color = ColorSequence.new(Color3.fromRGB(185, 224, 248))
		sp.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1.0) })
		sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0.65) })
		sp.Lifetime = NumberRange.new(0.25, 0.5)
		sp.Speed = NumberRange.new(5, 10)
		sp.Acceleration = Vector3.new(0, -24, 0)
		sp.SpreadAngle = Vector2.new(35, 35)
		sp.Rate = 0
		sp.Parent = rearWheel
		sprayEmitter = sp
	end
end

-- Ephemeral folder for visual spilled broth puddles & droplets (capped for steady 60 FPS)
local fxFolder = workspace:FindFirstChild("PhoSpillFX") :: Folder?
if not fxFolder then
	local f = Instance.new("Folder")
	f.Name = "PhoSpillFX"
	f.Parent = workspace
	fxFolder = f
end
local activePuddles: { Part } = {}
local MAX_PUDDLES = 18

local puddleRayParams = RaycastParams.new()
puddleRayParams.FilterType = Enum.RaycastFilterType.Exclude

local BASE_TRAY_C0 = trayWeld.C0
local BASE_BROTH_C0 = brothWeld.C0
local HOT_BROTH = Color3.fromRGB(232, 168, 52)
local COLD_BROTH = Color3.fromRGB(168, 128, 72)

local visRoll, visPitch, visBounce = 0, 0, 0
local visSloshX, visSloshZ = 0, 0
local lastIntegrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
local lastSplashAudio = 0
local lastDropletTime = 0
local camShake = 0
local lastReason = "None"
local localPlayer = Players.LocalPlayer

local function spawnBrothPuddle(worldPos: Vector3)
	if not fxFolder then return end
	local exclude: { Instance } = { bike, fxFolder }
	if localPlayer and localPlayer.Character then table.insert(exclude, localPlayer.Character) end
	puddleRayParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(worldPos + Vector3.new(0, 1.5, 0), Vector3.new(0, -8, 0), puddleRayParams)
	if not hit then return end

	local puddle = Instance.new("Part")
	puddle.Name = "BrothPuddle"
	local diam = 1.0 + math.random() * 1.15
	puddle.Size = Vector3.new(0.05, diam, diam)
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Color = Color3.fromRGB(224, 152, 28)
	puddle.Material = Enum.Material.SmoothPlastic
	puddle.Transparency = 0.14
	puddle.Reflectance = 0.12
	puddle.Anchored = true
	puddle.CanCollide = false
	puddle.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, math.random() * math.pi, math.rad(90))
	puddle.Parent = fxFolder

	table.insert(activePuddles, puddle)
	if #activePuddles > MAX_PUDDLES then
		local old = table.remove(activePuddles, 1)
		if old and old.Parent then old:Destroy() end
	end
	Debris:AddItem(puddle, 12)
end

local function spawnBallisticDroplets(dirX: number, dirZ: number, count: number)
	if not fxFolder then return end
	local origin = brothSurface.Position + Vector3.new(0, 0.35, 0)
	local cf = chassis.CFrame
	local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	local flatRight = flatLook:Cross(Vector3.yAxis).Unit
	local spillWorld = flatRight * dirX - flatLook * dirZ
	if spillWorld.Magnitude < 0.05 then spillWorld = flatRight end
	spillWorld = spillWorld.Unit

	local bikeVel = chassis.AssemblyLinearVelocity
	for i = 1, count do
		local drop = Instance.new("Part")
		drop.Name = "BrothDrop"
		local sz = 0.16 + math.random() * 0.14
		drop.Size = Vector3.new(sz, sz, sz)
		drop.Shape = Enum.PartType.Ball
		drop.Color = Color3.fromRGB(232, 174, 58)
		drop.Material = Enum.Material.SmoothPlastic
		drop.CanCollide = false
		drop.Anchored = false
		drop.Massless = true
		drop.Position = origin + spillWorld * 0.75 + Vector3.new((math.random() - 0.5) * 0.25, 0, (math.random() - 0.5) * 0.25)
		drop.AssemblyLinearVelocity = bikeVel * 0.55 + spillWorld * (4 + math.random() * 5) + Vector3.new(0, 3.5 + math.random() * 3.5, 0)
		drop.Parent = fxFolder
		Debris:AddItem(drop, 0.9)
		if i == 1 then
			-- Place wet puddle where the first spilled splash arcs down onto the road
			task.delay(0.28, function()
				spawnBrothPuddle(origin + spillWorld * 2.2)
			end)
		end
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	local cDt = math.min(dt, 0.08)
	local roll = (bike:GetAttribute("TrayRoll") or bike:GetAttribute(NetContract.BikeAttributes.TrayTilt) or 0) :: number
	local pitch = (bike:GetAttribute("TrayPitch") or 0) :: number
	local sloshX = (bike:GetAttribute("SloshX") or roll) :: number
	local sloshZ = (bike:GetAttribute("SloshZ") or 0) :: number
	local bounceY = (bike:GetAttribute("TrayBounce") or 0) :: number
	local spillDirX = (bike:GetAttribute("SpillDirX") or 1) :: number
	local spillDirZ = (bike:GetAttribute("SpillDirZ") or 0) :: number
	local integrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
	local temp = (bike:GetAttribute(NetContract.BikeAttributes.PhoTemperature) or 100) :: number
	local speed = (bike:GetAttribute(NetContract.BikeAttributes.CurrentSpeed) or 0) :: number
	local onPuddle = bike:GetAttribute("OnPuddle") == true
	local reason = (bike:GetAttribute(NetContract.BikeAttributes.LastDisturbanceReason) or "None") :: string

	-- 1) Smooth 2D tray roll + pitch + vertical SpeedBump jounce!
	local alpha = math.min(1, cDt * 18)
	visRoll += (roll - visRoll) * alpha
	visPitch += (pitch - visPitch) * alpha
	visBounce += (bounceY - visBounce) * alpha
	visSloshX += (sloshX - visSloshX) * math.min(1, cDt * 15)
	visSloshZ += (sloshZ - visSloshZ) * math.min(1, cDt * 15)

	local rollRad = math.rad(-visRoll * 26)
	local pitchRad = math.rad(-visPitch * 20)
	trayWeld.C0 = BASE_TRAY_C0 * CFrame.new(0, visBounce * 0.45, 0) * CFrame.Angles(pitchRad, 0, rollRad)

	-- 2) Independent liquid slosh surface tilted & displaced inside the porcelain bowl!
	local integFrac = math.clamp(integrity / GameConfig.INTEGRITY_START, 0, 1)
	local yDrop = (1 - integFrac) * 0.46
	local sloshRoll = math.rad(-visSloshX * 22)
	local sloshPitch = math.rad(-visSloshZ * 22)
	brothWeld.C0 = CFrame.new(visSloshX * 0.14, -yDrop, visSloshZ * 0.14)
		* CFrame.Angles(sloshPitch, 0, sloshRoll)
		* BASE_BROTH_C0
	brothSurface.Transparency = if integFrac <= 0.02 then 1 else 0.05

	-- 3) Temperature broth color & wind-swept hot steam!
	local tempFrac = math.clamp((temp - GameConfig.TEMP_MIN) / math.max(1, GameConfig.TEMP_START - GameConfig.TEMP_MIN), 0, 1)
	brothSurface.Color = COLD_BROTH:Lerp(HOT_BROTH, tempFrac)
	steamEmitter.Rate = math.floor(1 + tempFrac * 16)
	local flatLook = Vector3.new(chassis.CFrame.LookVector.X, 0, chassis.CFrame.LookVector.Z)
	if flatLook.Magnitude > 0.01 then
		steamEmitter.Acceleration = (-flatLook.Unit * (speed * 0.45)) + Vector3.new(0, 1.8, 0)
	end

	-- 4) Rear-wheel hydroplane spray on wet road puddles!
	if sprayEmitter then
		sprayEmitter.Rate = if (onPuddle and speed > 6) then math.clamp(math.floor(speed * 1.4), 10, 55) else 0
	end

	-- 5) Active spilling: ballistic broth droplets + road puddles + SplashEmitter + SFX + trauma shake
	local lost = lastIntegrity - integrity
	local now = os.clock()
	if lost > 0.15 then
		splashEmitter:Emit(math.clamp(math.ceil(lost * 3), 3, 18))
		camShake = math.min(0.6, camShake + 0.08)
		if now - lastDropletTime > 0.14 then
			lastDropletTime = now
			spawnBallisticDroplets(spillDirX, spillDirZ, math.clamp(math.ceil(lost * 1.2), 2, 4))
		end
		if localPlayer and now - lastSplashAudio > 0.35 then
			lastSplashAudio = now
			AudioClient.Play("SpillSplash")
		end
	end
	lastIntegrity = integrity

	-- Camera trauma kick on sudden disturbance change
	if reason ~= lastReason then
		if reason == "Collision" then camShake = math.min(1.0, camShake + 0.65)
		elseif reason == "SpeedBump" then camShake = math.min(0.8, camShake + 0.38)
		elseif reason == "HardBrake" then camShake = math.min(0.5, camShake + 0.18) end
		lastReason = reason
	end

	-- 6) Dynamic Camera FOV (sense of speed!) + smooth decay trauma shake while driving
	local cam = workspace.CurrentCamera
	if cam then
		local driverUid = bike:GetAttribute(NetContract.BikeAttributes.DriverUserId) or 0
		local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
		local seated = localPlayer and (driverUid == localPlayer.UserId or passengerUid == localPlayer.UserId)
		local targetFov = if seated then (70 + math.clamp(speed / GameConfig.MAX_SPEED, 0, 1) * 12) else 70
		cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, cDt * 6)

		if camShake > 0.01 and seated and (localPlayer:GetAttribute("CamShakeEnabled") ~= false) then
			local mag = camShake * camShake * 0.65
			cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * mag, (math.random() - 0.5) * mag, 0)
			camShake = math.max(0, camShake - cDt * 2.6)
		else
			camShake = math.max(0, camShake - cDt * 3.0)
		end
	end
end)
