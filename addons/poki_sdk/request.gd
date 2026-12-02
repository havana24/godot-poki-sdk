extends Reference

signal completed(result)
var done = false
var result = {}

func finish(value: Dictionary) -> void:
	if done:
		return
	done = true
	result = value
	emit_signal("completed", result)
