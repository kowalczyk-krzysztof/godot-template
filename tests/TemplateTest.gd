class_name TemplateTest
extends GameSuite
## Template suite: proves main-scene audio and debug-console startup.


func test_main_boots() -> void:
	# The shared spawn helper boots the main scene. Release builds skip
	# the debug panel, so panel presence tracks the build type.
	var main_node: Node = spawn_main()
	assert_object(main_node).is_not_null()
	await get_tree().process_frame
	# Wiring check only: the scene root keeps its editor name, so this
	# proves the boot helper loads the right scene, not the name itself.
	assert_str(str(main_node.name)).is_equal("Main")
	var music_player := AudioManager.music_player()
	assert_object(music_player).is_not_null()
	assert_bool(music_player.playing).is_true()
	var music_stream := music_player.stream as AudioStreamWAV
	assert_object(music_stream).is_not_null()
	assert_that(music_stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	var debug_console := main_node.get_node_or_null(MainScene.CONSOLE_NODE_NAME)
	assert_bool(OS.is_debug_build()).is_equal(debug_console != null)
