--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetCatalog = require(script.Parent.AssetCatalog)

local AssetLibrary = {}
local TEMPLATE_FOLDER_NAME = "AssetTemplates"

type PaletteEntry = { Pattern: string, Color: Color3 }

local PALETTE: { PaletteEntry } = {
	{ Pattern = "brick", Color = Color3.fromRGB(128, 73, 56) },
	{ Pattern = "plaster", Color = Color3.fromRGB(141, 130, 104) },
	{ Pattern = "roof", Color = Color3.fromRGB(96, 63, 45) },
	{ Pattern = "wood", Color = Color3.fromRGB(107, 78, 46) },
	{ Pattern = "metal", Color = Color3.fromRGB(93, 102, 98) },
	{ Pattern = "concrete", Color = Color3.fromRGB(128, 128, 120) },
	{ Pattern = "window", Color = Color3.fromRGB(50, 69, 75) },
	{ Pattern = "sandbag", Color = Color3.fromRGB(123, 110, 78) },
	{ Pattern = "asphalt", Color = Color3.fromRGB(67, 67, 63) },
	{ Pattern = "dirt", Color = Color3.fromRGB(91, 75, 52) },
	{ Pattern = "foliage", Color = Color3.fromRGB(74, 87, 55) },
	{ Pattern = "char", Color = Color3.fromRGB(57, 57, 52) },
}

local function findCaseInsensitive(parent: Instance, wantedName: string): Instance?
	local direct = parent:FindFirstChild(wantedName)
	if direct then
		return direct
	end

	local wantedLower = string.lower(wantedName)
	for _, child in ipairs(parent:GetChildren()) do
		if string.lower(child.Name) == wantedLower then
			return child
		end
	end
	return nil
end

local function fallbackColor(name: string): Color3?
	local lowerName = string.lower(name)
	for _, entry in ipairs(PALETTE) do
		if string.find(lowerName, entry.Pattern, 1, true) then
			return entry.Color
		end
	end
	return nil
end

function AssetLibrary.FindTemplate(assetId: string): Instance?
	local definition = AssetCatalog.Get(assetId)
	if not definition then
		warn("[FrontlineAssets] Unknown asset id: " .. assetId)
		return nil
	end

	local templates = ReplicatedStorage:FindFirstChild(TEMPLATE_FOLDER_NAME)
	if templates then
		return findCaseInsensitive(templates, definition.FileName)
	end
	return nil
end

-- Makes non-textured imports readable while Roblox is processing a texture or
-- when an OBJ was imported without its PNG next to it. It never tints parts
-- which already have a TextureID or SurfaceAppearance.
function AssetLibrary.ApplyFallbackColors(root: Instance)
	local function paint(instance: Instance)
		if not instance:IsA("BasePart") then
			return
		end
		if instance:IsA("MeshPart") and instance.TextureID ~= "" then
			return
		end
		if instance:FindFirstChildOfClass("SurfaceAppearance") then
			return
		end

		local color = fallbackColor(instance.Name)
		if color then
			instance.Color = color
			instance.Material = Enum.Material.SmoothPlastic
		end
	end

	paint(root)
	for _, descendant in ipairs(root:GetDescendants()) do
		paint(descendant)
	end
end

function AssetLibrary.Clone(assetId: string): Instance?
	local template = AssetLibrary.FindTemplate(assetId)
	if not template then
		return nil
	end

	local clone = template:Clone()
	AssetLibrary.ApplyFallbackColors(clone)
	return clone
end

-- Safe placeholder for an incomplete Studio import. Map code can stay
-- functional and the placeholder is visually obvious in playtests.
function AssetLibrary.CreateFallback(assetId: string): Model?
	local definition = AssetCatalog.Get(assetId)
	if not definition then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = definition.FileName .. "_Fallback"
	local part = Instance.new("Part")
	part.Name = "Fallback_" .. definition.Category
	part.Anchored = true
	part.CanCollide = true
	part.Size = definition.FallbackSize
	part.Color = definition.FallbackColor
	part.Material = Enum.Material.Slate
	part.Parent = model
	model.PrimaryPart = part
	return model
end

function AssetLibrary.CloneOrFallback(assetId: string): Instance?
	return AssetLibrary.Clone(assetId) or AssetLibrary.CreateFallback(assetId)
end

function AssetLibrary.GetMissingAssetIds(): { string }
	local missing: { string } = {}
	for _, definition in ipairs(AssetCatalog.Definitions) do
		if not AssetLibrary.FindTemplate(definition.Id) then
			table.insert(missing, definition.Id)
		end
	end
	return missing
end

return AssetLibrary
