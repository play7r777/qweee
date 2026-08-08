--!strict

-- Bushes and branches fade out for whoever is standing in them, and only for
-- them.  `LocalTransparencyModifier` never replicates, so an enemy watching the
-- same bush still sees solid green cover — you cannot see out of a bush any
-- more easily than someone else can see into it.
--
-- The server marks the parts pass-through (`CanQuery = false`), which also means
-- spatial queries skip them, so the lookup is a pre-built grid instead of
-- `GetPartBoundsInRadius`.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local FoliageController = {}

local FADE = 0.78
local FADE_SPEED = 9
local MARGIN = 1.4
local CELL = 64
local SCAN_INTERVAL = 1 / 15

local grid: { [string]: { BasePart } } = {}
local cell: { [BasePart]: string } = {}
local faded: { [BasePart]: number } = {}
local inside: { [BasePart]: boolean } = {}
local scanClock = 0

local function key(x: number, z: number): string
	return string.format("%d:%d", math.floor(x / CELL), math.floor(z / CELL))
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") or cell[instance] then
		return
	end
	local bucketKey = key(instance.Position.X, instance.Position.Z)
	local bucket = grid[bucketKey]
	if not bucket then
		bucket = {}
		grid[bucketKey] = bucket
	end
	table.insert(bucket, instance)
	cell[instance] = bucketKey
end

local function unregister(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local bucketKey = cell[instance]
	if not bucketKey then
		return
	end
	cell[instance] = nil
	faded[instance] = nil
	inside[instance] = nil
	local bucket = grid[bucketKey]
	if bucket then
		local index = table.find(bucket, instance)
		if index then
			table.remove(bucket, index)
		end
	end
end

-- Exact box containment in the part's own frame, so a yawed branch fades only
-- when the camera is genuinely within it rather than within its world AABB.
local function contains(part: BasePart, point: Vector3): boolean
	local relative = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2 + Vector3.new(MARGIN, MARGIN, MARGIN)
	return math.abs(relative.X) <= half.X and math.abs(relative.Y) <= half.Y and math.abs(relative.Z) <= half.Z
end

local function rescan(eye: Vector3)
	table.clear(inside)
	local baseX = math.floor(eye.X / CELL)
	local baseZ = math.floor(eye.Z / CELL)
	for offsetX = -1, 1 do
		for offsetZ = -1, 1 do
			local bucket = grid[string.format("%d:%d", baseX + offsetX, baseZ + offsetZ)]
			if bucket then
				for _, part in ipairs(bucket) do
					if part.Parent and contains(part, eye) then
						inside[part] = true
					end
				end
			end
		end
	end
end

function FoliageController.Start()
	for _, instance in ipairs(CollectionService:GetTagged("Foliage")) do
		register(instance)
	end
	CollectionService:GetInstanceAddedSignal("Foliage"):Connect(register)
	CollectionService:GetInstanceRemovedSignal("Foliage"):Connect(unregister)

	RunService:BindToRenderStep("FrontlineFoliage", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		scanClock -= deltaTime
		if scanClock <= 0 then
			scanClock = SCAN_INTERVAL
			-- The camera sits at eye height in first person; using it rather than
			-- the root part means leaves clear exactly when they block the view.
			rescan(camera.CFrame.Position)
			for part in pairs(inside) do
				if faded[part] == nil then
					faded[part] = 0
				end
			end
		end

		local alpha = math.min(1, deltaTime * FADE_SPEED)
		for part, value in pairs(faded) do
			if not part.Parent then
				faded[part] = nil
			else
				local target = inside[part] and FADE or 0
				local stepped = value + (target - value) * alpha
				if target == 0 and stepped <= 0.01 then
					part.LocalTransparencyModifier = 0
					faded[part] = nil
				else
					part.LocalTransparencyModifier = stepped
					faded[part] = stepped
				end
			end
		end
	end)

	-- Respawning somewhere else should not leave a bush faded behind you.
	player.CharacterAdded:Connect(function()
		for part in pairs(faded) do
			if part.Parent then
				part.LocalTransparencyModifier = 0
			end
		end
		table.clear(faded)
		table.clear(inside)
	end)
end

return FoliageController
