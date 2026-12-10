class_name WeaponStatChange
extends Resource
## One change a WeaponUpgrade makes to an equipped weapon's tuning: a property on its behavior or
## its limiter (the @export names in the behavior/limiter script, e.g. "range_px").

const TARGET_BEHAVIOR := 0
const TARGET_LIMITER := 1

## PERCENT adds `value` as a fraction of the base value (0.05 = +5%); stacks add up, not compound,
## like upgrade items. ADD adds `value` per stack. SET replaces the value (a bool property is set
## to `value != 0`).
const OP_PERCENT := 0
const OP_ADD := 1
const OP_SET := 2

@export_enum("behavior", "limiter") var target := TARGET_BEHAVIOR
@export var property := ""
@export_enum("percent", "add", "set") var operation := OP_PERCENT
@export var value := 0.0
