--!strict

-- Builds a complete third-person weapon model for every Tool.  Studio-imported
-- OBJ meshes are preferred; the low-poly assembly keeps the inventory usable
-- immediately when those templates have not yet been imported.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetOrientation = require(ReplicatedStorage.Shared.Config.AssetOrientation)

local WeaponModelFactory = {}

-- What imports used to get unconditionally.  Kept as the fallback so meshes with
-- no measured entry in AssetOrientation behave exactly as they did before.
local LEGACY_IMPORT_ROTATION = CFrame.Angles(0, math.rad(180), 0)

local function firstBasePart(root: Instance): BasePart?
	if root:IsA("BasePart") then
		return root
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

local function prepare(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = true
end

local function weld(handle: BasePart, part: BasePart)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = handle
	joint.Part1 = part
	joint.Parent = part
end

local function component(
	visual: Model,
	handle: BasePart,
	name: string,
	size: Vector3,
	transform: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): BasePart
	local created = Instance.new("Part")
	created.Name = name
	created.Size = size
	created.Color = color
	created.Material = material
	if shape then
		created.Shape = shape
	end
	created.CFrame = handle.CFrame * transform
	prepare(created)
	created.Parent = visual
	weld(handle, created)
	return created
end

local function fallbackVisual(tool: Tool, handle: BasePart, config): Model
	local visual = Instance.new("Model")
	visual.Name = "WeaponVisual"
	visual:SetAttribute("AssetId", config.AssetId)
	visual.Parent = tool
	local metal = Color3.fromRGB(54, 63, 55)
	local camo = Color3.fromRGB(67, 83, 51)
	local rubber = Color3.fromRGB(28, 31, 27)
	-- Proportions are deliberately close to real-world scale against a ~5-stud
	-- Roblox character.  The first pass built a rifle over six studs long, which
	-- dwarfed the body in third person and filled the whole screen in first.
	local root = component(visual, handle, "BodyCore", Vector3.new(0.42, 0.44, 1.25), CFrame.new(0, 0.02, -0.34), metal, Enum.Material.Metal)
	visual.PrimaryPart = root

	if config.Category == "Pistol" then
		component(visual, handle, "Slide", Vector3.new(0.36, 0.24, 0.92), CFrame.new(0, 0.23, -0.52), metal, Enum.Material.Metal)
		component(visual, handle, "Grip", Vector3.new(0.32, 0.74, 0.42), CFrame.new(0, -0.40, 0.18) * CFrame.Angles(math.rad(-14), 0, 0), rubber, Enum.Material.SmoothPlastic)
	elseif config.Category == "Rocket" then
		component(visual, handle, "LauncherTube", Vector3.new(0.52, 0.52, 2.95), CFrame.new(0, 0.03, -1.28), camo, Enum.Material.Metal, Enum.PartType.Cylinder)
		component(visual, handle, "RearPad", Vector3.new(0.70, 0.70, 0.40), CFrame.new(0, 0.03, 0.40), rubber, Enum.Material.SmoothPlastic)
		component(visual, handle, "FrontSight", Vector3.new(0.18, 0.34, 0.22), CFrame.new(0, 0.38, -2.20), metal, Enum.Material.Metal)
	else
		local barrelLength = config.Category == "Sniper" and 2.55 or (config.Category == "LMG" and 2.05 or 1.60)
		component(visual, handle, "Receiver", Vector3.new(0.50, 0.45, 1.36), CFrame.new(0, 0.04, -0.44), metal, Enum.Material.Metal)
		component(visual, handle, "Stock", Vector3.new(0.44, 0.45, 1.02), CFrame.new(0, -0.04, 0.72), camo, Enum.Material.SmoothPlastic)
		component(visual, handle, "Barrel", Vector3.new(0.18, 0.18, barrelLength), CFrame.new(0, 0.08, -1.05 - barrelLength / 2), metal, Enum.Material.Metal, Enum.PartType.Cylinder)
		component(visual, handle, "Grip", Vector3.new(0.34, 0.74, 0.42), CFrame.new(0, -0.42, 0.06) * CFrame.Angles(math.rad(-13), 0, 0), rubber, Enum.Material.SmoothPlastic)
		if config.Category == "Sniper" then
			component(visual, handle, "Scope", Vector3.new(0.28, 0.28, 1.16), CFrame.new(0, 0.34, -0.48), Color3.fromRGB(32, 37, 32), Enum.Material.Metal, Enum.PartType.Cylinder)
		elseif config.Category == "LMG" then
			component(visual, handle, "Drum", Vector3.new(0.66, 0.66, 0.44), CFrame.new(0, -0.42, -0.14), metal, Enum.Material.Metal, Enum.PartType.Cylinder)
		else
			component(visual, handle, "Magazine", Vector3.new(0.38, 0.86, 0.48), CFrame.new(0, -0.40, -0.10) * CFrame.Angles(math.rad(-11), 0, 0), rubber, Enum.Material.SmoothPlastic)
		end
	end
	return visual
end

-- Untransformed extents of whatever the template turned out to be.
local function extentsSize(instance: Instance): Vector3
	if instance:IsA("BasePart") then
		return instance.Size
	elseif instance:IsA("Model") then
		local _, size = instance:GetBoundingBox()
		return size
	end
	return Vector3.one
end

-- How deep the mesh reaches along Handle Z once `rotation` has been applied.  The
-- standard extent-of-a-rotated-box sum: each local axis contributes its own size
-- scaled by how much of it now points along Z.
local function rotatedDepth(size: Vector3, rotation: CFrame): number
	return math.abs(rotation.RightVector.Z) * size.X
		+ math.abs(rotation.UpVector.Z) * size.Y
		+ math.abs(rotation.LookVector.Z) * size.Z
end

local function importedVisual(tool: Tool, handle: BasePart, config): Model?
	local templates = ReplicatedStorage:FindFirstChild("AssetTemplates")
	local source = templates and templates:FindFirstChild(config.AssetId)
	if not source then
		return nil
	end
	local visual = Instance.new("Model")
	visual.Name = "WeaponVisual"
	visual:SetAttribute("AssetId", config.AssetId)
	visual.Parent = tool
	local clone = source:Clone()
	clone.Parent = visual
	local root = firstBasePart(clone)
	if not root then
		visual:Destroy()
		return nil
	end

	-- Turn the mesh onto the axes the rest of this file assumes — bore down -Z,
	-- up +Y.  A generator that modelled the AK along X delivers it lying on its
	-- side with the barrel pointing sideways, and `boreAxis` below would then
	-- measure the gun's 0.18-wide flank and report that as the barrel.
	local rotation = AssetOrientation.Get(config.AssetId) or LEGACY_IMPORT_ROTATION
	-- Seat it by its own length rather than a fixed 1.05 studs: a Studio import
	-- arrives at whatever scale the exporter used, so a constant either buries a
	-- small mesh in the fist or leaves a large one floating out in front.  The
	-- hand wants to land about 40% of the way forward from the butt, which is
	-- where the pistol grip of a rifle sits.
	local depth = rotatedDepth(extentsSize(clone), rotation)
	local seat = CFrame.new(0, -0.06, -0.1 * depth) * rotation

	if clone:IsA("Model") then
		clone:PivotTo(handle.CFrame * seat)
	else
		root.CFrame = handle.CFrame * seat
	end
	for _, descendant in ipairs(clone:GetDescendants()) do
		if descendant:IsA("BasePart") then
			prepare(descendant)
			weld(handle, descendant)
		end
	end
	if clone:IsA("BasePart") then
		prepare(clone)
		weld(handle, clone)
	end
	visual.PrimaryPart = root
	return visual
end

-- Measures the assembled weapon in Handle space so the muzzle can be pinned to
-- the real barrel tip.  The hand-authored `MuzzleOffset` only ever described the
-- fallback rifle and sat halfway down the bore, which made tracers appear to
-- leave the middle of the gun.
local CORNER_SIGNS = { -1, 1 }

local function boundsInHandleSpace(visual: Model, handle: BasePart): (Vector3?, Vector3?)
	local minimum: Vector3? = nil
	local maximum: Vector3? = nil
	local inverse = handle.CFrame:Inverse()
	for _, descendant in ipairs(visual:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local relative = inverse * descendant.CFrame
			local half = descendant.Size / 2
			for _, sx in ipairs(CORNER_SIGNS) do
				for _, sy in ipairs(CORNER_SIGNS) do
					for _, sz in ipairs(CORNER_SIGNS) do
						local corner = (relative * CFrame.new(sx * half.X, sy * half.Y, sz * half.Z)).Position
						minimum = minimum and minimum:Min(corner) or corner
						maximum = maximum and maximum:Max(corner) or corner
					end
				end
			end
		end
	end
	return minimum, maximum
end

-- The part reaching furthest down the barrel axis is the barrel itself, so its
-- centre gives the bore line for both the fallback build and Studio imports.
local function boreAxis(visual: Model, handle: BasePart, frontZ: number): (number, number)
	local inverse = handle.CFrame:Inverse()
	local best: BasePart? = nil
	local bestZ = math.huge
	for _, descendant in ipairs(visual:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local relative = inverse * descendant.CFrame
			local extent = relative.Position.Z
				- (math.abs(relative.LookVector.Z) * descendant.Size.Z
					+ math.abs(relative.RightVector.Z) * descendant.Size.X
					+ math.abs(relative.UpVector.Z) * descendant.Size.Y) / 2
			if extent < bestZ then
				bestZ = extent
				best = descendant
			end
		end
	end
	if best and bestZ <= frontZ + 0.35 then
		local centre = (inverse * best.CFrame).Position
		return centre.X, centre.Y
	end
	return 0, 0
end

local function attachMuzzle(visual: Model, handle: BasePart, config): Vector3
	local minimum, maximum = boundsInHandleSpace(visual, handle)
	local position: Vector3
	if minimum and maximum then
		local boreX, boreY = boreAxis(visual, handle, minimum.Z)
		-- Sit a hair past the tip so the flash and tracer never start inside the
		-- barrel mesh.
		position = Vector3.new(boreX, boreY, minimum.Z - 0.06)
	else
		position = config.MuzzleOffset
	end

	local muzzle = handle:FindFirstChild("Muzzle")
	if not muzzle or not muzzle:IsA("Attachment") then
		muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Parent = handle
	end
	;(muzzle :: Attachment).Position = position

	-- The viewmodel is a clone of `WeaponVisual` alone, so it needs its own copy
	-- of the muzzle to render first-person tracers from the right spot.
	local root = visual.PrimaryPart
	if root then
		local mirrored = root:FindFirstChild("Muzzle")
		if not mirrored or not mirrored:IsA("Attachment") then
			mirrored = Instance.new("Attachment")
			mirrored.Name = "Muzzle"
			mirrored.Parent = root
		end
		;(mirrored :: Attachment).WorldPosition = handle.CFrame * position
		-- The clone's PrimaryPart carries an arbitrary orientation — for Studio
		-- imports it is whichever mesh happened to come first — so the viewmodel
		-- cannot assume the barrel points anywhere in particular.  Publishing the
		-- Handle→pivot transform lets the client rebuild the Handle frame, where
		-- the bore is always along -Z and up is always +Y.
		visual:SetAttribute("HandleToPivot", handle.CFrame:Inverse() * root.CFrame)
	end
	-- Muzzle-to-stock length, used to normalise how much gun fills the screen.
	if minimum and maximum then
		visual:SetAttribute("ViewLength", maximum.Z - minimum.Z)
	end
	return position
end

function WeaponModelFactory.Attach(tool: Tool, config)
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	handle.Transparency = 1
	local visual = importedVisual(tool, handle, config) or fallbackVisual(tool, handle, config)
	attachMuzzle(visual, handle, config)
end

return WeaponModelFactory
