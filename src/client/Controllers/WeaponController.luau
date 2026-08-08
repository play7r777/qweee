--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)

local RecoilController = require(script.Parent.RecoilController)

local player = Players.LocalPlayer
local request = ReplicatedStorage:WaitForChild(Protocol.Folder):WaitForChild(Protocol.Request) :: RemoteEvent

local WeaponController = {}
local equipped: Tool? = nil
local firing = false
local aiming = false
local shotNumber = 0
local normalFov = 70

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

local function requestShot()
	local config = equippedConfig()
	local camera = Workspace.CurrentCamera
	if not equipped or not config or not camera or equipped:GetAttribute("Reloading") == true then return end
	if (equipped:GetAttribute("Ammo") or 0) <= 0 then
		request:FireServer(Protocol.WeaponReload, { WeaponId = config.Id })
		return
	end
	shotNumber += 1
	request:FireServer(Protocol.WeaponFire, {
		WeaponId = config.Id,
		Origin = muzzlePosition(equipped, camera.CFrame.Position),
		Direction = camera.CFrame.LookVector,
		Timestamp = Workspace:GetServerTimeNow(),
	})
	RecoilController.Kick(config, shotNumber, aiming)
end

local function startFiring()
	if firing or not equipped or player:GetAttribute("CombatState") == "ControllingDrone" then return end
	firing = true
	shotNumber = 0
	local config = equippedConfig()
	if not config then firing = false return end
	task.spawn(function()
		while firing and equipped do
			requestShot()
			if not config.Automatic then break end
			task.wait(config.FireInterval)
		end
		firing = false
	end)
end

local function stopFiring()
	firing = false
end

local function bindTool(tool: Tool)
	if tool:GetAttribute("CombatTool") ~= true then return end
	tool.Equipped:Connect(function()
		equipped = tool
		shotNumber = 0
	end)
	tool.Unequipped:Connect(function()
		if equipped == tool then
			equipped = nil
			stopFiring()
		end
	end)
end

local function bindCharacter(character: Model)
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

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			startFiring()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			aiming = true
			local camera = Workspace.CurrentCamera
			if camera then normalFov = camera.FieldOfView; camera.FieldOfView = 56 end
		elseif input.KeyCode == Enum.KeyCode.R then
			local config = equippedConfig()
			if config then request:FireServer(Protocol.WeaponReload, { WeaponId = config.Id }) end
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
