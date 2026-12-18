extends Node
## Health for anything that can be hurt: people, aliens. Damage is cut by protection,
## soaked by armor, then taken from health (docs/alien-combat-spec.md).
## No regeneration: only heal() restores health.

signal damaged(amount: float, info: Dictionary)
signal died(info: Dictionary)

var max_health := 100.0
var health := 100.0
var max_armor := 0.0
var armor := 0.0
var protection := 0.0
var head_multiplier := 2.0
var dead := false

func configure(stats: Dictionary) -> void:
	max_health = float(stats.get("health", 100))
	health = max_health
	max_armor = float(stats.get("armor", 0))
	armor = max_armor
	protection = clampf(float(stats.get("protection", 0.0)), 0.0, 0.4)
	head_multiplier = float(stats.get("head_multiplier", 2.0))
	dead = false

## Applies a hit. info may hold: head (bool), source (Node), kind ("bullet", "fall", "explosion", "need" = hunger/thirst/river water; fall and need skip armor).
## Returns the health actually lost.
func apply(amount: float, info: Dictionary = {}) -> float:
	if dead or amount <= 0.0:
		return 0.0
	var dmg := amount
	if info.get("head", false):
		dmg *= head_multiplier
	if not info.get("kind", "") in ["fall", "need"]:
		dmg *= 1.0 - protection
	var soaked := 0.0 if info.get("kind", "") == "need" else minf(armor, dmg)
	armor -= soaked
	dmg -= soaked
	var before := health
	health = maxf(health - dmg, 0.0)
	damaged.emit(before - health + soaked, info)
	if health <= 0.0:
		dead = true
		died.emit(info)
	return before - health

func heal(amount: float) -> void:
	if not dead:
		health = minf(health + amount, max_health)

## Effective health against normal body hits, for comparisons.
func effective() -> float:
	return (health + armor) / (1.0 - protection) if protection < 1.0 else INF
