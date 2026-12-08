class_name GridNav
extends RefCounted

## Lightweight 2D Grid Flow-Field Navigation & Solid-Wall Collision / Raycast Engine.
## Built specifically for pure-code rooms with pillars and barriers:
## - O(1) per-enemy steering lookup around any solid wall or pillar (recomputed via BFS ~5Hz)
## - Exact Circle-vs-AABB pushout for player, enemies, and Flash Execution safe landing
## - Exact Slab Segment-vs-AABB raycast for projectile impacts and Railgun beam clipping

var half_size: Vector2 = Vector2(960.0, 680.0)
var solid_walls: Array[Rect2] = []
var cell_size: float = 68.0

var _cols: int = 1
var _rows: int = 1
var _origin: Vector2 = Vector2.ZERO
var _blocked: PackedByteArray = PackedByteArray()
var _dist_field: PackedInt32Array = PackedInt32Array()
var _last_goal_cell: Vector2i = Vector2i(-999, -999)


func rebuild(room_half_size: Vector2, walls: Array[Rect2], p_cell_size: float = 68.0) -> void:
	half_size = room_half_size
	solid_walls = walls.duplicate()
	cell_size = maxf(p_cell_size, 36.0)
	_origin = -half_size
	_cols = maxi(int(ceil((half_size.x * 2.0) / cell_size)), 4)
	_rows = maxi(int(ceil((half_size.y * 2.0) / cell_size)), 4)

	var total: int = _cols * _rows
	_blocked.resize(total)
	_dist_field.resize(total)
	_last_goal_cell = Vector2i(-999, -999)

	var pad: float = 18.0
	for gy in range(_rows):
		for gx in range(_cols):
			var idx: int = gy * _cols + gx
			var c_pos := Vector2(
				_origin.x + (float(gx) + 0.5) * cell_size,
				_origin.y + (float(gy) + 0.5) * cell_size
			)
			var is_blk: bool = false
			for r in solid_walls:
				if r.grow(pad).has_point(c_pos):
					is_blk = true
					break
			_blocked[idx] = 1 if is_blk else 0
			_dist_field[idx] = 99999


func _world_to_cell(pos: Vector2) -> Vector2i:
	var gx: int = clampi(int(floor((pos.x - _origin.x) / cell_size)), 0, _cols - 1)
	var gy: int = clampi(int(floor((pos.y - _origin.y) / cell_size)), 0, _rows - 1)
	return Vector2i(gx, gy)


func _cell_to_world(c: Vector2i) -> Vector2:
	return Vector2(
		_origin.x + (float(c.x) + 0.5) * cell_size,
		_origin.y + (float(c.y) + 0.5) * cell_size
	)


func update_flow_to(target_pos: Vector2, force: bool = false) -> void:
	if _blocked.is_empty():
		return
	var goal: Vector2i = _world_to_cell(target_pos)
	# If player stands slightly overlapping a padded cell, pick nearest open neighbor
	if _blocked[goal.y * _cols + goal.x] == 1:
		var found := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx: int = clampi(goal.x + dx, 0, _cols - 1)
				var ny: int = clampi(goal.y + dy, 0, _rows - 1)
				if _blocked[ny * _cols + nx] == 0:
					goal = Vector2i(nx, ny)
					found = true
					break
			if found:
				break
	if not force and goal == _last_goal_cell:
		return
	_last_goal_cell = goal

	var total: int = _cols * _rows
	for i in range(total):
		_dist_field[i] = 99999

	var goal_idx: int = goal.y * _cols + goal.x
	_dist_field[goal_idx] = 0

	var queue: Array[Vector2i] = [goal]
	var head: int = 0
	const DIRS: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: int = _dist_field[cur.y * _cols + cur.x]
		for d_vec in DIRS:
			var nx: int = cur.x + d_vec.x
			var ny: int = cur.y + d_vec.y
			if nx < 0 or nx >= _cols or ny < 0 or ny >= _rows:
				continue
			var n_idx: int = ny * _cols + nx
			if _blocked[n_idx] == 1:
				continue
			# Prevent corner cutting diagonally through solid walls
			var is_diag: bool = d_vec.x != 0 and d_vec.y != 0
			if is_diag:
				if _blocked[cur.y * _cols + nx] == 1 or _blocked[ny * _cols + cur.x] == 1:
					continue
			var step_cost: int = 14 if is_diag else 10
			var new_d: int = cur_d + step_cost
			if new_d < _dist_field[n_idx]:
				_dist_field[n_idx] = new_d
				queue.append(Vector2i(nx, ny))


func get_flow_dir(from_pos: Vector2, target_pos: Vector2) -> Vector2:
	var direct: Vector2 = target_pos - from_pos
	var d_len: float = direct.length()
	if d_len < 1.0:
		return Vector2.ZERO
	# Fast path: unobstructed direct line of sight!
	if solid_walls.is_empty() or not segment_hits_wall(from_pos, target_pos, 14.0):
		return direct / d_len

	var c: Vector2i = _world_to_cell(from_pos)
	var best_cell: Vector2i = c
	var best_dist: int = _dist_field[c.y * _cols + c.x]
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx: int = c.x + dx
			var ny: int = c.y + dy
			if nx < 0 or nx >= _cols or ny < 0 or ny >= _rows:
				continue
			var n_idx: int = ny * _cols + nx
			if _blocked[n_idx] == 1:
				continue
			if dx != 0 and dy != 0:
				if _blocked[c.y * _cols + nx] == 1 or _blocked[ny * _cols + c.x] == 1:
					continue
			var nd: int = _dist_field[n_idx]
			if nd < best_dist:
				best_dist = nd
				best_cell = Vector2i(nx, ny)

	if best_cell == c:
		return direct / d_len
	var steer: Vector2 = _cell_to_world(best_cell) - from_pos
	if steer.length_squared() < 1.0:
		return direct / d_len
	return steer.normalized()


func resolve_wall_push(pos: Vector2, radius: float) -> Vector2:
	var p: Vector2 = pos
	var bound: Vector2 = half_size - Vector2(radius + 14.0, radius + 14.0)
	p.x = clampf(p.x, -bound.x, bound.x)
	p.y = clampf(p.y, -bound.y, bound.y)

	for r in solid_walls:
		var closest := Vector2(
			clampf(p.x, r.position.x, r.end.x),
			clampf(p.y, r.position.y, r.end.y)
		)
		var diff: Vector2 = p - closest
		var d_sq: float = diff.length_squared()
		if d_sq < radius * radius:
			if d_sq > 0.0001:
				var d: float = sqrt(d_sq)
				p = closest + (diff / d) * radius
			else:
				# Center is inside wall rect — push out along shallowest axis
				var dx_l: float = absf(p.x - r.position.x)
				var dx_r: float = absf(r.end.x - p.x)
				var dy_t: float = absf(p.y - r.position.y)
				var dy_b: float = absf(r.end.y - p.y)
				var m: float = minf(minf(dx_l, dx_r), minf(dy_t, dy_b))
				if m == dx_l:
					p.x = r.position.x - radius
				elif m == dx_r:
					p.x = r.end.x + radius
				elif m == dy_t:
					p.y = r.position.y - radius
				else:
					p.y = r.end.y + radius
	p.x = clampf(p.x, -bound.x, bound.x)
	p.y = clampf(p.y, -bound.y, bound.y)
	return p


func point_in_wall(pos: Vector2, radius: float = 0.0) -> bool:
	for r in solid_walls:
		if r.grow(radius).has_point(pos):
			return true
	return false


func segment_hits_wall(a: Vector2, b: Vector2, pad: float = 0.0) -> bool:
	return bool(raycast_walls(a, b, pad)["hit"])


func raycast_walls(a: Vector2, b: Vector2, pad: float = 0.0) -> Dictionary:
	var best_t: float = 1.0001
	var hit_any: bool = false
	var dir: Vector2 = b - a
	for raw_r in solid_walls:
		var r: Rect2 = raw_r.grow(pad) if pad > 0.0 else raw_r
		var t_min: float = 0.0
		var t_max: float = 1.0

		if absf(dir.x) < 0.00001:
			if a.x < r.position.x or a.x > r.end.x:
				continue
		else:
			var inv_x: float = 1.0 / dir.x
			var t1: float = (r.position.x - a.x) * inv_x
			var t2: float = (r.end.x - a.x) * inv_x
			if t1 > t2:
				var tmp := t1; t1 = t2; t2 = tmp
			t_min = maxf(t_min, t1)
			t_max = minf(t_max, t2)
			if t_min > t_max:
				continue

		if absf(dir.y) < 0.00001:
			if a.y < r.position.y or a.y > r.end.y:
				continue
		else:
			var inv_y: float = 1.0 / dir.y
			var t3: float = (r.position.y - a.y) * inv_y
			var t4: float = (r.end.y - a.y) * inv_y
			if t3 > t4:
				var tmp2 := t3; t3 = t4; t4 = tmp2
			t_min = maxf(t_min, t3)
			t_max = minf(t_max, t4)
			if t_min > t_max:
				continue

		if t_min >= 0.0 and t_min < best_t:
			best_t = t_min
			hit_any = true

	if hit_any:
		return {"hit": true, "t": best_t, "point": a + dir * best_t}
	return {"hit": false, "t": 1.0, "point": b}
