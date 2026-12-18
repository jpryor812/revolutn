# Moving and acting the cast

Everything below is on the rig, `scripts/anim/frontier_rig.gd`. It works the same for the player, the soldiers
and the villagers. Run the photographs again with `tools_dev/characters/studio.gd`, the checks with
`tests/test_cast.gd`.

## Setting one up

    var body: Skeleton3D = load("res://assets/models/characters/villager_a.scn").instantiate()
    add_child(body)
    body.scale = Vector3.ONE * float(body.get_meta("stature", 1.0))   # Lupe .95, Tomás 1.0, Benito 1.04, Carmen .93, Remedios .90
    var rig := preload("res://scripts/anim/frontier_rig.gd").new()
    add_child(rig)
    rig.setup(body)               # rig.setup(body, true) for a soldier
    rig.update(state, delta)      # every frame, also while knocked out; {} = standing still

Bodies: `cast/player`, `cast/officer`, `cast/soldier_a` (stout), `cast/soldier_b` (beanpole), `cast/soldier_c`
(round belly), `villager_a` Lupe, `villager_b` Tomás, `villager_c` Benito, `villager_d` Carmen, `elder` Doña Remedios.

State keys, all optional. The player's own call in `scripts/player.gd` is the fullest example.

| Key | Value |
|---|---|
| `velocity` | world velocity, m/s; sets walk, jog or run |
| `plant` | true on firm ground: feet are then fitted to the floor (costs ray casts, physics frames only) |
| `sprint`, `air`, `slide` | sprint true/false, the others 0..1 |
| `yaw_rate`, `land` | turning speed in rad/s; how hard he just landed, 0..1 |
| `crouch` | 0..1 |
| `cover`, `wall` | 0..1; 1 = the wall is on his left, -1 = on his right, 0 = his back is to it |
| `aiming`, `aim_point`, `ready` | 0..1; the world point aimed at; gun held low but ready, 0..1 |
| `recoil`, `draw` | 0..1 |
| `reload` | 0..1 through the reload, -1 when not reloading |
| `climb`, `ladder` | true/false; {feet, gap, first, step, count}: his feet above the ladder's foot, distance out from it, height of the first rung, spacing, number of rungs (metres) |
| `mantle`, `mantle_phase`, `ledge` | 0..1; progress 0..1; world point the palms push on |
| `flinch`, `reaction`, `flash` | being hit: backward jolt, sideways lean, red flash |

Ladders other than the watchtower's can carry the metas `rung_first`, `rung_step` and `rungs`.

## Gestures

    rig.play_gesture("hat_tip")             # once
    rig.play_gesture("carry_crate", true)   # keeps going until stop_gesture()
    rig.stop_gesture()
    rig.gesture_done.connect(func(which): ...)

`play_gesture` returns false for a name it does not know, or while he is knocked out. Any body can do any of them.
Aiming, reloading, running, jumping and being hit end a gesture by themselves. The tool or crate in the last column
appears in the hands and goes away again; a gun held at the time is put out of sight when both hands are needed.

| Name | Looks like | Seconds | Brings |
|---|---|---|---|
| `hat_tip` | lifts the hat and nods | 2.1 | |
| `twirl` | twirls the moustache | 2.7 | |
| `bow` | sweeping bow, hat in hand | 3.3 | |
| `pocket` | slips money into his pocket | 3.0 | |
| `hip` | hand on the hip | loops | |
| `bugle` | blows the bugle (officer; others blow into the fist) | 4.0 | his own bugle |
| `salute` | salutes | 1.9 | |
| `point` | points straight ahead; turn the body to aim it | 1.9 | |
| `wave` | waves a raised hand | 2.4 | |
| `talk` | talks with both hands | loops | |
| `fold_arms` | folded arms | loops | |
| `shrug` | shrugs, palms up | 1.8 | |
| `count_coins` | counts coins from palm to palm | loops | |
| `wipe_brow` | wipes the brow with a forearm | 2.4 | |
| `cheer` | both fists in the air, hopping | 2.4 | |
| `laugh` | belly laugh, hands on the belly | 3.0 | |
| `bell` | pulls a bell rope | 2.0 | |
| `hoe` | hoeing, one stroke per loop | 1.5 a stroke | hoe |
| `plant` | kneels, sets a sapling, pats the soil | 2.6 a plant | sapling |
| `pick` | reaches up and cuts a bunch down | 2.6 a bunch | banana bunch |
| `carry_crate` | crate in both hands; works while walking | loops | crate |
| `load_cart` | lifts a crate and sets it on the cart bed | 2.8 a crate | crate |
| `drive` | sits holding the reins (put the hips on the seat) | loops | |
| `sit` | sits, hands on the knees | loops | |

Exact lengths are in `scripts/anim/gestures.gd`, `DATA[name].len`. To add one, add a row of keys there.

Left alone, everybody stands in his own way and does small things now and then (`PEOPLE` in the same file).
Set `rig.idles = false` to keep a body still. People look at whoever comes within 4.6 m. The player tips his hat to
Doña Remedios by himself when he walks up to her, at most every 45 seconds.

## Faces and looking

    rig.set_mood("laugh", 2.0)              # seconds; leave out to keep it, set_mood("") to let go
    rig.look_at_point(world_point, 1.5)     # eyes first, then the head

Moods: `calm`, `pleased`, `laugh`, `effort`, `alarm`, `hurt`, `dizzy`, `talking`, `stern`. Left alone the rig picks by what
is happening: effort when aiming or sprinting, alarm on a hard landing, hurt when hit, dizzy when down.
Use `talking` while a line of dialogue is on screen: the jaw moves.

## Knock-outs

    rig.knock_out(push, velocity, ground_normal, on_dirt, side)   # push = direction he is knocked, world
    rig.get_up()                 # sits up, finds the hat, dusts it off, puts it on: 2.3 s
    rig.recovered                # signal: standing again
    rig.is_down()                # true from the hit until he stands
    rig.stand_up()               # at once, no acting (respawn somewhere else)

Keep calling `rig.update({}, delta)` all the while. The fall (heels over head, spin, hard sit, flat on the face) follows
from where the blow came. Anyone in a skirt sinks to her knees instead.
`frontier_fall.gd` is only the raw fall this is built on; call `knock_out`, not that.

## Horse

`scripts/anim/horse_rig.gd`: `setup(horse)`, then `update(speed, delta)` each frame. It walks, trots, blinks, flicks its ears and
swings its mane. The reins end at the rail in front of the cart's bench when the horse stands on the cart's `horse` mark.
