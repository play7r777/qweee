--!strict

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DroneConfig = require(ReplicatedStorage.Shared.Config.DroneConfig)
local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

type Controls = { Throttle: number, Yaw: number, Pitch: number }
type Session = {
	Model: Model,
	Core: BasePart,
	Owner: Player,
	Orientation: CFrame,
	Speed: number,
	Controls: Controls,
	Age: number,
}

local DroneService = {}
local sessions: { [Player]: Session } = {}
local SecurityService
local PlayerStateService
local ExplosionService
local NetworkService

local function droneFolder(): Folder
	local existing = Workspace:FindFirstChild("ActiveDrones")
	if existing and existing:IsA("Folder") then return existing end
	local folder = Instance.new("Folder")
	folder.Name = "ActiveDrones"
	folder.Parent = Workspace
	return folder
end

local function finish(player: Player, explode: boolean)
	local session = sessions[player]
	if not session then return end
	sessions[player] = nil
	if explode and session.Core.Parent then
		ExplosionService.Explode(session.Core.Position, DroneConfig.ExplosionDamage, DroneConfig.ExplosionRadius, player, "FPVDrone")
	end
	if session.Model.Parent then session.Model:Destroy() end
	PlayerStateService.SetCombatState(player, "Normal")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 16
		humanoid.JumpPower = 50
	end
	NetworkService.FireClient(player, "Drone.Ended", {})
end

local function createDrone(player: Player): Session?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return nil end
	local model = Instance.new("Model")
	model.Name = "Drone_" .. tostring(player.UserId)
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(1.0, 0.42, 1.0)
	core.Color = Color3.fromRGB(55, 64, 49)
	core.Material = Enum.Material.Metal
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CFrame = CFrame.lookAt(root.Position + root.CFrame.LookVector * DroneConfig.LaunchDistance + Vector3.new(0, 2, 0), root.Position + root.CFrame.LookVector * 10)
	core.Parent = model
	for _, offset in ipairs({ Vector3.new(0.75, 0, 0.75), Vector3.new(-0.75, 0, 0.75), Vector3.new(0.75, 0, -0.75), Vector3.new(-0.75, 0, -0.75) }) do
		local arm = Instance.new("Part")
		arm.Name = "Rotor"
		arm.Size = Vector3.new(0.18, 0.08, 0.95)
		arm.Anchored = true
		arm.CanCollide = false
		arm.CanQuery = false
		arm.Material = Enum.Material.Metal
		arm.Color = Color3.fromRGB(35, 35, 32)
		arm.CFrame = core.CFrame * CFrame.new(offset)
		arm.Parent = model
	end
	model.PrimaryPart = core
	model.Parent = droneFolder()
	CollectionService:AddTag(model, "FPVDrone")
	return { Model = model, Core = core, Owner = player, Orientation = core.CFrame, Speed = 0, Controls = { Throttle = 0, Yaw = 0, Pitch = 0 }, Age = 0 }
end

local function launch(player: Player)
	if sessions[player] or (player:GetAttribute("DroneCharges") or 0) <= 0 then return end
	if not SecurityService.Consume(player, "drone.launch", 2, 2) or not PlayerStateService.IsAlive(player) then return end
	local session = createDrone(player)
	if not session then return end
	sessions[player] = session
	player:SetAttribute("DroneCharges", 0)
	PlayerStateService.SetCombatState(player, "ControllingDrone")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then humanoid.WalkSpeed = 0; humanoid.JumpPower = 0 end
	NetworkService.FireClient(player, "Drone.Started", { Drone = session.Model })
end

local function input(player: Player, payload: any)
	local session = sessions[player]
	if not session or typeof(payload) ~= "table" or not SecurityService.Consume(player, "drone.input", DroneConfig.InputRate, 1) then return end
	if not SecurityService.ValidateTimestamp(payload.Timestamp, 1.0) then return end
	local throttle = SecurityService.ValidateUnitInterval(payload.Throttle)
	local yaw = SecurityService.ValidateUnitInterval(payload.Yaw)
	local pitch = SecurityService.ValidateUnitInterval(payload.Pitch)
	if not throttle or not yaw or not pitch then return end
	session.Controls = { Throttle = throttle, Yaw = yaw, Pitch = pitch }
end

function DroneService.Init(networkService, securityService, playerStateService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.DroneLaunch, function(player) launch(player) end)
	NetworkService.Bind(Protocol.DroneInput, input)
	NetworkService.Bind(Protocol.DroneDetonate, function(player)
		if SecurityService.Consume(player, "drone.detonate", 2, 1) then finish(player, true) end
	end)
	RunService.Heartbeat:Connect(function(deltaTime)
		for player, session in pairs(sessions) do
			if not session.Core.Parent then
				finish(player, false)
				continue
			end
			session.Age += deltaTime
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if session.Age > DroneConfig.Lifetime or not root or not root:IsA("BasePart") or (root.Position - session.Core.Position).Magnitude > DroneConfig.ControlRange then
				finish(player, false)
				continue
			end
			local turn = math.rad(DroneConfig.TurnRate) * deltaTime
			session.Orientation = session.Orientation * CFrame.Angles(-session.Controls.Pitch * turn, session.Controls.Yaw * turn, 0)
			session.Speed = math.clamp(session.Speed + session.Controls.Throttle * DroneConfig.Acceleration * deltaTime, 0, DroneConfig.MaxSpeed)
			local displacement = session.Orientation.LookVector * session.Speed * deltaTime
			local parameters = RaycastParams.new()
			parameters.FilterType = Enum.RaycastFilterType.Exclude
			parameters.FilterDescendantsInstances = { player.Character :: Model, session.Model }
			local hit = Workspace:Raycast(session.Core.Position, displacement, parameters)
			if hit then
				session.Core.Position = hit.Position
				finish(player, true)
			else
				local nextPosition = session.Core.Position + displacement
				session.Model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + session.Orientation.LookVector))
			end
		end
	end)
end

return DroneService
