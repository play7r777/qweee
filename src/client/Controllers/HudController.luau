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
	local sniperCrosshair: Frame?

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

local function sniperCrosshair(parent: Instance): Frame
	local root = Instance.new("Frame")
	root.Name = "SniperCrosshair"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(80, 80)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent
	
	-- Circular reticle like CS2
	local circle = Instance.new("Frame")
	circle.Name = "OuterCircle"
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.fromOffset(40, 40)
	circle.BorderSizePixel = 0
	circle.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
	circle.BackgroundTransparency = 0.3
	circle.ZIndex = 2
	circle.Parent = root
	
	local innerCircle = Instance.new("Frame")
	innerCircle.Name = "InnerCircle"
	innerCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	innerCircle.Position = UDim2.fromScale(0.5, 0.5)
	innerCircle.Size = UDim2.fromOffset(25, 25)
	innerCircle.BorderSizePixel = 0
	innerCircle.BackgroundColor3 = Color3.fromRGB(0, 200, 0)
	innerCircle.BackgroundTransparency = 0.5
	innerCircle.ZIndex = 2
	innerCircle.Parent = root
	
	local centerDot = Instance.new("Frame")
	centerDot.Name = "CenterDot"
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.Size = UDim2.fromOffset(3, 3)
	centerDot.BorderSizePixel = 0
	centerDot.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
	centerDot.ZIndex = 3
	centerDot.Parent = root
	
	-- Distance markers
	local topMarker = Instance.new("Line")
	topMarker.Name = "TopMarker"
	topMarker.TopStrokeColor = Color3.fromRGB(0, 255, 0)
	topMarker.TopStrokeTransparency = 0.3
	topMarker.BottomStrokeColor = Color3.fromRGB(0, 255, 0)
	topMarker.BottomStrokeTransparency = 0
	topMarker.TopThickness = 2
	topMarker.BottomThickness = 1
	topMarker.TopLength = UDim.new(0, 15)
	topMarker.BottomLength = UDim.new(0, 3)
	topMarker.Cframe = CFrame.new(0, -40, 0) * CFrame.Angles(0, 0, math.rad(0))
	topMarker.ZIndex = 2
	topMarker.Parent = root
	
	local bottomMarker = Instance.new("Line")
	bottomMarker.Name = "BottomMarker"
	bottomMarker.TopStrokeColor = Color3.fromRGB(0, 255, 0)
	bottomMarker.TopStrokeTransparency = 0.3
	bottomMarker.BottomStrokeColor = Color3.fromRGB(0, 255, 0)
	bottomMarker.BottomStrokeTransparency = 0
	bottomMarker.TopThickness = 2
	bottomMarker.BottomThickness = 1
	bottomMarker.TopLength = UDim.new(0, 15)
	bottomMarker.BottomLength = UDim.new(0, 3)
	bottomMarker.Cframe = CFrame.new(0, 40, 0) * CFrame.Angles(0, 0, math.rad(180))
	bottomMarker.ZIndex = 2
	bottomMarker.Parent = root
	
	local leftMarker = Instance.new("Line")
	leftMarker.Name = "LeftMarker"
	leftMarker.TopStrokeColor = Color3.fromRGB(0, 255, 0)
	leftMarker.TopStrokeTransparency = 0.3
	leftMarker.BottomStrokeColor = Color3.fromRGB(0, 255, 0)
	leftMarker.BottomStrokeTransparency = 0
	leftMarker.TopThickness = 2
	leftMarker.BottomThickness = 1
	leftMarker.TopLength = UDim.new(0, 15)
	leftMarker.BottomLength = UDim.new(0, 3)
	leftMarker.Cframe = CFrame.new(-40, 0, 0) * CFrame.Angles(0, 0, math.rad(270))
	leftMarker.ZIndex = 2
	leftMarker.Parent = root
	
	local rightMarker = Instance.new("Line")
	rightMarker.Name = "RightMarker"
	rightMarker.TopStrokeColor = Color3.fromRGB(0, 255, 0)
	rightMarker.TopStrokeTransparency = 0.3
	rightMarker.BottomStrokeColor = Color3.fromRGB(0, 255, 0)
	rightMarker.BottomStrokeTransparency = 0
	rightMarker.TopThickness = 2
	rightMarker.BottomThickness = 1
	rightMarker.TopLength = UDim.new(0, 15)
	rightMarker.BottomLength = UDim.new(0, 3)
	rightMarker.Cframe = CFrame.new(40, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
	rightMarker.ZIndex = 2
	rightMarker.Parent = root
	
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
	sniperCrosshair = sniperCrosshair(gui)
	RunService.RenderStepped:Connect(function()
			local tool = activeTool()
			if tool then
				local weaponId = tool:GetAttribute("WeaponId")
				local isSniper = weaponId == "M24"
			
				-- Show regular crosshair for non-snipers, sniper scope for M24
				sight.Visible = not controllingDrone and not isSniper
				if sniperCrosshair then
					sniperCrosshair.Visible = isSniper and not controllingDrone
				end
			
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
