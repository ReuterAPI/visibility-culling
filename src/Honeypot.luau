--!strict
-- The half culling can't do.
--
-- Culling makes ESP unreliable. It doesn't make it detectable, and a cheater with a wrong-but-useful
-- ESP is still cheating.
--
-- So this is the inverse: an entity deliberately sent to every client and deliberately invisible to
-- every player, walking around like a person. A real client has it in memory and never looks at it.
-- A client that aims at it is reading geometry nobody showed a human.
--
-- Doesn't need to beat the read. Only needs to make the read visible.

local Honeypot = {}

export type Config = {
	name: string,
	radius: number,
	speed: number,
	waypoints: { Vector3 }, -- walked in a loop; should cross open ground and dead space
}

export type State = {
	model: Model,
	target: BasePart,
	config: Config,
	index: number,
	distance: number,
}

export type Flag = {
	userId: number,
	at: number, -- os.clock
	distance: number, -- studs from the aim ray to the trap
}

local HONEYPOT_COLOUR = Color3.fromRGB(255, 0, 255) -- deliberately ugly; must never be seen

-- invisible, no collide, no query, no touch. anchored and moved by us, so nothing about it can be
-- inferred from physics either.
function Honeypot.spawn(parent: Instance, config: Config): State
	local model = Instance.new("Model")
	model.Name = config.name

	local target = Instance.new("Part")
	target.Name = "hitbox"
	target.Shape = Enum.PartType.Ball
	target.Size = Vector3.new(config.radius * 2, config.radius * 2, config.radius * 2)
	target.Transparency = 1
	target.CanCollide = false
	target.CanQuery = false -- a legitimate client must not be able to raycast it
	target.CanTouch = false -- or trigger it by walking
	target.Anchored = true
	target.Color = HONEYPOT_COLOUR
	target.Parent = model

	model.Parent = parent

	local first = config.waypoints[1] or Vector3.zero
	target.Position = first

	return { model = model, target = target, config = config, index = 1, distance = 0 }
end

-- same dt as everything else, so it moves like a player and not a metronome
function Honeypot.step(state: State, dt: number)
	local waypoints = state.config.waypoints
	if #waypoints < 2 then
		return
	end

	local to = waypoints[(state.index % #waypoints) + 1]
	local from = state.target.Position
	local delta = to - from
	local gap = delta.Magnitude

	if gap < 0.01 then
		state.index += 1
		return
	end

	local travel = math.min(state.config.speed * dt, gap)
	state.target.Position = from + delta.Unit * travel
	state.distance += travel

	if travel >= gap - 0.01 then
		state.index += 1
	end
end

function Honeypot.position(state: State): Vector3
	return state.target.Position
end

--[[
	Whether a reported aim ray passes through the trap.

	Returns the miss distance so the caller can require a tight tolerance, and so a log can say how
	close it was. `origin` is the player's eye, `direction` their look vector.

	The geometry itself is Visibility.aimsAt, which is unit tested - a false positive here accuses an
	innocent player, so it should be the same tested code the rest of the culling uses.
]]
function Honeypot.aimsAt(state: State, origin: Vector3, direction: Vector3): (boolean, number)
	local Visibility = require(script.Parent.Visibility)

	local toTarget = state.target.Position - origin
	local forward = direction.Unit

	if toTarget.Magnitude == 0 or forward.Magnitude == 0 then
		return false, math.huge
	end

	local hit = Visibility.aimsAt(
		{ x = origin.X, y = origin.Y, z = origin.Z },
		{ x = forward.X, y = forward.Y, z = forward.Z },
		{ x = state.target.Position.X, y = state.target.Position.Y, z = state.target.Position.Z },
		state.config.radius
	)

	local along = toTarget:Dot(forward)
	local miss = if along <= 0 then math.huge else (toTarget - forward * along).Magnitude

	return hit, miss
end

-- one hit is a player sweeping a corner across an invisible ball. several inside a window isn't.
-- threshold and window are parameters because the right numbers depend on your player count, not on
-- mine.
function Honeypot.record(
	flags: { [number]: { Flag } },
	userId: number,
	hit: boolean,
	miss: number,
	now: number,
	threshold: number,
	window: number
): boolean
	if not hit then
		return false
	end

	flags[userId] = flags[userId] or {}
	local list = flags[userId]

	table.insert(list, { userId = userId, at = now, distance = miss })

	-- drop anything outside the window before counting
	local kept = {}
	for _, flag in ipairs(list) do
		if now - flag.at <= window then
			table.insert(kept, flag)
		end
	end
	flags[userId] = kept

	return #kept >= threshold
end

return Honeypot
