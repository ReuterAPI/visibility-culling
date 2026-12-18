# visibility-culling

Prototype. Doesn't patch ESP and never will - see the leak table below for what it does and doesn't
close.

On Roblox an instance in `Workspace` goes to every client in streaming range. There's no way to send
one character to one player and not another. So the client has everyone's position and an ESP reads
what the client has.

The only thing that works anyway is to never let the real character reach the client. That's what
this does. The client gets an anonymous clone made of parts and nothing else, created when it's
visible and **deleted** when it isn't. Audio gets culled by the same set. And there's a honeypot, for
the part culling can't help with.

## Ten channels, four closed

| channel | closed? |
|---|---|
| character in Workspace | yes - it never leaves ServerStorage |
| last-known position | yes - deleted, not hidden |
| pop-in timing | partly - pre-send into cover, 15% hysteresis |
| audio | partly - culled, with a directionless fallback |
| damage indicators | no |
| minimap / radar | no |
| proxy metadata | yes - no name, attributes, tags or Player ref |
| physics | yes - anchored, no collide, no query, no touch |
| update cadence | no |
| streaming radius vs LOS | yes - characters never stream |

Full table with what closes each: [`docs/what-leaks.md`](docs/what-leaks.md).

## Why the ring problem kills naive versions

If you move a character out of sight instead of deleting it, and the client can still find it, you
built an ESP that's *easier* to use than the one you started with. Now it has a reliable "not visible"
flag attached.

Deleting fixes it. A model that doesn't exist can't be read, and its absence isn't a fact about
anyone.

## What it costs and what it still leaks

[`docs/why-not-perfect.md`](docs/why-not-perfect.md). Short version: no lag compensation, so this
isn't ready for anything where aim timing matters. Four channels open. Audio only partly solved.

The numbers aren't filled in yet. [`bench/results.md`](bench/results.md) has the method and an empty
table - they need a Play session and the microprofiler, not my estimate.

## Files

```
src/Visibility.luau    range, frustum, line of sight, hysteresis. pure - no game, no workspace
src/Proxy.luau         the clone
src/Audio.luau         sound, culled
src/Honeypot.luau      the trap
demo/                  builds its own wall and two bots, prints the visible set every tick
```

The raycast is a parameter, not a call. That's why 36 tests run with fake geometry and no engine -
the part where this kind of system actually breaks is the decision logic, not the engine calls.

## Run it

```
lune run tests/run.luau        36 passed
rojo serve default.project.json
```

Then Connect in Studio into a new Baseplate and press Play. Output:

```
[ 12.34] visible: open     entered: open    left: -       raycasts: 41 (2 this tick)
[ 13.02] visible: -        entered: -       left: open    raycasts: 62 (2 this tick)
```

`entered` cloned. `left` deleted. If `left` ever names something still on screen, the culler and the
proxy table have drifted.

## The honeypot

Culling makes ESP unreliable. It doesn't make it detectable. A honeypot is the other direction: an
entity deliberately sent to every client and deliberately invisible to every player. A real client
has it in memory and never looks at it. A client that aims at it is reading geometry nobody showed a
human.

`Honeypot.aimsAt` is pure geometry and tested, because a false positive there gets an innocent player
banned. One hit is a player sweeping a corner - `Honeypot.record` needs several inside a window
before it means anything.

## Needs

```
aftman install      rojo 7.7.1, lune 0.11.2, selene 0.33.0, stylua 2.6.0
```

MIT. Take the leak table further, that's the point.

