--!strict

-- Local input state the controllers share.  Crouch, sprint and lean are all
-- server-authoritative — the server owns the WalkSpeed and the attributes other
-- players read — but the camera and the viewmodel must react on the frame the
-- key goes down rather than a round trip later, so the intent is mirrored here.
local ClientState = {
	Aiming = false,
	Firing = false,
	-- Left Shift is down.  Whether that actually *is* a sprint also depends on the
	-- character moving, which the camera loop resolves into `Sprinting`.
	SprintHeld = false,
	Sprinting = false,
	Crouching = false,
	-- -1 leaning left, 0 upright, +1 leaning right.
	Lean = 0,
}

return ClientState
