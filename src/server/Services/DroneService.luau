--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DroneConfig = require(ReplicatedStorage.Shared.Config.DroneConfig)
local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

-- Normalized pilot axes only cross the remote boundary. The server integrates
-- attitude, angular inertia, local thrust, drag and gravity.
type Controls = { Thrust: number, Pitch: number, Yaw: number }
type Session = {
	Model: Model,
	Core: BasePart,
	Owner: Player,
	Orientation: CFrame,
	Velocity: Vector3,
	AngularVelocity: Vector3,
	Controls: Controls,
	PreviousPosition: Vector3,
	HoldAltitude: number,
	Age: number,
	Controlling: boolean,
	Parked: boolean,
	Terminating: boolean,
}

local DroneService = {}
local sessions: { [Player]: Session } = {}
local destroyedAt: { [Player]: number } = {}
local nextSpawnAt: { [Player]: number } = {}
local toggleBusy: { [Player]: boolean } = {}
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
	session.Velocity = Vector3.zero
	session.AngularVelocity = Vector3.zero
	session.Controls = { Thrust = 0, Pitch = 0, Yaw = 0 }
	session.HoldAltitude = session.Core.Position.Y
	restorePlayer(session.Owner)
	NetworkService.FireClient(session.Owner, "Drone.Ended", { Parked = parked, CameraCFrame = session.Core.CFrame })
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
	if session.Terminating or sessions[session.Owner] ~= session then
		return
	end
	session.Terminating = true
	sessions[session.Owner] = nil
	local destroyed = os.clock()
	destroyedAt[session.Owner] = destroyed
	nextSpawnAt[session.Owner] = destroyed + DroneConfig.SpawnCooldown
	session.Owner:SetAttribute("DroneDestroyedAt", destroyed)
	session.Owner:SetAttribute("DroneNextSpawnAt", nextSpawnAt[session.Owner])
	if session.Controlling then
		restorePlayer(session.Owner)
		NetworkService.FireClient(session.Owner, "Drone.Ended", { Destroyed = true })
	end
	if explode and session.Core.Parent then
		ExplosionService.Explode(session.Core.Position, DroneConfig.ExplosionDamage, DroneConfig.ExplosionRadius, attacker or session.Owner, "FPVDrone", { AllowSelfDamage = true })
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
	core.CanTouch = true
	core.CanQuery = true
	local spawnPosition = root.Position + root.CFrame.LookVector * DroneConfig.LaunchDistance + Vector3.new(0, DroneConfig.LaunchHeight, 0)
	local ground = Workspace:Raycast(spawnPosition, Vector3.new(0, -DroneConfig.LaunchHeight * 2, 0))
	if ground then
		spawnPosition = Vector3.new(spawnPosition.X, math.max(spawnPosition.Y, ground.Position.Y + DroneConfig.HullRadius + DroneConfig.CollisionEpsilon), spawnPosition.Z)
	end
	core.CFrame = CFrame.lookAt(spawnPosition, spawnPosition + root.CFrame.LookVector)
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
		Orientation = core.CFrame.Rotation,
		Velocity = Vector3.zero,
		AngularVelocity = Vector3.zero,
		Controls = { Thrust = 0, Pitch = 0, Yaw = 0 },
		PreviousPosition = core.Position,
		HoldAltitude = core.Position.Y,
		Age = 0,
		Controlling = true,
		Parked = false,
		Terminating = false,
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
	if toggleBusy[player] or not PlayerStateService.IsAlive(player) then return end
	toggleBusy[player] = true
	local existing = sessions[player]
	if existing and existing.Model.Parent and existing.Core.Parent and not existing.Terminating then
		-- A live session is re-used immediately; no spawn, charge, or cooldown.
		if existing.Controlling then stopControlling(existing, true) else beginControl(existing) end
		toggleBusy[player] = nil
		return
	end
	if existing then
		-- Atomically finalize stale state instead of orphaning a partial session.
		destroySession(existing, player, true)
	end
	if os.clock() < (nextSpawnAt[player] or -math.huge) then
		NetworkService.FireClient(player, "Drone.State", { DestroyedAt = destroyedAt[player] or 0, NextSpawnAt = nextSpawnAt[player] or 0 })
		toggleBusy[player] = nil
		return
	end
	if not SecurityService.Consume(player, "drone.launch", 2, 1) or (player:GetAttribute("DroneCharges") or 0) <= 0 then
		toggleBusy[player] = nil
		return
	end
	local session = createDrone(player)
	if not session then toggleBusy[player] = nil return end
	sessions[player] = session
	session.Core.Touched:Connect(function(otherPart)
		if not otherPart:IsDescendantOf(session.Model) and session.Age >= DroneConfig.ArmGracePeriod then destroySession(session, player, true) end
	end)
	player:SetAttribute("DroneCharges", math.max(0, (player:GetAttribute("DroneCharges") or 1) - 1))
	beginControl(session)
	toggleBusy[player] = nil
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
	local thrust = SecurityService.ValidateUnitInterval(payload.Thrust)
	local pitch = SecurityService.ValidateUnitInterval(payload.Pitch)
	local yaw = SecurityService.ValidateUnitInterval(payload.Yaw)
	if thrust == nil or pitch == nil or yaw == nil then
		return
	end
	session.Controls = { Thrust = thrust, Pitch = pitch, Yaw = yaw }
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

-- The hull may ignore only itself; players and every world part remain collidable.
local function flightParams(session: Session): RaycastParams
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { session.Model }
	parameters.IgnoreWater = true
	return parameters
end

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function isFiniteCFrame(value: CFrame): boolean
	local components = { value:GetComponents() }
	for _, component in ipairs(components) do
		if not isFiniteNumber(component) then
			return false
		end
	end
	return true
end

-- Sweep exactly from the stored previous position to the candidate position.
-- During grace the hull rolls back to radius + epsilon and loses inward velocity.
local function sweep(session: Session, candidate: Vector3, parameters: RaycastParams): (Vector3, boolean)
	local origin = session.PreviousPosition
	local displacement = candidate - origin
	if displacement.Magnitude < 1e-4 then
		return origin, false
	end
	local hit = Workspace:Spherecast(origin, DroneConfig.HullRadius, displacement, parameters)
	if not hit then
		return candidate, false
	end
	local safePosition = hit.Position + hit.Normal * (DroneConfig.HullRadius + DroneConfig.CollisionEpsilon)
	if session.Age >= DroneConfig.ArmGracePeriod then
		return safePosition, true
	end
	local inwardSpeed = session.Velocity:Dot(hit.Normal)
	if inwardSpeed < 0 then
		session.Velocity -= hit.Normal * inwardSpeed
	end
	session.Velocity *= DroneConfig.SlideDamping
	return safePosition, false
end

local function clampMagnitude(value: Vector3, maximum: number): Vector3
	return value.Magnitude > maximum and value.Unit * maximum or value
end

local function clampVelocity(velocity: Vector3): Vector3
	local vertical = math.clamp(velocity.Y, -DroneConfig.MaxVerticalSpeed, DroneConfig.MaxVerticalSpeed)
	local horizontal = clampMagnitude(Vector3.new(velocity.X, 0, velocity.Z), DroneConfig.MaxSpeed)
	return horizontal + Vector3.new(0, vertical, 0)
end
function DroneService.Init(networkService, securityService, playerStateService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.DroneToggle, launchOrReenter)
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
		destroyedAt[player] = nil
	nextSpawnAt[player] = nil
	toggleBusy[player] = nil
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
					stopControlling(session, false)
					continue
				end

			local currentPose = session.Core.CFrame
			if not isFiniteCFrame(currentPose) or not isFiniteVector(session.Velocity) or not isFiniteVector(session.AngularVelocity) then
				destroySession(session, session.Owner, true)
				continue
			end
			session.PreviousPosition = currentPose.Position

			-- Mouse requests smooth pitch/yaw rates. Roll has no pilot axis: the
			-- server drives local up toward world up with a bounded corrective rate.
			local rollError = math.asin(math.clamp(session.Orientation.RightVector.Y, -1, 1))
			local rollRate = math.clamp(-rollError * DroneConfig.RollStabilization, -math.rad(DroneConfig.MaxRollRate), math.rad(DroneConfig.MaxRollRate))
			local targetRates = Vector3.new(
				math.rad(DroneConfig.PitchRate) * session.Controls.Pitch,
				math.rad(DroneConfig.YawRate) * session.Controls.Yaw,
				rollRate
			)
			local angularAlpha = 1 - math.exp(-DroneConfig.AngularResponse * deltaTime)
			session.AngularVelocity = session.AngularVelocity:Lerp(targetRates, angularAlpha)
			local rotation = session.AngularVelocity * deltaTime
			session.Orientation *= CFrame.fromEulerAnglesXYZ(rotation.X, rotation.Y, rotation.Z)

			-- W/S thrust follows the full 3D look vector, including Y. Hover fades during thrust.
		local thrustAmount = session.Controls.Thrust
		local forwardThrust = session.Orientation.LookVector * (thrustAmount * DroneConfig.ForwardAcceleration)
		local altitudeError = session.HoldAltitude - session.PreviousPosition.Y
		local hoverWeight = 1 - math.abs(thrustAmount)
		local hoverCorrection = (altitudeError * DroneConfig.HoverResponse - session.Velocity.Y * DroneConfig.VerticalDamping) * hoverWeight
		local acceleration = forwardThrust + Vector3.new(0, hoverCorrection, 0)
			acceleration -= session.Velocity * DroneConfig.LinearDrag
			acceleration = clampMagnitude(acceleration, DroneConfig.MaxAcceleration)
			session.Velocity = clampVelocity(session.Velocity + acceleration * deltaTime)

			local candidate = session.PreviousPosition + session.Velocity * deltaTime
			local step = candidate - session.PreviousPosition
			if not isFiniteVector(candidate) or step.Magnitude > DroneConfig.MaxStepDistance or candidate.Y <= Workspace.FallenPartsDestroyHeight + DroneConfig.FallenHeightMargin then
				destroySession(session, session.Owner, true)
				continue
			end
			local position, touched = sweep(session, candidate, flightParams(session))
			if not isFiniteVector(position) then
				destroySession(session, session.Owner, true)
				continue
			end
			session.Model:PivotTo(CFrame.new(position) * session.Orientation)
			session.PreviousPosition = position
			if touched then
				destroySession(session, session.Owner, true)
			end
		end
	end)
end

return DroneService
