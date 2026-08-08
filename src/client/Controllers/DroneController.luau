--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local DroneConfig = require(ReplicatedStorage.Shared.Config.DroneConfig)

local player = Players.LocalPlayer
local network = ReplicatedStorage:WaitForChild(Protocol.Folder)
local request = network:WaitForChild(Protocol.Request) :: RemoteEvent
local cosmetic = network:WaitForChild(Protocol.Cosmetic) :: RemoteEvent

local DroneController = {}
local drone: Model? = nil
local controlling = false
local pressed: { [Enum.KeyCode]: boolean } = {}
local lastSent = 0

local function value(positive: Enum.KeyCode, negative: Enum.KeyCode): number
	return (pressed[positive] and 1 or 0) - (pressed[negative] and 1 or 0)
end

local function endControl()
	controlling = false
	drone = nil
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then camera.CameraSubject = humanoid end
	end
end

function DroneController.Start()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "Drone.Started" and typeof(payload) == "table" and typeof(payload.Drone) == "Instance" and payload.Drone:IsA("Model") then
			drone = payload.Drone
			controlling = true
			local camera = Workspace.CurrentCamera
			if camera then camera.CameraType = Enum.CameraType.Scriptable end
		elseif effect == "Drone.Ended" then
			endControl()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.Q and not controlling then
			request:FireServer(Protocol.DroneLaunch, {})
		elseif controlling then
			pressed[input.KeyCode] = true
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.X then request:FireServer(Protocol.DroneDetonate, {}) end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		pressed[input.KeyCode] = nil
	end)
	RunService.RenderStepped:Connect(function()
		if not controlling or not drone or not drone.Parent then return end
		local core = drone.PrimaryPart
		local camera = Workspace.CurrentCamera
		if core and camera then camera.CFrame = core.CFrame * CFrame.new(0, 0.16, -0.32) end
		if os.clock() - lastSent >= 1 / DroneConfig.InputRate then
			lastSent = os.clock()
			request:FireServer(Protocol.DroneInput, {
				Throttle = value(Enum.KeyCode.W, Enum.KeyCode.S),
				Yaw = value(Enum.KeyCode.D, Enum.KeyCode.A),
				Pitch = value(Enum.KeyCode.E, Enum.KeyCode.C),
				Timestamp = Workspace:GetServerTimeNow(),
			})
		end
	end)
end

return DroneController
