# One checker owns the full project scan and cache lifecycle.
# gdlint: disable=max-file-lines
extends SceneTree


## Synchronous checker API for in-process tests: run() returns the JSON-shaped report.
class Checker:
	extends RefCounted

	const TEXT_RESOURCE_EXTS: Array[String] = [".tscn", ".tres"]
	const VENDORED_DIRS: Array[String] = ["addons/gdUnit4"]
	const EXPLICIT_VENDOR_PLUGIN_PATHS: Array[String] = ["res://addons/gdUnit4/plugin.cfg"]
	const UID_CHARS := "abcdefghijklmnopqrstuvwxy012345678"
	const MAX_SCAN_DEPTH := 128
	const TOOL_NAME := "check_godot_project"
	const TOOL_SCHEMA := 1

	var root: String
	## Optional test seam. Receives an absolute path and returns file text;
	## return null to simulate a read failure.
	var read_text_override: Callable = Callable()
	var data_dir := ".godot"
	var files: Array[String] = []
	var file_set: Dictionary[String, Variant] = {}
	var by_name: Dictionary[String, Variant] = {}
	var listing_cache: Dictionary[String, Variant] = {}
	var skip_cache: Dictionary[String, Variant] = {}
	var issues: Array[Dictionary] = []
	var files_checked := 0
	var uid_to_files: Dictionary[String, Variant] = {}
	var file_uid: Dictionary[String, Variant] = {}
	var orphan_uids: Dictionary[String, Variant] = {}
	var uid_owner_file: Dictionary[String, Variant] = {}
	var uid_index_incomplete := false
	var generated: Dictionary[String, Variant] = {}
	var hidden_uid_files: Array[String] = []
	var parsed: Dictionary[String, Variant] = {}
	var unreadable: Dictionary[String, Variant] = {}
	var unlistable: Dictionary[String, Variant] = {}
	var trees: Dictionary[String, Variant] = {}
	var tree_busy: Dictionary[String, Variant] = {}

	func _init(project_root: String, text_reader: Callable = Callable()) -> void:
		root = _absolute_path(project_root)
		read_text_override = text_reader

	func run() -> Dictionary[String, Variant]:
		_read_project_settings()
		_scan()
		_index_uids()
		_check_project_file()
		for rel: String in files:
			var suffix := rel.get_extension().to_lower()
			if suffix in ["tscn", "tres"]:
				_check_text_resource(rel)
			elif suffix == "gd":
				_check_script(rel)
			elif suffix in ["import", "uid"]:
				files_checked += 1
		return report()

	func report(max_issues: int = 0) -> Dictionary[String, Variant]:
		var ordered := ordered_issues()
		var errors := 0
		var warnings := 0
		for issue: Dictionary in issues:
			if issue["severity"] == "error":
				errors += 1
			else:
				warnings += 1
		var shown := ordered
		if max_issues > 0 and ordered.size() > max_issues:
			shown = ordered.slice(0, max_issues)
		var json_errors: Array[Dictionary] = []
		var json_warnings: Array[Dictionary] = []
		for issue: Dictionary in shown:
			var public_issue: Variant = {
				"code": issue["code"],
				"file": issue["file"],
				"line": issue["line"],
				"message": issue["message"],
				"fix": issue["fix"],
			}
			if issue["severity"] == "error":
				json_errors.append(public_issue)
			else:
				json_warnings.append(public_issue)
		return {
			"tool": TOOL_NAME,
			"schema": TOOL_SCHEMA,
			"root": root,
			"files_checked": files_checked,
			"error_count": errors,
			"warning_count": warnings,
			"errors": json_errors,
			"warnings": json_warnings,
			"truncated": shown.size() < ordered.size(),
		}

	func ordered_issues(max_issues: int = 0) -> Array[Dictionary]:
		var errors: Array[Dictionary] = []
		var warnings: Array[Dictionary] = []
		for issue: Dictionary in issues:
			if issue["severity"] == "error":
				errors.append(issue)
			else:
				warnings.append(issue)
		errors.sort_custom(_issue_less)
		warnings.sort_custom(_issue_less)
		var ordered: Array[Dictionary] = []
		ordered.append_array(errors)
		ordered.append_array(warnings)
		if max_issues > 0 and ordered.size() > max_issues:
			return ordered.slice(0, max_issues)
		return ordered

	func has_errors() -> bool:
		for issue: Dictionary in issues:
			if issue["severity"] == "error":
				return true
		return false

	func has_warnings() -> bool:
		for issue: Dictionary in issues:
			if issue["severity"] == "warning":
				return true
		return false

	func _issue_less(a: Variant, b: Variant) -> bool:
		var a_file := str(a["file"])
		var b_file := str(b["file"])
		if a_file != b_file:
			return a_file < b_file
		var a_line := int(a["line"]) if a["line"] != null else 0
		var b_line := int(b["line"]) if b["line"] != null else 0
		if a_line != b_line:
			return a_line < b_line
		var a_code := str(a["code"])
		var b_code := str(b["code"])
		if a_code != b_code:
			return a_code < b_code
		return str(a["message"]) < str(b["message"])

	func _add(
		severity: String, code: String, file: String, line: Variant, message: String, fix: String
	) -> void:
		(
			issues
			. append(
				{
					"severity": severity,
					"code": code,
					"file": file,
					"line": line,
					"message": message,
					"fix": fix,
				}
			)
		)

	func _add_unreadable(rel: String) -> void:
		_add(
			"warning",
			"file-unreadable",
			rel,
			null,
			"File could not be read, so it was not checked.",
			"Check the file's permissions (on Windows, also whether the path is longer than 260 characters)."
		)

	func _absolute_path(path: String) -> String:
		var candidate := path
		if not candidate.is_absolute_path():
			var current_directory := DirAccess.open(".")
			if current_directory != null:
				candidate = current_directory.get_current_dir().path_join(candidate)
		return candidate.simplify_path()

	func _read_text(rel: String) -> String:
		var absolute := root.path_join(rel)
		var text: String
		if read_text_override.is_valid():
			var overridden: Variant = read_text_override.call(absolute)
			if not overridden is String:
				unreadable[rel] = true
				return ""
			text = overridden
		else:
			var handle := FileAccess.open(absolute, FileAccess.READ)
			if handle == null:
				unreadable[rel] = true
				return ""
			text = handle.get_as_text()
			handle.close()
		if text.begins_with("\uFEFF"):
			text = text.substr(1)
		return text.replace("\r\n", "\n").replace("\r", "\n")

	func _listing(rel_dir: String) -> Dictionary[String, Variant]:
		if listing_cache.has(rel_dir):
			return listing_cache[rel_dir]
		var entries: Dictionary[String, Variant] = {}
		var absolute := root if rel_dir.is_empty() else root.path_join(rel_dir)
		var dir := DirAccess.open(absolute)
		if dir == null:
			unlistable[rel_dir] = true
			listing_cache[rel_dir] = entries
			return entries
		dir.include_hidden = true
		for name: String in dir.get_directories():
			if name not in [".", ".."]:
				entries[name] = true
		for name: String in dir.get_files():
			if name not in [".", ".."]:
				entries[name] = false
		listing_cache[rel_dir] = entries
		return entries

	func _skipped_dir(rel_dir: String) -> bool:
		if skip_cache.has(rel_dir):
			return bool(skip_cache[rel_dir])
		var skip := false
		if not rel_dir.is_empty():
			var name := rel_dir.get_file()
			var parent := rel_dir.get_base_dir()
			if (
				name.begins_with(".")
				or rel_dir == data_dir
				or rel_dir in VENDORED_DIRS
				or _skipped_dir(parent)
			):
				skip = true
			else:
				var names := _listing(rel_dir)
				skip = names.has(".gdignore") or names.has("project.godot")
		skip_cache[rel_dir] = skip
		return skip

	func _scan() -> void:
		var stack: Array[Dictionary] = [{"path": "", "depth": 0}]
		var visited_directories: Dictionary[String, Variant] = {}
		while not stack.is_empty():
			var item: Variant = stack.pop_back()
			var rel_dir := str(item["path"])
			var depth := int(item["depth"])
			var absolute := root if rel_dir.is_empty() else root.path_join(rel_dir)
			var dir := DirAccess.open(absolute)
			if dir == null:
				unlistable[rel_dir] = true
			else:
				var identity := dir.get_current_dir()
				if visited_directories.has(identity):
					continue
				visited_directories[identity] = true
			var names := _listing(rel_dir)
			var ordered_names: Array[String] = []
			for name_value: Variant in names.keys():
				ordered_names.append(str(name_value))
			ordered_names.sort()
			for raw_name: Variant in ordered_names:
				var name := str(raw_name)
				var rel := name if rel_dir.is_empty() else rel_dir.path_join(name)
				if bool(names[name]):
					if not _skipped_dir(rel):
						if depth < MAX_SCAN_DEPTH:
							stack.append({"path": rel, "depth": depth + 1})
						else:
							_add(
								"warning",
								"scan-depth-limit",
								rel,
								null,
								(
									"Folder exceeds the scan depth limit; files in it were not "
									+ "checked and references into it are not verified."
								),
								(
									"Move the folder to a shallower location or increase "
									+ "MAX_SCAN_DEPTH in the checker."
								)
							)
				elif not name.begins_with("."):
					files.append(rel)
			if unlistable.has(rel_dir):
				_add(
					"warning",
					"dir-unreadable",
					rel_dir,
					null,
					(
						"Folder could not be read, so files in it were not checked and "
						+ "references into it are not verified."
					),
					(
						"Check the folder's permissions (on Windows, also whether the path is "
						+ "longer than 260 characters)."
					)
				)
		files.sort()
		for rel: String in files:
			file_set[rel] = true
			var name_key := rel.get_file().to_lower()
			if not by_name.has(name_key):
				by_name[name_key] = []
			by_name[name_key].append(rel)

	# gdlint:disable=max-returns
	func _resolve(raw: String, base_dir: String = "") -> Dictionary[String, Variant]:
		var path := raw.split("::", false, 1)[0].replace("\\", "/")
		if path.begins_with("res://"):
			path = path.substr(6).trim_prefix("/")
		elif path.contains("://"):
			return {"status": "unknown", "actual": null}
		elif not base_dir.is_empty():
			path = base_dir.path_join(path)
		path = path.simplify_path() if not path.is_empty() else ""
		if path in ["", "."]:
			return {"status": "ok", "actual": ""}
		if path == ".." or path.begins_with("../"):
			return {"status": "missing", "actual": null}
		if path == data_dir or path.begins_with(data_dir + "/"):
			return {"status": "unknown", "actual": null}
		if generated.has(path):
			return {"status": "unknown", "actual": null}
		var current := ""
		var case_differs := false
		var parts := path.split("/", false)
		for index: int in range(parts.size()):
			if unlistable.has(current):
				return {"status": "unknown", "actual": null}
			var parent_entries := _listing(current)
			var part: String = parts[index]
			var actual := part
			if not parent_entries.has(part):
				var matches: Array[String] = []
				for entry_name: Variant in parent_entries:
					if str(entry_name).to_lower() == part.to_lower():
						matches.append(str(entry_name))
				if matches.size() != 1:
					return {"status": "missing", "actual": null}
				actual = matches[0]
				case_differs = true
			if index < parts.size() - 1 and not bool(parent_entries[actual]):
				return {"status": "missing", "actual": null}
			current = actual if current.is_empty() else current.path_join(actual)
		if case_differs:
			return {"status": "case", "actual": current}
		var parent := current.get_base_dir()
		var name := current.get_file()
		var parent_entries := _listing(parent)
		if (
			_skipped_dir(parent)
			or name.begins_with(".")
			or (parent_entries.has(name) and bool(parent_entries[name]) and _skipped_dir(current))
		):
			return {"status": "ignored", "actual": current}
		return {"status": "ok", "actual": current}

	func _similar(raw: String) -> Array[String]:
		var leaf := raw.split("::", false, 1)[0].replace("\\", "/").trim_suffix("/")
		var candidates: Array[String] = []
		for candidate: Variant in by_name.get(leaf.get_file().to_lower(), []):
			candidates.append(str(candidate))
		if candidates.size() > 3:
			return candidates.slice(0, 3)
		return candidates.duplicate()

	func _missing_fix(raw: String, what: String) -> String:
		var candidates := _similar(raw)
		if not candidates.is_empty():
			var listed: Array[String] = []
			for candidate: String in candidates:
				listed.append("res://" + candidate)
			return (
				"A file with that name exists at %s; point %s there, or restore the file."
				% [", ".join(listed), what]
			)
		return "Create the file, or point %s at the file's current location." % what

	func _unescape(value: String) -> String:
		var result := ""
		var index := 0
		while index < value.length():
			var char := value[index]
			if char == "\\" and index + 1 < value.length():
				var next_char := value[index + 1]
				match next_char:
					"n":
						result += "\n"
					"t":
						result += "\t"
					"r":
						result += "\r"
					_:
						result += next_char
				index += 2
			else:
				result += char
				index += 1
		return result

	func _parse_header(line: String) -> Dictionary[String, Variant]:
		var body := line.strip_edges()
		if body.begins_with("["):
			body = body.substr(1)
		if body.ends_with("]"):
			body = body.substr(0, body.length() - 1)
		var index := 0
		while index < body.length() and not _is_space(body[index]):
			index += 1
		var tag := body.substr(0, index)
		var attrs: Dictionary[String, Variant] = {}
		while index < body.length():
			while index < body.length() and _is_space(body[index]):
				index += 1
			if index >= body.length():
				break
			var key_start := index
			while index < body.length() and body[index] != "=" and not _is_space(body[index]):
				index += 1
			var key := body.substr(key_start, index - key_start)
			if index >= body.length() or body[index] != "=":
				break
			index += 1
			if index < body.length() and body[index] == '"':
				index += 1
				var value_start := index
				while index < body.length() and body[index] != '"':
					if body[index] == "\\":
						index += 1
					index += 1
				attrs[key] = _unescape(body.substr(value_start, index - value_start))
				index += 1
				continue
			var value_start := index
			var depth := 0
			while index < body.length():
				var char := body[index]
				if char == '"':
					index += 1
					while index < body.length() and body[index] != '"':
						if body[index] == "\\":
							index += 1
						index += 1
				elif char in ["(", "[", "{"]:
					depth += 1
				elif char in [")", "]", "}"]:
					depth -= 1
				elif _is_space(char) and depth <= 0:
					break
				index += 1
			attrs[key] = body.substr(value_start, index - value_start)
		return {"tag": tag, "attrs": attrs}

	# Malformed resource references stop at the first invalid token.
	# gdlint:disable=max-returns
	func _parse_ref_at(text: String, position: int) -> Dictionary[String, Variant]:
		var kind := ""
		if text.substr(position, 11) == "ExtResource":
			kind = "ExtResource"
		elif text.substr(position, 11) == "SubResource":
			kind = "SubResource"
		else:
			return {}
		if position > 0 and _is_word(text[position - 1]):
			return {}
		var index := position + kind.length()
		while index < text.length() and _is_space(text[index]):
			index += 1
		if index >= text.length() or text[index] != "(":
			return {}
		index += 1
		while index < text.length() and text[index] in [" ", "\t", "\n", "\r"]:
			index += 1
		var rid := ""
		if index < text.length() and text[index] == '"':
			index += 1
			var value_start := index
			while index < text.length() and text[index] != '"':
				if text[index] == "\\":
					index += 1
				index += 1
			if index >= text.length():
				return {}
			rid = _unescape(text.substr(value_start, index - value_start))
			index += 1
		else:
			var value_start := index
			while index < text.length() and text[index].is_valid_int():
				index += 1
			if value_start == index:
				return {}
			rid = text.substr(value_start, index - value_start)
		while index < text.length() and text[index] in [" ", "\t", "\n", "\r"]:
			index += 1
		if index >= text.length() or text[index] != ")":
			return {}
		if index + 1 < text.length() and _is_word(text[index + 1]):
			return {}
		return {"kind": kind, "rid": rid, "end": index + 1}

	func _is_word(char: String) -> bool:
		return char == "_" or char.is_valid_identifier() or char.is_valid_int()

	func _is_space(char: String) -> bool:
		return char in [" ", "\t", "\n", "\r"]

	func _string_end(text: String, position: int) -> int:
		var cursor := position
		while true:
			var quote := text.find('"', cursor)
			if quote == -1:
				return text.length()
			var backslashes := 0
			var before := quote - 1
			while before >= position and text[before] == "\\":
				backslashes += 1
				before -= 1
			if backslashes % 2 == 0:
				return quote + 1
			cursor = quote + 1
		return text.length()

	func _parse_text_resource(text: String) -> Dictionary[String, Variant]:
		var sections: Array[Dictionary] = []
		var refs: Array[Dictionary] = []
		var line := 1
		var depth := 0
		var position := 0
		var at_line_start := true
		while position < text.length():
			if at_line_start and depth == 0:
				var stripped := position
				while stripped < text.length() and text[stripped] in [" ", "\t"]:
					stripped += 1
				if stripped < text.length() and text[stripped] == "[":
					var end := text.find("\n", stripped)
					if end == -1:
						end = text.length()
					var header := _parse_header(text.substr(stripped, end - stripped))
					(
						sections
						. append(
							{
								"tag": header["tag"],
								"attrs": header["attrs"],
								"line": line,
								"offset": stripped,
							}
						)
					)
				elif stripped < text.length() and text[stripped] == ";":
					var comment_end := text.find("\n", stripped)
					position = text.length() if comment_end == -1 else comment_end
					at_line_start = false
					continue
			at_line_start = false
			var char := text[position]
			if char == '"':
				var end := _string_end(text, position + 1)
				line += text.substr(position, end - position).count("\n")
				position = end
			elif char == "\n":
				line += 1
				position += 1
				at_line_start = true
			elif char in ["(", "[", "{"]:
				depth += 1
				position += 1
			elif char in [")", "]", "}"]:
				depth = maxi(0, depth - 1)
				position += 1
			elif text.substr(position, 11) in ["ExtResource", "SubResource"]:
				var ref_data := _parse_ref_at(text, position)
				if not ref_data.is_empty():
					(
						refs
						. append(
							{
								"kind": ref_data["kind"],
								"rid": ref_data["rid"],
								"line": line,
								"offset": position,
							}
						)
					)
					var end := int(ref_data["end"])
					line += text.substr(position, end - position).count("\n")
					position = end
				else:
					position += 1
			else:
				position += 1
		return {"sections": sections, "refs": refs}

	func _parsed_resource(rel: String) -> Dictionary[String, Variant]:
		if not parsed.has(rel):
			parsed[rel] = _parse_text_resource(_read_text(rel))
		return parsed[rel]

	func _regex_search(pattern: String, value: String) -> RegExMatch:
		var regex := RegEx.new()
		if regex.compile(pattern) != OK:
			return null
		return regex.search(value)

	func _claim_uid(uid: String, source: String, owner_file: String, line: Variant) -> void:
		if file_uid.has(source):
			return
		file_uid[source] = uid
		if not uid_to_files.has(uid):
			uid_to_files[uid] = []
		uid_to_files[uid].append({"source": source, "line": line})
		uid_owner_file[uid + "\n" + source] = owner_file

	func _uid_target(uid: String) -> String:
		var entries: Variant = uid_to_files.get(uid, [])
		return str(entries[0]["source"]) if not entries.is_empty() else ""

	func _uid_to_text(value: int) -> String:
		var digits := ""
		var remaining := value
		while true:
			digits = UID_CHARS[remaining % UID_CHARS.length()] + digits
			remaining /= UID_CHARS.length()
			if remaining == 0:
				return "uid://" + digits
		return ""

	func _read_u32(data: PackedByteArray, offset: int, big_endian: bool) -> int:
		if big_endian:
			return (
				(int(data[offset]) << 24)
				| (int(data[offset + 1]) << 16)
				| (int(data[offset + 2]) << 8)
				| int(data[offset + 3])
			)
		return (
			(int(data[offset + 3]) << 24)
			| (int(data[offset + 2]) << 16)
			| (int(data[offset + 1]) << 8)
			| int(data[offset])
		)

	func _read_u64(data: PackedByteArray, offset: int, big_endian: bool) -> int:
		var value := 0
		if big_endian:
			for index: int in range(8):
				value = (value << 8) | int(data[offset + index])
		else:
			for index: int in range(7, -1, -1):
				value = (value << 8) | int(data[offset + index])
		return value

	func _read_binary_uid(rel: String) -> String:
		var handle := FileAccess.open(root.path_join(rel), FileAccess.READ)
		if handle == null:
			return ""
		var head := handle.get_buffer(4096)
		handle.close()
		if head.size() >= 4 and head.slice(0, 4) == PackedByteArray([82, 83, 67, 67]):
			return "compressed"
		if head.size() < 28 or head.slice(0, 4) != PackedByteArray([82, 83, 82, 67]):
			return ""
		var big_endian := _read_u32(head, 4, false) != 0
		var type_length := _read_u32(head, 24, big_endian)
		var uid_offset := 28 + type_length + 12
		if uid_offset + 8 > head.size():
			return ""
		var flags := _read_u32(head, 28 + type_length + 8, big_endian)
		var uid := _read_u64(head, uid_offset, big_endian)
		if flags & 2 == 0 or uid < 0:
			return ""
		return _uid_to_text(uid)

	func _index_uids() -> void:
		for rel: String in files:
			var lower := rel.to_lower()
			if lower.ends_with(".import"):
				var source := rel.substr(0, rel.length() - 7)
				var text := _read_text(rel)
				var source_unreadable := unreadable.has(rel)
				if source_unreadable:
					_add_unreadable(rel)
					uid_index_incomplete = true
				var uid_match := _regex_search(r'(?m)^uid="(uid://[^"]+)"', text)
				if not file_set.has(source):
					_add(
						"warning",
						"import-file-orphaned",
						rel,
						null,
						"Import settings file has no source file res://%s." % source,
						"If the asset was moved, move this .import file with it; if it was deleted, delete this file."
					)
					if uid_match != null:
						orphan_uids[uid_match.get_string(1)] = rel
					continue
				if source_unreadable:
					continue
				if uid_match != null:
					var line := text.substr(0, uid_match.get_start()).count("\n") + 1
					_claim_uid(uid_match.get_string(1), source, rel, line)
				var dest_match := _regex_search("(?m)^dest_files=\\[(.*)\\]\\s*$", text)
				if dest_match != null:
					var output_regex := RegEx.new()
					output_regex.compile('"res://([^"]+)"')
					for output: RegExMatch in output_regex.search_all(dest_match.get_string(1)):
						generated[output.get_string(1)] = true
			elif lower.ends_with(".uid"):
				var source := rel.substr(0, rel.length() - 4)
				var text := _read_text(rel).strip_edges()
				var source_unreadable := unreadable.has(rel)
				if source_unreadable:
					_add_unreadable(rel)
					uid_index_incomplete = true
				var uid := ""
				var uid_lines := text.split("\n", false, 1)
				if not uid_lines.is_empty():
					uid = uid_lines[0].strip_edges()
				if not file_set.has(source):
					_add(
						"warning",
						"uid-file-orphaned",
						rel,
						1,
						"UID file has no source file res://%s." % source,
						(
							"If the script/shader was moved, move this .uid file next to it; "
							+ "if it was deleted, delete this file."
						)
					)
					if uid.begins_with("uid://"):
						orphan_uids[uid] = rel
					continue
				if source_unreadable:
					continue
				if uid.begins_with("uid://") and not file_uid.has(source):
					_claim_uid(uid, source, rel, 1)
			elif rel.get_extension().to_lower() in ["tscn", "tres"]:
				var resource := _parsed_resource(rel)
				var sections: Variant = resource["sections"]
				if not sections.is_empty():
					var header: Variant = sections[0]
					var attrs: Variant = header["attrs"]
					var uid := str(attrs.get("uid", ""))
					if header["tag"] in ["gd_scene", "gd_resource"] and uid.begins_with("uid://"):
						_claim_uid(uid, rel, rel, header["line"])
			elif (
				not file_set.has(rel + ".import")
				and not file_set.has(rel + ".uid")
				and rel.get_extension().to_lower() != "gd"
			):
				var uid := _read_binary_uid(rel)
				if uid == "compressed":
					hidden_uid_files.append(rel)
				elif not uid.is_empty():
					_claim_uid(uid, rel, rel, null)
		for uid_value: Variant in uid_to_files:
			var uid := str(uid_value)
			var entries: Variant = uid_to_files[uid]
			if entries.size() < 2:
				continue
			var first_source := str(entries[0]["source"])
			for entry_index: int in range(1, entries.size()):
				var entry: Variant = entries[entry_index]
				var source := str(entry["source"])
				var owner := str(uid_owner_file.get(uid + "\n" + source, source))
				_add(
					"error",
					"uid-duplicate",
					owner,
					entry["line"],
					(
						"%s is also used by res://%s; references by uid load only one of them."
						% [uid, first_source]
					),
					(
						'Give one file a new uid: delete the uid="..." attribute (or the '
						+ ".uid/.import file) of the copy and open the project in the Godot "
						+ "editor so it assigns a fresh one, then re-save scenes that use it."
					)
				)

	func _uid_knowable(rel: String) -> bool:
		return (
			rel.get_extension().to_lower() in ["tscn", "tres"]
			or file_uid.has(rel)
			or file_set.has(rel + ".import")
			or file_set.has(rel + ".uid")
		)

	func _uid_sidecars_unreadable(rel: String) -> bool:
		return unreadable.has(rel + ".import") or unreadable.has(rel + ".uid")

	func _ext_target(rel: String, attrs: Variant) -> String:
		var uid := str(attrs.get("uid", ""))
		var target := _uid_target(uid) if uid.begins_with("uid://") else ""
		if not target.is_empty():
			return target
		if not attrs.has("path"):
			return ""
		var status := _resolve(str(attrs["path"]), rel.get_base_dir())
		return str(status["actual"]) if status["status"] == "ok" else ""

	func _scene_tree(rel: String) -> Variant:
		if rel.get_extension().to_lower() != "tscn" or not file_set.has(rel):
			return null
		if trees.has(rel):
			return trees[rel]
		if tree_busy.has(rel):
			return null
		_parsed_resource(rel)
		if unreadable.has(rel):
			return null
		tree_busy[rel] = true
		var tree: Variant = _walk_scene(rel, false)
		tree_busy.erase(rel)
		trees[rel] = tree
		return tree

	func _norm_node_path(value: String) -> Variant:
		var path := value.strip_edges()
		if path in [".", ""]:
			return ""
		var parts := path.split("/")
		if ".." in parts or path.begins_with("/") or path.contains("%") or path.contains(":"):
			return null
		if path.begins_with("./"):
			path = path.substr(2)
		return path.trim_prefix("/").trim_suffix("/")

	func _verifiable(path: String, opaque: Variant) -> bool:
		if opaque.has("."):
			return false
		for prefix: Variant in opaque:
			var value := str(prefix)
			if path.begins_with(value + "/"):
				return false
		return true

	func _walk_scene(rel: String, report_issues: bool) -> Dictionary[String, Variant]:
		var resource := _parsed_resource(rel)
		var sections: Array[Dictionary] = resource["sections"]
		var refs: Dictionary[String, Variant] = {}
		for section_value: Variant in sections:
			var section: Variant = section_value
			if section["tag"] == "ext_resource" and section["attrs"].has("id"):
				refs[str(section["attrs"]["id"])] = section["attrs"]
		var known: Dictionary[String, Variant] = {}
		var opaque: Dictionary[String, Variant] = {}
		var roots: Array[Dictionary] = []
		var broken: Dictionary[String, Variant] = {}
		for section_value: Variant in sections:
			var section: Variant = section_value
			var attrs: Variant = section["attrs"]
			if section["tag"] == "node":
				var name := str(attrs.get("name", ""))
				if not attrs.has("parent"):
					roots.append(section)
					if report_issues and roots.size() == 2:
						_add(
							"error",
							"scene-multiple-roots",
							rel,
							section["line"],
							(
								'Node "%s" has no parent= but the scene already has a root node "%s" (line %s).'
								% [
									name,
									str(roots[0]["attrs"].get("name", "")),
									str(roots[0]["line"])
								]
							),
							(
								'Give this node a parent= path (use parent="." for a child of '
								+ "the root); a scene must have exactly one root."
							)
						)
					if roots.size() == 1 and attrs.has("instance"):
						_merge_instance(rel, "", str(attrs["instance"]), refs, known, opaque)
					continue
				var parent_value: Variant = _norm_node_path(str(attrs["parent"]))
				var full := ""
				if parent_value != null:
					var parent_path := str(parent_value)
					full = parent_path.path_join(name) if not parent_path.is_empty() else name
					if (
						not parent_path.is_empty()
						and not known.has(parent_path)
						and _verifiable(parent_path, opaque)
					):
						if not full.is_empty():
							broken[full] = true
						if report_issues and attrs.has("parent_id_path"):
							_add(
								"warning",
								"node-parent-missing",
								rel,
								section["line"],
								(
									(
										'Node "%s" has parent="%s", which no longer exists; '
										+ "Godot looks the parent up by parent_id_path instead, "
										+ "which works while the base scene keeps its node ids."
									)
									% [name, str(attrs["parent"])]
								),
								"Open and re-save this scene in the Godot editor so it writes the current parent= path."
							)
						elif report_issues:
							_add(
								"error",
								"node-parent-missing",
								rel,
								section["line"],
								(
									'Node "%s" has parent="%s", but no node at that path is declared above it.'
									% [name, str(attrs["parent"])]
								),
								(
									"Fix the parent= path (relative to the root, without the "
									+ 'root\'s name; use "." for direct children) or declare the '
									+ "parent node earlier in the file."
								)
							)
				if not attrs.has("name") or parent_value == null:
					continue
				known[full] = true
				if attrs.has("instance"):
					_merge_instance(rel, full, str(attrs["instance"]), refs, known, opaque)
				elif attrs.has("instance_placeholder"):
					opaque[full] = true
			elif section["tag"] == "connection" and report_issues:
				for key: String in ["from", "to"]:
					if not attrs.has(key):
						continue
					var value := str(attrs[key])
					var node_value: Variant = _norm_node_path(value)
					if node_value == null:
						continue
					var node_path := str(node_value)
					if (
						node_path.is_empty()
						or known.has(node_path)
						or not _verifiable(node_path, opaque)
					):
						continue
					var has_broken_parent := false
					for broken_value: Variant in broken:
						var broken_path := str(broken_value)
						if node_path == broken_path or node_path.begins_with(broken_path + "/"):
							has_broken_parent = true
							break
					if has_broken_parent:
						continue
					if attrs.has(key + "_uid_path"):
						_add(
							"warning",
							"connection-node-missing",
							rel,
							section["line"],
							(
								(
									'Signal connection %s="%s" names a node path that no longer '
									+ "exists; Godot looks the node up by %s_uid_path instead, "
									+ "which works while the node ids stay the same."
								)
								% [key, value, key]
							),
							"Open and re-save this scene in the Godot editor so it writes the current node path."
						)
					else:
						_add(
							"error",
							"connection-node-missing",
							rel,
							section["line"],
							(
								(
									'Signal connection %s="%s" names a node that does not exist '
									+ "in this scene; Godot drops the connection."
								)
								% [key, value]
							),
							(
								(
									"Update %s= to the node's current path (relative to the "
									+ 'root, "." for the root), or remove the [connection] line.'
								)
								% key
							)
						)
		if report_issues and roots.is_empty():
			var line: Variant = sections[0]["line"] if not sections.is_empty() else null
			_add(
				"error",
				"scene-root-missing",
				rel,
				line,
				"Scene has no root node (every [node] needs a parent, or there are no nodes).",
				"Add one [node] without parent= as the first node; all other nodes use parent= paths below it."
			)
		return {"known": known, "opaque": opaque}

	func _merge_instance(
		rel: String,
		prefix: String,
		raw_instance: String,
		ext: Variant,
		known: Variant,
		opaque: Variant
	) -> void:
		var reference_id := _ref_id(raw_instance)
		var target := _ext_target(rel, ext[reference_id]) if ext.has(reference_id) else ""
		var sub: Variant = _scene_tree(target) if not target.is_empty() else null
		if sub == null:
			opaque[prefix if not prefix.is_empty() else "."] = true
			return
		for path_value: Variant in sub["known"]:
			var path := str(path_value)
			var full := prefix.path_join(path) if not prefix.is_empty() else path
			known[full] = true
		for path_value: Variant in sub["opaque"]:
			var path := str(path_value)
			var full := prefix.path_join(path) if not prefix.is_empty() and path != "." else prefix
			opaque[full if not full.is_empty() else "."] = true

	func _ref_id(raw: String) -> String:
		var parsed_ref := _parse_ref_at(raw, 0)
		return str(parsed_ref.get("rid", ""))

	func _check_text_resource(rel: String) -> void:
		files_checked += 1
		var resource := _parsed_resource(rel)
		var sections: Array[Dictionary] = resource["sections"]
		if unreadable.has(rel):
			_add_unreadable(rel)
			return
		if sections.is_empty() or sections[0]["tag"] not in ["gd_scene", "gd_resource"]:
			var line: Variant = sections[0]["line"] if not sections.is_empty() else 1
			_add(
				"error",
				"header-missing",
				rel,
				line,
				(
					"File does not start with a [gd_scene ...] or [gd_resource ...] "
					+ "header, so Godot cannot load it."
				),
				(
					"Start the file with [gd_scene format=3] (scenes) or "
					+ '[gd_resource type="..." format=3] (resources).'
				)
			)
			return
		var ext_ids: Dictionary[String, Variant] = {}
		var sub_ids: Dictionary[String, Variant] = {}
		for section_value: Variant in sections:
			var section: Variant = section_value
			var attrs: Variant = section["attrs"]
			if section["tag"] == "ext_resource":
				var missing: Array[String] = []
				for key: String in ["path", "type", "id"]:
					if not attrs.has(key):
						missing.append(key)
				if not missing.is_empty():
					_add(
						"error",
						"ext-resource-malformed",
						rel,
						section["line"],
						(
							"[ext_resource] is missing %s; Godot refuses to load the file."
							% ", ".join(missing)
						),
						'[ext_resource type="Type" uid="uid://..." path="res://file" id="1_abc"].'
					)
				if attrs.has("id"):
					var rid := str(attrs["id"])
					if ext_ids.has(rid):
						_add(
							"error",
							"resource-id-duplicate",
							rel,
							section["line"],
							(
								'ext_resource id "%s" is already declared on line %s.'
								% [rid, str(ext_ids[rid])]
							),
							"Give each [ext_resource] a unique id and update the ExtResource(...) uses."
						)
					else:
						ext_ids[rid] = section["line"]
				if attrs.has("path"):
					_check_ext_resource(rel, section, attrs)
			elif section["tag"] == "sub_resource":
				var missing: Array[String] = []
				for key: String in ["type", "id"]:
					if not attrs.has(key):
						missing.append(key)
				if not missing.is_empty():
					_add(
						"error",
						"sub-resource-malformed",
						rel,
						section["line"],
						(
							"[sub_resource] is missing %s; Godot refuses to load the file."
							% ", ".join(missing)
						),
						'[sub_resource type="Type" id="Type_abc12"].'
					)
				if attrs.has("id"):
					var rid := str(attrs["id"])
					if sub_ids.has(rid):
						_add(
							"error",
							"resource-id-duplicate",
							rel,
							section["line"],
							(
								'sub_resource id "%s" is already declared on line %s.'
								% [rid, str(sub_ids[rid]["line"])]
							),
							"Give each [sub_resource] a unique id and update the SubResource(...) uses."
						)
					else:
						sub_ids[rid] = {"line": section["line"], "offset": section["offset"]}
			elif section["tag"] == "node" and attrs.has("instance_placeholder"):
				_check_plain_path(
					rel,
					section["line"],
					str(attrs["instance_placeholder"]),
					rel.get_base_dir(),
					"error",
					"placeholder-path-missing",
					"instance_placeholder="
				)
		for ref_value: Variant in resource["refs"]:
			var ref_data: Variant = ref_value
			var rid := str(ref_data["rid"])
			if ref_data["kind"] == "ExtResource":
				if not ext_ids.has(rid):
					_add(
						"error",
						"ext-resource-id-undeclared",
						rel,
						ref_data["line"],
						'ExtResource("%s") is used but no [ext_resource] has id="%s".' % [rid, rid],
						(
							"Add the matching [ext_resource] near the top of the file, "
							+ "or change the id to a declared one."
						)
					)
			elif not sub_ids.has(rid):
				_add(
					"error",
					"sub-resource-id-undeclared",
					rel,
					ref_data["line"],
					'SubResource("%s") is used but no [sub_resource] has id="%s".' % [rid, rid],
					"Add the matching [sub_resource] above this line, or change the id to a declared one."
				)
			else:
				var declaration: Variant = sub_ids[rid]
				if int(declaration["offset"]) > int(ref_data["offset"]):
					_add(
						"error",
						"sub-resource-used-before-declared",
						rel,
						ref_data["line"],
						(
							'SubResource("%s") is used before its [sub_resource] on line %s.'
							% [rid, str(declaration["line"])]
						),
						"Move that [sub_resource] block above the first place that uses it."
					)
		if sections[0]["tag"] == "gd_scene":
			_walk_scene(rel, true)

	# gdlint:disable=max-returns
	func _check_ext_resource(rel: String, section: Variant, attrs: Variant) -> void:
		var path := str(attrs["path"])
		var uid := str(attrs.get("uid", ""))
		var has_uid := uid.begins_with("uid://")
		var target := _uid_target(uid) if has_uid else ""
		var status := _resolve(path, rel.get_base_dir())
		if status["status"] == "unknown":
			return
		if not target.is_empty():
			if status["status"] == "ok" and status["actual"] == target:
				return
			if status["status"] == "ok":
				var actual := str(status["actual"])
				_add(
					"warning",
					"uid-path-mismatch",
					rel,
					section["line"],
					(
						(
							'ext_resource uid %s belongs to res://%s, but path="%s" names '
							+ "a different file. Godot loads res://%s."
						)
						% [uid, target, path, target]
					),
					(
						(
							'If res://%s is right, set path="res://%s". Otherwise set uid= '
							+ "to %s or delete the uid= attribute."
						)
						% [
							target,
							target,
							str(file_uid.get(actual, "the uid of the intended file"))
						]
					)
				)
			else:
				_add(
					"warning",
					"ext-resource-path-stale",
					rel,
					section["line"],
					(
						'path="%s" is out of date; Godot finds the file by uid at res://%s.'
						% [path, target]
					),
					(
						'Set path="res://%s" (the editor also fixes it when the scene is re-saved).'
						% target
					)
				)
			return
		if (
				has_uid
				and uid_index_incomplete
				and status["status"] in ["missing", "case"]
		):
				_add(
					"warning",
					"uid-index-incomplete",
					rel,
					section["line"],
					(
						'path="%s" could not be verified because a UID sidecar could not be read; '
						+ "uid %s may still identify the resource."
					)
					% [path, uid],
					(
						"Resolve the file-unreadable warning(s) and rerun the checker, or "
						+ "verify the UID in the Godot editor."
					)
				)
				return
		if status["status"] == "ok":
			if has_uid and status["actual"] != null:
				var actual := str(status["actual"])
				if _uid_sidecars_unreadable(actual):
					return
				if _uid_knowable(actual) or orphan_uids.has(uid):
					var actual_uid := str(file_uid.get(actual, ""))
					var orphan := str(orphan_uids.get(uid, ""))
					var fix: String
					if not orphan.is_empty():
						fix = (
							(
								"The uid is in the orphaned file %s; move it next to "
								+ "res://%s (as %s) or set uid= to the file's own uid."
							)
							% [orphan, actual, actual.get_file() + "." + orphan.get_extension()]
						)
					elif not actual_uid.is_empty():
						fix = 'Set uid="%s" (the uid of res://%s).' % [actual_uid, actual]
					else:
						fix = (
							"Delete the uid= attribute, or open the project in the Godot "
							+ "editor and re-save this file so it writes the correct uid."
						)
					_add(
						"warning",
						"ext-resource-uid-unknown",
						rel,
						section["line"],
						(
							'uid %s is not assigned to any file; Godot warns and falls back to path="%s".'
							% [uid, path]
						),
						fix
					)
			return
		if status["status"] == "case":
			_add(
				"error",
				"path-case-mismatch",
				rel,
				section["line"],
				(
					(
						'path="%s" differs in letter case from the file on disk '
						+ "(res://%s). It works on Windows/macOS but breaks on Linux and "
						+ "in exported games."
					)
					% [path, str(status["actual"])]
				),
				'Set path="res://%s".' % str(status["actual"])
			)
			return
		if status["status"] == "ignored":
			_add(
				"warning",
				"path-in-ignored-dir",
				rel,
				section["line"],
				(
					(
						'path="%s" points into a folder Godot does not scan (.gdignore, '
						+ "hidden or nested project); it is not imported or exported."
					)
					% path
				),
				"Move the file into a scanned folder, or remove the .gdignore file."
			)
			return
		var hint := ""
		if has_uid and orphan_uids.has(uid):
			hint = " Its uid is in the orphaned file %s." % str(orphan_uids[uid])
		var hidden: Array[String] = []
		if has_uid:
			for hidden_file: String in hidden_uid_files:
				if hidden_file.get_extension().to_lower() == path.get_extension().to_lower():
					hidden.append(hidden_file)
		if not hidden.is_empty():
			var listed := PackedStringArray()
			for index: int in range(mini(3, hidden.size())):
				listed.append("res://" + hidden[index])
			if hidden.size() > 3:
				listed.append("...")
			_add(
				"warning",
				"ext-resource-missing",
				rel,
				section["line"],
				(
					(
						'ext_resource path="%s" does not exist. Godot still loads it if '
						+ "uid %s belongs to one of the compressed binary files whose uid "
						+ "this tool cannot read (%s)."
					)
					% [path, uid, ", ".join(listed)]
				),
				(
					"If the Godot editor reports no missing dependency for this file, "
					+ "re-save it there to update path=. Otherwise: "
					+ _missing_fix(path, "path=")
				)
			)
			return
		_add(
			"error",
			"ext-resource-missing",
			rel,
			section["line"],
			(
				'ext_resource path="%s" does not exist%s; the resource fails to load.%s'
				% [
					path,
					" and uid %s matches no file" % uid if has_uid else "",
					hint,
				]
			),
			_missing_fix(path, "path=")
		)

	func _check_plain_path(
		rel: String,
		line: Variant,
		raw: String,
		base_dir: String,
		severity: String,
		code: String,
		what: String,
		case_severity: String = "error"
	) -> void:
		if raw.begins_with("uid://"):
			if not uid_to_files.has(raw):
				var hint := (
					" (it is in the orphaned file %s)" % str(orphan_uids[raw])
					if orphan_uids.has(raw)
					else ""
				)
				if not hidden_uid_files.is_empty() and hint.is_empty():
					_add(
						"warning",
						code,
						rel,
						line,
						(
							(
								"%s %s matches no file this tool can read; it may belong to "
								+ "one of the %d compressed binary files (.scn/.res) whose "
								+ "uid is unreadable."
							)
							% [what, raw, hidden_uid_files.size()]
						),
						(
							"Check in the Godot editor that this uid opens the intended "
							+ "file, or use the file's res:// path instead."
						)
					)
					return
				_add(
					severity,
					code,
					rel,
					line,
					"%s %s matches no file in the project%s." % [what, raw, hint],
					"Use the res:// path of the file, or the uid shown in the Godot editor for it."
				)
			return
		var status := _resolve(raw, base_dir)
		if status["status"] == "missing" and raw.get_file().contains(":"):
			raw = raw.rsplit(":", true, 1)[0]
			status = _resolve(raw, base_dir)
		if status["status"] in ["ok", "unknown"]:
			return
		if status["status"] == "case":
			_add(
				case_severity,
				"path-case-mismatch",
				rel,
				line,
				(
					(
						'%s "%s" differs in letter case from the file on disk '
						+ "(res://%s). It works on Windows/macOS but breaks on Linux "
						+ "and in exported games."
					)
					% [what, raw, str(status["actual"])]
				),
				'Use "res://%s".' % str(status["actual"])
			)
		elif status["status"] == "ignored":
			_add(
				"warning",
				"path-in-ignored-dir",
				rel,
				line,
				(
					'%s "%s" points into a folder Godot does not scan (.gdignore, hidden or nested project).'
					% [what, raw]
				),
				"Move the file into a scanned folder, or remove the .gdignore file."
			)
		else:
			_add(
				severity,
				code,
				rel,
				line,
				'%s "%s" does not exist.' % [what, raw],
				_missing_fix(raw, what)
			)

	func _check_project_file() -> void:
		var rel := "project.godot"
		files_checked += 1
		var text := _read_text(rel)
		if unreadable.has(rel):
			_add_unreadable(rel)
			return
		var section := ""
		var setting := ""
		var main_scene_seen := false
		var lines := text.split("\n", true)
		for line_index: int in range(lines.size()):
			var line := _strip_comment(lines[line_index], ";")
			var stripped := line.strip_edges()
			if _matches(r"^\[[A-Za-z0-9_./-]+\]$", stripped):
				section = stripped.substr(1, stripped.length() - 2)
				setting = ""
				continue
			if section == "locale":
				continue
			var assignment := _regex_search(r'^([A-Za-z0-9_./"-][^=]*?)=(.*)$', line)
			var key := ""
			var value := ""
			if (
				assignment != null
				and not line.begins_with('"')
				and not line.begins_with(" ")
				and not line.begins_with("\t")
			):
				key = assignment.get_string(1).strip_edges()
				value = assignment.get_string(2).strip_edges()
				setting = section + "/" + key if not section.is_empty() else key
			var string_value := (
				_regex_search(r'^"((?:[^"\\]|\\.)*)"$', value) if not key.is_empty() else null
			)
			var line_number := line_index + 1
			if section == "application" and _matches(r"^run/main_scene(\.[\w.]+)?$", key):
				var scene := _unescape(string_value.get_string(1)) if string_value != null else ""
				if key == "run/main_scene" and not scene.is_empty():
					main_scene_seen = true
				if not scene.is_empty():
					_check_plain_path(
						rel,
						line_number,
						scene,
						"",
						"error",
						"main-scene-missing",
						"application/" + key
					)
				continue
			if section == "autoload" and not key.is_empty():
				if string_value != null:
					var target := _unescape(string_value.get_string(1)).trim_prefix("*")
					_check_plain_path(
						rel, line_number, target, "", "error", "autoload-missing", "autoload " + key
					)
				continue
			if string_value != null and string_value.get_string(1).begins_with("uid://"):
				_check_plain_path(
					rel,
					line_number,
					_unescape(string_value.get_string(1)),
					"",
					"warning",
					"project-path-missing",
					"setting " + setting
				)
				continue
			var project_strings := RegEx.new()
			project_strings.compile(r'"((?:res|uid)://(?:[^"\\]|\\.)*)"')
			for match_value: RegExMatch in project_strings.search_all(line):
				var raw := _unescape(match_value.get_string(1))
				if raw.begins_with("res://"):
					if (
						setting == "editor_plugins/enabled"
						and raw in EXPLICIT_VENDOR_PLUGIN_PATHS
						and _resolve(raw)["status"] == "ignored"
					):
						continue
					_check_plain_path(
						rel,
						line_number,
						raw,
						"",
						"warning",
						"project-path-missing",
						"setting " + setting,
						"warning"
					)
		if not main_scene_seen:
			_add(
				"warning",
				"main-scene-not-set",
				rel,
				null,
				"application/run/main_scene is not set; the exported game has no scene to start.",
				(
					"Set it in Project Settings > Application > Run > Main Scene "
					+ '(run/main_scene="res://main.tscn" under [application]).'
				)
			)

	func _check_script(rel: String) -> void:
		files_checked += 1
		var text := _read_text(rel)
		if unreadable.has(rel):
			_add_unreadable(rel)
			return
		var source := _scan_script_source(text)
		var code := str(source["code"])
		var string_literals: Array[Dictionary] = source["strings"]
		for literal: Dictionary in string_literals:
			var path := str(literal["value"])
			if not path.begins_with("res://") and not path.begins_with("uid://"):
				continue
			var prefix := code.substr(0, int(literal["offset"]))
			var call_match := _regex_search(
				r"\b(preload|load|load_threaded_request|change_scene_to_file)\s*\(\s*$",
				prefix
			)
			if call_match != null:
				_check_plain_path(
					rel,
					int(literal["line"]),
					path,
					rel.get_base_dir(),
					"warning",
					"script-path-missing",
					call_match.get_string(1) + "()"
				)
				continue
			var line_start := prefix.rfind("\n") + 1
			if _matches(r"^\s*extends\s*$", prefix.substr(line_start)):
				_check_plain_path(
					rel,
					int(literal["line"]),
					path,
					rel.get_base_dir(),
					"warning",
					"script-path-missing",
					"extends"
				)

	func _scan_script_source(text: String) -> Dictionary[String, Variant]:
		var code_parts := PackedStringArray()
		var strings: Array[Dictionary] = []
		var position := 0
		var plain_start := 0
		var line := 1
		while position < text.length():
			var char := text[position]
			if char == "#":
				code_parts.append(text.substr(plain_start, position - plain_start))
				var comment_end := text.find("\n", position)
				if comment_end == -1:
					comment_end = text.length()
				code_parts.append(
					_blank_script_segment(text.substr(position, comment_end - position))
				)
				position = comment_end
				plain_start = position
				continue
			if char in ["'", '"']:
				code_parts.append(text.substr(plain_start, position - plain_start))
				var parsed_string := _parse_script_string(text, position)
				var string_end := int(parsed_string["end"])
				var token := text.substr(position, string_end - position)
				if bool(parsed_string["closed"]):
					strings.append(
						{
							"value": parsed_string["value"],
							"offset": position,
							"line": line,
						}
					)
				code_parts.append(_blank_script_segment(token))
				line += token.count("\n")
				position = string_end
				plain_start = position
				continue
			if char == "\n":
				line += 1
			position += 1
		code_parts.append(text.substr(plain_start))
		return {"code": "".join(code_parts), "strings": strings}

	func _parse_script_string(text: String, start: int) -> Dictionary[String, Variant]:
		var quote := text[start]
		var delimiter := quote
		if text.substr(start, 3) == quote + quote + quote:
			delimiter = quote + quote + quote
		var value_start := start + delimiter.length()
		var position := value_start
		while position < text.length():
			if text.substr(position, delimiter.length()) == delimiter:
				return {
					"end": position + delimiter.length(),
					"value": text.substr(value_start, position - value_start),
					"closed": true,
				}
			if text[position] == "\\" and position + 1 < text.length():
				position += 2
			else:
				position += 1
		return {"end": text.length(), "value": "", "closed": false}

	func _blank_script_segment(segment: String) -> String:
		var blank_lines := PackedStringArray()
		for line_text: String in segment.split("\n", true):
			blank_lines.append(" ".repeat(line_text.length()))
		return "\n".join(blank_lines)

	func _strip_comment(code_line: String, comment_marker: String = "#") -> String:
		var quote := ""
		var index := 0
		while index < code_line.length():
			var char := code_line[index]
			if not quote.is_empty():
				if char == "\\":
					index += 1
				elif char == quote:
					quote = ""
			elif char in ['"', "'"]:
				quote = char
			elif char == comment_marker:
				return code_line.substr(0, index)
			index += 1
		return code_line

	func _read_project_settings() -> void:
		var text := _read_text("project.godot")
		if _matches(r"(?m)^config/use_hidden_project_data_directory\s*=\s*false\s*$", text):
			data_dir = "godot"

	func _matches(pattern: String, value: String) -> bool:
		return _regex_search(pattern, value) != null


func _initialize() -> void:
	var exit_code := _run_cli(OS.get_cmdline_user_args())
	quit(exit_code)


# Argument errors exit immediately so invalid combinations never reach the checker.
# gdlint:disable=max-returns
func _run_cli(arguments: PackedStringArray) -> int:
	if "--help" in arguments or "-h" in arguments:
		print(_help_text())
		return 0
	var show_json := false
	var strict := false
	var max_issues := 50
	var project_arg := ""
	var has_project_arg := false
	var index := 0
	while index < arguments.size():
		var argument := arguments[index]
		if argument in ["-h", "--help"]:
			print(_help_text())
			return 0
		if argument == "--json":
			show_json = true
		elif argument == "--strict":
			strict = true
		elif argument == "--max-issues":
			index += 1
			if index >= arguments.size() or not arguments[index].is_valid_int():
				return _usage_error("argument --max-issues: expected an integer")
			max_issues = int(arguments[index])
		elif argument.begins_with("--max-issues="):
			var value := argument.substr("--max-issues=".length())
			if not value.is_valid_int():
				return _usage_error("argument --max-issues: expected an integer")
			max_issues = int(value)
		elif argument.begins_with("-"):
			return _usage_error("unrecognized arguments: %s" % argument)
		elif has_project_arg:
			return _usage_error("unrecognized arguments: %s" % argument)
		else:
			project_arg = argument
			has_project_arg = true
		index += 1
	if max_issues < 0:
		return _usage_error("--max-issues must be 0 or more")
	if project_arg.is_empty():
		project_arg = "."
	if project_arg.begins_with("~/"):
		project_arg = OS.get_environment("HOME").path_join(project_arg.substr(2))
	var project_root := project_arg
	if not project_root.is_absolute_path():
		var current_directory := DirAccess.open(".")
		if current_directory != null:
			project_root = current_directory.get_current_dir().path_join(project_root)
	project_root = project_root.simplify_path()
	if not DirAccess.dir_exists_absolute(project_root):
		printerr("error: %s is not a folder" % project_arg)
		return 2
	if not FileAccess.file_exists(project_root.path_join("project.godot")):
		printerr("error: %s is not a Godot project (no project.godot found there)" % project_arg)
		return 2
	var checker := Checker.new(project_root)
	checker.run()
	var result := checker.report(max_issues)
	if show_json:
		print(JSON.stringify(result, "  ", false))
	else:
		for issue: Dictionary in checker.ordered_issues(max_issues):
			var line: Variant = issue["line"]
			var where := (
				"%s:%s" % [issue["file"], str(line)]
				if line != null and int(line) != 0
				else str(issue["file"])
			)
			print("%s %s: %s" % [str(issue["severity"]).to_upper(), where, str(issue["message"])])
			print("  fix: %s" % str(issue["fix"]))
		if bool(result["truncated"]):
			var total := int(result["error_count"]) + int(result["warning_count"])
			var shown := checker.ordered_issues(max_issues).size()
			print("... and %d more" % (total - shown))
		print(
			(
				"Summary: %d errors, %d warnings in %d files checked"
				% [
					int(result["error_count"]),
					int(result["warning_count"]),
					int(result["files_checked"])
				]
			)
		)
	if checker.has_errors() or (strict and checker.has_warnings()):
		return 1
	return 0


func _usage_error(message: String) -> int:
	printerr(_usage_text())
	printerr("check_godot_project.gd: error: %s" % message)
	return 2


func _usage_text() -> String:
	return "usage: check_godot_project.gd [-h] [--json] [--strict] [--max-issues N] [PROJECT_DIR]"


func _help_text() -> String:
	return (
		"""Read-only check of a Godot 4.7 project for broken references.

Checks missing or wrong-case res:// paths, uids, undeclared resource ids,
scene trees and signal connections, project settings, and literal GDScript paths.
Folders beyond the 128-level scan limit are reported as unchecked.

%s

Run with the pinned Godot binary:
  godot --headless --no-header --path PROJECT_DIR --script CHECKER_GD -- PROJECT_DIR --json

PROJECT_DIR              folder containing project.godot (default: current folder)
--json                   print one JSON object instead of text
--strict                 exit 1 when warnings are present too
--max-issues N           print at most N issues, errors first (default: 50; 0 = no limit)

exit codes: 0 no errors, 1 errors found (or warnings with --strict),
2 usage problem or no project.godot found."""
		% _usage_text()
	)
