--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetLibrary = require(ReplicatedStorage.Shared.AssetLibrary)
local MapConfig = require(ReplicatedStorage.Shared.Config.MapConfig)

local ArenaService = {}

local function tag(instance: Instance, tags: { string })
	for _, value in ipairs(tags) do CollectionService:AddTag(instance, value) end
end

local function part(parent: Instance, name: string, position: Vector3, size: Vector3, color: Color3, material: Enum.Material, tags: { string }): BasePart
	local created = Instance.new("Part")
	created.Name = name
	created.Anchored = true
	created.Size = size
	created.Position = position
	created.Color = color
	created.Material = material
	created.TopSurface = Enum.SurfaceType.Smooth
	created.BottomSurface = Enum.SurfaceType.Smooth
	created.Parent = parent
	tag(created, tags)
	return created
end

local function anchor(instance: Instance)
	for _, descendant in ipairs(instance:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = true
		end
	end
	if instance:IsA("BasePart") then instance.Anchored = true; instance.CanCollide = true end
end

local function placeAsset(parent: Instance, placement)
	local asset = AssetLibrary.CloneOrFallback(placement.Id)
	if not asset then return end
	asset.Name = placement.Id
	anchor(asset)
	local target = CFrame.new(placement.Position) * CFrame.Angles(0, math.rad(placement.Yaw), 0)
	if asset:IsA("Model") then asset:PivotTo(target) elseif asset:IsA("BasePart") then asset.CFrame = target end
	asset.Parent = parent
	tag(asset, placement.Tags)
end

function ArenaService.Build()
	local previous = Workspace:FindFirstChild("Map")
	if previous then previous:Destroy() end
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then baseplate:Destroy() end
	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace
	map:SetAttribute("MapId", MapConfig.MapId)

	part(map, "Battlefield", Vector3.new(0, -3, 0), MapConfig.Bounds, Color3.fromRGB(73, 68, 53), Enum.Material.Ground, { "CombatZone" })
	part(map, "NorthSouthRoad", Vector3.new(0, 0.05, 0), Vector3.new(18, 0.25, 205), Color3.fromRGB(58, 58, 54), Enum.Material.Asphalt, { "CombatZone" })
	part(map, "EastWestRoad", Vector3.new(0, 0.05, 0), Vector3.new(205, 0.25, 17), Color3.fromRGB(58, 58, 54), Enum.Material.Asphalt, { "CombatZone" })
	for _, zone in ipairs(MapConfig.Zones) do
		local marker = part(map, "Zone_" .. zone.Name, zone.Position, zone.Size, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { "CombatZone" })
		marker.Transparency = 1
		marker.CanCollide = false
		marker:SetAttribute("Zone", zone.Name)
	end
	for teamId, positions in pairs(MapConfig.Spawns) do
		for index, position in ipairs(positions) do
			local spawn = part(map, "Spawn_" .. teamId .. "_" .. tostring(index), position + Vector3.new(0, 0.25, 0), Vector3.new(7, 0.5, 7), Color3.new(1, 1, 1), Enum.Material.ForceField, { "PlayerSpawn" })
			spawn.Transparency = 1
			spawn.CanCollide = false
			spawn:SetAttribute("TeamId", teamId)
		end
	end
	for _, placement in ipairs(MapConfig.Placements) do placeAsset(map, placement) end
	for index = -4, 4 do
		local z = index * 20
		part(map, "CoverA_" .. tostring(index), Vector3.new(-14, 1.2, z + 7), Vector3.new(5.5, 2.4, 1.2), Color3.fromRGB(117, 112, 98), Enum.Material.Concrete, { "Cover" })
		part(map, "CoverB_" .. tostring(index), Vector3.new(14, 1.2, z - 7), Vector3.new(5.5, 2.4, 1.2), Color3.fromRGB(117, 112, 98), Enum.Material.Concrete, { "Cover" })
	end
	for _, x in ipairs({ -88, 88 }) do
		part(map, "SpawnBunker_" .. tostring(x), Vector3.new(x, 4, 82), Vector3.new(30, 8, 4), Color3.fromRGB(92, 100, 89), Enum.Material.Concrete, { "Cover" })
		part(map, "SpawnBunkerSouth_" .. tostring(x), Vector3.new(x, 4, -82), Vector3.new(30, 8, 4), Color3.fromRGB(92, 100, 89), Enum.Material.Concrete, { "Cover" })
	end

	Lighting.ClockTime = 15.2
	Lighting.Brightness = 2.1
	Lighting.Ambient = Color3.fromRGB(86, 91, 98)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.34
	atmosphere.Haze = 1.4
	atmosphere.Color = Color3.fromRGB(186, 194, 201)
	atmosphere.Parent = Lighting
	return map
end

return ArenaService
