# Banana Company • First implementation pass

Begin implementation now. Read docs/INDUSTRIAL_BUILD_PROMPT.md and follow its team structure, safeguards, game rules, task queue and checkpoint process. I explicitly authorize subagents. This brief takes precedence over conflicting presentation requirements in the master prompt and supporting documents. Work only in banana-company.

## Goal

Deliver a playable, integrated industrial campaign that Justin can test from a new game through a revolution. Complete all 14 functional work packages. Spend the first pass on gameplay, persistence, usability, integration and testing. Preserve existing artwork and styling. Leave the visual production pass for a separate request.

- Reuse existing Godot components, art, sounds and interface styles. Simple labeled meshes, symbols, lines and progress bars are acceptable for new content. No custom asset generation, detailed textures, decorative animation, cinematic work or repeated aesthetic revisions.
- Keep every new mechanic accessible through ordinary player controls. Display costs, timing, capacity, ownership, status, shortages, consequences and the next action. Fix confusing controls, clipping, unreadable text and missing feedback. Keep the tutorial playable. No debug-only substitutes.
- For ships, vehicles, facilities and defenses, use distinguishable temporary representations with correct gameplay dimensions, collision, interaction points, state and movement where relevant. Keep the freighter and liner fully usable. Show routes, stops, territory, fog and warnings on working maps. Retain cues needed for aiming, stealth, hazards and combat.
- Keep art replaceable without changing saved identifiers, simulation rules, hitboxes or timing. Record each deferred visual in a short section of docs/INDUSTRIAL_PROGRESS.md with its scene or resource path, placeholder and gameplay constraints. Do not start the art pass automatically.

## Review and usage

Keep a builder and independent reviewer per task, plus both overseer passes per milestone. Reuse the roles. Give each agent a focused task, relevant files, acceptance tests and a concise handoff. Reviewers prioritize incorrect behavior, integration defects, inaccessible actions, exploits, save corruption and performance. Run targeted checks per task and shared regression suites at milestones. Avoid repeated full-project scans and aesthetic review loops. Capture only enough screenshots to verify key interactions and diagnose issues. Keep 30 FPS checks and distinguish placeholder performance from future final-art performance.

First prove the fishing partner → harvest → partner storage → driver pickup → home storage or dock → paid customer → wages and partner dividend loop. Confirm quantities, age, cash and forecast against actual results across save and reload. Then continue the remaining milestones automatically. Track tested, failed, blocked and deferred items separately. Do not mark untested systems complete. End with the verified build status, a short playtest route, terminal launch command, remaining defects and visual backlog. Use included usage efficiently and do not authorize any purchases or separately billed work.
