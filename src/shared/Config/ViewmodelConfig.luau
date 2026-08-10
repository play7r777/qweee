--!strict

-- Where the weapon lives relative to the camera.
--
-- The weapon is anchored *by its muzzle*, not by its grip: the client places
-- the gun so that the muzzle tip lands exactly on `Hip`/`Aim` below, and the
-- server derives the bullet's origin from the same offset.  That is what makes
-- the two agree.  The old code welded the origin to the Tool in the character's
-- hand, which swings sideways under the strafe animation and lags a replication
-- tick behind, so shots left the gun from the left or the right instead of the
-- barrel.  A camera-space muzzle cannot drift, because nothing animates it.
--
-- Anchoring by the muzzle also means an imported mesh of any size or proportion
-- ends up framed the same way; `TargetLength` normalises how much gun you see.

local defaultPose = table.freeze({
	Hip = CFrame.new(0.31, -0.60, -1.95),
	Aim = CFrame.new(0, -0.24, -2),
	Sprint = CFrame.new(0.44, -0.86, -1.8),
	HipAngles = Vector3.new(-1.5, 2.5, 1.5),
	AimAngles = Vector3.new(0, 0, 0),
	SprintAngles = Vector3.new(-16, 26, 11),
	TargetLength = 1.75,
})

-- Asset-dependent framing lives here rather than in controller code.
local weaponPoses = table.freeze({
	AK74 = table.freeze({
		Hip = CFrame.new(0.37, -0.54, -1.95),
		Aim = CFrame.new(0, -0.30, -2),
		AimFineTune = Vector3.new(0.018, 0.012, 0),
		Sprint = CFrame.new(0.28, -0.86, -1.8),
		HipAngles = Vector3.new(-1.5, 2.5, 1.5),
		AimAngles = Vector3.new(0, 0, 0),
		SprintAngles = Vector3.new(-16, 26, 11),
		TargetLength = 1.90,
	}),
	M4A1 = table.freeze({
		Hip = CFrame.new(0.35, -0.58, -1.95),
		Aim = CFrame.new(0, -0.28, -2),
		AimFineTune = Vector3.new(0.015, 0.010, 0),
		Sprint = CFrame.new(0.26, -0.86, -1.8),
		HipAngles = Vector3.new(-1.5, 2.5, 1.5),
		AimAngles = Vector3.new(0, 0, 0),
		SprintAngles = Vector3.new(-16, 26, 11),
		TargetLength = 1.85,
	}),
	GLOCK17 = table.freeze({
		Hip = CFrame.new(0.28, -0.65, -1.90),
		Aim = CFrame.new(0, -0.28, -1.85),
		AimFineTune = Vector3.zero,
		Sprint = CFrame.new(0.40, -0.90, -1.75),
		HipAngles = Vector3.new(-1.5, 2.5, 1.5),
		AimAngles = Vector3.new(0, 0, 0),
		SprintAngles = Vector3.new(-16, 26, 11),
		TargetLength = 1.20,
	}),
	M24 = table.freeze({
		Hip = CFrame.new(0.37, -0.54, -1.95),
		Aim = CFrame.new(0, -0.32, -2.30),
		AimFineTune = Vector3.new(0.020, 0.015, 0),
		Sprint = CFrame.new(0.28, -0.86, -1.8),
		HipAngles = Vector3.new(-1.5, 2.5, 1.5),
		AimAngles = Vector3.new(0, 0, 0),
		SprintAngles = Vector3.new(-16, 26, 11),
		TargetLength = 2.10,
	}),
	RPG7 = table.freeze({
		Hip = CFrame.new(0.32, -0.70, -2.10),
		Aim = CFrame.new(0, -0.35, -2.40),
		AimFineTune = Vector3.new(0.025, 0.020, 0),
		Sprint = CFrame.new(0.24, -0.95, -1.90),
		HipAngles = Vector3.new(-1.5, 2.5, 1.5),
		AimAngles = Vector3.new(0, 0, 0),
		SprintAngles = Vector3.new(-16, 26, 11),
		TargetLength = 2.20,
	}),
})

local ViewmodelConfig = {
	-- Defaults remain available to code that does not have a weapon id.
	Hip = defaultPose.Hip,
	Aim = defaultPose.Aim,
	Sprint = defaultPose.Sprint,
	HipAngles = defaultPose.HipAngles,
	AimAngles = defaultPose.AimAngles,
	SprintAngles = defaultPose.SprintAngles,
	TargetLength = defaultPose.TargetLength,
	AimFineTune = Vector3.zero,
	WeaponPoses = weaponPoses,
	-- Wide on purpose.  A Studio mesh import arrives at whatever scale the
	-- exporter used, and the old 0.3..1 range could only ever shrink one — a
	-- half-stud AK would have been clamped at 1 and stayed a speck on screen.
	MinScale = 0.12,
	MaxScale = 5,
	-- How quickly the gun settles into a new pose, per second.
	PoseSmoothing = 16,
	-- Hands, expressed in the muzzle's own frame (-Z runs forward down the bore),
	-- so they follow the weapon through every pose without extra bookkeeping.
	GripOffset = Vector3.new(0, -0.30, 1.36),
	SupportOffset = Vector3.new(0, -0.15, 0.55),
	-- Where the forearms disappear off the bottom of the screen, in camera space.
	RightShoulder = Vector3.new(0.62, -1.15, 0.6),
	LeftShoulder = Vector3.new(-0.62, -1.15, 0.6),
	ArmThickness = 0.34,
	ArmColor = Color3.fromRGB(212, 168, 130),
	SleeveColor = Color3.fromRGB(74, 82, 62),
}

function ViewmodelConfig.GetPose(weaponId: string?): any
	return (weaponId and weaponPoses[weaponId]) or defaultPose
end

return table.freeze(ViewmodelConfig)
