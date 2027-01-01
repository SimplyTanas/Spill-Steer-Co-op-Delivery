--!strict
-- ReplicatedStorage/Shared/NetContract.luau
-- Canonical RemoteEvents, Attribute keys, Enums, and idempotent EnsureRemotes/EnsureGameState helpers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type OrderPhase = "Idle" | "InTransit" | "Delivered"
export type CalloutId = "LEFT" | "RIGHT" | "SLOW" | "SPILL"
export type OrderActionType = "AcceptOrder" | "DeliverOrder" | "RestartRun"
export type DisturbanceReason = "None" | "HardBrake" | "SharpTurn" | "SpeedBump" | "Collision"

export type RemotesMap = {
	PassengerBalanceInput: UnreliableRemoteEvent,
	TogglePhone: RemoteEvent,
	TriggerCallout: RemoteEvent,
	CalloutBroadcast: RemoteEvent,
	DriverHorn: RemoteEvent,
	OrderAction: RemoteEvent,
	DeliveryResult: RemoteEvent,
	ResetBikeUpright: RemoteEvent,
}

local NetContract = {}

NetContract.REMOTES_FOLDER_NAME = "Remotes"
NetContract.GAMESTATE_FOLDER_NAME = "GameState"

NetContract.RemoteNames = {
	PassengerBalanceInput = "PassengerBalanceInput",
	TogglePhone = "TogglePhone",
	TriggerCallout = "TriggerCallout",
	CalloutBroadcast = "CalloutBroadcast",
	DriverHorn = "DriverHorn",
	OrderAction = "OrderAction",
	DeliveryResult = "DeliveryResult",
	ResetBikeUpright = "ResetBikeUpright",
}

NetContract.RemoteSpecs = {
	{ name = "PassengerBalanceInput", className = "UnreliableRemoteEvent" },
	{ name = "TogglePhone", className = "RemoteEvent" },
	{ name = "TriggerCallout", className = "RemoteEvent" },
	{ name = "CalloutBroadcast", className = "RemoteEvent" },
	{ name = "DriverHorn", className = "RemoteEvent" },
	{ name = "OrderAction", className = "RemoteEvent" },
	{ name = "DeliveryResult", className = "RemoteEvent" },
	{ name = "ResetBikeUpright", className = "RemoteEvent" },
}

NetContract.GameStateAttributes = {
	OrderPhase = "OrderPhase",
	OrderStartTime = "OrderStartTime",
	ElapsedTime = "ElapsedTime",
	SoloModeActive = "SoloModeActive",
}

NetContract.GameStateDefaults = {
	OrderPhase = "Idle",
	OrderStartTime = 0,
	ElapsedTime = 0,
	SoloModeActive = false,
}

NetContract.BikeAttributes = {
	DriverUserId = "DriverUserId",
	PassengerUserId = "PassengerUserId",
	TrayTilt = "TrayTilt",
	PhoIntegrity = "PhoIntegrity",
	PhoTemperature = "PhoTemperature",
	PhoneOpen = "PhoneOpen",
	CurrentSpeed = "CurrentSpeed",
	LastDisturbanceReason = "LastDisturbanceReason",
}

NetContract.BikeDefaults = {
	DriverUserId = 0,
	PassengerUserId = 0,
	TrayTilt = 0,
	PhoIntegrity = 100,
	PhoTemperature = 100,
	PhoneOpen = false,
	CurrentSpeed = 0,
	LastDisturbanceReason = "None",
}

NetContract.CourseAttributes = {
	CourseBoundsMin = "CourseBoundsMin",
	CourseBoundsMax = "CourseBoundsMax",
}

NetContract.OrderPhase = {
	Idle = "Idle" :: OrderPhase,
	InTransit = "InTransit" :: OrderPhase,
	Delivered = "Delivered" :: OrderPhase,
}

NetContract.CalloutId = {
	LEFT = "LEFT" :: CalloutId,
	RIGHT = "RIGHT" :: CalloutId,
	SLOW = "SLOW" :: CalloutId,
	SPILL = "SPILL" :: CalloutId,
}

NetContract.OrderActionType = {
	AcceptOrder = "AcceptOrder" :: OrderActionType,
	DeliverOrder = "DeliverOrder" :: OrderActionType,
	RestartRun = "RestartRun" :: OrderActionType,
}

NetContract.DisturbanceReason = {
	None = "None" :: DisturbanceReason,
	HardBrake = "HardBrake" :: DisturbanceReason,
	SharpTurn = "SharpTurn" :: DisturbanceReason,
	SpeedBump = "SpeedBump" :: DisturbanceReason,
	Collision = "Collision" :: DisturbanceReason,
}

local function isAuthoritativeContext(): boolean
	return RunService:IsServer() or not RunService:IsRunning()
end

function NetContract.EnsureRemotes(): (Folder, RemotesMap)
	local folder: Folder
	if isAuthoritativeContext() then
		local existing = ReplicatedStorage:FindFirstChild(NetContract.REMOTES_FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			if existing then
				existing:Destroy()
			end
			local created = Instance.new("Folder")
			created.Name = NetContract.REMOTES_FOLDER_NAME
			created.Parent = ReplicatedStorage
			folder = created
		end

		for _, spec in ipairs(NetContract.RemoteSpecs) do
			local remote = folder:FindFirstChild(spec.name)
			if remote and remote.ClassName ~= spec.className then
				remote:Destroy()
				remote = nil
			end
			if not remote then
				local createdRemote = Instance.new(spec.className)
				createdRemote.Name = spec.name
				createdRemote.Parent = folder
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild(NetContract.REMOTES_FOLDER_NAME, 15) :: Folder
		for _, spec in ipairs(NetContract.RemoteSpecs) do
			folder:WaitForChild(spec.name, 15)
		end
	end

	local remotes: RemotesMap = {
		PassengerBalanceInput = folder:FindFirstChild("PassengerBalanceInput") :: UnreliableRemoteEvent,
		TogglePhone = folder:FindFirstChild("TogglePhone") :: RemoteEvent,
		TriggerCallout = folder:FindFirstChild("TriggerCallout") :: RemoteEvent,
		CalloutBroadcast = folder:FindFirstChild("CalloutBroadcast") :: RemoteEvent,
		DriverHorn = folder:FindFirstChild("DriverHorn") :: RemoteEvent,
		OrderAction = folder:FindFirstChild("OrderAction") :: RemoteEvent,
		DeliveryResult = folder:FindFirstChild("DeliveryResult") :: RemoteEvent,
		ResetBikeUpright = folder:FindFirstChild("ResetBikeUpright") :: RemoteEvent,
	}

	return folder, remotes
end

function NetContract.EnsureGameState(): Folder
	local folder: Folder
	if isAuthoritativeContext() then
		local existing = ReplicatedStorage:FindFirstChild(NetContract.GAMESTATE_FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			if existing then
				existing:Destroy()
			end
			local created = Instance.new("Folder")
			created.Name = NetContract.GAMESTATE_FOLDER_NAME
			created.Parent = ReplicatedStorage
			folder = created
		end

		for attrKey, defaultVal in pairs(NetContract.GameStateDefaults) do
			if folder:GetAttribute(attrKey) == nil then
				folder:SetAttribute(attrKey, defaultVal)
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild(NetContract.GAMESTATE_FOLDER_NAME, 15) :: Folder
	end

	return folder
end

return NetContract
