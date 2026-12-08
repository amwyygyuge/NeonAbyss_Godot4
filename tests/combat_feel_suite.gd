extends Node

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)

func fresh() -> void:
	Input.action_release("attack")
	Input.action_release("guard")
	arena._clear_entities()
	player.reset_for_run()
	player.invuln_timer = 0.0
	arena._hitstop_timer = 0.0
	arena._slowmo_timer = 0.0

func target() -> EnemyActor:
	var enemy: EnemyActor = arena._spawn_enemy("cyber_husk", Vector2(65, 0), 1.0)
	enemy.max_hp = 3000.0
	enemy.hp = 3000.0
	return enemy

func _ready() -> void:
	call_deferred("run_suite")

func run_suite() -> void:
	SaveManager.profile_path = "user://combat_feel_isolated.cfg"
	SaveManager.equipped_melee = "cyber_katana"
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	game._start_run()
	game.set_process(false)
	arena.set_process(false)
	fresh()
	var enemy: EnemyActor = target()
	var hp_before: float = enemy.hp
	check(player.weapon_mount.trigger_katana_combo(1, false, false, false, Vector2.RIGHT, player, arena), "tap starts swing")
	check(enemy.hp == hp_before, "no instant damage before blade travel")
	player.weapon_mount.step_pending_melee(0.02)
	check(enemy.hp == hp_before, "startup has not hit early")
	player.weapon_mount.step_pending_melee(0.03)
	check(enemy.hp < hp_before, "blade contact applies damage")
	var after_hit: float = enemy.hp
	player.weapon_mount.step_pending_melee(0.2)
	check(enemy.hp == after_hit, "one swing damages only once")
	check(not player.weapon_mount.trigger_katana_combo(1, true, false, false, Vector2.RIGHT, player, arena), "charge slash cannot be activated")

	fresh()
	enemy = target()
	hp_before = enemy.hp
	player.weapon_mount.trigger_katana_combo(1, false, false, false, Vector2.RIGHT, player, arena)
	player._attack_buffer_timer = 0.18
	check(player.try_phase_dash(Vector2.UP, arena), "dash cancels startup")
	check(player._attack_buffer_timer == 0.0, "dash clears stale next-swing buffer")
	player.weapon_mount.step_pending_melee(0.2)
	check(enemy.hp == hp_before, "cancelled slash deals no delayed damage")

	fresh()
	Input.action_press("attack")
	await get_tree().process_frame
	player.step_player(0.016, arena)
	check(player._melee_swing_counter == 1, "initial J press starts exactly one attack")
	await get_tree().process_frame
	for i in range(80):
		player.step_player(0.016, arena)
	check(player._melee_swing_counter == 1, "holding J for 1.28s does not repeat")
	check(not player._iai_charging, "holding J does not charge")
	Input.action_release("attack")
	await get_tree().process_frame
	player.queue_melee_attack()
	player.step_player(0.016, arena)
	check(player._melee_swing_counter == 2, "new discrete request starts another swing")
	player.weapon_mount.melee_cooldown = 0.10
	player.queue_melee_attack()
	player.step_player(0.016, arena)
	check(player._attack_buffer_timer > 0.0, "early discrete request buffers one next swing")
	await get_tree().process_frame
	for i in range(12):
		player.step_player(0.016, arena)
	check(player._melee_swing_counter == 3 and player._attack_buffer_timer <= 0.0, "buffer executes once when cooldown opens")

	fresh()
	enemy = target()
	player._is_guarding = true
	player.take_damage(10.0, arena, true, enemy, Vector2.LEFT)
	check(player.parry_counter_timer == 0.0, "ordinary block never awards gold riposte")
	check(player.hp < player.max_hp, "ordinary guard chip damage retained")
	fresh()
	enemy = target()
	player._parry_window_timer = 0.18
	player.take_damage(10.0, arena, true, enemy, Vector2.LEFT)
	check(player.parry_counter_timer == 1.0 and player.parry_counter_charges == 1, "precision parry awards exact 1s / one charge")
	check(player._parry_cooldown_timer == 0.28, "successful parry cadence unchanged")
	player._update_riposte_visuals(0.016, arena)
	player._step_animation(0.016)
	check(player._riposte_ring.visible and player.weapon_mount.riposte_ratio == 1.0, "dedicated arc and weapon state visible")
	check(player._sprite.modulate.r > 2.0, "hero gold tint active")
	player.tick_riposte(0.99, arena)
	check(player.parry_counter_timer > 0.0, "gold persists until 1s deadline")
	player.tick_riposte(0.011, arena)
	player._update_riposte_visuals(0.016, arena)
	check(player.parry_counter_timer == 0.0 and player.parry_counter_charges == 0 and not player._riposte_ring.visible, "deadline clears charges and arc")
	check(not player.consume_parry_counter(), "expired gold cannot be consumed")

	fresh()
	player.on_parry_success()
	player.weapon_mount.trigger_katana_combo(1, false, false, false, Vector2.RIGHT, player, arena)
	check(player.parry_counter_timer == 0.0, "J consumes gold at swing start even on whiff")
	fresh()
	player.on_parry_success()
	player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena)
	check(player.parry_counter_timer == 0.0, "I consumes gold on successful fire")
	check(arena._projectiles.size() > 0 and arena._projectiles[0].color == GameData.COLOR_GOLD, "gold bullets not overwritten by cyan super-shot")
	fresh()
	player.on_parry_success()
	player.sidearm_ammo = 0.0
	check(not player.weapon_mount.trigger_sidearm_fire(Vector2.RIGHT, player, arena) and player.parry_counter_timer == 1.0, "failed empty-ammo shot does not consume gold")
	for upgrade in GameData.UPGRADES:
		if upgrade.id == "cyber_parry_arc":
			for i in range(3):
				player.apply_upgrade(upgrade)
	player.on_parry_success()
	check(player.parry_counter_timer == 1.0 and player.parry_counter_charges == 2, "royal parry keeps two charges but same 1s deadline")
	player.tick_riposte(0.4, arena)
	player.consume_parry_counter()
	check(is_equal_approx(player.parry_counter_timer, 0.6), "first royal hit never refreshes deadline")
	player.tick_riposte(0.61, arena)
	check(not player.consume_parry_counter(), "unused second royal charge expires")

	fresh()
	player.on_parry_success()
	arena.active = true
	arena._hitstop_timer = 0.2
	arena._process(0.10)
	check(is_equal_approx(player.parry_counter_timer, 0.9), "hitstop does not extend 1s gameplay deadline")
	fresh()
	player.on_parry_success()
	arena._slowmo_timer = 0.5
	arena._process(0.1)
	check(is_equal_approx(player.parry_counter_timer, 0.9), "slowmo does not extend deadline")
	fresh()
	player._parry_window_timer = 0.001
	player.step_player(0.016, arena)
	check(player._parry_cooldown_timer == 0.95 and player._parry_whiff_stun_timer == 0.22, "whiff penalties retained")

	if DisplayServer.get_name() != "headless":
		fresh()
		game.hud.show_gameplay()
		arena.vfx.clear_all()
		player.pos2d = Vector2(260, 280)
		arena.stage.reset_camera(player.pos2d)
		player.on_parry_success()
		player.tick_riposte(0.45, arena)
		player._parry_success_flash = 0.0
		player._update_riposte_visuals(0.016, arena)
		player.step_player(0.016, arena)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://docs/combat_feel_gold.png")
	Input.action_release("attack")
	Input.action_release("guard")
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.profile_path))
	print("COMBAT FEEL: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
