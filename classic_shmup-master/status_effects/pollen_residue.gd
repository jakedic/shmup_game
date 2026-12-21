# pollen_residue.gd
## A patch of pollen left on the field when the yellow form's fully charged
## shot flies through one of its own pollen puffs (see
## bullets/bullet_pollen_puff.gd - _burst()).
##
## Any enemy that passes through the patch becomes pollinated (no roll -
## changed from a 50% chance on 2026-12-11). Residue pollination lasts until
## the enemy dies, so it also turns a timed pollination from Secondary Shot:
## Pollen into a lasting one. The patch lasts DURATION seconds,
## fading out over the last FADE_TIME, then disappears.
##
## Also left by the Pollen Trail (player/player_pollen_trail.gd) and Pollen
## Pop (bubble.gd create_pop_damage()) power-ups and Cross-Pollination.
## Whoever spawns one can set `radius` and `duration` BEFORE adding it to the
## tree; otherwise RADIUS / DURATION are used.
##
## Loaded with preload() rather than a class_name, so nothing else needs to
## know about it.
extends Node2D

const PowerAlterations := preload("res://player/power_alterations.gd")

const RADIUS := 26.0
const DURATION := 2.5
const FADE_TIME := 0.5
const COLOR := Color(1.0, 0.85, 0.2)
const SPECK_COUNT := 22

var radius := RADIUS
var duration := DURATION
var show_outline := true   # the trail turns this off so it reads as one smear, not a chain of rings
# The ability (power-up id) that left this patch, for power alterations
# (player/power_alterations.gd) - e.g. Residue Refuge only counts its own
# ability's residue. Enemies it pollinates carry it as their "source".
var source_id := ""
var _t := 0.0
# Pervasive Powder on the ability that left this patch: enemies inside move
# this much slower (by its level). 1.0 = no slow.
const PERVASIVE_SLOW_MULTS := [0.9, 0.8, 0.75]   # 10% / 20% / 25% slower
var _slow_mult := 1.0
var _rolled := {}          # enemy instance id -> true (each enemy is checked once per patch)
var _specks: Array = []    # [Vector2 offset, float size] for the drawing


func _ready() -> void:
	# Pollen Haven (player/player_pollen_haven.gd) finds patches by group.
	add_to_group("pollen_residue")
	var lv := PowerAlterations.level(source_id, "pervasive_powder")
	if lv > 0:
		_slow_mult = float(PERVASIVE_SLOW_MULTS[clampi(lv, 1, 3) - 1])
	# Bigger patches get more specks so they look as dense as small ones.
	var count := maxi(int(SPECK_COUNT * (radius / RADIUS) * (radius / RADIUS)), 6)
	for i in mini(count, 200):
		var ang := randf() * TAU
		var dist := sqrt(randf()) * radius
		_specks.append([Vector2(cos(ang), sin(ang)) * dist, randf_range(0.8, 1.8)])


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		if "is_alive" in enemy and not enemy.is_alive:
			continue
		if global_position.distance_to(enemy.global_position) > radius:
			continue
		if _slow_mult < 1.0 and enemy.has_method("apply_temp_slow"):
			enemy.apply_temp_slow("pollen_residue", _slow_mult)   # Pervasive Powder
		var id := enemy.get_instance_id()
		if _rolled.has(id):
			continue
		_rolled[id] = true
		if not enemy.has_method("apply_status_effect") or not enemy.has_method("has_status_effect"):
			continue
		enemy.apply_status_effect(StatusEffects.POLLINATED, {"source": source_id} if source_id != "" else {})
	queue_redraw()


func _draw() -> void:
	var fade := clampf((duration - _t) / FADE_TIME, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius, Color(COLOR, 0.12 * fade))
	if show_outline:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(COLOR, 0.3 * fade), 1.0)
	for s in _specks:
		# Gentle twinkle so it reads as drifting pollen, not a flat decal.
		var tw := 0.6 + 0.4 * sin(_t * 4.0 + s[0].x)
		draw_circle(s[0], s[1], Color(COLOR, 0.75 * fade * tw))
