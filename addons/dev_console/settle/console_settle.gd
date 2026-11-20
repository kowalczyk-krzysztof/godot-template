class_name ConsoleSettle
extends RefCounted
## Runs one finish call after N process frames, then disconnects. Owners
## re-arm on every trigger; the helper holds no scene state, so freeing
## the owner drops the pending connection silently instead of erroring
## an await resume.

## Owner scene tree counting the frames; null once the settle fires.
var _bound_tree: SceneTree = null
## Frames left in the pending settle; 0 when none. Each arm restarts it.
var _pending_frames := 0
## Finish call running when the window elapses; empty until the first arm.
var _finish_call: Callable = Callable()


## Arms a settle running finish_call after frame_count process frames.
## Re-arming restarts the countdown on the one shared connection.
func arm(bound_tree: SceneTree, frame_count: int, finish_call: Callable) -> void:
	if bound_tree == null:
		return
	_bound_tree = bound_tree
	_pending_frames = frame_count
	_finish_call = finish_call
	if not bound_tree.process_frame.is_connected(_settle_frame):
		bound_tree.process_frame.connect(_settle_frame)


## Runs one frame of the settle, then disconnects and finishes when the
## window elapses.
func _settle_frame() -> void:
	_pending_frames -= 1
	if _pending_frames > 0:
		return
	if _bound_tree != null and _bound_tree.process_frame.is_connected(_settle_frame):
		_bound_tree.process_frame.disconnect(_settle_frame)
	_bound_tree = null
	if _finish_call.is_valid():
		_finish_call.call()
