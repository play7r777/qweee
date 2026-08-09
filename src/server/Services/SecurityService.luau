--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MathUtil = require(ReplicatedStorage.Shared.Util.MathUtil)

type RateRecord = { WindowStart: number, Count: number }

local SecurityService = {}
local rateLimits: { [Player]: { [string]: RateRecord } } = {}

function SecurityService.Init()
	Players.PlayerRemoving:Connect(function(player)
		rateLimits[player] = nil
	end)
end

function SecurityService.Consume(player: Player, key: string, maximum: number, window: number): boolean
	local now = os.clock()
	local playerRecords = rateLimits[player]
	if not playerRecords then
		playerRecords = {}
		rateLimits[player] = playerRecords
	end
	local record = playerRecords[key]
	if not record or now - record.WindowStart >= window then
		playerRecords[key] = { WindowStart = now, Count = 1 }
		return true
	end
	if record.Count >= maximum then
		return false
	end
	record.Count += 1
	return true
end

function SecurityService.ValidateDirection(value: any): Vector3?
	if not MathUtil.IsFiniteVector3(value) then
		return nil
	end
	if value.Magnitude < 0.95 or value.Magnitude > 1.05 then
		return nil
	end
	return value.Unit
end

function SecurityService.ValidateOrigin(character: Model, origin: any, maximumDistance: number): boolean
	if not MathUtil.IsFiniteVector3(origin) then
		return false
	end
	local head = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not head or not head:IsA("BasePart") then
		return false
	end
	return (head.Position - origin).Magnitude <= maximumDistance
end

function SecurityService.ValidateTimestamp(value: any, maximumDeviation: number): boolean
	if typeof(value) ~= "number" or value ~= value then
		return false
	end
	return math.abs(workspace:GetServerTimeNow() - value) <= maximumDeviation
end

function SecurityService.ValidateUnitInterval(value: any): number?
	if typeof(value) ~= "number" or value ~= value or math.abs(value) > 1 then
		return nil
	end
	return value
end

-- Mouse-look sends absolute angles in radians rather than per-tick deltas, so a
-- dropped packet cannot desync the drone from the pilot's view.  Yaw wraps
-- freely; the caller clamps pitch to its own limit.
function SecurityService.ValidateAngle(value: any): number?
	if typeof(value) ~= "number" or value ~= value or math.abs(value) > 1000 then
		return nil
	end
	return value
end

return SecurityService
