--!strict

-- Forces a readable woodland camouflage silhouette instead of individual avatar
-- outfits.  The pieces are simple, replicated geometry so the look works even
-- before custom clothing assets are uploaded.

local Players = game:GetService("Players")

local CharacterAppearanceService = {}

local colors = {
	Color3.fromRGB(57, 75, 45),
	Color3.fromRGB(82, 91, 51),
	Color3.fromRGB(95, 80, 49),
}

local function bodyPart(character: Model, names: { string }): BasePart?
	for _, name in ipairs(names) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function suitPart(parent: Instance, anchor: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Fabric
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CFrame = anchor.CFrame * offset
	part.Parent = parent
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = anchor
	joint.Part1 = part
	joint.Parent = part
end

local function apply(character: Model)
	if character:FindFirstChild("CamoUniform") then
		return
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants") or child:IsA("ShirtGraphic") or child:IsA("CharacterMesh") then
			child:Destroy()
		end
	end
	local colorIndex = 1
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant.Name ~= "HumanoidRootPart" then
			descendant.Color = colors[colorIndex]
			descendant.Material = Enum.Material.Fabric
			colorIndex = colorIndex % #colors + 1
		end
	end
	local uniform = Instance.new("Model")
	uniform.Name = "CamoUniform"
	uniform.Parent = character
	local torso = bodyPart(character, { "UpperTorso", "Torso" })
	local head = bodyPart(character, { "Head" })
	local leftArm = bodyPart(character, { "LeftUpperArm", "Left Arm" })
	local rightArm = bodyPart(character, { "RightUpperArm", "Right Arm" })
	local leftLeg = bodyPart(character, { "LeftLowerLeg", "Left Leg" })
	local rightLeg = bodyPart(character, { "RightLowerLeg", "Right Leg" })
	if torso then
		suitPart(uniform, torso, "CamoVest", Vector3.new(2.15, 2.30, 1.14), CFrame.new(0, 0, -0.02), colors[1])
		suitPart(uniform, torso, "FieldPack", Vector3.new(1.48, 1.42, 0.44), CFrame.new(0, 0.10, 0.72), colors[3])
	end
	if head then
		suitPart(uniform, head, "CamoHelmet", Vector3.new(1.72, 0.72, 1.68), CFrame.new(0, 0.50, 0), colors[2])
	end
	if leftArm then
		suitPart(uniform, leftArm, "LeftSleeve", Vector3.new(1.08, 1.36, 1.08), CFrame.new(), colors[2])
	end
	if rightArm then
		suitPart(uniform, rightArm, "RightSleeve", Vector3.new(1.08, 1.36, 1.08), CFrame.new(), colors[3])
	end
	if leftLeg then
		suitPart(uniform, leftLeg, "LeftGaiter", Vector3.new(1.10, 1.34, 1.08), CFrame.new(), colors[1])
	end
	if rightLeg then
		suitPart(uniform, rightLeg, "RightGaiter", Vector3.new(1.10, 1.34, 1.08), CFrame.new(), colors[2])
	end
end

function CharacterAppearanceService.Init()
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.delay(0.15, function()
				if character.Parent then
					apply(character)
				end
			end)
		end)
		if player.Character then
			apply(player.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
end

return CharacterAppearanceService
