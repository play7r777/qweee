--!strict

-- FPV control surface: the mouse *is* the drone's camera, and W/S are the only
-- movement inputs.  Look angles are tracked locally and applied to the camera on
-- the frame they are read, so aiming never waits on a round trip; the same
-- absolute angles are sent to the server, which mirrors them onto the hull.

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
local yaw = 0
local pitch = 0
local lastSent = 0

local PITCH_LIMIT = math.rad(DroneConfig.PitchLimit)

local function throttle(): number
	local forward = UserInputService:IsKeyDown(Enum.KeyCode.W) and 1 or 0
	local backward = UserInputService:IsKeyDown(Enum.KeyCode.S) and 1 or 0
	return forward - backward
end

local function endControl()
	controlling = false
	drone = nil
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

-- Picking the look angles back up from the hull means re-entering a parked drone
-- keeps facing wherever it was left, with no snap on the first mouse movement.
local function adoptOrientation(core: BasePart)
	local x, y = core.CFrame:ToEulerAnglesYXZ()
	pitch = math.clamp(x, -PITCH_LIMIT, PITCH_LIMIT)
	yaw = y
end

function DroneController.Start()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "Drone.Started" and typeof(payload) == "table" and typeof(payload.Drone) == "Instance" and payload.Drone:IsA("Model") then
			local model = payload.Drone :: Model
			drone = model
			controlling = true
			local core = model.PrimaryPart
			if core then
				adoptOrientation(core)
			end
			local camera = Workspace.CurrentCamera
			if camera then
				camera.CameraType = Enum.CameraType.Scriptable
			end
		elseif effect == "Drone.Ended" then
			endControl()
		end
	end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if not controlling or processed or input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		-- Same sign convention as the first-person camera: moving the mouse right
		-- turns right, moving it forward pitches the nose up.  Yaw is wrapped so a
		-- long session of spinning cannot drift it out of the server's accepted
		-- angle range.
		yaw = (yaw - input.Delta.X * DroneConfig.LookSensitivity + math.pi) % (math.pi * 2) - math.pi
		pitch = math.clamp(pitch - input.Delta.Y * DroneConfig.LookSensitivity, -PITCH_LIMIT, PITCH_LIMIT)
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		-- F launches and parks; Q and E are the lean keys now.
		if input.KeyCode == Enum.KeyCode.F then
			if controlling then
				request:FireServer(Protocol.DroneExit, {})
			else
				request:FireServer(Protocol.DroneLaunch, {})
			end
		elseif input.KeyCode == Enum.KeyCode.X then
			-- Works while flying and after parking, so a drone resting on the
			-- ground is never stranded.
			request:FireServer(Protocol.DroneDetonate, {})
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not controlling or not drone or not drone.Parent then
			return
		end
		local core = drone.PrimaryPart
		local camera = Workspace.CurrentCamera
		if core and camera then
			-- Position follows the replicated hull, orientation follows the mouse
			-- directly, so the view never lags a network tick behind the aim.
			camera.CFrame = CFrame.new(core.Position) * CFrame.fromEulerAnglesYXZ(pitch, yaw, 0) * CFrame.new(0, 0.16, -0.32)
		end
		if os.clock() - lastSent >= 1 / DroneConfig.InputRate then
			lastSent = os.clock()
			request:FireServer(Protocol.DroneInput, {
				Throttle = throttle(),
				Yaw = yaw,
				Pitch = pitch,
				Timestamp = Workspace:GetServerTimeNow(),
			})
		end
	end)
end

return DroneController
