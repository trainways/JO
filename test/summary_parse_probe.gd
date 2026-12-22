extends SceneTree

## Summary-parse probe: AiInterface._extract_json_object must find the
## {title, description} object even when a reasoning model prepends a preamble
## ("Generating Conversation Metadata…") — the bug that put that preamble into
## the conversation title.

const AiInterface := preload("res://scripts/ai_interface.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 7

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== summary parse probe ==")
	_test()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== summary parse probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test() -> void:
	var pure := AiInterface._extract_json_object("{\"title\": \"T\", \"description\": \"D\"}")
	_check(pure is Dictionary and String(pure.get("title", "")) == "T", "pure JSON parsed")
	var preamble := AiInterface._extract_json_object("Generating Conversation Metadata\n{\"title\": \"Merry Christmas\", \"description\": \"D\"}")
	_check(preamble is Dictionary and String(preamble.get("title", "")) == "Merry Christmas", "preamble before JSON — JSON still found")
	var prose := AiInterface._extract_json_object("**Title:** T\n**Description:** D")
	_check(prose == null, "plain prose (no braces) -> null")
	var status := AiInterface._extract_json_object("Generating Conversation Metadata")
	_check(status == null, "status line only -> null")
	var nested := AiInterface._extract_json_object("{\"title\": \"T\", \"about\": \"code { x } here\"}")
	_check(nested is Dictionary and String(nested.get("about", "")) == "code { x } here", "braces inside a string value are ignored")
	var brace_in_str := AiInterface._extract_json_object("{\"title\": \"a}b\"}")
	_check(brace_in_str is Dictionary and String(brace_in_str.get("title", "")) == "a}b", "closing brace inside a string is not the end")
	var trailing := AiInterface._extract_json_object("{\"title\": \"T\"}\nHope this helps!")
	_check(trailing is Dictionary and String(trailing.get("title", "")) == "T", "trailing prose after JSON ignored")