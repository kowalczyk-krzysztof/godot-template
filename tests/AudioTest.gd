class_name AudioTest
extends GameSuite
## Audio suite: proves the manager loops music and plays clicks,
## including button presses.


func test_music_loops_on_the_music_bus() -> void:
	# Starting music plays the loop once on the right bus.
	var host_node := Node.new()
	spawn_node(host_node)
	await get_tree().process_frame
	AudioManager.start_music(host_node)
	var music_player := AudioManager.music_player()
	assert_object(music_player).is_not_null()
	assert_bool(music_player.playing).is_true()
	assert_str(music_player.bus).is_equal(AudioManager.MUSIC_BUS)
	var music_stream := music_player.stream as AudioStreamWAV
	assert_object(music_stream).is_not_null()
	assert_that(music_stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	assert_bool(music_stream.loop_end > 0).is_true()
	AudioManager.stop_music()
	assert_object(AudioManager.music_player()).is_null()


func test_click_plays_once_on_the_sound_bus() -> void:
	# One press spawns one click player on the right bus.
	var host_node := Node.new()
	spawn_node(host_node)
	await get_tree().process_frame
	AudioManager.play_click(host_node)
	assert_that(host_node.get_child_count()).is_equal(1)
	var click_player := host_node.get_child(0) as AudioStreamPlayer
	assert_object(click_player).is_not_null()
	assert_str(click_player.bus).is_equal(AudioManager.SFX_BUS)
	assert_that(click_player.stream).is_equal(AudioManager.CLICK_STREAM)


func test_click_spam_stays_capped() -> void:
	# Past the cap, extra clicks drop instead of growing the tree.
	var host_node := Node.new()
	spawn_node(host_node)
	await get_tree().process_frame
	for click_index in AudioManager.MAX_CONCURRENT_CLICKS + 4:
		AudioManager.play_click(host_node)
	assert_that(host_node.get_child_count()).is_equal(AudioManager.MAX_CONCURRENT_CLICKS)


func test_button_uses_shared_theme_overrides() -> void:
	var button := ButtonBase.new()
	spawn_node(button)
	await get_tree().process_frame
	assert_bool(button.has_theme_stylebox_override("normal")).is_true()
	assert_bool(button.has_theme_stylebox_override("disabled")).is_true()
	assert_bool(button.has_theme_color_override("font_color")).is_true()
	assert_bool(button.has_theme_color_override("font_disabled_color")).is_true()


func test_button_press_plays_click_on_the_sound_bus() -> void:
	# Pressing a button spawns one click player on the right bus.
	var click_button := ButtonBase.new()
	spawn_node(click_button)
	await get_tree().process_frame
	click_button.button_down.emit()
	assert_that(click_button.get_child_count()).is_equal(1)
	var click_player := click_button.get_child(0) as AudioStreamPlayer
	assert_object(click_player).is_not_null()
	assert_str(click_player.bus).is_equal(AudioManager.SFX_BUS)
