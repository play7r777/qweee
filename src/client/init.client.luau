--!strict

-- As with the server root, Rojo parents `Controllers` to this LocalScript.
local controllers = script.Controllers

local RecoilController = require(controllers.RecoilController)
local CameraController = require(controllers.CameraController)
local ViewmodelController = require(controllers.ViewmodelController)
local WeaponController = require(controllers.WeaponController)
local DroneController = require(controllers.DroneController)
local VfxController = require(controllers.VfxController)
local AudioController = require(controllers.AudioController)
local HudController = require(controllers.HudController)
local FoliageController = require(controllers.FoliageController)

CameraController.Start()
RecoilController.Start()
VfxController.Start()
AudioController.Start()
WeaponController.Start()
DroneController.Start()
HudController.Start()
ViewmodelController.Start()
FoliageController.Start()

print("[Frontline] Client controllers initialized.")
