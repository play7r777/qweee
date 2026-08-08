--!strict

local CollectionService = game:GetService("CollectionService")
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
	Controlling: boolean,
	Parked: boolean,
}

local DroneService = {}
local sessions: { [Player]: Session } = {}
local lastToggleAt: { [Player]: number } = {}
local SecurityService
local PlayerStateService
local ExplosionService
local NetworkService

local function droneFolder(): Folder
	local existing = Workspace:FindFirstChild("ActiveDrones")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ActiveDrones"
	folder.Parent = Workspace
	return folder
end

local function restorePlayer(player: Player)
	PlayerStateService.SetCombatState(player, "Normal")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 16
		humanoid.JumpPower = 50
	end
end

local function stopControlling(session: Session, parked: boolean)
	if not session.Controlling then
		return
	end
	session.Controlling = false
	session.Parked = parked
	session.Speed = 0
	session.Controls = { Throttle = 0, Yaw = 0, Pitch = 0 }
	restorePlayer(session.Owner)
	NetworkService.FireClient(session.Owner, "Drone.Ended", { Parked = parked })
end

local function destroySession(session: Session, attacker: Player?, explode: boolean)
	if sessions[session.Owner] ~= session then
		return
	end
	sessions[session.Owner] = nil
	if session.Controlling then
		restorePlayer(session.Owner)
		NetworkService.FireClient(session.Owner, "Drone.Ended", { Destroyed = true })
	end
	if explode and session.Core.Parent then
		ExplosionService.Explode(session.Core.Position, DroneConfig.ExplosionDamage, DroneConfig.ExplosionRadius, attacker or session.Owner, "FPVDrone")
	end
	if session.Model.Parent then
		session.Model:Destroy()
	end
end

local function createDrone(player: Player): Session?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Drone_" .. tostring(player.UserId)
	model:SetAttribute("OwnerUserId", player.UserId)
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(1.0, 0.42, 1.0)
	core.Color = Color3.fromRGB(55, 64, 49)
	core.Material = Enum.Material.Metal
	core.Anchored = true
	core.CanCollide = false
	core.CanTouch = false
	core.CanQuery = true
	core.CFrame = CFrame.lookAt(root.Position + root.CFrame.LookVector * DroneConfig.LaunchDistance + Vector3.new(0, 2, 0), root.Position + root.CFrame.LookVector * 10)
	core.Parent = model
	for _, offset in ipairs({ Vector3.new(0.75, 0, 0.75), Vector3.new(-0.75, 0, 0.75), Vector3.new(0.75, 0, -0.75), Vector3.new(-0.75, 0, -0.75) }) do
		local arm = Instance.new("Part")
		arm.Name = "Rotor"
		arm.Size = Vector3.new(0.18, 0.08, 0.95)
		arm.Anchored = true
		arm.CanCollide = false
		arm.CanTouch = false
		arm.CanQuery = true
		arm.Material = Enum.Material.Metal
		arm.Color = Color3.fromRGB(35, 35, 32)
		arm.CFrame = core.CFrame * CFrame.new(offset)
		arm.Parent = model
	end
	model.PrimaryPart = core
	model.Parent = droneFolder()
	CollectionService:AddTag(model, "FPVDrone")
	return {
		Model = model,
		Core = core,
		Owner = player,
		Orientation = core.CFrame,
		Speed = 0,
		Controls = { Throttle = 0, Yaw = 0, Pitch = 0 },
		Age = 0,
		Controlling = true,
		Parked = false,
	}
end

local function beginControl(session: Session)
	session.Controlling = true
	session.Parked = false
	PlayerStateService.SetCombatState(session.Owner, "ControllingDrone")
	local humanoid = session.Owner.Character and session.Owner.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	end
	NetworkService.FireClient(session.Owner, "Drone.Started", { Drone = session.Model })
	NetworkService.FireAll("Sound", { Cue = "Drone.Launch", Position = session.Core.Position })
end

local function launchOrReenter(player: Player)
	if not PlayerStateService.IsAlive(player) or not SecurityService.Consume(player, "drone.launch", 2, 1) then
		return
	end
	if os.clock() - (lastToggleAt[player] or -math.huge) < DroneConfig.ToggleCooldown then
		return
	end
	local existing = sessions[player]
	if existing then
		if existing.Controlling or not existing.Core.Parent then
			return
		end
		lastToggleAt[player] = os.clock()
		beginControl(existing)
		return
	end
	if (player:GetAttribute("DroneCharges") or 0) <= 0 then
		return
	end
	local session = createDrone(player)
	if not session then
		return
	end
	sessions[player] = session
	player:SetAttribute("DroneCharges", 0)
	lastToggleAt[player] = os.clock()
	beginControl(session)
end

local function exitControl(player: Player)
	local session = sessions[player]
	if not session or not session.Controlling then
		return
	end
	stopControlling(session, true)
	NetworkService.FireAll("Sound", { Cue = "Drone.Park", Position = session.Core.Position })
end

local function input(player: Player, payload: any)
	local session = sessions[player]
	if not session or not session.Controlling or typeof(payload) ~= "table" or not SecurityService.Consume(player, "drone.input", DroneConfig.InputRate, 1) then
		return
	end
	if not SecurityService.ValidateTimestamp(payload.Timestamp, 1.0) then
		return
	end
	local throttle = SecurityService.ValidateUnitInterval(payload.Throttle)
	local yaw = SecurityService.ValidateUnitInterval(payload.Yaw)
	local pitch = SecurityService.ValidateUnitInterval(payload.Pitch)
	if not throttle or not yaw or not pitch then
		return
	end
	session.Controls = { Throttle = throttle, Yaw = yaw, Pitch = pitch }
end

function DroneService.HitByBullet(instance: Instance, attacker: Player): boolean
	local model = instance:FindFirstAncestorOfClass("Model")
	if not model or not CollectionService:HasTag(model, "FPVDrone") then
		return false
	end
	for _, session in pairs(sessions) do
		if session.Model == model then
			destroySession(session, attacker, true)
			return true
		end
	end
	return false
end

function DroneService.Init(networkService, securityService, playerStateService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.DroneLaunch, launchOrReenter)
	NetworkService.Bind(Protocol.DroneExit, exitControl)
	NetworkService.Bind(Protocol.DroneInput, input)
	RunService.Heartbeat:Connect(function(deltaTime)
		for _, session in pairs(sessions) do
			if not session.Core.Parent then
				destroySession(session, nil, false)
				continue
			end
			session.Age += deltaTime
			if session.Age > DroneConfig.Lifetime then
				destroySession(session, nil, false)
				continue
			end
			if session.Parked then
				local position = session.Core.Position
				local climb = math.min(DroneConfig.MaxSpeed * 0.45 * deltaTime, math.max(0, DroneConfig.ParkAltitude - position.Y))
				local parkedPosition = position + Vector3.new(0, climb, 0)
				session.Model:PivotTo(CFrame.lookAt(parkedPosition, parkedPosition + session.Orientation.LookVector))
				continue
			end
			local root = session.Owner.Character and session.Owner.Character:FindFirstChild("HumanoidRootPart")
			if not root or not root:IsA("BasePart") or (root.Position - session.Core.Position).Magnitude > DroneConfig.ControlRange then
				stopControlling(session, true)
				continue
			end
			local turn = math.rad(DroneConfig.TurnRate) * deltaTime
			session.Orientation = session.Orientation * CFrame.Angles(-session.Controls.Pitch * turn, session.Controls.Yaw * turn, 0)
			session.Speed = math.clamp(session.Speed + session.Controls.Throttle * DroneConfig.Acceleration * deltaTime, 0, DroneConfig.MaxSpeed)
			local displacement = session.Orientation.LookVector * session.Speed * deltaTime
			local parameters = RaycastParams.new()
			parameters.FilterType = Enum.RaycastFilterType.Exclude
			parameters.FilterDescendantsInstances = { session.Owner.Character :: Model, session.Model }
			local hit = Workspace:Raycast(session.Core.Position, displacement, parameters)
			if hit then
				-- Impact no longer detonates the drone: only a bullet can destroy it.
				session.Speed = 0
				local position = hit.Position - session.Orientation.LookVector * 0.18
				session.Model:PivotTo(CFrame.lookAt(position, position + session.Orientation.LookVector))
			else
				local nextPosition = session.Core.Position + displacement
				session.Model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + session.Orientation.LookVector))
			end
		end
	end)
end

return DroneService
