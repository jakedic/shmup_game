# a_test.gd
#
# Scratch level for small, one-off tests. (The full tutorial practice run that
# used to live here moved to levels/level_0.gd on 2026-11-06.)
#
# CURRENT TEST: an endless stream of hive squads (enemies/hive_squad.gd - two
# hives that merge, shake and fire an 8-way honey wall volley). As soon as one
# squad is gone (killed or off the bottom), the next comes in from the top
# center, forever - the level never ends; quit from the pause menu.
#
# Tests run here so far:
#   3b  Bubbles (absorb the 3 green bubbles)          - done 2026-11-06
#   5a  Using Bubbles: Shoot (cosmic storm)
#   5b  Using Bubbles: Jump (armored mediums)
#   Rainbow astroid boss                              - done 2026-11-24
#   Two animated hives (performance check)            - done 2026-12-06
#   Endless hive squads                               - CURRENT (2026-12-07)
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


# Seconds between one hive squad leaving and the next one appearing.
const NEXT_SQUAD_DELAY := 1.0


func _test_wave() -> void:
	_set_abilities(true, true, true)   # shoot, jump and absorb all on
	clear_challenge()                  # no mission panel for this test
	# Never returns, so the wave (and the level) never ends.
	while is_inside_tree():
		var squad := spawn_hive_squad(ENEMY_HIVE, _side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER))
		await squad.tree_exited
		if not is_inside_tree():
			return
		await wait(NEXT_SQUAD_DELAY)


## Same end result as absorbing a gray bee, minus the beam / hitstop.
func _start_in_gray_form() -> void:
	if not player or player.current_form != 'default':
		return
	player.current_form = 'gray'
	player.transform_gray()
	GameShell.multiplier_on_ability_gained()
