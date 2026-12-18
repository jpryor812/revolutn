# Characters, review round 1

**Verdict: strong costumes on stiff mannequins. Not accepted yet.** In the studio, standing still, the player and officer
are recognisably the two reference men. In the game they are not: the player is seen from behind as a black blob on a
plain plum coat, hands do not hold the guns, soldiers stretch apart when they are knocked out, and nobody acts. The next
round is about **shape, hands, faces and performance**, not more braid and buttons.

How I looked: the builder's captures, plus my own 70 or so from the running game (real input for sprint, slide, cover,
ladder, reload, aim; real damage for knock-outs). Mine are in
`/private/tmp/claude-501/s/823864030017/scratchpad/shots/review_char1/` (called `R/` below; the builder's folder
`/private/tmp/claude-501/s/823864030017/scratchpad/shots/characters/` is `B/`). Retake any of mine with:

    Godot --path . --resolution 1440x900 -s <R>/rev.gd -- out=<folder> at=30_60_1.5708 shots=shoulder,slide,cover,climb,reload,grip,hands,face,front,rear,talk,walkers,dists,crowd,joints,horse,ko

## Scores

| What | /10 | Evidence |
|---|---|---|
| Likeness, player | 6 | Every item of the outfit is right, but he is a small-headed upright man; the reference is a big-headed, leaning showman (`B/compare_player.jpg`) |
| Likeness, officer | 5.5 | Colours, shako, sash and parrot are right; the barrel chest and the roaring laugh are missing (`B/compare_officer.jpg`) |
| Proportions and appeal | 4.5 | Head (chin to hair) is about 18% of height, reference about 22%; officer chest 0.44 m wide, hardly more than the slim player's 0.39 |
| Face | 5.5 | Good eyes and colouring, but half-shut and sleepy where the reference is wide awake; one fixed expression in every situation |
| Costume and materials | 7.5 | Waistcoat, tie, velvet, sash, belt and medals hold up at 1 m (`R/t8.jpg`) |
| Hair and moustache | 5 | Moustache 8: huge, right, readable even from behind. Hair 2: solid black from behind, brightness 0 of 255 (`R/game_crowd_12.jpg`) |
| Deformation | 5 | Nothing tears, but shoulders are inflated caps and elbows bend like hose (`R/t17.jpg`, `R/t12.jpg`) |
| Motion and poses | 4.5 | Run is decent; slide, cover, ladder and reload are unconvincing (`R/t4.jpg`, `R/game_slide_2.jpg`) |
| Villagers | 4 | Lovely clothes; one skull, one height, one grin, arms hanging, no gesture (`R/t18.jpg`, `B/game_folk.jpg`) |
| Props | 6.5 | Revolver and cart are excellent; the horse's bridle runs through its eye (`R/game_horse_head.jpg`) |
| Readability at distance | 5 | 10 m good; at 25 m faces and hats go black; at 60 m only the white trousers show (`R/z25.jpg`, `R/z60.jpg`) |

## Demands, most noticeable first

### 1. Knocked-out soldiers must stay in one piece
- **Wrong:** with real hits in this copy, moustaches stretch into 2 m black wires, and the plume, brows and parrot hang
  in the air where the man was standing. `R/game_ko_1.jpg`, `R/game_ko_3.jpg`. `combat/alien.gd:812` still plays
  `anim/frontier_fall.gd`, which never poses the new joints (32 and up). The builder's picture missed it because it
  called `rig.knock_out()` by hand. The play lane's knock-out does call the rig's version, but its fallback and this copy do not.
- **Excellent:** one fall, the good one in `anim/knockout.gd`, for soldiers, villagers and the player. The last still
  tips over as a rigid board on `visual.rotation` (`player.gd:_on_died`). Retire `frontier_fall.gd`, or make it pose every joint.
- **Check:** `rev.gd shots=ko` with real damage: no part is more than 0.5 m from its own head or chest in any frame, and a
  test asserts that for all 10 bodies through fall, lie and get up.

### 2. The back view, which is the view the player has all game
- **Wrong:** hair is a pure black cut-out with a ragged paper edge (measured brightness 0); the coat back is one flat
  dark plum shape (3 to 12 of 255 in shade) with hairline seams nobody can see.
  `R/game_ots_aim.jpg`, `R/game_crowd_12.jpg`, `R/game_ots_empty.jpg`.
- **Excellent:** swept chestnut hair in big carved locks with a soft nape and sideburns, as in the reference; visible
  sheen even in shade. Coat back with shaped shoulder-blade seams, a nipped waist, half-belt with two brass buttons,
  deep centre pleat, velvet collar that reads as a different cloth, and a flash of lining when it swings. Colour must
  stay magenta-plum in shade, like the reference, never near black.
- **Check:** in `ots_aim` the hair area averages at least 25 of 255 with at least 5 separate locks visible, and the shaded coat
  back averages at least 30. Someone shown only that picture can say "bowler, curly brown hair, tailcoat with brass buttons".

### 3. Hands that hold things
- **Wrong:** revolver: the grip does not sit in the palm, fingers curl in empty air beside and below it and one points at the
  ground. Rifle: fingers float in front of the wood, the trigger hand is behind the magazine, and the butt sticks out
  behind his back, past the shoulder, through the sleeve. Reload: the left hand is a flat board that never touches anything.
  `R/t17.jpg`, `R/game_grip_hu_aimR.jpg`, `R/game_reload_38_1.jpg`. Ladder hands hang limp and never touch a rung (`R/game_climb_1.jpg`).
- **Excellent:** authored grips per weapon, baked from the model: palm on the wood, three fingers wrapped, index on the
  trigger, thumb over the top; left hand cups the revolver hand or wraps the fore-end; butt planted in the shoulder pocket and
  cheek near the stock. Reload as readable comedy: open, push a banana in, snap shut, with a banana in the fingers.
- **Check:** `shots=hands`: no visible gap over 1 cm between glove and grip, no finger through the gun, butt no more than 2 cm
  past the shoulder. Same for soldiers. Four reload frames tell the story with no sound.

### 4. The player's shape: the reference showman, not a shop dummy
- **Wrong:** head too small, shoulders level, body a straight column, feet parallel, arms hanging. `R/game_where.jpg`, `B/player_hero.png`.
- **Excellent:** head 15 to 20% larger (chin lower into the collar so total height keeps within 5 cm), longer face
  with a narrow chin, thin neck, sloping narrow shoulders, nipped waist, coat flaring from it, long tapering legs, bigger
  gloves and shoes. Idle with weight on one hip, chest lifted, one foot turned out.
- **Check:** chin to hair is 21 to 23% of height without the hat. A black silhouette of his idle beside a black
  silhouette of the reference looks like the same man to someone who has not been told.

### 5. Officer and army: barrel chests and real variety
- **Wrong:** all four army bodies are the same slim tube: chest 0.40 to 0.44 m; legs straight posts. In the
  line-up only the moustache width tells them apart. `B/game_line.jpg`, `B/game_charge.jpg`, `R/t19.jpg`.
- **Excellent:** officer: chest and belly puffed forward, 0.56 to 0.60 m wide (still inside his hit capsule),
  big epaulettes beyond the sleeves, balloon breeches over short wide boots. Troops: one stout, one
  beanpole with a hat that looks too big, one small-chested and round-bellied. Vary hat height, hat tilt and stance too.
- **Check:** in black silhouette at 12 m the officer and three soldier types can each be named. Nothing solid sticks out of the hit capsule (0.39 m radius).

### 6. Faces that are awake and that act
- **Wrong:** lids sit low, so the hero looks drowsy and smug; the same grin is worn while aiming, sprinting, hurt and knocked out.
  Mouths are a hard-edged slot with a pale rim and one strip of teeth. There is a grey gap at the outer corner of
  the eye in profile (`R/game_grip_hu_aimR.jpg`), and hats throw scratchy streaks across foreheads
  (`R/game_front_player.jpg`, `R/game_front_villager_a.jpg`).
- **Excellent:** wide lids with white above the iris, raised inner brows, cheeks pushing up into the smile, soft mouth corners;
  officer laughing with a really open mouth. Add a jaw and two mouth-corner joints (optional extras after joint 31, as done for
  Lids and Brow) or blend shapes, and let the rig choose: pleased, effort, alarm, hurt, dizzy, talking.
  Let faces look at whoever is close, with eyes first and head after.
- **Check:** `shots=front` for the player in six moods: each named correctly by someone without labels. Eyes meet the camera
  at 1.5 m. No streaks or gaps at 1 m in sun and in shade.

### 7. Villagers as appealing as the heroes, and each one a person
- **Wrong:** one skull stretched slightly five ways (all from 1.515 m to about 1.825 m, ears the same width), same eye shape, same
  toothy grin. Lupe and Carmen are the male head with lashes; Carmen's jaw and neck are heavy and her forehead is bald
  under the scarf. Necks meet heads in a hard ring. Remedios stands like the twenty-year-olds. `R/game_front_villager_a.jpg`,
  `R/game_front_villager_d.jpg`, `R/game_face_elder.jpg`.
- **Excellent:** five designed heads: different skull, jaw, nose, eye shape, age and default expression. Lupe quick and
  amused; Tomás broad, weathered, level gaze; Benito lanky, big ears, eager; Carmen round-cheeked, hearty; Remedios
  small, upright, sharp-eyed, deep smile lines. Women with finer jaws, softer noses and fuller lips. Heights from 0.90 to 1.04 of
  standard, real hips and shoulders under the clothes, working hands. The joke is never on them.
- **Check:** the five heads with hats, hair and colour removed are told apart at a glance. Put Lupe, Carmen and Remedios
  beside the player at equal size: a fresh viewer rates them no less appealing.

### 8. An acting vocabulary in the rig
- **Wrong:** everyone waits like a doll with arms at the sides (`R/game_talk.jpg`, `B/game_folk.jpg`). The reference player is a hat
  tip; the reference officer is a swagger and a bugle. Neither exists in the game.
- **Excellent:** small, layered gestures any script can call by name. Player: tip the bowler, twirl the moustache, sweeping
  bow, pocket the money. Officer: hand on hip, bugle call, salute, point. Villagers: wave, talk with the hands, fold arms, shrug, count coins, wipe
  brow. Work: hoe, plant, cut a bunch, carry a crate with both hands, load the cart. Personal idles that never sync up.
- **Check:** one sheet with 16 gestures, each recognisable as a still, and one line of code each. Five villagers
  standing for 20 seconds never share a pose. The hat tip plays when he meets Doña Remedios.

### 9. Shoulders, sleeves and elbows
- **Wrong:** every sleeve begins as an inflated egg stuck on the side of the body, so everyone looks like a soft toy with
  arms sewn on (`R/game_face_villager_b.jpg`, `R/game_face_villager_d.jpg`, `B/villager_c_turn.png`). Aiming turns the elbow into a bent hose
  with a faceted edge (`R/game_grip_38_aimL.jpg`). Sleeves ripple evenly from top to bottom.
- **Excellent:** a sloping shoulder that flows from neck to arm, a sleeve seam set on the shoulder point, a defined elbow,
  three or four deliberate folds at the crook and cuff. Gathered puff only where the dress calls for it (Lupe).
- **Check:** front, side and arms-raised views of all ten bodies: the line from neck to elbow has no step or bulge. At a 100 degree bend the
  elbow keeps at least 85% of its thickness.

### 10. Coat tails that are cloth
- **Wrong:** crouching and in cover the tail becomes a stiff plank pointing backwards above the ground (`R/game_cover_low.jpg`); sliding,
  it is a flat sail (`R/game_slide_2.jpg`, `R/game_slide_3.jpg`); sprinting, it swings as one bell (`R/t7.jpg`).
- **Excellent:** two tails with at least two joints each, a delayed swing and follow-through, settling on the ground in a
  crouch, streaming and fluttering in a sprint and a slide, parting over the raised knee. Same for officer tails, skirts and sash ends.
- **Check:** crouch side view: the tail hangs or pools, never above horizontal. Twelve sprint frames show left and right tails
  out of step and a curve along their length. No leg through cloth in slide, crouch, climb. Under 0.05 ms per body.

### 11. Slide, cover, ladder and ledge as staged actions
- **Wrong:** the slide is a man sitting on the lawn, upright and calm. In cover he squats side-on to the wall with the barrel against
  his own nose. On the ladder feet and hands miss the rungs and he floats in front of it. On the ledge the hands never touch the edge.
  `R/game_slide_1.jpg`, `R/game_cover_low_ots.jpg`, `R/t4.jpg`.
- **Excellent:** slide: low and long, leaning back, one hand on the hat, lead foot ploughing. Cover: back or shoulder pressed
  to the wall, gun up beside the cheek, eyes to the corner. Ladder: hands and feet land on rungs (give the rig rung height and spacing).
  Ledge: both palms plant, then push. Timing, speed and capsule unchanged.
- **Check:** each action from the game camera reads as a still. Palm and sole within 4 cm of a rung in ten random
  climb frames. Movement tests still pass.

### 12. Knock-outs worth laughing at
- **Wrong:** the plain fall is competent, but hats are glued on, faces keep grinning and everyone lies the same way (`B/player_kofront.png`, `B/player_dizzy.png`).
- **Excellent:** the shako or bowler pops off, spins and lands; the moustache droops then springs back; tongue out or
  crossed-eyed; heels kick up. Three falls (sit down, spin, flat back) chosen by hit direction. Getting up, he
  finds the hat, knocks the dust off and puts it on. The parrot flaps up and lands again on the officer.
- **Check:** six soldiers hit at once give at least three visibly different falls; every hat ends on its owner's head; no hat is left behind after ten rounds.

### 13. Soldiers readable at 25 to 60 m
- **Wrong:** at 25 m hats and faces merge into black; at 60 m the blue body vanishes against trees and only white trousers
  remain. Plumes are dark green and brown on dark trees. The officer cannot be picked out. `R/z25.jpg`, `R/z60.jpg`, `B/game_squad60.jpg`.
- **Excellent:** brighter cobalt with a little self-fill, gold crown band and epaulettes thicker in the far version, plumes larger and only in
  bright red, yellow, white or green, red lapels that survive simplification, and a tall fan plume for the officer alone.
- **Check:** at 60 m through rifle sights, in front of trees, count six soldiers and point to the officer within two seconds. In
  grey-scale, hat and torso differ from the trees by at least 25 of 255.

### 14. The horse
- **Wrong:** a bridle strap stabs through the eye and ends in mid-air; reins and traces stop short of the bit and the cart; the straw hat
  has a split; the mane is a row of sausages; legs show ball joints; the neck is a tall pipe. `R/game_horse_head.jpg`, `R/game_horse_3.jpg`.
- **Excellent:** a charming, sturdy cob as characterful as the parrot: shaped cheek and muzzle, curved neck, ears through the hat,
  layered mane that bounces, connected harness from bit to seat, smooth skin over knees and shoulders, ears and blink.
- **Check:** at 1.5 m no strap touches the eye or ends in the air. Walk and trot filmed from the side: no visible joint balls,
  feet stay put on the ground, reins reach the driver's seat.

## Already good: do not lose
- The moustaches: size, curl, strand carving, spring. The curls are visible from behind: a brilliant signature.
- Waistcoat brocade, paisley tie, carnation, bowler ribbon, velvet lapels, spats.
- Officer's sash weave, rope and tassels, belt, medals, sunburst, epaulettes, parrot and the per-soldier plume colours.
- Skin colours that are warm and varied; blush; eyes with real depth. Villagers' embroidery, braid, rebozo and Remedios' pearl earrings.
- The Banana Revolver with bananas in the cylinder, brass muzzle bells, the rifle's banana magazine, the cart and its lettering.
- Feet planted on uneven ground, the running gait, moustache lag, knock-out stars, spiral eyes and the sit-up and head-hold.
- Cost: 12 more soldiers added about 0.3 million triangles and no measurable frame time; rigs cost about 0.04 ms each. Combat and movement
  tests pass. There is clear room to spend on heads, hands and cloth.

## Limits of this review
- The village look is not merged here, so lighting and backdrops are the old ranch. Judge colours again after the merge.
- Frame rate was about 53 with other copies of Godot running, with or without soldiers, so it proves only that soldiers are cheap.
  Measure 60 fps again on a quiet machine, with a squad, villagers and cart on screen.
- Motion was judged from still frames. My horse shots posed the cart in place, so its contact with the ground was not judged.
- I read the play lane's knock-out code but did not run a merged build. It still loads the old bodies, so the merge must keep this lane's paths.
