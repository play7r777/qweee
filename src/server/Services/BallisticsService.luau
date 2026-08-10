--!strict

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MathUtil = require(ReplicatedStorage.Shared.Util.MathUtil)

local DamageService
local NetworkService
local C4Service
local MineService
local DroneService

local BallisticsService = {}

function BallisticsService.Init(damageService, networkService, c4Service, mineService, droneService)
	DamageService = damageService
	NetworkService = networkService
	C4Service = c4Service
	MineService = mineService
	DroneService = droneService
end

function BallisticsService.FireBullet(
	player: Player,
	config,
	origin: Vector3,
	aimDirection: Vector3,
	shotIndex: number,
	aiming: boolean?,
	visualOrigin: Vector3?,
	impactPoint: Vector3?
)
	local character = player.Character
	if not character then
		return
	end
	-- A planted shot is exact.  `BaseSpread` used to apply unconditionally, so no
	-- round ever passed through the middle of the reticle even when standing still
	-- and holding a sight picture — the aim solver would put it on the dot and the
	-- cone would then nudge it off again.  Spread is now the price of *moving*.
	local spread = 0
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if humanoid.FloorMaterial == Enum.Material.Air then
			spread = config.BaseSpread + config.JumpingSpread
		elseif humanoid.MoveDirection.Magnitude > 0.15 then
			spread = config.BaseSpread + config.MovingSpread * (aiming and 0.5 or 1)
		end
	end
	local direction = spread > 0
		and MathUtil.ApplyConeSpread(aimDirection, spread, player.UserId * 1009)
	or aimDirection.Unit
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.IgnoreWater = true

	local position = origin
	local velocity = direction * config.MuzzleVelocity
	local travelled = 0
	local hitResult: RaycastResult? = nil
	local step = 1 / 60
	while travelled < config.MaxDistance do
		local displacement = velocity * step + config.Gravity * (0.5 * step * step)
		local result = Workspace:Raycast(position, displacement, rayParams)
		if result then
			hitResult = result
			travelled += (result.Position - position).Magnitude
			position = result.Position
			break
		end
		position += displacement
		travelled += displacement.Magnitude
		velocity += config.Gravity * step
	end

	-- Two origins on purpose.  `Origin` is the gun in this player's hands as
	-- everyone else sees it; `Shooter` tells the firing client to redraw from its
	-- own viewmodel barrel instead, which is where it sees the weapon.
	local traceEnd = impactPoint or position
	NetworkService.FireAll("Tracer", {
		Origin = visualOrigin or origin,
		End = traceEnd,
		Color = config.Category == "Sniper" and Color3.fromRGB(248, 215, 111) or Color3.fromRGB(255, 174, 80),
		ProjectileAssetId = config.ProjectileAssetId,
		BulletVisualDiameter = config.BulletVisualDiameter,
		BulletVisualLength = config.BulletVisualLength,
		WeaponId = config.Id,
		Shooter = player,
	})
	if not hitResult then
		return
	end
	NetworkService.FireAll("BulletImpact", {
		Position = hitResult.Position,
		Normal = hitResult.Normal,
		ProjectileAssetId = config.ProjectileAssetId,
	})
	NetworkService.FireAll("Sound", { Cue = "Bullet.Impact", Position = hitResult.Position })
	if C4Service and C4Service.HitByBullet(hitResult.Instance, player) then
		return
	end
	if MineService and MineService.HitByBullet(hitResult.Instance, player) then
		return
	end
	if DroneService and DroneService.HitByBullet(hitResult.Instance, player) then
		return
	end
	local target = hitResult.Instance:FindFirstAncestorOfClass("Model")
	if not target then
		return
	end
	local falloff = 1
	if travelled > config.DamageFalloffStart then
		local alpha = math.clamp((travelled - config.DamageFalloffStart) / math.max(1, config.DamageFalloffEnd - config.DamageFalloffStart), 0, 1)
		falloff = 1 + (config.MinimumDamageMultiplier - 1) * alpha
	end
	local hitMultiplier = hitResult.Instance.Name == "Head" and config.HeadshotMultiplier or 1
	local didDamage = DamageService.ApplyDamage({
		Attacker = player,
		Target = target,
		Damage = config.Damage * falloff * hitMultiplier,
		DamageType = "Bullet",
		HitPart = hitResult.Instance,
		HitPosition = hitResult.Position,
		WeaponId = config.Id,
	})
	if didDamage then
		NetworkService.FireClient(player, "HitMarker", { Headshot = hitMultiplier > 1 })
	end
end

return BallisticsService
