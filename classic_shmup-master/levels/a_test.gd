# a_test.gd
#
# Back to the enemy showcase (2026-12-20) - a copy of levels/enemy_showcase.gd.
# (Between 2026-12-19 and 2026-12-20 a_test was used to build bee waves 1-2,
# hive waves 1-2 and flower waves 1-2, now in the waves/ folder.)
#
# Old vs. new enemies, cycling. Each round is one normal enemy
# (left lane) next to its "2" version (right lane), in this order, then
# back to the start:
#   1. bee + bee enemy 2      (enemies/enemy_bee_2.tscn - sniper)
#   2. hive + hive enemy 2    (enemies/enemy_hive_2.tscn - aimed fly swarm)
#   3. flower + flower enemy 2 (enemies/enemy_flower_2.tscn - root burst)
# The next round comes in NEXT_PAIR_DELAY seconds after both enemies of the
# current one are gone (shot, flown off, or blown up). To go back to the
# shop test, set
# SHOP_TEST to true.
#
# Tests run here so far:
#   3b  Bubbles (absorb the 3 green bubbles)          - done 2026-11-06
#   5a  Using Bubbles: Shoot (cosmic storm)
#   5b  Using Bubbles: Jump (armored mediums)
#   Rainbow astroid boss                              - done 2026-11-24
#   Two animated hives (performance check)            - done 2026-12-06
#   Endless hive squads                               - done 2026-12-07
#   Shop screen (5000 to spend)                       - done 2026-12-08
#   Endless 2-bee squads                              - done 2026-12-13
#   One bee + one bee enemy 2 (solos)                 - done 2026-12-13
#   One bee + bee enemy 2 with its new behavior       - done 2026-12-13
#   Endless 2-hive squads (again)                     - done 2026-12-13
#   One hive + one hive enemy 2 (solos)               - done 2026-12-13
#   One flower + one flower enemy 2                   - done 2026-12-13
#   One hive + one hive enemy 2 (aimed swarm)         - done 2026-12-13
#   Cycle: bees, hives, flowers (old + new each)      - CURRENT (2026-12-14)
#   + start with 8 random abilities kept for the run, to try the pause
#     menu's Abilities boxes (START_RANDOM_ABILITIES)  - CURRENT (2026-12-17)
#
# To go back to testing a tutorial wave, point _test_wave() at it again
# (e.g. `await _wave_5b()`).
extends TutorialLevel

const BOSS_RAINBOW_ASTROID := preload("res://enemies/boss_rainbow_astroid.tscn")

# Start already in the gray form (as if you'd just absorbed a gray bee) -
# only used if _test_wave() calls _start_in_gray_form().
const START_TRANSFORMED := true


# Shop test: skip the level and open the shop with this much to spend.
const SHOP_TEST := false
const SHOP_TEST_CURRENCY := 50000
const SHOP_SCENE := "res://levels/shop.tscn"

# Abilities menu test: start with this many DIFFERENT random power-ups kept
# for the run (as if picked at the end of earlier levels), each at level 1.
# Any run power-ups from before are wiped first, so restarting a_test doesn't
# stack more on. 0 = off. With Options "Limit active abilities" on, the
# first ones fill the ability boxes and the rest start benched.
const START_RANDOM_ABILITIES := 8


func _ready() -> void:
	if SHOP_TEST:
		Stats.clear_currency()
		Stats.add_currency(SHOP_TEST_CURRENCY)
		GameShell.change_scene.call_deferred(SHOP_SCENE)
		return
	super._ready()   # TutorialLevel sets up the full wave list + challenge hooks...
	waves = [_test_wave]   # ...then swap in just this test
	max_waves = waves.size()
	if START_RANDOM_ABILITIES > 0:
		_grant_random_abilities(START_RANDOM_ABILITIES)


## Abilities menu test (START_RANDOM_ABILITIES): wipe the run's power-ups and
## keep `count` different random ones for the run instead. Draws from what
## the player could normally get (same pool as the shop), topped up from
## every power-up if that's too few.
func _grant_random_abilities(count: int) -> void:
	Stats.clear_run_modifiers()
	var pool: Array = PlayerPowerUps.get_all_available_powerups()
	pool.shuffle()
	var extra: Array = PlayerPowerUps.get_every_powerup()
	extra.shuffle()
	pool.append_array(extra)
	var picked: Array = []
	for powerup in pool:
		if picked.size() >= count:
			break
		var id := String(powerup.get("id", ""))
		if id == "" or picked.has(id) or powerup.get("retired", false):
			continue
		picked.append(id)
		PlayerPowerUps.grant_for_run(id)
	# Past the box limit, the extras are still switched on at this point -
	# bench them now (same as the Abilities menu does when it opens).
	if GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		Stats.sync_active_slots()
	print("enemy_showcase: started with abilities ", picked)


# Seconds between one pair leaving and the next pair appearing.
const NEXT_PAIR_DELAY := 1.0


func _test_wave() -> void:
	_set_abilities(true, true, true)   # shoot, jump and absorb all on
	clear_challenge()                  # no mission panel for this test
	# Never returns, so the wave (and the level) never ends.
	var rounds := [_round_bees, _round_hives, _round_flowers]
	var i := 0
	while is_inside_tree():
		await rounds[i].call()
		await _wait_for_clear_screen()
		if not is_inside_tree():
			return
		await wait(NEXT_PAIR_DELAY)
		i = (i + 1) % rounds.size()


## Normal bee (solo dive, left lane) + bee enemy 2 (right lane).
func _round_bees() -> void:
	spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": LANE_LEFT, "end_side": Side.BOTTOM, "end_percent": LANE_LEFT})
	spawn_bee_2_wave({"start_percent": LANE_RIGHT})


## Normal hive (left lane) + hive enemy 2 (right lane), both solo creeps.
func _round_hives() -> void:
	spawn_hive_solo(ENEMY_HIVE, _side_point(Side.TOP, LANE_LEFT), _side_point(Side.BOTTOM, LANE_LEFT))
	spawn_hive_solo(ENEMY_HIVE_2, _side_point(Side.TOP, LANE_RIGHT), _side_point(Side.BOTTOM, LANE_RIGHT))


## Normal flower (left lane) + flower enemy 2 (right lane).
func _round_flowers() -> void:
	spawn_flower_wave({"enemy": FLOWER, "start_percent": LANE_LEFT})
	spawn_flower_wave({"enemy": FLOWER_2, "start_percent": LANE_RIGHT})


## Waits until no enemies are left on screen (every enemy scene is in the
## "enemies" group).
func _wait_for_clear_screen() -> void:
	await wait(0.1)
	while is_inside_tree() and not get_tree().get_nodes_in_group("enemies").is_empty():
		await wait(0.25)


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
