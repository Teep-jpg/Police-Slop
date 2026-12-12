## Connection UI managing the Fusion connect/disconnect flow, room joining, and menu toggling.
class_name UIConnection extends Control

const USER_CONFIG := "user://user_config.cfg"

## Passed to [method FusionClient.join_or_create_room] as a lobby property for room filtering.
@export var game_mode: String
@export var hud: Control
@export var menu: Control

@export_file("*.tscn") var main_menu_scene_path: String

@export_group("Connection")
@export var user_id_prefix: String = "user_"

@onready var nickname_input: LineEdit = %NicknameInput
@onready var room_input: LineEdit = %RoomInput
@onready var status_label: Label = %StatusLabel
@onready var connect_button: Button = %ConnectButton
@onready var disconnect_button: Button = %DisconnectButton
@onready var menu_button: Button = %MenuButton

var _connection_requested: bool
# Static so the error persists across scene reloads triggered by disconnect.
static var _error: String

# NODE METHODS

func _enter_tree() -> void:
	SceneContext.connection = self

func _ready() -> void:
	SceneContext.local_player_changed.connect(_on_local_player_changed)

	Fusion.room_left.connect(_on_room_left)
	Fusion.connection_failed.connect(_on_connection_failed)
	Fusion.connection_status_changed.connect(_on_connection_status_changed)

	connect_button.pressed.connect(_on_connect_pressed)
	disconnect_button.pressed.connect(_on_disconnect_pressed)
	menu_button.pressed.connect(_on_menu_button_pressed)

	_show_menu(true)
	_update_status()

	_load_nickname()

func _input(event: InputEvent) -> void:
	# After Escape releases pointer lock, browsers require a mouse click to
	# re-enter pointer lock. Recapture on any click in the game viewport.
	if event is InputEventMouseButton and event.pressed:
		if not menu.visible:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE:
			var show_menu := !menu.visible

			# Menu can be hidden only when there is already a local player spawned.
			if not show_menu and SceneContext.local_player == null:
				return

			_show_menu(show_menu)

# SIGNAL HANDLERS

func _on_connect_pressed() -> void:
	_connect()

func _on_disconnect_pressed() -> void:
	_disconnect()

func _on_menu_button_pressed() -> void:
	_error = ""
	# Disconnect signal before leaving to prevent the scene reload in the handler.
	Fusion.connection_status_changed.disconnect(_on_connection_status_changed)

	await _disconnect()

	get_tree().change_scene_to_file(main_menu_scene_path)

func _on_local_player_changed(player: Node) -> void:
	_show_menu(player == null)

func _on_room_left() -> void:
	_update_status()

func _on_connection_failed(error: String) -> void:
	_error = error
	_update_status()

func _on_connection_status_changed(status: int) -> void:
	if status == Fusion.STATUS_DISCONNECTED:
		get_tree().reload_current_scene()
	else:
		_error = ""

	_update_status()

# PRIVATE METHODS

func _connect() -> void:
	if Fusion.is_in_room():
		Fusion.leave_room()

	var user_id := "%s%d" % [user_id_prefix, randi()]
	_set_nickname()

	if not Fusion.is_connected_to_photon():
		Fusion.connect_to_photon(user_id)

	_connection_requested = true
	var connection_timeout: float = 15

	# Poll until connected — FusionClient.connect_to_server is async with no await.
	while not Fusion.is_connected_to_photon() && _connection_requested:
		connection_timeout -= 0.1

		if connection_timeout < 0:
			_error = "Connection timed out"
			Fusion.disconnect_from_photon()
			_update_status()
			return

		await get_tree().create_timer(0.1).timeout

	if not Fusion.is_connected_to_photon():
		_update_status()
		return

	var room_options := FusionRoomOptions.new()
	room_options.max_players = 8
	room_options.custom_properties = { "game_mode" : game_mode }
	room_options.lobby_properties = ["game_mode"]

	Fusion.join_or_create_room(room_input.text, room_options)

func _disconnect() -> void:
	if Fusion.get_connection_status() == Fusion.STATUS_DISCONNECTED:
		return

	_connection_requested = false
	Fusion.disconnect_from_photon()

	await Fusion.connection_status_changed

func _update_status() -> void:
	var status := Fusion.get_connection_status()
	var status_text := _get_connection_status_text(status)

	if _error:
		status_label.text = _error
		status_label.visible = true
	else:
		status_label.text = status_text
		status_label.visible = status != Fusion.STATUS_IN_ROOM and status != Fusion.STATUS_DISCONNECTED

	connect_button.visible = status == 0
	disconnect_button.visible = status != 0

func _show_menu(show_menu: bool) -> void:
	menu.visible = show_menu

	if hud != null:
		hud.visible = !show_menu

	var mode = Input.MOUSE_MODE_VISIBLE if show_menu else Input.MOUSE_MODE_CAPTURED
	Input.set_mouse_mode(mode)

func _get_connection_status_text(status: int) -> String:
	match status:
		Fusion.STATUS_DISCONNECTED:
			return "Disconnected"
		Fusion.STATUS_CONNECTING_TO_PHOTON:
			return "Connecting..."
		Fusion.STATUS_CONNECTED_TO_PHOTON:
			return "Connected"
		Fusion.STATUS_JOINING_ROOM:
			return "Joining Room..."
		Fusion.STATUS_IN_ROOM:
			return "In Room"
		Fusion.STATUS_ERROR:
			return "Error"

	return "Unknown"

func _load_nickname() -> void:
	var config = ConfigFile.new()
	var error: Error = config.load(USER_CONFIG)

	if error == Error.OK:
		nickname_input.text = config.get_value("player", "nickname", "")

func _set_nickname() -> void:
	if nickname_input.text == "":
		nickname_input.text = "Player" + str(randi_range(100, 999))
	else:
		var config = ConfigFile.new()
		config.load(USER_CONFIG)
		config.set_value("player", "nickname", nickname_input.text)
		config.save(USER_CONFIG)
