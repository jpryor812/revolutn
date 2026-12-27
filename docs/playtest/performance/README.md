# Balanced mode on Apple M3 Pro

Godot 4.7.2, Metal, windowed. Each sample uses 20 warmup frames followed by 90 measured frames. The 95th percentile shows the slower end of the frame times. At 30 FPS the budget is 33.33 ms. Short samples can exceed 30 slightly. This is a frame pacing check, not a thermal soak or a guarantee for all saves.

- [livebase](livebase.txt) shows the previous graphics settings at 1280×800 with 24 troops.
- [liveafter](liveafter.txt) repeats the same setup with the changes.
- [livebig](livebig.txt) exercises 1440×900 with 40 troops, 28 initially inside the camera frustum.

| Run | Scene | Average FPS | p95 ms |
|---|---|---:|---:|
| livebase | harbor | 29.92 | 35.60 |
| livebase | home | 30.00 | 35.11 |
| livebase | remote service | 29.97 | 39.11 |
| livebase | combat | 29.99 | 35.60 |
| livebase | advance | 30.01 | 35.72 |
| livebase | night | 29.84 | 36.10 |
| liveafter | harbor | 29.88 | 34.24 |
| liveafter | home | 29.90 | 34.91 |
| liveafter | remote service | 30.01 | 35.37 |
| liveafter | combat | 29.97 | 35.54 |
| liveafter | advance | 30.01 | 35.01 |
| liveafter | night | 29.96 | 35.12 |
| livebig | harbor | 30.10 | 34.34 |
| livebig | home | 30.01 | 33.88 |
| livebig | remote service | 30.00 | 36.89 |
| livebig | combat | 30.01 | 35.00 |
| livebig | advance | 30.01 | 34.89 |
| livebig | night | 29.94 | 35.27 |

The initial PROFILE line can show the background cap while the window gains focus. Every measured sample had zero paused or off-cap frames. Metal returned zero for the GPU timer so use the wall-clock measurements. The previous 23.5 FPS report used a fixture susceptible to the low-health tutorial pause. A reproduction reached the 20 FPS paused cap. The new fixture heals the test character after damage and rejects paused samples. Real gameplay keeps the tutorial and normal damage.

Balanced uses FXAA, 85% 3D resolution normally and 78% during dense raids. The HUD stays native. The sky follows one clock-driven lighting pass, with blended dawn and dusk exposure. Villagers and bystanders accumulate pose time between renders. Steering and combat keep their physics tick.

Run tests/test_industrial_capture.gd in a disposable project with the game window in focus, without fixed FPS. Pass -- --stress for 40 troops or -- --yard for the staged buildings after measurement. The yard uses a test camera. [Plaza](home.jpg), [overhead](remote_service.jpg), [attack](combat.jpg), [night attack](night.jpg), [noon](yard720.jpg), [evening](yard1120.jpg), [dusk](yard1200.jpg), [night](yard1330.jpg).

Cast tests passed for ten bodies, five fall styles and 25 gestures. Worst measured joint error was 32 mm and ladder grip error was 21 mm. Component art, industrial defense and settlement checks passed.
