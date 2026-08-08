--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)

local RecoilController = require(script.Parent.RecoilController)

local player = Players.LocalPlayer
local network = ReplicatedStorage:WaitForChild(Protocol.Folder)
local request = network:WaitForChild(Protocol.Request) :: RemoteEvent
local cosmetic = network:WaitForChild(Protocol.Cosmetic) :: RemoteEvent

local WeaponController = {}
local equipped: Tool? = nil
local firing = false
local aiming = false
local crouching = false
local shotNumber = 0
local shotId = 0
local normalFov = 70
local lastLocalShotAt = 0

-- Recoil is applied only once the server confirms the round left the barrel.
-- Kicking optimistically made the screen climb on shots that were then dropped
-- for being early, out of ammo or mid-reload, which read as "recoil, no shot".
local pendingShots: { [number]: { Config: any, Index: number, Aiming: boolean, SentAt: number } } = {}

local function equippedConfig()
	if not equipped then return nil end
	local id = equipped:GetAttribute("WeaponId")
	return typeof(id) == "string" and Weapons.Get(id) or nil
end

local function muzzlePosition(tool: Tool, fallback: Vector3): Vector3
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return fallback
end

local function requestReload()
	local config = equippedConfig()
	if not config or not equipped then return end
	if equipped:GetAttribute("Reloading") == true then return end
	if (equipped:GetAttribute("Ammo") or 0) >= config.MagazineSize then return end
	request:FireServer(Protocol.WeaponReload, { WeaponId = config.Id })
end

-- Returns false when the shot was not sent, so the caller can stop the burst
-- instead of spinning at the fire rate against an empty magazine.
local function requestShot(): boolean
	local config = equippedConfig()
	local camera = Workspace.CurrentCamera
	if not equipped or not config or not camera then return false end
	if player:GetAttribute("CombatState") == "ControllingDrone" then return false end
	if equipped:GetAttribute("Reloading") == true then return false end
	if (equipped:GetAttribute("Ammo") or 0) <= 0 then
		requestReload()
		return false
	end
	-- Client-side rate gate: the server enforces the same interval, and matching
	-- it here keeps spam from ever reaching a rejection.
	local now = os.clock()
	if now - lastLocalShotAt < config.FireInterval * 0.98 then
		return false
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
	request:FireServer(Protocol.WeaponFire, {
		WeaponId = config.Id,
		ShotId = shotId,
		Origin = muzzlePosition(equipped, camera.CFrame.Position),
		Direction = camera.CFrame.LookVector,
		CameraPosition = camera.CFrame.Position,
		Timestamp = Workspace:GetServerTimeNow(),
	})
	return true
end

local function startFiring()
	if firing or not equipped then return end
	if player:GetAttribute("CombatState") == "ControllingDrone" then return end
	local config = equippedConfig()
	if not config then return end
	firing = true
	shotNumber = 0
	task.spawn(function()
		while firing and equipped do
			if not requestShot() then break end
			if not config.Automatic then break end
			task.wait(config.FireInterval)
		end
		firing = false
	end)
end

local function stopFiring()
	firing = false
end

local function setCrouched(nextCrouching: boolean)
	if crouching == nextCrouching then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	crouching = nextCrouching
	request:FireServer(Protocol.WeaponCrouch, { Crouching = crouching })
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
			aiming = true
			local camera = Workspace.CurrentCamera
			if camera then normalFov = camera.FieldOfView; camera.FieldOfView = 56 end
		elseif input.KeyCode == Enum.KeyCode.R then
			requestReload()
		elseif input.KeyCode == Enum.KeyCode.C then
			setCrouched(not crouching)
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
			local camera = Workspace.CurrentCamera
			if camera then camera.FieldOfView = normalFov end
		end
	end)
end

return WeaponController
