# game_progress.gd
# Autoload this as "GameProgress" (Project Settings -> Autoload).
#
# Tracks the player's run through the space overworld: a small map of
# "planet" nodes the player travels between, playing a level (or visiting a
# shop) at each one. See levels/overworld.gd for the map/visuals and the
# input that lets the player choose where to go next.
#
# Map (rows top to bottom, node ids in brackets):
#
#                    [0] a tutorial / level_0
#     [1] level_0     [2] shop      [3] level_0
#     [4] dylan       [5] shop      [6] dylan
#                    [7] dylan  <- beat this to win the run
#
# Every run starts at node 0. After that, the player can go to any node
# ADJACENT to the one they just finished that they haven't done yet - beside
# it in the same row, above/below it, or diagonal (see get_neighbors()).
# If none of those are left, they can pick any node they haven't done (so
# they can never get stuck - e.g. only the last node is left and it isn't
# next to them). Beating node 7 wins the run.
extends Node

const TestOptions := preload("res://test_options.gd")
const Upgrades := preload("res://upgrades.gd")
const GameOptions := preload("res://game_options.gd")

const START_ID := 0
const END_ID := 7

const LAYERS := [
	[0],
	[1, 2, 3],
	[4, 5, 6],
	[7],
]

const LEVEL_0_SCENE := "res://levels/level_0.tscn"
const DYLAN_SCENE := "res://levels/dylan_level.tscn"
# The middle dylan-row nodes: random waves from the waves/ folder, then the
# badger boss (levels/badger_level.gd). dylan_level itself is only the final node.
const BADGER_LEVEL_SCENE := "res://levels/badger_level.tscn"

# node id -> level scene (node 0 is decided by get_level_scene(); shops use
# SHOP_SCENE instead).
const NODE_SCENES := {
	1: LEVEL_0_SCENE,
	3: LEVEL_0_SCENE,
	4: BADGER_LEVEL_SCENE,
	6: BADGER_LEVEL_SCENE,
	7: DYLAN_SCENE,
}
const SHOP_NODES := [2, 5]
const SHOP_SCENE := "res://levels/shop.tscn"

# The first node of a run (get_level_scene()):
#   - a new game: tutorial 2.1, until it's been beaten
#   - an ability from upgrades.gd bought, but its tutorial not beaten yet: that tutorial
#   - otherwise: level_0
const FIRST_LEVEL_SCENE := "res://levels/tutorial_ver2.1.tscn"
const ABILITY_TUTORIALS := {
	Upgrades.ABSORB: "res://levels/tutorial_ver2.2.tscn",
	Upgrades.BUBBLES: "res://levels/tutorial_ver2.3.tscn",
	Upgrades.BUBBLE_POWERS: "res://levels/tutorial_ver2.4.tscn",
}
const FIRST_LEVEL_AFTER_TUTORIAL := "res://levels/level_0.tscn"

# ===== SAVE GAME =====
# The title screen's New Game / Continue (levels/title_screen.gd). For now the
# save only remembers whether the player has been through the tutorial
# (finished it, or picked "Skip Tutorial" in its opening dialogue). New Game
# wipes it; Continue keeps it. Add more fields to save_game()/load_game() as
# more progress needs to carry over.
const SAVE_PATH := "user://save_game.cfg"
const SAVE_SECTION := "progress"

var tutorial_seen: bool = false
# Abilities (upgrades.gd ids) whose tutorial has been beaten - see ABILITY_TUTORIALS.
# The next ability can only be bought after that. New Game resets it.
var ability_tutorials_done: Array = []
# The Abilities menu's box about modifier slots has been shown (the first time it's opened
# with the Modifications upgrade). New Game resets it.
var modifier_hint_seen: bool = false
# The "complete challenges to earn medals" message has been shown (the first
# level with missions - see BaseLevel._show_medal_hint_once()). New Game resets it.
var medal_hint_seen: bool = false
# The Abilities menu's first two explainer boxes have been shown (the first time
# it opens - see active_abilities_menu.gd). New Game resets it.
var abilities_hint_seen: bool = false
# Save-file key for it. Renamed once (2026-12-21) so the boxes show again for
# testing - change it again to reset it the same way.
const ABILITIES_HINT_KEY := "abilities_hint_seen_v2"
# The medal for finishing the tutorial has been earned (award_tutorial_medal()).
# New Game resets it.
var tutorial_medal_earned: bool = false
# Same for the abilities' tutorials (ABILITY_TUTORIALS): the ones whose medal has been earned.
var ability_medals_earned: Array = []
# Medals from completing level missions (levels/missions.gd). Kept across
# runs; only New Game resets them.
var medals: int = 0
# Permanent upgrades bought with medals (upgrades.gd): upgrade id -> level.
var upgrade_levels: Dictionary = {}
# Extra requirements upgrades can ask for on top of medals (e.g. secondary
# missions - see upgrades.gd). Ids of the ones completed, e.g. Upgrades.FULL_BOXES.
var completed_requirements: Array = []
# Lifetime counts the permanent upgrades' requirements check (stat name ->
# count, e.g. "kills_yellow" -> 37). Every name is listed at the top of
# upgrades.gd. Only counted during a run (add_stat()); saved; New Game resets.
var lifetime_stats: Dictionary = {}
var _stats_dirty := false

# Per run: power-ups that have already counted toward powerups_lv2 /
# powerups_lv3 this run (so one power-up only counts once each per run).
var _run_reached_lv2: Dictionary = {}
var _run_reached_lv3: Dictionary = {}
# Per run: Mechanical Rebirth lives used, and $ spent toward the next Bogo
# Pogo free item.
var extra_lives_used: int = 0
var bogo_spent: int = 0

signal medals_changed(total: int)

# node id -> the node ids next to it (see _build_graph()).
var _neighbors: Dictionary = {}

# The node ids the player has actually completed this run, in order
# travelled (e.g. [0, 2, 4, ...]). Used by the overworld to draw the
# travelled path. Empty until the start node is beaten.
var path_history: Array = []

# -1 means "the player hasn't completed any node yet this run" (only true
# right at the start, before the first node is played).
var current_node_id: int = -1

# The node id whose level/shop is currently loaded/being played. Set by
# select_and_play(), consumed by on_level_won()/on_level_lost().
var pending_node_id: int = -1

# True from the moment the player presses Start on the title screen until
# they either win the final node or lose a level (at which point the run
# resets and this goes false again).
var run_active: bool = false

# The player's health carried from one level of the run to the next, as a
# fraction of max health (0.5 = finished the last level at half health).
# -1 = nothing carried yet (the run's first level starts at full health).
# Saved when a level is cleared and applied when the next one starts (see
# BaseLevel.change_levels() / new_game()). It's a fraction rather than a
# number so a max-health change in between (e.g. picking Reinforced Hull at
# the end of a level) keeps the same % full.
var run_health_fraction: float = -1.0


func _ready() -> void:
	_build_graph()
	load_game()
	# Deferred so the Stats autoload is surely in the tree.
	_connect_stat_signals.call_deferred()


func _connect_stat_signals() -> void:
	Stats.powerup_collected.connect(_on_powerup_collected)
	Stats.powerup_levels_changed.connect(_check_powerup_levels)
	Stats.powerup_levels_changed.connect(_check_full_boxes)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _stats_dirty:
		save_game()


# ---------- Lifetime stats (permanent upgrade requirements) ----------

func get_stat(key: String) -> int:
	return int(lifetime_stats.get(key, 0))


func add_stat(key: String, amount: int = 1) -> void:
	"""Count toward a lifetime stat (see upgrades.gd). Only during a real
	run - the Test menu and tutorial replays don't count. Saved at the next
	level end / shop exit / run end."""
	if not run_active or amount <= 0 or TestOptions.launched_from_test_menu:
		return
	lifetime_stats[key] = get_stat(key) + amount
	_stats_dirty = true


static func powerup_color(powerup_id: String) -> String:
	"""yellow / hive / flower / gray / cross ("" if unknown)."""
	for p: Dictionary in PlayerPowerUps.GRAY_POWERUPS:
		if p.get("id", "") == powerup_id:
			return "gray"
	for p: Dictionary in PlayerPowerUps.CROSS_POWERUPS:
		if p.get("id", "") == powerup_id:
			return "cross"
	return PlayerPowerUps.get_enemy_type_for_powerup_id(powerup_id)


func record_powerup_acquired(powerup_id: String) -> void:
	"""A power-up was gained (counts toward powerups_<color>). Level pickups
	are counted automatically (Stats.powerup_collected); the shop and the
	end-of-level bonus card call this."""
	var color := powerup_color(powerup_id)
	if color != "":
		add_stat("powerups_" + color)


func _on_powerup_collected(powerup_id: String) -> void:
	record_powerup_acquired(powerup_id)


func _check_powerup_levels() -> void:
	"""powerups_lv2 / powerups_lv3: a power-up reaching level 2 / 3 (once
	each per power-up per run)."""
	if not run_active:
		return
	var ids := {}
	for id in Stats.leveled_run_levels:
		ids[id] = true
	for id in Stats.leveled_level_levels:
		ids[id] = true
	for id in ids:
		var lv: int = Stats.get_owned_level(String(id))
		if lv >= 2 and not _run_reached_lv2.has(id):
			_run_reached_lv2[id] = true
			add_stat("powerups_lv2")
		if lv >= 3 and not _run_reached_lv3.has(id):
			_run_reached_lv3[id] = true
			add_stat("powerups_lv3")


func _check_full_boxes() -> void:
	"""The Modifications upgrade's requirement: every ability box (at least 5)
	filled at once during a run."""
	if not run_active or TestOptions.launched_from_test_menu or is_requirement_complete(Upgrades.FULL_BOXES):
		return
	if not GameOptions.is_on(GameOptions.ACTIVE_LIMIT) or not Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS):
		return
	var filled := 0
	for id in Stats.active_slots:
		if id != null and String(id) != "":
			filled += 1
	if filled >= 5:
		complete_requirement(Upgrades.FULL_BOXES)


func use_extra_life() -> bool:
	"""Mechanical Rebirth: the ship just hit 0 health. True (and one life
	used) if there's an extra life left this run."""
	if not run_active or extra_lives_used >= Upgrades.extra_lives():
		return false
	extra_lives_used += 1
	return true


func extra_lives_left() -> int:
	return maxi(Upgrades.extra_lives() - extra_lives_used, 0) if run_active else 0


func record_shop_spend(amount: int) -> int:
	"""Money spent in the shop. Counts toward shop_spent, and toward Bogo
	Pogo (if bought): returns how many free items that spend just earned."""
	if not run_active or amount <= 0:
		return 0
	add_stat("shop_spent", amount)
	if not Upgrades.owns(Upgrades.BOGO_POGO):
		return 0
	bogo_spent += amount
	var free := 0
	while bogo_spent >= Upgrades.BOGO_POGO_SPEND:
		bogo_spent -= Upgrades.BOGO_POGO_SPEND
		free += 1
	return free


# ---------- Save game ----------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SAVE_SECTION, "tutorial_seen", tutorial_seen)
	cfg.set_value(SAVE_SECTION, "ability_tutorials_done", ability_tutorials_done)
	cfg.set_value(SAVE_SECTION, "modifier_hint_seen", modifier_hint_seen)
	cfg.set_value(SAVE_SECTION, "medal_hint_seen", medal_hint_seen)
	cfg.set_value(SAVE_SECTION, ABILITIES_HINT_KEY, abilities_hint_seen)
	cfg.set_value(SAVE_SECTION, "medals", medals)
	cfg.set_value(SAVE_SECTION, "tutorial_medal_earned", tutorial_medal_earned)
	cfg.set_value(SAVE_SECTION, "ability_medals_earned", ability_medals_earned)
	cfg.set_value(SAVE_SECTION, "upgrades", upgrade_levels)
	cfg.set_value(SAVE_SECTION, "requirements_done", completed_requirements)
	cfg.set_value(SAVE_SECTION, "stats", lifetime_stats)
	_stats_dirty = false
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Couldn't save the game to %s (error %d)" % [SAVE_PATH, err])


func load_game() -> void:
	tutorial_seen = false
	ability_tutorials_done = []
	modifier_hint_seen = false
	medal_hint_seen = false
	abilities_hint_seen = false
	medals = 0
	tutorial_medal_earned = false
	ability_medals_earned = []
	upgrade_levels = {}
	completed_requirements = []
	lifetime_stats = {}
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		lifetime_stats = cfg.get_value(SAVE_SECTION, "stats", {})
		upgrade_levels = cfg.get_value(SAVE_SECTION, "upgrades", {})
		completed_requirements = cfg.get_value(SAVE_SECTION, "requirements_done", [])
		tutorial_seen = bool(cfg.get_value(SAVE_SECTION, "tutorial_seen", false))
		medal_hint_seen = bool(cfg.get_value(SAVE_SECTION, "medal_hint_seen", false))
		abilities_hint_seen = bool(cfg.get_value(SAVE_SECTION, ABILITIES_HINT_KEY, false))
		medals = int(cfg.get_value(SAVE_SECTION, "medals", 0))
		tutorial_medal_earned = bool(cfg.get_value(SAVE_SECTION, "tutorial_medal_earned", false))
		ability_medals_earned = cfg.get_value(SAVE_SECTION, "ability_medals_earned", [])
		ability_tutorials_done = cfg.get_value(SAVE_SECTION, "ability_tutorials_done", [])
		modifier_hint_seen = bool(cfg.get_value(SAVE_SECTION, "modifier_hint_seen", false))
		_convert_old_bubble_upgrades()
	medals_changed.emit(medals)


func _convert_old_bubble_upgrades() -> void:
	"""Saves from before 2026-12-24 had charging and popping bubbles as two
	upgrades. Owning either one now counts as having all the bubble abilities."""
	var old := false
	for id in ["ability_bubble_charge", "ability_bubble_pop"]:
		old = upgrade_levels.erase(id) or old
	if old:
		for id in Upgrades.ABILITY_CHAIN:
			upgrade_levels[id] = 1
			if not ability_tutorials_done.has(id):
				ability_tutorials_done.append(id)


func mark_tutorial_seen() -> void:
	"""The player finished the tutorial or chose to skip it - from now on
	Continue starts runs on level_0. Saved right away."""
	if tutorial_seen:
		return
	# Playing it from the Test menu is just testing - doesn't count.
	if TestOptions.launched_from_test_menu:
		return
	tutorial_seen = true
	save_game()


func mark_medal_hint_seen() -> void:
	"""The medals message has been shown - never again (until New Game). Saved
	right away."""
	if medal_hint_seen:
		return
	medal_hint_seen = true
	save_game()


func mark_abilities_hint_seen() -> void:
	"""The Abilities menu's explainer boxes have been shown - never again
	(until New Game). Saved right away - outside a run (Test menu, Tutorial screen)
	it's only remembered until the save is loaded again."""
	if abilities_hint_seen:
		return
	abilities_hint_seen = true
	if run_active:
		save_game()


func mark_modifier_hint_seen() -> void:
	"""Same, for the box about modifier slots."""
	if modifier_hint_seen:
		return
	modifier_hint_seen = true
	save_game()


func is_ability_tutorial_done(ability: String) -> bool:
	return ability_tutorials_done.has(ability)


func add_medals(count: int = 1) -> void:
	"""A level mission was completed. Saved right away."""
	if count <= 0:
		return
	medals += count
	medals_changed.emit(medals)
	save_game()


func award_tutorial_medal(ability: String = "") -> void:
	"""One medal for finishing a tutorial level, once per save. `ability` = the one it
	teaches ("" = the first level). Only in a run: playing it from the Test menu or the
	main menu's Tutorial screen doesn't count."""
	if not run_active or TestOptions.launched_from_test_menu:
		return
	if ability == "":
		if tutorial_medal_earned:
			return
		tutorial_medal_earned = true
	else:
		if ability_medals_earned.has(ability):
			return
		ability_medals_earned.append(ability)
	add_medals(1)


func get_upgrade_level(id: String) -> int:
	return int(upgrade_levels.get(id, 0))


func buy_upgrade(id: String, cost: int) -> bool:
	"""Spend `cost` medals on one more level of an upgrade (upgrades.gd
	checks the max level and requirements first). Saved right away."""
	if medals < cost:
		return false
	medals -= cost
	upgrade_levels[id] = get_upgrade_level(id) + 1
	medals_changed.emit(medals)
	save_game()
	return true


func is_requirement_complete(id: String) -> bool:
	return completed_requirements.has(id)


func complete_requirement(id: String) -> void:
	"""Mark an upgrade requirement (e.g. a secondary mission) as done. Saved."""
	if id == "" or completed_requirements.has(id):
		return
	completed_requirements.append(id)
	save_game()


func new_game() -> void:
	"""Title screen New Game: forget all saved progress and start a fresh run
	(which opens on tutorial 2.1). No medals and no permanent upgrades."""
	tutorial_seen = false
	ability_tutorials_done = []
	modifier_hint_seen = false
	medal_hint_seen = false
	abilities_hint_seen = false
	medals = 0
	tutorial_medal_earned = false
	ability_medals_earned = []
	upgrade_levels = {}
	completed_requirements = []
	lifetime_stats = {}
	medals_changed.emit(medals)
	Stats.clear_progression()
	start_new_run()
	save_game()


func continue_game() -> void:
	"""Title screen Continue: start a run with the saved progress kept."""
	load_game()
	start_new_run()


var _graph_has_shops := false   # what _neighbors was last built with

func _build_graph() -> void:
	"""Works out which nodes are next to each other. A node in a 3-wide row
	sits in column 0, 1 or 2; a node alone in its row sits in the middle
	column but touches every node in the rows above and below it. Two nodes
	are neighbors when they're side by side in the same row, or in rows
	next to each other and either straight above/below or diagonal (columns
	at most 1 apart), or one of them is alone in its row. While the shops are
	closed they're left out, and the nodes on either side of one are next to
	each other."""
	_graph_has_shops = shops_open()
	_neighbors.clear()
	for node_id in all_nodes():
		_neighbors[node_id] = []
	for a in all_nodes():
		for b in all_nodes():
			if a != b and _are_adjacent(a, b):
				_neighbors[a].append(b)


func _are_adjacent(a: int, b: int) -> bool:
	var row_a := get_layer_of(a)
	var row_b := get_layer_of(b)
	if row_a == row_b:
		var apart := absi(_column(a) - _column(b))
		if apart == 2:
			return is_shop_node(LAYERS[row_a][1]) and not shops_open()   # closed shop in between
		return apart == 1
	if absi(row_a - row_b) != 1:
		return false
	if LAYERS[row_a].size() == 1 or LAYERS[row_b].size() == 1:
		return true
	return absi(_column(a) - _column(b)) <= 1   # straight up/down or diagonal


func _column(node_id: int) -> int:
	var row: Array = LAYERS[get_layer_of(node_id)]
	return 1 if row.size() == 1 else row.find(node_id)


func all_nodes() -> Array:
	"""Every node the player can go to (no shops while they're closed)."""
	var out: Array = []
	for row in LAYERS:
		out.append_array(row)
	if not shops_open():
		out = out.filter(func(n): return not is_shop_node(n))
	return out


# ---------- Run lifecycle ----------

func start_new_run() -> void:
	current_node_id = -1
	pending_node_id = -1
	path_history.clear()
	run_active = true
	run_health_fraction = -1.0
	extra_lives_used = 0
	bogo_spent = 0
	_run_reached_lv2.clear()
	_run_reached_lv3.clear()
	add_stat("runs_started")
	save_game()
	# A fresh run always starts with no carried-forward power-ups or shop
	# currency, even if the player quit out mid-run last time without losing.
	Stats.clear_run_modifiers()
	Stats.clear_all_modifiers()   # no form left over from a level quit mid-transformation
	Stats.clear_currency()


func reset_run() -> void:
	if _stats_dirty:
		save_game()
	current_node_id = -1
	pending_node_id = -1
	path_history.clear()
	run_active = false
	run_health_fraction = -1.0
	# Losing wipes out any power-ups chosen to carry forward this run, and
	# any unspent shop currency - only a completed level's choice/currency
	# survives, and only until the run itself ends.
	Stats.clear_run_modifiers()
	Stats.clear_all_modifiers()
	Stats.clear_currency()


func is_active() -> bool:
	return run_active


# ---------- Map data ----------

func get_layer_of(node_id: int) -> int:
	for i in range(LAYERS.size()):
		if LAYERS[i].has(node_id):
			return i
	return -1


func get_neighbors(node_id: int) -> Array:
	if _graph_has_shops != shops_open():
		_build_graph()   # Bubble Boons was just bought, or a new game started
	return _neighbors.get(node_id, [])


func get_level_scene(node_id: int) -> String:
	if node_id == START_ID:
		if not tutorial_seen:
			return FIRST_LEVEL_SCENE
		for ability in ABILITY_TUTORIALS:
			if Upgrades.owns(ability) and not is_ability_tutorial_done(ability):
				return ABILITY_TUTORIALS[ability]
		return FIRST_LEVEL_AFTER_TUTORIAL
	return NODE_SCENES.get(node_id, DYLAN_SCENE)


func shops_open() -> bool:
	"""Shops open once Bubble Boons is bought - before that there are no power-ups to
	buy. Closed ones are on the map, but the player can't go there."""
	return Upgrades.owns(Upgrades.BUBBLES)


func is_shop_node(node_id: int) -> bool:
	"""True for the shop nodes (SHOP_NODES) - select_and_play() sends these
	to SHOP_SCENE instead of a level, and levels/overworld.gd draws them
	with a different icon."""
	return SHOP_NODES.has(node_id)


func is_done(node_id: int) -> bool:
	return path_history.has(node_id)


func get_available_nodes() -> Array:
	"""Where the player may go next: node 0 at the start of a run; after
	that every not-yet-done node next to the one just finished (same row
	included). If none are left, every not-yet-done node, so the player can
	always reach the last node."""
	if current_node_id == -1:
		return [START_ID]
	var out: Array = []
	for n in get_neighbors(current_node_id):
		if not is_done(n):
			out.append(n)
	if out.is_empty():
		for n in all_nodes():
			if not is_done(n):
				out.append(n)
	return out


func levels_completed_in_run() -> int:
	"""Levels (not shops) finished so far this run. 0 outside a run."""
	if not run_active:
		return 0
	var n := 0
	for node_id in path_history:
		if not is_shop_node(node_id):
			n += 1
	return n


func has_won_run() -> bool:
	return current_node_id == END_ID


# ---------- Choosing & playing a node ----------

## True while playing one of the map's middle levels - not the top node
## (tutorial / level_0) or the bottom one (the final level), and not a shop.
## level_0 checks this: on a middle node it plays WavePool.WAVE_COUNT random
## waves from the waves/ folder and then its boss (levels/level_0.gd). (The
## middle dylan-row nodes use levels/badger_level.gd, which always does.)
## False outside a run (e.g. a level started from the Test menu).
func uses_wave_pool() -> bool:
	return pending_node_id >= 0 and pending_node_id != START_ID and pending_node_id != END_ID \
		and not is_shop_node(pending_node_id)


var _start_scene := ""   # what this run's first node is playing


func select_and_play(node_id: int) -> void:
	pending_node_id = node_id
	if is_shop_node(node_id):
		GameShell.change_scene(SHOP_SCENE)
	else:
		var scene := get_level_scene(node_id)
		if node_id == START_ID:
			_start_scene = scene
		GameShell.change_scene(scene)


# ---------- Level/shop outcome hooks ----------
# on_level_won() is called both from base_level.gd (a level was cleared) and
# from levels/shop.gd (the player left the shop) - either way, the pending
# node is now "completed" and the player goes back to the overworld to pick
# their next stop.

func on_level_won() -> void:
	current_node_id = pending_node_id
	pending_node_id = -1
	if not path_history.has(current_node_id):
		path_history.append(current_node_id)
	if current_node_id == START_ID:
		# If it was an ability's tutorial, the next ability can be bought now.
		for ability in ABILITY_TUTORIALS:
			if ABILITY_TUTORIALS[ability] == _start_scene and not is_ability_tutorial_done(ability):
				ability_tutorials_done.append(ability)
				save_game()
	if current_node_id == END_ID:
		add_stat("runs_won")
	_check_full_boxes()
	if _stats_dirty:
		save_game()
	GameShell.change_scene("res://levels/overworld.tscn")


func on_level_lost() -> void:
	reset_run()
	GameShell.change_scene("res://levels/title_screen.tscn")
