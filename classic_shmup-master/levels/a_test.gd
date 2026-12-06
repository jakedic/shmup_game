# a_test.gd
#
# Scratch level for small, one-off tests. (The full tutorial practice run that
# used to live here moved to levels/level_0.gd on 2026-11-06.)
#
# CURRENT TEST: two hive enemies (enemies/enemy_hive.tscn, now using the
# animated beehive sprite in enemies/anim/hive_frames.tres) doing their normal
# solo march (enemies/hive_solo.gd), side by side - to check performance with
# the new animation. Clear both and the level ends (back to the Test menu).
#
# Tests run here so far:
#   3b  Bubbles (absorb the 3 green bubbles)          - done 2026-11-06
#   5a  Using Bubbles: Shoot (cosmic storm)
#   5b  Using Bubbles: Jump (armored mediums)
#   Rainbow astroid boss                              - done 2026-11-24
#   Two animated hives (performance check)            - CURRENT (2026-12-06)
#
# To go back to testing a tutorial wave, point _test_wave() at it again
# (e.g. `await _wave_5b()`).
extends TutorialLevel

const BOSS_RAINBOW_ASTROID := preload("res://enemies/boss_rainbow_astroid.tscn")

# Start already in the gray form (as if you'd just absorbed a gray bee) -
# only used if _test_wave() calls _start_in_gray_form().
const START_TRANSFORMED := true


func _ready() -> void:
	super._ready()   # TutorialLevel sets up the full wave list + challenge hooks...
	waves = [_test_wave]   # ...then swap in just this test
	max_waves = waves.size()


func _test_wave() -> void:
	_set_abilities(true, true, true)   # shoot, jump and absorb all on
	clear_challenge()                  # no mission panel for this test
	spawn_hive_wave({"enemy": ENEMY_HIVE, "start_side": Side.TOP, "start_percent": 0.3, "end_side": Side.BOTTOM, "end_percent": 0.3})
	spawn_hive_wave({"enemy": ENEMY_HIVE, "start_side": Side.TOP, "start_percent": 0.7, "end_side": Side.BOTTOM, "end_percent": 0.7})


## Same end result as absorbing a gray bee, minus the beam / hitstop.
func _start_in_gray_form() -> void:
	if not player or player.current_form != 'default':
		return
	player.current_form = 'gray'
	player.transform_gray()
	GameShell.multiplier_on_ability_gained()
