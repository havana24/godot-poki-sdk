extends CenterContainer

var mode = "Menu"
var count = 0
var played = false
var bonus = 0
var feedback = ""

func _ready() -> void:
	var sample = AudioStreamSample.new()
	sample.mix_rate = 22050
	var bytes = PoolByteArray()
	for i in range(1600):
		bytes.append(int(75 * sin(i * 0.13) * (1.0 - i / 1600.0)) & 255)
	sample.data = bytes
	$Tone.stream = sample
	PokiSDK.connect("sdk_error", self, "sdk_error")
	PokiSDK.connect("ad_finished", self, "ad_finished")
	refresh()
	PokiSDK.loading_finished()

func play() -> void:
	if PokiSDK.is_ad_running():
		return
	if played:
		PokiSDK.commercial_then(self, "continue_play")
	else:
		continue_play()

func continue_play() -> void:
	if mode != "Paused":
		count = bonus
		bonus = 0
		$Clock.start()
	else:
		$Clock.paused = false
	played = true
	mode = "Playing"
	PokiSDK.start_gameplay()
	refresh()

func pulse() -> void:
	if mode != "Playing" or PokiSDK.is_ad_running():
		return
	count += 1
	$Tone.play()
	if count >= 12:
		end_round("Victory")
	else:
		refresh()

func pause() -> void:
	if mode == "Playing" and not PokiSDK.is_ad_running():
		PokiSDK.stop_gameplay()
		$Clock.paused = true
		mode = "Paused"
		refresh()

func lose() -> void:
	end_round("Game Over")

func end_round(next: String) -> void:
	$Clock.stop()
	PokiSDK.stop_gameplay()
	mode = next
	refresh()

func reward() -> void:
	if mode == "Playing" or mode == "Paused" or PokiSDK.is_ad_running():
		return
	var request = PokiSDK.rewarded_break()
	if request == null:
		return
	var result = yield(request, "completed")
	if result.rewarded:
		bonus = 1
		feedback = "Bonus ready."
		refresh()

func menu() -> void:
	if PokiSDK.is_ad_running():
		return
	end_round("Menu")
	$Clock.paused = false

func sdk_error(_operation: String, _reason: String) -> void:
	# Continue normally without custom ad-block or advertisement messages.
	refresh()

func ad_finished(_kind: String, _result: Dictionary) -> void:
	if PokiSDK.debug_log:
		PokiSDK.export_event_log()

func refresh() -> void:
	$Card/Status.text = "%s · %d / 12 pulses\n%s" % [mode, count, feedback]
	$Card/Play.visible = mode != "Playing"
	$Card/Play.text = "Resume" if mode == "Paused" else ("Play again" if played else "Play")
	$Card/Tap.visible = mode == "Playing"
	$Card/Pause.visible = mode == "Playing"
	$Card/Reward.visible = mode in ["Menu", "Game Over", "Victory"]
	$Card/Menu.visible = mode != "Menu"
