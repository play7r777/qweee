--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

type Charge = { Part: BasePart, Owner: Player, Detonated: boolean }

local C4Service = {}
local charges: { [Player]: { Charge } } = {}
local SecurityService
local ExplosionService
local NetworkService

local function removeCharge(charge: Charge)
	local owned = charges[charge.Owner]
	if not owned then
		return
	end
	for index = #owned, 1, -1 do
		if owned[index] == charge then
			table.remove(owned, index)
			break
		end
	end
	if #owned == 0 then
		charges[charge.Owner] = nil
	end
end

local function explode(charge: Charge, attacker: Player?)
	if charge.Detonated or not charge.Part.Parent then
		return false
	end
	charge.Detonated = true
	removeCharge(charge)
	local position = charge.Part.Position
	charge.Part:Destroy()
	-- Remote C4 is intentionally capable of hurting its owner.
	ExplosionService.Explode(position, 175, 16, attacker or charge.Owner, "C4", { AllowSelfDamage = true })
	charge.Owner:SetAttribute("C4Charges", 1)
	return true
end

local function place(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if player:GetAttribute("C4Charges") ~= 1 or not SecurityService.Consume(player, "c4.place", 2, 1) then
		return
	end
	if player:GetAttribute("CombatState") ~= "Normal" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local direction = SecurityService.ValidateDirection(payload.Direction)
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not direction then
		return
	end
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(root.Position + Vector3.new(0, 1.2, 0), direction * 7, parameters)
	if not result or (result.Position - root.Position).Magnitude > 7 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "C4"
	part.Size = Vector3.new(0.55, 0.22, 0.42)
	part.Color = Color3.fromRGB(58, 69, 49)
	part.Material = Enum.Material.Metal
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CFrame = CFrame.lookAt(result.Position + result.Normal * 0.12, result.Position + result.Normal)
	part:SetAttribute("ReactiveExplosive", "C4")
	part.Parent = Workspace
	if result.Instance:IsA("BasePart") then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = result.Instance
		weld.Parent = part
	else
		part.Anchored = true
	end
	local charge: Charge = { Part = part, Owner = player, Detonated = false }
	charges[player] = charges[player] or {}
	table.insert(charges[player], charge)
	player:SetAttribute("C4Charges", 0)
	NetworkService.FireAll("Sound", { Cue = "C4.Place", Position = part.Position })
	Debris:AddItem(part, 90)
end

local function detonate(player: Player)
	local owned = charges[player]
	if not owned then
		return
	end
	-- Work on a copy because explode removes each charge from the live table.
	for _, charge in ipairs(table.clone(owned)) do
		explode(charge, player)
	end
end

function C4Service.HitByBullet(instance: Instance, attacker: Player): boolean
	for _, owned in pairs(charges) do
		for _, charge in ipairs(owned) do
			if instance == charge.Part or instance:IsDescendantOf(charge.Part) then
				return explode(charge, attacker)
			end
		end
	end
	return false
end

function C4Service.TriggerInRadius(position: Vector3, radius: number, attacker: Player?)
	local pending: { Charge } = {}
	for _, owned in pairs(charges) do
		for _, charge in ipairs(owned) do
			if charge.Part.Parent and (charge.Part.Position - position).Magnitude <= radius then
				table.insert(pending, charge)
			end
		end
	end
	for _, charge in ipairs(pending) do
		explode(charge, attacker)
	end
end

function C4Service.Init(networkService, securityService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.C4Place, place)
	NetworkService.Bind(Protocol.C4Detonate, function(player)
		if SecurityService.Consume(player, "c4.detonate", 3, 1) then
			detonate(player)
		end
	end)
end

return C4Service
