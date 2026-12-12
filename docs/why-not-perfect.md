# Why this is not a patch

Read this before deciding the prototype works, because it doesn't do what the title might suggest and
never claimed to.

## The claim

Roblox replicates **per instance, not per observer**. An instance in Workspace is sent to every client
in streaming range, and there is no supported way to say "send this to him and not to her". So the
client holds the position of every nearby character, and an ESP reads what the client holds.

That can't be fixed from inside a game. The only way round it is to never put the real character
where the client can reach it. That's what this does, and the rest of this file is what it costs.

## What it actually achieves

```
before    perfect boxes through walls at any distance, plus health, name and team
after     "someone is probably near, in roughly this direction" and sometimes wrong
```

"Sometimes wrong" is the whole point. A cheat that's always right wins. One that's wrong a third of
the time stops being worth paying for. This doesn't remove the cheat, it removes the guarantee.

## The four things that still beat it

**Audio.** A footstep at a real position is a perfect ESP with no geometry. This prototype culls it,
but the honest alternative - `emitCoarse` - still tells everyone that something happened. Players
legitimately have ears, so the ceiling here is "you know a fight is happening, not exactly where".

**Pop-in timing.** Every reveal is an event. A client that timestamps reveals and knows the map can
infer who is where from the moment a model appears. Pre-sending into cover shrinks this to a couple of
frames. It does not reach zero.

**Anything the game shows for its own reasons.** Damage direction, tracers, ability VFX, a kill feed,
a minimap. Each is a leak, and each has to be culled separately. This prototype culls the world and
the audio and leaves those open, deliberately, because they are game design decisions rather than
network ones.

**A client that simply waits.** A patient cheater with a wrong-but-better-than-nothing ESP still has
an advantage over a player with no ESP. Culling narrows the gap. It does not close it.

## What production would need that this does not have

- **Lag compensation.** If the server decides visibility, it decides it a network round trip before
  the client acts. In a shooter that shows up as "I shot someone who was not there yet". A real version
  needs rewind or a shared clock, which is a shooter problem and out of scope here.
- **A budget.** One raycast per observer per candidate per tick is O(n²). At 8 players it is cheap. At
  40 it is not, and the answer is a spatial grid and a coarse first pass, not more rays.
- **Audio occlusion instead of culling.** Proper solution: keep the sound, attenuate and muffle it
  through geometry, so it is informative the way real sound is and not a beacon. That is a DSP problem.
- **Radar and minimap parity.** The most common way a culled game leaks is that the radar was never
  updated to match.
- **Server-side jitter.** A fixed tick is a clock. The interval should be irregular.

## What it is honest about

```
it is a prototype. It has two bots on a fixed path and one observer
it does not handle a real player's movement, which pops more than a bot's
the numbers in bench/results.md are one machine, one place, two bots
```

That last one matters. Any number measured on a demo is a lower bound on what it costs in a real game,
because a real game has more candidates, more movement and more physics.

## Why publish it anyway

Because the alternative in this space is nothing. Almost nobody has written down what per-observer
culling costs on Roblox or which channels beat it. A prototype with a leak table beats another claim
that something got patched, which is what everything else out there is.

