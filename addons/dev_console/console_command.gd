class_name ConsoleCommand
extends RefCounted
## One named command for [Console.register_console]. The handler takes the
## split command parts and returns the output lines shown under the command.

## Dictionary key a handler returns to surface an inline failure.
const ERROR_KEY := "err"

## Slash name the console matches against, without surrounding text.
var command_name: String = ""
## One-line help shown beside the name in completions.
var description: String = ""
## Takes the split command parts and returns the output lines to render. A
## Dictionary with an ERROR_KEY entry shows that failure in place.
var handler: Callable = Callable()
## Child commands shown nested under this one in autocomplete, oldest first.
## A child name holds its full invocation text (for example "/event gold"):
## confirming a parent opens its first child, a leaf sends its text
## as if typed, while command lookup still matches the parent.
## Empty for leaf commands like /clear.
var children: Array[ConsoleCommand] = []
## Pretty rendering: the console expands the flat key=value handler lines
## into grouped indented sections for display. Set it only for output
## that reads better grouped; other commands render their lines as returned.
var pretty_print: bool = false


## Builds a command record with its name, description, handler, and children.
## Duplicates the child list so later edits to the passed array never reach the record.
static func make(
	command_name_value: String,
	description_value: String,
	handler_value: Callable,
	pretty_print_value: bool = false,
	child_values: Array[ConsoleCommand] = []
) -> ConsoleCommand:
	var built_command := ConsoleCommand.new()
	built_command.command_name = command_name_value
	built_command.description = description_value
	built_command.handler = handler_value
	built_command.pretty_print = pretty_print_value
	built_command.children = child_values.duplicate()
	return built_command


## True when the split parts hold no trailing arguments past the command
## name, so leaf handlers share one argument-count check instead of copying it.
static func takes_no_arguments(command_parts: PackedStringArray) -> bool:
	return command_parts.size() == 1
