extends Control
const GameOptions := preload("res://game_options.gd")
const MenuKeys := preload("res://menu_keys.gd")   # W/S or arrows to move, J/Space/Enter to pick

## Options screen, opened from the title screen's Options button. One
## checkbox per GameOptions.MENU_ROWS entry, then BACK. Changes are saved as
## soon as they're made (GameOptions.set_on()).
##
## Keyboard: W/S or Up/Down to move, J/Space/Enter to tick a row / press BACK.
## Mouse:    click a row to tick it, BACK to leave. Drawn in code like
##           levels/test_menu.gd.

const LIST_TOP := 70.0
const ROW_HEIGHT := 40.0
const BUTTON_W := 96.0
const BUTTON_H := 18.0

var cursor := 0   # 0..rows-1, then BACK
var _opened_msec := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_msec = Time.get_ticks_msec()
	resized.connect(queue_redraw)
	queue_redraw()


func _rows() -> Array:
	return GameOptions.MENU_ROWS


func _back_index() -> int:
	return _rows().size()


func _row_rect(i: int) -> Rect2:
	return Rect2(8, LIST_TOP + i * ROW_HEIGHT - 12.0, size.x - 16, ROW_HEIGHT - 4.0)


func _back_rect() -> Rect2:
	return Rect2((size.x - BUTTON_W) / 2.0, LIST_TOP + _rows().size() * ROW_HEIGHT + 6.0, BUTTON_W, BUTTON_H)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("down"):
		cursor = wrapi(cursor + 1, 0, _back_index() + 1)
	elif event.is_action_pressed("up"):
		cursor = wrapi(cursor - 1, 0, _back_index() + 1)
	elif MenuKeys.is_confirm(event):
		if MenuKeys.too_soon(_opened_msec):
			get_viewport().set_input_as_handled()
			return
		_activate(cursor)
	elif event.is_action_pressed("ui_cancel"):
		_activate(_back_index())
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var p: Vector2 = event.position
	for i in _rows().size():
		if _row_rect(i).has_point(p):
			cursor = i
			_activate(i)
	if _back_rect().has_point(p):
		_activate(_back_index())
	accept_event()
	queue_redraw()


func _activate(index: int) -> void:
	if index < _rows().size():
		GameOptions.toggle(_rows()[index]["id"])
	else:
		GameShell.change_scene("res://levels/title_screen.tscn")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1))
	var font := ThemeDB.fallback_font
	var dim := Color(0.6, 0.65, 0.75)
	var title := "OPTIONS"
	var ts: Vector2 = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(font, Vector2((size.x - ts.x) / 2.0, 30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.85, 0.2))
	draw_string(font, Vector2(10, 46), "Power-up rules (saved, apply to new runs and levels)", HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 6, dim)

	for i in _rows().size():
		var row: Dictionary = _rows()[i]
		var y := LIST_TOP + i * ROW_HEIGHT
		var selected := cursor == i
		if selected:
			draw_rect(_row_rect(i), Color(1, 1, 1, 0.08))
		var box_color := Color(1.0, 0.85, 0.35) if selected else Color(0.55, 0.6, 0.7)
		draw_rect(Rect2(12, y - 7, 7, 7), box_color, false, 1.0)
		var on := GameOptions.is_on(row["id"])
		if on:
			draw_rect(Rect2(14, y - 5, 3, 3), Color(0.4, 0.9, 0.55), true)
		var text_color := Color(1.0, 0.85, 0.35) if selected else Color(0.85, 0.87, 0.93)
		draw_string(font, Vector2(25, y), row["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 70, 9, text_color)
		draw_string(font, Vector2(size.x - 34, y), "ON" if on else "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
			Color(0.4, 0.9, 0.55) if on else dim)
		draw_multiline_string(font, Vector2(25, y + 10), row["desc"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 6, -1, dim)

	var r := _back_rect()
	var back_selected := cursor == _back_index()
	draw_rect(r, Color(0.12, 0.12, 0.06) if back_selected else Color(0.06, 0.07, 0.15), true)
	draw_rect(r, Color(0.7, 0.72, 0.8) if back_selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if back_selected else 1.0)
	var label := "> BACK <" if back_selected else "BACK"
	var ls: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(r.position.x + (r.size.x - ls.x) / 2.0, r.position.y + 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.77, 0.85))
