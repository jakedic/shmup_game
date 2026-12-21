# asteroid_final_exam_wave_1.gd
#
# Final exam, first half (~29s) (moved here from the tutorial's wave 6,
# levels/tutorial.gd _wave_6_dodge_and_jump(), on 2026-12-20).
#   1. Dodge + shoot (11s): five lines of small astroids with a gap, two
#      medium astroids and a gray hive down the left.
#   2. Jump (18s): two diagonal astroid walls, two gray bees, then a big
#      astroid ring with a bomb ring falling in its middle.
# It waits through both sections, so all its spawns are in when it returns -
# call it with await.
#
# Used by: the tutorial's wave 6 and level_0's wave 6a (both through
# tutorial.gd).
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function and put it in the level's waves
# list.
#
#     func _wave_asteroid_final_exam_1() -> void:
#         await AsteroidFinalExamWave1.run(self)
#
#     waves = [..., _wave_asteroid_final_exam_1, ...]
#
# The spawn calls are the same as they were in the tutorial, just with
# "level." in front - they still go through the level's own spawn functions,
# so a level that changes those (level_0 drops stop_percent) changes these too.
class_name AsteroidFinalExamWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM
const GRAY_HIVE := SquadWaveLevel.GRAY_HIVE
const GRAY_BEE := SquadWaveLevel.GRAY_BEE
const FORMATION_ENTRY_MARGIN := SquadWaveLevel.FORMATION_ENTRY_MARGIN


static func run(level: SquadWaveLevel) -> void:
	# --- 1. Dodge + shoot ---
	var gaps := [0.5, 0.3, 0.7, 0.2, 0.8]
	for row in gaps.size():
		for lane in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]:
			if absf(lane - gaps[row]) < 0.15:
				continue   # leave a gap for the ship
			level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 45, "start_delay": row * 2.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.6, "speed": 30, "start_delay": 3.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.4, "speed": 30, "start_delay": 6.0})
	# Gray hive down the left side, right after the second medium astroid.
	level.spawn_drift_wave({"enemy": GRAY_HIVE, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 25, "start_delay": 8.5})
	await level.wait(11.0)

	# --- 2. Jump ---
	level.spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 0.0})
	level.spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 5.0})
	# Two gray bees drifting down with the walls.
	level.spawn_drift_wave({"enemy": GRAY_BEE, "start_side": Side.TOP, "start_percent": 0.75, "end_side": Side.BOTTOM, "end_percent": 0.75, "speed": 25, "start_delay": 1.0})
	level.spawn_drift_wave({"enemy": GRAY_BEE, "start_side": Side.TOP, "start_percent": 0.25, "end_side": Side.BOTTOM, "end_percent": 0.25, "speed": 25, "start_delay": 6.0})
	# Big astroid ring with a bomb ring in its middle. Same start point, speed
	# and start_delay, so the bomb ring stays centered as they fall together;
	# keep_moving means it never stops and just leaves off the bottom.
	var big_ring_radius: float = level.get_viewport_rect().size.x * 0.5 - 10.0
	var ring_speed := 45.0
	var ring_delay := 10.0
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "radius": big_ring_radius, "speed": ring_speed, "spacing": 18.0, "start_delay": ring_delay})
	level.spawn_bomb_ring({"center_percent": 0.5, "speed": ring_speed, "start_delay": ring_delay, "keep_moving": true, "start_y": -big_ring_radius - FORMATION_ENTRY_MARGIN})
	await level.wait(18.0)
