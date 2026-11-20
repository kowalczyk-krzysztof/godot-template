---
name: godot-i18n
description: >
  Localize a Godot 4.7 game through the template pipeline: source-English
  tr() strings with a .pot template, per-locale .po catalogs, and
  LocaleLoader (LOCALES table, endonyms, fallback, OS locale). Use when
  adding UI copy, adding a locale, or fixing missing translations.
---

# Godot i18n (4.x)

Ship every user-facing string in every supported locale: source English lives in code and scene text, `tr()` looks it up at runtime, one `.po` catalog per added locale carries the translations, and `LocaleLoader` applies locales without project settings. Targets **Godot 4.7**. Prerequisites: a Godot 4.7 project; the examples use this template's `game/locale_loader.gd` and `i18n/` catalogs.

## When to use

- Use when adding or changing user-facing copy, adding a locale, wiring a language picker, or debugging strings that stay English.
- Use when translations work in the editor but not in an export (catalog excluded or never registered).

**When *not* to use:** theme, layout, and fonts → `godot-ui-control`; plural and gender rules beyond catalog entries happen in game code on top of these catalogs.

## Core workflow

1. **Write source English once**, in an `@export String` default (kept on one line so the coverage check can find it) or scene text, and pass it through `tr()` at build time.
2. **Add the literal to `i18n/game.pot`** beside the code change; the template and the sources must agree in both directions.
3. **Translate by copying the template**: `i18n/game.pot` to `i18n/game_<code>.po`, filling `msgstr` per entry; never edit `msgid`.
4. **Register the locale** with one `LOCALES` entry (code const, native endonym, catalog path) in `game/locale_loader.gd`.
5. **Apply at boot and on settings change** with `LocaleLoader.apply_locale(code)`; unknown codes fall back to source English.
6. **Refresh visible strings** on `NOTIFICATION_TRANSLATION_CHANGED`, re-resolving every translated label like the settings and modal shells do.

## Patterns

### 1. Translatable export default plus template entry

```gdscript
@export var panel_title: String = "Settings"   # one line: the coverage check reads it

func _ready() -> void:
    title_label.text = tr(panel_title)
```

```po
msgid "Settings"
msgstr ""
```

### 2. Registering a locale

```gdscript
const FRENCH_LOCALE := "fr"
const LOCALES := {
    SOURCE_LOCALE: {LOCALE_KEY_DISPLAY: "English", LOCALE_KEY_PATH: ""},
    FRENCH_LOCALE: {LOCALE_KEY_DISPLAY: "Français", LOCALE_KEY_PATH: "res://i18n/game_fr.po"},
}
```

Source English ships no file (empty path); endonyms stay untranslated so every UI locale shows the same native names.

### 3. Applying with fallback

```gdscript
func _ready() -> void:
    LocaleLoader.apply_os_locale()   # OS language when supported, else English

func _on_language_picked(locale_code: String) -> void:
    LocaleLoader.apply_locale(locale_code)   # unknown codes fall back to English
```

### 4. Language picker rows

```gdscript
for locale_code in LocaleLoader.supported_locales():
    picker.add_item(LocaleLoader.display_name(locale_code))   # native endonym
```

### 5. Refreshing labels when the locale changes

```gdscript
func _notification(what: int) -> void:
    if what != NOTIFICATION_TRANSLATION_CHANGED:
        return
    title_label.text = tr(panel_title)   # re-resolve every translated string
```

## Pitfalls

- **Translated string never appears in-game** → the literal is missing from `i18n/game.pot`, or the running locale's `.po` has an empty `msgstr`: `tr()` returns the source text silently.
- **Multiline `@export String` default** → the coverage extractor only reads single-line defaults, so the string silently skips parity; keep defaults on one line.
- **Endonyms run through `tr()`** → picker names shift per UI locale; endonyms stay literal, never enter the template.
- **`.po` added but locale missing** → the `LOCALES` table has no entry (or the path is wrong): the catalog is never registered and the locale falls back to English.
- **`game.pot` shipped in the export** → the template is a source artifact; exclude it while `.po` catalogs ship.
- **Stale strings after switching locale** → labels built once keep their old text; refresh them on `NOTIFICATION_TRANSLATION_CHANGED`.
- **Locale leaking between tests** → reset through `LocaleLoader.reset_test_state()` (the suite base calls it), which clears registrations and restores source English.

## Related skills

- `godot-ui-control` — the labels, pickers, and modals that display translated strings.
- `godot-export` — keeping the template out of export presets while catalogs ship.
