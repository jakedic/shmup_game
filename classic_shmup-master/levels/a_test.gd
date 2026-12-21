# a_test.gd
#
# Scratch level for small, one-off tests. (The full tutorial practice run that
# used to live here moved to levels/level_0.gd on 2026-11-06; the old/new
# enemy cycling test and the random-abilities start moved to
# levels/enemy_showcase.gd on 2026-12-19. Bee waves 1 and 2, hive waves 1
# and 2 and flower wave 1, built here on 2026-12-20, now live in the waves/
# folder.)
#
# CURRENT (2026-12-20): flower wave 1 - edit it in waves/flower_wave_1.gd;
# this level just plays it.
extends TutorialLevel


func _ready() -> void:
	super._ready()   # TutorialLevel sets up the full wave list + challenge hooks...
	waves = [_wave_flower_1]   # ...then swap in this level
	max_waves = waves.size()


func _wave_flower_1() -> void:
	_set_abilities(true, true, true)   # shoot, jump and absorb all on
	clear_challenge()                  # no tutorial challenge box
	await FlowerWave1.run(self)


## Unlike the tutorial, running out of health here is a game over.
func _prevents_death() -> bool:
	return false


## Unlike the tutorial, this level has missions.
func has_missions() -> bool:
	return true
