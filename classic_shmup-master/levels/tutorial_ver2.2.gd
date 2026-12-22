# tutorial_ver2.2.gd
#
# Empty for now (2026-12-22) - a blank level to build the next tutorial
# version in. The player, HUD, background and pause menu work, but nothing
# spawns and the level never ends on its own (quit from the pause menu).
#
# To start filling it: delete everything under _ready(), and list the wave
# functions in `waves` (see levels/tutorial_ver2.1.gd for a full example).
extends TutorialLevel


func _ready() -> void:
	super._ready()   # TutorialLevel's setup
	waves = []
	max_waves = 1


# Nothing to spawn...
func spawn_enemies() -> void:
	pass


# ...and with no enemies the level would otherwise end right away.
func handle_wave_completion() -> void:
	pass
