# upgrades.gd
#
# Permanent upgrades bought with medals (earned from level missions - see
# levels/missions.gd) on the upgrades menu (levels/upgrades_menu.gd), which
# opens at the start of every run started with Continue. Upgrade levels are
# saved by GameProgress and only reset by New Game.
#
# Load with `const Upgrades := preload("res://upgrades.gd")`.
#
# Each upgrade (one page of the menu each, in this order):
#   id           - saved key; also what the game reads (see the helpers below)
#   name / description
#   max_level    - how many times it can be bought
#   cost         - medals per level
#   value_text   - how the current value reads, "%s" = the value at that level
#   per_level    - value added per level (for value_text)
#   requirements - extra things needed before a level can be bought, on top
#                  of the medals (e.g. secondary missions later). Each one:
#                    {"from_level": 6, "id": "beat_badger", "text": "Beat the badger boss"}
#                  = buying level 6 and up needs requirement "beat_badger".
#                  Met once GameProgress.complete_requirement("beat_badger")
#                  has been called (saved). None use this yet.
#
# To add an upgrade: add an entry here, then read its level where it
# matters with level_of("<id>").
extends RefCounted

const LEVEL_HEAL := "level_heal"
const FUSION_DOUBLE := "fusion_double"

const ALL := [
	{
		"id": LEVEL_HEAL,
		"name": "Field Repairs",
		"description": "Heal part of your max health every time you clear a level. Adds to Meticulous Mending.",
		"max_level": 10,
		"cost": 1,
		"per_level": 1,
		"value_text": "%s%% of max health after each level",
		"requirements": [],
	},
	{
		"id": FUSION_DOUBLE,
		"name": "Lucky Fusion",
		"description": "When two bubbles combine into a power, there's a chance the power-up comes in at level 2 (two levels at once).",
		"max_level": 10,
		"cost": 1,
		"per_level": 1,
		"value_text": "%s%% chance of a level 2 power-up",
		"requirements": [],
	},
]


static func get_upgrade(id: String) -> Dictionary:
	for u in ALL:
		if u.id == id:
			return u
	return {}


static func level_of(id: String) -> int:
	return GameProgress.get_upgrade_level(id)


static func value_text(upgrade: Dictionary, level: int) -> String:
	return String(upgrade.value_text) % str(level * int(upgrade.per_level))


static func unmet_requirements(upgrade: Dictionary, next_level: int) -> Array:
	"""Requirements (see the top of this file) still standing between the
	player and buying `next_level`. Empty = only the medals are needed."""
	var out: Array = []
	for req in upgrade.get("requirements", []):
		if next_level >= int(req.get("from_level", 1)) and not GameProgress.is_requirement_complete(String(req.get("id", ""))):
			out.append(req)
	return out


## Why the next level can't be bought right now ("" = it can).
static func cannot_buy_reason(upgrade: Dictionary) -> String:
	var level := level_of(upgrade.id)
	if level >= int(upgrade.max_level):
		return "maxed"
	if not unmet_requirements(upgrade, level + 1).is_empty():
		return "requirements"
	if GameProgress.medals < int(upgrade.cost):
		return "medals"
	return ""


static func buy(upgrade: Dictionary) -> bool:
	if cannot_buy_reason(upgrade) != "":
		return false
	return GameProgress.buy_upgrade(upgrade.id, int(upgrade.cost))


# ===== What the game reads =====

## Field Repairs: fraction of max health healed when a level is cleared.
static func level_heal_fraction() -> float:
	return level_of(LEVEL_HEAL) * 0.01


## Lucky Fusion: chance a combined bubble's power-up gives 2 levels.
static func fusion_double_chance() -> float:
	return level_of(FUSION_DOUBLE) * 0.01
