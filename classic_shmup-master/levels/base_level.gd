# base_level.gd
class_name BaseLevel
extends Node2D
const TestOptions := preload("res://test_options.gd")   # Test menu switches (see test_options.gd)
const TEST_POWERUP_PICKER_SCRIPT := preload("res://test_powerup_picker.gd")
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const PAUSE_MENU_KEYS_SCRIPT := preload("res://pause_menu_keys.gd")
const ACTIVE_ABILITIES_MENU_SCRIPT := preload("res://active_abilities_menu.gd")
const GameOptions := preload("res://game_options.gd")   # Options screen switches (saved)
const Missions := preload("res://levels/missions.gd")   # this level's missions (see MISSIONS below)

# How many choices the end-of-level popup offers at once (see
# _offer_run_powerup_choice()). If the player earned at least this many
# distinct power-ups this level, this many are picked at random from what
# they earned. Otherwise (including earning none at all) every power-up they
# did earn is offered, plus exactly one random gray power-up (see
# PlayerPowerUps.GRAY_POWERUPS) added on top - so a player who earned fewer
# than MAX_POWERUP_CHOICES always still gets one guaranteed extra choice,
# never a full top-up to MAX_POWERUP_CHOICES worth of gray power-ups.
const MAX_POWERUP_CHOICES := 3

# Score multiplier (points-based). Earning MULTIPLIER_POINTS_PER_LEVEL
# multiplier points bumps it up by one, up to MAX_SCORE_MULTIPLIER. Leftover
# points carry over into the next level. Points come from:
#   - dealing damage to enemies:    POINTS_PER_DAMAGE per point of damage dealt
#   - killing an enemy:             POINTS_PER_KILL (on top of the damage points)
#   - paddle-bouncing a bubble:     POINTS_PER_BUBBLE_BOUNCE
#   - shooting a bubble so it pops: POINTS_PER_BUBBLE_SHOT_POP (plus the
#                                   damage its explosion does)
# Losing it:
#   - multiplier_timer (MULTIPLIER_DECAY_TIME, 7.5s) runs whenever you have
#     any points and is restarted by every point gain. When it runs out your
#     points start draining at MULTIPLIER_DRAIN_RATE per second (dropping a
#     multiplier level whenever progress hits 0) until you earn a point
#     again or reach 1x / 0.
#   - getting hit costs PLAYER_HIT_PENALTY points (can drop a level).
#   - absorbing an enemy (only allowed at 4x - see PlayerAbsorption's
#     ABSORB_REQUIRED_MULTIPLIER) does NOT cost anything: you stay at 4x.
#     While transformed the cap rises to MAX_TRANSFORMED_MULTIPLIER (8x),
#     points are earned normally, and the decay timer is switched off - the
#     transformation timer takes its place (the HUD's thin strip shows it).
#     Hits still cost points while transformed.
#   - when the transformation runs out (or the player reverts manually), the
#     multiplier is rebuilt from 1x using only the points earned ABOVE 4x.
#     E.g. 6x with 2/5 = 12 points above 4x -> 3x with 2/5.
#   - shooting the ability out as a bubble does the same but keeps only
#     TRANSFORM_POINTS_KEEP_FRACTION (half) of the points above 4x.
#     E.g. 6x with 2/5 -> 12 above 4x -> keep 6 -> 2x with 1/5.
#   - an absorb that misses costs ABSORB_MISS_PENALTY points, which can drop
#     you a multiplier level (e.g. 4x -> 3x with 5/10).
# See add_multiplier_points() / on_player_hit_multiplier() /
# on_ability_gained_multiplier() / on_ability_shot_out_multiplier() /
# on_absorb_miss_multiplier() below. Callers outside the level reach
# these through GameShell's forwarding helpers.
const MULTIPLIER_POINTS_PER_LEVEL := 5.0   # on the run's first level - see multiplier_points_per_level()
const POINTS_PER_DAMAGE := 1.0
const POINTS_PER_KILL := 1.0
const POINTS_PER_BUBBLE_BOUNCE := 2.0
# Score (not multiplier points) for each paddle-bounce of a bubble, times the
# current score multiplier like a kill. A few sparkles carry it from the
# bubble to the score counter (see on_bubble_bounce_score()).
const SCORE_PER_BUBBLE_BOUNCE := 5
const BUBBLE_BOUNCE_DUST_MOTES := 3
const POINTS_PER_BUBBLE_SHOT_POP := 5.0
const ABSORB_MISS_PENALTY := 5.0
const TRANSFORM_POINTS_KEEP_FRACTION := 0.5
const PLAYER_HIT_PENALTY := 5.0
const MULTIPLIER_DECAY_TIME := 7.5   # was 5.0 (+50%)
const MULTIPLIER_DRAIN_RATE := 2.0   # points/second lost once the decay timer runs out
const MULTIPLIER_DRAIN_TICK := 0.1   # seconds between drain steps
const MAX_SCORE_MULTIPLIER := 4
const MAX_TRANSFORMED_MULTIPLIER := 8  # cap while the player has an absorbed ability

# Common variables for all levels
var score = 0
var playing = false
var wave = 0
var current_wave = 0
var max_waves = 3  # Default value, can be overridden
var score_multiplier = 1
var multiplier_points: float = 0.0 # progress toward the next multiplier (0..MULTIPLIER_POINTS_PER_LEVEL)
var multiplier_transformed := false # true while the player has an absorbed ability (8x cap, no decay)
var multiplier_timer : Timer = Timer.new() #creates the multiplier timer variable
var multiplier_drain_timer : Timer = Timer.new() # ticks the point drain after multiplier_timer runs out
var auto_start_delay: float = 1.5 #how long the start popup stays up before the game auto-starts
var auto_start_timer : Timer = Timer.new() #timer that auto-triggers the game start
# Common UI elements (assumes similar structure in all levels)
@onready var start_button = $CanvasLayer/CenterContainer/Start
@onready var game_over = $CanvasLayer/CenterContainer/GameOver
@onready var ui = $CanvasLayer/UI
@onready var pause_menu = $CanvasLayer/PauseMenu
@onready var powerup_popup = $CanvasLayer/PowerupPopup
@onready var powerup_choice_popup = $CanvasLayer/PowerupChoicePopup

var is_paused = false
var is_powerup_popup_active = false
var is_powerup_choice_active = false
var is_dialogue_active = false   # a center (pausing) dialogue box is up - see talk()

# ===== WAVE FLOW =====
# By default the next wave starts once every enemy of the current one is gone
# (the "enemies" group is empty). A wave can ALSO ask for the next wave to
# start on a timer instead, counted from when its LAST enemy spawns (i.e. the
# largest start_delay among its spawns) - call
# next_wave_after_last_spawn(seconds) anywhere in the wave function. Whichever
# comes first wins: if the player clears the screen before the timer, the
# next wave comes early. (The final wave never times out into the end of the
# level - the level still only ends once the screen is clear.)
#
# Wave functions may also `await` things (talk(), say(), wait() below) - the
# wave counts as "still running" until its function returns, so an empty
# screen during e.g. an intro conversation doesn't skip ahead.
var _level_time := 0.0              # seconds of unpaused gameplay so far
var _wave_running := false          # current wave's function hasn't returned yet
var _pending_spawns := 0            # delayed spawns not yet added to the scene (see hold_wave_for_spawn())
var _wave_last_spawn_time := 0.0    # _level_time at which this wave's last enemy spawns
var _next_wave_gap := -1.0          # set by next_wave_after_last_spawn(); < 0 = wait for clear only
var _next_wave_timer: Timer = Timer.new()
var _wave_serial := 0               # bumps every wave so a stale coroutine can tell it's been superseded

# Common nodes
@onready var enemy_anchor = $EnemyAnchor
@onready var camera = $Camera2D
@onready var player = $Player

# Override these in child classes
var enemy_scenes = []  # Array of enemy scenes to spawn
var level_paths = {}   # Dictionary of level paths for progression
var spawn_pattern = null  # Function to override for custom spawn patterns

func _ready():
	# A wave in the previous level may have forced a fusion power-up - never
	# carry that over (see force_fusion_powerup()).
	clear_fusion_powerup()
	game_over.hide()
	start_button.show()
	pause_menu.hide()
	powerup_popup.hide()
	powerup_popup.continue_pressed.connect(_on_powerup_popup_continue_pressed)
	powerup_choice_popup.hide()
	powerup_choice_popup.powerup_chosen.connect(_on_run_powerup_chosen)
	if TestOptions.launched_from_test_menu:
		_add_test_powerup_button()
	_setup_abilities_menu()
	# Keyboard controls for the pause menu (buttons + browsing the power-up
	# squares) - see pause_menu_keys.gd.
	var pause_keys := PAUSE_MENU_KEYS_SCRIPT.new()
	pause_keys.name = "PauseMenuKeys"
	pause_menu.add_child(pause_keys)
	Stats.powerup_collected.connect(_on_powerup_collected)
	child_entered_tree.connect(_on_child_entered)
	setup_enemy_anchor_animation()
	initialize_level()
	add_child(multiplier_timer)
	multiplier_timer.autostart = false # tells the timer not to start on creation
	multiplier_timer.wait_time = MULTIPLIER_DECAY_TIME # defines how long the timer is
	multiplier_timer.timeout.connect(timeout_multiplier_timer)
	add_child(multiplier_drain_timer)
	multiplier_drain_timer.one_shot = false
	multiplier_drain_timer.wait_time = MULTIPLIER_DRAIN_TICK
	multiplier_drain_timer.timeout.connect(_on_multiplier_drain_tick)
	# The side-panel multiplier bar reads this timer to show the decay.
	if ui.has_method("set_multiplier_timer"):
		ui.set_multiplier_timer(multiplier_timer)

	# Put the player in its proper starting state (full shield, start position)
	# right away, so it looks correct while the start popup is showing instead
	# of only snapping into place once the popup timer fires.
	if player and player.has_method("start"):
		player.start()
		_apply_carried_health()

	add_child(_next_wave_timer)
	_next_wave_timer.one_shot = true
	_next_wave_timer.timeout.connect(_on_next_wave_timer_timeout)

	add_child(auto_start_timer)
	auto_start_timer.one_shot = true
	auto_start_timer.wait_time = auto_start_delay
	auto_start_timer.timeout.connect(_on_auto_start_timeout)
	auto_start_timer.start()
func start_score_multipliplier_timer():#this creates a function that checks if the score multiplier should start counting dowwn
	"""(Re)start the decay countdown if the player has any points, and stop
	any drain in progress. With no points there's nothing to decay."""
	multiplier_drain_timer.stop()
	# No decay while transformed - the transformation timer replaces it.
	if multiplier_transformed:
		multiplier_timer.stop()
		return
	if _total_multiplier_points() > 0.0:
		multiplier_timer.start(MULTIPLIER_DECAY_TIME)
	else:
		multiplier_timer.stop()
	# (timeout is connected once in _ready() - connecting it here on every
	# kill only produced "already connected" errors.)

func _stop_multiplier_decay() -> void:
	multiplier_timer.stop()
	multiplier_drain_timer.stop()

# ===== MULTIPLIER POINTS =====

func add_multiplier_points(points: float) -> void:
	"""Add multiplier points (see the constants at the top). Every
	multiplier_points_per_level() bumps the multiplier up one, extra carries
	over. Any gain restarts the decay timer (and stops a drain)."""
	if points <= 0.0 or not playing:
		return
	_apply_multiplier_points(points)
	start_score_multipliplier_timer()
	_refresh_multiplier_ui()

func on_damage_dealt_multiplier(damage: int) -> void:
	add_multiplier_points(damage * POINTS_PER_DAMAGE)

func on_bubble_bounce_multiplier() -> void:
	add_multiplier_points(POINTS_PER_BUBBLE_BOUNCE)

func on_bubble_bounce_score(play_pos: Vector2) -> void:
	var gained: int = SCORE_PER_BUBBLE_BOUNCE * int(score_multiplier)
	if gained <= 0:
		return
	score += gained
	_on_mission_score()
	if not GameShell.score_dust_from(play_pos, gained, score, BUBBLE_BOUNCE_DUST_MOTES):
		ui.update_score(score)

func on_bubble_shot_pop_multiplier() -> void:
	add_multiplier_points(POINTS_PER_BUBBLE_SHOT_POP)

func _apply_multiplier_points(points: float) -> void:
	multiplier_points += points
	var cap := _max_multiplier()
	while multiplier_points >= multiplier_points_per_level() and score_multiplier < cap:
		multiplier_points -= multiplier_points_per_level()
		score_multiplier += 1
	if score_multiplier >= cap:
		multiplier_points = 0.0

func _max_multiplier() -> int:
	return MAX_TRANSFORMED_MULTIPLIER if multiplier_transformed else MAX_SCORE_MULTIPLIER

func _points_above_base_max() -> float:
	"""Points earned above the normal 4x cap (0 if below it)."""
	var base_total: float = (MAX_SCORE_MULTIPLIER - 1) * multiplier_points_per_level()
	return max(_total_multiplier_points() - base_total, 0.0)

func _total_multiplier_points() -> float:
	"""Points represented by the current multiplier + progress, counting
	from 1x / 0 (e.g. 3x with 4/10 = 24)."""
	return (score_multiplier - 1) * multiplier_points_per_level() + multiplier_points

func _set_total_multiplier_points(total: float) -> void:
	"""Set multiplier + progress from a running total (floored at 1x / 0)."""
	score_multiplier = 1
	multiplier_points = 0.0
	_apply_multiplier_points(max(total, 0.0))
	_apply_multiplier_floor()

func _apply_multiplier_floor() -> void:
	"""Test menu's "Always 4x multiplier" (TestOptions): never below 4x."""
	if TestOptions.is_on(TestOptions.ALWAYS_MAX_MULTIPLIER) and score_multiplier < MAX_SCORE_MULTIPLIER:
		score_multiplier = MAX_SCORE_MULTIPLIER
		multiplier_points = 0.0

func _lose_multiplier_points(points: float) -> void:
	"""Take points off the running total, dropping levels as needed. Leaves
	the decay timer / drain as they were unless everything is gone."""
	_set_total_multiplier_points(_total_multiplier_points() - points)
	if _total_multiplier_points() <= 0.0:
		_stop_multiplier_decay()
	_refresh_multiplier_ui()

func _on_multiplier_drain_tick() -> void:
	_lose_multiplier_points(MULTIPLIER_DRAIN_RATE * MULTIPLIER_DRAIN_TICK)

func on_player_hit_multiplier() -> void:
	_lose_multiplier_points(PLAYER_HIT_PENALTY)

func on_absorb_miss_multiplier() -> void:
	_lose_multiplier_points(ABSORB_MISS_PENALTY)

func on_bubble_absorbed_multiplier() -> void:
	"""Absorbing a bubble for its power-up uses up the multiplier: back to 1x."""
	_set_total_multiplier_points(0.0)
	start_score_multipliplier_timer()   # nothing left to decay - stops it
	_refresh_multiplier_ui()

func on_golden_multiplier() -> void:
	"""A golden astroid was destroyed: jump straight to MAX_SCORE_MULTIPLIER
	(4x, absorb-ready). Never lowers it - if the player is already at 4x or
	higher (e.g. transformed and climbing toward 8x) nothing changes."""
	if not playing:
		return
	var target: float = (MAX_SCORE_MULTIPLIER - 1) * multiplier_points_per_level()
	if _total_multiplier_points() < target:
		_set_total_multiplier_points(target)
	start_score_multipliplier_timer()
	_refresh_multiplier_ui()

func on_ability_gained_multiplier() -> void:
	"""Absorbing an enemy keeps the multiplier where it is, raises the cap
	to MAX_TRANSFORMED_MULTIPLIER and pauses decay for the transformation."""
	multiplier_transformed = true
	_stop_multiplier_decay()
	_refresh_multiplier_ui()

func on_ability_ended_multiplier() -> void:
	"""Transformation ran out (or was reverted manually): rebuild the
	multiplier from 1x using only the points earned above 4x."""
	if not multiplier_transformed:
		return  # already handled (e.g. shot out as a bubble first)
	_end_transformed_multiplier(1.0)

func on_ability_shot_out_multiplier() -> void:
	"""The player shot their ability out as a bubble: same as the
	transformation ending, but only TRANSFORM_POINTS_KEEP_FRACTION (half) of
	the points above 4x are kept."""
	if not multiplier_transformed:
		return
	_end_transformed_multiplier(TRANSFORM_POINTS_KEEP_FRACTION)

func _end_transformed_multiplier(keep_fraction: float) -> void:
	var kept: float = _points_above_base_max() * keep_fraction
	multiplier_transformed = false
	_set_total_multiplier_points(kept)
	start_score_multipliplier_timer()
	_refresh_multiplier_ui()

# Virtual method - override in child classes
func initialize_level():
	# Child classes can override to set up level-specific data
	pass


func setup_enemy_anchor_animation():
	# Create the bobbing animation for enemy anchor
	var tween_x = create_tween().set_loops().set_parallel(false).set_trans(Tween.TRANS_SINE)
	tween_x.tween_property(enemy_anchor, "position:x", enemy_anchor.position.x + 3, 1.0)
	tween_x.tween_property(enemy_anchor, "position:x", enemy_anchor.position.x - 3, 1.0)
	
	var tween_y = create_tween().set_loops().set_parallel(false).set_trans(Tween.TRANS_BACK)
	tween_y.tween_property(enemy_anchor, "position:y", enemy_anchor.position.y + 3, 1.5).set_ease(Tween.EASE_IN_OUT)
	tween_y.tween_property(enemy_anchor, "position:y", enemy_anchor.position.y - 3, 1.5).set_ease(Tween.EASE_IN_OUT)

# Virtual method - override for custom spawn patterns
func spawn_enemies():
	# Default spawn pattern - 9x3 grid with random enemy selection
	for x in range(9): 
		for y in range(3):
			spawn_enemy_at_position(x, y)

func spawn_enemy_at_position(x, y):
	if enemy_scenes.size() == 0:
		push_error("No enemy scenes defined in level!")
		return
	
	# Randomly select an enemy from available scenes
	var enemy_scene = enemy_scenes[randi() % enemy_scenes.size()]
	var e = enemy_scene.instantiate()
	
	# Default position calculation
	var pos = Vector2(x * (16 + 8) + 24, 16 * 3 + y * 40)
	note_spawn(0.0)
	
	add_child(e)
	if e.has_method("start"):
		e.start(pos)
	
	# Set common properties
	e.anchor = enemy_anchor
	if e.has_signal("died"):
		e.died.connect(_on_enemy_died)

func _on_enemy_died(value):
	# Gray Bounty Hunter power-up (Stats "player"/"kill_score_mult") scales
	# every kill's points. Fractions are carried over to later kills so the
	# average is exact (see PlayerPowerUps.whole_damage()).
	var gained: int = PlayerPowerUps.whole_damage("kill_score",
		float(value * score_multiplier) * float(Stats.get_stat("player", "kill_score_mult")))
	score += gained
	_on_mission_score()
	# Sparkly dust flies from the enemy to the HUD score and the displayed
	# score climbs as it lands (GameShell / score_dust.gd). `score` itself is
	# already final here. Falls back to a plain update if there's no HUD.
	if not GameShell.score_dust(gained, score):
		ui.update_score(score)
	camera.add_trauma(0.5)
	# Kill bonus on top of the damage points already earned through
	# BaseEnemy.take_damage(). Also refreshes the HUD and the player's copy.
	# (x4 with the Test menu's "Kills charge multiplier x4" - TestOptions.)
	var kill_points := POINTS_PER_KILL
	if TestOptions.is_on(TestOptions.KILL_POINTS_X4):
		kill_points *= 4.0
	add_multiplier_points(kill_points)

# ===== SQUAD HELPER =====
# Shared by any level that wants squad-based enemies (groups that fly down
# and attack together as one choreographed unit - see enemies/yellow_squad.gd
# for the actual behavior). Used by levels/squad_wave_level.gd, the shared
# base for any level built as a numbered list of waves (see that file for an
# example of building a whole level's enemy layout on top of this).
func spawn_squad(enemy_scene: PackedScene, start_pos: Vector2, end_pos: Vector2, start_delay: float = 0.0, circle_progress: float = 0.5, diagonal_vx: float = 0.0, squad_size: int = 4) -> BeeSquad:
	"""Spawn one BeeSquad and wire it into this level: `enemy_scene` fills
	its ranks, and it travels in a straight line from `start_pos` to
	`end_pos` (typically just off one edge of the screen to just off
	another - see levels/squad_wave_level.gd's side+percent helper),
	pausing to circle `circle_progress` of the way along that line (0.0-1.0;
	0.5 is halfway). `start_delay` parks it for that many seconds before it
	starts moving, so multiple squads in one wave can stagger their
	entrances, `diagonal_vx` adds sideways (perpendicular to the line of
	travel) drift to a member's solo departure after its own loop (0 = none),
	and `squad_size` is how many enemies fly in it. The squad's kills are
	wired straight into this level's own scoring (_on_enemy_died()), same as
	any other enemy."""
	var squad := BeeSquad.new()
	squad.enemy_scene = enemy_scene
	squad.start_pos = start_pos
	squad.end_pos = end_pos
	squad.start_delay = start_delay
	squad.circle_progress = circle_progress
	squad.diagonal_vx = diagonal_vx
	squad.squad_size = squad_size
	squad.enemy_died.connect(_on_enemy_died)
	note_spawn(start_delay)
	add_child(squad)
	return squad


# ===== SOLO HELPER =====
# Shared by any level that wants a single bee-style enemy flying across
# the screen on its own instead of as part of a squad (see
# enemies/yellow_solo.gd). Used by levels/squad_wave_level.gd, alongside
# spawn_squad() above - see that file's WAVES FORMAT comment for the
# "solos" list.
func spawn_solo(enemy_scene: PackedScene, start_pos: Vector2, end_pos: Vector2, start_delay: float = 0.0) -> BeeSolo:
	"""Spawn one BeeSolo and wire it into this level: `enemy_scene` fills
	it, and it flies in a straight line from `start_pos` to `end_pos`
	(typically just off one edge of the screen to just off the opposite
	edge), weaving in a sine curve and looping halfway there exactly like a
	squad member does - see enemies/yellow_solo.gd. `start_delay` parks it
	for that many seconds before it starts, same purpose as spawn_squad()'s.
	Its kill is wired straight into this level's own scoring
	(_on_enemy_died()), same as any other enemy."""
	var solo := BeeSolo.new()
	solo.enemy_scene = enemy_scene
	solo.start_pos = start_pos
	solo.end_pos = end_pos
	solo.start_delay = start_delay
	solo.enemy_died.connect(_on_enemy_died)
	note_spawn(start_delay)
	add_child(solo)
	return solo


# ===== HIVE SOLO HELPER =====
# Shared by any level that wants a hive-style enemy playing its own
# "slow march" pattern (see enemies/hive_solo.gd's header comment). Used by
# levels/hive_level.gd and SquadWaveLevel.spawn_hive_wave().
func spawn_hive_solo(enemy_scene: PackedScene, start_pos: Vector2, end_pos: Vector2, start_delay: float = 0.0) -> HiveSolo:
	"""Spawn one HiveSolo and wire it into this level: `enemy_scene` fills
	it, spawns at `start_pos` (normally just off-screen), and creeps in a
	straight line toward `end_pos`, stopping every third of the way across
	the screen to shake and fire a wall volley (see enemies/hive_solo.gd).
	`start_delay` parks it at start_pos for that many seconds first. Its kill
	is wired into this level's own scoring (_on_enemy_died())."""
	var solo := HiveSolo.new()
	solo.enemy_scene = enemy_scene
	solo.start_pos = start_pos
	solo.end_pos = end_pos
	solo.start_delay = start_delay
	solo.enemy_died.connect(_on_enemy_died)
	note_spawn(start_delay)
	add_child(solo)
	return solo


# ===== HIVE SQUAD HELPER =====
# A pair of hive enemies that creep down side by side, merge a third of the
# way down, shake out of sync, and fire an 8-way wall volley - see
# enemies/hive_squad.gd. Used by levels/hive_level.gd and
# SquadWaveLevel.spawn_hive_squad_wave().
func spawn_hive_squad(enemy_scene: PackedScene, start_pos: Vector2, end_pos: Vector2, start_delay: float = 0.0) -> HiveSquad:
	"""Spawn one HiveSquad (always 2 enemies) whose pair is centered on the
	straight line from `start_pos` (normally just off-screen) to `end_pos`.
	`start_delay` parks it at start_pos for that many seconds first. Kills
	are wired into this level's own scoring (_on_enemy_died())."""
	var squad := HiveSquad.new()
	squad.enemy_scene = enemy_scene
	squad.start_pos = start_pos
	squad.end_pos = end_pos
	squad.start_delay = start_delay
	squad.enemy_died.connect(_on_enemy_died)
	note_spawn(start_delay)
	add_child(squad)
	return squad


# ===== BOSS HELPER =====
# Shared bookkeeping for a boss fight shaped like enemies/yellow_miniboss.gd's:
# the boss periodically retreats offscreen and invincible, the level spawns a
# wave of "add" enemies to fight in the meantime, and once every add is dead
# the boss comes back and picks up where it left off. The boss scene itself,
# and exactly which adds to spawn on each retreat, are still up to the level
# (see levels/squad_wave_level.gd's _spawn_boss_wave()/_on_boss_retreat_started())
# - this just tracks "how many adds are still alive" so every level with this
# kind of fight doesn't have to reimplement that counting from scratch.
var _active_boss: Node = null
var _boss_adds_remaining: int = 0

func spawn_boss(boss_scene: PackedScene, spawn_pos: Vector2) -> Node:
	"""Instantiate a boss scene, add it to the level, hook its `died` signal
	up to scoring same as any other enemy, and remember it as the active boss
	so resolve_boss_add_death() can call back into it later. Returns the boss
	instance so the caller can connect its own scene-specific signals (e.g.
	BeeMiniboss's `retreat_started`) - those aren't generic enough to wire
	up here."""
	var boss = boss_scene.instantiate()
	add_child(boss)
	if boss.has_signal("died"):
		boss.died.connect(_on_enemy_died)
	_active_boss = boss
	note_spawn(0.0)
	if boss.has_method("start"):
		boss.start(spawn_pos)
	return boss

func start_boss_add_wave(add_count: int) -> void:
	"""Call once the level has spawned this retreat's add enemies/squads -
	add_count is how many individual enemies need to die before the boss
	should come back (e.g. the sum of each spawned squad's own squad_size).
	resolve_boss_add_death() below counts them down."""
	_boss_adds_remaining = add_count

func resolve_boss_add_death(_value: int = 0) -> void:
	"""Connect this to each add's `died`/`enemy_died` signal. Once every add
	from the current retreat wave is gone, tells the boss to come back (if it
	has a resume_after_adds() method - same contract as
	enemies/yellow_miniboss.gd)."""
	_boss_adds_remaining -= 1
	if _boss_adds_remaining <= 0 and is_instance_valid(_active_boss) and _active_boss.has_method("resume_after_adds"):
		_active_boss.resume_after_adds()


# ===== ASTROID / DRIFT HELPER =====
# Shared by any level that wants a straight-line-drifting enemy (see
# enemies/astroid_enemy.gd - drift with a slow spin, no shooting or diving).
# Used directly by levels/astroid_level.gd, and via squad_wave_level.gd's
# "drift" wave pattern (see that file's header comment) by any level built on
# SquadWaveLevel. Lives here (not on astroid_enemy.gd itself) so it follows
# the same pattern as spawn_squad()/spawn_solo()/spawn_boss() above: every
# level gets it for free just by extending BaseLevel, with nothing to
# redefine locally.
func spawn_astroid(config: Dictionary) -> void:
	"""Spawns one astroid (or any enemy scene with a launch(start, end,
	speed) method) from a labeled config - keeps every call self-explanatory
	instead of relying on argument order.
	"scene" - which astroid_*.tscn to use (e.g. preload("res://enemies/astroid_medium.tscn"))
	"start" - Vector2 position where it appears
	"end" - Vector2 that sets its direction (it keeps traveling straight
	past this point - it doesn't stop there)
	"speed" - how fast it travels, in pixels/second
	"armor" - OPTIONAL - armor points (blue outline), see base_enemy.gd
	"hold_at_y" - OPTIONAL - y (px) where it stops and waits to be killed
	"group" - OPTIONAL - node group to add it to (so a level can find it later)
	Pushes a clear error (and skips the spawn) instead of letting Godot throw
	a raw "Invalid call" if "scene" is missing or the instantiated scene
	doesn't actually have a launch() method - this exact call has silently
	failed to reach the device before (see astroid_enemies_and_level notes on
	the launch() history), so it's worth guarding here."""
	var scene: PackedScene = config.get("scene")
	if scene == null:
		push_error("%s: spawn_astroid() called with no \"scene\" in its config" % scene_file_path)
		return
	var start_pos: Vector2 = config.get("start", Vector2.ZERO)
	var end_pos: Vector2 = config.get("end", Vector2.ZERO)
	var speed: float = config.get("speed", 20.0)

	var a = scene.instantiate()
	add_child(a)
	if not a.has_method("launch"):
		push_error("%s: %s has no launch(start, end, speed) method - spawn_astroid() only works with an enemy script like enemies/astroid_enemy.gd" % [scene_file_path, scene.resource_path])
		a.queue_free()
		return
	a.launch(start_pos, end_pos, speed)
	if config.has("armor") and a.has_method("set_armor"):
		a.set_armor(config["armor"])
	if config.has("hold_at_y") and "hold_at_y" in a:
		a.hold_at_y = config["hold_at_y"]
	if config.get("group", "") != "":
		a.add_to_group(config["group"])
	note_spawn(0.0)
	if a.has_signal("died"):
		a.died.connect(_on_enemy_died)


# ===== FLOWER HELPER =====
# Spawns a falling-leaf flower (see enemies/flower_enemy.gd). Same labeled-
# config style as spawn_astroid() above, so every level gets it for free.
func spawn_flower(config: Dictionary) -> void:
	"""Spawns one flower that floats down like a leaf.
	"scene" - the flower scene (e.g. preload("res://enemies/flower_enemy.tscn"))
	"start" - Vector2 where it appears
	"start_delay" - optional, seconds it waits (hidden) before it starts falling
	Optional - any other key overrides that export on flower_enemy.gd for
	just this flower, e.g.:
	"fall_speed" - how fast it sinks, pixels/second
	"sway_width" - how far it swings left/right, pixels
	"sway_time" - seconds for one full left-right-left swing
	"swings_before_fire" - full swings between laser attacks
	"charge_time" / "laser_time" - seconds charging / seconds the laser is on
	"laser_damage" - damage per laser hit"""
	var scene: PackedScene = config.get("scene")
	if scene == null:
		push_error("%s: spawn_flower() called with no \"scene\" in its config" % scene_file_path)
		return
	var start_pos: Vector2 = config.get("start", Vector2.ZERO)
	var overrides := {}
	for key in config:
		if key != "scene" and key != "start":
			overrides[key] = config[key]

	var f = scene.instantiate()
	add_child(f)
	if not f.has_method("launch"):
		push_error("%s: %s has no launch() method - spawn_flower() only works with enemies/flower_enemy.gd" % [scene_file_path, scene.resource_path])
		f.queue_free()
		return
	f.launch(start_pos, overrides)
	note_spawn(float(config.get("start_delay", 0.0)))
	if f.has_signal("died"):
		f.died.connect(_on_enemy_died)


func spawn_flower_squad(config: Dictionary) -> FlowerSquad:
	"""Spawns a squad of 3 flowers falling in a synced zig-zag column that
	stops to fire together at each of its attack_heights (see
	enemies/flower_squad.gd).
	"scene" - the flower scene (e.g. preload("res://enemies/flower_enemy.tscn"))
	"start" - Vector2 where the front (lowest) flower appears; the other two
	line up above it
	"start_delay" - optional, seconds the squad waits (hidden) before it starts falling
	Optional - squad settings "spacing", "attack_heights" (e.g. [0.0, 0.4]), or
	any flower setting (same keys as spawn_flower(), e.g. "fall_speed",
	"sway_width", "swings_before_fire") applied to all three flowers."""
	var scene: PackedScene = config.get("scene")
	if scene == null:
		push_error("%s: spawn_flower_squad() called with no \"scene\" in its config" % scene_file_path)
		return null
	var start_pos: Vector2 = config.get("start", Vector2.ZERO)
	var overrides := {}
	for key in config:
		if key != "scene" and key != "start":
			overrides[key] = config[key]

	note_spawn(float(config.get("start_delay", 0.0)))
	var squad := FlowerSquad.new()
	squad.name = "FlowerSquad"
	add_child(squad)
	for f in squad.setup(scene, start_pos, overrides):
		if f.has_signal("died"):
			f.died.connect(_on_enemy_died)
	return squad


func _process(delta):
	_level_time += delta
	if playing and not _wave_running and _pending_spawns == 0 \
			and get_tree().get_nodes_in_group("enemies").size() == 0:
		handle_wave_completion()

func handle_wave_completion():
	_next_wave_timer.stop()
	current_wave += 1

	if current_wave < max_waves:
		_run_wave()
		wave_cleared(current_wave)  # Optional callback
	else:
		# Stop _process() from calling this again before the scene actually
		# finishes changing (change_levels() below can go a frame or more
		# without pausing the tree - e.g. change_scene_to_file() itself is
		# deferred to the end of the frame, and the no-power-ups-earned path
		# through _offer_run_powerup_choice() doesn't pause at all). Without
		# this, "enemies == 0 and playing" would still be true on the very
		# next _process() call and this whole branch would fire again,
		# calling GameProgress.on_level_won() a second time with
		# pending_node_id already reset to -1 - corrupting current_node_id
		# and making the overworld (and any run power-ups picked afterward)
		# look like progress reset.
		playing = false
		change_levels()

func _run_wave() -> void:
	"""Runs spawn_enemies() for current_wave. spawn_enemies() (or the wave
	function it calls) may await dialogue/waits; until it returns the wave
	counts as running, so the next wave can't start underneath it. Once it
	returns, starts the next-wave timer if the wave asked for one (see
	next_wave_after_last_spawn())."""
	_wave_serial += 1
	var my_serial := _wave_serial
	_wave_running = true
	_next_wave_gap = -1.0
	_wave_last_spawn_time = _level_time
	await spawn_enemies()
	if my_serial != _wave_serial or not is_inside_tree():
		return
	_wave_running = false
	if _next_wave_gap >= 0.0 and playing and current_wave + 1 < max_waves:
		var wait_time: float = max(_wave_last_spawn_time - _level_time, 0.0) + _next_wave_gap
		_next_wave_timer.start(max(wait_time, 0.01))

func _on_next_wave_timer_timeout() -> void:
	# Never time out into the end of the level - the last wave still has to
	# be cleared (handled by _process()).
	if playing and not _wave_running and current_wave + 1 < max_waves:
		handle_wave_completion()

## Call from inside a wave function: start the NEXT wave `seconds` after this
## wave's last enemy spawns (its largest start_delay), even if enemies from
## this wave are still alive. If the player clears the screen first, the next
## wave still comes early. 0 = right as the last enemy spawns.
func next_wave_after_last_spawn(seconds: float) -> void:
	_next_wave_gap = max(seconds, 0.0)

## Spawn helpers call this so the level knows when a wave's last enemy
## appears (for next_wave_after_last_spawn()). `start_delay` = seconds from
## now until this spawn actually enters. Call it yourself from any custom
## spawn code that doesn't go through the helpers above.
func note_spawn(start_delay: float = 0.0) -> void:
	_wave_last_spawn_time = max(_wave_last_spawn_time, _level_time + max(start_delay, 0.0))

## For spawns that don't exist in the scene yet (e.g. a drift enemy waiting
## on a start_delay timer): hold_wave_for_spawn() before, release_wave_spawn()
## once it's been added, so an empty screen in between doesn't count as the
## wave being cleared.
func hold_wave_for_spawn() -> void:
	_pending_spawns += 1

func release_wave_spawn() -> void:
	_pending_spawns = max(_pending_spawns - 1, 0)


# ===== GREEN BORDERS =====
# Any asteroid in any level can come in with a green border: only a jump destroys it, and
# it goes off in a big green shockwave (BaseEnemy.set_jump_kill()).
const GREEN_BORDER_CHANCE := 0.05   # 0-1, also for the pieces medium ones break into

## Override to return false while a level doesn't want random green borders.
func has_random_greens() -> bool:
	return true


func _on_child_entered(node: Node) -> void:
	if node is AstroidEnemy and not (node is GrayEnemy) and has_random_greens() and randf() < GREEN_BORDER_CHANCE:
		_give_green_border.call_deferred(node)   # once the spawn code has finished setting it up


## Leaves out the ones with a job of their own: parked mission targets, armored and golden
## ones, and the rainbow boss's ring.
func _give_green_border(astroid: AstroidEnemy) -> void:
	if not is_instance_valid(astroid) or not astroid.is_alive or astroid.jump_kill:
		return
	if astroid.hold_at_y >= 0.0 or astroid.armor > 0 or astroid.grants_max_multiplier \
			or astroid.squad_controlled or not astroid.damage_only_from.is_empty():
		return
	astroid.set_jump_kill(true)


# ===== DIALOGUE =====
# Two kinds of dialogue box (drawn by GameShell - see dialogue_ui.gd):
#
#   say(text, options)    - side box in the left panel, above the portrait.
#                           Does NOT pause. Several in a row queue up.
#                           `say(...)` carries straight on; `await say(...)`
#                           waits until that line has faded out.
#   talk(lines, options)  - center box over the play area. PAUSES the game
#                           until the player clicks through every line
#                           (shoot / start to advance). Always use
#                           `await talk(...)` so the wave waits for it.
#   show_info(config)     - tutorial card (title, looping video clip, key
#                           caps, text) over the middle; pauses until closed.
#   ask(text, choices, options) - center box with options to pick from
#                           (pauses like talk). `var c: int = await ask(...)`
#                           gives the index of the picked option.
#
# options (all optional, labeled like the spawn configs):
#   "speaker"  - name shown above the text, e.g. "Frog"
#   "portrait" - face to show in the HUD portrait while this line is up: a
#                res:// path or Texture2D, e.g. the Player_*_Asset.png sheets
#                (full 2048x2048 HUD sheets are cropped to the portrait window
#                automatically). Leave out for the pilot's neutral face.
#   "duration" - say() only: seconds the line stays up after typing out
#                (default scales with the line's length)
#
# talk() lines can be one String, or an Array of Strings and/or Dictionaries
# ({"text": ..., "speaker": ..., "portrait": ...}) - per-line keys override
# the shared `options`. See levels/a_test.gd for a worked example.

func say(text: String, options: Dictionary = {}) -> void:
	await GameShell.say(text, options)


# ===== FORCED FUSION POWER-UP =====
# Call from inside a wave function: until clear_fusion_powerup(), every power
# bubble fusion (two bubbles combining) grants exactly `powerup_id` instead of
# a random power-up from the bubble's pool. Example (levels/a_test.gd):
#     force_fusion_powerup("gray_penetration")
#     ... wave ...
#     clear_fusion_powerup()
# Resets automatically when any level loads.
func force_fusion_powerup(powerup_id: String) -> void:
	PlayerPowerUps.fusion_powerup_override_id = powerup_id

func clear_fusion_powerup() -> void:
	PlayerPowerUps.fusion_powerup_override_id = ""


# ===== BOMB RINGS =====
# Everything for the "bombs behind armored astroid rings" encounter, so any
# level can use it (levels/tutorial.gd wave 5, levels/a_test.gd):
#
#   spawn_bomb_ring(config)            - one bomb inside a ring of armored astroids
#   bomb_rings_left()                  - true while any ring is still around
#   await run_bomb_ring_challenge(opt) - the whole encounter: three rings plus
#                                        golden astroid / gray bee supply drops
#                                        until every ring is gone

# Bomb: 1 health, explodes when shot for 5 damage to every enemy nearby (and
# hurts the player if they're in the blast - see enemies/bomb_enemy.gd).
const BOMB := preload("res://enemies/bomb.tscn")
const BombRingFormationScript := preload("res://enemies/bomb_ring_formation.gd")
# Default scenes for the bomb-ring encounter. Named BOMB_RING_* so they don't
# clash with SquadWaveLevel's ASTROID_SMALL / ASTROID_GOLDEN / GRAY_BEE.
const BOMB_RING_ASTROID := preload("res://enemies/astroid_small.tscn")
const BOMB_RING_GOLDEN := preload("res://enemies/astroid_golden.tscn")
const BOMB_RING_BEE := preload("res://enemies/gray_bee.tscn")
# How far above the screen a ring starts.
const BOMB_RING_ENTRY_MARGIN := 24.0
# How far outside the screen supply drops start/end.
const BOMB_RING_SUPPLY_MARGIN := 48.0

# The three-ring layout run_bomb_ring_challenge() uses by default. The middle
# ring comes in first: it has the furthest to fall, and the side rings overlap
# it horizontally, so giving it a head start keeps them from bunching up on
# the way down (3s at 30 px/s puts it ~90px ahead - about one ring's height).
const DEFAULT_BOMB_RINGS := [
	{"center_percent": 0.5, "stop_percent": 0.48},
	{"center_percent": 0.25, "stop_percent": 0.2, "start_delay": 3.0},
	{"center_percent": 0.75, "stop_percent": 0.2, "start_delay": 3.0},
]


# A bomb guarded by a tight ring of thick-outlined (2 armor) astroids. The
# ring is packed densely enough that shots can't slip through to the bomb.
# It slides down, stops, and then just sits there with the astroids slowly
# orbiting the bomb until it's dealt with. Shooting the bomb (once you've
# broken through) blows up the whole ring - 5 damage beats 2 armor.
#   enemy          - OPTIONAL - ring astroid scene, defaults to small astroids
#   armor          - OPTIONAL - armor on each ring astroid, default 2
#   radius         - OPTIONAL - px from the bomb to the ring, default 36
#   spacing        - OPTIONAL - px between ring astroid centers, default 17
#                    (14 astroids at the default radius). Small astroids are
#                    ~14px across, so this leaves only a 2-4px gap as they
#                    spin. 24 (the old default) let shots slip through in
#                    playtesting - keep it under ~18.
#   speed          - OPTIONAL - px/s while sliding down, default 30
#   stop_percent   - OPTIONAL - how far down the screen the bomb stops
#                    (0.0 top - 1.0 bottom), default 0.3
#   center_percent - OPTIONAL - where across the screen (0.0-1.0), default 0.5
#   orbit_speed    - OPTIONAL - degrees/s the ring turns, default 20
#   start_delay    - OPTIONAL - seconds before it starts coming in
#   keep_moving    - OPTIONAL - true = never stops (stop_percent is ignored):
#                    keeps falling at `speed` and despawns off the bottom.
#                    Used to ride a bomb ring down inside spawn_astroid_ring()
#                    (see levels/a_test.gd).
#   start_y        - OPTIONAL - px, where the bomb's center starts (default
#                    just above the screen). Set it to match another formation.
func spawn_bomb_ring(config: Dictionary) -> void:
	var start_delay: float = config.get("start_delay", 0.0)
	if start_delay <= 0.0:
		_spawn_bomb_ring_now(config)
		return
	note_spawn(start_delay)
	hold_wave_for_spawn()
	get_tree().create_timer(start_delay, false).timeout.connect(_spawn_delayed_bomb_ring.bind(config))


func _spawn_delayed_bomb_ring(config: Dictionary) -> void:
	release_wave_spawn()
	_spawn_bomb_ring_now(config)


func _spawn_bomb_ring_now(config: Dictionary) -> void:
	var size: Vector2 = get_viewport_rect().size
	var scene: PackedScene = config.get("enemy", BOMB_RING_ASTROID)
	var radius: float = config.get("radius", 36.0)
	var spacing: float = config.get("spacing", 17.0)
	var armor: int = config.get("armor", 2)

	var formation = BombRingFormationScript.new()
	formation.radius = radius
	formation.fall_speed = config.get("speed", 30.0)
	formation.stop_y = size.y * float(config.get("stop_percent", 0.3))
	formation.orbit_speed = deg_to_rad(config.get("orbit_speed", 20.0))
	formation.keep_moving = config.get("keep_moving", false)
	formation.despawn_y = size.y + radius + BOMB_RING_ENTRY_MARGIN
	# Start fully above the screen (unless start_y says otherwise).
	formation.center = Vector2(size.x * float(config.get("center_percent", 0.5)), float(config.get("start_y", -radius - BOMB_RING_ENTRY_MARGIN)))
	add_child(formation)

	var count := int(ceil(TAU * radius / spacing))
	for i in count:
		var a = scene.instantiate()
		a.position = formation.center + Vector2.from_angle(TAU * i / count) * radius
		a.squad_controlled = true   # the formation moves it; never launched, so no drift/despawn
		add_child(a)
		if a.has_method("set_armor"):
			a.set_armor(armor)
		if a.has_signal("died"):
			a.died.connect(_on_enemy_died)
		formation.astroids.append(a)

	var bomb = BOMB.instantiate()
	bomb.position = formation.center
	add_child(bomb)
	if bomb.has_signal("died"):
		bomb.died.connect(_on_enemy_died)
	formation.bomb = bomb
	note_spawn(0.0)


## True while any bomb ring is on screen OR still waiting on its start_delay
## (delayed spawns are counted in _pending_spawns).
func bomb_rings_left() -> bool:
	return not get_tree().get_nodes_in_group("bomb_rings").is_empty() or _pending_spawns > 0


## The full bomb-ring encounter. Spawns the rings, then - while any ring is
## left - keeps sending a golden astroid followed by a gray bee straight down
## the screen in random lanes. Returns once every ring is gone, so a wave
## function can `await run_bomb_ring_challenge()` and carry on afterward.
##
## Ways through (normal shots do 1 damage vs. 2 armor, so they're useless):
##   - shoot the golden astroid (4x), absorb the gray bee, fire its bubble
##     next to a ring and pop it - the pop damage sets the bomb off
##   - combine two bubbles: during the encounter a fusion always grants
##     `fusion_powerup` (Penetrator Rounds by default), whose shots go
##     through a ring astroid and hit the bomb behind it
##   - jump onto a bomb - but the blast burns you once you land
##
## Every option is OPTIONAL:
##   rings            - Array of spawn_bomb_ring() configs, default DEFAULT_BOMB_RINGS
##   supply_interval  - seconds between golden astroids, default 11
##   supply_bee_delay - seconds after the golden astroid that the bee follows, default 2.5
##   lanes            - Array of 0.0-1.0 screen positions supply drops pick from
##   golden_speed     - px/s, default 35
##   bee_speed        - px/s, default 30
##   fusion_powerup   - power-up id every bubble fusion grants during the
##                      encounter, default "gray_penetration" ("" = random as usual)
##   supply           - false = no golden astroid / gray bee drops from here
##                      (the level sends its own); still waits for every ring.
##                      Default true
func run_bomb_ring_challenge(options: Dictionary = {}) -> void:
	var fusion_id: String = options.get("fusion_powerup", "gray_penetration")
	if fusion_id != "":
		force_fusion_powerup(fusion_id)

	for ring_config in options.get("rings", DEFAULT_BOMB_RINGS):
		spawn_bomb_ring(ring_config)

	var interval: float = options.get("supply_interval", 11.0)
	var bee_delay: float = options.get("supply_bee_delay", 2.5)
	var lanes: Array = options.get("lanes", [0.15, 0.3, 0.5, 0.7, 0.85])
	var send_supply: bool = options.get("supply", true)
	while bomb_rings_left() and not send_supply:
		if not await _wait_while_bomb_rings_left(0.25):
			break
	while send_supply and bomb_rings_left():
		var gold_lane: float = lanes.pick_random()
		_spawn_bomb_ring_supply(BOMB_RING_GOLDEN, gold_lane, options.get("golden_speed", 35.0))
		var rings_remain: bool = await _wait_while_bomb_rings_left(bee_delay)
		if not rings_remain:
			break
		var bee_lane: float = lanes.pick_random()
		while lanes.size() > 1 and is_equal_approx(bee_lane, gold_lane):
			bee_lane = lanes.pick_random()
		_spawn_bomb_ring_supply(BOMB_RING_BEE, bee_lane, options.get("bee_speed", 30.0))
		rings_remain = await _wait_while_bomb_rings_left(interval - bee_delay)
		if not rings_remain:
			break

	if is_inside_tree() and fusion_id != "":
		clear_fusion_powerup()


# One enemy drifting straight down the screen at `lane` (0.0-1.0 across).
func _spawn_bomb_ring_supply(scene: PackedScene, lane: float, speed: float) -> void:
	var size: Vector2 = get_viewport_rect().size
	var x: float = size.x * lane
	spawn_astroid({
		"scene": scene,
		"start": Vector2(x, -BOMB_RING_SUPPLY_MARGIN),
		"end": Vector2(x, size.y + BOMB_RING_SUPPLY_MARGIN),
		"speed": speed,
	})


# Waits up to `seconds`, but stops early once the last ring is gone (so the
# wave doesn't sit around after the final bomb). Returns true if rings are
# still left afterward, false if they're all gone or the level was left.
func _wait_while_bomb_rings_left(seconds: float) -> bool:
	var remaining := seconds
	while remaining > 0.0:
		var step: float = minf(0.25, remaining)
		await wait(step)
		if not is_inside_tree():
			return false
		remaining -= step
		if not bomb_rings_left():
			return false
	return bomb_rings_left()

func talk(lines, options: Dictionary = {}) -> void:
	# Don't fight over the pause with something else that already holds it
	# (pause menu, power-up popup, absorb freeze) - wait it out first.
	while get_tree().paused:
		await get_tree().process_frame
	is_dialogue_active = true
	get_tree().paused = true
	await GameShell.talk(lines, options)
	is_dialogue_active = false
	if is_inside_tree():
		get_tree().paused = false

## Center box with a question and options to pick from - pauses the game
## like talk(). Returns the index of the option picked (0 = first):
##     var choice: int = await ask("What'll it be?", ["Start Tutorial", "Forge Signature"], {"speaker": "Red Frog", "portrait": FACE_RED})
##     if choice == 0: ...
## Up/down (or left/right) moves the cursor, shoot / start picks.
func ask(text: String, choices: Array, options: Dictionary = {}) -> int:
	while get_tree().paused:
		await get_tree().process_frame
	is_dialogue_active = true
	get_tree().paused = true
	var picked: int = await GameShell.ask(text, choices, options)
	is_dialogue_active = false
	if is_inside_tree():
		get_tree().paused = false
	return picked

## Tutorial / info card over the middle of the screen - pauses the game until
## the player closes it (shoot / start). See info_card.gd. Example:
##     await show_info({
##         "title": "Movement",
##         "video": "res://Art assets/Tutorial/movement.ogv",
##         "keys": [["W"], ["A", "S", "D"]],
##         "text": "Optional explanation line.",
##     })
## Each key cap lights up while the player holds that key.
func show_info(config: Dictionary) -> void:
	while get_tree().paused:
		await get_tree().process_frame
	is_dialogue_active = true
	get_tree().paused = true
	await GameShell.show_info(config)
	is_dialogue_active = false
	if is_inside_tree():
		get_tree().paused = false

## Pause-aware wait for wave functions: `await wait(2.0)`. Stops counting
## while the game is paused.
func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


# Virtual method - called when a wave is cleared
func wave_cleared(wave_number):
	# Child classes can override for wave-specific logic
	pass

# Virtual method - override for custom level progression
func change_levels():
	# "Complete the level" missions (checked before any healing, so the
	# health missions see the health you actually finished on).
	mission_progress(Missions.COMPLETE_LEVEL)
	_complete_health_missions()
	# Meticulous Mending (white): heal a share of max health on clearing a level.
	load("res://player/player_seed_powers.gd").heal_after_level(player)
	if GameProgress.is_active():
		# Health carries over to the run's next level (applied in new_game()).
		if player and player.max_shield > 0:
			GameProgress.run_health_fraction = clampf(float(player.shield) / float(player.max_shield), 0.0, 1.0)
		# Launched from the overworld - award shop currency equal to this
		# level's final score (see stats.gd's currency section / the
		# overworld shop in levels/shop.gd), then offer a choice of power-ups
		# to keep for the rest of the run (see _offer_run_powerup_choice() -
		# whatever was earned this level, always topped up with at least one
		# guaranteed gray power-up choice), which reports the win back to
		# GameProgress once the player picks instead of following this
		# level's own hardcoded next-level logic below.
		Stats.add_currency(score)
		_offer_run_powerup_choice()
		return

	if level_paths.has("next_level"):
		GameShell.change_scene(level_paths["next_level"])
	else:
		# Default behavior - go to next level numerically
		var current_scene = scene_file_path
		var level_num = current_scene.get_file().trim_suffix(".tscn").substr(6).to_int()
		var next_level = "res://levels/level_%d.tscn" % (level_num + 1)

		if ResourceLoader.exists(next_level):
			GameShell.change_scene(next_level)
		else:
			# If no next level exists, go to victory screen or title
			GameShell.change_scene("res://levels/title_screen.tscn")

func _offer_run_powerup_choice() -> void:
	"""Called at the end of a level that's part of an overworld run. If the
	player earned at least MAX_POWERUP_CHOICES distinct power-ups this level
	(see Stats.collected_powerups), offer that many of them (chosen at
	random) as a small choice popup. Otherwise - including earning none at
	all - offer every power-up they did earn PLUS exactly one random gray
	power-up (see PlayerPowerUps.GRAY_POWERUPS / get_random_gray_powerup()),
	so the player always has at least one guaranteed extra choice on top of
	whatever they earned. Either way, only the one power-up the player picks
	gets added to Stats.run_modifiers and carried into future levels."""
	# Power-ups the player already owned for the run keep this level's
	# level-ups automatically (Stats.carry_owned_level_ups()) - they don't
	# need a card. Anything already at max level has nothing left to give.
	var carried: Array = Stats.carry_owned_level_ups()
	var earned_ids: Array = []
	for powerup_id in _unique_collected_powerup_ids():
		if powerup_id in carried:
			continue
		if Stats.get_run_powerup_level(powerup_id) >= PlayerPowerUps.get_max_level_for_id(powerup_id):
			continue
		earned_ids.append(powerup_id)
	earned_ids.shuffle()

	var offered_powerups: Array = []
	if earned_ids.size() >= MAX_POWERUP_CHOICES:
		var offered_ids: Array = earned_ids.slice(0, MAX_POWERUP_CHOICES)
		for powerup_id in offered_ids:
			offered_powerups.append(PlayerPowerUps.get_powerup_by_id(powerup_id))
	else:
		for powerup_id in earned_ids:
			offered_powerups.append(PlayerPowerUps.get_powerup_by_id(powerup_id))
		# The bonus gray card needs the Auto-Enhancements permanent upgrade.
		if load("res://upgrades.gd").owns("auto_enhance"):
			var gray_powerup: Dictionary = PlayerPowerUps.get_random_gray_powerup(earned_ids)
			if not gray_powerup.is_empty():
				offered_powerups.append(gray_powerup)

	# Tag each card with the level picking it gives you - every level picked
	# up this level counts (collected twice -> "LV 2/3"), see
	# PlayerPowerUps.level_after_keeping() / with_level_info().
	var labeled: Array = []
	for powerup: Dictionary in offered_powerups:
		labeled.append(PlayerPowerUps.with_level_info(powerup, PlayerPowerUps.level_after_keeping(powerup)))
	offered_powerups = labeled

	if offered_powerups.is_empty():
		# Only possible if the player earned nothing AND GRAY_POWERUPS is
		# somehow empty - nothing to offer, so skip straight to reporting
		# the win like the old no-power-ups-earned behavior did.
		Stats.clear_level_modifiers()
		GameProgress.on_level_won()
		return

	is_powerup_choice_active = true
	get_tree().paused = true
	powerup_choice_popup.show_choices(offered_powerups)

func _unique_collected_powerup_ids() -> Array:
	"""Stats.collected_powerups can contain the same id more than once (the
	player collected it from multiple bubbles this level) - de-duplicate
	before offering it as a choice, so it doesn't take up more than one of
	the (up to 3) card slots."""
	var seen := {}
	var unique_ids: Array = []
	for powerup_id in Stats.collected_powerups:
		if not seen.has(powerup_id):
			seen[powerup_id] = true
			unique_ids.append(powerup_id)
	return unique_ids

func _on_run_powerup_chosen(powerup: Dictionary) -> void:
	# The bonus gray card (not picked up this level) counts as getting a
	# power-up for the permanent upgrade requirements.
	if not Stats.collected_powerups.has(powerup.get("id", "")):
		GameProgress.record_powerup_acquired(powerup.get("id", ""))
	# Keeps every level picked up this level, not just +1.
	PlayerPowerUps.keep_for_run_from_level(powerup.get("id", ""))
	# Drop everything else picked up this level right away - from the ship's
	# stats AND the power-up squares - instead of waiting for the next
	# level's new_game() (the shop and overworld would otherwise still show
	# and apply them).
	Stats.clear_level_modifiers()
	# Options "Limit active abilities": the pick made it more than the limit on
	# - the Abilities menu comes up (still paused) and the level ends once
	# it's closed (_on_abilities_menu_closed()).
	if Stats.is_over_active_limit():
		_abilities_from_pause = false
		_abilities_menu.open(true)
		return
	# The first power-up ever kept: straight to the Abilities menu, which explains itself
	# (its explainer boxes) the first time there's something in it.
	if _abilities_menu.needs_explaining():
		_abilities_from_pause = false
		_abilities_menu.open()
		return
	_finish_won_level()

func _finish_won_level() -> void:
	is_powerup_choice_active = false
	# Unpause the tree BEFORE switching scenes (see _on_quit_pressed() for
	# why - loading the overworld while still paused would leave it unable
	# to respond to input).
	get_tree().paused = false
	GameProgress.on_level_won()

func _on_player_died():
	playing = false
	get_tree().call_group("enemies", "queue_free")
	game_over.show()
	await get_tree().create_timer(2).timeout
	game_over.hide()
	if GameProgress.is_active():
		# Losing mid-run resets the overworld progress and sends the player
		# all the way back to the title screen.
		GameProgress.on_level_lost()
	else:
		GameShell.change_scene("res://levels/title_screen.tscn")
	start_button.show()

func new_game():
	score = 0
	score_multiplier = 1
	multiplier_points = 0.0
	multiplier_transformed = false
	multiplier_timer.stop()
	multiplier_drain_timer.stop()
	current_wave = 0
	_next_wave_timer.stop()
	_pending_spawns = 0
	ui.update_score(score)

	# Power bubbles grant power-ups that persist for the whole level (see
	# stats.gd's level_modifiers tier) - clear them out here so a fresh
	# level/run always starts with none carried over from before.
	Stats.clear_level_modifiers()
	# A form the player was in when the last level ended (yellow's 500px
	# range, gray's 1.5x speed...) is a TEMPORARY modifier that only gets
	# removed when the form reverts - which never happens if the level ends
	# first, so it used to stick around until Godot restarted. The new
	# level's ship always starts in its default form, so drop them all.
	Stats.clear_all_modifiers()
	_start_missions()

	if player and player.has_method("start"):
		player.start()
		_apply_carried_health()   # health from the run's last level
	
	# playing goes true BEFORE the first wave runs so a timed first wave can
	# start its next-wave timer (see _run_wave()).
	playing = true
	_run_wave()
	game_started()  # Optional callback
	_refresh_multiplier_ui()   # shows 4x straight away with "Always 4x multiplier"

# ===== MISSIONS =====
# Every level except the tutorial gives the player missions (levels/missions.gd),
# shown at the top of the right side panel (mission_panel.gd). Each one
# completed earns a medal right away (GameProgress.add_medals()), kept across
# runs until New Game - so medals from missions done before dying still count.

var missions: Array = []   # this play's missions: levels/missions.gd dicts + progress/done


## Override to return false for a level with no missions (the tutorial).
func has_missions() -> bool:
	return true


func _start_missions() -> void:
	missions = []
	if not has_missions():
		GameShell.clear_missions()
		return
	missions = Missions.pick_for_level()
	if not Stats.powerup_collected.is_connected(_on_mission_powerup_collected):
		Stats.powerup_collected.connect(_on_mission_powerup_collected)
	_refresh_missions()
	_pause_for_intro(GameShell.intro_missions.bind(MISSIONS_INTRO_HOLD))   # not awaited
	_show_medal_hint_once()   # not awaited - waits a moment, then shows it


# The first time the player is in a level with missions (any level but the
# tutorial), point out the medals box in the top right. Once per save - New
# Game shows it again (GameProgress.medal_hint_seen).
const MEDAL_HINT_DELAY := 1.0   # seconds into the level (pause-aware)
const MEDAL_HINT_HIGHLIGHT := 5.0
const MEDAL_HINT_TEXT := "See the medals in the top right? Complete challenges to earn medals, which can be spent on permanent upgrades after each run."

func _show_medal_hint_once() -> void:
	if missions.is_empty() or GameProgress.medal_hint_seen:
		return
	GameProgress.mark_medal_hint_seen()
	await wait(MEDAL_HINT_DELAY)
	if not is_inside_tree() or not playing:
		return
	GameShell.highlight_missions(MEDAL_HINT_HIGHLIGHT)
	await talk(MEDAL_HINT_TEXT)


const MISSIONS_INTRO_HOLD := 3.5   # seconds the missions show in the middle of the screen at the start

## Runs a panel's intro (GameShell.intro_missions() / intro_tutorial_panel()) with the
## game paused.
func _pause_for_intro(intro: Callable) -> void:
	while get_tree().paused:
		await get_tree().process_frame
	is_dialogue_active = true
	get_tree().paused = true
	await intro.call()
	is_dialogue_active = false
	if is_inside_tree():
		get_tree().paused = false


func _refresh_missions() -> void:
	if not missions.is_empty():
		GameShell.set_missions(missions, GameProgress.medals)


func mission_progress(mission_id: String, amount: int = 1) -> void:
	"""Something a mission counts just happened (`amount` times). Completing
	a mission awards its medal right away."""
	var changed := false
	for m in missions:
		if m.id != mission_id or m.done:
			continue
		m.progress = int(m.progress) + amount
		changed = true
		if int(m.progress) >= int(m.goal):
			m.done = true
			GameProgress.add_medals(1)
	if changed:
		_refresh_missions()


func mission_set_progress(mission_id: String, value: int) -> void:
	"""Like mission_progress(), but sets the progress to `value` (missions
	that track a running total, like the level's score)."""
	var changed := false
	for m in missions:
		if m.id != mission_id or m.done:
			continue
		var v := mini(value, int(m.goal))
		if v != int(m.progress):
			m.progress = v
			changed = true
		if v >= int(m.goal):
			m.done = true
			GameProgress.add_medals(1)
	if changed:
		_refresh_missions()


func _on_mission_score() -> void:
	mission_set_progress(Missions.SCORE, int(score))


func _complete_health_missions() -> void:
	"""Level cleared: "...with more than X% of your health" missions."""
	if not player or player.max_shield <= 0:
		return
	var frac := float(player.shield) / float(player.max_shield)
	var changed := false
	for m in missions:
		if m.id == Missions.COMPLETE_HEALTH and not m.done and frac > float(m.get("min_health", 0.0)):
			m.progress = 1
			m.done = true
			GameProgress.add_medals(1)
			changed = true
	if changed:
		_refresh_missions()


func _on_mission_powerup_collected(_powerup_id: String) -> void:
	if playing:
		mission_progress(Missions.COLLECT_POWERUPS)


## Called from BaseEnemy.die() for every kill in this level.
func mission_on_enemy_killed(_enemy: Node, context: Dictionary) -> void:
	if not playing:
		return
	# Any kill while the ship is in a transformation (yellow, gray, hive...).
	if player and player.current_form != "default":
		mission_progress(Missions.TRANSFORMED_KILLS)
	var source: String = String(context.get("source", ""))
	if Missions.BUBBLE_POP_SOURCES.has(source):
		mission_progress(Missions.BUBBLE_POP_KILLS)
	elif Missions.CHARGED_SOURCES.has(source):
		mission_progress(Missions.CHARGED_KILLS)
	elif Missions.JUMP_SOURCES.has(source):
		mission_progress(Missions.JUMP_KILLS)


func multiplier_points_per_level() -> float:
	"""Points needed to go up one multiplier step. MULTIPLIER_POINTS_PER_LEVEL
	on the run's first level, +1 for every level already played this run
	(shops don't count), so the multiplier gets harder to build as the run
	goes on. Outside a run (Test menu, tutorial replay) it's the base."""
	return MULTIPLIER_POINTS_PER_LEVEL + GameProgress.levels_completed_in_run()


func _apply_carried_health() -> void:
	"""In a run, start this level with the health the player finished the
	last one on (as a % of max health - see GameProgress.run_health_fraction).
	Never below 1. The run's first level, and any level played outside a run
	(Test menu, tutorial replay), start at full health as before."""
	if not GameProgress.is_active() or GameProgress.run_health_fraction < 0.0:
		return
	if not player or player.max_shield <= 0:
		return
	player.shield = maxi(int(round(GameProgress.run_health_fraction * player.max_shield)), 1)

# Virtual method - called when a new game starts
func game_started():
	# Child classes can override for level-specific startup logic
	ui.update_score_multiplier(1)
	if ui.has_method("update_multiplier_progress"):
		ui.update_multiplier_progress(multiplier_points, multiplier_points_per_level(), false)
	pass

func _on_start_pressed():
	# Guard against this firing twice (e.g. auto-start timer + a click both firing)
	if not start_button.visible or playing:
		return
	auto_start_timer.stop()
	start_button.hide()
	new_game()

func _on_auto_start_timeout():
	_on_start_pressed()

func _input(event):
	# Use the action you created in Input Map
	if MenuKeys.is_confirm(event):
		# Only start if we're at the start screen
		if start_button.visible and not playing:
			_on_start_pressed()

	if event.is_action_pressed("pause"):
		# Only allow pausing mid-game (not on the start popup, after death,
		# or while a power-up popup already owns the pause).
		if playing and not is_paused and not is_powerup_popup_active and not is_powerup_choice_active and not is_dialogue_active:
			pause_game()

func pause_game():
	# get_tree().paused = true automatically halts _process/_physics_process
	# for the player, enemies, bullets, etc. (they use the default
	# "pausable" process mode). The pause menu itself is set to "Always"
	# process mode in the scene, so its buttons keep working.
	is_paused = true
	get_tree().paused = true
	pause_menu.show()

func resume_game():
	is_paused = false
	pause_menu.hide()
	get_tree().paused = false

func _on_continue_pressed():
	resume_game()

# ===== TEST MODE: give power-ups from the pause menu =====
# Only when the level was launched from the Test menu
# (TestOptions.launched_from_test_menu). Adds a "Test: Power-ups" button to
# the pause menu that opens test_powerup_picker.gd; GIVE grants every ticked
# power-up for the rest of the level and shows their info popups one after
# another (see show_powerup_popup()'s queue).
var _test_powerup_picker: Control = null

func _add_test_powerup_button() -> void:
	var vbox := pause_menu.get_node_or_null("CenterContainer/VBoxContainer")
	if vbox == null:
		return
	var button := Button.new()
	button.name = "TestPowerupsButton"
	button.text = "Test: Power-ups"
	button.pressed.connect(_open_test_powerup_picker)
	vbox.add_child(button)
	var quit_button := vbox.get_node_or_null("QuitButton")
	if quit_button:
		vbox.move_child(button, quit_button.get_index())

	_test_powerup_picker = TEST_POWERUP_PICKER_SCRIPT.new()
	_test_powerup_picker.name = "TestPowerupPicker"
	pause_menu.get_parent().add_child(_test_powerup_picker)
	_test_powerup_picker.give_requested.connect(_on_test_powerups_given)
	_test_powerup_picker.back_requested.connect(_on_test_powerup_picker_back)

func _open_test_powerup_picker() -> void:
	pause_menu.hide()
	_test_powerup_picker.open()

func _on_test_powerup_picker_back() -> void:
	pause_menu.show()

func _on_test_powerups_given(picks: Array) -> void:
	"""picks: [{"id": ..., "level": ..., "remove": bool}] from the picker -
	level is the exact level to set (0 for power-ups without levels);
	remove = take it away completely (no popup)."""
	if picks.is_empty():
		pause_menu.show()
		return
	# Leave the pause menu but keep the tree paused - the power-up popups
	# take over the pause and unpause once the last one is dismissed.
	is_paused = false
	for pick: Dictionary in picks:
		if pick.has("form"):
			PlayerAbsorption.set_form_for_test(player, pick["form"])
		elif pick.get("remove", false):
			PlayerPowerUps.remove_for_test(pick["id"])
		else:
			PlayerPowerUps.set_level_for_test(pick["id"], pick["level"])
	# Test picks are kept for the run, so they're in the Abilities menu. With
	# "Limit active abilities" on, each one goes into a free box if there is
	# one; the rest wait in the menu's list (switched off) until you place them.
	if GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		Stats.sync_active_slots()
	# Only removals = no popups to dismiss, so go back to the pause menu
	# (where the squares on the left now show what's left).
	if not is_powerup_popup_active:
		is_paused = true
		pause_menu.show()

# ===== Options "Limit active abilities" (GameOptions.ACTIVE_LIMIT) =====
# The Abilities menu (active_abilities_menu.gd) picks which kept power-ups
# are switched on. With the option on, the pause menu gets an "Abilities"
# button, and the menu opens by itself after the end-of-level pick if that
# pick made it more than 8 on (_on_run_powerup_chosen()).
var _abilities_menu: Control = null
var _abilities_from_pause := false

func _setup_abilities_menu() -> void:
	_abilities_menu = ACTIVE_ABILITIES_MENU_SCRIPT.new()
	_abilities_menu.name = "ActiveAbilitiesMenu"
	pause_menu.get_parent().add_child(_abilities_menu)
	_abilities_menu.closed.connect(_on_abilities_menu_closed)
	# No button until power-ups can be kept (the Bubble Boons permanent upgrade).
	if not GameOptions.is_on(GameOptions.ACTIVE_LIMIT) or not PlayerPowerUps.Upgrades.ability_unlocked(PlayerPowerUps.Upgrades.BUBBLES):
		return
	var vbox := pause_menu.get_node_or_null("CenterContainer/VBoxContainer")
	if vbox == null:
		return
	var button := Button.new()
	button.name = "AbilitiesButton"
	button.text = "Abilities"
	button.pressed.connect(_open_abilities_from_pause)
	vbox.add_child(button)
	var quit_button := vbox.get_node_or_null("QuitButton")
	if quit_button:
		vbox.move_child(button, quit_button.get_index())

func _open_abilities_from_pause() -> void:
	_abilities_from_pause = true
	pause_menu.hide()
	_abilities_menu.open(false)

func _on_abilities_menu_closed() -> void:
	if _abilities_from_pause:
		_abilities_from_pause = false
		pause_menu.show()
	else:
		_finish_won_level()

func _on_powerup_collected(powerup_id: String) -> void:
	# Stats already applied the power-up's stat changes by the time this
	# fires - this just looks up its name/description (and, for a leveled
	# power-up, the level it just reached) for display and pauses the game
	# until the player acknowledges it. Captured NOW, not when the popup
	# opens, so several pickups queued back-to-back each show their own level.
	var powerup: Dictionary = PlayerPowerUps.get_powerup_by_id(powerup_id)
	var shown := PlayerPowerUps.with_level_info(powerup, Stats.get_owned_level(powerup_id))
	var accent_color: Color = PlayerPowerUps.get_accent_color_for_powerup_id(powerup_id)
	show_powerup_popup(shown, accent_color)

# Popups waiting their turn. Several power-ups granted at once (e.g. the
# test pause menu's GIVE) show one after another, each dismissed in turn.
var _powerup_popup_queue: Array = []   # of {"powerup": Dictionary, "accent": Color}

func show_powerup_popup(powerup: Dictionary, accent_color: Color = PlayerPowerUps.DEFAULT_ACCENT_COLOR) -> void:
	# Same pattern as pause_game() - get_tree().paused = true halts
	# gameplay's _process/_physics_process, while the popup (process_mode
	# "Always", set in the level scene) keeps working so it can be dismissed.
	_powerup_popup_queue.append({"powerup": powerup, "accent": accent_color})
	is_powerup_popup_active = true
	get_tree().paused = true
	if not powerup_popup.visible:
		_show_next_powerup_popup()

func _show_next_powerup_popup() -> void:
	var next: Dictionary = _powerup_popup_queue.pop_front()
	powerup_popup.show_powerup(next["powerup"], next["accent"])

func _on_powerup_popup_continue_pressed() -> void:
	if not _powerup_popup_queue.is_empty():
		_show_next_powerup_popup()
		return
	is_powerup_popup_active = false
	powerup_popup.hide()
	get_tree().paused = false

func _on_quit_pressed():
	# Unpause the tree BEFORE switching scenes, otherwise the title
	# screen loads in a paused state and its Start button won't respond.
	is_paused = false
	is_powerup_popup_active = false
	is_powerup_choice_active = false
	_powerup_popup_queue.clear()
	get_tree().paused = false
	playing = false
	GameShell.change_scene("res://levels/title_screen.tscn")
func timeout_multiplier_timer():
	# Decay countdown ran out - start draining points until the player earns
	# one again (add_multiplier_points -> start_score_multipliplier_timer
	# stops the drain). Never drains while transformed.
	if _total_multiplier_points() > 0.0 and not multiplier_transformed:
		multiplier_drain_timer.start()

# Pushes the current multiplier + progress toward the next one to the HUD
# (the side-panel multiplier bar - see game_shell.gd / multiplier_bar.gd).
func _refresh_multiplier_ui() -> void:
	_apply_multiplier_floor()
	ui.update_score_multiplier(score_multiplier)
	if ui.has_method("update_multiplier_progress"):
		ui.update_multiplier_progress(multiplier_points, multiplier_points_per_level(), score_multiplier >= _max_multiplier())
	if player and player.has_method("update_multiplier"):
		player.update_multiplier(score_multiplier)
