# a_test.gd
#
# A copy of levels/tutorial_ver2.1.gd (2026-12-22) - the whole reworked
# tutorial, to test and try changes on. Edits here don't change 2.1. The single
# waves that were built here (junk, Jump On) are both part of it.
#
# Waves:
#   _movement_wave     talk + Movement card, dodge astroids
#   _shoot_wave        talk + Shoot card, destroy 10 astroids
#   _junk_wave         collect 10 pieces of junk (Red Frog talks in the side box)
#   _jump_wave         talk + Jump card, jump over astroids 3 times
#   _jump_on_wave      jump on green-bordered astroids, destroy 50 (side box talk)
#   _final_exam_wave   talk, then all three at once
#   _outro_wave        talk, end of the level
#
# Taken out: waves 3 (absorb), 3b (green bubbles) and 5a-5c (using bubbles),
# plus the final exam's gray ships (only there to absorb) and its bomb ring
# (bombs were taught in 5c, with bubbles). The absorb button stays off all
# level.
#
# The dialogue and challenges are in this file. The first three waves' spawns
# are shared with the real tutorial and level_0 (waves/asteroid_*_wave_1.gd) -
# to change them, put new spawn calls here instead of editing those files.
# Challenges, retries and "no dying in the tutorial" come from TutorialLevel.
extends TutorialLevel

# --- Junk wave ---
const JUNK := preload("res://collectables/junk_collectable.tscn")
const JunkCollectable := preload("res://collectables/junk_collectable.gd")

const CHALLENGE_COLLECT_JUNK := "collect_junk"
const JUNK_GOAL := 10         # how many the player needs
const JUNK_TOTAL := 12        # how many spawn
const GUARDED_JUNK := 4       # the last this many have astroids in front of them
const GUARD_DISTANCE := 20.0  # px from the junk to its guard astroids
const GUARD_ANGLES := [-50.0, 0.0, 50.0]   # degrees off the way it's heading
const JUNK_SPEED := 45.0      # px/s - same as the tutorial's small astroids
const OPENING_LINE_LEAD := 3.0   # seconds of talking before the first piece / astroid comes in (junk + Jump On waves)
const JUNK_INTERVAL := 3.0    # seconds between pieces, after the first one
const ASTROID_INTERVAL := 0.5 # seconds between small astroids, once the first piece is gone

# --- Jump On wave ---
const TargetHint := preload("res://effects/target_hint.gd")

const ASTROID_GOAL := 50
const JUMP_ASTROID_SPEED := 45.0   # px/s - same as the tutorial's small astroids
const NEXT_ASTROID_DELAY := 1.0    # seconds between one labeled astroid leaving and the next
# Loose astroids that drop at random spots while the formations are coming.
const MEDIUM_INTERVAL := 4.0       # seconds between medium ones
const SMALL_INTERVAL := 1.5        # seconds between small ones
const FORMATION_COUNT := 6
const FORMATION_ASTROIDS := 9      # normal astroids in the ring around the green one
# Ring size: a normal landing (30px shockwave) only gets the few astroids next
# to it, the green one (72px) reaches the whole ring.
const FORMATION_RADIUS := 55.0
const FORMATION_GAP_MIN := 3.5     # seconds between formations (random between these)
const FORMATION_GAP_MAX := 5.0


func _ready() -> void:
	super._ready()   # TutorialLevel sets up its full wave list + challenge hooks...
	waves = [_movement_wave, _shoot_wave, _junk_wave, _jump_wave, _jump_on_wave, _final_exam_wave, _outro_wave]   # ...then swap in the reworked one
	max_waves = waves.size()


## Fills in {count} in a wave's retry line with its challenge progress so far,
## then replays the wave as usual. A wave's optional "retry_reply" is Frog's
## answer, right after that line.
func _retry_wave() -> void:
	if _challenge.has("retry_line"):
		_challenge["retry_line"] = _challenge["retry_line"].format({"count": _challenge_count})
	var reply: String = _challenge.get("retry_reply", "")
	super()   # says the retry line right away, replays the wave a bit later
	if reply != "":
		say(reply, {"speaker": "Frog", "portrait": FACE_NEUTRAL, "duration": 2.0})


# Red Frog says hi, then dodging. Movement only.
func _movement_wave() -> void:
	_set_abilities(false, false, false)   # movement only - no shooting, jumping or absorbing
	begin_challenge({
		"title": "Movement",
		"text": "Move with W A S D. Dodge everything coming your way.",
		"challenge": "Avoid the asteroids without losing all your health",
		"kind": CHALLENGE_SURVIVE,
		"retry_line": "Let's try that again. You got this!",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Howdy new friend!", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Er, I mean old friend.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Well, I mean, I guess we're not friends, but I've seen you around at the conferences. Great field research on the indigenous hexagonal lotus root by the way.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Where are my manners? I'm Red Frog. And you are?", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Frog.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Oh, so you do speak! I thought your coms were fried for a second. More of the strong and almost silent type, eh.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Anyway, looks like you're on asteroid cleanup duty too. I know it's a drag but should go a little faster having someone to talk to.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Or um, I guess we can just talk to ourselves, in our heads, next to each other, at the same time. It's basically the same thing.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "First let's make our way deeper into the field, that's where all the action is and by action I just mean more asteroids.", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: how to move. Pauses until the player closes it.
		await show_info(TutorialCards.MOVEMENT)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidDodgeWave1.run(self)   # spawns (and the 6s next-wave timer) live in waves/asteroid_dodge_wave_1.gd


# Shooting unlocked, no jumping.
func _shoot_wave() -> void:
	_set_abilities(true, false, false)    # shooting unlocked, no jumping yet
	begin_challenge({
		"title": "Shoot",
		"text": "Hold J to fire. Damaging enemies fills your multiplier.",
		"challenge": "Destroy 10 astroids",
		"kind": CHALLENGE_DESTROY_ASTROIDS,
		"target": 10,
		# {count} = how many astroids they destroyed (see _retry_wave()).
		"retry_line": "Only {count}?! I was going easy on you too. Why don't I give you another chance to redeem yourself.",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Here we are. In a different portion of the vast vacuum of space. Time to do the equivalent of mopping the floors, but in giant mechanical war machines.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Want to make it into a competition to see who can clear out the most debris?", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "I will take that stoic silence as a yes!", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: shooting. Pauses until the player closes it.
		await show_info(TutorialCards.SHOOT)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidShootWave1.run(self)   # spawns live in waves/asteroid_shoot_wave_1.gd

	# Hand over to the next wave once only a quarter of what's left is still
	# on screen (after the last wall has come in), instead of waiting for
	# every astroid to clear.
	while _pending_spawns > 0 and is_inside_tree():   # everything has spawned
		await wait(0.1)
	await _wait_until_mostly_gone(get_tree().get_nodes_in_group("enemies"), EARLY_END_ON_SCREEN_FRACTION)
	_end_wave_early()


# Red Frog drops his junk: up to JUNK_TOTAL spinning yellow diamonds
# (collectables/junk_collectable.gd) drift across the screen - the first alone
# with a "Collect" label, the rest through a steady fall of small astroids, the
# last GUARDED_JUNK behind 3 astroids to shoot through. Shooting only, no
# jumping yet.
func _junk_wave() -> void:
	_set_abilities(true, false, false)   # shooting only - jumping is taught in the next wave
	begin_challenge({
		"title": "Collect",
		"text": "Fly into the junk to pick it up.",
		"challenge": "Collect %d pieces of junk" % JUNK_GOAL,
		"kind": CHALLENGE_COLLECT_JUNK,
		"target": JUNK_GOAL,
		# Said in the side box when the wave ends with fewer than JUNK_GOAL.
		"retry_line": "Sorry, I just lost all of the junk you collected. This dang trunk lock. Could you be a friend and just collect a few more?",
	})
	if not is_retry():   # opening line only the first time
		# Side box, so the game keeps going while he talks.
		say("Oh bunk! That clunk sound was a hunk of junk that slunk out of my trunk. We can't just leave it out there to run a munk, I mean muck!", RED_FROG)
		await wait(OPENING_LINE_LEAD)
	show_challenge()   # mission fades in

	# The first piece comes down the middle with "Collect" and two arrows on it.
	var first = JUNK.instantiate()
	first.show_hint = true
	add_child(first)
	first.launch(_side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER), JUNK_SPEED)
	while is_instance_valid(first) and is_inside_tree():   # until it's collected or missed
		await wait(0.1)

	# The other pieces, repeating: top left to bottom right, top right to
	# bottom left, then straight down a random lane. The diagonals start and
	# end at a slightly different spot each time. Small astroids fall in random
	# lanes the whole time. Stops early once the mission is done.
	for i in JUNK_TOTAL - 1:
		if not _challenge_pending(CHALLENGE_COLLECT_JUNK):
			break
		var from := randf_range(0.15, 0.85)
		var to := from
		match i % 3:
			0:
				from = randf_range(0.0, 0.3)
				to = randf_range(0.7, 1.0)
			1:
				from = randf_range(0.7, 1.0)
				to = randf_range(0.0, 0.3)
		var start := _side_point(Side.TOP, from)
		var end := _side_point(Side.BOTTOM, to)
		spawn_astroid({"scene": JUNK, "start": start, "end": end, "speed": JUNK_SPEED})
		# The last few hide behind astroids that travel along with them.
		if i >= JUNK_TOTAL - 1 - GUARDED_JUNK:
			for angle in GUARD_ANGLES:
				var offset: Vector2 = (end - start).normalized().rotated(deg_to_rad(angle)) * GUARD_DISTANCE
				spawn_astroid({"scene": ASTROID_SMALL, "start": start + offset, "end": end + offset, "speed": JUNK_SPEED})
		await _drop_astroids(JUNK_INTERVAL)

	# Keep the astroids coming until the last piece is collected or missed.
	while is_inside_tree() and _challenge_pending(CHALLENGE_COLLECT_JUNK) and not get_tree().get_nodes_in_group("junk").is_empty():
		await _drop_astroids(ASTROID_INTERVAL)

	# Got them all: on to the next wave once most of the astroids are off
	# screen. Fell short: the wave replays once the screen is clear.
	if _challenge_state == ChallengeState.DONE:
		await _wait_until_mostly_gone(get_tree().get_nodes_in_group("enemies"), EARLY_END_ON_SCREEN_FRACTION)
		_end_wave_early()


## One small astroid straight down a random lane every ASTROID_INTERVAL, for
## `seconds`.
func _drop_astroids(seconds: float) -> void:
	for i in roundi(seconds / ASTROID_INTERVAL):
		if not is_inside_tree():
			return
		var lane := randf_range(0.05, 0.95)
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": JUNK_SPEED})
		await wait(ASTROID_INTERVAL)


# Every piece of junk counts toward the mission when it's picked up.
func _on_node_added(node: Node) -> void:
	super(node)
	if node is JunkCollectable:
		node.collected.connect(_on_junk_collected)


func _on_junk_collected() -> void:
	if _challenge_pending(CHALLENGE_COLLECT_JUNK):
		_add_challenge_progress()


# Adds the "3/10" count to the mission panel (TutorialLevel only does that for
# its own challenges).
func _refresh_challenge_panel() -> void:
	super()
	if _challenge_shown and _challenge_kind() == CHALLENGE_COLLECT_JUNK:
		GameShell.set_tutorial_panel(_challenge["title"], _challenge["text"], _challenge["challenge"],
			"%d/%d" % [mini(_challenge_count, JUNK_GOAL), JUNK_GOAL], _challenge_state)


# Jumping unlocked, shooting switched off for this wave.
func _jump_wave() -> void:
	_set_abilities(false, true, false)    # jumping unlocked, shooting off so astroids have to be jumped
	begin_challenge({
		"title": "Jump",
		"text": "Press L to jump. After you land, the jump needs a moment to recharge before you can use it again.",
		"challenge": "Jump over astroids 3 times",
		"kind": CHALLENGE_JUMP_OVER,
		"target": 3,
		"retry_line": "Let's give it another hop!",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Nice collecting partner 🤠", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Hmmm, says here your ship is equipped with hyperdimensional optimized propulsion. Oh I get it H.O.P.! Cause you're a frog.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...","portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Seems like you have more of a sense of humor than you let on. Would love to see H.O.P. in action! I don't think I've seen modifications this advance on such an old model.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Oh um, not old model like old old. I meant more like vintage. Or um, distinguished.", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: jumping + its cooldown. Pauses until the player closes it.
		await show_info(TutorialCards.JUMP)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidJumpWave1.run(self)   # spawns live in waves/asteroid_jump_wave_1.gd

	# Hand over to the next wave once only a quarter of the ring is still on
	# screen - its dialogue starts while the rest of the ring slides out.
	while _pending_spawns > 0 and is_inside_tree():   # every ring astroid is in
		await wait(0.1)
	await _wait_until_mostly_gone(get_tree().get_nodes_in_group("wave_1_ring"), EARLY_END_ON_SCREEN_FRACTION)
	_end_wave_early()


# Jumping on green-bordered astroids (BaseEnemy.set_jump_kill(): only a jump on
# or right next to one can kill it, and that sets off a big green shockwave):
#   1. A labeled one down the middle, again and again until it's been jumped on.
#   2. Then FORMATION_COUNT formations, a green one inside a ring of normal ones,
#      every other one crossing diagonally - plus loose medium and small astroids
#      at random spots.
# Shooting + jumping on.
func _jump_on_wave() -> void:
	_set_abilities(true, true, false)   # shooting + jumping, no absorbing
	begin_challenge({
		"title": "Jump On",
		"text": "Jump on asteroids with a green border to destroy them.",
		"challenge": "Destroy %d asteroids" % ASTROID_GOAL,
		"kind": CHALLENGE_DESTROY_ASTROIDS,
		"target": ASTROID_GOAL,
		"retry_line": "Guess I won this round. Want to go again?",
		"retry_reply": "Once more.",
	})
	if not is_retry():
		# Side box, so the game keeps going while they talk (the lines queue up).
		say("Destruction competition part 2? I know you had fun last time. Who hates winning?", {"speaker": "Red Frog", "portrait": FACE_RED, "duration": 2.5})
		say("Adding a challenge couldn't hurt.", {"speaker": "Frog", "portrait": FACE_NEUTRAL, "duration": 2.5})
	await wait(OPENING_LINE_LEAD)
	show_challenge()   # mission fades in

	# 1. The labeled one, until it's been jumped on (nothing else kills it).
	# Skipped on a replay - they've done it by then.
	var jumped_on := [is_retry()]   # in an array so the signal below can change it
	while not jumped_on[0] and is_inside_tree():
		var a = ASTROID_SMALL.instantiate()
		add_child(a)
		a.set_jump_kill(true)   # green border
		var hint := TargetHint.new()
		hint.text = "Jump On"
		a.add_child(hint)
		a.died.connect(_on_enemy_died)
		a.died.connect(func(_value): jumped_on[0] = true)
		a.launch(_side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER), JUMP_ASTROID_SPEED)
		while is_instance_valid(a) and is_inside_tree():   # until it's jumped on or gone
			await wait(0.1)
		if is_inside_tree():
			await wait(NEXT_ASTROID_DELAY)

	# 2. Formations, each ring turned a random way: one straight down at a random
	# spot, the next diagonal from a random top corner, and so on. Stops early
	# once the mission is done.
	_loose_astroids_coming = true
	_drop_loose_astroids(ASTROID_MEDIUM, MEDIUM_INTERVAL)   # not awaited - these run alongside the formations
	_drop_loose_astroids(ASTROID_SMALL, SMALL_INTERVAL)
	for i in FORMATION_COUNT:
		if not _challenge_pending(CHALLENGE_DESTROY_ASTROIDS) or not is_inside_tree():
			break
		var from := randf_range(0.28, 0.72)   # across the screen, 0-1
		var to := from
		if i % 2 == 1:
			from = randf_range(-0.05, 0.1)
			to = randf_range(0.9, 1.05)
			if randf() < 0.5:   # right to left instead
				from = 1.0 - from
				to = 1.0 - to
		_spawn_formation(from, to)
		await _wait_while_challenge_pending(randf_range(FORMATION_GAP_MIN, FORMATION_GAP_MAX))
	_loose_astroids_coming = false

	# Won: on to the next wave once most of the astroids are off screen. Fell
	# short: the wave replays once the screen is clear.
	if _challenge_state == ChallengeState.DONE:
		await _wait_until_mostly_gone(get_tree().get_nodes_in_group("enemies"), EARLY_END_ON_SCREEN_FRACTION)
		_end_wave_early()


var _loose_astroids_coming := false

## One astroid straight down a random lane every `interval` seconds, until the
## formations are done.
func _drop_loose_astroids(astroid: PackedScene, interval: float) -> void:
	while _loose_astroids_coming and _challenge_pending(CHALLENGE_DESTROY_ASTROIDS) and is_inside_tree():
		var lane := randf_range(0.1, 0.9)
		spawn_drift_wave({"enemy": astroid, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": JUMP_ASTROID_SPEED})
		await wait(interval)


## A green-bordered astroid inside a ring of FORMATION_ASTROIDS normal ones,
## turned a random way. Goes from `from` at the top of the screen to `to` at the
## bottom (0 = left edge, 1 = right edge).
func _spawn_formation(from: float, to: float) -> void:
	var size := get_viewport_rect().size
	var center := Vector2(size.x * from, -FORMATION_RADIUS - 12.0)
	var end := Vector2(size.x * to, size.y)
	# Everything falls at JUMP_ASTROID_SPEED; diagonal ones also move sideways.
	var velocity := (end - center) * JUMP_ASTROID_SPEED / (end.y - center.y)
	var turn := randf() * TAU
	_spawn_formation_astroid(center, velocity, true)
	for j in FORMATION_ASTROIDS:
		_spawn_formation_astroid(center + Vector2.from_angle(turn + TAU * j / FORMATION_ASTROIDS) * FORMATION_RADIUS, velocity)


## One small astroid of a formation, moving at `velocity` from `at`.
func _spawn_formation_astroid(at: Vector2, velocity: Vector2, green: bool = false) -> void:
	var a = ASTROID_SMALL.instantiate()
	a.offscreen_despawn_margin = FORMATION_RADIUS * 2.0 + 32.0   # the back ones start well above the screen
	add_child(a)
	if green:
		a.set_jump_kill(true)
	a.died.connect(_on_enemy_died)
	a.launch(at, at + velocity, velocity.length())


# Everything from the earlier waves together. Jumping and shooting both on.
func _final_exam_wave() -> void:
	_set_abilities(true, true, false)
	begin_challenge({
		"title": "Final Exam",
		"text": "Use everything you've learned: move, jump and shoot.",
		"challenge": "Make it to the end without losing all your health",
		"kind": CHALLENGE_SURVIVE,
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "And check! Mandatory training requirements fulfilled. Guess all that's left is for us to get the frog out of here."},
			{"text": "No sweat.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		], RED_FROG)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	# --- 1. Dodge + shoot ---
	# Five lines of small astroids, each with a gap to slip through.
	var gaps := [0.5, 0.3, 0.7, 0.2, 0.8]
	for row in gaps.size():
		for lane in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]:
			if absf(lane - gaps[row]) < 0.15:
				continue   # leave a gap for the ship
			spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 45, "start_delay": row * 2.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.6, "speed": 30, "start_delay": 3.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.4, "speed": 30, "start_delay": 6.0})
	await wait(11.0)

	# --- 2. Jump ---
	# Two diagonal walls, then the big ring to jump into and back out of.
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 0.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 5.0})
	spawn_astroid_ring({"enemy": ASTROID_SMALL, "speed": 45.0, "spacing": 18.0, "start_delay": 10.0})
	await wait(18.0)

	# --- 3. Green formations ---
	# One straight down the middle, then one crossing from the top left.
	_spawn_formation(0.5, 0.5)
	await wait(4.5)
	_spawn_formation(0.0, 1.0)
	await wait(4.5)

	# --- 4. Walls + medium astroids ---
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.15, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 30, "start_delay": 1.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 4.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.85, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 30, "start_delay": 7.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 10.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.2, "speed": 30, "start_delay": 13.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_left", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 16.0})
	spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.8, "speed": 30, "start_delay": 19.0})
	spawn_diagonal_astroid_wall({"from_corner": "top_right", "enemy": ASTROID_SMALL, "speed": 40.0, "spacing": 18.0, "start_delay": 22.0})


# The goodbye - no challenge, so the right panel goes away. Then the medal for
# finishing: it shows up in the missions box, top right, with Red Frog's last line.
func _outro_wave() -> void:
	_set_abilities(true, true, false)
	clear_challenge()
	await talk([
		{"text": "A+, gold star, some third thing!"},
		{"text": "Let's celebrate a job well done, root beer floating flies on me!"},
		{"text": "Can't.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "Oh yeah, of course. I'm sure you have a ton of other work to do."},
		{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "..."},
		{"text": "Maybe next time?", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "Next time would be great! I'll hold you to it."},
	], RED_FROG)
	var medal := {"text": "Complete the tutorial", "progress": 0, "goal": 1, "done": false}
	GameShell.set_missions([medal], GameProgress.medals)
	GameProgress.award_tutorial_medal()
	medal["done"] = true
	GameShell.set_missions([medal], GameProgress.medals)
	GameShell.highlight_missions(4.0)
	await talk([
		{"text": "In the meantime don't forget your medal for cleanup duty. I wish we got paid in actual money but at least the bunker will trade these for some upgrades."},
	], RED_FROG)
