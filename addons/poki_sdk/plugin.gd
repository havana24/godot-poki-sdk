tool
extends EditorPlugin

const AUTOLOAD = "*res://addons/poki_sdk/poki_sdk.gd"
const MANAGED = "poki_sdk/managed_autoload"
const PRESET = preload("preset.gd")
var dock: VBoxContainer
var diagnostics: Label
var debugger: RichTextLabel

func _enable_plugin() -> void:
	if not ProjectSettings.has_setting("autoload/PokiSDK"):
		add_autoload_singleton("PokiSDK", AUTOLOAD.substr(1))
		ProjectSettings.set_setting(MANAGED, true)
		ProjectSettings.save()

func _disable_plugin() -> void:
	if ProjectSettings.has_setting(MANAGED) and ProjectSettings.has_setting("autoload/PokiSDK") and ProjectSettings.get_setting("autoload/PokiSDK") == AUTOLOAD:
		remove_autoload_singleton("PokiSDK")
		ProjectSettings.set_setting(MANAGED, null)
		ProjectSettings.save()

func _enter_tree() -> void:
	dock = VBoxContainer.new()
	dock.name = "Poki SDK"
	diagnostics = Label.new()
	diagnostics.autowrap = true
	diagnostics.rect_min_size.x = 210
	dock.add_child(diagnostics)
	_add_button("Validate installation", "_validate")
	_add_button("Add Poki HTML5 preset", "_create_preset")
	_add_button("Read local debug event log", "_read_log")
	debugger = RichTextLabel.new()
	debugger.rect_min_size.y = 220
	debugger.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(debugger)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	_validate()

func _exit_tree() -> void:
	remove_control_from_docks(dock)
	dock.queue_free()

func _add_button(caption: String, method: String) -> void:
	var button = Button.new()
	button.text = caption
	button.connect("pressed", self, method)
	dock.add_child(button)

func _create_preset() -> void:
	diagnostics.text = PRESET.create_preset()

func _validate() -> void:
	var version = Engine.get_version_info()
	var autoload = ProjectSettings.get_setting("autoload/PokiSDK") if ProjectSettings.has_setting("autoload/PokiSDK") else ""
	var config = ConfigFile.new()
	var preset_valid = false
	if config.load("res://export_presets.cfg") == OK:
		for section in config.get_sections():
			if config.get_value(section, "name", "") == PRESET.NAME:
				preset_valid = config.get_value(section + ".options", "html/custom_html_shell", "") == PRESET.SHELL
	diagnostics.text = "Godot %s (verified on 3.6.3)\nAutoload: %s\nPoki shell in preset: %s" % [
		version.string, "installed" if autoload == AUTOLOAD else "missing or custom", "yes" if preset_valid else "no"]

func _read_log() -> void:
	var file = File.new()
	if file.open("user://poki-events.json", File.READ) != OK:
		debugger.text = "No local log. Enable poki_sdk/logging in a debug run and export it first."
		return
	debugger.text = file.get_as_text()
	file.close()
