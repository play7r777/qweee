--!strict

local Players = game:GetService("Players")

local PlayerStateService

export type DamageContext = {
	Attacker: Player?,
	Target: Model,
	Damage: number,
	DamageType: string,
	HitPart: BasePart?,
	HitPosition: Vector3,
	WeaponId: string?,
	AllowSelfDamage: boolean?,
}

local DamageService = {}
local eliminated = Instance.new("BindableEvent")
DamageService.PlayerEliminated = eliminated.Event

local function playerFromModel(model: Model): Player?
	return Players:GetPlayerFromCharacter(model)
end

local function trackCharacter(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		local attackerId = humanoid:GetAttribute("LastAttackerUserId")
		local attacker = typeof(attackerId) == "number" and Players:GetPlayerByUserId(attackerId) or nil
		eliminated:Fire(attacker, player)
	end)
end

function DamageService.Init(playerState)
	PlayerStateService = playerState
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			trackCharacter(player, character)
		end)
		if player.Character then
			trackCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
end

function DamageService.ApplyDamage(context: DamageContext): boolean
	if context.Damage <= 0 or context.Damage ~= context.Damage then
		return false
	end
	local humanoid = context.Target:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local targetPlayer = playerFromModel(context.Target)
	if context.Attacker and targetPlayer then
		if (context.Attacker == targetPlayer and not context.AllowSelfDamage)
			or (context.Attacker ~= targetPlayer and context.Attacker.Team == targetPlayer.Team) then
			return false
		end
		if PlayerStateService.IsSpawnProtected(targetPlayer) then
			return false
		end
	end

	if context.Attacker then
		humanoid:SetAttribute("LastAttackerUserId", context.Attacker.UserId)
		humanoid:SetAttribute("LastDamageAt", os.clock())
	end
	-- The caller owns the exact damage calculation.  In particular,
	-- BallisticsService already applies each weapon's headshot multiplier, so it
	-- cannot be accidentally multiplied again in this central service.
	humanoid:TakeDamage(context.Damage)
	return true
end

return DamageService
