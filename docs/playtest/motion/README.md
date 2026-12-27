# Banana Company · Movement and character review

[Watch the 14.6 second preview](banana-company.mp4) · Godot 4.7.2 · 1280 × 800 · silent

The preview uses the real game scene, with a staged camera, inventory and dispatch times. The camera follows the vehicle in close-ups. The angles in regular play depend on where you stand. The preview was captured at a fixed step. The performance measurements below come from separate live runs.

## What to look for

| Where | What changes in motion |
|---|---|
| [Beach](motion_angler.jpg) | Emilio lifts his pole, follows a visitor with his gaze and waves with his free hand. The float stays at sea. |
| [Launches](motion_overboard.jpg) | Soldiers brace on the deck, dive clear when hit and swim away with alternating strokes. The loot remains aboard. |
| [Train](motion_train.jpg) | Don Chencho works the levers. He glances down the consist when backing up. |
| [Truck](motion_truck.jpg) | Tomás holds the wheel as the truck steers. The front wheels turn into curves. |
| [Large cart](motion_large.jpg) | Lupe holds both sets of reins. Watch the leather move with each donkey. |
| [Receiving](motion_handoff.jpg) | The dockhand carries fruit to an open shelf bay and turns to set it down. |
| [Research](motion_lab.jpg) | The botanist draws up a sample, raises it for inspection and returns to the bench. |
| [Harvest](motion_picking.jpg) and [carry](motion_harvest.jpg) | The farmer reaches up, lowers the bunch and carries a packed crate out of the grove. |

## Rules and tradeoffs

The manifest controls cargo, inventory and arrival times. Traffic can brake and queue on screen. Blocking a truck with your character does not delay a contract. On the narrow Bahía route the waiting vehicle may be held out of view until the lane clears. A single clerk represents a batch of deliveries. Distant characters update their poses less often.

## Verification

The 12 focused headless suites reported 357 passing checks. These covered worker poses, drivers, freight motion and visibility, combat, character movement, Bahía, coastal controls, industrial defense, farm, network and integration. The separate legacy jobs test still expects shippers to carry freight and calls a removed capacity function. It needs a rewrite for the current salesperson and farmer roles.

To reproduce, use a disposable project copy and a fresh save directory. Launch Godot windowed at the Balanced setting. Use `-s res://tests/test_animation_capture.gd -- --industry --reel` with `--fixed-fps 30` before `-s` for the preview frames. For live timings omit the fixed step and run these in succession with the window focused.

- `-s res://tests/test_living_world.gd -- --industry`
- `-s res://tests/test_living_world.gd`
- `-s res://tests/test_industrial_capture.gd -- --stress`

## Frame times

Apple M3 Pro, Metal, Godot 4.7.2, Balanced at 1280 × 800. Each measurement covers 90 frames after a 20-frame warmup. At the 30 FPS cap, one frame has a budget of 33.33 ms. The 95th percentile indicates the time within which 95% of frames completed. Short samples do not establish sustained thermal performance.

| Scene | Mean FPS | Median ms | 95th percentile ms |
|---|---:|---:|---:|
| Coastal freight | 29.85 | 33.46 | 34.77 |
| Warehouse receiving | 30.00 | 33.30 | 34.67 |
| Lab and refrigeration | 30.00 | 33.34 | 33.81 |
| Schooner departure | 29.92 | 33.34 | 33.94 |
| Bahía Bonita | 29.92 | 33.54 | 35.21 |
| Dock landing | 29.98 | 33.34 | 35.70 |
| Night at the pier | 29.16 | 33.33 | 35.08 |
| Six-ship harbor | 29.78 | 33.36 | 34.69 |
| Home settlement | 29.80 | 33.42 | 34.62 |
| Overhead logistics | 30.00 | 33.38 | 38.10 |
| 40-soldier attack | 30.00 | 33.42 | 35.09 |
| Soldiers advancing | 30.00 | 33.32 | 34.90 |
| Night defense | 30.00 | 33.30 | 34.71 |
