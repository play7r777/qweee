--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

local MineService = {}
local SecurityService
local ExplosionService
local NetworkService

local function place(player: Player, payload: any)
	if typeof(payload) ~= "table" or (player:GetAttribute("MineCharges") or 0) <= 0 then return end
	if not SecurityService.Consume(player, "mine.place", 2, 1) then return end
	if player:GetAttribute("CombatState") ~= "Normal" then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local direction = SecurityService.ValidateDirection(payload.Direction)
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not direction then return end
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(root.Position, direction * 6, parameters)
	if not result then return end
	local mine = Instance.new("Part")
	mine.Name = "Landmine"
	mine.Shape = Enum.PartType.Cylinder
	mine.Size = Vector3.new(0.18, 1.1, 1.1)
	mine.Material = Enum.Material.Metal
	mine.Color = Color3.fromRGB(66, 75, 53)
	mine.Anchored = true
	mine.CanCollide = false
	mine.CFrame = CFrame.new(result.Position + result.Normal * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
	mine.Parent = Workspace
	player:SetAttribute("MineCharges", (player:GetAttribute("MineCharges") or 1) - 1)
	local armed = false
	task.delay(0.8, function() armed = mine.Parent ~= nil end)
	mine.Touched:Connect(function(hit)
		if not armed or not mine.Parent then return end
		local model = hit:FindFirstAncestorOfClass("Model")
		local victim = model and Players:GetPlayerFromCharacter(model)
		if victim and victim ~= player and victim.Team ~= player.Team then
			armed = false
			ExplosionService.Explode(mine.Position, 135, 12, player, "Mine")
			mine:Destroy()
		end
	end)
	Debris:AddItem(mine, 90)
end

function MineService.Init(networkService, securityService, explosionService)
	NetworkService = networkService
	SecurityService = securityService
	ExplosionService = explosionService
	NetworkService.Bind(Protocol.MinePlace, place)
end

return MineService
