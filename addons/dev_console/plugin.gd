@tool
extends EditorPlugin
## Dev-console addon entry for the editor plugin list.
## The console itself is a runtime module: games instance it dynamically in
## debug builds through Console.register_console, so this plugin stays
## disabled in project.godot and this stub only satisfies the addon shape.


## Registers nothing; the runtime module needs no editor presence.
func _enter_tree() -> void:
	pass


## Unregisters nothing; kept symmetric with _enter_tree.
func _exit_tree() -> void:
	pass
