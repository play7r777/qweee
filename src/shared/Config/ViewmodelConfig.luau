--!strict

-- Where the weapon lives relative to the camera.
--
-- The viewmodel is anchored *by its muzzle*, not by its grip: the client places
-- the gun so that the muzzle tip lands exactly on `Hip`/`Aim` below, and the
-- server derives the bullet's origin from the same offset.  That is what makes
-- the two agree.  The old code welded the origin to the Tool in the character's
-- hand, which swings sideways under the strafe animation and lags a replication
-- tick behind, so shots left the gun from the left or the right instead of the
-- barrel.  A camera-space muzzle cannot drift, because nothing animates it.
--
-- Anchoring by the muzzle also means an imported mesh of any size or proportion
-- ends up framed the same way; `TargetLength` normalises how much gun you see.
return table.freeze({
	-- Muzzle tip in camera space.  Negative Z is forward, +X is right, +Y is up.
	Hip = CFrame.new(0.34, -0.36, -2.35),
	-- Down the sights the barrel comes to the centre line so the iron sights and
	-- the crosshair describe the same point.
	Aim = CFrame.new(0, -0.13, -2.2),
	-- Carried low across the body while sprinting.
	Sprint = CFrame.new(0.46, -0.62, -1.9),
	-- Rotation applied to the whole gun, in each of the three poses.
	HipAngles = Vector3.new(-1.5, 2.5, 1.5),
	AimAngles = Vector3.new(0, 0, 0),
	SprintAngles = Vector3.new(-16, 26, 11),
	-- Muzzle-to-stock length the viewmodel is scaled to.  Roughly a carbine on a
	-- Roblox-scale character; the fallback builds are far longer than this and
	-- were the main reason the gun read as "incredibly far away".
	TargetLength = 2.3,
	MinScale = 0.3,
	MaxScale = 1,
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
})
