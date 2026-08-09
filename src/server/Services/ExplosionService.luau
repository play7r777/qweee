--!strict

local Workspace = game:GetService("Workspace")

local DamageService
local NetworkService
local ReactiveC4
local ReactiveMines

local ExplosionService = {}

local function hasLineOfSight(origin: Vector3, target: Model, targetRoot: BasePart): boolean
	local offset = targetRoot.Position - origin
	if offset.Magnitude < 0.1 then return true end
	local result = Workspace:Raycast(origin, offset)
	return result == nil or result.Instance:IsDescendantOf(target)
end

function ExplosionService.Init(damageService, networkService)
	DamageService = damageService
	NetworkService = networkService
end

function ExplosionService.ConfigureReactiveExplosives(c4Service, mineService)
	ReactiveC4 = c4Service
	ReactiveMines = mineService
end

function ExplosionService.Explode(position: Vector3, maximumDamage: number, radius: number, attacker: Player?, source: string, options: { AllowSelfDamage: boolean? }?)
	NetworkService.FireAll("Explosion", { Position = position, Radius = radius, Source = source })
	NetworkService.FireAll("Sound", { Cue = "Explosion." .. source, Position = position })
	local seen: { [Humanoid]: boolean } = {}
	for _, part in ipairs(Workspace:GetPartBoundsInRadius(position, radius)) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			if humanoid and not seen[humanoid] and root and root:IsA("BasePart") and hasLineOfSight(position, model, root) then
				seen[humanoid] = true
				local distance = (root.Position - position).Magnitude
				local damage = maximumDamage * math.clamp(1 - distance / radius, 0, 1) ^ 1.45
				DamageService.ApplyDamage({
					Attacker = attacker,
					Target = model,
					Damage = damage,
					DamageType = source,
					HitPart = part,
					HitPosition = position,
					AllowSelfDamage = options and options.AllowSelfDamage,
				})
			end
		end
	end
	if ReactiveC4 then
		ReactiveC4.TriggerInRadius(position, radius, attacker)
	end
	if ReactiveMines then
		ReactiveMines.TriggerInRadius(position, radius, attacker)
	end
end

return ExplosionService
