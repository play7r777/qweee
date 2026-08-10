--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetLibrary = require(ReplicatedStorage.Shared.AssetLibrary)
local MapConfig = require(ReplicatedStorage.Shared.Config.MapConfig)
local ForestBuilder = require(script.Parent.ForestBuilder)
local TrenchBuilder = require(script.Parent.TrenchBuilder)

local ArenaService = {}

-- Old Studio places can contain Roblox's default centre SpawnLocation outside
-- the Rojo-managed map. Keep it enabled as a fallback spawn, but remove only
-- its visible white marker; SpawnService still moves characters to team spawns.
local function hideLegacyCenterSpawn()
	for _, instance in ipairs(Workspace:GetDescendants()) do
		if instance:IsA("SpawnLocation") then
			local flatPosition = Vector2.new(instance.Position.X, instance.Position.Z)
			if flatPosition.Magnitude <= 16 then
				instance.Transparency = 1
				instance.CanCollide = false
				instance.CanQuery = false
				instance.CanTouch = false
				instance.CastShadow = false
				for _, visual in ipairs(instance:GetDescendants()) do
					if visual:IsA("Decal") or visual:IsA("Texture") then
						visual.Transparency = 1
					end
				end
			end
		end
	end
end

local function tag(instance: Instance, tags: { string })
	for _, value in ipairs(tags) do
		CollectionService:AddTag(instance, value)
	end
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
	if instance:IsA("BasePart") then
		instance.Anchored = true
		instance.CanCollide = true
	end
end

-- Imported OBJ groups arrive named after their material (`M_Foliage`), which is
-- the same convention `AssetLibrary` already keys its fallback palette on.
local FOLIAGE_PATTERNS = { "foliage", "leaf", "leaves", "bush", "shrub" }

local function isFoliage(name: string): boolean
	local lower = string.lower(name)
	for _, pattern in ipairs(FOLIAGE_PATTERNS) do
		if string.find(lower, pattern, 1, true) then
			return true
		end
	end
	return false
end

-- Green growth is scenery, not cover: players push straight through it and
-- bullets ignore it.  Only the trunk of a tree stays solid.  The `Foliage` tag
-- is what the client watches to fade the branches it is standing inside.
local function softenFoliage(asset: Instance)
	local function soften(instance: Instance)
		if instance:IsA("BasePart") and isFoliage(instance.Name) then
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			instance.CastShadow = false
			CollectionService:AddTag(instance, "Foliage")
		end
	end
	soften(asset)
	for _, descendant in ipairs(asset:GetDescendants()) do
		soften(descendant)
	end
end

local function scaleAsset(asset: Instance, scale: number)
	if scale == 1 then
		return
	end
	if asset:IsA("Model") then
		asset:ScaleTo(scale)
	elseif asset:IsA("BasePart") then
		asset.Size *= scale
	end
end

local function placeAsset(parent: Instance, placement: MapConfig.AssetPlacement)
	local asset = AssetLibrary.CloneOrFallback(placement.Id)
	if not asset then
		return
	end
	asset.Name = placement.Id
	anchor(asset)
	-- After `anchor`, which turns collision on for every descendant.
	softenFoliage(asset)
	scaleAsset(asset, placement.Scale or 1)
	local target = CFrame.new(placement.Position) * CFrame.Angles(0, math.rad(placement.Yaw), 0)
	if asset:IsA("Model") then
		asset:PivotTo(target)
	elseif asset:IsA("BasePart") then
		asset.CFrame = target
	end
	asset.Parent = parent
	tag(asset, placement.Tags)
end

local function fence(parent: Instance, position: Vector3, yaw: number)
	placeAsset(parent, {
		Id = "fence_segment_01",
		Position = position,
		Yaw = yaw,
		Scale = 1.65,
		Tags = { "Cover", "Decorative", "Fence" },
	})
end

local function buildFences(map: Instance)
	-- The village is deliberately enclosed by repeated physical fence segments,
	-- rather than one oversized textured plane.
	for coordinate = -232, 232, 13 do
		fence(map, Vector3.new(coordinate, 0, 236), 0)
		fence(map, Vector3.new(coordinate, 0, -236), 0)
		fence(map, Vector3.new(236, 0, coordinate), 90)
		fence(map, Vector3.new(-236, 0, coordinate), 90)
	end
	-- The interior fences that used to run at z = ±82 are gone: they sat right on
	-- the lip of the front-line trench, so you could not climb out without
	-- vaulting a fence first.
end

local function buildForest(map: Instance)
	ForestBuilder.Build(map, 260, 340)
	ForestBuilder.Undergrowth(map, 150, 320)
end

local function buildWorldBounds(map: Instance)
	local halfX = MapConfig.Bounds.X / 2
	local halfZ = MapConfig.Bounds.Z / 2
	local boundaryColor = Color3.fromRGB(69, 75, 61)
	for _, data in ipairs({
		{ "WorldNorth", Vector3.new(0, 44, -halfZ), Vector3.new(MapConfig.Bounds.X, 96, 8) },
		{ "WorldSouth", Vector3.new(0, 44, halfZ), Vector3.new(MapConfig.Bounds.X, 96, 8) },
		{ "WorldWest", Vector3.new(-halfX, 44, 0), Vector3.new(8, 96, MapConfig.Bounds.Z) },
		{ "WorldEast", Vector3.new(halfX, 44, 0), Vector3.new(8, 96, MapConfig.Bounds.Z) },
	}) do
		local wall = part(map, data[1], data[2], data[3], boundaryColor, Enum.Material.Slate, { "WorldBoundary" })
		wall.Transparency = 1
	end
end

function ArenaService.Build()
	hideLegacyCenterSpawn()
	local previous = Workspace:FindFirstChild("Map")
	if previous then
		previous:Destroy()
	end
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace
	map:SetAttribute("MapId", MapConfig.MapId)

	-- Ground and trenches are one operation: the trenches are holes cut in the
	-- ground slab, so the walls you stand against are the earth itself.  The two
	-- asphalt roads that used to cross the map are gone with it — a forest with a
	-- dual carriageway through it was the single biggest reason the place read as
	-- a car park.
	TrenchBuilder.Build(map, MapConfig.Bounds.X, MapConfig.Bounds.Z)
	-- Zone volumes are 640x48x250 invisible boxes that overlap each other across
	-- the middle of the map.  `CanCollide = false` keeps players out of them but
	-- does nothing for raycasts, so every bullet stopped dead on the first zone
	-- boundary it crossed and left an impact mark hanging in mid-air.  They exist
	-- purely to carry the `Zone` attribute, so nothing should ever query them.
	for _, zone in ipairs(MapConfig.Zones) do
		local marker = part(map, "Zone_" .. zone.Name, zone.Position, zone.Size, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { "CombatZone" })
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
		marker:SetAttribute("Zone", zone.Name)
	end
	for teamId, positions in pairs(MapConfig.Spawns) do
		for index, position in ipairs(positions) do
			local spawn = part(map, "Spawn_" .. teamId .. "_" .. tostring(index), position + Vector3.new(0, 0.25, 0), Vector3.new(9, 0.5, 9), Color3.new(1, 1, 1), Enum.Material.ForceField, { "PlayerSpawn" })
			spawn.Transparency = 1
			spawn.CanCollide = false
			spawn.CanQuery = false
			spawn.CanTouch = false
			spawn:SetAttribute("TeamId", teamId)
		end
	end
	for _, placement in ipairs(MapConfig.Placements) do
		placeAsset(map, placement)
	end
	-- Staggered cover down the middle, skipping anything that would straddle a
	-- trench lip and block the way in.
	for index = -10, 10 do
		local z = index * 28
		for _, data in ipairs({ { "CoverA", -31, z + 10 }, { "CoverB", 31, z - 10 } }) do
			local x = data[2] :: number
			local at = data[3] :: number
			if not TrenchBuilder.IsInTrench(x, at, 5) then
				part(map, data[1] .. "_" .. tostring(index), Vector3.new(x, 1.2, at), Vector3.new(8, 2.4, 1.25), Color3.fromRGB(117, 112, 98), Enum.Material.Concrete, { "Cover" })
			end
		end
	end
	for _, x in ipairs({ -160, 160 }) do
		part(map, "SpawnBunker_" .. tostring(x), Vector3.new(x, 4, 304), Vector3.new(42, 8, 5), Color3.fromRGB(92, 100, 89), Enum.Material.Concrete, { "Cover" })
		part(map, "SpawnBunkerSouth_" .. tostring(x), Vector3.new(x, 4, -304), Vector3.new(42, 8, 5), Color3.fromRGB(92, 100, 89), Enum.Material.Concrete, { "Cover" })
	end
	buildFences(map)
	buildForest(map)
	buildWorldBounds(map)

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
