--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

type Mine = { Part: BasePart, Owner: Player, Armed: boolean, Detonated: boolean }

local MineService = {}
local mines: { Mine } = {}
local SecurityService
local ExplosionService
local NetworkService

local function removeMine(mine: Mine)
	for index = #mines, 1, -1 do
		if mines[index] == mine then
			table.remove(mines, index)
			return
		end
	end
end

local function explode(mine: Mine, attacker: Player?)
	if mine.Detonated or not mine.Part.Parent then
		return false
	end
	mine.Detonated = true
	removeMine(mine)
	local position = mine.Part.Position
	mine.Part:Destroy()
	ExplosionService.Explode(position, 135, 12, attacker or mine.Owner, "Mine")
	return true
end

local function place(player: Player, payload: any)
	if typeof(payload) ~= "table" or (player:GetAttribute("MineCharges") or 0) <= 0 then
		return
	end
	if not SecurityService.Consume(player, "mine.place", 2, 1) or player:GetAttribute("CombatState") ~= "Normal" then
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
	local result = Workspace:Raycast(root.Position, direction * 6, parameters)
	if not result then
		return
	end
	local minePart = Instance.new("Part")
	minePart.Name = "Landmine"
	minePart.Shape = Enum.PartType.Cylinder
	minePart.Size = Vector3.new(0.18, 1.1, 1.1)
	minePart.Material = Enum.Material.Metal
	minePart.Color = Color3.fromRGB(66, 75, 53)
	minePart.Anchored = true
	minePart.CanCollide = false
	minePart.CanTouch = false
	minePart.CanQuery = true
	minePart.CFrame = CFrame.new(result.Position + result.Normal * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
	minePart:SetAttribute("ReactiveExplosive", "Mine")
	minePart.Parent = Workspace
	player:SetAttribute("MineCharges", (player:GetAttribute("MineCharges") or 1) - 1)
	local mine: Mine = { Part = minePart, Owner = player, Armed = false, Detonated = false }
	table.insert(mines, mine)
	task.delay(0.8, function()
		mine.Armed = mine.Part.Parent ~= nil and not mine.Detonated
		if mine.Armed then
			NetworkService.FireAll("Sound", { Cue = "Mine.Armed", Position = mine.Part.Position })
		end
	end)
	NetworkService.FireAll("Sound", { Cue = "Mine.Place", Position = minePart.Position })
	Debris:AddItem(minePart, 90)
end

function MineService.HitByBullet(instance: Instance, attacker: Player): boolean
	for _, mine in ipairs(mines) do
		if instance == mine.Part or instance:IsDescendantOf(mine.Part) then
			return explode(mine, attacker)
		end
	end
	return false
end

function MineService.TriggerInRadius(position: Vector3, radius: number, attacker: Player?)
	for _, mine in ipairs(table.clone(mines)) do
		if mine.Part.Parent and (mine.Part.Position - position).Magnitude <= radius then
			explode(mine, attacker)
		end
	end
end

local function playerStandingOnMine(mine: Mine): Player?
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { mine.Part }
	for _, part in ipairs(Workspace:GetPartBoundsInRadius(mine.Part.Position, 2.65, overlap)) do
		local model = part:FindFirstAncestorOfClass("Model")
		local player = model and Players:GetPlayerFromCharacter(model)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if player and humanoid and humanoid.Health > 0 then
			return player
		end
	end
	return nil
end

function MineService.Init(networkService, securityService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.MinePlace, place)
	RunService.Heartbeat:Connect(function()
		for _, mine in ipairs(table.clone(mines)) do
			if not mine.Part.Parent then
				removeMine(mine)
			elseif mine.Armed then
				local victim = playerStandingOnMine(mine)
				if victim then
					explode(mine, mine.Owner)
				end
			end
		end
	end)
end

return MineService
