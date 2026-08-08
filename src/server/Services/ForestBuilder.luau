--!strict

-- Builds the forest.  `forest_pine_01` has no imported mesh, so the asset
-- pipeline was falling back to a single grey slate box half-sunk in the ground —
-- which is what made the map read as bare asphalt with markers on it.  These are
-- built from primitives instead: a trunk and four tapering skirts of needles.
--
-- Every part of a tree is pass-through.  You walk straight into the branches,
-- bullets ignore them, and the `Foliage` tag lets the client fade whatever you
-- are standing inside — so a pine is concealment, never cover.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapConfig = require(ReplicatedStorage.Shared.Config.MapConfig)
local TrenchBuilder = require(script.Parent.TrenchBuilder)

local ForestBuilder = {}

local TIERS = 4
local TRUNK_COLOR = Color3.fromRGB(72, 54, 38)
local NEEDLE_COLORS = {
	Color3.fromRGB(44, 71, 42),
	Color3.fromRGB(38, 62, 39),
	Color3.fromRGB(51, 78, 46),
	Color3.fromRGB(34, 56, 35),
}

-- Nothing on a tree collides or answers a raycast; `CastShadow` stays on so the
-- canopy still darkens the ground underneath it.
local function foliagePart(parent: Instance, name: string, cframe: CFrame, size: Vector3, color: Color3, shape: Enum.PartType): BasePart
	local created = Instance.new("Part")
	created.Name = name
	created.Anchored = true
	created.CanCollide = false
	created.CanQuery = false
	created.CanTouch = false
	created.Shape = shape
	created.Size = size
	created.CFrame = cframe
	created.Color = color
	created.Material = Enum.Material.Grass
	created.Parent = parent
	CollectionService:AddTag(created, "Foliage")
	return created
end

-- A Roblox cylinder runs along its X axis, so a standing trunk has to be rolled
-- a quarter turn about Z.
local function upright(position: Vector3, yaw: number): CFrame
	return CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.rad(90))
end

local function pine(parent: Instance, position: Vector3, height: number, yaw: number, tint: Color3): Model
	local model = Instance.new("Model")
	model.Name = "ForestPine"

	local trunkHeight = height * 0.82
	local trunkWidth = math.max(0.9, height * 0.052)
	local trunk = foliagePart(
		model,
		"PineTrunk",
		upright(position + Vector3.new(0, trunkHeight / 2, 0), yaw),
		Vector3.new(trunkHeight, trunkWidth, trunkWidth),
		TRUNK_COLOR,
		Enum.PartType.Cylinder
	)
	trunk.Material = Enum.Material.Wood
	model.PrimaryPart = trunk

	-- Skirts of needles, widest at the bottom, overlapping so the silhouette
	-- tapers instead of stepping.
	local skirtBase = height * 0.24
	local skirtTop = height * 0.98
	for tier = 1, TIERS do
		local alpha = (tier - 1) / TIERS
		local y = skirtBase + (skirtTop - skirtBase) * alpha
		local radius = height * (0.30 - 0.055 * tier)
		local thickness = height * 0.145
		foliagePart(
			model,
			"PineNeedles",
			upright(position + Vector3.new(0, y + thickness / 2, 0), yaw + tier * 0.5),
			Vector3.new(thickness, radius * 2, radius * 2),
			tint,
			Enum.PartType.Cylinder
		)
	end

	-- The leader, so the tree comes to a point rather than a flat disc.
	foliagePart(
		model,
		"PineCrown",
		upright(position + Vector3.new(0, skirtTop + height * 0.06, 0), yaw),
		Vector3.new(height * 0.16, height * 0.06, height * 0.06),
		tint,
		Enum.PartType.Cylinder
	)

	model.Parent = parent
	CollectionService:AddTag(model, "Forest")
	return model
end

-- Keeps trees off the buildings and props the map config already places.
local function nearPlacement(x: number, z: number): boolean
	for _, placement in ipairs(MapConfig.Placements) do
		local dx = placement.Position.X - x
		local dz = placement.Position.Z - z
		if dx * dx + dz * dz < 26 * 26 then
			return true
		end
	end
	return false
end

local function nearSpawn(x: number, z: number): boolean
	for _, positions in pairs(MapConfig.Spawns) do
		for _, position in ipairs(positions) do
			local dx = position.X - x
			local dz = position.Z - z
			if dx * dx + dz * dz < 34 * 34 then
				return true
			end
		end
	end
	return false
end

-- A fixed seed, so every server grows the same forest: a tree must not appear
-- where a player has already taken cover on another machine.
--
-- Deriving x and z from arithmetic on the loop index (`index * 149 % span`) is
-- tempting and wrong — both coordinates end up linear in the index, so the trees
-- land on a lattice diagonal and the forest reads as planted rows.
local SEED = 20260808

function ForestBuilder.Build(parent: Instance, count: number, reach: number): number
	local rng = Random.new(SEED)
	local placed = 0
	for _ = 1, count do
		local x = rng:NextNumber(-reach, reach)
		local z = rng:NextNumber(-reach, reach)
		local height = rng:NextNumber(26, 47)
		local yaw = rng:NextNumber(0, math.pi * 2)
		local tint = NEEDLE_COLORS[rng:NextInteger(1, #NEEDLE_COLORS)]
		-- Drawn unconditionally above so a rejected position does not shift the
		-- shape of every tree after it.
		if TrenchBuilder.IsInTrench(x, z, 9) or nearPlacement(x, z) or nearSpawn(x, z) then
			continue
		end
		pine(parent, Vector3.new(x, 0, z), height, yaw, tint)
		placed += 1
	end
	parent:SetAttribute("ForestTreeCount", placed)
	return placed
end

-- Low scrub between the trees.  Same rules as a pine: concealment only.
function ForestBuilder.Undergrowth(parent: Instance, count: number, reach: number)
	local rng = Random.new(SEED + 1)
	for _ = 1, count do
		local x = rng:NextNumber(-reach, reach)
		local z = rng:NextNumber(-reach, reach)
		local radius = rng:NextNumber(2.4, 4.6)
		local yaw = rng:NextNumber(0, math.pi * 2)
		local tint = NEEDLE_COLORS[rng:NextInteger(1, #NEEDLE_COLORS)]
		if TrenchBuilder.IsInTrench(x, z, 5) or nearSpawn(x, z) then
			continue
		end
		local bush = foliagePart(
			parent,
			"Bush",
			CFrame.new(x, radius * 0.55, z) * CFrame.Angles(0, yaw, 0),
			Vector3.new(radius * 2, radius * 1.1, radius * 2),
			tint,
			Enum.PartType.Ball
		)
		bush.Material = Enum.Material.LeafyGrass
	end
end

return ForestBuilder
