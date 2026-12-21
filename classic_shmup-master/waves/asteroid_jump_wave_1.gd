# asteroid_jump_wave_1.gd
#
# Jumping wave (moved here from the tutorial's wave 1, levels/tutorial.gd
# _wave_1(), on 2026-12-20). Three full-width lines of small astroids with no
# gap (0s, 2.5s, 5s - you have to jump them), two diagonal astroid walls
# (9s from the top right, 12s from the top left), then an astroid ring at 16s.
# The ring's astroids are in the "wave_1_ring" group.
#
# Ending: this only spawns, so on its own the next wave starts once the
# screen is clear. The tutorial (and level_0) instead end it early once only
# a quarter of the ring is still on screen - that part stays in tutorial.gd.
#
# Used by: the tutorial's wave 1 and level_0 (both through tutorial.gd).
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function and put it in the level's waves
# list.
#
#     func _wave_asteroid_jump_1() -> void:
#         AsteroidJumpWave1.run(self)
#
#     waves = [..., _wave_asteroid_jump_1, ...]
#
# The spawn calls are the same as they were in the tutorial, just with
# "level." in front - they still go through the level's own spawn functions,
# so a level that changes those (level_0 drops stop_percent) changes these too.
class_name AsteroidJumpWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL


static func run(level: SquadWaveLevel) -> void:
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.1, "end_side": Side.BOTTOM, "end_percent": 0.1, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.3, "end_side": Side.BOTTOM, "end_percent": 0.3, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.4, "end_side": Side.BOTTOM, "end_percent": 0.4, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.6, "end_side": Side.BOTTOM, "end_percent": 0.6, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.7, "end_side": Side.BOTTOM, "end_percent": 0.7, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 45, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.9, "end_side": Side.BOTTOM, "end_percent": 0.9, "speed": 45, "start_delay": 0.0})

	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.1, "end_side": Side.BOTTOM, "end_percent": 0.1, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.3, "end_side": Side.BOTTOM, "end_percent": 0.3, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.4, "end_side": Side.BOTTOM, "end_percent": 0.4, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.6, "end_side": Side.BOTTOM, "end_percent": 0.6, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.7, "end_side": Side.BOTTOM, "end_percent": 0.7, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 45, "start_delay": 2.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.9, "end_side": Side.BOTTOM, "end_percent": 0.9, "speed": 45, "start_delay": 2.5})

	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.1, "end_side": Side.BOTTOM, "end_percent": 0.1, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.3, "end_side": Side.BOTTOM, "end_percent": 0.3, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.4, "end_side": Side.BOTTOM, "end_percent": 0.4, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.6, "end_side": Side.BOTTOM, "end_percent": 0.6, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.7, "end_side": Side.BOTTOM, "end_percent": 0.7, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 45, "start_delay": 5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": 0.9, "end_side": Side.BOTTOM, "end_percent": 0.9, "speed": 45, "start_delay": 5})

	level.spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 55.0, "spacing": 18.0, "start_delay": 9.0})
	level.spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 55.0, "spacing": 18.0, "start_delay": 12.0})
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "speed": 55.0, "spacing": 18.0, "start_delay": 16.0, "group": "wave_1_ring"})
