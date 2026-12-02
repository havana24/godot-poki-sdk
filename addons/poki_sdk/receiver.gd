extends Reference

var callback
var owner: WeakRef
var request_id: int

func _init(sdk: Node, id: int) -> void:
	owner = weakref(sdk)
	request_id = id
	callback = JavaScript.create_callback(self, "accept")

func accept(args: Array) -> void:
	var sdk = owner.get_ref()
	if is_instance_valid(sdk):
		sdk.bridge_result(request_id, args)
