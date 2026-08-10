--!strict

-- Names intentionally match the generated OBJ filenames. Roblox Studio's
-- Import 3D preserves those names, which makes the handoff deterministic.

export type AssetDefinition = {
	Id: string,
	FileName: string,
	Category: string,
	FallbackColor: Color3,
	FallbackSize: Vector3,
	Tags: { string },
}

local AssetCatalog = {}

local function asset(
	Id: string,
	Category: string,
	FallbackColor: Color3,
	FallbackSize: Vector3,
	Tags: { string }
): AssetDefinition
	return {
		Id = Id,
		FileName = Id,
		Category = Category,
		FallbackColor = FallbackColor,
		FallbackSize = FallbackSize,
		Tags = Tags,
	}
end

local definitions: { AssetDefinition } = {
	asset("village_house_01", "Building", Color3.fromRGB(141, 130, 104), Vector3.new(11, 9, 9), { "Building", "Cover", "Interior" }),
	asset("village_house_ruined", "Building", Color3.fromRGB(99, 92, 81), Vector3.new(11, 9, 7), { "Building", "Cover", "DestructibleVisual" }),
	asset("corner_shop_01", "Building", Color3.fromRGB(139, 116, 84), Vector3.new(12, 9, 7), { "Building", "Cover", "Interior" }),
	asset("garage_01", "Building", Color3.fromRGB(116, 117, 111), Vector3.new(10, 8, 5), { "Building", "Cover" }),
	asset("warehouse_01", "Building", Color3.fromRGB(106, 108, 102), Vector3.new(16, 12, 9), { "Building", "Cover", "Interior" }),
	asset("rural_shed_01", "Building", Color3.fromRGB(115, 92, 60), Vector3.new(9, 7, 6), { "Building", "Cover" }),
	asset("industrial_silo_01", "Building", Color3.fromRGB(112, 118, 112), Vector3.new(8, 8, 12), { "Building", "Cover" }),
	asset("barricade_wood_01", "Cover", Color3.fromRGB(105, 77, 46), Vector3.new(6, 1, 3), { "Cover", "Interactive" }),
	asset("sandbag_wall_01", "Cover", Color3.fromRGB(123, 110, 78), Vector3.new(6, 2, 2), { "Cover" }),
	asset("concrete_barrier_01", "Cover", Color3.fromRGB(128, 128, 120), Vector3.new(6, 2, 2), { "Cover" }),
	asset("trench_segment_01", "Cover", Color3.fromRGB(91, 75, 52), Vector3.new(12, 7, 3), { "Cover", "CombatZone" }),
	asset("watchtower_01", "Cover", Color3.fromRGB(94, 77, 54), Vector3.new(6, 6, 10), { "Cover", "Interactive" }),
	asset("checkpoint_01", "Cover", Color3.fromRGB(101, 96, 82), Vector3.new(12, 4, 5), { "Cover", "ObjectiveZone" }),
	asset("crate_stack_01", "Prop", Color3.fromRGB(121, 91, 54), Vector3.new(4, 3, 4), { "Cover", "Decorative" }),
	asset("barrel_cluster_01", "Prop", Color3.fromRGB(82, 89, 82), Vector3.new(4, 4, 3), { "Cover", "Decorative" }),
	asset("rubble_pile_01", "Prop", Color3.fromRGB(103, 97, 84), Vector3.new(6, 4, 2), { "Cover", "Decorative" }),
	asset("utility_pole_01", "Prop", Color3.fromRGB(86, 66, 43), Vector3.new(2, 2, 12), { "Decorative" }),
	asset("dead_tree_01", "Prop", Color3.fromRGB(82, 61, 39), Vector3.new(7, 7, 10), { "Decorative" }),
	asset("forest_pine_01", "Prop", Color3.fromRGB(54, 83, 44), Vector3.new(9, 9, 18), { "Decorative", "Forest" }),
	asset("burned_car_01", "Prop", Color3.fromRGB(57, 57, 52), Vector3.new(7, 4, 3), { "Cover", "DestructibleVisual" }),
	asset("fence_segment_01", "Prop", Color3.fromRGB(91, 78, 58), Vector3.new(8, 1, 3), { "Cover", "Decorative" }),
}

local byId: { [string]: AssetDefinition } = {}
for _, definition in ipairs(definitions) do
	byId[definition.Id] = definition
end

AssetCatalog.Definitions = definitions

function AssetCatalog.Get(assetId: string): AssetDefinition?
	return byId[assetId]
end

return AssetCatalog
