--!strict

local Players = game:GetService("Players")

type PlayerState = {
	CombatState: "Normal" | "ControllingDrone",
	SpawnProtectionUntil: number,
}

local PlayerStateService = {}
local states: { [Player]: PlayerState } = {}

local function stateFor(player: Player): PlayerState
	local state = states[player]
	if not state then
		state = { CombatState = "Normal", SpawnProtectionUntil = 0 }
		states[player] = state
	end
	return state
end

function PlayerStateService.Init()
	Players.PlayerAdded:Connect(function(player)
		stateFor(player)
		player:SetAttribute("CombatState", "Normal")
		player:SetAttribute("SpawnProtected", false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		stateFor(player)
		player:SetAttribute("CombatState", "Normal")
		player:SetAttribute("SpawnProtected", false)
	end
end

function PlayerStateService.IsAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function PlayerStateService.GetCombatState(player: Player): string
	return stateFor(player).CombatState
end

function PlayerStateService.SetCombatState(player: Player, nextState: "Normal" | "ControllingDrone")
	local state = stateFor(player)
	state.CombatState = nextState
	player:SetAttribute("CombatState", nextState)
end

function PlayerStateService.ApplySpawnProtection(player: Player, duration: number)
	stateFor(player).SpawnProtectionUntil = os.clock() + duration
	player:SetAttribute("SpawnProtected", true)
	task.delay(duration, function()
		if player.Parent and os.clock() >= stateFor(player).SpawnProtectionUntil then
			player:SetAttribute("SpawnProtected", false)
		end
	end)
end

function PlayerStateService.IsSpawnProtected(player: Player): boolean
	return os.clock() < stateFor(player).SpawnProtectionUntil
end

function PlayerStateService.ClearSpawnProtection(player: Player)
	stateFor(player).SpawnProtectionUntil = 0
	player:SetAttribute("SpawnProtected", false)
end

return PlayerStateService
