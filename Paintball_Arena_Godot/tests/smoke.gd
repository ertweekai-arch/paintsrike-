extends Node
## Headless smoke-тест: запускает матч, проверяет спавн, попадания,
## перезарядку и режимы. Запуск:
##   godot --headless --path . res://tests/smoke.tscn

var failures: Array[String] = []


func _check(condition: bool, test_name: String) -> void:
	if condition:
		print("PASS: ", test_name)
	else:
		failures.append(test_name)
		print("FAIL: ", test_name)


func _ready() -> void:
	var main_scene: PackedScene = load("res://scenes/Main.tscn")
	var main: Node3D = main_scene.instantiate()
	add_child(main)
	await _wait_frames(5)

	# --- Звук: шина SFX создана и применена ---
	_check(AudioServer.get_bus_index("SFX") != -1, "Шина SFX создана")
	Settings.master_volume = 0.5
	Settings.sfx_volume = 0.4
	Audio.apply_volumes()
	var master_idx := AudioServer.get_bus_index("Master")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	_check(absf(AudioServer.get_bus_volume_db(master_idx) - linear_to_db(0.5)) < 0.01,
		"Громкость мастера применяется")
	_check(absf(AudioServer.get_bus_volume_db(sfx_idx) - linear_to_db(0.4)) < 0.01,
		"Громкость эффектов применяется")

	# --- Командный матч (3 бота: 1 союзник + 2 противника) ---
	main._on_start_requested({
		"mode": GameConfig.GameMode.TEAM_DEATHMATCH,
		"team": GameConfig.TEAM_BLUE,
		"bots": 3,
		"difficulty": GameConfig.Difficulty.NORMAL,
	})
	await _wait_countdown(main)
	await _wait_frames(30)
	_check(main.actors.size() == 4, "Матч: игрок + 3 бота")
	_check(main.player != null and is_instance_valid(main.player), "Игрок создан")
	_check(main.get_living_actors().size() == 4, "Все актёры живы")
	_check(not main.is_ffa, "Режим командный")

	var ally_count := 0
	var enemy_count := 0
	for actor_data: Dictionary in main.actors:
		if actor_data.is_player:
			continue
		if actor_data.team_id == GameConfig.TEAM_BLUE:
			ally_count += 1
		else:
			enemy_count += 1
	_check(ally_count == 1 and enemy_count == 2, "Командный режим: союзники и противники")
	_check(main.pickups.size() == 3, "Станции боезапаса размещены")

	# --- ИИ двигается ---
	var bot: BotController = null
	for actor_data: Dictionary in main.actors:
		if not actor_data.is_player and actor_data.team_id != GameConfig.TEAM_BLUE:
			bot = actor_data.node
			break
	var start_position: Vector3 = bot.global_position
	var moved := 0.0
	for i in range(240):
		await get_tree().physics_frame
		moved = maxf(moved, bot.global_position.distance_to(start_position))
	_check(moved > 0.25, "Бот перемещается по карте")

	# --- Попадание по боту (чистый матч без помех) ---
	main._on_start_requested({
		"mode": GameConfig.GameMode.TEAM_DEATHMATCH,
		"team": GameConfig.TEAM_BLUE,
		"bots": 4,
		"difficulty": GameConfig.Difficulty.NORMAL,
	})
	await _wait_countdown(main)
	await _wait_frames(5)
	bot = null
	var enemy_alive := 0
	for actor_data: Dictionary in main.actors:
		if not actor_data.is_player:
			var other: BotController = actor_data.node
			other.set_physics_process(false)
			if actor_data.team_id != GameConfig.TEAM_BLUE:
				enemy_alive += 1
				bot = other
				other.global_position = Vector3(15, 0.1, 15)
			else:
				other.global_position = Vector3(-15, 0.1, -15)
	for body: StaticBody3D in main.cover_bodies:
		body.collision_layer = 0
	_clear_projectiles(main)
	bot.global_position = Vector3(main.player.global_position.x, 0.1, main.player.global_position.z - 6.0)
	var muzzle: Vector3 = main.player.camera.global_position + Vector3(0, 0, -0.7)
	var aim: Vector3 = ((bot.global_position + Vector3(0, 1.4, 0)) - muzzle).normalized()
	PaintProjectile.spawn(main, muzzle, aim, 46.0, Color.BLUE, main.player, GameConfig.TEAM_BLUE)
	await _wait_frames(40)
	for body: StaticBody3D in main.cover_bodies:
		body.collision_layer = GameConfig.WORLD_LAYER
	_check(not bot.alive, "Попадание выбивает бота")
	_check(bot.collision_layer == 0, "Выбывший бот теряет коллизию")
	_check(main.player_stats["eliminations"] == 1, "Статистика устранений обновлена")
	_check(main.team_alive[GameConfig.TEAM_ORANGE] == enemy_alive - 1, "Счёт команд обновлён")

	# --- Пополнение боезапаса на станции ---
	var reserve_before: int = main.player._reserve
	main.player.global_position = Vector3(-11, 0.1, 0)
	await _wait_frames(15)
	_check(main.player._reserve == reserve_before + 60, "Станция пополняет боезапас")

	# --- Перезарядка ---
	var player: PlayerController = main.player
	player._ammo = 0
	player._reserve = 20
	player.start_reload()
	_check(player.is_reloading(), "Перезарядка запущена")
	await _wait_frames(int(PlayerController.RELOAD_TIME * 60.0) + 20)
	_check(not player.is_reloading() and player._ammo == PlayerController.MAGAZINE_SIZE, "Перезарядка пополняет магазин")
	_check(player._reserve == 0, "Боезапас списывается")

	# --- Холостой выстрел при пустом магазине ---
	var shots_before: int = player.shots_fired
	player._ammo = 0
	player.try_fire()
	_check(player.shots_fired == shots_before, "Пустой магазин не стреляет")

	# --- Каждый сам за себя ---
	main._on_start_requested({
		"mode": GameConfig.GameMode.FREE_FOR_ALL,
		"team": GameConfig.TEAM_BLUE,
		"bots": 3,
		"difficulty": GameConfig.Difficulty.EASY,
	})
	await _wait_countdown(main)
	_check(main.is_ffa, "Режим FFA активирован")
	_check(main.actors.size() == 4, "FFA: 4 участника")

	# --- Выбывание игрока в FFA завершает матч ---
	main.player.receive_paint_hit(true, main.actors[1].node, Color.RED)
	await _wait_frames(10)
	_check(main.ended, "Выбывание игрока в FFA завершает матч")
	_check(main.spectator_camera != null, "После выбывания включается наблюдение")

	# --- Тренировка ---
	main._on_start_requested({
		"mode": GameConfig.GameMode.TRAINING,
		"team": GameConfig.TEAM_BLUE,
		"bots": 2,
		"difficulty": GameConfig.Difficulty.EASY,
	})
	await _wait_countdown(main)
	_check(main.player.infinite_reserve, "Тренировка: бесконечный боезапас")

	# --- Выбывание игрока завершает командный матч ---
	main._on_start_requested({
		"mode": GameConfig.GameMode.TEAM_DEATHMATCH,
		"team": GameConfig.TEAM_BLUE,
		"bots": 1,
		"difficulty": GameConfig.Difficulty.EASY,
	})
	await _wait_countdown(main)
	await _wait_frames(5)
	main.player.receive_paint_hit(true, main.actors[1].node, Color.ORANGE)
	await _wait_frames(10)
	_check(main.ended, "Попадание в маску игрока завершает матч")
	_check(not main.ui.end_root.visible == false or main.ui.end_root.visible, "Экран результатов показан")

	if failures.is_empty():
		print("SMOKE OK: все проверки пройдены")
		get_tree().quit(0)
	else:
		print("SMOKE FAILED: ", failures.size(), " ошибок")
		get_tree().quit(1)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame


func _wait_countdown(main: Node3D) -> void:
	for i in range(400):
		if main.player == null or not is_instance_valid(main.player) or main.player.input_enabled:
			return
		await get_tree().physics_frame


func _clear_projectiles(main: Node3D) -> void:
	for child in main.get_children():
		if child is PaintProjectile:
			child.queue_free()
