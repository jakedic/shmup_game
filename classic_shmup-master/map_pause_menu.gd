extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const GameOptions := preload("res://game_options.gd")
const Upgrades := preload("res://upgrades.gd")
const ACTIVE_ABILITIES_MENU_SCRIPT := preload("res://active_abilities_menu.gd")

## Pause menu for the screens between levels - the overworld map
## (levels/overworld.gd) and the shop (levels/shop.gd). Those screens add one
## of these as a child and open() it when "pause" (P) is pressed. Buttons:
##   CONTINUE   - close it
##   ABILITIES  - the Abilities menu (active_abilities_menu.gd); only with the
##                Options switch "Limit active abilities" on, and once
##                power-ups can be kept (upgrades.gd BUBBLES)
##   QUIT       - back to the title screen (same as quitting from a level's
##                pause menu)
##
## Keyboard: W/S or Up/Down to move, J/Space/Enter to press, P / Esc = CONTINUE.
## Mouse:    click a button. Drawn in code like the other menus.
signal closed

const PANEL_W := 150.0
const BUTTON_W := 110.0
const BUTTON_H := 20.0
const BUTTON_GAP := 8.0

var cursor := 0
var _abilities_menu: Control
var _opened_msec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()
	_abilities_menu = ACTIVE_ABILITIES_MENU_SCRIPT.new()
	GameShell.add_overlay(_abilities_menu, self)
	_abilities_menu.closed.connect(_on_abilities_closed)


func open() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	cursor = 0
	_opened_msec = Time.get_ticks_msec()
	show()
	queue_redraw()


func _labels() -> Array:
	var out := ["CONTINUE"]
	if GameOptions.is_on(GameOptions.ACTIVE_LIMIT) and Upgrades.ability_unlocked(Upgrades.BUBBLES):
		out.append("ABILITIES")
	out.append("QUIT")
	return out


func _button_rect(i: int) -> Rect2:
	var n := _labels().size()
	var total := n * BUTTON_H + (n - 1) * BUTTON_GAP
	var top := (size.y - total) / 2.0 + 10.0
	return Rect2((size.x - BUTTON_W) / 2.0, top + i * (BUTTON_H + BUTTON_GAP), BUTTON_W, BUTTON_H)


func _input(event: InputEvent) -> void:
	if not visible or _abilities_menu.visible:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var n := _labels().size()
	if event.is_action_pressed("down"):
		cursor = wrapi(cursor + 1, 0, n)
	elif event.is_action_pressed("up"):
		cursor = wrapi(cursor - 1, 0, n)
	elif MenuKeys.is_confirm(event):
		if not MenuKeys.too_soon(_opened_msec, 150):
			_press(_labels()[cursor])
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if not MenuKeys.too_soon(_opened_msec, 150):
			_press("CONTINUE")
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _abilities_menu.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var labels := _labels()
	for i in labels.size():
		if _button_rect(i).has_point(event.position):
			cursor = i
			_press(labels[i])
			break
	accept_event()
	queue_redraw()


func _press(label: String) -> void:
	match label:
		"CONTINUE":
			hide()
			closed.emit()
		"ABILITIES":
			_abilities_menu.open(false)
		"QUIT":
			hide()
			GameShell.change_scene("res://levels/title_screen.tscn")


func _on_abilities_closed() -> void:
	_opened_msec = Time.get_ticks_msec()   # the press that closed it doesn't press a button here
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.75))
	var font := ThemeDB.fallback_font
	var labels := _labels()
	var first := _button_rect(0)
	var panel := Rect2((size.x - PANEL_W) / 2.0, first.position.y - 34.0, PANEL_W,
		labels.size() * (BUTTON_H + BUTTON_GAP) - BUTTON_GAP + 46.0)
	draw_rect(panel, Color(0.06, 0.07, 0.15), true)
	draw_rect(panel, Color(0.4, 0.42, 0.5, 0.8), false, 1.0)
	var title := "PAUSED"
	var ts: Vector2 = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_string(font, Vector2((size.x - ts.x) / 2.0, first.position.y - 14.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.85, 0.2))
	for i in labels.size():
		var r := _button_rect(i)
		var selected := cursor == i
		var accent := Color(0.95, 0.45, 0.45) if labels[i] == "QUIT" else Color(0.4, 0.85, 0.55)
		draw_rect(r, Color(0.12, 0.12, 0.06) if selected else Color(0.04, 0.05, 0.11), true)
		draw_rect(r, accent if selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if selected else 1.0)
		var label: String = ("> %s <" % labels[i]) if selected else labels[i]
		var ls: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		draw_string(font, Vector2(r.position.x + (r.size.x - ls.x) / 2.0, r.position.y + 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
			accent if selected else Color(0.75, 0.77, 0.85))
