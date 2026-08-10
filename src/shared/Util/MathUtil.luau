--!strict

local MathUtil = {}

function MathUtil.IsFiniteVector3(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return value.X == value.X and value.Y == value.Y and value.Z == value.Z

		and math.abs(value.X) < 1000000
		and math.abs(value.Y) < 1000000
		and math.abs(value.Z) < 1000000
end

function MathUtil.ApplyConeSpread(direction: Vector3, degrees: number, seed: number): Vector3
	if degrees <= 0 then
		return direction.Unit
	end
	local random = Random.new(seed)
	local radius = math.sqrt(random:NextNumber()) * math.rad(degrees)
	local theta = random:NextNumber(0, math.pi * 2)
	local localOffset = CFrame.Angles(radius * math.cos(theta), radius * math.sin(theta), 0)
	return (CFrame.lookAt(Vector3.zero, direction.Unit) * localOffset).LookVector
end

function MathUtil.ClampVector2(value: Vector2, maximumMagnitude: number): Vector2
	if value.Magnitude > maximumMagnitude then
		return value.Unit * maximumMagnitude
	end
	return value
end

return MathUtil
