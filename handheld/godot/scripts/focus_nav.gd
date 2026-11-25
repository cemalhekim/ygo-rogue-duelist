class_name FocusNav
## Focus movement by rule (handheld design §3): the nearest focusable rect (|dx|+|dy| between centres) inside a 90°
## cone in the pressed direction. Returns -1 when nothing lies that way.

static func nearest(rects: Array, from: int, d: Vector2i) -> int:
	if from < 0 or from >= rects.size():
		return -1
	var c: Vector2 = (rects[from] as Rect2).get_center()
	var best := -1
	var best_cost := INF
	for i in rects.size():
		if i == from:
			continue
		var delta: Vector2 = (rects[i] as Rect2).get_center() - c
		var along := delta.x * d.x + delta.y * d.y
		var across := absf(delta.y) if d.x != 0 else absf(delta.x)
		if along <= 0.0 or across > along:
			continue
		var cost := absf(delta.x) + absf(delta.y)
		if cost < best_cost:
			best_cost = cost
			best = i
	return best

## nearest(), and when the cone finds nothing the closest rect that lies wholly beyond the edge of `from` that way: a
## wide part outside the cone (a strip above the shelves, a button row far below a slot) is still reached.
static func toward(rects: Array, from: int, d: Vector2i) -> int:
	var to := nearest(rects, from, d)
	if to >= 0 or from < 0 or from >= rects.size():
		return to
	var src: Rect2 = rects[from]
	var c := src.get_center()
	var best := INF
	for i in rects.size():
		var r: Rect2 = rects[i]
		var gap := r.position.y - src.end.y if d.y > 0 else (src.position.y - r.end.y if d.y < 0 else (r.position.x - src.end.x if d.x > 0 else src.position.x - r.end.x))
		if i != from and gap > 0.0 and r.get_center().distance_to(c) < best:
			best = r.get_center().distance_to(c)
			to = i
	return to

## The rect closest to `point` (a fallback landing spot when a direction finds nothing).
static func closest(rects: Array, point: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in rects.size():
		var dist := (rects[i] as Rect2).get_center().distance_to(point)
		if dist < best_d:
			best_d = dist
			best = i
	return best
