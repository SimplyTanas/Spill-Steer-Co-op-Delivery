--!strict
-- ServerScriptService/CalloutServer.server.luau
-- Validates and broadcasts the 4 Vietnamese Quick Callouts with cooldown & role checks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetContract = require(Shared:WaitForChild("NetContract"))

local _, remotes = NetContract.EnsureRemotes()
local gameState = NetContract.EnsureGameState()
local bike = workspace:WaitForChild("DeliveryBike") :: Model

local lastCalloutByPlayer: { [number]: number } = {}

remotes.TriggerCallout.OnServerEvent:Connect(function(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.calloutId) ~= "string" then
		return
	end

	local calloutDef = GameConfig.CALLOUTS[payload.calloutId]
	if not calloutDef then
		return
	end

	local soloActive = gameState:GetAttribute(NetContract.GameStateAttributes.SoloModeActive) == true
	local passengerUid = bike:GetAttribute(NetContract.BikeAttributes.PassengerUserId) or 0
	if not soloActive and passengerUid ~= 0 and player.UserId ~= passengerUid then
		return
	end

	local now = os.clock()
	local prev = lastCalloutByPlayer[player.UserId] or 0
	if now - prev < GameConfig.CALLOUT_COOLDOWN_SEC then
		return
	end
	lastCalloutByPlayer[player.UserId] = now

	remotes.CalloutBroadcast:FireAllClients({
		calloutId = calloutDef.id,
		text = calloutDef.text,
		senderName = player.DisplayName,
		timestamp = now,
	})
end)
