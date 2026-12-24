# yellow_drift_bee.gd
#
# The yellow bee in full color, but with the gray ships' movement: it only drifts
# slowly straight down (gray_enemy.gd) - no dives, loops, squads or shooting.
# Absorbing it gives the yellow form, like a normal bee.
#
# yellow_drift_bee.tscn inherits enemy_yellow.tscn and only swaps the script.
# Spawn it like a gray ship: spawn_drift_wave() or launch(start, end, speed).
extends "res://enemies/gray_enemy.gd"


func _apply_greyscale() -> void:
	pass   # keeps its color


func get_enemy_type():
	return 'yellow'
