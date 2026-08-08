--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local CameraController = {}

local function enforceFirstPerson()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
end

function CameraController.Start()
	enforceFirstPerson()
	player.CharacterAdded:Connect(enforceFirstPerson)
	RunService:BindToRenderStep("FrontlineFirstPerson", Enum.RenderPriority.Camera.Value - 1, enforceFirstPerson)
end

return CameraController
