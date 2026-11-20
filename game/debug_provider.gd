class_name DebugProvider
extends RefCounted
## Produces the flat key=value lines used by /debug.
## Register game state with [method register_section].


## Engine release the dump runs on.
const KEY_ENGINE := "engine"
## Host platform name the dump runs on.
const KEY_OS := "os"
## Global time scale; catches tests that slow time and poison later ones.
const KEY_TIME_SCALE := "time_scale"
## Physics tick rate, captured per run so tests restore it.
const KEY_PHYSICS_TICKS := "physics_ticks"
## Host locale behind formatting and sorting behavior.
const KEY_LOCALE := "locale"
## Unicode whitespace characters that would split a flat dump token.
const WHITESPACE_CHARS: Array[String] = [
	" ", "\t", "\n", "\r", "\v", "\f",
	"\u0085", "\u00a0", "\u1680",
	"\u2000", "\u2001", "\u2002", "\u2003", "\u2004", "\u2005",
	"\u2006", "\u2007", "\u2008", "\u2009", "\u200a",
	"\u2028", "\u2029", "\u202f", "\u205f", "\u3000",
]


## Registered sections, oldest first; each sampler runs at dump time.
static var _sections: Dictionary[String, Callable] = {}


## Drops every registered section for tests.
static func reset_test_state() -> void:
	_sections.clear()


## Registers a named sampler, replacing any existing one.
static func register_section(section_name: String, sampler: Callable) -> void:
	_sections[section_name] = sampler


## Collects the engine line and each registered section. Invalidated
## samplers return an error line.
static func collect_lines() -> Array[String]:
	var dump_lines: Array[String] = [_engine_line()]
	for section_name: String in _sections.keys():
		var section_sampler: Callable = _sections.get(section_name, Callable())
		dump_lines.append(_section_line(section_name, section_sampler))
	return dump_lines


## Renders the engine line from live engine state.
static func _engine_line() -> String:
	var version_info := Engine.get_version_info()
	var version_string := "%d.%d.%d-%s" % [
		int(version_info.get("major", 0)),
		int(version_info.get("minor", 0)),
		int(version_info.get("patch", 0)),
		str(version_info.get("status", "unknown")),
	]
	return "engine %s=%s %s=%s %s=%s %s=%s %s=%s" % [
		KEY_ENGINE,
		_flat_value(version_string),
		KEY_OS,
		_flat_value(OS.get_name()),
		KEY_TIME_SCALE,
		_flat_value(Engine.time_scale),
		KEY_PHYSICS_TICKS,
		int(Engine.physics_ticks_per_second),
		KEY_LOCALE,
		_flat_value(TranslationServer.get_locale()),
	]


## Renders one section; an invalid sampler or a non-Dictionary result
## reports err instead. Samplers must be total: a sampler that errors
## yields its type default and the dump keeps its line. The registry
## holds Callables only, so an empty Callable is the one bad shape.
static func _section_line(section_name: String, sampler: Callable) -> String:
	if not sampler.is_valid():
		return "%s err=%s" % [_flat_value(section_name), "sampler_invalid"]
	var sampled: Variant = sampler.call()
	if not (sampled is Dictionary):
		return "%s err=%s" % [_flat_value(section_name), "sampler_failed"]
	var sampled_values := sampled as Dictionary
	var section_tokens: Array[String] = [_flat_value(section_name)]
	for sampled_key: Variant in sampled_values:
		section_tokens.append(
			"%s=%s" % [_flat_value(sampled_key), _flat_value(sampled_values[sampled_key])]
		)
	return " ".join(section_tokens)


## Flattens one value into a single safe token: whitespace and equals
## signs become underscores so key=value pairs never split.
static func _flat_value(raw_value: Variant) -> String:
	var flat_text := str(raw_value).replace("=", "_")
	for whitespace_character: String in WHITESPACE_CHARS:
		flat_text = flat_text.replace(whitespace_character, "_")
	return flat_text
