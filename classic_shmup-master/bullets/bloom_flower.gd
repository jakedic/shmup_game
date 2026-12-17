# bloom_flower.gd
#
# A small friendly flower left behind by the white power-ups Rebirth
# Budding (where an enemy died), Jumping Bloom (where you jumped) and Bubble
# Bloom (where a bubble bounced off you). It's a smaller copy of the flower
# enemy's art that spins in place, charges up (red aiming line), then fires
# one laser straight up - the same beam as the flower form
# (bullets/player_laser_beam.gd), so it stops at the first enemy it hits.
# Then it shrinks away.
#
# Spawn a group with player/player_seed_powers.gd spawn_flowers(): 1 flower,
# 2 side by side, or 3 in a triangle.
extends Node2D

const LaserBeam := preload("res://bullets/player_laser_beam.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")
const FLOWER_TEXTURE := preload("res://Art assets/Player assets and transformations/Flower.png")
const FLOWER_REGION := Rect2(1010, 627, 807, 805)   # same crop as the flower enemy

const ART_SCALE := 0.018          # the flower enemy is 0.0279 - this is about 2/3 its size
const APPEAR_TIME := 0.15
const CHARGE_TIME := 0.9          # same as the flower enemy (Speedy Synthesis shortens it)
const LASER_TIME := 0.6
const DAMAGE_INTERVAL := 0.15
const DAMAGE_PER_HIT := 0.5           # per hit (every 0.15s), averaged - 1, 0, 1, 0... (was 1 - 2026-12-17)
const SPIN_DEG := 240.0           # spin while waiting, degrees/second
const CHARGE_SPIN_DEG := 1080.0   # spin it winds up to by the moment it fires
const VANISH_TIME := 0.25

enum BloomStage { CHARGING, FIRING, VANISHING }

var _stage := BloomStage.CHARGING
var _t := 0.0
var _charge_time := CHARGE_TIME
var _spin_dir := 1.0
var _sprite: Sprite2D
var _beam   # bullets/player_laser_beam.gd (untyped so its own methods can be called)
# The ability that made this flower (Battle Buds / Bouncing Bloom / Bubble
# Bloom), set before it's added - its Speedy Synthesis alteration speeds the charge.
var source_id := ""
var _laser_time := LASER_TIME


func _ready() -> void:
	z_index = 1
	_spin_dir = 1.0 if randf() < 0.5 else -1.0
	_sprite = Sprite2D.new()
	_sprite.texture = FLOWER_TEXTURE
	_sprite.region_enabled = true
	_sprite.region_rect = FLOWER_REGION
	_sprite.scale = Vector2.ZERO
	_sprite.rotation = randf() * TAU
	add_child(_sprite)
	var tw := create_tween()
	tw.tween_property(_sprite, "scale", Vector2.ONE * ART_SCALE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var charge_mult = Stats.get_stat("seed", "laser_charge_mult")
	_charge_time = CHARGE_TIME * clampf(float(charge_mult) if charge_mult != null else 1.0, 0.1, 1.0)
	_charge_time = minf(_charge_time, CHARGE_TIME * PowerAlterations.value(source_id, "speedy_synthesis", 1.0))

	_beam = LaserBeam.new()
	_beam.setup_on(self, 0.0)
	_beam.damage_per_tick = DAMAGE_PER_HIT
	_beam.damage_key = "bloom_flower_laser"
	_beam.source_id = source_id
	_laser_time = LASER_TIME * PowerAlterations.value(source_id, "long_lasting_laser", 1.0)   # Long Lasting Laser
	GameShell.game_root().add_child.call_deferred(_beam)


func _process(delta: float) -> void:
	_t += delta
	match _stage:
		BloomStage.CHARGING:
			var k := clampf(_t / maxf(_charge_time, 0.01), 0.0, 1.0)
			_sprite.rotation += deg_to_rad(lerpf(SPIN_DEG, CHARGE_SPIN_DEG, k * k)) * _spin_dir * delta
			if _t >= _charge_time:
				_t = 0.0
				_stage = BloomStage.FIRING
				if is_instance_valid(_beam):
					_beam.fire(_laser_time, DAMAGE_INTERVAL)
		BloomStage.FIRING:
			_sprite.rotation += deg_to_rad(CHARGE_SPIN_DEG) * _spin_dir * delta
			if _t >= _laser_time:
				_t = 0.0
				_stage = BloomStage.VANISHING
				var tw := create_tween()
				tw.tween_property(_sprite, "scale", Vector2.ZERO, VANISH_TIME)
				tw.tween_callback(queue_free)
		BloomStage.VANISHING:
			_sprite.rotation += deg_to_rad(SPIN_DEG) * _spin_dir * delta


func _exit_tree() -> void:
	if is_instance_valid(_beam):
		_beam.queue_free()
