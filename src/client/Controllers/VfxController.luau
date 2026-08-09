--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AssetOrientation = require(ReplicatedStorage.Shared.Config.AssetOrientation)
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

local function loose(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
end

-- Builds the visible round and the rotation that turns its own modelling axis
-- into the direction of flight.  It comes back unparented: the caller owns the
-- flight and, more importantly, owns the moment it is destroyed.
local function projectileModel(assetId: any, diameter: any, length: any): (Instance?, CFrame)
	local templates = ReplicatedStorage:FindFirstChild("AssetTemplates")
	local source = templates and typeof(assetId) == "string" and templates:FindFirstChild(assetId)
	if source then
		local clone = source:Clone()
		if typeof(diameter) == "number" and typeof(length) == "number" then
			local visualPart = clone:IsA("BasePart") and clone or firstBasePart(clone)
			if visualPart and visualPart:IsA("BasePart") then visualPart.Size = Vector3.new(diameter, length, diameter) end
		end
		if firstBasePart(clone) then
			for _, descendant in ipairs(clone:GetDescendants()) do
				if descendant:IsA("BasePart") then
					loose(descendant)
				end
			end
			if clone:IsA("BasePart") then
				loose(clone)
			end
			return clone, AssetOrientation.Get(assetId) or CFrame.identity
		end
		clone:Destroy()
	end
	-- A fallback is still a small 3D projectile while Studio meshes are pending.
	-- A Roblox cylinder is round about its X axis, so it needs the same quarter
	-- turn onto -Z that a mesh modelled along X does.
	local bullet = Instance.new("Part")
	bullet.Name = "BulletModel"
	bullet.Shape = Enum.PartType.Cylinder
	bullet.Size = Vector3.new(0.42, 0.12, 0.12)
	bullet.Color = Color3.fromRGB(213, 165, 65)
	bullet.Material = Enum.Material.Metal
	loose(bullet)
	return bullet, CFrame.Angles(0, math.rad(90), 0)
end

-- How fast the visible round travels.  The shot itself is hitscan and was
-- already resolved on the server, so this is pure decoration: at the weapon's
-- real 870 studs/s it would cross the whole map inside a single frame and never
-- be seen at all.
local PROJECTILE_SPEED = 520
-- The round stops this far short of whatever the shot hit and is destroyed
-- there, so it can never be left standing inside a wall.  The old code parked a
-- static clone at 55% of the flight for 0.09s, which at a 0.096s fire interval
-- meant one was on screen essentially always — and on a close-range shot that
-- 55% point is inside the surface.  The mark is what records the hit now.
local PROJECTILE_CLEARANCE = 1.3
local PROJECTILE_MAX_LIFETIME = 1.2

local function spawnProjectile(assetId: any, origin: Vector3, finish: Vector3, diameter: any, length: any)
	local offset = finish - origin
	local distance = offset.Magnitude
	local travel = distance - PROJECTILE_CLEARANCE
	if distance < 0.2 or travel < 0.2 then
		return
	end
	local unit = offset / distance

	local model, rotation = projectileModel(assetId, diameter, length)
	if not model then
		return
	end

	local function place(at: Vector3)
		-- lookAt aims -Z down the flight path; `rotation` brings the mesh's own
		-- nose onto that -Z, so the tip always leads.
		local frame = CFrame.lookAt(at, at + unit) * rotation
		if model:IsA("Model") then
			model:PivotTo(frame)
		elseif model:IsA("BasePart") then
			model.CFrame = frame
		end
	end

	place(origin)
	model.Parent = Workspace

	local elapsed = 0
	-- Declared with `?` and assigned on the next line: an annotated local with no
	-- initialiser is nil at runtime whatever the annotation claims.  The callback
	-- cannot run before Connect returns, so it always sees the assignment.
	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		model:Destroy()
	end
	connection = RunService.RenderStepped:Connect(function(delta: number)
		-- Anything else clearing the round out from under us (a respawn, a map
		-- reload) ends the flight rather than leaving the loop running on an
		-- orphan.
		if not model.Parent then
			stop()
			return
		end
		elapsed += delta
		local covered = elapsed * PROJECTILE_SPEED
		if covered >= travel or elapsed >= PROJECTILE_MAX_LIFETIME then
			stop()
			return
		end
		place(origin + unit * covered)
	end)
end

-- Named for the network event, but there is no longer a tracer streak: the
-- glowing Neon line that used to be stretched from the muzzle to the impact
-- point is gone, and the flying round is the whole effect.
local function tracer(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Origin) ~= "Vector3" or typeof(payload.End) ~= "Vector3" then
		return
	end
	-- Own shots start at the barrel of the weapon this player can actually see.
	-- The server's origin is the Tool in the character's hand, which sits below
	-- and left of where the viewmodel muzzle is drawn.
	local origin = payload.Origin
	if payload.Shooter == player then
		local muzzle = ViewmodelController.GetMuzzlePosition()
		if muzzle and (payload.End - muzzle).Magnitude > 0.1 then
			origin = muzzle
		end
	end
	spawnProjectile(payload.ProjectileAssetId, origin, payload.End, payload.BulletVisualDiameter, payload.BulletVisualLength)
end

local function bulletImpact(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.Position) ~= "Vector3" or typeof(payload.Normal) ~= "Vector3" then
		return
	end
	local mark = Instance.new("Part")
	mark.Name = "BulletImpactMark"
	-- A round print, not a square one.  A Roblox cylinder is circular about its
	-- own X axis, so the quarter turn below swings that axis onto the -Z that
	-- lookAt has already aimed along the surface normal.
	mark.Shape = Enum.PartType.Cylinder
	mark.Material = Enum.Material.SmoothPlastic
	mark.Color = Color3.fromRGB(31, 28, 23)
	mark.Size = Vector3.new(0.02, 0.2, 0.2)
	mark.CFrame = CFrame.lookAt(payload.Position + payload.Normal * 0.01, payload.Position + payload.Normal)
		* CFrame.Angles(0, math.rad(90), 0)
	loose(mark)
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
