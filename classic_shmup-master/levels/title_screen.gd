extends Control
const TestOptions := preload("res://test_options.gd")
const MenuKeys := preload("res://menu_keys.gd")   # W/S or arrows to move, J/Space/Enter to pick


func _ready() -> void:
	# Back at the title = no longer in a Test-menu launch (see
	# TestOptions.launched_from_test_menu).
	TestOptions.launched_from_test_menu = false
	_add_options_button()
	# Continue needs a save (made the first time New Game is pressed).
	$ContinueButton.disabled = not GameProgress.has_save()
	MenuKeys.focus_first(_buttons())
	_opened_msec = Time.get_ticks_msec()


var _opened_msec := 0


func _buttons() -> Array:
	return [$ContinueButton, $NewGameButton, $TutorialButton, $TestButton, $OptionsButton]


func _add_options_button() -> void:
	"""Options button (levels/options_menu.tscn), added in code under Test.
	Every button moves up a bit so all five fit on the 320px-tall screen."""
	const SHIFT_UP := 40.0
	for b in [$ContinueButton, $NewGameButton, $TutorialButton, $TestButton]:
		b.offset_top -= SHIFT_UP
		b.offset_bottom -= SHIFT_UP
	var button := Button.new()
	button.name = "OptionsButton"
	button.text = "Options"
	var test: Button = $TestButton
	button.offset_left = test.offset_left
	button.offset_right = test.offset_right
	button.offset_top = test.offset_bottom + 8.0
	button.offset_bottom = button.offset_top + (test.offset_bottom - test.offset_top)
	button.pressed.connect(_on_options_button_pressed)
	add_child(button)


func _on_options_button_pressed() -> void:
	GameShell.change_scene("res://levels/options_menu.tscn")


func _input(event: InputEvent) -> void:
	if MenuKeys.is_confirm(event) and MenuKeys.too_soon(_opened_msec):
		get_viewport().set_input_as_handled()
		return
	MenuKeys.handle_buttons(event, _buttons())





func _on_continue_button_pressed() -> void:
	# Keeps saved progress: once the tutorial has been finished or skipped,
	# runs start on level_0 (GameProgress.get_level_scene()).
	GameProgress.continue_game()
	# Every Continue run opens on the permanent upgrades menu (spend medals),
	# which then goes on to the overworld. New Game skips it.
	GameShell.change_scene("res://levels/upgrades_menu.tscn")


func _on_new_game_button_pressed() -> void:
	# Wipes saved progress - the run opens on the tutorial's dialogue, where
	# the player chooses to play it or skip to level_0.
	GameProgress.new_game()
	GameShell.change_scene("res://levels/overworld.tscn")


func _on_tutorial_button_pressed() -> void:
	GameShell.change_scene("res://levels/tutorial_screen.tscn")


func _on_test_button_pressed() -> void:
	# Dev/test-only shortcut - see levels/test_menu.gd. Jumps straight into
	# any level with any power-ups pre-applied, bypassing the overworld run
	# entirely (GameProgress is never touched here).
	GameShell.change_scene("res://levels/test_menu.tscn")

