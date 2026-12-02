extends Node

signal sdk_ready
signal sdk_unavailable(reason)
signal sdk_error(operation, reason)
signal gameplay_changed(active)
signal ad_started(kind)
signal ad_finished(kind, result)
signal rewarded_result(granted)
signal shareable_url_received(url)
signal state_changed(state)

enum State { INITIALIZING, LOADING, MENU, GAMEPLAY, INTERRUPTED, AD, ERROR, UNSUPPORTED }
const REQUEST = preload("request.gd")
const SETTING = "poki_sdk/"
const AD_METHODS = ["commercialBreak", "rewardedBreak"]

var state = State.INITIALIZING
var environment = "native"
var bridge = null
var init_callback = null
var ready = false
var initialized = false
var playing = false
var loaded = false
var loading_sent = false
var suspended = false
var requests = {}
var sequence = 0
var active_ad = 0
var log_entries = []
var pause_snapshot = {}
var audio_snapshot = {}
var debug_log = false
var mock = ""
var mock_delay = 0.1

func _option(name: String, fallback):
	var key = SETTING + name
	return ProjectSettings.get_setting(key) if ProjectSettings.has_setting(key) else fallback

func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	if OS.is_debug_build() and not OS.has_feature("poki"):
		debug_log = _option("logging", false) == true
		mock = str(ProjectSettings.get_setting(SETTING + "mock")) if ProjectSettings.has_setting(SETTING + "mock") else ""
	if OS.has_feature("JavaScript"):
		bridge = JavaScript.get_interface("GodotPokiBridge")
	if bridge != null:
		environment = "web"
		mock = ""
		init_callback = JavaScript.create_callback(self, "_on_init")
		bridge.init(init_callback)
	elif not mock.empty():
		environment = "mock"
		call_deferred("_finish_init", mock != "unavailable", "Mock SDK unavailable")
	else:
		environment = "web_without_shell" if OS.has_feature("JavaScript") else "native"
		call_deferred("_finish_init", false, "Poki HTML shell unavailable")

func _on_init(args: Array) -> void:
	call_deferred("_finish_init", args[0] == true, str(args[1]))

func _finish_init(ok: bool, reason: String) -> void:
	if initialized:
		return
	initialized = true
	ready = ok
	_note("init", "ready" if ok else reason)
	if ok:
		_sync()
		emit_signal("sdk_ready")
	else:
		_update_state()
		emit_signal("sdk_unavailable", reason)

func is_ready() -> bool:
	return ready

func is_ad_running() -> bool:
	return active_ad != 0

func is_gameplay_active() -> bool:
	return playing

func loading_finished() -> void:
	if loaded:
		return
	loaded = true
	_sync()

func start_gameplay() -> void:
	if is_ad_running() or not loaded or playing:
		_note("gameplayStart", "blocked")
		return
	playing = true
	suspended = false
	_sync()
	emit_signal("gameplay_changed", true)

func stop_gameplay() -> void:
	if is_ad_running() or not playing:
		_note("gameplayStop", "blocked")
		return
	playing = false
	suspended = true
	if loading_sent:
		_invoke("gameplayStop", [], true)
	_update_state()
	emit_signal("gameplay_changed", false)

func _sync() -> void:
	if is_ad_running():
		return
	if ready and loaded and not loading_sent:
		loading_sent = true
		_invoke("gameLoadingFinished", [], true)
		if playing:
			_invoke("gameplayStart", [], true)
	elif ready and playing and loading_sent:
		_invoke("gameplayStart", [], true)
	_update_state()

func _update_state() -> void:
	var next = State.INITIALIZING
	if is_ad_running():
		next = State.AD
	elif initialized:
		if not ready:
			next = State.ERROR if environment == "web" else State.UNSUPPORTED
		elif not loaded:
			next = State.LOADING
		elif playing:
			next = State.GAMEPLAY
		elif suspended:
			next = State.INTERRUPTED
		else:
			next = State.MENU
	if next != state:
		state = next
		emit_signal("state_changed", state)

func commercial_break():
	return _ad("commercialBreak")

func rewarded_break():
	return _ad("rewardedBreak")

func commercial_then(owner: Node, method: String) -> bool:
	if is_ad_running():
		return false
	var request = commercial_break()
	if request == null:
		return false
	request.connect("completed", self, "_continue_if_current", [weakref(owner), method], CONNECT_ONESHOT)
	return true

func _continue_if_current(_result: Dictionary, owner: WeakRef, method: String) -> void:
	var node = owner.get_ref()
	if is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion():
		node.call(method)

func _ad(method: String):
	if is_ad_running() or playing:
		_note(method, "blocked")
		return null
	var request = _create_request(method)
	var id = sequence
	active_ad = id
	_update_state()
	if ready:
		_suspend_for_ad()
	call_deferred("_dispatch", id, [])
	return request

func shareable_url(params: Dictionary):
	return _invoke("shareableURL", [params])

func get_url_param(name: String):
	return _invoke("getURLParam", [name])

func move_pill(top_percent: float, top_px: int = 0):
	return _invoke("movePill", [clamp(top_percent, 0.0, 50.0), top_px])

func open_external_link(url: String):
	if not url.begins_with("https://"):
		return null
	return _invoke("openExternalLink", [url], true)

func measure(category: String, what: String, action: String):
	for part in [category, what, action]:
		if part.empty() or "/" in part or "^" in part:
			return null
	return _invoke("measure", [category, what, action], true)

func _invoke(method: String, args: Array, immediate: bool = false):
	if is_ad_running():
		_note(method, "blocked")
		return null
	var request = _create_request(method)
	# Browser link handling must keep the original user gesture.
	if immediate:
		_dispatch(sequence, args)
	else:
		call_deferred("_dispatch", sequence, args)
	return request

func _create_request(method: String):
	sequence += 1
	var request = REQUEST.new()
	requests[sequence] = {"request": request, "method": method, "shown": false}
	return request

func _dispatch(id: int, args: Array) -> void:
	if not requests.has(id):
		return
	var job = requests[id]
	var method = job.method
	if not ready or (is_ad_running() and id != active_ad and method != "gameplayStop"):
		_receive(id, "unavailable", null)
		return
	_note(method, "request")
	if bridge != null:
		# Godot 3 JavaScript callbacks cannot bind arguments. Each callback object
		# retains its request ID through an independent Reference.
		var receiver = preload("receiver.gd").new(self, id)
		job.receiver = receiver
		bridge.invoke(method, JSON.print(args), receiver.callback)
	elif environment == "mock":
		_mock_response(id, method)
	else:
		_receive(id, "unavailable", null)

func bridge_result(id: int, args: Array) -> void:
	call_deferred("_receive", id, str(args[0]), args[1])

func _mock_response(id: int, method: String) -> void:
	if method in AD_METHODS:
		yield(get_tree().create_timer(mock_delay, true), "timeout")
		if mock == "error":
			_receive(id, "error", "Mock rejected promise")
			return
		if mock in ["finished", "duplicate", "declined"]:
			_receive(id, "shown", null)
		_receive(id, "done", method == "rewardedBreak" and mock in ["finished", "duplicate"])
		if mock == "duplicate":
			_receive(id, "done", true)
	else:
		_receive(id, "done", "https://example.invalid/game" if method == "shareableURL" else null)

func _receive(id: int, phase: String, value) -> void:
	if not requests.has(id):
		_note("callback", "duplicate")
		return
	var job = requests[id]
	var method = job.method
	if phase == "shown":
		if id == active_ad and not job.shown:
			job.shown = true
			emit_signal("ad_started", method)
		return
	requests.erase(id)
	var result = {"ok": phase == "done", "phase": phase, "value": value,
		"shown": job.shown, "rewarded": method == "rewardedBreak" and phase == "done" and value == true}
	_note(method, phase)
	if id == active_ad:
		_restore_after_ad()
		active_ad = 0
		_update_state()
		emit_signal("ad_finished", method, result)
		if method == "rewardedBreak":
			emit_signal("rewarded_result", result.rewarded)
	elif method == "shareableURL" and phase == "done" and value is String:
		emit_signal("shareable_url_received", value)
	if phase == "error":
		emit_signal("sdk_error", method, str(value))
	job.request.finish(result)

func _suspend_for_ad() -> void:
	var tree = get_tree()
	var root = tree.root
	pause_snapshot = {}
	if _option("pause_tree", true):
		pause_snapshot.paused = tree.paused
		tree.paused = true
	if _option("block_input", true):
		pause_snapshot.gui = root.gui_disable_input
		root.gui_disable_input = true
		if bridge != null:
			bridge.blockInput(true)
	if _option("mute_audio", true):
		var master = AudioServer.get_bus_index("Master")
		if master >= 0:
			audio_snapshot["Master"] = AudioServer.is_bus_mute(master)
			AudioServer.set_bus_mute(master, true)

func _restore_after_ad() -> void:
	if pause_snapshot.empty() and audio_snapshot.empty():
		return
	for name in audio_snapshot:
		var index = AudioServer.get_bus_index(name)
		if index >= 0:
			AudioServer.set_bus_mute(index, audio_snapshot[name])
	audio_snapshot.clear()
	var viewport = get_tree().root
	if pause_snapshot.has("gui"):
		viewport.gui_disable_input = pause_snapshot.gui
		if bridge != null:
			bridge.blockInput(false)
	if pause_snapshot.has("paused"):
		get_tree().paused = pause_snapshot.paused
	pause_snapshot.clear()

func _input(_event: InputEvent) -> void:
	if is_ad_running() and _option("block_input", true):
		get_tree().set_input_as_handled()

func _note(event: String, detail: String) -> void:
	if debug_log:
		log_entries.append({"ms": OS.get_ticks_msec(), "event": event, "detail": detail, "environment": environment})
		if log_entries.size() > 256:
			log_entries.pop_front()

func export_event_log(path: String = "user://poki-events.json") -> int:
	if not debug_log:
		return ERR_UNAVAILABLE
	var output = File.new()
	var error = output.open(path, File.WRITE)
	if error == OK:
		output.store_string(JSON.print(log_entries, "\t"))
		output.close()
	return error
