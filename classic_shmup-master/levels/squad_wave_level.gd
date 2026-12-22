# squad_wave_level.gd
# Shared machinery for any level built as a numbered list of waves, with a
# boss fight as the final wave. levels/yellow_level.gd and
# levels/dylan_level.gd are both built on this - their own files only need to
# say WHAT spawns in each wave, not HOW waves get run.
#
# HOW TO BUILD A LEVEL ON TOP OF THIS: a wave is just a function - write one
# function per wave (any name; this file's convention is _wave_1, _wave_2,
# ...), each calling spawn_squad_wave()/spawn_solo_wave()/spawn_drift_wave()/
# spawn_hive_wave() (see below) for whatever should appear in that wave, then
# set `waves` to an array of those functions (bare, no parentheses - GDScript
# turns a bare method reference into a Callable) in the subclass's own
# _ready(), along with `boss_scene` and `fallback_enemy`, then call
# super._ready(). Everything else - running each wave in order, waiting for
# it to clear before starting the next, running the boss fight, spawning
# "add" squads while the boss is retreated - is handled here, once, instead
# of being copy-pasted into every level. Example:
#
#     func _wave_1() -> void:
#         spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.3, "end_side": Side.RIGHT, "end_percent": 0.3})
#
#     func _wave_boss() -> void:
#         _spawn_boss_wave()
#
#     func _ready() -> void:
#         waves = [_wave_1, _wave_boss]
#         boss_scene = SOME_BOSS_SCENE
#         fallback_enemy = SOME_ENEMY_SCENE
#         super._ready()
#
# A wave function can call more than one spawn_*_wave() to send multiple
# things down at once (stagger them with each call's own "start_delay" if you
# want them entering one after another instead of all together), and since
# it's a real function you can put whatever other logic you want in there too
# - a comment, a loop, a random choice between a few layouts, anything.
#
# WHEN THE NEXT WAVE STARTS: by default, once every enemy of this wave is
# gone. Call next_wave_after_last_spawn(seconds) inside a wave function to
# ALSO start the next wave `seconds` after this wave's last enemy spawns (its
# largest start_delay) - whichever happens first. E.g.
#     spawn_squad_wave({..., "start_delay": 2.0})
#     next_wave_after_last_spawn(3.0)   # next wave at 2.0 + 3.0 = 5s, or sooner if cleared
#
# DIALOGUE: wave functions can also show dialogue (see base_level.gd's
# DIALOGUE section) - `say("...", {"speaker": "Frog"})` for the side box that
# doesn't interrupt play, `await talk([...])` for the center box that pauses
# the game - and `await wait(seconds)` to space things out. A wave whose
# function is still awaiting something counts as still running, so the next
# wave never starts in the middle of it. See levels/a_test.gd for examples.
#
# EACH spawn_*_wave() function below takes ONE labeled config Dictionary -
# every field is named right at the call site, so a wave function reads
# clearly without needing to check a function signature for what argument 3
# means. Fields shared by every pattern:
#   enemy         - which enemy/scene fills this spawn (an .tscn preload,
#                    e.g. ENEMY_BEE or ASTROID_MEDIUM)
#   start_delay   - OPTIONAL - seconds to wait before THIS spawn starts, so
#                    multiple spawn_*_wave() calls in the same wave function
#                    can stagger their entrances (try 0.0, 1.5, 3.0, ...)
#                    instead of all starting at once. Leave it out for 0.0
#                    (starts right away). Every pattern below supports this
#                    the same way.
#
# SIDE + PERCENT: rather than picking exact screen coordinates,
# spawn_squad_wave()/spawn_solo_wave()/spawn_drift_wave()/spawn_hive_wave()/
# spawn_hive_squad_wave() describe where
# their enemy starts and ends as a screen edge (Side.LEFT/RIGHT/TOP/BOTTOM)
# plus how far along that edge (0.0-1.0). For LEFT/RIGHT, 0.0 is the top of
# that edge and 1.0 is the bottom; for TOP/BOTTOM, 0.0 is the left end and
# 1.0 is the right end. LANE_LEFT/LANE_CENTER/LANE_RIGHT (below) are handy
# percent values for the common lanes, whichever side they're used on.
# _side_point() turns a side+percent into the actual off-screen world
# position (a little past the edge, via OFFSCREEN_MARGIN, so nothing pops
# in/out right at the boundary).
#
# ----- spawn_squad_wave(config) - see enemies/yellow_squad.gd -----
# A group that flies in, circles, then departs and loops one at a time.
#   start_side/start_percent - defaults to the top edge, centered
#   end_side/end_percent     - where a departed member is eventually removed;
#                              defaults to the bottom edge, at the same
#                              percent as the start (so a squad that only
#                              sets start_percent falls straight down that
#                              lane)
#   circle_progress          - OPTIONAL - how far along the start->end line
#                              (0.0-1.0) the squad stops to circle. Leave it
#                              out for DEFAULT_CIRCLE_PROGRESS.
#   circle_hold_interval     - OPTIONAL - how many seconds THIS squad holds
#                              its circle formation before departing (see
#                              enemies/yellow_squad.gd's own export of the
#                              same name for the default)
#   drift                    - OPTIONAL - sideways drift a member picks up
#                              once it's traveling solo after its own
#                              departure loop (see NO_DRIFT/DRIFT_LEFT/
#                              DRIFT_RIGHT below, or any px/s value)
#   squad_size               - OPTIONAL - how many enemies fly in this squad.
#                              Leave it out for DEFAULT_SQUAD_SIZE.
#
# ----- spawn_solo_wave(config) - see enemies/yellow_solo.gd -----
# One enemy flying a straight line, same wobble/loop as a squad member, on
# its own.
#   start_side/start_percent - defaults to the left edge, centered
#   end_side/end_percent     - defaults to the right edge, centered
#
# ----- spawn_drift_wave(config) - see enemies/astroid_enemy.gd -----
# One enemy that just drifts in a straight line and spins - no shooting, no
# diving, no formation. Originally built for the astroid enemies, but works
# for any enemy scene with a launch(start, end, speed) method.
#   start_side/start_percent - defaults to the top edge, centered
#   end_side/end_percent     - sets its direction (it keeps traveling
#                              straight past this point - it doesn't stop or
#                              get removed there). Defaults to the bottom
#                              edge, at the same percent as the start.
#   speed                    - OPTIONAL - how fast it travels, px/s. Leave it
#                              out for DEFAULT_DRIFT_SPEED.
#   armor                    - OPTIONAL - armor points, shown as a gray
#                              outline (1 = thin, 2 = thick). Each point
#                              ignores 1 damage per hit. See base_enemy.gd.
#   group                    - OPTIONAL - node group to put it in, so a wave
#                              can find it later (e.g. to wait until it's
#                              some way down the screen).
#   stop_percent             - OPTIONAL - stop this far down the screen
#                              (0.0 top - 1.0 bottom, e.g. 0.33 = a third of
#                              the way) and stay there until shot or absorbed.
#                              Only for things moving downward.
#
# ----- spawn_hive_wave(config) - see enemies/hive_solo.gd -----
# One enemy creeping slowly in a straight line, stopping a third and two
# thirds of the way across the screen to shake and fire a 3-wall spread.
#   start_side/start_percent - defaults to the top edge, centered
#   end_side/end_percent     - sets its direction (it keeps going until it's
#                              off-screen). Defaults to the bottom edge, at
#                              the same percent as the start.
#
# ----- spawn_hive_shielded_wave(config) -----
# A hive enemy (spawn_hive_wave()'s slow march) with a row of astroids
# starting just in front of it. The astroids drift straight ahead at a steady
# speed - they don't stop when the hive stops, so the gap grows as it goes.
#   start_side/start_percent/end_side/end_percent/enemy - same as
#                    spawn_hive_wave() (no start_delay - space them out with
#                    `await wait(...)` instead)
#   shield_enemy   - OPTIONAL - the astroid scene, default ASTROID_SMALL
#   shield_count   - OPTIONAL - how many astroids in the row, default 3
#   shield_spacing - OPTIONAL - px between them, default 18
#   shield_distance- OPTIONAL - px in front of the hive they start, default 36
#   shield_speed   - OPTIONAL - px/s they drift, default 40 (the hive's creep speed)
#   shield_curve_radius - OPTIONAL - curve the row around the hive: the
#                    astroids sit on an arc of this radius (px) whose middle
#                    is shield_distance ahead. Bigger = flatter. Default 0 =
#                    a straight row.
#
# ----- spawn_hive_squad_wave(config) - see enemies/hive_squad.gd -----
# Two hive enemies side by side that merge a third and two thirds of the way
# across the screen, shake out of sync, and fire an 8-way wall volley.
#   start_side/start_percent - where the CENTER of the pair starts. Defaults
#                              to the top edge, centered.
#   end_side/end_percent     - sets its direction. Defaults to the bottom
#                              edge, at the same percent as the start.
#
# ----- spawn_flower_wave(config) - see enemies/flower_enemy.gd -----
# One flower that floats down like a falling leaf (swinging side to side,
# spinning) and every few swings stops to charge and fire a laser straight
# down. Flowers always fall from the top, so there's no start_side/end_side.
#   start_percent  - where along the TOP edge it drops in (0.0 = left end,
#                    1.0 = right end). Defaults to LANE_CENTER. This is the
#                    center line it swings back and forth across.
#   attack_heights - OPTIONAL - list of how far down the screen (0.0 top -
#                    1.0 bottom) it fires, once each, in order, e.g.
#                    [0.2, 0.5, 0.8]. It fires as it passes through the
#                    middle of its first swing after reaching each height.
#                    Leave it out to fire every swings_before_fire swings.
#   ...plus OPTIONAL flower settings by name, for just this flower (see the
#   exports at the top of enemies/flower_enemy.gd): fall_speed, sway_width,
#   sway_time, swings_before_fire, charge_time, laser_time, laser_damage,
#   spin_speed_deg, swing_pace_center, swing_pace_ends, ...
#
# ----- spawn_flower_2_squad_wave(config) - see enemies/flower2_squad.gd -----
# A small triangle of flower enemy 2s that comes in together, piles up into
# one spot, then scatters (one at the player, two out to the sides) and each
# drifts toward the player.
#   start_side    - OPTIONAL - Side it comes in from, default Side.TOP
#   start_percent - where along that edge the triangle's center comes in.
#                   Defaults to LANE_CENTER.
#   entry_dir     - OPTIONAL - Vector2 direction it travels in (e.g.
#                   Vector2(1, -0.5) = in from the left, angled up). Defaults
#                   to straight in from its side.
#   gather_distance - OPTIONAL - px it travels from its start before piling
#                   up. Defaults: from the top, until gather_percent (0.25)
#                   down the screen; from a side, GATHER_FROM_SIDE (108 - about
#                   60px onto the screen).
#   squad_size    - OPTIONAL - 1-3 flowers, default 3
#   spacing       - OPTIONAL - px between flowers in the triangle, default 16
#   entry_speed   - OPTIONAL - px/s they come in at, default 35
#
# ----- spawn_flower_squad_wave(config) - see enemies/flower_squad.gd -----
# Three flowers falling in a zig-zag column that stop together to charge and
# fire at set heights on the screen.
#   start_percent  - where along the TOP edge the column's center line is.
#                    Defaults to LANE_CENTER.
#   attack_heights - OPTIONAL - list of how far down the screen (0.0 top -
#                    1.0 bottom, measured at the middle flower) the squad
#                    stops to fire, once each, e.g. [0.0, 0.4]. 0.0 means
#                    "as soon as all three are on screen".
#   spacing        - OPTIONAL - vertical gap between the flowers, px
#   ...plus OPTIONAL flower settings by name (same as spawn_flower_wave()),
#   applied to all three flowers.
#
# ---------------------------------------------------------------------------
# HOW TO ADD A NEW PATTERN (a new enemy with its own movement/abilities):
#   Write a `spawn_<name>_wave(config: Dictionary) -> void` function below,
#   next to the others - pull whatever fields your pattern needs out of
#   `config` with `.get("field", default)`, same as the existing ones do, and
#   use `_side_point()` if it needs edge-based placement. Then call it
#   directly from whichever wave function wants it - `spawn_<name>_wave({...})`
#   - same as any of the existing ones. There's no dispatch table or wave
#   format to update: a wave function just calls the spawn functions it
#   wants, so a brand new pattern is usable the instant its function exists.
#   If the new pattern's actual movement is complex enough to need its own
#   state machine (like a squad's circle-then-loop, or the hive's
#   stop-and-dance), give it its own controller script (see
#   enemies/yellow_squad.gd/yellow_solo.gd/hive_solo.gd for the pattern: a
#   Node2D that owns the enemy instance(s), sets `squad_controlled = true` on
#   each one so base_enemy.gd's own movement stays out of the way, and relays
#   an `enemy_died` signal so BaseLevel's scoring still works) - simple
#   straight-line movement like "drift" doesn't need one, it can just drive
#   the enemy's own position directly (see enemies/astroid_enemy.gd).
# ---------------------------------------------------------------------------
class_name SquadWaveLevel
extends BaseLevel

# ---------------------------------------------------------------------------
# SIDE - which edge of the screen a spawn starts or ends just off of - see
# SIDE + PERCENT above and _side_point() below.
# ---------------------------------------------------------------------------
enum Side { LEFT, RIGHT, TOP, BOTTOM }

# How far past the screen edge a side+percent position actually sits, px -
# keeps a spawn/despawn point fully off-screen instead of right on the
# boundary. Sized generously enough to cover a squad's own formation extent:
# while a squad is parked at start_pos (see start_delay), its members are
# already spread circle_radius px away from start_pos in every direction
# (see yellow_squad.gd's _spawn_members()) - too small a margin here left
# the outer members of a parked squad visibly poking onto the screen instead
# of staying hidden until start_delay elapsed. 48px comfortably covers
# yellow_squad.gd's default circle_radius (28px) plus room for the enemy's
# own sprite (16x10px) - bump this further if a squad's circle_radius is
# ever made larger than that default.
const OFFSCREEN_MARGIN := 48.0

# ---------------------------------------------------------------------------
# LANES - common percent values along an edge (see SIDE + PERCENT above).
# Named for the classic top-to-bottom case (a squad falling down the left/
# center/right of the screen), but equally valid as a percent along any
# side. Any number from 0.0 to 1.0 also works for a custom spot.
# ---------------------------------------------------------------------------
const LANE_LEFT := 0.25
const LANE_CENTER := 0.5
const LANE_RIGHT := 0.75

# ---------------------------------------------------------------------------
# SHARED LEVEL ASSETS - every level that extends SquadWaveLevel can use these
# names directly, without declaring them itself. Add a new enemy (or face)
# here ONCE and every level can use it.
# NOTE: a level must NOT re-declare any of these names (Godot errors with
# "already declared in a parent class") - just use them.
# ---------------------------------------------------------------------------

# Enemy scenes (pass as "enemy" in a spawn_*_wave() config).
const ENEMY_BEE := preload("res://enemies/enemy_yellow.tscn")
# Bee enemy number 2 - recolored bee (yellow eyes, brown body, red antennae),
# its own script for future behavior (enemies/enemy_bee_2.gd).
const ENEMY_BEE_2 := preload("res://enemies/enemy_bee_2.tscn")
const BEE_MINIBOSS := preload("res://enemies/yellow_miniboss.tscn")
# The badger boss brings its own arena/adds - spawn it with
# BOSS_BADGER.instantiate(), add_child(boss), boss.start() (see dylan_level.gd).
const BOSS_BADGER := preload("res://enemies/boss_badger.tscn")
const ASTROID_MEDIUM := preload("res://enemies/astroid_medium.tscn")
const ASTROID_SMALL := preload("res://enemies/astroid_small.tscn")
const ENEMY_HIVE := preload("res://enemies/enemy_hive.tscn")
# Hive enemy number 2 - the original hive tinted orange, its
# own script for future behavior (enemies/enemy_hive_2.gd).
const ENEMY_HIVE_2 := preload("res://enemies/enemy_hive_2.tscn")
const FLOWER := preload("res://enemies/flower_enemy.tscn")
# Flower enemy number 2 - the original flower tinted lilac, its own script
# for future behavior (enemies/enemy_flower_2.gd).
const FLOWER_2 := preload("res://enemies/enemy_flower_2.tscn")
# Golden astroid: destroying it puts the multiplier at 4x.
const ASTROID_GOLDEN := preload("res://enemies/astroid_golden.tscn")
# Greyscale enemies that just drift slowly down; absorbing one gives the gray
# form. Spawn them with spawn_drift_wave() like an astroid.
const GRAY_BEE := preload("res://enemies/gray_bee.tscn")
const GRAY_HIVE := preload("res://enemies/gray_hive.tscn")
const GRAY_FLOWER := preload("res://enemies/gray_flower.tscn")
# Bomb (BOMB) and the bomb-ring helpers live in base_level.gd - see its
# BOMB RINGS section.

# Dialogue portraits (pass as "portrait" in say()/talk() - see base_level.gd's
# DIALOGUE section). Full-size HUD face sheets are cropped to the portrait
# window automatically. Leaving "portrait" out shows the neutral face.
const FACE_NEUTRAL := "res://Art assets/Hud assets/Player_Neutral_Asset.png"
const FACE_HAPPY := "res://Art assets/Hud assets/Player_Happy_Asset.png"
const FACE_NERVOUS := "res://Art assets/Hud assets/Player_Nervous_Asset2.png"
const FACE_RED := "res://Art assets/Hud assets/Player_Red_Asset.png"   # placeholder: neutral face tinted red

# Speaker presets - pass as say()/talk() options so lines don't have to repeat
# the name, e.g. say("Incoming!", FROG). Add more speakers here.
const FROG := {"speaker": "Frog"}

# ---------------------------------------------------------------------------
# DRIFT - sideways drift, in px/s, a squad member picks up once it's
# traveling solo after its own departure loop, instead of continuing in a
# straight line.
# ---------------------------------------------------------------------------
const NO_DRIFT := 0.0
const DRIFT_LEFT := -35.0
const DRIFT_RIGHT := 35.0

# How many enemies fly in a squad when its config doesn't say otherwise (see
# the `squad_size` field in spawn_squad_wave()'s comment above).
const DEFAULT_SQUAD_SIZE := 4

# How far along its start->end line a squad circles when its config doesn't
# say otherwise (see the `circle_progress` field above).
const DEFAULT_CIRCLE_PROGRESS := 0.35

# Where flowers (spawn_flower_wave()/spawn_flower_squad_wave()) appear, px
# above the top edge - just far enough to be hidden, so they float into view
# right away instead of falling through a long stretch of empty off-screen
# space first (flowers fall slowly). Use start_delay to stagger entrances.
const FLOWER_ENTRY_Y := -16.0

# How fast a spawn_drift_wave() entry travels, in px/s, when its config
# doesn't say otherwise (see the `speed` field above).
const DEFAULT_DRIFT_SPEED := 20.0

# Seconds between the boss's two "add" squads starting to move when it
# retreats offscreen mid-fight (see _on_boss_retreat_started()) - kept
# separate from `waves` since these squads belong to the boss fight, not a
# numbered wave.
const BOSS_ADD_STAGGER_DELAY := 1.5

# ---- Subclass configuration - set these in _ready(), before calling super._ready() ----
var waves: Array[Callable] = []   # this level's wave functions, in order - see the header comment above
var boss_scene: PackedScene       # spawned by whichever wave function calls _spawn_boss_wave()
var fallback_enemy: PackedScene   # used if a wave is missing, and for the boss's "add" squads


func _ready() -> void:
	max_waves = waves.size()  # stays correct automatically if you add/remove waves
	super._ready()


func _side_point(side: int, percent: float) -> Vector2:
	"""Turn a Side + percent (see SIDE + PERCENT above) into an actual
	off-screen world position. The point sits OFFSCREEN_MARGIN px outside the
	screen on the given side, not right on the edge, so a squad/solo
	spawning or despawning there is already fully off-screen rather than
	popping in/out right at the boundary."""
	var size: Vector2 = get_viewport_rect().size
	match side:
		Side.LEFT:
			return Vector2(-OFFSCREEN_MARGIN, size.y * percent)
		Side.RIGHT:
			return Vector2(size.x + OFFSCREEN_MARGIN, size.y * percent)
		Side.TOP:
			return Vector2(size.x * percent, -OFFSCREEN_MARGIN)
		Side.BOTTOM:
			return Vector2(size.x * percent, size.y + OFFSCREEN_MARGIN)
		_:
			push_error("%s: _side_point() got unknown side %s" % [scene_file_path, side])
			return Vector2.ZERO


# Called once per wave by base_level.gd (via new_game() for wave 1, then
# handle_wave_completion() for each wave after), with current_wave already
# set to this wave's index (0-based) by the time it's called. Just calls
# whichever function `waves[current_wave]` is - see the header comment above
# for how a subclass builds that array.
func spawn_enemies() -> void:
	if current_wave >= waves.size():
		# Shouldn't happen - max_waves is set from waves.size() above - but
		# fall back to a single center squad rather than spawning nothing.
		push_error("%s: wave %d has no function in `waves`!" % [scene_file_path, current_wave])
		spawn_squad_wave({"enemy": fallback_enemy, "start_percent": LANE_CENTER})
		return

	# `await` so a wave function that awaits dialogue (talk()/say()) or a
	# wait() keeps the wave "running" until it's done - see base_level.gd's
	# WAVE FLOW section. A wave function with no awaits just returns at once.
	await waves[current_wave].call()


func spawn_squad_wave(config: Dictionary) -> BeeSquad:
	"""Spawn a "squad" (see enemies/yellow_squad.gd) via BaseLevel.spawn_squad()
	(shared with any other level that wants squad-based enemies), from a
	labeled config - see spawn_squad_wave(config)'s field list in the header
	comment above. circle_hold_interval is only overridden here if `config`
	actually specifies one, otherwise the squad just keeps
	enemies/yellow_squad.gd's own export default."""
	var start_percent: float = config.get("start_percent", LANE_CENTER)
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.TOP), start_percent)
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.BOTTOM), config.get("end_percent", start_percent))
	var squad := spawn_squad(
		config.get("enemy", fallback_enemy),
		start_pos,
		end_pos,
		config.get("start_delay", 0.0),
		config.get("circle_progress", DEFAULT_CIRCLE_PROGRESS),
		config.get("drift", NO_DRIFT),
		config.get("squad_size", DEFAULT_SQUAD_SIZE),
	)
	if config.has("circle_hold_interval"):
		squad.circle_hold_interval = config["circle_hold_interval"]
	return squad


func spawn_solo_wave(config: Dictionary) -> BeeSolo:
	"""Spawn a "solo" (see enemies/yellow_solo.gd) via BaseLevel.spawn_solo()
	(shared with any other level that wants solo bee-style enemies), from a
	labeled config - see spawn_solo_wave(config)'s field list in the header
	comment above."""
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.LEFT), config.get("start_percent", LANE_CENTER))
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.RIGHT), config.get("end_percent", LANE_CENTER))
	return spawn_solo(
		config.get("enemy", fallback_enemy),
		start_pos,
		end_pos,
		config.get("start_delay", 0.0),
	)


func spawn_drift_wave(config: Dictionary) -> void:
	"""Spawn a "drift" enemy (see enemies/astroid_enemy.gd) via
	BaseLevel.spawn_astroid() (originally built for the astroid enemies, but
	works for any enemy scene with a launch(start, end, speed) method), from
	a labeled config - see spawn_drift_wave(config)'s field list in the
	header comment above. start_delay works differently here than for a
	squad/solo (which park onscreen-ready and delay their own movement) - a
	drift entry has no "parked" state, so a delayed one simply isn't spawned
	at all until its delay elapses."""
	var start_percent: float = config.get("start_percent", LANE_CENTER)
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.TOP), start_percent)
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.BOTTOM), config.get("end_percent", start_percent))
	var astroid_config := {
		"scene": config.get("enemy"),
		"start": start_pos,
		"end": end_pos,
		"speed": config.get("speed", DEFAULT_DRIFT_SPEED),
	}
	if config.has("armor"):
		astroid_config["armor"] = config["armor"]
	if config.has("stop_percent"):
		astroid_config["hold_at_y"] = get_viewport_rect().size.y * float(config["stop_percent"])
	if config.has("group"):
		astroid_config["group"] = config["group"]
	var start_delay: float = config.get("start_delay", 0.0)
	if start_delay <= 0.0:
		spawn_astroid(astroid_config)
	else:
		# Not in the scene until the delay is up - hold the wave open so an
		# empty screen in the meantime doesn't count as "wave cleared", and
		# tell the level when it will appear (for next_wave_after_last_spawn()).
		note_spawn(start_delay)
		hold_wave_for_spawn()
		astroid_config["wave_serial"] = _wave_serial   # see cancel_pending_astroids()
		get_tree().create_timer(start_delay, false).timeout.connect(_spawn_delayed_drift.bind(astroid_config))


## Call off every astroid / drift enemy this wave still has waiting on a
## start_delay (drift waves, walls, rings), e.g. once the wave's goal is met.
## What's already on screen stays. Only for waves whose delayed spawns are all
## of those kinds.
func cancel_pending_astroids() -> void:
	_cancelled_wave_serial = _wave_serial
	_pending_spawns = 0
	_wave_last_spawn_time = _level_time

var _cancelled_wave_serial := -1


func _spawn_delayed_drift(astroid_config: Dictionary) -> void:
	if int(astroid_config.get("wave_serial", 0)) <= _cancelled_wave_serial:
		return   # called off - see cancel_pending_astroids()
	release_wave_spawn()
	spawn_astroid(astroid_config)


# ----- spawn_bee_2_wave(config) - see enemies/enemy_bee_2.gd -----
# One bee enemy 2. It moves itself: glides in from the edge, darts around its
# zone (the back of the screen unless zone_top/zone_bottom say otherwise),
# then charges and fires stingers at the player (3rd attack: dashes through
# its reticle and off screen).
#   enemy         - OPTIONAL - defaults to ENEMY_BEE_2
#   start_side    - OPTIONAL - Side it comes in from, default Side.TOP
#   start_percent - OPTIONAL - where along that edge it comes in (0-1),
#                   default LANE_CENTER
#   zone_top      - OPTIONAL - top of the band it moves around in (0-1 down
#                   the screen), default 0.08
#   zone_bottom   - OPTIONAL - bottom of that band, default 0.32
# Returns the bee (it frees itself when it's killed or dashes off screen).
func spawn_bee_2_wave(config: Dictionary) -> Node2D:
	var scene: PackedScene = config.get("enemy", ENEMY_BEE_2)
	var bee = scene.instantiate()
	add_child(bee)
	if bee.has_signal("died"):
		bee.died.connect(_on_enemy_died)
	note_spawn(0.0)
	bee.zone_top = config.get("zone_top", bee.zone_top)
	bee.zone_bottom = config.get("zone_bottom", bee.zone_bottom)
	bee.begin(_side_point(config.get("start_side", Side.TOP), config.get("start_percent", LANE_CENTER)))
	return bee


# ----- spawn_bee_2_squad_wave(config) - see SQUADS in enemies/enemy_bee_2.gd -----
# A line of bee 2s. The leader runs the normal bee 2 pattern and the rest
# trail behind it (invincible while moving), pile up on it when it stops,
# fire one stinger each in a quick volley, and dash in a line at the end. If
# the leader dies, the next one in line takes over.
#   squad_size    - OPTIONAL - how many bees, default 3
#   (plus every option spawn_bee_2_wave() takes)
# Returns the leader.
func spawn_bee_2_squad_wave(config: Dictionary) -> Node2D:
	var scene: PackedScene = config.get("enemy", ENEMY_BEE_2)
	var from := _side_point(config.get("start_side", Side.TOP), config.get("start_percent", LANE_CENTER))
	var leader = null
	for i in config.get("squad_size", 3):
		var bee = scene.instantiate()
		add_child(bee)
		if bee.has_signal("died"):
			bee.died.connect(_on_enemy_died)
		note_spawn(0.0)
		bee.zone_top = config.get("zone_top", bee.zone_top)
		bee.zone_bottom = config.get("zone_bottom", bee.zone_bottom)
		if leader == null:
			leader = bee
		else:
			leader.squad_followers.append(bee)
			bee.begin_follow(leader, from)
	leader.begin(from)
	return leader


# ===== ASTROID FORMATIONS =====
# Formations are laid out off-screen, but each astroid is only added to the
# scene once its path reaches the screen edge. Without this, astroid_enemy.gd's
# 64px despawn margin would delete the far-away ones on their first frame.
# Keep this below 64.
const FORMATION_ENTRY_MARGIN := 24.0


# A solid wall of astroids that sweeps corner to corner across the whole
# screen. There's no gap to dodge through, so the player has to jump it.
#   from_corner - "top_right" or "top_left" (it heads for the opposite bottom corner)
#   enemy       - OPTIONAL - defaults to ASTROID_SMALL
#   speed       - OPTIONAL - px/s, default 55
#   spacing     - OPTIONAL - px between astroids in the wall, default 18
#   start_delay - OPTIONAL - seconds before the wall starts coming in
#   curve       - OPTIONAL - px the middle of the wall bows out ahead of its
#                 ends (a gentle arc instead of a straight line), default 0
func spawn_diagonal_astroid_wall(config: Dictionary) -> void:
	var size: Vector2 = get_viewport_rect().size
	var corner_points := {
		"top_left": Vector2.ZERO,
		"top_right": Vector2(size.x, 0.0),
	}
	var from: Vector2 = corner_points[config.get("from_corner", "top_right")]
	var to: Vector2 = size - from   # the opposite bottom corner
	var dir: Vector2 = (to - from).normalized()
	var along := Vector2(-dir.y, dir.x)   # the wall's own line, at a right angle to its travel

	# How wide the wall has to be to cover the whole screen as it sweeps.
	var half_width := 0.0
	for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		half_width = maxf(half_width, absf((c - from).dot(along)))

	var scene: PackedScene = config.get("enemy", ASTROID_SMALL)
	var speed: float = config.get("speed", 55.0)
	var spacing: float = config.get("spacing", 18.0)
	var start_delay: float = config.get("start_delay", 0.0)
	var curve: float = config.get("curve", 0.0)
	var wall_center: Vector2 = from - dir * (40.0 + maxf(curve, 0.0))   # start just behind the corner
	var count := int(ceil(half_width * 2.0 / spacing)) + 1
	for i in count:
		var offset: float = -half_width + i * spacing
		# Curve: the middle sits `curve` px ahead, easing back to 0 at the ends.
		var bow: float = curve * (1.0 - pow(offset / half_width, 2.0))
		_spawn_astroid_on_path(scene, wall_center + along * offset + dir * bow, dir * speed, start_delay)


# A big ring of astroids that falls down the screen in one piece. It's wider
# than the screen, so you jump over the front edge into the middle, ride it
# down, then jump out over the back edge.
#   enemy          - OPTIONAL - defaults to ASTROID_SMALL
#   radius         - OPTIONAL - px, defaults to a little under half the screen width
#   speed          - OPTIONAL - px/s, default 40 (slower = more time inside)
#   spacing        - OPTIONAL - px between astroids around the ring, default 18
#   center_percent - OPTIONAL - where across the screen the center is (0.0-1.0), default 0.5
#   start_delay    - OPTIONAL - seconds before the ring starts coming in
#   group          - OPTIONAL - node group every ring astroid is added to
func spawn_astroid_ring(config: Dictionary) -> void:
	var size: Vector2 = get_viewport_rect().size
	var scene: PackedScene = config.get("enemy", ASTROID_SMALL)
	var radius: float = config.get("radius", size.x * 0.5 - 10)
	var speed: float = config.get("speed", 40.0)
	var spacing: float = config.get("spacing", 18.0)
	var start_delay: float = config.get("start_delay", 0.0)
	var center_percent: float = config.get("center_percent", 0.5)

	var center := Vector2(size.x * center_percent, -radius - FORMATION_ENTRY_MARGIN)
	var velocity: Vector2 = Vector2.DOWN * speed
	var count := int(ceil(TAU * radius / spacing))
	for i in count:
		var angle: float = TAU * i / count
		_spawn_astroid_on_path(scene, center + Vector2.from_angle(angle) * radius, velocity, start_delay, config.get("group", ""))


# Spawns one astroid that is "at" `pos` right now, moving at `velocity`. It
# isn't added to the scene until it reaches the screen edge, so the formation
# keeps its exact shape as it slides in.
func _spawn_astroid_on_path(scene: PackedScene, pos: Vector2, velocity: Vector2, base_delay: float, group: String = "") -> void:
	var area := Rect2(Vector2.ZERO, get_viewport_rect().size).grow(FORMATION_ENTRY_MARGIN)
	var t_enter := _time_to_enter(pos, velocity, area)
	if t_enter < 0.0:
		return   # this path never crosses the screen, so skip it
	var entry_pos: Vector2 = pos + velocity * t_enter
	var astroid_config := {"scene": scene, "start": entry_pos, "end": entry_pos + velocity, "speed": velocity.length()}
	if group != "":
		astroid_config["group"] = group
	var delay: float = base_delay + t_enter
	if delay <= 0.0:
		spawn_astroid(astroid_config)
		return
	# Same delayed-spawn handling spawn_drift_wave() uses.
	note_spawn(delay)
	hold_wave_for_spawn()
	astroid_config["wave_serial"] = _wave_serial   # see cancel_pending_astroids()
	get_tree().create_timer(delay, false).timeout.connect(_spawn_delayed_drift.bind(astroid_config))


# Seconds until a point at `pos` moving at `velocity` first enters `area`.
# Returns 0.0 if it's already inside, or -1.0 if it never gets there.
func _time_to_enter(pos: Vector2, velocity: Vector2, area: Rect2) -> float:
	var t_min := 0.0
	var t_max := INF
	for axis in 2:
		var p: float = pos[axis]
		var v: float = velocity[axis]
		var lo: float = area.position[axis]
		var hi: float = area.end[axis]
		if is_zero_approx(v):
			if p < lo or p > hi:
				return -1.0
		else:
			var t1: float = (lo - p) / v
			var t2: float = (hi - p) / v
			t_min = maxf(t_min, minf(t1, t2))
			t_max = minf(t_max, maxf(t1, t2))
	return t_min if t_min <= t_max else -1.0


func spawn_hive_wave(config: Dictionary) -> void:
	"""Spawn a "hive" enemy (see enemies/hive_solo.gd's slow march) via
	BaseLevel.spawn_hive_solo(), from a labeled config - see
	spawn_hive_wave(config)'s field list in the header comment above."""
	var start_percent: float = config.get("start_percent", LANE_CENTER)
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.TOP), start_percent)
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.BOTTOM), config.get("end_percent", start_percent))
	spawn_hive_solo(
		config.get("enemy", fallback_enemy),
		start_pos,
		end_pos,
		config.get("start_delay", 0.0),
	)


func spawn_hive_shielded_wave(config: Dictionary) -> HiveSolo:
	"""A hive enemy with a row of astroids drifting ahead of it - see
	spawn_hive_shielded_wave(config)'s field list in the header comment."""
	var start_percent: float = config.get("start_percent", LANE_CENTER)
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.TOP), start_percent)
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.BOTTOM), config.get("end_percent", start_percent))
	var solo := spawn_hive_solo(config.get("enemy", fallback_enemy), start_pos, end_pos, 0.0)
	var dir: Vector2 = (end_pos - start_pos).normalized()
	var across := Vector2(-dir.y, dir.x)   # the row runs across the hive's path
	var count: int = config.get("shield_count", 3)
	var spacing: float = config.get("shield_spacing", 18.0)
	var distance: float = config.get("shield_distance", 36.0)
	var curve_radius: float = config.get("shield_curve_radius", 0.0)
	for i in count:
		var slot: float = i - (count - 1) * 0.5
		var pos: Vector2 = start_pos + dir * distance + across * spacing * slot
		if curve_radius > 0.0:
			# On an arc around a point behind the row's middle, spaced `spacing` apart along it.
			var arc_center: Vector2 = start_pos + dir * (distance - curve_radius)
			pos = arc_center + dir.rotated(spacing * slot / curve_radius) * curve_radius
		spawn_astroid({"scene": config.get("shield_enemy", ASTROID_SMALL), "start": pos,
			"end": pos + dir, "speed": config.get("shield_speed", 40.0)})
	return solo


func spawn_hive_squad_wave(config: Dictionary) -> HiveSquad:
	"""Spawn a two-enemy hive squad (see enemies/hive_squad.gd) via
	BaseLevel.spawn_hive_squad(), from a labeled config - see the field list
	in the header comment above. Returns the squad."""
	var start_percent: float = config.get("start_percent", LANE_CENTER)
	var start_pos: Vector2 = _side_point(config.get("start_side", Side.TOP), start_percent)
	var end_pos: Vector2 = _side_point(config.get("end_side", Side.BOTTOM), config.get("end_percent", start_percent))
	return spawn_hive_squad(
		config.get("enemy", fallback_enemy),
		start_pos,
		end_pos,
		config.get("start_delay", 0.0),
	)


func spawn_flower_wave(config: Dictionary) -> void:
	"""Spawn one falling-leaf flower (see enemies/flower_enemy.gd) via
	BaseLevel.spawn_flower(), from a labeled config - see
	spawn_flower_wave(config)'s field list in the header comment above."""
	spawn_flower(_flower_spawn_config(config))


func spawn_flower_squad_wave(config: Dictionary) -> FlowerSquad:
	"""Spawn a 3-flower squad (see enemies/flower_squad.gd) via
	BaseLevel.spawn_flower_squad(), from a labeled config - see
	spawn_flower_squad_wave(config)'s field list in the header comment
	above."""
	return spawn_flower_squad(_flower_spawn_config(config))


const GATHER_FROM_SIDE := 108.0   # flower 2 squad from a side: px from its start (48px off screen) to where it piles up


func spawn_flower_2_squad_wave(config: Dictionary) -> Flower2Squad:
	"""Spawn a flower enemy 2 squad (see enemies/flower2_squad.gd) - see
	spawn_flower_2_squad_wave(config)'s field list in the header comment."""
	var size: Vector2 = get_viewport_rect().size
	var spacing: float = config.get("spacing", 16.0)
	var count: int = clampi(config.get("squad_size", 3), 1, 3)
	# A small triangle around its center: one on top, two below.
	var all_offsets: Array[Vector2] = [
		Vector2(0.0, -spacing * 0.577),
		Vector2(-spacing * 0.5, spacing * 0.289),
		Vector2(spacing * 0.5, spacing * 0.289),
	]
	var squad := Flower2Squad.new()
	var side: int = config.get("start_side", Side.TOP)
	var percent: float = config.get("start_percent", LANE_CENTER)
	if side == Side.TOP:
		squad.center = Vector2(size.x * percent, FLOWER_ENTRY_Y - spacing)
		squad.gather_distance = size.y * float(config.get("gather_percent", 0.25)) - squad.center.y
	else:
		squad.center = _side_point(side, percent)
		squad.gather_distance = GATHER_FROM_SIDE
	squad.gather_distance = config.get("gather_distance", squad.gather_distance)
	var into_screen := {Side.TOP: Vector2.DOWN, Side.BOTTOM: Vector2.UP, Side.LEFT: Vector2.RIGHT, Side.RIGHT: Vector2.LEFT}
	squad.entry_dir = config.get("entry_dir", into_screen[side])
	squad.entry_speed = config.get("entry_speed", 35.0)
	for i in count:
		var f = config.get("enemy", FLOWER_2).instantiate()
		add_child(f)
		f.launch(squad.center + all_offsets[i], {"start_phase": 0.0})
		f.squad_hold()
		note_spawn(0.0)
		if f.has_signal("died"):
			f.died.connect(_on_enemy_died)
		squad.members.append(f)
		squad.offsets.append(all_offsets[i])
	add_child(squad)
	return squad


func _flower_spawn_config(config: Dictionary) -> Dictionary:
	"""Turn a wave-style flower config ("enemy", "start_percent", ...) into
	the {"scene", "start", ...} config BaseLevel's flower helpers take.
	Everything else (start_delay, attack_heights, fall_speed, ...) is passed
	straight through."""
	var size: Vector2 = get_viewport_rect().size
	var result := {}
	for key in config:
		if key != "enemy" and key != "start_percent":
			result[key] = config[key]
	result["scene"] = config.get("enemy", fallback_enemy)
	result["start"] = Vector2(size.x * float(config.get("start_percent", LANE_CENTER)), FLOWER_ENTRY_Y)
	return result


func _spawn_boss_wave() -> void:
	"""Call this from whichever wave function is the level's boss wave (see
	the header comment's example). spawn_boss() (BaseLevel) hands back a
	plain Node since it works for any boss scene - only connect
	retreat_started if this particular boss actually has it, so this stays
	usable for a boss scene that doesn't."""
	var screen_width: float = get_viewport_rect().size.x
	var boss := spawn_boss(boss_scene, Vector2(screen_width / 2.0, 90.0))
	if boss and boss.has_signal("retreat_started"):
		boss.retreat_started.connect(_on_boss_retreat_started)


# Fires each time the boss crosses a retreat health threshold (see
# yellow_miniboss.gd's custom_take_damage()/retreat_started) and goes
# invincible/offscreen. Spawns two squads as "adds" - the SAME squad
# behavior the normal waves above use, just not listed in `waves` since
# they're tied to the boss fight rather than a numbered wave. Once every add
# is GONE - killed, or left to fly off the edge of the screen unkilled -
# BaseLevel.resolve_boss_add_death() (wired up below) automatically calls
# resume_after_adds() on the boss so it comes back down. Deliberately
# connected to each squad's member_gone signal, not enemy_died - enemy_died
# only fires on an actual kill (it's what scores points, wired up separately
# in BaseLevel.spawn_squad()), so wiring resolve_boss_add_death() to it
# instead used to leave the fight stalled forever if the player let an add
# escape off the bottom of the screen instead of killing it.
func _on_boss_retreat_started() -> void:
	var left_squad := spawn_squad(fallback_enemy, _side_point(Side.TOP, LANE_LEFT), _side_point(Side.BOTTOM, LANE_LEFT), 0.0, DEFAULT_CIRCLE_PROGRESS, DRIFT_RIGHT)
	var right_squad := spawn_squad(fallback_enemy, _side_point(Side.TOP, LANE_RIGHT), _side_point(Side.BOTTOM, LANE_RIGHT), BOSS_ADD_STAGGER_DELAY, DEFAULT_CIRCLE_PROGRESS, DRIFT_LEFT)
	start_boss_add_wave(left_squad.squad_size + right_squad.squad_size)
	left_squad.member_gone.connect(resolve_boss_add_death)
	right_squad.member_gone.connect(resolve_boss_add_death)
