--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local CameraController = {}
local crouchOffset = 0
local desiredCrouchOffset = 0
local baseOffset: Vector3 = Vector3.zero
local baseOffsetKnown = false

local function enforceFirstPerson()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
end

local function captureBaseOffset()
	baseOffsetKnown = false
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		baseOffset = humanoid.CameraOffset
		baseOffsetKnown = true
	end
end

function CameraController.Start()
	enforceFirstPerson()
	player.CharacterAdded:Connect(function()
		enforceFirstPerson()
		crouchOffset = 0
		desiredCrouchOffset = 0
		task.defer(captureBaseOffset)
	end)
	captureBaseOffset()
	RunService:BindToRenderStep("FrontlineFirstPerson", Enum.RenderPriority.Camera.Value - 1, function(deltaTime)
		enforceFirstPerson()
		-- Smooth crouch dip instead of an instant snap.
		local target = player:GetAttribute("Crouching") == true and 1.1 or 0
		desiredCrouchOffset = target
		crouchOffset += (desiredCrouchOffset - crouchOffset) * math.min(1, deltaTime * 12)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and baseOffsetKnown then
			humanoid.CameraOffset = baseOffset + Vector3.new(0, -crouchOffset, 0)
		end
	end)
end

return CameraController
