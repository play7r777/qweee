--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AssetOrientation = require(ReplicatedStorage.Shared.Config.AssetOrientation)

-- `Nose` is the turn from the projectile mesh's own modelling axis onto the -Z
-- that lookAt points down the flight path.  It has to be carried on the record:
-- the flight step below rebuilds the CFrame every frame, and rebuilding it from
-- lookAt alone would throw the correction away one frame after launch and leave
-- the rocket flying sideways.
type ProjectileRecord = { Part: BasePart, Owner: Player, Config: any, Velocity: Vector3, Age: number, Nose: CFrame }

local ProjectileService = {}
local ExplosionService
local NetworkService
local active: { [BasePart]: ProjectileRecord } = {}

local function importedRocket(config): BasePart?
	local templates = ReplicatedStorage:FindFirstChild("AssetTemplates")
	local source = templates and templates:FindFirstChild(config.ProjectileAssetId)
	if not source then
		return nil
	end
	if source:IsA("BasePart") then
		return source:Clone()
	end
	for _, descendant in ipairs(source:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant:Clone()
		end
	end
	return nil
end

function ProjectileService.Init(explosionService, networkService)
	ExplosionService = explosionService
	NetworkService = networkService
	RunService.Heartbeat:Connect(function(deltaTime)
		for part, record in pairs(active) do
			if not part.Parent then
				active[part] = nil
				continue
			end
			record.Age += deltaTime
			if record.Age > 8 then
				active[part] = nil
				part:Destroy()
				continue
			end
			local displacement = record.Velocity * deltaTime + record.Config.Gravity * (0.5 * deltaTime * deltaTime)
			local parameters = RaycastParams.new()
			parameters.FilterType = Enum.RaycastFilterType.Exclude
			parameters.FilterDescendantsInstances = record.Owner.Character and { record.Owner.Character } or {}
			local result = Workspace:Raycast(part.Position, displacement, parameters)
			if result then
				active[part] = nil
				ExplosionService.Explode(result.Position, record.Config.ExplosionDamage, record.Config.ExplosionRadius, record.Owner, "RPG")
				part:Destroy()
			else
				part.CFrame = CFrame.lookAt(part.Position + displacement, part.Position + displacement + record.Velocity) * record.Nose
				record.Velocity += record.Config.Gravity * deltaTime
			end
		end
	end)
end

function ProjectileService.Launch(owner: Player, config, origin: Vector3, direction: Vector3)
	local imported = importedRocket(config)
	local rocket = imported or Instance.new("Part")
	rocket.Name = "RPGProjectile"
	if rocket:IsA("Part") then
		rocket.Shape = Enum.PartType.Cylinder
		rocket.Size = Vector3.new(0.32, 1.45, 0.32)
		rocket.Material = Enum.Material.Metal
		rocket.Color = Color3.fromRGB(88, 100, 82)
	end
	rocket.Anchored = true
	rocket.CanCollide = false
	rocket.CanTouch = false
	rocket.CanQuery = false
	-- lookAt aims -Z along the flight path; this turn brings the projectile's own
	-- nose onto it.  A quarter turn is right for the cylinder fallback, whose
	-- round axis is X, and for any import measured to be modelled the same way.
	local nose = (imported and AssetOrientation.Get(config.ProjectileAssetId)) or CFrame.Angles(0, math.pi / 2, 0)
	rocket.CFrame = CFrame.lookAt(origin, origin + direction) * nose
	rocket.Parent = Workspace
	active[rocket] = { Part = rocket, Owner = owner, Config = config, Velocity = direction * config.MuzzleVelocity, Age = 0, Nose = nose }
	Debris:AddItem(rocket, 9)
	NetworkService.FireAll("RocketLaunch", { Position = origin, Direction = direction })
end

return ProjectileService
