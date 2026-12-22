# base_enemy.gd
extends Area2D
class_name BaseEnemy

signal died(value: int)
signal health_changed(current_health: int, max_health: int)
signal enemy_shot(bullet: Node2D)  # Signal when enemy shoots

# ===== CUSTOMIZABLE PROPERTIES =====
@export var enemy_name: String = "Enemy"

# Health properties
@export var max_health: int = 1
@export var score_value: int = 5  # Points when killed

# Movement properties
@export var base_speed: float = 0
@export var dive_speed_min: float = 75.0
@export var dive_speed_max: float = 100.0
@export var can_dive: bool = true  # Whether enemy can dive toward player
@export var follow_anchor_enabled: bool = true

# Shooting properties
@export var can_shoot: bool = true
@export var bullet_scene: PackedScene
@export var shoot_cooldown_min: float = 4.0
@export var shoot_cooldown_max: float = 20.0
@export var bullet_damage: int = 1
@export var bullet_speed: float = 150.0
@export var multi_shot: bool = false
@export var shot_count: int = 1
@export var shot_spread: float = 15.0  #degrees

# Appearance properties
@export var enemy_color: Color = Color.WHITE
@export var has_damage_flash: bool = true
@export var flash_color: Color = Color.RED
@export var flash_duration: float = 0.1

# Spawn properties
@export var spawn_delay_min: float = 0.25
@export var spawn_delay_max: float = 0.55
@export var spawn_animation_duration: float = 1.4

# ===== INTERNAL VARIABLES =====
var start_pos = Vector2.ZERO
var current_speed = 0.0
var anchor
var follow_anchor = false
var current_health: int
var is_alive: bool = true

# True when an external controller (e.g. enemies/yellow_squad.gd's BeeSquad) owns this
# enemy's position and lifecycle for a scripted sequence. While true,
# _process() below skips the normal follow-anchor/fall/off-screen-reset
# logic entirely so it can't fight with whatever the controller is doing to
# `position` each frame.
var squad_controlled: bool = false

# ===== STATUS EFFECTS =====
# status_name (String, see status_effects/status_effect_registry.gd) ->
# whatever data Dictionary was passed to apply_status_effect() for it.
# Generic on purpose - this enemy doesn't know or care what "pollinated" or
# any future status condition actually does, that's all in each status's
# own StatusEffectHandler. See status_effects/status_effect_handler.gd.
var status_effects: Dictionary = {}
# Leftover fraction from status damage multipliers (see take_damage()),
# shared by all enemies so the +25% evens out across a fight.
static var _susceptibility_carry: float = 0.0
# The `context` this enemy died with (see take_damage()/die()) - e.g.
# {"source": "bubble_pop"}. Set just before `died` is emitted, so a
# listener can tell HOW it was killed (levels/tutorial.gd's bomb challenges).
var death_context: Dictionary = {}

# ===== ARMOR (blue outline) =====
# Each point of armor ignores 1 damage from every hit: armor 1 turns a 3-damage
# shot into 2 and a 1-damage shot into nothing. Shown as a blue outline around
# the enemy - thin for 1 armor, thicker for 2 (see ARMOR_OUTLINE_WIDTHS).
# Set it in the scene's inspector, or from level code with set_armor() / the
# "armor" field on spawn configs (e.g. spawn_drift_wave in squad_wave_level.gd).
@export var armor: int = 0
const ARMOR_OUTLINE_COLOR := Color(0.3, 0.6, 1.0, 1.0)   # blue (was gray until 2026-11-24)
# Outline thickness (play-area px) per armor level. Armor above the last entry
# uses the last entry.
const ARMOR_OUTLINE_WIDTHS := [0.0, 1.0, 2.0]
const EnemyOutlineScript := preload("res://enemies/enemy_outline.gd")
var _armor_outline = null   # EnemyOutline (untyped so its own methods resolve at runtime)

# Damage filter: when not empty, only hits whose context "source" is in this
# list do anything (e.g. ["bubble_charged", "bubble_shot_charged"] = only a
# powered-up bubble can hurt it). Any other hit is blocked like a fully
# armored one - no damage, no multiplier, just a blink on the outline. Set it
# with set_damage_only_from(). Used by the tutorial's wave 5a green astroids.
var damage_only_from: Array = []
var _filter_outline = null   # EnemyOutline shown while damage_only_from is set

# ===== JUMP KILL (green outline) =====
# A green border means "jump on it": landing on this enemy, or close enough for
# the jump's shockwave to reach it, kills it outright - whatever its health or
# armor - and sets off a bigger green shockwave from it
# (PlayerMovement.spawn_green_shockwave()). A green shockwave sets off other
# green-bordered enemies too. Turn it on with set_jump_kill(true). Nothing else
# can hurt it - shots, blasts and being flown into just make the border blink.
var jump_kill: bool = false
const JUMP_KILL_COLOR := Color(0.3, 0.95, 0.4, 1.0)   # same green as the ship's jump-ready border
const JUMP_KILL_OUTLINE_WIDTH := 1.5
var _jump_kill_outline = null   # EnemyOutline

@onready var screensize = get_viewport_rect().size

func _ready():
	current_health = max_health
	modulate = enemy_color
	
	# Load bullet scene if not set in editor
	if not bullet_scene:
		bullet_scene = preload("res://enemy_bullets/enemy_bullet.tscn")
	
	# Custom ready for child classes
	add_to_group("enemy")
	custom_ready()
	_refresh_armor_outline()

func set_armor(value: int) -> void:
	"""Give this enemy `value` armor (0 removes it) and update its outline."""
	armor = max(0, value)
	if is_inside_tree():
		_refresh_armor_outline()

func _refresh_armor_outline() -> void:
	if armor <= 0:
		if is_instance_valid(_armor_outline):
			_armor_outline.queue_free()
		_armor_outline = null
		return
	var w: float = ARMOR_OUTLINE_WIDTHS[min(armor, ARMOR_OUTLINE_WIDTHS.size() - 1)]
	if not is_instance_valid(_armor_outline):
		_armor_outline = EnemyOutlineScript.new()
		_armor_outline.name = "ArmorOutline"
		_armor_outline.outline_color = ARMOR_OUTLINE_COLOR
		_armor_outline.width = w
		add_child(_armor_outline)
	else:
		_armor_outline.configure(ARMOR_OUTLINE_COLOR, w)

func set_damage_only_from(sources: Array, outline_color: Color = Color(0, 0, 0, 0), outline_width: float = 1.0) -> void:
	"""Only hits tagged with one of `sources` (take_damage context "source")
	can hurt this enemy - see damage_only_from. Pass an outline_color with
	alpha > 0 to give it a border in that color. Call after add_child()."""
	damage_only_from = sources.duplicate()
	if is_instance_valid(_filter_outline):
		_filter_outline.queue_free()
	_filter_outline = null
	if not sources.is_empty() and outline_color.a > 0.0:
		_filter_outline = EnemyOutlineScript.new()
		_filter_outline.name = "FilterOutline"
		_filter_outline.outline_color = outline_color
		_filter_outline.width = outline_width
		add_child(_filter_outline)

func set_jump_kill(enabled: bool) -> void:
	"""Green border: a jump on or next to this enemy kills it, and nothing else can (see
	jump_kill). Call after add_child()."""
	jump_kill = enabled
	if is_instance_valid(_jump_kill_outline):
		_jump_kill_outline.queue_free()
	_jump_kill_outline = null
	if enabled:
		_jump_kill_outline = EnemyOutlineScript.new()
		_jump_kill_outline.name = "JumpKillOutline"
		_jump_kill_outline.outline_color = JUMP_KILL_COLOR
		_jump_kill_outline.width = JUMP_KILL_OUTLINE_WIDTH
		add_child(_jump_kill_outline)

func die_from_jump() -> void:
	"""A jump got this green-bordered enemy: dies no matter what
	health, armor or invincibility it has. Counts as a normal jump kill."""
	if not is_alive:
		return
	GameShell.multiplier_on_damage_dealt(maxi(current_health, 0))
	current_health = 0
	health_changed.emit(current_health, max_health)
	die({"source": "jump_landing", "jump_kill": true})

func custom_ready():
	"""Override this in child classes for custom initialization"""
	pass

func start(pos: Vector2):
	"""Initialize enemy at position"""
	if not is_alive:
		return
	
	start_pos = pos
	follow_anchor = false
	current_speed = 0
	
	# Set initial position above screen
	position = Vector2(pos.x, -pos.y)
	
	# Custom start logic
	custom_start(pos)
	
	# Wait random delay before spawning
	await get_tree().create_timer(randf_range(spawn_delay_min, spawn_delay_max)).timeout
	
	# Animate entrance
	var tw = create_tween().set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "position:y", start_pos.y, spawn_animation_duration)
	await tw.finished
	
	# Start normal behavior
	on_spawn_complete()

func custom_start(pos: Vector2):
	"""Override this for custom start behavior"""
	pass

func on_spawn_complete():
	"""Called when enemy finishes spawning animation"""
	if follow_anchor_enabled:
		follow_anchor = true
	
	if can_shoot:
		$ShootTimer.wait_time = randf_range(shoot_cooldown_min, shoot_cooldown_max)
		$ShootTimer.start()
	
	if can_dive:
		$MoveTimer.wait_time = randf_range(5, 20)
		$MoveTimer.start()
	
	# Custom spawn complete logic
	custom_spawn_complete()

func custom_spawn_complete():
	"""Override this for custom behavior after spawning"""
	pass

## How fast this enemy moves, 1.0 = normal. Set by status effects (Sticky
## sets it to 0.6 - status_effects/sticky_status.gd). Everything that moves
## an enemy scales its frame time by this: this script's own _process()
## below, and the solo/squad controllers that move enemies from outside.
## Reading it also takes the slowest active "temporary slow" into account
## (apply_temp_slow() - pollen patches with Pervasive Powder, Extra Sticky
## spreading to enemies near a sticky one), which their sources refresh every
## frame while they apply.
var _own_move_mult: float = 1.0
var _temp_slows: Dictionary = {}   # key -> [mult, expires (msec)]
var move_speed_mult: float = 1.0:
	get:
		var m := _own_move_mult
		if not _temp_slows.is_empty():
			var now := Time.get_ticks_msec()
			for key in _temp_slows.keys():
				var e: Array = _temp_slows[key]
				if now > int(e[1]):
					_temp_slows.erase(key)
				else:
					m = minf(m, float(e[0]))
		return m
	set(value):
		_own_move_mult = value

const TEMP_SLOW_HOLD := 0.15   # seconds a temporary slow lasts after its last refresh


func apply_temp_slow(key: String, mult: float, seconds: float = TEMP_SLOW_HOLD) -> void:
	"""Slow this enemy to `mult` (e.g. 0.8 = 20% slower) for `seconds`;
	call every frame to keep it on. Slows don't stack - the slowest wins
	(with Sticky's too)."""
	_temp_slows[key] = [mult, Time.get_ticks_msec() + int(seconds * 1000.0)]


## Debilitating Dust (status_effects/pollinated_status.gd): the first hit on
## an enemy after it's newly pollinated by an ability with that alteration
## does DUST_FIRST_HIT_BONUS extra (averaged - enemy health is whole numbers).
const DUST_FIRST_HIT_META := "dust_first_hit"
const DUST_FIRST_HIT_BONUS := 0.5


## True for boss pieces (BossPart, the bee miniboss). Sticky slows bosses
## less than normal enemies - see status_effects/sticky_status.gd.
var is_boss: bool = false

# ----- Moving inside a squad / formation -----
# Squads (hive_squad.gd, yellow_squad.gd, bomb_ring_formation.gd) work out
# where each member should be every frame and call squad_move_to() instead of
# setting position directly. A member that's slowed (Sticky) only covers
# move_speed_mult of each frame's step, so it falls behind its slot and the
# formation breaks up - the rest of the squad carries on at full speed.
# The lag it built up stays once the slow wears off.
var _squad_lag: Vector2 = Vector2.ZERO
var _squad_prev_target: Vector2 = Vector2.ZERO
var _squad_has_target: bool = false


func squad_move_to(target: Vector2) -> void:
	if _squad_has_target and move_speed_mult != 1.0:
		_squad_lag += (target - _squad_prev_target) * (move_speed_mult - 1.0)
	_squad_prev_target = target
	_squad_has_target = true
	position = target + _squad_lag


## Call after a squad re-anchors a member's path on its CURRENT position
## (e.g. a bee starting its own loop from wherever it is) - the lag is
## already part of that position, so it mustn't be added a second time.
func squad_rebase() -> void:
	_squad_lag = Vector2.ZERO
	_squad_has_target = false


## For a boss that moves its pieces as one unit: the slowest
## move_speed_mult among its living pieces, so the whole boss slows while
## any piece is sticky.
static func slowest_move_mult(enemies: Array) -> float:
	var m := 1.0
	for e in enemies:
		if is_instance_valid(e) and "move_speed_mult" in e and e.get("is_alive"):
			m = minf(m, e.move_speed_mult)
	return m


func _process(delta):
	if not is_alive:
		return
	delta *= move_speed_mult   # Sticky etc. - slows everything this enemy does

	if squad_controlled:
		# An external controller owns `position` this frame - don't let the
		# anchor-follow/fall/boundary-reset logic below fight it. Still let
		# child classes run their own per-frame logic (e.g. BeeEnemy's
		# custom_process is a no-op while it isn't diving, which is always
		# true for a squad-controlled enemy).
		custom_process(delta)
		return

	# Update position
	if follow_anchor and anchor:
		position = start_pos + anchor.position

	position.y += current_speed * delta

	# Handle screen boundaries
	handle_boundaries()

	# Custom per-frame logic
	custom_process(delta)

func handle_boundaries():
	"""Handle screen boundary behavior"""
	if position.y > screensize.y + 32:
		reset_position()

func reset_position():
	"""Reset enemy to original position (for diving enemies)"""
	if is_alive:
		start(start_pos)

func custom_process(delta: float):
	"""Override this for custom per-frame logic"""
	pass

# ===== INVINCIBILITY =====
# Generic, reusable on/off invincibility - currently driven by
# enemies/yellow_squad.gd's BeeSquad during its synchronized loop-de-loop attack, but
# not tied to that squad system in any way. While active, take_damage() is a
# no-op and the enemy flashes between its normal color and
# invincible_flash_color to visually signal it can't be hurt right now.
@export var invincible_flash_color: Color = Color(0.4, 0.95, 1.0, 1.0)
@export var invincible_flash_interval: float = 0.08

var is_invincible: bool = false
var _invincibility_tween: Tween = null

func set_invincible(enabled: bool) -> void:
	if enabled == is_invincible:
		return
	is_invincible = enabled
	if enabled:
		_start_invincibility_flash()
	else:
		_stop_invincibility_flash()

func _start_invincibility_flash() -> void:
	if is_instance_valid(_invincibility_tween):
		_invincibility_tween.kill()
	var home_color = enemy_color   # not modulate - it may be mid hit-flash (red)
	var half = invincible_flash_interval * 0.5
	_invincibility_tween = create_tween()
	_invincibility_tween.set_loops()
	_invincibility_tween.tween_property(self, "modulate", invincible_flash_color, half)
	_invincibility_tween.tween_property(self, "modulate", home_color, half)

func _stop_invincibility_flash() -> void:
	if is_instance_valid(_invincibility_tween):
		_invincibility_tween.kill()
	_invincibility_tween = null
	if is_alive:
		modulate = enemy_color

# ===== HEALTH & DAMAGE SYSTEM =====
func take_damage(damage_amount: int = 1, context: Dictionary = {}) -> bool:
	if not is_alive:
		return true

	if is_invincible:
		return false

	# Green border: only a jump's shockwave works, and it explodes into a
	# green one of its own (landing right on it: see die_from_jump()).
	if jump_kill:
		if context.get("source", "") == "jump_landing":
			var at := global_position
			var level := get_parent()
			die_from_jump()
			# Loaded at runtime, like the other player scripts in die().
			load("res://player/player_movement.gd").spawn_green_shockwave(level, at)
			return true
		if is_instance_valid(_jump_kill_outline):
			_jump_kill_outline.flash()
		return false

	# Damage filter (see damage_only_from): hits from anything else bounce off.
	if not damage_only_from.is_empty() and not damage_only_from.has(context.get("source", "")):
		if is_instance_valid(_filter_outline):
			_filter_outline.flash()
		return false

	# Armor soaks `armor` damage off every hit. A hit it fully absorbs does
	# nothing at all (no health loss, no multiplier points, no red flash) -
	# just a white blink on the outline so the shot visibly connected.
	if armor > 0:
		damage_amount = max(0, damage_amount - armor)
		if damage_amount == 0:
			if is_instance_valid(_armor_outline):
				_armor_outline.flash()
			return false

	# Status effects that make the enemy take more (or less) damage, e.g.
	# pollinated = +25% (status_effects/pollinated_status.gd). Health is whole
	# numbers, so the fraction carries over between hits (average is exact:
	# 1 damage x1.25 -> 1,1,1,2...).
	var susceptibility := 1.0
	for status_name in status_effects.keys():
		var handler: StatusEffectHandler = StatusEffects.get_handler(status_name)
		if handler:
			susceptibility *= handler.damage_taken_mult_for(self)
	if susceptibility != 1.0 and damage_amount > 0:
		var scaled: float = damage_amount * susceptibility
		var whole := floori(scaled)
		_susceptibility_carry += scaled - whole
		if _susceptibility_carry >= 0.999:
			_susceptibility_carry -= 1.0
			whole += 1
		damage_amount = whole

	# Debilitating Dust: the first hit after being pollinated does +0.5.
	if has_meta(DUST_FIRST_HIT_META) and damage_amount > 0:
		remove_meta(DUST_FIRST_HIT_META)
		damage_amount += PlayerPowerUps.whole_damage("dust_first_hit", DUST_FIRST_HIT_BONUS)

	# Multiplier points for the damage actually dealt - overkill past the
	# enemy's remaining health doesn't count. See base_level.gd's multiplier
	# section (POINTS_PER_DAMAGE).
	var dealt: int = clamp(damage_amount, 0, max(current_health, 0))
	if dealt > 0:
		GameShell.multiplier_on_damage_dealt(dealt)

	# Let status effects see the hit (seeded stores it for its bloom).
	if damage_amount > 0:
		for status_name in status_effects.keys():
			var h: StatusEffectHandler = StatusEffects.get_handler(status_name)
			if h:
				h.on_owner_damaged(self, damage_amount, context)

	current_health -= damage_amount
	health_changed.emit(current_health, max_health)
	
	# Custom damage handling
	if custom_take_damage(damage_amount):
		return true
	
	if current_health <= 0:
		die(context)
		return true
	
	# Visual damage feedback
	if has_damage_flash:
		flash_damage()
	
	return false

func custom_take_damage(damage_amount: int) -> bool:
	"""Override this for custom damage handling. Return true if enemy died."""
	return false

# Each hit's flash gets a number; only the newest flash's timer resets the
# color. (Before 2026-12-17 each flash remembered "the color right now" and
# went back to it - but a second hit during the flash remembered RED, so
# fast hits left the enemy stuck red.)
var _damage_flash_token: int = 0

func flash_damage():
	"""Visual feedback when taking damage: flash_color for flash_duration,
	then always back to the enemy's own color (enemy_color)."""
	modulate = flash_color
	_damage_flash_token += 1
	var token := _damage_flash_token
	var timer = get_tree().create_timer(flash_duration)
	timer.timeout.connect(func():
		if is_instance_valid(self) and token == _damage_flash_token:
			_reset_color())

func _reset_color(_color: Color = enemy_color):
	# Always the enemy's own color - unless the "can't be hurt" blink is
	# running, which handles its own colors.
	if is_instance_valid(_invincibility_tween):
		return
	modulate = enemy_color

func heal(heal_amount: int):
	"""Heal the enemy"""
	if not is_alive:
		return
	
	current_health = min(current_health + heal_amount, max_health)
	health_changed.emit(current_health, max_health)
	
	# Visual feedback
	modulate = Color.GREEN
	var timer = get_tree().create_timer(0.1)
	timer.timeout.connect(func(): modulate = enemy_color)

func get_health_percentage() -> float:
	"""Get current health as percentage (0.0 to 1.0)"""
	return float(current_health) / float(max_health)

func die(context: Dictionary = {}):
	"""Handle enemy death. `context` is passed through from take_damage() and
	forwarded to each active status effect's on_owner_died() - lets a status
	like "pollinated" carry state (e.g. explosion-chain count) across a
	cascade of deaths it causes. See status_effects/status_effect_handler.gd."""
	if not is_alive:
		return
	
	is_alive = false
	death_context = context
	
	# Stop all timers
	$MoveTimer.stop()
	$ShootTimer.stop()
	
	# Custom death logic
	custom_die()
	
	# Let every status effect currently on this enemy react to the death
	# (e.g. pollinated's chain explosion) before it's gone. status_effects
	# isn't cleared here - the node is about to be freed anyway (see
	# explode()), and a handler's on_owner_died may still want has_status_effect()
	# to read true on this enemy while it does its thing.
	for status_name in status_effects.keys():
		var handler: StatusEffectHandler = StatusEffects.get_handler(status_name)
		if handler:
			handler.on_owner_died(self, context)
	
	# Orange power-ups that react to kills (Sticky Burst, Honey Stockpile).
	# Loaded at runtime rather than preloaded to keep base_enemy.gd free of
	# load-order loops with the player scripts.
	load("res://player/player_honey_powers.gd").on_enemy_died(self)
	# Lifetime kill counts for permanent upgrade requirements (upgrades.gd).
	if has_method("get_enemy_type"):
		GameProgress.add_stat("kills_" + String(call("get_enemy_type")))
	# Level missions that count kills ("destroy enemies by popping a bubble").
	var level = GameShell.current_scene()
	if level and level.has_method("mission_on_enemy_killed"):
		level.mission_on_enemy_killed(self, context)

	# White power-ups that react to kills (Rebirth Budding).
	load("res://player/player_seed_powers.gd").on_enemy_died(self)
	
	# Explode for visual effect
	explode()

func custom_die():
	"""Override this for custom death behavior"""
	pass

# ===== STATUS EFFECTS =====
# Generic hook-up for the status-condition system in status_effects/ - see
# status_effect_registry.gd (StatusEffects) and status_effect_handler.gd
# (StatusEffectHandler) for how a status's actual behavior is defined.
# Nothing here is specific to "pollinated" or any other single status; new
# status conditions just need a new StatusEffectHandler registered with
# StatusEffects, no changes needed here or in bullet_base.gd.

func has_status_effect(status_name: String) -> bool:
	return status_effects.has(status_name)

func apply_status_effect(status_name: String, data: Dictionary = {}) -> void:
	"""Apply (or refresh) a status effect on this enemy. `data` is whatever
	per-application info the inflicting source wants to pass along (e.g.
	who inflicted it) - forwarded to the handler's on_apply()/on_reapply()."""
	if not is_alive:
		return
	
	var handler: StatusEffectHandler = StatusEffects.get_handler(status_name)
	if not handler:
		return
	
	if status_effects.has(status_name):
		# Power alterations tag statuses with the ability that made them
		# ({"source": id} - player/power_alterations.gd). A re-hit from
		# something untagged keeps the old source.
		var old: Dictionary = status_effects[status_name]
		if not data.has("source") and old.has("source"):
			data = data.duplicate()
			data["source"] = old["source"]
		status_effects[status_name] = data
		handler.on_reapply(self, data)
	else:
		status_effects[status_name] = data
		handler.on_apply(self, data)
		_apply_linked_statuses(status_name)

# Mixed power-ups (PlayerPowerUps.CROSS_POWERUPS): Stats "player" flag ->
# the two statuses it links. Getting either one also gives the other.
const STATUS_LINKS := {
	"link_pollen_sticky": ["pollinated", "sticky"],
	"link_pollen_seed": ["pollinated", "seeded"],
	"link_sticky_seed": ["sticky", "seeded"],
}

func _apply_linked_statuses(status_name: String) -> void:
	"""A status was just newly applied: give the enemy any status it's
	linked to by an owned mixed power-up. Only statuses it doesn't already
	have, so links can chain (pollinated -> sticky -> seeded) but never loop."""
	for flag in STATUS_LINKS:
		var pair: Array = STATUS_LINKS[flag]
		if not pair.has(status_name) or not Stats.get_stat("player", flag):
			continue
		var other: String = pair[1] if pair[0] == status_name else pair[0]
		if is_alive and not status_effects.has(other):
			apply_status_effect(other, {})

func remove_status_effect(status_name: String) -> void:
	if not status_effects.has(status_name):
		return
	
	var handler: StatusEffectHandler = StatusEffects.get_handler(status_name)
	status_effects.erase(status_name)
	if handler:
		handler.on_remove(self)

func blocks_pierce_consumption() -> bool:
	"""True if a piercing bullet hitting this enemy right now shouldn't
	consume a charge of its pierce budget (still deals damage, bullet just
	keeps going) - because of some status effect currently on it. See
	bullets/bullet_base.gd."""
	for status_name in status_effects.keys():
		var handler: StatusEffectHandler = StatusEffects.get_handler(status_name)
		if handler and handler.blocks_pierce_consumption():
			return true
	return false

func explode():
	"""Play explosion animation and remove enemy"""
	current_speed = 0
	set_deferred("monitorable", false)
	
	# Emit died signal with score value. The kill position is noted first so
	# the level can send score dust from here to the HUD (GameShell.score_dust).
	GameShell.note_kill_position(get_global_transform_with_canvas().origin)
	died.emit(score_value)
	GameShell.clear_kill_position()
	
	# Custom explosion
	custom_explode()

	# New animated explosion (enemies/anim/enemy_explosion_frames.tres). It's
	# its own node in the game world, so the enemy can go away right now.
	if death_explosion:
		if not is_queued_for_deletion():  # explode() can be hit twice in one frame
			_spawn_death_explosion()
		visible = false
		queue_free()
		return

	# Old fallback: the per-scene "explode" AnimationPlayer animation.
	if $AnimationPlayer.has_animation("explode"):
		$AnimationPlayer.play("explode")
		await $AnimationPlayer.animation_finished
	
	queue_free()

# ===== DEATH EXPLOSION =====
const OneShotAnim := preload("res://effects/one_shot_anim.gd")
const EXPLOSION_FRAMES := preload("res://enemies/anim/enemy_explosion_frames.tres")
## Size (texture px) of the explosion's final ring in the sprite sheet.
const EXPLOSION_SHEET_DIAMETER := 200.0
## Play the animated explosion when this enemy dies (off = old behavior).
@export var death_explosion: bool = true
## Final ring size in play-area px. 0 = auto from the hitbox size.
@export var explosion_diameter: float = 0.0
## Bigger enemies: this many EXTRA explosions go off around the main one,
## slightly staggered, so the death reads as a bigger blast. 0 = just one.
@export var extra_explosions: int = 0
## How far (px) from the center the extra explosions can land.
@export var extra_explosion_spread: float = 14.0
## Each extra explosion's size, as a fraction of the main one.
@export var extra_explosion_scale: float = 0.7
## Extra explosions go off one after another, this many seconds apart.
@export var extra_explosion_stagger: float = 0.08

func _spawn_death_explosion() -> void:
	var d := explosion_diameter
	if d <= 0.0:
		d = 26.0
		var cs := get_node_or_null("CollisionShape2D") as CollisionShape2D
		if cs and cs.shape:
			var r := cs.shape.get_rect().size * cs.global_scale.abs()
			d = clampf(maxf(r.x, r.y) * 1.6, 22.0, 64.0)
	OneShotAnim.spawn(EXPLOSION_FRAMES, &"explode", global_position, d / EXPLOSION_SHEET_DIAMETER)
	_spawn_extra_explosions(d)

func _spawn_extra_explosions(main_diameter: float) -> void:
	"""The staggered extra blasts for extra_explosions. Scheduled on scene-
	tree timers (not on this enemy), so they still go off after it's freed."""
	if extra_explosions <= 0 or not is_inside_tree():
		return
	var center := global_position
	var size := main_diameter * extra_explosion_scale / EXPLOSION_SHEET_DIAMETER
	var tree := get_tree()
	for i in extra_explosions:
		# Spread evenly around the center (with a little jitter) so they
		# don't all pile up on one side.
		var ang := TAU * float(i) / extra_explosions + randf_range(-0.6, 0.6)
		var at := center + Vector2.from_angle(ang) * randf_range(extra_explosion_spread * 0.5, extra_explosion_spread)
		var s := size * randf_range(0.85, 1.15)
		tree.create_timer(extra_explosion_stagger * (i + 1), false).timeout.connect(
				func(): OneShotAnim.spawn(EXPLOSION_FRAMES, &"explode", at, s))

func custom_explode():
	"""Override this for custom explosion effects"""
	pass

# ===== SHOOTING SYSTEM =====
func _on_shoot_timer_timeout():
	"""Handle shoot timer timeout"""
	if not is_alive or not can_shoot:
		return
	
	shoot()
	
	# Reset timer with random cooldown
	if can_shoot:
		$ShootTimer.wait_time = randf_range(shoot_cooldown_min, shoot_cooldown_max)
		$ShootTimer.start()

func shoot():
	"""Execute shooting behavior"""
	if multi_shot and shot_count > 1:
		shoot_multiple()
	else:
		shoot_single()

func shoot_single():
	"""Shoot a single bullet"""
	var bullet = create_bullet()
	configure_bullet(bullet)
	launch_bullet(bullet, position)

func shoot_multiple():
	"""Custom multi-shot implementation"""
	var base_direction = Vector2.DOWN
	
	for i in range(shot_count):
		# Calculate spread
		var t = float(i) / max(1, shot_count - 1)
		var angle = shot_spread * (t - 0.5)  # Center the spread
		var direction = base_direction.rotated(deg_to_rad(angle))
		
		# Create bullet
		var bullet = bullet_scene.instantiate()
		PollinatedStatus.tag_shot(bullet, self)   # pollinated shooter = weaker shot
		GameShell.game_root().add_child(bullet)
		
		# Set bullet properties
		if bullet.has_method("start"):
			bullet.start(position, direction)

func create_bullet() -> Node2D:
	"""Create and configure a bullet instance"""
	var bullet = bullet_scene.instantiate()
	PollinatedStatus.tag_shot(bullet, self)   # pollinated shooter = weaker shot
	
	# Try to set bullet properties if they exist
	if bullet.has_method("set_damage"):
		bullet.set_damage(bullet_damage)
	if bullet.has_method("set_speed"):
		bullet.set_speed(bullet_speed)
	
	return bullet

func configure_bullet(bullet: Node2D):
	"""Configure bullet properties before launching"""
	# Override this in child classes for custom bullet configuration
	pass

func launch_bullet(bullet: Node2D, bullet_position: Vector2):
	"""Launch a bullet from position"""
	GameShell.game_root().add_child(bullet)
	bullet.start(bullet_position)
	
	# Emit signal
	enemy_shot.emit(bullet)
	
	# Custom launch behavior
	custom_bullet_launch(bullet)

func custom_bullet_launch(bullet: Node2D):
	"""Override this for custom bullet launch behavior"""
	pass

# ===== MOVEMENT SYSTEM =====
func _on_move_timer_timeout():
	"""Handle move timer timeout (initiate dive)"""
	if not is_alive or not can_dive:
		return
	
	initiate_dive()

func initiate_dive():
	"""Start diving toward player"""
	if follow_anchor_enabled:
		follow_anchor = false
	
	current_speed = randf_range(dive_speed_min, dive_speed_max)
	
	# Custom dive behavior
	custom_dive()

func custom_dive():
	"""Override this for custom dive behavior"""
	pass

# ===== HELPER METHODS =====
func set_anchor(new_anchor: Node2D):
	"""Set the anchor this enemy follows"""
	anchor = new_anchor

func set_color(color: Color):
	"""Change enemy color"""
	enemy_color = color
	modulate = color

func set_shooting_enabled(enabled: bool):
	"""Enable or disable shooting"""
	can_shoot = enabled
	if not enabled:
		$ShootTimer.stop()
	elif is_alive and enabled:
		$ShootTimer.start()

func set_diving_enabled(enabled: bool):
	"""Enable or disable diving"""
	can_dive = enabled
	if not enabled:
		$MoveTimer.stop()
		current_speed = 0
	elif is_alive and enabled:
		$MoveTimer.start()

func is_at_full_health() -> bool:
	"""Check if enemy is at full health"""
	return current_health >= max_health

# ===== TIMER SIGNALS =====
func _on_timer_timeout():
	"""Handle movement timer (alias for backward compatibility)"""
	initiate_dive()
