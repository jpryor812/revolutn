# Bahía Bonita and the working harbor

These are in-engine captures of staged game states. The camera is detached and the HUD is hidden for inspection.

## A day on the coast

Follow the sand east to Emilio. Nets, drying racks and painted fish boxes mark the way to the boathouse. The red ensign changes to the village colors after liberation. Watch the launches approach and unload. Both launches should stay accessible after the fight, with unclaimed bags still on deck after reloading.

![Bahía Bonita](bay.jpg)

[Boathouse](shed.jpg) · [Workshop](bench.jpg) · [Launches](approach.jpg) · [Landing](landing.jpg) · [After sunset](lanterns.jpg)

## From the grove to the ship

Farmers carry fruit after picking it. A farmer assigned to a vehicle leaves the field. Routes follow the existing road network and funded rail links. Watch how vehicles queue on a full warehouse and start delivering again as storage opens up.

![Coastal train](train.jpg)

[Harvest](harvest.jpg) · [Donkey cart](large.jpg) · [Truck](truck.jpg) · [Warehouse handoff](handoff.jpg) · [Botany and storage](mill.jpg)

The powered compressor and icehouse fans stop if the generator fails. At the dock, staged crates move onto decks according to the manifest. The trade system still controls the 10 AM sailing, cargo and payment.

![Loading for Havana](hoist.jpg)

[Schooner sailing](sailing.jpg)

## Scope and verification

- Vehicle positions and deck loads illustrate existing trips. They are visual, with no new collision, freight capacity, worker wages or travel delays. Players can walk through traffic. The crew models represent jobs and do not copy individual employee appearances.
- The warehouse, vehicle stacks and ship decks show a limited number of boxes. The receiving clerk makes up to three trips for a batch. The ledger is authoritative for exact totals. The first berth has an animated crane. Offshore berths fill without a crane.
- The captures use Godot 4.7.2 with Metal on Apple M3 Pro, windowed at 1280 × 800 in Balanced mode. Each timing sample uses 20 warmup frames and 90 measured frames. The 30 FPS budget is 33.33 ms. Short samples can read slightly above the cap. These runs cannot establish long-session thermal behavior, every possible road alignment or every player-built layout.
- For reproduction, run the project in an isolated copy with its own user data. Use the script `tests/test_living_world.gd` for the fishing sequence, and append `-- --industry` for the economy scenario. The fixture stages the terrain, inventory and delivery times. `tests/test_freight_visuals.gd` checks routes, clearance and vehicle visibility headlessly. `tests/test_industrial_capture.gd` exercises a six-ship fleet, overhead management and a raid.

## Frame timings

The first seven scenes are from the final coastal and economics capture. The last six are the standard test run earlier in the same pass. Balanced mode drops the 3D render scale from 85% to 78% during large fights, including the landing, while the HUD keeps its native resolution.

| Scene | Average FPS | Median ms | 95th percentile ms |
|---|---:|---:|---:|
| Bahía Bonita | 29.82 | 33.41 | 34.88 |
| Dock landing | 29.99 | 33.52 | 35.66 |
| Night defense | 29.16 | 33.41 | 37.16 |
| Coastal freight | 29.82 | 33.37 | 35.42 |
| Receiving yard | 29.75 | 33.47 | 35.65 |
| Lab and refrigeration | 30.00 | 33.34 | 33.86 |
| Sailing | 30.00 | 33.34 | 33.88 |
| Six-ship harbor | 30.08 | 33.39 | 33.96 |
| Home | 29.91 | 33.33 | 34.16 |
| Overhead logistics | 30.01 | 33.44 | 37.55 |
| Raid, 24 soldiers | 29.71 | 33.25 | 35.76 |
| Raid, advance | 29.94 | 33.46 | 35.45 |
| Raid, night | 30.00 | 33.34 | 34.70 |
