# tutorial_ver2.2.gd
#
# TUTORIAL VERSION 2.2 (2026-12-23) - the tutorial that comes after the player
# buys Phase Absorption (upgrades.gd): the first level of the next run
# (GameProgress.ABILITY_TUTORIALS).
#
# Waves:
#   _absorb_wave   popup, asteroids until 4x multiplier, popup, then one gray ship to absorb, popup,
#                  then loose asteroids until the gray form runs out
# Then one for each color, all built the same way (_color_part()): asteroids until
# 4x multiplier, one ship of that color down the middle to absorb, a popup about
# its form, then asteroids set up for that form's shot until it runs out.
#   _yellow_wave   vertical lines of 3, for the shot that goes through enemies
#   _orange_wave   threes spread out like the split shot
#   _white_wave    horizontal lines of 3 close together, for the three lasers
# And the ending:
#   _gauntlet_wave the final exam of levels/tutorial_draft_1.gd, reworked, no dialogue
#
# No bubbles in this level: a form just runs out.
extends TutorialLevel

const SKIP_DIALOGUE := true   # for now - false brings the talking back

# Asteroids: one falls every DROP_INTERVAL seconds, down a random lane.
const DROP_INTERVAL := 0.7
# The ship to absorb (gray, then yellow, orange and white): straight down the
# middle, with "Absorb" and two arrows on it. The colored ones only drift, like
# the gray one. A new one comes SHIP_RESPAWN_DELAY seconds after the last one is
# shot down or gets away, if the multiplier is still at 4x.
const YELLOW_SHIP := preload("res://enemies/yellow_drift_bee.tscn")
const ORANGE_SHIP := preload("res://enemies/orange_drift_hive.tscn")
const WHITE_SHIP := preload("res://enemies/white_drift_flower.tscn")
const SHIP_RESPAWN_DELAY := 1.0
const SHIP_SPEED := 30.0          # px/s
const TargetHint := preload("res://effects/target_hint.gd")

# Gauntlet
const GREEN_CHANCE := 0.05        # 0-1, chance of a green border for every asteroid in the gauntlet
const GREEN_RING_ASTROIDS := 9    # normal asteroids around the green one inside the big ring...
const GREEN_RING_RADIUS := 55.0   # ...and how far from it (same as tutorial_ver2.1's formations)
const GREEN_CENTER := "green_center"   # group: an asteroid in it always gets a green border

# Asteroids to shoot with each colored form, until it runs out.
const PlayerHiveShot := preload("res://player/player_hive_shot.gd")
const PlayerFlowerShot := preload("res://player/player_flower_shot.gd")
const FORMATION_SPEED := 45.0     # px/s
const YELLOW_INTERVAL := 1.5      # seconds between formations
const ORANGE_INTERVAL := 2.0
const WHITE_INTERVAL := 2.0
const LINE_SPACING := 18.0        # yellow: px between asteroids in a line
const FAN_DISTANCE := 90.0        # orange: the split shot hits all three from about this far below them (px)
const FORMATION_MIN_LANE_GAP := 0.2   # never right under the last one (0-1 across)

# The popups (see info_card.gd for what a card can have). Clips are cut from
# Jake's 2026-12-22 recording; key times are [key, from, to] in seconds of the clip.
const MULTIPLIER_CARD := {
	"title": "Multiplier",
	"video": "res://Art assets/Tutorial/build_multiplier.ogv",
	"keys": [["J"]],
	"key_timeline": [["J", 0.3, 5.9]],
	"text": "Hold J to shoot. Destroy asteroids to build up your multiplier. Get it all the way to 4x!",
}
const ABSORB_CARD := {
	"title": "Absorb",
	"video": "res://Art assets/Tutorial/absorb_ship.ogv",
	"keys": [["K"]],
	"key_timeline": [["K", 1.75, 2.0]],
	"text": "You're at 4x! Line up with an enemy ship and press K to absorb it and take on its ability. This only works on enemy ships, not asteroids.",
}
# Text only. What the form does: PlayerTransformations.transform_gray() (1.5x
# speed and shot damage).
const GRAY_FORM_CARD := {
	"title": "Gray Form",
	"text": "You absorbed a gray ship! You now fly faster and your shots do more damage.\n\nIt only lasts a short time. When your ship starts flashing, it's about to run out.",
}

# The colored forms. Clips are cut from Jake's 2026-12-23 recording. Keep the text to
# about three lines, or the card gets taller than the screen. What the forms do:
# transformations/player_transformations.gd, and player_charge_shot.gd (yellow),
# player_hive_shot.gd (orange) and player_flower_shot.gd (white) in player/.
const YELLOW_FORM_CARD := {
	"title": "Yellow Form",
	"video": "res://Art assets/Tutorial/yellow_form.ogv",
	"keys": [["J"]],
	"key_timeline": [["J", 0.0, 0.5], ["J", 1.5, 2.95]],
	"text": "Hold J to charge up a powerful shot. It fires by itself when it's ready and goes straight through enemies.",
}
const ORANGE_FORM_CARD := {
	"title": "Orange Form",
	"video": "res://Art assets/Tutorial/orange_form.ogv",
	"keys": [["J", "A", "D"]],
	"key_timeline": [["J", 0.05, 0.85], ["J", 1.35, 4.65], ["A", 2.8, 3.15], ["D", 3.25, 3.85], ["A", 4.15, 4.6]],
	"text": "Your shots split three ways. Keep holding J to lock in place and fire faster, then aim with A and D.",
}
const WHITE_FORM_CARD := {
	"title": "White Form",
	"video": "res://Art assets/Tutorial/white_form.ogv",
	"keys": [["J"]],
	"key_timeline": [["J", 0.0, 0.85], ["J", 1.7, 2.75]],
	"text": "Hold J to charge three lasers side by side. Let go early to fire just one. Each stops at the first thing it hits.",
}


const Upgrades := preload("res://upgrades.gd")

## The abilities the player has in this level (Upgrades.ability_unlocked()), also
## when it's started from the Test menu. Phase Absorption only.
func taught_abilities() -> Array:
	return [Upgrades.ABSORB]


func _ready() -> void:
	super._ready()   # TutorialLevel sets up its full wave list + challenge hooks...
	waves = [_absorb_wave, _yellow_wave, _orange_wave, _white_wave, _gauntlet_wave]   # ...then swap in these
	max_waves = waves.size()
	if player:
		player.bubble_enabled = false   # no bubbles: a form just runs out, and K does nothing while transformed


# Below 4x multiplier asteroids fall. At 4x they stop and a single gray ship comes
# in to absorb. Drop below 4x without absorbing it and the asteroids start again,
# and so on until the player absorbs a ship. Shooting and jumping are both on.
func _absorb_wave() -> void:
	_set_abilities(true, true, true)    # shooting, jumping and absorbing (K + absorb-ready border)
	begin_challenge({
		"title": "Absorb",
		"text": "Shoot asteroids without taking damage to charge up your multiplier. At 4x multiplier (when your ship glows), press K to fire an absorb beam. Hit an enemy ship with an absorb beam to temporarily absorb its ability.",
		"challenge": "Absorb an enemy ship",
		"kind": CHALLENGE_ABSORB,
	})
	if not is_retry():
		if not SKIP_DIALOGUE:
			await talk([
				{"text": "Looks like there are some broken down enemy ships floating around. Not uncommon in this belt but it is a little ominous. We shouldn't leave them just lying around.", "portrait": FACE_RED,"speaker": "Red Frog"},
				{"text": "Sorry I roped you into helping me clear the asteroid belt. I wish there weren't so many annoying rocks floating around.", "portrait": FACE_RED,"speaker": "Red Frog"},
				{"text": "I could use my Phase Absorption.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
				{"text": "Brilliant! Hyper-grafting other ships parts onto yours for a temporary boost. That'd make this go way faster! Wait, your ship can do that?!?", "portrait": FACE_RED,"speaker": "Red Frog"},
				{"text": "Yup.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
				{"text": "What a humble little genius you are.", "portrait": FACE_RED,"speaker": "Red Frog"},
			], FROG)

		await show_info(MULTIPLIER_CARD)   # pauses until the player closes it
	show_challenge()   # instructions + challenge fade in now that the talking's done

	await _spawn_until_absorbed(GRAY_BEE, true)

	# What the gray form does, once the absorb and its flash have played out.
	# (The game is paused while it's up, so it doesn't use up the form's time.)
	while is_instance_valid(player) and player.currently_absorbing and is_inside_tree():
		await get_tree().process_frame
	await wait(0.6)
	if not is_inside_tree():
		return
	await show_info(GRAY_FORM_CARD)
	# The form has to run out here, even with the "Keep transformations" option on.
	player.transformation_timer.paused = false

	# Loose asteroids to try the gray form on, until it runs out.
	await _formations_until_form_ends(_formation_astroid.bind(Vector2.ZERO), DROP_INTERVAL)
	_end_wave_early()


func _yellow_wave() -> void:
	await _color_part("yellow", YELLOW_SHIP, YELLOW_FORM_CARD, _spawn_vertical_line, YELLOW_INTERVAL)


func _orange_wave() -> void:
	await _color_part("orange", ORANGE_SHIP, ORANGE_FORM_CARD, _spawn_fan, ORANGE_INTERVAL)


func _white_wave() -> void:
	await _color_part("white", WHITE_SHIP, WHITE_FORM_CARD, _spawn_horizontal_line, WHITE_INTERVAL)


## One color's part of the level. `formation` spawns one group of asteroids for
## the form's shot, given how far across the screen its middle is (0-1); a new one
## comes every `interval` seconds until the form runs out.
func _color_part(color: String, ship: PackedScene, card: Dictionary, formation: Callable, interval: float) -> void:
	_set_abilities(true, true, true)    # shooting, jumping and absorbing (K + absorb-ready border)
	# Every part starts in the normal form - still being in the last one would
	# count as having absorbed this part's ship already.
	PlayerAbsorption.revert_absorption(player)
	# ...and from 1x. (Points earned with the last form would
	# otherwise often put it straight back at 4x.)
	_set_total_multiplier_points(0.0)
	_stop_multiplier_decay()
	_refresh_multiplier_ui()
	begin_challenge({
		"title": "Absorb",
		"text": "Shoot asteroids without taking damage to charge up your multiplier. At 4x multiplier (when your ship glows), press K to fire an absorb beam. Hit an enemy ship with an absorb beam to temporarily absorb its ability.",
		"challenge": "Absorb the %s ship" % color,
		"kind": CHALLENGE_ABSORB,
	})
	show_challenge()

	await _spawn_until_absorbed(ship)

	# What the form does, once the absorb and its flash have played out. (The
	# game is paused while it's up, so it doesn't use up the form's time.)
	while is_instance_valid(player) and player.currently_absorbing and is_inside_tree():
		await get_tree().process_frame
	await wait(0.6)
	if not is_inside_tree():
		return
	await show_info(card)
	# The form has to run out here, even with the "Keep transformations" option on.
	player.transformation_timer.paused = false

	await _formations_until_form_ends(formation, interval)
	_end_wave_early()   # on to the next color (after the last one, the gauntlet)


# The ending: the final exam of tutorial draft 1 (waves/asteroid_final_exam_wave_1.gd
# and _2.gd), with its own copy of the spawns so changes here don't touch the
# other levels that use it. What's different:
#   - every asteroid has a GREEN_CHANCE chance of a green border (medium ones and
#     the pieces they break into too)
#   - the big ring has a green asteroid with a ring around it inside, not bombs
#   - more asteroids between the walls at the end
# Every ship is a gray one. The level ends once the screen is clear.
func _gauntlet_wave() -> void:
	_set_abilities(true, true, true)
	_greens_on = true
	begin_challenge({
		"title": "Final Exam",
		"text": "Use everything you've learned: move, jump, shoot and absorb.",
		"challenge": "Make it to the end without losing all your health",
		"kind": CHALLENGE_SURVIVE,
	})
	show_challenge()

	# --- 1. Rows with a gap, two medium asteroids and a gray hive ---
	var gaps := [0.5, 0.3, 0.7, 0.2, 0.8]
	for row in gaps.size():
		for lane in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]:
			if absf(lane - gaps[row]) < 0.15:
				continue   # leave a gap for the ship
			spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": lane, "end_percent": lane, "speed": 45, "start_delay": row * 2.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.2, "end_percent": 0.6, "speed": 30, "start_delay": 3.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.8, "end_percent": 0.4, "speed": 30, "start_delay": 6.0})
	spawn_drift_wave({"enemy": GRAY_HIVE, "start_percent": 0.2, "end_percent": 0.2, "speed": 25, "start_delay": 8.5})
	await wait(11.0)

	# --- 2. Two diagonal walls, two gray bees, then the big ring ---
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "speed": 40.0, "start_delay": 0.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "speed": 40.0, "start_delay": 5.0})
	spawn_drift_wave({"enemy": GRAY_BEE, "start_percent": 0.75, "end_percent": 0.75, "speed": 25, "start_delay": 1.0})
	spawn_drift_wave({"enemy": GRAY_BEE, "start_percent": 0.25, "end_percent": 0.25, "speed": 25, "start_delay": 6.0})
	# The big ring, and in its middle a green asteroid with a smaller ring around
	# it. All the same speed and delay, so they fall together as one piece.
	var big_radius: float = get_viewport_rect().size.x * 0.5 - 10.0
	var fall := Vector2.DOWN * 45.0
	var ring_center := Vector2(get_viewport_rect().size.x * 0.5, -big_radius - FORMATION_ENTRY_MARGIN)
	spawn_astroid_ring({"radius": big_radius, "speed": fall.y, "start_delay": 10.0})
	for i in GREEN_RING_ASTROIDS:
		var spot := Vector2.from_angle(TAU * i / GREEN_RING_ASTROIDS) * GREEN_RING_RADIUS
		_spawn_astroid_on_path(ASTROID_SMALL, ring_center + spot, fall, 10.0)
	_spawn_astroid_on_path(ASTROID_SMALL, ring_center, fall, 10.0, GREEN_CENTER)
	await wait(18.0)

	# --- 3. Four diagonal walls, with something always coming between them ---
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "speed": 40.0, "start_delay": 4.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "speed": 40.0, "start_delay": 10.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "speed": 40.0, "start_delay": 16.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "speed": 40.0, "start_delay": 22.0})
	# Two gray flowers to absorb.
	spawn_drift_wave({"enemy": GRAY_FLOWER, "start_percent": 0.8, "end_percent": 0.8, "speed": 20, "start_delay": 5.0})
	spawn_drift_wave({"enemy": GRAY_FLOWER, "start_percent": 0.2, "end_percent": 0.2, "speed": 20, "start_delay": 15.0})
	# Medium asteroids: the first four are the original ones.
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.15, "end_percent": 0.5, "speed": 30, "start_delay": 1.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.85, "end_percent": 0.5, "speed": 30, "start_delay": 7.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.5, "end_percent": 0.2, "speed": 30, "start_delay": 13.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.5, "end_percent": 0.8, "speed": 30, "start_delay": 19.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.7, "end_percent": 0.9, "speed": 30, "start_delay": 3.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.3, "end_percent": 0.1, "speed": 30, "start_delay": 9.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.85, "end_percent": 0.65, "speed": 30, "start_delay": 15.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": 0.15, "end_percent": 0.35, "speed": 30, "start_delay": 21.0})
	# A broken row of small ones between each wall and the next, and one after the last.
	for lane in [0.15, 0.3, 0.7, 0.85]:
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": lane, "end_percent": lane, "speed": 45, "start_delay": 7.0})
	for lane in [0.1, 0.4, 0.5, 0.6, 0.9]:
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": lane, "end_percent": lane, "speed": 45, "start_delay": 13.0})
	for lane in [0.1, 0.25, 0.6, 0.75, 0.9]:
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": lane, "end_percent": lane, "speed": 45, "start_delay": 19.0})
	for lane in [0.1, 0.25, 0.4, 0.75, 0.9]:
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": lane, "end_percent": lane, "speed": 45, "start_delay": 25.0})
	# Lines of three small ones cutting across from the sides, a bit faster.
	for i in 3:
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.LEFT, "start_percent": 0.1, "end_side": Side.RIGHT, "end_percent": 0.6, "speed": 60, "start_delay": 2.0 + i * 0.4})
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.RIGHT, "start_percent": 0.1, "end_side": Side.LEFT, "end_percent": 0.6, "speed": 60, "start_delay": 8.5 + i * 0.4})
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.LEFT, "start_percent": 0.2, "end_side": Side.RIGHT, "end_percent": 0.7, "speed": 60, "start_delay": 14.5 + i * 0.4})
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.RIGHT, "start_percent": 0.2, "end_side": Side.LEFT, "end_percent": 0.7, "speed": 60, "start_delay": 20.5 + i * 0.4})


var _greens_on := false   # true once the gauntlet starts

# Gauntlet: every asteroid that comes in rolls for a green border (only a jump
# destroys it, and it goes off in a green shockwave). Gray ships don't.
func _on_node_added(node: Node) -> void:
	super(node)
	if _greens_on and node is AstroidEnemy and not (node is GrayEnemy) and randf() < GREEN_CHANCE:
		# The border can only be added once it's ready.
		node.ready.connect(func(): node.set_jump_kill(true), CONNECT_ONE_SHOT)


func spawn_astroid(config: Dictionary) -> void:
	super(config)
	if config.get("group", "") == GREEN_CENTER:
		for a in get_tree().get_nodes_in_group(GREEN_CENTER):
			a.set_jump_kill(true)


func _formations_until_form_ends(formation: Callable, interval: float) -> void:
	var last_lane := -1.0
	while is_inside_tree() and is_instance_valid(player) and player.current_form != "default":
		var lane := randf_range(0.2, 0.8)
		while last_lane >= 0.0 and absf(lane - last_lane) < FORMATION_MIN_LANE_GAP:
			lane = randf_range(0.2, 0.8)
		last_lane = lane
		formation.call(lane)
		# Wait for the next one, stopping early if the form ends.
		var waited := 0.0
		while waited < interval and is_inside_tree() and is_instance_valid(player) and player.current_form != "default":
			await wait(0.1)
			waited += 0.1


## Yellow: three in a column. (The top one starts at the usual spot above the screen
## and the others below it - any higher and it would count as off screen.)
func _spawn_vertical_line(lane: float) -> void:
	for i in 3:
		_formation_astroid(lane, Vector2(0.0, LINE_SPACING * i))


## Orange: one in the middle and one to each side, on the split shot's three
## paths - all FAN_DISTANCE from the point the shot spreads out from.
func _spawn_fan(lane: float) -> void:
	for angle in [-PlayerHiveShot.SPREAD_ANGLE_DEG, 0.0, PlayerHiveShot.SPREAD_ANGLE_DEG]:
		var path := Vector2.UP.rotated(deg_to_rad(angle)) * FAN_DISTANCE
		_formation_astroid(lane, path - Vector2.UP * FAN_DISTANCE - Vector2(0.0, 10.0))


## White: three side by side, as far apart as the three lasers.
func _spawn_horizontal_line(lane: float) -> void:
	for i in [-1, 0, 1]:
		_formation_astroid(lane, Vector2(PlayerFlowerShot.TRIPLE_SPACING * i, 0.0))


## One small astroid straight down, `offset` px from `lane` at the top edge.
func _formation_astroid(lane: float, offset: Vector2) -> void:
	var start := _side_point(Side.TOP, lane) + offset
	spawn_astroid({"scene": ASTROID_SMALL, "start": start, "end": start + Vector2.DOWN, "speed": FORMATION_SPEED})


# No side box lines either (retry and out-of-health lines) while dialogue is off.
func say(text: String, options: Dictionary = {}) -> void:
	if not SKIP_DIALOGUE:
		await super(text, options)


# Below 4x multiplier asteroids fall, at 4x `ship` comes in - until the player
# absorbs one. show_card = the Absorb popup comes up the first time at 4x.
func _spawn_until_absorbed(ship: PackedScene, show_card: bool = false) -> void:
	var last_lane := -1.0
	var next_drop := 0.0        # seconds until the next asteroid
	var next_ship := 0.0        # seconds until a ship can come in
	while _challenge_pending(CHALLENGE_ABSORB) and is_inside_tree():
		if _multiplier_full():
			if show_card:
				show_card = false
				await show_info(ABSORB_CARD)
				if not is_inside_tree():
					return
			if _ship_out() or player.currently_absorbing:
				next_ship = SHIP_RESPAWN_DELAY
			elif next_ship <= 0.0:
				_spawn_ship(ship)
			next_drop = 0.0      # asteroids start right away once it's below 4x
		else:
			if next_drop <= 0.0:
				last_lane = AsteroidAbsorbWave1.drop(self, 1.0, 0.0, last_lane)   # small asteroids only
				next_drop = DROP_INTERVAL
			next_ship = 0.0      # ...and the ship right away once it's back at 4x
		await wait(0.1)
		next_drop -= 0.1
		next_ship -= 0.1


func _spawn_ship(scene: PackedScene) -> void:
	var ship = scene.instantiate()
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


# The level is over: one medal for completing it.
func change_levels() -> void:
	award_level_medal("Complete the level", Upgrades.ABSORB)
	await wait(LEVEL_MEDAL_HOLD)
	if is_inside_tree():
		super()
