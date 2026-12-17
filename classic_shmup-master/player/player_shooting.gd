extends RefCounted
class_name PlayerShooting

## Handles regular bullet shooting: single shot, multi-shot spread, and
## pulling live stats onto a freshly spawned bullet. Called from player.gd
## as e.g. PlayerShooting.shoot(self).

static func ship_center(player: Node2D) -> Vector2:
	"""Visual center of the ship in the player's parent space. The Ship
	sprite is offset from the Player root in player.tscn (x = 5 at the
	root's 0.4 scale, i.e. 2 px right of player.position), so anything
	fired from the ship should start from here, not from player.position,
	or it comes out slightly left of the ship."""
	var ship := player.get_node_or_null("Ship") as Node2D
	if ship == null:
		return player.position
	return player.position + Vector2(ship.position.x * player.scale.x, 0.0)

static func muzzle(player: Node2D, y_offset: float = -8.0) -> Vector2:
	"""Where shots leave the ship: horizontally centered on the ship,
	y_offset px above (negative) or below (positive) player.position."""
	return ship_center(player) + Vector2(0, y_offset)

const PlayerHiveShot := preload("res://player/player_hive_shot.gd")
const PlayerFlowerShot := preload("res://player/player_flower_shot.gd")
const PollenPath := preload("res://player/player_pollen_trail.gd")   # Pollen Path power-up

static func handle_shoot_input(player: Player, delta: float) -> void:
	"""Check for shoot input and handle shooting"""
	if player.current_form == 'hive':
		# Hive form fires honey-wall volleys and can plant to fire in place.
		PlayerHiveShot.handle_input(player, delta)
		return
	if player.current_form == 'flower':
		# Flower (white) form fires the flower enemy's laser - tap for one,
		# hold for three.
		PlayerFlowerShot.handle_input(player, delta)
		return
	if player.current_form == 'yellow':
		# Yellow form replaces normal tap-fire with hold-to-charge/release-to-fire.
		PlayerChargeShot.handle_input(player, delta)
		return

	if Input.is_action_pressed("shoot"):
		shoot(player)

static func shoot(player: Player) -> void:
	"""Fire bullets based on current state"""
	if not player.can_shoot or not player.is_alive:
		return

	player.can_shoot = false
	player.get_node("GunCooldown").start()

	# Choose bullet type
	var bullet_type = get_current_bullet_type(player)

	# Fire bullets
	if player.can_multi_shoot and player.shot_count > 1:
		shoot_multiple(player, bullet_type)
	else:
		shoot_single(player, bullet_type)

	# Visual/sound effects
	on_shoot(player)

	# Sequential Shot (white): extra copies of the shot follow right behind.
	schedule_follow_ups(player, func(): _fire_follow_up(player, bullet_type))

# Sequential Shot: seconds between the shot and each follow-up behind it.
const SEQUENTIAL_SHOT_DELAY := 0.05

static func sequential_shot_count() -> int:
	"""Sequential Shot (white): how many extra shots follow each main shot."""
	var n = Stats.get_stat("player", "sequential_shots")
	return maxi(int(n) if n != null else 0, 0)

static func schedule_follow_ups(player: Player, fire: Callable) -> void:
	"""Sequential Shot (white): call `fire` again SEQUENTIAL_SHOT_DELAY,
	2x, 3x... seconds from now, once per extra shot - so copies of the shot
	follow right behind it. Every form's main shot uses this (normal shot,
	yellow charged shot and pollen puff, hive volley); the flower form's
	laser repeats instead (player/player_flower_shot.gd). Skipped if the
	ship is gone or dead by then. Timers pause with the game."""
	for i in range(1, sequential_shot_count() + 1):
		player.get_tree().create_timer(SEQUENTIAL_SHOT_DELAY * i, false).timeout.connect(func():
			if is_instance_valid(player) and player.is_alive:
				fire.call())

static func _fire_follow_up(player: Player, bullet_type: PackedScene) -> void:
	if player.can_multi_shoot and player.shot_count > 1:
		shoot_multiple(player, bullet_type)
	else:
		shoot_single(player, bullet_type)

static func get_current_bullet_type(player: Player) -> PackedScene:
	"""Get the appropriate bullet scene based on absorption state"""
	if player.is_absorbing > 0:
		return player.bullet_yellow_scene if player.bullet_yellow_scene else player.bullet_scene
	return player.bullet_scene

# Split Shot (orange power-up): the two extra shots go this far left/right.
const SPLIT_SHOT_ANGLE_DEG := 45.0

static func shoot_single(player: Player, bullet_type: PackedScene) -> void:
	"""Shoot a single bullet (plus Split Shot's two side shots if owned)."""
	var bullet = create_bullet(bullet_type)
	if bullet:
		launch_bullet(player, bullet, muzzle(player))
	if Stats.get_stat("player", "split_shot"):
		for angle_deg in [-SPLIT_SHOT_ANGLE_DEG, SPLIT_SHOT_ANGLE_DEG]:
			var side = create_bullet(bullet_type)
			if side == null:
				continue
			GameShell.game_root().add_child(side)
			configure_bullet(side)
			if side.has_method("start"):
				side.start(muzzle(player), Vector2.UP.rotated(deg_to_rad(angle_deg)))
			player.player_shot.emit(side)

static func shoot_multiple(player: Player, bullet_type: PackedScene) -> void:
	"""Shoot multiple bullets in a spread"""
	var base_direction = Vector2.UP
	var bullet_spawn = muzzle(player)

	for i in range(player.shot_count):
		# Calculate spread angle
		var t = float(i) / max(1, player.shot_count - 1)
		var angle = player.shot_spread * (t - 0.5)  # Center the spread
		var direction = base_direction.rotated(deg_to_rad(angle))

		var bullet = create_bullet(bullet_type)
		if not bullet:
			continue

		# Add to the tree first so _ready() runs, THEN reapply the
		# Stats-driven values - same fix and same reason as launch_bullet().
		GameShell.game_root().add_child(bullet)
		configure_bullet(bullet)

		# Set bullet direction if supported
		if bullet.has_method("set_direction"):
			bullet.set_direction(direction)
		elif bullet.has_method("start"):
			# Pass direction to start method if it accepts it
			bullet.start(bullet_spawn, direction)
		else:
			bullet.start(bullet_spawn)

static func create_bullet(bullet_type: PackedScene) -> Node2D:
	"""Create a bullet instance"""
	if not bullet_type:
		return null
	return bullet_type.instantiate()

# Leftover fraction of a damage point carried from shot to shot - see
# _whole_damage_for_next_shot().
static var _damage_carry: float = 0.0

static func _whole_damage_for_next_shot(damage: float) -> int:
	"""Enemy health is whole numbers, but multipliers (High-Powered Rounds x1.5 /
	x1.75, the gray form's x1.5) make damage fractional. Rounding would turn
	1.5, 1.75 and 2 all into 2. Instead each shot does the whole part, and the
	fraction builds up until it adds an extra point to a shot - so the
	average is exact: x1.5 -> 1,2,1,2...  x1.75 -> 1,2,2,2...  x2 -> 2,2,2."""
	var whole := floori(damage)
	_damage_carry += damage - whole
	if _damage_carry >= 0.999:
		_damage_carry -= 1.0
		whole += 1
	return whole

static func configure_bullet(bullet: Node2D) -> void:
	"""Apply the player's current bullet stats (from Stats) to a freshly
	spawned bullet, overriding whatever the bullet scene's script set as
	its own hardcoded defaults."""
	# Everything configured here is a main (primary) shot - see Bullet.is_primary_shot.
	if "is_primary_shot" in bullet:
		bullet.is_primary_shot = true
	var b = Stats.get_category("bullet")
	if b.is_empty():
		return
	if bullet.has_method("set_damage"):
		bullet.set_damage(_whole_damage_for_next_shot(float(b.damage)))
	if bullet.has_method("set_speed"):
		bullet.set_speed(b.speed)
	if bullet.has_method("set_pierce_count"):
		bullet.set_pierce_count(b.pierce_count if b.can_pierce else 0)
	if bullet.has_method("set_penetration_count"):
		bullet.set_penetration_count(int(b.get("penetration_count", 0)))
	if "max_distance" in bullet:
		bullet.max_distance = b.max_distance
	if "enemy_bullet_blocks" in bullet:
		bullet.enemy_bullet_blocks = int(b.get("enemy_bullet_blocks", 0))
	if "distance_damage_bonus" in bullet:
		bullet.distance_damage_bonus = float(b.get("distance_damage_bonus", 0.0))
	if "homing_enabled" in bullet:
		bullet.homing_enabled = b.homing_enabled
	if "homing_strength" in bullet:
		bullet.homing_strength = b.homing_strength
	if "face_direction" in bullet:
		bullet.face_direction = true   # point the shot along its path (matters for homing)
	# Status-effect infliction for the primary shot (see bullets/bullet.gd) -
	# off by default, only set by power-ups like yellow_piercing_pollen.
	if "status_effect_name" in bullet:
		bullet.status_effect_name = b.get("status_effect_name", "")
	if "status_source" in bullet:
		# Only Cross-Pollination gives the main shot a status (pollinated).
		bullet.status_source = "yellow_piercing_pollen" if String(b.get("status_effect_name", "")) == "pollinated" else ""
	if "status_effect_chance" in bullet:
		bullet.status_effect_chance = b.get("status_effect_chance", 0.0)
	if "status_effect_skip_first_hit" in bullet:
		bullet.status_effect_skip_first_hit = b.get("status_effect_skip_first_hit", false)
	# Cross-Pollination power-up's pollen cone (see bullets/bullet.gd
	# _release_pollen_cone()) - off by default, only set by
	# yellow_piercing_pollen.
	if "pollen_cone_enabled" in bullet:
		bullet.pollen_cone_enabled = b.get("pollen_cone_enabled", false)
	if "pollen_cone_residue_mult" in bullet:
		bullet.pollen_cone_residue_mult = b.get("pollen_cone_residue_mult", 1.0)
	if "pollen_cone_range" in bullet:
		bullet.pollen_cone_range = b.get("pollen_cone_range", 60.0)
	if "pollen_cone_angle_degrees" in bullet:
		bullet.pollen_cone_angle_degrees = b.get("pollen_cone_angle_degrees", 70.0)

static func launch_bullet(player: Player, bullet: Node2D, spawn_pos: Vector2) -> void:
	"""Launch a bullet into the game"""
	GameShell.game_root().add_child(bullet)

	# The bullet's own _ready() just fired via add_child() above, and it
	# hardcodes fallback stats (see bullet.gd / bullet_yellow.gd) - those
	# would otherwise silently overwrite whatever configure_bullet() set
	# earlier (since that ran before the bullet was in the tree, i.e.
	# before _ready() existed to clobber it). Reapply now that _ready()
	# has already had its say, so the real Stats-driven values stick.
	configure_bullet(bullet)

	# Start the bullet
	if bullet.has_method("start"):
		bullet.start(spawn_pos)

	# Emit signal
	player.player_shot.emit(bullet)

static func on_shoot(player: Player) -> void:
	"""Handle visual and audio effects for shooting. Every form's main shot
	calls this once per shot fired (not for Sequential Shot follow-ups)."""
	if player.has_recoil_animation:
		PlayerVisuals.animate_recoil(player)
	# Pollen Path (yellow): a chance to leave pollen where the ship is.
	PollenPath.on_shot_fired(player)
