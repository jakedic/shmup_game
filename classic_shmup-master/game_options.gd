# game_options.gd
#
# Player-facing gameplay switches, set from the title screen's Options
# screen (levels/options_menu.gd). Unlike test_options.gd these are SAVED
# (user://options.cfg) so they stay the way you left them between launches.
# Scripts load this with `const GameOptions := preload("res://game_options.gd")`
# and check e.g. `GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL)` or
# `GameOptions.max_active()`.
#
# The switches start OFF (except "Ability modifier boxes" and "Box types",
# on by default since 2026-12-17), so the game plays exactly as before until
# "Limit active abilities" is turned on. Turning one off again puts everything back to the old behavior
# (nothing is lost - benched abilities just count as active again).
#
# To add an option: add an id const, a default in `values`, and a row in
# MENU_ROWS - the Options screen builds its list from MENU_ROWS. Rows are
# "toggle" (ON/OFF) or "number" (Left/Right between "min" and "max").
# "needs": another toggle that has to be ON for the row to matter;
# "needs_off": one that has to be OFF. "compact": drawn as one short line
# (no description) - used for the per-type box counts.
extends RefCounted

# --- Power-up acquisition ---
# Only the last LEVEL_KEEP_COUNT NEW power-ups picked up in a level are kept;
# a 4th new one drops the oldest. Level-ups of something you already have
# don't count. See Stats.add_leveled_powerup().
const LAST_3_PER_LEVEL := "last_3_per_level"
# At most max_active() kept-for-the-run power-ups are switched on at once. The
# rest are benched (kept, with their levels, but doing nothing). Picked in the
# Abilities menu (active_abilities_menu.gd) - from the pause menu, and it pops
# up by itself when a new one would go over. See Stats "ACTIVE ABILITIES".
const ACTIVE_LIMIT := "active_limit"
# How many ability boxes there are (the limit above) when Box types is OFF.
const ACTIVE_COUNT := "active_count"
# Box types: each ability box only takes power-ups of one category (primary
# shot, secondary shot, bubble, jump, stats - PlayerPowerUps.POWERUP_CATEGORIES),
# and how many boxes of each type there are is set per type below. On by
# default. Off -> ACTIVE_COUNT boxes that take anything.
const BOX_TYPES := "box_types"
const BOXES_PRIMARY := "boxes_primary"
const BOXES_SECONDARY := "boxes_secondary"
const BOXES_BUBBLE := "boxes_bubble"
const BOXES_JUMP := "boxes_jump"
const BOXES_STATS := "boxes_stats"
# Each ability box gets a second, smaller "modifier" box under it. A power-up
# placed there is benched as an ability of its own and will instead change
# the ability in the box above it (effects not designed yet - see
# Stats.get_modifier_for()). Only does anything with ACTIVE_LIMIT on.
const ABILITY_MODIFIERS := "ability_modifiers"

const LEVEL_KEEP_COUNT := 3
const ACTIVE_COUNT_MIN := 1
const ACTIVE_COUNT_MAX := 12
const ACTIVE_COUNT_DEFAULT := 6
const BOXES_PER_TYPE_MAX := 4
const BOXES_PER_TYPE_DEFAULT := 1

# Box types, in the order their boxes appear: [category id (same strings as
# PlayerPowerUps.CATEGORY_*), option id, full name, short label under a box].
const BOX_TYPE_LIST := [
	["primary", BOXES_PRIMARY, "Primary shot", "Primary"],
	["secondary", BOXES_SECONDARY, "Secondary shot", "2nd shot"],
	["bubble", BOXES_BUBBLE, "Bubble", "Bubble"],
	["jump", BOXES_JUMP, "Jump", "Jump"],
	["stats", BOXES_STATS, "Stats", "Stats"],
]

const SAVE_PATH := "user://options.cfg"
const SAVE_SECTION := "gameplay"
# Bumped when a default changes and saved files should pick up the new one.
# 2: "Ability modifier boxes" became on by default (2026-12-17) - an older
#    save had it stored as off, so it's switched on once.
const SAVE_VERSION := 2
const VERSION_KEY := "_version"

static var values := {
	LAST_3_PER_LEVEL: false,
	ACTIVE_LIMIT: false,
	ACTIVE_COUNT: ACTIVE_COUNT_DEFAULT,
	ABILITY_MODIFIERS: true,    # default on (2026-12-17)
	BOX_TYPES: true,            # default on (2026-12-17)
	BOXES_PRIMARY: BOXES_PER_TYPE_DEFAULT,
	BOXES_SECONDARY: BOXES_PER_TYPE_DEFAULT,
	BOXES_BUBBLE: BOXES_PER_TYPE_DEFAULT,
	BOXES_JUMP: BOXES_PER_TYPE_DEFAULT,
	BOXES_STATS: BOXES_PER_TYPE_DEFAULT,
}
static var _loaded := false

const MENU_ROWS := [
	{"id": LAST_3_PER_LEVEL, "type": "toggle", "name": "Keep last 3 per level",
		"desc": "Only your last 3 new power-ups in a level are kept. Level-ups don't count."},
	{"id": ACTIVE_LIMIT, "type": "toggle", "name": "Limit active abilities",
		"desc": "Only a set number of kept power-ups can be on at once. Pick which in the pause menu's Abilities."},
	{"id": BOX_TYPES, "type": "toggle", "name": "Box types",
		"needs": ACTIVE_LIMIT,
		"desc": "Each ability box only takes one kind of power-up. Set how many of each kind below."},
	{"id": BOXES_PRIMARY, "type": "number", "name": "Primary shot boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": BOX_TYPES},
	{"id": BOXES_SECONDARY, "type": "number", "name": "Secondary shot boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": BOX_TYPES},
	{"id": BOXES_BUBBLE, "type": "number", "name": "Bubble boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": BOX_TYPES},
	{"id": BOXES_JUMP, "type": "number", "name": "Jump boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": BOX_TYPES},
	{"id": BOXES_STATS, "type": "number", "name": "Stats boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": BOX_TYPES},
	{"id": ACTIVE_COUNT, "type": "number", "name": "Ability boxes (any type)",
		"min": ACTIVE_COUNT_MIN, "max": ACTIVE_COUNT_MAX, "needs": ACTIVE_LIMIT, "needs_off": BOX_TYPES,
		"desc": "With Box types off: how many power-ups can be on at once."},
	{"id": ABILITY_MODIFIERS, "type": "toggle", "name": "Ability modifier boxes",
		"needs": ACTIVE_LIMIT,
		"desc": "A second box under each ability. A power-up placed there changes the ability above it."},
]


static func is_on(id: String) -> bool:
	_ensure_loaded()
	return bool(values.get(id, false))


static func set_on(id: String, on: bool) -> void:
	_ensure_loaded()
	values[id] = on
	save()


static func toggle(id: String) -> void:
	set_on(id, not is_on(id))


static func get_int(id: String) -> int:
	_ensure_loaded()
	return int(values.get(id, 0))


static func set_int(id: String, value: int) -> void:
	_ensure_loaded()
	values[id] = value
	save()


static func box_types_on() -> bool:
	return is_on(ACTIVE_LIMIT) and is_on(BOX_TYPES)


static func slot_types() -> Array:
	"""One entry per ability box, in order: the category it takes ("primary",
	"bubble"...), or "" for a box that takes anything. With Box types on,
	BOXES_PRIMARY primary boxes, then the secondary ones, and so on (at most
	ACTIVE_COUNT_MAX in all - extras past that are dropped; all counts 0 ->
	one box that takes anything). Off -> ACTIVE_COUNT untyped boxes."""
	var out: Array = []
	if box_types_on():
		for t in BOX_TYPE_LIST:
			for i in clampi(get_int(t[1]), 0, BOXES_PER_TYPE_MAX):
				out.append(t[0])
		if out.size() > ACTIVE_COUNT_MAX:
			out.resize(ACTIVE_COUNT_MAX)
		if out.is_empty():
			out.append("")
		return out
	for i in clampi(get_int(ACTIVE_COUNT), ACTIVE_COUNT_MIN, ACTIVE_COUNT_MAX):
		out.append("")
	return out


static func box_type_label(category: String, short: bool = true) -> String:
	"""Name of a box type for the menus ("" -> "Any")."""
	for t in BOX_TYPE_LIST:
		if t[0] == category:
			return t[3] if short else t[2]
	return "Any"


static func max_active() -> int:
	"""Number of ability boxes / the most kept power-ups on at once."""
	return slot_types().size()


static func modifiers_on() -> bool:
	"""Modifier boxes are only there when the ability limit is on too."""
	return is_on(ACTIVE_LIMIT) and is_on(ABILITY_MODIFIERS)


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for id in values.keys():
		var saved = cfg.get_value(SAVE_SECTION, id, values[id])
		values[id] = int(saved) if typeof(values[id]) == TYPE_INT else bool(saved)
	var version := int(cfg.get_value(SAVE_SECTION, VERSION_KEY, 1))
	if version < 2:
		values[ABILITY_MODIFIERS] = true
	if version < SAVE_VERSION:
		save()


static func save() -> void:
	var cfg := ConfigFile.new()
	for id in values.keys():
		cfg.set_value(SAVE_SECTION, id, values[id])
	cfg.set_value(SAVE_SECTION, VERSION_KEY, SAVE_VERSION)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Couldn't save options to %s (error %d)" % [SAVE_PATH, err])
