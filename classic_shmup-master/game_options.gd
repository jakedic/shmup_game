# game_options.gd
#
# Player-facing gameplay switches, set from the title screen's Options
# screen (levels/options_menu.gd). Unlike test_options.gd these are SAVED
# (user://options.cfg) so they stay the way you left them between launches.
# Scripts load this with `const GameOptions := preload("res://game_options.gd")`
# and check e.g. `GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL)`.
#
# Both start OFF, so the game plays exactly as before until one is turned on.
# Turning one off again puts everything back to the old behavior (nothing is
# lost - benched abilities just count as active again).
#
# To add a switch: add an id const, a default in `values`, and a row in
# MENU_ROWS - the Options screen builds its list from MENU_ROWS.
extends RefCounted

# --- Power-up acquisition ---
# Only the last LEVEL_KEEP_COUNT NEW power-ups picked up in a level are kept;
# a 4th new one drops the oldest. Level-ups of something you already have
# don't count. See Stats.add_leveled_powerup().
const LAST_3_PER_LEVEL := "last_3_per_level"
# At most MAX_ACTIVE kept-for-the-run power-ups are switched on at once. The
# rest are benched (kept, with their levels, but doing nothing). Picked in the
# Abilities menu (active_abilities_menu.gd) - from the pause menu, and it pops
# up by itself when a new one would make it 9. See Stats "ACTIVE ABILITIES".
const ACTIVE_LIMIT := "active_limit"

const LEVEL_KEEP_COUNT := 3
const MAX_ACTIVE := 8

const SAVE_PATH := "user://options.cfg"
const SAVE_SECTION := "gameplay"

static var values := {
	LAST_3_PER_LEVEL: false,
	ACTIVE_LIMIT: false,
}
static var _loaded := false

const MENU_ROWS := [
	{"id": LAST_3_PER_LEVEL, "name": "Keep last 3 per level",
		"desc": "Only your last 3 new power-ups in a level are kept. Level-ups don't count."},
	{"id": ACTIVE_LIMIT, "name": "8 active abilities",
		"desc": "Only 8 kept power-ups can be on at once. Pick which in the pause menu's Abilities."},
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


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for id in values.keys():
		values[id] = bool(cfg.get_value(SAVE_SECTION, id, values[id]))


static func save() -> void:
	var cfg := ConfigFile.new()
	for id in values.keys():
		cfg.set_value(SAVE_SECTION, id, values[id])
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Couldn't save options to %s (error %d)" % [SAVE_PATH, err])
