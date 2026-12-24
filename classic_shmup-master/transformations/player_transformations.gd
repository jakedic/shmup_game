extends RefCounted
class_name PlayerTransformations

const GameOptions := preload("res://game_options.gd")

## Handles turning the player into an absorbed enemy's form (transform_yellow,
## transform_red, ...) and the timer that reverts it automatically.
##
## Called from player.gd as e.g. PlayerTransformations.transform_yellow(self).
## player.gd still keeps thin transform_yellow()/transform_red() wrapper
## methods, because PlayerAbsorption.absorb_complete() dispatches to them
## by name via has_method()/call(), which only works on methods that exist
## directly on the player's own script.

static func setup_transformation_timer(player: Player) -> void:
	"""Set up the timer for automatic transformation reversion"""
	player.transformation_timer = Timer.new()
	player.transformation_timer.name = "TransformationTimer"
	player.transformation_timer.one_shot = true
	player.transformation_timer.timeout.connect(func(): on_transformation_timer_timeout(player))
	player.add_child(player.transformation_timer)

static func on_transformation_timer_timeout(player: Player) -> void:
	"""Called when transformation duration expires: the transformation is
	fired out as a bubble automatically (same as pressing the absorb/bubble
	button early, which still works), then the ship goes back to normal.
	The score multiplier is handled as a form running out, not a shot-out."""
	if player.current_form != 'default':
		if PlayerAbsorption.can_make_bubbles(player):   # without bubbles it just ends
			PlayerAbsorption.shoot_bubble(player, true)
		PlayerAbsorption.revert_absorption(player)

static func get_transformation_function_name(enemy_type: String) -> String:
	return "transform_" + enemy_type.to_lower()

# How much the yellow form multiplies the main shot's speed. (The charge
# time scales with fire rate, not this - see PlayerChargeShot.
# effective_charge_duration().)
const YELLOW_SHOT_SPEED_MULT := 2.0

static func transform_yellow(player: Player) -> void:
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	Stats.set_form_modifier("transform_yellow", {
		"player": {
			# (2026-12-08: the yellow form no longer doubles movement speed.)
			#"circle_radius": {"op": "set", "value": 600.0},
			#"circle_speed": {"op": "set", "value": 20.0},
			#"dash_duration": {"op": "mult", "value": 2.5},
			#"dash_speed": {"op": "mult", "value": 0.5},
			#"dash_invincible": {"op": "set", "value": true},
			# Uncomment to make the charge take a different amount of time
			# specifically while in yellow form (defaults to 1.0s otherwise):
			"charge_shot_duration": {"op": "set", "value": 0.5},
		},
		"bullet": {
			# These are the ONLY bullet stats now - the charge shot pulls
			# from this same category (via PlayerShooting.configure_bullet),
			# so there's one place that defines "how strong is yellow's shot".
			"damage": {"op": "set", "value": 3},
			"max_distance": {"op": "set", "value": 500.0},
			"speed": {"op": "mult", "value": YELLOW_SHOT_SPEED_MULT},
			"pierce_count": {"op": "set", "value": 3},
			"can_pierce": {"op": "set", "value": true},
		},
	})

	# Optional visual feedback
	player.modulate = Color.YELLOW
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

	# Look: the normal player ship, tinted yellow - no sprite swap. The tint
	# is a shader applied every frame by PlayerVisuals.update_form_tint()
	# while current_form == "yellow" (player/yellow_tint.gdshader).

	# Change bullets to yellow bullets
	# If you want ALL bullets to be yellow while transformed:
	player.bullet_scene = load("res://bullets/bullet_yellow.tscn")

static func transform_red(player: Player) -> void:
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	Stats.set_form_modifier("transform_red", {
		"player": {
			"shoot_cooldown": {"op": "mult", "value": 0.75},
			# Fixed values (rather than multipliers on the base dash) so red's
			# spin-dash keeps its original feel now that the base dash is a
			# 1.5s jump - 15x that would be a 22s dash. These equal the old
			# 0.15s x 15 and 400 x 0.2.
			"dash_duration": {"op": "set", "value": 2.25},
			"dash_speed": {"op": "set", "value": 80.0},
			"spin_speed": {"op": "set", "value": 2080.0},
			"steering_influence": {"op": "mult", "value": 4.0},
			"dash_damages_enemies": {"op": "set", "value": true},
		},
	})

	# Visual feedback
	player.modulate = Color.RED
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

	var red_texture = load("res://Art assets/Player assets and transformations/Player_topdown_placeholder_transformation_sprite.png")
	player.get_node("Ship").texture = red_texture
	player.get_node("Ship").hframes = 3

# Hive (orange) form - from absorbing a beehive enemy.
const HIVE_HEALTH_MULT := 1.5
const HONEY_WALL_SHOT_SCENE := "res://bullets/honey_wall_shot.tscn"

static func transform_hive(player: Player) -> void:
	"""Hive (orange) form: 1.5x max health (the extra is added right away),
	and the shot becomes a volley of three small honey walls that each cancel
	one enemy bullet. Holding shoot for 2 seconds plants the ship to fire in
	place, faster, aiming with left/right - all of the shooting lives in
	player/player_hive_shot.gd. Same ship sprite, orange flash when it lands."""
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	Stats.set_form_modifier("transform_hive", {
		"player": {
			"max_shield": {"op": "mult", "value": HIVE_HEALTH_MULT},
		},
	})

	player.modulate = Color(1.0, 0.6, 0.15)
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

	# reset_to_default_form() puts the normal bullet back when the form ends.
	player.bullet_scene = load(HONEY_WALL_SHOT_SCENE)

static func transform_flower(player: Player) -> void:
	"""Flower (white) form - from absorbing a flower enemy. The main shot
	becomes the flower enemy's laser: tap to charge and fire one, hold to
	charge longer and fire three side by side like the flower squad. Each
	laser stops at the first enemy it hits, and lasts longer the higher the
	fire rate. All of the shooting lives in player/player_flower_shot.gd
	(tuning consts at the top). The ship is tinted white
	(PlayerVisuals.update_form_tint())."""
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	# No stat changes for now - add them here (same format as
	# transform_yellow / transform_hive). Still registered so reverting
	# (which removes "transform_flower") stays symmetrical.
	Stats.set_form_modifier("transform_flower", {})

	player.modulate = Color(1.6, 1.6, 1.6)   # brief bright-white flash
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

# How strongly the cigar version of the gray form's shots curve toward the
# nearest enemy - max turn rate in radians/second (see bullets/bullet.gd
# update_homing()). Same as the Homing Rounds power-up at level 1.
const GRAY_HOMING_STRENGTH := 1.2

static func transform_gray(player: Player) -> void:
	"""Gray form (from absorbing a gray enemy - enemies/gray_enemy.gd):
	1.5x movement speed and 1.5x shot damage. Same ship sprite, just a gray
	flash when it lands. Damage is rounded to a whole number when a bullet
	is fired (PlayerShooting.configure_bullet), so 1 -> 2, 2 -> 3, 3 -> 5.

	Absorbing the badger boss's cigar (enemies/boss_cigar.gd) gives the same
	form, plus shots that lightly home in on the nearest enemy ahead. The
	cigar flags that by setting the "gray_homing_next" meta on the player
	just before the absorb lands."""
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	var homing: bool = player.get_meta("gray_homing_next", false)
	if player.has_meta("gray_homing_next"):
		player.remove_meta("gray_homing_next")

	var bullet_mods := {
		"damage": {"op": "mult", "value": 1.5},
	}
	if homing:
		bullet_mods["homing_enabled"] = {"op": "set", "value": true}
		bullet_mods["homing_strength"] = {"op": "set", "value": GRAY_HOMING_STRENGTH}

	Stats.set_form_modifier("transform_gray", {
		"player": {
			"speed": {"op": "mult", "value": 1.5},
		},
		"bullet": bullet_mods,
	})

	player.modulate = Color(0.6, 0.6, 0.65)
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

static func _start_placeholder_form(player: Player, form: String, flash_color: Color) -> void:
	if player.transformation_timer:
		player.transformation_timer.stop()
		player.transformation_timer.start(player.transformation_duration)
		# Options "Keep transformations": the timer holds - the form lasts until
		# the level ends or a life is lost (Player._end_kept_form()).
		player.transformation_timer.paused = GameOptions.is_on(GameOptions.KEEP_TRANSFORMATIONS)

	# Empty for now - this is where the form's stat changes go, e.g.
	# {"player": {"speed": {"op": "mult", "value": 1.5}}}. It's still
	# registered so reverting (which removes "transform_<form>") stays
	# symmetrical with the other forms.
	Stats.set_form_modifier("transform_" + form, {})

	# Brief color flash so it's clear the absorb worked.
	player.modulate = flash_color
	var timer = player.get_tree().create_timer(0.5)
	timer.timeout.connect(func(): player.modulate = player.player_color)

static func play_simple_transition_effect(player: Player) -> void:
	"""Play a simple transformation effect"""
	var tween = player.create_tween()
	tween.tween_property(player.get_node("Ship"), "modulate", Color(1, 1, 1, 0.5), 0.1)
	tween.tween_property(player.get_node("Ship"), "modulate", player.player_color, 0.1)
