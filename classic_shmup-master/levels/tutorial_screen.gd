# tutorial_screen.gd
#
# The main menu's Tutorial screen (title screen -> "Tutorial").
#
#   ★ TUTORIAL ★
#   [Movement]            one button per tutorial card, in the order the
#   [Jump]                tutorial level teaches them - pick one to open the
#   [Shoot]               same card the tutorial level shows (looping clip +
#   ...                   key caps that light up in time with it). Shoot /
#   [Using Bubbles: ...]  start closes it again.
#   [Replay Tutorial Level]  plays levels/tutorial.tscn from the start; when
#                            it ends it comes back here
#   [Back]                   back to the title screen
#
# The cards themselves live in levels/tutorial_cards.gd (TutorialCards.ALL) -
# add or edit one there and it shows up here and in the tutorial level.
extends Control

const MenuKeys := preload("res://menu_keys.gd")   # W/S or arrows to move, J/Space/Enter to pick
const TutorialCards := preload("res://levels/tutorial_cards.gd")

const TUTORIAL_LEVEL := "res://levels/tutorial.tscn"
const TITLE_SCREEN := "res://levels/title_screen.tscn"
const BUTTON_FONT_SIZE := 10

@onready var _scroll: ScrollContainer = $Margin/VBoxContainer/ScrollContainer
@onready var _card_list: VBoxContainer = $Margin/VBoxContainer/ScrollContainer/CardList
@onready var _replay_button: Button = $Margin/VBoxContainer/ReplayButton
@onready var _back_button: Button = $Margin/VBoxContainer/BackButton

var _card_buttons: Array = []
var _card_open := false   # a card is showing - leave the keys to it
var _opened_msec := 0


func _ready() -> void:
	for card in TutorialCards.ALL:
		var button := Button.new()
		button.text = str(card.get("title", ""))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
		button.pressed.connect(_show_card.bind(card, button))
		# Keep the highlighted card in view when moving with the keys.
		button.focus_entered.connect(func(): _scroll.ensure_control_visible(button))
		_card_list.add_child(button)
		_card_buttons.append(button)
	MenuKeys.focus_first(_buttons())
	_opened_msec = Time.get_ticks_msec()


func _buttons() -> Array:
	return _card_buttons + [_replay_button, _back_button]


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


func _on_replay_button_pressed() -> void:
	if _card_open:
		return
	GameShell.change_scene(TUTORIAL_LEVEL)


func _on_back_button_pressed() -> void:
	if _card_open:
		return
	GameShell.change_scene(TITLE_SCREEN)
