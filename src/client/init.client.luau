--!strict

-- As with the server root, Rojo parents `Controllers` to this LocalScript.
local controllers = script.Controllers

local RecoilController = require(controllers.RecoilController)
local WeaponController = require(controllers.WeaponController)
local DroneController = require(controllers.DroneController)
local VfxController = require(controllers.VfxController)
local HudController = require(controllers.HudController)

RecoilController.Start()
VfxController.Start()
WeaponController.Start()
DroneController.Start()
HudController.Start()

print("[Frontline] Client controllers initialized.")
