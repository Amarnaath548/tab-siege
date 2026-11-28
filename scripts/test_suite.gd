# Compatibility entry point so both documented commands work:
#   godot --headless --script res://test_suite.gd
#   godot --headless --script res://scripts/test_suite.gd
# The full suite lives at the project root; this script simply inherits it.
extends "res://test_suite.gd"
