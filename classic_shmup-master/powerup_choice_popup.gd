extends Control
const PowerupInfo := preload("res://powerup_info.gd")   # the info icon + detailed description
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter

## Shown once per level - after the last wave is cleared, when the run is
## being driven by the overworld (see GameProgress) - offering the player a
## choice of up to 3 power-ups to keep for the rest of the run (see
## Stats.choose_run_powerup() / Stats.run_modifiers). The offer is whatever
## the player earned THIS level, topped up with one guaranteed random "gray"
## power-up (see player/player_powerups.gd - GRAY_POWERUPS) whenever they
## earned fewer than 3 - so even earning zero still offers one choice.
##
## Selectable with Left/Right (cycle the highlighted card) + the "start"
## action (Enter - confirm), same input scheme as the overworld map, or by
## clicking/tapping a card directly. The highlighted card is made obvious a
## few different ways at once (thicker glowing border, tinted background, a
## slight scale-up, arrows around its name) while the rest are dimmed, so
## it's never ambiguous which one Enter would pick (see
## _update_selection_highlight()).
##
## This node uses process_mode = PROCESS_MODE_ALWAYS (set on the scene node,
## same as PauseMenu/PowerupPopup) so it keeps working while the level pauses
## the tree behind it (see BaseLevel._offer_run_powerup_choice()).

signal powerup_chosen(powerup: Dictionary)

@onready var box: Control = $CenterContainer/Box
@onready var cards: Array = [
	$CenterContainer/Box/Margin/VBoxContainer/CardsRow/Card0,
	$CenterContainer/Box/Margin/VBoxContainer/CardsRow/Card1,
	$CenterContainer/Box/Margin/VBoxContainer/CardsRow/Card2,
]

# Per-card duplicated "panel" styleboxes, so each card can be tinted with
# its own power-up's accent color (and highlighted when keyboard-selected)
# without affecting the others or the on-disk resource (same pattern as
# PowerupPopup's box_style/title_bar_style).
var _card_panel_styles: Array = []

# Base accent color per currently-shown card, index-matched to `cards` (only
# entries < _offered.size() are meaningful).
var _card_accents: Array = []

# Plain (un-decorated) display name per currently-shown card, index-matched
# to `cards` - _update_selection_highlight() wraps the selected one in
# arrows without permanently mutating this.
var _card_names: Array = []

# The unselected-card background color, captured once from the on-disk
# stylebox at _ready() (before any per-card tinting) so
# _update_selection_highlight() can restore it on cards that lose selection.
var _default_bg_color: Color = Color.BLACK

# The power-up dicts currently on display, index-matched to `cards`.
var _offered: Array = []

var _opened_msec := 0   # when show_choices() opened it - see MenuKeys.too_soon()

# Which card is currently highlighted via keyboard Left/Right.
var cursor_index: int = 0

# The info icon on the highlighted card, and the detailed description it opens (I key
# or a click). Drawn on a layer on top of everything else.
var _info_layer: Control
var _info_open := false


func _ready() -> void:
	hide()
	for card in cards:
		var panel_style: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
		card.add_theme_stylebox_override("panel", panel_style)
		_card_panel_styles.append(panel_style)
	if not _card_panel_styles.is_empty():
		_default_bg_color = _card_panel_styles[0].bg_color
	# Level line per card ("LV 2/3") for leveled power-ups,
	# added in code so no level scene needs editing. Hidden otherwise.
	for card in cards:
		var vbox: Node = card.get_node("Margin/VBoxContainer")
		var level_label := Label.new()
		level_label.name = "LevelLabel"
		level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		level_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		level_label.add_theme_font_size_override("font_size", 8)
		vbox.add_child(level_label)
		vbox.move_child(level_label, 1)   # right under the name
		var icon_room := Control.new()   # keeps the text clear of the info icon
		icon_room.custom_minimum_size.y = 9
		icon_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(icon_room)

	# Status notes (pollinated / sticky / seeded) for the HIGHLIGHTED card,
	# under the cards - the cards fill the width, so there's no room beside
	# them. See PlayerPowerUps.status_notes().
	_status_row = HBoxContainer.new()
	_status_row.name = "StatusNotes"
	_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_status_row.add_theme_constant_override("separation", 4)
	var cards_row: Node = cards[0].get_parent()
	cards_row.get_parent().add_child(_status_row)
	cards_row.get_parent().move_child(_status_row, cards_row.get_index() + 1)

	_info_layer = Control.new()
	_info_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_info_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_layer.draw.connect(_draw_info)
	add_child(_info_layer)


func _process(_delta: float) -> void:
	if visible:
		_info_layer.queue_redraw()


## A card in this node's own coordinates.
func _card_rect(i: int) -> Rect2:
	return get_global_transform().affine_inverse() * (cards[i].get_global_transform() * Rect2(Vector2.ZERO, cards[i].size))


func _info_center(i: int) -> Vector2:
	return _card_rect(i).end - Vector2(12, 12)


func _draw_info() -> void:
	for i in _offered.size():
		PowerupInfo.draw_icon(_info_layer, _info_center(i), _info_open and i == cursor_index, i == cursor_index)
	if _info_open and cursor_index < _offered.size():
		var p: Dictionary = _offered[cursor_index]
		PowerupInfo.draw_box(_info_layer, p, maxi(int(p.get("display_level", 1)), 1), _card_rect(cursor_index), Rect2(Vector2.ZERO, size), 210.0)


const PowerupPopupScript := preload("res://powerup_popup.gd")
var _status_row: HBoxContainer


func _show_status_notes_for_cursor() -> void:
	if _status_row == null:
		return
	for c in _status_row.get_children():
		c.queue_free()
	if cursor_index < 0 or cursor_index >= _offered.size():
		_status_row.visible = false
		return
	var notes: Array = PlayerPowerUps.status_notes(_offered[cursor_index])
	_status_row.visible = not notes.is_empty()
	var w := minf(80.0, 200.0 / maxf(notes.size(), 1.0))
	for note: Dictionary in notes:
		_status_row.add_child(PowerupPopupScript.make_status_note(note, w))


func show_choices(powerups: Array) -> void:
	"""powerups: up to 3 power-up dicts (see player_powerups.gd for the
	shape) already chosen by the caller - this just displays them. Any card
	slot beyond powerups.size() is hidden."""
	_offered = powerups
	_card_accents.clear()
	_card_names.clear()
	cursor_index = 0
	_info_open = false

	for i in range(cards.size()):
		var card: PanelContainer = cards[i]
		if i < powerups.size():
			var powerup: Dictionary = powerups[i]
			var accent: Color = PlayerPowerUps.get_accent_color_for_powerup_id(powerup.get("id", ""))
			_card_accents.append(accent)
			_card_names.append(powerup.get("name", "Power-Up").to_upper())
			var description_label: Label = card.get_node("Margin/VBoxContainer/DescriptionLabel")
			description_label.text = powerup.get("description", "")
			# display_level = the level picking this card gives you (see
			# BaseLevel._offer_run_powerup_choice()).
			var level_label: Label = card.get_node("Margin/VBoxContainer/LevelLabel")
			var badge := PlayerPowerUps.level_badge_text(powerup.get("display_level", 0), powerup.get("max_level", 1))
			level_label.visible = badge != ""
			level_label.text = badge   # its numbers are in the info box
			level_label.add_theme_color_override("font_color", PlayerPowerUps.level_color(powerup.get("display_level", 0)))
			card.show()
		else:
			_card_accents.append(Color.WHITE)
			_card_names.append("")
			card.hide()

	_update_selection_highlight()
	_opened_msec = Time.get_ticks_msec()
	show()
	_play_pop_in()


func _update_selection_highlight() -> void:
	"""Keyboard/mouse-driven equivalent of a hover state. Stacks several cues
	at once so the selected card is never ambiguous: a thicker glowing
	border, a tinted background, the whole card at full brightness while the
	others dim, a small scale-up "pop", and arrows bracketing its name."""
	_show_status_notes_for_cursor()
	for i in range(cards.size()):
		if i >= _offered.size():
			continue
		var card: PanelContainer = cards[i]
		var style: StyleBoxFlat = _card_panel_styles[i]
		var accent: Color = _card_accents[i]
		# Border = level color (blue/red/gold) for leveled power-ups.
		var level: int = _offered[i].get("display_level", 0)
		var border: Color = PlayerPowerUps.level_color(level) if level > 0 else accent
		var name_label: Label = card.get_node("Margin/VBoxContainer/NameLabel")
		var is_selected := i == cursor_index
		# Shrink long names so each word fits the card (58px wide inside).
		name_label.add_theme_font_size_override("font_size",
			PlayerPowerUps.fit_font_size("> %s <" % _card_names[i], 58.0, 8, 5))

		if is_selected:
			style.border_color = border.lightened(0.3)
			style.bg_color = accent.darkened(0.6)
			style.border_width_left = 4
			style.border_width_top = 4
			style.border_width_right = 4
			style.border_width_bottom = 4
			card.modulate = Color(1, 1, 1, 1)
			name_label.text = "> %s <" % _card_names[i]
			name_label.add_theme_color_override("font_color", accent.lightened(0.5))
		else:
			style.border_color = border
			style.bg_color = _default_bg_color
			style.border_width_left = 2
			style.border_width_top = 2
			style.border_width_right = 2
			style.border_width_bottom = 2
			card.modulate = Color(0.55, 0.55, 0.6, 1)
			name_label.text = _card_names[i]
			name_label.add_theme_color_override("font_color", accent.lightened(0.25))

		card.pivot_offset = card.size / 2.0
		var target_scale := Vector2(1.08, 1.08) if is_selected else Vector2.ONE
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", target_scale, 0.12)


func _play_pop_in() -> void:
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(0.7, 0.7)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "scale", Vector2.ONE, 0.22)


func _input(event: InputEvent) -> void:
	if not visible or _offered.is_empty():
		return

	if PowerupInfo.is_info_key(event):
		_info_open = not _info_open
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		for i in _offered.size():
			if PowerupInfo.is_icon_click(make_input_local(event), _info_center(i)):
				_info_open = not _info_open or i != cursor_index
				if i != cursor_index:
					cursor_index = i
					_update_selection_highlight()
				get_viewport().set_input_as_handled()
				return

	if _offered.size() > 1:
		if event.is_action_pressed("right"):
			cursor_index = (cursor_index + 1) % _offered.size()
			_update_selection_highlight()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("left"):
			cursor_index = (cursor_index - 1 + _offered.size()) % _offered.size()
			_update_selection_highlight()
			get_viewport().set_input_as_handled()

	if MenuKeys.is_confirm(event):
		get_viewport().set_input_as_handled()
		# Ignore select for a moment after opening - the player was probably
		# still firing when the level ended.
		if MenuKeys.too_soon(_opened_msec, 700):
			return
		_choose(cursor_index)


func _on_card_0_gui_input(event: InputEvent) -> void:
	_handle_card_click(event, 0)


func _on_card_1_gui_input(event: InputEvent) -> void:
	_handle_card_click(event, 1)


func _on_card_2_gui_input(event: InputEvent) -> void:
	_handle_card_click(event, 2)


func _handle_card_click(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cursor_index = index
		_choose(index)


func _choose(index: int) -> void:
	if index >= _offered.size():
		return
	var powerup: Dictionary = _offered[index]
	hide()
	powerup_chosen.emit(powerup)
