# Clamber: API for maps and mods

Clamber (Climbing, Ladders & Mantling) is a global mod: ladders, climbable walls (vines, nets, trellises, rock faces) and mantling onto ledges, on
any map. A map only **marks** what can be climbed, with tags and locations; the mod does the rest.

**Multiplayer.** Everything works for every player in a session. The host runs the climbing for all players
(grabbing, moving, getting off, mantling); every player's machine animates every climber (hands and feet on the rungs,
the body on the wall). Nothing in a map has to do anything for multiplayer. Settings for other mods are registry keys
on the host (below).

## Ladders

A ladder is a straight climb axis with rungs every **0.3 m**. It can stand upright or lean up to **45 degrees** from
vertical (a ship's ladder at 60-75 degrees from the floor, a ladder leaning on a wall); anything shallower is a slope
you walk up. There are three ways to make one.

### 1. The spawn menu

**Climbing > Ladder 3 m / 6 m / 9 m / 12 m**: wooden ladders. Lean one against a wall or stand it anywhere; it is
pinned where it lands, its rungs facing you. The host can switch them off in the mod's options (Ladders in the spawn
menu: Off): a ladder placed then is taken away at once (`savegame.mod.noladders`; the prefabs carry the tag
`clamberspawn`, a map's own ladders are never touched).

### 2. A location in your map (exact)

```xml
<location tags="ladder=4" pos="12.0 0.0 -3.5" rot="0 90 0"/>
<location tags="ladder=6,15" pos="0.0 0.0 0.0" rot="0 180 0"/>
```

- `ladder=<length>[,<lean>]`: length in metres along the ladder; lean in degrees from vertical (default 0), the top
  away from the climber.
- `pos` = the foot of the rung line (the rungs are counted from it, every 0.3 m).
- `rot`: a turn about the vertical axis only. The location's local **-z is the way the climber faces** (toward the
  rungs).
- Your ladder's model is separate: place your own `<vox>` (or none: an invisible ladder on a wall). If the model is its
  own thin shape on the rung line, Climbing makes it passable (collision layer 4, so the climber doesn't snag on the
  rungs). A ladder that is part of a big shape keeps its collision.

### 3. A tag on any body or shape (quick)

```xml
<body tags="ladder"><vox file="MOD/vox/my_ladder.vox"/></body>
```

- The shape's own box gives the ladder: its **longest** axis is the climb axis, its **thinnest** the depth.
- The climber stands on the side the ladder leans away from, or on either open side of an upright one.
- Tagged ladders are found while the game runs too (spawned ones within 0.25 s; moved or broken ones are rebuilt every
  2 s). A dynamic tagged body is pinned static.

### Getting on and off (the same for all three)

- Walk into the ladder with forward, or press interact at it. At its top, interact climbs down onto it.
- Forward / back climb. Left / right step off sideways. Jump jumps off backwards. Crouch lets go.
- At the top the climber goes over onto the floor beyond the top (or behind it, for a ladder against a ledge). With no
  floor there, they hold at the top.
- The hint bar at the bottom of the screen shows each player's own bound keys (or gamepad icons).

## Climbable surfaces

Anything a player can move over freely in every direction, sticking where they grab it:

```xml
<body tags="climbable"><vox file="MOD/vox/vines.vox"/></body>        <!-- default speed 1.6 m/s -->
<body tags="climbable=1.0"><vox file="MOD/vox/rock.vox"/></body>     <!-- slower: 1.0 m/s -->
<location tags="climbable=2,4.5" pos="54 -2 -1" rot="0 0 0"/>        <!-- an invisible patch on a wall -->
```

- `climbable` on a body or shape: every face of it within 45 degrees of vertical. An optional value is the speed in m/s.
- `climbable=<w>,<h>` on a location: an invisible patch on whatever surface is there, `w` m wide and `h` m high.
  `pos` = the patch's bottom centre on the surface; its local -z points into the surface. Good for a rope ladder or a
  boarding net drawn into a wall, or a cliff.
- Players grab with forward (or interact) facing it, climb with the movement keys, go over the top at its upper edge,
  jump off or let go with crouch. A swimmer can grab a patch that reaches into the water (a net down a ship's side).

## Mantling

No setup: walking or jumping into a ledge pulls the player up onto it, if the ledge is 0.35-1.4 m above their feet
(0.55 m from standing on the ground), within reach of the last floor they stood on (1.95 m), straight ahead (moving
within 45 degrees of the way they face), and there is room on top. Crouch: no mantle. Thin rails are vaulted over.

The 1.4 m is the default of the mod's option "Mantle height" (Mod Manager > Options; in multiplayer the host's
counts): 0.6 m (knee) to 1.8 m (head). The 1.95 m rises or falls with it by as much.

## Spiderman mode

An option (off by default; in multiplayer the host's counts): every static wall is a climbable surface, not only what is
tagged. Such a wall is grabbed only in the air (a jump, a fall, swimming) or with interact, and only if it reaches past
the hands (lower ones are mantled). Dynamic bodies (loose objects, vehicles, doors) are never climbed. A game mode or
map whose routes must not be bypassed sets `climbing.noanywall`.

## Prone

Double-tap crouch to lie down on your belly and crawl (forward, back, sideways). You fit under anything half a metre
high. Crouch once to get up into a crouch, twice to stand up; under something too low to get up, you stay down. Floors
up to 30 degrees are crawled on (the body lies along them); a steeper one gets you up. Your own view is first person,
low. The host can switch prone off in the mod's options.

While prone the player's capsule collides only with collision layer **8** (an invisible plate under them that Climbing
moves): Climbing moves them itself and keeps the prone body out of walls and low gaps. A mod that sets players'
`CollisionMask` should leave a prone player's alone (`climbing.prone.<player>`).

## Settings for other mods (registry, host)

Set these from a **server** script. Keys the clients read must be set with `sync = true` (the third argument of
`SetBool` / `SetInt` / `SetFloat` / `SetString`).

| key | type | what it does |
|---|---|---|
| `climbing.off` | bool | the whole mod stands down; climbers let go. For a game mode with its own movement. |
| `climbing.nomantle` | bool | no free mantling; ladders and surfaces still pull players over their tops. |
| `climbing.noanywall` | bool | Spiderman mode off whatever the host's option says (only tagged surfaces climbed). |
| `climbing.noprone` | bool | no prone (double-tap crouch); prone players get up. `climbing.block.<player>` ends it for one player. |
| `climbing.block.<player>` | bool | that player can't climb or mantle now (knocked down, carried, trapped...). |
| `climbing.reach.<player>` | float, m | that player's mantle reach in place of 1.4 m, without the 1.95 m cap. For a taller player-controlled body with a human collision capsule. Unset or 0: the default. |
| `climbing.raymask` | int | collision layers all of Climbing's rays skip, on top of layer 4 (e.g. 160 = layers 128 + 32: a mod's own hit boxes and model parts). Read on every machine: set it with sync. |
| `climbing.noanim.<player>` | bool | leave that player's character alone: no animation clip, no hands and feet on the rungs, no turning the body to the wall. For a mod that hides the character and draws its own (it can animate it from the climb state below). Read on every machine: set it with sync. |
| `climbing.nosound.<player>` | bool | no rung, grip, grab or landing sounds for that player (the mod plays its own). Read on every machine: set it with sync. |

Published by Climbing:

| key | type | what it is |
|---|---|---|
| `climbing.on.<player>` | bool, synced | true while that player is on a ladder or surface, or mantling |
| `climbing.present` | bool, synced | true while Climbing runs (re-set every second, also while `climbing.off` is set): a mode with its own mantle can stand down while it is there |
| `climbing.prone.<player>` | bool, synced | true while that player is prone. Clamber then lays the held tool at the right hand, along the body: a mod that animates its own tool (tool transform, hand poses) should not do so for that player meanwhile, or the two fight over it |
| `climbing.mantleheight` | float, synced | the host's Mantle height option in metres: 0.6 to 1.8, 1.4 when not set. Written when it changes and again every second (with `climbing.present`). A mod with a taller player can scale its `climbing.reach.<player>` with it. Missing: an older Climbing (take 1.4). |
| `climbing.kind.<player>` | string, synced | what the player is doing: `"ladder"`, `"surface"`, `"mantle"` (pulling up onto a ledge), `"top"` (going over the top of a ladder or surface) or `""` (not climbing). Written for every player, so a missing key means an older Climbing without these keys. |
| `climbing.dirx.<player>`, `.diry.`, `.dirz.` | floats, synced | the way the climber faces, a unit vector. Ladder: into the rungs, tilted with the ladder's lean. Surface: into the surface (its normal reversed; it follows the surface as the climber moves). Mantle and top: over the edge (level). Kept when the player lets go. |
| `climbing.edge.<player>` | float, synced | mantle and top: the edge's height (world y) |
| `climbing.dur.<player>` | float, synced | mantle and top: how long the pull-up takes, in seconds (from when `climbing.kind` changes to it) |

### Ladders for path-finders

For a mod whose own characters (NPCs, creatures) should use ladders: Climbing writes every ladder it has found into
the **host's** registry (not synced; read it from a server script), again whenever the list changes (a ladder spawned,
moved, broken; checked within 0.25 s to 2 s).

| key | type | what it is |
|---|---|---|
| `climbing.ladders.n` | int | how many ladders |
| `climbing.ladders.seq` | int | goes up by one each time the list is rewritten: read the list again when it changes |
| `climbing.ladder.<i>` (1..n) | string | 14 numbers, comma separated: `fx,fy,fz, tx,ty,tz, ox,oy,oz, len, dx,dy,dz, exit` |

- `f`: where a climber's feet are at the bottom of the climb (0.42 m out from the rung line, at the height of the
  ladder's foot - usually the floor; a ladder that starts above the floor starts there).
- `t`: where the feet are at the highest point of the climb, `len` metres up the ladder from `f` (straight line).
- `o`: the spot to stand on after going over the top, and `exit` = 1. With `exit` = 0 there is no floor at the top (a
  ladder to nowhere; `o` is 0,0,0, and `t` is where a climber holds on with the hands at the top).
- `d`: the way a climber faces (level unit vector, into the rungs).
- As a path link: the floor at `f` <-> the floor at `o`, along f -> t -> o; players climb up at 2.4 m/s and down at 2.8 m/s. Rungs are
  every 0.3 m along the ladder from its foot.
- Climbing moves only players. A mod moves and poses its own characters on the ladder.
- A tagged upright ladder that can be climbed from both sides is two entries (one per side).
- Missing keys (`climbing.ladders.seq` 0): an older Climbing, or it isn't running (`climbing.present`).

```lua
local seen = -1
function server.tick(dt)
	local seq = GetInt("climbing.ladders.seq")
	if seq ~= seen then
		seen = seq
		links = {}
		for i = 1, GetInt("climbing.ladders.n") do
			local v = {}
			for x in string.gmatch(GetString("climbing.ladder." .. i), "[^,]+") do v[#v + 1] = tonumber(x) end
			if #v == 14 and v[14] == 1 then
				links[#links + 1] = {foot = Vec(v[1], v[2], v[3]), top = Vec(v[4], v[5], v[6]), off = Vec(v[7], v[8], v[9]),
					len = v[10], face = Vec(v[11], v[12], v[13])}
			end
		end
	end
end
```

The climb-state keys are written only when they change. The facing, edge and duration are written before the kind, so
a script that sees a new kind reads that move's values.

```lua
-- a game mode with its own movement
function server.init()
	SetBool("climbing.off", true, true)
end

-- or: use Climbing when it is there, your own mantle when it isn't (another mod's init may run after yours: poll)
function server.tick(dt)
	ownMantle = not GetBool("climbing.present")
end

-- a downed player can't climb
SetBool("climbing.block." .. p, true)

-- a hidden character with your own model: Climbing moves the player, you animate the model (server: set, synced)
SetBool("climbing.noanim." .. p, true, true)
SetBool("climbing.nosound." .. p, true, true)
-- (any machine, every frame)
local kind = GetString("climbing.kind." .. p)
if kind ~= "" then
	local face = Vec(GetFloat("climbing.dirx." .. p), GetFloat("climbing.diry." .. p), GetFloat("climbing.dirz." .. p))
	if kind == "mantle" or kind == "top" then
		local edgeY, dur = GetFloat("climbing.edge." .. p), GetFloat("climbing.dur." .. p)
	end
end
```

## Things to know

- Climbing takes collision layer **4** out of every player's collision mask (so ladder models don't snag the climber).
  A mod that sets players' `CollisionMask` should leave layer 4 out too, or the two keep overwriting each other.
- Rung spacing is 0.3 m from the ladder's foot. A model with other spacing gets the hands between its rungs.
- Climbing down a vine wall from its top (grabbing a surface from above) isn't supported; ladders work from the top.
