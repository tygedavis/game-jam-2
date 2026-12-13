# Game Design: Vision

Working title: TBD. Jam theme: **"Deeper and Deeper"**.

This is a self-imposed jam. Two people are learning game development: one is primarily the developer, the other primarily story and art (either can help in the other area). Favor simple, finishable, well-structured work over ambitious scope. Use placeholder shapes until the art arrives; code must not depend on final art.

## Pitch

A 2D side-view roguelite with weapon chests found buried in the ground. You play a dog piloting a drill vehicle down through the earth to find buried gems while enemies attack you. The deeper you go, the harder the ground gets and the better the loot.

## Core loop

1. **Dig** down and sideways through the ground, carving tunnels, by steering into dirt (digging is automatic on contact). Depth is the main axis of progress and risk.
2. **Fight** enemies by shooting them.
3. **Find chests** buried in the ground. Each offers a secondary weapon, an upgrade to the current one, or a drill upgrade (dig power) for the rest of the run (see Combat). Chests replaced the old drill upgrade items (Sharp Tip, Turbo Tread, Fast Gears), which were removed in #124.
4. **Collect gems** (and money) buried in the ground.
5. **Choose when to return** to the surface. The player decides when to go back; going back is a risk and reward call.
6. **Visit the owner (shop)** and spend gems and money to unlock secondary weapons and drill upgrades, so chests can offer them (#61). Then dig again, able to go deeper.

## Systems

### Movement and digging
- The playable character is a **dog driving a drill vehicle**. The drill is what digs; the dog is the pilot. The vehicle is the player's on-screen avatar for the whole run.
- Side-view. The drill digs down and sideways (not freely in 8 directions).
- Terrain is destructible, and carved tunnels persist for the run.
- **There is no dig button.** Digging happens automatically whenever dirt (or an exposed gem) touches the drill's leading edge in the direction it faces, whether or not the player is moving. It works on **one tile at a time**: the drill is narrower than a tile, so its edge can straddle two; it digs the tile under the edge's centre first, then the other one, so digging speed never depends on grid alignment. Digging is separate from attacking (see Combat). Gems are buried in dirt tiles and have their own **durability**: dig away the dirt to expose a gem, then keep digging to break it out and collect it. An exposed gem shows its progress by cracking (whole, cracked, badly cracked as its durability drops past 2/3 and 1/3) and gives a small shake on each hit; there is no durability bar and no screen shake. When a gem breaks, its shards burst out of the tile, circle the drill for about a second, then spiral into it (`GemShards`, one per gem, so gems broken together each play the whole effect); the player keeps full control meanwhile. **The gem counts only once its shards are absorbed**: a gem still absorbing when the run ends (death or returning to the surface) is not counted. The HUD gem counter pulses (grows and flashes gold) as each gem is absorbed; there is no "+value" popup. An exposed gem blocks the drill like dirt until collected. Enemies only dig dirt, so they never destroy or collect gems.

### Depth layers and hard ground
- The ground is divided into depth layers. Each deeper layer is harder to dig.
- Hardness is a **soft block**: a layer can be effectively impassable until the drill's dig power is raised enough. Dig power now comes from **drill upgrades in chests** (#124, below), so finding chests is what lets the player go deeper.
- Layers also drive enemy types, gem rarity, and visuals (to be defined).
- **Layer barriers:** a thin wall (about 12 px, tunable) sits on every boundary between layers. It has high HP and the player must break it, by digging or shooting, to reach the next layer. Enemies cannot damage it. Breaking it pays a large amount of money immediately and is the run's big reward moment, so it gets heavy feedback (hit-stop, shake, particles, coin shower, popup). Once broken it never returns during that run.
- **No spawn camping:** enemies never spawn on the far side of an unbroken barrier; they only spawn in the player's current layer and above.
- **Spawn cooloff:** enemies start spawning a few seconds into a run (`spawn_cooloff` on `main.tscn`, 8 s by default), however deep the player is. It replaced a depth gate (no spawns until 3 rows down), which let the player stay safe by hovering near the surface.

### Combat
- Attacking is player-issued and mouse-aimed (the cursor is a target reticle during a run). There are two weapon slots:
  - **Primary** (hold left click): reliable. You start with the basic gun, which fires projectiles. Basic primaries are meant to be bought on the surface (#12).
  - **Secondary** (hold right click): wacky, powerful and a little unreliable, found in the map (#12). Each weapon has its own limit: the flamethrower runs on a fuel timer that drains while firing and recharges when idle; a bomb would use a cooldown. A HUD meter shows the secondary's limit.
  - Weapons are data-driven: a `WeaponDef` (`data/weapons/*.tres`) holds a behavior (the mechanic) and a limiter (the firing rule). A variant is a new `.tres`; a new mechanic or limiter is one script in `scripts/weapons/`. `WeaponCatalog` finds weapons by scanning `data/weapons/`, so dropping a `.tres` there is enough.
  - **Flamethrower** (the first secondary): a short cone of fire aimed at the reticle that deals high damage to enemies in a small area, limited by the fuel meter. The base flamethrower does **not** damage dirt; burning dirt comes only from the Path of the Volcano upgrade (below). In code this is `FlamethrowerBehavior.burns_dirt`, off in `data/weapons/flamethrower.tres`.
  - **Bomb** (#56): right click drops a bomb at the drill. After a short fuse (1.5 s) the circular blast clears dirt and deals low damage to enemies; its main job is clearing dirt. It **never hurts the player**. Cooldown limiter. Data in `data/weapons/bomb.tres` (`BombBehavior`, `Bomb` node). Throwing it toward the reticle instead of dropping it is an open tuning call.
  - **Arc lightning** (#57): right click fires a bolt toward the reticle (160 px reach) that **passes through dirt and barriers** and ignores dirt, gems and barriers. The first enemy on its path (A) takes moderate damage and is **slowed to half speed** for 2 s. If another enemy (B) is within 20 px of A (edge to edge), an animated arc jumps A to B; then B to a C within 20 px of B, and so on, up to 3 jumps (A to D on the base weapon; Tyge, 2026-12-10). Each jump picks at random among the enemies in range, never one already hit, and each enemy takes its damage and slow as its arc arrives (0.08 s per jump). Cooldown limiter (1 s). Data in `data/weapons/chain_lightning.tres` (`ChainLightningBehavior`, `LightningBolt` visual). The slow is `Enemy.apply_slow()`, reusable by any weapon.
  - **Sonic cannon** (#110): right click emits one pulse around the drill (80 px). Every enemy in range is **knocked back directly away from the drill**; **no damage** for now (Notion: subject to change). A pushed enemy slides only through open ground (dirt, barriers, the player and other enemies stop it), does not walk or dig until the push dies away, and the pulse ignores dirt, gems and barriers. Cooldown limiter (3 s). Data in `data/weapons/sonic_cannon.tres` (`SonicCannonBehavior`, `SonicPulse` rings). The push is `Enemy.knock_back()`, reusable by any weapon.
  - **Turret** (#111): right click drops a small gun mount behind the drill (opposite its facing). It shoots the nearest enemy within 240 px at the **starting gun's base stats**; its shots stop at dirt and at barriers without damaging them. Any enemy it hits **chases the turret instead of the drill** (`Enemy.distract()`) and its contact damage goes to the turret. It lasts 10 s; each enemy hit shortens that (0.1 s per point of damage, at most once per 0.6 s). When it expires, enemies go back to the drill. Cooldown limiter (12 s, longer than the lifetime, so only one turret at a time). Data in `data/weapons/turret.tres` (`TurretBehavior`, `Turret` node). Paths (later, #59): Tortoise (tanky, high damage) and Hydra (multiple turrets); pools still blank.
  - Secondaries that clear dirt (a Volcano flamethrower, the bomb) use their own fixed dirt damage, not the primary's dig power or upgrades. They never collect gems; the player still has to mine those. They cannot damage layer barriers.
  - **Secondary upgrade paths (#12, framework #59):** once the player has a secondary, chests in the map offer upgrades to it instead. Chest rule (Tyge, 2026-12-11, replacing the 2026-12-08 "upgrades first, then upgrade or replace" rule): every chest offers 3 random options; an upgrade to the current secondary may or may not be among them (#60). The "special ability when maxed" idea and modifier chests (#63) are on hold. The first upgrade is always the same choice between that weapon's paths, and picking one also gives the path's base upgrade. After that, each upgrade is drawn at random from the chosen path's pool, and each later upgrade offer also lets the player **switch to another path**. Paths act like separate weapon types that look like one weapon to the player (Tyge, 2026-12-10): switching drops the old path's upgrades and the new path starts at level 1 (its base upgrade only); switching back to a path starts it over too. Not every secondary has paths (the bomb likely won't). Most weapon upgrades come from runs, not the surface shop. Upgrades last for the run only, and replacing the secondary loses its upgrades.
    - **Chests (#60):** a chest is buried in a dirt tile (`Terrain.chest_chance`, 0.06% of tiles, deterministic per run like gems; never in a tile with a gem; `chest_min_layer` sets the shallowest layer). It is **hidden while buried** and reveals itself once the dirt covering it is mined (by digging or by a secondary that clears dirt). The drill opens it by touching it; it never blocks movement. Opening pauses the game and shows a pick-one menu (number keys or click; no closing without a pick). `ChestOffer` holds the rule, drawing only from what is unlocked at the shop (#61): with no secondary, pick one of 3 random secondaries; with one, pick one of 3 options drawn at random, all equally likely, from everything that could be offered: the secondary's upgrades (a path to choose before one is chosen; after that any uncapped upgrade from the current path's pool, or a switch to another path, which starts that path over at level 1) and every other secondary to **replace** it with. A **Keep** option always closes the chest without a change. A secondary with nothing left to upgrade (no paths yet, or all capped) only gets replacements. Replacing loses the old secondary's upgrades. No cap on chests per run, and depth doesn't change what is offered (yet).
    - **Drill upgrades (#124, Tyge 2026-12-11):** chests are also how dig power goes up now that the drill upgrade items are gone. Every unlocked (bought, #61) drill upgrade under its cap joins the chest's random pool, equally likely, whether or not the player has a secondary ("Keep" still only appears with a secondary). The first one is **Harder Bit** (`data/drill_upgrades/dig_power.tres`): +20% dig power per stack, stacks add up, 5 stacks max (+100%), run only. It changes digging only, not the gun. A new `DrillUpgrade` .tres in `data/drill_upgrades/` is picked up automatically. Numbers are a first guess for playtesting.
    - In code: a `WeaponDef` lists `upgrade_paths` (`UpgradePath`: name, `entering` upgrade, `pool`). A `WeaponUpgrade` has a `max_stacks` cap (1 = once only) and a list of `WeaponStatChange`s, each changing one `@export` value on the weapon's behavior or limiter: **percent** (stacks add up, so 3 x +10% = +30%), **add**, or **set** (also turns bools on/off). The equipped `Weapon` owns copies of the behavior and limiter, so upgrades never touch the shared `.tres`. `Weapon.next_offer(rng, count)` returns the path choice first, then random uncapped picks from the current pool plus the other paths to switch to; `Weapon.apply(pick)` takes one (a path switch resets to that path's entering upgrade). New paths and pool entries are pure data.
    - Flamethrower, **Path of the Dragon** (damage and spreading damage, built in #112): entering gives +5% enemy damage. Pool: Longer Flame (+10% range keeping the cone angle, stacks 3x), Hotter Flame (+5% damage, stacks 3x), and Ignite (once: enemies the flame touches burn for 10 damage/s for 3 s; `Enemy.apply_burn()`, reusable by any weapon).
    - Flamethrower, **Path of the Volcano** (utility, built in #112): entering lets the flame damage dirt (`burns_dirt`) but lowers its enemy damage by 25%. Pool: Wider Flame (+5% cone, stacks 3x).
    - **Flame visual**: `FlameEffect` fires animated fireballs from `assets/sprites/flame-sheet.png` (Notion "flamethrower effect", 10 frames of 32x32, art faces right) across the cone out to the range. Each fireball plays the sheet once over its life. Hotter flames are brighter, a Volcano flame is darker red, and burning enemies are tinted orange. The temporary damage-area outline was removed with the real art.
    - Notion says stackable upgrades go "3-5x"; the first version caps every one at **3** (one number per upgrade in `flamethrower.tres`, easy to raise). Both Notion pools also have a blank entry, to add later as data.
  - **Bomb paths (later, #59):** Supernova (spreading the blast's damage) and Black Hole (pulling enemies into the blast); pools still blank.
- **Dig and attack are separate.** Digging is automatic on dirt contact (dirt takes damage against its layer hardness and breaks). The attack is a ranged projectile aimed at the mouse cursor (hold left click); it hits the first enemy in its path and stops at solid dirt. Dig power starts from the drill's own attack stats (`Drill.attack_damage / attack_interval`, 25 per second) and is raised only by drill upgrades from chests, which never change attacks (#124).
- Because of this, dig power and attack power are still tied together. A layer's hardness acts as a soft block when the drill's attack damage can't break it effectively. Keep this in mind when designing upgrades: some may affect only dirt or only enemies, but the base stats are shared.
- **Burrowers:** most enemies dig through the dirt toward the player. They tunnel through terrain themselves, so they can come from any direction, including through undisturbed ground. Enemies are solid to each other: they queue up and spread out instead of stacking on one spot, so the enemy a shot hits is always the visible one.
- **Tunnel dwellers:** some enemies live in pre-dug tunnels that exist before the player arrives and do something unique with them (behavior TBD, e.g. patrolling, ambushing, using the tunnel network as cover or shortcuts). These give each layer places that feel inhabited.

### Progression (two tiers)
- **Baseline:** the drill's own stats (speed, dig power, HP) are fixed and intentionally weak.
- **In-run:** chests buried in the dirt give secondary weapons and their upgrades, and drill upgrades (see Combat). Upgrades reset every run.
- **Permanent (meta):** money and shop unlocks are saved between runs. A chest only offers what was bought at the shop (#61, Tyge 2026-12-11): each secondary weapon and each drill upgrade is one permanent purchase, and a bought weapon brings all its paths and upgrades with it. **Nothing starts unlocked**, and a run with nothing unlocked has **no chests at all** (Tyge's PR #126 review), so the first purchase is what makes chests appear. Prices are data (`unlock_cost` on the `WeaponDef` / `DrillUpgrade`; placeholders: 150 per weapon, 100 per drill upgrade). `ShopCatalog` lists what is for sale from the data folders.
- **Removed (#124):** the drill upgrade items Sharp Tip (+attack damage), Turbo Tread (+move speed) and Fast Gears (+attack speed), with their shop unlocks and levels. Chests replace them. Old saves still load: their item unlocks and levels are ignored and dropped on the next save, and money is kept (spent money is not refunded).

### Run end and death
- A run ends when the player chooses to return to the surface, or when they die.
- **Voluntary return:** dig back up to the ground line (after having been underground) and a "Return to the surface?" prompt opens; Space confirms, Esc or the Keep digging button declines and the run continues. It reopens only after the drill goes underground again. There is no fee or delay: the cost is the trip back up while burrowers chase you. Returning keeps all loot.
- **Pause menu:** Esc during a dig run pauses the game and opens a menu with **Resume** (or Esc again) and **Quit**. Quit abandons the run and goes back to the hub with nothing saved: no gems banked, no results screen. The menu deliberately has no option that ends the run and keeps loot; the only way home with your gems is driving back up. Music keeps playing while paused. There is no pausing on the surface. Esc still declines the return prompt and closes the dev panel first, and does nothing on the results screen. Volume control will join the menu after the sound effects system lands.
- **Ground line is a ceiling:** in a run the drill never rises above the ground line into the sky, and it can't drive sideways along it either: from the ground line the only way to go is down, so moving anywhere means digging (this holds at the start of a run, after declining the prompt, and with dev noclip).
- **Death:** the player loses 25% of the run's total value (gems and barrier payouts, rounded down; `death_loss_fraction` on `Main`) and banks the rest. Never a full wipe.
- Both endings show a run summary; the bottom of it shows what was earned versus what is kept (`Earned`, `Lost` on death only, `You keep`, `Banked`).

### The surface (hub)
- The area above ground works like a main menu you can walk around in. It is the game's home base, not a run.
- It contains the **drill vehicle**: the dog gets into it to start a run. Starting the descent is when the run actually begins. On the surface the dog is on foot; in a run the dog is in the drill.
- It contains the owner (below) and room for other things we add later (cosmetics, story beats, etc.).
- Returning from a run puts the player back here.

### The owner (shop)
- A character on the surface who accepts gems and money. The shop sells unlocks for chests (#61): every secondary and every drill upgrade. Keys 1-9 or a click buy; owned rows say Owned. Primaries for sale are planned (#58).

### Win condition
- None for now. Treat it as an open-ended dig. Do not build a final depth or boss yet.

## Developer mode
A testing aid, not part of the game. In debug builds only, press the backtick key (`` ` ``) to open a panel (Esc or backtick closes it; it works on the surface and in a run, and never needs function keys). It offers: **Invincible**, **Noclip** (the drill passes through dirt and barriers without digging; enemies stay solid), **Infinite money** (a throwaway session: shop purchases work but nothing is written to the save, and turning it off restores the real wallet and unlocks), **Pause enemy spawning**, **Show buried chests** (outlines every unopened chest through the dirt, #60), **Skip layer** down (breaks that layer's barrier with no payout) or up, **Kill all enemies**, **Upgrade drill** (one stack of a drill upgrade, like a chest), **Equip weapon**, and **Upgrade secondary** (pick a path, then any uncapped upgrade from its pool, so paths can be tested before chests exist).
- **Performance overlay** (dev panel toggle, off on every launch): a top-right box with FPS, frame and physics time, draw calls, static memory, node and orphan counts, and enemies alive, refreshed every 0.25 s. It stays up with the panel closed and keeps updating while paused. It is a viewing aid, not a cheat, so it is not listed in the "DEV: ..." status line.
- All dev code lives in `scripts/dev/`; the small `DevMode` autoload holds the toggles. Production builds (`tools/build.sh --production`) leave `scripts/dev/` out entirely, and dev mode refuses to run in release exports or when the `production` feature tag is set.
- Nothing outside `scripts/dev/` may reference that folder (`tests/dev_isolation_test.gd` checks this).

## Art and tone
- Target: pixel art, being made by the art/story partner. **Use placeholder shapes (colored rects, circles) until assets arrive.** Keep sprites swappable by isolating visuals from logic.
- Tone is still to be decided with the art partner.

## Open questions
- Enemy roster: which burrowers and tunnel dwellers exist, and what the tunnel dwellers do uniquely with pre-dug tunnels.
- Whether pre-dug tunnels are part of every layer's generated terrain and how they are generated.
- What the shop sells (weapons are planned, #58 and #61) and other permanent upgrade types (e.g. HP).
- Whether owner upgrades are framed as drill upgrades, dog upgrades, or both (affects naming and art).
- Other things the surface hub should contain.
- Jam deadline and scope cutoff (not yet given).
- Tuning the death loss (currently 25%) and whether other ways back up (rescue beacon, layer checkpoints) are added.
- An upgrade related to moving up layers (now unblocked: the return-to-surface mechanic exists).
- Barrier tuning: HP multiple, payout per layer, and whether broken barriers should ever persist across runs.
- The weapon list, gem list, layer count, and names for each layer.
- Gamepad support (aiming would need a stick). Digging has no trigger; attacks are aimed with the mouse.
- Weapon finding and unlocks (#12): chests with 2-3 secondaries to choose from, primary chests (permanent unlock or stronger for one run), modifier chests, surface purchase of primaries, the secondary upgrade paths and their pools (see Combat), and the rest of the secondary list (bomb, arc lightning, sonic cannon, turret). Upgrade pools for arc lightning and sonic cannon, and the exact numbers for every path, are still open.
- Story and owner characterization.

## Guidance for agents
- Check this doc before designing features, and keep it updated when decisions are made. Move resolved items out of "Open questions."
- Prefer data-driven content (layers, enemies, upgrades, gems as Godot Resources) so the art partner and developer can add content without engine surgery.
- Don't add scope that isn't listed here (win condition, bosses, etc.) without asking.
