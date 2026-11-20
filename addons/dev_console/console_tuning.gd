class_name ConsoleTuning
extends RefCounted
## Tuning for the portable debug-builds-only console ([Console]). Every fixed value the
## console shows or connects lives here; edit values here rather than in the logic.

## The ` key toggles the console.
const DEFAULT_TOGGLE_KEY: Key = KEY_QUOTELEFT
## InputMap action the console ensures and reads.
const TOGGLE_ACTION := &"console_toggle"
## Above game UI layers.
const LAYER := 100
## Message blocks kept; oldest removed first.
const MAX_MESSAGES := 50
## Longest single rendered line kept.
const MAX_LINE_LEN := 256
## Left, top, right, bottom under the bottom-left anchor. The scene bakes
## the same numbers as placeholders; _ready reapplies these over it.
const DEFAULT_PANEL_OFFSETS := Vector4(16.0, -261.0, 520.0, -16.0)
## Pixels between the history scroll and the input.
const VBOX_SEPARATION := 4
## Built-in command that empties the history.
const CLEAR_COMMAND := "/clear"
## Description shown for the built-in command in autocomplete rows.
const CLEAR_DESCRIPTION := "Empties the message history"
## Deepest completion depth rendered; top-level commands sit at depth 0,
## so three-parameter chains (depth 3) render with room to spare.
const SUGGEST_MAX_DEPTH := 4
## Most completion rows rendered; depth-first order wins past this cap.
const SUGGEST_MAX_ROWS := 32
## Share of the panel the completion list takes against the history scroll.
const SUGGEST_STRETCH_RATIO := 2.0
## ScrollContainer has no scroll_to_bottom(); a huge value stops at the bottom.
const SCROLL_BOTTOM := 1 << 30
## Frames the scroll settles wait before moving the scroller: the first
## lays out grown content and the second settles the limit.
const SETTLE_FRAMES := 2
## Submitted commands kept for UP/DOWN recall.
const HISTORY_LIMIT := 100
## Holds Time.get_time_string_from_system, so HH:MM:SS.
const TIMESTAMP_FORMAT := "[%s]"
## Suggest-row indent per nesting depth.
const SUGGEST_INDENT := "  "
## Marker before a selected top-level row.
const SUGGEST_MARKER_SELECTED := "> "
## Blank slot before an unselected top-level row.
const SUGGEST_MARKER_UNSELECTED := "  "
## Marker before a selected nested row.
const SUGGEST_CHILD_MARKER_SELECTED := "↳ "
## Blank slot before an unselected nested row.
const SUGGEST_CHILD_MARKER_UNSELECTED := "    "
## Pretty-print indent per pair line.
const PRETTY_INDENT := "  "
## Section name for lines without a leading tag.
const PRETTY_MISC_SECTION := "misc"
## Suffix after every pretty section name.
const PRETTY_SECTION_SUFFIX := ":"

## Modern Midnight, Frosted Glass Chat Theme
const MESSAGE_TINT_A := Color(0.055, 0.075, 0.11, 0.78)
## Second alternating message tint.
const MESSAGE_TINT_B := Color(0.12, 0.16, 0.23, 0.78)

## Stacked rows with no gaps.
const MESSAGE_SEPARATION := 0

## Horizontal message padding.
const MESSAGE_MARGIN_X := 10.0
## Vertical message padding.
const MESSAGE_MARGIN_Y := 6.0

## Soft rounded corners.
const MESSAGE_CORNER_RADIUS := 7

## Muted steel-blue timestamps.
const TIMESTAMP_COLOR := Color(0.55, 0.66, 0.82, 1.0)

## Crisp near-white commands.
const COMMAND_COLOR := Color(0.93, 0.96, 1.0, 1.0)

## Frosted grey-blue output.
const OUTPUT_COLOR := Color(0.76, 0.82, 0.91, 1.0)

## Selected completion name plus the handler output tones. Outputs opt
## in with a leading ok:, warn:, or err: marker; anything else stays
## in the output color. The console never removes markers, only tints them.
const ACCENT_COLOR := Color(0.40, 0.62, 0.91, 1.0)
## Success tint for ok: marked lines.
const SUCCESS_COLOR := Color(0.42, 0.82, 0.68, 1.0)
## Warning tint for warn: marked lines.
const WARNING_COLOR := Color(0.96, 0.72, 0.40, 1.0)
## Error tint for err: marked lines.
const ERROR_COLOR := Color(0.95, 0.43, 0.48, 1.0)

## Shared chat surface: the panel, the scrolls, and the input wear it
## with a hairline divider edge. The input focus ring swaps the divider
## edge for the timestamp tone while the input holds focus.
const CHAT_BACKGROUND := Color(0.045, 0.06, 0.09, 1.0)
## Hairline divider edge tint.
const DIVIDER_COLOR := Color(0.35, 0.45, 0.59, 0.22)
## Hairline edge width for chat and input styles.
const HAIRLINE_WIDTH := 1


## Clips one rendered line to the shared history limit.
static func clip_line(raw_text: String) -> String:
	return raw_text.left(MAX_LINE_LEN)
