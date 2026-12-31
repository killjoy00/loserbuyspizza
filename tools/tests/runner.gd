extends Node
## Runs one test script from this folder. run.sh runs them all; for a single one:
## godot --headless --path . res://tools/tests/runner.tscn -- leaving 7


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var test: Node = load("res://tools/tests/%s.gd" % args[0]).new()
	add_child(test)
	await test.run(args.slice(1))
	print("%s %s: %d checks, %d failed" % ["FAIL" if test.failures else "ok  ", " ".join(args), test.checks, test.failures])
	get_tree().quit(1 if test.failures else 0)
