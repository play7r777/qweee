--!strict

local Workspace = game:GetService("Workspace")

local DamageService
local NetworkService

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

function ExplosionService.Explode(position: Vector3, maximumDamage: number, radius: number, attacker: Player?, source: string)
	NetworkService.FireAll("Explosion", { Position = position, Radius = radius, Source = source })
	local seen: { [Model]: boolean } = {}
	for _, part in ipairs(Workspace:GetPartBoundsInRadius(position, radius)) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			if humanoid and root and root:IsA("BasePart") and hasLineOfSight(position, model, root) then
				local distance = (root.Position - position).Magnitude
				local damage = maximumDamage * math.clamp(1 - distance / radius, 0, 1) ^ 1.45
				DamageService.ApplyDamage({
					Attacker = attacker,
					Target = model,
					Damage = damage,
					DamageType = source,
					HitPart = part,
					HitPosition = position,
				})
			end
		end
	end
end

return ExplosionService
