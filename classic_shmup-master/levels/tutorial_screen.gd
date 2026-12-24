# tutorial_screen.gd
#
# The main menu's Tutorial screen (title screen -> "Tutorial").
#
#   ★ TUTORIAL ★
#   Levels
#   [Flying & Shooting]   one button per tutorial level (TUTORIAL_LEVELS) -
#   ...                   plays it on its own, outside a run; when it ends it
#                         comes back here. In a run each one only comes up once.
#   Moves
#   [Movement]            one button per tutorial card - pick one to open it
#   [Jump]                (looping clip + key caps that light up in time with
#   ...                   it). Shoot / start closes it again.
#   [Back]                back to the title screen
#
# The cards themselves live in levels/tutorial_cards.gd (TutorialCards.ALL) -
# add or edit one there and it shows up here and in the original tutorial level.
extends Control

const MenuKeys := preload("res://menu_keys.gd")   # W/S or arrows to move, J/Space/Enter to pick
const TutorialCards := preload("res://levels/tutorial_cards.gd")

# Button text, level.
const TUTORIAL_LEVELS := [
	["1. Flying & Shooting", "res://levels/tutorial_ver2.1.tscn"],
	["2. Phase Absorption", "res://levels/tutorial_ver2.2.tscn"],
	["3. Bubbles", "res://levels/tutorial_ver2.3.tscn"],
	["4. Charging & Popping Bubbles", "res://levels/tutorial_ver2.4.tscn"],
]
const TITLE_SCREEN := "res://levels/title_screen.tscn"
const BUTTON_FONT_SIZE := 10

@onready var _scroll: ScrollContainer = $Margin/VBoxContainer/ScrollContainer
@onready var _card_list: VBoxContainer = $Margin/VBoxContainer/ScrollContainer/CardList
@onready var _back_button: Button = $Margin/VBoxContainer/BackButton

var _list_buttons: Array = []   # levels, then cards
var _card_open := false   # a card is showing - leave the keys to it
var _opened_msec := 0


func _ready() -> void:
	_add_heading("Levels")
	for entry in TUTORIAL_LEVELS:
		_add_button(entry[0]).pressed.connect(_play_level.bind(entry[1]))
	_add_heading("Moves")
	for card in TutorialCards.ALL + [TutorialCards.bubble_buff_card()]:
		var button := _add_button(str(card.get("title", "")))
		button.pressed.connect(_show_card.bind(card, button))
	MenuKeys.focus_first(_buttons())
	_opened_msec = Time.get_ticks_msec()


func _add_heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	_card_list.add_child(label)


func _add_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	# Keep the highlighted button in view when moving with the keys. The first
	# one scrolls all the way up, so the heading above it shows too.
	button.focus_entered.connect(func():
		if button == _list_buttons[0]:
			_scroll.scroll_vertical = 0
		else:
			_scroll.ensure_control_visible(button))
	_card_list.add_child(button)
	_list_buttons.append(button)
	return button


func _buttons() -> Array:
	return _list_buttons + [_back_button]


func _input(event: InputEvent) -> void:
	if _card_open:
		return   # the open card closes itself on shoot / start
	if MenuKeys.is_confirm(event) and MenuKeys.too_soon(_opened_msec):
		get_viewport().set_input_as_handled()
		return
	MenuKeys.handle_buttons(event, _buttons())


func _show_card(card: Dictionary, button: Button) -> void:
	if _card_open:
		return
	_card_open = true
	await GameShell.show_info(card)
	_card_open = false
	# Ignore select for a moment so the press that closed the card can't
	# immediately reopen it.
	_opened_msec = Time.get_ticks_msec()
	if is_instance_valid(button):
		button.grab_focus()


func _play_level(path: String) -> void:
	if _card_open:
		return
	# Not part of a run: no overworld after it, and nothing kept from the last run.
	GameProgress.reset_run()
	Stats.clear_run_modifiers()
	Stats.clear_level_modifiers()
	Stats.clear_currency()
	GameShell.change_scene(path)


func _on_back_button_pressed() -> void:
	if _card_open:
		return
	GameShell.change_scene(TITLE_SCREEN)
