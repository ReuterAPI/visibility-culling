--!strict
-- What one observer is allowed to see. Pure: no game, no workspace, and the raycast comes in as a
-- function so the tests can hand it fake geometry.
--
-- visible = in range AND in frustum AND nothing in the way
--
-- with hysteresis, because a target sitting on the boundary strobes in and out and players call that
-- broken. A target that isn't visible gets reported as not visible with no position attached; the
-- caller deletes it. docs/what-leaks.md explains why deleting and not hiding.
--
-- Honeypots are never visible whatever the geometry says. That's the whole point of them.

local V = {}

-- a hostile or corrupted list shouldn't be able to spin here forever
V.MAX_CANDIDATES = 512
V.MAX_RANGE = 2048

export type Vec3 = { x: number, y: number, z: number }

export type Observer = {
	eye: Vec3,
	look: Vec3, -- unit vector, the direction the observer faces
	fovDegrees: number,
	range: number,
	hysteresis: number?, -- 0.15 means a visible target keeps 15% more range and a wider cone
}

export type Candidate = {
	id: any,
	position: Vec3,
	radius: number, -- bounding sphere; a large target is visible while part of it is
	visible: boolean?, -- what the caller last decided, for hysteresis
	honeypot: boolean?, -- never visible, by design
}

export type Decision = {
	visible: { any },
	entered: { any }, -- newly visible this step: the caller clones
	left: { any }, -- no longer visible: the caller deletes
}

-- vec -------------------------------------------------------------------------------------------------

function V.sub(a: Vec3, b: Vec3): Vec3
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function V.dot(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

function V.length(a: Vec3): number
	return math.sqrt(V.dot(a, a))
end

function V.normalize(a: Vec3): Vec3
	local l = V.length(a)
	if l == 0 then
		return { x = 0, y = 0, z = 0 }
	end
	return { x = a.x / l, y = a.y / l, z = a.z / l }
end

function V.clamp01(n: number): number
	if n < 0 then
		return 0
	elseif n > 1 then
		return 1
	end
	return n
end

-- -----------------------------------------------------------------------------------------------------

-- 15% more reach and a wider cone for something that was already up last tick. stops the strobe.
local function slackFor(observer: Observer, wasVisible: boolean?): number
	if not wasVisible then
		return 1
	end
	return 1 + (observer.hysteresis or 0)
end

-- radius counts, so a big target is in range while any part of it is
function V.inRange(observer: Observer, candidate: Candidate): boolean
	local reach: number = math.min(observer.range, V.MAX_RANGE) * slackFor(observer, candidate.visible)
	return V.length(V.sub(candidate.position, observer.eye)) - candidate.radius <= math.min(reach, V.MAX_RANGE)
end

-- the candidate is a sphere, so its angular radius widens the cone. a big thing overlapping the edge
-- of the screen is visible, which is what a player would say too
function V.inFrustum(observer: Observer, candidate: Candidate): boolean
	local offset: Vec3 = V.sub(candidate.position, observer.eye)
	local distance: number = V.length(offset)

	if distance <= candidate.radius then
		return true -- the eye is inside it
	end

	local direction: Vec3 = V.normalize(offset)
	local halfFov: number = math.rad(observer.fovDegrees) * 0.5 * slackFor(observer, candidate.visible)
	local cosAngle: number = V.dot(V.normalize(observer.look), direction)
	local angle: number = math.acos(math.max(-1, math.min(1, cosAngle)))
	local angularRadius: number = math.asin(math.min(1, candidate.radius / distance))

	return angle <= halfFov + angularRadius
end

-- raycast(origin, dir, maxDistance) returns true when the path is clear. stops at the surface, not the
-- centre, so someone standing against a wall isn't "blocked" by the wall they're in front of.
function V.clearLine(
	raycast: (Vec3, Vec3, number) -> boolean,
	observer: Observer,
	candidate: Candidate
): boolean
	local offset: Vec3 = V.sub(candidate.position, observer.eye)
	local distance: number = V.length(offset)

	if distance <= candidate.radius then
		return true -- already inside it, nothing can be between
	end

	local direction: Vec3 = V.normalize(offset)
	local reach: number = math.max(0, distance - candidate.radius)

	return raycast(observer.eye, direction, reach)
end

-- One candidate, all three tests.
function V.canSee(observer: Observer, candidate: Candidate, raycast: (Vec3, Vec3, number) -> boolean): boolean
	if candidate.honeypot then
		return false
	end
	if not V.inRange(observer, candidate) then
		return false
	end
	if not V.inFrustum(observer, candidate) then
		return false
	end
	return V.clearLine(raycast, observer, candidate)
end

-- one step for one observer. candidates carry their last `visible`, which is all the state this needs.
--
-- a honeypot never shows up in any of the three lists. it was never there, so a client drawing one is
-- drawing something it invented.
function V.step(
	observer: Observer,
	candidates: { Candidate },
	raycast: (Vec3, Vec3, number) -> boolean
): Decision
	local decision: Decision = { visible = {}, entered = {}, left = {} }
	local count: number = math.min(#candidates, V.MAX_CANDIDATES)

	for index = 1, count do
		local candidate = candidates[index]
		local canSee: boolean = V.canSee(observer, candidate, raycast)

		if canSee then
			table.insert(decision.visible, candidate.id)
			if not candidate.visible then
				table.insert(decision.entered, candidate.id)
			end
		elseif candidate.visible and not candidate.honeypot then
			table.insert(decision.left, candidate.id)
		end
	end

	return decision
end

-- the honeypot test. a ray from origin along direction, does it pass within radius of target.
--
-- note this is a radius and not an angle, so the tolerance in world studs is fixed while the angular
-- one shrinks with distance. a distant trap is much harder to clip by accident and much easier to
-- catch on purpose. that's in a test so it doesn't get "fixed" later.
function V.aimsAt(origin: Vec3, direction: Vec3, target: Vec3, radius: number): boolean
	local toTarget: Vec3 = V.sub(target, origin)
	local forward: Vec3 = V.normalize(direction)
	local distance: number = V.length(toTarget)

	if distance == 0 or V.length(forward) == 0 then
		return false
	end

	local along: number = V.dot(toTarget, forward)

	if along <= 0 then
		return false -- behind the aim
	end

	local closest: Vec3 = { x = forward.x * along, y = forward.y * along, z = forward.z * along }
	local miss: number = V.length(V.sub(toTarget, closest))

	return miss <= radius
end

return V
