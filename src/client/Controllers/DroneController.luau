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
local yawAxis = 0
local pitchAxis = 0
local lastSent = 0
local smoothRotation: CFrame? = nil
local fpvGui: ScreenGui? = nil

local function axis(positive: Enum.KeyCode, negative: Enum.KeyCode): number
	return (UserInputService:IsKeyDown(positive) and 1 or 0) - (UserInputService:IsKeyDown(negative) and 1 or 0)
end

local function thrust(): number
	return axis(Enum.KeyCode.W, Enum.KeyCode.S)
end

local function addBlock(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3, transparency: number)
	local block = Instance.new("Frame")
	block.Name = name
	block.AnchorPoint = Vector2.new(0.5, 0.5)
	block.Position = position
	block.Size = size
	block.BorderSizePixel = 0
	block.BackgroundColor3 = color
	block.BackgroundTransparency = transparency
	block.Parent = parent
end

local function createFpvGui(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "DroneFpv"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local overlay = Instance.new("Frame")
	overlay.Name = "AnalogOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Parent = gui
	for y = 0, 1, 1 / 72 do
		addBlock(overlay, "Scanline", UDim2.fromScale(0.5, y), UDim2.new(1, 0, 0, 1), Color3.new(0, 0, 0), 0.86)
	end
	for i = 1, 36 do
		local x = ((i * 47) % 101) / 100
		local y = ((i * 73) % 97) / 96
		local light = i % 3 == 0
		addBlock(overlay, "Static", UDim2.fromScale(x, y), UDim2.fromOffset(light and 2 or 1, 1), light and Color3.new(1, 1, 1) or Color3.new(0, 0, 0), 0.78)
	end
	addBlock(overlay, "TopVignette", UDim2.fromScale(0.5, 0.015), UDim2.new(1, 0, 0.03, 0), Color3.new(0, 0, 0), 0.35)
	addBlock(overlay, "BottomVignette", UDim2.fromScale(0.5, 0.985), UDim2.new(1, 0, 0.03, 0), Color3.new(0, 0, 0), 0.35)
	addBlock(overlay, "LeftVignette", UDim2.fromScale(0.01, 0.5), UDim2.new(0.02, 0, 1, 0), Color3.new(0, 0, 0), 0.4)
	addBlock(overlay, "RightVignette", UDim2.fromScale(0.99, 0.5), UDim2.new(0.02, 0, 1, 0), Color3.new(0, 0, 0), 0.4)

	local silhouette = Instance.new("Frame")
	silhouette.Name = "CentralAirframe"
	silhouette.Size = UDim2.fromScale(1, 1)
	silhouette.BackgroundTransparency = 1
	silhouette.Parent = gui
	addBlock(silhouette, "HorizontalBody", UDim2.fromScale(0.5, 0.83), UDim2.fromScale(0.34, 0.035), Color3.fromRGB(18, 20, 17), 0.08)
	addBlock(silhouette, "VerticalStem", UDim2.fromScale(0.5, 0.925), UDim2.fromScale(0.055, 0.18), Color3.fromRGB(18, 20, 17), 0.04)
	return gui
end

local function endControl(cameraCFrame: CFrame?)
	controlling = false
	yawAxis = 0
	pitchAxis = 0
	smoothRotation = nil
	drone = nil
	if fpvGui then
		fpvGui.Enabled = false
	end
	local camera = Workspace.CurrentCamera
	if camera and cameraCFrame then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cameraCFrame
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
			task.delay(0.1, function()
				if player.Character and player.Character:FindFirstChildOfClass("Humanoid") then
					camera.CameraType = Enum.CameraType.Custom
				end
			end)
		end
	else
		camera.CameraType = Enum.CameraType.Custom
		if camera then
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				camera.CameraSubject = humanoid
			end
		end
	end
end

function DroneController.Start()
	fpvGui = createFpvGui()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
			if effect == "Drone.Started" and typeof(payload) == "table" and typeof(payload.Drone) == "Instance" and payload.Drone:IsA("Model") then
				drone = payload.Drone :: Model
				controlling = true
				yawAxis = 0
				pitchAxis = 0
				if fpvGui then fpvGui.Enabled = true end
				local camera = Workspace.CurrentCamera
				if camera then camera.CameraType = Enum.CameraType.Scriptable end
			elseif effect == "Drone.Ended" then
						endControl(typeof(payload) == "table" and payload.CameraCFrame or nil) -- Use drone's CFrame for camera orientation
					end
		end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if not controlling or processed or input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		yawAxis = math.clamp(yawAxis - input.Delta.X * DroneConfig.MouseRateSensitivity, -1, 1)
		pitchAxis = math.clamp(pitchAxis - input.Delta.Y * DroneConfig.MouseRateSensitivity, -1, 1)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.F then
			if controlling then
				request:FireServer(Protocol.DroneToggle, { PreserveOrientation = true })
			else
				request:FireServer(Protocol.DroneToggle, {})
			end
		elseif input.KeyCode == Enum.KeyCode.X then
			request:FireServer(Protocol.DroneDetonate, {})
		end
	end)

	RunService.RenderStepped:Connect(function(deltaTime)
		if not controlling or not drone or not drone.Parent then return end
		local core = drone.PrimaryPart
		local camera = Workspace.CurrentCamera
		if core and camera then
			local cameraMount = core.CFrame * CFrame.new(0, 0.16, -0.32)
			local targetRotation = cameraMount.Rotation
			local alpha = 1 - math.exp(-DroneConfig.CameraSmoothing * deltaTime)
			smoothRotation = (smoothRotation or targetRotation):Lerp(targetRotation, alpha)
			-- Position is hard-locked to the rendered Core; only orientation is smoothed.
			camera.CFrame = CFrame.new(cameraMount.Position) * smoothRotation.Rotation
		end
		local decay = math.exp(-DroneConfig.MouseStickDecay * deltaTime)
		yawAxis *= decay
		pitchAxis *= decay
		if os.clock() - lastSent >= 1 / DroneConfig.InputRate then
			lastSent = os.clock()
			request:FireServer(Protocol.DroneInput, {
				Thrust = thrust(),
				Pitch = pitchAxis,
				Yaw = yawAxis,
				Timestamp = Workspace:GetServerTimeNow(),
			})
		end
	end)
end

return DroneController
