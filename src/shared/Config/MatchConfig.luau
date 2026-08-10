--!strict

return table.freeze({
	MapId = "FrontlineVillage",
	MaxPlayers = 24,
	KillLimit = 100,
	MatchDuration = 15 * 60,
	RespawnDelay = 2.5,
	SpawnProtection = 1.0,
	Teams = {
		TeamA = { Name = "North", Color = BrickColor.new("Bright blue") },
		TeamB = { Name = "South", Color = BrickColor.new("Bright red") },
	},
})
