--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.Config.MatchConfig)

local SpawnService = {}
local PlayerStateService

local function score(spawn: BasePart, teamId: string): number
	local nearestEnemy = math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("TeamId") ~= teamId then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then nearestEnemy = math.min(nearestEnemy, (root.Position - spawn.Position).Magnitude) end
		end
	end
	return nearestEnemy + math.random() * 4
end

local function selectSpawn(teamId: string): BasePart?
	local best: BasePart? = nil
	local bestScore = -math.huge
	for _, instance in ipairs(CollectionService:GetTagged("PlayerSpawn")) do
		if instance:IsA("BasePart") and instance:GetAttribute("TeamId") == teamId then
			local value = score(instance, teamId)
			if value > bestScore then best = instance; bestScore = value end
		end
	end
	return best
end

local function onCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 8)
	if not root or not root:IsA("BasePart") then return end
	local spawn = selectSpawn(player:GetAttribute("TeamId") or "TeamA")
	if spawn then character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0)) end
	PlayerStateService.ApplySpawnProtection(player, MatchConfig.SpawnProtection)
	local shield = Instance.new("ForceField")
	shield.Visible = false
	shield.Parent = character
	task.delay(MatchConfig.SpawnProtection, function() if shield.Parent then shield:Destroy() end end)
end

function SpawnService.Init(playerStateService)
	PlayerStateService = playerStateService
	Players.RespawnTime = MatchConfig.RespawnDelay
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(character) onCharacter(player, character) end)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterAdded:Connect(function(character) onCharacter(player, character) end)
		if player.Character then task.defer(onCharacter, player, player.Character) end
	end
end

return SpawnService
