--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)
local ViewmodelController = require(script.Parent.ViewmodelController)

local player = Players.LocalPlayer
local cosmetic = ReplicatedStorage:WaitForChild(Protocol.Folder):WaitForChild(Protocol.Cosmetic) :: RemoteEvent
local VfxController = {}

local function firstBasePart(root: Instance): BasePart?
	if root:IsA("BasePart") then
		return root
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

local function projectileModel(assetId: any, position: Vector3, direction: Vector3)
	local templates = ReplicatedStorage:FindFirstChild("AssetTemplates")
	local source = templates and typeof(assetId) == "string" and templates:FindFirstChild(assetId)
	if source then
		local clone = source:Clone()
		local root = firstBasePart(clone)
		if root then
			for _, descendant in ipairs(clone:GetDescendants()) do
				if descendant:IsA("BasePart") then
					descendant.Anchored = true
					descendant.CanCollide = false
					descendant.CanTouch = false
					descendant.CanQuery = false
				end
			end
			if clone:IsA("Model") then
				clone:PivotTo(CFrame.lookAt(position, position + direction))
			elseif clone:IsA("BasePart") then
				clone.Anchored = true
				clone.CanCollide = false
				clone.CanTouch = false
				clone.CanQuery = false
				clone.CFrame = CFrame.lookAt(position, position + direction)
			end
			clone.Parent = Workspace
			Debris:AddItem(clone, 0.09)
			return
		end
		clone:Destroy()
	end
	-- A fallback is still a small 3D projectile while Studio meshes are pending.
	local bullet = Instance.new("Part")
	bullet.Name = "BulletModel"
	bullet.Shape = Enum.PartType.Cylinder
	bullet.Size = Vector3.new(0.12, 0.42, 0.12)
	bullet.Color = Color3.fromRGB(213, 165, 65)
	bullet.Material = Enum.Material.Metal
	bullet.Anchored = true
	bullet.CanCollide = false
	bullet.CanTouch = false
	bullet.CanQuery = false
	bullet.CFrame = CFrame.lookAt(position, position + direction) * CFrame.Angles(math.rad(90), 0, 0)
	bullet.Parent = Workspace
	Debris:AddItem(bullet, 0.09)
end

local function tracer(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Origin) ~= "Vector3" or typeof(payload.End) ~= "Vector3" then
		return
	end
	-- Own shots start at the barrel of the weapon this player can actually see.
	-- The server's origin is the Tool in the character's hand; drawing from there
	-- put the streak below and left of the viewmodel muzzle.
	local origin = payload.Origin
	if payload.Shooter == player then
		local muzzle = ViewmodelController.GetMuzzlePosition()
		if muzzle and (payload.End - muzzle).Magnitude > 0.1 then
			origin = muzzle
		end
	end
	local length = (payload.End - origin).Magnitude
	if length < 0.1 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Tracer"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = typeof(payload.Color) == "Color3" and payload.Color or Color3.fromRGB(255, 190, 90)
	part.Size = Vector3.new(0.045, 0.045, length)
	part.CFrame = CFrame.lookAt((origin + payload.End) / 2, payload.End)
	part.Parent = Workspace
	Debris:AddItem(part, 0.055)
	projectileModel(payload.ProjectileAssetId, origin:Lerp(payload.End, 0.55), payload.End - origin)
end

local function bulletImpact(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Position) ~= "Vector3" or typeof(payload.Normal) ~= "Vector3" then
		return
	end
	local mark = Instance.new("Part")
	mark.Name = "BulletImpactMark"
	mark.Anchored = true
	mark.CanCollide = false
	mark.CanTouch = false
	mark.CanQuery = false
	mark.Material = Enum.Material.SmoothPlastic
	mark.Color = Color3.fromRGB(31, 28, 23)
	mark.Size = Vector3.new(0.19, 0.19, 0.012)
	mark.CFrame = CFrame.lookAt(payload.Position + payload.Normal * 0.012, payload.Position + payload.Normal)
	mark.Parent = Workspace
	Debris:AddItem(mark, 8)
end

local function explosion(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Position) ~= "Vector3" then
		return
	end
	local flash = Instance.new("Part")
	flash.Shape = Enum.PartType.Ball
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 154, 56)
	flash.Transparency = 0.2
	flash.Size = Vector3.new(1, 1, 1)
	flash.Position = payload.Position
	flash.Parent = Workspace
	TweenService:Create(flash, TweenInfo.new(0.18), {
		Size = Vector3.new((payload.Radius or 10) * 2, (payload.Radius or 10) * 2, (payload.Radius or 10) * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(flash, 0.2)
end

function VfxController.Start()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "Tracer" then
			tracer(payload)
		elseif effect == "BulletImpact" then
			bulletImpact(payload)
		elseif effect == "Explosion" then
			explosion(payload)
		end
	end)
end

return VfxController
