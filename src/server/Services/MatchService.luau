--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")

local MatchConfig = require(ReplicatedStorage.Shared.Config.MatchConfig)

local MatchService = {}
local NetworkService
local teamById: { [string]: Team } = {}
local scores = { TeamA = 0, TeamB = 0 }
local timeRemaining = MatchConfig.MatchDuration

local function ensureTeams()
	for id, definition in pairs(MatchConfig.Teams) do
		local team = Teams:FindFirstChild(definition.Name)
		if not team then
			team = Instance.new("Team")
			team.Name = definition.Name
			team.TeamColor = definition.Color
			team.AutoAssignable = false
			team.Parent = Teams
		end
		teamById[id] = team
	end
end

local function assign(player: Player)
	local countA, countB = 0, 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other:GetAttribute("TeamId") == "TeamA" then countA += 1 elseif other:GetAttribute("TeamId") == "TeamB" then countB += 1 end
	end
	local id = countA <= countB and "TeamA" or "TeamB"
	player.Team = teamById[id]
	player:SetAttribute("TeamId", id)
	player:SetAttribute("Kills", 0)
	player:SetAttribute("Deaths", 0)
end

local function broadcast()
	NetworkService.FireAll("Match.Score", { TeamA = scores.TeamA, TeamB = scores.TeamB, Limit = MatchConfig.KillLimit })
end

function MatchService.Init(networkService, damageService)
	NetworkService = networkService
	ensureTeams()
	Players.PlayerAdded:Connect(assign)
	for _, player in ipairs(Players:GetPlayers()) do assign(player) end
	damageService.PlayerEliminated:Connect(function(attacker: Player?, victim: Player)
		victim:SetAttribute("Deaths", (victim:GetAttribute("Deaths") or 0) + 1)
		if attacker and attacker ~= victim and attacker.Team ~= victim.Team then
			attacker:SetAttribute("Kills", (attacker:GetAttribute("Kills") or 0) + 1)
			local teamId = attacker:GetAttribute("TeamId")
			if teamId == "TeamA" or teamId == "TeamB" then
				scores[teamId] += 1
				if scores[teamId] >= MatchConfig.KillLimit then
					scores.TeamA, scores.TeamB = 0, 0
					NetworkService.FireAll("Match.Reset", { Winner = teamId })
				end
			end
		end
		broadcast()
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			timeRemaining -= 1
			NetworkService.FireAll("Match.Timer", { Remaining = timeRemaining })
			if timeRemaining <= 0 then
				local winner = scores.TeamA == scores.TeamB and "Draw" or (scores.TeamA > scores.TeamB and "TeamA" or "TeamB")
				NetworkService.FireAll("Match.Reset", { Winner = winner })
				scores.TeamA, scores.TeamB = 0, 0
				timeRemaining = MatchConfig.MatchDuration
				broadcast()
			end
		end
	end)
	broadcast()
end

return MatchService
