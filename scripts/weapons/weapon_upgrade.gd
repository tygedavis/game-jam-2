class_name WeaponUpgrade
extends Resource
## One upgrade for a secondary weapon, found in a chest during a run (#59). It changes the
## equipped Weapon's own behavior/limiter values for this run only, never the shared WeaponDef.

@export var display_name := "Upgrade"
@export_multiline var description := ""
## How many times it can be taken in one run. 1 means once.
@export var max_stacks := 1
@export var changes: Array[WeaponStatChange] = []
