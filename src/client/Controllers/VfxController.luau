--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

local cosmetic = ReplicatedStorage:WaitForChild(Protocol.Folder):WaitForChild(Protocol.Cosmetic) :: RemoteEvent
local VfxController = {}

local function tracer(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Origin) ~= "Vector3" or typeof(payload.End) ~= "Vector3" then return end
	local length = (payload.End - payload.Origin).Magnitude
	if length < 0.1 then return end
	local part = Instance.new("Part")
	part.Name = "Tracer"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = typeof(payload.Color) == "Color3" and payload.Color or Color3.fromRGB(255, 190, 90)
	part.Size = Vector3.new(0.045, 0.045, length)
	part.CFrame = CFrame.lookAt((payload.Origin + payload.End) / 2, payload.End)
	part.Parent = Workspace
	Debris:AddItem(part, 0.055)
end

local function explosion(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Position) ~= "Vector3" then return end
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
	TweenService:Create(flash, TweenInfo.new(0.18), { Size = Vector3.new((payload.Radius or 10) * 2, (payload.Radius or 10) * 2, (payload.Radius or 10) * 2), Transparency = 1 }):Play()
	Debris:AddItem(flash, 0.2)
end

function VfxController.Start()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "Tracer" then tracer(payload) elseif effect == "Explosion" then explosion(payload) end
	end)
end

return VfxController
