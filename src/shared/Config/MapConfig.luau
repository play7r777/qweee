--!strict

export type AssetPlacement = {
	Id: string,
	Position: Vector3,
	Yaw: number,
	Scale: number?,
	Tags: { string },
}

-- Coordinates use X/Z for the battlefield plane.  Keeping Y at zero prevents
-- imported meshes from being accidentally placed thirty studs in the air.
--
-- Buildings are kept clear of the trench network in `TerrainConfig`: a structure
-- straddling a dug trench leaves the trench running through its floor.  The
-- front lines sit at z = ±58, the support lines at z = ±152, and communication
-- trenches join them at x = ±58 and ±152.
local placements: { AssetPlacement } = {
	{ Id = "village_house_01", Position = Vector3.new(-186, 0, 118), Yaw = 90, Scale = 2.25, Tags = { "Building", "Cover" } },
	{ Id = "corner_shop_01", Position = Vector3.new(184, 0, 116), Yaw = -90, Scale = 2.15, Tags = { "Building", "Cover" } },
	{ Id = "village_house_ruined", Position = Vector3.new(-118, 0, 26), Yaw = 180, Scale = 2.3, Tags = { "Building", "Cover", "Destructible" } },
	{ Id = "garage_01", Position = Vector3.new(116, 0, 24), Yaw = 180, Scale = 2.25, Tags = { "Building", "Cover" } },
	{ Id = "warehouse_01", Position = Vector3.new(-118, 0, -122), Yaw = 0, Scale = 2.15, Tags = { "Building", "Cover" } },
	{ Id = "rural_shed_01", Position = Vector3.new(132, 0, -124), Yaw = 0, Scale = 2.35, Tags = { "Building", "Cover" } },
	{ Id = "industrial_silo_01", Position = Vector3.new(226, 0, -94), Yaw = 0, Scale = 2.1, Tags = { "Building", "Cover" } },
	{ Id = "watchtower_01", Position = Vector3.new(-244, 0, 154), Yaw = 0, Scale = 2.3, Tags = { "Cover", "Interactive" } },
	-- The two `trench_segment_01` props are gone: the trenches are dug out of the
	-- ground now, and a prop box sitting on the lip of a real trench was the worst
	-- of both.
	{ Id = "barricade_wood_01", Position = Vector3.new(-42, 0, 26), Yaw = 90, Scale = 1.7, Tags = { "Cover" } },
	{ Id = "sandbag_wall_01", Position = Vector3.new(42, 0, -26), Yaw = -90, Scale = 1.7, Tags = { "Cover" } },
	{ Id = "concrete_barrier_01", Position = Vector3.new(-36, 0, -108), Yaw = 0, Scale = 1.8, Tags = { "Cover" } },
	{ Id = "concrete_barrier_01", Position = Vector3.new(36, 0, 108), Yaw = 180, Scale = 1.8, Tags = { "Cover" } },
	{ Id = "crate_stack_01", Position = Vector3.new(-222, 0, 80), Yaw = 20, Scale = 1.8, Tags = { "Cover", "Decorative" } },
	{ Id = "barrel_cluster_01", Position = Vector3.new(210, 0, 72), Yaw = 0, Scale = 1.8, Tags = { "Cover", "Decorative" } },
	{ Id = "rubble_pile_01", Position = Vector3.new(-34, 0, 172), Yaw = 0, Scale = 2.2, Tags = { "Cover", "Destructible" } },
	{ Id = "utility_pole_01", Position = Vector3.new(-230, 0, -58), Yaw = 0, Scale = 2.0, Tags = { "Decorative" } },
	{ Id = "dead_tree_01", Position = Vector3.new(230, 0, 64), Yaw = 0, Scale = 2.2, Tags = { "Decorative" } },
	{ Id = "burned_car_01", Position = Vector3.new(0, 0, -132), Yaw = 90, Scale = 2.1, Tags = { "Cover", "Destructible" } },
}

return table.freeze({
	MapId = "FrontlineForest",
	Bounds = Vector3.new(760, 16, 760),
	Placements = placements,
	Spawns = {
		TeamA = { Vector3.new(-104, 0, 324), Vector3.new(0, 0, 330), Vector3.new(104, 0, 324) },
		TeamB = { Vector3.new(-104, 0, -324), Vector3.new(0, 0, -330), Vector3.new(104, 0, -324) },
	},
	Zones = {
		{ Name = "NorthernForest", Position = Vector3.new(0, 18, 170), Size = Vector3.new(640, 48, 250) },
		{ Name = "CentralValley", Position = Vector3.new(0, 18, 0), Size = Vector3.new(640, 48, 140) },
		{ Name = "SouthernForest", Position = Vector3.new(0, 18, -170), Size = Vector3.new(640, 48, 250) },
	},
})
