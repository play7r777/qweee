--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)
local WeaponModelFactory = require(script.Parent.WeaponModelFactory)

type WeaponState = {
	Ammo: number,
	Reserve: number,
	LastShotAt: number,
	ShotIndex: number,
	Reloading: boolean,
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
		state = { Ammo = config.MagazineSize, Reserve = config.ReserveAmmo, LastShotAt = 0, ShotIndex = 0, Reloading = false, Heat = 0, OverheatedUntil = 0, LastHeatSyncAt = 0 }
		result[weaponId] = state
	end
	return state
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
	if tool then
		tool:SetAttribute("Ammo", state.Ammo)
		tool:SetAttribute("Reserve", state.Reserve)
		tool:SetAttribute("Reloading", state.Reloading)
		tool:SetAttribute("Heat", state.Heat)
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

local function muzzleOrigin(tool: Tool, config): Vector3?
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
			tool.Parent = backpack
		end
	end
	player:SetAttribute("C4Charges", 1)
	player:SetAttribute("MineCharges", 2)
	player:SetAttribute("DroneCharges", 1)
end

local function handleFire(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.WeaponId) ~= "string" then
		return
	end
	if not SecurityService.Consume(player, "weapon.request", 28, 1) then
		return
	end
	if not PlayerStateService.IsAlive(player) or PlayerStateService.GetCombatState(player) ~= "Normal" then
		return
	end
	local config = Weapons.Get(payload.WeaponId)
	if not config then
		return
	end
	local character = player.Character
	local tool = equippedTool(player, config.Id)
	local direction = SecurityService.ValidateDirection(payload.Direction)
	if not character or not tool or not direction then
		return
	end
	if not SecurityService.ValidateOrigin(character, payload.Origin, 7) or not SecurityService.ValidateTimestamp(payload.Timestamp, 0.8) then
		return
	end
	local origin = muzzleOrigin(tool, config)
	if not origin or (payload.Origin - origin).Magnitude > 3.5 then
		return
	end
	local state = stateFor(player, config.Id, config)
	local now = os.clock()
	if state.Reloading or now < state.OverheatedUntil or now - state.LastShotAt < config.FireInterval * 0.88 or state.Ammo <= 0 then
		return
	end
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
	NetworkService.FireAll("Sound", { Cue = config.SoundCue, Position = origin })
	if config.Projectile then
		ProjectileService.Launch(player, config, origin, direction)
	else
		BallisticsService.FireBullet(player, config, origin, direction, state.ShotIndex)
	end
end

local function handleReload(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.WeaponId) ~= "string" then
		return
	end
	local config = Weapons.Get(payload.WeaponId)
	local tool = config and equippedTool(player, config.Id)
	if not config or not tool or not PlayerStateService.IsAlive(player) then
		return
	end
	local state = stateFor(player, config.Id, config)
	if state.Reloading or state.Ammo >= config.MagazineSize or state.Reserve <= 0 then
		return
	end
	state.Reloading = true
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
		local currentTool = equippedTool(player, config.Id)
		local amount = math.min(config.MagazineSize - state.Ammo, state.Reserve)
		state.Ammo += amount
		state.Reserve -= amount
		state.Reloading = false
		publishState(player, config.Id, currentTool, state)
	end)
end

function WeaponService.Init(networkService, securityService, playerStateService, ballisticsService, projectileService)
	NetworkService = networkService
	SecurityService = securityService
	PlayerStateService = playerStateService
	BallisticsService = ballisticsService
	ProjectileService = projectileService
	NetworkService.Bind(Protocol.WeaponFire, handleFire)
	NetworkService.Bind(Protocol.WeaponReload, handleReload)
	local function hookPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(giveLoadout, player)
		end)
		if player.Character then
			task.defer(giveLoadout, player)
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
						publishState(player, weaponId, equippedTool(player, weaponId), state)
					end
				end
			end
		end
	end)
end

return WeaponService
