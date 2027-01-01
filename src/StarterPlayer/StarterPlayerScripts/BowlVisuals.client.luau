--!strict
-- StarterPlayerScripts/BowlVisuals.client.luau
-- Animates 3D Pho tray tilt, broth level/color, steam rate, and splash bursts from bike Attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))
local AudioClient = require(script.Parent:WaitForChild("AudioClient"))

local bike = workspace:WaitForChild(GameConfig.ZONES.BikeModel) :: Model
local trayPivot = bike:WaitForChild("TrayPivot") :: BasePart
local trayWeld = trayPivot:WaitForChild("TrayWeld") :: Weld
local brothSurface = bike:WaitForChild("BrothSurface") :: BasePart
local brothWeld = brothSurface:WaitForChild("BrothWeld") :: Weld
local steamEmitter = brothSurface:WaitForChild("SteamEmitter") :: ParticleEmitter
local splashEmitter = brothSurface:WaitForChild("SplashEmitter") :: ParticleEmitter

local BASE_TRAY_C0 = trayWeld.C0
local BASE_BROTH_C0 = brothWeld.C0
local HOT_BROTH = Color3.fromRGB(224, 162, 56)
local COLD_BROTH = Color3.fromRGB(168, 128, 72)

local visualTilt = 0
local lastIntegrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
local lastSplashAudio = 0

local localPlayer = Players.LocalPlayer

RunService.RenderStepped:Connect(function(dt: number)
	local targetTilt = (bike:GetAttribute(NetContract.BikeAttributes.TrayTilt) or 0) :: number
	local integrity = (bike:GetAttribute(NetContract.BikeAttributes.PhoIntegrity) or 100) :: number
	local temp = (bike:GetAttribute(NetContract.BikeAttributes.PhoTemperature) or 100) :: number

	-- Smooth visual follow on tray tilt (max ±28 degrees for dramatic readable wobble)
	visualTilt += (targetTilt - visualTilt) * math.min(1, dt * 16)
	local rollRad = math.rad(-visualTilt * 28)
	trayWeld.C0 = BASE_TRAY_C0 * CFrame.Angles(0, 0, rollRad)

	-- Broth height lowers smoothly as integrity drops (0.9 -> 0.42 local Y inside bowl)
	local integFrac = math.clamp(integrity / GameConfig.INTEGRITY_START, 0, 1)
	local yDrop = (1 - integFrac) * 0.46
	brothWeld.C0 = CFrame.new(0, -yDrop, 0) * BASE_BROTH_C0
	brothSurface.Transparency = if integFrac <= 0.02 then 1 else 0.05

	-- Broth color & steam rate reflect temperature
	local tempFrac = math.clamp((temp - GameConfig.TEMP_MIN) / math.max(1, GameConfig.TEMP_START - GameConfig.TEMP_MIN), 0, 1)
	brothSurface.Color = COLD_BROTH:Lerp(HOT_BROTH, tempFrac)
	steamEmitter.Rate = math.floor(1 + tempFrac * 14)

	-- Emit broth splash bursts & SFX on active spill drop
	local lost = lastIntegrity - integrity
	if lost > 0.15 then
		splashEmitter:Emit(math.clamp(math.ceil(lost * 2.5), 2, 16))
		local now = os.clock()
		if localPlayer and now - lastSplashAudio > 0.35 then
			lastSplashAudio = now
			AudioClient.Play("SpillSplash")
		end
	end
	lastIntegrity = integrity
end)
