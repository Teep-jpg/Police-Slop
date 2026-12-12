## Remembers window position, size and screen between runs. Arrange your test windows once and
## every later run restores the layout — handy when testing with multiple instances.
## Debug builds only.
##
## Setup:
## 1. Add this script as an autoload named `WindowMemory` (Project -> Project Settings -> Globals).
## 2. Give each run instance the launch argument `-window VALUE` (Debug -> Customize Run
##    Instances), where VALUE is any profile name (1, 2, Host, Client, ...). From the command
##    line, pass it after the user-args separator: `-- -window Host`.
## 3. Run and position the windows where you want them. That's it — the next launch restores them.
##
## Works across multiple monitors. The profile name is shown in the window title. Without a
## `-window` argument the profile "main" is used, so a single window is remembered too.
## Layouts are saved as `user://window_memory_<profile>.cfg`; delete a file to reset it.
extends Node

# `-window VALUE` flag; VALUE names the preset.
const ARG_NAME := "window"
const DEFAULT_KEY := "main"

# A move/resize fires many notifications; debounce them into a single save.
const SAVE_DEBOUNCE := 0.25

const LAYOUT_PATH_FMT := "user://window_memory_%s.cfg"
const SECTION := "window"
const KEY_SCREEN := "screen"
const KEY_POSITION := "position"
const KEY_SIZE := "size"

var _key := ""
var _last_state := {}
# Saving stays off until the initial restore is done, so it can't capture the default spawn spot.
var _save_enabled := false
var _save_timer: Timer


func _ready() -> void:
	if not OS.is_debug_build():
		return
	_key = _resolve_key()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.timeout.connect(_save_if_changed)
	add_child(_save_timer)
	_restore_layout()
	_save_enabled = true

	# Show the preset in the title bar. Use Window.title, not DisplayServer, or the engine's
	# startup title overwrites it.
	var window := get_window()
	window.title = "%s [WindowMemory: %s]" % [window.title, _key]


func _notification(what: int) -> void:
	if not _save_enabled:
		return
	match what:
		NOTIFICATION_WM_POSITION_CHANGED, NOTIFICATION_WM_SIZE_CHANGED:
			_save_timer.start(SAVE_DEBOUNCE)
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			# Flush any pending move before focus loss / quit.
			_save_if_changed()


func _resolve_key() -> String:
	# Return VALUE from `-window VALUE`; user args (after `--`) are checked first.
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for i in args.size():
		if args[i].lstrip("-") == ARG_NAME and i + 1 < args.size():
			return args[i + 1]
	return DEFAULT_KEY


func _restore_layout() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(LAYOUT_PATH_FMT % _key) != OK or DisplayServer.get_screen_count() <= 0:
		_last_state = _capture_state()
		return
	var screen: int = cfg.get_value(SECTION, KEY_SCREEN, 0)
	var rel_pos: Vector2i = cfg.get_value(SECTION, KEY_POSITION, Vector2i.ZERO)
	var size: Vector2i = cfg.get_value(SECTION, KEY_SIZE, Vector2i.ZERO)
	# Fall back to the primary monitor if the saved one is gone.
	screen = clampi(screen, 0, DisplayServer.get_screen_count() - 1)
	if size.x > 0 and size.y > 0:
		DisplayServer.window_set_size(size)
	# Set the screen first; window_set_position alone won't move across monitors.
	DisplayServer.window_set_current_screen(screen)
	DisplayServer.window_set_position(_on_screen_position(screen, size, rel_pos))
	_last_state = _capture_state()


# Saved position relative to the screen origin, pulled back onto the screen's usable area so the
# window stays reachable even if the monitor layout shrank since the layout was saved.
func _on_screen_position(screen: int, size: Vector2i, rel_pos: Vector2i) -> Vector2i:
	var target := DisplayServer.screen_get_position(screen) + rel_pos
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var max_pos := usable.position + (usable.size - size).max(Vector2i.ZERO)
	return target.clamp(usable.position, max_pos)


func _save_if_changed() -> void:
	if _key.is_empty() or not _save_enabled:
		return
	var state := _capture_state()
	if state == _last_state:
		return
	_last_state = state
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, KEY_SCREEN, state[KEY_SCREEN])
	cfg.set_value(SECTION, KEY_POSITION, state[KEY_POSITION])
	cfg.set_value(SECTION, KEY_SIZE, state[KEY_SIZE])
	cfg.save(LAYOUT_PATH_FMT % _key)


func _capture_state() -> Dictionary:
	var screen := DisplayServer.window_get_current_screen()
	var rel_pos := DisplayServer.window_get_position() - DisplayServer.screen_get_position(screen)
	return {
		KEY_SCREEN: screen,
		KEY_POSITION: rel_pos,
		KEY_SIZE: DisplayServer.window_get_size(),
	}
