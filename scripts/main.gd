extends Node2D
## Boots straight into a run (see docs/prototype-plan.md).

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
## Where the drill starts: parked on the ground line, matching the hub drill, and centred on a tile
## column so its nose faces one tile and digging straight down needs no sideways nudge first (#19).
const SPAWN := Vector2(Terrain.TILE * 0.5, -12.0)

## Enemy types that can spawn. Edit in main.tscn.
@export var enemy_defs: Array[EnemyDef] = []
@export var spawn_interval := 2.0
@export var max_enemies := 25
## Spawn distance from the player, in pixels (just off screen).
@export var spawn_distance := 700.0
## Enemies never spawn closer than this to the player, in pixels. Spawn spots pulled in by the
## surface or a barrier are re-picked; if none is far enough, that spawn is skipped.
@export var min_spawn_distance := 450.0
## Seconds after a run starts before the first enemy spawns. Time-based, so staying near the
## surface doesn't keep the player safe.
@export var spawn_cooloff := 8.0
## Share of the run's total value lost when the player dies (0.25 = a quarter). A voluntary
## return to the surface keeps everything.
@export_range(0.0, 1.0, 0.01) var death_loss_fraction := 0.25
## HP restored by one healing pickup (how often they spawn is Terrain.heal_chance).
@export var heal_amount := 25.0

@onready var terrain: Terrain = $Terrain
@onready var drill: Drill = $Drill
@onready var camera: Camera2D = $Camera2D

var _spawn_timer := 0.0
var _hud: Label
var _gem_hud: GemCounter
var _results: ResultsScreen
var _return_prompt: ReturnPrompt
var _pause_menu: PauseMenu
var _chest_menu: ChestMenu
## The chest being opened and what it offers, while the chest menu is up.
var _chest_offer: ChestOffer
var _chest_rng := RandomNumberGenerator.new()
var _chests_opened := 0
var _gate := SurfaceGate.new()
var _ended := false
var _max_row := 0
var _kills := 0
var _gems := {} # display_name -> count
var _gem_value := 0
var _barriers_broken := 0
var _barrier_money := 0


func _ready() -> void:
	DevMode.run = self
	drill.terrain = terrain
	_sync_dev_view()
	DevMode.changed.connect(_sync_dev_view)
	_spawn_timer = spawn_cooloff
	# No chests at all until something is bought at the shop (#61, Tyge's PR #126 review).
	# A bought primary doesn't count: chests never offer primaries.
	if not ShopCatalog.chest_items().any(Save.is_unlocked):
		terrain.chest_chance = 0.0
	# The primary chosen at the shop (#58); the drill keeps its default when none is.
	var primary := Save.equipped_primary()
	if primary != null:
		drill.equip(primary)
	drill.hp = drill.max_hp
	drill.position = SPAWN
	camera.position = drill.position
	# Draw the first frame correctly so the scene change doesn't flash.
	terrain.set_view(Rect2(camera.position - get_viewport_rect().size * 0.5, get_viewport_rect().size))
	drill.died.connect(_on_player_died)
	var layer := CanvasLayer.new()
	# One HUD line: HP and depth, and the gem counter (its own label so it can pulse).
	var hud_row := HBoxContainer.new()
	hud_row.position = Vector2(12, 8)
	hud_row.add_theme_constant_override("separation", 32)
	_hud = Label.new()
	_gem_hud = GemCounter.new()
	for label in [_hud, _gem_hud]:
		hud_row.add_child(label)
	layer.add_child(hud_row)
	var meter := WeaponMeter.new()
	layer.add_child(meter)
	meter.setup(drill)
	meter.position = Vector2(12, get_viewport_rect().size.y - 48.0)
	add_child(layer)
	terrain.gem_broken.connect(_on_gem_broken)
	terrain.barrier_broken.connect(_on_barrier_broken)
	var effects := BarrierEffects.new()
	add_child(effects)
	# Right after the terrain, so the hit flash draws over the wall but under the drill (#25).
	move_child(effects, terrain.get_index() + 1)
	effects.setup(camera, terrain)
	terrain.barrier_hit.connect(func(_layer: int, fraction: float, at: Vector2) -> void: effects.on_hit(fraction, at))
	terrain.barrier_broken.connect(func(_layer: int, payout: int, at: Vector2) -> void: effects.on_break(payout, at))
	_results = ResultsScreen.new()
	_results.retry.connect(_on_retry)
	add_child(_results)
	_return_prompt = ReturnPrompt.new()
	_return_prompt.confirmed.connect(_on_return_confirmed)
	_return_prompt.declined.connect(_on_return_declined)
	add_child(_return_prompt)
	_chest_menu = ChestMenu.new()
	_chest_menu.picked.connect(_on_chest_picked)
	add_child(_chest_menu)
	_chest_rng.randomize()
	_pause_menu = PauseMenu.new()
	_pause_menu.back_to_surface.connect(_abandon_run.bind("res://scenes/surface.tscn"))
	_pause_menu.quit.connect(_abandon_run.bind("res://scenes/start_menu.tscn"))
	add_child(_pause_menu)
	_connect_sounds()
	_update_hud()
	Reticle.apply()


## Applies dev-mode viewing aids to this run (buried chests shown through the dirt).
func _sync_dev_view() -> void:
	terrain.reveal_buried_chests = DevMode.show_chests


## Every gameplay sound effect in the run, in one place. Names are entries in data/sfx_library.tres;
## a sound with no clips yet is silent, so new hooks can go in before the audio exists.
func _connect_sounds() -> void:
	terrain.tile_broken.connect(func(_cell: Vector2i) -> void: Sfx.play(&"dirt_break"))
	terrain.gem_broken.connect(func(_def: GemDef, _at: Vector2) -> void: Sfx.play(&"gem_break"))
	terrain.barrier_hit.connect(func(_layer: int, _fraction: float, _at: Vector2) -> void: Sfx.play(&"barrier_hit"))
	terrain.barrier_broken.connect(func(_layer: int, _payout: int, _at: Vector2) -> void: Sfx.play(&"barrier_break"))
	drill.weapon_fired.connect(_on_weapon_fired)
	drill.hurt.connect(func() -> void: Sfx.play(&"player_hurt"))


## Each weapon names its own sound (WeaponDef.fire_sound, "shoot" by default).
func _on_weapon_fired(def: WeaponDef) -> void:
	if def.fire_sound != &"":
		Sfx.play(def.fire_sound)


func _exit_tree() -> void:
	Reticle.clear()
	if DevMode.run == self:
		DevMode.run = null
	$Undergroundmusic.stop()


func _process(delta: float) -> void:
	camera.position = drill.position
	var size := get_viewport_rect().size
	terrain.set_view(Rect2(camera.position - size * 0.5, size))
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = spawn_interval
		_try_spawn()
	_update_hud()
	if not _ended and _gate.update(terrain.world_to_cell(drill.position).y):
		_return_prompt.open()
	elif not _ended and not get_tree().paused:
		_check_heal()
		_check_chest()
#underground music start
	if $Undergroundmusic.playing == false:
		$Undergroundmusic.play()

## Esc opens the pause menu. Unhandled input on a node that stops while paused, so Esc never opens
## it over the return prompt, the results screen or the dev panel: they pause the game and take Esc
## in _input first. Never after the run has ended.
func _unhandled_input(event: InputEvent) -> void:
	if _ended or get_tree().paused or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_pause_menu.open()


## Opens a dug-out chest the drill is touching (#60): marks it opened and shows its offer.
func _check_chest() -> void:
	var cell = terrain.chest_touching(drill.rect())
	if cell == null:
		return
	terrain.open_chest(cell)
	_chests_opened += 1
	# Only what was bought at the shop can be offered (#61).
	var secondaries: Array[WeaponDef] = []
	secondaries.assign(ChestOffer.catalog_secondaries().filter(Save.is_unlocked))
	var drill_upgrades: Array[DrillUpgrade] = []
	drill_upgrades.assign(DrillUpgrade.all().filter(Save.is_unlocked))
	_chest_offer = ChestOffer.build(drill.secondary, secondaries, _chest_rng, drill.available_upgrades(drill_upgrades))
	var labels := _chest_offer.labels(drill.secondary, drill)
	if labels.is_empty():
		_chest_offer = null
		return # nothing to offer (nothing unlocked beyond what the drill already has)
	_chest_menu.open(_chest_offer.title(), labels)


## Picks up a dug-out healing pickup the drill is touching. At full HP it is left in place for later.
func _check_heal() -> void:
	if drill.hp >= drill.max_hp:
		return
	var cell = terrain.heal_touching(drill.rect())
	if cell == null:
		return
	terrain.take_heal(cell)
	drill.heal(heal_amount)
	Sfx.play(&"heal")


func _on_chest_picked(index: int) -> void:
	if _chest_offer != null:
		_chest_offer.apply(drill, index)
	_chest_offer = null
	get_tree().paused = false


func _try_spawn() -> void:
	if DevMode.spawning_paused or get_tree().get_nodes_in_group("enemies").size() >= max_enemies:
		return
	# Skip empty slots in the inspector array (#32): a null def would crash the enemy.
	var defs := enemy_defs.filter(func(d: EnemyDef) -> bool: return d != null)
	if defs.is_empty():
		return
	# Underground, and never on the far side of an unbroken barrier.
	var pos := terrain.find_spawn_position(drill.position, spawn_distance, min_spawn_distance)
	if pos == Vector2.INF:
		return
	var enemy: Enemy = ENEMY_SCENE.instantiate()
	enemy.setup(defs.pick_random(), terrain, drill)
	enemy.position = pos
	enemy.killed.connect(_on_enemy_killed)
	add_child(enemy)


## Each broken gem gets its own shards, so gems that break together each play the whole effect.
## The gem counts only once its shards are absorbed into the drill.
func _on_gem_broken(def: GemDef, at: Vector2) -> void:
	var shards := GemShards.new()
	shards.absorbed.connect(_on_gem_collected)
	add_child(shards)
	shards.setup(def, at, drill)


## A gem's shards reached the drill. Gems still absorbing when the run ends don't count.
func _on_gem_collected(def: GemDef) -> void:
	if _ended:
		return
	_gems[def.display_name] = _gems.get(def.display_name, 0) + 1
	_gem_value += def.value
	_update_hud()
	_gem_hud.pulse()
	Sfx.play(&"gem_collect")


func _on_barrier_broken(_layer: int, payout: int, _at: Vector2) -> void:
	_barriers_broken += 1
	_barrier_money += payout
	_gem_value += payout


func _on_enemy_killed(_def: EnemyDef, _at: Vector2) -> void:
	_kills += 1
	Sfx.play(&"enemy_die")


func _on_player_died() -> void:
	_end_run("YOU WERE OVERRUN", true)


func _on_return_confirmed() -> void:
	_end_run("BACK ON THE SURFACE", false)


func _on_return_declined() -> void:
	get_tree().paused = false
	_gate.decline()


## Both endings go through here, once. Dying loses `death_loss_fraction` of the run's value;
## returning voluntarily keeps all of it.
func _end_run(title: String, died: bool) -> void:
	if _ended:
		return
	_ended = true
	var lost := RunSummary.lost_amount(_gem_value, death_loss_fraction) if died else 0
	Save.bank(_gem_value - lost)
	var stats := {"deepest": _max_row, "layer": terrain.layer_name(_max_row), "kills": _kills,
		"gems": _gems, "barriers": _barriers_broken, "barrier_money": _barrier_money}
	_results.show_results(RunSummary.build_text(title, stats, _gem_value, lost, Save.money, died))


## The pause menu's Back to Surface (to the hub) and Quit (to the start menu, #129) abandon the run
## with nothing saved. They skip _end_run on purpose, since Save.bank() there is the only place a
## run writes to the save.
func _abandon_run(scene: String) -> void:
	_ended = true
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)


func _on_retry() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/surface.tscn")


func _update_hud() -> void:
	var row := maxi(terrain.world_to_cell(drill.position).y, 0)
	_max_row = maxi(_max_row, row)
	_hud.text = "HP %d / %d    Depth %d (%s)" % [maxf(drill.hp, 0.0), drill.max_hp, row, terrain.layer_name(row)]
	_gem_hud.show_counts(_gems.values().reduce(func(a: int, b: int) -> int: return a + b, 0), _gem_value)
