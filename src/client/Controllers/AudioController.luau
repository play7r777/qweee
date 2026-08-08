--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AudioConfig = require(ReplicatedStorage.Shared.Config.AudioConfig)
local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

local player = Players.LocalPlayer
local cosmetic = ReplicatedStorage:WaitForChild(Protocol.Folder):WaitForChild(Protocol.Cosmetic) :: RemoteEvent
local AudioController = {}
local lastFootstepAt = 0

local function play(cue: string, position: Vector3)
	local spec = AudioConfig.Resolve(cue)
	if spec.SoundId == "" then
		return
	end
	local emitter = Instance.new("Part")
	emitter.Name = "SoundEmitter"
	emitter.Anchored = true
	emitter.CanCollide = false
	emitter.CanTouch = false
	emitter.CanQuery = false
	emitter.Transparency = 1
	emitter.Size = Vector3.new(0.1, 0.1, 0.1)
	emitter.Position = position
	emitter.Parent = Workspace
	local sound = Instance.new("Sound")
	sound.SoundId = spec.SoundId
	sound.Volume = spec.Volume
	sound.PlaybackSpeed = spec.Speed
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 9
	sound.RollOffMaxDistance = spec.MaxDistance
	sound.Parent = emitter
	sound:Play()
	Debris:AddItem(emitter, math.max(1, sound.TimeLength + 0.4))
end

function AudioController.Start()
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "Sound" and typeof(payload) == "table" and typeof(payload.Cue) == "string" and typeof(payload.Position) == "Vector3" then
			play(payload.Cue, payload.Position)
		end
	end)
	local function hookCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 5)
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if not humanoid or not root or not root:IsA("BasePart") then
			return
		end
		humanoid.Running:Connect(function(speed)
			if speed > 5 and humanoid.FloorMaterial ~= Enum.Material.Air and os.clock() - lastFootstepAt > 0.34 then
				lastFootstepAt = os.clock()
				play("Footstep", root.Position)
			end
		end)
	end
	player.CharacterAdded:Connect(hookCharacter)
	if player.Character then
		hookCharacter(player.Character)
	end
end

return AudioController
