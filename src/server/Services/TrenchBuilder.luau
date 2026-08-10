--!strict

-- Digs the trench network out of the ground slab.
--
-- The ground is emitted as a set of slabs that tile the map *except* where a
-- trench rectangle sits, and the trench floor is laid below those holes.  The
-- exposed cut faces of the ground slabs therefore are the trench walls — no wall
-- parts exist, so nothing can drift out of alignment with the hole it lines.
--
-- Decomposition is by Z-bands: every rectangle edge contributes a band boundary,
-- and within a band the trench spans are merged into disjoint X-intervals.  What
-- is left over between them becomes ground.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TerrainConfig = require(ReplicatedStorage.Shared.Config.TerrainConfig)

local TrenchBuilder = {}

type Span = { Min: number, Max: number }

local EPSILON = 0.05

local function slab(parent: Instance, name: string, position: Vector3, size: Vector3, color: Color3, material: Enum.Material, tags: { string }): BasePart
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
	for _, value in ipairs(tags) do
		CollectionService:AddTag(created, value)
	end
	return created
end

-- Sorted, de-duplicated Z boundaries: the map edges plus every rectangle edge.
local function bandEdges(minZ: number, maxZ: number): { number }
	local edges = { minZ, maxZ }
	for _, area in ipairs(TerrainConfig.Rects) do
		table.insert(edges, area.MinZ)
		table.insert(edges, area.MaxZ)
	end
	table.sort(edges)
	local unique: { number } = {}
	for _, value in ipairs(edges) do
		local clamped = math.clamp(value, minZ, maxZ)
		local last = unique[#unique]
		if last == nil or clamped - last > EPSILON then
			table.insert(unique, clamped)
		end
	end
	return unique
end

-- Trench X-intervals crossing the band, merged so overlapping runs (a comm
-- trench meeting a front line) produce one hole rather than two stacked slabs.
local function mergedSpans(bandMin: number, bandMax: number): { Span }
	local spans: { Span } = {}
	local middle = (bandMin + bandMax) / 2
	for _, area in ipairs(TerrainConfig.Rects) do
		if area.MinZ <= middle and area.MaxZ >= middle then
			table.insert(spans, { Min = area.MinX, Max = area.MaxX })
		end
	end
	table.sort(spans, function(a, b)
		return a.Min < b.Min
	end)
	local merged: { Span } = {}
	for _, span in ipairs(spans) do
		local last = merged[#merged]
		if last and span.Min <= last.Max + EPSILON then
			last.Max = math.max(last.Max, span.Max)
		else
			table.insert(merged, { Min = span.Min, Max = span.Max })
		end
	end
	return merged
end

-- Four risers hugging one end wall, so a trench is never a pit you fall into and
-- cannot leave.  Each step is short enough for a Humanoid to walk up unaided.
local function buildStairs(parent: Instance)
	local depth = TerrainConfig.Depth
	local steps = TerrainConfig.StairSteps
	local rise = depth / steps
	for index, entry in ipairs(TerrainConfig.Stairs) do
		local facing = CFrame.Angles(0, math.rad(entry.Yaw), 0)
		for step = 1, steps do
			-- Step `step` has its tread `step` rises above the floor; the block
			-- below it is solid down to the trench floor.
			local top = TerrainConfig.GroundTop - depth + rise * step
			local height = rise * step
			local offset = (steps - step) * TerrainConfig.StairRun + TerrainConfig.StairRun / 2
			local local_ = Vector3.new(0, top - height / 2, offset)
			local world = (CFrame.new(entry.X, 0, entry.Z) * facing):PointToWorldSpace(local_)
			local size = math.abs(entry.Yaw) == 90
				and Vector3.new(TerrainConfig.StairRun, height, TerrainConfig.StairWidth)
				or Vector3.new(TerrainConfig.StairWidth, height, TerrainConfig.StairRun)
			local part = slab(parent, string.format("TrenchStair_%d_%d", index, step), world, size, TerrainConfig.RevetmentColor, Enum.Material.WoodPlanks, {})
			part.TopSurface = Enum.SurfaceType.Studs
		end
	end
end

-- A raised lip of spoil on the enemy-facing side of each east-west run.  It is
-- what you actually shelter behind once you are down in the trench.
--
-- Only the long X-runs get one, and only on the side facing the middle of the
-- map: a parapet on the far side would be a wall between the trench and your own
-- rear, and one down a communication trench would fence off its stair exits.
--
-- The lip is broken wherever another cut crosses its line — the firing bays open
-- through the front-line lip, and the communication trenches through the support
-- lip.  Without the break the slab would bridge those mouths in mid-air.
local function buildParapets(parent: Instance)
	local height = 1.6
	local halfDepth = 1.1
	for index, area in ipairs(TerrainConfig.Rects) do
		local width = area.MaxX - area.MinX
		local length = area.MaxZ - area.MinZ
		if width < 40 or width <= length then
			continue
		end
		local centreZ = (area.MinZ + area.MaxZ) / 2
		local side = centreZ > 0 and area.MinZ - halfDepth or area.MaxZ + halfDepth
		local y = TerrainConfig.GroundTop + height / 2
		local piece = 0
		local cursor = area.MinX
		local function emit(from: number, to: number)
			if to - from <= EPSILON then
				return
			end
			piece += 1
			slab(
				parent,
				string.format("Parapet_%d_%d", index, piece),
				Vector3.new((from + to) / 2, y, side),
				Vector3.new(to - from, height, halfDepth * 2),
				TerrainConfig.RevetmentColor,
				Enum.Material.Sand,
				{ "Cover" }
			)
		end
		for _, span in ipairs(mergedSpans(side - halfDepth, side + halfDepth)) do
			emit(cursor, math.clamp(span.Min, area.MinX, area.MaxX))
			cursor = math.max(cursor, math.clamp(span.Max, area.MinX, area.MaxX))
		end
		emit(cursor, area.MaxX)
	end
end

function TrenchBuilder.Build(parent: Instance, boundsX: number, boundsZ: number)
	local halfX = boundsX / 2
	local halfZ = boundsZ / 2
	local thickness = TerrainConfig.GroundThickness
	local groundY = TerrainConfig.GroundTop - thickness / 2
	local floorTop = TerrainConfig.GroundTop - TerrainConfig.Depth
	local floorHeight = thickness - TerrainConfig.Depth
	local floorY = floorTop - floorHeight / 2

	local edges = bandEdges(-halfZ, halfZ)
	local groundCount = 0
	for index = 1, #edges - 1 do
		local bandMin = edges[index]
		local bandMax = edges[index + 1]
		local bandSize = bandMax - bandMin
		if bandSize <= EPSILON then
			continue
		end
		local centreZ = (bandMin + bandMax) / 2
		local cursor = -halfX
		local spans = mergedSpans(bandMin, bandMax)
		for _, span in ipairs(spans) do
			local left = math.clamp(span.Min, -halfX, halfX)
			local right = math.clamp(span.Max, -halfX, halfX)
			if left - cursor > EPSILON then
				groundCount += 1
				slab(parent, "Ground_" .. tostring(groundCount), Vector3.new((cursor + left) / 2, groundY, centreZ), Vector3.new(left - cursor, thickness, bandSize), TerrainConfig.GroundColor, Enum.Material.LeafyGrass, { "CombatZone" })
			end
			if right - left > EPSILON then
				-- Floor of the hole this band just left open.
				slab(parent, "TrenchFloor_" .. tostring(groundCount), Vector3.new((left + right) / 2, floorY, centreZ), Vector3.new(right - left, floorHeight, bandSize), TerrainConfig.TrenchColor, Enum.Material.Ground, { "CombatZone" })
			end
			cursor = math.max(cursor, right)
		end
		if halfX - cursor > EPSILON then
			groundCount += 1
			slab(parent, "Ground_" .. tostring(groundCount), Vector3.new((cursor + halfX) / 2, groundY, centreZ), Vector3.new(halfX - cursor, thickness, bandSize), TerrainConfig.GroundColor, Enum.Material.LeafyGrass, { "CombatZone" })
		end
	end

	buildStairs(parent)
	buildParapets(parent)
	parent:SetAttribute("GroundSlabCount", groundCount)
end

-- True if the point sits in (or near) a trench, so scatter can keep trees and
-- props out of the cut.
function TrenchBuilder.IsInTrench(x: number, z: number, margin: number): boolean
	for _, area in ipairs(TerrainConfig.Rects) do
		if x >= area.MinX - margin and x <= area.MaxX + margin and z >= area.MinZ - margin and z <= area.MaxZ + margin then
			return true
		end
	end
	return false
end

return TrenchBuilder
