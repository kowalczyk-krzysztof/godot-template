class_name LocalizationTest
extends GameSuite
## Localization suite: proves the loader lists supported locales, falls
## back to source English, and applies the OS language.


func test_lists_supported_locales() -> void:
	# Source English plus the sample Polish catalog.
	var locales := LocaleLoader.supported_locales()
	assert_bool(locales.has(LocaleLoader.SOURCE_LOCALE)).is_true()
	assert_bool(locales.has(LocaleLoader.POLISH_LOCALE)).is_true()


func test_falls_back_to_source_for_unknown_locales() -> void:
	# An unshipped locale restores English instead of failing.
	LocaleLoader.apply_locale("xx")
	assert_str(TranslationServer.get_locale()).is_equal(LocaleLoader.SOURCE_LOCALE)


func test_match_supported_ignores_case() -> void:
	# Upper- and mixed-case tags resolve to the shipped lowercase code.
	assert_str(LocaleLoader.match_supported("PL")).is_equal(LocaleLoader.POLISH_LOCALE)
	assert_str(LocaleLoader.match_supported("pl_PL")).is_equal(LocaleLoader.POLISH_LOCALE)
	LocaleLoader.apply_locale("PL")
	assert_str(TranslationServer.get_locale()).is_equal(LocaleLoader.POLISH_LOCALE)


func test_os_locale_applies_when_supported_else_source() -> void:
	# The OS language applies when shipped, else source English stands.
	LocaleLoader.apply_os_locale()
	var os_language := OS.get_locale_language()
	var expected_locale := LocaleLoader.match_supported(os_language)
	if expected_locale.is_empty():
		expected_locale = LocaleLoader.SOURCE_LOCALE
	assert_str(TranslationServer.get_locale()).is_equal(expected_locale)
