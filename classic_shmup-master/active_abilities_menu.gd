extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const GameOptions := preload("res://game_options.gd")

## ABILITIES menu for the Options switch "8 active abilities"
## (GameOptions.ACTIVE_LIMIT). Lists every power-up kept for the run, each
## with a checkbox: ticked = switched on, unticked = benched (kept with its
## levels, but does nothing - see Stats "8 ACTIVE ABILITIES"). At most
## GameOptions.MAX_ACTIVE can be ticked. Changes apply right away.
##
## Opened from:
##   - the pause menu's "Abilities" button (BaseLevel._add_abilities_button())
##   - by itself, "forced", when a newly kept power-up makes it more than 8
##     on (end-of-level pick in BaseLevel, buying in the shop). Forced, DONE
##     only works once no more than 8 are on.
## Power-ups picked up during the current level aren't listed - they're
## always on until the level ends.
##
## Keyboard: W/S or Up/Down to move, J/Space/Enter to tick a row / press DONE,
##           P (pause) or Esc = DONE.
## Mouse:    click a row to tick it, DONE to close. Drawn in code like
##           test_powerup_picker.gd.
signal closed

const PANEL_W := 240.0
const ROW_HEIGHT := 13.0
const LIST_TOP := 52.0
const INFO_H := 40.0     # description box above DONE
const BUTTON_W := 96.0
const BUTTON_H := 18.0

var forced := false
var ids: Array = []      # Stats.run_powerup_ids() when opened
var cursor := 0          # 0..ids.size()-1 = rows, ids.size() = DONE
var scroll := 0          # first row shown
var _message := ""
var _opened_msec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func open(is_forced: bool = false) -> void:
	# Cover the whole screen (anchors alone don't size a Control directly
	# under a CanvasLayer).
	position = Vector2.ZERO
	size = get_viewport_rect().size
	forced = is_forced
	ids = Stats.run_powerup_ids()
	cursor = 0 if not ids.is_empty() else _done_index()
	scroll = 0
	_message = ""
	_opened_msec = Time.get_ticks_msec()
	show()
	queue_redraw()


func _done_index() -> int:
	return ids.size()


func _left() -> float:
	return (size.x - PANEL_W) / 2.0


func _visible_rows() -> int:
	var list_bottom := size.y - BUTTON_H - INFO_H - 14.0
	return maxi(int((list_bottom - LIST_TOP) / ROW_HEIGHT) + 1, 1)


func _row_y(i: int) -> float:
	return LIST_TOP + (i - scroll) * ROW_HEIGHT


func _row_rect(i: int) -> Rect2:
	return Rect2(_left() + 8, _row_y(i) - 10.0, PANEL_W - 16, ROW_HEIGHT)


func _done_rect() -> Rect2:
	return Rect2(_left() + (PANEL_W - BUTTON_W) / 2.0, size.y - BUTTON_H - 6.0, BUTTON_W, BUTTON_H)


func _is_on(i: int) -> bool:
	return not Stats.inactive_run_powerups.has(ids[i])


func _keep_cursor_visible() -> void:
	if cursor >= ids.size():
		return
	if cursor < scroll:
		scroll = cursor
	elif cursor >= scroll + _visible_rows():
		scroll = cursor - _visible_rows() + 1


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event.is_action_pressed("down"):
		cursor = wrapi(cursor + 1, 0, _done_index() + 1)
	elif event.is_action_pressed("up"):
		cursor = wrapi(cursor - 1, 0, _done_index() + 1)
	elif MenuKeys.is_confirm(event):
		if not MenuKeys.too_soon(_opened_msec, 200):
			_activate(cursor)
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if not MenuKeys.too_soon(_opened_msec, 200):
			_activate(_done_index())
	else:
		return
	_keep_cursor_visible()
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		scroll = clampi(scroll + 1, 0, maxi(ids.size() - _visible_rows(), 0))
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		scroll = maxi(scroll - 1, 0)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		for i in range(scroll, mini(scroll + _visible_rows(), ids.size())):
			if _row_rect(i).has_point(p):
				cursor = i
				_activate(i)
				break
		if _done_rect().has_point(p):
			_activate(_done_index())
	accept_event()
	queue_redraw()


func _activate(index: int) -> void:
	if index < ids.size():
		var id: String = ids[index]
		if _is_on(index):
			Stats.set_powerup_active(id, false)
			_message = ""
		elif Stats.active_run_count() >= GameOptions.MAX_ACTIVE:
			_message = "%d already on - turn one off first" % GameOptions.MAX_ACTIVE
		else:
			Stats.set_powerup_active(id, true)
			_message = ""
		return
	# DONE
	if Stats.is_over_active_limit():
		_message = "Turn off %d more first" % (Stats.active_run_count() - GameOptions.MAX_ACTIVE)
		return
	hide()
	closed.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.88))
	var font := ThemeDB.fallback_font
	var dim := Color(0.6, 0.65, 0.75)
	var x0 := _left()
	var on_count := Stats.active_run_count()
	var over := on_count > GameOptions.MAX_ACTIVE
	draw_string(font, Vector2(x0 + 10, 16), "ABILITIES", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.2))
	var count_text := "ON %d/%d" % [on_count, GameOptions.MAX_ACTIVE]
	draw_string(font, Vector2(x0 + PANEL_W - 62, 16), count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
		Color(0.95, 0.4, 0.4) if over else Color(0.4, 0.9, 0.55))
	var sub := "Too many on! Turn off %d to continue." % (on_count - GameOptions.MAX_ACTIVE) if over \
		else "Tick the abilities to use. Unticked ones are kept but do nothing."
	draw_string(font, Vector2(x0 + 10, 28), sub, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 6,
		Color(0.95, 0.4, 0.4) if over else dim)
	if _message != "":
		draw_string(font, Vector2(x0 + 10, 38), _message, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 6, Color(1.0, 0.85, 0.35))

	if ids.is_empty():
		draw_string(font, Vector2(x0 + 10, LIST_TOP), "No power-ups kept for this run yet.", HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 7, dim)
	for i in range(scroll, mini(scroll + _visible_rows(), ids.size())):
		var id: String = ids[i]
		var powerup := PlayerPowerUps.get_powerup_by_id(id)
		var y := _row_y(i)
		var selected := cursor == i
		var on := _is_on(i)
		var accent := PlayerPowerUps.get_accent_color_for_powerup_id(id)
		if selected:
			draw_rect(_row_rect(i), Color(1, 1, 1, 0.08))
		var box_color := Color(1.0, 0.85, 0.35) if selected else accent.darkened(0.2)
		draw_rect(Rect2(x0 + 12, y - 7, 7, 7), box_color, false, 1.0)
		if on:
			draw_rect(Rect2(x0 + 14, y - 5, 3, 3), Color(0.4, 0.9, 0.55), true)
		var text_color := Color(1.0, 0.85, 0.35) if selected else (Color(0.85, 0.87, 0.93) if on else dim.darkened(0.2))
		draw_string(font, Vector2(x0 + 25, y), powerup.get("name", id), HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 95, 8, text_color)
		var lv := Stats.get_run_powerup_level(id)
		draw_string(font, Vector2(x0 + PANEL_W - 68, y), "LV %d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, PlayerPowerUps.level_color(lv))
		draw_string(font, Vector2(x0 + PANEL_W - 38, y), "ON" if on else "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 7,
			Color(0.4, 0.9, 0.55) if on else dim)
	# Scroll hints.
	if scroll > 0:
		draw_string(font, Vector2(x0 + PANEL_W / 2.0 - 4, LIST_TOP - 11), "^", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)
	if scroll + _visible_rows() < ids.size():
		draw_string(font, Vector2(x0 + PANEL_W / 2.0 - 4, _row_y(scroll + _visible_rows()) + 1), "v", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)

	# Description of the highlighted one.
	var info_top := _done_rect().position.y - INFO_H - 4.0
	draw_rect(Rect2(x0 + 8, info_top, PANEL_W - 16, INFO_H), Color(1, 1, 1, 0.04), true)
	if cursor < ids.size():
		var hid: String = ids[cursor]
		var hp := PlayerPowerUps.get_powerup_by_id(hid)
		var summary := PlayerPowerUps.get_level_summary(hp, Stats.get_run_powerup_level(hid))
		var text: String = String(hp.get("description", ""))
		if summary != "":
			text += "  (" + summary + ")"
		draw_multiline_string(font, Vector2(x0 + 12, info_top + 9), text, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 24, 6, 5, Color(0.8, 0.82, 0.9))

	var r := _done_rect()
	var done_selected := cursor == _done_index()
	var accent_done := Color(0.95, 0.4, 0.4) if over else Color(0.4, 0.85, 0.55)
	draw_rect(r, Color(0.12, 0.12, 0.06) if done_selected else Color(0.06, 0.07, 0.15), true)
	draw_rect(r, accent_done if done_selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if done_selected else 1.0)
	var label := "> DONE <" if done_selected else "DONE"
	var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(r.position.x + (r.size.x - ts.x) / 2.0, r.position.y + 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
		accent_done if done_selected else Color(0.75, 0.77, 0.85))
