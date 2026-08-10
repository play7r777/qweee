--!strict

-- Upload the generated WAV files in assets/audio to Roblox and paste the
-- resulting rbxassetid values here.  The cue routing and spatial playback are
-- already wired; only Roblox's one-time asset upload is external to Rojo.

export type SoundSpec = {
	SoundId: string,
	Volume: number,
	Speed: number,
	MaxDistance: number,
}

local library: { [string]: SoundSpec } = {
	weapon_rifle = { SoundId = "", Volume = 1.0, Speed = 1.0, MaxDistance = 260 },
	weapon_pistol = { SoundId = "", Volume = 0.78, Speed = 1.0, MaxDistance = 180 },
	weapon_sniper = { SoundId = "", Volume = 1.25, Speed = 0.94, MaxDistance = 420 },
	weapon_rpg = { SoundId = "", Volume = 1.15, Speed = 0.90, MaxDistance = 390 },
	reload = { SoundId = "", Volume = 0.48, Speed = 1.0, MaxDistance = 70 },
	impact = { SoundId = "", Volume = 0.46, Speed = 1.0, MaxDistance = 140 },
	explosion = { SoundId = "", Volume = 1.2, Speed = 0.92, MaxDistance = 430 },
	c4_place = { SoundId = "", Volume = 0.52, Speed = 1.0, MaxDistance = 90 },
	mine = { SoundId = "", Volume = 0.46, Speed = 1.0, MaxDistance = 80 },
	drone = { SoundId = "", Volume = 0.62, Speed = 1.0, MaxDistance = 210 },
	footstep = { SoundId = "", Volume = 0.28, Speed = 1.0, MaxDistance = 42 },
}

local function named(name: string): SoundSpec
	return library[name]
end

local AudioConfig = {}

function AudioConfig.Resolve(cue: string): SoundSpec
	if cue == "Weapon.GLOCK17" then
		return named("weapon_pistol")
	elseif cue == "Weapon.M24" then
		return named("weapon_sniper")
	elseif cue == "Weapon.RPG7" then
		return named("weapon_rpg")
	elseif string.sub(cue, 1, 7) == "Weapon." then
		return named("weapon_rifle")
	elseif cue == "Weapon.Reload" then
		return named("reload")
	elseif cue == "Bullet.Impact" then
		return named("impact")
	elseif string.sub(cue, 1, 10) == "Explosion." then
		return named("explosion")
	elseif cue == "C4.Place" then
		return named("c4_place")
	elseif string.sub(cue, 1, 5) == "Mine." then
		return named("mine")
	elseif string.sub(cue, 1, 6) == "Drone." then
		return named("drone")
	end
	return named("footstep")
end

return table.freeze(AudioConfig)
