--!strict

-- Builds a complete third-person weapon model for every Tool.  Studio-imported
-- OBJ meshes are preferred; the low-poly assembly keeps the inventory usable
-- immediately when those templates have not yet been imported.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponModelFactory = {}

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
	local root = component(visual, handle, "BodyCore", Vector3.new(0.42, 0.44, 1.55), CFrame.new(0, 0.02, -0.42), metal, Enum.Material.Metal)
	visual.PrimaryPart = root

	if config.Category == "Pistol" then
		component(visual, handle, "Slide", Vector3.new(0.36, 0.24, 1.22), CFrame.new(0, 0.23, -0.66), metal, Enum.Material.Metal)
		component(visual, handle, "Grip", Vector3.new(0.32, 0.74, 0.42), CFrame.new(0, -0.40, 0.18) * CFrame.Angles(math.rad(-14), 0, 0), rubber, Enum.Material.SmoothPlastic)
	elseif config.Category == "Rocket" then
		component(visual, handle, "LauncherTube", Vector3.new(0.52, 0.52, 3.82), CFrame.new(0, 0.03, -1.62), camo, Enum.Material.Metal, Enum.PartType.Cylinder)
		component(visual, handle, "RearPad", Vector3.new(0.70, 0.70, 0.40), CFrame.new(0, 0.03, 0.45), rubber, Enum.Material.SmoothPlastic)
		component(visual, handle, "FrontSight", Vector3.new(0.18, 0.34, 0.22), CFrame.new(0, 0.38, -2.70), metal, Enum.Material.Metal)
	else
		local barrelLength = config.Category == "Sniper" and 4.8 or (config.Category == "LMG" and 4.0 or 3.25)
		component(visual, handle, "Receiver", Vector3.new(0.50, 0.45, 1.66), CFrame.new(0, 0.04, -0.50), metal, Enum.Material.Metal)
		component(visual, handle, "Stock", Vector3.new(0.44, 0.45, 1.38), CFrame.new(0, -0.04, 0.90), camo, Enum.Material.SmoothPlastic)
		component(visual, handle, "Barrel", Vector3.new(0.18, 0.18, barrelLength), CFrame.new(0, 0.08, -1.30 - barrelLength / 2), metal, Enum.Material.Metal, Enum.PartType.Cylinder)
		component(visual, handle, "Grip", Vector3.new(0.34, 0.74, 0.42), CFrame.new(0, -0.42, 0.08) * CFrame.Angles(math.rad(-13), 0, 0), rubber, Enum.Material.SmoothPlastic)
		if config.Category == "Sniper" then
			component(visual, handle, "Scope", Vector3.new(0.28, 0.28, 1.16), CFrame.new(0, 0.34, -0.58), Color3.fromRGB(32, 37, 32), Enum.Material.Metal, Enum.PartType.Cylinder)
		elseif config.Category == "LMG" then
			component(visual, handle, "Drum", Vector3.new(0.66, 0.66, 0.44), CFrame.new(0, -0.42, -0.18), metal, Enum.Material.Metal, Enum.PartType.Cylinder)
		else
			component(visual, handle, "Magazine", Vector3.new(0.38, 0.86, 0.48), CFrame.new(0, -0.40, -0.12) * CFrame.Angles(math.rad(-11), 0, 0), rubber, Enum.Material.SmoothPlastic)
		end
	end
	return visual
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
	if clone:IsA("Model") then
		clone:PivotTo(handle.CFrame * CFrame.new(0, -0.06, -1.05) * CFrame.Angles(0, math.rad(180), 0))
	else
		root.CFrame = handle.CFrame * CFrame.new(0, -0.06, -1.05) * CFrame.Angles(0, math.rad(180), 0)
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

function WeaponModelFactory.Attach(tool: Tool, config)
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	handle.Transparency = 1
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = config.MuzzleOffset
	muzzle.Parent = handle
	if not importedVisual(tool, handle, config) then
		fallbackVisual(tool, handle, config)
	end
end

return WeaponModelFactory
