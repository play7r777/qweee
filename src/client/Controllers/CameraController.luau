--!strict

-- Owns everything that displaces the first-person camera: the crouch dip, the
-- lean, and the walk/run bob.  One writer, one `CameraOffset` assignment — two
-- controllers each nudging it would just fight over the last word each frame.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.Parent.ClientState)

local player = Players.LocalPlayer
local CameraController = {}
local crouchOffset = 0
local leanOffset = 0
local leanRoll = 0
local bobPhase = 0
local bobAmount = 0
-- Filled in by the displacement step, consumed by the roll step below it.
local pendingRoll = 0
local baseOffset: Vector3 = Vector3.zero
local baseOffsetKnown = false

-- How far the head slides sideways at full lean, and how far the horizon rolls
-- with it.  Enough to clear a corner without the body following you out.
local LEAN_DISTANCE = 2.1
local LEAN_ROLL = math.rad(13)
local LEAN_SMOOTHING = 11
-- The head cannot pass through the wall it is peeking round, so the lean is cut
-- short by whatever it runs into.
local LEAN_CLEARANCE = 0.6

local BOB_WALK_FREQUENCY = 8.4
local BOB_HEIGHT = 0.13
local BOB_SWAY = 0.09
local BOB_ROLL = math.rad(0.7)
local BOB_SMOOTHING = 8

local function enforceFirstPerson()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
end

local function captureBaseOffset()
	baseOffsetKnown = false
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		baseOffset = humanoid.CameraOffset
		baseOffsetKnown = true
	end
end

-- Shortens the lean so the camera stops at the surface rather than inside it.
local function clearLean(character: Model, head: BasePart, wanted: number): number
	if math.abs(wanted) < 0.01 then
		return wanted
	end
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { character }
	parameters.IgnoreWater = true
	local sideways = head.CFrame.RightVector * wanted
	local blocked = Workspace:Raycast(head.Position, sideways, parameters)
	if not blocked then
		return wanted
	end
	local reachable = math.max(0, (blocked.Position - head.Position).Magnitude - LEAN_CLEARANCE)
	return math.sign(wanted) * reachable
end

function CameraController.Start()
	enforceFirstPerson()
	player.CharacterAdded:Connect(function(character)
		enforceFirstPerson()
		crouchOffset = 0
		leanOffset = 0
		leanRoll = 0
		bobPhase = 0
		bobAmount = 0
		task.defer(captureBaseOffset)
	end)
	captureBaseOffset()

	RunService:BindToRenderStep("FrontlineFirstPerson", Enum.RenderPriority.Camera.Value - 1, function(deltaTime)
		enforceFirstPerson()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local head = character and character:FindFirstChild("Head")

		-- Smooth crouch dip instead of an instant snap.
		local crouchTarget = player:GetAttribute("Crouching") == true and 1.1 or 0
		crouchOffset += (crouchTarget - crouchOffset) * math.min(1, deltaTime * 12)

		-- A held Shift only counts as a sprint while the legs are actually moving,
		-- which is what keeps the gun from riding low while standing still.
		local speed = 0
		if root and root:IsA("BasePart") then
			local velocity = root.AssemblyLinearVelocity
			speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		end
		local grounded = humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air
		ClientState.Sprinting = ClientState.SprintHeld and speed > 6

		-- Lean.  Leaning is suppressed mid-sprint: you cannot peek and run.
		local wanted = 0
		if not ClientState.Sprinting and player:GetAttribute("CombatState") ~= "ControllingDrone" then
			wanted = ClientState.Lean * LEAN_DISTANCE
		end
		if wanted ~= 0 and character and head and head:IsA("BasePart") then
			wanted = clearLean(character, head, wanted)
		end
		local leanBlend = math.min(1, deltaTime * LEAN_SMOOTHING)
		leanOffset += (wanted - leanOffset) * leanBlend
		leanRoll += ((wanted / LEAN_DISTANCE) * LEAN_ROLL - leanRoll) * leanBlend

		-- Bob.  The phase advances with distance covered rather than with time, so
		-- the step rate rises with the pace instead of the stride just growing.
		local intensity = grounded and math.clamp(speed / 16, 0, 1.7) or 0
		bobAmount += (intensity - bobAmount) * math.min(1, deltaTime * BOB_SMOOTHING)
		bobPhase += deltaTime * BOB_WALK_FREQUENCY * math.max(intensity, 0.0001)
		if bobPhase > math.pi * 4 then
			bobPhase -= math.pi * 4
		end
		-- Twice the frequency vertically: the head drops on both footfalls but
		-- sways sideways only once per full stride.
		local bobY = -math.abs(math.sin(bobPhase)) * BOB_HEIGHT * bobAmount
		local bobX = math.sin(bobPhase * 0.5) * BOB_SWAY * bobAmount
		local bobZ = math.sin(bobPhase * 0.5) * BOB_ROLL * bobAmount

		if humanoid and baseOffsetKnown then
			humanoid.CameraOffset = baseOffset + Vector3.new(leanOffset + bobX, -crouchOffset + bobY, 0)
		end
		pendingRoll = -leanRoll + bobZ
	end)

	-- Roll has to be applied *after* Roblox has posed the camera for the frame,
	-- and after the recoil step at +1 — recoil is a pitch/yaw kick, and applying
	-- it on top of a rolled frame would send part of the vertical climb sideways
	-- whenever you fired mid-lean.  The viewmodel binds at +3 and so rolls with
	-- the view.
	--
	-- Roll is a rotation about the look axis, so the aim direction — and with it
	-- the shot — is untouched; only the horizon tilts.
	RunService:BindToRenderStep("FrontlineCameraRoll", Enum.RenderPriority.Camera.Value + 2, function()
		local camera = Workspace.CurrentCamera
		if not camera or math.abs(pendingRoll) < 1e-4 then
			return
		end
		if player:GetAttribute("CombatState") == "ControllingDrone" then
			return
		end
		camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, pendingRoll)
	end)

end

return CameraController
                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          