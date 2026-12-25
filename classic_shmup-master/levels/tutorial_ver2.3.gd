# tutorial_ver2.3.gd
#
# The tutorial that teaches bubbles: releasing, bouncing and absorbing one, then
# the power-up choice at the end of a level. The first level after buying Bubble
# Boons (GameProgress.ABILITY_TUTORIALS).
#
# _bubble_wave
#   1. Asteroids until 4x multiplier, then one gray ship to absorb (like 2.2).
#   2. Popup: press K to release a bubble. Only K closes it, and that releases it.
#   3. Bounce challenge: a popup, then nothing spawns until the bubble has bounced
#      off the ship BOUNCE_GOAL times.
#   4. Popup: get back to 4x and absorb the bubble for an upgrade. Asteroids
#      until 4x again. Absorbing the bubble ends this wave.
#   Losing the bubble goes back to 1, without the popups. Once the bounce
#   challenge is done it stays done.
# _random_wave (RANDOM_WAVE_COUNT times): level_0's asteroid waves, picked at random.
# Then a popup about the power-up choice at the end of a level, and the choice.
#
# Needs the option "Absorb bubble for power" on (it is by default).
extends TutorialLevel

const CHALLENGE_ABSORB_BUBBLE := "absorb_bubble"

# Asteroids: one falls every DROP_INTERVAL seconds, down a random lane.
const DROP_INTERVAL := 0.7
# The gray ship: straight down the middle, with "Absorb" and two arrows on it. A
# new one comes SHIP_RESPAWN_DELAY seconds after the last one is shot down or
# gets away, if the multiplier is still at 4x.
const SHIP_SPEED := 30.0            # px/s
const SHIP_RESPAWN_DELAY := 1.0
const TargetHint := preload("res://effects/target_hint.gd")

const CARD_DELAY := 1.0             # seconds from the bubble coming out / the last bounce to the next popup
const BOUNCE_GOAL := 5              # bounces off the ship in a row, without losing the bubble

# The asteroid waves level_0 picks from (ids in waves/wave_pool.gd). Each one comes
# up at most once.
const RANDOM_WAVE_COUNT := 4
const RANDOM_WAVE_IDS := [
	"asteroid_dodge", "asteroid_jump", "asteroid_shoot", "asteroid_absorb",
	"asteroid_final_exam_1", "asteroid_final_exam_2",
]

const RELEASE_CARD := {
	"title": "Bubbles",
	"video": "res://Art assets/Tutorial/bubble.ogv",
	"keys": [["K"]],
	"key_timeline": [["K", 0.85, 1.05]],
	"text": "While transformed, press K to release your transformation as a bubble. If it runs out first, a bubble is created automatically.",
	"close_action": "absorb",
	"prompt": "Press K to release a bubble",
}
# These two clips are cut from Jake's 2026-12-24 recording. Keep the text to about four
# lines (three with a key), or the card gets taller than the screen.
const BOUNCE_CARD := {
	"title": "Bounce Your Bubble",
	"video": "res://Art assets/Tutorial/bubble_bounce.ogv",
	"text": "Move your ship under the bubble to bounce it back up. If it falls off the bottom of the screen, it's gone! Bounce it 5 times in a row.",
}
const ABSORB_BUBBLE_CARD := {
	"title": "Absorb Your Bubble",
	"video": "res://Art assets/Tutorial/bubble_reabsorb.ogv",
	"keys": [["J", "K"]],
	"key_timeline": [["J", 0.15, 4.25], ["K", 4.75, 5.05]],
	"text": "Shoot your way back to 4x, then get close to your bubble and press K to absorb it. You'll get an upgrade that lasts after the transformation is gone!",
}
const CHOOSE_POWERUP_CARD := {
	"title": "Keep a Power-up",
	"text": "At the end of a level, you choose one of the power-ups you earned in it.\n\nThe one you pick stays with you for the rest of your run. You lose the others, so choose carefully!",
}

var _wave_picks: Array = []        # this play's random waves
var _bubble_absorbed := false      # the player got their upgrade - the bubble wave is done


const Upgrades := preload("res://upgrades.gd")

## The abilities the player has in this level (Upgrades.ability_unlocked()), also
## when it's started from the Test menu. No charging or popping, no bubble power-ups.
func taught_abilities() -> Array:
	return [Upgrades.ABSORB, Upgrades.BUBBLES]


func _ready() -> void:
	super._ready()   # TutorialLevel sets up its full wave list + challenge hooks...
	waves = [_bubble_wave]   # ...then swap in these
	_wave_picks = RANDOM_WAVE_IDS.duplicate()
	_wave_picks.shuffle()
	_wave_picks.resize(RANDOM_WAVE_COUNT)
	for i in RANDOM_WAVE_COUNT:
		waves.append(_random_wave)
	max_waves = waves.size()


func _bubble_wave() -> void:
	begin_challenge({
		"title": "Bubbles",
		"text": "Absorb an enemy ship at 4x multiplier, then press K to release a bubble. Move under the bubble to bounce it off your ship.",
		"challenge": "Bounce a bubble 5 times in a row",
		"kind": CHALLENGE_BUBBLE_BOUNCES,
		"target": BOUNCE_GOAL,
	})
	show_challenge()

	var show_release_card := true
	var show_absorb_card := true
	while is_inside_tree() and not _bubble_absorbed:
		# --- 1. Asteroids, then a ship to absorb ---
		_set_abilities(true, true, true)    # shooting, jumping and absorbing / bubbles (K)
		await _spawn_until_absorbed()
		if not is_inside_tree():
			return
		# The form has to run out here, even with the "Keep transformations" option on.
		player.transformation_timer.paused = false

		# --- 2. Release the bubble ---
		if show_release_card:
			show_release_card = false
			await wait(0.6)   # let the absorb and its flash play out
			await show_info(RELEASE_CARD)   # only K closes it...
			if not is_inside_tree():
				return
			_release_bubble()               # ...and that same press releases the bubble
			player.absorb_enabled = false   # no absorbing it before the bounce challenge is done
			await wait(CARD_DELAY)
			await show_info(BOUNCE_CARD)

		# --- 3. Bounce it, with nothing spawning ---
		if _challenge_kind() == CHALLENGE_BUBBLE_BOUNCES:
			while is_inside_tree() and _challenge_pending(CHALLENGE_BUBBLE_BOUNCES) and _player_has_bubble_power():
				player.absorb_enabled = player.current_form != "default"   # K only releases the bubble
				# A charged bubble bounces off the bottom instead of falling out.
				# That still counts as touching it: the count starts over.
				for b in get_tree().get_nodes_in_group("bubble"):
					if _challenge_count > 0 and b.global_position.y >= get_viewport_rect().size.y - 2.0:
						_challenge_count = 0
						_refresh_challenge_panel()
				await get_tree().process_frame
			if not is_inside_tree():
				return
			if _challenge_state != ChallengeState.DONE:
				_challenge_count = 0        # lost it - the count starts over with the next bubble
				_refresh_challenge_panel()
				continue
			await wait(CARD_DELAY)
			begin_challenge({
				"title": "Bubbles",
				"text": "Get back to 4x multiplier, then press K near your bubble to absorb it and earn an upgrade.",
				"challenge": "Reabsorb your bubble",
				"kind": CHALLENGE_ABSORB_BUBBLE,
			})
			show_challenge()

		# --- 4. Back to 4x and absorb it ---
		if show_absorb_card:
			while is_inside_tree() and player.current_form != "default":
				await wait(0.1)             # (only if the last bubble was lost before this popup)
			if _player_has_bubble_power():
				show_absorb_card = false
				await show_info(ABSORB_BUBBLE_CARD)
		player.absorb_enabled = true
		await _spawn_until_bubble_gone()
	_end_wave_early(CHALLENGE_DONE_HOLD)


# Every bounce off the ship counts as one (reset to 0 in _bubble_wave() when the
# bubble touches the bottom or is lost).
func _on_bubble_bounced(_total_bounces: int) -> void:
	if _challenge_pending(CHALLENGE_BUBBLE_BOUNCES):
		_add_challenge_progress()


# One of level_0's asteroid waves. No mission.
func _random_wave() -> void:
	_set_abilities(true, true, true)
	clear_challenge()
	await WavePool.play(self, _wave_picks[current_wave - 1])   # wave 0 is the bubble wave


# The level is over: one medal for completing it, the popup, then the power-up choice. Outside a run (Test
# menu) levels normally skip the choice, so it's opened from here.
func change_levels() -> void:
	award_level_medal("Complete the level", Upgrades.BUBBLES)
	await wait(LEVEL_MEDAL_HOLD)
	if not is_inside_tree():
		return
	await show_info(CHOOSE_POWERUP_CARD)
	if not is_inside_tree():
		return
	var something_to_pick := _unique_collected_powerup_ids().any(func(id): return Stats.get_run_powerup_level(id) == 0)
	if GameProgress.is_active() or not something_to_pick:
		super()
	else:
		_offer_run_powerup_choice()


# Called once the player has picked.
func _finish_won_level() -> void:
	if GameProgress.is_active():
		super()
		return
	is_powerup_choice_active = false
	get_tree().paused = false
	super.change_levels()   # back to where the level was started from


# Same as pressing K while transformed (PlayerAbsorption.handle_absorb_input()),
# but it always works - K would still be recharging this soon after the absorb.
func _release_bubble() -> void:
	PlayerAbsorption.shoot_bubble(player, true)
	GameShell.multiplier_on_ability_shot_out()
	PlayerAbsorption.revert_absorption(player)


# Below 4x multiplier asteroids fall, at 4x a gray ship comes in - until the
# player absorbs one.
func _spawn_until_absorbed() -> void:
	var last_lane := -1.0
	var next_drop := 0.0        # seconds until the next asteroid
	var next_ship := 0.0        # seconds until a ship can come in
	while is_inside_tree() and player.current_form == "default":
		if _multiplier_full():
			if _ship_out() or player.currently_absorbing:
				next_ship = SHIP_RESPAWN_DELAY
			elif next_ship <= 0.0:
				_spawn_ship()
			next_drop = 0.0      # asteroids start right away once it's below 4x
		else:
			if next_drop <= 0.0:
				last_lane = AsteroidAbsorbWave1.drop(self, 1.0, 0.0, last_lane)   # small asteroids only
				next_drop = DROP_INTERVAL
			next_ship = 0.0      # ...and the ship right away once it's back at 4x
		await wait(0.1)
		next_drop -= 0.1
		next_ship -= 0.1


# Asteroids for as long as the player is transformed or has a bubble out. With a
# bubble out they stop at 4x, when it can be absorbed, and start again below
# that. Over once the bubble is absorbed or lost.
func _spawn_until_bubble_gone() -> void:
	var last_lane := -1.0
	var next_drop := 0.0
	while is_inside_tree() and _challenge_pending(CHALLENGE_ABSORB_BUBBLE) and _player_has_bubble_power():
		if next_drop <= 0.0 and (player.current_form != "default" or not _multiplier_full()):
			last_lane = AsteroidAbsorbWave1.drop(self, 1.0, 0.0, last_lane)
			next_drop = DROP_INTERVAL
		await wait(0.1)
		next_drop -= 0.1


func _spawn_ship() -> void:
	var ship = GRAY_BEE.instantiate()
	add_child(ship)
	var hint := TargetHint.new()
	hint.text = "Absorb"
	ship.add_child(hint)
	ship.died.connect(_on_enemy_died)
	ship.died.connect(func(_value): hint.hide())   # gone the moment it's absorbed or shot down
	ship.launch(_side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER), SHIP_SPEED)


## True while a ship is still on its way down the screen.
func _ship_out() -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is GrayEnemy and e.is_alive and not e.is_queued_for_deletion() \
				and e.global_position.y < get_viewport_rect().size.y:
			return true
	return false


func _multiplier_full() -> bool:
	return is_instance_valid(player) and player.score_multiplier >= PlayerAbsorption.ABSORB_REQUIRED_MULTIPLIER


# Called the moment the player absorbs their own bubble: mission done.
func on_bubble_absorbed_multiplier() -> void:
	super()
	if _challenge_pending(CHALLENGE_ABSORB_BUBBLE):
		_bubble_absorbed = true
		_complete_challenge()


# No side box lines (retry and out-of-health lines) - this part has no dialogue.
func say(_text: String, _options: Dictionary = {}) -> void:
	pass
