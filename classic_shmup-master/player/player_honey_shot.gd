extends RefCounted

## "Secondary Shot: Honey" orange power-up (hive_honey_shot - see
## player/player_powerups.gd): while it's owned, holding "shoot" also fires a
## pair of honey globs, ANGLE_DEG to the left and right of straight ahead,
## on their own cooldown (Stats "honey"/"shot_cooldown"). They do a little
## damage and make every enemy they hit sticky for Stats
## "honey"/"shot_sticky_mult" x the normal 4 seconds. Works in every form,
## alongside whatever the main shot is doing - same idea as the yellow
## pollen shot (player/player_pollen_shot.gd).
##
## Called from player.gd every frame; load it with
## `const PlayerHoneyShot := preload("res://player/player_honey_shot.gd")`.

const PlayerHoneyPowers := preload("res://player/player_honey_powers.gd")

const ANGLE_DEG := 45.0
const FORWARD_OFFSET := -6.0   # px in front of the ship's center


static func handle_input(player: Player, delta: float) -> void:
	if player.honey_cooldown_remaining > 0.0:
		player.honey_cooldown_remaining -= delta
	var sticky_mult: float = float(Stats.get_stat("honey", "shot_sticky_mult"))
	if sticky_mult <= 0.0 or not player.is_alive:
		return
	if Input.is_action_pressed("shoot") and player.honey_cooldown_remaining <= 0.0:
		_fire(player, sticky_mult)


static func _fire(player: Player, sticky_mult: float) -> void:
	var h: Dictionary = Stats.get_category("honey")
	player.honey_cooldown_remaining = float(h.get("shot_cooldown", 0.5))
	var from_pos: Vector2 = PlayerShooting.muzzle(player, FORWARD_OFFSET)
	for angle_deg in [-ANGLE_DEG, ANGLE_DEG]:
		# Fractional damage (0.25) builds up from glob to glob - 1 glob in 4
		# does 1 damage (see PlayerPowerUps.whole_damage()).
		var dmg := PlayerPowerUps.whole_damage("honey_shot", float(h.get("shot_damage", 0.25)))
		var shot := PlayerHoneyPowers.spawn_honey_shot(from_pos, Vector2.UP.rotated(deg_to_rad(angle_deg)), 1,
			dmg, float(h.get("shot_speed", 150.0)), float(h.get("shot_range", 150.0)), sticky_mult, false, 0, "hive_honey_shot")
		player.player_shot.emit(shot)
