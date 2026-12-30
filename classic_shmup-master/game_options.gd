# game_options.gd
#
# Player-facing gameplay switches, set from the title screen's Options
# screen (levels/options_menu.gd). Unlike test_options.gd these are SAVED
# (user://options.cfg) so they stay the way you left them between launches.
# Scripts load this with `const GameOptions := preload("res://game_options.gd")`
# and check e.g. `GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL)` or
# `GameOptions.max_active()`.
#
# Most switches start OFF (see `values` for the ones that don't). Turning "Limit
# active abilities" off loses nothing - benched abilities just count as active
# again - but the Modifications upgrade needs it on (it asks for filled boxes).
#
# The bubble box and the modifier boxes also need their permanent upgrades
# (upgrades.gd BUBBLE_POWERS / MODIFICATIONS), whatever is set here.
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
# How bubbles give power-ups. On: with a bubble out, get back to 4x and absorb
# the bubble with the absorb beam - one bubble, one power-up, and it uses up the
# multiplier. Bubbles don't combine then. Off: the old way, two bubbles combine
# into one. See Bubble.can_be_reabsorbed().
const BUBBLE_REABSORB := "bubble_reabsorb"
# Absorbing works all around the ship instead of straight ahead: at 4x a white
# dotted circle shows the reach (player/absorb_range_circle.gd), and the tongue
# goes to the closest enemy or bubble inside it. Pressing absorb with nothing
# in the circle does nothing. See PlayerAbsorption.find_nearby_target().
const NEARBY_ABSORB := "nearby_absorb"
# Transformations (absorbed enemy forms) don't run out: the form's timer is
# paused, so it lasts until the level ends or you lose a life (health hits 0 -
# an extra life is used, or the tutorial catches it). You can still fire it
# off early as a bubble. See PlayerTransformations / Player._end_kept_form().
const KEEP_TRANSFORMATIONS := "keep_transformations"
# At most max_active() kept-for-the-run power-ups are switched on at once. The
# rest are benched (kept, with their levels, but doing nothing). Picked in the
# Abilities menu (active_abilities_menu.gd) - from the pause menu, and it pops
# up by itself when a new one would go over. See Stats "ACTIVE ABILITIES".
const ACTIVE_LIMIT := "active_limit"
# Box types: each ability box takes power-ups of one category (primary shot,
# secondary shot, bubble, jump, stats - PlayerPowerUps.POWERUP_CATEGORIES) or
# "Any" (BOXES_ANY - takes anything). How many boxes of each type is set per
# type below; the number of boxes is the active-ability limit. For no box
# types, set the typed counts to 0 and use only Any boxes. (Since 2026-12-18 -
# this replaced the "Box types" on/off switch and the "Ability boxes (any
# type)" count; old saves are converted in _ensure_loaded().)
const BOXES_PRIMARY := "boxes_primary"
const BOXES_SECONDARY := "boxes_secondary"
const BOXES_BUBBLE := "boxes_bubble"
const BOXES_JUMP := "boxes_jump"
const BOXES_STATS := "boxes_stats"
const BOXES_ANY := "boxes_any"
# Retired option ids - only read to convert old saves.
const _OLD_ACTIVE_COUNT := "active_count"
const _OLD_BOX_TYPES := "box_types"
# Each ability box gets a second, smaller "modifier" box under it. A power-up
# placed there is benched as an ability of its own and will instead change
# the ability in the box above it (effects not designed yet - see
# Stats.get_modifier_for()). Only does anything with ACTIVE_LIMIT on.
const ABILITY_MODIFIERS := "ability_modifiers"

# --- Visual ---
# A border around the ship showing the jump: gray filling in from top to bottom =
# recharging, then one green flash = ready (no border after that). See player/jump_ready_outline.gd.
const JUMP_INDICATOR := "jump_indicator"

const Upgrades := preload("res://upgrades.gd")

const LEVEL_KEEP_COUNT := 3
const ACTIVE_COUNT_MAX := 12          # most ability boxes in all (extras are dropped)
const BOXES_PER_TYPE_MAX := 4
const BOXES_PER_TYPE_DEFAULT := 1
const BOXES_ANY_DEFAULT := 0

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
# 3: "Box types" on/off and "Ability boxes (any type)" were replaced by the
#    Any box type (2026-12-18) - a save with Box types off becomes that many
#    Any boxes and no typed ones.
# 4: "Visual jump indicator" became on by default (2026-12-22) - switched on
#    once for older saves.
# 5: "Limit active abilities" became on by default (2026-12-24), now that the
#    ability boxes are part of the permanent upgrades - switched on once.
# 6: "Keep transformations" switched off once (2026-12-25) - it's off by default,
#    but older saves could still have it on from testing.
const SAVE_VERSION := 6
const VERSION_KEY := "_version"

static var values := {
	JUMP_INDICATOR: true,       # default on (2026-12-22)
	BUBBLE_REABSORB: true,      # default on (2026-12-23)
	NEARBY_ABSORB: false,
	KEEP_TRANSFORMATIONS: false,
	LAST_3_PER_LEVEL: false,
	ACTIVE_LIMIT: true,         # default on (2026-12-24)
	ABILITY_MODIFIERS: true,    # default on (2026-12-17)
	BOXES_PRIMARY: BOXES_PER_TYPE_DEFAULT,
	BOXES_SECONDARY: BOXES_PER_TYPE_DEFAULT,
	BOXES_BUBBLE: BOXES_PER_TYPE_DEFAULT,
	BOXES_JUMP: BOXES_PER_TYPE_DEFAULT,
	BOXES_STATS: BOXES_PER_TYPE_DEFAULT,
	BOXES_ANY: BOXES_ANY_DEFAULT,
}
static var _loaded := false

const MENU_ROWS := [
	{"id": JUMP_INDICATOR, "type": "toggle", "name": "Visual jump indicator",
		"desc": "After a jump, a gray border fills in around your ship, then flashes green when you can jump again."},
	{"id": BUBBLE_REABSORB, "type": "toggle", "name": "Absorb bubble for power",
		"desc": "Get to 4x and absorb your own bubble to get its power-up. Off: combine two bubbles instead."},
	{"id": NEARBY_ABSORB, "type": "toggle", "name": "Absorb nearby",
		"desc": "At 4x, absorb the closest enemy or bubble inside the dotted circle, in any direction."},
	{"id": KEEP_TRANSFORMATIONS, "type": "toggle", "name": "Keep transformations",
		"desc": "Transformations last until the level ends or you lose a life, instead of running out."},
	{"id": LAST_3_PER_LEVEL, "type": "toggle", "name": "Keep last 3 per level",
		"desc": "Only your last 3 new power-ups in a level are kept. Level-ups don't count."},
	{"id": ACTIVE_LIMIT, "type": "toggle", "name": "Limit active abilities",
		"desc": "Only a set number of kept power-ups can be on at once. Pick which in the pause menu's Abilities."},
	{"id": BOXES_PRIMARY, "type": "number", "name": "Primary shot boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": ACTIVE_LIMIT},
	{"id": BOXES_SECONDARY, "type": "number", "name": "Secondary shot boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": ACTIVE_LIMIT},
	{"id": BOXES_BUBBLE, "type": "number", "name": "Bubble boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": ACTIVE_LIMIT},
	{"id": BOXES_JUMP, "type": "number", "name": "Jump boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": ACTIVE_LIMIT},
	{"id": BOXES_STATS, "type": "number", "name": "Stats boxes", "compact": true,
		"min": 0, "max": BOXES_PER_TYPE_MAX, "needs": ACTIVE_LIMIT},
	{"id": BOXES_ANY, "type": "number", "name": "Any type boxes", "compact": true,
		"min": 0, "max": ACTIVE_COUNT_MAX, "needs": ACTIVE_LIMIT},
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


## "Keep transformations", except in tutorials 2.2 - 2.4: the forms have to run out there.
static func keeps_transformations() -> bool:
	if not is_on(KEEP_TRANSFORMATIONS):
		return false
	var level = GameShell.current_scene()
	return level == null or not level.has_method("taught_abilities")


static func box_types_on() -> bool:
	"""Boxes are labelled with the type they take whenever the ability limit
	is on (some may be Any)."""
	return is_on(ACTIVE_LIMIT)


static func slot_types() -> Array:
	"""One entry per ability box, in order: the category it takes ("primary",
	"bubble"...), or "" for an Any box that takes anything. BOXES_PRIMARY
	primary boxes, then the secondary ones, and so on, then BOXES_ANY Any
	boxes (at most ACTIVE_COUNT_MAX in all - extras past that are dropped;
	all counts 0 -> one Any box). No bubble boxes until the bubble abilities are
	bought (Upgrades.BUBBLE_POWERS)."""
	var out: Array = []
	var bubble_box: bool = Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS)
	for t in BOX_TYPE_LIST:
		if t[0] == "bubble" and not bubble_box:
			continue
		for i in clampi(get_int(t[1]), 0, BOXES_PER_TYPE_MAX):
			out.append(t[0])
	for i in clampi(get_int(BOXES_ANY), 0, ACTIVE_COUNT_MAX):
		out.append("")
	if out.size() > ACTIVE_COUNT_MAX:
		out.resize(ACTIVE_COUNT_MAX)
	if out.is_empty():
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
	"""Modifier boxes are only there when the ability limit is on too, and the
	Modifications upgrade is bought."""
	return is_on(ACTIVE_LIMIT) and is_on(ABILITY_MODIFIERS) and Upgrades.ability_unlocked(Upgrades.MODIFICATIONS)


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
	if version < 3 and not bool(cfg.get_value(SAVE_SECTION, _OLD_BOX_TYPES, true)):
		# Box types was off: keep the same boxes as Any boxes.
		for t in BOX_TYPE_LIST:
			values[t[1]] = 0
		values[BOXES_ANY] = clampi(int(cfg.get_value(SAVE_SECTION, _OLD_ACTIVE_COUNT, 6)), 1, ACTIVE_COUNT_MAX)
	if version < 4:
		values[JUMP_INDICATOR] = true
	if version < 5:
		values[ACTIVE_LIMIT] = true
	if version < 6:
		values[KEEP_TRANSFORMATIONS] = false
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
