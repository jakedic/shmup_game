# level_0.gd
#
# (Moved here from levels/a_test.gd on 2026-11-06 - a_test is now for small
# one-off tests.)
#
# Practice run of the tutorial: the same waves as levels/tutorial.gd (it
# reuses them - edit a wave there and it changes here too), but with no
# dialogue, no tutorial cards, no missions and nothing that holds the level
# up. Every ability is on from the start, and it plays straight through to
# the end without ever stopping to wait for the player.
#
# Waves played (see _ready() and RANDOM WAVES): RANDOM_WAVE_COUNT (6) waves
# picked at random each run from intro (dodging), 1 (jump walls + ring),
# 2 (shooting), 3 (mixed drops to absorb), 6a + 6b (final exam, split in
# two), then the rainbow astroid boss (enemies/boss_rainbow_astroid.tscn)
# Left out: 3b (the green target bubbles), 5a-5c (the bubble-power missions)
# and 7 (the outro, which is only dialogue).
#
# How it gets there, by switching off pieces of TutorialLevel:
#   - talk() / ask() / say() / show_info() do nothing
#   - begin_challenge() does nothing, so there's no right-panel mission and
#     no wave ever repeats
#   - wave 3 sends its drops for PRACTICE_MIXED_DROP_SECONDS instead of
#     waiting for an absorb
#   - nothing stops partway down the screen and waits to be shot
#
# On top of the waves, every SHIP_DROP_INTERVAL seconds one ship comes down
# the screen (see SHIP DROPS below): a random gray bee, hive or flower, or -
# COLORED_SHIP_CHANCE of the time - the full-color version with all its
# normal behavior (bee dive, hive stop-and-fire, flower laser). The drops stop
# once the boss arrives (it has its own drops), so the level can end once
# it's beaten.
#
# The badger boss test that used to live here is now levels/boss_test.gd.
extends TutorialLevel

# How long wave 3 sends its drops for.
const PRACTICE_MIXED_DROP_SECONDS := 21.0
# The boss comes in this many seconds after the last random wave ends (or
# sooner if the screen is cleared first).
const BOSS_ARRIVAL_GAP := 6.0
const BOSS_RAINBOW_ASTROID := preload("res://enemies/boss_rainbow_astroid.tscn")


# --- RANDOM WAVES ---
# Each run picks RANDOM_WAVE_COUNT waves at random from RANDOM_WAVE_POOL, then
# the boss. Every wave in the pool is ~26-30s long and ends on its own timer,
# so they can come in any order.
const RANDOM_WAVE_COUNT := 6
# true = a wave can come up more than once in a run (never twice in a row).
# false = each wave at most once (with 6 in the pool, that's a shuffled order).
const RANDOM_WAVES_CAN_REPEAT := true
# Gap after 6b's last spawn before the next wave (keeps it ~28s like the others).
const WAVE_6B_END_GAP := 6.0

var _picked_waves: Array[Callable] = []


# Played as one of the overworld's middle levels (GameProgress.uses_wave_pool()):
# WavePool.WAVE_COUNT random waves from the waves/ folder, then the boss,
# instead of the practice waves below.
var _pool_picks: Array = []


func _ready() -> void:
	super._ready()   # TutorialLevel's setup (health refills, signal hookups, next_level)
	if GameProgress.uses_wave_pool():
		_pool_picks = WavePool.pick(WavePool.WAVE_COUNT)
		print("level_0 (wave pool) waves this run: ", _pool_picks)
		waves = []
		for i in _pool_picks.size():
			waves.append(_pool_wave)
		waves.append(_wave_boss)
		max_waves = waves.size()
		return
	# Swap in the practice wave list. Waves don't start until the start
	# button, so replacing the list here is safe.
	_pick_random_waves()
	waves = []
	for i in RANDOM_WAVE_COUNT:
		waves.append(_random_wave)
	waves.append(_wave_boss)
	max_waves = waves.size()


## The waves the random picks come from.
func _random_wave_pool() -> Array[Callable]:
	return [_wave_intro, _wave_1, _wave_2, _wave_3, _wave_6a, _wave_6b]


func _pick_random_waves() -> void:
	var pool := _random_wave_pool()
	_picked_waves.clear()
	if RANDOM_WAVES_CAN_REPEAT:
		for i in RANDOM_WAVE_COUNT:
			var choices := pool.duplicate()
			if not _picked_waves.is_empty() and choices.size() > 1:
				choices.erase(_picked_waves.back())   # no wave twice in a row
			_picked_waves.append(choices.pick_random())
	else:
		pool.shuffle()
		for i in mini(RANDOM_WAVE_COUNT, pool.size()):
			_picked_waves.append(pool[i])
		if _picked_waves.size() < RANDOM_WAVE_COUNT:
			push_warning("level_0: RANDOM_WAVE_COUNT is bigger than the wave pool - only %d waves before the boss" % _picked_waves.size())
	print("level_0 waves this run: ", _picked_waves.map(func(w: Callable): return w.get_method()))


## Every slot before the boss runs this: it plays whichever wave was picked
## for this slot. The last one before the boss gets BOSS_ARRIVAL_GAP seconds
## of breathing room before the boss comes in.
func _random_wave() -> void:
	var slot: int = current_wave
	if slot >= _picked_waves.size():
		return   # (only if the pool was too small - see _pick_random_waves())
	await _picked_waves[slot].call()
	if slot == _picked_waves.size() - 1:
		next_wave_after_last_spawn(BOSS_ARRIVAL_GAP)


## Wave pool slot: plays this slot's wave from the waves/ folder. The last
## one before the boss gets BOSS_ARRIVAL_GAP seconds before the boss comes in.
func _pool_wave() -> void:
	var slot: int = current_wave
	await WavePool.play(self, _pool_picks[slot])
	if slot == _pool_picks.size() - 1:
		next_wave_after_last_spawn(BOSS_ARRIVAL_GAP)


## Wave 6 is split in two here so every wave is about the same length
## (~26-30s). 6a = the final exam's dodge/shoot + jump sections (~29s). Its
## spawns are all in by the time it returns, so the next wave comes in right
## away.
func _wave_6a() -> void:
	await _wave_6_dodge_and_jump()
	next_wave_after_last_spawn(0.0)


## 6b = the final exam's bombs section (~22s of spawns), with a timer on the
## end. Without it, the wave only ends once the screen is empty - and the
## ship drops would keep that from happening.
func _wave_6b() -> void:
	await _wave_6_bombs()
	next_wave_after_last_spawn(WAVE_6B_END_GAP)


## Last wave: the rainbow astroid boss. The level ends once it (and anything
## it left on screen) is gone.
func _wave_boss() -> void:
	var boss = BOSS_RAINBOW_ASTROID.instantiate()
	add_child(boss)
	boss.start()


# --- Everything on, no dialogue, no missions ---

## Unlike the tutorial, running out of health here is a game over.
func _prevents_death() -> bool:
	return false


## Unlike the tutorial, absorbing and the bubble abilities have to be bought.
func all_abilities_unlocked() -> bool:
	return false


## Unlike the tutorial, this level has missions.
func has_missions() -> bool:
	return true


func _set_abilities(_can_shoot: bool, _can_jump: bool, _can_absorb: bool) -> void:
	if player:
		player.shoot_enabled = true
		player.jump_enabled = true
		player.absorb_enabled = true


func talk(_lines, _options: Dictionary = {}) -> void:
	pass


func ask(_text: String, _choices: Array, _options: Dictionary = {}) -> int:
	return 0


func say(_text: String, _options: Dictionary = {}) -> void:
	pass


func show_info(_config: Dictionary) -> void:
	pass


func begin_challenge(_config: Dictionary) -> void:
	pass   # no missions - _challenge stays empty, so waves never repeat


func show_challenge() -> void:
	pass


# --- No stopgaps ---

## Nothing parks partway down the screen waiting to be shot.
func spawn_drift_wave(config: Dictionary) -> void:
	var c := config.duplicate()
	c.erase("stop_percent")
	super.spawn_drift_wave(c)


func _mixed_drops_time_limit() -> float:
	return PRACTICE_MIXED_DROP_SECONDS


# --- SHIP DROPS ---

const SHIP_DROP_INTERVAL := 10.0     # seconds between ships
const COLORED_SHIP_CHANCE := 0.20    # chance a ship is the full-color version instead of gray
const SHIP_DROP_LANE_MIN := 0.15     # how far across the top edge a ship can come in (0-1)
const SHIP_DROP_LANE_MAX := 0.85

enum ShipKind { BEE, HIVE, FLOWER }


## Called by BaseLevel.new_game() once the start button is pressed.
func game_started():   # no return type, to match BaseLevel's
	super.game_started()
	_ship_drop_loop()


func _ship_drop_loop() -> void:
	while is_inside_tree() and playing:
		await wait(SHIP_DROP_INTERVAL)   # pause-aware
		if not is_inside_tree() or not playing or _last_wave_done():
			return
		_drop_random_ship()


## True once the final wave (the boss) has started - no more drops after
## that, or the screen would never empty and the level would never end.
func _last_wave_done() -> bool:
	return current_wave >= max_waves - 1 and not _wave_running and _pending_spawns <= 0


func _drop_random_ship() -> void:
	var kind: int = [ShipKind.BEE, ShipKind.HIVE, ShipKind.FLOWER].pick_random()
	var lane := randf_range(SHIP_DROP_LANE_MIN, SHIP_DROP_LANE_MAX)
	if randf() < COLORED_SHIP_CHANCE:
		_drop_colored_ship(kind, lane)
	else:
		_drop_gray_ship(kind, lane)


## Gray ships just drift straight down (same speeds as the tutorial's).
func _drop_gray_ship(kind: int, lane: float) -> void:
	match kind:
		ShipKind.BEE:
			spawn_drift_wave({"enemy": GRAY_BEE, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 30})
		ShipKind.HIVE:
			spawn_drift_wave({"enemy": GRAY_HIVE, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 25})
		ShipKind.FLOWER:
			spawn_drift_wave({"enemy": GRAY_FLOWER, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 20})


## Full-color ships use their normal spawn patterns, so they keep all their
## behavior: the bee's dive and loop, the hive's stop-shake-fire, the
## flower's swaying fall and laser.
func _drop_colored_ship(kind: int, lane: float) -> void:
	match kind:
		ShipKind.BEE:
			spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane})
		ShipKind.HIVE:
			spawn_hive_wave({"enemy": ENEMY_HIVE, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane})
		ShipKind.FLOWER:
			spawn_flower_wave({"enemy": FLOWER, "start_percent": lane})
