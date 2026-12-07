class_name ArenaBackdrop
extends Node2D

## Procedural dark cyberpunk rain-slicked grid arena.
## Automatically tiles res://assets/sprites/floor_tile.png if present in future art pass.

var half_size: Vector2 = GameData.ARENA_HALF_SIZE
var _time: float = 0.0
var _rain_drops: Array[Dictionary] = []
var _puddles: Array[Dictionary] = []
var _floor_tex: Texture2D = null

func _ready() -> void:
	z_index = -50
	if ResourceLoader.exists("res://assets/sprites/floor_tile.png"):
		_floor_tex = load("res://assets/sprites/floor_tile.png") as Texture2D
	var rng := RandomNumberGenerator.new()
	rng.seed = 4042077
	for i in range(42):
		var px: float = rng.randf_range(-half_size.x + 120.0, half_size.x - 120.0)
		var py: float = rng.randf_range(-half_size.y + 120.0, half_size.y - 120.0)
		var rx: float = rng.randf_range(40.0, 125.0)
		var ry: float = rng.randf_range(18.0, 56.0)
		var tint: Color = GameData.COLOR_CYBER_CYAN if i % 3 == 0 else (GameData.COLOR_ABYSS_PURPLE if i % 3 == 1 else GameData.COLOR_CYBER_MAGENTA)
		_puddles.append({"pos": Vector2(px, py), "rx": rx, "ry": ry, "color": tint})
	for i in range(95):
		_rain_drops.append({
			"pos": Vector2(rng.randf_range(-half_size.x, half_size.x), rng.randf_range(-half_size.y, half_size.y)),
			"len": rng.randf_range(18.0, 38.0),
			"speed": rng.randf_range(520.0, 860.0),
			"alpha": rng.randf_range(0.06, 0.16),
		})

func _process(delta: float) -> void:
	_time += delta
	for d in _rain_drops:
		var pos: Vector2 = d["pos"]
		pos += Vector2(-0.22, 1.0) * float(d["speed"]) * delta
		if pos.y > half_size.y:
			pos.y = -half_size.y
			pos.x = randf_range(-half_size.x, half_size.x)
		elif pos.x < -half_size.x:
			pos.x = half_size.x
		d["pos"] = pos
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(-half_size, half_size * 2.0)
	# Deep abyssal void outside arena
	draw_rect(Rect2(-half_size - Vector2(900, 900), (half_size + Vector2(900, 900)) * 2.0), Color(0.018, 0.02, 0.036, 1.0))
	# Arena asphalt base
	draw_rect(rect, Color(0.043, 0.052, 0.082, 1.0))

	if _floor_tex != null:
		draw_texture_rect(_floor_tex, rect, true, Color(0.68, 0.72, 0.82, 0.94))
	else:
		# Fallback procedural cyber grid when no tile texture is present
		var step: float = 96.0
		var grid_minor := Color(0.11, 0.16, 0.24, 0.28)
		var grid_major := Color(0.0, 0.82, 0.95, 0.11)

		var x: float = -half_size.x
		var xi: int = 0
		while x <= half_size.x:
			var c: Color = grid_major if xi % 4 == 0 else grid_minor
			draw_line(Vector2(x, -half_size.y), Vector2(x, half_size.y), c, 1.0)
			x += step
			xi += 1

		var y: float = -half_size.y
		var yi: int = 0
		while y <= half_size.y:
			var c: Color = grid_major if yi % 4 == 0 else grid_minor
			draw_line(Vector2(-half_size.x, y), Vector2(half_size.x, y), c, 1.0)
			y += step
			yi += 1

		for p in _puddles:
			var pos: Vector2 = p["pos"]
			var rx: float = float(p["rx"])
			var ry: float = float(p["ry"])
			var tint: Color = p["color"]
			var shimmer: float = 0.055 + 0.025 * sin(_time * 1.9 + pos.x * 0.01)
			draw_set_transform(pos, 0.0, Vector2(1.0, ry / maxf(rx, 1.0)))
			draw_circle(Vector2.ZERO, rx, Color(tint.r, tint.g, tint.b, shimmer))
			draw_arc(Vector2.ZERO, rx * 0.88, 0.0, TAU, 24, Color(tint.r, tint.g, tint.b, shimmer * 1.6), 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Eldritch data sigil at arena center
	var sigil_pulse: float = 0.14 + 0.06 * sin(_time * 2.2)
	draw_arc(Vector2.ZERO, 150.0, 0.0, TAU, 48, Color(0.58, 0.22, 0.96, sigil_pulse), 2.0)
	draw_arc(Vector2.ZERO, 122.0, _time * 0.4, _time * 0.4 + PI * 1.4, 36, Color(0.0, 0.94, 1.0, sigil_pulse * 0.9), 1.5)
	draw_arc(Vector2.ZERO, 88.0, -_time * 0.6, -_time * 0.6 + PI * 1.2, 32, Color(0.49, 1.0, 0.0, sigil_pulse * 0.7), 1.5)

	# Diagonal cyber rain streaks
	for d in _rain_drops:
		var pos: Vector2 = d["pos"]
		var l: float = float(d["len"])
		var a: float = float(d["alpha"])
		draw_line(pos, pos + Vector2(-0.22, 1.0) * l, Color(0.45, 0.82, 0.98, a), 1.0)

	# Arena containment laser border
	var border_pulse: float = 0.72 + 0.25 * sin(_time * 4.5)
	draw_rect(rect, Color(1.0, 0.16, 0.52, 0.20), false, 10.0)
	draw_rect(rect, Color(0.0, 0.94, 1.0, border_pulse), false, 2.5)
