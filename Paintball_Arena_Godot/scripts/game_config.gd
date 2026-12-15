class_name GameConfig
## Общие константы и перечисления игры Paintball Arena.

enum GameMode {
	TEAM_DEATHMATCH,
	FREE_FOR_ALL,
	TRAINING,
}

enum Difficulty {
	EASY,
	NORMAL,
	HARD,
}

const MODE_NAMES := {
	GameMode.TEAM_DEATHMATCH: "Командный бой",
	GameMode.FREE_FOR_ALL: "Каждый сам за себя",
	GameMode.TRAINING: "Тренировка",
}

const DIFFICULTY_NAMES := {
	Difficulty.EASY: "Лёгкая",
	Difficulty.NORMAL: "Обычная",
	Difficulty.HARD: "Сложная",
}

const TEAM_BLUE := 0
const TEAM_ORANGE := 1

const TEAM_NAMES := {
	TEAM_BLUE: "СИНЯЯ",
	TEAM_ORANGE: "ОРАНЖЕВАЯ",
}

const TEAM_COLORS := {
	TEAM_BLUE: Color(0.10, 0.48, 0.85),
	TEAM_ORANGE: Color(0.90, 0.32, 0.12),
}

## Цвета для режима «каждый сам за себя» (индекс = место игрока).
const FFA_COLORS: Array[Color] = [
	Color(0.10, 0.48, 0.85),
	Color(0.90, 0.32, 0.12),
	Color(0.16, 0.75, 0.35),
	Color(0.85, 0.75, 0.15),
	Color(0.72, 0.20, 0.75),
	Color(0.15, 0.78, 0.78),
	Color(0.92, 0.55, 0.10),
	Color(0.85, 0.20, 0.45),
	Color(0.55, 0.35, 0.90),
	Color(0.40, 0.80, 0.55),
]

const ROUND_TIME := 300.0
const MASK_HITBOX_LAYER := 2
const WORLD_LAYER := 1

## Параметры ботов по уровням сложности.
## reaction — задержка реакции (с), aim_error — разброс прицела (рад),
## speed — множитель скорости, fire_interval — пауза между выстрелами (с),
## aggression — вероятность идти на сближение, retreat_hp — порог отступления.
const DIFFICULTY_PARAMS := {
	Difficulty.EASY: {
		"reaction": 0.85,
		"aim_error": 0.085,
		"speed": 0.75,
		"fire_interval": Vector2(2.4, 4.2),
		"aggression": 0.35,
		"cover_time": Vector2(3.5, 6.0),
	},
	Difficulty.NORMAL: {
		"reaction": 0.45,
		"aim_error": 0.045,
		"speed": 0.9,
		"fire_interval": Vector2(1.6, 3.0),
		"aggression": 0.6,
		"cover_time": Vector2(2.5, 5.0),
	},
	Difficulty.HARD: {
		"reaction": 0.2,
		"aim_error": 0.02,
		"speed": 1.05,
		"fire_interval": Vector2(1.0, 2.0),
		"aggression": 0.85,
		"cover_time": Vector2(1.8, 3.5),
	},
}


static func team_color(team_id: int) -> Color:
	return TEAM_COLORS.get(team_id, Color.MAGENTA)
