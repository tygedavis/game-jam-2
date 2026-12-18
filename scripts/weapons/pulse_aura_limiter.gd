class_name PulseAuraLimiter
extends WeaponLimiter
## A limiter with two firing rules, switched by an upgrade (#149). Off, it is a cooldown: one shot
## every `interval` seconds while fire is held (the sonic cannon's pulse). With `aura` on, it is a
## fuel meter: fires every frame while held, draining fuel and recharging when idle (the Path of
## the Discordant). It wraps a CooldownLimiter and a FuelLimiter, so both rules stay in one place.

## Whether the fuel rule is in force instead of the cooldown.
@export var aura := false
## Seconds between shots, while `aura` is off.
@export var interval := 3.0
## Seconds of continuous fire from a full tank, while `aura` is on.
@export var capacity := 3.0
## Fuel spent per second of firing, while `aura` is on.
@export var drain_per_second := 1.0
## Fuel regained per second while not firing, while `aura` is on.
@export var recharge_per_second := 0.5
## Fraction of the tank that must be recovered after running dry before firing resumes.
@export_range(0.0, 1.0) var resume_fraction := 0.25

var _cooldown := CooldownLimiter.new()
var _fuel := FuelLimiter.new()


func update(delta: float, wants_fire: bool) -> bool:
	_sync()
	return _fuel.update(delta, wants_fire) if aura else _cooldown.update(delta, wants_fire)


func fraction() -> float:
	_sync()
	return _fuel.fraction() if aura else _cooldown.fraction()


func _sync() -> void:
	_cooldown.interval = interval
	_fuel.capacity = capacity
	_fuel.drain_per_second = drain_per_second
	_fuel.recharge_per_second = recharge_per_second
	_fuel.resume_fraction = resume_fraction
