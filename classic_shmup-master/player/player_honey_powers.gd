extends RefCounted

## Shared pieces of the ORANGE (hive) power-ups - see "ORANGE POWER-UPS" in
## player/player_powerups.gd. Load it with
## `const PlayerHoneyPowers := preload("res://player/player_honey_powers.gd")`
## (no class_name on purpose, so the editor never has to re-scan for it).
##
##   spawn_honey_shot()  - one player honey shot (a glob or a wall) that makes
##                         enemies sticky. Used by everything below and by
##                         player/player_honey_shot.gd.
##   fire_jump_walls()   - Gooey Liftoff / Gooey Landing: 3 honey walls
##                         straight up and 25 degrees to each side, like the
##                         hive enemy's spread.
##   on_enemy_died()     - called from BaseEnemy.die() for every kill:
##                         Sticky Burst (chance to spray 8 globs) and Honey
##                         Stockpile (sticky kills fill the honeycomb).
##   grant_comb()        - give the player a honeycomb (Structural Burst,
##                         Waxy Reconstruction, Power Comb).

const HONEY_SHOT_SCENE := preload("res://bullets/honey_wall_shot.tscn")
const PlayerHoneycombs := preload("res://player/player_honeycombs.gd")

# --- Gooey Liftoff / Gooey Landing walls ---
const JUMP_WALL_GLOBS := 5          # as wide as the hive enemy's wall
const JUMP_WALL_SPREAD_DEG := 25.0  # same spread as the hive enemy's 3 walls
const JUMP_WALL_DAMAGE := 2
const JUMP_WALL_SPEED := 160.0
const JUMP_WALL_RANGE := 200.0
const JUMP_WALL_PASSES := 0         # 0 = each wall is used up by the first enemy it hits (it also
                                    # disappears after blocking one enemy bullet - see honey_wall_shot.gd)

# --- Sticky Burst ---
const BURST_GLOB_COUNT := 8
const BURST_GLOB_DAMAGE := 1
const BURST_GLOB_SPEED := 110.0
const BURST_GLOB_RANGE := 55.0

# --- Honeycombs ---
const COMB_BASE_DURATION := 20.0    # seconds, before the power-up multipliers


static func spawn_honey_shot(from_pos: Vector2, dir: Vector2, globs: int, damage: int,
		speed: float, max_range: float, sticky_mult: float, blocks_bullets: bool,
		passes: int = 0) -> Node2D:
	"""One honey shot from the player: `globs` globs wide (1 = a single
	glob), flying along `dir`, making every enemy it hits sticky for
	sticky_mult x the normal time. Not configured from the main shot's stats
	(no homing, Long Shot, etc.) - it's its own thing."""
	var shot = HONEY_SHOT_SCENE.instantiate()
	shot.glob_count = globs
	shot.sticky_duration_mult = sticky_mult
	shot.blocks_enemy_bullets = blocks_bullets
	GameShell.game_root().add_child(shot)
	# After add_child - Bullet._ready() can reset things.
	shot.set_damage(damage)
	shot.set_speed(speed)
	shot.max_distance = max_range
	shot.set_penetration_count(passes)
	shot.face_direction = true   # walls fly broadside-first along their path
	shot.start(from_pos, dir)
	return shot


static func fire_jump_walls(player: Node2D, sticky_mult: float) -> void:
	"""Gooey Liftoff / Gooey Landing: 3 big honey walls from the ship -
	straight up and JUMP_WALL_SPREAD_DEG either side."""
	if sticky_mult <= 0.0 or not is_instance_valid(player):
		return
	var from_pos: Vector2 = PlayerShooting.muzzle(player)
	for angle_deg in [-JUMP_WALL_SPREAD_DEG, 0.0, JUMP_WALL_SPREAD_DEG]:
		spawn_honey_shot(from_pos, Vector2.UP.rotated(deg_to_rad(angle_deg)), JUMP_WALL_GLOBS,
			JUMP_WALL_DAMAGE, JUMP_WALL_SPEED, JUMP_WALL_RANGE, sticky_mult, true, JUMP_WALL_PASSES)


static func on_enemy_died(enemy: Node2D) -> void:
	"""Every enemy death (BaseEnemy.die()). Status effects are still on the
	enemy at this point."""
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	var was_sticky: bool = enemy.has_method("has_status_effect") and enemy.has_status_effect(StatusEffects.STICKY)

	# Sticky Burst: a chance to spray BURST_GLOB_COUNT globs in a ring.
	var chance: float = float(Stats.get_stat("honey", "burst_chance"))
	if chance > 0.0 and randf() < chance:
		var origin: Vector2 = enemy.global_position
		var start_angle := randf() * TAU
		for i in BURST_GLOB_COUNT:
			var dir := Vector2.UP.rotated(start_angle + TAU * float(i) / BURST_GLOB_COUNT)
			# Start just outside the dying enemy so the globs don't hit it.
			spawn_honey_shot(origin + dir * 6.0, dir, 1, BURST_GLOB_DAMAGE,
				BURST_GLOB_SPEED, BURST_GLOB_RANGE, 1.0, false)

	# Honey Stockpile: sticky kills fill the honeycomb.
	if was_sticky and float(Stats.get_stat("honey", "stockpile_health")) > 0.0:
		var player := _player(enemy)
		if player:
			PlayerHoneycombs.add_stockpile_kill(player)


static func grant_comb(player: Node, source_mult: float) -> void:
	"""Give the player a honeycomb lasting COMB_BASE_DURATION x the source
	power-up's multiplier x Architectural Integrity's. No-op if source_mult
	is 0 (that power-up isn't owned)."""
	if source_mult <= 0.0 or not is_instance_valid(player) or not ("is_alive" in player and player.is_alive):
		return
	var mult: float = maxf(float(Stats.get_stat("honey", "comb_duration_mult")), 1.0)
	PlayerHoneycombs.add_comb(player, COMB_BASE_DURATION * source_mult * mult)


static func _player(from: Node) -> Node2D:
	var p = from.get_tree().get_first_node_in_group("player")
	return p if p is Node2D else null
