--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DroneConfig = require(ReplicatedStorage.Shared.Config.DroneConfig)
local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

-- `Yaw` and `Pitch` are absolute look angles in radians, not steering rates: the
-- client owns where the mouse is pointing and the server mirrors it, so a lost
-- input packet can never leave the drone facing somewhere the pilot is not.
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
	-- Keep the orientation the pilot let go of; only the throttle is zeroed.
	session.Controls = { Throttle = 0, Yaw = session.Controls.Yaw, Pitch = session.Controls.Pitch }
	restorePlayer(session.Owner)
	NetworkService.FireClient(session.Owner, "Drone.Ended", { Parked = parked })
end

-- Hands the pilot a fresh drone `RestockDelay` seconds after losing one.  The
-- token guards against a stale timer from a previous life topping the player up
-- twice, and against restocking someone who has already launched again.
local restockToken: { [Player]: number } = {}

local function scheduleRestock(player: Player)
	local token = (restockToken[player] or 0) + 1
	restockToken[player] = token
	task.delay(DroneConfig.RestockDelay, function()
		if restockToken[player] ~= token or not player.Parent or sessions[player] then
			return
		end
		player:SetAttribute("DroneCharges", 1)
	end)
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
	scheduleRestock(session.Owner)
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
	-- Seed the look angles from the launch heading so the very first frame — the
	-- one before any input packet lands — already points where the pilot was
	-- facing, instead of snapping when the mouse first moves.
	local pitch, yaw = core.CFrame:ToEulerAnglesYXZ()
	return {
		Model = model,
		Core = core,
		Owner = player,
		Orientation = core.CFrame.Rotation,
		Speed = 0,
		Controls = { Throttle = 0, Yaw = yaw, Pitch = pitch },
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
	local yaw = SecurityService.ValidateAngle(payload.Yaw)
	local pitch = SecurityService.ValidateAngle(payload.Pitch)
	if not throttle or not yaw or not pitch then
		return
	end
	local limit = math.rad(DroneConfig.PitchLimit)
	session.Controls = { Throttle = throttle, Yaw = yaw, Pitch = math.clamp(pitch, -limit, limit) }
end

-- The pilot's own kill switch.  A drone that has settled against the ground used
-- to be unreachable: it could not be shot from the pilot's seat and impact never
-- armed it, so it just sat there.  This detonates it wherever it is, whether the
-- pilot is still flying it or parked it earlier.
local function detonate(player: Player)
	local session = sessions[player]
	if not session or not SecurityService.Consume(player, "drone.detonate", 3, 1) then
		return
	end
	destroySession(session, player, true)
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

-- Everything the drone must not collide with: itself, and the pilot's body,
-- which is standing right next to it at launch.
local function flightParams(session: Session): RaycastParams
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { session.Owner.Character :: any, session.Model }
	parameters.IgnoreWater = true
	return parameters
end

-- Moves the hull by `displacement`, skimming along whatever it runs into rather
-- than stopping dead.  The old code zeroed the speed and re-pinned the drone to
-- the same contact point every frame, which is what made it look frozen and
-- unrecoverable as soon as it touched the ground.
--
-- Also reports the sharpest closing speed of the frame — only the component
-- driven straight into a surface counts, so grazing along a wall stays cheap
-- while flying nose-first into one does not.
local function sweep(session: Session, displacement: Vector3, parameters: RaycastParams): (Vector3, number)
	local position = session.Core.Position
	local remaining = displacement
	local impact = 0
	for _ = 1, 2 do
		if remaining.Magnitude < 1e-4 then
			break
		end
		local hit = Workspace:Raycast(position, remaining, parameters)
		if not hit then
			position += remaining
			break
		end
		impact = math.max(impact, math.abs(session.Speed) * math.abs(remaining.Unit:Dot(hit.Normal)))
		local travelled = (hit.Position - position).Magnitude
		position = hit.Position + hit.Normal * DroneConfig.SurfaceClearance
		-- Whatever is left of this frame's motion continues along the surface, so
		-- the drone slides across the ground instead of sticking to it.
		local leftover = remaining.Unit * math.max(0, remaining.Magnitude - travelled)
		remaining = (leftover - hit.Normal * leftover:Dot(hit.Normal)) * DroneConfig.SlideDamping
		session.Speed *= DroneConfig.SlideDamping
	end

	-- A purely horizontal sweep never sees the floor directly underneath, so hold
	-- the hull off it explicitly.  Without this a low pass ends up inside terrain
	-- and the next forward ray starts from solid ground.
	local ground = Workspace:Raycast(position, Vector3.new(0, -DroneConfig.SurfaceClearance, 0), parameters)
	if ground then
		position = ground.Position + Vector3.new(0, DroneConfig.SurfaceClearance, 0)
	end
	return position, impact
end

function DroneService.Init(networkService, securityService, playerStateService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.DroneLaunch, launchOrReenter)
	NetworkService.Bind(Protocol.DroneExit, exitControl)
	NetworkService.Bind(Protocol.DroneInput, input)
	NetworkService.Bind(Protocol.DroneDetonate, detonate)
	-- A player who leaves mid-flight would otherwise leave a hull flying itself
	-- and three per-player tables holding a reference to them forever.
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			sessions[player] = nil
			if session.Model.Parent then
				session.Model:Destroy()
			end
		end
		restockToken[player] = nil
		lastToggleAt[player] = nil
	end)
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
				-- A parked drone holds exactly where the pilot left it.  It used to
				-- climb to a fixed altitude, which read as the drone flying off on
				-- its own the moment you stepped out of it.
				continue
			end
			local root = session.Owner.Character and session.Owner.Character:FindFirstChild("HumanoidRootPart")
			if not root or not root:IsA("BasePart") or (root.Position - session.Core.Position).Magnitude > DroneConfig.ControlRange then
				stopControlling(session, true)
				continue
			end

			-- Orientation is the pilot's look angle, applied outright.  Yaw about
			-- world up then pitch about the drone's own right keeps the horizon
			-- level, exactly like the first-person camera it mirrors.
			session.Orientation = CFrame.fromEulerAnglesYXZ(session.Controls.Pitch, session.Controls.Yaw, 0)

			local throttle = session.Controls.Throttle
			if throttle > 0 then
				session.Speed = math.min(session.Speed + throttle * DroneConfig.Acceleration * deltaTime, DroneConfig.MaxSpeed)
			elseif throttle < 0 then
				session.Speed = math.max(session.Speed + throttle * DroneConfig.Acceleration * deltaTime, -DroneConfig.ReverseSpeed)
			else
				-- Releasing both keys brings it to a hover rather than coasting.
				local decay = DroneConfig.Braking * deltaTime
				session.Speed = session.Speed > 0 and math.max(0, session.Speed - decay) or math.min(0, session.Speed + decay)
			end

			local displacement = session.Orientation.LookVector * session.Speed * deltaTime
			local position, impact = sweep(session, displacement, flightParams(session))
			-- `PivotTo` rather than assigning `Core.CFrame`: the rotors are separate
			-- anchored parts, so only a pivot move carries them along.
			session.Model:PivotTo(CFrame.new(position) * session.Orientation)
			if impact >= DroneConfig.ImpactDetonateSpeed then
				-- Driven nose-first into something at strike speed.  Pivoting first
				-- means the blast is centred on the contact point, not last frame's
				-- position out in the open.
				destroySession(session, session.Owner, true)
			end
		end
	end)
end

return DroneService
