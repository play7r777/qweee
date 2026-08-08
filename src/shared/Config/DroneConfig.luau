--!strict

-- The drone flies like an FPV quad on rails: the mouse *is* the camera, and W/S
-- are the only movement inputs.  There is no yaw or pitch key rate any more,
-- because orientation is an absolute look angle rather than something the pilot
-- steers towards over time.
return table.freeze({
	LaunchDistance = 4,
	ControlRange = 420,
	ToggleCooldown = 5,
	MaxSpeed = 78,
	ReverseSpeed = 34,
	Acceleration = 95,
	Braking = 130,
	LookSensitivity = 0.0032,
	PitchLimit = 72,
	-- How far the hull is held off whatever it touches.  Anything smaller and the
	-- sweep starts its next step already intersecting the surface.
	SurfaceClearance = 0.45,
	SlideDamping = 0.86,
	-- A deliberate dive detonates; drifting into a wall or settling onto the
	-- ground below this speed just skims off it.
	ImpactDetonateSpeed = 46,
	InputRate = 24,
	Health = 35,
	ExplosionDamage = 130,
	ExplosionRadius = 14,
	Lifetime = 180,
	-- How long after losing a drone before another can be launched.  Losing one
	-- used to cost the charge for the rest of the life, so a single early mistake
	-- meant no drone at all until the next respawn.
	RestockDelay = 5,
})
