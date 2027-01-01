# Recording a Village Defense campaign

Launch normally and play. Recording starts when you take command or load a save. No extra window or service is required. A running game needs to be restarted once to pick up the recorder. The exploration campaign and ordinary headless tests are excluded.

The game writes local files in `~/Library/Application Support/Godot/app_userdata/Banana Company - Exploration/playtests/` on macOS. Nothing is uploaded. The recorder does not capture your screen, keyboard, microphone or other apps. Checkpoints are complete saves and include your regular founder and company details. Logs include in-game identifiers, economic decisions, combat stats, menu names, timing and engine diagnostic locations. Both remain on disk until removed.

To play without recording or new checkpoints, launch with `zsh "Play Banana Company.command" -- --no-playtest`. The ordinary F5, F9 and F8 saves continue to work.

## Reviewing a run

From the project folder, generate an offline report using Python 3. No packages are needed.

```sh
python3 tools/playtest.py --output "$HOME/Downloads/Banana Playtest"
```

Open **report.html** in that folder. The adjacent CSV files give individual results, including per-company finances, city sales, projected and settled contract prices, staffing activity, turret ammunition, repairs, daily balances and performance. The output folder is reused. Choose a different folder to preserve earlier exports.

For a running summary, use `python3 tools/playtest.py --watch`. It checks every five seconds and prints new results after each turn. Ctrl+C stops the summary. Logging in-game continues independently. Supply `--output` as well to refresh the exported files on new days.

Each new game or reload creates a separate JSONL file. By default the report follows the latest one, tracing its earlier history up to each save. Replays retain the abandoned attempt on disk. To review another attempt, supply `--segment` followed by its filename without the .jsonl extension. Keep the original logs together. A pre-recorder save starts a partial history on the day loaded. A crash can lose unflushed events since the most recent five-second pulse or turn boundary.

## Comparing the four companies

Use **Review day** in the standings to compare scores, changes, free cash, company value, debt, staff, ships and cumulative sales through any recorded day. A positive score gap puts that rival ahead of you. Ties share rank. The charts show the complete run. The terminal summary includes your latest score and value ranks.

The score is the game’s own count out of 25. Your points come from achievements. Rival points come from partnerships, specialists, ships, orders, production and elapsed days. Compare value and market share separately when checking balance. In `companies.csv`, `marks` is the score, `cash` is free cash and `balance` is the cash balance. Changes are blank on the first recorded day. Market share is blank until the first city sale.

## Returning to a checkpoint

An independent full save is kept at the start of Days 5, 10, 15 and so on. List the available files with

```sh
ls "$HOME/Library/Application Support/Godot/app_userdata/Banana Company - Exploration/playtests/"*-day-*.json
```

Pass the chosen filename, without its directory, to the regular launcher. Replace the example numbers with the actual file's numbers.

```sh
zsh "Play Banana Company.command" -- --checkpoint=123-456-789-day-0005.json
```

Loading resumes from that morning. F5 and the next morning still use the normal save slots. The archived file remains intact.

## Interpreting the numbers

- A completed row combines the day's ledger and defense with the resulting next-morning balance, company value and storage. Shipments use actual sailing dates. Payment uses the day of settlement. Stock earmarked at the dock still counts against storage until dispatched.
- Free cash uses the victory calculation, including payroll reserves and outstanding loans. Operating results follow the game's ledger. Contract contribution deducts recorded fuel, allocated overhead, taxes, dividends and penalties. It excludes shared costs such as wages. Use the ledger for total profitability.
- Storage and worker states are sampled at half-hour intervals during simulated work outside alarms. Mature tree count and combined farmer yield bonus are recorded each day. Farmers driving vehicles still contribute to yield. Full storage and idle activity are clues to investigate, not proof of lost production.
- Night defense uses the raid report. Personal damage includes armor absorbed. The daily counters also include village visits. Turret hits are direct contacts. Mortars report ammunition and launches, with splash damage excluded from hit counts.
- Planning includes journal, building and visit time. The game excludes background frames and gaps over five seconds. Paused journal time counts. Frame rates are estimates. Rebuild time covers the CPU work to populate a journal page. Automated tests cannot measure the feel of real combat or actual laptop rendering.
- Diagnostics group engine errors and warnings by type, source file, line and function. Raw error messages and stack traces stay out of the recorder.

## Verification

Run `zsh tools/check_charter.zsh village_orders` to exercise four turns, the Day 5 archive, manual restore and morning replay in an isolated test project. Run `python3 -B tests/test_playtest_report.py` to check reporting across rewinds and incomplete writes. For custom headless playtests use the Godot user argument `-- --record-playtest` with an isolated save directory.
