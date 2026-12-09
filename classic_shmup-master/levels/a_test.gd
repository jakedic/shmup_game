# a_test.gd
#
# Scratch level for small, one-off tests. (The full tutorial practice run that
# used to live here moved to levels/level_0.gd on 2026-11-06.)
#
# CURRENT TEST: the shop. Picking a_test in the Test menu goes straight to
# the shop screen (levels/shop.tscn) with SHOP_TEST_CURRENCY to spend;
# "Leave Shop" goes back to the Test menu. To go back to a wave test, set
# SHOP_TEST to false - _ready() then runs _test_wave() as before (currently
# the endless hive squads).
#
# Tests run here so far:
#   3b  Bubbles (absorb the 3 green bubbles)          - done 2026-11-06
#   5a  Using Bubbles: Shoot (cosmic storm)
#   5b  Using Bubbles: Jump (armored mediums)
#   Rainbow astroid boss                              - done 2026-11-24
#   Two animated hives (performance check)            - done 2026-12-06
#   Endless hive squads                               - done 2026-12-07
#   Shop screen (5000 to spend)                       - CURRENT (2026-12-08)
#
# To go back to testing a tutorial wave, point _test_wave() at it again
# (e.g. `await _wave_5b()`).
extends TutorialLevel

const BOSS_RAINBOW_ASTROID := preload("res://enemies/boss_rainbow_astroid.tscn")

# Start already in the gray form (as if you'd just absorbed a gray bee) -
# only used if _test_wave() calls _start_in_gray_form().
const START_TRANSFORMED := true


# Shop test: skip the level and open the shop with this much to spend.
const SHOP_TEST := true
const SHOP_TEST_CURRENCY := 50000
const SHOP_SCENE := "res://levels/shop.tscn"


func _ready() -> void:
	if SHOP_TEST:
		Stats.clear_currency()
		Stats.add_currency(SHOP_TEST_CURRENCY)
		GameShell.change_scene.call_deferred(SHOP_SCENE)
		return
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


## Unlike the tutorial, running out of health here is a game over.
func _prevents_death() -> bool:
	return false


## Unlike the tutorial, this level has missions.
func has_missions() -> bool:
	return true
