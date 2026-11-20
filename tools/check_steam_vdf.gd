extends SceneTree
## Read-only SteamPipe VDF checker. Run with Godot 4.7 and the arguments after
## `--`; it never contacts Steam or changes build files.


class Checker:
	extends RefCounted

	const PATH_KEYS: Array[String] = [
		"contentroot",
		"buildoutput",
		"local",
		"localpath",
		"depotpath",
		"fileexclusion",
		"installscript",
	]

	var issues: Array[Dictionary] = []
	var files_checked := 0
	var depots: Array[Dictionary] = []
	var preview := false
	var output := ""
	var app_block: Array[Dictionary] = []
	var app_file_directory := ""
	## Optional test seam. Returns a content file's byte count, or -1 when unreadable.
	var content_size_reader: Callable = Callable()
	var _relative_app_path := false
	var _tokens: Array[Dictionary] = []
	var _token_index := 0
	var _parse_error := ""
	var _usage_problem := ""

	func _add_issue(level: String, where: String, message: String, fix: String) -> void:
		issues.append({"level": level, "where": where, "message": message, "fix": fix})

	func _error(where: String, message: String, fix: String) -> void:
		_add_issue("ERROR", where, message, fix)

	func _warn(where: String, message: String, fix: String) -> void:
		_add_issue("WARNING", where, message, fix)

	func _at(path: String, line: int) -> String:
		return _display_path(path) + (":" + str(line) if line > 0 else "")

	func _display_path(path: String) -> String:
		if not _relative_app_path:
			return path
		var root := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
		var normalized := path.simplify_path()
		if normalized == root:
			return "."
		if normalized.begins_with(root + "/"):
			return normalized.trim_prefix(root + "/")
		return path

	func _resolve_path(path: String) -> String:
		if path.is_absolute_path():
			return path.simplify_path()
		return ProjectSettings.globalize_path("res://").path_join(path).simplify_path()

	func _token(kind: String, text: String, line: int) -> Dictionary[String, Variant]:
		return {"kind": kind, "text": text, "line": line}

	func _entry(key: String, line: int, value: Variant) -> Dictionary[String, Variant]:
		return {"key": key, "line": line, "value": value}

	func _tokenize(text: String) -> void:
		_tokens.clear()
		_parse_error = ""
		var line := 1
		var index := 0
		while index < text.length():
			var character := text.substr(index, 1)
			if character == "\n":
				line += 1
				index += 1
			elif character in [" ", "\t", "\f", "\v"]:
				index += 1
			elif text.substr(index, 2) == "//":
				var newline := text.find("\n", index)
				index = text.length() if newline < 0 else newline
			elif character in ["{", "}"]:
				_tokens.append(_token(character, character, line))
				index += 1
			elif character == '"':
				var token_line := line
				var value_start := index + 1
				index += 1
				while index < text.length():
					character = text.substr(index, 1)
					if character == "\\" and index + 1 < text.length():
						if text.substr(index + 1, 1) == "\n":
							line += 1
						index += 2
					elif character == '"':
						break
					else:
						if character == "\n":
							line += 1
						index += 1
				if index >= text.length():
					_parse_error = "line %d: quoted string is never closed" % token_line
					return
				_tokens.append(_token("str", text.substr(value_start, index - value_start), line))
				index += 1
			elif character == "[":
				var condition_end := text.find("]", index)
				var newline := text.find("\n", index)
				if condition_end < 0 or (newline >= 0 and newline < condition_end):
					_parse_error = "line %d: unclosed [condition]" % line
					return
				index = condition_end + 1
			else:
				var start := index
				while index < text.length():
					character = text.substr(index, 1)
					if character in [" ", "\t", "\f", "\v", "\n", '"', "{", "}"]:
						break
					if text.substr(index, 2) == "//":
						break
					index += 1
				var word := text.substr(start, index - start)
				if word.to_lower() in ["#include", "#base"]:
					_parse_error = (
						"line %d: %s includes are not followed; inline the keys instead"
						% [line, word]
					)
					return
				if not word.is_empty():
					_tokens.append(_token("str", word, line))

	# Malformed token streams stop at their first precise parse failure.
	# gdlint:disable=max-returns
	func _parse_block(opened_line: int) -> Array[Dictionary]:
		var entries: Array[Dictionary] = []
		while _token_index < _tokens.size():
			var token: Dictionary[String, Variant] = _tokens[_token_index]
			_token_index += 1
			var kind := str(token["kind"])
			var token_line := int(token["line"])
			if kind == "}":
				if opened_line == 0:
					_parse_error = "line %d: unexpected '}' with no open block" % token_line
					return entries
				return entries
			if kind != "str":
				_parse_error = "line %d: '{' without a key before it" % token_line
				return entries
			if _token_index >= _tokens.size():
				_parse_error = 'line %d: key "%s" has no value' % [token_line, token["text"]]
				return entries
			var value_token: Dictionary[String, Variant] = _tokens[_token_index]
			_token_index += 1
			var value_kind := str(value_token["kind"])
			if value_kind == "{":
				entries.append(
					_entry(str(token["text"]), token_line, _parse_block(int(value_token["line"])))
				)
				if not _parse_error.is_empty():
					return entries
			elif value_kind == "str":
				entries.append(_entry(str(token["text"]), token_line, str(value_token["text"])))
			else:
				_parse_error = (
					'line %d: key "%s" has no value' % [int(value_token["line"]), token["text"]]
				)
				return entries
		if opened_line > 0 and _parse_error.is_empty():
			var last_line := opened_line
			if not _tokens.is_empty():
				last_line = int(_tokens.back()["line"])
			_parse_error = "line %d: block is never closed (missing '}')" % last_line
		return entries

	func _parse_vdf(text: String) -> Array[Dictionary]:
		_tokenize(text)
		if not _parse_error.is_empty():
			return []
		_token_index = 0
		var entries := _parse_block(0)
		return entries

	func _matching_entries(block: Array[Dictionary], name: String) -> Array[Dictionary]:
		var found: Array[Dictionary] = []
		for entry: Dictionary in block:
			if str(entry["key"]).to_lower() == name.to_lower():
				found.append(entry)
		return found

	func _first_entry(block: Array[Dictionary], name: String) -> Variant:
		var found: Array[Dictionary] = _matching_entries(block, name)
		return found[0] if not found.is_empty() else {}

	func _first_text(block: Array[Dictionary], name: String) -> String:
		var entry: Variant = _first_entry(block, name)
		if entry.is_empty() or entry["value"] is Array:
			return ""
		return str(entry["value"]).strip_edges()

	func _is_positive_ascii_decimal(value: String) -> bool:
		if value.is_empty():
			return false
		var has_nonzero := false
		for character: String in value:
			var codepoint := character.unicode_at(0)
			if codepoint < 48 or codepoint > 57:
				return false
			if codepoint != 48:
				has_nonzero = true
		return has_nonzero

	func _read_vdf(path: String) -> Array[Dictionary]:
		files_checked += 1
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			_usage_problem = (
				"%s: cannot read file (%s)"
				% [_display_path(path), error_string(FileAccess.get_open_error())]
			)
			return []
		var bytes := file.get_buffer(file.get_length())
		file.close()
		if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf:
			bytes = bytes.slice(3)
		var text := bytes.get_string_from_utf8()
		if text.to_utf8_buffer() != bytes:
			var latin1_bytes := PackedByteArray()
			for value: int in bytes:
				if value < 128:
					latin1_bytes.append(value)
				else:
					latin1_bytes.append(0xc0 | (value >> 6))
					latin1_bytes.append(0x80 | (value & 0x3f))
			text = latin1_bytes.get_string_from_utf8()
		text = text.replace("\r\n", "\n").replace("\r", "\n")
		var parsed := _parse_vdf(text)
		if not _parse_error.is_empty():
			_error(
				_at(path, _parse_error_line()),
				"VDF does not parse: " + _parse_error,
				"Fix the syntax at that line: every key needs a quoted value or a { } block."
			)
			return []
		return parsed

	func _parse_error_line() -> int:
		var prefix := _parse_error.get_slice(":", 0)
		return int(prefix.trim_prefix("line ")) if prefix.begins_with("line ") else 0

	func run(app_file_path: String) -> void:
		issues.clear()
		files_checked = 0
		depots.clear()
		preview = false
		output = ""
		app_block.clear()
		app_file_directory = ""
		_relative_app_path = not app_file_path.is_absolute_path()
		_usage_problem = ""
		_parse_error = ""
		var resolved_app_file := _resolve_path(app_file_path)
		if not FileAccess.file_exists(resolved_app_file):
			_usage_problem = "%s: file not found" % app_file_path
			return
		var loaded := _read_vdf(resolved_app_file)
		if not _usage_problem.is_empty():
			return
		if not _parse_error.is_empty():
			output = render_text()
			return
		var roots: Array[Dictionary] = []
		for entry: Dictionary in loaded:
			if entry["value"] is Array:
				roots.append(entry)
		if roots.is_empty() or str(roots[0]["key"]).to_lower() != "appbuild":
			var found := (
				'top-level block is "%s"' % roots[0]["key"]
				if not roots.is_empty()
				else "no top-level block found"
			)
			_usage_problem = (
				"%s: not an AppBuild script (%s). Pass the app build script, not a depot script."
				% [app_file_path, found]
			)
			return
		app_block = roots[0]["value"]
		app_file_directory = resolved_app_file.get_base_dir()
		_check_app_fields(resolved_app_file, app_block)
		_check_depots(resolved_app_file, app_block)
		if _usage_problem.is_empty():
			output = render_text()

	func _check_app_fields(app_file: String, app: Array[Dictionary]) -> void:
		var appid := _first_text(app, "AppID")
		if appid.is_empty():
			var entry: Variant = _first_entry(app, "AppID")
			_error(
				_at(app_file, int(entry.get("line", 0))),
				"AppBuild has no AppID",
				'Add "AppID" with your numeric Steam App ID.'
			)
		elif not _is_positive_ascii_decimal(appid):
			var entry: Variant = _first_entry(app, "AppID")
			_error(
				_at(app_file, int(entry.get("line", 0))),
				'AppID "%s" is not a positive whole number' % appid,
				"Use the numeric App ID from Steamworks, with no spaces or letters."
			)
		var desc: Variant = _first_entry(app, "Desc")
		if (
			desc.is_empty()
			or not (desc["value"] is String and not str(desc["value"]).strip_edges().is_empty())
		):
			_warn(
				_at(app_file, int(desc.get("line", 0))),
				"Desc is empty, so this build is hard to tell apart on the Builds page",
				'Add "Desc" with the version or commit.'
			)
		var preview_text := _first_text(app, "Preview")
		preview = not preview_text.is_empty() and preview_text != "0"
		var setlive := _first_text(app, "SetLive")
		if not setlive.is_empty() and not preview:
			var entry: Variant = _first_entry(app, "SetLive")
			if setlive.to_lower() == "default":
				_warn(
					_at(app_file, int(entry["line"])),
					'SetLive is "default": scripts cannot set the customer branch live',
					"Set a beta branch here and promote to default by hand on the Builds page."
				)
			else:
				_warn(
					_at(app_file, int(entry["line"])),
					(
						'SetLive is "%s" and Preview is off: it goes live as soon as the upload finishes'
						% setlive
					),
					'Confirm "%s" is the branch you mean, or remove SetLive.' % setlive
				)
		_check_path_spelling(app, app_file)

	func _check_path_spelling(block: Array[Dictionary], path: String) -> void:
		for entry: Dictionary in block:
			var value: Variant = entry["value"]
			if value is Array:
				_check_path_spelling(value, path)
			elif (
				value is String
				and str(entry["key"]).strip_edges().to_lower() in PATH_KEYS
				and "\\" in str(value)
			):
				_warn(
					_at(path, int(entry["line"])),
					'%s "%s" uses backslashes' % [entry["key"], str(value).strip_edges()],
					(
						"Use forward slashes (e.g. content/windows/): they parse the same "
						+ "under every KeyValues parser and work on all OSes."
					)
				)

	func _check_depots(app_file: String, app: Array[Dictionary]) -> void:
		var depots_entry: Variant = _first_entry(app, "Depots")
		if (
			depots_entry.is_empty()
			or not depots_entry["value"] is Array
			or depots_entry["value"].is_empty()
		):
			_error(
				_at(app_file, int(depots_entry.get("line", 0))),
				"AppBuild has no depots, so nothing would be uploaded",
				'Add a "Depots" block mapping each Depot ID to a depot script.'
			)
			return
		var seen: Dictionary[String, int] = {}
		for entry: Dictionary in depots_entry["value"]:
			var depot_id := str(entry["key"]).strip_edges()
			if not _is_positive_ascii_decimal(depot_id):
				_error(
					_at(app_file, int(entry["line"])),
					'depot ID "%s" in Depots is not a positive number' % entry["key"],
					"Use the numeric Depot ID from the Steamworks Depots page."
				)
				continue
			if seen.has(depot_id):
				_error(
					_at(app_file, int(entry["line"])),
					"depot %s is listed twice" % depot_id,
					"Keep one entry per depot."
				)
				continue
			seen[depot_id] = int(entry["line"])
			var value: Variant = entry["value"]
			if value is Array:
				var root := _depot_content_root(value, app_file, app_file_directory)
				_check_depot_files(depot_id, value, app_file, root, "[inline depot %s]" % depot_id)
				continue
			var raw := str(value).strip_edges()
			if "\\" in raw:
				_warn(
					_at(app_file, int(entry["line"])),
					'depot %s script "%s" uses backslashes' % [depot_id, raw],
					"Use forward slashes in script paths."
				)
			var script := _join(app_file.get_base_dir(), raw) if not raw.is_empty() else ""
			if script.is_empty() or not FileAccess.file_exists(script):
				_error(
					_at(app_file, int(entry["line"])),
					'depot %s script "%s" was not found' % [depot_id, raw],
					"Depot script paths are relative to the app build script's folder."
				)
				continue
			var loaded := _read_vdf(script)
			if not _usage_problem.is_empty() or not _parse_error.is_empty():
				continue
			var blocks: Array[Dictionary] = []
			for node: Dictionary in loaded:
				if node["value"] is Array:
					blocks.append(node)
			if blocks.is_empty():
				_error(
					_at(script, 0),
					"depot %s script has no DepotBuild block" % depot_id,
					'Wrap the depot settings in "DepotBuild" { ... }.'
				)
				continue
			var depot: Variant = blocks[0]
			if str(depot["key"]).to_lower() not in ["depotbuild", "depotbuildconfig"]:
				_warn(
					_at(script, int(depot["line"])),
					'depot script top-level block is "%s", expected "DepotBuild"' % depot["key"],
					'Name the block "DepotBuild" (or "DepotBuildConfig").'
				)
			var inner_id := _first_text(depot["value"], "DepotID")
			if not inner_id.is_empty() and inner_id != depot_id:
				_warn(
					_at(script, 0),
					"DepotID %s does not match the Depots entry %s" % [inner_id, depot_id],
					"Make the Depots key and the DepotID the same number."
				)
			var root := _depot_content_root(depot["value"], script, script.get_base_dir())
			_check_depot_files(depot_id, depot["value"], script, root, script.get_file())

	func _depot_content_root(depot: Array[Dictionary], script: String, base: String) -> String:
		var own := _first_text(depot, "ContentRoot")
		if not own.is_empty():
			return _resolve_content_root(script, own, base)
		var app_root := _first_text(app_block, "ContentRoot")
		if not app_root.is_empty():
			return _resolve_content_root(script, app_root, app_file_directory)
		_warn(
			_at(script, 0),
			"no ContentRoot is set, so SteamPipe uses the script's own folder",
			"Set ContentRoot explicitly rather than relying on the fallback."
		)
		return base

	func _resolve_content_root(script: String, raw: String, base: String) -> String:
		var candidate := _join(base, raw.replace("\\", "/"))
		if DirAccess.dir_exists_absolute(candidate):
			return candidate
		_error(
			_at(script, 0),
			'ContentRoot "%s" is not a folder (looked in %s)' % [raw, _display_path(candidate)],
			"Relative ContentRoot paths start at the folder of the script file."
		)
		return candidate

	func _content_file_size(path: String) -> int:
		if content_size_reader.is_valid():
			return int(content_size_reader.call(path))
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			return -1
		var file_size := file.get_length()
		file.close()
		return file_size

	func _check_depot_files(
		depot_id: String,
		depot: Array[Dictionary],
		script: String,
		content_root: String,
		label: String
	) -> void:
		if not DirAccess.dir_exists_absolute(content_root):
			return
		var mappings := _matching_entries(depot, "FileMapping")
		if mappings.is_empty():
			_error(
				_at(script, 0),
				"depot %s has no FileMapping, so it would upload zero files" % depot_id,
				'Add a FileMapping with "LocalPath", "DepotPath", and "Recursive".'
			)
			return
		var exclusions: Array[String] = []
		for entry: Dictionary in _matching_entries(depot, "FileExclusion"):
			if entry["value"] is String and not str(entry["value"]).strip_edges().is_empty():
				exclusions.append(str(entry["value"]).strip_edges())
		var uploads: Dictionary[String, String] = {}
		var matched_any := false
		for mapping: Dictionary in mappings:
			if not mapping["value"] is Array:
				continue
			var map_values: Variant = mapping["value"]
			var local := _first_text(map_values, "LocalPath")
			var depot_path := _first_text(map_values, "DepotPath")
			if depot_path.is_empty():
				depot_path = "."
			var recursive := _first_text(map_values, "Recursive")
			var found: Variant = []
			if not local.is_empty():
				found = _expand_mapping(
					content_root, local, not recursive.is_empty() and recursive != "0"
				)
			if found.is_empty():
				var bare_folder := (
					not local.contains("/")
					and not local.contains("\\")
					and not _has_wildcard(local)
					and DirAccess.dir_exists_absolute(_join(content_root, local))
				)
				if bare_folder:
					_error(
						_at(script, int(mapping["line"])),
						(
							'LocalPath "%s" names a folder, and a bare folder picks up no files'
							% local
						),
						(
							'Use "%s/*" with "Recursive" "1" to upload that folder.'
							% local.trim_suffix("/").trim_suffix("\\")
						)
					)
				elif local.is_empty():
					_error(
						_at(script, int(mapping["line"])),
						"a FileMapping in depot %s has no LocalPath" % depot_id,
						'Add "LocalPath" (a wildcard pattern or file) to this FileMapping.'
					)
				else:
					_error(
						_at(script, int(mapping["line"])),
						(
							'LocalPath "%s" matches no files under %s'
							% [local, _display_path(content_root)]
						),
						"LocalPath is relative to the content root; check the folder names."
					)
				continue
			matched_any = true
			for matched_path: String in found:
				var relative := matched_path.trim_prefix(content_root).trim_prefix("/")
				if _is_excluded(relative, matched_path, exclusions):
					continue
				var cleaned_depot_path := _trim_slashes(depot_path)
				var joined := (
					relative
					if cleaned_depot_path in ["", "."]
					else cleaned_depot_path + "/" + relative
				)
				uploads[joined] = matched_path
		var total_bytes := 0
		for path: String in uploads.values():
			var file_size := _content_file_size(path)
			if file_size < 0:
				_error(
					_at(path, 0),
					"mapped file could not be read, so the depot byte count is incomplete",
					"Check that the file exists and is readable by the build account."
				)
				continue
			total_bytes += file_size
		if uploads.is_empty() and matched_any:
			_error(
				_at(script, 0),
				(
					"depot %s would upload zero files: FileExclusion removes every mapped file"
					% depot_id
				),
				"Loosen the FileExclusion patterns; they match paths relative to the content root."
			)
		var label_text := " [%s]" % label if not label.is_empty() else ""
		depots.append(
			{
				"id": depot_id,
				"label": label_text,
				"files": uploads.size(),
				"bytes": total_bytes,
				"root": _display_path(content_root)
			}
		)

	func _expand_mapping(content_root: String, pattern: String, recursive: bool) -> Array[String]:
		var normalized := pattern.replace("\\", "/").strip_edges()
		if normalized.is_empty():
			return []
		if not _has_wildcard(normalized) and not recursive:
			var exact := _join(content_root, normalized)
			return [exact] if FileAccess.file_exists(exact) else []
		var slash := normalized.rfind("/")
		var search_root := content_root
		var match_pattern := normalized
		if slash >= 0:
			var prefix := normalized.substr(0, slash)
			search_root = _join(content_root, prefix) if not prefix.is_empty() else content_root
			match_pattern = normalized.substr(slash + 1)
		if not DirAccess.dir_exists_absolute(search_root):
			return []
		var paths := _list_files(search_root, recursive)
		var found: Array[String] = []
		for path: String in paths:
			var relative := path.trim_prefix(search_root).trim_prefix("/")
			var matched_text := path.get_file() if recursive and slash < 0 else relative
			if (
				(recursive or path.get_base_dir() == search_root)
				and matched_text.match(match_pattern)
			):
				found.append(path)
		found.sort()
		return found

	func _list_files(root: String, recursive: bool) -> Array[String]:
		var found: Array[String] = []
		var pending: Array[String] = [root]
		while not pending.is_empty():
			var directory: String = pending.pop_back()
			for file_name: String in DirAccess.get_files_at(directory):
				found.append(_join(directory, file_name))
			if recursive:
				for directory_name: String in DirAccess.get_directories_at(directory):
					pending.append(_join(directory, directory_name))
		return found

	func _is_excluded(relative: String, absolute: String, exclusions: Array[String]) -> bool:
		for exclusion: String in exclusions:
			var pattern := exclusion.replace("\\", "/")
			var target := absolute if pattern.begins_with("/") else relative
			var match_pattern := (
				pattern.trim_prefix("/") if pattern.begins_with("/") else _trim_dot_slashes(pattern)
			)
			if target.match(match_pattern):
				return true
		return false

	func _trim_dot_slashes(value: String) -> String:
		var index := 0
		while index < value.length() and value.substr(index, 1) in [".", "/"]:
			index += 1
		return value.substr(index)

	func _has_wildcard(text: String) -> bool:
		return "*" in text or "?" in text

	func _trim_slashes(path: String) -> String:
		var trimmed := path.strip_edges().trim_prefix("/")
		while trimmed.ends_with("/") and not trimmed.is_empty():
			trimmed = trimmed.substr(0, trimmed.length() - 1)
		return trimmed

	func _join(base: String, child: String) -> String:
		if child.is_absolute_path():
			return child.simplify_path()
		return base.path_join(child).simplify_path()

	func render_text() -> String:
		var error_count := 0
		var warning_count := 0
		var lines: PackedStringArray = []
		for issue: Dictionary in issues:
			lines.append("%s %s: %s" % [issue["level"], issue["where"], issue["message"]])
			lines.append("  fix: " + str(issue["fix"]))
			if issue["level"] == "ERROR":
				error_count += 1
			else:
				warning_count += 1
		if not depots.is_empty():
			if not lines.is_empty():
				lines.append("")
			lines.append("Depots%s:" % (" (Preview: nothing is uploaded)" if preview else ""))
			for depot: Dictionary in depots:
				(
					lines
					. append(
						(
							"  %s%s: %d files, %s, from %s"
							% [
								depot["id"],
								depot["label"],
								depot["files"],
								_human_size(int(depot["bytes"])),
								depot["root"],
							]
						)
					)
				)
		(
			lines
			. append(
				(
					"Summary: %d errors, %d warnings in %d files checked"
					% [
						error_count,
						warning_count,
						files_checked,
					]
				)
			)
		)
		return "\n".join(lines)

	func _human_size(size: int) -> String:
		var value := float(size)
		var units: Array[String] = ["B", "KiB", "MiB", "GiB"]
		for unit: String in units:
			if value < 1024.0 or unit == "GiB":
				return "%d B" % int(value) if unit == "B" else "%.1f %s" % [value, unit]
			value /= 1024.0
		return "%d B" % size

	func has_errors() -> bool:
		for issue: Dictionary in issues:
			if issue["level"] == "ERROR":
				return true
		return false

	func has_warnings() -> bool:
		for issue: Dictionary in issues:
			if issue["level"] == "WARNING":
				return true
		return false

	func usage_problem() -> String:
		return _usage_problem

	func get_output() -> String:
		return output


func _initialize() -> void:
	quit(_main(OS.get_cmdline_user_args()))


# CLI argument errors exit immediately with their specific usage message.
# gdlint:disable=max-returns
func _main(arguments: PackedStringArray) -> int:
	var strict := false
	var positional: PackedStringArray = []
	var options_ended := false
	for argument: String in arguments:
		if not options_ended and argument in ["-h", "--help"]:
			print(_usage())
			return 0
		if not options_ended and argument == "--":
			options_ended = true
		elif not options_ended and argument == "--strict":
			strict = true
		elif not options_ended and argument.begins_with("-"):
			return _argument_error("unrecognized arguments: " + argument)
		else:
			positional.append(argument)
	if positional.size() != 1:
		if positional.is_empty():
			return _argument_error("the following arguments are required: APP_BUILD_VDF")
		return _argument_error("unrecognized arguments: " + " ".join(positional.slice(1)))
	var app_file := positional[0]
	var checker := Checker.new()
	checker.run(app_file)
	if not checker.usage_problem().is_empty():
		printerr("check_steam_vdf: " + checker.usage_problem())
		return 2
	print(checker.output)
	if checker.has_errors() or (strict and checker.has_warnings()):
		return 1
	return 0


func _argument_error(message: String) -> int:
	printerr(_usage())
	printerr("check_steam_vdf.gd: error: " + message)
	return 2


func _usage() -> String:
	return (
		"usage: check_steam_vdf.gd [-h] [--strict] APP_BUILD_VDF\n\n"
		+ "Check a SteamPipe app build script and the depot scripts and content folders it\n"
		+ "points at, before running steamcmd +run_app_build. Read-only.\n\n"
		+ "positional arguments:\n"
		+ "  APP_BUILD_VDF  path to the app build script\n\n"
		+ "options:\n"
		+ "  -h, --help     show this help message and exit\n"
		+ "  --strict       exit 1 on warnings too\n\n"
		+ "checks: VDF parses; AppID is numeric; Desc is present; Preview/SetLive sanity;\n"
		+ "Depots block is non-empty with numeric unique IDs; depot scripts exist with a\n"
		+ "DepotBuild block; DepotID matches; ContentRoot folders exist; FileMapping\n"
		+ "entries match files; exclusions do not wipe the depot; path values use forward\n"
		+ "slashes (no backslashes)."
	)
