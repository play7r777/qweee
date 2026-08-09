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
	if not character then
		return nil
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("CombatTool") then
			return child
		end
	end
	return nil
end

local function crosshair(parent: Instance): Frame
	local root = Instance.new("Frame")
	root.Name = "Crosshair"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(30, 30)
	root.BackgroundTransparency = 1
	root.Parent = parent
	for _, data in ipairs({
		{ "Top", UDim2.fromOffset(14, 2), UDim2.fromOffset(2, 7) },
		{ "Bottom", UDim2.fromOffset(14, 21), UDim2.fromOffset(2, 7) },
		{ "Left", UDim2.fromOffset(2, 14), UDim2.fromOffset(7, 2) },
		{ "Right", UDim2.fromOffset(21, 14), UDim2.fromOffset(7, 2) },
	}) do
		local line = Instance.new("Frame")
		line.Name = data[1]
		line.Position = data[2]
		line.Size = data[3]
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.fromRGB(231, 244, 212)
		line.Parent = root
	end
	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.Position = UDim2.fromOffset(14, 14)
	dot.Size = UDim2.fromOffset(2, 2)
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = Color3.fromRGB(231, 244, 212)
	dot.Parent = root
	return root
end

function HudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FrontlineHud"
	gui.ResetOnSpawn = false
	-- Without this the GUI area starts below Roblox's top bar, so screen-centre
	-- for the crosshair is roughly eighteen pixels lower than where the camera is
	-- actually pointing.  Shots landed above the reticle by exactly that much.
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	ammoLabel = text(gui, "Ammo", UDim2.fromScale(0.73, 0.88), UDim2.fromScale(0.24, 0.08), Enum.TextXAlignment.Right)
	statusLabel = text(gui, "Status", UDim2.fromScale(0.02, 0.88), UDim2.fromScale(0.35, 0.08), Enum.TextXAlignment.Left)
	scoreLabel = text(gui, "Score", UDim2.fromScale(0.34, 0.03), UDim2.fromScale(0.32, 0.06), Enum.TextXAlignment.Center)
	timerLabel = text(gui, "Timer", UDim2.fromScale(0.43, 0.085), UDim2.fromScale(0.14, 0.05), Enum.TextXAlignment.Center)
	timerLabel.TextSize = 15
	hitMarker = text(gui, "Hit", UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.08, 0.10), Enum.TextXAlignment.Center)
	hitMarker.Text = ""
	local sight = crosshair(gui)
	RunService.RenderStepped:Connect(function()
		local tool = activeTool()
		if tool then
			-- The pouch never runs out, so showing a counting reserve would be a
			-- lie; the magazine is the only number that moves.
			local reserve = tool:GetAttribute("InfiniteReserve") == true and "∞"
				or tostring(tool:GetAttribute("Reserve") or 0)
			local reloading = tool:GetAttribute("Reloading") == true and "  ·  RELOADING" or ""
			ammoLabel.Text = string.format("%s  %d / %s%s", tool.Name, tool:GetAttribute("Ammo") or 0, reserve, reloading)
		else
			ammoLabel.Text = ""
		end
		local controllingDrone = player:GetAttribute("CombatState") == "ControllingDrone"
		if controllingDrone then
			statusLabel.Text = "FPV CONTROL  •  W / S THRUST  •  MOUSE LOOK  •  X DETONATE  •  F PARK"
		else
			-- The drone hint doubles as its readiness light after one is lost.
			local drone = (player:GetAttribute("DroneCharges") or 0) > 0 and "F FPV" or "FPV REARMING"
			statusLabel.Text = "SHIFT SPRINT  •  C CROUCH  •  Q / E LEAN  •  G C4  •  H DETONATE  •  M MINE  •  " .. drone
		end
		sight.Visible = not controllingDrone
	end)
	cosmetic.OnClientEvent:Connect(function(effect: string, payload: any)
		if effect == "HitMarker" then
			hitMarker.Text = typeof(payload) == "table" and payload.Headshot and "✦" or "×"
			task.delay(0.08, function()
				if hitMarker then
					hitMarker.Text = ""
				end
			end)
		elseif effect == "Match.Score" and typeof(payload) == "table" then
			scoreLabel.Text = string.format("NORTH %d  —  %d SOUTH", payload.TeamA or 0, payload.TeamB or 0)
		elseif effect == "Match.Timer" and typeof(payload) == "table" then
			local remaining = payload.Remaining or 0
			timerLabel.Text = string.format("%02d:%02d", math.floor(remaining / 60), remaining % 60)
		end
	end)
end

return HudController
