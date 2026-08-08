--!strict

-- The held weapon is rendered as a camera-space model.  It therefore remains
-- still while the character runs, while the real server-owned Tool stays in
-- the right hand for other players and for authoritative muzzle positions.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local ViewmodelController = {}
local sourceTool: Tool? = nil
local viewmodel: Model? = nil

local function setSourceVisibility(tool: Tool, hidden: boolean)
	for _, descendant in ipairs(tool:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function destroyViewmodel()
	if viewmodel then
		viewmodel:Destroy()
		viewmodel = nil
	end
	if sourceTool then
		setSourceVisibility(sourceTool, false)
	end
	sourceTool = nil
end

local function firstBasePart(root: Instance): BasePart?
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

local function createViewmodel(tool: Tool)
	destroyViewmodel()
	local source = tool:FindFirstChild("WeaponVisual")
	if not source or not source:IsA("Model") then
		return
	end
	local copy = source:Clone()
	for _, descendant in ipairs(copy:GetDescendants()) do
		if descendant:IsA("WeldConstraint") or descendant:IsA("Weld") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.LocalTransparencyModifier = 0
		end
	end
	local root = copy.PrimaryPart or firstBasePart(copy)
	if not root then
		copy:Destroy()
		return
	end
	copy.PrimaryPart = root
	copy.Parent = Workspace.CurrentCamera
	sourceTool = tool
	viewmodel = copy
	setSourceVisibility(tool, true)
end

-- The barrel tip of the *rendered* weapon.  The server's tracer origin is the
-- Tool in the character's hand, which on the shooter's own screen is nowhere
-- near where they see the gun, so local effects re-anchor to this instead.
function ViewmodelController.GetMuzzlePosition(): Vector3?
	local model = viewmodel
	if not model or not model.Parent then
		return nil
	end
	local root = model.PrimaryPart
	local muzzle = root and root:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return nil
end

local function bindTool(tool: Tool)
	if tool:GetAttribute("CombatTool") ~= true then
		return
	end
	tool.Equipped:Connect(function()
		createViewmodel(tool)
	end)
	tool.Unequipped:Connect(function()
		if sourceTool == tool then
			destroyViewmodel()
		end
	end)
end

local function bindCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			bindTool(child)
		end
	end)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			bindTool(child)
			task.defer(createViewmodel, child)
		end
	end
end

function ViewmodelController.Start()
	player.CharacterAdded:Connect(function(character)
		destroyViewmodel()
		bindCharacter(character)
	end)
	if player.Character then
		bindCharacter(player.Character)
	end
	player.Backpack.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			bindTool(child)
		end
	end)
	RunService:BindToRenderStep("FrontlineStaticWeapon", Enum.RenderPriority.Camera.Value + 2, function()
		local camera = Workspace.CurrentCamera
		if not camera or not viewmodel then
			return
		end
		if player:GetAttribute("CombatState") == "ControllingDrone" then
			viewmodel.Parent = nil
			return
		end
		if viewmodel.Parent ~= camera then
			viewmodel.Parent = camera
		end
		viewmodel:PivotTo(camera.CFrame * CFrame.new(0.86, -0.74, -1.62) * CFrame.Angles(0, math.rad(180), 0))
	end)
end

return ViewmodelController
