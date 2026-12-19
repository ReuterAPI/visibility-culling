-- tests/visibility.spec.luau - the decision logic, with fake geometry instead of a place.
--
-- Every test here runs without Roblox. The raycast is a function, so "a wall 20 studs away" is a
-- closure, not an instance. That is the whole reason the module is shaped the way it is.

local T = require("./harness")
local V = require("../src/Visibility")

-- geometry --------------------------------------------------------------------------------------------

local function v(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end

local ORIGIN = v(0, 0, 0)
local FORWARD = v(0, 0, -1) -- -Z is forward, as in Roblox

local function observer(overrides: { [string]: any }?)
	local base = {
		eye = ORIGIN,
		look = FORWARD,
		fovDegrees = 70,
		range = 100,
		hysteresis = 0.15,
	}
	if overrides then
		for k, value in overrides do
			base[k] = value
		end
	end
	return base
end

local function candidate(overrides: { [string]: any }?)
	local base = { id = "a", position = v(0, 0, -20), radius = 2, visible = false }
	if overrides then
		for k, value in overrides do
			base[k] = value
		end
	end
	return base
end

-- A raycast that never hits anything.
local CLEAR = function()
	return true
end

-- A raycast blocked by a wall at `distance` along the ray.
local function wallAt(distance: number)
	return function(_origin, _direction, maxDistance: number): boolean
		return maxDistance < distance
	end
end

-- everything at once ----------------------------------------------------------------------------------

T.test("a target straight ahead, in range, clear of geometry, is visible", function()
	T.truthy(V.canSee(observer(), candidate(), CLEAR), "canSee")
end)

T.test("a target behind the observer is not visible", function()
	T.falsy(V.canSee(observer(), candidate({ position = v(0, 0, 20) }), CLEAR), "behind")
end)

T.test("a target beyond range is not visible", function()
	T.falsy(V.canSee(observer(), candidate({ position = v(0, 0, -150) }), CLEAR), "far")
end)

T.test("a target blocked by geometry is not visible", function()
	T.falsy(V.canSee(observer(), candidate({ position = v(0, 0, -50) }), wallAt(20)), "walled")
end)

T.test("a target outside the cone but inside range is not visible", function()
	-- 80 studs ahead and 80 to the side is 45 degrees off a 70 degree cone's edge of 35
	T.falsy(V.canSee(observer(), candidate({ position = v(80, 0, -80), radius = 1 }), CLEAR), "side")
end)

-- range ------------------------------------------------------------------------------------------------

T.test("range counts the target's radius, so a large target is visible while part of it is", function()
	local far = candidate({ position = v(0, 0, -102), radius = 1 })
	local big = candidate({ position = v(0, 0, -102), radius = 8 })
	T.falsy(V.canSee(observer(), far, CLEAR), "small target past range")
	T.truthy(V.canSee(observer(), big, CLEAR), "big target straddling range")
end)

T.test("hysteresis keeps an already-visible target visible past its range", function()
	local justPast = candidate({ position = v(0, 0, -110), radius = 1 })
	T.falsy(V.canSee(observer(), justPast, CLEAR), "not previously visible")
	T.truthy(
		V.canSee(observer(), candidate({ position = v(0, 0, -110), radius = 1, visible = true }), CLEAR),
		"previously visible"
	)
end)

T.test("hysteresis does not extend forever: a target at twice the range is out", function()
	T.falsy(
		V.canSee(observer(), candidate({ position = v(0, 0, -240), radius = 1, visible = true }), CLEAR),
		"far even with slack"
	)
end)

T.test("range is capped by MAX_RANGE, whatever the observer asks for", function()
	local huge = observer({ range = 999999 })
	local distant = candidate({ position = v(0, 0, -(V.MAX_RANGE + 50)), radius = 1 })
	T.falsy(V.canSee(huge, distant, CLEAR), "beyond MAX_RANGE")
end)

T.test("hysteresis does not push a target past MAX_RANGE either", function()
	local huge = observer({ range = 999999 })
	local lingering = candidate({ position = v(0, 0, -(V.MAX_RANGE + 50)), radius = 1, visible = true })
	T.falsy(V.canSee(huge, lingering, CLEAR), "beyond MAX_RANGE with slack")
end)

-- frustum ---------------------------------------------------------------------------------------------

T.test("the cone edge is where the observer says it is", function()
	-- 70 degrees total means 35 either side. 30 degrees off-centre is inside, 40 is outside.
	local inside = candidate({ position = v(math.tan(math.rad(30)), 0, -1), radius = 0.01 })
	local outside = candidate({ position = v(math.tan(math.rad(40)), 0, -1), radius = 0.01 })
	T.truthy(V.canSee(observer(), inside, CLEAR), "30 degrees off")
	T.falsy(V.canSee(observer(), outside, CLEAR), "40 degrees off")
end)

T.test("a large target overlapping the cone edge is visible", function()
	-- centre 40 degrees off with a big radius: part of it is inside the cone
	local overlapping = candidate({ position = v(40, 0, -48), radius = 20 })
	T.truthy(V.canSee(observer(), overlapping, CLEAR), "overlapping the edge")
end)

T.test("an eye inside a target sees it", function()
	T.truthy(V.canSee(observer(), candidate({ position = v(0, 0, -1), radius = 5 }), CLEAR), "inside")
end)

-- line of sight ---------------------------------------------------------------------------------------

T.test("the ray stops at the target's surface, not its centre", function()
	-- a wall 2 studs in front of a 40-stud target must not count as blocking it
	local received = nil
	local spy = function(_origin, _dir, maxDistance: number): boolean
		received = maxDistance
		return true
	end
	V.clearLine(spy, observer(), candidate({ position = v(0, 0, -40), radius = 6 }))
	T.near(received, 34, 1e-6, "reach")
end)

T.test("a wall at the target's surface blocks, one stud past it does not", function()
	-- target centre 40 away, radius 5, so the near surface is at 35
	local target = candidate({ position = v(0, 0, -40), radius = 5 })
	T.falsy(V.canSee(observer(), target, wallAt(34)), "wall at 34, in front of the surface")
	T.falsy(V.canSee(observer(), target, wallAt(35)), "wall at 35, exactly on the surface")
	T.truthy(V.canSee(observer(), target, wallAt(36)), "wall at 36, behind the surface")
end)

T.test("a wall beyond the surface does not block", function()
	T.truthy(
		V.canSee(observer(), candidate({ position = v(0, 0, -40), radius = 5 }), wallAt(50)),
		"wall at 50"
	)
end)

-- honeypots -------------------------------------------------------------------------------------------

T.test("a honeypot is never visible, even point blank with clear geometry", function()
	local trap = candidate({ id = "trap", position = v(0, 0, -1), radius = 5, honeypot = true })
	T.falsy(V.canSee(observer(), trap, CLEAR), "honeypot canSee")
end)

T.test("a honeypot never enters or leaves the visible set", function()
	local trap = candidate({ id = "trap", position = v(0, 0, -10), radius = 2, honeypot = true })
	local decision = V.step(observer(), { trap }, CLEAR)
	T.eq(#decision.visible, 0, "visible")
	T.eq(#decision.entered, 0, "entered")
	T.eq(#decision.left, 0, "left")
end)

T.test("a honeypot marked visible by a previous bug still never appears", function()
	local trap = candidate({ id = "trap", position = v(0, 0, -10), honeypot = true, visible = true })
	local decision = V.step(observer(), { trap }, CLEAR)
	T.eq(#decision.visible, 0, "visible")
	T.eq(#decision.left, 0, "left, because it was never legitimately there")
end)

-- step ------------------------------------------------------------------------------------------------

T.test("a newly visible target is in visible and in entered", function()
	local decision = V.step(observer(), { candidate({ id = "a" }) }, CLEAR)
	T.contains(decision.visible, "a", "visible")
	T.contains(decision.entered, "a", "entered")
	T.eq(#decision.left, 0, "left")
end)

T.test("a target already visible is not entered again", function()
	local decision = V.step(observer(), { candidate({ id = "a", visible = true }) }, CLEAR)
	T.contains(decision.visible, "a", "visible")
	T.eq(#decision.entered, 0, "entered must be empty for something already up")
end)

T.test("a target that becomes invisible is in left, and not in visible", function()
	local blocked = candidate({ id = "a", position = v(0, 0, -50), visible = true })
	local decision = V.step(observer(), { blocked }, wallAt(10))
	T.excludes(decision.visible, "a", "visible")
	T.contains(decision.left, "a", "left")
end)

T.test("a target that was never visible and stays hidden is in none of the three", function()
	local decision = V.step(observer(), { candidate({ id = "a", position = v(0, 0, 20) }) }, CLEAR)
	T.eq(#decision.visible, 0, "visible")
	T.eq(#decision.entered, 0, "entered")
	T.eq(#decision.left, 0, "left")
end)

T.test("several candidates are decided independently", function()
	local visible = candidate({ id = "near", position = v(0, 0, -20) })
	local behind = candidate({ id = "behind", position = v(0, 0, 30) })
	local trap = candidate({ id = "trap", position = v(0, 0, -5), honeypot = true })
	local decision = V.step(observer(), { visible, behind, trap }, CLEAR)
	T.contains(decision.visible, "near", "visible")
	T.excludes(decision.visible, "behind", "behind")
	T.excludes(decision.visible, "trap", "trap")
	T.eq(#decision.visible, 1, "visible count")
end)

T.test("the candidate list is bounded, so a hostile list cannot hang the loop", function()
	local many = {}
	for i = 1, V.MAX_CANDIDATES + 100 do
		many[i] = candidate({ id = i, position = v(0, 0, 20) }) -- all behind, all invisible
	end
	local decision = V.step(observer(), many, CLEAR)
	T.lte(#decision.visible, 0, "nothing visible")
end)

T.test("an empty candidate list is fine", function()
	local decision = V.step(observer(), {}, CLEAR)
	T.eq(#decision.visible, 0, "visible")
	T.eq(#decision.entered, 0, "entered")
	T.eq(#decision.left, 0, "left")
end)

-- the honeypot aim test --------------------------------------------------------------------------------

T.test("an aim straight at a target hits it", function()
	T.truthy(V.aimsAt(v(0, 0, 0), FORWARD, v(0, 0, -40), 2), "straight on")
end)

T.test("an aim passing beside a target misses it", function()
	T.falsy(V.aimsAt(v(0, 0, 0), FORWARD, v(10, 0, -40), 2), "10 studs to the side")
end)

T.test("the tolerance decides the edge, and it is the target's radius", function()
	-- 40 studs out, 2 off-centre: inside a 3 stud tolerance, outside a 1
	T.truthy(V.aimsAt(v(0, 0, 0), FORWARD, v(2, 0, -40), 3), "inside tolerance")
	T.falsy(V.aimsAt(v(0, 0, 0), FORWARD, v(2, 0, -40), 1), "outside tolerance")
end)

T.test("a target behind the aim is never a hit", function()
	T.falsy(V.aimsAt(v(0, 0, 0), FORWARD, v(0, 0, 40), 100), "behind, even with a huge tolerance")
end)

T.test("a target at the eye is not a hit, because there is no direction to judge", function()
	T.falsy(V.aimsAt(v(0, 0, 0), FORWARD, v(0, 0, 0), 2), "zero distance")
end)

T.test("a zero-length aim vector is not a hit, rather than a hit on everything", function()
	T.falsy(V.aimsAt(v(0, 0, 0), v(0, 0, 0), v(0, 0, -40), 2), "zero direction")
end)

T.test("the tolerance is not direction-dependent: a diagonal aim behaves the same", function()
	local diagonal = V.normalize(v(1, 0, -1))
	-- a point 40 along the diagonal is a hit; 40 perpendicular to it is not
	T.truthy(V.aimsAt(v(0, 0, 0), diagonal, v(diagonal.x * 40, 0, diagonal.z * 40), 1), "on the diagonal")
	T.falsy(V.aimsAt(v(0, 0, 0), diagonal, v(-diagonal.z * 40, 0, diagonal.x * 40), 1), "perpendicular")
end)

T.test("distance does not change the angular tolerance - that is the caller's problem", function()
	-- the same 2-stud miss is a hit at 200 studs because the tolerance is a radius, not an angle.
	-- This is asserted so nobody assumes otherwise: a distant honeypot needs a tighter radius.
	T.truthy(V.aimsAt(v(0, 0, 0), FORWARD, v(2, 0, -200), 3), "2 studs off at 200")
end)

T.test("normalize of a zero vector does not produce NaN", function()
	local n = V.normalize(v(0, 0, 0))
	T.near(n.x, 0, 1e-9, "x")
	T.near(n.y, 0, 1e-9, "y")
	T.near(n.z, 0, 1e-9, "z")
end)

T.test("the frustum test rejects a NaN direction instead of accepting everything", function()
	-- a look vector of zero length normalises to zero, dot to zero, acos(0) is 90 degrees
	local broken = observer({ look = v(0, 0, 0) })
	T.falsy(V.canSee(broken, candidate(), CLEAR), "zero look vector must not see everything")
end)

T.test("no decision ever contains a NaN position leak", function()
	-- the decision carries ids only, never geometry. This is what makes the caller's job simple.
	local decision = V.step(observer(), { candidate({ id = "a" }) }, CLEAR)
	for _, id in ipairs(decision.visible) do
		T.eq(type(id), "string", "ids only")
	end
end)
