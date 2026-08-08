--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RecoilController = {}
local pendingPitch = 0
local pendingYaw = 0
local recoveryStartsAt = 0

function RecoilController.Start()
	RunService:BindToRenderStep("FrontlineRecoilRecovery", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
		if os.clock() < recoveryStartsAt then
			return
		end
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		-- A short delay and quick recovery make each shot a distinct kick rather
		-- than a slow, blurry camera drift.
		local pitchRecovery = math.min(math.abs(pendingPitch), deltaTime * 15.5) * math.sign(pendingPitch)
		local yawRecovery = math.min(math.abs(pendingYaw), deltaTime * 12.0) * math.sign(pendingYaw)
		if pitchRecovery ~= 0 or yawRecovery ~= 0 then
			camera.CFrame = camera.CFrame * CFrame.Angles(math.rad(-pitchRecovery), math.rad(-yawRecovery), 0)
			pendingPitch -= pitchRecovery
			pendingYaw -= yawRecovery
		end
	end)
end

function RecoilController.Kick(config, shotNumber: number, aiming: boolean)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local pattern = config.RecoilPattern[((shotNumber - 1) % #config.RecoilPattern) + 1]
	local aimMultiplier = aiming and 0.72 or 1
	local pitch = pattern.Y * config.RecoilVertical * aimMultiplier
	local yaw = pattern.X * config.RecoilHorizontal * aimMultiplier
	-- Positive X rotation moves the Roblox camera upward.  The old negative
	-- sign drove the aim down into the ground.
	camera.CFrame = camera.CFrame * CFrame.Angles(math.rad(pitch), math.rad(yaw), 0)
	pendingPitch += pitch
	pendingYaw += yaw
	recoveryStartsAt = os.clock() + 0.075
end

return RecoilController
