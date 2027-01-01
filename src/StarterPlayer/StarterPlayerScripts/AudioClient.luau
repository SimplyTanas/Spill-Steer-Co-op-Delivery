--!strict
-- StarterPlayerScripts/AudioClient.luau
-- Modern Roblox Audio API wrapper (AudioPlayer -> Wire -> AudioDeviceOutput) for UI & callout SFX.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local AudioClient = {}

local container: Folder? = nil
local deviceOutput: AudioDeviceOutput? = nil
local players: { [string]: AudioPlayer } = {}

local function ensureGraph()
	if container and container.Parent then
		return
	end
	local existing = SoundService:FindFirstChild("SpillSteerAudio")
	if existing and existing:IsA("Folder") then
		container = existing
	else
		local f = Instance.new("Folder")
		f.Name = "SpillSteerAudio"
		f.Parent = SoundService
		container = f
	end

	local out = (container :: Folder):FindFirstChildOfClass("AudioDeviceOutput")
	if not out then
		out = Instance.new("AudioDeviceOutput")
		out.Name = "MainOutput"
		out.Parent = container
	end
	deviceOutput = out

	local defs = {
		CalloutLeft = { asset = GameConfig.AUDIO.CalloutLeft, vol = 0.7 },
		CalloutRight = { asset = GameConfig.AUDIO.CalloutRight, vol = 0.7 },
		CalloutSlow = { asset = GameConfig.AUDIO.CalloutSlow, vol = 0.8 },
		CalloutSpill = { asset = GameConfig.AUDIO.CalloutSpill, vol = 0.85 },
		SpillSplash = { asset = GameConfig.AUDIO.SpillSplash, vol = 0.65 },
		OrderAccept = { asset = GameConfig.AUDIO.OrderAccept, vol = 0.75 },
		DeliveryComplete = { asset = GameConfig.AUDIO.DeliveryComplete, vol = 0.85 },
	}

	for key, cfg in pairs(defs) do
		local ap = (container :: Folder):FindFirstChild(key) :: AudioPlayer?
		if not ap then
			local created = Instance.new("AudioPlayer")
			created.Name = key
			created.Asset = cfg.asset
			created.Volume = cfg.vol
			created.Looping = false
			created.Parent = container

			local wire = Instance.new("Wire")
			wire.Name = key .. "Wire"
			wire.SourceInstance = created
			wire.TargetInstance = deviceOutput
			wire.Parent = container
			ap = created
		end
		players[key] = ap :: AudioPlayer
	end
end

function AudioClient.Play(key: string)
	local Players = game:GetService("Players")
	if Players.LocalPlayer and Players.LocalPlayer:GetAttribute("SfxMuted") == true then
		return
	end
	ensureGraph()
	local ap = players[key]
	if not ap then
		return
	end
	pcall(function()
		ap.TimePosition = 0
		ap:Play()
	end)
end

function AudioClient.PlayCallout(calloutId: string)
	if calloutId == "LEFT" then
		AudioClient.Play("CalloutLeft")
	elseif calloutId == "RIGHT" then
		AudioClient.Play("CalloutRight")
	elseif calloutId == "SLOW" then
		AudioClient.Play("CalloutSlow")
	elseif calloutId == "SPILL" then
		AudioClient.Play("CalloutSpill")
	else
		AudioClient.Play("CalloutLeft")
	end
end

ensureGraph()

return AudioClient
