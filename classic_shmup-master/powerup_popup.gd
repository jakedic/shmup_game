extends Control

## Shown whenever the player collects a power-up from a power bubble (see
## Stats.powerup_collected, emitted from Stats.add_powerup() and picked up
## by BaseLevel._on_powerup_collected()). The level pauses the tree while
## this is visible; this node itself uses process_mode = PROCESS_MODE_ALWAYS
## (set on the scene node, same as PauseMenu) so it keeps working while
## paused.
##
## The popup always stays up for at least MIN_DISPLAY_TIME seconds - only
## after that does it start listening for a key/button press to dismiss
## itself, at which point it emits continue_pressed for BaseLevel to unpause.

## I (or a click on the info icon, bottom right) opens a box with the detailed
## description (powerup_info.gd) instead of closing the popup.

signal continue_pressed

const PowerupInfo := preload("res://powerup_info.gd")

const MIN_DISPLAY_TIME := 1.0

# Default accent (border/header/name color) used when no color is passed to
# show_powerup() - matches PlayerPowerUps.DEFAULT_ACCENT_COLOR.
const DEFAULT_ACCENT_COLOR := Color(0.54901961, 0.85098039, 1.0)

@onready var box: PanelContainer = $CenterContainer/Box
@onready var title_bar: PanelContainer = $CenterContainer/Box/Margin/VBoxContainer/TitleBar
@onready var title_label: Label = $CenterContainer/Box/Margin/VBoxContainer/TitleBar/TitleLabel
@onready var name_label: Label = $CenterContainer/Box/Margin/VBoxContainer/NameLabel
@onready var description_label: Label = $CenterContainer/Box/Margin/VBoxContainer/DescriptionLabel
@onready var continue_hint: Label = $CenterContainer/Box/Margin/VBoxContainer/ContinueHint
@onready var min_display_timer: Timer = $MinDisplayTimer

# Per-instance copies of the shared scene styleboxes, so recoloring one
# popup can never bleed into another node using the same on-disk resource.
var box_style: StyleBoxFlat
var title_bar_style: StyleBoxFlat

var can_dismiss: bool = false
var blink_tween: Tween

# Level display for leveled power-ups (see PlayerPowerUps "POWER-UP LEVELS"),
# built in code so no level scene needs editing: a "LEVEL 2 / 3" line + the
# power-up's square (level-colored border) under the name, and the level's summary ("Speed x1.75") under the
# description. Hidden for power-ups without levels.
const TITLE_NEW := "★ POWER-UP! ★"
const TITLE_LEVEL_UP := "★ LEVEL UP! ★"
const TITLE_MAX := "★ MAX LEVEL! ★"
var level_label: Label
var pip_bar: Control
var summary_label: Label
var _pip_level := 0
var _pip_max := 0
var _accent := DEFAULT_ACCENT_COLOR
var _powerup: Dictionary = {}
var _info_layer: Control   # draws the info icon and its box, on top of the rest
var _info_open := false


func _ready() -> void:
	hide()
	continue_hint.hide()
	min_display_timer.one_shot = true
	min_display_timer.wait_time = MIN_DISPLAY_TIME
	min_display_timer.timeout.connect(_on_min_display_timer_timeout)

	box_style = box.get_theme_stylebox("panel").duplicate()
	title_bar_style = title_bar.get_theme_stylebox("panel").duplicate()
	box.add_theme_stylebox_override("panel", box_style)
	title_bar.add_theme_stylebox_override("panel", title_bar_style)
	_build_level_widgets()
	_build_status_box()
	(box.get_node("Margin") as MarginContainer).add_theme_constant_override("margin_bottom", 18)   # room for the info icon
	_info_layer = Control.new()
	_info_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_info_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_layer.draw.connect(_draw_info)
	add_child(_info_layer)


# ----- Status notes -----
# When the power-up involves a status condition (pollinated / sticky /
# seeded - PlayerPowerUps.status_notes()), a small separate box explains
# it, to the RIGHT of the popup box, lined up with its top. The popup gets a
# bit narrower and slides left to make room, so the two never overlap.
# Positioned every frame in _process() since sizes only settle after layout.
const NOTE_WIDTH := 72.0
const NOTE_GAP := 3.0
const CONTENT_WIDTH := 176.0             # the scene's normal text width
const CONTENT_WIDTH_WITH_NOTES := 130.0  # narrower when a status box sits beside it
const NAME_FONT_SIZE := 15
var _status_box: VBoxContainer


func _build_status_box() -> void:
	_status_box = VBoxContainer.new()
	_status_box.name = "StatusNotes"
	_status_box.add_theme_constant_override("separation", 3)
	_status_box.visible = false
	add_child(_status_box)   # after CenterContainer, so it draws on top


func _show_status_notes(powerup: Dictionary) -> void:
	for c in _status_box.get_children():
		c.queue_free()
	var notes: Array = PlayerPowerUps.status_notes(powerup)
	_status_box.visible = not notes.is_empty()
	# Narrower box when there's a status box beside it (fits the play area).
	var content_w := CONTENT_WIDTH_WITH_NOTES if not notes.is_empty() else CONTENT_WIDTH
	(description_label.get_parent() as Control).custom_minimum_size.x = content_w
	description_label.custom_minimum_size.x = content_w
	_fit_name(content_w)
	for note: Dictionary in notes:
		_status_box.add_child(make_status_note(note, NOTE_WIDTH))
	_status_box.reset_size()


func _fit_name(width: float) -> void:
	"""Shrink the name's font until every word fits, and let it wrap, so long
	names (CROSS-POLLINATION...) stay inside the box."""
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size.x = width
	name_label.add_theme_font_size_override("font_size",
		PlayerPowerUps.fit_font_size(name_label.text, width, NAME_FONT_SIZE, 8))
	# The level summary ("Shot distance x1.75") wraps inside the box too.
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.custom_minimum_size.x = width


func _info_center() -> Vector2:
	var r := Rect2((box.get_parent() as Control).position + box.position, box.size)
	return r.end - Vector2(11, 11)


func _draw_info() -> void:
	PowerupInfo.draw_icon(_info_layer, _info_center(), _info_open)
	if _info_open:
		var r := Rect2((box.get_parent() as Control).position + box.position, box.size)
		PowerupInfo.draw_box(_info_layer, _powerup, maxi(int(_powerup.get("display_level", 1)), 1), r, Rect2(Vector2.ZERO, size))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if PowerupInfo.is_info_key(event) or (event is InputEventMouseButton and PowerupInfo.is_icon_click(make_input_local(event), _info_center())):
		_info_open = not _info_open
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	_info_layer.queue_redraw()
	var center: Control = box.get_parent()
	if not _status_box.visible:
		center.position = Vector2.ZERO
		return
	var notes_size := _status_box.get_combined_minimum_size()
	# Slide the box left by half the notes' width so box + gap + notes are
	# centered together, never past the left edge.
	var natural_left := (size.x - box.size.x) * 0.5
	var shift := (notes_size.x + NOTE_GAP) * 0.5
	center.position = Vector2(-minf(shift, maxf(natural_left - 2.0, 0.0)), 0.0)
	var box_rect := Rect2(center.position + box.position, box.size)
	# Right of the box, top edges lined up.
	var pos := Vector2(box_rect.end.x + NOTE_GAP, box_rect.position.y)
	pos.x = minf(pos.x, maxf(size.x - notes_size.x - 2.0, 2.0))
	pos.y = clampf(pos.y, 2.0, maxf(size.y - notes_size.y - 2.0, 2.0))
	_status_box.position = pos
	_status_box.size = notes_size
	_status_box.pivot_offset = Vector2(0.0, 0.0)
	_status_box.scale = box.scale   # pops in with the box


static func make_status_note(note: Dictionary, width: float) -> PanelContainer:
	"""A small bordered box: the status name in its color, then a line or
	two on what it does. Also used by the end-of-level choice popup."""
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.03, 0.08, 1.0)
	style.border_color = note.color
	style.set_border_width_all(1)
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 1
	style.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", style)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	panel.add_child(vb)
	var title := Label.new()
	title.text = String(note.name)
	title.add_theme_font_size_override("font_size", 7)
	title.add_theme_color_override("font_color", note.color)
	vb.add_child(title)
	var body := Label.new()
	body.text = String(note.text)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = width - 6.0
	body.add_theme_font_size_override("font_size", 6)
	body.add_theme_color_override("font_color", Color(0.85, 0.87, 0.93))
	vb.add_child(body)
	return panel


func _build_level_widgets() -> void:
	var vbox := name_label.get_parent()

	level_label = Label.new()
	level_label.name = "LevelLabel"
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.add_theme_font_size_override("font_size", 10)
	vbox.add_child(level_label)
	vbox.move_child(level_label, name_label.get_index() + 1)

	pip_bar = Control.new()
	pip_bar.name = "LevelPips"
	pip_bar.custom_minimum_size = Vector2(0, 14)
	pip_bar.draw.connect(_draw_pips)
	vbox.add_child(pip_bar)
	vbox.move_child(pip_bar, level_label.get_index() + 1)

	summary_label = Label.new()
	summary_label.name = "LevelSummary"
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_label.add_theme_font_size_override("font_size", 10)
	vbox.add_child(summary_label)
	vbox.move_child(summary_label, description_label.get_index() + 1)


func _draw_pips() -> void:
	"""The power-up's square, same as in the side panel: filled with its type
	color, bordered with its level color (blue 1 / red 2 / gold 3 - see
	PlayerPowerUps.LEVEL_COLORS)."""
	if _pip_max <= 1:
		return
	var sq := 14.0
	var r := Rect2((pip_bar.size.x - sq) / 2.0, 0, sq, sq)
	pip_bar.draw_rect(r, _accent, true)
	pip_bar.draw_rect(r.grow(-1.0), PlayerPowerUps.level_color(_pip_level), false, 2.0)


func show_powerup(powerup: Dictionary, accent_color: Color = DEFAULT_ACCENT_COLOR) -> void:
	"""Display the given power-up's name/description (see
	player/player_powerups.gd for the dict shape), tint the popup with
	accent_color (e.g. yellow for a yellow-enemy power-up - see
	PlayerPowerUps.get_accent_color_for_powerup_id()), and start the
	minimum-display countdown before the player can dismiss it."""
	_powerup = powerup
	_info_open = false
	name_label.text = powerup.get("name", "Power-Up!").to_upper()
	description_label.text = powerup.get("description", "")

	_apply_accent_color(accent_color)
	_show_level(powerup, accent_color)
	_show_status_notes(powerup)   # also sizes the name to fit (_fit_name())

	can_dismiss = false
	continue_hint.hide()
	_stop_blink()
	show()
	_play_pop_in()
	min_display_timer.start()


func _show_level(powerup: Dictionary, accent_color: Color) -> void:
	"""powerup may carry display_level / max_level / level_summary (see
	PlayerPowerUps.with_level_info()). display_level 0 = no level shown."""
	var lvl: int = powerup.get("display_level", 0)
	var max_lvl: int = powerup.get("max_level", 1)
	var has_levels := lvl > 0 and max_lvl > 1
	level_label.visible = has_levels
	pip_bar.visible = has_levels
	var summary: String = powerup.get("level_summary", "")
	summary_label.visible = summary != "" and not powerup.has("details")   # the numbers are in the info box
	summary_label.text = summary
	summary_label.add_theme_color_override("font_color", accent_color.lightened(0.35))

	# Title bar keeps the power-up's TYPE color (set by _apply_accent_color());
	# the rest of the box border shows its LEVEL color (blue/red/gold).
	box_style.border_color = PlayerPowerUps.level_color(lvl) if has_levels else accent_color
	if not has_levels:
		title_label.text = TITLE_NEW
		return
	if lvl >= max_lvl:
		title_label.text = TITLE_MAX
		level_label.text = "LEVEL %d / %d - MAX" % [lvl, max_lvl]
	elif lvl > 1:
		title_label.text = TITLE_LEVEL_UP
		level_label.text = "LEVEL %d / %d" % [lvl, max_lvl]
	else:
		title_label.text = TITLE_NEW
		level_label.text = "LEVEL %d / %d" % [lvl, max_lvl]
	level_label.add_theme_color_override("font_color", PlayerPowerUps.level_color(lvl))
	_pip_level = lvl
	_pip_max = max_lvl
	_accent = accent_color
	pip_bar.queue_redraw()


func _apply_accent_color(accent_color: Color) -> void:
	box_style.border_color = accent_color
	title_bar_style.bg_color = accent_color
	title_label.add_theme_color_override("font_color", _readable_text_color_on(accent_color))
	name_label.add_theme_color_override("font_color", accent_color.lightened(0.25))


func _readable_text_color_on(bg: Color) -> Color:
	"""Near-black or near-white text, whichever reads better on top of bg -
	keeps the title bar legible no matter what accent color a future enemy
	type introduces."""
	var luminance := 0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b
	if luminance > 0.6:
		return Color(0.08, 0.08, 0.11)
	return Color(0.95, 0.95, 0.97)


func _play_pop_in() -> void:
	"""Small retro "pop" scale-in for the box when the popup appears."""
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(0.7, 0.7)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "scale", Vector2.ONE, 0.22)


func _on_min_display_timer_timeout() -> void:
	can_dismiss = true
	continue_hint.show()
	_start_blink()


func _start_blink() -> void:
	"""Classic blinking "press any button" prompt."""
	_stop_blink()
	blink_tween = create_tween()
	blink_tween.set_loops()
	blink_tween.set_trans(Tween.TRANS_SINE)
	blink_tween.tween_property(continue_hint, "modulate:a", 0.15, 0.5)
	blink_tween.tween_property(continue_hint, "modulate:a", 1.0, 0.5)


func _stop_blink() -> void:
	if blink_tween and blink_tween.is_valid():
		blink_tween.kill()
	continue_hint.modulate.a = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not can_dismiss:
		return

	# Deliberately generic - "a button" per the design, not one specific
	# mapped action, so any key press or gamepad button press dismisses it.
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		continue_pressed.emit()
