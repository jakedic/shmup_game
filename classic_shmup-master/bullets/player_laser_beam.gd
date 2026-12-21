# player_laser_beam.gd
#
# One of the flower (white) form's lasers - the player's version of the
# flower enemy's beam (enemies/flower_enemy.gd), using the same art.
# Created and driven by player/player_flower_shot.gd; you shouldn't need to
# spawn one by hand.
#
# It has two stages:
#   AIMING - while the shot charges: the thin red aiming line from
#            Flower_Charge.png, pointing straight up from the ship.
#   FIRING - after fire(): the beam from Flower_Lazer.png, for `duration`
#            seconds. Every damage_interval seconds it hits whatever it's
#            touching.
#
# Unlike the enemy's laser, it STOPS AT THE FIRST ENEMY in its path: every
# frame it looks straight up from the ship, finds the closest enemy and ends
# the beam (and the aiming line) there. Only that enemy gets hurt.
#
# It sits in the game root (not under the player, which is scaled) and moves
# itself to the ship's muzzle every frame, x_offset px to the side - the
# triple shot is three of these side by side. It can follow something else
# instead (setup_on()), e.g. the white power-ups' bloom flowers
# (bullets/bloom_flower.gd) or the Flower Laser secondary shot.
#
# Power alterations on the ability that fired it (source_id):
#   Speedy Synthesis - while firing, the beam sweeps a SWEEP_DEG arc from
#     left to right, centered on straight ahead.
#   Booming Beam - hits more than BOOM_DISTANCE_FRAC of the screen's height
#     from where the beam starts do extra damage, and the beam turns
#     slightly yellow past that point (BOOM_TINT).
#   Beneficial Beam - a chance to seed each enemy it hits.
#
# Damage: each hit does the main shot's damage stat unless damage_per_tick
# is set (>= 0). Fractions build up between hits under damage_key. Every hit
# is tagged {"laser": true} so seeded enemies can tell laser damage apart
# (Photosynthesis - status_effects/seeded_status.gd). With inflicts_seeded
# on (the flower form's own laser), whatever it hits becomes seeded.
extends Node2D
class_name PlayerLaserBeam

const PowerAlterations := preload("res://player/power_alterations.gd")
const LASER_TEXTURE := preload("res://Art assets/Player assets and transformations/Flower_Lazer.png")
const CHARGE_TEXTURE := preload("res://Art assets/Player assets and transformations/Flower_Charge.png")
# Same slices of the art as the flower enemy (see flower_enemy.gd).
const LASER_SLICE := Rect2(1280, 1432, 280, 600)
const CHARGE_SLICE := Rect2(1404, 1432, 20, 600)
# Same art scale as the flower enemy's Sprite2D, so the beams match in width.
const ART_SCALE := 0.0279

const HITBOX_WIDTH := 6.0        # width of the part of the beam that finds/hits enemies, px
const TOP_MARGIN := 16.0         # with nothing in the way, the beam runs this far past the top of the screen
const IMPACT_RADIUS := 3.0       # little glow where the beam meets an enemy
const MUZZLE_OFFSET := -8.0      # px in front of the ship where the beam starts
const SWEEP_DEG := 30.0          # Speedy Synthesis: total arc the beam sweeps while firing
const BOOM_DISTANCE_FRAC := 0.3  # Booming Beam: extra damage past this much of the screen's height
const BOOM_TINT := Color(1.0, 1.0, 0.55, 1.0)   # Booming Beam: the beam past that point

enum LaserStage { AIMING, FIRING }

var player: Node2D               # the ship (or whatever the beam follows - see setup_on())
var x_offset: float = 0.0
var damage_interval: float = 0.1
var damage_per_tick: float = -1.0   # < 0 = use the main shot's damage stat
var damage_key: String = "flower_laser"
var inflicts_seeded: bool = false
var is_primary_shot: bool = false
# The ability that fired this laser (Blossoming Beam, bloom flowers), for
# power alterations (player/power_alterations.gd): Booming Beam (more damage)
# and Beneficial Beam (chance to seed each enemy it hits).
var source_id: String = ""
var _seed_rolled := {}   # enemy instance id -> true (Beneficial Beam rolls once per enemy per laser)   # the flower form's own laser (its main shot) - see Bullet.is_primary_shot
var _use_muzzle: bool = true        # false = follow `player`'s own position, not the ship's muzzle

var _stage: LaserStage = LaserStage.AIMING
var _time_left: float = 0.0
var _tick_left: float = 0.0
var _target: Node2D = null       # first enemy in the beam's path (null = nothing)
var _length: float = 0.0

var _beam: Sprite2D
var _beam_far: Sprite2D          # Booming Beam: the yellow-tinted part past BOOM_DISTANCE_FRAC
var _line: Sprite2D
var _sweep := false              # Speedy Synthesis: sweeping while firing
var _fire_time := 0.0            # how long this beam fires for (for the sweep)
var _boom := false               # Booming Beam is on for this beam


func setup(owner_player: Node2D, offset_x: float) -> void:
	player = owner_player
	x_offset = offset_x


func setup_on(anchor: Node2D, offset_x: float) -> void:
	"""Follow `anchor`'s own position instead of the ship's muzzle (bloom
	flowers). The beam is removed if the anchor goes away."""
	player = anchor
	x_offset = offset_x
	_use_muzzle = false


func _ready() -> void:
	z_index = 1
	_beam = Sprite2D.new()
	_beam.texture = LASER_TEXTURE
	_beam.region_enabled = true
	_beam.region_rect = LASER_SLICE
	_beam.visible = false
	add_child(_beam)

	_beam_far = Sprite2D.new()
	_beam_far.texture = LASER_TEXTURE
	_beam_far.region_enabled = true
	_beam_far.region_rect = LASER_SLICE
	_beam_far.modulate = BOOM_TINT
	_beam_far.visible = false
	add_child(_beam_far)

	_line = Sprite2D.new()
	_line.texture = CHARGE_TEXTURE
	_line.region_enabled = true
	_line.region_rect = CHARGE_SLICE
	add_child(_line)

	_follow_player()
	_update_length()


func fire(duration: float, interval: float) -> void:
	"""Switch from the aiming line to the real beam for `duration` seconds.
	It hits straight away, then every `interval` seconds."""
	_stage = LaserStage.FIRING
	_time_left = duration
	_fire_time = maxf(duration, 0.01)
	if source_id != "":
		_sweep = PowerAlterations.value(source_id, "speedy_synthesis", 0.0) > 0.0
		_boom = PowerAlterations.value(source_id, "booming_beam", 0.0) > 0.0
	if _sweep:
		rotation = deg_to_rad(-SWEEP_DEG * 0.5)
	damage_interval = maxf(interval, 0.02)
	_tick_left = 0.0
	_line.visible = false
	_beam.visible = true


func is_firing() -> bool:
	return _stage == LaserStage.FIRING


func _process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_queued_for_deletion() \
			or (_use_muzzle and not player.get("is_alive")):
		queue_free()
		return
	_follow_player()
	_update_length()

	if _stage == LaserStage.FIRING:
		if _sweep:
			# Left to right across the arc over the beam's firing time.
			var t := clampf(1.0 - _time_left / _fire_time, 0.0, 1.0)
			rotation = deg_to_rad(lerpf(-SWEEP_DEG * 0.5, SWEEP_DEG * 0.5, t))
		_tick_left -= delta
		if _tick_left <= 0.0:
			_tick_left += damage_interval
			_hit_target()
		_time_left -= delta
		if _time_left <= 0.0:
			queue_free()
			return
	queue_redraw()


func _follow_player() -> void:
	if _use_muzzle:
		position = PlayerShooting.muzzle(player, MUZZLE_OFFSET) + Vector2(x_offset, 0.0)
	else:
		global_position = player.global_position + Vector2(x_offset, 0.0)


func _update_length() -> void:
	"""Find the first enemy straight above and end the beam there."""
	var max_length := maxf(position.y + TOP_MARGIN, 1.0)
	_target = _find_first_enemy(max_length)
	if _target:
		_length = clampf(-to_local(_target.global_position).y, 1.0, max_length)
	else:
		_length = max_length

	var sprite := _beam if _stage == LaserStage.FIRING else _line
	var slice := LASER_SLICE if _stage == LaserStage.FIRING else CHARGE_SLICE
	var near_length := _length
	# Booming Beam: past the boom distance, the beam is drawn yellow-tinted.
	var boom_at := _boom_distance()
	var split := _stage == LaserStage.FIRING and _boom and _length > boom_at
	if split:
		near_length = boom_at
		var far_length := _length - boom_at
		_beam_far.position = Vector2(0.0, -boom_at - far_length / 2.0)
		_beam_far.scale = Vector2(ART_SCALE, far_length / slice.size.y)
	_beam_far.visible = split
	sprite.position = Vector2(0.0, -near_length / 2.0)
	sprite.scale = Vector2(ART_SCALE, near_length / slice.size.y)


func _boom_distance() -> float:
	return get_viewport_rect().size.y * BOOM_DISTANCE_FRAC


func _find_first_enemy(max_length: float) -> Node2D:
	var space := get_world_2d().direct_space_state
	var rect := RectangleShape2D.new()
	rect.size = Vector2(HITBOX_WIDTH, max_length)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rect
	query.transform = Transform2D(global_rotation, to_global(Vector2(0.0, -max_length / 2.0)))   # follows the Speedy Synthesis sweep
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var best: Node2D = null
	var best_y := -INF
	for hit in space.intersect_shape(query, 64):
		var c = hit.get("collider")
		if not (c is Node2D) or not c.is_in_group("enemies"):
			continue
		if "is_alive" in c and not c.is_alive:
			continue
		if c.is_queued_for_deletion():
			continue
		# Closest one above the ship = the one lowest on screen.
		var y: float = c.global_position.y
		if y > global_position.y + 4.0:
			continue   # behind/below the muzzle
		if y > best_y:
			best_y = y
			best = c
	return best


func _hit_target() -> void:
	if _target == null or not is_instance_valid(_target) or not _target.has_method("take_damage"):
		return
	var per_hit := damage_per_tick
	if per_hit < 0.0:
		per_hit = float(Stats.get_category("bullet").get("damage", 1))
	if source_id != "":
		# Booming Beam: extra damage only on enemies far from where the beam starts.
		if _length > _boom_distance():
			per_hit *= PowerAlterations.value(source_id, "booming_beam", 1.0)
		# Beneficial Beam: one roll per enemy this laser hits.
		var tid := _target.get_instance_id()
		if not _seed_rolled.has(tid):
			_seed_rolled[tid] = true
			var chance := PowerAlterations.value(source_id, "beneficial_beam", 0.0)
			if chance > 0.0 and randf() < chance and _target.has_method("apply_status_effect") \
					and not _target.has_status_effect(StatusEffects.SEEDED):
				_target.apply_status_effect(StatusEffects.SEEDED, {"source": source_id})
	# Seed first, so this hit already counts toward the bloom.
	if inflicts_seeded and _target.has_method("apply_status_effect"):
		_target.apply_status_effect(StatusEffects.SEEDED, {})
	var dmg := PlayerPowerUps.whole_damage(damage_key, per_hit)
	if dmg > 0:
		_target.take_damage(dmg, {"source": "bullet", "laser": true, "primary": is_primary_shot})


func _draw() -> void:
	if _stage == LaserStage.FIRING and _target != null and is_instance_valid(_target):
		draw_circle(Vector2(0.0, -_length), IMPACT_RADIUS, Color(1.0, 1.0, 1.0, 0.85))
