--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

type Handler = (Player, any) -> ()

local NetworkService = {}
local handlers: { [string]: Handler } = {}
local requestRemote: RemoteEvent
local cosmeticRemote: RemoteEvent

local function remote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local created = Instance.new("RemoteEvent")
	created.Name = name
	created.Parent = parent
	return created
end

function NetworkService.Init()
	local folder = ReplicatedStorage:FindFirstChild(Protocol.Folder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Protocol.Folder
		folder.Parent = ReplicatedStorage
	end
	requestRemote = remote(folder, Protocol.Request)
	cosmeticRemote = remote(folder, Protocol.Cosmetic)
	requestRemote.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if typeof(action) ~= "string" or #action > 48 then
			return
		end
		local handler = handlers[action]
		if not handler then
			warn("[Network] Unknown action from " .. player.Name .. ": " .. action)
			return
		end
		local ok, err = pcall(handler, player, payload)
		if not ok then
			warn("[Network] " .. action .. " failed: " .. tostring(err))
		end
	end)
end

function NetworkService.Bind(action: string, handler: Handler)
	assert(handlers[action] == nil, "Duplicate network action: " .. action)
	handlers[action] = handler
end

function NetworkService.FireClient(player: Player, effect: string, payload: any)
	cosmeticRemote:FireClient(player, effect, payload)
end

function NetworkService.FireAll(effect: string, payload: any)
	cosmeticRemote:FireAllClients(effect, payload)
end

return NetworkService
