# tutorial_ver2.4.gd
#
# The tutorial that teaches the bubble powers. Based on waves 5a and 5b of
# tutorial_draft_1, without the dialogue. The first level after buying Bubble
# Battery & Burst (GameProgress.ABILITY_TUTORIALS).
#
# _charge_wave  shoot the bubble to charge it, and destroy 3 of the 6 normal asteroids with it
# _pop_wave     jump on the bubble to pop it, and destroy 2 armored asteroids with it
# _random_wave  (RANDOM_WAVE_COUNT times) level_0's asteroid waves, picked at random
#
# The first two go like this:
#   1. Asteroids until 4x multiplier, then one gray ship to absorb (like 2.2).
#   2. A popup (first time only), then the asteroids for the mission come in.
#   3. Losing the bubble goes back to 1 to get a new one. The mission keeps its count.
extends TutorialLevel

# Asteroids: one falls every DROP_INTERVAL seconds, down a random lane.
const DROP_INTERVAL := 0.7
# The gray ship: straight down the middle, with "Absorb" and two arrows on it. A
# new one comes SHIP_RESPAWN_DELAY seconds after the last one is shot down or
# gets away, if the multiplier is still at 4x.
const SHIP_SPEED := 30.0            # px/s
const SHIP_RESPAWN_DELAY := 1.0
const TargetHint := preload("res://effects/target_hint.gd")

# The asteroid waves level_0 picks from (ids in waves/wave_pool.gd). Each one comes
# up at most once.
const RANDOM_WAVE_COUNT := 4
const RANDOM_WAVE_IDS := [
	"asteroid_dodge", "asteroid_jump", "asteroid_shoot", "asteroid_absorb",
	"asteroid_final_exam_1", "asteroid_final_exam_2",
]

const CARD_DELAY := 0.6             # seconds from the absorb to the popup

# Charge wave: normal small asteroids that drift in and park here (screen
# fractions). The mission is to destroy CHARGE_GOAL of them with a charged bubble.
# One that's destroyed any other way is replaced by a new one.
const CHARGE_GOAL := 3
const CHARGE_TARGET_SPOTS := [
	Vector2(0.50, 0.14), Vector2(0.25, 0.22), Vector2(0.75, 0.30),
	Vector2(0.15, 0.42), Vector2(0.50, 0.45), Vector2(0.85, 0.48),
]
const CHARGE_TARGET_SPEED := 40.0   # px/s
const CHARGED_BUBBLE_HITS := ["bubble_charged", "bubble_shot_charged"]   # damage sources in bullets/bubble.gd

# The clips are cut from Jake's second 2026-12-24 recording.
# Keep the text to about three lines, or the card gets taller than the screen.
const CHARGE_CARD := {
	"title": "Charge Your Bubble",
	"video": "res://Art assets/Tutorial/bubble_charge.ogv",
	"keys": [["K", "J"]],
	"key_timeline": [["K", 0.30, 0.50], ["J", 0.80, 1.95]],
	"text": "Release your bubble (K), then shoot it (J) to charge it up. A charged bubble damages the enemies and asteroids it hits.",
}
const POP_CARD := {
	"title": "Pop Your Bubble",
	"video": "res://Art assets/Tutorial/bubble_pop.ogv",
	"keys": [["K", "L"]],
	"key_timeline": [["K", 0.50, 0.70], ["L", 1.20, 1.40]],
	"text": "Release your bubble (K), then jump on it (L) to pop it in a big explosion. It's strong enough to break armored asteroids!",
}

var _wave_picks: Array = []   # this play's random waves
var _charge_targets := {}   # spot -> the asteroid parked there (or on its way)


const Upgrades := preload("res://upgrades.gd")

## The abilities the player has in this level (Upgrades.ability_unlocked()), also
## when it's started from the Test menu. Everything but Modifications.
func taught_abilities() -> Array:
	return [Upgrades.ABSORB, Upgrades.BUBBLES, Upgrades.BUBBLE_POWERS]


func _ready() -> void:
	super._ready()   # TutorialLevel sets up its full wave list + challenge hooks...
	waves = [_charge_wave, _pop_wave]   # ...then swap in these
	_wave_picks = RANDOM_WAVE_IDS.duplicate()
	_wave_picks.shuffle()
	_wave_picks.resize(RANDOM_WAVE_COUNT)
	for i in RANDOM_WAVE_COUNT:
		waves.append(_random_wave)
	max_waves = waves.size()


# Shoot the bubble to charge it. Jumping is on too, but jumping on the bubble pops
# it (if Bubble Burst is unlocked) - then the player needs a new one.
func _charge_wave() -> void:
	begin_challenge({
		"title": "Charge Your Bubble",
		"text": "Absorb an enemy ship at 4x multiplier and press K to release a bubble. Shoot (J) the bubble to charge it up.",
		"challenge": "Destroy %d asteroids with a charged bubble" % CHARGE_GOAL,
		"kind": CHALLENGE_FILM_TARGETS,
		"target": CHARGE_GOAL,
	})
	show_challenge()

	var show_card := true
	while is_inside_tree() and _challenge_pending(CHALLENGE_FILM_TARGETS):
		_set_abilities(true, true, true)
		await _spawn_until_absorbed()
		if show_card and is_inside_tree():
			show_card = false
			await wait(CARD_DELAY)   # let the absorb and its flash play out
			await show_info(CHARGE_CARD)
			player.can_absorb = true   # K works right away, no waiting for its recharge
		while is_inside_tree() and _challenge_pending(CHALLENGE_FILM_TARGETS) and _player_has_bubble_power():
			_use_bubble_only()
			_spawn_missing_charge_targets()
			await wait(0.1)
		# Done, or the bubble is gone: the parked asteroids drift on down.
		for a in _charge_targets.values():
			if is_instance_valid(a):
				a.hold_at_y = -1.0
				a.travel_velocity = Vector2.DOWN * CHARGE_TARGET_SPEED
		_charge_targets.clear()
	_end_wave_early(CHALLENGE_DONE_HOLD)


# Jump on the bubble to pop it. The armored asteroids stay parked until they're
# destroyed, also while the player is getting a new bubble.
func _pop_wave() -> void:
	_strip_bubble_power()   # start from scratch: no transformation, no bubbles, 1x
	_set_total_multiplier_points(0)
	_refresh_multiplier_ui()
	begin_challenge({
		"title": "Pop Your Bubble",
		"text": "Absorb an enemy ship at 4x multiplier and press K to release a bubble. Jump (L) on the bubble to pop it in a big explosion.",
		"challenge": "Jump on a bubble to destroy the 2 armored asteroids",
		"kind": CHALLENGE_JUMP_TARGETS,
		"target": 2,
	})
	show_challenge()

	var show_card := true
	while is_inside_tree() and _challenge_pending(CHALLENGE_JUMP_TARGETS):
		_set_abilities(true, true, true)
		await _spawn_until_absorbed()
		if show_card and is_inside_tree():
			show_card = false
			await wait(CARD_DELAY)
			await show_info(POP_CARD)
			player.can_absorb = true   # K works right away, no waiting for its recharge
			_spawn_jump_medium(0.28)   # across the screen (0-1) - see levels/tutorial.gd
			_spawn_jump_medium(0.72)
		while is_inside_tree() and _challenge_pending(CHALLENGE_JUMP_TARGETS) and _player_has_bubble_power():
			_use_bubble_only()
			await wait(0.1)
	_end_wave_early(CHALLENGE_DONE_HOLD)


# One of level_0's asteroid waves. No mission.
func _random_wave() -> void:
	_set_abilities(true, true, true)
	clear_challenge()
	await WavePool.play(self, _wave_picks[current_wave - 2])   # after the charge and pop waves


# While the player has a bubble to use: K only releases it (no absorbing it back
# at 4x), and the form runs out even with the "Keep transformations" option on.
func _use_bubble_only() -> void:
	player.absorb_enabled = player.current_form != "default"
	player.transformation_timer.paused = false


# Keeps every spot filled, minus one for each asteroid a charged bubble destroyed.
func _spawn_missing_charge_targets() -> void:
	var needed: int = CHARGE_TARGET_SPOTS.size() - _challenge_count
	for spot in CHARGE_TARGET_SPOTS:
		if is_instance_valid(_charge_targets.get(spot)):
			needed -= 1
	for spot in CHARGE_TARGET_SPOTS:
		if needed <= 0:
			return
		if is_instance_valid(_charge_targets.get(spot)):
			continue
		needed -= 1
		var x: float = get_viewport_rect().size.x * spot.x
		var a = ASTROID_SMALL.instantiate()
		a.max_health = 1   # one hit from a charged bubble (normally 2). Before add_child
		add_child(a)
		a.launch(Vector2(x, -16.0), Vector2(x, get_viewport_rect().size.y), CHARGE_TARGET_SPEED)
		a.hold_at_y = get_viewport_rect().size.y * spot.y
		a.died.connect(_on_enemy_died)
		_charge_targets[spot] = a


# Any asteroid a charged bubble destroys counts, not just the parked ones - they
# all look the same.
func _on_astroid_destroyed(value: int, astroid: Node = null) -> void:
	super(value, astroid)
	if _challenge_pending(CHALLENGE_FILM_TARGETS) and is_instance_valid(astroid) \
			and astroid.death_context.get("source", "") in CHARGED_BUBBLE_HITS:
		_add_challenge_progress()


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


# No side box lines (retry and out-of-health lines) - this part has no dialogue.
func say(_text: String, _options: Dictionary = {}) -> void:
	pass


# The level is over: one medal for completing it.
func change_levels() -> void:
	award_level_medal("Complete the level", Upgrades.BUBBLE_POWERS)
	await wait(LEVEL_MEDAL_HOLD)
	if is_inside_tree():
		super()
