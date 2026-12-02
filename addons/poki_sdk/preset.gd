tool
extends Reference

const NAME = "Poki"
const SHELL = "res://addons/poki_sdk/poki.html"

static func create_preset() -> String:
	var config = ConfigFile.new()
	var path = "res://export_presets.cfg"
	var status = config.load(path)
	if status != OK and status != ERR_FILE_NOT_FOUND:
		return "Cannot read export_presets.cfg."
	var index = 0
	while config.has_section("preset." + str(index)):
		if config.get_value("preset." + str(index), "name", "") == NAME:
			return "Poki already exists. Review the existing preset in Project > Export."
		index += 1
	var section = "preset." + str(index)
	var values = {"name": NAME, "platform": "HTML5", "runnable": index == 0,
		"custom_features": "poki", "export_filter": "all_resources",
		"include_filter": "", "exclude_filter": "demo/*,tests/*,docs/*",
		"export_path": "", "script_export_mode": 1, "script_encryption_key": ""}
	for key in values:
		config.set_value(section, key, values[key])
	var options = {"variant/export_type": 0, "vram_texture_compression/for_desktop": true,
		"vram_texture_compression/for_mobile": false, "html/custom_html_shell": SHELL,
		"html/head_include": "", "html/canvas_resize_policy": 2, "html/focus_canvas_on_start": true,
		"html/experimental_virtual_keyboard": true}
	for key in options:
		config.set_value(section + ".options", key, options[key])
	if config.save(path) != OK:
		return "Cannot write export_presets.cfg."
	return "Poki preset added. Reload the project before opening Project > Export."
