class_name ExtraMinigames
extends RefCounted

## 4 Complete Playable Hand-Drawn Pastel Minigame Widgets for Candy Bunny Tower v2.0:
## 1. CandyWaterSortWidget (糖浆倒水排序 — inspired by P&S WaterSortPuzzleGame)
## 2. CandyMemoryWidget    (糖果翻牌记忆 — inspired by P&S DTT.MinigameMemory)
## 3. CandyPlinkoWidget    (糖果弹珠台   — inspired by P&S PlinkoMiniGamePopup)
## 4. BakeryScrubWidget    (烘焙揉面烤甜点 — inspired by P&S BakeryMiniGamePopup + ScrubbingMechanic)


# ==============================================================================
# 1. CandyWaterSortWidget — 糖浆倒水排序
# ==============================================================================
class CandyWaterSortWidget extends VBoxContainer:
	signal reward_earned()

	class WaterSortCanvas extends Control:
		signal state_changed(level_num: int, moves: int, won: bool, hint_text: String)
		signal level_cleared(level_num: int, moves: int)

		const CAPACITY: int = 4
		const TUBE_COUNT: int = 6
		const SYRUP_COLORS: Array[Color] = [
			Color("#F99BB8"), # 0: 草莓粉
			Color("#9ADCC2"), # 1: 薄荷绿
			Color("#FFE07A"), # 2: 鹅黄柠檬
			Color("#CBB2F0"), # 3: 薰衣草紫
		]
		const SYRUP_HIGHLIGHTS: Array[Color] = [
			Color("#FFD7E5"),
			Color("#D5F4E7"),
			Color("#FFF5C6"),
			Color("#EAE0FA"),
		]
		const SYRUP_NAMES: Array[String] = ["草莓粉", "薄荷绿", "柠檬黄", "薰衣草"]

		var level_num: int = 1
		var moves: int = 0
		var won: bool = false
		var tubes: Array = [] # Array of Array[int]
		var initial_tubes: Array = []
		var undo_stack: Array = []
		var selected_idx: int = -1

		var _lifts: Array[float] = []
		var _wobbles: Array[float] = []
		var _tube_rects: Array[Rect2] = []
		var _pour_fx: Dictionary = {}
		var _particles: Array = []
		var _t: float = 0.0
		var _mascot_speech: String = "把同色糖浆倒在一起吧~"
		var _mascot_tex: Texture2D = null

		func _init() -> void:
			texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			custom_minimum_size = Vector2(0.0, 520.0)
			if ResourceLoader.exists("res://assets/art/bunnies/lop_cinnamoroll.png"):
				_mascot_tex = ResourceLoader.load("res://assets/art/bunnies/lop_cinnamoroll.png") as Texture2D
			size_flags_horizontal = Control.SIZE_EXPAND_FILL
			size_flags_vertical = Control.SIZE_EXPAND_FILL
			clip_contents = true
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			for _i in range(TUBE_COUNT):
				_lifts.append(0.0)
				_wobbles.append(0.0)
				_tube_rects.append(Rect2())
			start_new_level(1)

		func start_new_level(lv: int) -> void:
			level_num = maxi(1, lv)
			moves = 0
			won = false
			selected_idx = -1
			_mascot_speech = "把同色糖浆倒在一起吧~"
			undo_stack.clear()
			_pour_fx.clear()
			_particles.clear()
			for i in range(TUBE_COUNT):
				_lifts[i] = 0.0
				_wobbles[i] = 0.0

			# Generate guaranteed-solvable 4-color + 2-empty puzzle
			var pool: Array[int] = []
			for c in range(4):
				for _k in range(CAPACITY):
					pool.append(c)

			var generated: Array = []
			for _attempt in range(25):
				pool.shuffle()
				generated.clear()
				var all_mixed: bool = true
				for t_i in range(4):
					var tube: Array = []
					for layer_i in range(CAPACITY):
						tube.append(pool[t_i * CAPACITY + layer_i])
					if _is_tube_complete(tube):
						all_mixed = false
						break
					generated.append(tube)
				if all_mixed:
					break
			generated.append([])
			generated.append([])

			tubes = _clone_tubes(generated)
			initial_tubes = _clone_tubes(generated)
			state_changed.emit(level_num, moves, won, "点击糖浆瓶，把同色糖浆倒入同色顶层或空瓶！")
			queue_redraw()

		func reset_level() -> void:
			if initial_tubes.is_empty():
				start_new_level(level_num)
				return
			CandyTheme.play_sfx("click")
			tubes = _clone_tubes(initial_tubes)
			undo_stack.clear()
			moves = 0
			won = false
			selected_idx = -1
			_pour_fx.clear()
			state_changed.emit(level_num, moves, won, "已重置本关，再来试一次吧～")
			queue_redraw()

		func undo_move() -> void:
			if undo_stack.is_empty() or won:
				return
			CandyTheme.play_sfx("click")
			var prev_v: Variant = undo_stack.pop_back()
			if prev_v is Array:
				tubes = _clone_tubes(prev_v as Array)
			moves = maxi(0, moves - 1)
			selected_idx = -1
			state_changed.emit(level_num, moves, won, "已撤销上一步倒糖浆！")
			queue_redraw()

		func can_undo() -> bool:
			return not undo_stack.is_empty() and not won

		func _clone_tubes(src: Array) -> Array:
			var out: Array = []
			for t_v in src:
				var copy_t: Array = []
				if t_v is Array:
					for item in (t_v as Array):
						copy_t.append(int(item))
				out.append(copy_t)
			return out

		func _is_tube_complete(tube: Array) -> bool:
			if tube.size() != CAPACITY:
				return false
			var first_c: int = int(tube[0])
			for item in tube:
				if int(item) != first_c:
					return false
			return true

		func _check_win() -> bool:
			for t_v in tubes:
				var tube: Array = t_v as Array
				if tube.is_empty():
					continue
				if not _is_tube_complete(tube):
					return false
			return true

		func _process(delta: float) -> void:
			if not is_visible_in_tree():
				return
			_t += delta
			for i in range(TUBE_COUNT):
				var target_lift: float = 1.0 if i == selected_idx else 0.0
				if absf(_lifts[i] - target_lift) > 0.005:
					_lifts[i] = lerpf(_lifts[i], target_lift, minf(1.0, delta * 14.0))
				if _wobbles[i] > 0.0:
					_wobbles[i] = maxf(0.0, _wobbles[i] - delta * 3.8)

			if not _pour_fx.is_empty():
				var p_t: float = float(_pour_fx.get("t", 0.0)) + delta * 3.4
				if p_t >= 1.0:
					_pour_fx.clear()
				else:
					_pour_fx["t"] = p_t

			for i in range(_particles.size() - 1, -1, -1):
				var pt: Dictionary = _particles[i] as Dictionary
				var vel: Vector2 = pt["vel"] as Vector2
				vel.y += 280.0 * delta
				pt["vel"] = vel
				pt["pos"] = (pt["pos"] as Vector2) + vel * delta
				pt["life"] = float(pt["life"]) - delta
				if float(pt["life"]) <= 0.0:
					_particles.remove_at(i)

			queue_redraw()

		func _gui_input(event: InputEvent) -> void:
			if not (event is InputEventMouseButton):
				return
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
				return
			if won:
				return
			var p: Vector2 = mb.position
			var hit_idx: int = -1
			for i in range(_tube_rects.size()):
				var r: Rect2 = _tube_rects[i]
				if r.grow(10.0).has_point(p):
					hit_idx = i
					break
			if hit_idx < 0:
				if selected_idx >= 0:
					selected_idx = -1
					queue_redraw()
				return
			_handle_tube_click(hit_idx)

		func _handle_tube_click(idx: int) -> void:
			var clicked_tube: Array = tubes[idx] as Array
			if selected_idx < 0:
				if clicked_tube.is_empty():
					CandyTheme.play_sfx("click")
					_wobbles[idx] = 0.7
					state_changed.emit(level_num, moves, won, "这个糖浆瓶是空的，先选一个有糖浆的瓶子吧～")
					return
				selected_idx = idx
				CandyTheme.play_sfx("click")
				var top_c: int = int(clicked_tube[clicked_tube.size() - 1])
				var top_name: String = SYRUP_NAMES[clampi(top_c, 0, SYRUP_NAMES.size() - 1)]
				_mascot_speech = "已端起%s糖浆！点同色或空瓶倒入~" % top_name
				state_changed.emit(level_num, moves, won, "已端起「%s糖浆」，点目标瓶子倒入！" % top_name)
				queue_redraw()
				return

			if selected_idx == idx:
				selected_idx = -1
				CandyTheme.play_sfx("click")
				_mascot_speech = "把同色糖浆倒在一起吧~"
				state_changed.emit(level_num, moves, won, "已放下糖浆瓶，继续选择吧～")
				queue_redraw()
				return

			var src: Array = tubes[selected_idx] as Array
			var dst: Array = tubes[idx] as Array
			if src.is_empty():
				selected_idx = -1
				return

			var src_color: int = int(src[src.size() - 1])
			var can_pour: bool = dst.size() < CAPACITY and (dst.is_empty() or int(dst[dst.size() - 1]) == src_color)
			if not can_pour:
				CandyTheme.play_sfx("error")
				_wobbles[idx] = 1.0
				selected_idx = -1
				_mascot_speech = "只能倒入同色顶层或空瓶哦~"
				state_changed.emit(level_num, moves, won, "哎呀！只能倒入顶部同色糖浆或空瓶哦～")
				queue_redraw()
				return

			# Valid pour: save undo snapshot and move contiguous top matching layers
			undo_stack.append(_clone_tubes(tubes))
			if undo_stack.size() > 40:
				undo_stack.remove_at(0)

			var poured_count: int = 0
			while not src.is_empty() and dst.size() < CAPACITY and int(src[src.size() - 1]) == src_color:
				dst.append(int(src.pop_back()))
				poured_count += 1

			var from_rect: Rect2 = _tube_rects[selected_idx]
			var to_rect: Rect2 = _tube_rects[idx]
			var syrup_col: Color = SYRUP_COLORS[clampi(src_color, 0, SYRUP_COLORS.size() - 1)]
			_pour_fx = {
				"from": Vector2(from_rect.get_center().x, from_rect.position.y - 16.0),
				"to": Vector2(to_rect.get_center().x, to_rect.position.y + 8.0),
				"col": syrup_col,
				"t": 0.0,
			}
			_spawn_splash(Vector2(to_rect.get_center().x, to_rect.position.y + 18.0), syrup_col, 10)

			moves += 1
			selected_idx = -1
			CandyTheme.play_sfx("pop")

			if _is_tube_complete(dst):
				CandyTheme.play_sfx("sparkle")
				_spawn_stars(Vector2(to_rect.get_center().x, to_rect.position.y - 8.0), 10)
				_mascot_speech = "太棒啦！又调好一瓶闪亮糖浆！"
			else:
				_mascot_speech = "倒得真漂亮！把同色糖浆倒在一起吧~"

			if _check_win():
				won = true
				CandyTheme.play_sfx("unlock")
				_spawn_stars(Vector2(size.x * 0.5, size.y * 0.35), 26)
				_mascot_speech = "好耶！甜丝丝满分通关啦~"
				state_changed.emit(level_num, moves, true, "🎉 第 %d 关完美调配！共用 %d 步！" % [level_num, moves])
				level_cleared.emit(level_num, moves)
			else:
				state_changed.emit(level_num, moves, false, "倒入了 %d 层「%s糖浆」！" % [poured_count, SYRUP_NAMES[clampi(src_color, 0, SYRUP_NAMES.size() - 1)]])
			queue_redraw()

		func _spawn_splash(origin: Vector2, col: Color, count: int) -> void:
			for _i in range(count):
				var ang: float = randf_range(-PI * 0.9, -PI * 0.1)
				var spd: float = randf_range(55.0, 145.0)
				_particles.append({
					"pos": origin,
					"vel": Vector2(cos(ang) * spd, sin(ang) * spd),
					"r": randf_range(4.0, 7.5),
					"col": col,
					"star": false,
					"life": randf_range(0.35, 0.6),
				})

		func _spawn_stars(origin: Vector2, count: int) -> void:
			var star_cols: Array[Color] = [CandyTheme.STAR_YELLOW, CandyTheme.PINK_BRIGHT, CandyTheme.MINT_DARK, CandyTheme.LAVENDER]
			for i in range(count):
				var ang: float = float(i) / float(maxi(1, count)) * TAU + randf_range(-0.2, 0.2)
				var spd: float = randf_range(65.0, 195.0)
				_particles.append({
					"pos": origin,
					"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 65.0),
					"r": randf_range(6.0, 11.0),
					"col": star_cols[i % star_cols.size()],
					"star": true,
					"life": randf_range(0.55, 1.0),
				})

		func _draw() -> void:
			var w: float = size.x
			var h: float = size.y
			if w < 20.0 or h < 20.0:
				return

			# Cozy cream-butter candy alchemy room backdrop
			draw_style_box(CandyTheme.make_panel_style(Color("#FFF7EB"), CandyTheme.COCOA, 3, 20, 0, 0, 0), Rect2(Vector2.ZERO, size))
			# Subtle pastel vertical wallpaper stripes
			var stripe_w: float = maxf(36.0, w / 12.0)
			for s_i in range(14):
				if s_i % 2 == 0:
					var sx: float = 6.0 + float(s_i) * stripe_w
					if sx < w - 6.0:
						draw_rect(Rect2(sx, 6.0, minf(stripe_w, w - 6.0 - sx), h - 12.0), Color(CandyTheme.PINK.r, CandyTheme.PINK.g, CandyTheme.PINK.b, 0.14))

			# Festive pastel bunting pennants draped across top
			var flag_cols: Array[Color] = [CandyTheme.PINK, CandyTheme.STAR_YELLOW, CandyTheme.MINT, CandyTheme.LAVENDER]
			var flag_n: int = 10
			for f_i in range(flag_n):
				var u0: float = float(f_i) / float(flag_n)
				var u1: float = float(f_i + 1) / float(flag_n)
				var p0: Vector2 = Vector2(lerpf(18.0, w - 18.0, u0), 12.0 + sin(u0 * PI) * 16.0)
				var p1: Vector2 = Vector2(lerpf(18.0, w - 18.0, u1), 12.0 + sin(u1 * PI) * 16.0)
				var mid: Vector2 = (p0 + p1) * 0.5 + Vector2(0.0, 20.0)
				var tri: PackedVector2Array = PackedVector2Array([p0, p1, mid])
				draw_colored_polygon(tri, flag_cols[f_i % flag_cols.size()])
				var tc: PackedVector2Array = PackedVector2Array([p0, p1, mid, p0])
				draw_polyline(tc, CandyTheme.COCOA, 1.8, true)

			# Cheering Pastel Bunny Mascot + Speech Bubble above the wooden candy shelf!
			var mascot_y: float = clampf(h * 0.21, 98.0, 152.0)
			var mascot_x: float = clampf(w * 0.21, 108.0, 156.0)
			var mascot_expr: String = "sparkle" if won else ("wink" if selected_idx >= 0 else "happy")

			# Soft cozy circular cushion halo behind bunny mascot (using crisp AI lop_cinnamoroll.png!)
			CandyTheme.draw_outlined_circle(self, Vector2(mascot_x, mascot_y + 4.0), 54.0, CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 2.4)
			if _mascot_tex != null:
				var bob_y: float = sin(_t * 4.0) * 3.0
				var m_size: float = 96.0
				draw_texture_rect(_mascot_tex, Rect2(mascot_x - m_size * 0.5, mascot_y - m_size * 0.5 + 2.0 + bob_y, m_size, m_size), false, Color.WHITE)
			else:
				CandyTheme.draw_cute_bunny(
					self,
					Vector2(mascot_x, mascot_y + 2.0),
					1.24,
					Color("#FFF7EE"),
					CandyTheme.PINK_BRIGHT,
					Color("#F9A6C0"),
					mascot_expr,
					CandyTheme.MINT,
					_t * 1.15,
					true,
					"upright"
				)
			# Little cheering sparkles beside bunny
			CandyTheme.draw_star_shape(self, Vector2(mascot_x - 56.0, mascot_y - 34.0 + sin(_t * 3.5) * 4.0), 8.5, 3.8, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)
			CandyTheme.draw_star_shape(self, Vector2(mascot_x + 54.0, mascot_y - 42.0 - sin(_t * 3.0) * 4.0), 7.5, 3.2, 4, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.4)

			# Speech Bubble right beside the cheering bunny mascot!
			var bub_x: float = mascot_x + 74.0
			var bub_w: float = maxf(220.0, w - bub_x - 24.0)
			var bub_h: float = 78.0
			var bub_y: float = mascot_y - bub_h * 0.5
			var bub_rect: Rect2 = Rect2(Vector2(bub_x, bub_y), Vector2(bub_w, bub_h))
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 20, 4, 0, 0), bub_rect)
			# Little speech tail triangle pointing left toward bunny
			var tail: PackedVector2Array = PackedVector2Array([
				Vector2(bub_x + 2.0, mascot_y - 10.0),
				Vector2(bub_x - 16.0, mascot_y + 2.0),
				Vector2(bub_x + 2.0, mascot_y + 12.0),
			])
			draw_colored_polygon(tail, CandyTheme.WHITE)
			draw_polyline(PackedVector2Array([tail[0], tail[1], tail[2]]), CandyTheme.COCOA, 2.8, true)

			var bub_tag: String = "奶霜糖糖 应援中 ✦"
			draw_string(CandyTheme.get_font(), Vector2(bub_x + 16.0, bub_y + 26.0), bub_tag, HORIZONTAL_ALIGNMENT_LEFT, bub_w - 32.0, 12, CandyTheme.PINK_DEEP)
			draw_string(CandyTheme.get_font(), Vector2(bub_x + 16.0, bub_y + 54.0), _mascot_speech, HORIZONTAL_ALIGNMENT_LEFT, bub_w - 32.0, 16, CandyTheme.COCOA_DARK)

			# Warm Hand-Drawn Wooden Candy Shelf resting prominently below centered tubes
			var shelf_y: float = clampf(h * 0.85, h - 102.0, h - 68.0)
			var shelf_rect: Rect2 = Rect2(Vector2(18.0, shelf_y), Vector2(w - 36.0, 28.0))
			# Carved underside wood brackets
			for bx in [48.0, w - 74.0]:
				var brk: PackedVector2Array = PackedVector2Array([
					Vector2(bx, shelf_y + 26.0),
					Vector2(bx + 26.0, shelf_y + 26.0),
					Vector2(bx + 18.0, shelf_y + 50.0),
					Vector2(bx + 6.0, shelf_y + 50.0),
				])
				draw_colored_polygon(brk, CandyTheme.CARAMEL_DEEP)
				var brk_c: PackedVector2Array = PackedVector2Array(brk); brk_c.append(brk[0])
				draw_polyline(brk_c, CandyTheme.COCOA, 2.4, true)
			# Main 2-tone wooden candy shelf plank
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL_DEEP, CandyTheme.COCOA, 3, 12, 5, 0, 0), shelf_rect)
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, Color.TRANSPARENT, 0, 9, 0, 0, 0), Rect2(Vector2(22.0, shelf_y + 3.0), Vector2(w - 44.0, 13.0)))
			draw_line(Vector2(36.0, shelf_y + 10.0), Vector2(w * 0.42, shelf_y + 10.0), Color(1.0, 0.94, 0.84, 0.42), 2.0, true)
			draw_line(Vector2(w * 0.56, shelf_y + 19.0), Vector2(w - 42.0, shelf_y + 19.0), Color(0.45, 0.28, 0.18, 0.30), 2.0, true)
			# Brass rivets on shelf ends
			CandyTheme.draw_outlined_circle(self, Vector2(34.0, shelf_y + 14.0), 4.0, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.5)
			CandyTheme.draw_outlined_circle(self, Vector2(w - 34.0, shelf_y + 14.0), 4.0, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.5)

			# Center & scale up the 6 glass candy syrup bottles generously!
			var margin_x: float = maxf(24.0, (w - 590.0) * 0.5)
			var avail_w: float = maxf(260.0, w - margin_x * 2.0)
			var step_x: float = avail_w / float(TUBE_COUNT)
			var tube_w: float = clampf(step_x * 0.72, 56.0, 78.0)
			var max_tube_h: float = maxf(210.0, shelf_y - (mascot_y + 92.0))
			var tube_h: float = clampf(max_tube_h * 0.88, 218.0, 306.0)
			var base_y: float = shelf_y - 2.0

			for i in range(TUBE_COUNT):
				var cx: float = margin_x + step_x * (float(i) + 0.5)
				var wob: float = sin(_wobbles[i] * 26.0) * 7.0 * _wobbles[i]
				var lift_px: float = _lifts[i] * 30.0
				var tx: float = cx - tube_w * 0.5 + wob
				var ty: float = base_y - tube_h - lift_px
				var rect: Rect2 = Rect2(Vector2(tx, ty), Vector2(tube_w, tube_h))
				_tube_rects[i] = rect

				# Ground shadow on wooden shelf
				CandyTheme.draw_ellipse_filled(self, Vector2(cx, shelf_y + 5.0), tube_w * 0.45 * (1.0 - _lifts[i] * 0.18), 6.5, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)

				# Selection golden halo
				if _lifts[i] > 0.1:
					var glow: Rect2 = rect.grow(6.0)
					draw_style_box(CandyTheme.make_panel_style(Color(CandyTheme.STAR_YELLOW.r, CandyTheme.STAR_YELLOW.g, CandyTheme.STAR_YELLOW.b, 0.46 * _lifts[i]), CandyTheme.STAR_GOLD, 2, 24, 0, 0, 0), glow)

				_draw_glass_tube(rect, tubes[i] as Array)

			# Animated pouring arc
			if not _pour_fx.is_empty():
				var p_from: Vector2 = _pour_fx["from"] as Vector2
				var p_to: Vector2 = _pour_fx["to"] as Vector2
				var p_col: Color = _pour_fx["col"] as Color
				var p_t: float = float(_pour_fx["t"])
				var ctrl: Vector2 = (p_from + p_to) * 0.5 + Vector2(0.0, -64.0)
				var pts: PackedVector2Array = PackedVector2Array()
				var segs: int = 14
				for s_i in range(segs + 1):
					var u: float = float(s_i) / float(segs)
					var inv: float = 1.0 - u
					var pt: Vector2 = inv * inv * p_from + 2.0 * inv * u * ctrl + u * u * p_to
					pts.append(pt)
				var alpha: float = clampf(1.2 - p_t, 0.0, 1.0)
				draw_polyline(pts, Color(p_col.r, p_col.g, p_col.b, alpha), 11.0, true)
				draw_polyline(pts, Color(1.0, 1.0, 1.0, alpha * 0.72), 3.8, true)

			# Splash & Star particles
			for pt_v in _particles:
				var pt: Dictionary = pt_v as Dictionary
				var pos: Vector2 = pt["pos"] as Vector2
				var r: float = float(pt["r"])
				var col: Color = pt["col"] as Color
				var a: float = clampf(float(pt["life"]) * 1.6, 0.0, 1.0)
				var c_a: Color = Color(col.r, col.g, col.b, a)
				if bool(pt["star"]):
					CandyTheme.draw_star_shape(self, pos, r, r * 0.46, 5, c_a, Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a), 1.6, _t * 4.0)
				else:
					draw_circle(pos, r, c_a)
					draw_arc(pos, r, 0.0, TAU, 12, Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a * 0.7), 1.4, true)

			# Win banner overlay
			if won:
				var ban: Rect2 = Rect2(Vector2(w * 0.10, h * 0.36), Vector2(w * 0.80, 122.0))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.STAR_GOLD, 4, 22, 6, 0, 0), ban)
				draw_string(CandyTheme.get_font(), Vector2(ban.position.x, ban.position.y + 48.0), "✨ 糖浆调配完美通关！ ✨", HORIZONTAL_ALIGNMENT_CENTER, ban.size.x, 23, CandyTheme.COCOA_DARK)
				draw_string(CandyTheme.get_font(), Vector2(ban.position.x, ban.position.y + 84.0), "第 %d 关仅用 %d 步 · 点击下方「下一关」继续赢奖励！" % [level_num, moves], HORIZONTAL_ALIGNMENT_CENTER, ban.size.x, 14, CandyTheme.COCOA_SOFT)

		func _draw_glass_tube(rect: Rect2, layers: Array) -> void:
			var pad: float = 5.5
			var inner_w: float = rect.size.x - pad * 2.0
			var inner_h: float = rect.size.y - 34.0
			var layer_h: float = inner_h / float(CAPACITY)
			var bottom_y: float = rect.end.y - 6.0

			# Translucent glossy pastel glass body
			draw_style_box(CandyTheme.make_panel_style(Color(1.0, 0.99, 0.97, 0.86), CandyTheme.COCOA, 3, 22, 0, 0, 0), rect)

			# Syrup layers from bottom up
			for l_i in range(layers.size()):
				var col_idx: int = clampi(int(layers[l_i]), 0, SYRUP_COLORS.size() - 1)
				var fill_c: Color = SYRUP_COLORS[col_idx]
				var hi_c: Color = SYRUP_HIGHLIGHTS[col_idx]
				var ly: float = bottom_y - float(l_i + 1) * layer_h
				var l_rect: Rect2 = Rect2(Vector2(rect.position.x + pad, ly), Vector2(inner_w, layer_h + 1.0))
				var rad_b: int = 16 if l_i == 0 else 2
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.bg_color = fill_c
				sb.corner_radius_bottom_left = rad_b
				sb.corner_radius_bottom_right = rad_b
				sb.corner_radius_top_left = 5 if l_i == layers.size() - 1 else 0
				sb.corner_radius_top_right = 5 if l_i == layers.size() - 1 else 0
				draw_style_box(sb, l_rect)

				# Glossy liquid meniscus + effervescent sugar bubbles
				if l_i == layers.size() - 1:
					CandyTheme.draw_ellipse_filled(self, Vector2(rect.get_center().x, ly + 2.5), inner_w * 0.46, 4.5, 0.0, hi_c, Color.TRANSPARENT, 0.0)
				draw_circle(Vector2(l_rect.position.x + inner_w * 0.28, ly + layer_h * 0.56), 3.4, Color(1.0, 1.0, 1.0, 0.62))
				draw_circle(Vector2(l_rect.position.x + inner_w * 0.72, ly + layer_h * 0.35), 2.5, Color(1.0, 1.0, 1.0, 0.52))

			# Dual crisp glass specular streaks (left primary sheen + right subtle rim)
			draw_line(Vector2(rect.position.x + 11.5, rect.position.y + 24.0), Vector2(rect.position.x + 11.5, rect.end.y - 22.0), Color(1.0, 1.0, 1.0, 0.74), 5.0, true)
			draw_line(Vector2(rect.end.x - 9.0, rect.position.y + 30.0), Vector2(rect.end.x - 9.0, rect.end.y - 32.0), Color(1.0, 1.0, 1.0, 0.42), 2.4, true)

			# Cork rim collar + flared glass bottle lip
			var cork_rim: Rect2 = Rect2(Vector2(rect.position.x - 2.0, rect.position.y - 10.0), Vector2(rect.size.x + 4.0, 9.0))
			draw_style_box(CandyTheme.make_panel_style(Color("#E3B486"), CandyTheme.COCOA, 2, 5, 0, 0, 0), cork_rim)
			var neck: Rect2 = Rect2(Vector2(rect.position.x - 5.0, rect.position.y - 4.0), Vector2(rect.size.x + 10.0, 12.0))
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 6, 0, 0, 0), neck)

			# Cute pastel neck ribbon tied around each candy bottle!
			var bow_col: Color = CandyTheme.PINK_DEEP
			if not layers.is_empty():
				var dom_idx: int = clampi(int(layers[0]), 0, SYRUP_COLORS.size() - 1)
				bow_col = SYRUP_COLORS[dom_idx].darkened(0.08)
			draw_line(Vector2(rect.position.x + 3.0, rect.position.y + 13.0), Vector2(rect.end.x - 3.0, rect.position.y + 13.0), bow_col, 4.2, true)
			CandyTheme.draw_ribbon_bow(self, Vector2(rect.get_center().x, rect.position.y + 14.0), 8.2, bow_col, CandyTheme.COCOA)

			# Snug cork stopper + floating golden star crown when bottle is complete!
			if _is_tube_complete(layers):
				var cork: Rect2 = Rect2(Vector2(rect.get_center().x - 16.0, rect.position.y - 24.0), Vector2(32.0, 17.0))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 2, 6, 0, 0, 0), cork)
				CandyTheme.draw_star_shape(self, Vector2(rect.get_center().x, rect.position.y - 34.0 + sin(_t * 4.0) * 3.0), 10.5, 4.8, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)

	var canvas: WaterSortCanvas
	var lbl_info: Label
	var lbl_hint: Label
	var btn_undo: Button
	var btn_reset: Button
	var btn_next: Button

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 8)

		var top_pill: PanelContainer = PanelContainer.new()
		top_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.SKY.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 2, 14, 0, 10, 6))
		add_child(top_pill)

		var tvb: VBoxContainer = VBoxContainer.new()
		tvb.add_theme_constant_override("separation", 2)
		top_pill.add_child(tvb)

		lbl_info = CandyTheme.make_label("糖浆倒水排序 · 第 1 关 · 步数 0", 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		tvb.add_child(lbl_info)
		lbl_hint = CandyTheme.make_label("点击糖浆瓶，把同色糖浆倒入同色顶层或空瓶！", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		tvb.add_child(lbl_hint)

		canvas = WaterSortCanvas.new()
		canvas.state_changed.connect(_on_state_changed)
		canvas.level_cleared.connect(_on_level_cleared)
		add_child(canvas)

		var btn_hb: HBoxContainer = HBoxContainer.new()
		btn_hb.add_theme_constant_override("separation", 8)
		add_child(btn_hb)

		btn_undo = Button.new()
		btn_undo.text = "撤销上步"
		btn_undo.custom_minimum_size = Vector2(0.0, 44.0)
		btn_undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CandyTheme.style_button(btn_undo, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn_undo.pressed.connect(func() -> void: canvas.undo_move())
		btn_hb.add_child(btn_undo)

		btn_reset = Button.new()
		btn_reset.text = "重置本关"
		btn_reset.custom_minimum_size = Vector2(0.0, 44.0)
		btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CandyTheme.style_button(btn_reset, CandyTheme.PINK, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn_reset.pressed.connect(func() -> void: canvas.reset_level())
		btn_hb.add_child(btn_reset)

		btn_next = Button.new()
		btn_next.text = "✦ 换一题"
		btn_next.custom_minimum_size = Vector2(0.0, 44.0)
		btn_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CandyTheme.style_button(btn_next, CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn_next.pressed.connect(_on_next_pressed)
		btn_hb.add_child(btn_next)

		_sync_buttons(false)

	func _on_state_changed(lv: int, mv: int, is_won: bool, hint: String) -> void:
		lbl_info.text = "糖浆倒水排序 · 第 %d 关 · 步数 %d" % [lv, mv]
		lbl_hint.text = hint
		_sync_buttons(is_won)

	func _sync_buttons(is_won: bool) -> void:
		if btn_undo != null:
			btn_undo.disabled = not canvas.can_undo()
		if btn_next != null:
			btn_next.text = "✦ 下一关 →" if is_won else "✦ 换一题"
			CandyTheme.style_button(btn_next, CandyTheme.STAR_YELLOW if is_won else CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 3, 15)

	func _on_next_pressed() -> void:
		CandyTheme.play_sfx("pop")
		var next_lv: int = canvas.level_num + 1 if canvas.won else canvas.level_num
		canvas.start_new_level(next_lv)

	func _on_level_cleared(lv: int, mv: int) -> void:
		var decor: int = mini(80, 25 + lv * 5)
		var stars: int = mini(45, 12 + lv * 3)
		var rewards: Array = [
			{"type": "decor_points", "amount": decor},
			{"type": "star_candy", "amount": stars},
			{"type": "sweetness", "amount": 20},
		]
		if RewardPipeline != null:
			RewardPipeline.grant(rewards, "minigame_watersort")
		if StatTracker != null:
			StatTracker.increment("minigames_played", 1.0)
		SignalBus.toast_message.emit("🧪 倒糖浆第 %d 关通关（%d步）！获 🎀+%d、⭐+%d、💗+20！" % [lv, mv, decor, stars])
		reward_earned.emit()


# ==============================================================================
# 2. CandyMemoryWidget — 糖果翻牌记忆 (4x3, 6 pairs)
# ==============================================================================
class CandyMemoryWidget extends VBoxContainer:
	signal reward_earned()

	class MemoryCard extends Control:
		signal card_clicked(card: MemoryCard)

		const CANDY_DEFS: Array = [
			{"id": "apple_candy", "name": "苹果糖", "bg": Color("#FFE0E4"), "col": Color("#F06277")},
			{"id": "strawberry_jelly", "name": "草莓果冻", "bg": Color("#FFE6F0"), "col": Color("#F78FB3")},
			{"id": "choco_truffle", "name": "巧克松露", "bg": Color("#F4E4D7"), "col": Color("#7D4E3B")},
			{"id": "macaron", "name": "马卡龙", "bg": Color("#EDE3FA"), "col": Color("#B898E8")},
			{"id": "star_candy", "name": "星星糖", "bg": Color("#FFF5D1"), "col": Color("#F8C95A")},
			{"id": "lollipop", "name": "棒棒糖", "bg": Color("#DCF4EA"), "col": Color("#6EC9A4")},
		]

		var card_index: int = 0
		var pair_id: int = 0
		var face_up: bool = false
		var matched: bool = false
		var _flip_t: float = 0.0
		var _pop_t: float = 0.0

		func _init(idx: int) -> void:
			card_index = idx
			custom_minimum_size = Vector2(0, 118)
			size_flags_horizontal = Control.SIZE_EXPAND_FILL
			size_flags_vertical = Control.SIZE_EXPAND_FILL
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		func setup(p_id: int) -> void:
			pair_id = p_id
			face_up = false
			matched = false
			_flip_t = 0.0
			_pop_t = 0.0
			queue_redraw()

		func reveal() -> void:
			face_up = true
			queue_redraw()

		func hide_card() -> void:
			face_up = false
			queue_redraw()

		func mark_matched() -> void:
			matched = true
			face_up = true
			_pop_t = 1.0
			queue_redraw()

		func _process(delta: float) -> void:
			var dirty: bool = false
			var target: float = 1.0 if face_up else 0.0
			if absf(_flip_t - target) > 0.005:
				_flip_t = move_toward(_flip_t, target, delta * 5.2)
				dirty = true
			if _pop_t > 0.0:
				_pop_t = maxf(0.0, _pop_t - delta * 2.5)
				dirty = true
			if dirty:
				queue_redraw()

		func _gui_input(event: InputEvent) -> void:
			if event is InputEventMouseButton:
				var mb: InputEventMouseButton = event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					card_clicked.emit(self)

		func _draw() -> void:
			var w: float = size.x
			var h: float = size.y
			if w < 10.0 or h < 10.0:
				return
			var squash: float = maxf(0.06, absf(cos(_flip_t * PI)))
			var bump: float = sin(_pop_t * PI) * 5.0
			var draw_w: float = (w - 6.0) * squash + bump * 0.5
			var draw_h: float = (h - 6.0) + bump * 0.5
			var rect: Rect2 = Rect2(Vector2((w - draw_w) * 0.5, (h - draw_h) * 0.5), Vector2(draw_w, draw_h))

			var show_front: bool = (_flip_t >= 0.5)
			if not show_front:
				# Pastel card back with cute bunny ears & sparkle
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.LAVENDER, CandyTheme.COCOA, 3, 16, 3, 0, 0), rect)
				if squash > 0.35:
					var inner: Rect2 = rect.grow(-6.0)
					draw_style_box(CandyTheme.make_panel_style(CandyTheme.LAVENDER.lerp(CandyTheme.WHITE, 0.42), CandyTheme.WHITE, 2, 12, 0, 0, 0), inner)
					var c: Vector2 = rect.get_center()
					CandyTheme.draw_ellipse_filled(self, c + Vector2(-9.0 * squash, -16.0), 5.0 * squash, 12.0, -0.16, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
					CandyTheme.draw_ellipse_filled(self, c + Vector2(9.0 * squash, -16.0), 5.0 * squash, 12.0, 0.16, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
					CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, 4.0), 14.0 * minf(1.0, squash + 0.15), CandyTheme.WHITE, CandyTheme.COCOA, 2.0)
					draw_string(CandyTheme.get_font(), Vector2(rect.position.x, c.y + 10.0), "?", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 18, CandyTheme.LAVENDER_DEEP)
				return

			var cdef: Dictionary = CANDY_DEFS[clampi(pair_id, 0, CANDY_DEFS.size() - 1)] as Dictionary
			var bg_col: Color = CandyTheme.GREEN_SOFT if matched else (cdef["bg"] as Color)
			var border_col: Color = CandyTheme.GREEN_MATCH if matched else CandyTheme.COCOA
			draw_style_box(CandyTheme.make_panel_style(bg_col, border_col, 3, 16, 3, 0, 0), rect)

			if squash > 0.35:
				var icon_c: Vector2 = Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.42)
				_draw_memory_candy(str(cdef["id"]), icon_c, minf(rect.size.x, rect.size.y) * 0.25, cdef["col"] as Color)
				draw_string(CandyTheme.get_font(), Vector2(rect.position.x, rect.end.y - 12.0), str(cdef["name"]), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 13, CandyTheme.COCOA_DARK)
				if matched:
					CandyTheme.draw_star_shape(self, Vector2(rect.end.x - 16.0, rect.position.y + 16.0), 9.0, 4.2, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.6)

		func _draw_memory_candy(cid: String, c: Vector2, r: float, col: Color) -> void:
			match cid:
				"apple_candy":
					# Wooden stick + glossy red candied apple + green leaf
					draw_line(c + Vector2(0.0, r * 0.6), c + Vector2(0.0, r * 1.38), CandyTheme.CARAMEL_DEEP, 4.2, true)
					CandyTheme.draw_outlined_circle(self, c, r * 0.85, col, CandyTheme.COCOA, 2.4)
					CandyTheme.draw_ellipse_filled(self, c + Vector2(r * 0.34, -r * 0.78), r * 0.38, r * 0.18, -0.35, Color("#7BCE86"), CandyTheme.COCOA, 1.8)
					draw_circle(c + Vector2(-r * 0.28, -r * 0.26), r * 0.2, Color(1.0, 1.0, 1.0, 0.78))
				"strawberry_jelly":
					# Wobbling jelly pudding dome + cream + mini strawberry
					var pts: PackedVector2Array = PackedVector2Array([
						c + Vector2(-r * 0.92, r * 0.68),
						c + Vector2(-r * 0.68, -r * 0.38),
						c + Vector2(0.0, -r * 0.64),
						c + Vector2(r * 0.68, -r * 0.38),
						c + Vector2(r * 0.92, r * 0.68),
					])
					draw_colored_polygon(pts, col)
					var closed: PackedVector2Array = PackedVector2Array(pts)
					closed.append(pts[0])
					draw_polyline(closed, CandyTheme.COCOA, 2.4, true)
					CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, -r * 0.38), r * 0.52, r * 0.24, 0.0, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
					CandyTheme.draw_strawberry(self, c + Vector2(0.0, -r * 0.74), r * 0.36)
				"choco_truffle":
					CandyTheme.draw_candy_icon(self, c, r * 0.92, "chocolate", col, true)
				"macaron":
					# Double-layer pastel macaron with creamy filling & star
					CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, r * 0.34), r * 0.92, r * 0.38, 0.0, col, CandyTheme.COCOA, 2.2)
					CandyTheme.draw_ellipse_filled(self, c, r * 0.88, r * 0.24, 0.0, CandyTheme.CREAM, CandyTheme.COCOA, 1.8)
					CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, -r * 0.32), r * 0.92, r * 0.40, 0.0, col.lightened(0.08), CandyTheme.COCOA, 2.2)
					CandyTheme.draw_star_shape(self, c + Vector2(0.0, -r * 0.42), r * 0.30, r * 0.14, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)
				"star_candy":
					CandyTheme.draw_star_shape(self, c, r * 1.05, r * 0.50, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.4)
					draw_circle(c + Vector2(-r * 0.22, -r * 0.05), 2.5, CandyTheme.COCOA_DARK)
					draw_circle(c + Vector2(r * 0.22, -r * 0.05), 2.5, CandyTheme.COCOA_DARK)
					draw_arc(c + Vector2(0.0, r * 0.08), r * 0.16, 0.15, PI - 0.15, 8, CandyTheme.COCOA_DARK, 1.8, true)
				_:
					# Swirl rainbow lollipop
					draw_line(c + Vector2(0.0, r * 0.52), c + Vector2(0.0, r * 1.38), CandyTheme.WHITE, 4.5, true)
					draw_line(c + Vector2(0.0, r * 0.52), c + Vector2(0.0, r * 1.38), CandyTheme.COCOA, 1.6, true)
					CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, -r * 0.08), r * 0.78, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2.4)
					draw_arc(c + Vector2(0.0, -r * 0.08), r * 0.52, 0.0, PI * 1.5, 18, CandyTheme.STAR_YELLOW, 4.0, true)
					draw_arc(c + Vector2(0.0, -r * 0.08), r * 0.26, PI * 0.4, PI * 1.9, 14, col, 3.6, true)
					CandyTheme.draw_ribbon_bow(self, c + Vector2(0.0, r * 0.68), r * 0.34, CandyTheme.PINK_DEEP, CandyTheme.COCOA)

	var lbl_info: Label
	var grid: GridContainer
	var btn_restart: Button
	var _cards: Array = []
	var _first_card: MemoryCard = null
	var _pending_a: MemoryCard = null
	var _pending_b: MemoryCard = null
	var _mismatch_timer: float = 0.0
	var _moves: int = 0
	var _matched_pairs: int = 0
	var _won: bool = false

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 8)

		var top_pill: PanelContainer = PanelContainer.new()
		top_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 14, 0, 10, 6))
		add_child(top_pill)
		lbl_info = CandyTheme.make_label("🃏 糖果翻牌记忆 · 配对 0/6 · 步数 0", 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		top_pill.add_child(lbl_info)

		grid = GridContainer.new()
		grid.columns = 4
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		add_child(grid)

		for i in range(12):
			var c: MemoryCard = MemoryCard.new(i)
			c.card_clicked.connect(_on_card_clicked)
			grid.add_child(c)
			_cards.append(c)

		btn_restart = Button.new()
		btn_restart.text = "🔄 重新洗牌开局"
		btn_restart.custom_minimum_size = Vector2(0, 46)
		CandyTheme.style_button(btn_restart, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 16, 3, 16)
		btn_restart.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			start_new_round()
		)
		add_child(btn_restart)
		start_new_round()

	func start_new_round() -> void:
		_first_card = null
		_pending_a = null
		_pending_b = null
		_mismatch_timer = 0.0
		_moves = 0
		_matched_pairs = 0
		_won = false
		var deck: Array[int] = [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5]
		deck.shuffle()
		for i in range(12):
			var card: MemoryCard = _cards[i] as MemoryCard
			card.setup(deck[i])
		btn_restart.text = "🔄 重新洗牌开局"
		CandyTheme.style_button(btn_restart, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 16, 3, 16)
		_update_hud("记住每张糖果牌，配成 6 对赢取金币与星星糖！")

	func _process(delta: float) -> void:
		if _mismatch_timer > 0.0:
			_mismatch_timer -= delta
			if _mismatch_timer <= 0.0:
				_mismatch_timer = 0.0
				if _pending_a != null:
					_pending_a.hide_card()
				if _pending_b != null:
					_pending_b.hide_card()
				_pending_a = null
				_pending_b = null
				CandyTheme.play_sfx("click")

	func _on_card_clicked(card: MemoryCard) -> void:
		if _won or _mismatch_timer > 0.0:
			return
		if card.face_up or card.matched:
			return
		card.reveal()
		CandyTheme.play_sfx("pop")

		if _first_card == null:
			_first_card = card
			return

		_moves += 1
		if _first_card.pair_id == card.pair_id:
			_first_card.mark_matched()
			card.mark_matched()
			_first_card = null
			_matched_pairs += 1
			CandyTheme.play_sfx("sparkle")
			if _matched_pairs >= 6:
				_won = true
				_grant_memory_win()
			else:
				_update_hud("配对成功！还差 %d 对～" % (6 - _matched_pairs))
		else:
			_pending_a = _first_card
			_pending_b = card
			_first_card = null
			_mismatch_timer = 0.65
			_update_hud("差一点点！记好位置再翻吧～")

	func _update_hud(suffix: String) -> void:
		lbl_info.text = "🃏 配对：%d/6  ·  翻牌：%d次  ·  %s" % [_matched_pairs, _moves, suffix]

	func _grant_memory_win() -> void:
		CandyTheme.play_sfx("unlock")
		var perfect_bonus: int = 12 if _moves <= 10 else 0
		var decor: int = 35 + perfect_bonus
		var stars: int = 20 + (10 if _moves <= 10 else 0)
		var ticket_type: String = "gacha_ticket" if _moves <= 10 else "arcade_ticket"
		var rewards: Array = [
			{"type": "decor_points", "amount": decor},
			{"type": "star_candy", "amount": stars},
			{"type": ticket_type, "amount": 1},
		]
		if EconomyManager != null:
			var cps_gold: BigNumber = EconomyManager.get_total_cps().mul_float(90.0)
			if cps_gold.gt(BigNumber.zero()):
				rewards.append({"type": "gold", "amount": cps_gold})
			else:
				rewards.append({"type": "gold", "amount": BigNumber.from_float(100.0)})
		if RewardPipeline != null:
			RewardPipeline.grant(rewards, "minigame_memory")
		if StatTracker != null:
			StatTracker.increment("minigames_played", 1.0)
		var ticket_cn: String = "🎟️扭蛋券+1" if ticket_type == "gacha_ticket" else "🕹️街机券+1"
		_update_hud("🎉 全部配对成功！获 🎀+%d ⭐+%d %s！" % [decor, stars, ticket_cn])
		SignalBus.toast_message.emit("🃏 糖果翻牌记忆通关（%d步）！获金币、🎀+%d、⭐+%d、%s！" % [_moves, decor, stars, ticket_cn])
		btn_restart.text = "🎉 再玩一局赢奖励！"
		CandyTheme.style_button(btn_restart, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 16)
		reward_earned.emit()


# ==============================================================================
# 3. CandyPlinkoWidget — 糖果弹珠台 (60fps Peg Physics + 7 Prize Buckets)
# ==============================================================================
class CandyPlinkoWidget extends VBoxContainer:
	signal reward_earned()

	class PlinkoCanvas extends Control:
		signal bucket_won(bucket_idx: int, bucket_def: Dictionary)

		const BUCKETS: Array = [
			{"label": "15装饰", "icon": "🎀", "type": "decor_points", "amount": 15, "col": Color("#DCECE5")},
			{"label": "30装饰", "icon": "🎀", "type": "decor_points", "amount": 30, "col": Color("#D6ECFA")},
			{"label": "50甜度", "icon": "💗", "type": "sweetness", "amount": 50, "col": Color("#FAD4E2")},
			{"label": "30星糖", "icon": "🎁", "type": "star_candy", "amount": 30, "col": Color("#FFE28A")},
			{"label": "50甜度", "icon": "💗", "type": "sweetness", "amount": 50, "col": Color("#FAD4E2")},
			{"label": "30装饰", "icon": "🎀", "type": "decor_points", "amount": 30, "col": Color("#D6ECFA")},
			{"label": "15装饰", "icon": "🎀", "type": "decor_points", "amount": 15, "col": Color("#DCECE5")},
		]

		var _t: float = 0.0
		var _drop_x: float = 0.5
		var _drop_dir: float = 1.0
		var _drop_cd: float = 0.0
		var _pegs: Array = [] # [{pos, flash}]
		var _marbles: Array = [] # [{pos, vel, col, trail}]
		var _sparkles: Array = [] # [{pos, vel, col, life, r}]
		var _popups: Array = [] # [{pos, txt, col, life}]
		var _bucket_bounce: Array[float] = []
		var _last_size: Vector2 = Vector2.ZERO

		func _init() -> void:
			custom_minimum_size = Vector2(0, 415)
			size_flags_horizontal = Control.SIZE_EXPAND_FILL
			size_flags_vertical = Control.SIZE_EXPAND_FILL
			clip_contents = true
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			for _i in range(BUCKETS.size()):
				_bucket_bounce.append(0.0)

		func stop_activity() -> void:
			_marbles.clear()
			_sparkles.clear()
			queue_redraw()

		func drop_marble() -> bool:
			if _drop_cd > 0.0 or _marbles.size() >= 3:
				return false
			_ensure_pegs()
			var w: float = maxf(240.0, size.x)
			var cols: Array[Color] = [CandyTheme.PINK_DEEP, CandyTheme.STAR_GOLD, CandyTheme.LAVENDER_DEEP, Color("#6AC9A3")]
			var pick_c: Color = cols[randi() % cols.size()]
			_marbles.append({
				"pos": Vector2(_drop_x * w, 74.0),
				"vel": Vector2(randf_range(-24.0, 24.0), 30.0),
				"col": pick_c,
				"trail": [],
			})
			_drop_cd = 0.35
			CandyTheme.play_sfx("pop")
			queue_redraw()
			return true

		func _ensure_pegs() -> void:
			if size.x < 40.0 or size.y < 120.0:
				return
			if _last_size.distance_to(size) < 2.0 and not _pegs.is_empty():
				return
			_last_size = size
			_pegs.clear()
			var w: float = size.x
			var h: float = size.y
			var top_y: float = 104.0
			var bot_y: float = h - 90.0
			var rows: int = 6
			var row_h: float = (bot_y - top_y) / float(maxi(1, rows - 1))
			for r in range(rows):
				var count: int = 6 if (r % 2 == 0) else 7
				var pad_x: float = 62.0 if (r % 2 == 0) else 38.0
				var span: float = maxf(100.0, w - pad_x * 2.0)
				for c in range(count):
					var px: float = pad_x + (span * float(c) / float(maxi(1, count - 1)))
					var py: float = top_y + float(r) * row_h
					_pegs.append({"pos": Vector2(px, py), "flash": 0.0})

		func _gui_input(event: InputEvent) -> void:
			if event is InputEventMouseButton:
				var mb: InputEventMouseButton = event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					drop_marble()

		func _process(delta: float) -> void:
			_t += delta
			_ensure_pegs()
			if _drop_cd > 0.0:
				_drop_cd = maxf(0.0, _drop_cd - delta)

			# Oscillate bunny dropper smoothly across top rail
			_drop_x += _drop_dir * delta * 0.42
			if _drop_x > 0.86:
				_drop_x = 0.86
				_drop_dir = -1.0
			elif _drop_x < 0.14:
				_drop_x = 0.14
				_drop_dir = 1.0

			# Cool down peg flashes & bucket bounce
			for p_v in _pegs:
				var peg: Dictionary = p_v as Dictionary
				if float(peg["flash"]) > 0.0:
					peg["flash"] = maxf(0.0, float(peg["flash"]) - delta * 3.8)
			for b_i in range(_bucket_bounce.size()):
				if _bucket_bounce[b_i] > 0.0:
					_bucket_bounce[b_i] = maxf(0.0, _bucket_bounce[b_i] - delta * 3.5)

			# Step 60fps marble physics
			var w: float = maxf(240.0, size.x)
			var h: float = maxf(280.0, size.y)
			var marble_r: float = 11.0
			var peg_r: float = 7.0
			var min_dist: float = marble_r + peg_r
			var floor_y: float = h - 54.0

			for m_i in range(_marbles.size() - 1, -1, -1):
				var m: Dictionary = _marbles[m_i] as Dictionary
				var pos: Vector2 = m["pos"] as Vector2
				var vel: Vector2 = m["vel"] as Vector2
				vel.y += 780.0 * delta
				vel.x *= (1.0 - 0.15 * delta)
				pos += vel * delta

				# Left / Right bouncy walls
				if pos.x < 22.0 + marble_r:
					pos.x = 22.0 + marble_r
					vel.x = absf(vel.x) * 0.72 + 18.0
				elif pos.x > w - 22.0 - marble_r:
					pos.x = w - 22.0 - marble_r
					vel.x = -absf(vel.x) * 0.72 - 18.0

				# Peg collisions
				for p_v in _pegs:
					var peg: Dictionary = p_v as Dictionary
					var ppos: Vector2 = peg["pos"] as Vector2
					var diff: Vector2 = pos - ppos
					var dist: float = diff.length()
					if dist < min_dist and dist > 0.001:
						var normal: Vector2 = diff / dist
						pos = ppos + normal * (min_dist + 0.5)
						var vn: float = vel.dot(normal)
						if vn < 0.0:
							vel -= (1.62 * vn) * normal
							vel.x += randf_range(-24.0, 24.0)
							vel.y = clampf(vel.y, -260.0, 560.0)
							peg["flash"] = 1.0
							CandyTheme.play_sfx("click")

				# Bucket divider lip bounce right above buckets
				var bucket_top_y: float = h - 68.0
				if pos.y >= bucket_top_y - 4.0 and pos.y < floor_y:
					var inner_w: float = maxf(140.0, w - 28.0)
					var bw: float = inner_w / float(BUCKETS.size())
					for d_i in range(1, BUCKETS.size()):
						var div_x: float = 14.0 + float(d_i) * bw
						if absf(pos.x - div_x) < marble_r + 2.5:
							pos.x = div_x + (marble_r + 3.0 if pos.x >= div_x else -(marble_r + 3.0))
							vel.x *= -0.55

				var trail: Array = m["trail"] as Array
				trail.append(pos)
				if trail.size() > 8:
					trail.remove_at(0)
				m["pos"] = pos
				m["vel"] = vel

				# Landed in bottom bucket!
				if pos.y >= floor_y:
					var inner_w2: float = maxf(140.0, w - 28.0)
					var b_idx: int = clampi(int(floor((pos.x - 14.0) / (inner_w2 / float(BUCKETS.size())))), 0, BUCKETS.size() - 1)
					_marbles.remove_at(m_i)
					_bucket_bounce[b_idx] = 1.0
					var bdef: Dictionary = BUCKETS[b_idx] as Dictionary
					_spawn_win_fx(Vector2(pos.x, floor_y - 10.0), bdef)
					bucket_won.emit(b_idx, bdef)

			# Update sparkles & popups
			for i in range(_sparkles.size() - 1, -1, -1):
				var sp: Dictionary = _sparkles[i] as Dictionary
				sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
				sp["life"] = float(sp["life"]) - delta
				if float(sp["life"]) <= 0.0:
					_sparkles.remove_at(i)
			for i in range(_popups.size() - 1, -1, -1):
				var pop: Dictionary = _popups[i] as Dictionary
				pop["pos"] = (pop["pos"] as Vector2) + Vector2(0.0, -46.0) * delta
				pop["life"] = float(pop["life"]) - delta
				if float(pop["life"]) <= 0.0:
					_popups.remove_at(i)

			queue_redraw()

		func _spawn_win_fx(origin: Vector2, bdef: Dictionary) -> void:
			var is_jackpot: bool = (str(bdef["type"]) == "star_candy")
			var count: int = 20 if is_jackpot else 10
			var col: Color = bdef["col"] as Color
			for i in range(count):
				var a: float = randf() * TAU
				var spd: float = randf_range(55.0, 175.0)
				_sparkles.append({
					"pos": origin,
					"vel": Vector2(cos(a) * spd, sin(a) * spd - 65.0),
					"col": CandyTheme.STAR_GOLD if (is_jackpot and i % 2 == 0) else col,
					"r": randf_range(5.0, 9.5),
					"life": randf_range(0.45, 0.85),
				})
			_popups.append({
				"pos": origin + Vector2(0.0, -18.0),
				"txt": "%s+%s!" % [str(bdef["icon"]), str(bdef["label"])],
				"col": CandyTheme.RED_WARN if is_jackpot else CandyTheme.COCOA_DARK,
				"life": 1.0,
			})

		func _draw() -> void:
			var w: float = size.x
			var h: float = size.y
			if w < 20.0 or h < 40.0:
				return
			_ensure_pegs()

			# Soft pastel carnival board frame
			draw_style_box(CandyTheme.make_panel_style(Color("#FFF5EB"), CandyTheme.COCOA, 3, 20, 0, 0, 0), Rect2(Vector2.ZERO, size))
			# Side candy striped bumpers
			draw_rect(Rect2(Vector2(6.0, 54.0), Vector2(12.0, h - 118.0)), CandyTheme.PINK)
			draw_rect(Rect2(Vector2(w - 18.0, 54.0), Vector2(12.0, h - 118.0)), CandyTheme.PINK)

			# Top dropper rail & oscillating Bunny Dropper!
			draw_line(Vector2(36.0, 30.0), Vector2(w - 36.0, 30.0), CandyTheme.CARAMEL, 5.0, true)
			var dx: float = _drop_x * w
			CandyTheme.draw_cute_bunny(self, Vector2(dx, 38.0), 0.56, Color("#FFF8F0"), CandyTheme.PINK_BRIGHT, Color("#F9A6C0"), "happy", CandyTheme.SKY, _t, false, "upright")
			# Held preview candy marble below bunny paws
			CandyTheme.draw_outlined_circle(self, Vector2(dx, 68.0), 10.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 2.2)
			draw_circle(Vector2(dx - 3.0, 65.0), 3.0, CandyTheme.WHITE)

			# Staggered pastel pegs
			for p_v in _pegs:
				var peg: Dictionary = p_v as Dictionary
				var ppos: Vector2 = peg["pos"] as Vector2
				var fl: float = float(peg["flash"])
				if fl > 0.05:
					draw_circle(ppos, 13.0 + (1.0 - fl) * 6.0, Color(CandyTheme.STAR_YELLOW.r, CandyTheme.STAR_YELLOW.g, CandyTheme.STAR_YELLOW.b, fl * 0.65))
				var fill_c: Color = CandyTheme.STAR_YELLOW if fl > 0.1 else CandyTheme.CREAM
				CandyTheme.draw_outlined_circle(self, ppos, 7.0, fill_c, CandyTheme.COCOA, 2.2)
				draw_circle(ppos + Vector2(-2.0, -2.0), 2.0, CandyTheme.WHITE)

			# 7 Bottom Prize Buckets
			var inner_w: float = maxf(140.0, w - 28.0)
			var bw: float = inner_w / float(BUCKETS.size())
			var bucket_y: float = h - 66.0
			var bucket_h: float = 56.0
			for b_i in range(BUCKETS.size()):
				var bdef: Dictionary = BUCKETS[b_i] as Dictionary
				var bounce_off: float = sin(_bucket_bounce[b_i] * PI) * 8.0
				var bx: float = 14.0 + float(b_i) * bw
				var rect: Rect2 = Rect2(Vector2(bx + 2.0, bucket_y + bounce_off), Vector2(bw - 4.0, bucket_h - bounce_off * 0.4))
				var bcol: Color = bdef["col"] as Color
				var is_jp: bool = (b_i == 3)
				draw_style_box(CandyTheme.make_panel_style(bcol, CandyTheme.STAR_GOLD if is_jp else CandyTheme.COCOA, 3 if is_jp else 2, 12, 0, 0, 0), rect)
				draw_string(CandyTheme.get_font(), Vector2(rect.position.x, rect.position.y + 22.0), str(bdef["icon"]), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, CandyTheme.COCOA_DARK)
				draw_string(CandyTheme.get_font(), Vector2(rect.position.x, rect.position.y + 42.0), str(bdef["label"]), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, CandyTheme.COCOA_DARK)

			# Candy Marbles + Trails
			for m_v in _marbles:
				var m: Dictionary = m_v as Dictionary
				var mcol: Color = m["col"] as Color
				var trail: Array = m["trail"] as Array
				for ti in range(trail.size()):
					var tp: Vector2 = trail[ti] as Vector2
					var ratio: float = float(ti + 1) / float(maxi(1, trail.size()))
					draw_circle(tp, 8.0 * ratio, Color(mcol.r, mcol.g, mcol.b, ratio * 0.35))
				var mp: Vector2 = m["pos"] as Vector2
				CandyTheme.draw_outlined_circle(self, mp, 11.0, mcol, CandyTheme.COCOA, 2.4)
				draw_circle(mp + Vector2(-3.5, -3.5), 3.4, Color(1.0, 1.0, 1.0, 0.85))

			# Sparkles & Popups
			for sp_v in _sparkles:
				var sp: Dictionary = sp_v as Dictionary
				var sp_pos: Vector2 = sp["pos"] as Vector2
				var sp_col: Color = sp["col"] as Color
				var a: float = clampf(float(sp["life"]) * 1.5, 0.0, 1.0)
				CandyTheme.draw_star_shape(self, sp_pos, float(sp["r"]), float(sp["r"]) * 0.45, 5, Color(sp_col.r, sp_col.g, sp_col.b, a), Color.TRANSPARENT, 0.0)
			for pop_v in _popups:
				var pop: Dictionary = pop_v as Dictionary
				var pp: Vector2 = pop["pos"] as Vector2
				draw_string(CandyTheme.get_font(), pp - Vector2(60.0, 0.0), str(pop["txt"]), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, pop["col"] as Color)

	var canvas: PlinkoCanvas
	var lbl_info: Label
	var btn_drop: Button
	var _drops_count: int = 0

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 8)

		var top_pill: PanelContainer = PanelContainer.new()
		top_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 14, 0, 10, 6))
		add_child(top_pill)
		lbl_info = CandyTheme.make_label("🎯 糖果弹珠台 · 瞄准中间「🎁30星糖大奖」投下糖豆！", 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		top_pill.add_child(lbl_info)

		canvas = PlinkoCanvas.new()
		canvas.bucket_won.connect(_on_bucket_won)
		add_child(canvas)

		btn_drop = Button.new()
		btn_drop.text = "🎯 投下糖豆！"
		btn_drop.custom_minimum_size = Vector2(0, 50)
		CandyTheme.style_button(btn_drop, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 18, 3, 18)
		btn_drop.pressed.connect(func() -> void:
			if canvas.drop_marble():
				_drops_count += 1
		)
		add_child(btn_drop)

	func stop_activity() -> void:
		if canvas != null:
			canvas.stop_activity()

	func _on_bucket_won(bucket_idx: int, bdef: Dictionary) -> void:
		var is_jackpot: bool = (bucket_idx == 3)
		CandyTheme.play_sfx("unlock" if is_jackpot else "reward")
		var rw: Dictionary = {
			"type": str(bdef["type"]),
			"amount": int(bdef["amount"]),
		}
		if RewardPipeline != null:
			RewardPipeline.grant([rw], "minigame_plinko")
		if StatTracker != null:
			StatTracker.increment("minigames_played", 1.0)
		var win_msg: String = "%s %s" % [str(bdef["icon"]), str(bdef["label"])]
		lbl_info.text = "🎯 已投 %d 颗糖豆 · 刚刚落入【%s】！" % [_drops_count, win_msg]
		if is_jackpot:
			SignalBus.toast_message.emit("🎁 糖果弹珠台命中中央大奖！获得 30 星星糖！")
		reward_earned.emit()


# ==============================================================================
# 4. BakeryScrubWidget — 烘焙揉面烤甜点 (ScrubbingMechanic -> 星光马卡龙)
# ==============================================================================
class BakeryScrubWidget extends VBoxContainer:
	signal reward_earned()

	class BakeryBowlCanvas extends Control:
		signal progress_changed(pct: float)
		signal bake_completed(quality: String)

		var scrub_progress: float = 0.0
		var baked: bool = false
		var baked_quality: String = "common"

		var _scrubbing: bool = false
		var _last_pos: Vector2 = Vector2.ZERO
		var _pointer_pos: Vector2 = Vector2.ZERO
		var _stir_angle: float = 0.0
		var _sfx_cd: float = 0.0
		var _scrub_energy: float = 0.0
		var _puffs: Array = [] # [{pos, vel, r, col, star, life}]
		var _t: float = 0.0

		func _init() -> void:
			custom_minimum_size = Vector2(0, 350)
			size_flags_horizontal = Control.SIZE_EXPAND_FILL
			size_flags_vertical = Control.SIZE_EXPAND_FILL
			clip_contents = true
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		func reset_bowl() -> void:
			scrub_progress = 0.0
			baked = false
			baked_quality = "common"
			_scrubbing = false
			_scrub_energy = 0.0
			_puffs.clear()
			progress_changed.emit(0.0)
			queue_redraw()

		func _get_bowl_center() -> Vector2:
			return Vector2(size.x * 0.5, size.y * 0.54)

		func _is_near_bowl(p: Vector2) -> bool:
			var c: Vector2 = _get_bowl_center()
			return p.distance_to(c) <= maxf(130.0, minf(size.x, size.y) * 0.42)

		func _gui_input(event: InputEvent) -> void:
			if baked:
				return
			if event is InputEventMouseButton:
				var mb: InputEventMouseButton = event as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT:
					_scrubbing = mb.pressed
					if mb.pressed:
						_last_pos = mb.position
						_pointer_pos = mb.position
						if _is_near_bowl(mb.position):
							_apply_scrub(48.0, mb.position)
			elif event is InputEventMouseMotion and _scrubbing:
				var mm: InputEventMouseMotion = event as InputEventMouseMotion
				var cur: Vector2 = mm.position
				_pointer_pos = cur
				var dist: float = cur.distance_to(_last_pos)
				if dist > 2.0 and (_is_near_bowl(cur) or _is_near_bowl(_last_pos)):
					_apply_scrub(dist, cur)
				_last_pos = cur

		func _apply_scrub(dist: float, at_pos: Vector2) -> void:
			var gain: float = clampf(dist * 0.088, 0.4, 9.5)
			scrub_progress = minf(100.0, scrub_progress + gain)
			_stir_angle += dist * 0.032
			_scrub_energy = minf(100.0, _scrub_energy + gain * 0.75)

			if _sfx_cd <= 0.0:
				CandyTheme.play_sfx("pop")
				_sfx_cd = 0.17

			# Flour puffs & golden sugar sparkles
			var puff_count: int = 2 if dist > 14.0 else 1
			for _i in range(puff_count):
				var is_star: bool = (scrub_progress > 55.0 and randf() < 0.45)
				_puffs.append({
					"pos": at_pos + Vector2(randf_range(-16.0, 16.0), randf_range(-12.0, 12.0)),
					"vel": Vector2(randf_range(-42.0, 42.0), randf_range(-78.0, -32.0)),
					"r": randf_range(6.0, 13.0) if not is_star else randf_range(5.0, 9.0),
					"col": CandyTheme.STAR_YELLOW if is_star else (CandyTheme.WHITE if randf() < 0.6 else CandyTheme.PINK),
					"star": is_star,
					"life": randf_range(0.45, 0.8),
				})

			progress_changed.emit(scrub_progress)
			if scrub_progress >= 100.0 and not baked:
				_finish_baking()
			queue_redraw()

		func _finish_baking() -> void:
			baked = true
			_scrubbing = false
			var roll: float = randf()
			var leg_chance: float = 0.22 + (_scrub_energy / 100.0) * 0.14
			if roll < leg_chance:
				baked_quality = "legendary"
			elif roll < leg_chance + 0.42:
				baked_quality = "rare"
			else:
				baked_quality = "common"

			CandyTheme.play_sfx("unlock" if baked_quality == "legendary" else "sparkle")
			var c: Vector2 = _get_bowl_center()
			for i in range(24):
				var a: float = float(i) / 24.0 * TAU
				var spd: float = randf_range(75.0, 195.0)
				_puffs.append({
					"pos": c,
					"vel": Vector2(cos(a) * spd, sin(a) * spd - 35.0),
					"r": randf_range(7.0, 12.0),
					"col": CandyTheme.STAR_YELLOW if i % 2 == 0 else CandyTheme.PINK_BRIGHT,
					"star": true,
					"life": randf_range(0.65, 1.15),
				})
			bake_completed.emit(baked_quality)

		func _process(delta: float) -> void:
			_t += delta
			if _sfx_cd > 0.0:
				_sfx_cd = maxf(0.0, _sfx_cd - delta)
			var dirty: bool = baked
			for i in range(_puffs.size() - 1, -1, -1):
				var pf: Dictionary = _puffs[i] as Dictionary
				pf["pos"] = (pf["pos"] as Vector2) + (pf["vel"] as Vector2) * delta
				pf["life"] = float(pf["life"]) - delta
				if float(pf["life"]) <= 0.0:
					_puffs.remove_at(i)
				dirty = true
			if dirty:
				queue_redraw()

		func _draw() -> void:
			var w: float = size.x
			var h: float = size.y
			if w < 20.0 or h < 20.0:
				return

			# Cozy pastry gingham tabletop
			draw_style_box(CandyTheme.make_panel_style(Color("#FFF5E6"), CandyTheme.COCOA, 3, 20, 0, 0, 0), Rect2(Vector2.ZERO, size))
			var tile: float = 36.0
			for gy in range(int(ceil(h / tile))):
				for gx in range(int(ceil(w / tile))):
					if (gx + gy) % 2 == 0:
						draw_rect(Rect2(Vector2(float(gx) * tile + 4.0, float(gy) * tile + 4.0), Vector2(tile - 2.0, tile - 2.0)), Color(CandyTheme.PINK.r, CandyTheme.PINK.g, CandyTheme.PINK.b, 0.14))

			var c: Vector2 = _get_bowl_center()
			var rx: float = clampf(w * 0.27, 92.0, 148.0)
			var ry: float = clampf(h * 0.28, 72.0, 102.0)

			# Bowl shadow
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, ry * 0.66), rx * 0.94, ry * 0.34, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)

			# Cozy wooden mixing bowl outer body
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 16.0), rx, ry * 0.92, 0.0, CandyTheme.CARAMEL, CandyTheme.COCOA, 3.6)
			# Rim lip
			CandyTheme.draw_ellipse_filled(self, c - Vector2(0.0, 6.0), rx * 1.03, ry * 0.72, 0.0, Color("#E5BC8C"), CandyTheme.COCOA, 3.2)
			# Inner cavity
			CandyTheme.draw_ellipse_filled(self, c - Vector2(0.0, 6.0), rx * 0.88, ry * 0.58, 0.0, Color("#FBF0DF"), CandyTheme.COCOA_SOFT, 2.2)

			if not baked:
				# Batter transforms smoothly with scrub_progress!
				var prog_ratio: float = clampf(scrub_progress / 100.0, 0.0, 1.0)
				var batter_col: Color = Color("#FFF4DE").lerp(CandyTheme.PINK_BRIGHT, prog_ratio * 0.75)
				CandyTheme.draw_ellipse_filled(self, c - Vector2(0.0, 4.0), rx * (0.76 + prog_ratio * 0.08), ry * (0.46 + prog_ratio * 0.06), 0.0, batter_col, CandyTheme.COCOA, 2.2)

				# Swirl meringue ribbons inside batter
				for sw in range(3):
					var a0: float = _stir_angle + float(sw) * (TAU / 3.0)
					var sw_p: Vector2 = c + Vector2(cos(a0) * rx * 0.36, -4.0 + sin(a0) * ry * 0.22)
					CandyTheme.draw_ellipse_filled(self, sw_p, 20.0 + prog_ratio * 12.0, 11.0 + prog_ratio * 6.0, a0, CandyTheme.WHITE.lerp(CandyTheme.LAVENDER, prog_ratio * 0.45), Color.TRANSPARENT, 0.0)

				# Cute wooden whisk stirring in bowl
				var whisk_base: Vector2 = _pointer_pos if (_scrubbing and _is_near_bowl(_pointer_pos)) else (c + Vector2(cos(_t * 2.4) * 32.0, -8.0 + sin(_t * 2.4) * 14.0))
				draw_line(whisk_base, whisk_base + Vector2(46.0, -68.0), CandyTheme.CARAMEL_DEEP, 9.0, true)
				draw_line(whisk_base, whisk_base + Vector2(46.0, -68.0), CandyTheme.COCOA, 2.5, true)
				CandyTheme.draw_ellipse_filled(self, whisk_base + Vector2(-4.0, 6.0), 16.0, 12.0, -0.5, Color(1.0, 1.0, 1.0, 0.55), CandyTheme.COCOA, 2.0)

				# Gentle animated drag prompt before first rub
				if scrub_progress < 6.0:
					var hint_x: float = c.x + sin(_t * 4.2) * 44.0
					draw_string(CandyTheme.get_font(), Vector2(hint_x - 70.0, c.y + ry * 0.85), "👆 来回擦拭揉面！", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 15, CandyTheme.PINK_DEEP)
			else:
				# Showcase freshly baked 星光马卡龙甜点!
				var glow_r: float = 78.0 + sin(_t * 5.0) * 6.0
				var q_col: Color = CandyTheme.STAR_YELLOW if baked_quality == "legendary" else (CandyTheme.LAVENDER if baked_quality == "rare" else CandyTheme.PINK)
				draw_circle(c - Vector2(0.0, 14.0), glow_r, Color(q_col.r, q_col.g, q_col.b, 0.38))

				var mc: Vector2 = c - Vector2(0.0, 14.0 + sin(_t * 3.5) * 4.0)
				var shell_col: Color = CandyTheme.PINK_BRIGHT if baked_quality == "common" else (CandyTheme.LAVENDER if baked_quality == "rare" else Color("#FFBCE0"))
				CandyTheme.draw_ellipse_filled(self, mc + Vector2(0.0, 22.0), 56.0, 22.0, 0.0, shell_col, CandyTheme.COCOA, 3.2)
				CandyTheme.draw_ellipse_filled(self, mc + Vector2(0.0, 4.0), 52.0, 16.0, 0.0, CandyTheme.CREAM, CandyTheme.COCOA, 2.4)
				CandyTheme.draw_ellipse_filled(self, mc + Vector2(0.0, -14.0), 56.0, 24.0, 0.0, shell_col.lightened(0.08), CandyTheme.COCOA, 3.2)
				CandyTheme.draw_star_shape(self, mc + Vector2(0.0, -24.0), 18.0, 8.5, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.4)
				# Cute kawaii smile on macaron!
				draw_circle(mc + Vector2(-14.0, -10.0), 3.4, CandyTheme.COCOA_DARK)
				draw_circle(mc + Vector2(14.0, -10.0), 3.4, CandyTheme.COCOA_DARK)
				draw_arc(mc + Vector2(0.0, -6.0), 6.0, 0.15, PI - 0.15, 10, CandyTheme.COCOA_DARK, 2.0, true)

				var q_title: String = "🌟 传说·星光彩虹马卡龙出炉！" if baked_quality == "legendary" else ("✨ 稀有·草莓流心马卡龙出炉！" if baked_quality == "rare" else "🧁 经典·香草奶油马卡龙出炉！")
				draw_string(CandyTheme.get_font(), Vector2(0.0, h - 22.0), q_title, HORIZONTAL_ALIGNMENT_CENTER, w, 17, CandyTheme.COCOA_DARK)

			# Flour puffs & sparkles
			for pf_v in _puffs:
				var pf: Dictionary = pf_v as Dictionary
				var pos: Vector2 = pf["pos"] as Vector2
				var col: Color = pf["col"] as Color
				var a: float = clampf(float(pf["life"]) * 1.4, 0.0, 1.0)
				if bool(pf["star"]):
					CandyTheme.draw_star_shape(self, pos, float(pf["r"]), float(pf["r"]) * 0.45, 5, Color(col.r, col.g, col.b, a), Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a * 0.8), 1.4, _t * 3.0)
				else:
					draw_circle(pos, float(pf["r"]), Color(col.r, col.g, col.b, a * 0.78))

	var canvas: BakeryBowlCanvas
	var lbl_info: Label
	var pb_scrub: ProgressBar
	var lbl_result: Label
	var btn_bake_again: Button

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 8)

		var top_pill: PanelContainer = PanelContainer.new()
		top_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.4), CandyTheme.COCOA, 2, 14, 0, 10, 6))
		add_child(top_pill)

		var tvb: VBoxContainer = VBoxContainer.new()
		tvb.add_theme_constant_override("separation", 4)
		top_pill.add_child(tvb)

		lbl_info = CandyTheme.make_label("🧁 在木碗上来回滑动揉面打发蛋白霜！进度：0%", 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		tvb.add_child(lbl_info)

		pb_scrub = ProgressBar.new()
		pb_scrub.min_value = 0.0
		pb_scrub.max_value = 100.0
		pb_scrub.value = 0.0
		pb_scrub.show_percentage = false
		pb_scrub.custom_minimum_size = Vector2(0, 14)
		tvb.add_child(pb_scrub)

		canvas = BakeryBowlCanvas.new()
		canvas.progress_changed.connect(_on_progress_changed)
		canvas.bake_completed.connect(_on_bake_completed)
		add_child(canvas)

		lbl_result = CandyTheme.make_label("烤好的星光马卡龙可喂给兔兔提升 ❤ 好感与 ⭐ 星级哦～", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		lbl_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(lbl_result)

		btn_bake_again = Button.new()
		btn_bake_again.text = "🔄 清空面盆重新揉面"
		btn_bake_again.custom_minimum_size = Vector2(0, 46)
		CandyTheme.style_button(btn_bake_again, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 16, 3, 15)
		btn_bake_again.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			canvas.reset_bowl()
			btn_bake_again.text = "🔄 清空面盆重新揉面"
			CandyTheme.style_button(btn_bake_again, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 16, 3, 15)
			lbl_result.text = "烤好的星光马卡龙可喂给兔兔提升 ❤ 好感与 ⭐ 星级哦～"
		)
		add_child(btn_bake_again)

	func _on_progress_changed(pct: float) -> void:
		pb_scrub.value = pct
		if pct >= 100.0:
			lbl_info.text = "🎉 叮咚！蛋白霜打发完毕，星光马卡龙完美出炉！"
		else:
			lbl_info.text = "🧁 在木碗上来回滑动揉面打发蛋白霜！进度：%d%%" % int(round(pct))

	func _on_bake_completed(quality: String) -> void:
		var meta_mgr: Node = get_node_or_null("/root/MetaSystemsManager")
		var q_cn: String = "传说星光马卡龙" if quality == "legendary" else ("稀有流心马卡龙" if quality == "rare" else "经典奶油马卡龙")
		var reward_summary: String = ""

		if meta_mgr != null and meta_mgr.has_method("grant_bakery_pastry"):
			var res_v: Variant = meta_mgr.call("grant_bakery_pastry", quality)
			var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {}
			var pname: String = str(res.get("pastry_name", ""))
			if not pname.is_empty():
				q_cn = pname
			var rw_arr_v: Variant = res.get("rewards", [])
			var label_parts: PackedStringArray = []
			if rw_arr_v is Array:
				for rw_v in (rw_arr_v as Array):
					if rw_v is Dictionary:
						var lbl_s: String = str((rw_v as Dictionary).get("label", ""))
						if not lbl_s.is_empty():
							label_parts.append(lbl_s)
			if not label_parts.is_empty():
				reward_summary = "获得 " + " · ".join(label_parts) + "！"
			else:
				reward_summary = "获得星光烘焙甜点奖励！"
		else:
			# Safe direct RewardPipeline fallback when MetaSystemsManager isn't mounted
			var mac_qty: int = 2 if quality == "legendary" else 1
			var sw_qty: int = 80 if quality == "legendary" else (45 if quality == "rare" else 25)
			var st_qty: int = 25 if quality == "legendary" else (10 if quality == "rare" else 5)
			var rws: Array = [
				{"type": "macaron", "amount": mac_qty},
				{"type": "sweetness", "amount": sw_qty},
				{"type": "star_candy", "amount": st_qty},
			]
			if RewardPipeline != null:
				RewardPipeline.grant(rws, "minigame_bakery")
			if StatTracker != null:
				StatTracker.increment("minigames_played", 1.0)
			reward_summary = "获得 🧁马卡龙 +%d · 💗甜度 +%d · ⭐+%d！" % [mac_qty, sw_qty, st_qty]

		lbl_result.text = "✨ 烘焙成功【%s】！%s 快去【兔兔】面板喂食吧！" % [q_cn, reward_summary]
		SignalBus.toast_message.emit("🧁 烤出【%s】！%s" % [q_cn, reward_summary])
		btn_bake_again.text = "🧁 再烤一炉星光马卡龙！"
		CandyTheme.style_button(btn_bake_again, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 16)
		reward_earned.emit()
