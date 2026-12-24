extends Control
const GameOptions := preload("res://game_options.gd")
const TestOptions := preload("res://test_options.gd")
const MenuKeys := preload("res://menu_keys.gd")   # W/S or arrows to move, J/Space/Enter to pick

## Options screen, opened from the title screen's Options button. Two pages:
##   1. one row per GameOptions.MENU_ROWS entry
##   2. the Test menu's options, one row per TestOptions.MENU_ROWS entry
## then the PAGE button (switches page) and BACK. Changes are saved as soon as
## they're made (GameOptions / TestOptions set_on() etc).
##   "header" rows: a group title, can't be selected (page 2).
##   "toggle" rows: a checkbox, ON/OFF.
##   "number" rows: "< 6 >" - Left/Right (or clicking the arrows) changes it,
##                  select steps it up and wraps back to the minimum.
##   "compact" rows: one short line, no description (the per-type box counts).
## A row is drawn dimmed while it doesn't do anything yet: its "needs" option
## (and whatever that one needs) is off, or its "needs_off" option is on. It
## can still be changed.
## The list scrolls when it's taller than the screen; the buttons stay at the
## bottom.
##
## Keyboard: W/S or Up/Down to move, J/Space/Enter to tick a row / press a button,
##           A/D or Left/Right on a number row, or between the two buttons.
## Mouse:    click a row to tick it, BACK to leave, wheel to scroll. Drawn in
##           code like levels/test_menu.gd.

const LIST_TOP := 70.0       # baseline of the first row (before scrolling)
const ROW_HEIGHT := 36.0     # a row with a description
const COMPACT_HEIGHT := 14.0 # a one-line row
const HEADER_GAP := 7.0      # extra space above a group title
const BUTTON_W := 96.0
const BUTTON_GAP := 12.0     # between PAGE and BACK
const BUTTON_H := 18.0
const NUMBER_W := 40.0       # width of the "< 6 >" control at the right of a row

var page := 0     # 0 = GameOptions, 1 = TestOptions
var cursor := 0   # 0..rows-1, then PAGE, then BACK
var scroll := 0.0 # px the list is scrolled up
var _opened_msec := 0


var _test_rows: Array = []


func _ready() -> void:
	_test_rows = _build_test_rows()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_msec = Time.get_ticks_msec()
	resized.connect(queue_redraw)
	queue_redraw()


func _rows() -> Array:
	return GameOptions.MENU_ROWS if page == 0 else _test_rows


## TestOptions.MENU_ROWS in the same form as GameOptions.MENU_ROWS.
func _build_test_rows() -> Array:
	var rows: Array = []
	for entry in TestOptions.MENU_ROWS:
		if entry.has("header"):
			rows.append({"id": "", "name": entry["header"], "type": "header", "compact": true})
		elif entry.has("slider"):
			rows.append({"id": entry["slider"], "name": entry["name"], "type": "number",
				"min": entry.get("min", 0), "max": entry.get("max", 10), "compact": true})
		else:
			rows.append({"id": entry["id"], "name": entry["name"], "compact": true})
	return rows


# The page's options, whichever script they live in.
func _is_on(id: String) -> bool:
	return GameOptions.is_on(id) if page == 0 else TestOptions.is_on(id)


func _toggle(id: String) -> void:
	if page == 0:
		GameOptions.toggle(id)
	else:
		TestOptions.toggle(id)


func _get_int(id: String) -> int:
	return GameOptions.get_int(id) if page == 0 else TestOptions.get_value(id)


func _set_int(id: String, value: int) -> void:
	if page == 0:
		GameOptions.set_int(id, value)
	else:
		TestOptions.set_value(id, value)


func _page_index() -> int:
	return _rows().size()


func _back_index() -> int:
	return _rows().size() + 1


func _is_header(i: int) -> bool:
	return i < _rows().size() and _rows()[i].get("type", "toggle") == "header"


func _first_row() -> int:
	return 1 if _is_header(0) else 0


func _switch_page() -> void:
	page = 1 - page
	scroll = 0.0
	cursor = _page_index()   # stays on the PAGE button


func _move_cursor(step: int) -> void:
	cursor = wrapi(cursor + step, 0, _back_index() + 1)
	while _is_header(cursor):
		cursor = wrapi(cursor + step, 0, _back_index() + 1)


func _row_height(i: int) -> float:
	var h := COMPACT_HEIGHT if _rows()[i].get("compact", false) else ROW_HEIGHT
	return h + (HEADER_GAP if _is_header(i + 1) else 0.0)


func _row_offset(i: int) -> float:
	"""Baseline of row i relative to LIST_TOP, before scrolling."""
	var y := 0.0
	for j in i:
		y += _row_height(j)
	return y


func _row_y(i: int) -> float:
	return LIST_TOP + _row_offset(i) - scroll


func _row_rect(i: int) -> Rect2:
	return Rect2(8, _row_y(i) - 10.0, size.x - 16, 
		(COMPACT_HEIGHT if _rows()[i].get("compact", false) else ROW_HEIGHT) - 2.0)


func _page_rect() -> Rect2:
	return Rect2((size.x - BUTTON_GAP) / 2.0 - BUTTON_W, size.y - BUTTON_H - 6.0, BUTTON_W, BUTTON_H)


func _back_rect() -> Rect2:
	return Rect2((size.x + BUTTON_GAP) / 2.0, size.y - BUTTON_H - 6.0, BUTTON_W, BUTTON_H)


func _view_top() -> float:
	return LIST_TOP - 12.0


func _view_bottom() -> float:
	return _back_rect().position.y - 6.0


func _row_visible(i: int) -> bool:
	var r := _row_rect(i)
	return r.position.y >= _view_top() - 0.5 and r.end.y <= _view_bottom() + 0.5


func _max_scroll() -> float:
	var total := _row_offset(_rows().size())
	return maxf(total - (_view_bottom() - _view_top()), 0.0)


func _keep_cursor_visible() -> void:
	if cursor >= _rows().size():
		return
	var r := _row_rect(cursor)
	if r.position.y < _view_top():
		scroll -= _view_top() - r.position.y
	elif r.end.y > _view_bottom():
		scroll += r.end.y - _view_bottom()
	scroll = clampf(scroll, 0.0, _max_scroll())


func _is_number(i: int) -> bool:
	return i < _rows().size() and _rows()[i].get("type", "toggle") == "number"


func _row_by_id(id: String) -> Dictionary:
	for row in _rows():
		if row["id"] == id:
			return row
	return {}


func _is_live(row: Dictionary) -> bool:
	"""Does this option do anything right now? (Its "needs" chain is on and
	its "needs_off" option is off.)"""
	var needs: String = row.get("needs", "")
	if needs != "" and (not GameOptions.is_on(needs) or not _is_live(_row_by_id(needs))):
		return false
	var needs_off: String = row.get("needs_off", "")
	return needs_off == "" or not GameOptions.is_on(needs_off)


func _not_live_note(row: Dictionary) -> String:
	var needs_off: String = row.get("needs_off", "")
	if needs_off != "" and GameOptions.is_on(needs_off):
		return "(Only used with %s OFF.)" % _row_by_id(needs_off).get("name", needs_off)
	var needs: String = row.get("needs", "")
	while needs != "":
		var parent := _row_by_id(needs)
		var grand: String = parent.get("needs", "")
		if not GameOptions.is_on(needs) and (grand == "" or GameOptions.is_on(grand)):
			return "(Needs %s ON.)" % parent.get("name", needs)
		needs = grand
	return ""


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("down"):
		_move_cursor(1)
	elif event.is_action_pressed("up"):
		_move_cursor(-1)
	elif event.is_action_pressed("left") and cursor == _back_index():
		cursor = _page_index()
	elif event.is_action_pressed("right") and cursor == _page_index():
		cursor = _back_index()
	elif event.is_action_pressed("left") and _is_number(cursor):
		_step(cursor, -1, false)
	elif event.is_action_pressed("right") and _is_number(cursor):
		_step(cursor, 1, false)
	elif MenuKeys.is_confirm(event):
		if MenuKeys.too_soon(_opened_msec):
			get_viewport().set_input_as_handled()
			return
		_activate(cursor)
	elif event.is_action_pressed("ui_cancel"):
		_activate(_back_index())
	else:
		return
	if cursor == _first_row():
		scroll = 0.0
	_keep_cursor_visible()
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		scroll = clampf(scroll + COMPACT_HEIGHT * 2.0, 0.0, _max_scroll())
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		scroll = clampf(scroll - COMPACT_HEIGHT * 2.0, 0.0, _max_scroll())
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		for i in _rows().size():
			if _row_visible(i) and not _is_header(i) and _row_rect(i).has_point(p):
				cursor = i
				if _is_number(i):
					# Left half of the "< 6 >" control (or anywhere left of it
					# on the row) steps down, the right half steps up.
					_step(i, -1 if p.x < size.x - NUMBER_W / 2.0 - 8.0 else 1, false)
				else:
					_activate(i)
		if _page_rect().has_point(p):
			_activate(_page_index())
		elif _back_rect().has_point(p):
			_activate(_back_index())
	accept_event()
	queue_redraw()


func _step(index: int, delta: int, wrap: bool) -> void:
	var row: Dictionary = _rows()[index]
	var lo: int = row.get("min", 0)
	var hi: int = row.get("max", 99)
	var v := _get_int(row["id"]) + delta
	v = wrapi(v, lo, hi + 1) if wrap else clampi(v, lo, hi)
	_set_int(row["id"], v)


func _activate(index: int) -> void:
	if index < _rows().size():
		if _is_number(index):
			_step(index, 1, true)
		else:
			_toggle(_rows()[index]["id"])
	elif index == _page_index():
		_switch_page()
	else:
		GameShell.change_scene("res://levels/title_screen.tscn")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1))
	var font := ThemeDB.fallback_font
	var dim := Color(0.6, 0.65, 0.75)
	var gold := Color(1.0, 0.85, 0.35)
	var green := Color(0.4, 0.9, 0.55)
	var title := "OPTIONS  %d/2" % (page + 1)
	var ts: Vector2 = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(font, Vector2((size.x - ts.x) / 2.0, 30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.85, 0.2))
	var note := "Saved. Power-up rules apply to new runs and levels." if page == 0 \
		else "Saved. Same options as the Test menu."
	draw_string(font, Vector2(10, 46), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 6, dim)

	for i in _rows().size():
		if not _row_visible(i):
			continue
		var row: Dictionary = _rows()[i]
		var y := _row_y(i)
		if _is_header(i):
			draw_string(font, Vector2(12, y), row["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 8, dim)
			continue
		var selected := cursor == i
		var compact: bool = row.get("compact", false)
		var live := _is_live(row)
		if selected:
			draw_rect(_row_rect(i), Color(1, 1, 1, 0.08))
		var text_color := gold if selected else Color(0.85, 0.87, 0.93)
		if not live:
			text_color = text_color.darkened(0.45)
		if _is_number(i):
			var v := _get_int(row["id"])
			var lo: int = row.get("min", 0)
			var hi: int = row.get("max", 99)
			var arrow_color := (gold if selected else dim)
			if not live:
				arrow_color = arrow_color.darkened(0.45)
			var nx := size.x - NUMBER_W - 8.0
			draw_string(font, Vector2(nx, y), "<", HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
				arrow_color if v > lo else arrow_color.darkened(0.6))
			var vs := str(v)
			var vw: Vector2 = font.get_string_size(vs, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
			draw_string(font, Vector2(nx + (NUMBER_W - vw.x) / 2.0, y), vs, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
				green if live else dim.darkened(0.3))
			draw_string(font, Vector2(nx + NUMBER_W - 6.0, y), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
				arrow_color if v < hi else arrow_color.darkened(0.6))
		else:
			var box_color := gold if selected else Color(0.55, 0.6, 0.7)
			draw_rect(Rect2(12, y - 7, 7, 7), box_color, false, 1.0)
			var on := _is_on(row["id"])
			if on:
				draw_rect(Rect2(14, y - 5, 3, 3), green if live else dim, true)
			draw_string(font, Vector2(size.x - 34, y), "ON" if on else "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
				(green if live else dim.darkened(0.3)) if on else dim)
		# Compact rows are indented under the toggle they belong to.
		var name_x := 33.0 if compact and page == 0 else 25.0
		draw_string(font, Vector2(name_x, y), row["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 75 - (name_x - 25.0),
			8 if compact else 9, text_color)
		if not compact:
			var desc: String = row.get("desc", "")
			if not live:
				desc += " " + _not_live_note(row)
			draw_multiline_string(font, Vector2(25, y + 10), desc, HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 6, 3,
				dim if live else dim.darkened(0.35))

	# Scroll hints.
	if scroll > 0.5:
		draw_string(font, Vector2(size.x / 2.0 - 3, _view_top() + 2), "^", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)
	if scroll < _max_scroll() - 0.5:
		draw_string(font, Vector2(size.x / 2.0 - 3, _view_bottom() + 4), "v", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)

	_draw_button(_page_rect(), "PAGE 2 >" if page == 0 else "< PAGE 1", cursor == _page_index())
	_draw_button(_back_rect(), "BACK", cursor == _back_index())


func _draw_button(r: Rect2, text: String, selected: bool) -> void:
	var font := ThemeDB.fallback_font
	draw_rect(r, Color(0.12, 0.12, 0.06) if selected else Color(0.06, 0.07, 0.15), true)
	draw_rect(r, Color(1.0, 0.85, 0.35) if selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if selected else 1.0)
	var ls: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(r.position.x + (r.size.x - ls.x) / 2.0, r.position.y + 13), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
		Color(1.0, 0.85, 0.35) if selected else Color(0.75, 0.77, 0.85))
