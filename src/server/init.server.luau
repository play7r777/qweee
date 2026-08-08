--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- `src/server/init.server.luau` is the root Script produced by Rojo, so its
-- sibling source directory is represented as children of this script.
local services = script.Services

local AssetLibrary = require(ReplicatedStorage.Shared.AssetLibrary)
local NetworkService = require(services.NetworkService)
local SecurityService = require(services.SecurityService)
local PlayerStateService = require(services.PlayerStateService)
local DamageService = require(services.DamageService)
local CharacterAppearanceService = require(services.CharacterAppearanceService)
local ExplosionService = require(services.ExplosionService)
local BallisticsService = require(services.BallisticsService)
local ProjectileService = require(services.ProjectileService)
local WeaponService = require(services.WeaponService)
local C4Service = require(services.C4Service)
local MineService = require(services.MineService)
local DroneService = require(services.DroneService)
local ArenaService = require(services.ArenaService)
local SpawnService = require(services.SpawnService)
local MatchService = require(services.MatchService)

NetworkService.Init()
SecurityService.Init()
PlayerStateService.Init()
CharacterAppearanceService.Init()
DamageService.Init(PlayerStateService)
ExplosionService.Init(DamageService, NetworkService)
C4Service.Init(NetworkService, SecurityService, ExplosionService)
MineService.Init(NetworkService, SecurityService, ExplosionService)
DroneService.Init(NetworkService, SecurityService, PlayerStateService, ExplosionService)
ExplosionService.ConfigureReactiveExplosives(C4Service, MineService)
BallisticsService.Init(DamageService, NetworkService, C4Service, MineService, DroneService)
ProjectileService.Init(ExplosionService, NetworkService)
ArenaService.Build()
SpawnService.Init(PlayerStateService)
MatchService.Init(NetworkService, DamageService)
WeaponService.Init(NetworkService, SecurityService, PlayerStateService, BallisticsService, ProjectileService)

local missingAssets = AssetLibrary.GetMissingAssetIds()
if #missingAssets > 0 then
	-- Naming the ids makes the Studio handoff actionable: every id maps 1:1 to
	-- `assets/frontline/models/<id>.obj`, so the fix is always a single import.
	warn(
		("[FrontlineAssets] %d template(s) still fall back to placeholders: %s. Import assets/frontline/models/<id>.obj into ReplicatedStorage/AssetTemplates and keep the imported name identical to the id.")
			:format(#missingAssets, table.concat(missingAssets, ", "))
	)
end

print("[Frontline] Server-authoritative PvP services initialized.")
