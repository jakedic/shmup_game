extends RefCounted

## Hive (orange) form's shooting - what absorbing a beehive enemy gives you
## (PlayerTransformations.transform_hive()). Called from
## PlayerShooting.handle_shoot_input() only while player.current_form == "hive".
## Load it with `const PlayerHiveShot := preload("res://player/player_hive_shot.gd")`.
##
## Every shot is a volley of three small honey walls (bullets/honey_wall_shot.gd):
## one straight ahead and one SPREAD_ANGLE_DEG to each side. Each honey wall
## cancels out one enemy bullet.
##
##   Tap / hold shoot      -> fires normally while the ship moves.
##   Keep holding PLANT_HOLD_TIME seconds (1)
##                         -> the ship PLANTS: it stops moving, keeps firing
##                            PLANTED_FIRE_RATE_MULT x as fast, and shakes like
##                            the hive enemy does before it fires. Left/right
##                            now turns the ship (and where the volleys go)
##                            instead of moving it, up to MAX_AIM_DEG either way.
##   Release shoot         -> the ship un-plants, can move again, and turns back
##                            to face straight up over RETURN_TIME seconds.
##
## cancel() is called from PlayerAbsorption.reset_to_default_form() so the
## ship never stays planted or turned after the form ends.

# --- Volley ---
const SPREAD_ANGLE_DEG := 25.0      # side shots, this far left/right of the center shot
const MUZZLE_OFFSET := -8.0          # px in front of the ship where the walls appear

# --- Planting (hold to fire in place) ---
const PLANT_HOLD_TIME := 1.0         # seconds shoot must be held before the ship plants
const PLANTED_FIRE_RATE_MULT := 1.25 # fire rate while planted (1.25 = 25% faster)
const AIM_TURN_SPEED_DEG := 150.0    # how fast left/right turns the planted ship, degrees/sec
const MAX_AIM_DEG := 80.0            # how far the planted ship can turn either way
const RETURN_TIME := 0.2             # seconds to turn back to straight up after letting go

# --- Planted shake (same feel as the hive enemy - enemies/hive_solo.gd) ---
const JITTER_AMPLITUDE := 1.25       # px
const JITTER_ROTATION_DEG := 4.0
const JITTER_INTERVAL := 0.03        # seconds between re-rolls
const JITTER_RAMP_UP := 0.25         # seconds for the shake to reach full strength


static func handle_input(player: Player, delta: float) -> void:
	if not player.is_alive:
		return
	if Input.is_action_pressed("shoot"):
		player.hive_hold_time += delta
		# Don't plant mid-jump or during the landing pause - wait until the
		# ship is back on its own.
		if not player.hive_planted and player.hive_hold_time >= PLANT_HOLD_TIME \
				and not player.is_dashing and not player.is_landing_paused:
			_plant(player)
		if player.hive_planted:
			_update_planted(player, delta)
		_try_fire(player)
	else:
		player.hive_hold_time = 0.0
		if player.hive_planted:
			_unplant(player)


static func cancel(player: Player) -> void:
	"""Drop out of the planted state immediately (no turn-back animation).
	Safe to call any time, in any form."""
	player.hive_hold_time = 0.0
	if player.hive_return_tween and player.hive_return_tween.is_valid():
		player.hive_return_tween.kill()
	if player.hive_planted:
		player.position = player.hive_anchor
		player.hive_planted = false
	player.hive_aim = 0.0
	var ship := player.get_node_or_null("Ship") as Node2D
	if ship and not player.is_dashing:
		ship.rotation = 0.0


static func _plant(player: Player) -> void:
	player.hive_planted = true
	player.hive_anchor = player.position
	player.current_velocity = Vector2.ZERO
	player.hive_plant_time = 0.0
	player.hive_jitter_timer = 0.0
	# If the ship was still turning back from the last plant, pick up from
	# wherever it got to.
	if player.hive_return_tween and player.hive_return_tween.is_valid():
		player.hive_return_tween.kill()
	var ship := player.get_node_or_null("Ship") as Node2D
	player.hive_aim = ship.rotation if ship else 0.0


static func _update_planted(player: Player, delta: float) -> void:
	var turn := Input.get_axis("left", "right")
	var max_aim := deg_to_rad(MAX_AIM_DEG)
	player.hive_aim = clampf(player.hive_aim + turn * deg_to_rad(AIM_TURN_SPEED_DEG) * delta, -max_aim, max_aim)

	# Shake: re-roll a small offset/tilt every JITTER_INTERVAL, ramping up.
	player.hive_plant_time += delta
	player.hive_jitter_timer -= delta
	if player.hive_jitter_timer <= 0.0:
		player.hive_jitter_offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * JITTER_AMPLITUDE
		player.hive_jitter_rotation = randf_range(-1.0, 1.0) * deg_to_rad(JITTER_ROTATION_DEG)
		player.hive_jitter_timer = JITTER_INTERVAL
	var strength: float = 1.0 if JITTER_RAMP_UP <= 0.0 else clampf(player.hive_plant_time / JITTER_RAMP_UP, 0.0, 1.0)
	player.position = player.hive_anchor + player.hive_jitter_offset * strength
	var ship := player.get_node_or_null("Ship") as Node2D
	if ship:
		ship.rotation = player.hive_aim + player.hive_jitter_rotation * strength


static func _unplant(player: Player) -> void:
	player.hive_planted = false
	player.position = player.hive_anchor   # drop the shake offset
	player.hive_aim = 0.0
	var ship := player.get_node_or_null("Ship") as Node2D
	if ship == null:
		return
	if player.hive_return_tween and player.hive_return_tween.is_valid():
		player.hive_return_tween.kill()
	player.hive_return_tween = player.create_tween()
	player.hive_return_tween.tween_property(ship, "rotation", 0.0, RETURN_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


static func _try_fire(player: Player) -> void:
	if not player.can_shoot or player.bullet_scene == null:
		return
	player.can_shoot = false
	var cooldown: float = player.shoot_cooldown
	if player.hive_planted:
		cooldown /= PLANTED_FIRE_RATE_MULT
	player.get_node("GunCooldown").start(maxf(cooldown, 0.05))

	var aim: float = player.hive_aim if player.hive_planted else 0.0
	_fire_volley(player, aim)
	PlayerShooting.on_shoot(player)
	# Sequential Shot (white): more volleys follow right behind, same aim.
	PlayerShooting.schedule_follow_ups(player, func():
		if player.current_form == "hive":
			_fire_volley(player, aim))


static func _fire_volley(player: Player, aim: float) -> void:
	if player.bullet_scene == null:
		return
	var spawn: Vector2 = PlayerShooting.ship_center(player) + Vector2(0, MUZZLE_OFFSET).rotated(aim)
	for angle_deg in [-SPREAD_ANGLE_DEG, 0.0, SPREAD_ANGLE_DEG]:
		var bullet := PlayerShooting.create_bullet(player.bullet_scene)
		if bullet == null:
			continue
		# Add first so the bullet's _ready() runs, then apply the live
		# Stats values (same order as PlayerShooting.launch_bullet()).
		GameShell.game_root().add_child(bullet)
		PlayerShooting.configure_bullet(bullet)
		if bullet.has_method("start"):
			bullet.start(spawn, Vector2.UP.rotated(aim + deg_to_rad(angle_deg)))
		player.player_shot.emit(bullet)
