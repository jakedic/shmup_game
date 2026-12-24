# orange_drift_hive.gd
#
# The orange hive in full color, but with the gray ships' movement: it only drifts
# slowly straight down (gray_enemy.gd) and never attacks. Absorbing it gives the
# orange form, like a normal hive.
#
# orange_drift_hive.tscn inherits enemy_hive.tscn and only swaps the script. Spawn it
# like a gray ship: spawn_drift_wave() or launch(start, end, speed).
extends "res://enemies/gray_enemy.gd"


func _apply_greyscale() -> void:
	pass   # keeps its color


func get_enemy_type():
	return 'hive'
