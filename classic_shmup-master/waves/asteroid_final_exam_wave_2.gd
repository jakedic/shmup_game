# asteroid_final_exam_wave_2.gd
#
# Final exam, second half (~22s of spawns) (moved here from the tutorial's
# wave 6, levels/tutorial.gd _wave_6_bombs(), on 2026-12-20). Four diagonal
# astroid walls (alternating corners, 6s apart), four medium astroids sweeping
# through and two gray flowers to absorb.
#
# Ending: this only spawns, so on its own the next wave starts once the
# screen is clear. level_0 adds a 6s timer after the last spawn (its ship
# drops would keep the screen from ever clearing).
#
# Used by: the tutorial's wave 6 and level_0's wave 6b (both through
# tutorial.gd).
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function and put it in the level's waves
# list.
#
#     func _wave_asteroid_final_exam_2() -> void:
#         AsteroidFinalExamWave2.run(self)
#
#     waves = [..., _wave_asteroid_final_exam_2, ...]
#
# The spawn calls are the same as they were in the tutorial, just with
# "level." in front - they still go through the level's own spawn functions,
# so a level that changes those (level_0 drops stop_percent) changes these too.
class_name AsteroidFinalExamWave2
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM
const GRAY_FLOWER := SquadWaveLevel.GRAY_FLOWER


static func run(level: SquadWaveLevel) -> void:
	# --- 3. Bombs ---
	# Walls + medium astroids sweeping through while the bomb rings sit there.
	for i in 4:
		var corner: String = "top_left" if i % 2 == 0 else "top_right"
		level.spawn_diagonal_astroid_wall({"from_corner": corner, "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 4.0 + i * 6.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.15, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 30, "start_delay": 1.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.85, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 30, "start_delay": 7.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 30, "start_delay": 13.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 30, "start_delay": 19.0})
	# Two gray flowers to absorb.
	level.spawn_drift_wave({"enemy": GRAY_FLOWER, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 20, "start_delay": 5.0})
	level.spawn_drift_wave({"enemy": GRAY_FLOWER, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 20, "start_delay": 15.0})
