class_name UpgradePath
extends Resource
## One of a secondary weapon's upgrade paths (#59), e.g. the flamethrower's Path of the Dragon.
## Picking the path gives its entering upgrade; later upgrades are drawn at random from its pool.

@export var display_name := "Path"
@export_multiline var description := ""
## Given once, when the path is chosen.
@export var entering: WeaponUpgrade
## What later upgrades are drawn from. Each entry's max_stacks caps how often it can come up.
@export var pool: Array[WeaponUpgrade] = []
