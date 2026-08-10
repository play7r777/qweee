--!strict

-- The held weapon is rendered as a camera-space model.  It therefore remains
-- still while the character runs, while the real server-owned Tool stays in
-- the right hand for other players.
--
-- Placement is anchored by the *muzzle*, not the grip.  `ViewmodelConfig` names
-- where the barrel tip should sit in camera space, and the server derives the
-- bullet's origin from that same number, so the two can never disagree.  The
-- previous version pinned an arbitrary part of the model to a hand-tuned offset
-- and flipped it 180°, which for the fallback builds pointed the barrel
-- backwards and left the gun floating far away and high.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ViewmodelConfig = require(ReplicatedStorage.Shared.Config.ViewmodelConfig)
local ClientState = require(script.Parent.Parent.ClientState)

local player = Players.LocalPlayer
local ViewmodelController = {}
local sourceTool: Tool? = nil
local viewmodel: Model? = nil
local arms: Model? = nil
-- Handle→pivot rotation of the current model.  Rotation only: it is the one part
-- of the transform that survives scaling untouched.
local pivotRotation = CFrame.identity
-- Muzzle position in the scaled model's own pivot space.
local muzzleLocal = Vector3.zero
local sightLocal = Vector3.zero
local poseCFrame = CFrame.identity
local posed = false

local function currentPoseConfig(): any
	local weaponId = sourceTool and sourceTool:GetAttribute("WeaponId")
	return ViewmodelConfig.GetPose(typeof(weaponId) == "string" and weaponId or nil)
end

local function angles(degrees: Vector3): CFrame
	return CFrame.Angles(math.rad(degrees.X), math.rad(degrees.Y), math.rad(degrees.Z))
end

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
	posed = false
end

local function firstBasePart(root: Instance): BasePart?
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

local function limb(parent: Model, name: string, thickness: number, color: Color3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(1, thickness, thickness)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Two forearms reaching in from off-screen.  They are separate from the weapon
-- model on purpose: an imported mesh has no rig, so hands are placed from the
-- muzzle frame instead of from bones that may not exist.
local function createArms(): Model
	local model = Instance.new("Model")
	model.Name = "ViewmodelArms"
	limb(model, "RightForearm", ViewmodelConfig.ArmThickness, ViewmodelConfig.SleeveColor)
	limb(model, "LeftForearm", ViewmodelConfig.ArmThickness, ViewmodelConfig.SleeveColor)
	limb(model, "RightHand", ViewmodelConfig.ArmThickness * 0.94, ViewmodelConfig.ArmColor)
	limb(model, "LeftHand", ViewmodelConfig.ArmThickness * 0.94, ViewmodelConfig.ArmColor)
	model.Parent = Workspace.CurrentCamera
	return model
end

local function placeLimb(model: Model, forearm: string, hand: string, shoulder: Vector3, grip: Vector3, cameraCF: CFrame)
	local from = cameraCF * shoulder
	local direction = grip - from
	local length = direction.Magnitude
	if length < 0.05 then
		return
	end
	local aim = CFrame.lookAt(from + direction * 0.5, grip)
	local forearmPart = model:FindFirstChild(forearm)
	if forearmPart and forearmPart:IsA("BasePart") then
		-- Cylinders extend along X, so the look frame is rolled a quarter turn.
		forearmPart.Size = Vector3.new(length, ViewmodelConfig.ArmThickness, ViewmodelConfig.ArmThickness)
		forearmPart.CFrame = aim * CFrame.Angles(0, math.rad(90), 0)
	end
	local handPart = model:FindFirstChild(hand)
	if handPart and handPart:IsA("BasePart") then
		local thickness = ViewmodelConfig.ArmThickness * 0.94
		handPart.Size = Vector3.new(0.42, thickness, thickness)
		handPart.CFrame = CFrame.lookAt(grip, grip + direction.Unit) * CFrame.Angles(0, math.rad(90), 0)
	end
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
			descendant.CastShadow = false
			descendant.LocalTransparencyModifier = 0
		end
	end
	local root = copy.PrimaryPart or firstBasePart(copy)
	if not root then
		copy:Destroy()
		return
	end
	copy.PrimaryPart = root

	local handleToPivot = copy:GetAttribute("HandleToPivot")
	pivotRotation = typeof(handleToPivot) == "CFrame" and (handleToPivot :: CFrame).Rotation or CFrame.identity

	-- Normalise how much gun fills the screen.  Without this an imported mesh or
	-- a long fallback rifle reaches most of the way across the view.
	local viewLength = copy:GetAttribute("ViewLength")
	if typeof(viewLength) == "number" and viewLength > 0.05 then
		local weaponId = tool:GetAttribute("WeaponId")
		local pose = ViewmodelConfig.GetPose(typeof(weaponId) == "string" and weaponId or nil)
		copy:ScaleTo(math.clamp(pose.TargetLength / viewLength, ViewmodelConfig.MinScale, ViewmodelConfig.MaxScale))
	end

	-- Read the muzzle *after* scaling: `ScaleTo` moves attachments too.
	local muzzle = root:FindFirstChild("Muzzle")
	muzzleLocal = muzzle and muzzle:IsA("Attachment") and muzzle.Position or Vector3.zero

	local sight = copy:FindFirstChild("Aim", true) or copy:FindFirstChild("Sight", true)
	if sight and sight:IsA("Attachment") then
		sightLocal = root.CFrame:PointToObjectSpace(sight.WorldPosition)
	else
		sightLocal = muzzleLocal
	end

	copy.Parent = Workspace.CurrentCamera
	sourceTool = tool
	viewmodel = copy
	setSourceVisibility(tool, true)
end

-- The barrel tip of the *rendered* weapon.  Local muzzle flashes and tracers
-- re-anchor here so they leave the gun the shooter can actually see.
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

local function desiredPose(): CFrame
	local pose = currentPoseConfig()
	if ClientState.Aiming then
		return pose.Aim * angles(pose.AimAngles)
	elseif ClientState.Sprinting then
		return pose.Sprint * angles(pose.SprintAngles)
	end
	return pose.Hip * angles(pose.HipAngles)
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
	RunService:BindToRenderStep("FrontlineStaticWeapon", Enum.RenderPriority.Camera.Value + 3, function(deltaTime)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		if not arms or arms.Parent ~= camera then
			if arms then
				arms:Destroy()
			end
			arms = createArms()
		end
		local limbs = arms :: Model
		if not viewmodel or player:GetAttribute("CombatState") == "ControllingDrone" then
			if viewmodel then
				viewmodel.Parent = nil
			end
			for _, part in ipairs(limbs:GetChildren()) do
				if part:IsA("BasePart") then
					part.Transparency = 1
				end
			end
			posed = false
			return
		end
		local model = viewmodel :: Model
		if model.Parent ~= camera then
			model.Parent = camera
		end

		local target = desiredPose()
		if ClientState.Aiming then
			local weaponId = sourceTool and sourceTool:GetAttribute("WeaponId")
			local weaponPose = ViewmodelConfig.GetPose(typeof(weaponId) == "string" and weaponId or nil)
			local fineTune = weaponPose.AimFineTune or ViewmodelConfig.AimFineTune
			-- Horizontal-only correction keeps the configured ADS height unchanged.
			local sightOffsetFromBore = sightLocal.X - muzzleLocal.X
			target = CFrame.new(-sightOffsetFromBore + fineTune.X, 0, 0) * target
		end
		if posed then
			poseCFrame = poseCFrame:Lerp(target, math.min(1, deltaTime * ViewmodelConfig.PoseSmoothing))
		else
			poseCFrame = target
			posed = true
		end

		-- `muzzleFrame` is where the barrel tip must end up; the model is then
		-- placed so its own muzzle attachment lands exactly there.
		local muzzleFrame = camera.CFrame * poseCFrame
		local rotation = camera.CFrame.Rotation * poseCFrame.Rotation * pivotRotation
		model:PivotTo(CFrame.new(muzzleFrame.Position) * rotation * CFrame.new(-muzzleLocal))

		for _, part in ipairs(limbs:GetChildren()) do
			if part:IsA("BasePart") then
				part.Transparency = 0
			end
		end
		placeLimb(limbs, "RightForearm", "RightHand", ViewmodelConfig.RightShoulder, (muzzleFrame * ViewmodelConfig.GripOffset), camera.CFrame)
		placeLimb(limbs, "LeftForearm", "LeftHand", ViewmodelConfig.LeftShoulder, (muzzleFrame * ViewmodelConfig.SupportOffset), camera.CFrame)
	end)
end

return ViewmodelController
