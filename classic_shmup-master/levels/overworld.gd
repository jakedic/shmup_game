extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const MAP_PAUSE_MENU_SCRIPT := preload("res://map_pause_menu.gd")   # P: Continue / Abilities / Quit

# Space-themed overworld map. Draws the planet map tracked by GameProgress
# (autoload) and lets the player pick where to go next: the arrow keys /
# WASD move the highlight to the nearest available planet in that direction,
# and select (J / Space / Enter) travels there.

const NODE_RADIUS := 9.0
const MAP_WIDTH := 240.0
const MAP_HEIGHT := 320.0
const TOP_MARGIN := 34.0
const BOTTOM_MARGIN := 34.0
const STAR_COUNT := 40

# x position for each slot in a 3-node layer (1st/2nd/3rd node left to right)
const LAYER_X := {
	1: 46.0,
	2: 120.0,
	3: 194.0,
}

var cursor_index: int = 0
var available: Array = []
var pulse_time: float = 0.0
var showing_victory: bool = false
var stars: Array = []

@onready var victory_label: Label = $VictoryLabel


var _pause_menu: Control   # map_pause_menu.gd, opened with P


func _ready() -> void:
	victory_label.hide()
	_pause_menu = MAP_PAUSE_MENU_SCRIPT.new()
	add_child(_pause_menu)
	_pause_menu.closed.connect(func(): _opened_msec = Time.get_ticks_msec())

	stars.clear()
	for i in range(STAR_COUNT):
		stars.append(Vector2(randf() * MAP_WIDTH, randf() * MAP_HEIGHT))

	if GameProgress.has_won_run():
		_show_victory()
		return

	available = GameProgress.get_available_nodes()
	# Top-to-bottom, left-to-right, so the highlight starts on the top-left
	# choice.
	available.sort_custom(func(a, b):
		var pa := _node_position(a)
		var pb := _node_position(b)
		return pa.y < pb.y or (is_equal_approx(pa.y, pb.y) and pa.x < pb.x))
	cursor_index = 0
	set_process(true)


func _show_victory() -> void:
	showing_victory = true
	victory_label.show()
	queue_redraw()
	await get_tree().create_timer(2.5).timeout
	GameProgress.reset_run()
	GameShell.change_scene("res://levels/title_screen.tscn")


func _process(delta: float) -> void:
	pulse_time += delta
	queue_redraw()


var _opened_msec := Time.get_ticks_msec()   # see MenuKeys.too_soon()


func _input(event: InputEvent) -> void:
	if showing_victory:
		return
	if _pause_menu and _pause_menu.visible:
		return   # the pause menu handles its own keys
	if event.is_action_pressed("pause"):
		_pause_menu.open()
		get_viewport().set_input_as_handled()
		return

	if available.size() > 1:
		var dir := Vector2.ZERO
		if event.is_action_pressed("right"):
			dir = Vector2.RIGHT
		elif event.is_action_pressed("left"):
			dir = Vector2.LEFT
		elif event.is_action_pressed("down"):
			dir = Vector2.DOWN
		elif event.is_action_pressed("up"):
			dir = Vector2.UP
		if dir != Vector2.ZERO:
			_move_cursor(dir)

	if MenuKeys.is_confirm(event) and available.size() > 0 and not MenuKeys.too_soon(_opened_msec):
		var chosen_id: int = available[cursor_index]
		set_process(false)
		GameProgress.select_and_play(chosen_id)


func _move_cursor(dir: Vector2) -> void:
	"""Highlight the closest available planet in direction `dir` from the
	highlighted one (favoring ones straight that way). Nothing that way ->
	stays put."""
	var from := _node_position(available[cursor_index])
	var best := -1
	var best_score := INF
	for i in range(available.size()):
		if i == cursor_index:
			continue
		var delta := _node_position(available[i]) - from
		var along := delta.dot(dir)
		if along <= 0.5:
			continue
		var sideways := absf(delta.cross(dir))
		var score := along + sideways * 2.0
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		cursor_index = best


# ---------- Layout ----------

func _node_position(node_id: int) -> Vector2:
	var layer := GameProgress.get_layer_of(node_id)
	var layer_nodes: Array = GameProgress.LAYERS[layer]
	var layer_span := MAP_HEIGHT - TOP_MARGIN - BOTTOM_MARGIN
	var y := TOP_MARGIN + layer * (layer_span / float(GameProgress.LAYERS.size() - 1))

	var x: float
	if layer_nodes.size() == 1:
		x = MAP_WIDTH / 2.0
	else:
		x = LAYER_X[layer_nodes.find(node_id) + 1]

	return Vector2(x, y)


# ---------- Drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1))

	for star in stars:
		draw_circle(star, 1.0, Color(1, 1, 1, 0.5))

	if showing_victory:
		return

	# Each connection once (lower id -> higher id).
	for node_id in GameProgress.all_nodes():
		for other_id in GameProgress.get_neighbors(node_id):
			if other_id > node_id:
				_draw_edge(node_id, other_id)

	for node_id in GameProgress.all_nodes():
		_draw_node(node_id)
	if not GameProgress.shops_open():
		for node_id in GameProgress.SHOP_NODES:
			_draw_closed_shop(_node_position(node_id))

	if GameProgress.shops_open():
		_draw_currency()


func _draw_currency() -> void:
	"""Small readout of the player's shop currency (see stats.gd) in the
	top-left corner, so it's visible before deciding whether to head for a
	shop node (see GameProgress.is_shop_node())."""
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(8, 14), "$ %d" % Stats.currency, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.85, 0.35))


func _draw_edge(from_id: int, to_id: int) -> void:
	var from_pos := _node_position(from_id)
	var to_pos := _node_position(to_id)

	var here: int = GameProgress.current_node_id
	var is_choice := (from_id == here and available.has(to_id)) or (to_id == here and available.has(from_id))
	var is_travelled := _is_travelled_edge(from_id, to_id)

	var color := Color(0.35, 0.37, 0.5, 0.45)
	var width := 1.0

	if is_travelled:
		color = Color(0.4, 0.85, 0.55, 0.9)
		width = 2.0
	elif is_choice:
		var pulse := 0.6 + 0.4 * sin(pulse_time * 4.0)
		color = Color(1.0, 0.85, 0.35, pulse)
		width = 2.0

	draw_line(from_pos, to_pos, color, width)


func _is_travelled_edge(from_id: int, to_id: int) -> bool:
	var history: Array = GameProgress.path_history
	for i in range(history.size() - 1):
		if (history[i] == from_id and history[i + 1] == to_id) \
				or (history[i] == to_id and history[i + 1] == from_id):
			return true
	return false


func _draw_node(node_id: int) -> void:
	var pos := _node_position(node_id)
	var reached: bool = GameProgress.path_history.has(node_id)
	var is_available: bool = available.has(node_id)
	var is_selected: bool = is_available and available.size() > 0 and available[cursor_index] == node_id
	var is_shop: bool = GameProgress.is_shop_node(node_id)

	var color := Color(0.4, 0.42, 0.55, 1.0) # locked / not yet reachable
	var radius := NODE_RADIUS

	if reached:
		color = Color(0.35, 0.8, 0.5, 1.0)
	if is_available:
		color = Color(0.95, 0.75, 0.3, 1.0)
	if is_selected:
		var pulse := 6.0 + 2.0 * sin(pulse_time * 6.0)
		radius = NODE_RADIUS + pulse
		draw_circle(pos, radius + 3.0, Color(1, 1, 1, 0.35))

	if is_shop:
		_draw_shop_node(pos, radius, color)
	else:
		draw_circle(pos, radius, color)
		draw_arc(pos, radius, 0, TAU, 24, Color(0, 0, 0, 0.4), 1.5, true)


func _draw_closed_shop(pos: Vector2) -> void:
	"""A shop before it opens (GameProgress.shops_open()): a dim diamond with a
	padlock. No lines go to it and it can't be picked."""
	var r := NODE_RADIUS + 3.0
	var points := PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r), pos + Vector2(-r, 0)])
	draw_colored_polygon(points, Color(0.13, 0.14, 0.2))
	points.append(points[0])
	draw_polyline(points, Color(0.35, 0.37, 0.5), 1.0, true)
	var lock := Color(0.6, 0.62, 0.72)
	draw_rect(Rect2(pos + Vector2(-3.5, -1.0), Vector2(7.0, 5.0)), lock, true)
	draw_arc(pos + Vector2(0, -1.0), 2.2, PI, TAU, 10, lock, 1.2, true)
	var font := ThemeDB.fallback_font
	var text := "CLOSED"
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
	draw_string(font, pos + Vector2(-w * 0.5, r + 8.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(0.6, 0.62, 0.72))


func _draw_shop_node(pos: Vector2, radius: float, color: Color) -> void:
	"""Shop nodes (see GameProgress.is_shop_node()) are drawn as a diamond
	with a "$" glyph instead of a plain planet circle, so they read as a
	different kind of stop on the map at a glance - state (locked/available/
	reached/selected) still comes through via `color`/`radius`, same as
	_draw_node() computes for every other node."""
	var points := PackedVector2Array([
		pos + Vector2(0, -radius),
		pos + Vector2(radius, 0),
		pos + Vector2(0, radius),
		pos + Vector2(-radius, 0),
	])
	draw_colored_polygon(points, color)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(0, 0, 0, 0.4), 1.5, true)

	var font := ThemeDB.fallback_font
	var font_size := int(max(6.0, radius))
	var label := "$"
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, pos - text_size / 2.0 + Vector2(0, text_size.y * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.75))
