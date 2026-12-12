--!strict
-- Sound, culled by the same set as the world.
--
-- Footsteps and shots are the leak everyone forgets and it's the worst one: audio at a hidden player's
-- real position is a perfect ESP with no geometry at all. Culling the models and leaving the audio is
-- how a lot of "we fixed wallhacks" turns out to be wrong.
--
-- Nothing in the set, no sound for that player. Not quieter and not muffled. Absent.

local Audio = {}

export type Emitter = (player: Player, position: Vector3, soundId: string) -> ()

--[[
	Emits `soundId` at `position` to every player in `visibleTo` and nobody else.

	`visibleTo` is the set of player ids the caller decided could see the source, and it comes from
	Visibility.step - the same decision that cloned or deleted the model. Passing a different set here
	is how the audio and the geometry drift apart, so it takes the same one.

	`emit` is injected rather than calling Remotes directly, so this module stays testable.
]]
function Audio.emit(
	position: Vector3,
	soundId: string,
	visibleTo: { [any]: boolean },
	players: { Player },
	emit: Emitter
)
	for _, player in players do
		if visibleTo[player.UserId] then
			emit(player, position, soundId)
		end
	end
end

-- for sounds that should still be heard but can't be allowed to say where.
--
-- you do hear someone behind a wall in real life, so deleting the sound outright is a gameplay loss.
-- playing it at the observer's own position makes it directionless: you know something happened, you
-- don't know where. that's the trade and it's on purpose.
function Audio.emitCoarse(soundId: string, observers: { Player }, emit: Emitter)
	for _, player in observers do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")

		if root and root:IsA("BasePart") then
			emit(player, root.Position, soundId)
		end
	end
end

return Audio
