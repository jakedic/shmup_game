extends Bullet
class_name Bubble
const SAFETY_SPHERE_COOLDOWN := 1.5   # Safety Sphere: seconds between stinger modes from bubble bounces
const TestOptions := preload("res://test_options.gd")   # Test menu switches (see test_options.gd)
const HONEY_POWERS := preload("res://player/player_honey_powers.gd")   # orange power-ups (Structural Burst honeycombs)
const SEED_POWERS := preload("res://player/player_seed_powers.gd")   # white power-ups (Germination Blast, Seed Carrier, Bubble Bloom)

# Emitted every time this bubble paddle-bounces off the player, with how many
# times THIS bubble has bounced off them so far (levels/tutorial.gd uses it).
signal bounced_off_player(total_bounces: int)

@export var bubble_scene: PackedScene  # The bubble projectile scene
# Safety net only - the bubble now moves and bounces continuously (see
# _process() below) rather than traveling then stopping, so this is just how
# long it's allowed to keep bouncing before it's forced to pop on its own.
@export var bubble_lifetime: float = 3600.0

const GameOptions := preload("res://game_options.gd")   # BUBBLE_REABSORB: how bubbles give power-ups
const Upgrades := preload("res://upgrades.gd")   # charging and jump-popping are permanent upgrades

# Pop explosion damage = bubble damage x this. Jumping on a bubble hits
# harder than any other pop, so it beats armor a plain jump landing (3
# damage, player/landing_shockwave.gd) can't get through - e.g. the armor-3
# astroids in tutorial wave 5b. Added 2026-11-06; before that every pop was x3.
const POP_DAMAGE_MULT := 3
const JUMP_POP_DAMAGE_MULT := 5
# Pop explosion radius (damage, bullet-clearing and the blue flash). Jumping
# on a bubble ("bubble_jump_pop") uses a blast 10% smaller than other pops.
const POP_EXPLOSION_RADIUS := 80.0

# ---- BOUNCE POP (Test menu: "Pops after 10 bounces", TestOptions.BUBBLE_BOUNCE_POP) ----
# The bubble pops by itself once it has bounced BOUNCE_POP_LIMIT times
# (walls, the bottom if that option is on, enemies, getting knocked by a
# shot or shockwave). Bouncing off the player's ship doesn't use one up -
# it ADDS BOUNCE_POP_PLAYER_REFRESH more, and every shot that hits it adds
# BOUNCE_POP_SHOT_REFRESH - but it can never hold more than its limit
# (_bounce_limit(): BOUNCE_POP_LIMIT + Stats "bubble"/"bounce_pop_bonus",
# which gray Bubble Charger raises by 5).
# With BOUNCE_POP_WARN_AT or fewer
# left it blinks red, faster the closer it is. The pop is a much smaller
# blast than a jump pop - the size of the jump's landing shockwave (Stats
# "player"/"jump_shockwave_radius", so Wide Impact grows it too) - but
# otherwise works like jumping on it: same damage, and every power-up that
# changes a jump pop still applies (Power Pop's damage, Spore Burst's pollen,
# pollination instead of damage). Hits are tagged "bubble_bounce_pop".
const BOUNCE_POP_LIMIT := 10
const BOUNCE_POP_PLAYER_REFRESH := 5
const BOUNCE_POP_SHOT_REFRESH := 1
const BOUNCE_POP_WARN_AT := 3
const BOUNCE_POP_DAMAGE_MULT := 5     # same as JUMP_POP_DAMAGE_MULT
# Tint multiplied onto the bubble art while it blinks (lower G/B = redder).
const BOUNCE_POP_WARN_COLOR := Color(1.0, 0.25, 0.2, 1.0)
const JUMP_POP_RADIUS_MULT := 0.9

@onready var screensize: Vector2 = get_viewport_rect().size

var absorbed_enemy_type: String = "" 

# Every enemy type absorbed into this bubble, in the order absorbed. For a
# normal bubble this is just [absorbed_enemy_type] (or empty). When two
# bubbles fuse into a power bubble (see _try_merge_with_bubble), the two
# lists are concatenated - enemy_types[0] is then "the first enemy in the
# bubble" that PlayerPowerUps uses to pick which power-up pool to grant from.
var enemy_types: Array = []

# Power bubbles are formed when one bubble hits another (see
# _on_area_entered/_try_merge_with_bubble). They glow a different color and,
# instead of transforming the player on touch, grant a random power-up.
var is_power_bubble: bool = false

# Glow color per "first enemy type" for a power bubble. Falls back to
# DEFAULT_POWER_BUBBLE_COLOR for enemy types that aren't listed (or none).
const POWER_BUBBLE_COLORS := {
	"yellow": Color(1.0, 0.92, 0.15, 1.0),
	"red": Color(1.0, 0.25, 0.25, 1.0),
	"hive": Color(1.0, 0.6, 0.15, 1.0),
	"flower": Color(1.0, 1.0, 1.0, 1.0),   # white, to match the white (flower) form and power-ups
	"gray": Color(0.42, 0.44, 0.5, 1.0),   # darker so it's clearly not the white (flower) bubble
}
const DEFAULT_POWER_BUBBLE_COLOR := Color(0.75, 0.3, 1.0, 1.0)
# The white power bubble's glow pulses between these (over-bright, so it
# stands out from a plain bubble).
const WHITE_POWER_GLOW_LOW := Color(1.35, 1.35, 1.35, 1.0)
const WHITE_POWER_GLOW_HIGH := Color(1.9, 1.9, 1.9, 1.0)

var hit_points: int = 3  # Editor-time fallback; player._apply_bubble_stats() sets this from Stats.get_category("bubble") when spawned
var current_hits: int = 0

# Counts up every frame; compared against bubble_lifetime as a safety-net
# pop (see _process()).
var time_elapsed: float = 0.0

# ---- Player paddle-bounce tuning (see _bounce_off_player()) ----
const PLAYER_BOUNCE_MAX_ANGLE_DEG := 65.0
const PLAYER_BOUNCE_VELOCITY_INFLUENCE := 0.6
const PLAYER_BOUNCE_SPEED_MULTIPLIER_CAP := 1.75
# Collision with the player is disabled at spawn and only re-enabled once the
# bubble is at least this far from its spawn point - see custom_start() and
# _process(). Fixes an instant bounce the moment the bubble is launched,
# since it spawns almost right on top of the player's own collision shape.
const PLAYER_COLLISION_ARM_DISTANCE := 32.0

var player_bounces: int = 0  # paddle-bounces off the player so far (see bounced_off_player)
var base_speed: float = 0.0  # speed at spawn; caps how fast a paddle-bounce can make the bubble go
var _player_collision_armed: bool = false

# ---- Bubble-bubble "gravity" tuning (see _apply_bubble_attraction()) ----
const BUBBLE_ATTRACTION_RADIUS := 70.0  # smaller than the original 120 - only kicks in once bubbles are already fairly close
const BUBBLE_ATTRACTION_TURN_RATE := 10.0  # how fast direction snaps toward the nearest bubble in range - strong on purpose, see _apply_bubble_attraction()
const BUBBLE_ATTRACTION_PULL_SPEED := 160.0  # direct extra pull toward the nearest bubble, on top of steering, so the last bit of gap always closes

# ---- Shockwave charge (see on_shockwave_hit()) ----
# When the player's dash-jump landing shockwave (player/landing_shockwave.gd)
# reaches a bubble, it bounces away from the blast and becomes "charged" for
# a blue outline, slightly faster, and it deals SHOCKWAVE_CHARGE_DAMAGE to
# each enemy it passes through (once per pass - area_entered only fires
# again after it leaves and re-enters). Enemy bullets still pass through
# with no effect either way. The charge lasts for SHOCKWAVE_CHARGE_TOUCHES
# paddle-bounces off the player (see _bounce_off_player()) - another
# shockwave hit refreshes it back to the full count.
const SHOCKWAVE_CHARGE_DAMAGE := 1   # no longer used - see Stats "bubble"/"charged_damage"
const SHOCKWAVE_CHARGE_TOUCHES := 3
# Test menu "Shot: powers up" (TestOptions): each bullet that hits the bubble
# adds ONE charge - damage for one enemy hit / bounce off an enemy - stacking
# up to SHOT_CHARGE_MAX. Bouncing off the ship doesn't use them up. The outline shows one ring per stored charge.
const SHOT_CHARGE_MAX := 3   # default only - the real cap is Stats "bubble"/"shot_charge_max" (gray Bubble Charger power-up)
# Each stored shot charge grows the bubble's radius by this fraction of its
# normal size (1 charge = 110%, 2 = 120%, 3 = 130%). Scales the whole node,
# so the sprite, collision shape and outline all grow together.
const SHOT_CHARGE_SIZE_STEP := 0.10
const SHOT_CHARGE_GROW_TIME := 0.12
var _uncharged_scale := Vector2.ZERO   # captured the first time a charge resizes the bubble
var _charge_size_tween: Tween
# Test menu "Jump: bubble sends shockwave": after a short delay the bubble
# sends out this many landing-style rings, one after another.
const BUBBLE_SHOCKWAVE_COUNT := 3
const BUBBLE_SHOCKWAVE_FIRST_DELAY := 0.15   # seconds before the first ring
const BUBBLE_SHOCKWAVE_GAP := 0.3            # seconds between rings
const SHOCKWAVE_CHARGE_SPEED_MULT := 1.12
const SHOCKWAVE_OUTLINE_COLOR := Color(0.3, 0.7, 1.0, 1.0)
var is_shockwave_charged: bool = false
var _charge_touches_left: int = 0  # player touches left before the charge ends
# Pollinated Orb power-up: dropping a residue trail (set once the bubble is
# fully charged, cleared when its charges run out - see _update_pollen_wake()).
var _pollen_wake_active: bool = false
var _pollen_wake_last := Vector2.INF
const POLLEN_WAKE_SPACING := 12.0   # px between trail patches
const POLLEN_WAKE_RADIUS := 12.0    # each patch's radius
const POLLEN_WAKE_BASE_DURATION := 2.5
# time_elapsed when the charge was applied. A paddle touch within
# SHOCKWAVE_TOUCH_GRACE of that doesn't clear it - covers landing right next
# to the bubble, where the ship's touch and the shockwave arrive together.
var _charged_at: float = -1.0
# Damage "source" the charge's hits are tagged with: "bubble_charged" when a
# jump charged it, "bubble_shot_charged" when a shot did (TestOptions).
var _charge_source: String = "bubble_charged"
var _shot_charged: bool = false   # current charge came from bullets (stacks, one bounce each)
const SHOCKWAVE_TOUCH_GRACE := 0.25

# Solo bubbles show the enemy type they carry as a small tinted circle
# inside the bubble (see _apply_solo_tint()), instead of tinting the whole
# bubble. Subtle on purpose.
const TYPE_CORE_RADIUS := 5.0
const TYPE_CORE_FILL_ALPHA := 0.35
const TYPE_CORE_RING_ALPHA := 0.7

const COLOR_LOCK_SHADER := "shader_type canvas_item;\nuniform vec4 lock_color : source_color;\nvoid fragment() {\n\tCOLOR = vec4(lock_color.rgb, COLOR.a * lock_color.a);\n}\n"

static func _make_color_lock_material(c: Color) -> ShaderMaterial:
	"""Material that paints a node's drawing in exactly color c (keeping
	its alpha), ignoring the bubble's own modulate - so a white hit flash
	or tint never recolors the outline / type circle."""
	var shader := Shader.new()
	shader.code = COLOR_LOCK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lock_color", c)
	return mat

class TypeCore extends Node2D:
	## Small circle inside a solo bubble showing the enemy type it carries.
	var color: Color = Color(1.0, 0.92, 0.15, 1.0)
	var radius: float = 5.0
	var fill_alpha: float = 0.35
	var ring_alpha: float = 0.7

	func _ready() -> void:
		material = Bubble._make_color_lock_material(color)

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, fill_alpha))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(1, 1, 1, ring_alpha), 1.0)

class ChargeOutline extends Node2D:
	## Pulsing blue ring drawn around a charged bubble. Uses a tiny shader
	## that replaces the color outright, so the bubble's own tint (yellow
	## solo bubble, power-bubble glow, white hit flash) doesn't recolor it.
	var color: Color = Color(0.3, 0.7, 1.0, 1.0)
	var radius: float = 12.5
	var rings: int = 1          # stacked shot charges show one ring each
	const RING_GAP := 3.0
	var _t: float = 0.0

	func _ready() -> void:
		material = Bubble._make_color_lock_material(color)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		# Gentle pulse so it reads as "energized" rather than a static border.
		var a: float = 0.65 + 0.35 * sin(_t * 10.0)
		for i in maxi(rings, 1):
			# Outer rings fade a bit, but never fully - up to 6 charges with
			# the Bubble Charger power-up.
			draw_arc(Vector2.ZERO, radius + i * RING_GAP, 0.0, TAU, 32, Color(1, 1, 1, a * maxf(1.0 - i * 0.15, 0.3)), 2.0 if i == 0 else 1.5)

class ShockwaveBurst extends Node2D:
	## Sends out BUBBLE_SHOCKWAVE_COUNT landing-style rings from a bubble, one
	## after another (Test menu "Jump: bubble sends shockwave"). Its own node
	## so the rings keep coming even if the bubble pops - they come from
	## wherever the bubble was last.
	var bubble_ref: WeakRef
	var _t: float = 0.0
	var _sent: int = 0

	func _process(delta: float) -> void:
		var b = bubble_ref.get_ref() if bubble_ref else null
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			global_position = b.global_position
		_t += delta
		var next_at: float = Bubble.BUBBLE_SHOCKWAVE_FIRST_DELAY + _sent * Bubble.BUBBLE_SHOCKWAVE_GAP
		if _t >= next_at:
			var wave := LandingShockwave.new()
			wave.from_bubble = true
			wave.damage_source = "bubble_shockwave"
			get_parent().add_child(wave)
			wave.global_position = global_position
			_sent += 1
			if _sent >= Bubble.BUBBLE_SHOCKWAVE_COUNT:
				queue_free()

var _bounces_left := BOUNCE_POP_LIMIT
var _pop_warning: Node = null


func _ready():
	# Connect to area entered signal
	area_entered.connect(_on_area_entered)
	add_to_group("bubble")
	_bounces_left = _bounce_limit()   # 10, or 15 with Bubble Charger
	
func set_enemy_type(enemy_type: String):
	absorbed_enemy_type = enemy_type
	enemy_types = [enemy_type] if enemy_type != "" else []
	_apply_solo_tint()

func _apply_solo_tint() -> void:
	"""Mark a solo (non-fused) bubble with a small circle inside it in the
	color of the transformation it's carrying (e.g. yellow after ejecting a
	yellow transformation), so it's visually distinct from a plain bubble
	and from a fused power bubble.
	Reuses the same per-type palette as a power bubble's glow
	(POWER_BUBBLE_COLORS) so the color language stays consistent."""
	if is_power_bubble:
		return  # power bubbles get their own glow treatment - see apply_power_bubble_visuals()
	_remove_type_core()
	if absorbed_enemy_type == "":
		return
	# A small circle inside the bubble rather than tinting the whole thing.
	# It's its own child node, so the shockwave charge outline (another
	# child) and hit flashes leave it alone - it stays for the bubble's life.
	var core := TypeCore.new()
	core.name = "TypeCore"
	core.color = POWER_BUBBLE_COLORS.get(absorbed_enemy_type, DEFAULT_POWER_BUBBLE_COLOR)
	core.radius = TYPE_CORE_RADIUS
	core.fill_alpha = TYPE_CORE_FILL_ALPHA
	core.ring_alpha = TYPE_CORE_RING_ALPHA
	add_child(core)

func _remove_type_core() -> void:
	var existing := get_node_or_null("TypeCore")
	if existing:
		# Detach first so a replacement added this same frame keeps the name.
		remove_child(existing)
		existing.queue_free()

func custom_start():
	"""Initialize bubble behavior"""
	time_elapsed = 0.0
	# Test menu's bubble Speed slider (5 = normal, 0 = still, 10 = double).
	speed *= TestOptions.bubble_speed_scale()
	base_speed = speed
	_player_collision_armed = false

	# Disable collision with the player until the bubble is
	# PLAYER_COLLISION_ARM_DISTANCE away from its spawn point (see
	# _process()). Replaces the old fixed 0.1s timer, which could still
	# leave collision enabled while the bubble was overlapping the player
	# (e.g. player standing still), causing an instant bounce right at spawn.
	set_collision_mask_value(1, false)  # Disable player collision mask

func _process(delta: float):
	"""Continuously move and bounce off the stage's walls, brick-breaker
	style, instead of Bullet's normal travel-then-stop model. This fully
	replaces Bullet._process() (Bubble never calls super/custom_process for
	movement) - homing, bounce_count, and max_distance from the base Bullet
	class don't apply to bubbles at all.

	Bounces off the left, right, and top edges of the screen forever. The
	bottom edge is different: falling out the bottom counts as a miss (the
	bubble never hit the player) and it just disappears, no pop effect -
	same spirit as a normal bullet leaving the screen. (Unless the Test
	menu's "Bounces off the bottom" is on - then it bounces there too.) bubble_lifetime is
	still a safety-net pop in case a bubble somehow keeps bouncing forever
	without ever resolving either way."""
	if _is_fusing:
		return  # driven by _play_fusion_sequence() instead
	time_elapsed += delta
	if time_elapsed >= bubble_lifetime:
		pop_bubble()
		queue_free()
		return

	if not is_power_bubble and not GameOptions.is_on(GameOptions.BUBBLE_REABSORB):
		_apply_bubble_attraction(delta)

	position += direction * speed * delta
	_bounce_off_walls()
	_update_pollen_wake()
	_update_seed_carrier()

	if not _player_collision_armed and global_position.distance_to(spawn_position) >= PLAYER_COLLISION_ARM_DISTANCE:
		_player_collision_armed = true
		set_collision_mask_value(1, true)  # Re-enable player collision

	if position.y > screensize.y + 16:
		# Missed - fell off the bottom without ever touching the player.
		queue_free()

func _update_seed_carrier() -> void:
	"""Seed Carrier (white): while charged, the bubble seeds enemies within
	its own radius x Stats "seed"/"carrier_radius_mult" (1 = only enemies it
	touches; 1.3 / 1.6 reach past its edge)."""
	if not is_shockwave_charged:
		return
	var mult: float = float(Stats.get_stat("seed", "carrier_radius_mult"))
	if mult <= 0.0:
		return
	var radius := _bubble_radius() * mult
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("apply_status_effect"):
			continue
		if "is_alive" in enemy and not enemy.is_alive:
			continue
		if enemy.has_status_effect(StatusEffects.SEEDED):
			continue
		if _blast_reaches(enemy, radius):
			enemy.apply_status_effect(StatusEffects.SEEDED, {"source": "white_seed_carrier"})

func _bubble_radius() -> float:
	"""The bubble's own radius on screen, from its collision circle."""
	for c in get_children():
		if c is CollisionShape2D and c.shape is CircleShape2D:
			return (c.shape as CircleShape2D).radius * absf(c.global_scale.x)
	return 8.0

func _bounce_off_walls() -> void:
	"""Reflect direction off the left/right/top screen edges (and the bottom
	with the Test menu's "Bounces off the bottom" on - see _process()). In a boss arena (levels/
	boss_arena.gd) the side walls' inner edges count as the edges instead."""
	var min_x := 0.0
	var max_x: float = screensize.x
	var arena = get_tree().get_first_node_in_group("arena_bounds")
	if arena and arena.has_method("get_inner_x_limits"):
		var limits: Vector2 = arena.get_inner_x_limits()
		min_x = limits.x
		max_x = limits.y
	if position.x <= min_x:
		position.x = min_x
		direction.x = abs(direction.x)
		_register_bounce()
	elif position.x >= max_x:
		position.x = max_x
		direction.x = -abs(direction.x)
		_register_bounce()

	if position.y <= 0:
		position.y = 0
		direction.y = abs(direction.y)
		_register_bounce()
	elif position.y >= screensize.y and _bounces_off_bottom():
		position.y = screensize.y
		direction.y = -abs(direction.y)
		if TestOptions.is_on(TestOptions.BUBBLE_BOTTOM_COSTS_CHARGES):
			_lose_charges(BOTTOM_BOUNCE_CHARGE_COST)
		_register_bounce()

# ---- Test menu: "Bottom bounce costs 2 charges" (TestOptions.BUBBLE_BOTTOM_COSTS_CHARGES) ----
# With it on, a charged bubble bounces off the bottom of the screen but loses
# BOTTOM_BOUNCE_CHARGE_COST of its charges (only 1 left -> loses that one).
# An uncharged bubble doesn't bounce - it falls out the bottom and is gone.
# This replaces "Bounces off the bottom" while it's on.
const BOTTOM_BOUNCE_CHARGE_COST := 2

func _bounces_off_bottom() -> bool:
	if TestOptions.is_on(TestOptions.BUBBLE_BOTTOM_COSTS_CHARGES):
		return is_shockwave_charged and _charge_touches_left > 0
	return TestOptions.is_on(TestOptions.BUBBLE_BOTTOM_BOUNCE)

func _lose_charges(count: int) -> void:
	"""Use up `count` stored charges at once (clearing the charge if that
	takes it to zero)."""
	_charge_touches_left -= count
	if _charge_touches_left <= 0:
		_clear_shockwave_charge()
	else:
		_refresh_charge_outline()

func _apply_bubble_attraction(delta: float) -> void:
	"""Once two plain bubbles get close enough (BUBBLE_ATTRACTION_RADIUS),
	pull this one toward the single nearest other bubble in range, so they
	actually collide and fuse instead of swinging past each other.

	First version of this steered direction toward the SUMMED pull of every
	bubble in range with a fairly gentle turn rate. That's a classic mutual-
	pursuit setup: two bubbles continuously re-aiming at each other's current
	position, at a turn rate that's weak relative to how fast they're
	closing, tends to spiral/orbit around a shared point rather than actually
	converge - which is exactly the "revolve around and miss" behavior that
	got reported. Fix: target only the single closest bubble (no more
	competing pulls from multiple directions to wobble around), turn toward
	it much more aggressively the closer it gets, and add a direct positional
	pull on top so the very last bit of gap always closes.

	Only between two plain bubbles - power bubbles never fuse with anything
	(_try_merge_with_bubble bails if either side already is one), so pulling
	one toward/away from something would have no payoff. Callers should only
	invoke this for a non-power bubble to begin with; it also skips any power
	bubble it finds while scanning for a target."""
	var closest: Bubble = null
	var closest_dist := BUBBLE_ATTRACTION_RADIUS
	for other in get_tree().get_nodes_in_group("bubble"):
		if other == self or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if other.is_power_bubble or other._is_fusing:
			continue
		var dist := global_position.distance_to(other.global_position)
		if dist < closest_dist:
			closest = other
			closest_dist = dist

	if closest == null:
		return

	# Closer bubbles pull harder - 0 at the radius edge, 1.0 on top of each other.
	var closeness := 1.0 - (closest_dist / BUBBLE_ATTRACTION_RADIUS)
	var pull_direction: Vector2 = (closest.global_position - global_position).normalized()

	# Snap the heading toward the other bubble - strong, and gets stronger
	# the closer they are, so it overrides the bubble's own momentum instead
	# of just gently curving it (the weak curve is what let them swing past
	# each other before). clamp() returns Variant even with float arguments
	# (same note as offset_x in _bounce_off_player) - explicit type here
	# rather than :=.
	var turn_factor: float = clamp(BUBBLE_ATTRACTION_TURN_RATE * (0.5 + closeness) * delta, 0.0, 1.0)
	direction = direction.lerp(pull_direction, turn_factor).normalized()

	# Extra direct pull on top of normal movement, so the last stretch of gap
	# always closes even if steering alone hasn't fully lined them up yet.
	position += pull_direction * BUBBLE_ATTRACTION_PULL_SPEED * closeness * delta

func _get_player_half_extents(player: Node2D) -> Vector2:
	"""Best-effort half-width/half-height of the player's collision shape, so
	_bounce_off_player() can tell where along the ship the bubble hit. Falls
	back to a small nonzero size if the shape can't be read, so the offset
	math below never divides by zero."""
	var collision_shape := player.get_node_or_null("CollisionShape2D")
	if collision_shape and collision_shape.shape is RectangleShape2D:
		return collision_shape.shape.size / 2.0
	return Vector2(16, 16)

func _bounce_off_player(player: Node2D) -> void:
	"""Deflect the bubble off the player like a brick-breaker paddle, instead
	of transforming/consuming it. Where along the player's width the bubble
	hit steers the bounce angle (capped at PLAYER_BOUNCE_MAX_ANGLE_DEG off
	straight up); the player's own velocity blends in a bit more steering
	(same idea as get_bubble_launch_direction() in player_absorption.gd); and
	the resulting speed can pick up slightly but never exceeds
	PLAYER_BOUNCE_SPEED_MULTIPLIER_CAP times the bubble's original speed.

	Also uses up one of a shockwave charge's SHOCKWAVE_CHARGE_TOUCHES,
	ending the charge on the last one - unless the charge was applied a
	moment ago (the touch and the landing shockwave arrived together), in
	which case the touch doesn't count."""
	_refresh_bounces_from_player()
	# (Shot charges aren't used up by the ship - only by enemies, see
	# _use_shot_charge().)
	if is_shockwave_charged and not _shot_charged and time_elapsed - _charged_at > SHOCKWAVE_TOUCH_GRACE:
		_charge_touches_left -= 1
		if _charge_touches_left <= 0:
			_clear_shockwave_charge()
		else:
			_refresh_charge_outline()

	var half_extents := _get_player_half_extents(player)
	# clamp() returns Variant in GDScript even with all-float arguments, so
	# offset_x needs an explicit type here rather than := - otherwise it
	# infers as Variant and trips "type inferred from Variant" as an error.
	var offset_x: float = clamp((global_position.x - player.global_position.x) / half_extents.x, -1.0, 1.0)
	var max_angle := deg_to_rad(PLAYER_BOUNCE_MAX_ANGLE_DEG)

	var bounce_direction := Vector2.UP.rotated(max_angle * offset_x)

	if "current_velocity" in player and player.current_velocity.length() > 0.01:
		bounce_direction = (bounce_direction + player.current_velocity.normalized() * PLAYER_BOUNCE_VELOCITY_INFLUENCE).normalized()
		# Re-clamp: velocity steering alone could otherwise push the angle
		# past the same cap the hit-offset is limited to.
		var angle_from_up := Vector2.UP.angle_to(bounce_direction)
		bounce_direction = Vector2.UP.rotated(clamp(angle_from_up, -max_angle, max_angle))

	direction = bounce_direction

	var speed_boost := 1.0
	if "current_velocity" in player:
		speed_boost += clamp(player.current_velocity.length() / 400.0, 0.0, 1.0) * 0.3
	speed = min(speed * speed_boost, base_speed * PLAYER_BOUNCE_SPEED_MULTIPLIER_CAP)

	# Nudge the bubble just past the player's edge along the new direction so
	# it doesn't immediately re-trigger the same touch next frame.
	global_position += bounce_direction * 4.0

	flash_white()

	# Multiplier points for keeping the bubble in play (POINTS_PER_BUBBLE_BOUNCE),
	# plus a little score with a few sparkles flying from here to the score
	# counter, like an enemy kill (BaseLevel.on_bubble_bounce_score()).
	GameShell.multiplier_on_bubble_bounce()
	GameShell.bubble_bounce_score(get_global_transform_with_canvas().origin)

	player_bounces += 1
	bounced_off_player.emit(player_bounces)

	# Bubble Guard power-up: invulnerable for a bit after each paddle-bounce.
	# Safety Sphere (stinger mode) - at most once every SAFETY_SPHERE_COOLDOWN.
	if player is Player and float(Stats.get_stat("player", "bubble_bounce_invincibility")) > 0.0:
		var now_s := Time.get_ticks_msec() / 1000.0
		if now_s - float(player.get_meta("safety_sphere_last", -99.0)) >= SAFETY_SPHERE_COOLDOWN:
			player.set_meta("safety_sphere_last", now_s)
			PlayerHealth.grant_intangible(player, float(Stats.get_stat("player", "bubble_bounce_invincibility")), "yellow_bubble_guard")

	# Bubble Bloom (white): laser flowers where the bubble bounced off you.
	SEED_POWERS.on_bubble_bounce(global_position)

	# "Bounce a bubble off of yourself" missions (levels/missions.gd).
	var level = GameShell.current_scene()
	if level and level.has_method("mission_progress"):
		level.mission_progress("bubble_bounces")

func _on_shot(bullet: Area2D) -> void:
	"""A player bullet hit this bubble. What happens is set by the Test
	menu (TestOptions) - any mix of:
	  explodes (normal) - pops in a big explosion (pop_bubble())
	  powers up         - each bullet adds one charge (damage for one enemy
						  hit / bounce), stacking up to SHOT_CHARGE_MAX
	  bounces           - gets knocked away from the bullet
	  passes through    - the bullet isn't used up: it does any of the above
	                      and keeps going to hit whatever is behind
	With none of the first three on, shots just pass through the bubble.
	Powering up needs the Bubble Battery & Burst permanent upgrade.
	With the Test menu's "Pops after 10 bounces" on, every shot also gives
	it BOUNCE_POP_SHOT_REFRESH more bounces (before any knock-back bounce)."""
	_add_bounces(BOUNCE_POP_SHOT_REFRESH)
	var explodes := TestOptions.is_on(TestOptions.BUBBLE_SHOT_EXPLODES)
	var charges := TestOptions.is_on(TestOptions.BUBBLE_SHOT_CHARGES) and Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS)
	var bounces := TestOptions.is_on(TestOptions.BUBBLE_SHOT_BOUNCES)
	if not (explodes or charges or bounces):
		return
	if not TestOptions.is_on(TestOptions.BUBBLE_SHOT_PASSES):
		bullet.queue_free()
	if explodes:
		# Multiplier points for shooting it (POINTS_PER_BUBBLE_SHOT_POP) -
		# the explosion's damage earns its own damage points on top.
		GameShell.multiplier_on_bubble_shot_pop()
		pop_bubble()
		queue_free()
		return
	if bounces:
		_bounce_off_bullet(bullet)
		GameShell.multiplier_on_bubble_bounce()
	if charges:
		_become_shockwave_charged("bubble_shot_charged")
	flash_white()

func _bounce_off_bullet(bullet: Node2D) -> void:
	"""Knocked straight away from where the bullet hit (bullets come up from
	below, so this mostly sends it back up), like a ball hit by a ball."""
	var away: Vector2 = global_position - bullet.global_position
	if away.length() < 0.01:
		away = Vector2.UP
	direction = away.normalized()
	global_position += direction * 2.0

func _bounce_away_from(point: Vector2) -> void:
	"""Reflect off something at `point` like off a wall: if heading into it,
	bounce; if already heading away, keep going."""
	var normal: Vector2 = global_position - point
	if normal.length() < 0.01:
		normal = -direction if direction.length() > 0.01 else Vector2.UP
	normal = normal.normalized()
	if direction.dot(normal) < 0.0:
		direction = direction.bounce(normal).normalized()
	global_position += normal * 2.0
	_register_bounce()   # BOUNCE POP - may pop the bubble

func bounce_off_point(point: Vector2) -> void:
	"""Bounce off something solid at `point` (e.g. a tutorial TargetBubble -
	bullets/target_bubble.gd - popping when this bubble hits it)."""
	_bounce_away_from(point)
	flash_white()

# Seconds (of time_elapsed) during which this bubble ignores the player's
# landing shockwave. Set by PlayerAbsorption.launch_bubble() when the bubble
# is fired mid-jump - most often a transformation running out while you're
# in the air - so the landing of THAT jump doesn't pop it right next to the
# ship before it gets away (it looked like no bubble was fired at all).
var ignore_landing_for: float = 0.0

func on_shockwave_hit(center: Vector2) -> void:
	"""Called by LandingShockwave when the player's jump-landing ring reaches
	this bubble ("jumping on it"). What happens is set by the Test menu
	(TestOptions) - any mix of:
	  shockwave         - the bubble sends out its own landing-style ring
	  regain power      - pops, and the player gets the bubble's
						  transformation back (a power bubble gives its
						  power-up instead). Only if the player is in their
						  normal form and the bubble is carrying something.
	  pops + explodes   - pops in a big explosion (like shooting it)
	  powers up (normal)- bounces off the ring and becomes charged
	If it doesn't pop, it always bounces off the ring. Popping and
	powering up need the Bubble Battery & Burst permanent upgrade."""
	if ignore_landing_for > 0.0 and time_elapsed < ignore_landing_for:
		ignore_landing_for = 0.0   # only the landing of the jump it was fired in
		return
	if TestOptions.is_on(TestOptions.BUBBLE_JUMP_SHOCKWAVE):
		_send_shockwave()

	var regained := false
	if TestOptions.is_on(TestOptions.BUBBLE_JUMP_REGAINS):
		regained = _give_power_to_player()
	if TestOptions.is_on(TestOptions.BUBBLE_JUMP_EXPLODES) and Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS):
		pop_bubble("bubble_jump_pop")
		queue_free()
		return
	if regained:
		_play_pop_animation()   # just the pop - no explosion
		queue_free()
		return

	_bounce_away_from(center)
	flash_white()
	if TestOptions.is_on(TestOptions.BUBBLE_JUMP_CHARGES) and Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS):
		_become_shockwave_charged("bubble_charged")

func _send_shockwave() -> void:
	"""BUBBLE_SHOCKWAVE_COUNT of the player's landing rings (player/
	landing_shockwave.gd) coming out of the bubble one after another, after
	a short delay - see ShockwaveBurst. The rings don't touch bubbles
	themselves, so two bubbles can't set each other off forever."""
	var parent := get_parent()
	if parent == null:
		return
	var burst := ShockwaveBurst.new()
	burst.bubble_ref = weakref(self)
	parent.add_child(burst)
	burst.global_position = global_position

func _give_power_to_player() -> bool:
	"""Hand this bubble's power back to the player: a solo bubble's
	transformation, or a power bubble's power-up. Returns false (and does
	nothing) if there's nothing to give or the player is already
	transformed."""
	var player = get_tree().get_first_node_in_group("player")
	if not (player is Player) or not player.is_alive:
		return false
	if is_power_bubble:
		apply_powerup_to_player(player)
		return true
	if absorbed_enemy_type == "" or player.current_form != 'default':
		return false
	PlayerAbsorption.absorb_complete(player, absorbed_enemy_type)
	return true

func _become_shockwave_charged(source: String = "bubble_charged") -> void:
	_charge_source = source
	var was_charged := is_shockwave_charged
	if source == "bubble_shot_charged":
		# Each bullet adds one charge = one enemy hit, up to SHOT_CHARGE_MAX
		# (see _use_shot_charge()). The ship doesn't use them up.
		var charge_cap: int = int(Stats.get_stat("bubble", "shot_charge_max"))
		_charge_touches_left = mini(_charge_touches_left + 1, charge_cap) if was_charged else 1
		_shot_charged = true
	else:
		# Jump charge. Re-hit while already charged: refresh the grace timer
		# and the touch count back to the full SHOCKWAVE_CHARGE_TOUCHES.
		_charged_at = time_elapsed
		_charge_touches_left = maxi(_charge_touches_left, SHOCKWAVE_CHARGE_TOUCHES)
		_shot_charged = false
	# Pollinated Orb: start trailing once full (shot charges at the cap, or a
	# jump charge, which always fills the bubble). Runs until
	# _clear_shockwave_charge().
	if not _shot_charged or _charge_touches_left >= int(Stats.get_stat("bubble", "shot_charge_max")):
		_pollen_wake_active = true
	if was_charged:
		_refresh_charge_outline()
		return
	is_shockwave_charged = true
	speed *= SHOCKWAVE_CHARGE_SPEED_MULT
	# Raise the paddle-bounce speed cap by the same amount so the first
	# bounce off the player doesn't immediately clamp the boost back off.
	base_speed *= SHOCKWAVE_CHARGE_SPEED_MULT
	var outline := ChargeOutline.new()
	outline.name = "ChargeOutline"
	outline.color = SHOCKWAVE_OUTLINE_COLOR
	add_child(outline)
	_refresh_charge_outline()

func _use_shot_charge() -> void:
	"""A shot-charged bubble hit (and bounced off, with "Bounces off
	enemies") an enemy: that uses up one of its stacked charges."""
	_charge_touches_left -= 1
	if _charge_touches_left <= 0:
		_clear_shockwave_charge()
	else:
		_refresh_charge_outline()

func _refresh_charge_outline() -> void:
	"""One ring per stored shot charge; a jump charge is a single ring."""
	var outline := get_node_or_null("ChargeOutline")
	if outline:
		outline.rings = _charge_touches_left if _shot_charged else 1
	_apply_charge_size()

func _apply_charge_size() -> void:
	"""Grow the bubble SHOT_CHARGE_SIZE_STEP per stored shot charge (jump
	charges don't change its size). Back to normal once the charge is gone."""
	if _is_fusing:
		return
	if _uncharged_scale == Vector2.ZERO:
		_uncharged_scale = scale
	var charges := _charge_touches_left if (is_shockwave_charged and _shot_charged) else 0
	var target := _uncharged_scale * (1.0 + SHOT_CHARGE_SIZE_STEP * charges)
	if _charge_size_tween and _charge_size_tween.is_valid():
		_charge_size_tween.kill()
	_charge_size_tween = create_tween()
	_charge_size_tween.tween_property(self, "scale", target, SHOT_CHARGE_GROW_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _clear_shockwave_charge() -> void:
	"""Back to a normal bubble: no outline, no enemy damage, speed boost
	removed."""
	if not is_shockwave_charged:
		return
	is_shockwave_charged = false
	_charge_touches_left = 0
	_shot_charged = false
	_pollen_wake_active = false
	_pollen_wake_last = Vector2.INF
	speed /= SHOCKWAVE_CHARGE_SPEED_MULT
	base_speed /= SHOCKWAVE_CHARGE_SPEED_MULT
	var outline := get_node_or_null("ChargeOutline")
	if outline:
		remove_child(outline)
		outline.queue_free()
	_apply_charge_size()

const OneShotAnim := preload("res://effects/one_shot_anim.gd")
const POP_FRAMES := preload("res://player/anim/bubble_pop_frames.tres")
## Bubble diameter (texture px) in the first frame of the pop sheet, and the
## diameter of the bubble art inside Bubble_asset.png's region.
const POP_SHEET_BUBBLE_DIAMETER := 105.5
const BUBBLE_ART_DIAMETER := 415.0

func pop_bubble(damage_source: String = "bubble_pop"):
	"""Pop with a big explosion that damages every enemy nearby.
	damage_source tags those hits (see BaseEnemy.death_context) - "bubble_pop"
	when shot, "bubble_jump_pop" when jumped on."""
	_play_pop_animation()
	# Optional: Add pop particles
	if has_node("PopParticles"):
		$PopParticles.emitting = true
	
	# Optional: Add pop sound
	# if has_node("PopSound"):
	#     $PopSound.play()
	
	# Optional: Add a small area damage effect when bubble pops
	create_pop_damage(damage_source)

func create_pop_damage(damage_source: String = "bubble_pop"):
	"""Create explosion damage (or, with the yellow_bubble_pollen_pop
	power-up active, guaranteed pollination instead of damage) using a
	simple timer approach"""
	
	# Get all enemies in range manually
	var explosion_radius := _pop_radius(damage_source)
	var enemies_in_range = []
	
	# Search for enemies in the scene
	var all_nodes = get_tree().get_nodes_in_group("enemies")
	
	for enemy in all_nodes:
		if is_instance_valid(enemy) and _blast_reaches(enemy, explosion_radius):
			enemies_in_range.append(enemy)
	
	# The pop also wipes out every enemy bullet inside the blast (including
	# the hive's walls, which normal shots can't destroy).
	_clear_enemy_bullets(explosion_radius)

	# Structural Burst (orange): jumping on a bubble gives a honeycomb.
	if damage_source == "bubble_jump_pop":
		var comb_player = get_tree().get_first_node_in_group("player")
		if comb_player is Node2D:
			HONEY_POWERS.grant_comb(comb_player, float(Stats.get_stat("honey", "burst_comb_mult")), "hive_structural_burst")

	# Germination Blast (white): jumping on a bubble seeds every enemy within
	# the pop radius x the power-up's multiplier BEFORE the blast lands, so
	# the blast's own damage already counts toward their bloom.
	if damage_source == "bubble_jump_pop":
		var germ: float = float(Stats.get_stat("seed", "germination_radius_mult"))
		if germ > 0.0:
			for enemy in get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(enemy) and enemy.has_method("apply_status_effect") \
						and _blast_reaches(enemy, explosion_radius * germ) \
						and not enemy.has_status_effect(StatusEffects.SEEDED):
					enemy.apply_status_effect(StatusEffects.SEEDED, {"source": "white_germination_blast"})

	# Spore Burst power-up: jumping on a bubble leaves pollen residue over the
	# whole blast area (Stats "pollen"/"jump_pop_residue_mult" = how long it
	# lasts vs. the normal 2.5s; 0 = not owned).
	if _is_jump_style_pop(damage_source):
		var residue_mult: float = float(Stats.get_stat("pollen", "jump_pop_residue_mult"))
		if residue_mult > 0.0:
			var patch: Node2D = POLLEN_RESIDUE_SCRIPT.new()
			patch.radius = explosion_radius
			patch.duration = patch.DURATION * residue_mult
			patch.source_id = "yellow_pollen_pop"   # for power alterations
			GameShell.game_root().add_child(patch)
			patch.global_position = global_position
		
	# yellow_bubble_pollen_pop power-up: the pop explosion no longer deals
	# damage at all - it guarantees the "pollinated" status effect on every
	# enemy it hits instead (see status_effects/pollinated_status.gd for
	# what pollination actually does).
	if Stats.get_stat("bubble", "pop_applies_pollination"):
		for enemy in enemies_in_range:
			if enemy.has_method("apply_status_effect"):
				enemy.apply_status_effect(StatusEffects.POLLINATED, {})
		create_visual_explosion(explosion_radius)
		return
	
	# Damage all enemies in range
	var damage_amount = damage * POP_DAMAGE_MULT
	if damage_source == "bubble_jump_pop":
		damage_amount = damage * JUMP_POP_DAMAGE_MULT
	elif damage_source == "bubble_bounce_pop":
		damage_amount = damage * BOUNCE_POP_DAMAGE_MULT
	if _is_jump_style_pop(damage_source):
		# Gray Power Pop power-up (Stats "bubble"/"jump_pop_damage_mult").
		# Fractional results are averaged over pops - see
		# PlayerPowerUps.whole_damage().
		damage_amount = PlayerPowerUps.whole_damage(damage_source,
			float(damage_amount) * float(Stats.get_stat("bubble", "jump_pop_damage_mult")))
	for enemy in enemies_in_range:
		if enemy.has_method("take_damage"):
			enemy.take_damage(damage_amount, {"source": damage_source})
		elif enemy.has_method("explode"):
			enemy.explode()
	
	# Create a visual explosion effect (optional)
	create_visual_explosion(explosion_radius)
	

# --- Blast reach: enemy EDGE, not enemy center ---
# An enemy is caught when any part of its hitbox (its collision shapes) is
# within the blast radius - so a big astroid poking into the blast gets hit
# even if its middle is outside. Done with plain geometry rather than a
# physics query because pops often happen inside collision callbacks, where
# the physics space is locked.

func _blast_reaches(enemy: Node, radius: float) -> bool:
	if not (enemy is Node2D):
		return false
	var center: Vector2 = global_position
	# Center inside the blast always counts (same as before).
	if center.distance_to(enemy.global_position) <= radius:
		return true
	var shapes := _enemy_hitbox_nodes(enemy)
	for shape_node in shapes:
		var closest = _closest_point_on_hitbox(shape_node, center)
		if closest != null and center.distance_to(closest) <= radius:
			return true
	return false


func _enemy_hitbox_nodes(enemy: Node) -> Array:
	"""The enemy's own CollisionShape2D / CollisionPolygon2D nodes. Looks at
	direct children first; if there are none, searches deeper - but never
	into child nodes that are enemies themselves (boss parts are hit on
	their own)."""
	var out: Array = []
	for c in enemy.get_children():
		if c is CollisionShape2D or c is CollisionPolygon2D:
			out.append(c)
	if out.is_empty():
		_collect_hitbox_nodes(enemy, out)
	return out


func _collect_hitbox_nodes(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c.is_in_group("enemies"):
			continue
		if c is CollisionShape2D or c is CollisionPolygon2D:
			out.append(c)
		_collect_hitbox_nodes(c, out)


func _closest_point_on_hitbox(shape_node: Node2D, point: Vector2):
	"""Closest point (global coords) of the shape to `point`, or `point`
	itself if it's inside. null if the shape type isn't handled."""
	var xf: Transform2D = shape_node.global_transform
	var p: Vector2 = xf.affine_inverse() * point   # into the shape's own space
	var local = null
	if shape_node is CollisionPolygon2D:
		local = _closest_on_polygon(shape_node.polygon, p)
	else:
		var shape: Shape2D = shape_node.shape
		if shape is CircleShape2D:
			var r: float = shape.radius
			local = p if p.length() <= r else p.normalized() * r
		elif shape is RectangleShape2D:
			var h: Vector2 = shape.size * 0.5
			local = Vector2(clampf(p.x, -h.x, h.x), clampf(p.y, -h.y, h.y))
		elif shape is CapsuleShape2D:
			var r: float = shape.radius
			var half: float = maxf(shape.height * 0.5 - r, 0.0)
			var on_axis := Vector2(0.0, clampf(p.y, -half, half))
			var d: Vector2 = p - on_axis
			local = p if d.length() <= r else on_axis + d.normalized() * r
		elif shape is ConvexPolygonShape2D:
			local = _closest_on_polygon(shape.points, p)
		elif shape is ConcavePolygonShape2D:
			local = _closest_on_segments(shape.segments, p)
	if local == null:
		return null
	return xf * local


func _closest_on_polygon(poly: PackedVector2Array, p: Vector2):
	if poly.size() < 3:
		return null
	if Geometry2D.is_point_in_polygon(p, poly):
		return p
	var best := Vector2.ZERO
	var best_d := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		var d := p.distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = q
	return best


func _closest_on_segments(segs: PackedVector2Array, p: Vector2):
	if segs.size() < 2:
		return null
	var best := Vector2.ZERO
	var best_d := INF
	for i in range(0, segs.size() - 1, 2):
		var q := Geometry2D.get_closest_point_to_segment(p, segs[i], segs[i + 1])
		var d := p.distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = q
	return best


func _clear_enemy_bullets(radius: float) -> void:
	"""Remove every enemy bullet (group "enemy_bullet") within `radius` of the
	bubble's pop."""
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		if global_position.distance_to(b.global_position) <= radius:
			b.queue_free()

func _is_jump_style_pop(damage_source: String) -> bool:
	"""Pops that get the jump pop's power-ups (Power Pop, Spore Burst): a
	jump pop, and a BOUNCE POP (which counts as the same kind of pop, just
	smaller)."""
	return damage_source == "bubble_jump_pop" or damage_source == "bubble_bounce_pop"

func _pop_radius(damage_source: String) -> float:
	"""Explosion radius for a pop - 10% smaller when jumped on, and only the
	jump shockwave's size for a BOUNCE POP."""
	if damage_source == "bubble_bounce_pop":
		return float(Stats.get_stat("player", "jump_shockwave_radius"))
	if damage_source == "bubble_jump_pop":
		return POP_EXPLOSION_RADIUS * JUMP_POP_RADIUS_MULT
	return POP_EXPLOSION_RADIUS

func create_visual_explosion(radius: float = POP_EXPLOSION_RADIUS):
	"""Create a blue circular explosion effect using a Polygon2D"""
	var explosion = Polygon2D.new()
	
	# Create a circle with 32 points
	var points = []
	var segments = 32
	for i in range(segments):
		var angle = (i / float(segments)) * 2 * PI
		var x = cos(angle) * radius
		var y = sin(angle) * radius
		points.append(Vector2(x, y))
	
	explosion.polygon = points
	explosion.color = Color(0.3, 0.6, 1.0, 0.7)  # Blue with transparency
	explosion.position = global_position
	
	# Add to scene
	get_parent().add_child(explosion)
	
	# Animate the explosion (expand and fade)
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(explosion, "scale", Vector2(1.5, 1.5), 0.3)
	tween.tween_property(explosion, "modulate:a", 0.0, 0.3)
	
	# Use a timer to clean up instead of await
	var cleanup_timer = Timer.new()
	cleanup_timer.wait_time = 0.35  # Slightly longer than animation
	cleanup_timer.one_shot = true
	cleanup_timer.timeout.connect(func(): 
		if is_instance_valid(explosion):
			explosion.queue_free()
		cleanup_timer.queue_free()
	)
	GameShell.game_root().add_child(cleanup_timer)
	cleanup_timer.start()

'''func _on_area_entered(area: Area2D):
	"""Handle collisions - bubble only damages enemies when stationary"""
	if area.is_in_group("enemies") and has_stopped:
		# Bubble hits enemy while stationary - damage and pop
		if area.has_method("take_damage"):
			area.take_damage(damage)
		pop_bubble()
		queue_free()
	elif area.is_in_group("enemies") and not has_stopped:
		# Bubble hits enemy while moving - just damage and continue
		if area.has_method("take_damage"):
			area.take_damage(damage)
		
		# Optional: Reduce pierce count if using piercing
		if pierce_count > 0:
			current_pierce += 1
			if current_pierce >= pierce_count:
				queue_free()'''
				
func _on_area_entered(area: Area2D):
	# Check if this bubble hit another bubble - if so, fuse into a power
	# bubble instead of any of the normal collision handling below.
	if area is Bubble and area != self:
		_try_merge_with_bubble(area)
		return

	# Check if player touched the bubble
	if area.is_in_group("player") or area.name == "Player":
		if is_power_bubble:
			apply_powerup_to_player(area)
			# Power bubbles are still consumed on touch, same as before.
			queue_free()
		else:
			# Plain bubbles bounce off the player like a brick-breaker paddle
			# instead of transforming/consuming it. Power bubbles above are
			# untouched by this change.
			_bounce_off_player(area)
		return
	
	# Enemies and enemy bullets are deliberately ignored - the bubble has no
	# interaction with either of them at all. They pass through it and it
	# passes through them: no damage, no popping, no flash, nothing removed
	# on either side. (Enemy bullets and enemies used to chip away at
	# current_hits/hit_points here and eventually pop the bubble - removed
	# per request so the bubble is fully immune to them.)
	#
	# Exception: a shockwave-charged bubble (see on_shockwave_hit()) chips
	# SHOCKWAVE_CHARGE_DAMAGE off each enemy it passes through. Still no
	# effect on the bubble itself, and enemy bullets are still ignored.
	if area.is_in_group("enemies") or area.is_in_group("enemy"):
		# Adhesive Bubble (orange): touching an enemy makes it sticky.
		var adhesive: float = float(Stats.get_stat("honey", "bubble_sticky_mult"))
		if adhesive > 0.0 and area.has_method("apply_status_effect"):
			area.apply_status_effect(StatusEffects.STICKY, {"duration_mult": adhesive, "source": "hive_adhesive_bubble"})
		if is_shockwave_charged and area.has_method("take_damage"):
			# Charged damage comes from Stats (gray Energized Bubble power-up);
			# fractional values are averaged over hits.
			var charged_damage := PlayerPowerUps.whole_damage("bubble_charged",
				float(Stats.get_stat("bubble", "charged_damage")))
			area.take_damage(charged_damage, {"source": _charge_source})
			# Level mission: "Hit N enemies with a charged bubble".
			var level = GameShell.current_scene()
			if level and level.has_method("mission_progress"):
				level.mission_progress("charged_hits")
			if _shot_charged:
				_use_shot_charge()
		# Test option: bounce off enemies like off the stage walls.
		if TestOptions.is_on(TestOptions.BUBBLE_ENEMY_BOUNCE):
			_bounce_away_from(area.global_position)
		return
	if area.is_in_group("enemy_bullet"):
		return

	# NEW: Check if hit by player's bullet
	if area.is_in_group("player_bullet") or area.is_in_group("player_projectile"):
		_on_shot(area)
		return
func _try_merge_with_bubble(other: Bubble) -> void:
	"""Two overlapping bubbles fuse into one power bubble. Both bubbles get
	an area_entered callback for the same overlap (once per side), so only
	the lower-instance-id bubble (the one that existed first) performs the
	merge and frees the other one; the higher-id bubble just no-ops here and
	waits to be freed."""
	if GameOptions.is_on(GameOptions.BUBBLE_REABSORB):
		return  # bubbles are absorbed for their power-up instead - they pass through each other
	if is_power_bubble or other.is_power_bubble:
		return  # power bubbles don't fuse further
	if _is_fusing or other._is_fusing:
		return  # already mid-fusion with something else
	if is_queued_for_deletion() or other.is_queued_for_deletion():
		return
	if get_instance_id() > other.get_instance_id():
		return  # the other (older) bubble will perform the merge instead

	# Self is the older bubble, so its enemy type(s) come first - that's
	# "the first enemy in the bubble" that decides the power-up pool.
	var combined_types: Array = enemy_types.duplicate()
	combined_types.append_array(other.enemy_types)

	_play_fusion_sequence(other, combined_types)

# ---- Absorbing a bubble for its power-up (GameOptions.BUBBLE_REABSORB) ----
# At 4x the player can catch their own bubble with the absorb beam
# (bullets/absorb.gd). It turns into a power bubble and gives a power-up of its type.

func can_be_reabsorbed() -> bool:
	return GameOptions.is_on(GameOptions.BUBBLE_REABSORB) and absorbed_enemy_type != "" \
		and not is_power_bubble and not _is_fusing and not is_queued_for_deletion()

func hold_for_reabsorb() -> void:
	"""The beam has it: it stays put while the beam pulls back in."""
	_is_fusing = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

func play_reabsorb_sequence() -> void:
	"""Same ending as two bubbles combining, without the spiral."""
	get_tree().paused = true
	_grow_and_give_power(enemy_types.duplicate())

# ---- Fusion cutscene (see _play_fusion_sequence()) ----
# Everything here runs while the whole game is paused, like the absorb freeze.
const FUSION_ORBIT_DURATION := 0.9   # seconds the two bubbles spiral around each other
const FUSION_ORBIT_TURNS := 2.5      # full revolutions during the spiral
const FUSION_MIN_ORBIT_RADIUS := 10.0  # start radius if they touched almost dead-centre
const FUSION_GROW_DURATION := 0.3    # pop up into the bigger bubble
const FUSION_BIG_SCALE := 1.8        # size of the fused bubble vs a normal one
const FUSION_HOLD_DURATION := 0.2    # beat to admire the big bubble before it moves
const FUSION_TRAVEL_SPEED := 260.0   # px/s flying to the player
const FUSION_MIN_TRAVEL_TIME := 0.25
const FUSION_ABSORB_DURATION := 0.15 # shrink into the player on arrival

var _is_fusing: bool = false

func _play_fusion_sequence(other: Bubble, combined_types: Array) -> void:
	"""Two bubbles met: freeze the game, spiral them around each other into
	one bigger power bubble, fly it to the player, then grant the power-up
	(whose popup - BaseLevel.show_powerup_popup() - keeps the game paused
	until the player dismisses it). Fire-and-forget coroutine; the bubble
	frees itself at the end."""
	_is_fusing = true
	other._is_fusing = true
	# No more collisions for either bubble while this plays out.
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	other.set_deferred("monitoring", false)
	other.set_deferred("monitorable", false)

	var tree := get_tree()
	tree.paused = true

	# --- 1. Spiral around each other ---
	var center: Vector2 = (global_position + other.global_position) * 0.5
	var start_offset: Vector2 = global_position - center
	if start_offset.length() < FUSION_MIN_ORBIT_RADIUS:
		start_offset = start_offset.normalized() * FUSION_MIN_ORBIT_RADIUS if start_offset.length() > 0.01 else Vector2(FUSION_MIN_ORBIT_RADIUS, 0)
	var orbit := func(t: float) -> void:
		# Ease in so the spin speeds up as they close in.
		var e := t * t
		var off := start_offset.rotated(TAU * FUSION_ORBIT_TURNS * e) * (1.0 - e)
		if is_instance_valid(self):
			global_position = center + off
		if is_instance_valid(other):
			other.global_position = center - off
	var tw := _paused_tween()
	tw.tween_method(orbit, 0.0, 1.0, FUSION_ORBIT_DURATION)
	await tw.finished

	# --- 2. Combine into a bigger bubble ---
	var other_charged: bool = is_instance_valid(other) and other.is_shockwave_charged
	if is_instance_valid(other):
		other.queue_free()
	global_position = center
	await _grow_and_give_power(combined_types, other_charged)

func _grow_and_give_power(combined_types: Array, charged: bool = false) -> void:
	"""Turn into a bigger power bubble, fly to the player and give the
	power-up. The game is already paused; the bubble frees itself at the end."""
	var tree := get_tree()
	become_power_bubble(combined_types)
	if charged:
		_become_shockwave_charged()
	var base_scale := scale
	var tw := _paused_tween()
	tw.tween_property(self, "scale", base_scale * FUSION_BIG_SCALE * 1.2, FUSION_GROW_DURATION * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", base_scale * FUSION_BIG_SCALE, FUSION_GROW_DURATION * 0.4)
	tw.tween_interval(FUSION_HOLD_DURATION)
	await tw.finished

	# --- 3. Fly to the player ---
	var player = tree.get_first_node_in_group("player")
	if player == null or not is_instance_valid(player) or ("is_alive" in player and not player.is_alive):
		# Nobody to give it to - just end the freeze and drop the bubble.
		tree.paused = false
		queue_free()
		return
	var target: Vector2 = player.global_position
	var travel_time: float = max(global_position.distance_to(target) / FUSION_TRAVEL_SPEED, FUSION_MIN_TRAVEL_TIME)
	tw = _paused_tween()
	tw.tween_property(self, "global_position", target, travel_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector2.ZERO, FUSION_ABSORB_DURATION)
	await tw.finished

	# --- 4. Give the player the power-up and show it ---
	var first_enemy_type: String = enemy_types[0] if enemy_types.size() > 0 else absorbed_enemy_type
	var granted: Dictionary = {}
	if is_instance_valid(player) and player.has_method("apply_random_powerup"):
		# All the combined types, so mixed power-ups (e.g. yellow + orange)
		# can come up too - see PlayerPowerUps.CROSS_POWERUPS.
		granted = player.apply_random_powerup(first_enemy_type, combined_types)
	if granted.is_empty():
		# No power-up available for this type (so no popup to dismiss) -
		# unfreeze ourselves.
		tree.paused = false
	# Otherwise the power-up popup is now up and owns the pause; it unpauses
	# when the player dismisses it.
	queue_free()

func _paused_tween() -> Tween:
	"""A tween that keeps running while the tree is paused."""
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return tw

func become_power_bubble(combined_types: Array) -> void:
	"""Turn this bubble into a power bubble containing combined_types
	(first entry = the enemy type its power-up will be drawn from)."""
	is_power_bubble = true
	enemy_types = combined_types
	absorbed_enemy_type = combined_types[0] if combined_types.size() > 0 else absorbed_enemy_type
	current_hits = 0  # fresh health pool for the fused bubble
	_remove_type_core()  # the power glow shows the type now

	apply_power_bubble_visuals()

func apply_power_bubble_visuals() -> void:
	"""Glow a different color than a normal bubble, based on the first
	absorbed enemy type."""
	var glow_color: Color = POWER_BUBBLE_COLORS.get(absorbed_enemy_type, DEFAULT_POWER_BUBBLE_COLOR)
	var pulse_color: Color = glow_color.lightened(0.5)
	if glow_color.is_equal_approx(Color.WHITE):
		# White (flower) power bubble: a white tint alone would look just
		# like a plain bubble, so it pulses brighter than normal instead.
		glow_color = WHITE_POWER_GLOW_LOW
		pulse_color = WHITE_POWER_GLOW_HIGH
	modulate = glow_color

	var glow_tween = create_tween().set_loops()
	glow_tween.tween_property(self, "modulate", pulse_color, 0.5)
	glow_tween.tween_property(self, "modulate", glow_color, 0.5)

func apply_powerup_to_player(player: Area2D) -> void:
	"""A power bubble was touched - grant a random power-up (from the pool
	belonging to the first enemy type absorbed into this bubble) instead of
	the normal transformation."""
	var first_enemy_type: String = enemy_types[0] if enemy_types.size() > 0 else absorbed_enemy_type

	if player.has_method("apply_random_powerup"):
		player.apply_random_powerup(first_enemy_type, enemy_types)

	create_absorption_effect()

func create_absorption_effect():
	"""Create a visual effect when bubble is absorbed"""
	# Add particles or flash effect
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(1, 1, 0, 1), 0.1)
	tween.tween_property(self, "modulate", Color(1, 1, 0, 0), 0.1)

func flash_white():
	# Quick flash effect to show it was hit
	var original_color = modulate
	modulate = Color.WHITE
	await get_tree().create_timer(0.1).timeout
	modulate = original_color

func explode_or_disappear():
	queue_free()

func _play_pop_animation() -> void:
	"""Bubble-popping animation (player/anim/bubble_pop_frames.tres), sized
	to match this bubble on screen and carrying its tint."""
	var spr := get_node_or_null("Sprite2D") as Node2D
	var on_screen := BUBBLE_ART_DIAMETER * (spr.global_scale.x if spr else 0.0571)
	var tint := modulate
	if spr:
		# Leave out the red bounce-pop blink so the pop isn't randomly red.
		tint *= spr.modulate * (Color.WHITE if is_instance_valid(_pop_warning) else spr.self_modulate)
	OneShotAnim.spawn(POP_FRAMES, &"pop", global_position, on_screen / POP_SHEET_BUBBLE_DIAMETER, tint)

func _update_pollen_wake() -> void:
	"""Pollinated Orb (yellow power-up): while _pollen_wake_active, drop a small
	pollen residue patch every POLLEN_WAKE_SPACING px of travel. Patches
	last POLLEN_WAKE_BASE_DURATION x Stats "pollen"/"bubble_trail_duration_mult"
	(0 = not owned; 1 / 1.25 / 1.5 at levels 1 / 2 / 3)."""
	if not _pollen_wake_active:
		return
	var mult: float = float(Stats.get_stat("pollen", "bubble_trail_duration_mult"))
	if mult <= 0.0:
		return
	if _pollen_wake_last != Vector2.INF and global_position.distance_to(_pollen_wake_last) < POLLEN_WAKE_SPACING:
		return
	_pollen_wake_last = global_position
	var patch: Node2D = POLLEN_RESIDUE_SCRIPT.new()
	patch.radius = POLLEN_WAKE_RADIUS
	patch.duration = POLLEN_WAKE_BASE_DURATION * mult
	patch.show_outline = false
	patch.source_id = "yellow_pollen_wake"   # for power alterations
	GameShell.game_root().add_child(patch)
	patch.global_position = global_position


# ===== BOUNCE POP (see the constants at the top) =====

func _bounce_limit() -> int:
	"""Most bounces this bubble can have left: BOUNCE_POP_LIMIT, plus 5 with
	gray Bubble Charger (Stats "bubble"/"bounce_pop_bonus")."""
	return BOUNCE_POP_LIMIT + int(Stats.get_stat("bubble", "bounce_pop_bonus"))


func _register_bounce() -> void:
	"""One bounce used up (walls, bottom, enemies, shots, shockwaves). Pops
	the bubble when none are left. Does nothing unless the Test menu's
	"Pops after 10 bounces" is on."""
	if not TestOptions.is_on(TestOptions.BUBBLE_BOUNCE_POP):
		return
	if is_power_bubble or _is_fusing or is_queued_for_deletion():
		return
	_bounces_left -= 1
	if _bounces_left <= 0:
		pop_bubble("bubble_bounce_pop")
		queue_free()
		return
	_update_pop_warning()


func _refresh_bounces_from_player() -> void:
	"""Bouncing off the ship gives the bubble BOUNCE_POP_PLAYER_REFRESH more
	bounces (up to _bounce_limit())."""
	_add_bounces(BOUNCE_POP_PLAYER_REFRESH)


func _add_bounces(amount: int) -> void:
	"""Give the bubble more bounces before it pops, never above
	_bounce_limit(). Does nothing unless "Pops after 10 bounces" is on."""
	if not TestOptions.is_on(TestOptions.BUBBLE_BOUNCE_POP):
		return
	_bounces_left = mini(_bounces_left + amount, _bounce_limit())
	_update_pop_warning()


func _update_pop_warning() -> void:
	"""Blink the bubble red with BOUNCE_POP_WARN_AT or fewer bounces left
	(faster the fewer are left); stop blinking once it's back above that."""
	if _bounces_left > BOUNCE_POP_WARN_AT:
		if is_instance_valid(_pop_warning):
			_pop_warning.queue_free()
		_pop_warning = null
		return
	if not is_instance_valid(_pop_warning):
		_pop_warning = PopWarning.new()
		_pop_warning.name = "PopWarning"
		_pop_warning.sprite = get_node_or_null("Sprite2D") as CanvasItem
		add_child(_pop_warning)
	# 3 left -> slow blink, 1 left -> fast.
	_pop_warning.interval = 0.08 + 0.06 * float(max(_bounces_left - 1, 0))


## Blinks the bubble's own art red by switching its Sprite2D's
## self_modulate between BOUNCE_POP_WARN_COLOR and white. Uses self_modulate
## (not the bubble's modulate) so it doesn't fight the bubble's color /
## white hit flash, and only tints the bubble art, not the charge rings.
class PopWarning extends Node:
	var sprite: CanvasItem
	var interval := 0.2   # seconds red, then the same normal
	var _t := 0.0

	func _process(delta: float) -> void:
		if not is_instance_valid(sprite):
			return
		_t += delta
		var on := fmod(_t, interval * 2.0) < interval
		sprite.self_modulate = BOUNCE_POP_WARN_COLOR if on else Color.WHITE

	func _exit_tree() -> void:
		if is_instance_valid(sprite):
			sprite.self_modulate = Color.WHITE
