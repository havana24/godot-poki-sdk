extends SceneTree

const SDK = preload("res://addons/poki_sdk/poki_sdk.gd")
const PRESET = preload("res://addons/poki_sdk/preset.gd")
var failures = 0
var rewards = 0

func _init() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	print(("PASS " if value else "FAIL ") + message)
	failures += 0 if value else 1

func reward_granted(granted: bool) -> void:
	if granted:
		rewards += 1

func run() -> void:
	var viewport = root
	var native = viewport.get_node("PokiSDK")
	yield(self, "idle_frame")
	check(not native.is_ready() and native.environment == "native", "native fallback")
	var unavailable = native.rewarded_break()
	var result = yield(unavailable, "completed")
	check(not result.rewarded and result.phase == "unavailable", "native ad cannot reward")

	ProjectSettings.set_setting("poki_sdk/mock", "duplicate")
	ProjectSettings.set_setting("poki_sdk/logging", true)
	var sdk = SDK.new()
	root.add_child(sdk)
	yield(sdk, "sdk_ready")
	check(sdk.is_ready() and sdk.environment == "mock", "explicit debug mock initializes")
	sdk.loading_finished()
	sdk.loading_finished()
	sdk.start_gameplay()
	sdk.start_gameplay()
	check(sdk.commercial_break() == null, "ad request rejected during active gameplay")
	sdk.stop_gameplay()
	sdk.stop_gameplay()
	sdk.connect("rewarded_result", self, "reward_granted")
	paused = true
	viewport.gui_disable_input = true
	var master = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, true)
	var request = sdk.rewarded_break()
	check(sdk.is_ad_running() and sdk.commercial_break() == null, "concurrent requests are blocked")
	check(paused and viewport.gui_disable_input and AudioServer.is_bus_mute(master), "ad safeguards active")
	check(sdk.measure("level", "demo", "start") == null, "SDK events blocked during the ad")
	result = yield(request, "completed")
	yield(self, "idle_frame")
	check(result.shown and result.rewarded and rewards == 1, "positive reward and duplicate callback")
	check(paused and viewport.gui_disable_input and AudioServer.is_bus_mute(master), "prior pause, input and mute restored")
	paused = false
	viewport.gui_disable_input = false
	AudioServer.set_bus_mute(master, false)

	sdk.mock = "declined"
	result = yield(sdk.rewarded_break(), "completed")
	check(not result.rewarded and rewards == 1, "declined reward remains false")
	sdk.mock = "empty"
	result = yield(sdk.commercial_break(), "completed")
	check(result.ok and not result.shown and not paused, "commercial opportunity with no ad proceeds")
	sdk.mock = "error"
	result = yield(sdk.commercial_break(), "completed")
	check(not result.ok and result.phase == "error" and not paused, "promise rejection restores state")
	var link = yield(sdk.shareable_url({"demo": 1}), "completed")
	check(link.ok and link.value.begins_with("https://"), "shareable URL result")
	check(sdk.measure("level", "bad/value", "start") == null, "reserved event separators rejected")
	check(sdk.export_event_log() == OK, "diagnostic log exported")
	for name in ["gameLoadingFinished", "gameplayStart", "gameplayStop"]:
		var calls = 0
		for entry in sdk.log_entries:
			if entry.event == name and entry.detail == "request":
				calls += 1
		check(calls == 1, "lifecycle call emitted once: " + name)
	print("FAILURES ", failures)
	quit(failures)
