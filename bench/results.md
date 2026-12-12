# Benchmarks

Ran on one machine, one place, two bots on a fixed circle, one observer. **These are a lower bound on
what this costs in a real game**, because a real game has more candidates, real movement, and physics.

Fill this in by running `demo/demo.server.luau` and reading the Output. The demo prints the running
raycast count, so the per-tick figure is the difference between two lines.

## Setup

```
machine        <fill in: CPU, RAM>
place          empty Baseplate, StreamingEnabled <on/off>
observer       one player, camera free
candidates     two bots, one body part each
wall           one part, 1 x 18 x 60 studs
tick           0.1 s
range          120 studs
fov            70 degrees
hysteresis     0.15
```

## Per-tick cost

| Metric | Value | Notes |
|---|---|---|
| Raycasts per tick, 2 candidates | | at most 2, one per candidate that passes range and frustum |
| Raycasts per tick, 8 candidates | | only if you add more bots |
| Frame time added, p50 | | measure with the microprofiler, not by eye |
| Frame time added, p99 | | the one that matters |
| Proxies alive, typical | | should be 0-2 with two bots |
| Proxies alive, worst case | | both visible at once |

## Pop-in

The interesting number. Put the observer still, let a bot circle the wall, and watch for the model
appearing at the edge of cover rather than at the moment it becomes visible.

| Metric | Value | Notes |
|---|---|---|
| Frames between "model appears" and "bot emerges from cover" | | higher is better; 6+ reads as natural |
| Visible pop at the wall edge | yes / no | if yes, increase the pre-send or the hysteresis |
| Visible strobe at range boundary | yes / no | if yes, hysteresis is too low for this range |

## What broke

Fill this in honestly. It is the most valuable section in the repo.

```
Touched / hit detection     characters are not in Workspace, so nothing collides
Player.Character            still set, but the model is not where the client can see it
Camera / character control  the observer's own character still works normally
Tool / weapon hit tests     <fill in>
```

## How to reproduce

```
rojo serve default.project.json
Studio -> Plugins -> Rojo -> Connect   (into a new Baseplate)
Play, then watch Output
```

The demo prints one line per tick:

```
[ 12.34] visible: open           entered: open     left: -         raycasts: 41 (2 this tick)
[ 13.02] visible: -              entered: -        left: open      raycasts: 62 (2 this tick)
```

`entered` is a clone. `left` is a delete. If `left` ever names something that is still on screen, the
culler and the proxy table have drifted apart.
