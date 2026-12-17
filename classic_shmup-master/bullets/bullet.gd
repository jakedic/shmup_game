# bullet_base.gd
class_name Bullet extends Area2D

# Global switch for whether player bullets and enemy bullets collide with
# each other and cancel out on overlap. false (current default) = bullets
# just pass through each other, no matter which side hit which. Flip to
# true to restore the original "1-for-1 trade" behavior.
# Read from both sides of the interaction: handle_enemy_bullet_collision()
# below, and EnemyBullet.handle_player_bullet_collision() in
# enemy_bullets/enemy_bullet_template.gd (via Bullet.bullet_vs_bullet_collision_enabled),
# so there's exactly one place to flip.
static var bullet_vs_bullet_collision_enabled: bool = false

# Core bullet properties - all @export for easy customization
@export var speed: float = -250
@export var damage: int = 1
@export var pierce_count: int = 0  # 0 means no piercing
# Penetration (gray_penetration power-up): unlike pierce_count, which only
# lets a bullet carry on after KILLING an enemy, penetration lets it carry on
# through an enemy that SURVIVED the hit (armored ones included). Each enemy
# it goes through uses one up. 0 = normal bullet.
@export var penetration_count: int = 0
@export var max_distance: float = 1000.0  # Max distance before bullet expires
# Bullet Shield (orange power-up, Stats "bullet"/"enemy_bullet_blocks", set
# by PlayerShooting.configure_bullet()): this shot cancels this many enemy
# bullets it touches, then is used up itself. 0 = passes through them.
var enemy_bullet_blocks: int = 0
var _enemy_bullets_blocked: int = 0
# Long Shot power-up (set by PlayerShooting.configure_bullet() from Stats
# "bullet"/"distance_damage_bonus"): +this x 100% damage for every
# LONG_SHOT_DISTANCE_UNIT px travelled. 0 = off.
var distance_damage_bonus: float = 0.0
const LONG_SHOT_DISTANCE_UNIT := 125.0   # = the base shot range
@export var bounce_count: int = 0  # How many times bullet bounces off screen edges
@export var split_on_death: bool = false  # Split into smaller bullets when destroyed
@export var split_count: int = 2  # How many bullets to split into
@export var split_angle_spread: float = 30.0  # Angle spread for split bullets

# Status-effect infliction (generic - see status_effects/status_effect_registry.gd).
# Any bullet can inflict any registered status just by setting these two;
# nothing else in this file needs to know what the status actually does.
# e.g. bullets/bullet_pollen.gd sets status_effect_name = StatusEffects.POLLINATED,
# status_effect_chance = 0.2.
@export var status_effect_name: String = ""  # empty = doesn't inflict anything
@export var status_effect_chance: float = 0.0  # 0.0-1.0 chance per hit
# Passed to apply_status_effect() with the status - e.g. Secondary Shot:
# Pollen sends {"duration": s} so its pollination wears off.
var status_effect_data: Dictionary = {}
# The ability (power-up id) behind this bullet's status / cone, for power
# alterations (player/power_alterations.gd) - added as "source" to the
# status it inflicts. Set by PlayerShooting.configure_bullet() for
# Cross-Pollination; pollen pellets put it in status_effect_data instead.
var status_source: String = ""
# If true, this bullet won't try to inflict its status effect on the very
# first enemy it hits - only on enemies hit afterward via piercing. No effect
# on a non-piercing bullet, since it never gets a "second hit" anyway.
@export var status_effect_skip_first_hit: bool = false

# Cross-Pollination power-up (see yellow_piercing_pollen in
# player/player_powerups.gd). When enabled, the moment this bullet hits its
# first enemy, it releases a cone-shaped burst of pollen that continues on
# past that enemy - every other enemy caught in the cone becomes pollinated
# (using this bullet's status_effect_name, so it stays in sync with whatever
# status the power-up is actually granting) and leaves a patch of pollen
# residue lasting POLLEN_RESIDUE DURATION x pollen_cone_residue_mult
# (1 / 1.25 / 1.5 by level).
@export var pollen_cone_enabled: bool = false
@export var pollen_cone_residue_mult: float = 1.0
@export var pollen_cone_range: float = 60.0
@export var pollen_cone_angle_degrees: float = 70.0
# Each enemy the cone pollinates also leaves a patch of pollen residue where
# it was (same residue as the yellow form's puff burst - 50% to pollinate
# each enemy passing through, fades in a couple of seconds).
const POLLEN_RESIDUE_SCRIPT := preload("res://status_effects/pollen_residue.gd")

# Homing properties
@export var homing_enabled: bool = false
# Max turn rate while homing, in radians per second (see update_homing()).
# 1.2 = ~70 degrees/second. Capped turning (instead of snapping toward the
# target) keeps shots on smooth arcs - they can't circle an enemy.
@export var homing_strength: float = 1.2
# A homing shot only locks onto enemies within this angle of where it's
# heading, and lets go (flies straight) once the target is more than
# HOMING_RELEASE_ANGLE off - i.e. it went past it.
const HOMING_LOCK_ANGLE := deg_to_rad(60.0)
const HOMING_RELEASE_ANGLE := deg_to_rad(90.0)
# When true, the bullet's node is rotated to point along its direction of
# travel every frame (the sprite is drawn pointing up). Set for the player's
# main shot by PlayerShooting.configure_bullet().
var face_direction: bool = false
# True for the player's PRIMARY shot (the main shot of whatever form - set by
# PlayerShooting.configure_bullet()). Passed to take_damage() as "primary" so
# kill effects that only count primary-shot kills (Sticky Surge, Battle Buds)
# can tell. Secondary shots, honey globs, etc. leave it false.
var is_primary_shot: bool = false
@export var homing_start_delay: float = 0.0  # Delay before homing starts

# Visual/effect properties
@export var bullet_color: Color = Color.WHITE
@export var trail_enabled: bool = false
@export var trail_length: float = 0.5
@export var glow_enabled: bool = false
@export var glow_color: Color = Color.YELLOW
@export var glow_energy: float = 0.5

# Internal variables
var direction: Vector2 = Vector2.UP
var _target = null
var distance_traveled: float = 0.0
var spawn_position: Vector2
var current_pierce: int = 0
var current_penetration: int = 0
var current_bounce: int = 0
var time_alive: float = 0.0
var is_homing_active: bool = false
var _retarget_timer: float = 0.0
# How many enemies this bullet has hit so far (regardless of whether they
# died), used by status_effect_skip_first_hit to tell "the first enemy shot"
# apart from anything hit afterward while piercing.
var enemies_hit_count: int = 0

var slow_down: int = 0

# Pollination bounce (status_effects/pollinated_status.gd): when this bullet
# hits a pollinated enemy and bounces, it flies straight at this enemy and
# ignores every other enemy until it gets there (or the target dies).
var _bounce_target: Node2D = null

func _ready():
	"""Called when bullet is added to scene"""
	# Apply visual properties
	apply_visuals()
	
	# Needed so things like Bubble._on_area_entered() (which only reacts to
	# area.is_in_group("player_bullet")) can recognize the default player
	# shot. bullet_yellow.gd and bullet_pollen.gd already add themselves to
	# this group in their own _ready(); the base/default bullet was missing
	# it, which is why bubbles never exploded from a normal shot.
	add_to_group("player_bullet")
	
	# Custom initialization for child classes
	custom_ready()

func apply_visuals():
	"""Apply visual properties like color and glow"""
	modulate = bullet_color
	
	if glow_enabled:
		add_glow_effect()

func add_glow_effect():
	"""Add a light/glow effect to the bullet"""
	var light = PointLight2D.new()
	light.color = glow_color
	light.energy = glow_energy
	light.texture_scale = 0.5
	add_child(light)

func start(pos: Vector2, dir: Vector2 = Vector2.UP):
	"""Initialize bullet with starting position and direction"""
	position = pos
	spawn_position = pos
	direction = dir.normalized() if dir.length() > 0 else Vector2.UP
	if face_direction:
		rotation = direction.angle() + PI / 2.0
	
	# Start homing delay timer if needed
	if homing_enabled and homing_start_delay > 0:
		await get_tree().create_timer(homing_start_delay).timeout
		is_homing_active = true
	else:
		is_homing_active = homing_enabled
	
	# Custom initialization for child classes
	custom_start()

func custom_ready():
	"""Override this in child classes for custom ready behavior"""
	pass

func custom_start():
	"""Override this in child classes for custom initialization"""
	pass

func _process(delta: float):
	"""Process bullet movement and behavior each frame"""
	time_alive += delta
	
	# Bouncing to the next enemy (pollination) - head straight for it.
	if _bounce_target != null:
		if _is_valid_homing_target(_bounce_target):
			var to_t: Vector2 = _bounce_target.global_position - global_position
			if to_t.length() > 0.1:
				direction = to_t.normalized()
		else:
			_bounce_target = null

	if face_direction:
		rotation = direction.angle() + PI / 2.0   # sprite points up = Vector2.UP

	# Calculate movement
	var movement = direction * speed * delta
	
	# Update position
	position += movement
	
	# Update distance traveled
	distance_traveled += abs(movement.length())
	
	#Slow Down at the end
	if distance_traveled >= max_distance*0.95 and slow_down==0:
		speed=speed/2
		slow_down=1
		return
	
	# Check if bullet has exceeded max distance
	if distance_traveled >= max_distance:
		on_max_distance_reached()
		return
	
	# Handle homing behavior. With no target set, a homing bullet picks the
	# nearest living enemy ahead of it (re-checked a few times a second).
	if is_homing_active and _bounce_target == null:
		if not _is_valid_homing_target(_target):
			_target = null
			_retarget_timer -= delta
			if _retarget_timer <= 0.0:
				_retarget_timer = 0.15
				_target = _find_nearest_enemy_ahead()
		if _target:
			update_homing(delta)
	
	# Handle bouncing
	if bounce_count > 0:
		check_bounce()
	
	# Custom per-frame logic for child classes
	custom_process(delta)

func _is_valid_homing_target(t) -> bool:
	return t != null and is_instance_valid(t) and not t.is_queued_for_deletion() \
			and not ("is_alive" in t and not t.is_alive)


func _find_nearest_enemy_ahead() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node2D) or not _is_valid_homing_target(e):
			continue
		var to_e: Vector2 = e.global_position - global_position
		if absf(direction.angle_to(to_e)) > HOMING_LOCK_ANGLE:
			continue   # too far off to the side (or behind) - don't swing round for it
		var d := to_e.length()
		if d < best_dist:
			best_dist = d
			best = e
	return best


func update_homing(delta: float):
	"""Turn toward the target at most homing_strength radians per second.
	If the target has ended up more than HOMING_RELEASE_ANGLE off our heading
	(we flew past it), let go for good and keep flying straight - that's what
	stops shots from orbiting an enemy."""
	var to_target: Vector2 = _target.global_position - global_position
	var off := direction.angle_to(to_target)
	if absf(off) > HOMING_RELEASE_ANGLE:
		_target = null
		is_homing_active = false
		return
	var max_turn := homing_strength * delta
	direction = direction.rotated(clampf(off, -max_turn, max_turn)).normalized()
	if face_direction:
		rotation = direction.angle() + PI / 2.0

func check_bounce():
	"""Handle bullet bouncing off screen edges"""
	var viewport = get_viewport_rect()
	
	# Check screen bounds
	if global_position.x <= 0 or global_position.x >= viewport.size.x:
		direction.x *= -1  # Reverse horizontal direction
		current_bounce += 1
		on_bounce()
	
	if global_position.y <= 0:
		direction.y *= -1  # Reverse vertical direction (only at top)
		current_bounce += 1
		on_bounce()
	
	# Check if bounce limit reached
	if current_bounce >= bounce_count:
		queue_free()

func on_bounce():
	"""Called when bullet bounces - override for custom bounce effects"""
	# Example: Play bounce sound
	# $BounceSound.play() if has_node("BounceSound") else null
	pass

func on_max_distance_reached():
	"""Called when bullet reaches max distance"""
	if split_on_death:
		split_bullet()
	queue_free()

func split_bullet():
	"""Split bullet into multiple smaller bullets"""
	for i in range(split_count):
		var angle = deg_to_rad(split_angle_spread) * (i - (split_count - 1) / 2.0)
		var split_direction = direction.rotated(angle)
		
		# Create split bullet (would need a split bullet scene)
		# var split_bullet = split_bullet_scene.instantiate()
		# get_parent().add_child(split_bullet)
		# split_bullet.start(position, split_direction)
		# split_bullet.damage = damage / 2
		# split_bullet.speed = speed * 0.8
	pass

func custom_process(delta: float):
	"""Override this in child classes for custom per-frame logic"""
	pass

func _on_visible_on_screen_notifier_2d_screen_exited():
	"""Handle when bullet leaves the screen"""
	queue_free()

func _on_area_entered(area: Area2D):
	"""Handle collisions with other areas"""
	if area.is_in_group("enemies"):
		handle_enemy_collision(area)
	elif area.is_in_group("enemy_bullet"):
		handle_enemy_bullet_collision(area)
	
	# Call custom collision handler
	custom_area_collision(area)

func handle_enemy_collision(area: Area2D):
	"""Handle collision with enemy area"""
	if area.is_in_group("enemies"):
		# Prevent multiple collisions in same frame
		if is_queued_for_deletion():
			return
		# Mid-bounce (pollination): pass over everything but the target.
		if _bounce_target != null and _is_valid_homing_target(_bounce_target) and area != _bounce_target:
			return
		_bounce_target = null
		
		# Was the enemy pollinated going into this hit? (Only bullets that
		# actually do damage trigger pollination - not pollen puffs.)
		var was_pollinated: bool = damage > 0 and area.has_method("has_status_effect") \
				and area.has_status_effect(StatusEffects.POLLINATED)
		
		# Check BEFORE dealing damage - this is about whatever status the
		# enemy already had going into this hit (e.g. already pollinated),
		# not anything this same hit might apply below.
		var blocks_pierce := _enemy_blocks_pierce(area)
		
		# Whether this is the very first enemy this bullet has ever hit -
		# used both by status_effect_skip_first_hit and by the
		# Cross-Pollination pollen cone below. Captured (along with the
		# enemy's position) BEFORE dealing damage, since take_damage()
		# below can free the enemy while we are awaiting it.
		var is_first_hit := enemies_hit_count == 0
		var hit_position: Vector2 = area.global_position
		
		# Count this enemy toward "enemies hit" BEFORE applying/rolling the
		# status effect below, so status_effect_skip_first_hit can tell this
		# was (or wasn't) the first enemy this bullet has hit.
		enemies_hit_count += 1
		
		# Damage the enemy
		var enemy_died = false
		if area.has_method("take_damage"):
			enemy_died = await area.take_damage(_hit_damage(), {"source": "bullet", "penetrating": penetration_count > 0, "primary": is_primary_shot})
		elif area.has_method("explode"):
			area.explode()
			enemy_died = true
		
		# Only try to inflict a new status on an enemy that's still around
		# to carry it.
		if not enemy_died:
			_maybe_inflict_status_effect(area)
		
		# Cross-Pollination: release the pollen cone once, right after the
		# first enemy this bullet ever hits - regardless of whether that
		# enemy survived the hit.
		if is_first_hit:
			_release_pollen_cone(hit_position, area)
		
		# (Pollinated shots used to bounce on to the next enemy here - removed
		# 2026-12-10; pollination is now +25% damage taken (2026-12-17), see
		# status_effects/pollinated_status.gd.)
		
		# A status that blocks pierce consumption (e.g. pollinated) means
		# this hit is free: damage already applied above, but the bullet
		# keeps its full remaining pierce budget and keeps going, whether
		# or not the enemy died from it.
		if pierce_count > 0 and blocks_pierce:
			return
		
		var keep_going := false
		# Piercing: carry on past an enemy this bullet killed.
		if pierce_count > 0 and enemy_died:
			current_pierce += 1
			keep_going = current_pierce < pierce_count
		# Penetration: carry on past an enemy regardless of whether it died.
		if not keep_going and current_penetration < penetration_count:
			current_penetration += 1
			keep_going = true
		if not keep_going:
			queue_free()

func _spawn_split_shot(from_pos: Vector2, target: Node2D) -> void:
	"""Spore Scatter power-up: a copy of this bullet (same scene, damage,
	speed, piercing, status effect...) that starts here and flies straight
	at `target` (see _start_pollen_bounce())."""
	if scene_file_path == "":
		return
	var copy = load(scene_file_path).instantiate()
	GameShell.game_root().add_child(copy)
	# Set after add_child - bullet scripts reset some stats in _ready().
	for prop in ["damage", "speed", "max_distance", "pierce_count", "penetration_count", "distance_damage_bonus",
			"status_effect_name", "status_effect_chance", "status_effect_data", "face_direction", "modulate"]:
		if prop in copy:
			copy.set(prop, get(prop))
	copy.homing_enabled = false
	copy.pollen_cone_enabled = false   # only the original shot sprays a cone
	copy.enemies_hit_count = 1         # not a "first hit" any more
	copy.start(from_pos, (target.global_position - from_pos).normalized())
	copy._start_pollen_bounce(target)

func _start_pollen_bounce(target: Node2D) -> void:
	"""Send this bullet straight at `target` (pollination bounce). Its range
	starts over so it doesn't fizzle out on the way."""
	_bounce_target = target
	_target = null
	direction = (target.global_position - global_position).normalized()
	distance_traveled = 0.0
	if slow_down == 1:
		speed *= 2   # undo the end-of-range slowdown
		slow_down = 0

func handle_enemy_bullet_collision(area: Area2D):
	"""Handle collision with an enemy bullet - the two cancel each other out.
	The enemy bullet destroys itself independently (see its own
	handle_player_bullet_collision), so this only decides our own fate: with
	no piercing left we're destroyed too, same as a normal 1-for-1 trade.
	With piercing, this consumes a charge from the same pierce budget used
	against enemies and we keep going.

	Gated by bullet_vs_bullet_collision_enabled - while it's false, bullets
	just pass through each other and none of the below runs (except Bullet
	Shield, which works either way)."""
	if enemy_bullet_blocks > 0:
		if is_queued_for_deletion() or area.is_queued_for_deletion():
			return
		area.queue_free()
		_enemy_bullets_blocked += 1
		if _enemy_bullets_blocked >= enemy_bullet_blocks:
			queue_free()
		return

	if not bullet_vs_bullet_collision_enabled:
		return

	if is_queued_for_deletion():
		return

	if pierce_count == 0:
		queue_free()
		return

	current_pierce += 1
	if current_pierce >= pierce_count:
		queue_free()

func _on_body_entered(body: Node2D):
	"""Handle collisions with physics bodies"""
	if body.is_in_group("enemies"):
		handle_enemy_body_collision(body)
	
	# Call custom body collision handler
	custom_body_collision(body)

func handle_enemy_body_collision(body: Node2D):
	"""Handle collision with enemy body"""
	var blocks_pierce := _enemy_blocks_pierce(body)
	
	var is_first_hit := enemies_hit_count == 0
	var hit_position: Vector2 = body.global_position
	
	enemies_hit_count += 1
	
	var enemy_died = false
	if body.has_method("take_damage"):
		enemy_died = body.take_damage(_hit_damage(), {"source": "bullet", "penetrating": penetration_count > 0, "primary": is_primary_shot})
	
	if not enemy_died:
		_maybe_inflict_status_effect(body)
	
	if is_first_hit:
		_release_pollen_cone(hit_position, body)
	
	if blocks_pierce and pierce_count > 0:
		return
	
	if pierce_count == 0 or current_pierce >= pierce_count:
		if not enemy_died and split_on_death:
			split_bullet()
		queue_free()
	else:
		current_pierce += 1

func _maybe_inflict_status_effect(target) -> void:
	"""Roll status_effect_chance and, on success, apply status_effect_name to
	`target` (an enemy Area2D/body). No-op if this bullet doesn't inflict a
	status at all, or if the target doesn't support the status system."""
	if status_effect_name == "" or status_effect_chance <= 0.0:
		return
	# yellow_piercing_pollen power-up: skip the first enemy this bullet
	# ever hits - only enemies hit afterward (i.e. via piercing) qualify.
	if status_effect_skip_first_hit and enemies_hit_count <= 1:
		return
	if not target.has_method("apply_status_effect"):
		return
	if randf() < status_effect_chance:
		var data := status_effect_data.duplicate()
		if status_source != "" and not data.has("source"):
			data["source"] = status_source
		target.apply_status_effect(status_effect_name, data)

func _enemy_blocks_pierce(target) -> bool:
	"""Whether `target`'s current status (if any) means this hit shouldn't
	consume this bullet's pierce budget. See BaseEnemy.blocks_pierce_consumption()."""
	return target.has_method("blocks_pierce_consumption") and target.blocks_pierce_consumption()

func _release_pollen_cone(origin: Vector2, hit_enemy) -> void:
	"""Cross-Pollination power-up (yellow_piercing_pollen in
	player/player_powerups.gd). Called once, right after this bullet hits the
	first enemy it ever hits: sprays a cone of pollen continuing on past that
	enemy (in this bullet's own direction of travel). Every OTHER enemy
	caught inside the cone gets this bullet's status_effect_name (so it always
	matches whatever status the power-up is actually granting) and leaves a
	patch of residue lasting its base time x pollen_cone_residue_mult."""
	if not pollen_cone_enabled or status_effect_name == "":
		return
	var cone_dir: Vector2 = direction
	_spawn_pollen_cone_visual(origin, cone_dir)
	var half_angle_rad: float = deg_to_rad(pollen_cone_angle_degrees) / 2.0
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == hit_enemy or not is_instance_valid(other):
			continue
		if not other.has_method("apply_status_effect"):
			continue
		var offset: Vector2 = other.global_position - origin
		var dist: float = offset.length()
		if dist <= 0.001 or dist > pollen_cone_range:
			continue
		if abs(cone_dir.angle_to(offset.normalized())) > half_angle_rad:
			continue
		other.apply_status_effect(status_effect_name, {"source": status_source} if status_source != "" else {})
		var residue: Node2D = POLLEN_RESIDUE_SCRIPT.new()
		residue.duration = POLLEN_RESIDUE_SCRIPT.DURATION * maxf(pollen_cone_residue_mult, 1.0)
		residue.source_id = status_source
		GameShell.game_root().add_child(residue)
		residue.global_position = other.global_position

func _spawn_pollen_cone_visual(origin: Vector2, cone_dir: Vector2) -> void:
	"""Purely cosmetic - a short-lived fading wedge showing where the pollen
	cone from _release_pollen_cone() just went off. Spawned directly under
	the scene root (same pattern as PollenExplosionVisual) since this bullet
	may be about to free itself."""
	var visual := PollenConeVisual.new()
	visual.global_position = origin
	visual.cone_direction = cone_dir
	visual.cone_range = pollen_cone_range
	visual.cone_angle_degrees = pollen_cone_angle_degrees
	GameShell.game_root().add_child(visual)

func custom_area_collision(area: Area2D):
	"""Override this in child classes for custom area collision behavior"""
	pass

func custom_body_collision(body: Node2D):
	"""Override this in child classes for custom body collision behavior"""
	pass

# ===== HELPER METHODS =====

func set_target(target: Node2D):
	"""Set a target for homing bullets"""
	_target = target

func set_direction(new_direction: Vector2):
	"""Change bullet direction"""
	direction = new_direction.normalized()

func set_speed(new_speed: float):
	"""Change bullet speed"""
	speed = new_speed

func _hit_damage() -> int:
	"""Damage for the hit happening now. Normally just `damage`; with Long
	Shot it grows with distance_traveled (fractions carry over between
	hits via PlayerPowerUps.whole_damage())."""
	if distance_damage_bonus <= 0.0 or damage <= 0:
		return damage
	var amount := float(damage) * (1.0 + distance_damage_bonus * distance_traveled / LONG_SHOT_DISTANCE_UNIT)
	return PlayerPowerUps.whole_damage("long_shot", amount)

func set_damage(new_damage: int):
	"""Change bullet damage"""
	damage = new_damage

func set_max_distance(new_distance: float):
	"""Change max travel distance"""
	max_distance = new_distance

func set_bullet_color(color: Color):
	"""Change bullet color"""
	bullet_color = color
	modulate = color

func set_pierce_count(count: int):
	"""Change pierce count"""
	pierce_count = count

func set_penetration_count(count: int):
	"""Change how many enemies this bullet can pass through (see penetration_count)"""
	penetration_count = count

func set_bounce_count(count: int):
	"""Change bounce count"""
	bounce_count = count

func set_homing(enabled: bool, strength: float = 1.0):
	"""Configure homing behavior"""
	homing_enabled = enabled
	homing_strength = strength

# ===== UTILITY METHODS =====

func get_time_alive() -> float:
	"""Get how long the bullet has been alive"""
	return time_alive

func get_distance_from_spawn() -> float:
	"""Get current distance from spawn point"""
	return position.distance_to(spawn_position)

func is_near_target(threshold: float = 50.0) -> bool:
	"""Check if bullet is near its homing target"""
	if not _target or not is_instance_valid(_target):
		return false
	return global_position.distance_to(_target.global_position) <= threshold

func change_direction_towards(point: Vector2, turn_rate: float = 1.0):
	"""Gradually turn bullet toward a point"""
	var target_dir = (point - global_position).normalized()
	direction = direction.lerp(target_dir, turn_rate).normalized()
