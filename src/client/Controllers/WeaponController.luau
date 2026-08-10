--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)

local ClientState = require(script.Parent.Parent.ClientState)
local RecoilController = require(script.Parent.RecoilController)
local ViewmodelController = require(script.Parent.ViewmodelController)

local player = Players.LocalPlayer
local network = ReplicatedStorage:WaitForChild(Protocol.Folder)
local request = network:WaitForChild(Protocol.Request) :: RemoteEvent
local cosmetic = network:WaitForChild(Protocol.Cosmetic) :: RemoteEvent

local WeaponController = {}
local equipped: Tool? = nil
local firing = false
local aiming = false
local crouching = false
local sprinting = false
local leanLeft = false
local leanRight = false
local sentLean = 0
local shotNumber = 0
local shotId = 0
local normalFov = 70
local lastLocalShotAt = 0
local setSprinting: (boolean) -> ()

-- Recoil is applied only once the server confirms the round left the barrel.
-- Kicking optimistically made the screen climb on shots that were then dropped
-- for being early, out of ammo or mid-reload, which read as "recoil, no shot".
local pendingShots: { [number]: { Config: any, Index: number, Aiming: boolean, SentAt: number } } = {}

local function equippedConfig()
	if not equipped then return nil end
	local id = equipped:GetAttribute("WeaponId")
	return typeof(id) == "string" and Weapons.Get(id) or nil
end

local function requestReload()
	local config = equippedConfig()
	if not config or not equipped then return end
	if equipped:GetAttribute("Reloading") == true then return end
	if (equipped:GetAttribute("Ammo") or 0) >= config.MagazineSize then return end
	request:FireServer(Protocol.WeaponReload, { WeaponId = config.Id })
end

-- "fired" — a round went out.  "wait" — cannot fire *yet* (reloading, or the
-- rate gate has not opened); the caller should keep the trigger held and try
-- again.  "stop" — nothing to shoot with at all, end the burst.
local function centralAim(camera: Camera, maxDistance: number): (Vector3?, Vector3?)
	local viewport = camera.ViewportSize
	local centerRay = camera:ViewportPointToRay(viewport.X * 0.5, viewport.Y * 0.5)
	local rayDirection = centerRay.Direction
	if rayDirection.Magnitude < 1e-5 then return nil end
	rayDirection = rayDirection.Unit
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, camera }
	params.IgnoreWater = true
	local hit = Workspace:Raycast(centerRay.Origin, rayDirection * maxDistance, params)
	return hit and hit.Position or centerRay.Origin + rayDirection * maxDistance, rayDirection
end

local function requestShot(): string
	local config = equippedConfig()
	local camera = Workspace.CurrentCamera
	if not equipped or not config or not camera then return "stop" end
	if player:GetAttribute("CombatState") == "ControllingDrone" then return "stop" end
	if equipped:GetAttribute("Reloading") == true then return "wait" end
	if (equipped:GetAttribute("Ammo") or 0) <= 0 then
		requestReload()
		return "wait"
	end
	-- Client-side rate gate: the server enforces the same interval, and matching
	-- it here keeps spam from ever reaching a rejection.
	local now = os.clock()
	if now - lastLocalShotAt < config.FireInterval * 0.98 then
		return "wait"
	end
	lastLocalShotAt = now

	shotNumber += 1
	shotId += 1
	pendingShots[shotId] = { Config = config, Index = shotNumber, Aiming = aiming, SentAt = now }
	-- Drop anything the server never answered so the table cannot grow forever.
	for id, shot in pairs(pendingShots) do
		if now - shot.SentAt > 3 then
			pendingShots[id] = nil
		end
	end
	local muzzlePosition = ViewmodelController.GetMuzzlePosition()
	local aimPoint, cameraDirection = centralAim(camera, config.MaxDistance)
	if not muzzlePosition or not aimPoint or not cameraDirection then return "stop" end
	if (aimPoint - muzzlePosition).Magnitude < 1e-5 then return "stop" end
	request:FireServer(Protocol.WeaponFire, {
		WeaponId = config.Id,
		ShotId = shotId,
		-- The server rebuilds the muzzle from the camera and this flag, so the
		-- origin cannot be pushed around by the hand animation.
		Aiming = aiming,
		Direction = (aimPoint - muzzlePosition).Unit,
		CameraDirection = cameraDirection,
		CameraPosition = camera.CFrame.Position,
		AimPoint = aimPoint,
		-- The server accepts this only inside the tightly bounded shared pose.
		-- It preserves the exact smoothed barrel location during ADS transitions.
		MuzzlePosition = muzzlePosition,
		Timestamp = Workspace:GetServerTimeNow(),
	})
	return "fired"
end

local function startFiring()
	if firing or not equipped then return end
	if player:GetAttribute("CombatState") == "ControllingDrone" then return end
	local config = equippedConfig()
	if not config then return end
	-- Pulling the trigger always drops sprint before the first shot attempt.
	-- Shift cannot re-enable it until the trigger is released.
	setSprinting(false)
	firing = true
	ClientState.Firing = true
	shotNumber = 0
	task.spawn(function()
		while firing and equipped do
			local result = requestShot()
			if result == "stop" or equippedConfig() ~= config then
				break
			elseif result == "fired" then
				if not config.Automatic then break end
				task.wait(config.FireInterval)
			else
				-- Reloading, or the rate gate has not opened yet.  Polling instead
				-- of ending the burst is what lets a trigger held from the first
				-- round keep firing on the second magazine and every one after,
				-- with no need to release and press again.
				task.wait(0.05)
			end
		end
		firing = false
		ClientState.Firing = false
	end)
end

local function stopFiring()
	firing = false
	ClientState.Firing = false
end

local function setCrouched(nextCrouching: boolean)
	if crouching == nextCrouching then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	crouching = nextCrouching
	ClientState.Crouching = crouching
	if crouching then
		sprinting = false
		ClientState.SprintHeld = false
	end
	request:FireServer(Protocol.WeaponCrouch, { Crouching = crouching })
end

setSprinting = function(nextSprinting: boolean)
	if sprinting == nextSprinting then return end
	sprinting = nextSprinting
	ClientState.SprintHeld = sprinting
	if sprinting and crouching then
		-- Sprinting stands you up rather than being ignored.
		crouching = false
		ClientState.Crouching = false
	end
	request:FireServer(Protocol.WeaponSprint, { Sprinting = sprinting, Aiming = aiming, Firing = firing })
end

-- Lean is held, not toggled, so the peek collapses the moment the key is let go.
local function refreshLean()
	local lean = (leanRight and 1 or 0) - (leanLeft and 1 or 0)
	if lean == sentLean then return end
	sentLean = lean
	ClientState.Lean = lean
	request:FireServer(Protocol.WeaponLean, { Lean = lean })
end

local function bindTool(tool: Tool)
	if tool:GetAttribute("CombatTool") ~= true then return end
	tool.Equipped:Connect(function()
		equipped = tool
		shotNumber = 0
		lastLocalShotAt = 0
	end)
	tool.Unequipped:Connect(function()
		if equipped == tool then
			equipped = nil
			stopFiring()
		end
	end)
	-- Reaching an empty magazine starts the reload on its own, so a weapon can
	-- never sit at 0 waiting for a keypress the player already made.
	tool:GetAttributeChangedSignal("Ammo"):Connect(function()
		if equipped == tool and (tool:GetAttribute("Ammo") or 0) <= 0 then
			task.defer(requestReload)
		end
	end)
end

local function bindCharacter(character: Model)
	crouching = false
	sprinting = false
	leanLeft = false
	leanRight = false
	sentLean = 0
	ClientState.Crouching = false
	ClientState.SprintHeld = false
	ClientState.Sprinting = false
	ClientState.Lean = 0
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then bindTool(child) end
	end)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then bindTool(child) end
	end
end

function WeaponController.Start()
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then bindCharacter(player.Character) end
	player.Backpack.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then bindTool(child) end
	end)
	for _, child in ipairs(player.Backpack:GetChildren()) do if child:IsA("Tool") then bindTool(child) end end

	-- The server confirms each accepted shot by echoing its id back.
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if typeof(payload) ~= "table" or typeof(payload.ShotId) ~= "number" then
			return
		end
		local shot = pendingShots[payload.ShotId]
		if not shot then
			return
		end
		pendingShots[payload.ShotId] = nil
		if effect == "Weapon.Confirmed" then
			RecoilController.Kick(shot.Config, shot.Index, shot.Aiming)
		elseif effect == "Weapon.Rejected" then
			-- Give the index back so the next accepted round resumes the pattern
			-- at the right point rather than skipping a step.
			shotNumber = math.max(0, shotNumber - 1)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			startFiring()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			setSprinting(false)
			aiming = true
			ClientState.Aiming = true
			local camera = Workspace.CurrentCamera
			if camera then normalFov = camera.FieldOfView; camera.FieldOfView = 56 end
		elseif input.KeyCode == Enum.KeyCode.R then
			requestReload()
		elseif input.KeyCode == Enum.KeyCode.C then
			setCrouched(not crouching)
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			if not aiming and not firing then
				setSprinting(true)
			end
		elseif input.KeyCode == Enum.KeyCode.Q then
			leanLeft = true
			refreshLean()
		elseif input.KeyCode == Enum.KeyCode.E then
			leanRight = true
			refreshLean()
		elseif input.KeyCode == Enum.KeyCode.G then
			local camera = Workspace.CurrentCamera
			if camera then request:FireServer(Protocol.C4Place, { Direction = camera.CFrame.LookVector }) end
		elseif input.KeyCode == Enum.KeyCode.H then
			request:FireServer(Protocol.C4Detonate, {})
		elseif input.KeyCode == Enum.KeyCode.M then
			local camera = Workspace.CurrentCamera
			if camera then request:FireServer(Protocol.MinePlace, { Direction = camera.CFrame.LookVector }) end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			stopFiring()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			aiming = false
			ClientState.Aiming = false
			local camera = Workspace.CurrentCamera
			if camera then camera.FieldOfView = normalFov end
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			setSprinting(false)
		elseif input.KeyCode == Enum.KeyCode.Q then
			leanLeft = false
			refreshLean()
		elseif input.KeyCode == Enum.KeyCode.E then
			leanRight = false
			refreshLean()
		end
	end)
	-- Alt-tabbing away leaves held keys stuck down otherwise, and a lean or a
	-- sprint that never ends is far more confusing than one that resets.
	UserInputService.WindowFocusReleased:Connect(function()
		stopFiring()
		setSprinting(false)
		leanLeft = false
		leanRight = false
		refreshLean()
	end)
end

return WeaponController
