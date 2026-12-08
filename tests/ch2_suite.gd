extends Node

## Chapter 2 (CARCOSA-02 // 黄衣剧场) regression:
## stage data, moving spotlight multipliers, puppeteer immortal links,
## Hastur's two-act fight and the clear-unlock chain. Isolated profile only.

var checks: int = 0
var failures: Array[String] = []
var game: Node
var arena: CombatArena
var player: PlayerActor
var mechanics: Ch2HasturMechanics = null
const TEST_SAVE := "user://ch2_regression.cfg"


func _ready() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: " + description)


func reset_save() -> void:
	SaveManager.profile_path = TEST_SAVE
	SaveManager.unlocked_stages = {"stage_ch1_cthulhu": true, "stage_sector09_helipad": true, "stage_ch2_hastur": true}
	SaveManager.stage_cleared.clear()
	SaveManager.unlocked_relics.clear()
	SaveManager.active_protocols.clear()
	SaveManager.last_selected_stage = "stage_ch2_hastur"


func _run() -> void:
	reset_save()
	_check_stage_data()
	await _check_in_run()
	_check_boss()
	await capture("hastur_act_two")
	_check_audio_assets()
	_check_clear_unlocks()
	_report()


func _check_stage_data() -> void:
	check(RoomLibrary.has_stage_content("stage_ch2_hastur"), "chapter 2 battlefield exists")
	check(RoomLibrary.is_chapter_launchable("stage_ch2_hastur"), "chapter 2 launchable once unlocked")
	check(RoomLibrary.STAGE_ORDER.has("stage_ch2_hastur"), "chapter 2 joins the built-stage rotation")
	var room: RoomData = RoomLibrary.get_stage("stage_ch2_hastur")
	check(room.id == "stage_ch2_hastur", "blueprint resolves without chapter-1 fallback")
	check(room.theme_id == "carcosa_theater", "chapter 2 uses the Carcosa theme")
	check(not bool(RoomLibrary.get_theme("carcosa_theater").get("rain_enabled", true)), "Carcosa replaces rain with stage light")
	check(room.boss_id == "boss_hastur", "chapter 2 boss is Hastur")
	check(room.waves.size() == 6, "chapter 2 keeps 6 scripted waves")
	check(GameData.ENEMIES.has("byakhee_dancer") and GameData.ENEMIES.has("carcosa_puppeteer"), "chapter 2 enemies registered")


func _check_in_run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	arena = game.arena
	player = arena.player
	await get_tree().process_frame
	game._start_run()

	mechanics = arena.mechanics.find_plugin("ch2_hastur") as Ch2HasturMechanics
	check(arena.selected_stage_id == "stage_ch2_hastur", "run starts on the Carcosa stage")
	check(mechanics != null, "Carcosa mechanics plugin active")
	if mechanics == null:
		return
	check(mechanics.spot_positions().size() == Ch2HasturMechanics.SPOT_COUNT_SINGLE, "one spotlight on wave 1")
	var cone_node: MeshInstance3D = mechanics._spots[0]["node"].get_node_or_null("SpotlightCone")
	check(cone_node != null and cone_node.material_override is ShaderMaterial, "spotlight cone uses the custom cone shader")
	var sigil_node: MeshInstance3D = mechanics._spots[0]["node"].get_node_or_null("SpotlightSigil")
	check(sigil_node != null and sigil_node.material_override is ShaderMaterial, "spotlight floor draws the procedural sigil")

	var spot: Vector2 = mechanics.spot_positions()[0]
	player.pos2d = spot
	check(is_equal_approx(mechanics.player_parry_stagger_mult(spot), 1.8), "spotlight parry stagger x1.8")
	check(is_equal_approx(mechanics.player_style_mult(spot), 2.0), "spotlight style x2.0")
	var outside: Vector2 = spot + Vector2(Ch2HasturMechanics.SPOT_RADIUS * 3.0, 0.0)
	check(is_equal_approx(mechanics.player_parry_stagger_mult(outside), 1.0), "outside the light stays neutral")
	check(is_equal_approx(mechanics.player_style_mult(outside), 1.0), "outside the light scores normally")

	var lit: EnemyActor = arena._spawn_enemy("cyber_husk", spot, 1.0)
	var dark: EnemyActor = arena._spawn_enemy("cyber_husk", outside, 1.0)
	mechanics.step(0.1, arena)
	check(is_equal_approx(lit.zone_speed_mult, 1.2), "enemies in the light move 20% faster")
	check(is_equal_approx(lit.zone_attack_mult, 1.25), "enemies in the light swing 25% faster")
	check(is_equal_approx(dark.zone_speed_mult, 1.0), "enemies outside stay at base speed")

	# 舞台必须是剧场布局：有自己的台面与台口，且没有第 1 章的收容井/漩涡。
	var stage: Arena3DStage = arena.stage
	check(stage._room_root.get_node_or_null("TheaterStageFloor") != null, "Carcosa builds its own stage floor")
	check(stage._room_root.get_node_or_null("TheaterBackWalls") != null, "Carcosa builds enclosing stage walls")
	check(stage._room_root.get_node_or_null("TheaterSeatRows") != null, "Carcosa builds audience seats")
	check(stage._room_root.get_node_or_null("AbyssalContainmentPit") == null, "Carcosa has no chapter-1 containment pit")
	check(stage._room_root.get_node_or_null("CyberpunkSkylineBackdrop") == null, "Carcosa has no chapter-1 skyline")
	var dressing_path := "res://assets/models/theater_dressing.glb"
	if ResourceLoader.exists(dressing_path):
		check(stage._room_root.get_node_or_null("TheaterDressing") != null, "delivered theater dressing replaces the backdrop")

	# 取景对照：后墙/幕布与台口/观众席各一张，用来验收舞台形态（非第 1 章几何）。
	player.pos2d = Vector2(0.0, -760.0)
	stage.reset_camera(player.pos2d)
	await capture("theater_backstage")
	player.pos2d = Vector2(0.0, 900.0)
	stage.reset_camera(player.pos2d)
	await capture("theater_apron")
	player.pos2d = spot
	stage.reset_camera(spot)


	# 缺美术时必须是主题色体块替身，而不是别家精灵表（也不能隐形）。
	var byakhee: EnemyActor = arena._spawn_enemy("byakhee_dancer", outside + Vector2(0.0, 220.0), 1.0)
	var has_own_sheet: bool = ResourceLoader.exists(str(GameData.ENEMIES["byakhee_dancer"]["sheet_path"]))
	check(byakhee._sprite.texture != null or byakhee._placeholder_rig != null, "byakhee renders its own sheet or a placeholder rig")
	check(byakhee._sprite.texture != null or not byakhee._sprite.visible, "missing art never shows another monster's sprite")
	check(byakhee._sprite.texture != null or byakhee._placeholder_rig.archetype == PlaceholderRig.ARCH_FLYER, "fallback keeps the flyer silhouette")
	check(str(GameData.ENEMIES["byakhee_dancer"]["sheet_path"]).contains("byakhee"), "byakhee points at its own art path")
	check(str(GameData.ENEMIES["boss_hastur"]["sheet_path"]).contains("hastur"), "Hastur points at its own art path")

	# Wave 4 lights the second spotlight.
	mechanics.on_wave_start(4, arena)
	check(mechanics.spot_positions().size() == Ch2HasturMechanics.SPOT_COUNT_DOUBLE, "wave 4 adds the second spotlight")
	mechanics.on_wave_start(1, arena)

	# 傀儡师最多只连 2 人：先清场，避免先前探针小怪占满连线槽位。
	arena._clear_entities()
	await _check_puppeteer(spot)
	arena._clear_entities()
	player.reset_for_run()


func _check_puppeteer(near_pos: Vector2) -> void:
	var puppeteer: EnemyActor = arena._spawn_enemy("carcosa_puppeteer", near_pos + Vector2(240.0, 0.0), 1.0)
	var puppet: EnemyActor = arena._spawn_enemy("cyber_husk", near_pos + Vector2(300.0, 40.0), 1.0)
	puppeteer._puppeteer_link_cd = 0.0
	puppeteer.step_enemy(0.05, player.pos2d, 0.0, arena)
	check(puppet.linked_immortal, "puppeteer locks a nearby ally at 1 HP")

	await capture("puppeteer_link")
	arena._apply_damage_to_enemy(puppet, 9999.0, Vector2.RIGHT, false, GameData.COLOR_GOLD, 30.0)
	check(is_instance_valid(puppet) and is_equal_approx(puppet.hp, 1.0), "linked ally survives lethal damage at 1 HP")

	arena._on_enemy_killed(puppeteer, Vector2.RIGHT)
	check(not is_instance_valid(puppet) or not puppet.linked_immortal, "puppeteer death breaks the link")
	check(not is_instance_valid(puppet) or puppet.hp <= 0.0, "broken link lets the chained ally die")


func _check_boss() -> void:
	var boss: EnemyActor = arena._spawn_enemy("boss_hastur", Vector2(0.0, -300.0), 1.0)
	check(boss is HasturBoss, "boss_hastur spawns the Hastur state machine")
	if not (boss is HasturBoss):
		return
	var hastur := boss as HasturBoss
	boss.hp = boss.max_hp * 0.45
	boss.take_damage(1.0, Vector2.DOWN, 10.0, 0.0, 0.0, false)
	check(boss._boss_phase == 2, "HP under 50% enters act two")
	boss.step_enemy(0.05, player.pos2d, 0.0, arena)
	var clones: int = 0
	for ref in hastur._clones:
		if is_instance_valid(ref.get_ref()):
			clones += 1
	check(clones == HasturBoss.ILLUSION_COUNT, "act two summons two illusions")

	hastur.on_player_parried()
	check(hastur.staggered_timer >= HasturBoss.ENCORE_STAGGER_TIME - 0.1, "parrying the true body opens the 5s encore")
	var surviving_clones: int = 0
	for ref in hastur._clones:
		if is_instance_valid(ref.get_ref()):
			surviving_clones += 1
	check(surviving_clones == 0, "the encore shatters every illusion")

	# 替身必须能读出招：猩红不可格挡 / 金色可弹反，且人形骨架有足够体块。
	var rig: PlaceholderRig = hastur._placeholder_rig
	var boss_has_sheet: bool = ResourceLoader.exists(str(GameData.ENEMIES["boss_hastur"]["sheet_path"]))
	check(boss_has_sheet or (rig != null and rig.get_child_count() >= 4), "Hastur renders its sheet or a humanoid placeholder")
	check(boss_has_sheet or rig != null, "Hastur never falls back to another monster's sheet")
	if rig != null:
		hastur.telegraph_kind = "unblockable"
		hastur.telegraph_duration = 0.5
		hastur.telegraph_timer = 0.4
		hastur.step_enemy(0.01, player.pos2d, 0.0, arena)
		check(rig.telegraph_color() == PlaceholderRig.TELEGRAPH_CRIMSON, "unblockable wind-up reads crimson on the placeholder")
		check(rig.telegraph_amount() > 0.0, "placeholder shows the wind-up amount")
		hastur.telegraph_kind = "parryable"
		hastur.telegraph_timer = 0.4
		hastur.step_enemy(0.01, player.pos2d, 0.0, arena)
		check(rig.telegraph_color() == PlaceholderRig.TELEGRAPH_GOLD, "parryable wind-up reads gold on the placeholder")
		hastur.telegraph_timer = 0.0
		hastur.telegraph_kind = ""


func _check_audio_assets() -> void:
	# 章曲目与音效键必须真的指向已落盘文件（缺文件时才静音/回落）。
	for track in ["carcosa", "boss_hastur"]:
		check(ResourceLoader.exists(str(AudioSfx.BGM_PATHS[track])), "BGM track '%s' asset exists" % track)
	for sfx_name in AudioSfx.CHAPTER_SFX_PATHS:
		check(ResourceLoader.exists(str(AudioSfx.CHAPTER_SFX_PATHS[sfx_name])), "chapter sfx '%s' asset exists" % sfx_name)
	check(ResourceLoader.exists("res://assets/audio/amb_carcosa_dust.wav"), "Carcosa ambience layer asset exists")


func _check_clear_unlocks() -> void:
	SaveManager.record_run_end("stage_ch2_hastur", true, 7, 4200, 0, 0, 0)
	check(SaveManager.is_stage_unlocked("stage_ch3_shub"), "clearing chapter 2 unlocks chapter 3")
	check(SaveManager.is_relic_unlocked("relic_pale_mask"), "clearing chapter 2 unlocks the pale mask relic")
	check(SaveManager.is_stage_cleared("stage_ch2_hastur"), "chapter 2 records its clear")


func _report() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE + ".tmp"))
	print("CH2 CARCOSA: %d checks / %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


## Rendered proof only in a real window with `-- --capture-ch2`; headless skips it.
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or "--capture-ch2" not in OS.get_cmdline_user_args():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dir: String = "res://docs/expansion/validation_ch2"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	get_viewport().get_texture().get_image().save_png(dir + "/" + label + ".png")
