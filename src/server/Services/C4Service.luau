--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

type Charge = { Part: BasePart, Owner: Player }

local C4Service = {}
local charges: { [Player]: { Charge } } = {}
local SecurityService
local ExplosionService
local NetworkService

local function place(player: Player, payload: any)
	if typeof(payload) ~= "table" then return end
	if player:GetAttribute("C4Charges") ~= 1 or not SecurityService.Consume(player, "c4.place", 2, 1) then return end
	if player:GetAttribute("CombatState") ~= "Normal" then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local direction = SecurityService.ValidateDirection(payload.Direction)
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not direction then return end
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(root.Position + Vector3.new(0, 1.2, 0), direction * 7, parameters)
	if not result or (result.Position - root.Position).Magnitude > 7 then return end
	local part = Instance.new("Part")
	part.Name = "C4"
	part.Size = Vector3.new(0.55, 0.22, 0.42)
	part.Color = Color3.fromRGB(58, 69, 49)
	part.Material = Enum.Material.Metal
	part.CanCollide = false
	part.CFrame = CFrame.lookAt(result.Position + result.Normal * 0.12, result.Position + result.Normal)
	part.Parent = Workspace
	if result.Instance:IsA("BasePart") then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = result.Instance
		weld.Parent = part
	else
		part.Anchored = true
	end
	charges[player] = charges[player] or {}
	table.insert(charges[player], { Part = part, Owner = player })
	player:SetAttribute("C4Charges", 0)
	Debris:AddItem(part, 90)
end

local function detonate(player: Player)
	local owned = charges[player]
	if not owned then return end
	charges[player] = {}
	for _, charge in ipairs(owned) do
		if charge.Part.Parent then
			ExplosionService.Explode(charge.Part.Position, 175, 16, player, "C4")
			charge.Part:Destroy()
		end
	end
	player:SetAttribute("C4Charges", 1)
end

function C4Service.Init(networkService, securityService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.C4Place, place)
	NetworkService.Bind(Protocol.C4Detonate, function(player)
		if SecurityService.Consume(player, "c4.detonate", 3, 1) then detonate(player) end
	end)
end

return C4Service
