extends Node
## TimeWarp: speeds up Melvor Idle 2's simulation.
##
## Loaded as a Godot autoload from user://mods/timewarp.gd via an [autoload]
## block in user://device_settings/override.cfg (see install.ps1).
##
## How it works: the game advances its simulation by exactly one tick per
## physics frame and never looks at the frame's delta, so running more physics
## frames per real second runs more game ticks per real second.
## Engine.time_scale is left at 1.0 on purpose (the game ignores it).
##
## Hotkeys (physical key positions, US layout names):
##   Alt + ]   faster
##   Alt + [   slower
##   Alt + \   back to x1

const SPEEDS := [1, 2, 3, 5, 10, 25, 50]

## Ignore hotkeys for this long after load, so the game has certainly cached
## its tick length (Constants static ctor) at the normal rate first.
const ARM_DELAY_MSEC := 5000
## How often to log the measured speed while sped up.
const MEASURE_PERIOD_USEC := 2000000
## Minimum frame rate the step cap must still allow full speed at.
const MIN_FPS_FOR_FULL_SPEED := 20.0
## How long the label stays visible after going back to x1.
const LABEL_LINGER_MSEC := 1500

## Self-repair: the game rewrites override.cfg from scratch on every quit,
## which drops our [autoload] block. When true, the mod puts the block back
## when it is unloaded (after the game's write) and checks it periodically.
## Off by default until verified in game; install.ps1 -EnableSelfRepair sets it.
const SELF_REPAIR := false
const REPAIR_CHECK_MSEC := 15000
const OVERRIDE_PATH := "user://device_settings/override.cfg"
## Must stay identical to the block written by install.ps1 (tests check this).
const BLOCK_BEGIN := "; >>> TimeWarp mod (melvor2-speed-mod) >>>"
const BLOCK_END := "; <<< TimeWarp mod <<<"
const BLOCK := "\r\n" + BLOCK_BEGIN + "\r\n[autoload]\r\nTimeWarp=\"*user://mods/timewarp.gd\"\r\n" + BLOCK_END + "\r\n"

var _base_tps := 60
var _base_max_steps := 8
var _index := 0
var _loaded_msec := 0
var _steps := 0
var _window_start_usec := 0
var _last_measured := 0.0
var _hide_label_at_msec := -1
var _next_repair_check_msec := 0
var _layer: CanvasLayer
var _label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_base_tps = Engine.physics_ticks_per_second
	_base_max_steps = Engine.max_physics_steps_per_frame
	_loaded_msec = Time.get_ticks_msec()
	_next_repair_check_msec = _loaded_msec + REPAIR_CHECK_MSEC
	_build_label()
	print("[TimeWarp] loaded (base %d ticks/s, max %d steps/frame, self-repair %s)"
			% [_base_tps, _base_max_steps, "on" if SELF_REPAIR else "off"])


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = _base_tps
	Engine.max_physics_steps_per_frame = _base_max_steps
	if SELF_REPAIR:
		_repair_override()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# Alt only. AltGr arrives as Ctrl+Alt on Windows and is ignored on purpose.
	if not key.alt_pressed or key.ctrl_pressed or key.shift_pressed or key.meta_pressed:
		return
	var code: int = key.physical_keycode
	if code == KEY_NONE:
		code = key.keycode
	var target := -1
	match code:
		KEY_BRACKETRIGHT:
			target = _index + 1
		KEY_BRACKETLEFT:
			target = _index - 1
		KEY_BACKSLASH:
			target = 0
		_:
			return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() - _loaded_msec < ARM_DELAY_MSEC:
		print("[TimeWarp] hotkey ignored: not armed yet")
		return
	set_speed_index(target)


## Public so it can be driven from a console or test harness.
func set_speed_index(index: int) -> void:
	index = clampi(index, 0, SPEEDS.size() - 1)
	if index == _index and Engine.physics_ticks_per_second == _base_tps * SPEEDS[index]:
		return
	_index = index
	var speed: int = SPEEDS[_index]
	var tps := _base_tps * speed
	var max_steps := _base_max_steps
	if speed > 1:
		max_steps = maxi(_base_max_steps, ceili(tps / MIN_FPS_FOR_FULL_SPEED))
	Engine.physics_ticks_per_second = tps
	Engine.max_physics_steps_per_frame = max_steps
	Engine.time_scale = 1.0
	_steps = 0
	_window_start_usec = Time.get_ticks_usec()
	_last_measured = 0.0
	print("[TimeWarp] speed x%d (%d ticks/s, max %d steps/frame)" % [speed, tps, max_steps])
	_update_label()


func get_speed() -> int:
	return SPEEDS[_index]


func _physics_process(_delta: float) -> void:
	_steps += 1


func _process(_delta: float) -> void:
	var now_msec := Time.get_ticks_msec()
	if SELF_REPAIR and now_msec >= _next_repair_check_msec:
		_next_repair_check_msec = now_msec + REPAIR_CHECK_MSEC
		_repair_override()
	if _hide_label_at_msec >= 0 and now_msec >= _hide_label_at_msec:
		_hide_label_at_msec = -1
		_label.visible = false
	if SPEEDS[_index] == 1:
		return
	var now_usec := Time.get_ticks_usec()
	var elapsed_usec := now_usec - _window_start_usec
	if elapsed_usec < MEASURE_PERIOD_USEC:
		return
	var seconds := elapsed_usec / 1000000.0
	_last_measured = (_steps / seconds) / _base_tps
	print("[TimeWarp] measured x%.1f (%d physics steps in %.2f s, target x%d)"
			% [_last_measured, _steps, seconds, SPEEDS[_index]])
	_steps = 0
	_window_start_usec = now_usec
	_update_label()


func _build_label() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 128
	add_child(_layer)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 4)
	_label.modulate.a = 0.75
	# Centered in the game's bottom bar: its middle is empty, while the right end
	# holds the music and notes buttons and the left end the action tracker.
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.offset_left = 0
	_label.offset_right = 0
	_label.offset_bottom = -4
	_label.visible = false
	_layer.add_child(_label)


func _update_label() -> void:
	var speed: int = SPEEDS[_index]
	if speed == 1:
		_label.text = "TimeWarp x1"
		_label.visible = true
		_hide_label_at_msec = Time.get_ticks_msec() + LABEL_LINGER_MSEC
		return
	_hide_label_at_msec = -1
	if _last_measured > 0.0:
		_label.text = "TimeWarp x%d (%.1f)" % [speed, _last_measured]
	else:
		_label.text = "TimeWarp x%d" % speed
	_label.visible = true


## Re-append our autoload block if the game rewrote override.cfg without it.
func _repair_override() -> void:
	var text := ""
	if FileAccess.file_exists(OVERRIDE_PATH):
		var reader := FileAccess.open(OVERRIDE_PATH, FileAccess.READ)
		if reader == null:
			push_warning("[TimeWarp] cannot read %s" % OVERRIDE_PATH)
			return
		text = reader.get_as_text()
		reader.close()
	if text.find(BLOCK_BEGIN) != -1:
		return
	var writer: FileAccess
	if FileAccess.file_exists(OVERRIDE_PATH):
		writer = FileAccess.open(OVERRIDE_PATH, FileAccess.READ_WRITE)
	else:
		writer = FileAccess.open(OVERRIDE_PATH, FileAccess.WRITE)
	if writer == null:
		push_warning("[TimeWarp] cannot write %s" % OVERRIDE_PATH)
		return
	writer.seek_end()
	writer.store_string(BLOCK)
	writer.close()
	print("[TimeWarp] re-added autoload block to override.cfg")
