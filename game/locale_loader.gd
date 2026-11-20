class_name LocaleLoader
extends RefCounted
## Loads the shipped translation catalogs.


## Source locale; always available with no translation file.
const SOURCE_LOCALE := "en"
## Sample second locale proving the pipeline end to end.
const POLISH_LOCALE := "pl"
## Per-locale key for the picker endonym inside LOCALES.
const LOCALE_KEY_DISPLAY := "display"
## Per-locale key for the catalog path inside LOCALES.
const LOCALE_KEY_PATH := "path"
## Add each locale's display name and catalog path here.
const LOCALES := {
	SOURCE_LOCALE: {LOCALE_KEY_DISPLAY: "English", LOCALE_KEY_PATH: ""},
	POLISH_LOCALE: {LOCALE_KEY_DISPLAY: "Polski", LOCALE_KEY_PATH: "res://i18n/game_pl.po"},
}


## Catalog paths already registered with TranslationServer.
static var _loaded_paths: Dictionary[String, bool] = {}


## Clears translations and the cache, then restores source English.
static func reset_test_state() -> void:
	TranslationServer.clear()
	_loaded_paths.clear()
	apply_locale(SOURCE_LOCALE)


## Every locale the game can apply, source first.
static func supported_locales() -> Array[String]:
	var locale_codes: Array[String] = []
	for locale_code: String in LOCALES:
		locale_codes.append(locale_code)
	return locale_codes


## Display name for one locale; unknown codes show themselves.
static func display_name(locale_code: String) -> String:
	return _locale_field(locale_code, LOCALE_KEY_DISPLAY, locale_code)


## Matches an exact locale or language prefix, ignoring case.
static func match_supported(locale_code: String) -> String:
	var lowered_code := locale_code.to_lower()
	if LOCALES.has(lowered_code):
		return lowered_code
	var base_code := lowered_code.split("_")[0].split("-")[0]
	if LOCALES.has(base_code):
		return base_code
	return ""


## Applies a supported locale, falling back to source English.
static func apply_locale(locale_code: String) -> void:
	var resolved_code := match_supported(locale_code)
	if resolved_code.is_empty():
		resolved_code = SOURCE_LOCALE
	var translation_path := _translation_path(resolved_code)
	if translation_path.is_empty():
		TranslationServer.set_locale(SOURCE_LOCALE)
		return
	if not _loaded_paths.get(translation_path, false):
		var translation := load_catalog(translation_path)
		if translation == null:
			TranslationServer.set_locale(SOURCE_LOCALE)
			return
		TranslationServer.add_translation(translation)
		_loaded_paths[translation_path] = true
	TranslationServer.set_locale(resolved_code)


## Loads a catalog by path, returning null when it is missing.
static func load_catalog(translation_path: String) -> Translation:
	if translation_path.is_empty() or not ResourceLoader.exists(translation_path):
		return null
	return load(translation_path) as Translation


## Applies the OS language when supported, otherwise source English.
static func apply_os_locale() -> void:
	apply_locale(OS.get_locale_language())


## Catalog path for one locale, empty when the locale has no catalog.
static func _translation_path(locale_code: String) -> String:
	return _locale_field(locale_code, LOCALE_KEY_PATH, "")


## Reads one per-locale table field; unknown locales and missing
## fields fall back instead of failing.
static func _locale_field(locale_code: String, field_key: String, fallback_value: String) -> String:
	var locale_data := LOCALES.get(locale_code, {}) as Dictionary
	return str(locale_data.get(field_key, fallback_value))
