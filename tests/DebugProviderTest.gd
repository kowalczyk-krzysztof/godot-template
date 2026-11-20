class_name DebugProviderTest
extends GameSuite
## Debug-provider suite: verifies valid and invalid sampler output.


## Sample debug row; DebugProvider calls it at dump time.
func probe_sampler() -> Dictionary[String, Variant]:
	return {"seed": 7}


## Non-Dictionary sampler result for the dump test.
func _list_sampler() -> Array[int]:
	return [1]


## Null sampler result for the dump test.
func _null_sampler() -> void:
	pass


## Sampler containing Unicode whitespace that must flatten to one token.
func _unicode_whitespace_sampler() -> Dictionary[String, Variant]:
	return {"key\u2003part": "one\u2009two\u202fthree\u3000four\u0085five"}


func test_debug_dump_flattens_values_and_lists_err_lines() -> void:
	DebugProvider.register_section("probe", probe_sampler)
	DebugProvider.register_section("broken", Callable())
	DebugProvider.register_section("listy", _list_sampler)
	DebugProvider.register_section("nullish", _null_sampler)
	DebugProvider.register_section("probe\u2003section", _unicode_whitespace_sampler)
	var dump_lines := DebugProvider.collect_lines()
	assert_that(dump_lines.size()).is_equal(6)
	assert_bool(dump_lines[1].begins_with("probe")).is_true()
	assert_bool(dump_lines[1].contains("seed=")).is_true()
	assert_bool(dump_lines[2].contains("err=")).is_true()
	assert_bool(dump_lines[3].contains("err=")).is_true()
	assert_bool(dump_lines[4].contains("err=")).is_true()
	assert_that(dump_lines[5]).is_equal("probe_section key_part=one_two_three_four_five")
