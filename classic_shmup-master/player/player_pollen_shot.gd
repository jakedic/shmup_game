extends RefCounted
class_name PlayerPollenShot

## "Secondary Shot: Pollen" yellow power-up (see player/player_powerups.gd -
## yellow_pollen_shot): once granted, holding "shoot" fires a pair of weak,
## slow, wiggling pollen-ball bullets from the left and right of the ship,
## alongside whatever the normal bullet is doing. Completely independent of
## PlayerShooting - separate scene (bullet_pollen), separate stats
## (Stats.get_category("pollen")), and its own cooldown, so it never
## competes with or replaces the primary fire.
##
## Called from player.gd every frame as
## PlayerPollenShot.handle_input(self, delta).

# How far left/right of center and how far forward of center (relative to
# the ship's origin) the two pollen balls spawn from.
const SIDE_OFFSET := 6.0
const FORWARD_OFFSET := -4.0

static func handle_input(player: Player, delta: float) -> void:
	if player.pollen_cooldown_remaining > 0.0:
		player.pollen_cooldown_remaining -= delta

	if not player.has_pollen_shot or not player.is_alive:
		return

	if Input.is_action_pressed("shoot") and player.pollen_cooldown_remaining <= 0.0:
		_fire(player)

static func _fire(player: Player) -> void:
	var p: Dictionary = Stats.get_category("pollen")
	if p.is_empty():
		return

	if not player.bullet_pollen_scene:
		return

	player.pollen_cooldown_remaining = p.get("cooldown", 0.35)

	var spawn_center = PlayerShooting.muzzle(player, FORWARD_OFFSET)
	_spawn_one(player, spawn_center + Vector2(-SIDE_OFFSET, 0), p)
	_spawn_one(player, spawn_center + Vector2(SIDE_OFFSET, 0), p)

static func _spawn_one(player: Player, spawn_pos: Vector2, p: Dictionary) -> void:
	var bullet: Node2D = player.bullet_pollen_scene.instantiate()
	if not bullet:
		return

	# Add to the tree first so _ready() runs, then apply the live
	# Stats-driven values - same reason as PlayerShooting.launch_bullet():
	# the bullet's own _ready() hardcodes fallback stats that would
	# otherwise clobber whatever we set beforehand.
	GameShell.game_root().add_child(bullet)

	if bullet.has_method("set_damage"):
		# Damage can be fractional (0.1 by default) but bullets deal whole
		# numbers, so the fraction carries from ball to ball: 1 ball in 10
		# does 1 damage, the rest 0 - see PlayerPowerUps.whole_damage().
		bullet.set_damage(PlayerPowerUps.whole_damage("pollen_shot", float(p.get("damage", 0.1))))
	if bullet.has_method("set_speed"):
		bullet.set_speed(p.get("speed", 90.0))
	if "max_distance" in bullet:
		bullet.max_distance = p.get("max_distance", 220.0)
	if "wiggle_amplitude" in bullet:
		bullet.wiggle_amplitude = p.get("wiggle_amplitude", 10.0)
	if "wiggle_frequency" in bullet:
		bullet.wiggle_frequency = p.get("wiggle_frequency", 6.0)
	# Every hit pollinates, for pollination_duration seconds (the power-up's
	# level: 4 / 6 / 7s - see status_effects/pollinated_status.gd).
	if "status_effect_chance" in bullet:
		bullet.status_effect_chance = 1.0
	if "status_effect_data" in bullet:
		# "source" = this ability, for power alterations (player/power_alterations.gd).
		bullet.status_effect_data = {"duration": float(p.get("pollination_duration", 4.0)), "source": "yellow_pollen_shot"}

	if bullet.has_method("start"):
		bullet.start(spawn_pos, Vector2.UP)

	player.player_shot.emit(bullet)
