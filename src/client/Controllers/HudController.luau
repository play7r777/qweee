--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Protocol = require(ReplicatedStorage.Shared.NetworkProtocol)

local player = Players.LocalPlayer
local cosmetic = ReplicatedStorage:WaitForChild(Protocol.Folder):WaitForChild(Protocol.Cosmetic) :: RemoteEvent
local HudController = {}
local ammoLabel: TextLabel
local statusLabel: TextLabel
local scoreLabel: TextLabel
local hitMarker: TextLabel
local timerLabel: TextLabel

local function text(parent: Instance, name: string, position: UDim2, size: UDim2, alignment: Enum.TextXAlignment): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(242, 242, 235)
	label.TextStrokeTransparency = 0.45
	label.TextSize = 20
	label.TextXAlignment = alignment
	label.Parent = parent
	return label
end

local function activeTool(): Tool?
	local character = player.Character
	if not character then return nil end
	for _, child in ipairs(character:GetChildren()) do if child:IsA("Tool") and child:GetAttribute("CombatTool") then return child end end
	return nil
end

function HudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FrontlineHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	ammoLabel = text(gui, "Ammo", UDim2.fromScale(0.73, 0.88), UDim2.fromScale(0.24, 0.08), Enum.TextXAlignment.Right)
	statusLabel = text(gui, "Status", UDim2.fromScale(0.02, 0.88), UDim2.fromScale(0.35, 0.08), Enum.TextXAlignment.Left)
	scoreLabel = text(gui, "Score", UDim2.fromScale(0.34, 0.03), UDim2.fromScale(0.32, 0.06), Enum.TextXAlignment.Center)
	timerLabel = text(gui, "Timer", UDim2.fromScale(0.43, 0.085), UDim2.fromScale(0.14, 0.05), Enum.TextXAlignment.Center)
	timerLabel.TextSize = 15
	hitMarker = text(gui, "Hit", UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.08, 0.10), Enum.TextXAlignment.Center)
	hitMarker.Text = ""
	RunService.RenderStepped:Connect(function()
		local tool = activeTool()
		if tool then
			ammoLabel.Text = string.format("%s  %d / %d", tool.Name, tool:GetAttribute("Ammo") or 0, tool:GetAttribute("Reserve") or 0)
		else ammoLabel.Text = "" end
		statusLabel.Text = player:GetAttribute("CombatState") == "ControllingDrone" and "FPV CONTROL  •  WASD / E C / LMB" or "G C4  •  H DETONATE  •  M MINE  •  Q FPV"
	end)
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "HitMarker" then
			hitMarker.Text = typeof(payload) == "table" and payload.Headshot and "✦" or "×"
			task.delay(0.08, function() if hitMarker then hitMarker.Text = "" end end)
		elseif effect == "Match.Score" and typeof(payload) == "table" then
			scoreLabel.Text = string.format("NORTH %d  —  %d SOUTH", payload.TeamA or 0, payload.TeamB or 0)
		elseif effect == "Match.Timer" and typeof(payload) == "table" then
			local remaining = payload.Remaining or 0
			timerLabel.Text = string.format("%02d:%02d", math.floor(remaining / 60), remaining % 60)
		end
	end)
end

return HudController
