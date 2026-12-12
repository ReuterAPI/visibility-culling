--!strict
-- demo/demo.server.luau - a place you can press Play on and watch the visible set change.
--
-- Builds its own geometry at runtime, so it needs nothing but an empty baseplate:
--
--   rojo serve default.project.json      then Plugins -> Rojo -> Connect
--   connect into a new Baseplate, press Play
--
-- Two bots walk a fixed path. One is in the open, one is behind a wall. The observer is the local
-- player. The Output prints, every tick, which ids are visible, which just entered and which just
-- left - and the wall crossing is the thing to watch.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ROOT = script.Parent
local Visibility = require(ROOT.Visibility)
local Proxy = require(ROOT.Proxy)

local TICK = 0.1
local RANGE = 120
local FOV = 70
local HYSTERESIS = 0.15

-- geometry --------------------------------------------------------------------------------------------

local function makeWall(): Part
	local wall = Instance.new("Part")
	wall.Name = "Wall"
	wall.Size = Vector3.new(1, 18, 60)
	wall.Position = Vector3.new(0, 9, 0)
	wall.Anchored = true
	wall.Color = Color3.fromRGB(90, 90, 100)
	wall.Parent = Workspace
	return wall
end

local function makeBot(name: string, colour: Color3, start: Vector3): Model
	local model = Instance.new("Model")
	model.Name = name

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(2, 5, 1)
	body.Position = start + Vector3.new(0, 2.5, 0)
	body.Anchored = true
	body.Color = colour
	body.Parent = model

	model.Parent = Workspace
	return model
end

-- A bot that walks in a circle, so it crosses the wall's shadow on its own.
local function walk(model: Model, radius: number, speed: number, phase: number)
	local angle = phase + os.clock() * speed
	local centre = Vector3.new(12, 0, 0)
	local spot = centre + Vector3.new(math.cos(angle) * radius, 2.5, math.sin(angle) * radius)

	local body = model:FindFirstChild("Body") :: BasePart
	body.Position = spot
end

-- environment -----------------------------------------------------------------------------------------

makeWall()
local open = makeBot("open", Color3.fromRGB(80, 200, 120), Vector3.new(30, 0, 20))
local hidden = makeBot("hidden", Color3.fromRGB(200, 80, 80), Vector3.new(-30, 0, 0))

-- The raycast the pure module is given. In the demo it is the engine's own, asking only about
-- geometry that would actually occlude a person.
local function raycast(origin: Visibility.Vec3, direction: Visibility.Vec3, maxDistance: number): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { open, hidden }

	local result = Workspace:Raycast(
		Vector3.new(origin.x, origin.y, origin.z),
		Vector3.new(direction.x, direction.y, direction.z) * maxDistance,
		params
	)

	return result == nil
end

local function toVec3(position: Vector3): Visibility.Vec3
	return { x = position.X, y = position.Y, z = position.Z }
end

-- the loop --------------------------------------------------------------------------------------------

local proxies: { [any]: { [any]: Proxy.Entry } } = {}
local lastVisible: { [any]: { [any]: boolean } } = {}
local ticks = 0
local raycasts = 0

local accumulator = 0
RunService.Heartbeat:Connect(function(delta)
	accumulator += delta
	if accumulator < TICK then
		return
	end
	accumulator = 0
	ticks += 1

	local now = os.clock()
	walk(open, 26, 0.35, 0)
	walk(hidden, 26, 0.35, math.pi)

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		local camera = Workspace.CurrentCamera

		if head and head:IsA("BasePart") and camera then
			local eye = toVec3(camera.CFrame.Position)
			local look = toVec3(camera.CFrame.LookVector)

			local observer: Visibility.Observer = {
				eye = eye,
				look = look,
				fovDegrees = FOV,
				range = RANGE,
				hysteresis = HYSTERESIS,
			}

			local before = raycasts
			local countedRaycast = function(o: Visibility.Vec3, d: Visibility.Vec3, m: number): boolean
				raycasts += 1
				return raycast(o, d, m)
			end

			local candidates: { Visibility.Candidate } = {}
			local seen = lastVisible[player.UserId] or {}

			for _, model in ipairs({ open, hidden }) do
				local body = model:FindFirstChild("Body") :: BasePart
				table.insert(candidates, {
					id = model.Name,
					position = toVec3(body.Position),
					radius = 3,
					visible = seen[model.Name] == true,
				})
			end

			local decision = Visibility.step(observer, candidates, countedRaycast)

			local nextSeen = {}
			for _, id in ipairs(decision.visible) do
				nextSeen[id] = true
			end
			lastVisible[player.UserId] = nextSeen

			proxies[player.UserId] = proxies[player.UserId] or {}
			local function characterOf(id: any): Model?
				if id == "open" then
					return open
				elseif id == "hidden" then
					return hidden
				end
				return nil
			end

			Proxy.apply(proxies[player.UserId], decision, characterOf, Workspace)

			local entered = if #decision.entered > 0 then table.concat(decision.entered, ",") else "-"
			local left = if #decision.left > 0 then table.concat(decision.left, ",") else "-"

			print(
				string.format(
					"[%5.2f] visible: %-14s entered: %-8s left: %-8s raycasts: %d (%d this tick)",
					now,
					table.concat(decision.visible, ","),
					entered,
					left,
					raycasts,
					raycasts - before
				)
			)
		end
	end
end)

print("[demo] running. Two bots circle a wall; one crosses into cover every few seconds.")
print("[demo] watch 'entered' and 'left' - that is the culling doing its job.")
