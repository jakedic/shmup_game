extends Node2D

## Honeycombs - the orange power-ups' little shields (see "ORANGE
## POWER-UPS" in player/player_powerups.gd). Each one is an orange hexagon
## that slowly circles the ship. The next time the player would take damage,
## one honeycomb breaks instead and the hit does nothing (PlayerHealth
## .take_damage() calls try_block_hit()). Each lasts its own time (20s x the
## power-up multipliers - PlayerHoneyPowers.grant_comb()) and blinks for its
## last BLINK_TIME seconds before it disappears.
##
## Up to MAX_COMBS at once (+ Stats "honey"/"comb_extra_capacity" from
## Architectural Integrity). Getting another one while full replaces the
## one with the least time left.
##
## Honey Stockpile: while at least one honeycomb is held, every sticky enemy
## killed adds honey (add_stockpile_kill()). The honey shows filling up the
## honeycombs; at STOCKPILE_KILLS it's full and the player permanently gains
## Stats "honey"/"stockpile_health" max health (a run modifier - it lasts
## the rest of the run, and is added straight onto current health too), then
## it empties and starts over. The honey stays when a honeycomb breaks.
##
## One of these is created on the player the first time it's needed (a
## child named "Honeycombs", drawn in screen space via top_level so the
## player's own scale doesn't shrink it). Use the static helpers - they
## take the player.

## Power alterations (player/power_alterations.gd) on the comb ability that
## made a honeycomb (each comb remembers its "source"): Architectural
## Integrity makes that ability's combs last longer and, while any ability
## has it, lets you hold one more; Syrup Stockpile makes sticky kills fill
## honey while you hold one of that ability's combs.

const PowerAlterations := preload("res://player/power_alterations.gd")
const NODE_NAME := "Honeycombs"
const MAX_COMBS := 3
const STOCKPILE_KILLS := 5

# --- Look ---
const ORBIT_RADIUS := 15.0       # px from the ship
const ORBIT_SPEED := 1.4         # radians/second
const HEX_RADIUS := 4.0
const COMB_COLOR := Color(1.0, 0.62, 0.1, 0.95)
const EDGE_COLOR := Color(0.55, 0.28, 0.02, 1.0)
const HONEY_COLOR := Color(1.0, 0.85, 0.3, 1.0)
const BLINK_TIME := 3.0          # seconds - blinks before running out
const BLINK_INTERVAL := 0.12
const HIT_SAFE_TIME := 0.5       # untouchable this long after a honeycomb takes a hit

var combs: Array = []            # each: {"time_left": float, "source": power-up id or ""}
var stockpile: int = 0           # sticky kills stored so far (Honey Stockpile)
var _angle := 0.0
var _t := 0.0
var _player: Node2D = null


static func get_for(player: Node2D, create: bool = true):
	"""This player's honeycomb node (made if needed and `create`), or null."""
	var node = player.get_node_or_null(NODE_NAME)
	if node == null and create:
		node = load("res://player/player_honeycombs.gd").new()
		node.name = NODE_NAME
		player.add_child(node)
	return node


static func add_comb(player: Node2D, duration: float, source: String = "") -> void:
	var node = get_for(player)
	node.add(duration, source)


static func try_block_hit(player: Node2D) -> bool:
	"""Break one honeycomb instead of taking a hit. False if there are none."""
	var node = get_for(player, false)
	return node != null and node.block_hit()


static func add_stockpile_kill(player: Node2D) -> void:
	var node = get_for(player, false)
	if node:
		node.stockpile_kill()


static func damage_reduction(player: Node2D) -> float:
	"""Cloaking Comb (alteration): share of damage taken off - its value for
	each honeycomb held whose ability has it."""
	var node = get_for(player, false)
	if node == null:
		return 0.0
	var total := 0.0
	for c in node.combs:
		total += PowerAlterations.value(String(c.get("source", "")), "cloaking_comb", 0.0)
	return total


static func max_combs() -> int:
	var extra := int(Stats.get_stat("honey", "comb_extra_capacity"))
	# Architectural Integrity as an alteration: +1 while any ability has it.
	if extra <= 0 and PowerAlterations.any_ability_has("architectural_integrity") > 0.0:
		extra = 1
	return MAX_COMBS + extra


func _ready() -> void:
	_player = get_parent() as Node2D
	top_level = true
	z_as_relative = false
	z_index = 11   # just above the player (Player.PLAYER_Z_INDEX)


func add(duration: float, source: String = "") -> void:
	if duration <= 0.0:
		return
	if combs.size() >= max_combs():
		# Full - replace the one closest to running out (if the new one lasts longer).
		var weakest := 0
		for i in combs.size():
			if combs[i]["time_left"] < combs[weakest]["time_left"]:
				weakest = i
		if combs[weakest]["time_left"] >= duration:
			return
		combs.remove_at(weakest)
	combs.append({"time_left": duration, "source": source})


func block_hit() -> bool:
	if combs.is_empty():
		return false
	# The one closest to running out breaks first.
	var weakest := 0
	for i in combs.size():
		if combs[i]["time_left"] < combs[weakest]["time_left"]:
			weakest = i
	var pos := global_position + _comb_position(weakest)
	combs.remove_at(weakest)
	_spawn_break_effect(pos)
	# Brief safety so one burst of bullets can't break every honeycomb at
	# once. (Loaded at runtime - player_health.gd preloads this script.)
	if is_instance_valid(_player) and "is_charge_invincible" in _player:
		load("res://player/player_health.gd").grant_intangible(_player, HIT_SAFE_TIME)
	return true


func _stockpile_health() -> float:
	"""Max health a full stockpile gives right now: the old power-up (any
	honeycomb counts), or Syrup Stockpile on the ability behind a honeycomb
	you're holding. 0 = no honey is being stored."""
	if combs.is_empty():
		return 0.0
	var health: float = float(Stats.get_stat("honey", "stockpile_health"))
	for c in combs:
		health = maxf(health, PowerAlterations.value(String(c.get("source", "")), "syrup_stockpile", 0.0))
	return health


func stockpile_kill() -> void:
	var health := _stockpile_health()
	if health <= 0.0:
		return   # honey can only be stored while holding a (qualifying) honeycomb
	stockpile += 1
	if stockpile < STOCKPILE_KILLS:
		return
	stockpile = 0
	if health > 0.0:
		# Flat max health for the rest of the run - player.gd
		# _sync_max_health() adds it straight onto current health too.
		var mod_name := "honey_stockpile_%d" % Time.get_ticks_usec()
		Stats.add_run_modifier(mod_name, {"player": {"max_shield": {"op": "add", "value": health}}})
		_spawn_break_effect(global_position, HONEY_COLOR)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	global_position = _player.global_position
	visible = _player.visible
	_t += delta
	_angle = fmod(_angle + ORBIT_SPEED * delta, TAU)
	for i in range(combs.size() - 1, -1, -1):
		combs[i]["time_left"] -= delta
		if combs[i]["time_left"] <= 0.0:
			combs.remove_at(i)
	queue_redraw()


func _comb_position(i: int) -> Vector2:
	var n := maxi(combs.size(), 1)
	return Vector2.RIGHT.rotated(_angle + TAU * float(i) / n) * ORBIT_RADIUS


func _draw() -> void:
	var fill := float(stockpile) / STOCKPILE_KILLS
	for i in combs.size():
		var left: float = combs[i]["time_left"]
		if left < BLINK_TIME and fmod(_t, BLINK_INTERVAL * 2.0) < BLINK_INTERVAL:
			continue
		var c := _comb_position(i)
		var pts := _hexagon(c, HEX_RADIUS)
		draw_colored_polygon(pts, COMB_COLOR)
		# Honey Stockpile: honey level inside, bottom up.
		if fill > 0.0:
			var top_y := c.y + HEX_RADIUS - fill * HEX_RADIUS * 2.0
			var level := PackedVector2Array([Vector2(c.x - 10, top_y), Vector2(c.x + 10, top_y),
				Vector2(c.x + 10, c.y + 10), Vector2(c.x - 10, c.y + 10)])
			for honey in Geometry2D.intersect_polygons(_hexagon(c, HEX_RADIUS - 1.0), level):
				if honey.size() >= 3:
					draw_colored_polygon(honey, HONEY_COLOR)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, EDGE_COLOR, 1.0)


func _hexagon(center: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 6:
		pts.append(center + Vector2.RIGHT.rotated(PI / 6.0 + TAU * k / 6.0) * r)
	return pts


func _spawn_break_effect(global_pos: Vector2, color: Color = COMB_COLOR) -> void:
	"""A few shards flying out and fading, at global_pos."""
	var fx := CombShards.new()
	fx.color = color
	GameShell.game_root().add_child(fx)
	fx.global_position = global_pos


class CombShards extends Node2D:
	var color := Color.ORANGE
	var _t := 0.0
	const LIFE := 0.35

	func _ready() -> void:
		z_index = 11

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / LIFE
		var c := Color(color, color.a * (1.0 - k))
		for i in 6:
			var dir := Vector2.RIGHT.rotated(TAU * i / 6.0)
			draw_circle(dir * (3.0 + 10.0 * k), 1.5 * (1.0 - k) + 0.3, c)
