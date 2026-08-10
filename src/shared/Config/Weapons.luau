--!strict

export type WeaponConfig = {
	Id: string,
	DisplayName: string,
	Category: "Rifle" | "Pistol" | "Sniper" | "LMG" | "Rocket",
	AssetId: string,
	ProjectileAssetId: string,
	BulletVisualDiameter: number?,
	BulletVisualLength: number?,
	MuzzleOffset: Vector3,
	SoundCue: string,
	Damage: number,
	HeadshotMultiplier: number,
	FireInterval: number,
	MagazineSize: number,
	ReserveAmmo: number,
	InfiniteReserve: boolean?,
	ReloadTime: number,
	MuzzleVelocity: number,
	Gravity: Vector3,
	MaxDistance: number,
	DamageFalloffStart: number,
	DamageFalloffEnd: number,
	MinimumDamageMultiplier: number,
	BaseSpread: number,
	MovingSpread: number,
	JumpingSpread: number,
	RecoilVertical: number,
	RecoilHorizontal: number,
	RecoilPattern: { Vector2 },
	Automatic: boolean,
	Suppression: number,
	HeatPerShot: number?,
	CoolingRate: number?,
	OverheatThreshold: number?,
	OverheatLockTime: number?,
	Projectile: boolean?,
	ExplosionDamage: number?,
	ExplosionRadius: number?,
}

local function recoil(points: { Vector2 }): { Vector2 }
	return points
end

-- Every weapon reloads from a bottomless pouch: the magazine is the only real
-- constraint, so the reserve counter never drops and the HUD renders it as ∞.
local INFINITE_RESERVE = true

local configurations: { [string]: WeaponConfig } = {
	AK74 = {
		Id = "AK74", DisplayName = "AK-74", Category = "Rifle", Damage = 32, HeadshotMultiplier = 2.1,
		AssetId = "weapon_ak74_01", ProjectileAssetId = "bullet_556_01", BulletVisualDiameter = 0.065, BulletVisualLength = 0.34, MuzzleOffset = Vector3.new(0, 0, -2.55), SoundCue = "Weapon.AK74",
		FireInterval = 0.096, MagazineSize = 30, ReserveAmmo = 120, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 2.45,
		MuzzleVelocity = 870, Gravity = Vector3.new(0, -85, 0), MaxDistance = 820,
		DamageFalloffStart = 180, DamageFalloffEnd = 680, MinimumDamageMultiplier = 0.58,
		BaseSpread = 0.25, MovingSpread = 1.05, JumpingSpread = 2.25,
		RecoilVertical = 1.05, RecoilHorizontal = 0.46,
		RecoilPattern = recoil({ Vector2.new(0, 1.0), Vector2.new(-0.22, 1.08), Vector2.new(0.16, 1.17), Vector2.new(-0.30, 1.23), Vector2.new(0.34, 1.30), Vector2.new(-0.16, 1.38), Vector2.new(0.42, 1.48), Vector2.new(-0.38, 1.55) }),
		Automatic = true, Suppression = 0.22,
	},
	M4A1 = {
		Id = "M4A1", DisplayName = "M4A1", Category = "Rifle", Damage = 30, HeadshotMultiplier = 2.15,
		AssetId = "weapon_m4a1_01", ProjectileAssetId = "bullet_556_01", MuzzleOffset = Vector3.new(0, 0, -2.70), SoundCue = "Weapon.M4A1",
		FireInterval = 0.082, MagazineSize = 30, ReserveAmmo = 120, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 2.25,
		MuzzleVelocity = 900, Gravity = Vector3.new(0, -78, 0), MaxDistance = 850,
		DamageFalloffStart = 200, DamageFalloffEnd = 700, MinimumDamageMultiplier = 0.60,
		BaseSpread = 0.19, MovingSpread = 0.94, JumpingSpread = 2.10,
		RecoilVertical = 0.82, RecoilHorizontal = 0.34,
		RecoilPattern = recoil({ Vector2.new(0, 0.75), Vector2.new(0.14, 0.83), Vector2.new(-0.18, 0.90), Vector2.new(0.12, 0.98), Vector2.new(-0.22, 1.05), Vector2.new(0.26, 1.12), Vector2.new(-0.14, 1.22), Vector2.new(0.22, 1.32) }),
		Automatic = true, Suppression = 0.18,
	},
	GLOCK17 = {
		Id = "GLOCK17", DisplayName = "Glock 17", Category = "Pistol", Damage = 23, HeadshotMultiplier = 2.0,
		AssetId = "weapon_glock17_01", ProjectileAssetId = "bullet_9mm_01", MuzzleOffset = Vector3.new(0, 0, -1.25), SoundCue = "Weapon.GLOCK17",
		FireInterval = 0.15, MagazineSize = 17, ReserveAmmo = 68, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 1.6,
		MuzzleVelocity = 430, Gravity = Vector3.new(0, -95, 0), MaxDistance = 280,
		DamageFalloffStart = 60, DamageFalloffEnd = 210, MinimumDamageMultiplier = 0.62,
		BaseSpread = 0.42, MovingSpread = 0.90, JumpingSpread = 1.80,
		RecoilVertical = 0.62, RecoilHorizontal = 0.22,
		RecoilPattern = recoil({ Vector2.new(0, 0.65), Vector2.new(-0.12, 0.72), Vector2.new(0.15, 0.78), Vector2.new(-0.08, 0.86) }),
		Automatic = false, Suppression = 0.08,
	},
	M24 = {
		Id = "M24", DisplayName = "M24", Category = "Sniper", Damage = 96, HeadshotMultiplier = 2.25,
		AssetId = "weapon_m24_01", ProjectileAssetId = "bullet_762_01", MuzzleOffset = Vector3.new(0, 0, -3.70), SoundCue = "Weapon.M24",
		FireInterval = 1.15, MagazineSize = 5, ReserveAmmo = 25, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 2.95,
		MuzzleVelocity = 1180, Gravity = Vector3.new(0, -72, 0), MaxDistance = 1450,
		DamageFalloffStart = 500, DamageFalloffEnd = 1250, MinimumDamageMultiplier = 0.78,
		BaseSpread = 0.04, MovingSpread = 1.55, JumpingSpread = 3.2,
		RecoilVertical = 3.1, RecoilHorizontal = 0.22,
		RecoilPattern = recoil({ Vector2.new(0, 3.2) }),
		Automatic = false, Suppression = 0.65,
	},
	AR15 = {
		Id = "AR15", DisplayName = "AR-15", Category = "Rifle", Damage = 32, HeadshotMultiplier = 2.1,
		AssetId = "weapon_ar15_meshy_01", ProjectileAssetId = "bullet_556_01", BulletVisualDiameter = 0.065, BulletVisualLength = 0.34, MuzzleOffset = Vector3.new(0, 0, -2.55), SoundCue = "Weapon.AR15",
		FireInterval = 0.096, MagazineSize = 30, ReserveAmmo = 120, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 2.45,
		MuzzleVelocity = 870, Gravity = Vector3.new(0, -85, 0), MaxDistance = 820,
		DamageFalloffStart = 180, DamageFalloffEnd = 680, MinimumDamageMultiplier = 0.58,
		BaseSpread = 0.25, MovingSpread = 1.05, JumpingSpread = 2.25,
		RecoilVertical = 1.05, RecoilHorizontal = 0.46,
		RecoilPattern = recoil({ Vector2.new(0, 1.0), Vector2.new(-0.22, 1.08), Vector2.new(0.16, 1.17), Vector2.new(-0.30, 1.23), Vector2.new(0.34, 1.30), Vector2.new(-0.16, 1.38), Vector2.new(0.42, 1.48), Vector2.new(-0.38, 1.55) }),
		Automatic = true, Suppression = 0.22,
	},
	GLOCK17_MESHY = {
		Id = "GLOCK17_MESHY", DisplayName = "Glock 17 (Meshy)", Category = "Pistol", Damage = 23, HeadshotMultiplier = 2.0,
		AssetId = "weapon_glock17_meshy_01", ProjectileAssetId = "bullet_9mm_01", MuzzleOffset = Vector3.new(0, 0, -1.25), SoundCue = "Weapon.GLOCK17",
		FireInterval = 0.15, MagazineSize = 17, ReserveAmmo = 68, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 1.6,
		MuzzleVelocity = 430, Gravity = Vector3.new(0, -95, 0), MaxDistance = 280,
		DamageFalloffStart = 60, DamageFalloffEnd = 210, MinimumDamageMultiplier = 0.62,
		BaseSpread = 0.42, MovingSpread = 0.90, JumpingSpread = 1.80,
		RecoilVertical = 0.62, RecoilHorizontal = 0.22,
		RecoilPattern = recoil({ Vector2.new(0, 0.65), Vector2.new(-0.12, 0.72), Vector2.new(0.15, 0.78), Vector2.new(-0.08, 0.86) }),
		Automatic = false, Suppression = 0.08,
	},
	LONGRANGE = {
		Id = "LONGRANGE", DisplayName = "Long Range Rifle", Category = "Sniper", Damage = 96, HeadshotMultiplier = 2.25,
		AssetId = "weapon_longrange_meshy_01", ProjectileAssetId = "bullet_762_01", MuzzleOffset = Vector3.new(0, 0, -3.70), SoundCue = "Weapon.M24",
		FireInterval = 1.15, MagazineSize = 5, ReserveAmmo = 25, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 2.95,
		MuzzleVelocity = 1180, Gravity = Vector3.new(0, -72, 0), MaxDistance = 1450,
		DamageFalloffStart = 500, DamageFalloffEnd = 1250, MinimumDamageMultiplier = 0.78,
		BaseSpread = 0.04, MovingSpread = 1.55, JumpingSpread = 3.2,
		RecoilVertical = 3.1, RecoilHorizontal = 0.22,
		RecoilPattern = recoil({ Vector2.new(0, 3.2) }),
		Automatic = false, Suppression = 0.65,
	},
	RPG7 = {
		Id = "RPG7", DisplayName = "RPG-7", Category = "Rocket", Damage = 0, HeadshotMultiplier = 1,
		AssetId = "weapon_rpg7_01", ProjectileAssetId = "rocket_rpg7_01", MuzzleOffset = Vector3.new(0, 0, -2.90), SoundCue = "Weapon.RPG7",
		FireInterval = 1.0, MagazineSize = 1, ReserveAmmo = 4, InfiniteReserve = INFINITE_RESERVE, ReloadTime = 3.7,
		MuzzleVelocity = 145, Gravity = Vector3.new(0, -38, 0), MaxDistance = 700,
		DamageFalloffStart = 0, DamageFalloffEnd = 1, MinimumDamageMultiplier = 1,
		BaseSpread = 0.18, MovingSpread = 1.25, JumpingSpread = 2.5,
		RecoilVertical = 4.0, RecoilHorizontal = 0.15, RecoilPattern = recoil({ Vector2.new(0, 4.0) }),
		Automatic = false, Suppression = 0.9, Projectile = true, ExplosionDamage = 150, ExplosionRadius = 16,
	},
}

local Weapons = {}

function Weapons.Get(weaponId: string): WeaponConfig?
	return configurations[weaponId]
end

function Weapons.All(): { [string]: WeaponConfig }
	return configurations
end

function Weapons.DefaultLoadout(): { string }
	return { "AK74", "M4A1", "GLOCK17", "M24", "AR15", "GLOCK17_MESHY", "LONGRANGE", "RPG7" }
end

return table.freeze(Weapons)
