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
#                    [0] tutorial / level_0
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

# node id -> level scene (node 0 is decided by get_level_scene(); shops use
# SHOP_SCENE instead).
const NODE_SCENES := {
	1: LEVEL_0_SCENE,
	3: LEVEL_0_SCENE,
	4: DYLAN_SCENE,
	6: DYLAN_SCENE,
	7: DYLAN_SCENE,
}
const SHOP_NODES := [2, 5]
const SHOP_SCENE := "res://levels/shop.tscn"

# The first node of every run plays the Tutorial (its opening dialogue lets
# the player choose to play it or skip to level_0)...
const FIRST_LEVEL_SCENE := "res://levels/tutorial.tscn"
# ...unless the save says the player has already finished the tutorial or
# chose to skip it - then the first node goes straight to level_0 (see
# get_level_scene()).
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
# Medals from completing level missions (levels/missions.gd). Kept across
# runs; only New Game resets them.
var medals: int = 0
# Permanent upgrades bought with medals (upgrades.gd): upgrade id -> level.
var upgrade_levels: Dictionary = {}
# Extra requirements upgrades can ask for on top of medals (e.g. secondary
# missions - see upgrades.gd). Ids of the ones completed. None exist yet.
var completed_requirements: Array = []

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


# ---------- Save game ----------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SAVE_SECTION, "tutorial_seen", tutorial_seen)
	cfg.set_value(SAVE_SECTION, "medals", medals)
	cfg.set_value(SAVE_SECTION, "upgrades", upgrade_levels)
	cfg.set_value(SAVE_SECTION, "requirements_done", completed_requirements)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Couldn't save the game to %s (error %d)" % [SAVE_PATH, err])


func load_game() -> void:
	tutorial_seen = false
	medals = 0
	upgrade_levels = {}
	completed_requirements = []
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		upgrade_levels = cfg.get_value(SAVE_SECTION, "upgrades", {})
		completed_requirements = cfg.get_value(SAVE_SECTION, "requirements_done", [])
		tutorial_seen = bool(cfg.get_value(SAVE_SECTION, "tutorial_seen", false))
		medals = int(cfg.get_value(SAVE_SECTION, "medals", 0))
	medals_changed.emit(medals)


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


func add_medals(count: int = 1) -> void:
	"""A level mission was completed. Saved right away."""
	if count <= 0:
		return
	medals += count
	medals_changed.emit(medals)
	save_game()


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
	(which opens on the tutorial's dialogue, where the player can choose to
	play it or skip it)."""
	tutorial_seen = false
	medals = 0
	upgrade_levels = {}
	completed_requirements = []
	medals_changed.emit(medals)
	Stats.clear_progression()
	start_new_run()
	save_game()


func continue_game() -> void:
	"""Title screen Continue: start a run with the saved progress kept."""
	load_game()
	start_new_run()


func _build_graph() -> void:
	"""Works out which nodes are next to each other. A node in a 3-wide row
	sits in column 0, 1 or 2; a node alone in its row sits in the middle
	column but touches every node in the rows above and below it. Two nodes
	are neighbors when they're side by side in the same row, or in rows
	next to each other and either straight above/below or diagonal (columns
	at most 1 apart), or one of them is alone in its row."""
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
		return absi(_column(a) - _column(b)) == 1
	if absi(row_a - row_b) != 1:
		return false
	if LAYERS[row_a].size() == 1 or LAYERS[row_b].size() == 1:
		return true
	return absi(_column(a) - _column(b)) <= 1   # straight up/down or diagonal


func _column(node_id: int) -> int:
	var row: Array = LAYERS[get_layer_of(node_id)]
	return 1 if row.size() == 1 else row.find(node_id)


func all_nodes() -> Array:
	var out: Array = []
	for row in LAYERS:
		out.append_array(row)
	return out


# ---------- Run lifecycle ----------

func start_new_run() -> void:
	current_node_id = -1
	pending_node_id = -1
	path_history.clear()
	run_active = true
	run_health_fraction = -1.0
	# A fresh run always starts with no carried-forward power-ups or shop
	# currency, even if the player quit out mid-run last time without losing.
	Stats.clear_run_modifiers()
	Stats.clear_currency()


func reset_run() -> void:
	current_node_id = -1
	pending_node_id = -1
	path_history.clear()
	run_active = false
	run_health_fraction = -1.0
	# Losing wipes out any power-ups chosen to carry forward this run, and
	# any unspent shop currency - only a completed level's choice/currency
	# survives, and only until the run itself ends.
	Stats.clear_run_modifiers()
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
	return _neighbors.get(node_id, [])


func get_level_scene(node_id: int) -> String:
	if node_id == START_ID:
		return FIRST_LEVEL_AFTER_TUTORIAL if tutorial_seen else FIRST_LEVEL_SCENE
	return NODE_SCENES.get(node_id, DYLAN_SCENE)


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

func select_and_play(node_id: int) -> void:
	pending_node_id = node_id
	if is_shop_node(node_id):
		GameShell.change_scene(SHOP_SCENE)
	else:
		GameShell.change_scene(get_level_scene(node_id))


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
	GameShell.change_scene("res://levels/overworld.tscn")


func on_level_lost() -> void:
	reset_run()
	GameShell.change_scene("res://levels/title_screen.tscn")
