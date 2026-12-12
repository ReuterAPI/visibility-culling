# What leaks a position

Every channel below tells a client something it was not shown. Culling the models closes the first
one and does nothing for the rest, which is why "we added a raycast" is not a fix.

Status is what **this prototype** does, not what is possible. Open means open here.

| # | Channel | What it reveals | Status | What closes it |
|---|---|---|---|---|
| 1 | Character in Workspace | exact position, velocity, health, name, tools | **closed** | the character never leaves ServerStorage; the client gets an anonymous part-only clone. this one I'm confident about - it's the whole trick |
| 2 | Last-known position | where someone was when they vanished, and the direction they were moving | **closed** | the proxy is deleted, not hidden or faded. No corpse, no ghost, no parked model |
| 3 | Pop-in timing | someone crossing your line of sight, triangulable against known geometry | **partly, and I don't trust the number** | pre-send into cover plus 15% hysteresis. two bots on a fixed path is not a test of this - real players move in ways that pop more |
| 4 | Audio | position to within a few studs, from footsteps or shots, with zero geometry | **partly, probably the hardest one here** | culling the emitter works, but then players complain they can't hear anything. `emitCoarse` gives directionless sound instead of silence and I genuinely don't know which is the right trade. the real fix is audio occlusion, which is a DSP problem |
| 5 | Damage indicators | the direction, often the distance, of whoever hit you | **open** | direction only, quantised. Not implemented here |
| 6 | Minimap / radar | usually a wider set than the world, and the most common way around culling | **open, and it's the one I'd fix first in a real game** | the radar must read the same visibility set. nobody does this and it makes every other row here moot |
| 7 | Proxy metadata | name, team, health, attributes, tags - an ESP that needs no position | **closed** | the proxy is unnamed, attribute-free, tag-free, and holds no Player reference |
| 8 | Physics | if the real parts collide in Workspace, the client has them | **closed** | the proxy is anchored, non-collidable, non-queryable, non-touchable. Real physics is server-only |
| 9 | Update cadence | a steady tick is a clock; gaps in the stream are readable | **open** | jitter the interval. Not implemented here |
| 10 | Streaming radius vs line of sight | a ring of "known but not visible" is the ESP you were trying to remove | **closed** | characters are never streamed. They are placed and removed by the culler only |

## The ring problem

The failure mode to understand before trusting any of this: if you move a character out of sight
instead of deleting it, and the client can still find it, you have built an ESP that is *easier* to
use than the one you started with, because it now has a reliable "not visible" signal attached.

Deleting is the fix. A model that does not exist cannot be read, and its absence is not a fact about
anyone's position - every hidden player is equally absent.

## Why hysteresis is not a fix

Hysteresis keeps a target visible for 15% more range and a 15% wider cone. It stops the strobe at the
boundary, and it also means a target just past the boundary is still visible. That is a real leak, and
it is a deliberate trade: without it, culling is so jittery that players describe the game as broken.

The window is a parameter. Smaller is more private and worse to play. There is no setting where both
are solved.

## What a legitimate client still knows

Worth stating so nobody over-claims:

- that some players exist, from the scoreboard and the player list
- roughly where a fight is happening, from coarse audio and any shared visuals like tracers or puffs
- where they are themselves, and what they can see

None of that is a position. All of it narrows a search. Culling converts a perfect box into a
probable area, and that is the entire claim this prototype makes.

