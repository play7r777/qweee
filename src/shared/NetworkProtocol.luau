--!strict

-- A deliberately small network surface.  Client requests are action attempts;
-- no action carries damage, a hit target, ammo, score or explosion results.
local NetworkProtocol = {
	Folder = "Network",
	Request = "Request",
	Cosmetic = "Cosmetic",

	WeaponFire = "Weapon.Fire",
	WeaponReload = "Weapon.Reload",
	WeaponEquip = "Weapon.Equip",
	WeaponCrouch = "Weapon.Crouch",
	WeaponSprint = "Weapon.Sprint",
	WeaponLean = "Weapon.Lean",
	C4Place = "C4.Place",
	C4Detonate = "C4.Detonate",
	MinePlace = "Mine.Place",
	DroneToggle = "Drone.Toggle",
	DroneLaunch = "Drone.Launch",
	DroneExit = "Drone.Exit",
	DroneInput = "Drone.Input",
	DroneDetonate = "Drone.Detonate",
}

return table.freeze(NetworkProtocol)
