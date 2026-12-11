extends SceneTree
## Headless tests for the dev save sandbox in Save: nothing is written while it is on, and leaving
## it restores the real wallet and shop unlocks.
## Run: godot --headless --path . --script tests/save_sandbox_test.gd

const TEST_PATH := "user://save_sandbox_test.json"

var _failed := false


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


## A Save with real state (money 50) already written to TEST_PATH.
func _real_save() -> Node:
	var s = load("res://scripts/save.gd").new()
	s.path = TEST_PATH
	s.money = 50
	s.unlocked = ["weapon/bomb"]
	s.save_game()
	return s


func _init() -> void:
	_cleanup()
	test_enter_gives_big_wallet_and_exit_restores()
	test_nothing_written_while_sandboxed()
	test_enter_twice_keeps_original_snapshot()
	test_exit_without_enter_is_harmless()
	_cleanup()
	quit(1 if _failed else 0)


func test_enter_gives_big_wallet_and_exit_restores() -> void:
	var s = _real_save()
	s.enter_sandbox()
	_check("enter: sandbox flag set", s.sandbox)
	_check("enter: wallet is the sandbox amount", s.money == s.SANDBOX_MONEY)
	s.exit_sandbox()
	_check("exit: flag cleared", not s.sandbox)
	_check("exit: money restored", s.money == 50)
	_check("exit: unlocks restored", s.unlocked == ["weapon/bomb"])
	s.free()


func test_nothing_written_while_sandboxed() -> void:
	var s = _real_save()
	var before := FileAccess.get_file_as_string(TEST_PATH)
	s.enter_sandbox()
	var turret: WeaponDef = load("res://data/weapons/turret.tres")
	_check("sandbox: can buy an unlock with the big wallet", s.unlock(turret) and s.is_unlocked(turret))
	s.bank(10)
	_check("sandbox: banking took effect in memory", s.money == s.SANDBOX_MONEY - turret.unlock_cost + 10)
	_check("sandbox: file is byte-identical after buying and banking",
		FileAccess.get_file_as_string(TEST_PATH) == before)
	s.exit_sandbox()
	_check("exit: banked money is gone", s.money == 50)
	_check("exit: sandbox purchase is gone", not s.is_unlocked(turret))
	_check("exit: file still unchanged", FileAccess.get_file_as_string(TEST_PATH) == before)
	s.free()


func test_enter_twice_keeps_original_snapshot() -> void:
	var s = _real_save()
	s.enter_sandbox()
	s.money = 5 # a purchase inside the sandbox
	s.enter_sandbox() # must not snapshot the sandbox state
	s.exit_sandbox()
	_check("twice: still restores the real money", s.money == 50)
	s.free()


func test_exit_without_enter_is_harmless() -> void:
	var s = _real_save()
	s.exit_sandbox()
	_check("exit alone: state unchanged", s.money == 50)
	_check("exit alone: not sandboxed", not s.sandbox)
	s.free()
