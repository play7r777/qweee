--!strict

-- The trench network in plan view.  Every entry is an axis-aligned rectangle in
-- world X/Z; the terrain builder subtracts them from the ground slab and floors
-- the holes underneath, so the cut faces of the ground *are* the trench walls.
-- Nothing here is a wall part, which is why the trenches read as dug rather than
-- as boxes stacked on a field.

export type Rect = { MinX: number, MinZ: number, MaxX: number, MaxZ: number }
export type Stair = { X: number, Z: number, Yaw: number }

local rects: { Rect } = {}
local stairs: { Stair } = {}

local function rect(minX: number, minZ: number, maxX: number, maxZ: number)
	table.insert(rects, { MinX = minX, MinZ = minZ, MaxX = maxX, MaxZ = maxZ })
end

local function stair(x: number, z: number, yaw: number)
	table.insert(stairs, { X = x, Z = z, Yaw = yaw })
end

-- A trench run along X, with firing bays pushed out toward the enemy.  The bays
-- are what let a defender shoot down the length of no-man's-land without
-- standing in the through-route.
local function frontLine(fromX: number, toX: number, centreZ: number, width: number, baySign: number)
	local half = width / 2
	rect(fromX, centreZ - half, toX, centreZ + half)
	local bayDepth = 11
	local near = centreZ + baySign * half
	local far = centreZ + baySign * (half + bayDepth)
	-- Mirrored about x = 0 so neither flank gets the deeper set.
	for step = 0, 3 do
		local offset = 23 + step * 46
		for _, x in ipairs({ -offset, offset }) do
			rect(x - 7, math.min(near, far), x + 7, math.max(near, far))
		end
	end
end

local function commTrench(x: number, fromZ: number, toZ: number, width: number)
	local half = width / 2
	rect(x - half, fromZ, x + half, toZ)
end

local FRONT_Z = 58
local SUPPORT_Z = 152
local MAIN_WIDTH = 9
local COMM_WIDTH = 7

-- North is TeamA (positive Z); its bays face south, into the middle.
frontLine(-212, 212, FRONT_Z, MAIN_WIDTH, -1)
frontLine(-212, 212, -FRONT_Z, MAIN_WIDTH, 1)
rect(-176, SUPPORT_Z - 4, 176, SUPPORT_Z + 4)
rect(-176, -SUPPORT_Z - 4, 176, -SUPPORT_Z + 4)

for _, x in ipairs({ -152, -58, 58, 152 }) do
	commTrench(x, FRONT_Z, SUPPORT_Z, COMM_WIDTH)
	commTrench(x, -SUPPORT_Z, -FRONT_Z, COMM_WIDTH)
end

-- Ways in and out.  A stair sits *on* a trench wall, and its yaw points from
-- that wall back into the trench — which is the direction the steps recede as
-- they get shorter, so a player down on the floor climbs toward the wall and
-- steps out at ground level.
local COMM_HALF = COMM_WIDTH / 2
for _, side in ipairs({ 1, -1 }) do
	local front = side * FRONT_Z
	local support = side * SUPPORT_Z
	local commZ = side * (FRONT_Z + SUPPORT_Z) / 2
	stair(-176, support, 90)
	stair(176, support, -90)
	stair(-212, front, 90)
	stair(212, front, -90)
	for _, x in ipairs({ -152, -58 }) do
		stair(x - COMM_HALF, commZ, 90)
	end
	for _, x in ipairs({ 58, 152 }) do
		stair(x + COMM_HALF, commZ, -90)
	end
end

return table.freeze({
	-- Ground top sits at y = 0; the slab hangs down from there.
	GroundTop = 0,
	GroundThickness = 16,
	Depth = 7,
	Rects = table.freeze(rects),
	Stairs = table.freeze(stairs),
	-- Four risers from the trench floor to the lip.
	StairSteps = 4,
	StairWidth = 6,
	StairRun = 1.6,
	GroundColor = Color3.fromRGB(66, 78, 48),
	TrenchColor = Color3.fromRGB(88, 73, 51),
	RevetmentColor = Color3.fromRGB(116, 104, 74),
})
