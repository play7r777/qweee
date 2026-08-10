--!strict

-- Rotation applied to a Studio-imported mesh so it faces the way the game
-- assumes: a weapon's bore runs down -Z, a projectile's tip runs down -Z, and
-- +Y is up in both cases.
--
-- Generators export on whatever axis they happened to model on, and nothing in
-- the OBJ says which end is the front.  These values are measured from the
-- vertex bounds of the actual files, not guessed:
--
--   weapon_ak74_01   size X=2.00 Y=0.61 Z=0.18   long axis X, muzzle at +X
--   bullet_556_01    size X=0.37 Y=2.00 Z=0.37   long axis Y, tip    at +Y
--
-- The AK lying along X is exactly why it rendered flat and side-on with the
-- barrel pointing due west: the code looked for the barrel down -Z and found
-- the gun's 0.18-wide flank there instead.
--
-- Values are Euler degrees applied as CFrame.Angles(X, Y, Z).  If a mesh comes
-- out backwards, add 180 to the axis it turns about — Y for a weapon lying
-- horizontally, X for a projectile.

local rotations: { [string]: Vector3 } = {
	-- +90 yaw swings the muzzle end (+X) round onto -Z.
	weapon_ak74_01 = Vector3.new(0, 90, 0),
	-- Meshy source weapons share the AK's measured +X muzzle axis.
	weapon_ar15_meshy_01 = Vector3.new(0, 90, 0),
	weapon_glock17_meshy_01 = Vector3.new(0, 90, 0),
	weapon_longrange_meshy_01 = Vector3.new(0, 90, 0),
	-- -90 pitch drops the tip (+Y) onto -Z.
	bullet_556_01 = Vector3.new(-90, 0, 0),
}

local AssetOrientation = {}

-- Returns nil for an asset with no correction on file, so each caller can keep
-- its own historical default rather than being forced onto a shared one.
function AssetOrientation.Get(assetId: any): CFrame?
	if typeof(assetId) ~= "string" then
		return nil
	end
	local euler = rotations[assetId]
	if not euler then
		return nil
	end
	return CFrame.Angles(math.rad(euler.X), math.rad(euler.Y), math.rad(euler.Z))
end

return AssetOrientation
