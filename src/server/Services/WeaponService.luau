--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MathUtil = require(ReplicatedStorage.Shared.Util.MathUtil)
local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local ViewmodelConfig = require(ReplicatedStorage.Shared.Config.ViewmodelConfig)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)
local WeaponModelFactory = require(script.Parent.WeaponModelFactory)

type WeaponState = {
	Ammo: number,
	Reserve: number,
	LastShotAt: number,
	ShotIndex: number,
	Reloading: boolean,
	ReloadToken: number,
	Heat: number,
	OverheatedUntil: number,
	LastHeatSyncAt: number,
}

local WeaponService = {}
local states: { [Player]: { [string]: WeaponState } } = {}
local NetworkService
local SecurityService
local PlayerStateService
local BallisticsService
local ProjectileService
local applyStance: (Player) -> ()

local function playerStates(player: Player): { [string]: WeaponState }
	local result = states[player]
	if not result then
		result = {}
		states[player] = result
	end
	return result
end

local function stateFor(player: Player, weaponId: string, config): WeaponState
	local result = playerStates(player)
	local state = result[weaponId]
	if not state then
		state = {
			Ammo = config.MagazineSize,
			Reserve = config.ReserveAmmo,
			LastShotAt = 0,
			ShotIndex = 0,
			Reloading = false,
			ReloadToken = 0,
			Heat = 0,
			OverheatedUntil = 0,
			LastHeatSyncAt = 0,
		}
		result[weaponId] = state
	end
	return state
end

-- Searches the backpack as well as the character.  Publishing only to an
-- *equipped* tool used to strand its attributes: swapping weapons mid-reload
-- left `Reloading = true` and `Ammo = 0` on the tool forever, which is what
-- froze a magazine at 0 with no way to reload it.
local function findTool(player: Player, weaponId: string): Tool?
	local backpack = player:FindFirstChildOfClass("Backpack")
	for _, container in ipairs({ player.Character, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Tool") and child:GetAttribute("WeaponId") == weaponId then
					return child
				end
			end
		end
	end
	return nil
end

local function equippedTool(player: Player, weaponId: string): Tool?
	local character = player.Character
	if not character then
		return nil
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("WeaponId") == weaponId then
			return child
		end
	end
	return nil
end

local function publishState(player: Player, weaponId: string, tool: Tool?, state: WeaponState)
	player:SetAttribute("Ammo_" .. weaponId, state.Ammo)
	player:SetAttribute("Reserve_" .. weaponId, state.Reserve)
	player:SetAttribute("Heat_" .. weaponId, state.Heat)
	local target = tool or findTool(player, weaponId)
	if target then
		target:SetAttribute("Ammo", state.Ammo)
		target:SetAttribute("Reserve", state.Reserve)
		target:SetAttribute("Reloading", state.Reloading)
		target:SetAttribute("Heat", state.Heat)
	end
end

local function createTool(weaponId: string, config): Tool
	local tool = Instance.new("Tool")
	tool.Name = config.DisplayName
	tool.ToolTip = config.Category
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("CombatTool", true)
	tool:SetAttribute("WeaponId", weaponId)
	tool:SetAttribute("Automatic", config.Automatic)
	tool:SetAttribute("FireInterval", config.FireInterval)
	tool:SetAttribute("MagazineSize", config.MagazineSize)
	tool:SetAttribute("InfiniteReserve", config.InfiniteReserve == true)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.28, 0.32, 0.55)
	handle.Color = Color3.fromRGB(57, 65, 57)
	handle.Material = Enum.Material.Metal
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	tool.Grip = CFrame.new(0, -0.75, -0.65)
	WeaponModelFactory.Attach(tool, config)
	return tool
end

-- The barrel tip of the Tool in the character's hand.  Used only for what other
-- players see, because the hand is animated: strafing swings it a long way to
-- the side and it replicates a tick late.
local function visualMuzzle(tool: Tool, config): Vector3?
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return nil
	end
	local muzzle = handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return (handle.CFrame * CFrame.new(config.MuzzleOffset)).Position
end

-- Where the round actually leaves the weapon.  Rebuilt from the camera using the
-- shared viewmodel offset, so it is exactly the barrel tip the shooter sees and
-- nothing about the strafe animation can move it.  This is the fix for shots
-- appearing to come from the player's left or right instead of the muzzle.
local function fireOrigin(eye: Vector3, direction: Vector3, weaponId: string, aiming: boolean): Vector3
	-- `CFrame.lookAt` degenerates when the look direction is vertical; the muzzle
	-- offset is tiny either way, so falling back to the eye is harmless.
	if math.abs(direction.Y) > 0.999 then
		return eye
	end
	local poseConfig = ViewmodelConfig.GetPose(weaponId)
	local pose = aiming and poseConfig.Aim or poseConfig.Hip
	return (CFrame.lookAt(eye, eye + direction, Vector3.yAxis) * pose).Position
end

-- Muzzle in front of the eye means it can poke through a wall the player is
-- pressed against.  If the short hop from eye to muzzle is blocked, fire from
-- the eye instead so nobody shoots through cover.
local function clearOrigin(character: Model, eye: Vector3, origin: Vector3): Vector3?
	local offset = origin - eye
	if offset.Magnitude < 0.05 then
		return eye
	end
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	parameters.IgnoreWater = true
	local blocked = Workspace:Raycast(eye, offset, parameters)
	return blocked and nil or origin
end

local function giveLoadout(player: Player)
	local backpack = player:WaitForChild("Backpack")
	for _, container in ipairs({ backpack, player.Character }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Tool") and child:GetAttribute("CombatTool") then
					child:Destroy()
				end
			end
		end
	end
	states[player] = {}
	for _, weaponId in ipairs(Weapons.DefaultLoadout()) do
		local config = Weapons.Get(weaponId)
		if config then
			local tool = createTool(weaponId, config)
			local state = stateFor(player, weaponId, config)
			publishState(player, weaponId, tool, state)
			-- Re-publishing on equip guarantees the HUD and the client fire gate
			-- always read the server's current magazine, never a stale snapshot.
			tool.Equipped:Connect(function()
				publishState(player, weaponId, tool, stateFor(player, weaponId, config))
			end)
			tool.Parent = backpack
		end
	end
	player:SetAttribute("C4Charges", 1)
	player:SetAttribute("MineCharges", 2)
	player:SetAttribute("DroneCharges", 1)
end

local function reject(player: Player, weaponId: string, shotId: any)
	if typeof(shotId) == "number" then
		NetworkService.FireClient(player, "Weapon.Rejected", { WeaponId = weaponId, ShotId = shotId })
	end
end

-- Resolves what the crosshair is actually covering, then aims the barrel at
-- that exact point.  Firing the muzzle along the raw camera vector leaves the
-- two lines parallel, which is why rounds used to land above the reticle.
local function solveFireDirection(character: Model, config, eye: Vector3, aimDirection: Vector3, origin: Vector3): (Vector3, Vector3)
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	parameters.IgnoreWater = true

	local reach = config.MaxDistance
	local hit = Workspace:Raycast(eye, aimDirection * reach, parameters)
	local aimPoint = hit and hit.Position or eye + aimDirection * reach

	-- Two passes of drop compensation put the round on the reticle at every
	-- range instead of only at point blank, while keeping real bullet travel.
	local target = aimPoint
	for _ = 1, 2 do
		local distance = (target - origin).Magnitude
		if distance < 0.05 then
			return aimDirection, aimPoint
		end
		local flightTime = distance / math.max(config.MuzzleVelocity, 1)
		target = aimPoint - config.Gravity * 0.5 * flightTime * flightTime
	end

	local solved = target - origin
	if solved.Magnitude < 0.05 then
		return aimDirection, aimPoint
	end
	return solved.Unit, target
end

local function handleFire(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.WeaponId) ~= "string" then
		return
	end
	-- Headroom above every configured fire rate; the client gates itself, so
	-- this only ever catches genuine flooding.
	if not SecurityService.Consume(player, "weapon.request", 45, 1) then
		return
	end
	if not PlayerStateService.IsAlive(player) or PlayerStateService.GetCombatState(player) ~= "Normal" then
		reject(player, payload.WeaponId, payload.ShotId)
		return
	end
	local config = Weapons.Get(payload.WeaponId)
	if not config then
		return
	end
	local character = player.Character
	local tool = equippedTool(player, config.Id)
	local direction = SecurityService.ValidateDirection(payload.Direction)
	local cameraDirection = SecurityService.ValidateDirection(payload.CameraDirection)
	if not character or not tool or not direction or not cameraDirection then
		reject(player, config.Id, payload.ShotId)
		return
	end
	if not SecurityService.ValidateTimestamp(payload.Timestamp, 1.5) then
		reject(player, config.Id, payload.ShotId)
		return
	end
	local state = stateFor(player, config.Id, config)
	local now = os.clock()
	-- 0.8 leaves room for network jitter.  At 0.88 a burst that arrived a few
	-- milliseconds early was dropped after the client had already kicked.
	if state.Reloading or now < state.OverheatedUntil or now - state.LastShotAt < config.FireInterval * 0.8 or state.Ammo <= 0 then
		reject(player, config.Id, payload.ShotId)
		return
	end

	-- The eye is the ray origin for aim resolution.  The client's camera is
	-- trusted only while it sits near the head; the tolerance also covers the
	-- lateral shift of a lean, so peeking really does move the shot with it.
	local head = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not head or not head:IsA("BasePart") then
		reject(player, config.Id, payload.ShotId)
		return
	end
	local eye = head.Position
	if MathUtil.IsFiniteVector3(payload.CameraPosition) and (payload.CameraPosition - eye).Magnitude <= 8 then
		eye = payload.CameraPosition
	end
	local expectedOrigin = fireOrigin(eye, cameraDirection, config.Id, payload.Aiming == true)
	local requestedOrigin = payload.MuzzlePosition
	-- The rendered pose is smoothed client-side, so during hip/ADS transitions the
	-- exact visible muzzle lies between both configured endpoints.  Accept that
	-- point only inside a tight radius around the server-derived weapon pose.
	local muzzleOrigin = expectedOrigin
	if MathUtil.IsFiniteVector3(requestedOrigin) and (requestedOrigin - expectedOrigin).Magnitude <= 0.65 then
		muzzleOrigin = requestedOrigin
	end
	local origin = clearOrigin(character, eye, muzzleOrigin)
	if not origin then
		reject(player, config.Id, payload.ShotId)
		return
	end
	local trustedDirection, aimPoint = solveFireDirection(character, config, eye, cameraDirection, origin)
	if direction:Dot(trustedDirection) < math.cos(math.rad(2.5)) then
		reject(player, config.Id, payload.ShotId)
		return
	end
	-- Accepted fire always cancels server-owned sprint, even if a modified client
	-- omitted the matching sprint request.  Damage/rate/ammo validation above is unchanged.
	if player:GetAttribute("Sprinting") == true then
		player:SetAttribute("Sprinting", false)
		applyStance(player)
	end
	-- Other players see the streak leave the gun in this player's hands.
	local visual = visualMuzzle(tool, config) or origin

	state.LastShotAt = now
	state.ShotIndex += 1
	state.Ammo -= 1
	if config.HeatPerShot then
		state.Heat += config.HeatPerShot
		if config.OverheatThreshold and state.Heat >= config.OverheatThreshold then
			state.Heat = config.OverheatThreshold
			state.OverheatedUntil = now + (config.OverheatLockTime or 1)
		end
	end
	publishState(player, config.Id, tool, state)
	PlayerStateService.ClearSpawnProtection(player)
	-- Confirming the round is what releases the client's recoil kick.
	if typeof(payload.ShotId) == "number" then
		NetworkService.FireClient(player, "Weapon.Confirmed", { WeaponId = config.Id, ShotId = payload.ShotId })
	end
	NetworkService.FireAll("Sound", { Cue = config.SoundCue, Position = visual })
		local fireDirection = trustedDirection
		if config.Projectile then
			ProjectileService.Launch(player, config, origin, fireDirection)
		else
			BallisticsService.FireBullet(player, config, origin, trustedDirection, state.ShotIndex, payload.Aiming == true, visual, aimPoint)
		end
end

local function handleReload(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.WeaponId) ~= "string" then
		return
	end
	if not SecurityService.Consume(player, "weapon.reload", 12, 1) then
		return
	end
	local config = Weapons.Get(payload.WeaponId)
	local tool = config and equippedTool(player, config.Id)
	if not config or not tool or not PlayerStateService.IsAlive(player) then
		return
	end
	local state = stateFor(player, config.Id, config)
	local infinite = config.InfiniteReserve == true
	if state.Reloading or state.Ammo >= config.MagazineSize or (not infinite and state.Reserve <= 0) then
		return
	end
	state.Reloading = true
	state.ReloadToken += 1
	local token = state.ReloadToken
	publishState(player, config.Id, tool, state)
	local handle = tool:FindFirstChild("Handle")
	NetworkService.FireAll("Sound", {
		Cue = "Weapon.Reload",
		Position = handle and handle:IsA("BasePart") and handle.Position or Vector3.zero,
	})
	task.delay(config.ReloadTime, function()
		if not player.Parent then
			return
		end
		-- A newer reload, a respawn or a fresh loadout invalidates this one.
		if playerStates(player)[config.Id] ~= state or state.ReloadToken ~= token then
			return
		end
		local wanted = config.MagazineSize - state.Ammo
		local amount = infinite and wanted or math.min(wanted, state.Reserve)
		state.Ammo += amount
		if not infinite then
			state.Reserve -= amount
		end
		state.Reloading = false
		publishState(player, config.Id, nil, state)
	end)
end

-- Crouching is server-owned so the reduced speed and lowered hitbox are the
-- same for the shooter and for everyone shooting at them.  Sprint and lean ride
-- the same rails for the same reason.
local STANDING_SPEED = 16
local CROUCH_SPEED = 7.5
local SPRINT_SPEED = 25
local CROUCH_HIP_DROP = 1.35

-- One place decides the walk speed, so sprinting out of a crouch and crouching
-- out of a sprint can never leave the two states fighting over it.
applyStance = function(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	-- Drone control already zeroes movement; don't fight it.
	if PlayerStateService.GetCombatState(player) ~= "Normal" then
		return
	end
	local crouching = player:GetAttribute("Crouching") == true
	local sprinting = player:GetAttribute("Sprinting") == true and not crouching
	humanoid.WalkSpeed = crouching and CROUCH_SPEED or (sprinting and SPRINT_SPEED or STANDING_SPEED)
	humanoid.JumpPower = crouching and 0 or 50
	humanoid.HipHeight = crouching and (2 - CROUCH_HIP_DROP) or 2
end

local function handleCrouch(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Crouching) ~= "boolean" then
		return
	end
	if not SecurityService.Consume(player, "weapon.crouch", 8, 1) or not PlayerStateService.IsAlive(player) then
		return
	end
	player:SetAttribute("Crouching", payload.Crouching)
	if payload.Crouching then
		-- You cannot sprint from a crouch; dropping down cancels it outright.
		player:SetAttribute("Sprinting", false)
	end
	applyStance(player)
end

local function handleSprint(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Sprinting) ~= "boolean" then
		return
	end
	if not SecurityService.Consume(player, "weapon.sprint", 10, 1) or not PlayerStateService.IsAlive(player) then
		return
	end
	-- A client cannot regain sprint while its weapon is in an ADS/fire lock.
	-- Requests to start sprint are ignored unless the client explicitly reports
	-- neither state; accepted shots independently cancel sprint in handleFire.
	local blocked = payload.Aiming == true or payload.Firing == true
	local nextSprinting = payload.Sprinting and not blocked
	player:SetAttribute("Sprinting", nextSprinting)
	if nextSprinting then
		player:SetAttribute("Crouching", false)
	end
	applyStance(player)
end

-- Lean is published so other clients can tilt the peeking body.  The eye moves
-- with it through the fire payload's `CameraPosition`, which is what lets a
-- player shoot round a corner without stepping out from behind it.
local function handleLean(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Lean) ~= "number" or payload.Lean ~= payload.Lean then
		return
	end
	if not SecurityService.Consume(player, "weapon.lean", 12, 1) or not PlayerStateService.IsAlive(player) then
		return
	end
	player:SetAttribute("Lean", math.clamp(payload.Lean, -1, 1))
end

function WeaponService.Init(networkService, securityService, playerStateService, ballisticsService, projectileService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	BallisticsService = ballisticsService
	ProjectileService = projectileService
	NetworkService.Bind(Protocol.WeaponFire, handleFire)
	NetworkService.Bind(Protocol.WeaponReload, handleReload)
	NetworkService.Bind(Protocol.WeaponCrouch, handleCrouch)
	NetworkService.Bind(Protocol.WeaponSprint, handleSprint)
	NetworkService.Bind(Protocol.WeaponLean, handleLean)
	local function hookPlayer(player: Player)
		local function reset()
			player:SetAttribute("Crouching", false)
			player:SetAttribute("Sprinting", false)
			player:SetAttribute("Lean", 0)
			task.defer(giveLoadout, player)
		end
		player.CharacterAdded:Connect(reset)
		if player.Character then
			reset()
		end
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	RunService.Heartbeat:Connect(function(deltaTime)
		for player, perWeapon in pairs(states) do
			for weaponId, state in pairs(perWeapon) do
				local config = Weapons.Get(weaponId)
				if config and config.CoolingRate and state.Heat > 0 then
					state.Heat = math.max(0, state.Heat - config.CoolingRate * deltaTime)
					if os.clock() - state.LastHeatSyncAt >= 0.1 or state.Heat == 0 then
						state.LastHeatSyncAt = os.clock()
						publishState(player, weaponId, nil, state)
					end
				end
			end
		end
	end)
end

return WeaponService
