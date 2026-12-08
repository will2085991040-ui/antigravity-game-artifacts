extends Control

## Root UI & HUD Controller for 兔兔们的糖果屋 (Candy Bunny Tower) — 720x1280 portrait.
## Layered Canvas Architecture:
## - WorldLayer (0): CandyTowerWorld
## - HUDCanvas (20): Slim Top HUD, Compact 56x56 Left Meta Badges, Right Event Bar (y=152), Bottom Dock
## - ModalLayer (30): Cozy Warm Scrim ModalBackdrop + ModalHost (ALWAYS cleanly above HUD!)
## - JuiceLayer (35): JuiceOverlay (Bezier CurrencyBurst, CurrencyCounterAnimation, GoalToastView)
## - PopupCanvas (40): Toasts, Piggy Bank & Offline Earnings Popups
## - OnboardingLayer (45): OnboardingGuidance (non-blocking 4-step Armoury.Guidance welcome)

const WORLD_SCENE_PATH: String = "res://scenes/tower/candy_tower_world.tscn"
const CandySaleTrayScript := preload("res://scripts/ui/candy_sale_tray.gd")
const QuickUpgradePillScript := preload("res://scripts/ui/quick_upgrade_pill.gd")
const BunnyGiftPlayPopupScript := preload("res://scripts/ui/bunny_gift_play_popup.gd")
const PANEL_SCENES: Dictionary = {
	"build": "res://scenes/ui/build_panel.tscn",
	"bunny": "res://scenes/ui/bunny_panel.tscn",
	"room": "res://scenes/room/bunny_room_view.tscn",
	"collectibles": "res://scenes/ui/collectibles_panel.tscn",
	"arcade": "res://scenes/minigames/arcade_hub.tscn",
	"photo": "res://scenes/photo/photo_studio.tscn",
	"quests": "res://scenes/ui/quests_orders_panel.tscn",
	"farm": "res://scenes/ui/farm_travel_panel.tscn",
	"wardrobe": "res://scenes/ui/wardrobe_season_shop_panel.tscn",
	"pond": "res://scenes/minigames/pond_aquarium_panel.tscn",
}
const JUKEBOX_SCRIPT_PATH: String = "res://scripts/ui/audio_jukebox_popup.gd"

const DOCK_ITEMS: Array = [
	{"id": "build", "panel": "build", "subtab": 0, "icon_kind": "build", "label": "建造", "color": Color("#DCECE5")},
	{"id": "recipe", "panel": "build", "subtab": 1, "icon_kind": "recipe", "label": "食谱", "color": Color("#FAD4E2")},
	{"id": "bunny", "panel": "bunny", "subtab": 0, "icon_kind": "bunny", "label": "兔兔", "color": Color("#FFE28A")},
	{"id": "room", "panel": "room", "subtab": 0, "icon_kind": "room", "label": "兔房", "color": Color("#FFE1C6")},
	{"id": "collectibles", "panel": "collectibles", "subtab": 0, "icon_kind": "collectibles", "label": "图鉴", "color": Color("#D8C8F2")},
	{"id": "arcade", "panel": "arcade", "subtab": 0, "icon_kind": "arcade", "label": "游乐", "color": Color("#D6ECFA")},
	{"id": "photo", "panel": "photo", "subtab": 0, "icon_kind": "photo", "label": "相册", "color": Color("#FFD6E0")},
]

@onready var world_layer: Control = $WorldLayer
@onready var hud_layer: Control = $HUDCanvas/HUDLayer
@onready var modal_root: Control = $ModalLayer/ModalRoot
@onready var modal_backdrop: ColorRect = $ModalLayer/ModalRoot/ModalBackdrop
@onready var modal_host: Control = $ModalLayer/ModalRoot/ModalHost
@onready var juice_root: Control = $JuiceLayer/JuiceRoot
@onready var popup_layer: Control = $PopupCanvas/PopupLayer
@onready var onboarding_root: Control = $OnboardingLayer/OnboardingRoot

var _world_node: Node = null
var juice_overlay: JuiceOverlay = null
var onboarding_guidance: OnboardingGuidance = null
var candy_sale_tray: Control = null
var quick_upgrade_pill: Control = null
var bunny_gift_play_popup: Control = null
var _jukebox_popup: Control = null

# Top HUD pills, dynamic labels & controls
var top_hud_margin: MarginContainer
var dock_margin: MarginContainer
var pill_gold: PanelContainer
var pill_star: PanelContainer
var pill_sweet: PanelContainer
var pill_decor: PanelContainer
var lbl_gold: Label
var lbl_cps: Label
var lbl_star: Label
var lbl_sweet: Label
var lbl_decor: Label
var btn_season: Button
var btn_weather: Button
var btn_time: Button
var pill_buff: PanelContainer
var lbl_buff: Label
var btn_audio_toggle: _AudioToggleButton
var btn_zen_toggle: _ZenToggleButton
var btn_zen_restore: Button
var btn_piggy: Button
var _audio_muted: bool = false
var _zen_mode: bool = false
var _zen_tween: Tween = null

# Event indicator, slim left/right meta badges & toast
var event_bar: VBoxContainer
var meta_ribbon: VBoxContainer
var right_rail: VBoxContainer
var _meta_ribbon_buttons: Dictionary = {}
var _right_rail_buttons: Dictionary = {}
var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween = null

# Dock, Panels & Transition state
var dock_buttons: Dictionary = {}
var _panel_instances: Dictionary = {}
var _active_dock_id: String = ""
var _active_panel_key: String = ""
var _modal_open: bool = false
var _modal_tween: Tween = null
var _side_hud_tween: Tween = null
var _hud_timer: float = 0.0
var _pulse_time: float = 0.0
var _piggy_popup: Control = null
var _offline_popup: Control = null


# ==============================================================================
# Custom Vector Art Mini Controls (Eliminates ugly monochrome OS emojis!)
# ==============================================================================
class _HudCurrencyIcon extends Control:
	var kind: String = "gold"

	func _init(p_kind: String, p_size: Vector2 = Vector2(22.0, 22.0)) -> void:
		kind = p_kind
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		match kind:
			"star_candy":
				CandyTheme.draw_star_shape(self, c, r * 1.12, r * 0.52, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)
				draw_circle(c + Vector2(-r * 0.20, -r * 0.20), r * 0.16, Color(1.0, 1.0, 1.0, 0.8))
			"sweetness":
				CandyTheme.draw_heart_shape(self, c + Vector2(0.0, 1.0), r * 1.02, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.8)
				draw_circle(c + Vector2(-r * 0.28, -r * 0.22), r * 0.16, Color(1.0, 1.0, 1.0, 0.8))
			"decor_points":
				CandyTheme.draw_ribbon_bow(self, c, r * 0.92, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA)
			_:
				CandyTheme.draw_outlined_circle(self, c, r, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.9)
				CandyTheme.draw_outlined_circle(self, c, r * 0.68, CandyTheme.STAR_YELLOW, Color("#C68E28"), 1.2)
				CandyTheme.draw_star_shape(self, c, r * 0.36, r * 0.16, 4, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)


class _AudioToggleButton extends Button:
	var is_muted: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(38.0, 34.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "打开糖果点唱机与 5 轨 ASMR 混音器"
		CandyTheme.attach_press_bounce(self)
		_refresh_style()

	func set_muted_state(muted: bool) -> void:
		is_muted = muted
		_refresh_style()
		queue_redraw()

	func _refresh_style() -> void:
		var bg: Color = CandyTheme.RED_SOFT if is_muted else CandyTheme.MINT
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(bg, CandyTheme.COCOA, 2, 12, 2.0, 4, 3))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(bg.lightened(0.06), CandyTheme.COCOA, 2, 12, 2.0, 4, 3))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(bg.darkened(0.06), CandyTheme.COCOA_DARK, 2, 12, 0.5, 4, 3))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		# Cute hand-drawn speaker cone
		var cone: PackedVector2Array = PackedVector2Array([
			c + Vector2(-9.5, -3.5),
			c + Vector2(-4.5, -3.5),
			c + Vector2(1.0, -7.8),
			c + Vector2(1.0, 7.8),
			c + Vector2(-4.5, 3.5),
			c + Vector2(-9.5, 3.5),
		])
		draw_colored_polygon(cone, CandyTheme.CREAM if not is_muted else Color("#F5DFDF"))
		var closed: PackedVector2Array = PackedVector2Array(cone)
		closed.append(cone[0])
		draw_polyline(closed, CandyTheme.COCOA_DARK, 2.0, true)

		if is_muted:
			# Soft coral mute X
			draw_line(c + Vector2(4.5, -4.5), c + Vector2(11.5, 4.5), CandyTheme.RED_WARN, 2.4, true)
			draw_line(c + Vector2(11.5, -4.5), c + Vector2(4.5, 4.5), CandyTheme.RED_WARN, 2.4, true)
		else:
			# Warm cozy sound wave arcs
			draw_arc(c + Vector2(1.5, 0.0), 5.2, -0.78, 0.78, 12, CandyTheme.COCOA_DARK, 2.0, true)
			draw_arc(c + Vector2(1.5, 0.0), 9.2, -0.82, 0.82, 14, Color("#4D9B7E"), 2.0, true)


class _ZenToggleButton extends Button:
	func _init() -> void:
		custom_minimum_size = Vector2(38.0, 34.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "纯净观赏模式（隐藏界面欣赏治愈兔兔塔与截屏）"
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(CandyTheme.SKY, CandyTheme.COCOA, 2, 12, 2.0, 4, 3))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(CandyTheme.SKY.lightened(0.06), CandyTheme.COCOA, 2, 12, 2.0, 4, 3))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(CandyTheme.SKY.darkened(0.06), CandyTheme.COCOA_DARK, 2, 12, 0.5, 4, 3))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		CandyTheme.attach_press_bounce(self)

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		# Hand-drawn cute kawaii eye icon (cocoa ink outline)
		CandyTheme.draw_ellipse_filled(self, c, 11.0, 6.8, 0.0, CandyTheme.WHITE, CandyTheme.COCOA_DARK, 2.0)
		CandyTheme.draw_outlined_circle(self, c, 4.2, Color("#6AA6C9"), CandyTheme.COCOA_DARK, 1.6)
		draw_circle(c, 2.0, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(-1.4, -1.4), 1.3, CandyTheme.WHITE)


class _MetaBadgeButton extends Button:
	var icon_kind: String = "quests"
	var badge_label: String = "任务"
	var badge_bg: Color = Color("#FFF0C9")
	var notify_count: int = 0
	var _t: float = 0.0

	func _init(p_kind: String, p_label: String, p_bg: Color) -> void:
		icon_kind = p_kind
		badge_label = p_label
		badge_bg = p_bg
		flat = true
		custom_minimum_size = Vector2(50.0, 60.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		CandyTheme.attach_press_bounce(self)

	func set_notify_count(cnt: int) -> void:
		if notify_count != cnt:
			notify_count = cnt
			queue_redraw()

	func _process(delta: float) -> void:
		if visible and notify_count > 0:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		# Compact 46x46 rounded-square pastel icon badge + neat 10px bottom label (stays 100% above 1F awning!)
		var sq_size: float = 46.0
		var sq_x: float = (size.x - sq_size) * 0.5
		var sq_rect: Rect2 = Rect2(Vector2(sq_x, 0.0), Vector2(sq_size, sq_size))
		var fill: Color = badge_bg.lightened(0.05) if is_hovered() else badge_bg
		draw_style_box(CandyTheme.make_panel_style(fill, CandyTheme.COCOA, 2, 13, 2, 0, 0), sq_rect)

		# Inner top soft cream highlight strip
		var gloss: Rect2 = Rect2(Vector2(sq_x + 6.0, 3.0), Vector2(sq_size - 12.0, 6.0))
		draw_style_box(CandyTheme.make_panel_style(Color(1.0, 1.0, 1.0, 0.45), Color.TRANSPARENT, 0, 4, 0, 0, 0), gloss)

		var c: Vector2 = sq_rect.get_center()
		draw_set_transform(c, 0.0, Vector2(0.84, 0.84))
		_draw_badge_icon(Vector2.ZERO)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Neat 10px bottom pill label
		var lbl_rect: Rect2 = Rect2(Vector2(sq_x + 2.0, sq_size - 4.0), Vector2(sq_size - 4.0, 16.0))
		draw_style_box(CandyTheme.make_pill_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 0, 0), lbl_rect)
		draw_string(CandyTheme.get_font(), Vector2(lbl_rect.position.x, lbl_rect.position.y + 12.0), badge_label, HORIZONTAL_ALIGNMENT_CENTER, lbl_rect.size.x, 10, CandyTheme.COCOA_DARK)

		# Pulsing notification badge if claimable items exist
		if notify_count > 0:
			var pulse: float = 1.0 + sin(_t * 6.0) * 0.12
			var dot_c: Vector2 = Vector2(sq_rect.end.x - 3.0, sq_rect.position.y + 4.0)
			CandyTheme.draw_outlined_circle(self, dot_c, 8.5 * pulse, CandyTheme.RED_WARN, CandyTheme.WHITE, 2.0)
			var cnt_txt: String = str(mini(notify_count, 9)) if notify_count <= 9 else "9+"
			draw_string(CandyTheme.get_font(), Vector2(dot_c.x - 9.0, dot_c.y + 3.5), cnt_txt, HORIZONTAL_ALIGNMENT_CENTER, 18.0, 9, CandyTheme.WHITE)

	func _draw_badge_icon(c: Vector2) -> void:
		match icon_kind:
			"quests":
				# Cute cream clipboard/scroll with pink ribbon seal
				var paper: Rect2 = Rect2(c + Vector2(-13.0, -14.0), Vector2(26.0, 29.0))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 6, 0, 0, 0), paper)
				var clip: Rect2 = Rect2(c + Vector2(-7.0, -17.0), Vector2(14.0, 7.0))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 2, 3, 0, 0, 0), clip)
				draw_line(c + Vector2(-7.0, -3.0), c + Vector2(7.0, -3.0), CandyTheme.COCOA_SOFT, 2.0, true)
				draw_line(c + Vector2(-7.0, 3.0), c + Vector2(4.0, 3.0), CandyTheme.COCOA_SOFT, 2.0, true)
				CandyTheme.draw_star_shape(self, c + Vector2(7.5, 9.5), 7.2, 3.4, 5, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.5)
			"farm":
				# Cute terracotta pot + pastel green twin-leaf sprout
				var pot: PackedVector2Array = PackedVector2Array([
					c + Vector2(-11.0, 2.0),
					c + Vector2(11.0, 2.0),
					c + Vector2(8.0, 15.0),
					c + Vector2(-8.0, 15.0),
				])
				draw_colored_polygon(pot, Color("#E39672"))
				var pot_c: PackedVector2Array = PackedVector2Array(pot)
				pot_c.append(pot[0])
				draw_polyline(pot_c, CandyTheme.COCOA, 2.0, true)
				draw_style_box(CandyTheme.make_panel_style(Color("#EEAB89"), CandyTheme.COCOA, 2, 3, 0, 0, 0), Rect2(c + Vector2(-13.0, -2.0), Vector2(26.0, 6.0)))
				draw_line(c + Vector2(0.0, -2.0), c + Vector2(0.0, -11.0), Color("#4D9A62"), 2.4, true)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-7.5, -10.5), 7.5, 4.6, -0.45, Color("#8BD89B"), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(7.5, -11.5), 7.5, 4.6, 0.42, Color("#6DC682"), CandyTheme.COCOA, 1.8)
			"wardrobe":
				# Cute pastel ribbon dress with bow & collar
				var skirt: PackedVector2Array = PackedVector2Array([
					c + Vector2(-7.0, -10.0),
					c + Vector2(7.0, -10.0),
					c + Vector2(14.0, 14.0),
					c + Vector2(-14.0, 14.0),
				])
				draw_colored_polygon(skirt, CandyTheme.PINK_BRIGHT)
				var sk_c: PackedVector2Array = PackedVector2Array(skirt)
				sk_c.append(skirt[0])
				draw_polyline(sk_c, CandyTheme.COCOA, 2.0, true)
				draw_arc(c + Vector2(0.0, -13.0), 5.0, PI, TAU, 10, CandyTheme.COCOA, 2.0, true)
				CandyTheme.draw_ribbon_bow(self, c + Vector2(0.0, -3.0), 7.5, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
			"pond":
				# Cute pastel candy koi fish swimming over gentle pond ripple
				draw_arc(c + Vector2(0.0, 11.0), 12.0, 0.2, PI - 0.2, 12, Color("#5AA8C7"), 2.0, true)
				var tail: PackedVector2Array = PackedVector2Array([
					c + Vector2(8.0, 0.0),
					c + Vector2(16.0, -7.0),
					c + Vector2(15.0, 7.0),
				])
				draw_colored_polygon(tail, Color("#F8A3B8"))
				var tail_c: PackedVector2Array = PackedVector2Array(tail)
				tail_c.append(tail[0])
				draw_polyline(tail_c, CandyTheme.COCOA, 1.8, true)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-2.0, 0.0), 12.5, 8.2, -0.08, CandyTheme.CREAM, CandyTheme.COCOA, 2.0)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-4.0, -2.5), 5.2, 3.6, -0.2, Color("#F48FB1"), Color.TRANSPARENT, 0.0)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(4.0, 1.5), 4.0, 2.8, 0.2, Color("#FFB36B"), Color.TRANSPARENT, 0.0)
				draw_circle(c + Vector2(-9.5, -1.2), 1.8, CandyTheme.COCOA_DARK)
			"claw":
				# Cute pastel claw machine hook grabbing a candy prize capsule
				draw_line(c + Vector2(0.0, -17.0), c + Vector2(0.0, -8.0), CandyTheme.COCOA_DARK, 2.4, true)
				CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, -7.0), 4.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)
				draw_polyline(PackedVector2Array([c + Vector2(-3.0, -5.0), c + Vector2(-12.0, 2.0), c + Vector2(-8.0, 10.0)]), CandyTheme.COCOA_DARK, 2.2, true)
				draw_polyline(PackedVector2Array([c + Vector2(3.0, -5.0), c + Vector2(12.0, 2.0), c + Vector2(8.0, 10.0)]), CandyTheme.COCOA_DARK, 2.2, true)
				CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, 8.0), 7.5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.8)
				draw_arc(c + Vector2(0.0, 8.0), 7.2, 0.0, PI, 12, CandyTheme.CREAM, 3.2, true)
				draw_line(c + Vector2(-7.0, 8.0), c + Vector2(7.0, 8.0), CandyTheme.COCOA, 1.5, true)
			_:
				# Caravan striped candy tent / jar with golden star
				var tent: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -16.0),
					c + Vector2(16.0, 13.0),
					c + Vector2(-16.0, 13.0),
				])
				draw_colored_polygon(tent, CandyTheme.LAVENDER)
				var stripe: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -16.0),
					c + Vector2(6.0, 13.0),
					c + Vector2(-6.0, 13.0),
				])
				draw_colored_polygon(stripe, CandyTheme.CREAM)
				var t_c: PackedVector2Array = PackedVector2Array(tent)
				t_c.append(tent[0])
				draw_polyline(t_c, CandyTheme.COCOA, 2.0, true)
				CandyTheme.draw_star_shape(self, c + Vector2(0.0, -17.0), 5.5, 2.5, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)


class _DockIconCanvas extends Control:
	var icon_kind: String = "build"

	func _init(p_kind: String) -> void:
		icon_kind = p_kind
		custom_minimum_size = Vector2(36.0, 34.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5 + Vector2(0.0, 1.0)
		match icon_kind:
			"build":
				# Cute candy-striped workshop house / hammer badge
				var roof: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -14.0),
					c + Vector2(15.0, -2.0),
					c + Vector2(-15.0, -2.0),
				])
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 4, 0, 0, 0), Rect2(c + Vector2(-11.0, -2.0), Vector2(22.0, 15.0)))
				draw_colored_polygon(roof, CandyTheme.PINK_DEEP)
				var rc: PackedVector2Array = PackedVector2Array(roof)
				rc.append(roof[0])
				draw_polyline(rc, CandyTheme.COCOA, 2.0, true)
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 1, 3, 0, 0, 0), Rect2(c + Vector2(-3.5, 3.0), Vector2(7.0, 10.0)))
			"recipe":
				# Open pastel recipe storybook with candy emblem
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 5, 0, 0, 0), Rect2(c + Vector2(-14.0, -11.0), Vector2(14.0, 22.0)))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 5, 0, 0, 0), Rect2(c + Vector2(0.0, -11.0), Vector2(14.0, 22.0)))
				CandyTheme.draw_heart_shape(self, c + Vector2(-7.0, 0.0), 5.2, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.3)
				draw_line(c + Vector2(3.5, -4.0), c + Vector2(10.5, -4.0), CandyTheme.COCOA_SOFT, 1.8, true)
				draw_line(c + Vector2(3.5, 2.0), c + Vector2(10.5, 2.0), CandyTheme.COCOA_SOFT, 1.8, true)
			"bunny":
				# Cute chubby bunny face
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-5.5, -9.5), 4.0, 8.5, -0.14, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(5.5, -9.5), 4.0, 8.5, 0.14, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-5.5, -8.5), 2.0, 5.2, -0.14, CandyTheme.PINK_BRIGHT, Color.TRANSPARENT, 0.0)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(5.5, -8.5), 2.0, 5.2, 0.14, CandyTheme.PINK_BRIGHT, Color.TRANSPARENT, 0.0)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 3.0), 12.5, 10.5, 0.0, CandyTheme.WHITE, CandyTheme.COCOA, 2.0)
				draw_circle(c + Vector2(-4.5, 2.0), 1.8, CandyTheme.COCOA_DARK)
				draw_circle(c + Vector2(4.5, 2.0), 1.8, CandyTheme.COCOA_DARK)
				draw_circle(c + Vector2(-7.8, 5.0), 2.4, Color(CandyTheme.PINK_BRIGHT.r, CandyTheme.PINK_BRIGHT.g, CandyTheme.PINK_BRIGHT.b, 0.75))
				draw_circle(c + Vector2(7.8, 5.0), 2.4, Color(CandyTheme.PINK_BRIGHT.r, CandyTheme.PINK_BRIGHT.g, CandyTheme.PINK_BRIGHT.b, 0.75))
				draw_circle(c + Vector2(0.0, 4.5), 1.5, CandyTheme.PINK_DEEP)
			"room":
				# Cozy sofa / bunny room armchair with heart cushion
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.PEACH, CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(c + Vector2(-12.0, -10.0), Vector2(24.0, 15.0)))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 2, 5, 0, 0, 0), Rect2(c + Vector2(-15.0, -1.0), Vector2(30.0, 12.0)))
				CandyTheme.draw_heart_shape(self, c + Vector2(0.0, -3.5), 5.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.3)
			"collectibles":
				# Sparkling golden 5-point trophy star
				CandyTheme.draw_star_shape(self, c, 13.5, 6.2, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.0)
				draw_circle(c + Vector2(-2.5, -2.5), 2.2, CandyTheme.WHITE)
			"arcade":
				# Pastel retro handheld gamepad
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 10, 0, 0, 0), Rect2(c + Vector2(-15.0, -10.0), Vector2(30.0, 20.0)))
				draw_line(c + Vector2(-9.5, 0.0), c + Vector2(-3.5, 0.0), CandyTheme.COCOA_DARK, 2.5, true)
				draw_line(c + Vector2(-6.5, -3.0), c + Vector2(-6.5, 3.0), CandyTheme.COCOA_DARK, 2.5, true)
				draw_circle(c + Vector2(6.0, -2.5), 2.6, CandyTheme.PINK_DEEP)
				draw_circle(c + Vector2(10.0, 2.5), 2.6, CandyTheme.STAR_GOLD)
			"photo":
				# Cute pastel instant polaroid camera
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 7, 0, 0, 0), Rect2(c + Vector2(-14.0, -8.0), Vector2(28.0, 20.0)))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2, 4, 0, 0, 0), Rect2(c + Vector2(-6.0, -13.0), Vector2(12.0, 6.0)))
				CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, 2.0), 6.2, CandyTheme.SKY, CandyTheme.COCOA, 2.0)
				draw_circle(c + Vector2(-1.8, 0.2), 1.8, CandyTheme.WHITE)
				draw_circle(c + Vector2(9.5, -3.5), 2.0, CandyTheme.STAR_YELLOW)


# ==============================================================================
# Lifecycle
# ==============================================================================
func _ready() -> void:
	var ct: Theme = CandyTheme.get_theme()
	theme = ct
	hud_layer.theme = ct
	modal_root.theme = ct
	juice_root.theme = ct
	popup_layer.theme = ct
	onboarding_root.theme = ct

	# Enforce exact CanvasLayer Z-order & warm dim scrim
	modal_backdrop.color = Color(0.20, 0.14, 0.11, 0.52)
	modal_backdrop.visible = false
	modal_host.visible = false

	_mount_tower_world()
	_build_top_hud()
	_build_right_quick_rail()
	_build_event_indicator_bar()
	_build_meta_quick_ribbon()
	_build_toast_banner()
	_build_bottom_dock()
	_build_zen_restore_button()
	_mount_juice_overlay()
	_mount_bottom_heartbeat_widgets()
	_mount_bunny_gift_play_popup()
	_mount_onboarding_guidance()
	_wire_signals()

	modal_backdrop.gui_input.connect(_on_backdrop_gui_input)
	_sync_audio_toggle_from_manager()
	_refresh_hud()
	_refresh_time_weather_pills()
	_refresh_event_bubbles()
	_refresh_meta_badge_dots()

	call_deferred("_check_offline_report")


func _process(delta: float) -> void:
	_pulse_time += delta
	_hud_timer += delta
	if _hud_timer >= 0.4:
		_hud_timer = 0.0
		_refresh_hud()
		_refresh_time_weather_pills()
		_refresh_event_bubbles()
		_refresh_meta_badge_dots()


func _mount_tower_world() -> void:
	if world_layer.get_child_count() > 0:
		return
	if ResourceLoader.exists(WORLD_SCENE_PATH):
		var packed: PackedScene = load(WORLD_SCENE_PATH) as PackedScene
		if packed != null:
			var world_inst: Node = packed.instantiate()
			world_layer.add_child(world_inst)
			_world_node = world_inst
			if world_inst is Control:
				(world_inst as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			return
	var bg: ColorRect = ColorRect.new()
	bg.color = CandyTheme.CREAM_ALT
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_layer.add_child(bg)


# ==============================================================================
# Slim & Beautified Global HUD (CanvasLayer 20)
# ==============================================================================
func _build_top_hud() -> void:
	top_hud_margin = MarginContainer.new()
	top_hud_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_hud_margin.offset_left = 10.0
	top_hud_margin.offset_right = -10.0
	top_hud_margin.offset_top = 8.0
	top_hud_margin.offset_bottom = 132.0
	top_hud_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	hud_layer.add_child(top_hud_margin)

	var hud_panel: PanelContainer = PanelContainer.new()
	hud_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 3, 22, 6, 10, 8))
	top_hud_margin.add_child(hud_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	hud_panel.add_child(vbox)

	# Row 1: Currencies + CPS (generous vertical padding so 每秒产出 never hugs border!)
	var row1: HBoxContainer = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	vbox.add_child(row1)

	# Gold + CPS wider pill
	pill_gold = PanelContainer.new()
	pill_gold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill_gold.size_flags_stretch_ratio = 1.60
	pill_gold.custom_minimum_size = Vector2(0.0, 56.0)
	pill_gold.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.32), CandyTheme.COCOA, 2, 16, 2, 10, 6))
	row1.add_child(pill_gold)

	var gold_hb: HBoxContainer = HBoxContainer.new()
	gold_hb.add_theme_constant_override("separation", 7)
	gold_hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	pill_gold.add_child(gold_hb)

	var gold_icon_cc: CenterContainer = CenterContainer.new()
	gold_icon_cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_hb.add_child(gold_icon_cc)
	gold_icon_cc.add_child(_HudCurrencyIcon.new("gold", Vector2(26.0, 26.0)))

	var gold_box: VBoxContainer = VBoxContainer.new()
	gold_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_box.alignment = BoxContainer.ALIGNMENT_CENTER
	gold_box.add_theme_constant_override("separation", 1)
	gold_hb.add_child(gold_box)

	lbl_gold = CandyTheme.make_label("0", 19, CandyTheme.COCOA_DARK)
	gold_box.add_child(lbl_gold)
	lbl_cps = CandyTheme.make_label("每秒产出 0/s", 11, CandyTheme.COCOA_SOFT)
	gold_box.add_child(lbl_cps)

	# Star Candy pill
	var star_res: Dictionary = _add_currency_pill(row1, "star_candy", "0", CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.28), "星星糖")
	pill_star = star_res["pill"] as PanelContainer
	lbl_star = star_res["label"] as Label

	# Sweetness pill
	var sweet_res: Dictionary = _add_currency_pill(row1, "sweetness", "0", CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.22), "甜蜜值")
	pill_sweet = sweet_res["pill"] as PanelContainer
	lbl_sweet = sweet_res["label"] as Label

	# Decor Points pill
	var decor_res: Dictionary = _add_currency_pill(row1, "decor_points", "0", CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.14), "装饰点")
	pill_decor = decor_res["pill"] as PanelContainer
	lbl_decor = decor_res["label"] as Label

	# Row 2: Cozy Season/Weather/Time Pill + Active Buff + Mute/ASMR Toggle + Piggy Bank
	var row2: HBoxContainer = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	vbox.add_child(row2)

	var env_pill: PanelContainer = PanelContainer.new()
	env_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 2, 16, 2, 8, 3))
	row2.add_child(env_pill)

	var env_hbox: HBoxContainer = HBoxContainer.new()
	env_hbox.add_theme_constant_override("separation", 3)
	env_pill.add_child(env_hbox)

	btn_season = _make_env_segment("✿ 春")
	btn_season.tooltip_text = "点击切换四季"
	btn_season.pressed.connect(_on_cycle_season_pressed)
	env_hbox.add_child(btn_season)

	env_hbox.add_child(CandyTheme.make_label("·", 14, CandyTheme.COCOA_SOFT))

	btn_weather = _make_env_segment("晴")
	btn_weather.tooltip_text = "点击切换天气"
	btn_weather.pressed.connect(_on_cycle_weather_pressed)
	env_hbox.add_child(btn_weather)

	env_hbox.add_child(CandyTheme.make_label("·", 14, CandyTheme.COCOA_SOFT))

	btn_time = _make_env_segment("09:30")
	btn_time.tooltip_text = "点击切换昼夜时刻"
	btn_time.pressed.connect(_on_cycle_time_pressed)
	env_hbox.add_child(btn_time)

	# Active buff indicator
	pill_buff = PanelContainer.new()
	pill_buff.visible = false
	pill_buff.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2, 8, 2))
	row2.add_child(pill_buff)
	lbl_buff = CandyTheme.make_label("✦ x2", 13, CandyTheme.COCOA_DARK)
	pill_buff.add_child(lbl_buff)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(spacer)

	# Jukebox / 5-Bus ASMR Mixer toggle button
	btn_audio_toggle = _AudioToggleButton.new()
	btn_audio_toggle.name = "BtnAudioToggle"
	btn_audio_toggle.pressed.connect(_on_audio_toggle_pressed)
	row2.add_child(btn_audio_toggle)

	# Pure Zen Mode (Hide-UI) eye-icon toggle button
	btn_zen_toggle = _ZenToggleButton.new()
	btn_zen_toggle.name = "BtnZenToggle"
	btn_zen_toggle.pressed.connect(_on_zen_toggle_pressed)
	row2.add_child(btn_zen_toggle)

	# Quick Offline Piggy Bank / Save button
	btn_piggy = Button.new()
	btn_piggy.text = "离线储蓄罐"
	btn_piggy.custom_minimum_size = Vector2(0.0, 34.0)
	CandyTheme.style_pill_button(btn_piggy, CandyTheme.PEACH, true, 13)
	btn_piggy.pressed.connect(_on_piggy_bank_pressed)
	row2.add_child(btn_piggy)


func _add_currency_pill(parent: HBoxContainer, kind: String, init_text: String, bg: Color, title_hint: String) -> Dictionary:
	var pill: PanelContainer = PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.custom_minimum_size = Vector2(0.0, 56.0)
	pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, CandyTheme.COCOA, 2, 16, 2, 7, 5))
	parent.add_child(pill)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 1)
	pill.add_child(vb)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hb.add_theme_constant_override("separation", 4)
	vb.add_child(top_hb)

	top_hb.add_child(_HudCurrencyIcon.new(kind, Vector2(18.0, 18.0)))

	var val_lbl: Label = CandyTheme.make_label(init_text, 16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	top_hb.add_child(val_lbl)

	var sub_lbl: Label = CandyTheme.make_label(title_hint, 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(sub_lbl)

	return {"pill": pill, "label": val_lbl}


func _make_env_segment(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.flat = true
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	btn.add_theme_color_override("font_hover_color", CandyTheme.PINK_DEEP)
	btn.add_theme_color_override("font_pressed_color", CandyTheme.COCOA)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	CandyTheme.attach_press_bounce(btn)
	return btn


func _build_right_quick_rail() -> void:
	# Sleek compact Right Quick Rail (2x 46x46 custom vector icon badges at top-right y=130)
	right_rail = VBoxContainer.new()
	right_rail.name = "RightQuickRail"
	right_rail.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_rail.offset_left = -64.0
	right_rail.offset_right = -10.0
	right_rail.offset_top = 130.0
	right_rail.offset_bottom = 260.0
	right_rail.add_theme_constant_override("separation", 5)
	right_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(right_rail)

	var right_entries: Array = [
		{"key": "pond", "panel": "pond", "subtab": 0, "label": "锦鲤", "col": Color("#D4F1FA")},
		{"key": "claw", "panel": "arcade", "subtab": 8, "label": "娃娃", "col": Color("#FCE0F0")},
	]
	for item_v in right_entries:
		var item: Dictionary = item_v as Dictionary
		var key_s: String = str(item["key"])
		var btn: _MetaBadgeButton = _MetaBadgeButton.new(key_s, str(item["label"]), item["col"] as Color)
		var pkey: String = str(item["panel"])
		var stab: int = int(item["subtab"])
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			open_panel(pkey, "arcade" if pkey == "arcade" else "", stab, "")
		)
		right_rail.add_child(btn)
		_right_rail_buttons[key_s] = btn


func _build_event_indicator_bar() -> void:
	# Floating right-side off-screen timed event tracking bubbles shifted cleanly below Right Quick Rail (y=266)
	# (NEVER collides with Right Quick Rail or modals!)
	event_bar = VBoxContainer.new()
	event_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	event_bar.offset_left = -228.0
	event_bar.offset_right = -10.0
	event_bar.offset_top = 266.0
	event_bar.offset_bottom = 490.0
	event_bar.add_theme_constant_override("separation", 8)
	event_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(event_bar)


func _build_meta_quick_ribbon() -> void:
	# Compact 56x56 rounded-square pastel icon badges with neat 11px bottom labels
	# (frees huge sky space & hides automatically whenever any modal is open!)
	meta_ribbon = VBoxContainer.new()
	meta_ribbon.set_anchors_preset(Control.PRESET_TOP_LEFT)
	meta_ribbon.offset_left = 10.0
	meta_ribbon.offset_right = 64.0
	meta_ribbon.offset_top = 130.0
	meta_ribbon.offset_bottom = 394.0
	meta_ribbon.add_theme_constant_override("separation", 5)
	meta_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(meta_ribbon)

	var entries: Array = [
		{"key": "quests", "panel": "quests", "subtab": 0, "label": "任务", "col": Color("#FFF0C9")},
		{"key": "farm", "panel": "farm", "subtab": 0, "label": "农场", "col": Color("#DCF4E2")},
		{"key": "wardrobe", "panel": "wardrobe", "subtab": 0, "label": "衣橱", "col": Color("#FCE0EC")},
		{"key": "caravan", "panel": "wardrobe", "subtab": 2, "label": "商队", "col": Color("#E8DCFB")},
	]
	for item_v in entries:
		var item: Dictionary = item_v as Dictionary
		var key_s: String = str(item["key"])
		var btn: _MetaBadgeButton = _MetaBadgeButton.new(key_s, str(item["label"]), item["col"] as Color)
		var pkey: String = str(item["panel"])
		var stab: int = int(item["subtab"])
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			open_panel(pkey, "", stab, "")
		)
		meta_ribbon.add_child(btn)
		_meta_ribbon_buttons[key_s] = btn


func _build_toast_banner() -> void:
	# Mounted on PopupLayer (layer 40) so toasts ALWAYS appear cleanly above open modals!
	toast_panel = PanelContainer.new()
	toast_panel.visible = false
	toast_panel.modulate.a = 0.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.offset_left = -240.0
	toast_panel.offset_right = 240.0
	toast_panel.offset_top = 138.0
	toast_panel.offset_bottom = 186.0
	toast_panel.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM, CandyTheme.COCOA_DARK, 3, 18, 8))
	popup_layer.add_child(toast_panel)

	toast_label = CandyTheme.make_label("", 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_panel.add_child(toast_label)


func _build_bottom_dock() -> void:
	dock_margin = MarginContainer.new()
	dock_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock_margin.offset_left = 8.0
	dock_margin.offset_right = -8.0
	dock_margin.offset_top = -100.0
	dock_margin.offset_bottom = -6.0
	hud_layer.add_child(dock_margin)

	var dock_panel: PanelContainer = PanelContainer.new()
	dock_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 3, 24, 7, 7, 7))
	dock_margin.add_child(dock_panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	dock_panel.add_child(hbox)

	for item_v in DOCK_ITEMS:
		var item: Dictionary = item_v as Dictionary
		var item_id: String = str(item["id"])
		var col: Color = item["color"] as Color
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.text = ""
		CandyTheme.style_button(btn, col.lerp(CandyTheme.CREAM, 0.16), CandyTheme.COCOA_DARK, 16, 3, 14)
		btn.pressed.connect(_on_dock_button_pressed.bind(item_id))

		var inner_vb: VBoxContainer = VBoxContainer.new()
		inner_vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		inner_vb.add_theme_constant_override("separation", 1)
		inner_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(inner_vb)

		var icon_cc: CenterContainer = CenterContainer.new()
		icon_cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_vb.add_child(icon_cc)
		icon_cc.add_child(_DockIconCanvas.new(str(item["icon_kind"])))

		var lbl: Label = CandyTheme.make_label(str(item["label"]), 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_vb.add_child(lbl)

		hbox.add_child(btn)
		dock_buttons[item_id] = {"button": btn, "item": item}


# ==============================================================================
# Pure Zen Mode Restore Pill, Bottom Heartbeat Widgets & Interactive Popups
# ==============================================================================
func _build_zen_restore_button() -> void:
	btn_zen_restore = Button.new()
	btn_zen_restore.name = "BtnZenRestore"
	btn_zen_restore.text = "✦ 还原界面"
	btn_zen_restore.visible = false
	btn_zen_restore.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_zen_restore.offset_left = -124.0
	btn_zen_restore.offset_right = -14.0
	btn_zen_restore.offset_top = -54.0
	btn_zen_restore.offset_bottom = -16.0
	var zen_bg: Color = Color(CandyTheme.CREAM.r, CandyTheme.CREAM.g, CandyTheme.CREAM.b, 0.78)
	var zen_bd: Color = Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, 0.75)
	btn_zen_restore.add_theme_stylebox_override("normal", CandyTheme.make_button_style(zen_bg, zen_bd, 2, 999, 1.5, 12, 4))
	btn_zen_restore.add_theme_stylebox_override("hover", CandyTheme.make_button_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 999, 1.5, 12, 4))
	btn_zen_restore.add_theme_stylebox_override("pressed", CandyTheme.make_button_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 2, 999, 0.5, 12, 4))
	btn_zen_restore.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn_zen_restore.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	btn_zen_restore.add_theme_font_size_override("font_size", 13)
	btn_zen_restore.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	CandyTheme.attach_press_bounce(btn_zen_restore)
	btn_zen_restore.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_set_zen_mode(false)
	)
	hud_layer.add_child(btn_zen_restore)


func _mount_bottom_heartbeat_widgets() -> void:
	# QuickUpgradePill (bottom-left above Bottom Dock, width 112px, height 104px)
	quick_upgrade_pill = QuickUpgradePillScript.new() as Control
	quick_upgrade_pill.name = "QuickUpgradePill"
	quick_upgrade_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	quick_upgrade_pill.offset_left = 10.0
	quick_upgrade_pill.offset_right = 122.0
	quick_upgrade_pill.offset_top = -206.0
	quick_upgrade_pill.offset_bottom = -102.0
	hud_layer.add_child(quick_upgrade_pill)

	# CandySaleTray (8-slot bottom pastry counter shelf to the right of QuickUpgradePill)
	candy_sale_tray = CandySaleTrayScript.new() as Control
	candy_sale_tray.name = "CandySaleTray"
	candy_sale_tray.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	candy_sale_tray.offset_left = 128.0
	candy_sale_tray.offset_right = -10.0
	candy_sale_tray.offset_top = -170.0
	candy_sale_tray.offset_bottom = -102.0
	hud_layer.add_child(candy_sale_tray)
	candy_sale_tray.call("setup", juice_overlay, popup_layer)


func _mount_bunny_gift_play_popup() -> void:
	bunny_gift_play_popup = BunnyGiftPlayPopupScript.new() as Control
	bunny_gift_play_popup.name = "BunnyGiftPlayPopup"
	popup_layer.add_child(bunny_gift_play_popup)
	bunny_gift_play_popup.call("setup", juice_overlay)


# ==============================================================================
# Mount JuiceOverlay (layer 35) & OnboardingGuidance (layer 45)
# ==============================================================================
func _mount_juice_overlay() -> void:
	juice_overlay = JuiceOverlay.new()
	juice_root.add_child(juice_overlay)
	# Pass label=null for sweetness so JuiceOverlay still animates flying hearts & pill pop
	# while MainController formats EconomyManager.sweetness_bn cleanly via CandyTheme.format_big()!
	juice_overlay.setup_hud_targets(
		{
			"gold": {"pill": pill_gold, "label": lbl_gold},
			"star_candy": {"pill": pill_star, "label": lbl_star},
			"sweetness": {"pill": pill_sweet, "label": null},
			"decor_points": {"pill": pill_decor, "label": lbl_decor},
		},
		Callable(self, "_resolve_station_screen_pos"),
		Callable(self, "_is_modal_currently_open")
	)
	juice_overlay.goal_toast_clicked.connect(func() -> void:
		open_panel("quests", "", 0, "")
	)


func _mount_onboarding_guidance() -> void:
	onboarding_guidance = OnboardingGuidance.new()
	onboarding_root.add_child(onboarding_guidance)
	onboarding_guidance.setup(Callable(self, "_resolve_onboarding_target_rect"))


func _is_modal_currently_open() -> bool:
	return _modal_open


func _resolve_station_screen_pos(station_uid: String, fallback_world_pos: Vector2) -> Vector2:
	if _world_node != null and is_instance_valid(_world_node):
		var floor_views_v: Variant = _world_node.get("_floor_views")
		if floor_views_v is Dictionary:
			var floor_views: Dictionary = floor_views_v as Dictionary
			for fv_v in floor_views.values():
				if fv_v is Node and is_instance_valid(fv_v) and (fv_v as Node).has_method("get_station_node"):
					var sn_v: Variant = (fv_v as Node).call("get_station_node", station_uid)
					if sn_v is Node2D and is_instance_valid(sn_v):
						var sn: Node2D = sn_v as Node2D
						return sn.get_global_transform_with_canvas() * Vector2(0.0, -56.0)
	return fallback_world_pos


func _resolve_onboarding_target_rect(target_key: String) -> Rect2:
	match target_key:
		"pot":
			if GameManager != null and not GameManager.stations.is_empty():
				var first_uid: String = str(GameManager.stations.keys()[0])
				var p: Vector2 = _resolve_station_screen_pos(first_uid, Vector2(210.0, 620.0))
				return Rect2(p - Vector2(68.0, 52.0), Vector2(136.0, 114.0))
		"build_or_time":
			if dock_buttons.has("build"):
				var b_info: Dictionary = dock_buttons["build"] as Dictionary
				var btn: Control = b_info["button"] as Control
				if btn != null and is_instance_valid(btn):
					return btn.get_global_rect()
		"photo":
			if dock_buttons.has("photo"):
				var p_info: Dictionary = dock_buttons["photo"] as Dictionary
				var btn_p: Control = p_info["button"] as Control
				if btn_p != null and is_instance_valid(btn_p):
					return btn_p.get_global_rect()
		"farm_or_arcade":
			if _meta_ribbon_buttons.has("farm"):
				var fb: Control = _meta_ribbon_buttons["farm"] as Control
				if fb != null and is_instance_valid(fb):
					return fb.get_global_rect()
	return Rect2()


# ==============================================================================
# Signals & HUD Refresh
# ==============================================================================
func _wire_signals() -> void:
	SignalBus.currency_changed.connect(func(_id: String) -> void: _refresh_hud())
	SignalBus.station_built.connect(func(_u: String, _s: String, _f: int) -> void:
		_refresh_hud()
		if onboarding_guidance != null and GameManager != null and GameManager.stations.size() > 1:
			onboarding_guidance.dismiss(true)
	)
	SignalBus.station_upgraded.connect(func(_u: String, _lvl: int) -> void: _refresh_hud())
	SignalBus.rest_station_built.connect(func(_u: String, _r: String, _f: int) -> void: _refresh_hud())
	SignalBus.rest_station_upgraded.connect(func(_u: String, _lvl: int) -> void: _refresh_hud())
	SignalBus.recipe_upgraded.connect(func(_c: String, _lvl: int) -> void: _refresh_hud())
	SignalBus.time_weather_changed.connect(func(_h: float, _n: bool, _s: String, _w: String) -> void:
		_refresh_time_weather_pills()
	)
	SignalBus.event_spawned.connect(func(_ev: Dictionary) -> void: _refresh_event_bubbles())
	SignalBus.event_claimed.connect(func(_id: String, _rw: Array) -> void: _refresh_event_bubbles())
	SignalBus.event_expired.connect(func(_uid: String) -> void: _refresh_event_bubbles())
	SignalBus.bunny_gift_ready.connect(_on_bunny_gift_ready)
	SignalBus.bunny_play_ready.connect(_on_bunny_play_ready)
	SignalBus.toast_message.connect(show_toast)
	SignalBus.reward_granted.connect(_on_reward_granted)
	SignalBus.open_room_requested.connect(_on_open_room_requested)
	SignalBus.open_photo_studio_requested.connect(_on_open_photo_requested)
	SignalBus.offline_report_ready.connect(func(_rep: Dictionary) -> void:
		call_deferred("_check_offline_report")
	)
	SignalBus.game_loaded.connect(func() -> void:
		_sync_audio_toggle_from_manager()
		_refresh_hud(true)
		_refresh_time_weather_pills()
		_refresh_event_bubbles()
		_refresh_meta_badge_dots()
		if onboarding_guidance != null:
			onboarding_guidance.evaluate_and_start()
	)

	var meta_mgr: Node = get_node_or_null("/root/MetaSystemsManager")
	if meta_mgr != null:
		if meta_mgr.has_signal("quests_updated"):
			meta_mgr.connect("quests_updated", _refresh_meta_badge_dots)
		if meta_mgr.has_signal("farm_updated"):
			meta_mgr.connect("farm_updated", _refresh_meta_badge_dots)


func _refresh_hud(instant_counters: bool = false) -> void:
	if EconomyManager == null:
		return
	if juice_overlay != null:
		juice_overlay.sync_currency_counters(instant_counters)
	else:
		lbl_gold.text = CandyTheme.format_big(EconomyManager.gold)
		lbl_star.text = str(int(EconomyManager.currencies.get("star_candy", 0)))
		lbl_decor.text = str(int(EconomyManager.currencies.get("decor_points", 0)))

	# Always format Sweetness (Recipe Points) via BigNumber so large values (1.2k, 5.4a) stay crisp!
	var sweet_bn: Variant = EconomyManager.get("sweetness_bn")
	if sweet_bn != null:
		lbl_sweet.text = CandyTheme.format_big(sweet_bn)
	else:
		lbl_sweet.text = CandyTheme.format_big(int(EconomyManager.currencies.get("sweetness", 0)))

	lbl_cps.text = "每秒产出 %s/s" % CandyTheme.format_big(EconomyManager.get_total_cps())
	_sync_audio_toggle_from_manager()

	# Active buff check
	var buff_timer: float = float(EconomyManager.active_buffs.get("sweetness_event_timer", 0.0))
	var buff_mult: float = float(EconomyManager.active_buffs.get("sweetness_event_mult", 1.0))
	if buff_timer > 0.5 and buff_mult > 1.01:
		pill_buff.visible = true
		lbl_buff.text = "✦ x%.1f (%s)" % [buff_mult, CandyTheme.format_duration(buff_timer)]
	else:
		pill_buff.visible = false


func _on_bunny_gift_ready(bunny_uid: String) -> void:
	if bunny_gift_play_popup == null or bunny_gift_play_popup.visible:
		return
	if _zen_mode:
		_set_zen_mode(false)
	bunny_gift_play_popup.call("open_gift_box", bunny_uid)


func _on_bunny_play_ready(bunny_uid: String) -> void:
	if bunny_gift_play_popup == null or bunny_gift_play_popup.visible:
		return
	if _zen_mode:
		_set_zen_mode(false)
	bunny_gift_play_popup.call("open_bunny_play", bunny_uid)


func _refresh_meta_badge_dots() -> void:
	if _meta_ribbon_buttons.has("quests") and juice_overlay != null:
		var q_btn: _MetaBadgeButton = _meta_ribbon_buttons["quests"] as _MetaBadgeButton
		q_btn.set_notify_count(juice_overlay.get_claimable_goal_count())


func _sync_audio_toggle_from_manager() -> void:
	if AudioManager != null:
		var is_m: bool = bool(AudioManager.call("is_muted")) if AudioManager.has_method("is_muted") else ((not bool(AudioManager.bgm_enabled)) and (not bool(AudioManager.sfx_enabled)))
		_audio_muted = is_m
	if btn_audio_toggle != null:
		btn_audio_toggle.set_muted_state(_audio_muted)


func _on_audio_toggle_pressed() -> void:
	if ResourceLoader.exists(JUKEBOX_SCRIPT_PATH):
		if _jukebox_popup == null or not is_instance_valid(_jukebox_popup):
			var script_res: Variant = load(JUKEBOX_SCRIPT_PATH)
			if script_res is Script:
				var inst: Variant = (script_res as Script).new()
				if inst is Control:
					_jukebox_popup = inst as Control
					popup_layer.add_child(_jukebox_popup)
					if _jukebox_popup.has_signal("close_requested"):
						_jukebox_popup.connect("close_requested", func() -> void:
							_jukebox_popup.visible = false
							_sync_audio_toggle_from_manager()
						)
		if _jukebox_popup != null and is_instance_valid(_jukebox_popup):
			CandyTheme.play_sfx("pop_open")
			if _jukebox_popup.has_method("open_popup"):
				_jukebox_popup.call("open_popup")
			elif _jukebox_popup.has_method("open"):
				_jukebox_popup.call("open")
			else:
				_jukebox_popup.visible = true
				if _jukebox_popup.has_method("refresh_view"):
					_jukebox_popup.call("refresh_view")
			_sync_audio_toggle_from_manager()
			return

	# Fallback when AudioJukeboxPopup script is not present yet: toggle mute cleanly
	_toggle_audio_mute_direct()


func _toggle_audio_mute_direct() -> void:
	if AudioManager != null and AudioManager.has_method("toggle_mute"):
		_audio_muted = bool(AudioManager.call("toggle_mute"))
	else:
		_audio_muted = not _audio_muted
		if AudioManager != null:
			if AudioManager.has_method("set_muted"):
				AudioManager.call("set_muted", _audio_muted)
			else:
				AudioManager.set_bgm_enabled(not _audio_muted)
				AudioManager.set_sfx_enabled(not _audio_muted)
				if not _audio_muted:
					AudioManager.play_bgm()
	if btn_audio_toggle != null:
		btn_audio_toggle.set_muted_state(_audio_muted)
	if not _audio_muted:
		CandyTheme.play_sfx("click")
		show_toast("♪ 已开启治愈背景音与糖果 ASMR 音效")
	else:
		show_toast("已切换静音模式")


func _on_zen_toggle_pressed() -> void:
	CandyTheme.play_sfx("click")
	_set_zen_mode(not _zen_mode)


func _set_zen_mode(enable: bool, instant: bool = false) -> void:
	if _zen_mode == enable:
		return
	if enable and _modal_open:
		close_modal(true)
	_zen_mode = enable
	if _zen_tween != null and _zen_tween.is_valid():
		_zen_tween.kill()

	if onboarding_guidance != null:
		onboarding_guidance.set_suppressed(enable or _modal_open)

	var dur: float = 0.01 if instant else 0.28
	if enable:
		btn_zen_restore.visible = true
		btn_zen_restore.modulate.a = 0.0
		_zen_tween = create_tween()
		_zen_tween.set_parallel(true)
		_zen_tween.tween_property(top_hud_margin, "offset_top", -142.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(top_hud_margin, "offset_bottom", -18.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(top_hud_margin, "modulate:a", 0.0, dur)
		_zen_tween.tween_property(meta_ribbon, "offset_left", -84.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(meta_ribbon, "offset_right", -30.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(meta_ribbon, "modulate:a", 0.0, dur)
		_zen_tween.tween_property(right_rail, "offset_left", 24.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(right_rail, "offset_right", 78.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(right_rail, "modulate:a", 0.0, dur)
		_zen_tween.tween_property(event_bar, "modulate:a", 0.0, dur)
		_zen_tween.tween_property(dock_margin, "offset_top", 24.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(dock_margin, "offset_bottom", 118.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_zen_tween.tween_property(dock_margin, "modulate:a", 0.0, dur)
		if candy_sale_tray != null:
			_zen_tween.tween_property(candy_sale_tray, "offset_top", 20.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_zen_tween.tween_property(candy_sale_tray, "offset_bottom", 88.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_zen_tween.tween_property(candy_sale_tray, "modulate:a", 0.0, dur)
		if quick_upgrade_pill != null:
			_zen_tween.tween_property(quick_upgrade_pill, "offset_top", 20.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_zen_tween.tween_property(quick_upgrade_pill, "offset_bottom", 124.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_zen_tween.tween_property(quick_upgrade_pill, "modulate:a", 0.0, dur)
		_zen_tween.tween_property(btn_zen_restore, "modulate:a", 1.0, dur)
		_zen_tween.set_parallel(false)
		_zen_tween.tween_callback(func() -> void:
			if not _zen_mode:
				return
			top_hud_margin.visible = false
			meta_ribbon.visible = false
			right_rail.visible = false
			event_bar.visible = false
			dock_margin.visible = false
			if candy_sale_tray != null:
				candy_sale_tray.visible = false
			if quick_upgrade_pill != null:
				quick_upgrade_pill.visible = false
		)
	else:
		top_hud_margin.visible = true
		dock_margin.visible = true
		var show_world_hud: bool = not _modal_open
		meta_ribbon.visible = show_world_hud
		right_rail.visible = show_world_hud
		event_bar.visible = show_world_hud
		if candy_sale_tray != null:
			candy_sale_tray.visible = show_world_hud
		if quick_upgrade_pill != null:
			quick_upgrade_pill.visible = show_world_hud

		_zen_tween = create_tween()
		_zen_tween.set_parallel(true)
		_zen_tween.tween_property(top_hud_margin, "offset_top", 8.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(top_hud_margin, "offset_bottom", 132.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(top_hud_margin, "modulate:a", 1.0, dur)
		_zen_tween.tween_property(meta_ribbon, "offset_left", 10.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(meta_ribbon, "offset_right", 64.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(meta_ribbon, "modulate:a", 1.0 if show_world_hud else 0.0, dur)
		_zen_tween.tween_property(right_rail, "offset_left", -64.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(right_rail, "offset_right", -10.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(right_rail, "modulate:a", 1.0 if show_world_hud else 0.0, dur)
		_zen_tween.tween_property(event_bar, "modulate:a", 1.0 if show_world_hud else 0.0, dur)
		_zen_tween.tween_property(dock_margin, "offset_top", -100.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(dock_margin, "offset_bottom", -6.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_zen_tween.tween_property(dock_margin, "modulate:a", 1.0, dur)
		if candy_sale_tray != null:
			_zen_tween.tween_property(candy_sale_tray, "offset_top", -170.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_zen_tween.tween_property(candy_sale_tray, "offset_bottom", -102.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_zen_tween.tween_property(candy_sale_tray, "modulate:a", 1.0 if show_world_hud else 0.0, dur)
		if quick_upgrade_pill != null:
			_zen_tween.tween_property(quick_upgrade_pill, "offset_top", -206.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_zen_tween.tween_property(quick_upgrade_pill, "offset_bottom", -102.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_zen_tween.tween_property(quick_upgrade_pill, "modulate:a", 1.0 if show_world_hud else 0.0, dur)
		_zen_tween.tween_property(btn_zen_restore, "modulate:a", 0.0, dur * 0.7)
		_zen_tween.set_parallel(false)
		_zen_tween.tween_callback(func() -> void:
			if not _zen_mode:
				btn_zen_restore.visible = false
		)

	SignalBus.zen_mode_changed.emit(_zen_mode)


func _refresh_time_weather_pills() -> void:
	if TimeWeatherManager == null:
		return
	btn_season.text = "✿ %s" % str(TimeWeatherManager.get_season_cn())
	btn_weather.text = str(TimeWeatherManager.get_weather_cn())

	var h_val: float = float(TimeWeatherManager.game_hour)
	var hh: int = int(floor(h_val)) % 24
	var mm: int = int(floor((h_val - floor(h_val)) * 60.0)) % 60
	var phase_cn: String = "夜" if TimeWeatherManager.is_night() else "昼"
	btn_time.text = "%s %02d:%02d" % [phase_cn, hh, mm]


func _refresh_event_bubbles() -> void:
	for c in event_bar.get_children():
		c.queue_free()
	event_bar.visible = (not _modal_open) and (not _zen_mode)
	if GameManager == null or GameManager.active_events.is_empty():
		return
	var now_sec: float = Time.get_unix_time_from_system()
	for ev_uid in GameManager.active_events.keys():
		var ev: Dictionary = GameManager.active_events[ev_uid] as Dictionary
		var floor_idx: int = int(ev.get("floor_index", 0))
		var ev_name: String = str(ev.get("name", "糖果奇遇"))
		var rem: float = float(ev.get("remaining_sec", ev.get("time_left", -1.0)))
		if rem < 0.0 and ev.has("expires_at"):
			rem = maxf(0.0, float(ev.get("expires_at", now_sec)) - now_sec)
		var icon_txt: String = _event_icon_for(str(ev.get("icon_key", ev.get("id", ""))))

		var btn: Button = Button.new()
		var time_tag: String = (" %s" % CandyTheme.format_duration(rem)) if rem > 0.0 else ""
		btn.text = "%s %s · %dF%s →" % [icon_txt, ev_name, floor_idx + 1, time_tag]
		btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		CandyTheme.style_pill_button(btn, CandyTheme.STAR_YELLOW, true, 13)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("pop")
			close_modal()
			SignalBus.focus_floor_requested.emit(floor_idx)
			show_toast("✦ 正在前往 %dF 查看「%s」！" % [floor_idx + 1, ev_name])
		)
		event_bar.add_child(btn)


func _event_icon_for(key: String) -> String:
	var k: String = key.to_lower()
	if k.contains("balloon") or k.contains("hot_air"):
		return "◎"
	if k.contains("star") or k.contains("meteor"):
		return "★"
	if k.contains("frog") or k.contains("rain"):
		return "♪"
	if k.contains("jar") or k.contains("fairy"):
		return "✦"
	if k.contains("gift") or k.contains("parcel"):
		return "◈"
	return "✦"


func show_toast(text_msg: String) -> void:
	if text_msg.strip_edges().is_empty():
		return
	toast_label.text = text_msg
	toast_panel.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	# Position cleanly below night crescent moon (y=216) in world view, or cleanly above bottom dock when a modal is open!
	var target_top: float = 1094.0 if _modal_open else 216.0
	var start_top: float = target_top - 14.0
	toast_panel.modulate.a = 0.0
	toast_panel.offset_top = start_top
	toast_panel.offset_bottom = start_top + 44.0
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.18)
	_toast_tween.tween_property(toast_panel, "offset_top", target_top, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(toast_panel, "offset_bottom", target_top + 44.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.set_parallel(false)
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.28)
	_toast_tween.tween_callback(func() -> void: toast_panel.visible = false)


func _on_reward_granted(rewards: Array, source: String) -> void:
	_refresh_hud()
	if rewards.is_empty():
		return
	var parts: PackedStringArray = PackedStringArray()
	for rw in rewards:
		if not (rw is Dictionary):
			continue
		var rwd: Dictionary = rw as Dictionary
		var rtype: String = str(rwd.get("type", ""))
		var amt: Variant = rwd.get("amount", 0)
		match rtype:
			"gold": parts.append("金币+%s" % CandyTheme.format_big(amt))
			"gold_hours": parts.append("离线金币")
			"star_candy": parts.append("星星糖+%d" % int(amt))
			"sweetness": parts.append("甜蜜值+%s" % CandyTheme.format_big(amt))
			"decor_points": parts.append("装饰点+%d" % int(amt))
			"sugar_crystal": parts.append("糖晶+%d" % int(amt))
			"gacha_ticket": parts.append("扭蛋券+%d" % int(amt))
			"divination_ticket": parts.append("占卜券+%d" % int(amt))
			"arcade_ticket": parts.append("游乐券+%d" % int(amt))
			"sweetness_buff": parts.append("产糖加倍!")
	if not parts.is_empty() and source != "silent":
		var prefix: String = ("【%s】" % source) if not source.is_empty() else "获得奖励："
		show_toast("✦ %s %s" % [prefix, "  ".join(parts)])


func _on_cycle_season_pressed() -> void:
	CandyTheme.play_sfx("click")
	if TimeWeatherManager != null and TimeWeatherManager.has_method("cycle_demo_season"):
		TimeWeatherManager.cycle_demo_season()
		_refresh_time_weather_pills()
		show_toast("✿ 季节已切换为：%s" % str(TimeWeatherManager.get_season_cn()))


func _on_cycle_weather_pressed() -> void:
	CandyTheme.play_sfx("click")
	if TimeWeatherManager != null and TimeWeatherManager.has_method("cycle_demo_weather"):
		TimeWeatherManager.cycle_demo_weather()
		_refresh_time_weather_pills()
		show_toast("✦ 天气已切换为：%s" % str(TimeWeatherManager.get_weather_cn()))


func _on_cycle_time_pressed() -> void:
	CandyTheme.play_sfx("click")
	if TimeWeatherManager != null and TimeWeatherManager.has_method("cycle_demo_time"):
		TimeWeatherManager.cycle_demo_time()
		_refresh_time_weather_pills()
		show_toast("♪ 时刻已切换为：%s" % str(TimeWeatherManager.get_time_period_cn()))


# ==============================================================================
# Modal Host + Elastic Pop_Out / Pop_Out_rev Transitions + Auto-Hide Side HUD
# ==============================================================================
func _on_dock_button_pressed(dock_id: String) -> void:
	if _active_dock_id == dock_id and _modal_open:
		close_modal()
		return
	var info: Dictionary = dock_buttons[dock_id] as Dictionary
	var entry: Dictionary = info["item"] as Dictionary
	open_panel(str(entry["panel"]), dock_id, int(entry["subtab"]))


func _set_side_hud_visible(show_hud: bool) -> void:
	if _side_hud_tween != null and _side_hud_tween.is_valid():
		_side_hud_tween.kill()

	var effective_show: bool = show_hud and (not _zen_mode)
	var world_hud_nodes: Array = [meta_ribbon, right_rail, event_bar, candy_sale_tray, quick_upgrade_pill]

	if not effective_show:
		if _toast_tween != null and _toast_tween.is_valid():
			_toast_tween.kill()
		if toast_panel != null:
			toast_panel.visible = false
		for n_v in world_hud_nodes:
			var ctrl: Control = n_v as Control
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.visible = false
		return

	_side_hud_tween = create_tween()
	_side_hud_tween.set_parallel(true)
	for n_v in world_hud_nodes:
		var ctrl: Control = n_v as Control
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.visible = true
			ctrl.modulate.a = 0.0
			_side_hud_tween.tween_property(ctrl, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func open_panel(panel_key: String, dock_id: String = "", subtab: int = 0, context_uid: String = "") -> void:
	if not PANEL_SCENES.has(panel_key):
		return
	if _zen_mode:
		_set_zen_mode(false, true)
	var panel: Control = _get_or_instantiate_panel(panel_key)
	if panel == null:
		if panel_key == "pond":
			show_toast("✦ 糖果锦鲤池与水族馆正在布置中，请稍候~")
		return

	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()

	if _world_node != null and _world_node.has_method("close_popover"):
		_world_node.call("close_popover")

	# Hide side ribbons & onboarding cleanly so ZERO HUD bleeds over modals!
	_modal_open = true
	_set_side_hud_visible(false)
	if onboarding_guidance != null:
		onboarding_guidance.set_suppressed(true)

	# Hide other panels & reset any lingering scale/alpha
	for key in _panel_instances.keys():
		var inst: Control = _panel_instances[key] as Control
		inst.visible = (key == panel_key)
		inst.scale = Vector2.ONE
		inst.modulate.a = 1.0

	var was_backdrop_visible: bool = modal_backdrop.visible
	modal_backdrop.visible = true
	modal_host.visible = true
	_active_panel_key = panel_key
	_active_dock_id = dock_id if not dock_id.is_empty() else panel_key
	_update_dock_highlights()

	# Apply subtab / context safely
	if panel.has_method("open_with_context"):
		panel.call("open_with_context", subtab, context_uid)
	elif panel.has_method("set_active_tab"):
		panel.call("set_active_tab", subtab)
	if panel.has_method("refresh_view"):
		panel.call("refresh_view")

	# P&S Pop_Out elastic back-out animation + pop_open SFX!
	if AudioManager != null:
		AudioManager.play_sfx("pop_open")

	panel.pivot_offset = modal_host.size * 0.5
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.88, 0.88)
	if not was_backdrop_visible:
		modal_backdrop.modulate.a = 0.0

	_modal_tween = create_tween()
	_modal_tween.set_parallel(true)
	_modal_tween.tween_property(modal_backdrop, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_modal_tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	_modal_tween.tween_property(panel, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _get_or_instantiate_panel(panel_key: String) -> Control:
	if _panel_instances.has(panel_key):
		return _panel_instances[panel_key] as Control
	var scene_path: String = str(PANEL_SCENES[panel_key])
	if not ResourceLoader.exists(scene_path):
		return null
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		return null
	var inst: Control = packed.instantiate() as Control
	if inst == null:
		return null
	inst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_host.add_child(inst)
	_panel_instances[panel_key] = inst

	# Wire standard cross-panel signals
	if inst.has_signal("close_requested"):
		inst.connect("close_requested", func() -> void: close_modal(false))
	if inst.has_signal("open_divination_requested"):
		inst.connect("open_divination_requested", func(b_uid: String) -> void:
			open_panel("arcade", "arcade", 6, b_uid)
		)
	if inst.has_signal("open_play_requested"):
		inst.connect("open_play_requested", func(b_uid: String) -> void:
			if bunny_gift_play_popup != null:
				bunny_gift_play_popup.call("open_bunny_play", b_uid)
		)
	if inst.has_signal("navigate_requested"):
		inst.connect("navigate_requested", _on_meta_navigate_requested)
	if inst.has_signal("open_arcade_requested"):
		inst.connect("open_arcade_requested", func(tab_idx: int) -> void:
			open_panel("arcade", "arcade", tab_idx, "")
		)
	if inst.has_signal("focus_floor_and_close"):
		inst.connect("focus_floor_and_close", func(f_idx: int) -> void:
			close_modal(false)
			SignalBus.focus_floor_requested.emit(f_idx)
		)
	return inst


func close_modal(instant: bool = false) -> void:
	if not _modal_open and not modal_host.visible:
		return
	var closing_panel: Control = null
	if _panel_instances.has(_active_panel_key):
		closing_panel = _panel_instances[_active_panel_key] as Control

	_modal_open = false
	_active_dock_id = ""
	_active_panel_key = ""
	_update_dock_highlights()

	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()

	if instant or closing_panel == null:
		modal_host.visible = false
		modal_backdrop.visible = false
		modal_backdrop.modulate.a = 1.0
		if closing_panel != null:
			closing_panel.scale = Vector2.ONE
			closing_panel.modulate.a = 1.0
		_set_side_hud_visible(true)
		if onboarding_guidance != null:
			onboarding_guidance.set_suppressed(false)
		return

	# P&S Pop_Out_rev crisp shrink-fade + pop_close SFX!
	if AudioManager != null:
		AudioManager.play_sfx("pop_close")

	closing_panel.pivot_offset = modal_host.size * 0.5
	_modal_tween = create_tween()
	_modal_tween.set_parallel(true)
	_modal_tween.tween_property(closing_panel, "scale", Vector2(0.90, 0.90), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_modal_tween.tween_property(closing_panel, "modulate:a", 0.0, 0.14)
	_modal_tween.tween_property(modal_backdrop, "modulate:a", 0.0, 0.15)
	_modal_tween.set_parallel(false)
	_modal_tween.tween_callback(func() -> void:
		if _modal_open:
			return
		modal_host.visible = false
		modal_backdrop.visible = false
		modal_backdrop.modulate.a = 1.0
		if is_instance_valid(closing_panel):
			closing_panel.scale = Vector2.ONE
			closing_panel.modulate.a = 1.0
		_set_side_hud_visible(true)
		if onboarding_guidance != null:
			onboarding_guidance.set_suppressed(false)
	)


func _update_dock_highlights() -> void:
	for dock_id in dock_buttons.keys():
		var info: Dictionary = dock_buttons[dock_id] as Dictionary
		var btn: Button = info["button"] as Button
		var item: Dictionary = info["item"] as Dictionary
		var col: Color = item["color"] as Color
		var is_active: bool = (dock_id == _active_dock_id)
		if is_active:
			btn.add_theme_stylebox_override("normal", CandyTheme.make_button_style(col.lightened(0.06), CandyTheme.COCOA_DARK, 4, 16, 4.0, 4, 4))
			btn.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
		else:
			btn.add_theme_stylebox_override("normal", CandyTheme.make_button_style(col.lerp(CandyTheme.CREAM, 0.18), CandyTheme.COCOA, 3, 16, 2.0, 4, 4))


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# Allow 1-tap switching between bottom dock tabs even while ModalBackdrop scrim is open!
			var gpos: Vector2 = mb.global_position
			for dock_id in dock_buttons.keys():
				var info: Dictionary = dock_buttons[dock_id] as Dictionary
				var dbtn: Button = info["button"] as Button
				if dbtn != null and is_instance_valid(dbtn) and dbtn.get_global_rect().has_point(gpos):
					_on_dock_button_pressed(str(dock_id))
					return
			close_modal(false)


func _on_open_room_requested(bunny_uid: String) -> void:
	open_panel("room", "room", 0, bunny_uid)


func _on_open_photo_requested(bunny_uid: String) -> void:
	open_panel("photo", "photo", 0, bunny_uid)


func _on_meta_navigate_requested(nav_key: String) -> void:
	match nav_key:
		"build", "stations", "floors":
			open_panel("build", "build", 0, "")
		"recipe", "recipes":
			open_panel("build", "recipe", 1, "")
		"bunny", "bunnies":
			open_panel("bunny", "bunny", 0, "")
		"room", "furniture":
			open_panel("room", "room", 0, "")
		"collectibles":
			open_panel("collectibles", "collectibles", 0, "")
		"photo":
			open_panel("photo", "photo", 0, "")
		"arcade", "minigame", "minigames":
			open_panel("arcade", "arcade", 0, "")
		"tarot":
			open_panel("arcade", "arcade", 6, "")
		"gacha":
			open_panel("arcade", "arcade", 7, "")
		"farm":
			open_panel("farm", "farm", 0, "")
		"craft", "crafting":
			open_panel("farm", "farm", 1, "")
		"special", "special_candies":
			open_panel("farm", "farm", 2, "")
		"travel":
			open_panel("farm", "farm", 3, "")
		"wardrobe", "costumes":
			open_panel("wardrobe", "", 0, "")
		"season", "seasons":
			open_panel("wardrobe", "", 1, "")
		"caravan", "shop":
			open_panel("wardrobe", "", 2, "")
		"offers", "jar", "timewarp":
			open_panel("wardrobe", "", 3, "")
		"orders":
			open_panel("quests", "", 1, "")
		"quests":
			open_panel("quests", "", 0, "")
		"pond", "fishing", "aquarium":
			open_panel("pond", "", 0, "")
		"claw":
			open_panel("arcade", "arcade", 8, "")
		"rest":
			open_panel("build", "build", 2, "")
		_:
			open_panel("build", "build", 0, "")


# ==============================================================================
# Piggy Bank / Manual Save & Offline Earnings Welcome Popup (CanvasLayer 40)
# ==============================================================================
func _on_piggy_bank_pressed() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("pop_open")
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("save_game"):
		sm.call("save_game")
	_show_piggy_bank_popup()


func _show_piggy_bank_popup() -> void:
	if _piggy_popup != null and is_instance_valid(_piggy_popup):
		_piggy_popup.queue_free()

	var overlay: Control = _create_popup_backdrop()
	_piggy_popup = overlay

	var center_wrap: CenterContainer = _create_popup_center_wrapper(overlay)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(540.0, 0.0)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 22, 18))
	center_wrap.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PEACH, CandyTheme.COCOA, 3, 14, 8))
	vb.add_child(header)
	header.add_child(CandyTheme.make_label("糖果离线储蓄罐 · 云端小账本", 20, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var cps_str: String = CandyTheme.format_big(EconomyManager.get_total_cps()) if EconomyManager != null else "0"
	var cap_sec: float = float(DataRegistry.economy.get("offline_cap_seconds", 28800.0)) if DataRegistry != null else 28800.0
	var rate_f: float = float(DataRegistry.economy.get("offline_rate_factor", 0.5)) if DataRegistry != null else 0.5
	var info: Label = CandyTheme.make_label(
		"当前每秒产出：%s 金币/秒\n离线收益倍率：%d%%（最长累计 %d 小时）\n游戏进度已安全保存至本地档案！" % [cps_str, int(round(rate_f * 100.0)), int(round(cap_sec / 3600.0))],
		16,
		CandyTheme.COCOA_DARK,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(info)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(btn_row)

	var btn_save: Button = Button.new()
	btn_save.text = "立即保存"
	CandyTheme.style_button(btn_save, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_save.pressed.connect(func() -> void:
		CandyTheme.play_sfx("pop")
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("save_game"):
			sm.call("save_game")
		show_toast("✦ 糖果塔进度已安全存档！")
	)
	btn_row.add_child(btn_save)

	var btn_close: Button = Button.new()
	btn_close.text = "好的 ✓"
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_close.pressed.connect(func() -> void:
		if AudioManager != null:
			AudioManager.play_sfx("pop_close")
		overlay.queue_free()
	)
	btn_row.add_child(btn_close)


func _is_positive_amount(val: Variant) -> bool:
	if val == null:
		return false
	if val is Object and val.has_method("gt"):
		return bool(val.call("gt", BigNumber.zero()))
	if val is Dictionary:
		return float((val as Dictionary).get("mantissa", 0.0)) > 0.0
	if val is float or val is int:
		return float(val) > 0.0
	return false


func _check_offline_report() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var report: Variant = sm.get("pending_offline_report")
	if not (report is Dictionary):
		return
	var rep: Dictionary = report as Dictionary
	if rep.is_empty():
		return
	var rollback: bool = bool(rep.get("clock_tampered", rep.get("clock_rollback", rep.get("rollback_detected", false))))
	var elapsed: float = float(rep.get("capped_seconds", rep.get("offline_seconds", rep.get("elapsed_seconds", 0.0))))
	var gold_val: Variant = rep.get("gold", rep.get("gold_earned", null))
	var sweet_val: Variant = rep.get("sweetness", rep.get("sweetness_int", 0))
	var has_gold: bool = _is_positive_amount(gold_val)
	var has_sweet: bool = _is_positive_amount(sweet_val)
	if not rollback and not has_gold and not has_sweet and elapsed < 10.0:
		return
	_show_offline_earnings_popup(rep, rollback, elapsed, gold_val)


func _show_offline_earnings_popup(rep: Dictionary, rollback: bool, elapsed: float, gold_val: Variant) -> void:
	if _offline_popup != null and is_instance_valid(_offline_popup):
		_offline_popup.queue_free()

	var overlay: Control = _create_popup_backdrop()
	_offline_popup = overlay

	var center_wrap: CenterContainer = _create_popup_center_wrapper(overlay)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(560.0, 0.0)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 22, 20))
	center_wrap.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PINK if not rollback else CandyTheme.RED_SOFT, CandyTheme.COCOA, 3, 14, 8))
	vb.add_child(header)
	header.add_child(CandyTheme.make_label(
		"系统时间回拨提示" if rollback else "★ 欢迎回到糖果屋！",
		22, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER
	))

	if rollback:
		var warn: Label = CandyTheme.make_label(
			"兔兔们发现设备时间似乎往回拨啦！\n为保护糖果塔经济平衡，本次离线收益已保护性归零，继续享受此刻的甜蜜时光吧～",
			16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER
		)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(warn)

		var btn_ok: Button = Button.new()
		btn_ok.text = "知道了 ✓"
		CandyTheme.style_button(btn_ok, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 17)
		btn_ok.pressed.connect(func() -> void:
			if AudioManager != null:
				AudioManager.play_sfx("pop_close")
			var sm_r: Node = get_node_or_null("/root/SaveManager")
			if sm_r != null and sm_r.has_method("claim_offline_report"):
				sm_r.call("claim_offline_report", false)
			overlay.queue_free()
		)
		vb.add_child(btn_ok)
		return

	var earned_str: String = CandyTheme.format_big(gold_val)
	var sweet_val: Variant = rep.get("sweetness", rep.get("sweetness_int", 0))
	var has_sweet: bool = _is_positive_amount(sweet_val)
	var sweet_str: String = CandyTheme.format_big(sweet_val)

	var body: Label = CandyTheme.make_label(
		"你离开糖果塔的 %s 里，\n兔兔们勤劳熬糖与午睡休息，为你存下了双份满满收益！" % CandyTheme.format_duration(elapsed),
		16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(body)

	# Dual Currency Offline Reward Cards: Gold + Sweetness (Recipe Points)
	var reward_row: HBoxContainer = HBoxContainer.new()
	reward_row.add_theme_constant_override("separation", 10)
	vb.add_child(reward_row)

	var gold_box: PanelContainer = PanelContainer.new()
	gold_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_box.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.30), CandyTheme.COCOA, 3, 18, 2, 12, 10))
	reward_row.add_child(gold_box)
	var g_vb: VBoxContainer = VBoxContainer.new()
	g_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	g_vb.add_theme_constant_override("separation", 3)
	gold_box.add_child(g_vb)
	var g_hb: HBoxContainer = HBoxContainer.new()
	g_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	g_hb.add_theme_constant_override("separation", 6)
	g_vb.add_child(g_hb)
	g_hb.add_child(_HudCurrencyIcon.new("gold", Vector2(24.0, 24.0)))
	g_hb.add_child(CandyTheme.make_label("+%s" % earned_str, 22, CandyTheme.COCOA_DARK))
	g_vb.add_child(CandyTheme.make_label("离线金币", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))

	var sweet_box: PanelContainer = PanelContainer.new()
	sweet_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sweet_box.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 18, 2, 12, 10))
	reward_row.add_child(sweet_box)
	var s_vb: VBoxContainer = VBoxContainer.new()
	s_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	s_vb.add_theme_constant_override("separation", 3)
	sweet_box.add_child(s_vb)
	var s_hb: HBoxContainer = HBoxContainer.new()
	s_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	s_hb.add_theme_constant_override("separation", 6)
	s_vb.add_child(s_hb)
	s_hb.add_child(_HudCurrencyIcon.new("sweetness", Vector2(24.0, 24.0)))
	s_hb.add_child(CandyTheme.make_label("+%s" % (sweet_str if has_sweet else "0"), 22, CandyTheme.COCOA_DARK))
	s_vb.add_child(CandyTheme.make_label("离线甜蜜值 (食谱点)", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(btn_row)

	var btn_claim: Button = Button.new()
	btn_claim.text = "开心领取"
	btn_claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_claim, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 17)
	btn_claim.pressed.connect(func() -> void:
		CandyTheme.play_sfx("reward")
		var sm_c: Node = get_node_or_null("/root/SaveManager")
		if sm_c != null and sm_c.has_method("claim_offline_report"):
			sm_c.call("claim_offline_report", false)
		if juice_overlay != null:
			juice_overlay.spawn_burst("gold", Vector2(360.0, 640.0), 10)
			if has_sweet:
				juice_overlay.spawn_burst("sweetness", Vector2(360.0, 640.0), 6)
		_refresh_hud()
		show_toast("✦ 已领取离线金币 +%s、甜蜜值 +%s！" % [earned_str, sweet_str])
		overlay.queue_free()
	)
	btn_row.add_child(btn_claim)

	var btn_double: Button = Button.new()
	btn_double.text = "双倍领取 ✦"
	btn_double.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_double, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 17)
	btn_double.pressed.connect(func() -> void:
		CandyTheme.play_sfx("reward")
		var sm_d: Node = get_node_or_null("/root/SaveManager")
		if sm_d != null and sm_d.has_method("claim_offline_report"):
			sm_d.call("claim_offline_report", true)
		if juice_overlay != null:
			juice_overlay.spawn_burst("gold", Vector2(360.0, 640.0), 10)
			if has_sweet:
				juice_overlay.spawn_burst("sweetness", Vector2(360.0, 640.0), 8)
		_refresh_hud()
		show_toast("✦ 双倍离线金币与甜蜜值已全部到账！")
		overlay.queue_free()
	)
	btn_row.add_child(btn_double)


func _create_popup_backdrop() -> Control:
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.20, 0.14, 0.11, 0.54)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup_layer.add_child(overlay)
	return overlay


func _create_popup_center_wrapper(overlay: Control) -> CenterContainer:
	var cc: CenterContainer = CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(cc)
	return cc


func dismiss_transient_popups() -> void:
	if _offline_popup != null and is_instance_valid(_offline_popup):
		_offline_popup.queue_free()
		_offline_popup = null
	if _piggy_popup != null and is_instance_valid(_piggy_popup):
		_piggy_popup.queue_free()
		_piggy_popup = null


func _center_control(ctrl: Control) -> void:
	ctrl.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH
