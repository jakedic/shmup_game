# hive_wave_1.gd
#
# A reusable hive wave, built in levels/a_test.gd (2026-12-20) and saved here
# so any level can drop it in. One wave (one run() call, ~34s if nothing's
# killed):
#   - Three shielded hives (spawn_hive_shielded_wave() - a hive with a row of
#     3 small astroids drifting ahead of it at a steady speed): left lane,
#     then the right lane HIVE_GAP later, then the middle HIVE_GAP after that.
#   - Once the last (middle) hive is LAST_HIVE_TRIGGER (30%) of the way down
#     the screen - or killed - two medium astroids, one on the left and one
#     on the right.
#   - HIVE_SQUAD_DELAY after that, a hive squad down the middle.
#   - Once that squad is MIDDLE_SQUAD_TRIGGER (50%) of the way down - or both
#     of its hives are killed - two more hive squads, left and right lanes.
#   - While they come down, a diagonal astroid wall from the top right
#     (WALL_1_DELAY after the squads), then one from the top left
#     (WALL_2_DELAY after the squads).
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function that AWAITS it - it waits
# between its spawns, and the wave only counts as running until run()
# returns - and put it in the level's waves list.
#
#     func _wave_hive_1() -> void:
#         await HiveWave1.run(self)
#
#     waves = [..., _wave_hive_1, ...]
#
# The spawn calls are the same as they were in the level, just with "level."
# in front - they still go through the level's own spawn functions.
class_name HiveWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const LANE_LEFT := SquadWaveLevel.LANE_LEFT
const LANE_CENTER := SquadWaveLevel.LANE_CENTER
const LANE_RIGHT := SquadWaveLevel.LANE_RIGHT
const ENEMY_HIVE := SquadWaveLevel.ENEMY_HIVE
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM

const HIVE_GAP := 3.5   # seconds between the shielded hives
const LAST_HIVE_TRIGGER := 0.3   # how far down the screen the last hive gets before the medium astroids come
const HIVE_SQUAD_DELAY := 2.0    # seconds from the medium astroids to the hive squad
const MIDDLE_SQUAD_TRIGGER := 0.5   # how far down the screen the middle squad gets before the side squads come
const WALL_1_DELAY := 2.0        # seconds from the side squads to the top-right astroid wall
const WALL_2_DELAY := 4.5        # seconds from the side squads to the top-left astroid wall


static func run(level: SquadWaveLevel) -> void:
	# Left
	level.spawn_hive_shielded_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_LEFT})
	# Right
	await level.wait(HIVE_GAP)
	level.spawn_hive_shielded_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_RIGHT})
	# Middle
	await level.wait(HIVE_GAP)
	var last_hive := level.spawn_hive_shielded_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_CENTER})

	# Wait until the middle hive is LAST_HIVE_TRIGGER of the way down the
	# screen, or it's killed.
	var trigger_y := level.get_viewport_rect().size.y * LAST_HIVE_TRIGGER
	while is_instance_valid(last_hive) and is_instance_valid(last_hive._enemy) \
			and last_hive._enemy.is_alive and last_hive._enemy.global_position.y < trigger_y:
		await level.wait(0.1)

	# Two medium astroids, left and right
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.2, "speed": 30})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.8, "speed": 30})

	# Hive squad down the middle
	await level.wait(HIVE_SQUAD_DELAY)
	var middle_squad := level.spawn_hive_squad_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_CENTER})

	# Wait until the middle squad is MIDDLE_SQUAD_TRIGGER of the way down the
	# screen (its lowest hive), or both of its hives are killed.
	var squad_trigger_y := level.get_viewport_rect().size.y * MIDDLE_SQUAD_TRIGGER
	while true:
		var lowest := -INF
		if is_instance_valid(middle_squad):
			for hive in middle_squad._members:
				if is_instance_valid(hive) and hive.is_alive:
					lowest = maxf(lowest, hive.global_position.y)
		if lowest == -INF or lowest >= squad_trigger_y:
			break
		await level.wait(0.1)

	# Two more hive squads, left and right
	level.spawn_hive_squad_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_LEFT})
	level.spawn_hive_squad_wave({"enemy": ENEMY_HIVE, "start_percent": LANE_RIGHT})

	# Diagonal astroid walls while they come down: top right, then top left
	level.spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 55.0, "spacing": 18.0, "start_delay": WALL_1_DELAY})
	level.spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 55.0, "spacing": 18.0, "start_delay": WALL_2_DELAY})
