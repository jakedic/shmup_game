# test_options.gd
#
# Switches for trying out gameplay variations (scripts that use these load
# this file with `const TestOptions := preload("res://test_options.gd")`), toggled from the Test menu
# (levels/test_menu.gd) or page 2 of the main menu's Options (levels/options_menu.gd).
# Both show the same switches. Gameplay code checks them with e.g.
#     if TestOptions.is_on(TestOptions.BUBBLE_SHOT_EXPLODES): ...
#
# The defaults are the game's normal behavior, so the game plays exactly as
# before unless something is changed. Changes are saved (SAVE_PATH), so they
# stay after the game is closed. Only the ones that differ from the defaults
# are saved - changing a default here reaches everyone who hasn't touched it.
#
# To add a switch: add an id const, a default in `values`, and a row in
# MENU_ROWS - both menus build their rows from MENU_ROWS.
extends RefCounted

# --- Bubble: shooting it ---
const BUBBLE_SHOT_EXPLODES := "bubble_shot_explodes"   # shot -> pops in a big explosion
const BUBBLE_SHOT_CHARGES := "bubble_shot_charges"     # shot -> +1 charge (damages enemies for one bounce off the ship), up to 3 (normal)
const BUBBLE_SHOT_BOUNCES := "bubble_shot_bounces"     # shot -> knocked away from the bullet
const BUBBLE_SHOT_PASSES := "bubble_shot_passes"       # the bullet keeps going through the bubble (after doing any of the above) (normal)
# --- Bubble: jumping on it (the landing shockwave reaching it) ---
const BUBBLE_JUMP_CHARGES := "bubble_jump_charges"     # jump -> powered up
const BUBBLE_JUMP_EXPLODES := "bubble_jump_explodes"   # jump -> pops in a big explosion (normal)
const BUBBLE_JUMP_REGAINS := "bubble_jump_regains"     # jump -> pops and you get its transformation back
const BUBBLE_JUMP_SHOCKWAVE := "bubble_jump_shockwave" # jump -> after a short delay the bubble sends out 3 landing-style shockwaves
# --- Bubble: movement ---
const BUBBLE_ENEMY_BOUNCE := "bubble_enemy_bounce"     # bounces off enemies as well as the stage walls (normal)
const BUBBLE_BOTTOM_BOUNCE := "bubble_bottom_bounce"   # bounces off the bottom of the screen too, instead of falling out
const BUBBLE_BOUNCE_POP := "bubble_bounce_pop"         # pops by itself after 10 bounces (bouncing off the ship adds 5) - see bubble.gd "BOUNCE POP"
const BUBBLE_BOTTOM_COSTS_CHARGES := "bubble_bottom_costs_charges" # bottom bounce costs 2 charges; no charges -> falls out the bottom (overrides "Bounces off the bottom")
# --- Multiplier / absorbing ---
const ALWAYS_MAX_MULTIPLIER := "always_max_multiplier" # multiplier never drops below 4x
const KILL_POINTS_X4 := "kill_points_x4"               # kills charge the multiplier 4x as much
const ABSORB_ASTROIDS := "absorb_astroids"             # the absorb beam works on astroids, giving the gray form
# --- Sliders (numbers, not on/off) ---
const BUBBLE_SPEED := "bubble_speed"   # 0-10; 5 = the bubble's base speed, 0 = doesn't move, 10 = double (default is 4 = 80%)

# True while playing a level launched from the Test menu's LAUNCH (set in
# levels/test_menu.gd, cleared when the title screen loads). Turns on
# test-only extras in the level, like the pause menu's "Test: Power-ups"
# button (see BaseLevel._add_test_powerup_button()).
static var launched_from_test_menu := false

# Defaults (changed 2026-11-09): shot = powers up + bullet passes through;
# jump = pops + explodes (no longer regains its power); bounces off enemies;
# speed 6. (2026-12-09: bounces off the bottom + pops after 10 bounces on.)
# (2026-12-17: those two back off; bottom bounce costs 2 charges on instead.)
const DEFAULTS := {
	BUBBLE_SHOT_EXPLODES: false,
	BUBBLE_SHOT_CHARGES: true,
	BUBBLE_SHOT_BOUNCES: false,
	BUBBLE_SHOT_PASSES: true,
	BUBBLE_JUMP_CHARGES: false,
	BUBBLE_JUMP_EXPLODES: true,
	BUBBLE_JUMP_REGAINS: false,
	BUBBLE_JUMP_SHOCKWAVE: false,
	BUBBLE_ENEMY_BOUNCE: true,
	BUBBLE_BOTTOM_BOUNCE: false,  # default off (2026-12-17; was on from 2026-12-09)
	BUBBLE_BOUNCE_POP: false,     # default off (2026-12-17; was on from 2026-12-09)
	BUBBLE_BOTTOM_COSTS_CHARGES: true,    # default on (2026-12-17; added 2026-12-15)
	ALWAYS_MAX_MULTIPLIER: false,
	KILL_POINTS_X4: false,
	ABSORB_ASTROIDS: false,
	BUBBLE_SPEED: 4,
}

const SAVE_PATH := "user://test_options.cfg"
const SAVE_SECTION := "test_options"

static var values := DEFAULTS.duplicate()
static var _loaded := false

# Test menu layout: a "header" row starts a group, a "slider" row is a number
# changed with Left/Right (min..max), every other row is a checkbox for one
# switch.
const MENU_ROWS := [
	{"header": "BUBBLE - SHOOT IT"},
	{"id": BUBBLE_SHOT_EXPLODES, "name": "Shot: explodes"},
	{"id": BUBBLE_SHOT_CHARGES, "name": "Shot: powers up (1 bounce, x3)"},
	{"id": BUBBLE_SHOT_BOUNCES, "name": "Shot: bounces off bullet"},
	{"id": BUBBLE_SHOT_PASSES, "name": "Shot: bullet passes through"},
	{"header": "BUBBLE - JUMP ON IT"},
	{"id": BUBBLE_JUMP_CHARGES, "name": "Jump: powers up"},
	{"id": BUBBLE_JUMP_EXPLODES, "name": "Jump: pops + explodes"},
	{"id": BUBBLE_JUMP_REGAINS, "name": "Jump: pops, regain its power"},
	{"id": BUBBLE_JUMP_SHOCKWAVE, "name": "Jump: bubble sends 3 shockwaves"},
	{"header": "BUBBLE - MOVEMENT"},
	{"id": BUBBLE_ENEMY_BOUNCE, "name": "Bounces off enemies"},
	{"id": BUBBLE_BOTTOM_BOUNCE, "name": "Bounces off the bottom"},
	{"id": BUBBLE_BOUNCE_POP, "name": "Pops after 10 bounces"},
	{"id": BUBBLE_BOTTOM_COSTS_CHARGES, "name": "Bottom bounce costs 2 charges"},
	{"slider": BUBBLE_SPEED, "name": "Speed", "min": 0, "max": 10},
	{"header": "MULTIPLIER / ABSORB"},
	{"id": ALWAYS_MAX_MULTIPLIER, "name": "Always 4x multiplier"},
	{"id": KILL_POINTS_X4, "name": "Kills charge multiplier x4"},
	{"id": ABSORB_ASTROIDS, "name": "Absorb astroids (gray form)"},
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


## Slider value (e.g. BUBBLE_SPEED).
static func get_value(id: String) -> int:
	_ensure_loaded()
	return int(values.get(id, 0))


static func set_value(id: String, value: int) -> void:
	_ensure_loaded()
	values[id] = value
	save()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for id in DEFAULTS:
		var saved = cfg.get_value(SAVE_SECTION, id, DEFAULTS[id])
		values[id] = int(saved) if typeof(DEFAULTS[id]) == TYPE_INT else bool(saved)


static func save() -> void:
	var cfg := ConfigFile.new()
	for id in DEFAULTS:
		if values[id] != DEFAULTS[id]:
			cfg.set_value(SAVE_SECTION, id, values[id])
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Couldn't save the test options to %s (error %d)" % [SAVE_PATH, err])


## BUBBLE_SPEED as a multiplier on the bubble's normal speed: 5 -> 1.0,
## 0 -> 0.0 (stands still), 10 -> 2.0.
static func bubble_speed_scale() -> float:
	return get_value(BUBBLE_SPEED) / 5.0
