--!strict

export type AssetPlacement = { Id: string, Position: Vector3, Yaw: number, Tags: { string } }

local placements: { AssetPlacement } = {
	{ Id = "village_house_01", Position = Vector3.new(-48, 0, 0), Yaw = 90, Tags = { "Building", "Cover" } },
	{ Id = "corner_shop_01", Position = Vector3.new(48, 0, 0), Yaw = -90, Tags = { "Building", "Cover" } },
	{ Id = "village_house_ruined", Position = Vector3.new(-28, 30, 0), Yaw = 180, Tags = { "Building", "Cover", "Destructible" } },
	{ Id = "garage_01", Position = Vector3.new(28, 30, 0), Yaw = 180, Tags = { "Building", "Cover" } },
	{ Id = "warehouse_01", Position = Vector3.new(-30, -44, 0), Yaw = 0, Tags = { "Building", "Cover" } },
	{ Id = "rural_shed_01", Position = Vector3.new(32, -44, 0), Yaw = 0, Tags = { "Building", "Cover" } },
	{ Id = "industrial_silo_01", Position = Vector3.new(72, -30, 0), Yaw = 0, Tags = { "Building", "Cover" } },
	{ Id = "watchtower_01", Position = Vector3.new(-78, 44, 0), Yaw = 0, Tags = { "Cover", "Interactive" } },
	{ Id = "trench_segment_01", Position = Vector3.new(0, 18, 0), Yaw = 0, Tags = { "Cover", "CombatZone" } },
	{ Id = "trench_segment_01", Position = Vector3.new(0, -18, 0), Yaw = 180, Tags = { "Cover", "CombatZone" } },
	{ Id = "checkpoint_01", Position = Vector3.new(0, 0, 0), Yaw = 0, Tags = { "Cover", "ObjectiveZone" } },
	{ Id = "barricade_wood_01", Position = Vector3.new(-12, 7, 0), Yaw = 90, Tags = { "Cover" } },
	{ Id = "sandbag_wall_01", Position = Vector3.new(12, -7, 0), Yaw = -90, Tags = { "Cover" } },
	{ Id = "concrete_barrier_01", Position = Vector3.new(-10, -29, 0), Yaw = 0, Tags = { "Cover" } },
	{ Id = "concrete_barrier_01", Position = Vector3.new(10, 29, 0), Yaw = 180, Tags = { "Cover" } },
	{ Id = "crate_stack_01", Position = Vector3.new(-61, 20, 0), Yaw = 20, Tags = { "Cover", "Decorative" } },
	{ Id = "barrel_cluster_01", Position = Vector3.new(60, 21, 0), Yaw = 0, Tags = { "Cover", "Decorative" } },
	{ Id = "rubble_pile_01", Position = Vector3.new(-8, 45, 0), Yaw = 0, Tags = { "Cover", "Destructible" } },
	{ Id = "utility_pole_01", Position = Vector3.new(-76, -18, 0), Yaw = 0, Tags = { "Decorative" } },
	{ Id = "dead_tree_01", Position = Vector3.new(76, 24, 0), Yaw = 0, Tags = { "Decorative" } },
	{ Id = "burned_car_01", Position = Vector3.new(0, -39, 0), Yaw = 90, Tags = { "Cover", "Destructible" } },
	{ Id = "fence_segment_01", Position = Vector3.new(56, 51, 0), Yaw = 90, Tags = { "Cover", "Decorative" } },
}

return table.freeze({
	MapId = "FrontlineVillage",
	Bounds = Vector3.new(220, 8, 220),
	Placements = placements,
	Spawns = {
		TeamA = { Vector3.new(-46, 0, 86), Vector3.new(0, 0, 90), Vector3.new(46, 0, 86) },
		TeamB = { Vector3.new(-46, 0, -86), Vector3.new(0, 0, -90), Vector3.new(46, 0, -86) },
	},
	Zones = {
		{ Name = "Village", Position = Vector3.new(0, 0, 34), Size = Vector3.new(180, 40, 78) },
		{ Name = "Trenches", Position = Vector3.new(0, 0, 0), Size = Vector3.new(180, 40, 42) },
		{ Name = "Ruins", Position = Vector3.new(0, 0, -42), Size = Vector3.new(180, 40, 62) },
	},
})
