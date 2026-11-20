class_name AudioManager
extends RefCounted
## Creates the Music and Sound buses as needed and manages playback.


## Music bus name, routed to Master.
const MUSIC_BUS := "Music"
## Sound-effects bus name. The settings save key is "sfx".
const SFX_BUS := "Sound"
## Starting volume for both buses: half.
const DEFAULT_LEVEL := 0.5
## Silent floor for bus volumes.
const LEVEL_MIN := 0.0
## Full ceiling for bus volumes.
const LEVEL_MAX := 1.0
## Background music loop.
const MUSIC_STREAM: AudioStreamWAV = preload("res://audio/background.wav")
## Button click sound.
const CLICK_STREAM: AudioStreamWAV = preload("res://audio/click.wav")
## Looping music player node name.
const MUSIC_PLAYER_NAME := "MusicPlayer"
## Maximum simultaneous clicks; excess clicks are dropped.
const MAX_CONCURRENT_CLICKS := 8

## Current music player; null when none plays.
static var _music_player: AudioStreamPlayer = null
## Live click one-shots, pruned on each click; freed entries drop out.
static var _click_players: Array[AudioStreamPlayer] = []


## Restores default volumes and stops the music for tests.
static func reset_test_state() -> void:
	reset_levels()
	stop_music()
	_clear_clicks()


## Every bus this manager owns, in creation order.
static func bus_names() -> Array[String]:
	return [MUSIC_BUS, SFX_BUS]


## Makes any missing buses; existing ones stay untouched, including
## their routing, so a game-defined bus keeps its own send.
static func ensure_buses() -> void:
	for bus_name in bus_names():
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var bus_index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, bus_name)
		AudioServer.set_bus_send(bus_index, &"Master")
		# Fresh buses default to full volume; start them at half instead.
		AudioServer.set_bus_volume_linear(bus_index, DEFAULT_LEVEL)


## Sets one bus volume, clamped between silent and full. Unknown buses
## and non-finite levels do nothing, but unknown buses warn on debug
## builds so a typo never hides.
static func set_level(bus_name: String, bus_level: float) -> void:
	ensure_buses()
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		_warn_unknown_bus(bus_name)
		return
	if not is_finite(bus_level):
		return
	AudioServer.set_bus_volume_linear(bus_index, clampf(bus_level, LEVEL_MIN, LEVEL_MAX))


## Reads one bus volume. Unknown buses read the default instead of failing,
## but warn on debug builds so a typo never hides.
static func level(bus_name: String) -> float:
	ensure_buses()
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		_warn_unknown_bus(bus_name)
		return DEFAULT_LEVEL
	return AudioServer.get_bus_volume_linear(bus_index)


## Warns about one unknown bus on debug builds; release builds stay silent.
static func _warn_unknown_bus(bus_name: String) -> void:
	if OS.is_debug_build():
		push_warning("AudioManager: unknown bus '%s'" % bus_name)


## Resets both buses to DEFAULT_LEVEL.
static func reset_levels() -> void:
	set_level(MUSIC_BUS, DEFAULT_LEVEL)
	set_level(SFX_BUS, DEFAULT_LEVEL)


## True when the host can carry a player: present, alive, and in the tree.
static func _host_ready(host: Node) -> bool:
	return host != null and is_instance_valid(host) and host.is_inside_tree()


## Starts music under the host. Reuses an active player or rebuilds it if
## its node left the tree.
static func start_music(host: Node) -> void:
	if not _host_ready(host):
		return
	if is_instance_valid(_music_player) and not _music_player.is_inside_tree():
		stop_music()
	if is_instance_valid(_music_player):
		if not _music_player.playing:
			_music_player.play()
		return
	var music_stream := MUSIC_STREAM.duplicate() as AudioStreamWAV
	if music_stream == null:
		return
	if music_stream.get_length() <= 0.0:
		music_stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	else:
		music_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		music_stream.loop_begin = 0
		music_stream.loop_end = _total_frames(music_stream)
	ensure_buses()
	var loop_player := AudioStreamPlayer.new()
	# Music plays through pause like UI clicks do.
	loop_player.process_mode = Node.PROCESS_MODE_ALWAYS
	loop_player.name = MUSIC_PLAYER_NAME
	loop_player.stream = music_stream
	loop_player.bus = MUSIC_BUS
	host.add_child(loop_player)
	loop_player.play()
	_music_player = loop_player


## Stops the background loop and frees its player. Safe to call stopped.
static func stop_music() -> void:
	if not is_instance_valid(_music_player):
		_music_player = null
		return
	_music_player.stop()
	var music_parent := _music_player.get_parent()
	if music_parent != null:
		music_parent.remove_child(_music_player)
	_music_player.free()
	_music_player = null


## Current music player, or null when stopped or freed.
static func music_player() -> AudioStreamPlayer:
	if not is_instance_valid(_music_player):
		return null
	return _music_player


## Plays an overlapping click under the host, up to MAX_CONCURRENT_CLICKS.
static func play_click(host: Node) -> void:
	if not _host_ready(host):
		return
	ensure_buses()
	_prune_clicks()
	if _click_players.size() >= MAX_CONCURRENT_CLICKS:
		return
	var click_player := AudioStreamPlayer.new()
	click_player.stream = CLICK_STREAM
	click_player.bus = SFX_BUS
	host.add_child(click_player)
	_click_players.append(click_player)
	# Each click gets its own player, freed when it finishes or its host is freed.
	click_player.finished.connect(click_player.queue_free)
	click_player.play()


## Drops freed one-shots from the click list, so the cap counts live players only.
static func _prune_clicks() -> void:
	var live_clicks: Array[AudioStreamPlayer] = []
	for click_player in _click_players:
		if is_instance_valid(click_player):
			live_clicks.append(click_player)
	_click_players = live_clicks


## Frees every tracked click one-shot for tests.
static func _clear_clicks() -> void:
	for click_player in _click_players:
		if is_instance_valid(click_player):
			click_player.queue_free()
	_click_players.clear()


## Sample count of one stream, for the loop end point. Computed from
## length so every WAV loops the whole file. Callers skip loop points
## on empty streams instead of clamping to frame one. Tests reach this
## indirectly through the music start.
static func _total_frames(wav_stream: AudioStreamWAV) -> int:
	return maxi(roundi(wav_stream.get_length() * float(wav_stream.mix_rate)), 1)
