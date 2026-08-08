--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

type ProjectileRecord = { Part: BasePart, Owner: Player, Config: any, Velocity: Vector3, Age: number }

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
				part.CFrame = CFrame.lookAt(part.Position + displacement, part.Position + displacement + record.Velocity)
				record.Velocity += record.Config.Gravity * deltaTime
			end
		end
	end)
end

function ProjectileService.Launch(owner: Player, config, origin: Vector3, direction: Vector3)
	local rocket = importedRocket(config) or Instance.new("Part")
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
	rocket.CFrame = CFrame.lookAt(origin, origin + direction) * CFrame.Angles(0, math.pi / 2, 0)
	rocket.Parent = Workspace
	active[rocket] = { Part = rocket, Owner = owner, Config = config, Velocity = direction * config.MuzzleVelocity, Age = 0 }
	Debris:AddItem(rocket, 9)
	NetworkService.FireAll("RocketLaunch", { Position = origin, Direction = direction })
end

return ProjectileService
