extends Node2D
## 蜡像馆 · 三段垂直切片（馆外 → 大厅 → 蜡像厅）
## 640x360 / 16px 格 / 墙 = 顶面 8 + 正面 96 / 角色 16x32 / YSort / 脚影 / 门过场
## 全部图形运行时生成，不依赖 art/。

const SceneData = preload("res://scripts/scene_data.gd")

const W := 640
const H := 360
const CELL := 16
const WALL_CAP := 24
const FLOOR_TOP := 128
const FLOOR_BOTTOM := 344

const VP_Y := 150.0          # 雾街/浅层雾的灭点高度（与 _make_street_bg 一致）
const ST_SCALE_NEAR := 1.06  # 站在画面底部时的人物缩放
const ST_SCALE_FAR := 0.34   # 贴到灭点时的人物缩放
const ST_NEAR_Y := 340.0     # 最近处
const ELI_SPR_H := 44.0      # 伊莱站立贴图高度（用于透视缩放时贴地）


enum R { OUT, HALL, STAIR, WAX, STREET, MEMORY, STAIRSIDE, FOG, SHOP, WARM }

var room := R.OUT
var shop_done := false
var shop_seen := false
var fog_door_pending := false
var shop_item := ""
var shop_case_hits := 0
var warm_talked := false
var child_pos := Vector2.ZERO
var room_layer: Node2D
var deco: Node2D
var ysort: Node2D
var player: Sprite2D
var eli_spr: Sprite2D
var eli_foot := Vector2.ZERO
var player_shadow: Sprite2D
var prompt: Label
var dlg: Panel
var dlg_label: Label
var fade: ColorRect

var p_pos := Vector2(320, 200)
var p_dir := "down"
var p_frame := 0
var frame_t := 0.0
var can_move := true
var fading := false
var blocked: Array = []
var door_rect := Rect2(300, 80, 32, 48)
var door_to := R.OUT
var back_zone := Rect2(284, 330, 72, 16)
var back_to := R.OUT
var has_back := false
var room_title := ""
var interact: Array = []
var bgm: AudioStreamPlayer
var sfx: AudioStreamPlayer
var _bgm_base := ""
var _foot_t := 0.0
var _muted := false
var _audio_cache := {}
var _fade_watch := 0.0

# —— 暖光层 ——
var warm_rect: ColorRect
var warm_sprite: Sprite2D
var dust: Array = []
var warm_amt := 0.0
var _warm_t := 0.0

# —— 忆室 / 掌机 ——
var mem_seen_teacher := false
var pending_mem_door := false
# 真结局「我来看你了」：等商店对话读完再播墓前动画
var grave_anim_pending := false
var pending_shop_door := false
# 彩蛋：连续两次凝视妻子蜡像（走远 / 点别的东西就清零，不影响任何剧情 flag）
var wife_click := 0
var wife_sit_seen := false
var whisper_heard := false
var child_talked := false
var wife_click_pos := Vector2.ZERO
var wax_spr: Sprite2D = null
var fire_spr: Sprite2D = null
var face_spr := {}          # kind -> Sprite2D（凝视微动用）
var face_twitch := {}       # kind -> 微动帧贴图（懒生成）
var fire_frames: Array = []
var fire_t := 0.0
var fire_i := 0
var wax_layer: CanvasLayer = null
var wax_t := 0.0
var wax_on := false
var easter_wife_n := 0
var wife_pos := Vector2.ZERO
var con_open := false
var con_board: Array = []
var con_piece := {}
var con_next := 0
var con_score := 0
var con_lines := 0
var con_fall_t := 0.0
var con_repeat_t := 0.0
var con_repeat_dir := 0
var con_soft := false
var con_flash := 0.0
var con_root: Control
var con_rect: TextureRect
var con_img: Image
var con_tex: ImageTexture
var con_score_label: Label
var con_hint: Label
var con_rain: AudioStreamPlayer
var portrait_tex: Texture2D = null
var portrait: TextureRect
var speaker_label: Label
var say_queue: Array = []
var say_i := 0

# --- 流程状态 ---
var my_path: Array = []
var death_n := 0
var cycle_n := 0
var door_list: Array = []
var node_marks: Array = []
var menu_root: Control
var menu_panel: Panel
var menu_title: Label
var menu_box: VBoxContainer
var menu_id := ""
var menu_letters: Array = []
var choice_cb := Callable()      # 临时选项回调（不为空时，_on_choice 走它）
var video_layer: CanvasLayer
var video_player: VideoStreamPlayer
var video_skip := false
var menu_sel := 0
var pause_root: Control
var ui_root: CanvasLayer
var pause_info: Label
var pause_vb: VBoxContainer
var pause_keyhelp: Label
var paused := false
var vol_step := 3
var _pulse_t := 0.0
var pending_ending: Dictionary = {}
var spawn_override := Vector2.ZERO
var card: ColorRect
var card_title: Label
var card_body: Label
var card_hint: Label
var relic_root: Control
var relic_open := false
var relic_no: Label
var relic_title: Label
var relic_meta: Label
var relic_body: Label
var hud: Label
var obj_lbl: Label
var obj_stage := 0
var hall_track_hint := false
var wax_track_hint := false
var cg: TextureRect

# 色板
const C_VOID := Color("0b0d12")
const C_OUTLINE := Color("0c0e12")
const C_MORTAR := Color("181c24")

var floor_pal: Array = [Color("434a5a"), Color("3b4250"), Color("4b5364")]
var wall_a := Color("3a4050")
var wall_kind := "brick"
var wall_b := Color("323847")
var wall_hl := Color("4a5265")
var warm := Color("e0a860")

# ---------------------------------------------------------------- 工具
func _img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)

func _fill(im: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(max(0, y), min(im.get_height(), y + h)):
		for xx in range(max(0, x), min(im.get_width(), x + w)):
			im.set_pixel(xx, yy, c)

func _px(im: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
		im.set_pixel(x, y, c)

func _tex(im: Image) -> ImageTexture:
	return ImageTexture.create_from_image(im)

func _sprite(src, pos: Vector2, z: int = 0, parent: Node = null) -> Sprite2D:
	if parent == null:
		parent = deco
	var s := Sprite2D.new()
	s.texture = _tex(src) if src is Image else src
	s.centered = false
	s.position = pos
	s.z_index = z
	parent.add_child(s)
	return s

# ---------------------------------------------------------------- 地面 / 墙
func _make_floor() -> ImageTexture:
	var rows := int(ceil(float(FLOOR_BOTTOM - FLOOR_TOP) / CELL))
	var cols := int(ceil(float(W) / CELL))
	var im := _img(cols * CELL, rows * CELL)
	_fill(im, 0, 0, im.get_width(), im.get_height(), C_MORTAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	for ty in range(rows):
		for tx in range(cols):
			var ox := tx * CELL
			var oy := ty * CELL
			var base: Color = floor_pal[rng.randi_range(0, floor_pal.size() - 1)]
			_fill(im, ox, oy, CELL - 1, CELL - 1, base)
			# 砖缝：上沿受光、下沿落影、左右压暗，让每块地砖有厚度
			_fill(im, ox, oy, CELL - 1, 1, base.lightened(0.07))
			_fill(im, ox, oy + CELL - 2, CELL - 1, 1, base.darkened(0.12))
			_fill(im, ox, oy + 1, 1, CELL - 2, base.darkened(0.05))
			_fill(im, ox + CELL - 2, oy + 1, 1, CELL - 2, base.darkened(0.05))
			# 磨损：小块崩口 / 一道裂纹 / 淡淡的水渍
			var roll := rng.randf()
			if roll < 0.06:
				var cx := ox + rng.randi_range(3, 9)
				var cy := oy + rng.randi_range(3, 9)
				_fill(im, cx, cy, rng.randi_range(2, 4), 1, base.darkened(0.22))
			elif roll < 0.09:
				var gx := ox + rng.randi_range(4, 11)
				_fill(im, gx, oy + 2, 1, rng.randi_range(4, 9), base.darkened(0.18))
			elif roll < 0.14:
				var sx := ox + rng.randi_range(1, 5)
				var sy := oy + rng.randi_range(1, 5)
				_fill(im, sx, sy, rng.randi_range(4, 8), rng.randi_range(3, 6), base.darkened(0.06))
	return _tex(im)

func _shade_rect(im: Image, x0: int, y0: int, w: int, h: int, tint: Color, amount: float) -> void:
	# 对已有像素做"往某个颜色偏"的混色（保留原 alpha），避免半透明像素把墙打穿成黑条
	var tw := im.get_width()
	var th := im.get_height()
	for y in range(max(0, y0), min(th, y0 + h)):
		for x in range(max(0, x0), min(tw, x0 + w)):
			var c := im.get_pixel(x, y)
			c = c.lerp(Color(tint.r, tint.g, tint.b, c.a), amount)
			im.set_pixel(x, y, c)


func _px_glow(im: Image, cx: int, cy: int, rad: int, col: Color, a: float) -> void:
	# 写带 alpha 的柔和光晕（用于火光/烛光）
	var tw := im.get_width()
	var th := im.get_height()
	for y in range(-rad, rad + 1):
		for x in range(-rad, rad + 1):
			var d: float = sqrt(float(x * x + y * y)) / float(maxi(1, rad))
			if d > 1.0:
				continue
			var px := cx + x
			var py := cy + y
			if px < 0 or py < 0 or px >= tw or py >= th:
				continue
			var c := im.get_pixel(px, py)
			var na: float = clampf(c.a + a * (1.0 - d) * (1.0 - d), 0.0, 1.0)
			im.set_pixel(px, py, Color(col.r, col.g, col.b, na))


func _px_rect(im: Image, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	# 直接写入不透明像素（用于需要镂空背景的小部件）
	var tw := im.get_width()
	var th := im.get_height()
	for y in range(maxi(0, y0), mini(th, y0 + h)):
		for x in range(maxi(0, x0), mini(tw, x0 + w)):
			im.set_pixel(x, y, c)


func _make_wall() -> ImageTexture:
	# 程序化砖墙：错缝、每块砖独立受光、灰浆缝、勾边、湿痕与底部的烟熏过渡
	var h := FLOOR_TOP - WALL_CAP
	var im := _img(W, h)
	_fill(im, 0, 0, W, h, C_MORTAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991

	var bw := 16
	var bh := 8
	var row := 0
	var y0 := 0
	while y0 < h:
		var shift := 0 if row % 2 == 0 else int(bw / 2)
		var jitter := rng.randi_range(0, 1)
		var x := -shift
		while x < W:
			# 单块砖的基色：两种主调之间随机，偶尔掺一块被烟熏旧的
			var base: Color = wall_a if rng.randf() < 0.55 else wall_b
			base = base.lerp(wall_hl, rng.randf() * 0.10)
			base = base.darkened(rng.randf() * 0.14)
			if rng.randf() < 0.06:
				base = base.lerp(C_MORTAR.darkened(0.25), 0.45)

			var bx := x + 1
			var by := y0 + 1 + jitter
			var bwid := bw - 1
			var bhei := bh - 1
			if bx + bwid > W:
				bwid = W - bx
			if by + bhei > h:
				bhei = h - by
			if bwid <= 0 or bhei <= 0:
				x += bw
				continue

			_fill(im, bx, by, bwid, bhei, base)
			# 砖体受光：上沿提亮、左沿微亮、下沿压暗、右沿微暗，形成"凸起"的砖
			_fill(im, bx, by, bwid, 1, base.lightened(0.16))
			_fill(im, bx, by, 1, bhei, base.lightened(0.08))
			_fill(im, bx, by + bhei - 1, bwid, 1, base.darkened(0.18))
			_fill(im, bx + bwid - 1, by, 1, bhei, base.darkened(0.10))
			# 灰浆凹槽：砖上方 1px 极淡反光，让缝看着是凹进去的
			if by - 1 > 6:
				_shade_rect(im, bx, by - 1, bwid, 1, wall_hl, 0.14)

			# 破损：真啃掉一块的缺角、裂纹、旧砖换色
			var roll := rng.randf()
			if roll < 0.05:
				var cw := rng.randi_range(2, 4)
				var chh := rng.randi_range(1, 2)
				var cx := bx + rng.randi_range(0, max(0, bwid - cw))
				var cy := by + rng.randi_range(0, max(0, bhei - chh))
				_fill(im, cx, cy, cw, chh, C_MORTAR)
				_fill(im, cx, cy, cw, 1, base.lightened(0.22))
			elif roll < 0.08:
				var sx := bx + rng.randi_range(2, max(2, bwid - 2))
				_fill(im, sx, by + 1, 1, max(1, bhei - 2), base.darkened(0.32))
			elif roll < 0.11:
				_fill(im, bx, by, bwid, bhei, base.darkened(0.20))

			x += bw
		y0 += bh
		row += 1

	# 墙面的旧污：几道短促的横向擦痕与斑点，贴着砖缝走，不要成块
	for i in range(46):
		var gx := rng.randi_range(6, W - 40)
		var gy := rng.randi_range(10, h - 16)
		var gw := rng.randi_range(6, 26)
		var ga := 0.06 + rng.randf() * 0.07
		_shade_rect(im, gx, gy, gw, 1, Color(0.02, 0.02, 0.02), ga)
		if rng.randf() < 0.35:
			_shade_rect(im, gx + rng.randi_range(0, gw / 2), gy + 1, rng.randi_range(2, 6), 1, Color(0.02, 0.02, 0.02), ga * 0.6)
	for i in range(26):
		var px2 := rng.randi_range(8, W - 12)
		var py2 := rng.randi_range(12, h - 18)
		var pw2 := rng.randi_range(2, 5)
		var ph2 := rng.randi_range(1, 3)
		_shade_rect(im, px2, py2, pw2, ph2, Color(0.30, 0.26, 0.22), 0.10)

	# 上部檐口：亮压顶 + 投影线，让墙"有厚度"
	_fill(im, 0, 0, W, 3, wall_hl)
	_fill(im, 0, 3, W, 1, wall_hl.lightened(0.10))
	_fill(im, 0, 5, W, 2, C_MORTAR.darkened(0.10))
	_fill(im, 0, 7, W, 1, wall_b.darkened(0.30))

	# 湿痕：几道自上而下的暗色竖条，边缘再淡一点
	var streaks := [[38, 14, 44], [121, 9, 66], [204, 6, 30], [292, 12, 84], [371, 7, 52],
			[455, 15, 96], [538, 10, 38], [601, 5, 24]]
	for st in streaks:
		var sx2: int = int(st[0])
		var sw: int = int(st[1])
		var sh: int = int(st[2])
		var sa := 0.12 + rng.randf() * 0.10
		var shh: int = min(sh, h - 8)
		_shade_rect(im, sx2, 8, sw, shh, Color(0.05, 0.06, 0.09), sa)
		_shade_rect(im, sx2 - 1, 8, 1, shh, Color(0.05, 0.06, 0.09), sa * 0.45)
		_shade_rect(im, sx2 + sw, 8, 1, shh, Color(0.05, 0.06, 0.09), sa * 0.45)

	# 贴地一段烟熏 / 潮气，把墙脚压进暗处
	for i in range(18):
		var a := float(i) / 18.0
		_shade_rect(im, 0, h - 18 + i, W, 1, Color(0.03, 0.035, 0.05), 0.42 * a)

	# 左缘弱化（避免和画面边框打架）
	_fill(im, 0, 0, 3, h, wall_b.darkened(0.28))
	return _tex(im)


# ---------------------------------------------------------------- 门
func _make_door(warm_seam: bool = true, style: String = "") -> ImageTexture:
	if style == "fairy":
		return _make_door_fairy()
	var im := _img(32, 48)
	_fill(im, 0, 0, 32, 48, C_OUTLINE)
	_fill(im, 1, 1, 30, 46, Color("3c2b20"))
	_fill(im, 4, 4, 24, 42, Color("59392a"))
	_fill(im, 5, 5, 22, 2, Color("6b4634"))
	if warm_seam:
		_fill(im, 14, 6, 2, 38, Color("c98b46"))
		_fill(im, 15, 8, 1, 34, Color("f0c27a"))
	_fill(im, 6, 10, 6, 14, Color("4b3023"))
	_fill(im, 19, 10, 6, 14, Color("4b3023"))
	_fill(im, 6, 28, 6, 12, Color("4b3023"))
	_fill(im, 19, 28, 6, 12, Color("4b3023"))
	_fill(im, 25, 26, 2, 3, Color("b08a52"))
	_fill(im, 2, 45, 28, 2, Color("8a6a3c"))
	return _tex(im)

func _make_shadow() -> ImageTexture:
	var im := _img(16, 6)
	for y in range(6):
		for x in range(16):
			var dx := (x - 7.5) / 8.0
			var dy := (y - 2.5) / 3.0
			var d := sqrt(dx * dx + dy * dy)
			_px(im, x, y, Color(0, 0, 0, clampf(1.0 - d, 0.0, 1.0) * 0.55))
	return _tex(im)

# ---------------------------------------------------------------- 角色
# 调色直接取自立绘（portrait_player_*）：头发近黑、皮肤惨白、大衣冷蓝、裤子更深一档
var PAL := {
	".": Color(0, 0, 0, 0),
	"k": Color("16161a"),   # 描边
	"h": Color("3b3833"),   # 头发
	"H": Color("4e4a44"),   # 头发亮
	"J": Color("2a2825"),   # 头发暗
	"s": Color("e6e0d8"),   # 皮肤
	"S": Color("c9c2b8"),   # 皮肤阴影
	"e": Color("121318"),   # 眼睛
	"w": Color("e9e7e0"),   # 衬衫
	"W": Color("cfccc4"),   # 衬衫阴影
	"v": Color("b3b0a9"),   # 衬衫深阴影
	"b": Color("33333a"),   # 皮带
	"B": Color("71717a"),   # 皮带扣
	"p": Color("4f5865"),   # 裤子
	"P": Color("5f6977"),   # 裤子亮
	"q": Color("3d444f"),   # 裤子暗
	"o": Color("1e1e22"),   # 鞋
	# 大衣版（别的时空的自己）
	"c": Color("232a38"), "C": Color("39445c"), "d": Color("171d29"),
	"t": Color("2b3140"), "T": Color("3d465b"),
}

const FRONT := [
	"........................", "........kkkkkkkk........", ".......kkkkkkkkkk.......",
	".....kkkkkkkkkkkkkk.....", "....khHHHHHHHHHHHHhk....", "....hhHHHHHHHHHHHHhh....",
	"....JhhhhhhhhhhhhhhJ....", "....JhhhhhhhhhhhhhhJ....", "....Jh.hSSSSSSSSh.hJ....",
	"....Jh.hSeeSSeeSh.hJ....", "....Jh.hSssssssSh.hJ....", "....Jh.hSssSSssSh.hJ....",
	"....Jh.hSssssssSh.hJ....", ".......hSsSSSSsSh.......", ".......hssssssssh.......",
	".......kkkkkkkkkk.......", "........kwwWwwwk........", "......kkkkkkkkkkkk......",
	".....WwWwWWWWWWwvwv.....", ".....WwWwwwwwwwwvwv.....", ".....WwWwwwwwwwwvwv.....",
	".....WwWwwwwwwwwvwv.....", ".....WwWwwwwwwwwvwv.....", ".....WwWwwwwwwwwvwv.....",
	".....WwWwwwwwwwwvwv.....", ".....WwWWWWWWWWWvwv.....", ".....vvWwwwwwwwwvvv.....",
	".....kkkbbbBBbbbkkk.....", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................",
]

const SIDE := [
	"........................", ".......kkkkkkkk.........", "......kkkkkkkkkk........",
	".....kHHHHHHHHHkk.......", "....khHHHHHHHHHhhk......", ".....hhhhhhhhhhhh.......",
	".....hhhhhhhhJJhh.......", ".....hhhhhhhhJJhh.......", ".....hhhhhhhhhhhh.......",
	".....SSSSSSShhhhh.......", ".....seesssshhhhh.......", "....Sssssssshhhhh.......",
	"....Sssssssshhhhh.......", ".....ssssssshhhh........", ".....sSSSssshhhh........",
	".....kkkkkkkkkhh........", ".......wwwwwwk..........", "......kkkkkkkkkkkk......",
	".....WwWwwwwwwwv........", ".....WwWwwwwwwwv........", ".....WwWwwwwwwwv........",
	".....WwWwwwwwwwv........", ".....WwWwwwwwwwv........", ".....WwWwwwwwwwv........",
	".....WwWwWWWWWWv........", ".....WwWwwwwwwwv........", ".....vvWwwwwwwwv........",
	".....kkkbbbbbbbk........", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................",
]


# ---- 3 头身主角（与伊莱同规格，2026-12-04）
const FRONT_CHIBI := [
	"........................", ".........kkkkkk.........", "........khhhhhhk........",
	".......khhHHHHhhk.......", ".......khHHhhhhhk.......", ".......khhhhhhhhk.......",
	".......khhhhhhhhk.......", ".......khhhhhhhhk.......", ".......khhhhhhhhk.......",
	".......khsssssshk.......", ".......khJJssJJhk.......", ".......kheesSeehk.......",
	".......khssSSsshk.......", ".......khsssssshk.......", "........kkkkkkkk........",
	".........kSSSSk.........", "........kvvvvvvk........", ".....kkkkkwwwwkkkkk.....",
	"....kWwwwwwwwwwwwwWk....", "....kWvwwwwwwwwwwvWk....", "....kWvwwwwwwwwwwvWk....",
	"....kWvwwwwwWwwwwvk.....", "....kWvwwwwWWwwwwvk.....", "....kWvwwwwwWwwwwvk.....",
	"....kWWwwwwwWwwwwWWk....", ".....kWwwwwwWwwwwWk.....", ".....kWwwwwwwwwwwWk.....",
	".....kbbbbbBBbbbbbk.....",
]

const SIDE_CHIBI := [
	"........................", "..........kkkkkk........", ".........khhhhhhk.......",
	"........khhHHHHhhk......", "........khhhhhhhhk......", "........khhhhhhhhk......",
	".......khhhhhhhhhk......", ".......kshhhhhhhk.......", ".......ksssssshhk.......",
	".....kksssssssshk.......", "....kSssesssssshk.......", ".....kSsesssssshk.......",
	"......ksssssssshk.......", ".....kSsssssskkk........", "......kkkkkkkk..........",
	".........kSSSSk.........", "........kvvvvvvk........", ".......kkkwwwwkkkk......",
	"......kWWwwwwwwwwvk.....", "......kWWwwwwwwwwvk.....", "......kWWwwwwwwwwvk.....",
	"......kWWwwwwwwwwvk.....", "......kWWwwwwwwwwvk.....", "......kWWwwwwwwwvk......",
	"......kWWWwwwwwwvk......", "......kWwwwwwwwwvk......", "......kWwwwwwwwwvk......",
	".....kkbbBbbbbbbbk......",
]
const COAT_FRONT := [
	"........................", "........kkkkkkkk........", ".......kkkkkkkkkk.......",
	"......kHHHHHHHHHHk......", ".....khHHHHHHHHHHhk.....", ".....hhhhhhhhhhhhhh.....",
	".....Hhhhhhhhhhhhhh.....", ".....Hhhhhhhhhhhhhh.....", ".....HhhSSSSSSSShhh.....",
	".....HhhSeeSSeeShhh.....", ".....HhhSssssssShhh.....", ".....HhhSssSSssShhh.....",
	".....HhhSssssssShhh.....", ".....HhhSsSSSSsShhh.....", ".......hssssssssh.......",
	".......kkkkkkkkkk.......", "..........kSSk..........", "......kkkkkkkkkkkk......",
	"....CcCcCwwwwwwdcddd....", "....CcCcCwwwwwwdcddd....", "....CcCcCwwwwwwdcddd....",
	"....CcCcCwwwwwwdcddd....", "....CcCcCwwwwwwdcddd....", "....CcCcCwwwwwwdcddd....",
	"....CcCddwwwwwwddddd....", "....CcCcCdddddddcddd....", "....skkkkkkkkkkkkkkk....",
	"....kkcccccccccccckk....", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................",
]

const COAT_SIDE := [
	"........................", ".......kkkkkkkk.........", "......kkkkkkkkkk........",
	".....kHHHHHHHHHkk.......", "....khHHHHHHHHHhhk......", ".....hhhhhhhhhhhh.......",
	".....hhhhhhhhhhhh.......", ".....hhhhhhhhhhhh.......", ".....hhhhhhhhhhhh.......",
	".....SSSSSSShhhhh.......", ".....seesssshhhhh.......", "....Sssssssshhhhh.......",
	"....Sssssssshhhhh.......", ".....ssssssshhhh........", ".....sSSSssshhhh........",
	".....kkkkkkkkkhh........", "........SSSk............", "......kkkkkkkkkkkk......",
	"....ddCcCwwwccccdd......", "....ddCcCwwwccccdd......", "....ddCcCwwwccccdd......",
	"....ddCcCwwwccccdd......", "....ddCcCwwwccccdd......", "....ddCcCwwwccccdd......",
	"....ddCcCwwwccccdd......", "....ddCcCcccccccdd......", "....skkkkkkkkkkkkk......",
	"....kkcccccccccccc......", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................", "........................", "........................",
	"........................",
]

func _try_tex2(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var r: Resource = ResourceLoader.load(path)
	if r is Texture2D:
		return r
	return null


func _try_tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	# 1) 已导入的资源（编辑器内一定存在）
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	# 2) 没导入（刚丢进去的 png）时直读文件
	var im := Image.new()
	if im.load(path) != OK:
		return null
	return ImageTexture.create_from_image(im)

func _try_tex_mip(path: String) -> Texture2D:
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var im := Image.new()
	if im.load(path) != OK:
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _show_cg(path: String) -> bool:
	var t := _try_tex_mip(path)
	if t == null:
		return false
	cg.texture = t
	cg.visible = true
	cg.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(cg, "modulate:a", 1.0, 0.35)
	return true

func _cg_twitch() -> void:
	## 凝视第二句之前，让画面轻微呼吸一次——像画里的东西动了一下
	if cg == null or not cg.visible:
		return
	var base := cg.scale
	var tw := create_tween()
	tw.tween_property(cg, "modulate", Color(1.06, 1.06, 1.03, 1.0), 0.08)
	tw.tween_property(cg, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.22)
	cg.scale = base

func _hide_cg() -> void:
	if cg != null:
		cg.visible = false
		cg.texture = null

func _art(rows: Array, leg_shift: int) -> ImageTexture:
	var im := _img(24, 40)
	for y in range(min(40, rows.size())):
		var line: String = rows[y]
		for x in range(min(24, line.length())):
			var ch := line[x]
			var c: Color = PAL.get(ch, Color(0, 0, 0, 0))
			if c.a > 0.0:
				_px(im, x, y, c)
	if leg_shift != 0:
		var legs := im.get_region(Rect2i(0, 27, 24, 13))
		_fill(im, 0, 27, 24, 13, Color(0, 0, 0, 0))
		im.blit_rect(legs, Rect2i(0, 0, 24, 13), Vector2i(leg_shift, 27))
	return _tex(im)

# 正面/背面走路：两条腿一上一下地抬，不是整体左右平移
func _draw_leg(im: Image, x: int, y0: int, h: int) -> void:
	for i in range(maxi(1, h - 4)):
		_px(im, x, y0 + i, PAL["p"])
		_px(im, x + 1, y0 + i, PAL["P"])
		_px(im, x + 2, y0 + i, PAL["p"])
		_px(im, x + 3, y0 + i, PAL["q"])
	for i in range(4):
		var yy := y0 + h - 4 + i
		_px(im, x, yy, PAL["o"])
		_px(im, x + 1, yy, PAL["o"])
		_px(im, x + 2, yy, PAL["o"])
		_px(im, x + 3, yy, PAL["o"])

func _art_front(rows: Array, phase: int) -> ImageTexture:
	var im := _img(24, 40)
	for y in range(mini(28, rows.size())):
		var line: String = rows[y]
		for x in range(mini(24, line.length())):
			var c: Color = PAL.get(line[x], Color(0, 0, 0, 0))
			if c.a > 0.0:
				_px(im, x, y, c)
	var lf := 11
	var rt := 11
	if phase == 1:
		lf = 9
		rt = 13
	elif phase == 2:
		lf = 13
		rt = 9
	_draw_leg(im, 7, 28, lf)
	_draw_leg(im, 13, 28, rt)
	return _tex(im)

func _art_side(rows: Array, phase: int) -> ImageTexture:
	var im := _img(24, 40)
	for y in range(mini(28, rows.size())):
		var line: String = rows[y]
		for x in range(mini(24, line.length())):
			var c: Color = PAL.get(line[x], Color(0, 0, 0, 0))
			if c.a > 0.0:
				_px(im, x, y, c)
	var off := 0
	if phase == 1:
		off = 2
	elif phase == 2:
		off = -2
	_draw_leg(im, 7 - off, 28, 11)
	_draw_leg(im, 11 + off, 28, 11)
	return _tex(im)

var walk_i := 0
var walk_bob := 0
# true = 用四拍迈步帧；false = 只用 idle + 1px 起伏（迈步帧看着别扭时可切）
const WALK_USE_STRIDE := true
var dir_tex := {}   # 若 art/player_{dir}_{frame}.png 存在，优先使用
var t_front_idle: ImageTexture
var t_front_walk: ImageTexture
var t_front_walk2: ImageTexture
var t_side_walk2: ImageTexture
var walk_t := 0.0
var t_side_idle: ImageTexture
var t_side_walk: ImageTexture
var t_shadow: ImageTexture

# ---------------------------------------------------------------- 蜡像（5 种剪影）
## kind: plain / parent / wife / child / teacher / self
## 尺寸：普通 32x48（含底座），孩子 32x40
func _plinth(im: Image, w: int, y: int, h: int) -> void:
	_fill(im, 1, y, w - 2, h, Color("2a2a30"))
	_fill(im, 2, y, w - 4, 2, Color("4a4a54"))
	_fill(im, 1, y + h - 2, w - 2, 2, Color("1a1a20"))

const HEAD_RECT := {
	"parents": Rect2i(4, 5, 11, 12),
	"wife": Rect2i(11, 4, 10, 12),
	"daughter": Rect2i(9, 4, 14, 14),
	"teacher": Rect2i(11, 2, 10, 11),
	"self": Rect2i(10, 4, 12, 12),
}


func _paste_face(im: Image, kind: String, twitch: int) -> void:
	## 有出图就把它贴到头上；没有就继续用程序画的五官
	if not HEAD_RECT.has(kind):
		return
	var path := "res://art/face_%s.png" % kind
	if not ResourceLoader.exists(path):
		return
	var tex := ResourceLoader.load(path) as Texture2D
	if tex == null:
		return
	var src := tex.get_image()
	if src == null:
		return
	src.convert(Image.FORMAT_RGBA8)
	var r: Rect2i = HEAD_RECT[kind]
	im.blend_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), Vector2i(r.position.x, r.position.y + twitch))


func _make_plinth(w: int = 26, h: int = 8) -> ImageTexture:
	## 小展台：深色石座，顶面一道亮边，底面压暗
	var im := _img(w, h)
	_fill(im, 0, 0, w, h, Color("463b30"))
	_fill(im, 1, 1, w - 2, 2, Color("5e5042"))
	_fill(im, 1, 0, w - 2, 1, Color("6f6050"))
	_fill(im, 0, h - 2, w, 2, Color("2c241c"))
	_fill(im, 2, 3, w - 4, 1, Color("3a3128"))
	return _tex(im)


func _make_statue(kind: String, twitch: int = 0) -> Texture2D:
	var art := "res://art/statue_%s.png" % kind
	if ResourceLoader.exists(art):
		return ResourceLoader.load(art) as Texture2D
	match kind:
		"parent":
			return _statue_parent(twitch)
		"wife":
			return _statue_wife(twitch)
		"child":
			return _statue_child(twitch)
		"teacher":
			return _statue_teacher(twitch)
		"self":
			return _statue_self(twitch)
		"plain_s":
			return _statue_plain(1)
		"plain_t":
			return _statue_plain(2)
		_:
			return _statue_plain(0)
	return null

func _wax_body(im: Image, x: int, y: int, w: int, h: int, tint: Color) -> void:
	var dark := tint.darkened(0.22)
	_fill(im, x, y, w, h, tint)
	_fill(im, x, y, w, 1, tint.lightened(0.10))
	_fill(im, x, y + h - 1, w, 1, dark)
	_fill(im, x, y, 1, h, tint.lightened(0.06))
	_fill(im, x + w - 1, y, 1, h, dark)

func _wax_head(im: Image, x: int, y: int, w: int, h: int, tint: Color, hair: Color, face: bool, twitch: int = 0) -> void:
	_fill(im, x, y, w, h, tint)
	_fill(im, x + 1, y - 1, w - 2, 2, hair)
	_fill(im, x, y, w, 1, tint.lightened(0.10))
	_fill(im, x - 1, y + 1, 1, h - 2, tint.darkened(0.2))
	_fill(im, x + w, y + 1, 1, h - 2, tint.darkened(0.2))
	if face:
		var ex := x + int(w * 0.28)
		_fill(im, ex, y + int(h * 0.42), 2, 2, Color("3a3a42"))
		_fill(im, x + w - ex + x - 2 + w - w, y + int(h * 0.42), 2, 2, Color("3a3a42"))
		_fill(im, x + int(w * 0.35), y + int(h * 0.72) + twitch, int(w * 0.34), 1, Color("8a8074"))

func _statue_plain(mode: int = 0) -> ImageTexture:
	var h := 48
	var plinth_y := 40
	var head_y := 3
	var body_y := 14
	var body_h := 26
	if mode == 1:
		h = 42; plinth_y = 34; head_y = 5; body_y = 16; body_h = 18
	elif mode == 2:
		h = 54; plinth_y = 46; head_y = 2; body_y = 13; body_h = 33
	var im := _img(32, h)
	_plinth(im, 32, plinth_y, h - plinth_y)
	var tint := Color("d9cfba").darkened(0.04 * mode)
	_wax_body(im, 8, body_y, 16, body_h, tint)
	_fill(im, 7, body_y + 1, 18, 4, tint)
	_wax_head(im, 10, head_y, 12, 12, tint, Color("8d8476"), false)
	for i in range(3):
		_fill(im, 11 + i * 4, body_y + 6, 1, body_h - 8, tint.darkened(0.22))
	return _tex(im)

func _statue_parent(twitch: int = 0) -> ImageTexture:
	# 连体父母：两颗头、一副肩、一件大衣
	var im := _img(32, 50)
	_plinth(im, 32, 42, 8)
	var tint := Color("d5cab4")
	_wax_body(im, 5, 16, 22, 26, tint)
	_fill(im, 4, 17, 24, 4, tint)
	# 两颗头，一高一低
	_wax_head(im, 4, 5, 11, 12, tint, Color("7b7266"), true, twitch)
	_wax_head(im, 17, 8, 10, 11, tint.darkened(0.06), Color("8d8476"), true, twitch)
	# 中间的缝合缝
	_fill(im, 15, 16, 1, 26, tint.darkened(0.35))
	# 两只手在身前交叠
	_fill(im, 12, 30, 8, 4, tint.lightened(0.05))
	_fill(im, 12, 30, 8, 1, tint.darkened(0.2))
	_paste_face(im, "parents", twitch)
	var t2 := ResourceLoader.load("res://art/face_parents.png") if ResourceLoader.exists("res://art/face_parents.png") else null
	if t2 is Texture2D:
		var s2: Image = (t2 as Texture2D).get_image()
		s2.convert(Image.FORMAT_RGBA8)
		im.blend_rect(s2, Rect2i(0, 0, s2.get_width(), s2.get_height()), Vector2i(17, 8 + twitch))
	return _tex(im)

func _statue_wife(twitch: int = 0) -> ImageTexture:
	# 妻子：A 字长裙、发髻、双手在身前
	var im := _img(32, 50)
	_plinth(im, 32, 42, 8)
	var tint := Color("ded3c0")
	# 裙摆（上窄下宽）
	for i in range(24):
		var w := 10 + int(i * 0.55)
		var x := 16 - w / 2
		_fill(im, x, 18 + i, w, 1, tint.darkened(0.05 + 0.01 * i))
	_fill(im, 9, 18, 14, 3, tint.lightened(0.06))
	# 头 + 发髻
	_wax_head(im, 11, 4, 10, 12, tint, Color("6f6355"), true, twitch)
	_fill(im, 9, 2, 5, 4, Color("6f6355"))
	# 交叠的手
	_fill(im, 13, 26, 6, 3, tint.lightened(0.10))
	_paste_face(im, "wife", twitch)
	return _tex(im)

func _statue_child(twitch: int = 0) -> ImageTexture:
	# 女儿：矮半头、大脑袋、短裙、手里一只布偶
	var im := _img(32, 40)
	_plinth(im, 32, 33, 7)
	var tint := Color("e6dbc4")
	_wax_body(im, 10, 17, 12, 16, tint)
	for i in range(8):
		var w := 12 + i
		_fill(im, 16 - w / 2, 25 + i, w, 1, tint.darkened(0.06))
	_wax_head(im, 9, 4, 14, 14, tint, Color("7d7263"), true, twitch)
	# 布偶（垂在右手）
	_fill(im, 22, 26, 5, 6, Color("b8a68e"))
	_fill(im, 23, 25, 3, 2, Color("b8a68e"))
	_paste_face(im, "daughter", twitch)
	return _tex(im)

func _statue_teacher(twitch: int = 0) -> ImageTexture:
	# 老师：最高、最窄、手杖、圆眼镜
	var im := _img(32, 52)
	_plinth(im, 32, 44, 8)
	var tint := Color("cfc4ae")
	_wax_body(im, 10, 12, 12, 32, tint)
	_fill(im, 9, 13, 14, 4, tint)
	_wax_head(im, 11, 2, 10, 11, tint, Color("6a6055"), true, twitch)
	# 圆眼镜
	_fill(im, 12, 6, 3, 3, Color("8a8074"))
	_fill(im, 17, 6, 3, 3, Color("8a8074"))
	_fill(im, 13, 7, 1, 1, Color("2a2a30"))
	_fill(im, 18, 7, 1, 1, Color("2a2a30"))
	# 手杖
	_fill(im, 24, 22, 2, 26, Color("8d7f68"))
	_fill(im, 23, 20, 4, 2, Color("8d7f68"))
	# 长外套下摆
	_fill(im, 10, 40, 12, 4, tint.darkened(0.18))
	_paste_face(im, "teacher", twitch)
	return _tex(im)

func _statue_self(twitch: int = 0) -> ImageTexture:
	# 他自己：直接复用玩家剪影，只把颜色换成蜡
	var im := _img(32, 44)
	_plinth(im, 32, 36, 8)
	var waxmap := {
		"k": Color("efe6d2"), "h": Color("c8bda6"), "H": Color("d8cdb6"),
		"s": Color("f2ead8"), "S": Color("e2d8c4"), "e": Color("8a8074"),
		"c": Color("e6dcc6"), "C": Color("f2e8d2"), "w": Color("f6efdd"),
		"t": Color("dbd0b8"), "T": Color("e8ddc6"), "b": Color("c6bba4"),
	}
	for y in range(min(32, FRONT.size())):
		var line: String = FRONT[y]
		for x in range(min(16, line.length())):
			var ch := line[x]
			if ch == ".":
				continue
			if waxmap.has(ch):
				# 微动帧：整颗头往下沉 1px（像刚吸了一口气）
				_px(im, 8 + x, 4 + y + (1 if (twitch == 1 and y < 12) else 0), waxmap[ch])
	_paste_face(im, "self", twitch)
	return _tex(im)


# ---------------------------------------------------------------- 道具
func _prop_bench(w: int = 48) -> ImageTexture:
	var im := _img(w, 22)
	_fill(im, 2, 0, w - 4, 6, Color("3a2b22"))
	_fill(im, 3, 1, w - 6, 2, Color("5a4232"))
	_fill(im, 1, 8, w - 2, 6, Color("4a372b"))
	_fill(im, 2, 8, w - 4, 2, Color("644a38"))
	_fill(im, 4, 14, 3, 8, Color("2b1f18"))
	_fill(im, w - 7, 14, 3, 8, Color("2b1f18"))
	_fill(im, 1, 7, w - 2, 1, C_OUTLINE)
	_fill(im, 1, 14, w - 2, 1, C_OUTLINE)
	return _tex(im)

func _prop_lamp() -> ImageTexture:
	var im := _img(14, 58)
	_fill(im, 6, 8, 2, 46, Color("3a4050"))
	_fill(im, 6, 8, 1, 46, Color("4d5466"))
	_fill(im, 4, 52, 6, 4, Color("1a1d24"))
	_fill(im, 1, 0, 12, 13, C_OUTLINE)
	_fill(im, 2, 1, 10, 11, Color("2a2f3a"))
	_fill(im, 3, 3, 8, 8, Color("d8a75c"))
	_fill(im, 4, 4, 6, 6, Color("ffd98a"))
	_fill(im, 5, 5, 4, 4, Color("fff0c4"))
	return _tex(im)

func _prop_desk() -> ImageTexture:
	var im := _img(96, 40)
	# 台面
	_fill(im, 0, 0, 96, 10, Color("6b4632"))
	_fill(im, 0, 0, 96, 2, Color("8a5f45"))
	_fill(im, 0, 9, 96, 1, Color("33231a"))
	# 正面
	_fill(im, 2, 10, 92, 28, Color("4a3226"))
	_fill(im, 2, 10, 92, 1, Color("5f4232"))
	for i in range(4):
		_fill(im, 8 + i * 22, 14, 16, 16, Color("3d2a20"))
		_fill(im, 8 + i * 22, 14, 16, 1, Color("553a2c"))
	# 台面上的登记簿
	_fill(im, 30, 3, 14, 6, Color("d8d0c0"))
	_fill(im, 31, 4, 12, 4, Color("efe8da"))
	return _tex(im)

func _prop_plaque(text_strokes: int) -> ImageTexture:
	var im := _img(64, 14)
	_fill(im, 0, 0, 64, 14, C_OUTLINE)
	_fill(im, 1, 1, 62, 12, Color("2b2620"))
	_fill(im, 2, 2, 60, 10, Color("3a332a"))
	var step: int = int(52.0 / float(max(1, text_strokes)))
	for i in range(text_strokes):
		var px0: int = 10 + i * step
		_fill(im, px0, 5, 10, 1, Color("a2947a"))
		_fill(im, px0 + 4, 3, 1, 7, Color("8a7d66"))
		_fill(im, px0 + 1, 8, 8, 1, Color("8a7d66"))
	return _tex(im)

func _prop_painting(who: int) -> ImageTexture:
	var im := _img(24, 32)
	_fill(im, 0, 0, 24, 32, Color("2a231c"))
	_fill(im, 1, 1, 22, 30, Color("3d332a"))
	_fill(im, 3, 3, 18, 26, Color("cdb998"))
	# 人物剪影
	_fill(im, 9, 7, 6, 6, Color("8a7460"))
	_fill(im, 7, 13, 10, 14, Color("6b5a4a"))
	_fill(im, 10, 6, 4, 2, Color("4a3c30"))
	return _tex(im)

func _glow(size: int, col: Color, alpha: float) -> ImageTexture:
	var im := _img(size, size)
	var c := (size - 1) / 2.0
	for y in range(size):
		for x in range(size):
			var dx := (x - c) / c
			var dy := (y - c) / c
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - d, 0.0, 1.0)
			_px(im, x, y, Color(col.r, col.g, col.b, a * a * alpha))
	return _tex(im)

# ---------------------------------------------------------------- 房间
func _clear_room() -> void:
	if room_layer != null:
		room_layer.queue_free()
	if deco != null:
		deco.queue_free()
	deco = Node2D.new()
	add_child(deco)
	room_layer = Node2D.new()
	room_layer.y_sort_enabled = true
	add_child(room_layer)
	ysort = room_layer
	blocked.clear()
	interact.clear()
	node_marks.clear()
	if cam != null:
		cam.enabled = false   # 上一房间的触发点必须一起清掉，否则旧坐标会抢 F
	shaft_rect = null
	shaft_fig = null
	shaft_glow_spr = null

# ============================================================
# 无尽楼梯：会滚的井
# 思路：台阶带做成可平铺的竖向长图，每帧从里面"卷"出 120x152，
#       往下滚 → 视觉上台阶永远在往深处走；井底再压雾和暖光。
# ============================================================
const SHAFT_POS := Vector2(12, 128)
const SHAFT_W := 150
const SHAFT_H := 206
const SHAFT_STRIP_H := 304
const SHAFT_STEP := 16
const SHAFT_SPEED := 18.0

var shaft_strip: Image = null
var shaft_img: Image = null
var shaft_tex: ImageTexture = null
var shaft_rect: TextureRect = null
var shaft_fig: Sprite2D = null
var shaft_glow_spr: Sprite2D = null
var shaft_off := 0.0
var shaft_fig_t := 0.0
## ---- 横版楼梯段 ----
const SIDE_STEP := 16
const SIDE_RISE := 12
const SIDE_TOP := 210.0
const SIDE_LEN := 1800.0
const SIDE_SPEED := 74.0
var cam: Camera2D = null
var side_x := 0.0
var side_end := false
var stair_door_gone := false  # 从无尽楼梯回来后，来时的下行口就不在了
var _t_shaft := 0.0

func _build_shaft_patch() -> void:
	# 下行口消失后：原处只剩一块"补过"的石面——半透明的浅色补丁 + 几道裂缝，
	# 底下的地砖照旧透出来，所以看起来是地上的一块补丁，而不是竖着立起来的石头。
	var im := _img(SHAFT_W, SHAFT_H)
	_fill(im, 0, 0, SHAFT_W, SHAFT_H, Color(0.62, 0.57, 0.76, 0.05))
	# 补丁边（新抹的灰浆缝）
	for x in range(SHAFT_W):
		im.set_pixel(x, 0, Color(0.72, 0.68, 0.88, 0.16))
		im.set_pixel(x, SHAFT_H - 1, Color(0.28, 0.24, 0.40, 0.22))
	for y in range(SHAFT_H):
		im.set_pixel(0, y, Color(0.70, 0.66, 0.86, 0.14))
		im.set_pixel(SHAFT_W - 1, y, Color(0.28, 0.24, 0.40, 0.20))
	# 裂缝
	var cracks := [[26, 30, 1, 22], [58, 66, 2, 18], [92, 40, 1, 26], [118, 96, 2, 16], [44, 150, 1, 20]]
	for c in cracks:
		_fill(im, int(c[0]), int(c[1]), int(c[2]), int(c[3]), Color(0.20, 0.17, 0.30, 0.55))
	# 几块补丁砖（比周围亮一点点）
	_fill(im, 18, 20, 34, 22, Color(0.70, 0.66, 0.88, 0.07))
	_fill(im, 74, 74, 40, 24, Color(0.70, 0.66, 0.88, 0.06))
	_fill(im, 30, 132, 48, 26, Color(0.70, 0.66, 0.88, 0.06))
	_sprite(im, SHAFT_POS, -70)


func _build_shaft() -> void:
	# 1) 台阶带：每 16px 一级，四周留 4px 井壁
	shaft_strip = _img(SHAFT_W, SHAFT_STRIP_H)
	_fill(shaft_strip, 0, 0, SHAFT_W, SHAFT_STRIP_H, Color("06070b"))
	# 一级级往下的宽台阶：整宽踏面 + 踢面，循环滚动就成了无尽往下
	var step_h := 26
	var tread := 9
	var si := 0
	var y := 0
	while y < SHAFT_STRIP_H:
		var inset: int = (si % 3) * 4
		var sw2: int = SHAFT_W - 8 - inset
		# 踢面（正面）
		_fill(shaft_strip, 4 + inset, y, sw2, tread, Color("4b4470"))
		_fill(shaft_strip, 4 + inset, y, sw2, 1, Color("6f6499"))
		# 踏面（俯视）：越往下越暗
		var tcol: Color = Color("635a94").lerp(Color("3a3560"), float(si % 7) / 7.0)
		_fill(shaft_strip, 4 + inset, y + tread, sw2, step_h - tread, tcol)
		_fill(shaft_strip, 4 + inset, y + tread, sw2, 1, Color("8779b8"))
		_fill(shaft_strip, 4 + inset, y + step_h - 1, sw2, 1, Color("211d36"))
		# 踏面正中一道横木纹
		_fill(shaft_strip, 4 + inset, y + tread + 4, sw2, 1, tcol.darkened(0.18))
		_fill(shaft_strip, 4 + inset, y, 2, step_h, Color("241f39"))
		_fill(shaft_strip, 2 + inset + sw2, y, 2, step_h, Color("191529"))
		si += 1
		y += step_h
	# 井壁
	_fill(shaft_strip, 0, 0, 4, SHAFT_STRIP_H, Color("232a36"))
	_fill(shaft_strip, SHAFT_W - 4, 0, 4, SHAFT_STRIP_H, Color("0b0e13"))
	# 2) 视口
	shaft_img = _img(SHAFT_W, SHAFT_H)
	_fill(shaft_img, 0, 0, SHAFT_W, SHAFT_H, Color("06070b"))
	shaft_tex = ImageTexture.create_from_image(shaft_img)
	shaft_rect = TextureRect.new()
	shaft_rect.texture = shaft_tex
	shaft_rect.position = SHAFT_POS
	shaft_rect.size = Vector2(SHAFT_W, SHAFT_H)
	shaft_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shaft_rect.z_index = -70
	deco.add_child(shaft_rect)
	# 3) 井口：一圈石沿（凹进地板的楼梯井）
	var rim := _img(SHAFT_W + 16, SHAFT_H + 16)
	# 上沿：地面在这里断掉的一圈薄边
	_fill(rim, 0, 0, SHAFT_W + 16, 3, Color("4e4663"))
	_fill(rim, 0, 0, SHAFT_W + 16, 1, Color("7b7099"))
	_fill(rim, 0, 2, SHAFT_W + 16, 1, Color("231d33"))
	# 左右沿
	_fill(rim, 0, 3, 3, SHAFT_H + 10, Color("453e5c"))
	_fill(rim, SHAFT_W + 13, 3, 3, SHAFT_H + 10, Color("3a3355"))
	_fill(rim, 0, 3, 1, SHAFT_H + 10, Color("655b80"))
	_fill(rim, SHAFT_W + 13, 3, 1, SHAFT_H + 10, Color("2f2945"))
	# 洞口内的一圈暗
	_fill(rim, 6, 6, SHAFT_W + 4, SHAFT_H + 4, Color(0.02, 0.02, 0.03, 0.0))
	_sprite(rim, SHAFT_POS + Vector2(-8, -8), -60)
	# 井口在地板上压出的一圈阴影（让它看起来是"凹进去"的）
	var sh_top := _img(SHAFT_W + 40, 10)
	for i in range(10):
		_fill(sh_top, 0, i, SHAFT_W + 40, 1, Color(0, 0, 0, 0.42 * (1.0 - float(i) / 10.0)))
	_sprite(sh_top, SHAFT_POS + Vector2(-20, -18), -59)
	var sh_l := _img(10, SHAFT_H + 40)
	for i in range(10):
		_fill(sh_l, i, 0, 1, SHAFT_H + 40, Color(0, 0, 0, 0.38 * (1.0 - float(i) / 10.0)))
	_sprite(sh_l, SHAFT_POS + Vector2(-10, -10), -59)
	var sh_r := _img(10, SHAFT_H + 40)
	for i in range(10):
		_fill(sh_r, 9 - i, 0, 1, SHAFT_H + 40, Color(0, 0, 0, 0.38 * (1.0 - float(i) / 10.0)))
	_sprite(sh_r, SHAFT_POS + Vector2(SHAFT_W, -10), -59)
	# 4) 井底雾
	var fog := _img(SHAFT_W, 48)
	for i in range(48):
		var al := float(i) / 48.0
		_fill(fog, 0, i, SHAFT_W, 1, Color(0.02, 0.025, 0.035, al * 0.92))
	_sprite(fog, SHAFT_POS + Vector2(0, SHAFT_H - 48), -55)
	# 4.5) 井内向下变暗的渐变（不动，负责"看不见底"）
	var deep := _img(SHAFT_W, SHAFT_H)
	for i in range(SHAFT_H):
		var k := float(i) / float(SHAFT_H)
		_fill(deep, 0, i, SHAFT_W, 1, Color(0.0, 0.0, 0.0, pow(k, 1.55) * 0.78))
	_sprite(deep, SHAFT_POS, -65)
	# 5) 井底暖光（呼吸）
	shaft_glow_spr = _sprite_px(_glow(64, Color(1.0, 0.70, 0.38), 0.24),
		SHAFT_POS + Vector2(SHAFT_W * 0.5 - 32, SHAFT_H - 24), -54)
	# 6) 定时飘过的背影
	shaft_fig = _sprite(_art(COAT_FRONT, 0), SHAFT_POS + Vector2(SHAFT_W * 0.5 - 12, SHAFT_H), -52)
	shaft_fig.visible = false
	shaft_fig.modulate = Color(0.55, 0.58, 0.66, 0.0)
	# 6.5) 楼梯井右侧：断裂的石栏板（低对比，断成两段，塌了一根柱石）
	var rail := _img(10, SHAFT_H + 12)
	var rail_gaps := [[46, 30], [150, 24]]
	for yy in range(0, SHAFT_H + 10):
		var broken2 := false
		for gg in rail_gaps:
			if yy >= gg[0] and yy < gg[0] + gg[1]:
				broken2 = true
		if broken2:
			continue
		_fill(rail, 2, yy, 4, 1, Color("4c4463"))
		_fill(rail, 2, yy, 1, 1, Color("5d5578"))
	for i in range(0, SHAFT_H + 8, 18):
		var gone2 := false
		for gg in rail_gaps:
			if i >= gg[0] - 2 and i < gg[0] + gg[1]:
				gone2 = true
		if gone2:
			continue
		_fill(rail, 3, i, 2, 14, Color("332d47"))
	_fill(rail, 1, 150, 8, 4, Color("565073"))
	_fill(rail, 1, 150, 8, 1, Color("6a6489"))
	_sprite(rail, SHAFT_POS + Vector2(SHAFT_W - 4, 4), -56)
	# 掉在栏杆脚下的半截石柱
	var fallen := _img(10, 26)
	_fill(fallen, 0, 0, 10, 24, Color("5a5177"))
	_fill(fallen, 0, 0, 10, 1, Color("7d7298"))
	_fill(fallen, 2, 2, 6, 20, Color("463f60"))
	_sprite(fallen, SHAFT_POS + Vector2(SHAFT_W - 16, SHAFT_H - 12), -57)
	# 井口右内壁的暗
	var inner := _img(18, SHAFT_H)
	for i in range(18):
		_fill(inner, i, 0, 1, SHAFT_H, Color(0, 0, 0, 0.30 * (1.0 - float(i) / 18.0)))
	_sprite(inner, SHAFT_POS + Vector2(SHAFT_W - 18, 0), -53)
	# 7) 井口不能走进去
	blocked.append(Rect2(SHAFT_POS, Vector2(SHAFT_W, SHAFT_H - 8)))
	shaft_off = 0.0
	shaft_fig_t = 0.0

func _update_shaft(delta: float) -> void:
	if shaft_rect == null or shaft_img == null or shaft_tex == null:
		return
	_t_shaft += delta
	shaft_off = fmod(shaft_off + SHAFT_SPEED * delta, float(SHAFT_STRIP_H))
	var off := int(shaft_off) % SHAFT_STRIP_H
	var first := SHAFT_STRIP_H - off
	if first >= SHAFT_H:
		shaft_img.blit_rect(shaft_strip, Rect2i(0, off, SHAFT_W, SHAFT_H), Vector2i(0, 0))
	else:
		shaft_img.blit_rect(shaft_strip, Rect2i(0, off, SHAFT_W, first), Vector2i(0, 0))
		shaft_img.blit_rect(shaft_strip, Rect2i(0, 0, SHAFT_W, SHAFT_H - first), Vector2i(0, first))
	shaft_tex.update(shaft_img)
	# 井底暖光呼吸
	if shaft_glow_spr != null:
		shaft_glow_spr.modulate.a = 0.16 + 0.10 * sin(_t_shaft * 1.7)
	# 每个 26 秒，一个背影从井底慢慢往上飘
	shaft_fig_t += delta
	if shaft_fig != null:
		var ph := fmod(shaft_fig_t, 26.0)
		if ph < 7.0:
			var k := ph / 7.0
			shaft_fig.visible = true
			shaft_fig.position = SHAFT_POS + Vector2(SHAFT_W * 0.5 - 12, SHAFT_H - 6.0 - k * (SHAFT_H + 18.0))
			shaft_fig.modulate = Color(0.55, 0.58, 0.66, 0.5 * sin(k * PI))
		else:
			shaft_fig.visible = false

# ============================================================
# 横版楼梯段：从"探索楼梯"切进来，人在台阶上走，镜头跟着人
# 关键：动的是人不是背景 —— 这样才像在走楼梯，而不是坐电梯
# ============================================================
func _side_y(x: float) -> float:
	var i: float = floor(x / float(SIDE_STEP))
	return SIDE_TOP + i * float(SIDE_RISE)

func _build_side() -> void:
	# 无尽楼梯内部：紫灰废墟、残柱、瀑布、断栏（对齐参考图）
	side_x = 0.0
	side_end = false
	room_title = "无尽楼梯"
	# 1) 雾色天光：一张竖直渐变拉伸铺满整条走廊
	var sky := _img(4, 720)
	for y in range(720):
		var k := float(y) / 720.0
		_fill(sky, 0, y, 4, 1, Color("4a4159").lerp(Color("07060b"), pow(k, 0.55)))
	var sk := _sprite(sky, Vector2(-700, -620), -320)
	sk.scale = Vector2((SIDE_LEN + 1600) / 4.0, 4.8)
	# 1.5) 两层连拱廊：沿台阶一路排开的石廊
	var colon := _make_side_colonnade()
	for k in range(0, int((SIDE_LEN + 900.0) / 168.0) + 1):
		var cx := float(k) * 168.0 - 160.0
		_sprite(colon, Vector2(cx, _side_y(cx) - 186.0), -288)
	# 2) 远层残柱：雾里只剩剪影
	for k in range(0, 11):
		var px0 := float(k) * 420.0 + 240.0
		var ph := 300.0 + float((k * 61) % 190)
		_sprite(_make_side_pillar(18, int(ph), k % 3 == 0, 0.62),
			Vector2(px0, _side_y(px0) - ph + 26.0), -292)
	# 3) 中层断柱
	for k in range(0, 10):
		var px1 := float(k) * 360.0 + 70.0
		var ph1 := 220.0 + float((k * 47) % 150)
		_sprite(_make_side_pillar(28, int(ph1), k % 2 == 0, 0.80),
			Vector2(px1, _side_y(px1) - ph1 + 18.0), -262)
	# 4) 瀑布：从雾里落下，砸进下方的黑
	for fx in [520.0, 1260.0]:
		var fy := _side_y(fx)
		_sprite(_make_side_fall(44, int(fy + 180.0)), Vector2(fx, -310), -240)
		_sprite_px(_glow(150, Color(0.76, 0.80, 1.0), 0.14), Vector2(fx - 56, fy - 26), -238)
		_sprite_px(_glow(90, Color(0.92, 0.94, 1.0), 0.22), Vector2(fx - 26, fy - 4), -36)
	# 5) 雾带
	for mx in [180.0, 860.0, 1520.0]:
		var m := _sprite_px(_glow(160, Color(0.52, 0.49, 0.70), 0.10), Vector2(mx, _side_y(mx) - 70.0), -72)
		m.scale = Vector2(3.4, 0.55)
	# 5.5) 台阶下面的斜体：一条大石板顺着坡度铺开，把"每级一根柱子"的竖条纹压掉
	var body := Polygon2D.new()
	body.color = Color("171327")
	var by0 := _side_y(-128.0)
	var bx1 := SIDE_LEN + 420.0
	var by1 := _side_y(bx1)
	body.polygon = PackedVector2Array([
		Vector2(-128.0, by0 + 4.0), Vector2(bx1, by1 + 4.0),
		Vector2(bx1, by1 + 300.0), Vector2(-128.0, by0 + 300.0)])
	body.z_index = -41
	deco.add_child(body)
	# 梯身下半再压一层暗，越往下越黑
	var body_dark := Polygon2D.new()
	body_dark.color = Color(0.0, 0.0, 0.0, 0.34)
	body_dark.polygon = PackedVector2Array([
		Vector2(-128.0, by0 + 96.0), Vector2(bx1, by1 + 96.0),
		Vector2(bx1, by1 + 300.0), Vector2(-128.0, by0 + 300.0)])
	body_dark.z_index = -40
	deco.add_child(body_dark)
	# 顺着坡度的两道石缝
	for seam_y in [54.0, 132.0]:
		var seam := Polygon2D.new()
		seam.color = Color("242038")
		seam.polygon = PackedVector2Array([
			Vector2(-128.0, by0 + seam_y), Vector2(bx1, by1 + seam_y),
			Vector2(bx1, by1 + seam_y + 2.0), Vector2(-128.0, by0 + seam_y + 2.0)])
		seam.z_index = -41
		deco.add_child(seam)
	# 5.8) 沿着梯段上沿的一条冷光带：越往台阶越亮，往上化开
	var glowband := Polygon2D.new()
	glowband.polygon = PackedVector2Array([
		Vector2(-128.0, by0 - 52.0), Vector2(bx1, by1 - 52.0),
		Vector2(bx1, by1 + 2.0), Vector2(-128.0, by0 + 2.0)])
	glowband.vertex_colors = PackedColorArray([
		Color(0.60, 0.66, 0.95, 0.0), Color(0.60, 0.66, 0.95, 0.0),
		Color(0.60, 0.66, 0.95, 0.20), Color(0.60, 0.66, 0.95, 0.20)])
	glowband.z_index = -39
	deco.add_child(glowband)
	# 6) 石阶：只画 20px 高的剖面块，贴在斜体上沿
	var tread := _make_side_tread()
	var n := int(SIDE_LEN / float(SIDE_STEP)) + 10
	for i in range(n):
		var x := float(i * SIDE_STEP) - 128.0
		_sprite(tread, Vector2(x, _side_y(x)), -40)
	# 7) 护栏：后层（人后面）+ 前层（更近、更暗、压在人身上）
	var rail := _make_side_rail()
	for i in range(n + 4):
		var x2 := float(i * SIDE_STEP) - 128.0
		if i % 13 == 5 or i % 19 == 11:
			continue
		_sprite(rail, Vector2(x2, _side_y(x2) - 62.0), -38)
	# 前沿护栏：错开 8px、更暗，夹在人前面
	for i in range(n + 4):
		var x3 := float(i * SIDE_STEP) - 128.0 + 8.0
		if i % 17 == 7 or i % 23 == 15:
			continue
		var fr := _sprite(_make_side_rail_front(), Vector2(x3, _side_y(x3) - 15.0), 6)
		fr.modulate = Color(0.72, 0.69, 0.88, 0.94)
		if i % 2 == 0:
			var fp := _sprite(_make_side_rail_front_post(), Vector2(x3 + 4.0, _side_y(x3) - 15.0), 6)
			fp.modulate = Color(0.72, 0.69, 0.88, 0.94)
	# 7.5) 中段塌掉的平台 + 一尊断头像
	var terra_x := 760.0
	_sprite(_make_side_terrace(), Vector2(terra_x, _side_y(terra_x) - 74.0), -46)
	# 断头像躺在台面上
	_sprite_px(_glow(120, Color(0.05, 0.04, 0.08), 0.35), Vector2(terra_x + 130.0, _side_y(terra_x) - 78.0), -45.5)
	_sprite(_make_side_bust(), Vector2(terra_x + 150.0, _side_y(terra_x) - 74.0 - 34.0), -45)
	_sprite_px(_glow(150, Color(0.72, 0.68, 0.90), 0.07), Vector2(terra_x + 130, _side_y(terra_x) - 60.0), -47)
	# 7.6) 台阶上的冷光斑：让台阶有明暗节奏，不是一片均色
	for lx2 in [210.0, 640.0, 1010.0, 1380.0]:
		var ly2 := _side_y(lx2)
		var pool := _sprite_px(_glow(240, Color(0.82, 0.86, 1.0), 0.16), Vector2(lx2 - 80.0, ly2 - 22.0), -37)
		pool.scale = Vector2(1.6, 0.62)
	# 8) 三盏冷灯（照出一路上的落脚点）
	for lx in [430.0, 980.0, 1480.0]:
		var ly := _side_y(lx)
		_sprite(_make_side_lamp(), Vector2(lx - 4, ly - 42.0), -36)
		_sprite_px(_glow(96, Color(1.0, 0.74, 0.44), 0.20), Vector2(lx - 52, ly - 58.0), -35)
	# 9) 起点：井口上来的一束光
	_sprite_px(_glow(150, Color(1.0, 0.85, 0.62), 0.20), Vector2(-80, SIDE_TOP - 96), -50)
	# 10) 终点：石拱门
	_sprite(_make_side_door(), Vector2(SIDE_LEN - 26, _side_y(SIDE_LEN - 26) - 56.0), -30)
	_sprite_px(_glow(110, Color(1.0, 0.80, 0.50), 0.18), Vector2(SIDE_LEN - 60, _side_y(SIDE_LEN - 26) - 46.0), -29)
	p_pos = Vector2(40, _side_y(40))
	cam.position = p_pos + Vector2(140, -80)
	cam.enabled = true
	cam.position_smoothing_enabled = false
	cam.make_current()


func _make_side_pillar(w: int, h: int, broken: bool, fog_a: float) -> Texture2D:
	var im := _img(w + 8, h + 12)
	var fog := Color("4a4159")
	var st: Color = Color("2e2740").lerp(fog, 1.0 - fog_a)
	var st_l: Color = Color("453c60").lerp(fog, 1.0 - fog_a)
	var st_d: Color = Color("191427").lerp(fog, 1.0 - fog_a)
	for x in range(w):
		var top := 0
		if broken:
			top = 4 + int(round(6.0 * absf(sin(float(x) * 1.3 + 0.7))))
		var col := st
		if x < 2:
			col = st_l
		elif x >= w - 2:
			col = st_d
		_fill(im, 4 + x, top, 1, h - top, col)
	if not broken:
		_fill(im, 2, 0, w + 4, 5, st_l)
		_fill(im, 2, 4, w + 4, 1, st_d)
	for yy in range(16, h - 4, 20):
		_fill(im, 4, yy, w, 1, st_d)
	_fill(im, 0, h - 8, w + 8, 8, st_d)
	_fill(im, 0, h - 8, w + 8, 2, st_l)
	return _tex(im)


func _make_side_fall(w: int, h: int) -> Texture2D:
	var im := _img(w, h)
	for x in range(w):
		var kx := 1.0 - absf(float(x) - w * 0.5) / (w * 0.5)
		for yy in range(h):
			var ky := 1.0 - float(yy) / float(h)
			var a := (0.05 + 0.24 * kx) * (0.30 + 0.70 * ky)
			_fill(im, x, yy, 1, 1, Color(0.62, 0.66, 0.88, a))
	for x in range(1, w, 3):
		for yy in range(0, int(h * 0.92)):
			_fill(im, x, yy, 1, 1, Color(0.84, 0.88, 1.0, 0.09))
	return _tex(im)


func _make_side_colonnade() -> Texture2D:
	var im := _img(112, 240)
	var fog := Color(0.36, 0.32, 0.46, 1.0)
	var stone: Color = Color("2b2540").lerp(fog, 0.56)
	var lit: Color = Color("3a3253").lerp(fog, 0.56)
	var dark: Color = Color("1b1629").lerp(fog, 0.56)
	# 两根柱子
	for cx3 in [8, 88]:
		_fill(im, cx3, 60, 16, 180, stone)
		_fill(im, cx3, 60, 3, 180, lit)
		_fill(im, cx3 + 13, 60, 3, 180, dark)
		_fill(im, cx3 - 4, 54, 24, 7, lit)
		_fill(im, cx3 - 4, 59, 24, 2, dark)
		for yy in range(80, 236, 24):
			_fill(im, cx3, yy, 16, 1, dark)
	# 拱上方的实墙（半圆拱，圆心 56,60 半径 32）
	for x in range(112):
		var top := 0
		if x > 24 and x < 88:
			var dx := float(x - 56)
			var rr := 32.0
			if absf(dx) < rr:
				top = int(round(60.0 - sqrt(rr * rr - dx * dx)))
		_fill(im, x, 0, 1, top, stone)
		if top > 3:
			_fill(im, x, top - 2, 1, 2, lit)
	# 拱圈亮边 + 内侧阴影
	for a in range(0, 181, 2):
		var ang := deg_to_rad(float(a))
		var ax := 56 + int(round(33.0 * cos(ang)))
		var ay := 60 - int(round(33.0 * sin(ang)))
		_fill(im, ax, ay, 1, 1, lit)
		var bx := 56 + int(round(36.0 * cos(ang)))
		var by := 60 - int(round(36.0 * sin(ang)))
		_fill(im, bx, by, 1, 1, dark)
	# 实墙上的石层横缝（只画在有石头的地方）
	for yy in range(4, 60, 9):
		for x in range(112):
			var top2 := 0
			if x > 24 and x < 88:
				var dx2 := float(x - 56)
				var rr2 := 32.0
				if absf(dx2) < rr2:
					top2 = int(round(60.0 - sqrt(rr2 * rr2 - dx2 * dx2)))
			if top2 > yy + 1:
				_fill(im, x, yy, 1, 1, dark)
	# 拱内两侧柱子的内壁阴影
	_fill(im, 26, 62, 3, 176, dark)
	_fill(im, 83, 62, 3, 176, dark)
	return _tex(im)


func _make_side_tread() -> Texture2D:
	var im := _img(SIDE_STEP, 20)
	# 侧面剖面：踏面只露一道受光的棱，下面是 11px 的踢面
	for x in range(SIDE_STEP):
		var kk := float(x) / float(SIDE_STEP - 1)
		_fill(im, x, 0, 1, 1, Color("d3c9f0").lerp(Color("8d82ad"), kk))
		_fill(im, x, 1, 1, 1, Color("9a8fba").lerp(Color("5c5378"), kk))
	for y in range(2, 13):
		var k := float(y - 2) / 11.0
		_fill(im, 0, y, SIDE_STEP, 1, Color("4a4368").lerp(Color("332d4c"), k))
	# 踢面底口压暗，接上下面的大石板
	_fill(im, 0, 13, SIDE_STEP, 7, Color("141026"))
	return _tex(im)


func _make_side_rail() -> Texture2D:
	# 一格栏杆（16x62）：扶手下斜 12px，正好接上下一级；
	# 望柱从扶手一直落到踏面（贴图底边 = 踏面），所以人是从栏杆后面走的。
	var im := _img(SIDE_STEP, 62)
	var wood := Color("5c527d")
	var wood_l := Color("8d84ad")
	var wood_d := Color("3a3452")
	# 望柱
	_fill(im, 4, 38, 5, 24, wood)
	_fill(im, 4, 38, 1, 24, wood_l)
	_fill(im, 8, 38, 1, 24, wood_d)
	# 柱础
	_fill(im, 3, 58, 7, 4, wood_d)
	# 扶手（斜面：左 34 → 右 46）与下面的栏板
	for x in range(SIDE_STEP):
		var ry := 34 + int(round(12.0 * float(x) / float(SIDE_STEP - 1)))
		_fill(im, x, ry, 1, 1, wood_l)
		_fill(im, x, ry + 1, 1, 3, wood)
		_fill(im, x, ry + 4, 1, 7, Color("463f66"))
		_fill(im, x, ry + 11, 1, 1, wood_d)
	return _tex(im)


func _make_side_rail_front() -> Texture2D:
	# 前景护栏：比后层低一截（近处的东西在画面里更靠下），带栏板，
	# 正好遮住人物的小腿和靴子；望柱一直落到踏面以下。
	var im := _img(SIDE_STEP, 30)
	var wood := Color("6a6088")
	var wood_l := Color("9a90b8")
	var wood_d := Color("423a60")
	# 扶手（斜）+ 栏板
	for x in range(SIDE_STEP):
		var ry := 4 + int(round(12.0 * float(x) / float(SIDE_STEP - 1)))
		_fill(im, x, ry, 1, 1, wood_l)
		_fill(im, x, ry + 1, 1, 3, wood)
		_fill(im, x, ry + 4, 1, 4, Color("544c76"))
		_fill(im, x, ry + 8, 1, 1, wood_d)
	return _tex(im)


func _make_side_rail_front_post() -> Texture2D:
	# 前景望柱：单独一根，每两格画一根
	var im := _img(8, 18)
	_fill(im, 2, 2, 5, 16, Color("6a6088"))
	_fill(im, 2, 2, 1, 16, Color("9a90b8"))
	_fill(im, 6, 2, 1, 16, Color("423a60"))
	_fill(im, 1, 0, 7, 3, Color("9a90b8"))
	return _tex(im)


func _make_side_terrace() -> Texture2D:
	# 塌掉的平台：台面 + 断层 + 碎砖底边（高度收短，才不会像一堵墙）
	var im := _img(340, 74)
	var top := Color("6a6088")
	var top_l := Color("948aae")
	var face := Color("3a3352")
	var face_d := Color("231d36")
	_fill(im, 0, 0, 340, 20, top)
	_fill(im, 0, 0, 340, 3, top_l)
	for k in range(7):
		_fill(im, 30 + k * 44, 2, 1, 17, Color("4d4468"))
	_fill(im, 0, 20, 340, 40, face)
	for k in range(6):
		_fill(im, 26 + k * 54, 20, 2, 40, face_d)
	# 右侧塌掉一角
	for x in range(340):
		if x > 268:
			var cut := int(round(float(x - 268) * 0.34))
			_fill(im, x, 0, 1, cut, Color(0, 0, 0, 0))
			_fill(im, x, cut, 1, 1, top_l)
	# 底边：一块块碎砖，参差
	for x in range(0, 340, 26):
		var bh := 6 + (x * 7 % 9)
		_fill(im, x, 60, 24, bh, face_d)
	_fill(im, 0, 60, 340, 2, Color("171226"))
	# 台面上的碎石
	_fill(im, 34, 10, 16, 9, Color("584d74"))
	_fill(im, 38, 7, 8, 4, Color("6f6490"))
	_fill(im, 96, 13, 11, 6, Color("4d4468"))
	_fill(im, 214, 11, 14, 8, Color("544a70"))
	return _tex(im)


func _make_side_bust() -> Texture2D:
	# 一尊躺倒的断头像（侧脸朝右，后脑在左，颈口是断的）
	var im := _img(52, 38)
	var st := Color("827799")
	var st_l := Color("a89cbe")
	var st_d := Color("544a6c")
	# 头骨主体
	_fill(im, 14, 8, 28, 20, st)
	_fill(im, 16, 5, 24, 4, st_l)
	_fill(im, 14, 26, 28, 3, st_d)
	# 后脑／头发（左侧）
	_fill(im, 6, 10, 10, 16, st_d)
	_fill(im, 8, 7, 8, 4, st)
	# 断颈
	_fill(im, 10, 26, 12, 8, st_d)
	_fill(im, 10, 33, 12, 2, Color("332d4c"))
	_fill(im, 14, 28, 4, 5, st)
	# 侧脸：额、鼻梁、鼻尖、唇、下巴（都是 1～2px 起伏）
	_fill(im, 38, 11, 3, 4, st_l)
	_fill(im, 40, 14, 2, 3, st)
	_fill(im, 41, 16, 1, 2, st_d)
	_fill(im, 39, 18, 2, 1, st_d)
	_fill(im, 38, 19, 2, 1, st_d)
	_fill(im, 37, 21, 4, 3, st)
	_fill(im, 41, 22, 1, 2, st_d)
	# 眼窝（深一点、小一点）
	_fill(im, 31, 14, 3, 2, Color("241f3a"))
	_fill(im, 30, 16, 5, 1, st_d)
	# 裂纹
	_fill(im, 22, 8, 1, 10, st_d)
	_fill(im, 18, 24, 8, 1, st_d)
	return _tex(im)


func _make_side_lamp() -> Texture2D:
	var im := _img(8, 20)
	_fill(im, 3, 8, 2, 12, Color("3a3350"))
	_fill(im, 2, 6, 4, 3, Color("6b5c3c"))
	_fill(im, 3, 2, 2, 4, Color("ffd48a"))
	_fill(im, 3, 0, 1, 2, Color("fff0c0"))
	return _tex(im)


func _make_side_door() -> Texture2D:
	var im := _img(44, 58)
	# 石拱
	_fill(im, 0, 8, 44, 50, Color("3c3450"))
	_fill(im, 2, 10, 40, 46, Color("2a2440"))
	for i in range(6):
		_fill(im, 4 + i, 4 + i, 36 - i * 2, 1, Color("4a4163"))
	# 门洞里的暖光
	_fill(im, 8, 14, 28, 42, Color("6b4a24"))
	_fill(im, 10, 16, 24, 40, Color("a8762f"))
	_fill(im, 13, 20, 18, 36, Color("e8b45c"))
	_fill(im, 16, 24, 12, 32, Color("f7d79a"))
	return _tex(im)

func _process_side(delta: float) -> void:
	var dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir += 1.0
	side_x = clampf(side_x + dir * SIDE_SPEED * delta, 0.0, SIDE_LEN)
	p_pos = Vector2(40.0 + side_x, _side_y(40.0 + side_x))
	if absf(dir) > 0.1:
		walk_t += delta
		p_frame = _walk_frame(int(walk_t * 7.0))
	p_dir = "right" if dir > 0.0 else ("left" if dir < 0.0 else p_dir)
	p_frame = 1 if absf(dir) > 0.1 else 0
	_update_player_sprite()
	if player_shadow != null:
		player_shadow.position = p_pos + Vector2(0, -2)
	# 镜头：人在左侧三分之一，往前看一点
	# 相机平滑：台阶是"一级一级跳"的，镜头必须滑过去，否则整屏都在抖
	var cam_target := p_pos + Vector2(150.0, -70.0)
	cam.position = cam.position.lerp(cam_target, clampf(delta * 6.0, 0.0, 1.0))
	_update_dust(delta)
	if side_x >= SIDE_LEN - 40.0 and not side_end:
		side_end = true
		cam.enabled = false
		_go(R.STAIR)
		spawn_override = Vector2(250, 250)
		_say([{"text": "你往下走了很久。台阶还在往下。"},
			{"text": "等你抬起头，又回到了刚才那个下行口。"},
			{"text": "（那个口子还在。你还得往回走。）"}])

# ===================== 浮空蜡像大厅：深渊 + 紫手 + 巨眼 =====================

func _pix(im: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= im.get_width() or y >= im.get_height():
		return
	var a := im.get_pixel(x, y)
	if c.a >= 0.999:
		im.set_pixel(x, y, c)
		return
	var na := c.a + a.a * (1.0 - c.a)
	if na <= 0.001:
		im.set_pixel(x, y, Color(0, 0, 0, 0))
		return
	var r := (c.r * c.a + a.r * a.a * (1.0 - c.a)) / na
	var g := (c.g * c.a + a.g * a.a * (1.0 - c.a)) / na
	var b := (c.b * c.a + a.b * a.a * (1.0 - c.a)) / na
	im.set_pixel(x, y, Color(r, g, b, na))

func _ellipse(im: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var dx := (x - cx) / maxf(rx, 0.001)
			var dy := (y - cy) / maxf(ry, 0.001)
			if dx * dx + dy * dy <= 1.0:
				_pix(im, x, y, c)

func _make_hand() -> ImageTexture:
	# 紫色半透明巨手：用胶囊遮罩求形状，再上色 + 描边，避免叠加出格子
	var w := 440
	var h := 236
	var mask := PackedByteArray()
	mask.resize(w * h)
	mask.fill(0)

	var palm := Vector3(220.0, 176.0, 1.0)   # cx, cy, rx 比例
	var palm_ry := 54.0
	var palm_rx := 122.0

	var fingers := [
		Vector4(126.0, 150.0, 92.0, 15.0),
		Vector4(176.0, 150.0, 62.0, 16.0),
		Vector4(222.0, 150.0, 44.0, 17.0),
		Vector4(268.0, 150.0, 66.0, 16.0),
		Vector4(316.0, 150.0, 96.0, 14.0),
	]
	for f in fingers:
		var bx: float = f.x
		var by: float = f.y
		var top: float = f.z
		var r: float = f.w
		var dx := (bx - 220.0) * 0.16
		var ax := bx - dx * 0.5
		var ay := top
		var bx2 := bx + dx * 0.5
		var by2 := by
		var minx := int(minf(ax, bx2) - r - 2)
		var maxx := int(maxf(ax, bx2) + r + 2)
		var miny := int(ay - r - 2)
		var maxy := int(by2 + r + 2)
		for y in range(maxi(miny, 0), mini(maxy, h)):
			for x in range(maxi(minx, 0), mini(maxx, w)):
				var px := float(x)
				var py := float(y)
				var vx := bx2 - ax
				var vy := by2 - ay
				var t := ((px - ax) * vx + (py - ay) * vy) / maxf(vx * vx + vy * vy, 0.001)
				t = clampf(t, 0.0, 1.0)
				var dxp := px - (ax + vx * t)
				var dyp := py - (ay + vy * t)
				if dxp * dxp + dyp * dyp <= r * r:
					mask[y * w + x] = 1
	# 掌
	for y in range(int(palm.y - palm_ry) - 1, int(palm.y + palm_ry) + 1):
		for x in range(int(palm.x - palm_rx) - 1, int(palm.x + palm_rx) + 1):
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			var dx := (float(x) - palm.x) / palm_rx
			var dy := (float(y) - palm.y) / palm_ry
			if dx * dx + dy * dy <= 1.0:
				mask[y * w + x] = 1

	# 上色
	var im := _img(w, h)
	for y in range(h):
		for x in range(w):
			var i := y * w + x
			if mask[i] == 0:
				continue
			var edge := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + o.x
				var ny: int = y + o.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h or mask[ny * w + nx] == 0:
					edge = true
					break
			var t := float(y) / float(h)
			var col := Color(0.46, 0.30, 0.66).lerp(Color(0.26, 0.15, 0.40), t)
			var a := 0.52
			if edge:
				col = Color(0.17, 0.09, 0.26)
				a = 0.86
			# 手指上的竖向高光
			if not edge and (x % 23) < 3 and y < 150:
				col = col.lerp(Color(0.70, 0.52, 0.92), 0.45)
				a = minf(a + 0.10, 0.85)
			im.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(im)

func _make_bottom_fade() -> ImageTexture:
	## 深渊下摆：越往下越黑，把巨手下半截吃掉
	var im := _img(W, 64)
	for y in range(64):
		var a := clampf(float(y) / 56.0, 0.0, 1.0)
		_fill(im, 0, y, W, 1, Color(0.03, 0.02, 0.05, a))
	return ImageTexture.create_from_image(im)


func _make_chasm() -> ImageTexture:
	# 地板下方的悬空断口：上沿贴地板，下沿是被撕裂的岩层
	var w := W
	var y0 := 292
	var h := H - y0
	var im := _img(w, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4231
	_fill(im, 0, 0, w, h, Color(0.02, 0.015, 0.03, 1.0))
	# 断层：锯齿上沿 + 岩层纹理
	var edge := 6
	var prev := 22 + rng.randi_range(0, 6)
	for x in range(w):
		prev = clampi(prev + rng.randi_range(-1, 1), 16, 30)
		for y in range(0, prev):
			var d := float(y) / float(prev)
			var c := Color(0.16, 0.12, 0.14).lerp(Color(0.09, 0.07, 0.09), d)
			im.set_pixel(x, y, c)
		# 撕裂口的高光边
		if prev < h:
			im.set_pixel(x, prev - 1, Color(0.34, 0.26, 0.30))
			im.set_pixel(x, prev, Color(0.05, 0.04, 0.05))
	# 几道纵向裂缝
	for k in range(7):
		var cx := rng.randi_range(20, w - 20)
		var len := rng.randi_range(20, 46)
		for d in range(len):
			im.set_pixel(clampi(cx + d / 6, 0, w - 1), clampi(edge + d, 0, h - 1), Color(0.03, 0.02, 0.035))
	# 底部深渊渐隐
	for y in range(h):
		var a := clampf(float(y) / float(h), 0.0, 1.0)
		if a > 0.55:
			for x in range(w):
				var p := im.get_pixel(x, y)
				im.set_pixel(x, y, p.lerp(Color(0.01, 0.008, 0.016, 1.0), (a - 0.55) / 0.45))
	return ImageTexture.create_from_image(im)

func _make_eye_sclera(w: int, h: int) -> ImageTexture:
	var im := _img(w, h)
	var cx := w * 0.5
	var cy := h * 0.5
	_ellipse(im, cx, cy, w * 0.5 - 1, h * 0.5 - 1, Color(0.10, 0.07, 0.10, 1.0))
	_ellipse(im, cx, cy, w * 0.5 - 3, h * 0.5 - 3, Color(0.74, 0.70, 0.68, 1.0))
	_ellipse(im, cx, cy + 2, w * 0.42, h * 0.36, Color(0.82, 0.79, 0.77, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	# 血丝：从眼角向虹膜方向发散的细线
	for k in range(44):
		var side := -1.0 if k % 2 == 0 else 1.0
		var sx := cx + side * (w * 0.46)
		var sy := cy + rng.randf_range(-h * 0.30, h * 0.30)
		var len := rng.randf_range(14.0, 30.0)
		var dv := rng.randf_range(-0.5, 0.5)
		for d in range(int(len)):
			var px := int(sx - side * d)
			var py := int(sy + dv * d * 0.6 + sin(d * 0.5) * 1.2)
			_pix(im, px, py, Color(0.60, 0.22, 0.24, 0.42))
			if d % 5 == 0:
				_pix(im, px, py + 1, Color(0.55, 0.20, 0.22, 0.18))
	# 上下眼睑阴影
	for x in range(w):
		var t := float(x) / float(w)
		var edge := 2.0 + 4.0 * sin(t * PI)
		for y in range(int(edge)):
			_pix(im, x, y, Color(0.06, 0.04, 0.07, 0.55))
			_pix(im, x, h - 1 - y, Color(0.06, 0.04, 0.07, 0.45))
	return ImageTexture.create_from_image(im)

func _make_eye_iris(r: int) -> ImageTexture:
	var d := r * 2 + 2
	var im := _img(d, d)
	var c := Vector2(d * 0.5, d * 0.5)
	for y in range(d):
		for x in range(d):
			var v := Vector2(x - c.x, y - c.y)
			var dist := v.length()
			if dist > float(r):
				continue
			var t := dist / float(r)
			var col := Color(0.30, 0.16, 0.50).lerp(Color(0.52, 0.34, 0.78), 1.0 - t)
			# 放射状纹理
			var ang := v.angle()
			var streak := 0.5 + 0.5 * sin(ang * 13.0)
			col = col.lerp(Color(0.22, 0.12, 0.40), streak * 0.35 * t)
			if t > 0.86:
				col = Color(0.10, 0.05, 0.14)
			im.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
	_ellipse(im, c.x, c.y - r * 0.15, r * 0.22, r * 0.22, Color(0.02, 0.01, 0.03, 1.0))
	return ImageTexture.create_from_image(im)

func _make_pupil(r: int) -> ImageTexture:
	var d := r * 2 + 2
	var im := _img(d, d)
	_ellipse(im, d * 0.5, d * 0.5, r, r, Color(0.015, 0.008, 0.02, 1.0))
	_ellipse(im, d * 0.5 - r * 0.35, d * 0.5 - r * 0.35, r * 0.22, r * 0.22, Color(0.85, 0.82, 0.95, 0.55))
	return ImageTexture.create_from_image(im)

func _make_flat(w: int, h: int, c: Color) -> ImageTexture:
	var im := _img(w, h)
	_fill(im, 0, 0, w, h, c)
	return ImageTexture.create_from_image(im)


func _wax_carpet() -> ImageTexture:
	# 中轴红毯：暗红底 + 双金边 + 菱形暗纹，靠近镜头一端加深
	var w := 96
	var h := FLOOR_BOTTOM - 212
	var im := _img(w, h)
	for y in range(h):
		for x in range(w):
			var t := float(x) / float(w)
			var c := Color("5c1f1e").lerp(Color("481616"), abs(t - 0.5) * 1.8)
			if y > h - 26:
				c = c.darkened(0.06)
			if (x + y) % 21 == 0 or (x - y + 400) % 27 == 0:
				c = c.darkened(0.08)
			im.set_pixel(x, y, c)
	_fill(im, 0, 0, w, 2, Color("260c0c"))
	_fill(im, 3, 3, 2, h - 6, Color("9c7433"))
	_fill(im, 5, 3, 1, h - 6, Color("d8b070"))
	_fill(im, w - 5, 3, 2, h - 6, Color("8a6a34"))
	_fill(im, w - 6, 3, 1, h - 6, Color("b8924a"))
	for y in range(12, h - 12, 24):
		for x in range(12, w - 12, 24):
			for k in range(3):
				_fill(im, x + k, y + 2 - k, 1, 1, Color("74302a"))
				_fill(im, x + k, y - 2 + k, 1, 1, Color("74302a"))
				_fill(im, x + 5 - k, y + 2 - k, 1, 1, Color("74302a"))
				_fill(im, x + 5 - k, y - 2 + k, 1, 1, Color("74302a"))
	# 两侧往地砖里压一层暗边，避免"贴纸感"
	for y in range(h):
		im.set_pixel(0, y, Color(0.10, 0.07, 0.07, 0.55))
		im.set_pixel(w - 1, y, Color(0.10, 0.07, 0.07, 0.45))
	return _tex(im)

func _wax_pilaster() -> ImageTexture:
	# 壁柱：竖向壁板 + 双金线，柱头柱础各收一道，别做成实心黑条
	var w := 12
	var h := 124
	var im := _img(w, h)
	_fill(im, 2, 0, w - 4, h, Color("43352f"))
	_fill(im, 2, 0, 2, h, Color("544440"))
	_fill(im, w - 4, 0, 2, h, Color("382b27"))
	_fill(im, 0, 0, 2, h, Color("5c4a42"))
	_fill(im, w - 2, 0, 2, h, Color("2e2421"))
	for x in range(4, w - 4, 2):
		_fill(im, x, 10, 1, h - 20, Color("3b2e29"))
	# 柱头：两道金线 + 一段收分
	_fill(im, 0, 0, w, 2, Color("d8b070"))
	_fill(im, 0, 2, w, 1, Color("a9863f"))
	_fill(im, 1, 3, w - 2, 4, Color("4e3d35"))
	_fill(im, 1, 3, w - 2, 1, Color("6d574c"))
	_fill(im, 0, 7, w, 1, Color("c8a05a"))
	# 柱础
	_fill(im, 0, h - 6, w, 1, Color("c8a05a"))
	_fill(im, 1, h - 5, w - 2, 3, Color("4e3d35"))
	_fill(im, 0, h - 2, w, 2, Color("2a211d"))
	return _tex(im)

func _wax_sconce() -> ImageTexture:
	# 壁灯：托盘 + 双烛 + 灯焰，别做成三叉戟
	var w := 13
	var h := 20
	var im := _img(w, h)
	_fill(im, 6, 10, 1, 8, Color("6b5128"))       # 竖杆
	_fill(im, 4, 17, 5, 2, Color("8a6a34"))       # 底座
	_fill(im, 4, 17, 5, 1, Color("c8a05a"))
	_fill(im, 2, 9, 9, 2, Color("a9863f"))        # 托盘
	_fill(im, 2, 9, 9, 1, Color("e0b469"))
	for cx in [4, 8]:
		_fill(im, cx, 5, 1, 4, Color("efe0bb"))   # 烛
		_fill(im, cx, 4, 1, 1, Color("ffefc0"))   # 焰
		_fill(im, cx - 1, 3, 3, 1, Color("ffd27a"))
	return _tex(im)

func _wax_rope() -> ImageTexture:
	# 天鹅绒隔绳：两柱 + 轻垂的绳，绳子别抢镜
	var w := 92
	var h := 22
	var im := _img(w, h)
	for px in [1, w - 5]:
		_fill(im, px, 5, 4, 2, Color("8a6a34"))
		_fill(im, px + 1, 7, 2, h - 9, Color("a9863f"))
		_fill(im, px + 1, 7, 1, h - 9, Color("cdab6c"))
		_fill(im, px, h - 3, 4, 2, Color("2a211d"))
		_fill(im, px, h - 3, 4, 1, Color("8a6a34"))
		_fill(im, px, 3, 4, 2, Color("c8a05a"))
	var a0 := 4
	var a1 := w - 4
	for x in range(a0, a1):
		var t := float(x - a0) / float(a1 - a0)
		var y := 9.0 + 4.0 * 4.0 * t * (1.0 - t)
		_fill(im, x, int(round(y)), 1, 1, Color("8f3a34"))
		_fill(im, x, int(round(y)) + 1, 1, 1, Color("652424"))
	return _tex(im)

func _marble_tiles(w: int, h: int, base: Color, vein: Color, tw: int, th: int, seam: Color) -> ImageTexture:
	# 交错大理石地砖：每行错半块，块内各自纹理，砖缝有倒角
	var im := _img(w, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 31 + h * 17
	var rows: int = int(ceil(float(h) / float(th)))
	for r in range(rows):
		var off := int(tw / 2) * (r % 2)
		var y0 := r * th
		var y1: int = mini(h, y0 + th)
		var cols: int = int(ceil(float(w + off) / float(tw))) + 1
		for ci in range(cols):
			var x0 := ci * tw - off
			var x1: int = mini(w, x0 + tw)
			if x1 <= 0 or x0 >= w:
				continue
			var tint := rng.randf() * 0.10
			var tilt := base.lightened(tint)
			for y in range(max(0, y0), y1):
				for x in range(max(0, x0), x1):
					var v := 0.5 + 0.5 * sin((x * 0.05 + y * 0.03 + r * 0.7) * 2.3)
					im.set_pixel(x, y, tilt.lerp(tilt.darkened(0.10), v * 0.55))
			# 砖内石脉
			var cx: int = x0 + rng.randi_range(2, maxi(3, tw - 3))
			var cy: int = y0 + rng.randi_range(1, maxi(2, th - 2))
			for i in range(tw):
				cx += rng.randi_range(-1, 1)
				cy += rng.randi_range(0, 1)
				if cx < max(0, x0) or cx >= x1 or cy < max(0, y0) or cy >= y1:
					break
				im.set_pixel(cx, cy, im.get_pixel(cx, cy).lerp(vein, 0.30 + rng.randf() * 0.25))
			# 砖缝 + 上沿高光 / 下沿暗边
			if x0 >= 0:
				for y in range(max(0, y0), y1):
					im.set_pixel(x0, y, seam)
			for y in range(max(0, y0), y1):
				if x1 - 1 < w and x1 - 1 >= 0:
					im.set_pixel(x1 - 1, y, im.get_pixel(x1 - 1, y).darkened(0.10))
			for x in range(max(0, x0), x1):
				if y0 >= 0 and y0 < h:
					im.set_pixel(x, y0, im.get_pixel(x, y0).lightened(0.07))
				if y1 - 1 < h and y1 - 1 >= 0:
					im.set_pixel(x, y1 - 1, seam)
	for x in range(w):
		im.set_pixel(x, 0, im.get_pixel(x, 0).lightened(0.05))
		im.set_pixel(x, h - 1, im.get_pixel(x, h - 1).darkened(0.15))
	return _tex(im)

func _marble(w: int, h: int, base: Color, vein: Color, panel: int, seam: Color) -> ImageTexture:
	# 程序化大理石：底色 + 脉络 + 分块接缝 + 抛光高光
	var im := _img(w, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 7 + h * 13
	for y in range(h):
		for x in range(w):
			var v := 0.5 + 0.5 * sin((x * 0.021 + y * 0.013) * 3.1)
			var c := base.lerp(base.lightened(0.10), v * 0.35)
			im.set_pixel(x, y, c)
	# 脉络：随机折线，越靠上越淡
	for n in range(max(4, w / 46)):
		var cx := rng.randi_range(0, w - 1)
		var cy := rng.randi_range(0, h - 1)
		var steps := rng.randi_range(26, 70)
		for i in range(steps):
			var a := rng.randf_range(-0.9, 0.9)
			cx += int(round(cos(a) * 2.0))
			cy += int(round(sin(a) * 2.0))
			if cx < 0 or cx >= w or cy < 0 or cy >= h:
				break
			var k := 0.35 + rng.randf() * 0.35
			im.set_pixel(cx, cy, im.get_pixel(cx, cy).lerp(vein, k * 0.55))
			if cx + 1 < w:
				im.set_pixel(cx + 1, cy, im.get_pixel(cx + 1, cy).lerp(vein, k * 0.18))
	# 分块接缝 + 板材边缘倒角
	if panel > 8:
		for sx in range(0, w, panel):
			for sy in range(h):
				im.set_pixel(sx, sy, seam)
				if sx + 1 < w:
					im.set_pixel(sx + 1, sy, im.get_pixel(sx + 1, sy).lightened(0.06))
		for sy2 in range(0, h, panel):
			for sx2 in range(w):
				im.set_pixel(sx2, sy2, seam)
	# 顶部一道抛光高光、底部压暗
	for y in range(min(6, h)):
		for x in range(w):
			im.set_pixel(x, y, im.get_pixel(x, y).lightened(0.05 * (1.0 - float(y) / 6.0)))
	for y in range(max(0, h - 10), h):
		for x in range(w):
			im.set_pixel(x, y, im.get_pixel(x, y).darkened(0.10))
	return _tex(im)

func _wax_grand() -> void:
	# 展厅的"豪华"层：红毯、壁柱、壁灯、隔绳、金线与踢脚
	var carpet := _wax_carpet()
	var cs := _sprite(carpet, Vector2(int(W / 2 - carpet.get_width() / 2), 212), -95)
	cs.centered = false
	# 檐口金线与踢脚
	var trim := _img(W, 3)
	_fill(trim, 0, 0, W, 1, Color("b9924a"))
	_fill(trim, 0, 1, W, 1, Color("7a5c28"))
	_fill(trim, 0, 2, W, 1, Color("2a211d"))
	_sprite(trim, Vector2(0, WALL_CAP + 2), -88)
	var skirt := _img(W, 5)
	_fill(skirt, 0, 0, W, 2, Color("3a2d29"))
	_fill(skirt, 0, 0, W, 1, Color("8a6a34"))
	_fill(skirt, 0, 2, W, 3, Color("241c19"))
	_sprite(skirt, Vector2(0, FLOOR_TOP - 5), -88)
	# 壁柱（避开牌匾 284 与东门 548）
	var pil := _wax_pilaster()
	for px in [40, 196, 380, 600]:
		_sprite(pil, Vector2(px, FLOOR_TOP - 130), -86)
	# 壁灯 + 暖光
	var sc := _wax_sconce()
	for px in [120, 252, 452, 576]:
		_sprite(sc, Vector2(px, 92), -85)
		_sprite_px(_glow(60, Color(1.0, 0.76, 0.40), 0.22), Vector2(px - 22, 78), -70)
	# 隔绳：放在后排蜡像之前，别压到前排的脚
	var rp := _wax_rope()
	for px in [92, 190, 288, 386, 484]:
		_sprite(rp, Vector2(px, 258), -60)
	# 展台金铭牌
	for f in [Vector2(150, 300), Vector2(248, 310), Vector2(330, 292), Vector2(418, 312), Vector2(516, 300)]:
		var pl := _img(9, 3)
		_fill(pl, 0, 0, 9, 1, Color("e0b469"))
		_fill(pl, 0, 1, 9, 2, Color("8a6a34"))
		_sprite(_tex(pl), f + Vector2(-4, -9), -68)

func _build_void_hall() -> void:
	# 1) 悬空断口
	var ch := _sprite(_make_chasm(), Vector2(0, 292), -99)
	ch.centered = false
	# 2) 深渊里漂浮的碎石，强化坠落感
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in range(7):
		var rx := rng.randi_range(40, W - 60)
		var ry := rng.randi_range(318, 352)
		var rw := rng.randi_range(6, 18)
		var rimg := _img(rw, 4)
		_fill(rimg, 0, 1, rw, 2, Color(0.12, 0.09, 0.12))
		_fill(rimg, 1, 0, rw - 2, 1, Color(0.20, 0.16, 0.20))
		_sprite(rimg, Vector2(rx, ry), -96)
	# 2.5) 断口里的紫色底光
	_sprite_px(_glow(150, Color(0.52, 0.30, 0.82), 0.30), Vector2(212, 300), -98)
	_sprite_px(_glow(120, Color(0.46, 0.26, 0.76), 0.24), Vector2(404, 312), -98)
	# 2.8) 深渊下摆：压暗巨手根部
	var bf := _sprite(_make_bottom_fade(), Vector2(0, 296), -44)
	bf.centered = false
	# 3) 紫色巨手（断口之下、玩家之后）
	var hand_tex: Texture2D = _make_hand()
	var hand_src: Texture2D = _try_tex2("res://art/void_hand.png")
	var hand_top := 246.0
	if hand_src != null:
		hand_tex = hand_src
	void_hand = Node2D.new()
	if hand_src != null:
		void_hand.position = Vector2(320, hand_top + hand_src.get_height() * 0.5)
		void_hand.scale = Vector2(1.0, 1.0)
	else:
		void_hand.position = Vector2(320, 324)
		void_hand.scale = Vector2(0.82, 0.82)
	void_hand.z_index = -45
	deco.add_child(void_hand)
	var hp := Sprite2D.new()
	hp.texture = hand_tex
	hp.centered = true
	hp.position = Vector2(0, 0)
	hp.modulate = Color(0.86, 0.74, 1.0, 0.92)
	void_hand.add_child(hp)
	var halo := Sprite2D.new()
	halo.texture = _glow(160, Color(0.55, 0.32, 0.85), 0.22)
	halo.position = Vector2(0, 10)
	halo.modulate = Color(1, 1, 1, 0.8)
	void_hand.add_child(halo)
	void_hand_base_y = void_hand.position.y
	void_hand_base_scale = void_hand.scale.x
	# 4) 墙壁巨眼
	eye_root = Node2D.new()
	eye_root.position = Vector2(320, 70)
	eye_root.z_index = -84
	deco.add_child(eye_root)
	var shadow := Sprite2D.new()
	shadow.texture = _glow(160, Color(0.02, 0.01, 0.03), 0.75)
	shadow.scale = Vector2(1.12, 0.82)
	shadow.modulate = Color(1, 1, 1, 0.55)
	eye_root.add_child(shadow)
	var sclera := Sprite2D.new()
	var eye_src: Texture2D = _try_tex2("res://art/void_eye.png")
	if eye_src != null:
		sclera.texture = eye_src
		sclera.scale = Vector2(196.0 / eye_src.get_width(), 196.0 / eye_src.get_width())
		sclera.modulate = Color(0.74, 0.71, 0.78)
	else:
		sclera.texture = _make_eye_sclera(196, 88)
		sclera.modulate = Color(0.94, 0.92, 0.96)
	sclera.position = Vector2.ZERO
	eye_root.add_child(sclera)
	eye_iris = Sprite2D.new()
	if eye_src != null:
		eye_iris.visible = false
	else:
		eye_iris.texture = _make_eye_iris(34)
	eye_iris.position = Vector2.ZERO
	eye_root.add_child(eye_iris)
	eye_pupil = Sprite2D.new()
	var pup_src: Texture2D = _try_tex2("res://art/void_pupil.png")
	if pup_src != null:
		eye_pupil.texture = pup_src
		eye_pupil.scale = Vector2(21.0 / pup_src.get_width(), 21.0 / pup_src.get_width())
		eye_pupil.modulate = Color(1, 1, 1, 0.96)
	else:
		eye_pupil.texture = _make_pupil(14)
	eye_pupil.position = Vector2.ZERO
	eye_root.add_child(eye_pupil)
	# 眼皮（用墙色遮住上下，实现眯起）

func _update_void(delta: float) -> void:
	if void_hand != null:
		void_t += delta
		var breath := sin(void_t * 0.9)
		void_hand.position.y = void_hand_base_y + breath * 2.2
		var sc := void_hand_base_scale + breath * 0.012
		void_hand.scale = Vector2(sc, sc - breath * 0.004)
		void_hand.modulate = Color(1, 1, 1, 0.90 + breath * 0.06)
	if eye_root == null or eye_iris == null:
		return
	# 眼球追踪：看向男主，有惯性
	var target := (p_pos - eye_root.position) / Vector2(78.0, 96.0)
	target = Vector2(clampf(target.x, -1.0, 1.0) * 24.0, clampf(target.y, -1.0, 1.0) * 12.0)
	eye_off = eye_off.lerp(target, clampf(delta * 3.4, 0.0, 1.0))
	eye_iris.position = eye_off
	eye_pupil.position = eye_off * 1.18
	# 男主停下 -> 眼睛慢慢眯起
	if _is_still(delta):
		still_t += delta
	else:
		still_t = 0.0
	var want := 1.0 if still_t > 1.4 else 0.0
	eye_squint = lerpf(eye_squint, want, clampf(delta * 2.2, 0.0, 1.0))
	# 眯眼：整体纵向压扁，不铺墙色块
	eye_root.scale.y = 1.0 - eye_squint * 0.34

func _is_still(delta: float) -> bool:
	var moving := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D) \
		or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)
	return not moving

func _make_limestone() -> ImageTexture:
	# 平整石灰岩外墙：整面抹平的大块石灰岩，只留极淡石缝与抹痕，安静、厚重
	var h := FLOOR_TOP - WALL_CAP
	var im := _img(W, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9041
	var top_c: Color = wall_b.darkened(0.06)
	var mid_c: Color = wall_a.lightened(0.26)
	var bot_c: Color = wall_b.darkened(0.12)
	_fill(im, 0, 0, W, h, mid_c)
	for y in range(h):
		var t := float(y) / maxf(1.0, float(h - 1))
		var c: Color = top_c.lerp(mid_c, clampf(t / 0.55, 0.0, 1.0))
		if t > 0.55:
			c = mid_c.lerp(bot_c, clampf((t - 0.55) / 0.45, 0.0, 1.0))
		_shade_rect(im, 0, y, W, 1, c, 1.0)
	# 细颗粒，避免死板
	for i in range(2400):
		var px := rng.randi_range(0, W - 1)
		var py := rng.randi_range(0, h - 1)
		_shade_rect(im, px, py, 1, 1, Color(0.04, 0.05, 0.06), rng.randf() * 0.05)
	# 抹刀痕：横向 1px，极淡
	for i in range(30):
		var yy := rng.randi_range(2, h - 3)
		var x0 := rng.randi_range(0, 60)
		var ln := rng.randi_range(70, 220)
		_shade_rect(im, x0, yy, mini(ln, W - x0), 1, Color(1, 1, 1), 0.030)
	# 石缝：3 道横缝 + 6 道竖缝，极淡，保持"平整石板墙"的秩序感
	for i in range(3):
		var sy := int(h * (0.30 + i * 0.24))
		_shade_rect(im, 0, sy, W, 1, Color(0.02, 0.02, 0.03), 0.14)
	for i in range(6):
		var sx := rng.randi_range(24, W - 24)
		_shade_rect(im, sx, 0, 1, h, Color(0.02, 0.02, 0.03), 0.075)
	# 几道雨痕与潮气暗斑
	for i in range(9):
		var rx := rng.randi_range(8, W - 8)
		var ry := rng.randi_range(6, maxi(8, h - 30))
		_shade_rect(im, rx, ry, 1, rng.randi_range(8, 24), Color(0.03, 0.04, 0.05), 0.09)
	for i in range(5):
		var px0 := rng.randi_range(10, W - 90)
		var py0 := rng.randi_range(26, maxi(30, h - 46))
		_shade_rect(im, px0, py0, rng.randi_range(44, 96), rng.randi_range(12, 26), Color(0.03, 0.04, 0.05), 0.09)
	_shade_rect(im, 0, 0, W, h, Color(0.03, 0.035, 0.05), 0.10)
	# 底部积灰
	for yy in range(h - 18, h):
		var a := float(yy - (h - 18)) / 18.0
		_shade_rect(im, 0, yy, W, 1, Color(0.02, 0.02, 0.025), 0.26 * a)
	return _tex(im)

func _build_out_grand() -> void:
	# 馆外立面装饰：壁柱 / 尖拱窗 / 火把 / 壁龛半身像 / 檐下雕带 / 踢脚线 / 藤蔓
	# 语汇：厚重、克制、略带诡异的旧宅正立面
	var stone: Color = Color("4e5567")
	var stone_l: Color = Color("5c6379")
	var stone_d: Color = Color("363c4c")
	var ink: Color = Color("12141c")
	var warm: Color = Color("c98a45")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3311

	# 檐下雕带（重复的菱形浮雕）
	var fr := _img(W, 10)
	_fill(fr, 0, 0, W, 10, stone_d)
	_shade_rect(fr, 0, 0, W, 10, stone_d, 0.90)
	for i in range(int(W / 18) + 1):
		var dx := i * 18
		_shade_rect(fr, dx + 4, 3, 8, 4, stone, 0.34)
		_shade_rect(fr, dx + 6, 5, 4, 4, stone_l, 0.26)
	_sprite(_tex(fr), Vector2(0, WALL_CAP + 2), -85)

	# 踢脚线（墙脚一整条）
	var sk := _img(W, 8)
	_fill(sk, 0, 0, W, 8, stone)
	_shade_rect(sk, 0, 0, W, 8, stone, 0.95)
	_shade_rect(sk, 0, 0, W, 2, stone_l, 0.85)
	_shade_rect(sk, 0, 6, W, 2, stone_d, 0.90)
	_sprite(_tex(sk), Vector2(0, FLOOR_TOP - 8), -84)

	# 两根壁柱，夹住门洞
	for px in [252, 344]:
		var pw := 24
		var ph := FLOOR_TOP - WALL_CAP - 20
		var pi := _img(pw, ph)
		_fill(pi, 0, 0, pw, ph, stone)
		_shade_rect(pi, 0, 0, pw, ph, stone, 1.0)
		_shade_rect(pi, 0, 0, 3, ph, stone_l, 0.85)
		_shade_rect(pi, 3, 0, 2, ph, stone_d, 0.35)
		_shade_rect(pi, pw - 3, 0, 3, ph, stone_d, 0.85)
		_shade_rect(pi, 0, 0, pw, 9, stone_l, 0.80)
		_shade_rect(pi, 0, 9, pw, 2, stone_d, 0.60)
		_shade_rect(pi, 0, ph - 9, pw, 9, stone_l, 0.70)
		_shade_rect(pi, 0, ph - 9, pw, 2, stone_d, 0.55)
		_sprite(_tex(pi), Vector2(px, WALL_CAP + 12), -86)

	# 尖拱窗（朴素：石框 + 竖向窗棂 + 暗玻璃）
	for wx in [150, 424, 466]:
		var ww := 26
		var wh := 54
		var wi := _img(ww, wh)
		_fill(wi, 0, 0, ww, wh, stone)
		_shade_rect(wi, 3, 3, ww - 6, wh - 6, ink, 0.92)
		for yy in range(3, 13):
			var half := 3 + int(round(7.0 * sqrt(maxf(0.0, 1.0 - pow(float(13 - yy) / 10.0, 2.0)))))
			_shade_rect(wi, 13 - half, yy, half * 2, 1, stone, 1.0)
			_shade_rect(wi, 14 - half, yy, half * 2 - 2, 1, ink, 0.92)
		_shade_rect(wi, 9, 12, 1, wh - 18, stone.darkened(0.18), 1.0)
		_shade_rect(wi, 16, 12, 1, wh - 18, stone.darkened(0.18), 1.0)
		_shade_rect(wi, 13, 12, 1, wh - 18, stone.darkened(0.10), 1.0)
		_shade_rect(wi, 2, wh - 6, ww - 4, 3, stone_l, 0.55)
		_shade_rect(wi, 6, wh - 5, ww - 12, 1, Color("7c6a4e"), 0.22)
		if wx == 424:
			# same booth, seen through a second gap: only the wooden flank + a curtain edge
			_shade_rect(wi, 3, 6, 20, 44, Color("0d0805"), 1.0)
			for bx2 in range(5, 21, 4):
				_px_rect(wi, bx2, 14, 1, 32, Color("2e1f12"))
			_px_rect(wi, 4, 14, 18, 1, Color("241809"))
			_px_rect(wi, 4, 46, 18, 1, Color("241809"))
			_px_rect(wi, 18, 16, 3, 30, Color("6b2629"))
			_px_rect(wi, 18, 16, 1, 30, Color("a84045"))
			_shade_rect(wi, 12, 20, 10, 22, Color("e0a85a"), 0.06)
			_px_rect(wi, 2, 6, 22, 2, Color("5b6376"))
			_px_rect(wi, 2, 6, 2, 44, Color("5b6376"))
			_px_rect(wi, 22, 6, 2, 44, Color("5b6376"))
			_px_rect(wi, 2, 48, 22, 2, Color("4a5164"))
		if wx == 466:
			# confessional listening window: dark booth + lit grid + curtain pushed aside
			_shade_rect(wi, 3, 6, 20, 44, Color("0d0805"), 1.0)
			for py2 in range(16, 44, 7):
				for px2 in range(6, 20, 5):
					_px_rect(wi, px2, py2, 4, 5, Color("d9a24e"))
					_px_rect(wi, px2 + 1, py2 + 1, 2, 3, Color("fff0c0"))
			for mx in range(5, 22, 5):
				_px_rect(wi, mx, 15, 1, 29, Color("4a3018"))
			for my in range(15, 44, 7):
				_px_rect(wi, 5, my, 16, 1, Color("3a2410"))
			_px_rect(wi, 5, 43, 16, 2, Color("6a4a22"))
			_px_rect(wi, 8, 44, 10, 1, Color("d9b878"))
			_px_rect(wi, 18, 10, 4, 38, Color("8a3138"))
			_px_rect(wi, 18, 10, 1, 38, Color("c0555a"))
			_px_rect(wi, 21, 12, 1, 34, Color("5e1d22"))
			_px_rect(wi, 18, 9, 5, 1, Color("7a4a22"))
			_px_rect(wi, 9, 8, 1, 5, Color("f2d69a"))
			_px_rect(wi, 8, 9, 3, 1, Color("f2d69a"))
			_px_rect(wi, 2, 6, 22, 2, Color("5b6376"))
			_px_rect(wi, 2, 6, 2, 44, Color("5b6376"))
			_px_rect(wi, 22, 6, 2, 44, Color("5b6376"))
			_px_rect(wi, 2, 48, 22, 2, Color("4a5164"))
		_sprite(_tex(wi), Vector2(wx, 44), -83)

	# 两盏壁火把（铁托 + 火焰 + 暖光）
	for ti_ix in range(2):
		var tx: int = 206 if ti_ix == 0 else 392
		var ti_lit: bool = ti_ix == 0
		var ti := _img(14, 24)
		_px_rect(ti, 6, 14, 3, 10, Color("23252c"))
		_px_rect(ti, 3, 12, 9, 3, Color("30333b"))
		_px_rect(ti, 4, 6, 7, 7, Color("d9782f"))
		_px_rect(ti, 5, 2, 5, 6, Color("f0b356"))
		_px_rect(ti, 6, 4, 3, 5, Color("fff2c0"))
		_sprite(_tex(ti), Vector2(tx, 62), -82)
		var gl := _img(58, 58)
		_px_glow(gl, 29, 29, 27, Color(0.90, 0.58, 0.26), 0.30)
		_px_glow(gl, 29, 29, 15, Color(1.0, 0.74, 0.40), 0.26)
		_sprite(_tex(gl), Vector2(tx - 22, 44), -81)

	# 壁龛里的一尊半身像（比蜡像厅那几尊更旧、更冷）
	# 壁龛上方的石拱眉
	var am := _img(48, 8)
	_fill(am, 0, 0, 48, 8, stone)
	_shade_rect(am, 0, 0, 48, 8, stone, 0.95)
	_shade_rect(am, 0, 0, 48, 2, stone_l, 0.55)
	_sprite(_tex(am), Vector2(504, 36), -82)

func _build_out_grand2() -> void:
	var stone: Color = Color("4e5567")
	var stone_l: Color = Color("5c6379")
	var stone_d: Color = Color("363c4c")
	var ink: Color = Color("12141c")
	# 门洞石拱门套 + 拱心石
	var arch_cx := 300.0
	var arch_cy := 66.0
	var ro := 34.0
	var ri := 26.0
	var aw := 84
	var ah := 46
	var ar := _img(aw, ah)
	var ax0 := 0
	for deg in range(0, 181, 1):
		var rad := deg * 3.14159265 / 180.0
		for rr in range(int(ri), int(ro) + 1):
			var px := int(round(arch_cx - arch_cx + aw / 2.0 + cos(rad) * float(rr)))
			var py := int(round(float(ah) - sin(rad) * float(rr)))
			if px < 0 or py < 0 or px >= aw or py >= ah:
				continue
			var lit := 0.5 + 0.5 * sin(rad)
			var c := stone.darkened(0.30).lerp(stone_l, lit * 0.75)
			ar.set_pixel(px, py, c)
		# 券石缝
		if deg % 15 == 0:
			for rr2 in range(int(ri), int(ro) + 1):
				var px2 := int(round(aw / 2.0 + cos(rad) * float(rr2)))
				var py2 := int(round(float(ah) - sin(rad) * float(rr2)))
				if px2 >= 0 and py2 >= 0 and px2 < aw and py2 < ah:
					ar.set_pixel(px2, py2, stone_d)
	# 拱心石
	var kx := aw / 2 - 4
	for yy in range(0, 12):
		var half := 4 + int(round(float(yy) / 12.0 * 2.0))
		_px_rect(ar, kx - half + 4, yy, half * 2, 1, stone_l if yy < 3 else stone)
	_sprite(_tex(ar), Vector2(int(arch_cx - aw / 2.0), int(arch_cy - ah + 2)), -84)

	# 褪色家徽旗：挂在檐下，燕尾残破
	var bw := 30
	var bh := 58
	var bx := 598
	var by := 44
	var bi := _img(bw, bh + 8)
	var cloth := Color("5e2a2c")
	var cloth_l := Color("71343a")
	var gold := Color("9a7a3c")
	for yy in range(bh):
		for xx in range(bw):
			# 燕尾：底部中间剪掉三角
			if yy > bh - 12:
				var d := bh - yy
				if abs(xx - bw / 2) < d * 1.6:
					continue
			# 虫蛀小孔
			if (xx * 7 + yy * 13) % 41 == 0:
				continue
			var shade := 0.0
			if xx < 3 or xx >= bw - 3 or yy < 3:
				shade = 0.28
			var c2 := cloth.lerp(cloth_l, clampf(float(xx) / float(bw), 0.0, 1.0) * 0.5).darkened(shade)
			bi.set_pixel(xx, yy, c2)
	# 金色纹章：褪色的圆环 + 竖纹
	for yy in range(20, 38):
		for xx in range(9, 22):
			var ddx := float(xx) - 15.5
			var ddy := float(yy) - 28.0
			var dd := sqrt(ddx * ddx + ddy * ddy)
			if dd > 7.5 or dd < 5.5:
				continue
			var c3 := bi.get_pixel(xx, yy)
			if c3.a < 0.01:
				continue
			bi.set_pixel(xx, yy, gold.darkened(0.25))
	_px_rect(bi, 15, 24, 2, 9, gold.darkened(0.10))
	_px_rect(bi, 11, 27, 10, 2, gold.darkened(0.10))
	# 旗杆
	_px_rect(bi, 0, 0, bw, 2, Color("2f2a26"))
	_sprite(_tex(bi), Vector2(bx, by), -83)

	# 壁柱上的铁艺壁灯座 + 小灯
	for px3 in [252, 344]:
		var li := _img(22, 32)
		_px_rect(li, 0, 10, 9, 2, Color("23252b"))
		_px_rect(li, 7, 11, 2, 10, Color("282b32"))
		_px_rect(li, 4, 20, 14, 2, Color("1f2228"))
		_px_rect(li, 3, 8, 3, 3, Color("2c2f36"))
		# 灯罩（上宽下窄）+ 火苗
		for yy in range(2, 10):
			var hw := 6 - int((yy - 2) * 0.45)
			_px_rect(li, 11 - hw, yy, hw * 2, 1, Color("31343b"))
		_px_rect(li, 8, 4, 6, 4, Color("e2a052"))
		_px_rect(li, 9, 2, 4, 3, Color("f6d291"))
		_sprite(_tex(li), Vector2(px3 + 18, 54), -81)
		var lg := _img(30, 30)
		_px_glow(lg, 15, 15, 13, Color(0.95, 0.70, 0.36), 0.22)
		_sprite(_tex(lg), Vector2(px3 + 18 - 6, 44), -80)

	# 墙面浮雕：三块低浮雕石板（月桂环 / 蜡烛 / 家徽）
	var panels := [[176, 58, 26, 30], [360, 58, 26, 30], [556, 62, 40, 26]]
	for pi in panels:
		var px4: int = pi[0]
		var py4: int = pi[1]
		var pw4: int = pi[2]
		var ph4: int = pi[3]
		var pl := _img(pw4, ph4)
		_fill(pl, 0, 0, pw4, ph4, stone.darkened(0.26))
		_shade_rect(pl, 0, 0, pw4, 1, stone_l, 0.45)
		_shade_rect(pl, 0, ph4 - 1, pw4, 1, stone_d, 0.60)
		_shade_rect(pl, 0, 0, 1, ph4, stone_l, 0.30)
		_shade_rect(pl, pw4 - 1, 0, 1, ph4, stone_d, 0.45)
		# 内凹线
		_shade_rect(pl, 3, 3, pw4 - 6, ph4 - 6, stone_d, 0.22)
		# 月桂环
		var rcx := float(pw4) / 2.0
		var rcy := float(ph4) / 2.0
		for yy in range(ph4):
			for xx in range(pw4):
				var ddx := float(xx) - rcx
				var ddy := float(yy) - rcy
				var dd := sqrt(ddx * ddx + ddy * ddy)
				var rr := minf(rcx, rcy) - 4.0
				if abs(dd - rr) < 1.2:
					pl.set_pixel(xx, yy, stone.darkened(0.02))
				elif abs(dd - rr) < 2.4:
					pl.set_pixel(xx, yy, stone.darkened(0.34))
		# 中央小纹章
		_px_rect(pl, int(rcx) - 2, int(rcy) - 4, 4, 8, stone_l)
		_px_rect(pl, int(rcx) - 4, int(rcy) - 1, 8, 2, stone_l)
		_sprite(_tex(pl), Vector2(px4, py4), -83)

	# 门前三级石阶 + 两侧石瓮
	for i4 in range(3):
		var sw := 64 + i4 * 12
		var sy := 106 + i4 * 7
		var st := _img(sw, 8)
		_fill(st, 0, 0, sw, 8, stone.darkened(0.12))
		_shade_rect(st, 0, 0, sw, 2, stone_l, 0.65)
		_shade_rect(st, 0, 6, sw, 2, stone_d, 0.80)
		_sprite(_tex(st), Vector2(300 - sw / 2, sy), -79)
	for ux in [262, 338]:
		var ui := _img(14, 20)
		for yy in range(20):
			var wgt := 6 - int(abs(float(yy) - 10.0) * 0.35)
			var wx0 := 7 - wgt
			_px_rect(ui, wx0, yy, wgt * 2, 1, stone.darkened(0.15) if yy > 6 else stone)
		_px_rect(ui, 5, 0, 4, 2, Color("2b3a2c"))
		_px_rect(ui, 3, 2, 8, 3, Color("33452f"))
		_sprite(_tex(ui), Vector2(ux, 96), -80)


func _build_out_grand3() -> void:
	# 院子地面：落叶、水洼、砖缝裂、排水篦，以及只有去、没有回的脚印
	var rng := RandomNumberGenerator.new()
	rng.seed = 3391
	for i in range(30):
		var li := _img(rng.randi_range(2, 4), 2)
		var lc: Color = Color("6b4f2a").lerp(Color("8a6a35"), rng.randf())
		_px_rect(li, 0, 0, li.get_width(), 2, Color(lc.r, lc.g, lc.b, 0.85))
		_sprite(_tex(li), Vector2(rng.randi_range(16, W - 22), rng.randi_range(FLOOR_TOP + 96, H - 20)), -69)

	for i2 in range(2):
		var pj := _img(34, 8)
		for yy2 in range(8):
			var half2 := 17 - absi(yy2 - 4) * 2
			_px_rect(pj, 17 - half2, yy2, half2 * 2, 1, Color(0.62, 0.68, 0.80, 0.10))
		_px_rect(pj, 8, 2, 6, 1, Color(0.80, 0.84, 0.92, 0.16))
		_sprite(_tex(pj), Vector2(150 if i2 == 0 else 424, 268 if i2 == 0 else 296), -68)

	for i3 in range(4):
		var ci := _img(22, 6)
		var ln := rng.randi_range(9, 20)
		for k in range(ln):
			_px_rect(ci, k, 3 + int(round(sin(float(k) * 0.7) * 1.4)), 1, 1, Color(0.05, 0.06, 0.08, 0.55))
		_sprite(_tex(ci), Vector2(rng.randi_range(60, W - 90), rng.randi_range(FLOOR_TOP + 44, H - 40)), -68)

	var gr := _img(26, 6)
	_fill(gr, 0, 0, 26, 6, Color("1b1d24"))
	for gx in range(2, 26, 4):
		_px_rect(gr, gx, 1, 1, 4, Color("2b2e37"))
	_sprite(_tex(gr), Vector2(410, 336), -68)

	for i5 in range(6):
		var fp := _img(6, 3)
		_px_rect(fp, 0, 0, 6, 3, Color(0.04, 0.05, 0.07, 0.30 - i5 * 0.04))
		_sprite(_tex(fp), Vector2(300 + (i5 % 2) * 6 - 3, 250 + i5 * 22), -68)

	# 异常一：左窗内侧一个极淡的手印
	var hp := _img(7, 9)
	for hx in range(7):
		for hy in range(9):
			if Vector2(float(hx) - 3.0, float(hy) - 4.0).length() < 3.1:
				_px_rect(hp, hx, hy, 1, 1, Color(0.86, 0.88, 0.92, 0.10))
	_sprite(_tex(hp), Vector2(158, 66), -82)

	# 异常二：壁龛半身像眼窝里两点极弱反光
	var ey := _img(6, 2)
	_px_rect(ey, 0, 0, 1, 1, Color(0.82, 0.84, 0.86, 0.55))
	_px_rect(ey, 4, 0, 1, 1, Color(0.82, 0.84, 0.86, 0.55))
	_sprite(_tex(ey), Vector2(545, 67), -81)

	# 异常三：家徽旗下摆多了一道新撕口
	var tr := _img(2, 6)
	_px_rect(tr, 0, 0, 1, 6, Color(0.05, 0.04, 0.04, 0.85))
	_sprite(_tex(tr), Vector2(572, 84), -82)


func _build_confessional(base_x: float) -> void:
	# 空告解亭：帘子半开、里面是黑的；跪板上有新凹痕，格窗上有一层水汽
	var oak: Color = Color("3b2b1e")
	var oak_l: Color = Color("55402c")
	var oak_d: Color = Color("241a12")
	var cw := 64
	var ch := 84
	var im := _img(cw, ch)
	_fill(im, 0, 0, cw, ch, oak)
	# 背板与檐口
	_shade_rect(im, 3, 4, cw - 6, ch - 8, oak_d, 0.55)
	_shade_rect(im, 0, 0, cw, 7, oak_l, 0.55)
	_shade_rect(im, 0, 7, cw, 2, oak_d, 0.65)
	# 四根立柱
	for lx in [0, cw - 5]:
		_shade_rect(im, lx, 7, 5, ch - 9, oak_l, 0.35)
		_shade_rect(im, lx + 1, 8, 1, ch - 11, oak_d, 0.55)
	# 中央开口：半开的旧布帘
	_shade_rect(im, 20, 14, 34, 52, Color("0a0b0e"), 1.0)
	_shade_rect(im, 20, 14, 13, 52, Color("4a2320"), 0.92)
	_shade_rect(im, 21, 15, 3, 50, Color("5c2c27"), 0.55)
	for fold in range(4):
		_shade_rect(im, 24 + fold * 2, 16, 1, 48, Color("381a18"), 0.5)
	_shade_rect(im, 31, 14, 2, 52, Color("6a3a32"), 0.40)
	# 格窗（中）：竖向木格 + 水汽
	for gy in range(20, 50, 6):
		_shade_rect(im, 34, gy, 18, 2, oak, 0.95)
	for gx in range(36, 52, 6):
		_shade_rect(im, gx, 20, 2, 30, oak, 0.85)
	_shade_rect(im, 34, 20, 18, 3, Color(0.72, 0.76, 0.80), 0.07)
	_shade_rect(im, 36, 23, 14, 2, Color(0.72, 0.76, 0.80), 0.05)
	# 两侧听告格栅
	for side in [8, 56]:
		_shade_rect(im, side, 16, 12, 44, Color("0c0d10"), 1.0)
		for sy in range(18, 58, 5):
			_shade_rect(im, side + 1, sy, 10, 1, oak, 0.75)
	# 跪板：中间一道新凹痕
	_shade_rect(im, 18, ch - 16, 38, 5, oak_l, 0.55)
	_shade_rect(im, 18, ch - 12, 38, 2, oak_d, 0.75)
	_shade_rect(im, 26, ch - 16, 22, 1, oak_l, 0.85)
	# 底脚
	_shade_rect(im, 4, ch - 6, cw - 8, 4, oak_d, 0.85)
	_sprite(_tex(im), Vector2(base_x + 22, FLOOR_TOP - ch), -83)
	# 亭顶一枚小十字（无光）
	var cr := _img(7, 11)
	_px_rect(cr, 3, 0, 1, 11, Color("2b303c"))
	_px_rect(cr, 0, 3, 7, 1, Color("2b303c"))
	_sprite(_tex(cr), Vector2(base_x + 52, FLOOR_TOP - ch - 8), -83)


func _wall_and_floor() -> void:
	var base := _img(W, H)
	_fill(base, 0, 0, W, H, C_VOID)
	_sprite(base, Vector2.ZERO, -200)

	# 地面全部程序化（场景不贴图）
	var fl := _sprite(_make_floor(), Vector2(0, FLOOR_TOP), -100)
	fl.centered = false
	fl.z_index = -100
	var wtex: ImageTexture = _make_limestone() if wall_kind == "stone" else _make_wall()
	var wl := _sprite(wtex, Vector2(0, WALL_CAP), -90)
	wl.centered = false

	# 左右框
	for sx in [0, W - 10]:
		var eim := _img(10, H)
		for y in range(H):
			var a := clampf(float(y) / 40.0, 0.0, 1.0)
			_fill(eim, 0, y, 10, 1, Color(0.03, 0.035, 0.045, 0.55 * a + 0.15))
		_sprite(eim, Vector2(sx, 0), -55)

	# 底部栏杆（前景）—— 浮空大厅/温馨屋不要，否则读成实地
	if room == R.HALL or room == R.WARM:
		return
	var rl := _img(W, 12)
	_fill(rl, 0, 2, W, 2, Color("23262e"))
	_fill(rl, 0, 2, W, 1, Color("343944"))
	for i in range(0, W, 26):
		_fill(rl, i, 0, 3, 12, Color("1c1f26"))
		_fill(rl, i, 0, 1, 12, Color("2e333d"))
	_sprite(rl, Vector2(0, 338), 30)

func _add_item(path: String, sort_pos: Vector2, target_w: float, lift: float) -> void:
	var t := _try_tex_mip(path)
	if t == null:
		return
	var sp := Sprite2D.new()
	sp.texture = t
	sp.centered = true
	sp.position = sort_pos + Vector2(0, -lift)
	sp.z_index = 1
	var sc := target_w / float(t.get_width())
	sp.scale = Vector2(sc, sc)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ysort.add_child(sp)

func _add_door(x: int, warm_seam: bool, style: String = "") -> Dictionary:
	var sp := _sprite(_make_door(warm_seam, style), Vector2(x, 80), -80)
	sp.centered = false
	# 踏步
	var sim := _img(44, 6)
	_fill(sim, 0, 0, 44, 6, Color("4c5262"))
	_fill(sim, 1, 1, 42, 2, Color("626a7c"))
	_fill(sim, 1, 4, 42, 1, Color("2c303c"))
	_sprite(sim, Vector2(x - 6, 126), -60)
	# 门前光：童话门用淡金，并多一圈星尘
	if style == "fairy":
		_sprite_px(_glow(110, Color(0.42, 0.62, 0.86), 0.30), Vector2(x - 39, 96), -71)
		fairy_glow = _sprite_px(_glow(84, Color(1.0, 0.88, 0.60), 0.40), Vector2(x - 26, 92), -70)
		_sprite(_make_fairy_stars(), Vector2(x - 12, 44), -69)
	else:
		_sprite_px(_glow(64, Color(1.0, 0.72, 0.35), 0.30), Vector2(x - 16, 104), -70)
	var dd := {"rect": Rect2(x, 80, 32, 48), "to": room, "rec": "", "locked": false, "stair": false}
	door_list.append(dd)
	return dd

func _sprite_px(tex: Texture2D, pos: Vector2, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = pos
	s.z_index = z
	deco.add_child(s)
	return s

func _add_prop(tex: Texture2D, foot: Vector2, blk: Vector2, shadow_w: int, shadow_h_off: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = foot
	s.offset = Vector2(0, -tex.get_height())
	ysort.add_child(s)
	var sh := Sprite2D.new()
	sh.texture = t_shadow
	sh.centered = false
	sh.position = foot + Vector2(-shadow_w / 2.0, -5)
	ysort.add_child(sh)
	if blk.x > 0:
		blocked.append(Rect2(foot.x - blk.x / 2.0, foot.y - blk.y, blk.x, blk.y))
	return s

func _add_prop_c(tex: Texture2D, foot_c: Vector2, blk: Vector2, shadow_w: int, shadow_h_off: float) -> Sprite2D:
	# foot_c 是贴图底边的中点（_add_prop 传的是左下角，商店里全部按中点摆，碰撞才不会和画错位）
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = foot_c - Vector2(tex.get_width() / 2.0, 0)
	s.offset = Vector2(0, -tex.get_height())
	ysort.add_child(s)
	var sh := Sprite2D.new()
	sh.texture = t_shadow
	sh.centered = false
	sh.position = foot_c + Vector2(-shadow_w / 2.0, -5)
	ysort.add_child(sh)
	if blk.x > 0:
		blocked.append(Rect2(foot_c.x - blk.x / 2.0, foot_c.y - blk.y, blk.x, blk.y))
	return s

func _prop_shelf() -> Texture2D:
	var im := _img(120, 16)
	_fill(im, 0, 0, 120, 3, Color("6a4f34"))
	_fill(im, 0, 3, 120, 2, Color("3a2a1e"))
	_fill(im, 2, 13, 116, 2, Color("2a1d14"))
	return _tex(im)


func _prop_shelf_items(seed_i: int) -> Texture2D:
	var im := _img(116, 14)
	for i in range(7):
		var x := 4 + i * 16
		var h := 9 + ((i + seed_i) % 3)
		_fill(im, x, 14 - h, 6, h, Color(0.86, 0.84, 0.78, 0.85))
		_fill(im, x + 1, 14 - h + 1, 4, 1, Color(0.60, 0.58, 0.54, 0.9))
		_fill(im, x, 13, 6, 1, Color(0.22, 0.18, 0.16, 0.9))
	return _tex(im)


func _build() -> void:
	mem_narrate = (room == R.MEMORY and last_room != R.MEMORY)
	last_room = room
	walk_bottom = FLOOR_BOTTOM
	void_hand = null
	void_t = 0.0
	eye_root = null
	eye_iris = null
	eye_pupil = null
	eye_lid_up = null
	eye_lid_dn = null
	eye_off = Vector2.ZERO
	eye_squint = 0.0
	_clear_room()
	_can_move(true)
	has_back = false
	door_list.clear()
	node_marks.clear()
	blocked.clear()
	interact.clear()

	wall_kind = "brick"
	match room:
		R.OUT:
			floor_pal = [Color("434a5a"), Color("3b4250"), Color("4b5364")]
			wall_a = Color("3a4050"); wall_b = Color("323847"); wall_hl = Color("4a5265")
			room_title = "馆外"
			wall_kind = "stone"
			_wall_and_floor()
			_build_out_grand()
			_build_out_grand2()
			_build_out_grand3()
			var d0 := _add_door(300, true)
			d0["to"] = R.HALL
			d0["rec"] = "A"
			_add_prop(_prop_bench(48), Vector2(200, 244), Vector2(48, 12), 48, 0)
			_add_prop(_prop_lamp(), Vector2(466, 300), Vector2(14, 8), 16, 0)
			_add_prop(_prop_bench(40), Vector2(90, 300), Vector2(40, 12), 40, 0)
			p_pos = Vector2(320, 200)
		R.HALL:
			floor_pal = [Color("4a4a52"), Color("42424a"), Color("525259")]
			wall_a = Color("4a3a36"); wall_b = Color("40322e"); wall_hl = Color("5c4842")
			room_title = "大厅"
			_wall_and_floor()
			var dw := _add_door(60, false)
			dw["to"] = R.STAIR
			dw["stair"] = true
			var de := _add_door(548, true)
			de["to"] = R.WAX
			de["locked"] = true
			de["rec"] = "D"
			has_back = false
			_add_prop(_prop_desk(), Vector2(150, 300), Vector2(96, 16), 92, 0)
			_add_item("res://art/item_ledger.png", Vector2(150, 302), 30.0, 38.0)
			var rt := _sprite(_prop_relic_ticket(), Vector2(144, 256), 3)
			rt.centered = false
			var rpaper := _sprite(_prop_relic_papers(), Vector2(166, 254), 3)
			rpaper.centered = false
			_add_prop(_prop_bench(64), Vector2(430, 250), Vector2(64, 12), 64, 0)
			_add_prop(_prop_bench(64), Vector2(470, 300), Vector2(64, 12), 64, 0)
			_add_item("res://art/item_lunchbox.png", Vector2(392, 322), 24.0, 8.0)
			_sprite(_prop_painting(0), Vector2(120, 60), -75)
			_sprite(_prop_painting(1), Vector2(480, 60), -75)
			_sprite_px(_glow(56, Color(1.0, 0.68, 0.34), 0.24), Vector2(116, 54), -70)
			_sprite_px(_glow(56, Color(1.0, 0.68, 0.34), 0.24), Vector2(476, 54), -70)
			_build_void_hall()
			walk_bottom = 298
			p_pos = Vector2(320, 200)
		R.STAIR:
			_build_stairs_ruin()
			has_back = true
			back_to = R.HALL
		R.STAIRSIDE:
			_build_side()
		R.WAX:
			floor_pal = [Color("3d3230"), Color("453936"), Color("352c2a")]
			wall_a = Color("3a2f2c"); wall_b = Color("332926"); wall_hl = Color("4c3d38")
			room_title = "蜡像厅"
			_wall_and_floor()
			var mw := _marble(W, FLOOR_TOP, Color("5a4f4c"), Color("8f817c"), 106, Color("2b2425"))
			var mws := _sprite(mw, Vector2(0, 0), -89)
			mws.centered = false
			var mf := _marble_tiles(W, FLOOR_BOTTOM - FLOOR_TOP, Color("332a29"), Color("6d5f5c"), 34, 18, Color("1a1413"))
			var mfs := _sprite(mf, Vector2(0, FLOOR_TOP), -99)
			mfs.centered = false
			_wax_grand()
			var dc := _add_door(548, true)
			dc["to"] = R.STREET
			dc["rec"] = "X"
			_sprite(_prop_plaque(4), Vector2(284, 60), -75)
			for i in range(8):
				var sx := 68 + i * 72
				var kind := "plain"
				if i % 3 == 1:
					kind = "plain_s"
				elif i % 3 == 2:
					kind = "plain_t"
				var tex := _make_statue(kind)
				_add_prop(tex, Vector2(sx, 186), Vector2(24, 10), 28, 0)
				_sprite_px(_glow(40, Color(1.0, 0.80, 0.50), 0.13), Vector2(sx - 8, 158), -70)
			var faces := [
				["parent", Vector2(150, 300)],
				["wife", Vector2(248, 310)],
				["child", Vector2(330, 292)],
				["teacher", Vector2(418, 312)],
				["self", Vector2(516, 300)],
			]
			for f in faces:
				var st := _make_statue(str(f[0]))
				var foot: Vector2 = f[1]
				# 展台：先铺一块 26×8 的深色石座，蜡像抬到台面上
				# 石座已经烘进贴图里，这里只把整块（像+座）摆在 foot 上
				var sp := _add_prop(st, foot, Vector2(24, 12), st.get_width() + 6, 0)
				face_spr[str(f[0])] = sp
				_sprite_px(_glow(52, Color(1.0, 0.86, 0.58), 0.20), foot + Vector2(-10, -34), -70)
				interact.append({"pos": foot, "kind": str(f[0])})
				if str(f[0]) == "wife":
					wife_pos = foot
			# 展厅里那扇通往纪念品商店的门：跟女儿蜡像说完话才会出现
			if child_talked:
				_spawn_shop_door()
			if mem_seen_teacher:
				var dm := _add_door(104, true, "fairy")   # 北墙西段、两尊蜡像中间的空档，离雾街那扇门足够远
				dm["to"] = R.MEMORY
				dm["rec"] = ""
			p_pos = Vector2(320, 320)
		R.SHOP:
			_build_shop()
		R.MEMORY:
			floor_pal = [Color("4e3a2c"), Color("5c4534"), Color("3c2c22")]
			wall_a = Color("4a3528"); wall_b = Color("3a291f"); wall_hl = Color("6b5238")
			room_title = "忆室"
			_sprite(_memory_shell(), Vector2.ZERO, -200)
			_spawn_dust()
			has_back = true
			back_to = R.WAX
			# 参考图的排布：壁炉在左，落地灯、沙发居中，地毯茶几，右侧立式钢琴与雨窗
			_sprite(_make_fireplace(), Vector2(168, 60), -78)
			if fire_frames.is_empty():
				for fi in range(6):
					fire_frames.append(_make_flame(fi))
			fire_spr = _sprite(fire_frames[0], Vector2(181, 94), -77)
			fire_spr.scale = Vector2(0.86, 0.86)
			fire_i = 0
			fire_t = 0.0
			_sprite_px(_glow(150, Color(1.0, 0.60, 0.26), 0.42), Vector2(86, 82), -70)
			_sprite_px(_glow(80, Color(1.0, 0.72, 0.40), 0.40), Vector2(126, 92), -69)
			_sprite(_make_window(), Vector2(414, 44), -78)
			_sprite(_make_photo(), Vector2(300, 48), -77)
			# 落地灯
			_add_prop(_make_lamp(), Vector2(242, 208), Vector2(18, 6), 20, 0)
			_sprite_px(_glow(104, Color(1.0, 0.84, 0.54), 0.46), Vector2(242, 156), -58)
			# 地毯与茶几
			_add_prop(_make_sofa(), Vector2(300, 200), Vector2(44, 10), 52, 0)
			_add_prop(_make_table(), Vector2(300, 240), Vector2(44, 8), 50, 0)
			_add_prop(_make_console_prop(), Vector2(300, 236), Vector2(14, 4), 16, 0)
			interact.append({"pos": Vector2(300, 254), "kind": "console"})
			# 立式钢琴与绿植
			_add_prop(_make_piano(), Vector2(392, 214), Vector2(42, 10), 46, 0)
			_add_prop(_make_plant(), Vector2(450, 264), Vector2(20, 8), 24, 0)
			p_pos = Vector2(340, 266)
		R.WARM:
			floor_pal = [Color("cba877"), Color("d9b98d"), Color("b08d5c")]
			wall_a = Color("f3e8d2"); wall_b = Color("eedfc5"); wall_hl = Color("fdf8ec")
			room_title = "温馨屋"
			has_back = true
			back_to = R.SHOP
			_wall_and_floor()
			# 覆盖默认墙面与地面（默认那套是砖墙 + 8 倍放大的木地板）
			var wl2 := _sprite(_make_warm_wall(), Vector2(0, WALL_CAP), -89)
			wl2.centered = false
			var fl2 := _sprite(_make_warm_floor(), Vector2(0, FLOOR_TOP), -99)
			fl2.centered = false
			# 窗外：晴朗的白天
			_sprite(_make_sunny_window(), Vector2(444, 34), -78)
			# 阳光：窗边亮光 + 地上光斑 + 空气里的浮尘
			_sprite_px(_glow(260, Color(1.0, 0.96, 0.80), 0.30), Vector2(430, 60), -60)
			_sprite_px(_glow(280, Color(1.0, 0.96, 0.80), 0.26), Vector2(360, 250), -37)
			_sprite_px(_glow(300, Color(1.0, 0.97, 0.88), 0.16), Vector2(220, 150), -62)
			# 地毯
			_sprite(_make_warm_rug(), Vector2(150, 250), -40)
			# 墙上的照片（一张全家福的位置空着）
			_sprite(_prop_painting(0), Vector2(300, 30), -77)
			_sprite(_make_photo(), Vector2(176, 34), -77)
			# 家具
			_add_prop_c(_make_sofa(), Vector2(238, 236), Vector2(132, 26), 140, 0)
			_add_prop_c(_make_table(), Vector2(238, 276), Vector2(104, 24), 110, 0)
			_add_prop_c(_make_teapot(), Vector2(238, 270), Vector2(0, 0), 12, 0)
			_add_prop_c(_make_plant(), Vector2(596, 282), Vector2(30, 18), 34, 0)
			_add_prop_c(_make_lamp(), Vector2(96, 252), Vector2(20, 10), 24, 0)
			_sprite_px(_glow(110, Color(1.0, 0.93, 0.72), 0.40), Vector2(88, 206), -58)
			# 妻子与女儿
			_add_prop_c(_make_wife_figure(), Vector2(392, 296), Vector2(24, 10), 26, 0)
			_add_prop_c(_make_child_figure(), Vector2(268, 338), Vector2(18, 8), 20, 0)
			interact.append({"pos": Vector2(392, 322), "kind": "warm_wife"})
			interact.append({"pos": Vector2(268, 320), "kind": "warm_child"})
			interact.append({"pos": Vector2(470, 148), "kind": "warm_window"})
			p_pos = Vector2(320, 320)
		R.STREET:
			_build_street_scene(false)
			room_title = "雾街"
			has_back = true
			back_to = R.WAX
			p_pos = Vector2(320, 320)
		R.FOG:
			# 馆门背后的浅层雾：同一排店铺，雾浓到看不见街对面
			_build_street_scene(true)
			room_title = "雾里"
			has_back = true
			back_to = R.OUT
			p_pos = Vector2(520, 312)
			# 尽头那扇亮着的门：从雾里也能进馆，不至于只有一个“往回走”
			interact.append({"pos": Vector2(320, 152), "kind": "fog_door"})

	if _eli_room():
		eli_foot = _eli_pos()
		eli_spr = _add_prop(_make_eli(), eli_foot, Vector2(18, 8), 20, 0)
		interact.append({"pos": eli_foot, "kind": "eli"})
	if spawn_override != Vector2.ZERO:
		p_pos = spawn_override
		spawn_override = Vector2.ZERO
	_create_player()
	_draw_nodes()
	_update_player_sprite()
	_title_flash()
	_play_bgm(_room_bgm())

func _build_street_scene(dense: bool) -> void:
	floor_pal = [Color("3c4452"), Color("343c48"), Color("454e5e")]
	wall_a = Color("343b47"); wall_b = Color("2c323c"); wall_hl = Color("48505f")
	_sprite(_make_street_bg(dense), Vector2.ZERO, -200)
	# 尽头那扇门：就在灭点那儿，一小块比雾更亮的东西
	var door_x := 306.0
	var door_y := 118.0
	var hole := _img(28, 34)
	_fill(hole, 0, 0, 28, 34, Color("e6edf4"))
	_fill(hole, 2, 2, 24, 30, Color("c8d3dc"))
	_fill(hole, 12, 4, 2, 26, Color("8e99a4"))
	_sprite(hole, Vector2(door_x, door_y), -79)
	_sprite_px(_glow(56, Color(1.0, 0.92, 0.74), 0.16 if not dense else 0.10), Vector2(door_x + 14, door_y + 16), -78)
	if dense:
		var mist := ColorRect.new()
		mist.color = Color(0.72, 0.78, 0.88, 0.22)
		mist.position = Vector2.ZERO
		mist.size = Vector2(W, H)
		mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
		room_layer.add_child(mist)
		for i in range(8):
			var fx := 40.0 + fmod(float(i) * 137.0, float(W - 80))
			var fy := 90.0 + float((i * 53) % 190)
			_sprite_px(_glow(280, Color(0.80, 0.85, 0.95), 0.34), Vector2(fx, fy), -65)
		for j in range(4):
			_sprite_px(_glow(320, Color(0.72, 0.79, 0.92), 0.26), Vector2(20.0 + float(j) * 170.0, 210.0 + float((j * 37) % 80)), -64)
	else:
		for i in range(3):
			_sprite_px(_glow(240, Color(0.82, 0.88, 0.98), 0.14), Vector2(60 + i * 190, 150 + (i % 2) * 40), -65)

func _blob(im: Image, cxp: int, cyp: int, r: int, col: Color) -> void:
	for y in range(cyp - r, cyp + r + 1):
		for x in range(cxp - r, cxp + r + 1):
			var dx := float(x - cxp)
			var dy := float(y - cyp)
			if dx * dx + dy * dy <= float(r * r):
				_px(im, x, y, col)


const BGM_DB := -12.0
const SFX_DB := -8.0

func _setup_audio() -> void:
	bgm = AudioStreamPlayer.new()
	bgm.name = "BGM"
	bgm.volume_db = BGM_DB
	add_child(bgm)
	sfx = AudioStreamPlayer.new()
	sfx.name = "SFX"
	sfx.volume_db = SFX_DB
	add_child(sfx)

func _load_audio(base: String) -> AudioStream:
	if _audio_cache.has(base):
		return _audio_cache[base]
	var found: AudioStream = null
	for ext in ["ogg", "mp3", "wav"]:
		var p := "res://art/%s.%s" % [base, ext]
		if not ResourceLoader.exists(p) and not FileAccess.file_exists(p):
			continue
		var st: AudioStream = null
		# 1) 优先走导入资源（编辑器内 / 已导出包都成立）
		if ResourceLoader.exists(p):
			st = load(p)
		# 2) 没导入就直读文件（静态方法，不能用 call()）
		if st == null:
			match ext:
				"ogg":
					st = AudioStreamOggVorbis.load_from_file(p)
				"mp3":
					st = AudioStreamMP3.load_from_file(p)
				"wav":
					st = AudioStreamWAV.load_from_file(p)
		if st != null:
			if "loop" in st:
				st.set("loop", true)
			found = st
			break
	_audio_cache[base] = found
	return found

func _room_bgm() -> String:
	match room:
		R.OUT:
			return "bgm_rain"
		R.HALL:
			return "bgm_hall"
		R.STAIR:
			return "bgm_stair"
		R.WAX:
			return "bgm_wax"
		R.STREET:
			return "bgm_street"
		R.MEMORY:
			return "bgm_memory"
		R.SHOP:
			return "bgm_console"
		R.WARM:
			return "bgm_memory"
	return "bgm_rain"

func _play_bgm(base: String) -> void:
	if bgm == null or base == _bgm_base:
		return
	_bgm_base = base
	var st := _load_audio(base)
	if st == null and base != "bgm_rain":
		st = _load_audio("bgm_rain")
	if st == null:
		print("[bgm] ", base, " 未找到，静音")
		bgm.stop()
		return
	bgm.stream = st
	bgm.play()
	print("[bgm] ", base, " 播放中")
	bgm.volume_db = -80.0 if _muted else BGM_DB

func _play_sfx(base: String) -> void:
	if sfx == null or _muted:
		return
	var st := _load_audio(base)
	if st == null:
		return
	if "loop" in st:
		st.set("loop", false)
	sfx.stream = st
	sfx.play()


# ---------------------------------------------------------------- 忆室家具

# ---------------------------------------------------------------- 忆室外壳
const MEM_BOX := Rect2(150, 132, 340, 168)

func _memory_shell() -> ImageTexture:
	var im := _img(W, H)
	_fill(im, 0, 0, W, H, Color("0b0908"))
	# 后墙
	var wx := int(MEM_BOX.position.x)
	var wy := int(MEM_BOX.position.y)
	var ww := int(MEM_BOX.size.x)
	var wh := int(MEM_BOX.size.y)
	_fill(im, wx - 12, wy - 96, ww + 24, 96, Color("4a3528"))
	for row in range(6):
		var yy := wy - 96 + row * 16
		_fill(im, wx - 12, yy, ww + 24, 1, Color("33241b"))
		for col in range(int((ww + 24) / 24)):
			var xx := wx - 12 + col * 24 + (12 if row % 2 == 0 else 0)
			_fill(im, xx, yy + 1, 1, 15, Color("3b2a20"))
	# 墙脚暗影
	_fill(im, wx - 12, wy - 3, ww + 24, 3, Color("1c1410"))
	# 地毯（整间铺满）：绒面噪点 + 菱形织纹 + 浅色织边
	var c_base := Color("8f6b49")
	var c_dark := Color("6b4c33")
	var c_mid := Color("a17a54")
	var c_light := Color("b89468")
	var c_hi := Color("cfa87a")
	var crease := Color("5a3f2b")
	_fill(im, wx, wy, ww, wh, c_base)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for y in range(wh):
		for x in range(ww):
			var n := rng.randf()
			if n < 0.07:
				im.set_pixel(wx + x, wy + y, c_dark)
			elif n < 0.18:
				im.set_pixel(wx + x, wy + y, c_mid)
			elif n < 0.22:
				im.set_pixel(wx + x, wy + y, c_light)
	# 菱形织纹：每 16px 一个
	for gy in range(8, wh - 4, 16):
		for gx in range(8, ww - 4, 16):
			_ellipse(im, wx + gx, wy + gy, 4.6, 3.2, c_light)
			_ellipse(im, wx + gx, wy + gy, 2.6, 1.8, c_hi)
			im.set_pixel(wx + gx, wy + gy, crease)
	# 织边（内外两圈）
	var bw := 9
	_fill(im, wx + bw, wy + bw, ww - bw * 2, 2, c_hi)
	_fill(im, wx + bw, wy + wh - bw - 2, ww - bw * 2, 2, c_hi)
	_fill(im, wx + bw, wy + bw, 2, wh - bw * 2, c_hi)
	_fill(im, wx + ww - bw - 2, wy + bw, 2, wh - bw * 2, c_hi)
	_fill(im, wx + bw + 4, wy + bw + 4, ww - (bw + 4) * 2, 1, c_dark)
	_fill(im, wx + bw + 4, wy + wh - bw - 5, ww - (bw + 4) * 2, 1, c_dark)
	# 靠墙内阴影（必须用 _pix 混合，_fill 是直接写入，会把这圈像素写成半透明）
	for i in range(10):
		var a := 0.10 * (10.0 - float(i)) / 10.0
		for x in range(wx, wx + ww):
			_pix(im, x, wy + i, Color(0.10, 0.04, 0.03, a))
			_pix(im, x, wy + wh - 1 - i, Color(0.06, 0.02, 0.02, a * 0.8))
		for y in range(wy, wy + wh):
			_pix(im, wx + i, y, Color(0.10, 0.04, 0.03, a * 0.7))
			_pix(im, wx + ww - 1 - i, y, Color(0.10, 0.04, 0.03, a * 0.7))
	# 两侧墙体
	_fill(im, wx - 26, wy - 96, 26, wh + 96, Color("2e211a"))
	_fill(im, wx + ww - 2, wy - 96, 26, wh + 96, Color("2e211a"))
	_fill(im, wx - 4, wy - 96, 4, wh + 96, Color("1a1210"))
	_fill(im, wx + ww, wy - 96, 4, wh + 96, Color("1a1210"))
	# 地面外侧的黑
	_fill(im, wx - 26, wy + wh, ww + 52, H - (wy + wh), Color("0b0908"))
	# 四角柔焦暗
	for i in range(6):
		var a := 0.05 * (6 - i)
		_fill(im, 0, i * 6, W, 6, Color(0.03, 0.02, 0.02, a))
		_fill(im, 0, H - (i + 1) * 6, W, 6, Color(0.03, 0.02, 0.02, a))
	return _tex(im)

func _spawn_dust() -> void:
	dust.clear()
	for i in range(18):
		var sp := Sprite2D.new()
		sp.texture = _glow(10, Color(1.0, 0.82, 0.55), 0.55)
		var bx := MEM_BOX.position.x + randf() * MEM_BOX.size.x
		var by := MEM_BOX.position.y + randf() * MEM_BOX.size.y
		sp.position = Vector2(bx, by)
		sp.z_index = 60
		deco.add_child(sp)
		dust.append({"sp": sp, "x0": bx, "y0": by, "ph": randf() * 6.28, "v": randf_range(4.0, 12.0)})

func _update_dust(delta: float) -> void:
	if dust.is_empty():
		return
	for d in dust:
		var sp: Variant = d["sp"]
		if not is_instance_valid(sp) or not (sp as Node).is_inside_tree():
			continue
		d["ph"] = float(d["ph"]) + delta * 0.8
		d["y0"] = float(d["y0"]) - delta * float(d["v"])
		if float(d["y0"]) < MEM_BOX.position.y - 80:
			d["y0"] = MEM_BOX.position.y + MEM_BOX.size.y + randf() * 20
			d["x0"] = MEM_BOX.position.x + randf() * MEM_BOX.size.x
		var ph := float(d["ph"])
		sp.position = Vector2(float(d["x0"]) + sin(ph) * 6.0, float(d["y0"]))
		sp.modulate = Color(1, 1, 1, 0.35 + 0.25 * sin(ph * 1.7))

func _make_door_fairy() -> ImageTexture:
	# 童话风拱门：深蓝夜空门板 + 金拱框 + 中央暖光缝
	var im := _img(32, 48)
	im.fill(Color(0, 0, 0, 0))
	for y in range(48):
		var halfw := 15.0
		if y < 15:
			var dy := float(15 - y)
			halfw = sqrt(maxf(225.0 - dy * dy, 0.0))
		var x0 := int(round(16.0 - halfw))
		var x1 := int(round(15.0 + halfw))
		for x in range(x0, x1 + 1):
			# 外描边
			if x == x0 or x == x1 or y == 47:
				im.set_pixel(x, y, Color("141018"))
				continue
			# 金拱框（两像素）
			if x <= x0 + 2 or x >= x1 - 2 or y <= 2:
				im.set_pixel(x, y, Color("e8c27a") if (x + y) % 7 else Color("c99a52"))
				continue
			# 门板：上深蓝、下偏暖（里面透出来的光）
			var t := float(y) / 47.0
			var board := Color("1b2738").lerp(Color("33505f"), t * 0.85)
			if y > 34:
				board = board.lerp(Color("8a6a3e"), (float(y) - 34.0) / 14.0 * 0.55)
			im.set_pixel(x, y, board)
	# 中央暖光缝
	for y in range(4, 47):
		im.set_pixel(15, y, Color("ffeec4"))
		im.set_pixel(16, y, Color("ffe0a4"))
		if y % 3 == 0:
			im.set_pixel(14, y, Color(1.0, 0.90, 0.70, 0.75))
			im.set_pixel(17, y, Color(1.0, 0.90, 0.70, 0.65))
	# 门上的星
	var stars := [Vector2i(8, 8), Vector2i(23, 7), Vector2i(11, 22), Vector2i(21, 26), Vector2i(9, 36), Vector2i(23, 34)]
	for st in stars:
		im.set_pixel(st.x, st.y, Color("fff4d6"))
		im.set_pixel(st.x + 1, st.y, Color(1.0, 0.94, 0.76, 0.55))
		im.set_pixel(st.x, st.y + 1, Color(1.0, 0.94, 0.76, 0.45))
	# 门把手
	im.set_pixel(22, 30, Color("f3d79a"))
	im.set_pixel(22, 31, Color("c99a52"))
	return _tex(im)

func _make_fairy_stars() -> ImageTexture:
	# 门楣上方的星尘（独立精灵，便于做呼吸）
	var im := _img(56, 24)
	im.fill(Color(0, 0, 0, 0))
	var pts := [
		[Vector2i(4, 17), 0.85], [Vector2i(12, 10), 0.7], [Vector2i(21, 5), 0.95],
		[Vector2i(28, 3), 0.75], [Vector2i(35, 6), 0.9], [Vector2i(44, 10), 0.7],
		[Vector2i(51, 16), 0.8], [Vector2i(26, 12), 0.4], [Vector2i(38, 15), 0.35],
	]
	for p in pts:
		var v: Vector2i = p[0]
		var a: float = p[1]
		im.set_pixel(v.x, v.y, Color(1.0, 0.96, 0.82, a))
		im.set_pixel(v.x - 1, v.y, Color(1.0, 0.92, 0.72, a * 0.35))
		im.set_pixel(v.x + 1, v.y, Color(1.0, 0.92, 0.72, a * 0.35))
		im.set_pixel(v.x, v.y - 1, Color(1.0, 0.92, 0.72, a * 0.30))
	return _tex(im)

func _make_lamp() -> Texture2D:
	var im := _img(18, 54)
	_fill(im, 0, 0, 18, 54, Color(0, 0, 0, 0))
	# 底座 + 灯杆
	_fill(im, 4, 50, 10, 3, Color("2a2320"))
	_fill(im, 8, 18, 2, 33, Color("3a3230"))
	# 灯罩
	for i in range(10):
		var w := 12 - i
		_fill(im, 9 - int(w / 2), 4 + i, w, 1, Color("f0d8a8").lerp(Color("c9a468"), float(i) / 9.0))
	_fill(im, 2, 13, 14, 1, Color("e8c88a"))
	# 罩内亮芯
	_fill(im, 6, 9, 6, 5, Color("fff2d0"))
	return _tex(im)

func _make_table_console() -> Texture2D:
	return _make_table()


func _make_piano() -> Texture2D:
	var im := _img(46, 58)
	_fill(im, 0, 0, 46, 58, Color(0, 0, 0, 0))
	# 琴体
	_fill(im, 2, 2, 42, 46, C_OUTLINE)
	_fill(im, 3, 3, 40, 44, Color("3a2a20"))
	_fill(im, 4, 4, 38, 6, Color("4b3728"))
	# 谱架
	_fill(im, 8, 12, 30, 8, Color("2a1f18"))
	_fill(im, 10, 13, 26, 2, Color("5a4436"))
	# 键盘
	_fill(im, 4, 30, 38, 9, Color("d8cfbc"))
	for k in range(19):
		_fill(im, 5 + k * 2, 30, 1, 9, Color("a89e8c"))
	for k in range(13):
		var kx := 7 + k * 3
		if k % 7 == 2 or k % 7 == 6:
			continue
		_fill(im, kx, 30, 1, 5, Color("241c18"))
	# 琴腿
	_fill(im, 5, 39, 4, 15, Color("2a1f18"))
	_fill(im, 37, 39, 4, 15, Color("2a1f18"))
	_fill(im, 4, 53, 6, 2, Color("1c1512"))
	_fill(im, 36, 53, 6, 2, Color("1c1512"))
	return _tex(im)

func _make_plant() -> Texture2D:
	var im := _img(20, 30)
	_fill(im, 0, 0, 20, 30, Color(0, 0, 0, 0))
	# 花盆
	_fill(im, 6, 20, 8, 8, Color("7a4a32"))
	_fill(im, 6, 20, 8, 2, Color("8f5a3c"))
	_fill(im, 7, 22, 6, 5, Color("5f3826"))
	# 叶子
	var leaves := [Vector2(10, 18, ), Vector2(4, 12), Vector2(15, 11), Vector2(7, 6), Vector2(13, 15)]
	for lf in leaves:
		var cx: float = lf.x
		var cy: float = lf.y
		_ellipse(im, cx, cy, 3.4, 2.4, Color("3a5a42"))
		_ellipse(im, cx, cy - 0.6, 2.2, 1.4, Color("4d7355"))
	_fill(im, 9, 8, 1, 12, Color("2e4636"))
	return _tex(im)

func _make_window() -> Texture2D:
	var im := _img(64, 56)
	_fill(im, 0, 0, 64, 56, C_OUTLINE)
	_fill(im, 2, 2, 60, 52, Color("2a3138"))
	# 夜色
	for y in range(52):
		var t := y / 52.0
		_fill(im, 3, 2 + y, 58, 1, Color("2a3138").lerp(Color("3d4a56"), t * 0.6))
	# 雨丝
	for i in range(26):
		var rx := 6 + (i * 37) % 52
		var ry := 4 + (i * 13) % 44
		_fill(im, rx, ry, 1, 3, Color(0.62, 0.70, 0.80, 0.35))
	# 窗框
	_fill(im, 30, 2, 3, 52, Color("3a2f27"))
	_fill(im, 2, 26, 60, 3, Color("3a2f27"))
	_fill(im, 2, 2, 60, 2, Color("4a3b31"))
	return _tex(im)

func _update_fire(delta: float) -> void:
	if room != R.MEMORY or fire_spr == null or fire_frames.is_empty():
		return
	fire_t += delta
	if fire_t >= 0.11:
		fire_t = 0.0
		fire_i = (fire_i + 1) % fire_frames.size()
		fire_spr.texture = fire_frames[fire_i]

func _make_flame(f: int) -> ImageTexture:
	## 30x22 的程序火焰：三簇舌状火，每帧摆动、跳动
	var im := _img(30, 22)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 9871 + f * 31
	# 后 -> 前：越靠前的越亮越高
	var tongues := [
		{"cx": 15.0, "h": 15.0, "w": 7.0, "c": Color("7a2f0c"), "ph": 0.0},
		{"cx": 9.0, "h": 12.0, "w": 5.5, "c": Color("a8440f"), "ph": 1.7},
		{"cx": 21.0, "h": 13.0, "w": 5.5, "c": Color("a8440f"), "ph": 3.1},
		{"cx": 15.0, "h": 17.0, "w": 4.6, "c": Color("d4691c"), "ph": 0.6},
		{"cx": 12.0, "h": 12.0, "w": 3.2, "c": Color("eda13c"), "ph": 2.4},
		{"cx": 15.0, "h": 8.0, "w": 2.2, "c": Color("ffd88a"), "ph": 4.0},
	]
	for t in tongues:
		var cx: float = float(t["cx"]) + sin(float(f) * 1.15 + float(t["ph"])) * 1.4
		var hh: float = float(t["h"]) + sin(float(f) * 0.9 + float(t["ph"]) * 1.3) * 1.6
		var ww: float = float(t["w"])
		var col: Color = t["c"]
		var y := 0
		while float(y) < hh:
			var k := float(y) / hh                     # 0 = 顶，1 = 底
			var half := ww * pow(1.0 - k, 0.75)
			var sway := cx + sin(float(f) * 1.3 + k * 2.6 + float(t["ph"])) * (0.6 + 1.6 * (1.0 - k))
			var x0 := int(round(sway - half))
			var x1 := int(round(sway + half))
			for x in range(x0, x1 + 1):
				if x >= 0 and x < 30:
					im.set_pixel(x, 21 - y, col)
			y += 1
	# 火星
	for i in range(4):
		if rnd.randf() < 0.6:
			var sx: int = rnd.randi_range(3, 26)
			var sy: int = rnd.randi_range(0, 5)
			im.set_pixel(sx, sy, Color("ffd88a"))
	return _tex(im)

func _make_fireplace() -> Texture2D:
	var im := _img(56, 60)
	_fill(im, 0, 0, 56, 60, C_OUTLINE)
	_fill(im, 2, 2, 52, 56, Color("3b3029"))
	_fill(im, 6, 26, 44, 30, Color("1a1411"))
	_fill(im, 8, 34, 40, 20, Color("261a12"))
	# 炉膛底火（火焰本体是独立精灵，见 _make_flame）
	_fill(im, 14, 44, 28, 10, Color("5a2408"))
	_fill(im, 18, 47, 20, 7, Color("8c3a12"))
	# 台面
	_fill(im, 0, 18, 56, 4, Color("5a4636"))
	return _tex(im)

func _make_rug() -> ImageTexture:
	var im := _img(96, 40)
	_fill(im, 0, 0, 96, 40, Color(0.34, 0.17, 0.13, 0.88))
	_fill(im, 3, 3, 90, 34, Color(0.44, 0.22, 0.16, 0.88))
	_fill(im, 7, 7, 82, 26, Color(0.30, 0.16, 0.15, 0.85))
	for i in range(8):
		_fill(im, 10 + i * 10, 9, 4, 22, Color(0.42, 0.25, 0.20, 0.5))
	return _tex(im)

func _make_sofa() -> Texture2D:
	var im := _img(72, 40)
	_fill(im, 0, 0, 72, 40, C_OUTLINE)
	_fill(im, 1, 1, 70, 38, Color("5f4331"))
	# 靠背
	_fill(im, 2, 2, 68, 14, Color("77503a"))
	_fill(im, 2, 2, 68, 3, Color("8d6246"))
	# 坐垫
	_fill(im, 4, 17, 30, 12, Color("8a6046"))
	_fill(im, 38, 17, 30, 12, Color("8a6046"))
	_fill(im, 4, 17, 30, 2, Color("9d7253"))
	_fill(im, 38, 17, 30, 2, Color("8d7359"))
	# 扶手
	_fill(im, 1, 10, 7, 24, Color("6b5747"))
	_fill(im, 64, 10, 7, 24, Color("6b5747"))
	# 腿
	_fill(im, 5, 34, 4, 5, Color("2a211a"))
	_fill(im, 63, 34, 4, 5, Color("2a211a"))
	return _tex(im)

func _make_table() -> ImageTexture:
	var im := _img(56, 22)
	_fill(im, 0, 0, 56, 8, C_OUTLINE)
	_fill(im, 1, 1, 54, 6, Color("6a5340"))
	_fill(im, 1, 1, 54, 2, Color("7d6349"))
	_fill(im, 5, 8, 4, 14, Color("4a3a2c"))
	_fill(im, 47, 8, 4, 14, Color("4a3a2c"))
	return _tex(im)

func _make_console_prop() -> ImageTexture:
	var im := _img(30, 20)
	_fill(im, 0, 0, 30, 20, C_OUTLINE)
	_fill(im, 1, 1, 28, 18, Color("cfc7b2"))
	_fill(im, 4, 3, 14, 12, Color("1c2620"))
	_fill(im, 5, 4, 12, 10, Color("2f4438"))
	_fill(im, 6, 5, 6, 4, Color("8fd0a0"))
	_fill(im, 20, 8, 3, 3, Color("8a8272"))
	_fill(im, 24, 12, 3, 3, Color("8a8272"))
	_fill(im, 20, 3, 6, 2, Color("8a8272"))
	return _tex(im)

func _make_photo() -> Texture2D:
	var im := _img(22, 26)
	_fill(im, 0, 0, 22, 26, Color("8a7350"))
	_fill(im, 2, 2, 18, 22, Color("6b5a3e"))
	_fill(im, 4, 4, 14, 18, Color("5a4a34"))
	_fill(im, 7, 6, 8, 6, Color("7a6a52"))
	_fill(im, 8, 13, 6, 8, Color("6a5a44"))
	return _tex(im)

# ---------------------------------------------------------------- 掌机
const CON_COLS := 10
const CON_ROWS := 20
const CON_CELL := 8
const CON_FALL := 0.55
const CON_SOFT := 0.07
const CON_REPEAT := 0.11
const CON_COLORS := [
	Color(0.80, 0.72, 0.62), Color(0.70, 0.76, 0.70), Color(0.78, 0.70, 0.74),
	Color(0.72, 0.74, 0.80), Color(0.84, 0.80, 0.66), Color(0.68, 0.74, 0.76),
	Color(0.78, 0.74, 0.78),
]
const CON_SHAPES := [
	{"size": 4, "cells": [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]},
	{"size": 3, "cells": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]},
	{"size": 3, "cells": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
	{"size": 3, "cells": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"size": 3, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)]},
	{"size": 3, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
	{"size": 3, "cells": [Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
]

func _con_rot_cells(shape: int, rot: int) -> Array:
	var sz: int = CON_SHAPES[shape]["size"]
	var out := []
	for cell in CON_SHAPES[shape]["cells"]:
		var v: Vector2i = cell
		for i in range(rot % 4):
			v = Vector2i(sz - 1 - v.y, v.x)
		out.append(v)
	return out

func _con_cells(p: Dictionary, rot: int = -1) -> Array:
	var r: int = int(p["rot"]) if rot < 0 else rot
	return _con_rot_cells(int(p["shape"]), r)

func _con_collides(p: Dictionary, rot: int = -1) -> bool:
	for cell in _con_cells(p, rot):
		var x: int = int(p["x"]) + cell.x
		var y: int = int(p["y"]) + cell.y
		if x < 0 or x >= CON_COLS or y >= CON_ROWS:
			return true
		if y >= 0 and int(con_board[y][x]) != 0:
			return true
	return false

func _con_spawn() -> void:
	con_piece = {"shape": con_next, "x": 3, "y": 0, "rot": 0}
	con_next = randi_range(0, CON_SHAPES.size() - 1)
	if _con_collides(con_piece):
		for r in range(CON_ROWS):
			for c in range(CON_COLS):
				con_board[r][c] = 0
		con_flash = 0.45

func _con_reset() -> void:
	con_board = []
	for r in range(CON_ROWS):
		var row := []
		for c in range(CON_COLS):
			row.append(0)
		con_board.append(row)
	con_score = 0
	con_lines = 0
	con_fall_t = 0.0
	con_flash = 0.0
	con_next = randi_range(0, CON_SHAPES.size() - 1)
	_con_spawn()

func _con_lock() -> void:
	for cell in _con_cells(con_piece):
		var y: int = int(con_piece["y"]) + cell.y
		var x: int = int(con_piece["x"]) + cell.x
		if y >= 0 and y < CON_ROWS and x >= 0 and x < CON_COLS:
			con_board[y][x] = int(con_piece["shape"]) + 1
	_con_clear()
	_con_spawn()
	con_fall_t = 0.0

func _con_clear() -> void:
	var full := []
	for r in range(CON_ROWS):
		var ok := true
		for c in range(CON_COLS):
			if int(con_board[r][c]) == 0:
				ok = false
				break
		if ok:
			full.append(r)
	for r in full:
		con_board.remove_at(r)
		var empty := []
		for c in range(CON_COLS):
			empty.append(0)
		con_board.insert(0, empty)
	var n := full.size()
	if n > 0:
		con_lines += n
		con_score += [0, 100, 300, 500, 800][mini(n, 4)]

func _con_step() -> bool:
	var t := con_piece.duplicate()
	t["y"] = int(t["y"]) + 1
	if _con_collides(t):
		_con_lock()
		return false
	con_piece = t
	return true

func _con_move(dx: int) -> void:
	var t := con_piece.duplicate()
	t["x"] = int(t["x"]) + dx
	if not _con_collides(t):
		con_piece = t

func _con_rotate() -> void:
	var nr := (int(con_piece["rot"]) + 1) % 4
	for kick in [0, -1, 1, -2, 2]:
		var t := con_piece.duplicate()
		t["rot"] = nr
		t["x"] = int(con_piece["x"]) + kick
		if not _con_collides(t):
			con_piece = t
			return

func _open_console() -> void:
	wife_click = 0
	if con_open:
		return
	if con_board.is_empty():
		_con_reset()
	con_open = true
	_can_move(false)
	if con_root == null:
		_build_console_ui()
	con_root.visible = true
	if warm_sprite != null:
		warm_sprite.visible = false
	for d in dust:
		d["sp"].visible = false
	_play_sfx("candle_out")
	_con_draw()

func _close_console() -> void:
	con_open = false
	con_soft = false
	con_repeat_dir = 0
	if con_root != null:
		con_root.visible = false
	if warm_sprite != null:
		warm_sprite.visible = true
	for d in dust:
		d["sp"].visible = true
	_can_move(true)
	_play_sfx("candle_out")

func _console_tick(delta: float) -> void:
	if con_flash > 0.0:
		con_flash = maxf(0.0, con_flash - delta)
	if con_repeat_dir != 0:
		con_repeat_t += delta
		if con_repeat_t >= CON_REPEAT:
			con_repeat_t = 0.0
			_con_move(con_repeat_dir)
	con_fall_t += delta
	var iv := CON_SOFT if con_soft else CON_FALL
	if con_fall_t >= iv:
		con_fall_t = 0.0
		_con_step()
	_con_draw()

func _console_input(event: InputEvent) -> void:
	var k: InputEventKey = event
	if k.pressed and not k.echo:
		match k.keycode:
			KEY_LEFT, KEY_A:
				_con_move(-1)
				con_repeat_dir = -1
				con_repeat_t = 0.0
			KEY_RIGHT, KEY_D:
				_con_move(1)
				con_repeat_dir = 1
				con_repeat_t = 0.0
			KEY_UP, KEY_W:
				_con_rotate()
			KEY_DOWN, KEY_S:
				con_soft = true
			KEY_SPACE:
				while _con_step():
					pass
			KEY_F, KEY_ESCAPE:
				_close_console()
	else:
		match k.keycode:
			KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
				con_repeat_dir = 0
			KEY_DOWN, KEY_S:
				con_soft = false
	get_viewport().set_input_as_handled()

func _build_console_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	con_root = Control.new()
	con_root.position = Vector2.ZERO
	con_root.size = Vector2(W, H)
	con_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	con_root.visible = false
	layer.add_child(con_root)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.04, 0.90)
	dim.position = Vector2.ZERO
	dim.size = Vector2(W, H)
	con_root.add_child(dim)

	var shell := ColorRect.new()
	shell.color = Color("cfc7b2")
	shell.position = Vector2(238, 70)
	shell.size = Vector2(164, 212)
	con_root.add_child(shell)
	var rim := ColorRect.new()
	rim.color = Color("8a8272")
	rim.position = Vector2(238, 70)
	rim.size = Vector2(164, 2)
	con_root.add_child(rim)
	var rim2 := ColorRect.new()
	rim2.color = Color("b3ab98")
	rim2.position = Vector2(238, 280)
	rim2.size = Vector2(164, 2)
	con_root.add_child(rim2)

	var scr := ColorRect.new()
	scr.color = Color("111a15")
	scr.position = Vector2(250, 82)
	scr.size = Vector2(80, 160)
	con_root.add_child(scr)

	con_img = _img(CON_COLS, CON_ROWS)
	con_tex = ImageTexture.create_from_image(con_img)
	con_rect = TextureRect.new()
	con_rect.texture = con_tex
	con_rect.position = Vector2(250, 82)
	con_rect.size = Vector2(80, 160)
	con_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	con_rect.stretch_mode = TextureRect.STRETCH_SCALE
	con_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	con_root.add_child(con_rect)

	var title := Label.new()
	title.text = "掌机"
	title.position = Vector2(250, 52)
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color("d8c49a"))
	con_root.add_child(title)

	con_score_label = Label.new()
	con_score_label.position = Vector2(338, 86)
	con_score_label.size = Vector2(60, 90)
	con_score_label.add_theme_font_size_override("font_size", 9)
	con_score_label.add_theme_color_override("font_color", Color("3b352c"))
	con_root.add_child(con_score_label)

	con_hint = Label.new()
	con_hint.text = "← → 移动　↑ 旋转　↓ 加速　空格 落下　F 关机"
	con_hint.position = Vector2(196, 296)
	con_hint.add_theme_font_size_override("font_size", 8)
	con_hint.add_theme_color_override("font_color", Color("8a8272"))
	con_root.add_child(con_hint)

func _con_draw() -> void:
	if con_img == null:
		return
	var bg := Color(0.07, 0.10, 0.09, 1.0)
	for y in range(CON_ROWS):
		for x in range(CON_COLS):
			con_img.set_pixel(x, y, bg)
	if con_flash > 0.0:
		var f := clampf(con_flash / 0.45, 0.0, 1.0)
		for y in range(CON_ROWS):
			for x in range(CON_COLS):
				con_img.set_pixel(x, y, bg.lerp(Color(0.75, 0.78, 0.72), f * 0.8))
	for y in range(CON_ROWS):
		for x in range(CON_COLS):
			var v := int(con_board[y][x])
			if v > 0:
				con_img.set_pixel(x, y, CON_COLORS[(v - 1) % CON_COLORS.size()])
	if not con_piece.is_empty():
		var col: Color = CON_COLORS[int(con_piece["shape"]) % CON_COLORS.size()]
		for cell in _con_cells(con_piece):
			var x: int = int(con_piece["x"]) + cell.x
			var y: int = int(con_piece["y"]) + cell.y
			if x >= 0 and x < CON_COLS and y >= 0 and y < CON_ROWS:
				con_img.set_pixel(x, y, col)
	con_tex.update(con_img)
	if con_score_label != null:
		con_score_label.text = "分数 %d
消行 %d

下一个
" % [con_score, con_lines]

func _make_figure() -> Texture2D:
	# 无尽楼梯里的神秘人：有出图就用，没有才回落到程序像
	# 身形模糊：先降采样再拉回，得到一圈软边，不画脸
	var camp := _try_tex("res://art/mystery_campfire.png")
	if camp != null:
		return camp
	var art := _try_tex("res://art/mystery_stand.png")
	if art != null:
		var img := art.get_image()
		if img != null:
			img.clear_mipmaps()
			var w0 := img.get_width()
			var h0 := img.get_height()
			img.resize(maxi(8, w0 / 2), maxi(8, h0 / 2), Image.INTERPOLATE_BILINEAR)
			img.resize(w0, h0, Image.INTERPOLATE_BILINEAR)
			return ImageTexture.create_from_image(img)
		return art
	var im := _img(20, 36)
	var body := Color("6c6f7a")
	_fill(im, 6, 6, 8, 20, body)
	_fill(im, 5, 8, 10, 4, body)
	_fill(im, 7, 1, 6, 6, body.lightened(0.08))
	_fill(im, 3, 26, 5, 7, body.darkened(0.15))
	_fill(im, 12, 26, 5, 7, body.darkened(0.15))
	return _tex(im)

func _title_flash() -> void:
	var l := Label.new()
	l.text = "—— " + room_title + " ——"
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color("e8e0cc"))
	l.position = Vector2(W / 2.0 - 42, 44)
	l.modulate.a = 0.0
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.25)
	tw.tween_interval(0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- 玩家
func _create_player() -> void:
	player_shadow = Sprite2D.new()
	player_shadow.texture = t_shadow
	player_shadow.centered = false
	player = Sprite2D.new()
	player.texture = t_front_idle
	player.centered = false
	ysort.add_child(player_shadow)
	ysort.add_child(player)

# ---- 外部四向图（即梦出的图丢进 art/ 就生效）----
# 命名：player_front_idle / player_front_a / player_front_b，另加 back / left / right
# 建议 24x40 或任意尺寸（会最近邻缩到 24x40），背景必须纯品红或纯绿
func _fit_cell(t: Texture2D) -> Texture2D:
	var img := t.get_image()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != 24 or img.get_height() != 40:
		img.resize(24, 40, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)

func _load_dir_frames() -> void:
	for d in ["front", "back", "left", "right"]:
		var arr := []
		var idle: Texture2D = _try_tex("res://art/player_%s_idle.png" % d)
		if idle == null:
			continue
		var base := _fit_cell(idle)
		arr.append(base)
		for f in ["a", "b", "c"]:
			var t: Texture2D = _try_tex("res://art/player_%s_%s.png" % [d, f])
			if t == null and f == "c":
				continue
			arr.append(_fit_cell(t) if t != null else base)
		dir_tex[d] = arr
	if not dir_tex.is_empty():
		print("[player] 使用外部四向图：", dir_tex.keys())

# 走路帧：有 c 帧就用 a-b-c-b 的四拍，否则 a-b-a-b
func _walk_frame(i: int) -> int:
	var seq := [1, 2, 1, 2]
	var key := "front"
	if p_dir == "up":
		key = "back"
	elif p_dir == "left":
		key = "left"
	elif p_dir == "right":
		key = "right"
	if not WALK_USE_STRIDE:
		return 0
	if dir_tex.has(key) and (dir_tex[key] as Array).size() >= 4:
		# 用 idle 当中段过渡：a - idle - c - idle，比 a-b-c-b 稳得多
		seq = [1, 2, 3, 2]
	return seq[i % 4]

## 雾街类房间按 y 做透视缩放：越靠灭点越小
func _street_room() -> bool:
	return room == R.STREET or room == R.FOG


func _street_walk_half(y: float) -> float:
	# 楼体内缘：楼体摆在 vpx ± (26 + 300r)、脚线 y = vpy + 206r 上，
	# 所以墙的位置随纵深收窄；留 6px 让人贴着墙走也不会插进墙里
	var r: float = clampf((y - float(VP_Y)) / 206.0, 0.0, 1.5)
	return 26.0 + 300.0 * r - 6.0


func _street_scale(y: float) -> float:
	var t := clampf((y - VP_Y - 6.0) / (ST_NEAR_Y - VP_Y - 6.0), 0.0, 1.0)
	return lerpf(ST_SCALE_FAR, ST_SCALE_NEAR, pow(t, 0.85))


func _update_player_sprite() -> void:
	if eli_spr != null and is_instance_valid(eli_spr) and _street_room():
		var es := _street_scale(eli_foot.y)
		eli_spr.scale = Vector2(es, es)
		eli_spr.position = eli_foot
		eli_spr.offset = Vector2(0, -ELI_SPR_H * es)
	var key := "front"
	if p_dir == "up":
		key = "back"
	elif p_dir == "left":
		key = "left"
	elif p_dir == "right":
		key = "right"
	if dir_tex.has(key):
		var arr: Array = dir_tex[key]
		player.texture = arr[clampi(p_frame, 0, arr.size() - 1)]
		player.flip_h = false
		# 过渡帧（四拍循环里的 b）整体上浮 1px —— 身体在最高点，脚离地
		var bob2 := 1.0 if (WALK_USE_STRIDE and p_frame == 2) else 0.0
		var ps := _street_scale(p_pos.y) if _street_room() else 1.0
		player.scale = Vector2(ps, ps)
		player.position = p_pos - Vector2(12.0 * ps, (39.0 + bob2) * ps)
		player_shadow.scale = Vector2(ps, ps)
		player_shadow.position = p_pos - Vector2(12.0 * ps, 4.0 * ps)
		return
	var side := p_dir == "left" or p_dir == "right"
	var tex: Texture2D
	if p_frame == 0:
		tex = t_side_idle if side else t_front_idle
	elif p_frame == 2:
		tex = t_side_walk2 if side else t_front_walk2
	else:
		tex = t_side_walk if side else t_front_walk
	player.texture = tex
	player.flip_h = (p_dir == "right")
	# 迈步那一帧整体上挑 1px，脚底下沉 1px —— 廉价但有效的"起伏"
	var bob := 1.0 if p_frame == 2 else 0.0
	var ps2 := _street_scale(p_pos.y) if _street_room() else 1.0
	player.scale = Vector2(ps2, ps2)
	player.position = p_pos - Vector2(12.0 * ps2, (39.0 + bob) * ps2)
	player_shadow.scale = Vector2(ps2, ps2)
	player_shadow.position = p_pos - Vector2(12.0 * ps2, 4.0 * ps2)
	player.modulate = Color(1, 1, 1) if p_dir != "up" else Color(0.86, 0.87, 0.92)

# ---------------------------------------------------------------- 流程
## 窗口按屏幕尺寸自适应：默认占屏幕 88%，居中；F11 切全屏
func _fit_window() -> void:
	var root := get_tree().root
	var sid := DisplayServer.window_get_current_screen()
	var scr := DisplayServer.screen_get_size(sid)
	var sc := minf(float(scr.x) * 0.88 / float(W), float(scr.y) * 0.88 / float(H))
	sc = clampf(floorf(sc), 1.0, 4.0)   # 整数倍缩放，像素才等宽
	var sz := Vector2i(int(W * sc), int(H * sc))
	root.size = sz
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(Vector2i((scr.x - sz.x) / 2, (scr.y - sz.y) / 2))

func _toggle_fullscreen() -> void:
	var root := get_tree().root
	if root.mode == Window.MODE_FULLSCREEN:
		root.mode = Window.MODE_WINDOWED
		_fit_window()
	else:
		root.mode = Window.MODE_FULLSCREEN

func _ready() -> void:
	var win := get_tree().root
	win.content_scale_size = Vector2i(W, H)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_fit_window()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	t_front_idle = _art(FRONT, 0)
	t_front_walk = _art_front(FRONT, 1)
	t_front_walk2 = _art_front(FRONT, 2)
	t_side_idle = _art_side(SIDE, 0)
	t_side_walk = _art_side(SIDE, 1)
	t_side_walk2 = _art_side(SIDE, 2)
	t_shadow = _make_shadow()

	cam = Camera2D.new()
	cam.enabled = false
	add_child(cam)
	_setup_warm()
	_load_save()
	_load_dir_frames()
	_build_ui()
	_build_pause()
	_build_story_icons()
	_update_hud()
	_update_objective()
	_setup_audio()
	_build()
	title_pending = true
	_show_title()
	if title_pending:
		return
func _build_story_icons() -> void:
	## 右上角五尊蜡像小图标：每凝视一尊亮一尊。不高亮、不弹窗、不感叹号。
	var kinds := ["parents", "wife", "child", "teacher", "self"]
	for k in kinds:
		var tr := TextureRect.new()
		tr.texture = _make_statue(k)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.modulate = Color(1, 1, 1, 0.18)
		ui_layer.add_child(tr)
		story_icons[k] = tr
	_layout_story_icons()

func _layout_story_icons() -> void:
	var kinds := ["parents", "wife", "child", "teacher", "self"]
	var x := 632
	for k in kinds:
		var tr: TextureRect = story_icons[k]
		tr.size = Vector2(16, 24)
		tr.position = Vector2(x - 16, 8)
		x -= 20

func _refresh_story_icons() -> void:
	for k in story_icons.keys():
		var tr: TextureRect = story_icons[k]
		tr.modulate = Color(1, 1, 1, 1.0) if stared.has(k) else Color(1, 1, 1, 0.18)

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui_root = ui
	ui_layer = ui
	add_child(ui)

	hud = Label.new()
	hud.position = Vector2(10, 6)
	hud.add_theme_font_size_override("font_size", 8)
	hud.add_theme_color_override("font_color", Color("6e6c63"))
	ui.add_child(hud)
	var obj := Label.new()
	obj.position = Vector2(10, 17)
	obj.add_theme_font_size_override("font_size", 8)
	obj.add_theme_color_override("font_color", Color("8a7a52"))
	ui.add_child(obj)
	obj_lbl = obj

	prompt = Label.new()
	prompt.add_theme_font_size_override("font_size", 8)
	prompt.add_theme_color_override("font_color", Color("e8dcc0"))
	prompt.position = Vector2(300, 34)
	prompt.visible = false
	ui.add_child(prompt)

	# 伊莱新段提示（非阻塞，自动淡出）
	eli_note = Label.new()
	eli_note.size = Vector2(460, 34)
	eli_note.position = Vector2(90, 252)
	eli_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eli_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eli_note.add_theme_font_size_override("font_size", 8)
	eli_note.add_theme_color_override("font_color", Color(0.86, 0.82, 0.70))
	eli_note.modulate.a = 0.0
	eli_note.visible = false
	ui.add_child(eli_note)

	# 可选 CG 层（art/cg_*.png / art/gaze_*.png 存在就显示）
	cg = TextureRect.new()
	cg.position = Vector2.ZERO
	cg.size = Vector2(W, H)
	cg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	cg.visible = false
	cg.modulate.a = 1.0
	ui.add_child(cg)

	# 浅色纸面对话框（参考"县城独游"那种：立绘压在框的左缘上）
	dlg = Panel.new()
	dlg.position = Vector2(150, 286)
	dlg.size = Vector2(478, 66)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.91, 0.86, 0.95)
	sb.border_color = Color(0.40, 0.36, 0.29)
	sb.set_border_width_all(1)
	dlg.add_theme_stylebox_override("panel", sb)
	dlg.visible = false
	ui.add_child(dlg)

	dlg_label = Label.new()
	dlg_label.position = Vector2(84, 18)
	dlg_label.size = Vector2(382, 42)
	dlg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_label.add_theme_font_size_override("font_size", 10)
	dlg_label.add_theme_color_override("font_color", Color(0.14, 0.13, 0.15))
	dlg.add_child(dlg_label)

	speaker_label = Label.new()
	speaker_label.position = Vector2(238, 272)
	speaker_label.add_theme_font_size_override("font_size", 9)
	speaker_label.add_theme_color_override("font_color", Color("d8c49a"))
	speaker_label.visible = false
	ui.add_child(speaker_label)

	# 立绘：贴左下角，底边被屏幕裁掉，压在对话框左缘之上
	portrait = TextureRect.new()
	portrait.position = Vector2(0, 120)
	portrait.size = Vector2(226, 240)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.visible = false
	ui.add_child(portrait)
	_load_portrait()

	# ---- 选项菜单 ----
	menu_root = Control.new()
	menu_root.size = Vector2(W, H)
	menu_root.visible = false
	menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(menu_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.035, 0.45)
	dim.size = Vector2(W, H)
	menu_root.add_child(dim)

	menu_panel = Panel.new()
	menu_panel.position = Vector2(70, 96)
	menu_panel.size = Vector2(500, 168)
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.07, 0.08, 0.10, 0.96)
	msb.border_color = Color(0.42, 0.38, 0.30)
	msb.set_border_width_all(1)
	menu_panel.add_theme_stylebox_override("panel", msb)
	menu_root.add_child(menu_panel)

	menu_title = Label.new()
	menu_title.position = Vector2(14, 10)
	menu_title.size = Vector2(472, 56)
	menu_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_title.add_theme_font_size_override("font_size", 10)
	menu_title.add_theme_color_override("font_color", Color("efe6d2"))
	menu_panel.add_child(menu_title)

	menu_box = VBoxContainer.new()
	menu_box.position = Vector2(100, 74)
	menu_box.size = Vector2(300, 84)
	menu_box.add_theme_constant_override("separation", 8)
	menu_panel.add_child(menu_box)

	# ---- 结局卡 ----
	card = ColorRect.new()
	card.color = Color(0.02, 0.022, 0.03, 0.97)
	card.size = Vector2(W, H)
	card.visible = false
	ui.add_child(card)
	card_title = Label.new()
	card_title.position = Vector2(0, 132)
	card_title.size = Vector2(W, 20)
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_title.add_theme_font_size_override("font_size", 13)
	card_title.add_theme_color_override("font_color", Color("e8dcc4"))
	card.add_child(card_title)
	card_body = Label.new()
	card_body.position = Vector2(0, 168)
	card_body.size = Vector2(W, 40)
	card_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_body.add_theme_font_size_override("font_size", 10)
	card_body.add_theme_color_override("font_color", Color("b9b2a2"))
	card.add_child(card_body)
	card_hint = Label.new()
	card_hint.position = Vector2(0, 220)
	card_hint.size = Vector2(W, 20)
	card_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_hint.add_theme_font_size_override("font_size", 9)
	card_hint.add_theme_color_override("font_color", Color("8d8778"))
	card.add_child(card_hint)

	# 遗物说明卡：像展柜里那张打了字的硬纸片
	relic_root = Control.new()
	relic_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	relic_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	relic_root.visible = false
	ui.add_child(relic_root)
	var rp := Panel.new()
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("121116")
	rsb.border_color = Color("6d6250")
	rsb.set_border_width_all(1)
	rp.add_theme_stylebox_override("panel", rsb)
	rp.position = Vector2(104, 56)
	rp.size = Vector2(432, 244)
	rp.mouse_filter = Control.MOUSE_FILTER_STOP
	relic_root.add_child(rp)
	relic_no = Label.new()
	relic_no.position = Vector2(18, 12)
	relic_no.size = Vector2(396, 14)
	relic_no.add_theme_font_size_override("font_size", 9)
	relic_no.add_theme_color_override("font_color", Color("8d8574"))
	rp.add_child(relic_no)
	relic_title = Label.new()
	relic_title.position = Vector2(18, 28)
	relic_title.size = Vector2(396, 20)
	relic_title.add_theme_font_size_override("font_size", 13)
	relic_title.add_theme_color_override("font_color", Color("e8dfc8"))
	rp.add_child(relic_title)
	relic_meta = Label.new()
	relic_meta.position = Vector2(18, 52)
	relic_meta.size = Vector2(396, 14)
	relic_meta.add_theme_font_size_override("font_size", 9)
	relic_meta.add_theme_color_override("font_color", Color("7f7666"))
	rp.add_child(relic_meta)
	var r_line := ColorRect.new()
	r_line.color = Color("403a30")
	r_line.position = Vector2(18, 70)
	r_line.size = Vector2(396, 1)
	rp.add_child(r_line)
	relic_body = Label.new()
	relic_body.position = Vector2(18, 82)
	relic_body.size = Vector2(398, 132)
	relic_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relic_body.add_theme_font_size_override("font_size", 10)
	relic_body.add_theme_color_override("font_color", Color("cfc6b2"))
	relic_body.add_theme_constant_override("line_spacing", 5)
	rp.add_child(relic_body)
	var r_hint := Label.new()
	r_hint.position = Vector2(18, 218)
	r_hint.size = Vector2(396, 14)
	r_hint.text = "[F] / [Esc] 收起"
	r_hint.add_theme_font_size_override("font_size", 8)
	r_hint.add_theme_color_override("font_color", Color("7d7568"))
	rp.add_child(r_hint)

	var vin := ColorRect.new()
	vin.color = Color(1, 1, 1, 1)
	vin.size = Vector2(W, H)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float d = length(uv * vec2(1.35, 1.0));
	float a = smoothstep(0.30, 0.82, d);
	COLOR = vec4(0.02, 0.025, 0.035, a * 0.85);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	vin.material = mat
	vin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(vin)

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.size = Vector2(W, H)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)

func _can_move(v: bool) -> void:
	can_move = v

func _setup_warm() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	warm_rect = ColorRect.new()
	warm_rect.color = Color(1.0, 0.78, 0.48, 0.0)
	warm_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	warm_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(warm_rect)
	# 壁炉为中心的暖光池（加法）
	warm_sprite = Sprite2D.new()
	warm_sprite.texture = _glow(512, Color(1.0, 0.66, 0.30), 0.55)
	warm_sprite.position = Vector2(360, 168)
	warm_sprite.scale = Vector2(2.0, 1.3)
	warm_sprite.modulate = Color(1, 1, 1, 0.0)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	warm_sprite.material = mat
	layer.add_child(warm_sprite)

func _process(delta: float) -> void:

	if intro_pending and not eli_intro and not dlg.visible and not fading and not cg.visible \
		and p_pos.y < 178.0:
		intro_pending = false
		eli_intro = true
		eli_waiting = true
		_set_eli_sulk(true)
		_say([{"speaker": "伊莱", "mood": "neutral", "text": "「嗨，塞缪尔。」"},
			{"text": "（你在想别的事。那一声从耳边擦过去，什么也没留下。）"},
			{"text": "（你没有回头。他也没有再叫第二声——灯下那道影子偏了偏，像是把嘴闭上了。）"},
			{"text": "（伊莱。读博那几年，你们在同一个课题组，用同一间办公室，连导师都是同一个。）"},
			{"text": "（塞缪尔——他从前才这么叫你。毕业之后就没再见过；他站在灯下，看着你这边，眼神不太高兴。）"}])
		_save_state()
		return
	if eli_waiting and not dlg.visible and not fading and not cg.visible and eli_foot != Vector2.ZERO \
		and p_pos.distance_to(eli_foot) < 58.0:
		eli_waiting = false
		_set_eli_sulk(false)
		var meet: Array = [{"text": "（你抬起头，才发现他一直在看你。）"},
			{"speaker": "伊莱", "mood": "neutral", "text": "「……」"},
			{"speaker": "伊莱", "mood": "annoyed", "text": "「嗨。」"},
			{"text": "（只是一声「嗨」。名字被他收了回去。）"},
			{"text": "（他把眉毛放了下来，抬了抬下巴，声音也换了调子——只是那点不高兴还挂在眼尾，没退干净。）"}]
		# 接着把门口那五句里剩下的四句续上（「好久不见」已经在前面说过，不重复）
		var gate_lines: Array = SceneData.ELI_DIALOGS["gate"]
		for gi in range(1, gate_lines.size()):
			var gl: Dictionary = gate_lines[gi]
			meet.append({"text": gl["text"], "speaker": gl["speaker"], "mood": gl["mood"]})
		eli_seen["gate"] = true
		_save_state()
		_say(meet)
		return
	if mem_narrate and not dlg.visible and not fading:
		mem_narrate = false
		_say([{"text": "这间屋子没有风，没有夜。永远美好，永恒不变。"},
			{"text": "（暖得像被人替你记住了一样。你可以一直待在这里，永远不必出去。）"}])
		return
	_update_idle_hint(delta)
	if room == R.HALL:
		_update_void(delta)
	if myst_glow != null and is_instance_valid(myst_glow):
		var fk := 0.5 + 0.5 * sin(_pulse_t * 9.0)
		var fk2 := 0.5 + 0.5 * sin(_pulse_t * 13.7 + 1.3)
		myst_glow.modulate = Color(1, 1, 1, 0.20 + 0.12 * fk2)
		myst_glow.scale = Vector2.ONE * (0.94 + 0.10 * fk)
	if fairy_glow != null:
		fairy_t += delta
		var k := 0.5 + 0.5 * sin(fairy_t * 1.7)
		fairy_glow.modulate = Color(1, 1, 1, 0.30 + 0.18 * k)
		fairy_glow.scale = Vector2.ONE * (0.96 + 0.06 * k)
	_update_wax(delta)
	_update_fire(delta)
	_refresh_nodes()
	_pulse_t += delta
	var mi := 0
	for m in node_marks:
		if m["glow"] != null and m["glow"].visible:
			m["glow"].modulate = Color(1, 1, 1, 0.12 + 0.09 * (0.5 + 0.5 * sin(_pulse_t * 1.8 + float(mi) * 1.1)))
		mi += 1
	# 自愈：淡入淡出卡住
	if fading:
		_fade_watch += delta
		if _fade_watch > 2.0:
			_fade_watch = 0.0
			fading = false
			if fade != null:
				fade.color.a = 0.0
			_can_move(true)
	else:
		_fade_watch = 0.0
	# 自愈：什么都没开却不能动
	if not can_move and not fading and dlg != null and not dlg.visible \
			and menu_root != null and not menu_root.visible \
			and card != null and not card.visible:
		_can_move(true)
	if room == R.MEMORY and dust.size() > 0:
		_update_dust(delta)
	if warm_rect != null:
		var target := 0.05 if room == R.MEMORY else 0.0
		warm_amt = lerpf(warm_amt, target, clampf(delta * 2.5, 0.0, 1.0))
		_warm_t += delta
		var fl := 0.86 + 0.14 * sin(_warm_t * 2.1) * sin(_warm_t * 5.7 + 1.3)
		warm_rect.color = Color(1.0, 0.80, 0.52, warm_amt)
		if warm_sprite != null:
			var tgt2 := 0.46 if room == R.MEMORY else 0.0
			warm_sprite.modulate = Color(1.0, 0.68, 0.40, lerpf(warm_sprite.modulate.a, tgt2, clampf(delta * 2.5, 0.0, 1.0)) * fl)
	if con_open:
		_console_tick(delta)
		return
	if room == R.STAIR and shaft_rect != null and is_instance_valid(shaft_rect):
		_update_shaft(delta)
	if wife_click > 0 and p_pos.distance_to(wife_pos) > 64:
		wife_click = 0
	if room == R.STAIRSIDE:
		_process_side(delta)
		return
	if not can_move or fading:
		return

	var dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		dir.x -= 1
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		dir.x += 1
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		dir.y -= 1
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		dir.y += 1
	dir = dir.normalized()

	if dir.length() > 0.01:
		_foot_t += delta
		if _foot_t >= 0.36:
			_foot_t = 0.0
			_play_sfx("footstep")
		frame_t += delta
		if frame_t >= 0.13:
			frame_t = 0.0
			walk_i = (walk_i + 1) % 4
			p_frame = _walk_frame(walk_i) if absf(dir.x) > 0.01 or absf(dir.y) > 0.01 else 0
		if absf(dir.x) > absf(dir.y):
			p_dir = "right" if dir.x > 0 else "left"
		else:
			p_dir = "down" if dir.y > 0 else "up"
		p_pos = _move_ok(p_pos, p_pos + dir * 62.0 * delta)
	else:
		p_frame = 0

	_update_player_sprite()
	_update_prompt()

func _objective_text() -> String:
	match obj_stage:
		0: return "目标：找到女儿"
		1: return "目标：门后面有东西"
		2: return "目标：带她出去"
		_: return ""


func _update_objective() -> void:
	if obj_lbl == null:
		return
	var t := _objective_text()
	obj_lbl.text = t
	obj_lbl.visible = t != ""


func _update_prompt() -> void:
	if dlg.visible or menu_root.visible or card.visible:
		prompt.visible = false
		return
	var nd := _near_node()
	var dr := _near_door()
	if nd != "":
		prompt.text = "[F] 走近"
		prompt.position = Vector2(p_pos.x - 14, p_pos.y - 44)
		prompt.visible = true
	elif not dr.is_empty():
		prompt.text = "[F] 推门" if not dr.get("locked", false) else "[F] 试着开门"
		prompt.position = Vector2(dr["rect"].position.x - 4, 34)
		prompt.visible = true
	elif _near_statue() == "shop_keeper":
		prompt.text = "[F] 搭话"
		prompt.position = Vector2(p_pos.x - 20, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "shop_case":
		prompt.text = "[F] 看玻璃柜"
		prompt.position = Vector2(p_pos.x - 30, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "shop_shelf":
		prompt.text = "[F] 看架子"
		prompt.position = Vector2(p_pos.x - 24, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "warm_wife":
		prompt.text = "[F] 和她说话"
		prompt.position = Vector2(p_pos.x - 30, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "warm_child":
		prompt.text = "[F] 叫住女儿"
		prompt.position = Vector2(p_pos.x - 30, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "warm_window":
		prompt.text = "[F] 看窗外"
		prompt.position = Vector2(p_pos.x - 24, 46)
		prompt.visible = true
	elif _near_mystery():
		prompt.text = "[F] 听他呢喃"
		prompt.position = Vector2(myst_foot.x - 78, myst_foot.y - 34)
		prompt.visible = true
	elif _near_statue() == "fog_door":
		prompt.text = "[F] 推开那扇门"
		prompt.position = Vector2(262, 96)
		prompt.visible = true
	elif has_back and p_pos.y > _back_exit_y() and _near_statue_close() == "":
		prompt.text = "[F] 原路返回"
		prompt.position = Vector2(292, 300)
		prompt.visible = true
	elif _near_relic() != "":
		prompt.text = "[F] 看说明卡"
		prompt.position = Vector2(p_pos.x - 26, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "console":
		prompt.text = "[F] 打开掌机"
		prompt.position = Vector2(p_pos.x - 20, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() == "eli":
		prompt.text = "[F] 搭话"
		prompt.position = Vector2(p_pos.x - 14, p_pos.y - 44)
		prompt.visible = true
	elif _near_statue() != "":
		prompt.text = "[F] 凝视"
		prompt.position = Vector2(p_pos.x - 14, p_pos.y - 44)
		prompt.visible = true
	else:
		prompt.visible = false
func _make_eli() -> Texture2D:
	# 雾街/浅层雾里他侧身站着；其余房间用正面像
	if _street_room():
		var side := _try_tex("res://art/eli_side.png")
		if side != null:
			return side

	## 有 Q 版出图就直接用，缺图回落到程序画的那版
	var _eli := _try_tex2("res://art/eli_stand.png")
	if _eli != null:
		return _eli
	## 伊莱：深棕卷发、浅色学术衬衫、恒定温和微笑（按出图定稿，不画眼镜）
	var im := _img(24, 40)
	var skin := Color("ddd6c8")
	var hair := Color("6a6358")
	var hair2 := Color("7d7568")
	var shirt := Color("eceae4")
	var shirt2 := Color("d8d5cd")
	var pants := Color("3c414c")
	var shoe := Color("1c1d21")
	var ink := Color("26262a")
	# 头发
	_fill(im, 7, 1, 11, 2, hair)
	_fill(im, 6, 3, 13, 3, hair)
	_fill(im, 6, 3, 2, 7, hair)
	_fill(im, 17, 3, 2, 7, hair)
	_fill(im, 7, 2, 4, 2, hair2)
	_fill(im, 13, 1, 3, 2, hair2)
	# 脸
	_fill(im, 8, 6, 9, 8, skin)
	_fill(im, 8, 6, 1, 8, Color("cfc7b8"))
	_fill(im, 16, 6, 1, 8, Color("cfc7b8"))
	# 眼镜：按出图定稿去掉，只保留眼睛本身的深色
	_fill(im, 9, 10, 2, 2, Color("5a5a62"))
	_fill(im, 15, 10, 2, 2, Color("5a5a62"))
	# 恒定温和的微笑
	_fill(im, 11, 12, 3, 1, Color("8a6f63"))
	_fill(im, 10, 11, 1, 1, Color("8a6f63"))
	_fill(im, 14, 11, 1, 1, Color("8a6f63"))
	# 衬衫
	_fill(im, 6, 14, 13, 1, Color("b9b6ae"))       # 肩线
	_fill(im, 6, 15, 13, 9, shirt)
	_fill(im, 7, 15, 11, 1, shirt2)
	_fill(im, 11, 14, 3, 3, shirt2)                # 立领
	_fill(im, 8, 17, 1, 7, shirt2)                 # 前襟阴影
	_fill(im, 6, 19, 1, 4, shirt2)
	_fill(im, 18, 19, 1, 4, shirt2)
	# 手
	_fill(im, 6, 23, 2, 2, skin)
	_fill(im, 17, 23, 2, 2, skin)
	# 皮带 + 裤
	_fill(im, 7, 24, 11, 1, Color("4a4a52"))
	_fill(im, 8, 25, 9, 11, pants)
	_fill(im, 8, 25, 9, 1, Color("4b515c"))
	_fill(im, 11, 26, 1, 10, Color("333842"))
	# 鞋
	_fill(im, 8, 36, 4, 4, shoe)
	_fill(im, 13, 36, 4, 4, shoe)
	return _tex(im)


func _near_statue_close() -> String:
	if room == R.WARM:
		# 温馨屋下沿也有人物。提示能对话时，按 F 优先和人物说话。
		return _near_statue()
	## 比 _near_statue 更严：只认脚下 14px 内，避免和“走到下沿按 F 返回”抢
	var best := ""
	var bd := 14.0
	for it in interact:
		var dd := p_pos.distance_to(it["pos"])
		if dd < bd:
			bd = dd
			best = str(it["kind"])
	return best

func _near_statue() -> String:
	for it in interact:
		if p_pos.distance_to(it["pos"]) < 30:
			return str(it["kind"])
	return ""


func _back_exit_y() -> float:
	## 各房间“往回走就能出去”的下沿阈值：忆室是嵌在画框里的，可走区到 292 就到底了
	if room == R.MEMORY:
		return 284.0
	return 306.0

func _near_door() -> Dictionary:
	# 取最近的一扇：门挨得近时也只会选中脚下这一扇
	var best: Dictionary = {}
	var best_d := 1e9
	for d in door_list:
		var r: Rect2 = d["rect"]
		if not Rect2(r.position.x - 28, 128, 88, float(d.get("zone_h", 48))).has_point(p_pos):
			continue
		var dd := absf(p_pos.x - (r.position.x + r.size.x * 0.5))
		if dd < best_d:
			best_d = dd
			best = d
	return best

func _near_node() -> String:
	for m in node_marks:
		if int(m.get("room", -1)) != _story_room():
			continue
		var n: Dictionary = NODES[str(m["id"])]
		if not _node_open(n["pre"]):
			continue
		if p_pos.distance_to(m["pos"]) < 26:
			return str(m["id"])
	return ""

func _move_ok(from: Vector2, to: Vector2) -> Vector2:
	var res := from
	var nx := Vector2(to.x, from.y)
	if _free(nx):
		res.x = nx.x
	var ny := Vector2(res.x, to.y)
	if _free(ny):
		res.y = ny.y
	return res

func _free(p: Vector2) -> bool:
	if room == R.STAIRSIDE:
		return true
	if room == R.MEMORY:
		if p.x < MEM_BOX.position.x + 10 or p.x > MEM_BOX.position.x + MEM_BOX.size.x - 10:
			return false
		if p.y < MEM_BOX.position.y + 14 or p.y > MEM_BOX.position.y + MEM_BOX.size.y - 8:
			return false
	if p.x < 10 or p.x > W - 10:
		return false
	if _street_room() and p.y < VP_Y + 12.0:
		return false
	if _street_room() and absf(p.x - float(W) * 0.5) > _street_walk_half(p.y):
		return false
	if p.y < FLOOR_TOP + 6 or p.y > walk_bottom - 2:
		return false
	var feet := Rect2(p.x - 5, p.y - 4, 10, 4)
	for r in blocked:
		if r.intersects(feet):
			return false
	return true

func _input(event: InputEvent) -> void:
	# F11 / F9 放在 ?_input 最前面，避免被后续 handled 截断
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F9:
			_f9_confirm()
			get_viewport().set_input_as_handled()
			return
	# 菜单/暂停面板打开时，先把按键截下来：否则会被聚焦的 Button 当作 GUI 输入吃掉
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if pause_root != null and pause_root.visible:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_P:
			_close_pause()
			get_viewport().set_input_as_handled()
		return
	if menu_root.visible:
		if event.keycode == KEY_ESCAPE:
			menu_root.visible = false
			_can_move(true)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_UP or event.keycode == KEY_DOWN:
			var cnt := menu_box.get_child_count()
			if cnt > 0:
				menu_sel = posmod(menu_sel + (1 if event.keycode == KEY_DOWN else -1), cnt)
				menu_box.get_child(menu_sel).grab_focus()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
			if menu_sel >= 0 and menu_sel < menu_letters.size():
				_on_choice(menu_id, str(menu_letters[menu_sel]))
			get_viewport().set_input_as_handled()
			return
		if event.keycode >= KEY_A and event.keycode <= KEY_Z:
			var ch := String.chr(event.keycode)
			if menu_letters.has(ch):
				_on_choice(menu_id, ch)
				get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if con_open and event is InputEventKey:
		_console_input(event)
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if relic_open:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			_close_relic()
			get_viewport().set_input_as_handled()
			return
	if pause_root != null and pause_root.visible:
		if event.keycode == KEY_ESCAPE:
			_close_pause()
		return
	if video_player != null and is_instance_valid(video_player):
		video_skip = true
		return
	if event.keycode == KEY_P:
		if pause_root != null and pause_root.visible:
			_close_pause()
		else:
			_open_pause()
		return
	if event.keycode == KEY_M:
		_muted = not _muted
		if bgm != null:
			bgm.volume_db = -80.0 if _muted else BGM_DB
		if sfx != null:
			sfx.volume_db = -80.0 if _muted else SFX_DB
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_toggle_fullscreen()
		return
	if event.keycode == KEY_F9:
		if f9_down_at <= 0.0:
			f9_down_at = Time.get_ticks_msec()
		return
	if card.visible:
		if card_hint.text == "":
			card.visible = false
			_reset_run()
		return
	if menu_root.visible:
		if event.keycode == KEY_ESCAPE:
			menu_root.visible = false
			_can_move(true)
			return
		if event.keycode == KEY_UP or event.keycode == KEY_DOWN:
			var cnt := menu_box.get_child_count()
			if cnt > 0:
				menu_sel = posmod(menu_sel + (1 if event.keycode == KEY_DOWN else -1), cnt)
				menu_box.get_child(menu_sel).grab_focus()
			return
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
			if menu_sel >= 0 and menu_sel < menu_letters.size():
				_on_choice(menu_id, str(menu_letters[menu_sel]))
			return
		if event.keycode >= KEY_A and event.keycode <= KEY_Z:
			var ch := String.chr(event.keycode)
			if menu_letters.has(ch):
				_on_choice(menu_id, ch)
			return
		return
	match event.keycode:
		KEY_F:
			if dlg.visible:
				_next_line()
				return
			if _near_node() != "":
				_open_menu(_near_node())
				return
			var d := _near_door()
			if not d.is_empty():
				_use_door(d)
				return
			if has_back and p_pos.y > _back_exit_y() and _near_statue_close() == "":
				_go(back_to)
				return
			if _near_relic() != "":
				_open_relic(_near_relic())
				return
			if _near_mystery():
				_open_mystery()
				return
			if _near_statue() == "eli":
				_talk_eli()
				return
			if _near_statue() == "console":
				_open_console()
				return
			if room == R.SHOP and _near_statue() == "shop_keeper":
				_open_shop_menu()
				return
			if room == R.SHOP and _near_statue() in ["shop_case", "shop_shelf"]:
				_shop_look(_near_statue())
				return
			if room == R.WARM:
				match _near_statue():
					"warm_wife":
						_warm_wife()
						return
					"warm_child":
						_warm_child()
						return
					"warm_window":
						_warm_window()
						return
			var sk := _near_statue()
			if sk == "fog_door":
				fog_door_pending = true
				_say([{"text": "（雾里的门没有把手，你却一推就开了。）"},
					{"text": "门后是暖的。蜡的味道，比雾更近。"}])
				return
			if sk == "child" and room == R.WAX:
				_talk_daughter()
				return
			if sk == "wife" and not wife_sit_seen:
				_open_wife_choice()
				return
			if sk != "":
				_stare(sk)
				return
		KEY_SPACE, KEY_ENTER:
			if dlg.visible:
				_next_line()
		KEY_ESCAPE:
			if dlg.visible:
				_end_say()
			else:
				_open_pause()
		KEY_T:
			p_pos = Vector2(320, FLOOR_BOTTOM - 10)

func _use_door(d: Dictionary) -> void:
	wife_click = 0
	var rec := str(d.get("rec", ""))
	if d.get("stair", false):
		# 进楼梯：已敲过展厅的门 → I，否则 → E
		if not my_path.has("I") and not my_path.has("E"):
			_rec("I" if my_path.size() > 0 and my_path[my_path.size() - 1] == "D" else "E")
	elif rec != "" and d.get("locked", false):
		# 第一次摸上去只留下记号（D）；再推一次就开，避免卡死
		if not my_path.has("D"):
			_rec("D")
			_say([{"text": "展厅的门没有把手。你把手按上去，门里传来一声很轻的『还没有到时候』。"},
				{"text": "（门缝松了一点。再推一次试试。）"}])
			return
	elif rec != "":
		if not my_path.has(rec):
			_rec(rec)
	var to_stair := int(d["to"]) == int(R.STAIR)
	var to_shop := int(d["to"]) == int(R.SHOP)
	var from_room: int = room
	_go(d["to"])
	if from_room == int(R.OUT) and int(d["to"]) == int(R.HALL) and not hall_track_hint:
		hall_track_hint = true
		_say([{"text": "地砖上有两道还没干的水痕，一直通到右边那扇门。"},
			{"text": "门缝里透出一点光。她进去了。"}])
	if from_room == int(R.STAIR) and int(d["to"]) == int(R.WAX) and not wax_track_hint:
		wax_track_hint = true
		_say([{"text": "她的影子好像出去了，又好像走进了墙里。"},
			{"text": "（展厅里没有别的门。）"}])
	if to_shop and not shop_seen:
		shop_seen = true
		_save_state()
		_shop_first_visit()
	if to_stair:
		# 从大厅迈进无尽楼梯：来时的门在身后合上，然后就没了
		stair_door_gone = true
		_say([{"text": "你踏进来。身后的门在你背后合上，声音很轻。"},
			{"text": "回头看——只剩一面墙。没有门，也没有门框。"},
			{"text": "（往下只有台阶。数到第四十七级的时候，数字开始重复。）"}])
func _room_line() -> String:
	match room:
		R.OUT:
			return "雾很重。门缝里透出暖黄的光，空气是蜡的味道。"
		R.HALL:
			return "前台后面的登记簿摊开着，最后一行的墨还没干。"
		R.STAIR:
			return "台阶一级级沉进黑暗里。数到第四十七级的时候，数字开始重复。"
		R.WAX:
			return "满屋的蜡像没有脸。只有少数几尊，像在等你认出它。"
		R.MEMORY:
			return "外面的雨一直在下。屋里的钟停在很久以前，你记得这个钟摆的声音。"
		R.SHOP:
			return "柜台后面的人没有抬头。架子上每一件都标着价，唯独没有写名字。"
		_:
			return "雾里有别的东西也在走。你听见自己的脚步声，比自己的慢半拍。"

# ---------------------------------------------------------------- 立绘对话
const STATUE_SAY := {
	"parent": [
		{"speaker": "父 · 母", "mood": "angry", "text": "「我后悔生下了你。」"},
		{"text": "两张嘴同时开口，声音却只有一个。"},
	],
	"wife": [
		{"speaker": "妻", "mood": "sad", "text": "「我以嫁你为辱。」"},
		{"text": "她的裙摆垂到地上，像一滩化开的蜡。"},
	],
	"child": [
		{"speaker": "女", "mood": "fear", "text": "「我耻于有你这样的父亲。」"},
		{"text": "她还没有到你腰高，可她已经会恨了。"},
	],
	"teacher": [
		{"speaker": "老师", "mood": "broken", "text": "「众人皆厌，我以你为耻。」"},
		{"text": "手杖点在地上，没有声音。"},
	],
	"self": [
		{"speaker": "我", "mood": "neutral", "text": "「凡我所至，皆成辜负。」"},
		{"text": "他和你一模一样，只是不会呼吸。"},
	],
}

const RELIC_POS := {"ticket": Vector2(150, 258), "papers": Vector2(178, 256)}


func _prop_relic_ticket() -> Texture2D:
	# 一张没用掉的家庭票：米白卡纸 + 暗红钢印
	var im := _img(16, 10)
	_fill(im, 1, 1, 14, 8, Color("ddd2b8"))
	_fill(im, 1, 1, 14, 1, Color("f0e7d2"))
	_fill(im, 1, 8, 14, 1, Color("b6aa8e"))
	_fill(im, 2, 2, 1, 6, Color("b6aa8e"))
	_fill(im, 12, 3, 2, 2, Color("8e3230"))
	_fill(im, 4, 4, 6, 1, Color("9a8f76"))
	_fill(im, 4, 6, 4, 1, Color("9a8f76"))
	return _tex(im)


func _prop_relic_papers() -> Texture2D:
	# 三册退回来的抽印本 + 一页目录
	var im := _img(18, 11)
	_fill(im, 1, 3, 14, 8, Color("d8d2c4"))
	_fill(im, 3, 2, 14, 8, Color("e2dccd"))
	_fill(im, 5, 1, 12, 8, Color("ece6d6"))
	_fill(im, 5, 1, 12, 1, Color("f6f1e2"))
	_fill(im, 6, 9, 10, 1, Color("b9b1a0"))
	_fill(im, 8, 3, 7, 1, Color("9c9482"))
	_fill(im, 8, 5, 5, 1, Color("9c9482"))
	_fill(im, 15, 3, 2, 1, Color("6e3a2c"))
	return _tex(im)



# ---------------------------------------------------------------- 纪念品商店
# 参考图：维多利亚时代蜡像馆内的纪念品店 —— 深胡桃木书架、玻璃柜台、黄铜吊灯、
# 红帷幔包着的门洞、暗红地毯。店里不收钱，收的是「带得走又不想带走的东西」。
func _shopmix(im: Image, x: int, y: int, w: int, h: int, c: Color, a: float) -> void:
	for yy in range(max(0, y), min(im.get_height(), y + h)):
		for xx in range(max(0, x), min(im.get_width(), x + w)):
			var p := im.get_pixel(xx, yy)
			var na: float = p.a + (1.0 - p.a) * a * c.a
			im.set_pixel(xx, yy, Color(lerpf(p.r, c.r, a), lerpf(p.g, c.g, a), lerpf(p.b, c.b, a), na))


func _build_stairs_ruin() -> void:
	# 无尽楼梯：紫灰废墟、左侧无尽石阶、右侧瀑布（对齐参考图）
	room_title = "无尽楼梯"
	has_back = false
	_sprite(_make_stairs_bg(), Vector2.ZERO, -200)
	_sprite_px(_glow(300, Color(0.78, 0.80, 0.96), 0.10), Vector2(250, 70), -96)
	_sprite_px(_glow(150, Color(0.86, 0.90, 1.0), 0.16), Vector2(420, 190), -95)
	# 下行口：继续往下的路，一直都在
	_build_shaft()
	# 神秘人：蹲在右墙角，火堆在他和墙之间
	var fig := _sprite(_make_figure(), Vector2(548, 152), -18)
	fig.modulate = Color(1.0, 0.98, 1.0, 1.0)
	myst_foot = Vector2(548.0 + fig.texture.get_width() * 0.5, 152.0 + fig.texture.get_height())
	myst_glow = _sprite_px(_glow(80, Color(1.0, 0.64, 0.28), 0.42), myst_foot + Vector2(10, -8), -19)
	# 底部雾
	var mist := _img(W, 80)
	for i in range(80):
		var a2: float = 0.30 * pow(float(i) / 80.0, 1.4)
		_fill(mist, 0, i, W, 1, Color(0.58, 0.56, 0.72, a2))
	_sprite(mist, Vector2(0, 270), -30)
	p_pos = Vector2(320, 300)


func _make_stairs_bg() -> Texture2D:
	var im := _img(W, H)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	# 1) 雾色天光
	for y in range(H):
		var t := float(y) / float(H)
		_fill(im, 0, y, W, 1, Color("1d1826").lerp(Color("4e4560"), clampf(t * 1.7, 0.0, 1.0)))
	# 2) 远处的断柱与拱廊（很淡，只当背景）
	var plx := [322, 388, 446, 556]
	for i in range(plx.size()):
		var px: int = plx[i]
		var ph: int = [46, 64, 40, 54][i]
		_fill(im, px, 126 - ph, 5, ph, Color(0.30, 0.26, 0.39, 0.13))
		_fill(im, px, 126 - ph, 1, ph, Color(0.40, 0.36, 0.50, 0.12))
		# 柱头
		_fill(im, px - 1, 126 - ph, 7, 3, Color(0.34, 0.30, 0.43, 0.15))
		# 柱础
		_fill(im, px - 1, 122, 7, 4, Color(0.28, 0.24, 0.37, 0.14))
	# 3) 断塔
	_fill(im, 556, 14, 32, 50, Color(0.24, 0.20, 0.32, 0.38))
	_fill(im, 560, 20, 24, 12, Color(0.12, 0.10, 0.17, 0.34))
	# 4) 瀑布：水柱带轻微摆动，边上有散开的水丝
	for y in range(12, 132):
		var t2 := float(y - 12) / 120.0
		var ww: int = 8 + int(t2 * 14.0)
		var wob: int = int(round(sin(float(y) * 0.33) * 2.0))
		for k in range(ww):
			var edge: float = float(k) / float(maxi(1, ww - 1))
			var a: float = (0.14 + 0.32 * t2) * (0.55 + 0.45 * (1.0 - absf(edge - 0.5) * 2.0))
			if (k * 5 + y * 3) % 11 < 4:
				a += 0.16
			_shopmix(im, 484 + wob + k - ww / 2, y, 1, 1, Color(0.92, 0.95, 1.0), a * 0.74)
	# 水柱两侧散开的水丝
	for k in range(26):
		var sy2 := 20 + k * 4
		_shopmix(im, 478 - rng.randi_range(0, 6), sy2, 1, rng.randi_range(2, 6), Color(0.90, 0.93, 1.0), 0.16)
		_shopmix(im, 504 + rng.randi_range(0, 6), sy2 + 3, 1, rng.randi_range(2, 6), Color(0.90, 0.93, 1.0), 0.14)
	# 5) 左侧无尽石阶：一级级往上收，消失在画面外
	var n := 9
	var sw := 24
	var shh := 12
	for i in range(n):
		var sx: int = 226 - i * sw
		var sy: int = FLOOR_TOP - shh - i * shh
		var col: Color = Color("544a68").lerp(Color("3a3250"), float(i) / float(n))
		_fill(im, sx, sy, sw, i * shh + shh, col)
		# 踏面
		_fill(im, sx, sy, sw, 5, col.lightened(0.16))
		_fill(im, sx, sy, sw, 1, col.lightened(0.34))
		# 踢面阴影
		_fill(im, sx, sy + 5, sw, 2, col.darkened(0.45))
		# 台阶侧边
		_fill(im, sx, sy, 1, i * shh + shh, col.lightened(0.24))
		_fill(im, sx + sw - 1, sy, 1, i * shh + shh, col.darkened(0.35))
	# 栏杆柱
	for i in range(n):
		var px: int = 226 - i * sw + sw - 6
		var py: int = FLOOR_TOP - shh - i * shh
		var ry: int = FLOOR_TOP - 26 - int(round(float(226 - px) / float(sw) * float(shh)))
		_fill(im, px, ry, 3, py - ry, Color("7d7290"))
		_fill(im, px, ry, 1, py - ry, Color("948aab"))
		_fill(im, px + 2, ry, 1, py - ry, Color("4d4461"))
	# 连续扶手
	for x in range(8, 232):
		var ry2: int = FLOOR_TOP - 26 - int(round(float(226 - x) / float(sw) * float(shh)))
		_fill(im, x, ry2, 1, 3, Color("8a7fa2"))
		_fill(im, x, ry2, 1, 1, Color("a79dbd"))
		_fill(im, x, ry2 + 3, 1, 1, Color("453c57"))
	# 台阶脚的碎石
	for k in range(26):
		var rx := rng.randi_range(10, 232)
		var ry3 := rng.randi_range(112, 150)
		_fill(im, rx, ry3, rng.randi_range(2, 5), rng.randi_range(1, 3), Color("453b55"))
	# 6) 地面：三段向下的宽石阶 + 石板地
	var bands := [[FLOOR_TOP, 16], [FLOOR_TOP + 16, 20], [FLOOR_TOP + 36, 26]]
	for bb in bands:
		var y0: int = bb[0]
		var hh: int = bb[1]
		var tread: int = maxi(6, int(hh * 0.42))
		var base: Color = Color("5d5478").lerp(Color("4a4262"), rng.randf() * 0.5)
		_fill(im, 0, y0 + tread, W, hh - tread, base.darkened(0.34))
		_fill(im, 0, y0, W, tread, base)
		_fill(im, 0, y0, W, 1, base.lightened(0.26))
		_fill(im, 0, y0 + tread - 1, W, 1, base.lightened(0.40))
		_fill(im, 0, y0 + tread, W, 1, base.darkened(0.60))
	var yy := FLOOR_TOP + 62
	var row := 0
	while yy < H:
		var rh: int = 34 if row % 2 == 0 else 30
		var x2 := -rng.randi_range(0, 60)
		while x2 < W:
			var bw2: int = rng.randi_range(78, 118)
			var base2: Color = Color("4f4764").lerp(Color("413a55"), rng.randf())
			_fill(im, x2 + 1, yy + 1, bw2 - 2, rh - 2, base2)
			_fill(im, x2 + 1, yy + 1, bw2 - 2, 1, base2.lightened(0.16))
			_fill(im, x2 + 1, yy + rh - 2, bw2 - 2, 1, base2.darkened(0.40))
			_fill(im, x2 + 1, yy + 1, 1, rh - 2, base2.lightened(0.10))
			if rng.randf() < 0.35:
				_fill(im, x2 + rng.randi_range(8, maxi(9, bw2 - 20)), yy + rng.randi_range(4, rh - 8), rng.randi_range(8, 24), 1, base2.darkened(0.45))
			x2 += bw2
		yy += rh
		row += 1
	# 7) 瀑布落点的水雾：几团柔光，压在石阶上沿往下散
	for k in range(9):
		_shop_dot(im, 486 + rng.randi_range(-26, 26), 124 + rng.randi_range(-6, 16), rng.randi_range(12, 26), Color(0.92, 0.94, 1.0), 0.16)
	for k in range(30):
		var fx := rng.randi_range(452, 528)
		var fy := rng.randi_range(120, 158)
		_shopmix(im, fx, fy, rng.randi_range(2, 5), 1, Color(0.96, 0.97, 1.0), 0.22)
	# 7b) 瀑布落点往地面的冷光
	for k in range(7):
		_shop_dot(im, 486 + rng.randi_range(-40, 40), 150 + rng.randi_range(0, 40), rng.randi_range(18, 40), Color(0.62, 0.66, 0.90), 0.07)
	# 8) 湿亮
	for k in range(16):
		var sx3 := rng.randi_range(0, W - 90)
		var sy3 := rng.randi_range(FLOOR_TOP + 12, H - 24)
		_shopmix(im, sx3, sy3, rng.randi_range(30, 90), 2, Color(0.84, 0.86, 1.0), 0.07)
	# 9) 碎石
	for k in range(46):
		var rx2 := rng.randi_range(0, 96) if rng.randf() < 0.5 else rng.randi_range(W - 116, W - 6)
		var ry4 := rng.randi_range(H - 74, H - 6)
		_fill(im, rx2, ry4, rng.randi_range(3, 8), rng.randi_range(2, 4), Color("564c6c").lerp(Color("3a3350"), rng.randf()))
	# 10) 左右压暗
	for i in range(30):
		var a4: float = 0.40 * (1.0 - float(i) / 30.0)
		_shopmix(im, i, 0, 1, H, Color(0, 0, 0), a4 * 0.9)
		_shopmix(im, W - 1 - i, 0, 1, H, Color(0, 0, 0), a4 * 0.9)
	# 11) 底部雾
	for i in range(50):
		_shopmix(im, 0, H - 50 + i, W, 1, Color(0.56, 0.54, 0.70), 0.22 * (float(i) / 50.0))
	return _tex(im)


func _shop_dot(im: Image, cx: int, cy: int, r: int, c: Color, a: float) -> void:
	# 径向柔光：画水雾、烟、灯光用
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := sqrt(float(dx * dx + dy * dy)) / float(r)
			if d >= 1.0:
				continue
			var px2: int = cx + dx
			var py2: int = cy + dy
			if px2 < 0 or py2 < 0 or px2 >= im.get_width() or py2 >= im.get_height():
				continue
			_shopmix(im, px2, py2, 1, 1, c, a * (1.0 - d) * (1.0 - d))


func _build_shop() -> void:
	floor_pal = [Color("3a2b20"), Color("32251c"), Color("443226")]
	wall_a = Color("2b231d"); wall_b = Color("241d18"); wall_hl = Color("3a2f26")
	room_title = "纪念品商店"
	_wall_and_floor()
	has_back = false
	# 深色木地板，盖掉默认的石地砖
	_sprite(_make_shop_floor(), Vector2(0, FLOOR_TOP), -99)
	# 墙面：壁纸 + 护墙板 + 挂画 + 黄铜壁灯
	_sprite(_make_shop_wallpaper(), Vector2(0, WALL_CAP), -88)
	for sx in [120.0, 520.0]:
		_sprite_px(_glow(108, Color(1.0, 0.76, 0.44), 0.22), Vector2(sx - 54.0, 2.0), -85)
	# 一盏黄铜吊灯，吊在柜台上方（参照图里只有中间一盏）
	_sprite(_make_shop_chandelier(), Vector2(352, 4), -84)
	_sprite_px(_glow(150, Color(1.0, 0.74, 0.42), 0.20), Vector2(327.0, 12.0), -83)
	_sprite_px(_glow(90, Color(1.0, 0.88, 0.64), 0.26), Vector2(376.0, 28.0), -82)
	# 暗红地毯
	_sprite(_make_shop_rug(), Vector2(168, 248), -40)
	# 后门：靠左的墙，回蜡像厅
	_sprite(_make_shop_doorcase(), Vector2(162, 44), -82)
	var db := _add_door(176, true)
	db["to"] = R.WAX
	db["label"] = "回蜡像厅"
	_sprite(_make_shop_curtain(), Vector2(138, 42), -81)
	_sprite(_make_shop_curtain(), Vector2(220, 42), -81)
	_sprite(_make_shop_valance(), Vector2(134, 32), -81)
	# 两侧通顶书架
	_add_prop_c(_make_shop_shelf(3), Vector2(66, 268), Vector2(96, 26), 104, 0)
	_add_prop_c(_make_shop_shelf(7), Vector2(574, 268), Vector2(96, 26), 104, 0)
	interact.append({"pos": Vector2(66, 292), "kind": "shop_shelf"})
	# 玻璃柜台：靠右后墙摆；店主站在柜台左首，整个人露出来
	_add_prop_c(_make_shop_counter(), Vector2(352, 184), Vector2(120, 32), 124, 0)
	_add_prop_c(_make_shopkeeper(), Vector2(252, 204), Vector2(0, 0), 26, 0)
	interact.append({"pos": Vector2(252, 230), "kind": "shop_keeper"})
	_sprite_px(_glow(190, Color(1.0, 0.80, 0.48), 0.13), Vector2(257.0, 72.0), -71)
	_sprite_px(_glow(260, Color(1.0, 0.78, 0.44), 0.09), Vector2(222.0, 300.0), -39)
	# 右前的大玻璃展柜
	_add_prop_c(_make_shop_case(130, 82), Vector2(452, 334), Vector2(124, 24), 134, 0)
	interact.append({"pos": Vector2(452, 310), "kind": "shop_case"})
	# 左下角矮几：摊开的账本与没写名字的价签
	var tbl := _make_table()
	var ts := _sprite(tbl, Vector2(112, 308), -18)
	ts.scale = Vector2(1.5, 1.5)
	_add_item("res://art/item_ledger.png", Vector2(142, 316), 26.0, 10.0)
	_sprite(_make_shop_tags(), Vector2(168, 312), -16)
	# 门洞里漏出来的暖光
	_sprite_px(_glow(200, Color(1.0, 0.74, 0.44), 0.13), Vector2(220.0, 110.0), -38)
	_sprite_px(_glow(300, Color(1.0, 0.70, 0.38), 0.06), Vector2(170.0, 120.0), -39)
	p_pos = Vector2(320, 320)
	walk_bottom = FLOOR_BOTTOM
func _make_shop_floor() -> Texture2D:
	var fh: int = FLOOR_BOTTOM - FLOOR_TOP
	var im := _img(W, fh)
	var seam := Color("1d1409")
	_fill(im, 0, 0, W, fh, seam)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6112
	var x := 0
	while x < W:
		var bw: int = rng.randi_range(15, 21)
		var off: int = rng.randi_range(0, 150)
		var y: int = -off
		while y < fh:
			var bh: int = rng.randi_range(58, 104)
			var base: Color = Color("31230f").lerp(Color("3d2b18"), rng.randf() * 0.5)
			_fill(im, x + 1, y + 1, bw - 1, bh - 1, base)
			# 顺纹理的长丝
			for k in range(5):
				var gy: int = y + rng.randi_range(4, bh - 6)
				_fill(im, x + 1, gy, bw - 2, 1, base.darkened(0.08))
			for k in range(2):
				var hy: int = y + rng.randi_range(6, bh - 10)
				_fill(im, x + 2, hy, maxi(2, bw - 5), 1, base.lightened(0.07))
			if rng.randf() < 0.18:
				var kx: int = x + rng.randi_range(3, bw - 5)
				var ky: int = y + rng.randi_range(20, bh - 20)
				_fill(im, kx, ky, 2, 2, base.darkened(0.30))
				_fill(im, kx, ky + 2, 1, 1, base.darkened(0.20))
			y += bh
		x += bw
	# 吊灯落下的暖光
	for yy in range(fh):
		var t := float(yy) / float(fh)
		var a: float = 0.10 * (1.0 - absf(t - 0.34) * 1.6)
		if a > 0.0:
			_shopmix(im, 0, yy, W, 1, Color(1.0, 0.76, 0.44), a)
	# 靠墙一侧更深
	for i in range(26):
		_shopmix(im, 0, i, W, 1, Color(0, 0, 0), 0.34 * (1.0 - float(i) / 26.0))
	# 四边压暗
	for i in range(30):
		var a2: float = 0.40 * (1.0 - float(i) / 30.0)
		_shopmix(im, 0, fh - 1 - i, W, 1, Color(0, 0, 0), a2)
		_shopmix(im, i, 0, 1, fh, Color(0, 0, 0), a2 * 0.7)
		_shopmix(im, W - 1 - i, 0, 1, fh, Color(0, 0, 0), a2 * 0.7)
	return _tex(im)
func _make_shop_wallpaper() -> Texture2D:
	var h: int = FLOOR_TOP - WALL_CAP
	var im := _img(W, h)
	_fill(im, 0, 0, W, h, Color("33271d"))
	# 壁纸竖条
	for x in range(0, W, 11):
		_fill(im, x, 0, 1, 60, Color("3c2d1f"))
	# 暗花：交错的小菱
	for row in range(4):
		var gy: int = 8 + row * 13
		var off: int = 6 if row % 2 == 1 else 0
		for gx in range(-6, W + 6, 13):
			var ox: int = gx + off
			_fill(im, ox, gy, 1, 1, Color("4a3826"))
			_fill(im, ox - 1, gy + 1, 3, 1, Color("453324"))
			_fill(im, ox, gy + 2, 1, 1, Color("3a2b1e"))
			_fill(im, ox + 1, gy + 3, 1, 1, Color("513d29"))
	# 顶部阴影
	for y in range(0, 22):
		_shopmix(im, 0, y, W, 1, Color(0, 0, 0), 0.6 * (1.0 - float(y) / 22.0))
	# 挂镜线（镀金）
	_fill(im, 0, 57, W, 4, Color("5a4327"))
	_fill(im, 0, 57, W, 1, Color("8b6a3a"))
	_fill(im, 0, 60, W, 1, Color("2a1d12"))
	_fill(im, 0, 61, W, 1, Color("181109"))
	# 护墙板：深色墙裙 + 线脚
	_fill(im, 0, 62, W, h - 62, Color("241a12"))
	_fill(im, 0, 62, W, 2, Color("3a2a1b"))
	var i := 2
	while i < W:
		# 面板：外凸线脚 + 内凹
		_fill(im, i, 66, 43, h - 74, Color("261b12"))
		_fill(im, i + 4, 69, 35, h - 80, Color("1e150e"))
		_fill(im, i + 4, 69, 35, 1, Color("150e08"))
		_fill(im, i + 4, 69, 1, h - 80, Color("150e08"))
		_fill(im, i + 3, 68, 37, 1, Color("35271a"))
		_fill(im, i + 3, 68, 1, h - 78, Color("35271a"))
		_fill(im, i + 3, 67 + h - 80, 37, 1, Color("120c07"))
		_fill(im, i + 39, 68, 1, h - 78, Color("120c07"))
		_fill(im, i + 20, 74, 1, h - 90, Color("1a120c"))
		_fill(im, i + 18, 72, 5, 5, Color("6a5330"))
		_fill(im, i + 19, 73, 3, 3, Color("9c7a3e"))
		i += 47
	_fill(im, 0, h - 9, W, 2, Color("453221"))
	_fill(im, 0, h - 7, W, 7, Color("100b07"))
	# 挂画：镀金框 + 画中人
	var frames := [[44, 10, 32, 38], [150, 14, 28, 34], [452, 12, 30, 36], [584, 14, 26, 32]]
	for f in frames:
		var fx: int = f[0]
		var fy: int = f[1]
		var fw: int = f[2]
		var fh2: int = f[3]
		_shopmix(im, fx + 2, fy + 3, fw, fh2, Color(0, 0, 0), 0.45)
		_fill(im, fx, fy, fw, fh2, Color("6d5027"))
		_fill(im, fx, fy, fw, 1, Color("b08c48"))
		_fill(im, fx, fy, 1, fh2, Color("a07f42"))
		_fill(im, fx, fy + fh2 - 1, fw, 1, Color("463114"))
		_fill(im, fx + fw - 1, fy, 1, fh2, Color("463114"))
		_fill(im, fx + 2, fy + 2, fw - 4, fh2 - 4, Color("6a5128"))
		_fill(im, fx + 3, fy + 3, fw - 6, fh2 - 6, Color("1e1a14"))
		_fill(im, fx + 4, fy + 4, fw - 8, 1, Color("3a3227"))
		# 画中人：背景、肩、头
		var cxp: int = fx + fw / 2
		_fill(im, fx + 3, fy + 3, fw - 6, (fh2 - 6) / 2, Color("241f18"))
		_fill(im, cxp - 7, fy + 16, 14, fh2 - 22, Color("2c2720"))
		_fill(im, cxp - 8, fy + 16, 16, 3, Color("3c352b"))
		_fill(im, cxp - 4, fy + 8, 8, 8, Color("9a8871"))
		_fill(im, cxp - 5, fy + 9, 2, 7, Color("b8a68c"))
		_fill(im, cxp - 4, fy + 8, 8, 3, Color("3a2f22"))
		_fill(im, cxp - 2, fy + 13, 4, 1, Color("5a4a38"))
		_fill(im, cxp - 9, fy + (fh2 - 4), 18, 2, Color("6d5027"))
		_fill(im, cxp - 7, fy + fh2 + 1, 14, 3, Color("5a4324"))
		_fill(im, cxp - 6, fy + fh2 + 2, 12, 1, Color("a8894e"))
	# 黄铜壁灯（左右各一）
	for sx in [120, 520]:
		_fill(im, sx - 3, 26, 6, 10, Color("7a5c30"))
		_fill(im, sx - 2, 27, 4, 8, Color("a8894e"))
		_fill(im, sx - 9, 36, 18, 2, Color("8a6a38"))
		_fill(im, sx - 9, 35, 18, 1, Color("b79450"))
		_fill(im, sx - 10, 33, 4, 4, Color("d9cfa8"))
		_fill(im, sx + 6, 33, 4, 4, Color("d9cfa8"))
		_fill(im, sx - 9, 28, 2, 6, Color("e8dcc0"))
		_fill(im, sx + 7, 28, 2, 6, Color("e8dcc0"))
		_fill(im, sx - 9, 26, 2, 3, Color("fff0c0"))
		_fill(im, sx + 7, 26, 2, 3, Color("fff0c0"))
		_px(im, sx - 8, 25, Color(1.0, 0.97, 0.84, 0.95))
		_px(im, sx + 8, 25, Color(1.0, 0.97, 0.84, 0.95))
	return _tex(im)


func _make_shop_chandelier() -> Texture2D:
	var im := _img(100, 82)
	_fill(im, 49, 0, 2, 16, Color("6d5530"))
	for k in range(4):
		_fill(im, 48, 2 + k * 4, 4, 2, Color("3a2f1a"))
	_fill(im, 40, 15, 20, 6, Color("8a6a36"))
	_fill(im, 40, 15, 20, 1, Color("c0a060"))
	_fill(im, 43, 20, 14, 3, Color("6a5028"))
	_fill(im, 48, 23, 4, 14, Color("8a6a36"))
	_fill(im, 45, 30, 10, 5, Color("5c4526"))
	_fill(im, 47, 27, 6, 3, Color("a8894e"))
	# 灯臂：向两端上挑
	for k in range(56):
		var ax: int = 22 + k
		var ay: int = 40 - int(round(4.0 * pow((k - 28) / 28.0, 2.0)))
		_fill(im, ax, ay, 1, 3, Color("8a6a36"))
		_fill(im, ax, ay, 1, 1, Color("b79450"))
	_fill(im, 46, 38, 10, 3, Color("5c4526"))
	# 五支烛台
	for k in range(5):
		var cx: int = 22 + k * 14
		var cy: int = 40 - int(round(4.0 * pow((cx - 49) / 28.0, 2.0)))
		_fill(im, cx - 1, cy - 4, 2, 4, Color("8a6a36"))
		_fill(im, cx - 4, cy - 7, 9, 3, Color("d9cfa8"))
		_fill(im, cx - 4, cy - 7, 9, 1, Color("f2e8c8"))
		_fill(im, cx - 2, cy - 13, 5, 6, Color("f6e6b4"))
		_fill(im, cx - 1, cy - 17, 3, 5, Color("fff2c8"))
		_px(im, cx, cy - 19, Color(1.0, 0.99, 0.92, 0.95))
		_px(im, cx - 1, cy - 18, Color(1.0, 0.88, 0.56, 0.90))
		_px(im, cx + 1, cy - 16, Color(1.0, 0.78, 0.40, 0.70))
		_px(im, cx, cy + 4, Color("c8b27a"))
		_px(im, cx, cy + 6, Color(0.85, 0.92, 0.95, 0.75))
		_px(im, cx, cy + 8, Color(0.85, 0.92, 0.95, 0.55))
	_fill(im, 48, 44, 4, 8, Color("8a6a36"))
	_fill(im, 49, 52, 2, 4, Color("a58a4e"))
	_px(im, 49, 56, Color("d9c898"))
	return _tex(im)
func _make_shop_rug() -> Texture2D:
	var w := 300
	var h := 88
	var im := _img(w, h)
	# 流苏
	for k in range(0, h, 4):
		_fill(im, 0, k, 3, 2, Color("7c6742"))
		_fill(im, w - 3, k, 3, 2, Color("7c6742"))
	# 底布与边框
	_fill(im, 3, 0, w - 6, h, Color("33110d"))
	_fill(im, 6, 3, w - 12, h - 6, Color("451812"))
	_fill(im, 6, 3, w - 12, 1, Color("5a231c"))
	_fill(im, 14, 10, w - 28, h - 20, Color("36120e"))
	# 边框上的连续菱形
	var k2 := 16
	while k2 < w - 20:
		_fill(im, k2, 5, 3, 3, Color("8f7238"))
		_fill(im, k2 + 1, 6, 1, 1, Color("c0a060"))
		_fill(im, k2, h - 8, 3, 3, Color("8f7238"))
		k2 += 11
	k2 = 8
	while k2 < h - 10:
		_fill(im, 8, k2, 3, 3, Color("8f7238"))
		_fill(im, w - 11, k2, 3, 3, Color("8f7238"))
		k2 += 11
	# 织纹
	for row in range(3):
		var ry: int = 22 + row * 22
		for gx in range(26, w - 26, 18):
			_fill(im, gx, ry, 6, 2, Color("56211a"))
			_fill(im, gx + 9, ry + 4, 3, 2, Color("5e251c"))
	# 中央团花
	var cx := w / 2
	var cy := h / 2
	for r in range(26, 0, -3):
		_shopmix(im, cx - r, cy - r / 2, r * 2, maxi(1, r), Color(0.42, 0.24, 0.12), 0.14)
	_fill(im, cx - 17, cy - 8, 34, 16, Color("5e3018"))
	_fill(im, cx - 13, cy - 6, 26, 12, Color("7c4c22"))
	_fill(im, cx - 9, cy - 4, 18, 8, Color("a07a3c"))
	_fill(im, cx - 4, cy - 3, 8, 6, Color("d0b070"))
	for d in [[-26, -4], [24, -4], [-6, -20], [-6, 16]]:
		_fill(im, cx + d[0], cy + d[1], 6, 5, Color("7c4c22"))
		_fill(im, cx + d[0] + 1, cy + d[1], 4, 2, Color("a07a3c"))
	# 暗角
	for i in range(14):
		_shopmix(im, 0, i, w, 1, Color(0, 0, 0), 0.14)
		_shopmix(im, 0, h - 1 - i, w, 1, Color(0, 0, 0), 0.14)
	return _tex(im)
func _make_shop_shelf(seed_i: int) -> Texture2D:
	var w := 100
	var h := 152
	var im := _img(w, h)
	# 柜体
	_fill(im, 0, 0, w, h, Color("140e09"))
	_fill(im, 1, 1, w - 2, h - 2, Color("251b12"))
	# 顶部檐口
	_fill(im, 0, 0, w, 7, Color("43301d"))
	_fill(im, 0, 0, w, 1, Color("6b4d2c"))
	_fill(im, 0, 6, w, 2, Color("1b120a"))
	_fill(im, 0, 8, 6, h - 8, Color("2e2015"))
	_fill(im, w - 6, 8, 6, h - 8, Color("2e2015"))
	# 下柜
	_fill(im, 3, h - 42, w - 6, 3, Color("4e3724"))
	_fill(im, 3, h - 39, w - 6, 33, Color("2f2117"))
	for p in range(2):
		_fill(im, 8 + p * 45, h - 35, 39, 25, Color("382718"))
		_fill(im, 8 + p * 45, h - 35, 39, 1, Color("523a24"))
		_fill(im, 8 + p * 45, h - 11, 39, 1, Color("150d07"))
		_fill(im, 26 + p * 45, h - 25, 3, 3, Color("b0924e"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4000 + seed_i
	for sy in [12, 46, 80]:
		var y0: int = sy
		_fill(im, 6, y0 + 28, w - 12, 4, Color("553a22"))
		_fill(im, 6, y0 + 28, w - 12, 1, Color("7c5a33"))
		_fill(im, 6, y0 + 32, w - 12, 1, Color("120b06"))
		var x := 9
		while x < w - 16:
			var t := rng.randi_range(0, 11)
			if t < 4:
				var bw := rng.randi_range(3, 5)
				var bh := rng.randi_range(15, 22)
				var col: Color = [Color("6a4a2a"), Color("7a3a30"), Color("44523e"), Color("8a7a52"), Color("3a3a46"), Color("5a2f2a")][rng.randi_range(0, 5)]
				_fill(im, x, y0 + 28 - bh, bw, bh, col)
				_fill(im, x, y0 + 28 - bh, bw, 1, col.lightened(0.22))
				_fill(im, x, y0 + 28 - bh + 3, bw, 1, Color(0, 0, 0, 0.28))
				x += bw + 1
			elif t < 7:
				# 斜靠的镀金相框
				var fw := rng.randi_range(10, 14)
				var fh3 := fw + 4
				_fill(im, x, y0 + 28 - fh3, fw, fh3, Color("7a5a34"))
				_fill(im, x + 1, y0 + 29 - fh3, fw - 2, fh3 - 2, Color("1d1913"))
				_fill(im, x + 3, y0 + 31 - fh3, fw - 6, fh3 - 6, Color("3a3228"))
				_fill(im, x + fw / 2 - 2, y0 + 33 - fh3, 4, 4, Color("6a5c48"))
				x += fw + 2
			elif t < 9:
				# 橱窗里的小人
				var dc: Color = [Color("d8a0b0"), Color("2a2a34"), Color("d8cfa8"), Color("b06070")][rng.randi_range(0, 3)]
				_fill(im, x + 2, y0 + 12, 4, 4, Color("eadcbf"))
				_fill(im, x, y0 + 16, 7, 11, dc)
				_fill(im, x, y0 + 16, 7, 1, dc.lightened(0.24))
				_fill(im, x + 1, y0 + 27, 5, 2, dc.darkened(0.4))
				_fill(im, x - 1, y0 + 29, 9, 2, Color("3a2a1a"))
				x += 11
			else:
				# 一小沓卡片/价签
				for k in range(3):
					_fill(im, x, y0 + 26 - k * 2, 8, 2, Color("d9cfb6"))
					_fill(im, x, y0 + 26 - k * 2, 8, 1, Color("b3a88c"))
				_fill(im, x + 7, y0 + 24, 1, 3, Color("8a7a5e"))
				x += 10
	return _tex(im)


func _shrink_pixelart(im: Image, nw: int, nh: int) -> void:
	# 先取色板，再缩放，再把每个像素吸附到色板里最接近的颜色：避免插值出来的糊边
	var pal: Array = []
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			var c := im.get_pixel(x, y)
			if c.a < 0.2:
				continue
			var hit := false
			for q in pal:
				var qq: Color = q
				if absf(qq.r - c.r) < 0.02 and absf(qq.g - c.g) < 0.02 and absf(qq.b - c.b) < 0.02:
					hit = true
					break
			if not hit:
				pal.append(c)
	im.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	for y in range(nh):
		for x in range(nw):
			var c := im.get_pixel(x, y)
			if c.a < 0.45:
				im.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var best: Color = c
			var bd := 9.0
			for q in pal:
				var qq: Color = q
				var d: float = (qq.r - c.r) * (qq.r - c.r) + (qq.g - c.g) * (qq.g - c.g) + (qq.b - c.b) * (qq.b - c.b)
				if d < bd:
					bd = d
					best = qq
			im.set_pixel(x, y, Color(best.r, best.g, best.b, 1.0))

func _make_shop_counter() -> Texture2D:
	# 柜台：比原先矮一截（92 → 70），台面以上只放东西，前脸三扇玻璃柜
	var w := 150
	var h := 70
	var im := _img(w, h)
	# 台面
	_fill(im, 0, 18, w, 12, Color("7a5834"))
	_fill(im, 0, 18, w, 2, Color("a88048"))
	_fill(im, 0, 28, w, 2, Color("241809"))
	# 前脸：三扇玻璃柜门
	_fill(im, 2, 30, w - 4, h - 35, Color("3a2819"))
	_fill(im, 0, 30, w, 1, Color("92703c"))
	for p in range(3):
		var px0: int = 7 + p * 46
		_fill(im, px0, 33, 42, 26, Color("48311f"))
		_fill(im, px0, 33, 42, 1, Color("6f4c2c"))
		_fill(im, px0, 58, 42, 1, Color("1a1108"))
		_fill(im, px0 + 2, 35, 38, 22, Color("211810"))
		_shopmix(im, px0 + 2, 35, 38, 22, Color(1.0, 0.78, 0.46), 0.08)
		# 玻璃柜里的陈设：木盒、旧书、小相框（按位置固定，不随机）
		var art_y: int = 56
		var gx: int = px0 + 4
		var g: int = 0
		while gx < px0 + 36:
			var t: int = (g + p) % 3
			if t == 0:
				_fill(im, gx, art_y - 6, 10, 6, Color("6c4a2c"))
				_fill(im, gx, art_y - 6, 10, 1, Color("8e6640"))
				_fill(im, gx + 3, art_y - 4, 4, 3, Color("c0a878"))
				gx += 12
			elif t == 1:
				_fill(im, gx, art_y - 4, 9, 4, Color("7a3a30"))
				_fill(im, gx, art_y - 4, 9, 1, Color("a05246"))
				_fill(im, gx + 1, art_y - 3, 7, 1, Color("4a241c"))
				gx += 11
			else:
				_fill(im, gx, art_y - 8, 8, 8, Color("7d5c34"))
				_fill(im, gx + 1, art_y - 7, 6, 6, Color("1c1813"))
				_fill(im, gx + 2, art_y - 5, 4, 3, Color("4a4238"))
				gx += 10
			g += 1
		# 玻璃反光与铜拉手
		_shopmix(im, px0 + 3, 36, 7, 20, Color(0.85, 0.92, 1.0), 0.11)
		_shopmix(im, px0 + 14, 36, 3, 20, Color(0.85, 0.92, 1.0), 0.05)
		_fill(im, px0 + 18, 58, 6, 2, Color("b0924e"))
	# 台面上的东西（整体上移 5px，压在新台面上）
	_fill(im, 4, 1, 28, 15, Color("2a231c"))
	_fill(im, 5, 2, 26, 13, Color("3f3327"))
	_fill(im, 7, 4, 14, 9, Color("50412c"))
	for i in range(4):
		_fill(im, 8, 5 + i * 2, 12, 1, Color(0.14, 0.11, 0.08, 0.9))
	_fill(im, 23, 5, 5, 4, Color("b89a56"))
	_fill(im, 23, 11, 5, 2, Color("8a6c3c"))
	_fill(im, 36, 6, 26, 10, Color("6a3a2a"))
	_fill(im, 37, 7, 24, 8, Color("e6dec8"))
	_fill(im, 39, 9, 20, 1, Color("a89f8a"))
	_fill(im, 39, 12, 16, 1, Color("a89f8a"))
	# 玻璃穹罩里的一尊娃娃
	_fill(im, 66, 0, 17, 15, Color(0.58, 0.64, 0.68, 0.16))
	_fill(im, 73, 4, 4, 4, Color("eadcbf"))
	_fill(im, 73, 4, 4, 1, Color("5a4a3a"))
	_fill(im, 71, 8, 8, 5, Color("cf9aa8"))
	_fill(im, 71, 8, 8, 1, Color("e0b4c0"))
	_fill(im, 70, 13, 10, 2, Color("b8a088"))
	_fill(im, 69, 15, 11, 2, Color("a8894e"))
	# 价签、铜铃、一摞价签
	_fill(im, 88, 7, 8, 8, Color("e6ddc6"))
	_fill(im, 90, 9, 5, 1, Color("8a8272"))
	_fill(im, 90, 12, 4, 1, Color("8a8272"))
	_fill(im, 104, 6, 7, 8, Color("c0a060"))
	_fill(im, 105, 14, 5, 2, Color("8a6c3c"))
	for i in range(4):
		_fill(im, 120 + i, 8 + i * 2, 17, 4, Color("ded4bc"))
		_fill(im, 122 + i, 10 + i * 2, 12, 1, Color("9a917e"))
	_fill(im, 0, 30, w, 1, Color("a07c44"))
	_fill(im, 0, h - 5, w, 5, Color("1b120a"))
	# 等比缩小到 0.8：150x70 -> 120x56（缩完把颜色吸附回原色板，保持像素画的硬边）
	_shrink_pixelart(im, 120, 56)
	return _tex(im)

func _make_shop_case(w: int, h: int) -> Texture2D:
	var im := _img(w, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	# 木座
	_fill(im, 0, h - 30, w, 30, Color("3b2919"))
	_fill(im, 0, h - 30, w, 2, Color("5e4127"))
	for p in range(2):
		_fill(im, 8 + p * 64, h - 26, 54, 20, Color("48301d"))
		_fill(im, 8 + p * 64, h - 26, 54, 1, Color("5e4026"))
		_fill(im, 8 + p * 64, h - 7, 54, 1, Color("170e08"))
		_fill(im, 30 + p * 64, h - 16, 4, 3, Color("b0924e"))
	# 玻璃箱内部
	_fill(im, 3, 4, w - 6, h - 34, Color("171411"))
	_fill(im, 3, 4, w - 6, h - 34, Color(0.16, 0.13, 0.10, 0.50))
	var y_a: int = h - 40
	var y_b: int = h - 62
	for yb in [y_a, y_b]:
		_fill(im, 6, yb, w - 12, 3, Color("55401f"))
		_fill(im, 6, yb, w - 12, 1, Color("7d6134"))
	for yb in [y_a, y_b]:
		var x := 11
		while x < w - 22:
			if rng.randf() < 0.76:
				var dc: Color = [Color("cf9aa8"), Color("2a2a34"), Color("cfc3a4"), Color("6a4a34"), Color("b8a08c")][rng.randi_range(0, 4)]
				_fill(im, x + 1, yb - 11, 4, 4, Color("e0d3b6"))
				_fill(im, x, yb - 7, 6, 7, dc)
				_fill(im, x, yb - 7, 6, 1, dc.lightened(0.24))
				_fill(im, x - 1, yb, 8, 2, dc.darkened(0.42))
				x += rng.randi_range(11, 15)
			else:
				_fill(im, x, yb - 8, 13, 8, Color("63432a"))
				_fill(im, x, yb - 8, 13, 1, Color("8f6844"))
				_fill(im, x + 2, yb - 6, 4, 4, Color("c0ac88"))
				x += rng.randi_range(16, 21)
	# 柜里的一点暖光
	_shopmix(im, 5, 6, w - 10, h - 40, Color(1.0, 0.78, 0.46), 0.10)
	# 玻璃高光
	for k in range(4):
		var sx: int = 12 + k * 32
		for i in range(14):
			var px2: int = sx + i
			var py2: int = 8 + i
			if px2 < w - 6 and py2 < h - 34:
				_shopmix(im, px2, py2, 1, 1, Color(1, 1, 1), 0.09)
	_shopmix(im, 3, 4, w - 6, 2, Color(0.86, 0.92, 0.98), 0.32)
	_shopmix(im, 3, 4, 2, h - 34, Color(0.86, 0.92, 0.98), 0.26)
	_shopmix(im, w - 5, 4, 2, h - 34, Color(0.86, 0.92, 0.98), 0.18)
	# 黄铜框
	_fill(im, 1, 2, w - 2, 1, Color("a8894e"))
	_fill(im, 0, 2, 1, h - 32, Color("8f7440"))
	_fill(im, w - 1, 2, 1, h - 32, Color("8f7440"))
	for cx in [0, w - 4]:
		_fill(im, cx, 2, 4, 8, Color("c0a060"))
		_fill(im, cx, h - 38, 4, 8, Color("c0a060"))
	# 价格牌
	_fill(im, w / 2 - 9, h - 28, 18, 8, Color("e0d7c0"))
	_fill(im, w / 2 - 7, h - 26, 14, 1, Color("9a917e"))
	_fill(im, w / 2 - 7, h - 24, 9, 1, Color("9a917e"))
	return _tex(im)
func _make_shopkeeper() -> Texture2D:
	## 有出图就直接用（和伊莱一样走 art/keeper_stand.png），缺图回落到下面程序画的那版
	var _keep := _try_tex2("res://art/keeper_stand.png")
	if _keep != null:
		return _keep
	# 馆主：兜帽压到眉骨、深灰蓝长大衣；身材比例与男主一致（24x40，同一套骨架）
	var im := _img(24, 40)
	var hood_l := Color("44505f")
	var hood := Color("323c48")
	var hood_d := Color("222a33")
	var inner := Color("0a0d12")
	var face := Color("c6bdae")
	var face_d := Color("948b7d")
	var coat_l := Color("3b4653")
	var coat := Color("2d3641")
	var coat_d := Color("1d242c")
	var hand := Color("b2a898")
	var pants := Color("1a1f26")
	var shoe := Color("101418")
	# 兜帽外廓：逐行收放
	var hood_rows := [
		[10, 4], [9, 6], [8, 8], [7, 10], [6, 12], [6, 12], [6, 12], [5, 14],
		[5, 14], [5, 14], [5, 14], [6, 12], [6, 12], [7, 10],
	]
	for hy in range(hood_rows.size()):
		var hx: int = hood_rows[hy][0]
		var hw: int = hood_rows[hy][1]
		_fill(im, hx, hy, hw, 1, hood)
		_fill(im, hx, hy, 1, 1, hood_l)
		_fill(im, hx + hw - 1, hy, 1, 1, hood_d)
	# 帽内：一片黑
	for hy in range(4, 13):
		_fill(im, 8, hy, 8, 1, inner)
	# 脸：只露出一条
	_fill(im, 9, 9, 6, 3, face)
	_fill(im, 9, 8, 6, 1, face_d)
	_fill(im, 9, 12, 6, 1, face_d)
	_fill(im, 9, 11, 1, 1, face_d)
	_fill(im, 14, 11, 1, 1, face_d)
	# 眼窝
	_fill(im, 10, 10, 1, 1, Color("3b3b40"))
	_fill(im, 13, 10, 1, 1, Color("3b3b40"))
	# 帽檐压出的影子
	_fill(im, 8, 7, 8, 1, Color("14181d"))
	# 大衣：肩线，宽度与男主的衬衫一致（13px）
	_fill(im, 6, 14, 13, 1, coat_d)
	_fill(im, 6, 15, 13, 13, coat)
	_fill(im, 6, 15, 1, 13, coat_l)
	_fill(im, 18, 15, 1, 13, coat_d)
	# 立领（拉高到下巴）
	_fill(im, 9, 14, 6, 3, Color("161b21"))
	_fill(im, 9, 14, 6, 1, Color("232c35"))
	# 大衣翻领：两道斜线组成 V
	for i in range(0, 6):
		_fill(im, 8 + i, 17 + i, 1, 1, coat_l)
		_fill(im, 15 - i, 17 + i, 1, 1, coat_d)
	# 中缝（一直缝到下摆）
	_fill(im, 11, 19, 2, 9, coat_d)
	# 袖子：两侧各 2px 暗一档，到大衣下摆处收口
	_fill(im, 5, 15, 1, 10, coat_l)
	_fill(im, 19, 15, 1, 10, coat_d)
	# 下摆：长到小腿，只比肩宽一点
	_fill(im, 5, 27, 15, 2, coat)
	_fill(im, 5, 29, 15, 1, coat_d)
	_fill(im, 5, 27, 1, 3, coat_l)
	_fill(im, 19, 27, 1, 3, coat_d)
	# 手（袖口露出一点）
	_fill(im, 4, 23, 2, 2, hand)
	_fill(im, 19, 23, 2, 2, hand)
	# 裤
	_fill(im, 8, 29, 8, 7, pants)
	_fill(im, 8, 29, 1, 7, Color("232932"))
	_fill(im, 15, 29, 1, 7, Color("141920"))
	# 靴
	_fill(im, 7, 36, 4, 4, shoe)
	_fill(im, 13, 36, 4, 4, shoe)
	_fill(im, 7, 36, 4, 1, Color("2a3038"))
	_fill(im, 13, 36, 4, 1, Color("2a3038"))
	return _tex(im)

func _make_shop_curtain() -> Texture2D:
	var im := _img(34, 86)
	for x in range(34):
		var fold: float = (sin(float(x) * 0.48) + sin(float(x) * 1.13) * 0.4) * 0.05
		_fill(im, x, 0, 1, 86, Color(0.44 + fold, 0.10, 0.11))
	for x in [3, 8, 13, 19, 25, 30]:
		_fill(im, x, 0, 1, 86, Color(0.26, 0.045, 0.05))
	# 金色系带
	_fill(im, 0, 54, 34, 5, Color("8a6a38"))
	_fill(im, 0, 54, 34, 1, Color("c0a060"))
	_fill(im, 0, 58, 34, 1, Color("4a3418"))
	_fill(im, 14, 53, 6, 7, Color("d9bc74"))
	_fill(im, 15, 54, 4, 5, Color("a8894e"))
	# 下摆流苏
	for x in range(0, 34, 3):
		_fill(im, x, 82, 2, 4, Color("a8863f"))
	_fill(im, 0, 0, 34, 3, Color("6a4a2a"))
	_fill(im, 0, 3, 34, 1, Color("3a2412"))
	return _tex(im)


func _make_shop_valance() -> Texture2D:
	var im := _img(118, 18)
	_fill(im, 0, 0, 118, 5, Color("6a4a2a"))
	_fill(im, 0, 0, 118, 1, Color("8a6440"))
	_fill(im, 0, 4, 118, 1, Color("3a2412"))
	for x in range(118):
		var dip: int = 6 + int(round(sin(float(x) / 118.0 * PI * 6.0) * 2.0 + 2.0))
		_fill(im, x, 5, 1, dip, Color(0.44, 0.10, 0.11))
		_fill(im, x, 5 + dip, 1, 2, Color(0.56, 0.17, 0.15))
		if dip > 8:
			_fill(im, x, 5 + dip + 2, 1, 2, Color("a8863f"))
	return _tex(im)


func _make_shop_doorcase() -> Texture2D:
	var im := _img(60, 84)
	_fill(im, 8, 0, 44, 84, Color("241a12"))
	_fill(im, 10, 2, 40, 82, Color("3c2b1c"))
	_fill(im, 12, 4, 36, 80, Color("120d09"))
	_fill(im, 8, 0, 44, 2, Color("4e3724"))
	_fill(im, 8, 0, 2, 84, Color("4e3724"))
	_fill(im, 50, 0, 2, 84, Color("4e3724"))
	_fill(im, 14, 4, 32, 4, Color("5e4328"))
	for i in range(4):
		_fill(im, 17 + i * 7, 5, 3, 2, Color("7d5730"))
	return _tex(im)


func _make_shop_tags() -> Texture2D:
	var im := _img(22, 14)
	_fill(im, 1, 2, 12, 8, Color("e8e0cc"))
	_fill(im, 2, 4, 9, 1, Color("8a8272"))
	_fill(im, 2, 6, 6, 1, Color("8a8272"))
	_fill(im, 9, 4, 15, 9, Color("ddd3ba"))
	_fill(im, 10, 6, 12, 1, Color("8a8272"))
	_fill(im, 10, 8, 9, 1, Color("8a8272"))
	return _tex(im)


# ---------------------------------------------------------------- 商店互动
func _shop_first_visit() -> void:
	## 第一次进店：先放一段动画，等动画结束（或按键跳过）再落回店里
	await get_tree().create_timer(0.55).timeout
	await _play_video("res://art/cg_shop_first.ogv")
	if room != R.SHOP:
		return
	_say([{"text": "门在你身后合上。那股甜味比门缝里闻到的时候更闷。"},
		{"text": "柜台后面的人没有抬头。"},
		{"text": "「随便看看。这里的每样东西，都有人替它付过钱。」"}])


func _open_shop_menu() -> void:
	choice_cb = Callable(self, "_shop_choice").bind()
	menu_id = "shop"
	if shop_done:
		choice_cb = Callable(self, "_shop_final").bind()
		menu_id = "shop_final"
		_fill_menu("「东西拿好，别弄丢，也别送人。」他把账本合上，堵在柜台上。「天要亮了。你是留下，还是回去？」", [
			{"letter": "A", "text": "回去——我该走了"},
			{"letter": "B", "text": "再逛逛"},
		])
		return
	_fill_menu("「本店不收钱。」他把账本合上，指腹在封面上停了停。「只收你身上带得走、又不想带走的那点东西。」", [
		{"letter": "A", "text": "一尊小人：照你家里人的样子捏的"},
		{"letter": "B", "text": "一小瓶蜡：封着两句没说出口的话"},
		{"letter": "C", "text": "一张空价签：写下谁的名字，谁就归你"},
		{"letter": "D", "text": "砸碎商品"},
	])

func _shop_choice(letter: String) -> void:
	if letter == "D":
		_say([
			{"text": "（你抬手，把柜台上那排小人一把扫下去。）"},
			{"text": "（他没有抬头。灯芯『啪』地响了一声。）"},
		])
		await get_tree().create_timer(1.4).timeout
		_end_say()
		_shop_case_choice("A")
		return
	if letter == "A":
		shop_item = "一尊小人"
		_say([
			{"speaker": "馆主", "mood": "neutral", "text": "「家里几个人，就捏几个。我记不清他们的脸，只记得你欠他们什么。」"},
			{"text": "（他从柜台下面摸出一尊拇指高的小人。眉眼是针尖划出来的。你看不清是谁，却知道是谁。）"},
			{"speaker": "馆主", "mood": "neutral", "text": "「别摆在家里。摆在这种店里的，都还欠着账。」"},
		])
	elif letter == "B":
		shop_item = "一小瓶蜡"
		_say([
			{"speaker": "馆主", "mood": "neutral", "text": "「一句话封一瓶。谁说出口，谁就得先把自己的名字押在这儿。」"},
			{"text": "（他把一只软木塞封着的小瓶推过来。摇一摇，里面是两句话的形状。）"},
			{"text": "（你什么也没说。瓶子还是留在了你手里。）"},
		])
	else:
		shop_item = "一张空白价签"
		_say([
			{"speaker": "馆主", "mood": "neutral", "text": "「正面是空的。背面有一行字，你自己看。」"},
			{"text": "（价签薄得像一层皮。翻过来：『写谁的名字，谁就归你。』）"},
			{"speaker": "馆主", "mood": "neutral", "text": "「价钱已经付过了。你只是还没想起来。」"},
		])
	shop_done = true
	_save_state()
	await get_tree().create_timer(1.2).timeout
	_end_say()
	_shop_after()


func _shop_after() -> void:
	menu_id = "shop_after"
	choice_cb = Callable(self, "_shop_after_pick").bind()
	_fill_menu("你攥着它。柜台后面的灯又快灭了。", [
		{"letter": "B", "text": "「多少钱？」（问价）"},
		{"letter": "C", "text": "把它放回柜台"},
	])

func _shop_after_pick(letter: String) -> void:
	menu_id = ""
	choice_cb = Callable()
	if letter == "B":
		_say([
			{"speaker": "馆主", "mood": "neutral", "text": "「不要钱。」"},
			{"text": "（他把找零推回来。找零是一张旧车票。）"},
		])
		await get_tree().create_timer(1.4).timeout
		_end_say()
		_go(R.WARM)
		_say([
			{"text": "（你把东西揣进口袋。再抬头，柜台不见了。）"},
			{"text": "（你站在一间有窗的屋子里。窗外是白天。）"},
			{"text": "（厨房那边有人在小声说话，锅盖轻轻响了一下。有人在等你吃饭。）"},
		])
		return
	if letter == "C":
		shop_item = ""
		_say([{"text": "（你把东西放回去。它自己挪回了原来的位置。）"}])
		return
	_say([{"text": "（你把它揣进口袋，转身朝门口走。）"}])

var shop_left_done := false

func _shop_final(letter: String) -> void:
	if letter == "B":
		_say([{"text": "（你在货架之间又走了一圈。灯芯又矮了一截。）"}])
		return
	_say([
		{"text": "（你转身往门口走。门就在那儿，两尺宽。你走到第三尺的时候，它不见了。）"},
		{"speaker": "馆主", "mood": "neutral", "text": "「先别走。」"},
	])
	await get_tree().create_timer(2.4).timeout
	_end_say()
	await _play_video("res://art/cg_history.ogv")
	_say([
		{"speaker": "馆主", "mood": "neutral", "text": "「看清楚了？」他把灯芯挑亮一点。「你跑出去，跑到哪儿，都是这个。回头看了三十年，也没敢承认。」"},
		{"text": "（他没有拦你。门又出现了，在你身后两尺的地方。）"},
	])
	await get_tree().create_timer(0.2).timeout
	_shop_leave_choice()
func _shop_case_choice(letter: String) -> void:
	if letter != "A":
		_say([{"text": "（你把手收回来。柜子里的小人重新开始呼吸。）"}])
		return
	_say([
		{"text": "（你把手往下一压。）"},
		{"text": "（玻璃裂开的声音比想象里轻。柜里的小人没有倒，只是齐刷刷地转过头来。）"},
		{"text": "（你的手指先软下去，接着是脸。有人从里面把你的嘴角往上提，一直提到耳根。）"},
		{"text": "（鼻子上多了一个红球，衣服变成了格子。你被摆到柜台最前面那格，正对着门。）"},
	])
	_ending("goods")
func _shop_look(kind: String) -> void:
	if kind == "shop_shelf":
		_say([
			{"text": "架子上是书、相框，和成排的娃娃。价签都很小，字迹像是同一支笔写的。"},
			{"text": "（你抽出一本，翻了两页。里面只有目录，没有正文。）"},
		])
		return
	if shop_case_hits == 0:
		shop_case_hits = 1
		_say([
			{"text": "玻璃柜里摆着一排小人，标签朝着柜子里面。"},
			{"text": "（每一张价签上都空着。有一张的墨迹还没干，正对着你。）"},
			{"text": "（玻璃很薄。你把手贴上去，能感觉到里面有什么东西，正往回收。）"},
		])
		return
	choice_cb = Callable(self, "_shop_case_choice").bind()
	menu_id = "shop_case"
	_fill_menu("（柜子里的东西都停住了。要砸开它吗？）", [
		{"letter": "A", "text": "把手按下去"},
		{"letter": "B", "text": "收手"},
	])

func _make_sunny_window() -> Texture2D:
	## 晴朗白天的窗：天空、太阳、远树、白纱帘
	var im := _img(104, 84)
	_fill(im, 0, 0, 104, 84, Color("6e5334"))
	for y in range(6, 76):
		var t := float(y - 6) / 70.0
		_fill(im, 6, y, 92, 1, Color("8fc4e8").lerp(Color("dcefff"), t))
	_fill(im, 74, 14, 9, 9, Color("fff6cf"))
	_fill(im, 76, 16, 5, 5, Color("ffffff"))
	for i in range(16):
		var ang := TAU * i / 16.0
		var sx := 78 + int(round(cos(ang) * 12.0))
		var sy := 18 + int(round(sin(ang) * 12.0))
		_fill(im, sx, sy, 1, 1, Color(1.0, 0.98, 0.82, 0.55))
	for c in range(2):
		var cy := 24 + c * 12
		_fill(im, 16 + c * 6, cy, 22, 4, Color(1, 1, 1, 0.85))
		_fill(im, 20 + c * 6, cy - 3, 14, 4, Color(1, 1, 1, 0.85))
	for i in range(7):
		var tx := 8 + i * 13
		var th := 10 + (i * 7) % 9
		_fill(im, tx, 76 - th, 9, th, Color("5f8f4e"))
		_fill(im, tx + 1, 76 - th - 4, 7, 5, Color("6fa35a"))
	_fill(im, 6, 74, 92, 2, Color("4d7a3f"))
	_fill(im, 6, 6, 9, 70, Color(1, 1, 1, 0.72))
	_fill(im, 89, 6, 9, 70, Color(1, 1, 1, 0.72))
	for y in range(8, 74, 4):
		_fill(im, 7, y, 7, 1, Color(0.92, 0.95, 1.0, 0.55))
		_fill(im, 90, y, 7, 1, Color(0.92, 0.95, 1.0, 0.55))
	_fill(im, 50, 6, 4, 70, Color("7a5c3a"))
	_fill(im, 6, 40, 92, 4, Color("7a5c3a"))
	_fill(im, 0, 0, 104, 6, Color("8a6a44"))
	_fill(im, 0, 78, 104, 6, Color("8a6a44"))
	_fill(im, 0, 82, 104, 4, Color("9d7a4c"))
	return _tex(im)


func _make_wife_figure() -> Texture2D:
	## 出图优先：art/wife_warm.png（透明底，约 46px 高）
	var _wf := _try_tex2("res://art/wife_warm.png")
	if _wf != null:
		return _wf
	## 妻子：浅色连衣裙、盘发（24x42）
	var im := _img(24, 42)
	var skin := Color("e6cdb6")
	var hair := Color("3a2a24")
	var dress := Color("cfe0ea")
	var dress_d := Color("a9c1d2")
	var apron := Color("f3f6f7")
	for y in range(18, 42):
		var w := 8 + int((y - 18) * 0.45)
		_fill(im, 12 - w / 2, y, w, 1, dress)
		_fill(im, 12 - w / 2, y, 1, 1, dress_d)
	_fill(im, 6, 12, 12, 8, dress)
	_fill(im, 8, 13, 8, 6, apron)
	_fill(im, 6, 12, 1, 8, dress_d)
	_fill(im, 4, 18, 2, 4, dress)
	_fill(im, 18, 18, 2, 4, dress)
	_fill(im, 4, 22, 2, 2, skin)
	_fill(im, 18, 22, 2, 2, skin)
	_fill(im, 10, 10, 4, 3, skin)
	_fill(im, 7, 2, 10, 9, skin)
	_fill(im, 7, 2, 10, 1, Color("f0dcc8"))
	_fill(im, 6, 1, 12, 5, hair)
	_fill(im, 5, 3, 2, 8, hair)
	_fill(im, 17, 3, 2, 8, hair)
	_fill(im, 6, 0, 12, 2, hair)
	_fill(im, 8, 0, 8, 1, Color("4a352c"))
	_fill(im, 9, 6, 1, 1, Color("463127"))
	_fill(im, 14, 6, 1, 1, Color("463127"))
	_fill(im, 11, 9, 2, 1, Color("c98f86"))
	return _tex(im)


func _make_child_figure() -> Texture2D:
	## 出图优先：art/daughter_warm.png（透明底，约 34px 高）
	var _cf := _try_tex2("res://art/daughter_warm.png")
	if _cf != null:
		return _cf
	## 女儿：双马尾、抱着娃娃（18x30）
	var im := _img(18, 30)
	var skin := Color("efd8c4")
	var hair := Color("2e211c")
	var dress := Color("e8d7ea")
	var dress_d := Color("c2adc9")
	for y in range(12, 26):
		var w := 7 + int((y - 12) * 0.42)
		_fill(im, 9 - w / 2, y, w, 1, dress)
		_fill(im, 9 - w / 2, y, 1, 1, dress_d)
	_fill(im, 7, 26, 2, 4, skin)
	_fill(im, 10, 26, 2, 4, skin)
	_fill(im, 7, 29, 3, 1, Color("402e2a"))
	_fill(im, 10, 29, 3, 1, Color("402e2a"))
	_fill(im, 6, 10, 7, 4, dress)
	_fill(im, 4, 11, 2, 3, dress)
	_fill(im, 13, 11, 2, 3, dress)
	_fill(im, 5, 2, 9, 8, skin)
	_fill(im, 5, 2, 9, 1, Color("f6e2d0"))
	_fill(im, 4, 0, 11, 4, hair)
	_fill(im, 3, 2, 2, 7, hair)
	_fill(im, 14, 2, 2, 7, hair)
	_fill(im, 5, 1, 9, 1, Color("3d2c24"))
	_fill(im, 6, 5, 2, 2, Color("3a2a24"))
	_fill(im, 11, 5, 2, 2, Color("3a2a24"))
	_fill(im, 7, 14, 4, 5, Color("d9c3a3"))
	_fill(im, 8, 13, 2, 2, Color("e8d5b8"))
	return _tex(im)


func _make_teapot() -> Texture2D:
	var im := _img(14, 10)
	_fill(im, 2, 4, 10, 5, Color("eef2f2"))
	_fill(im, 4, 2, 6, 3, Color("f6faf9"))
	_fill(im, 3, 1, 2, 2, Color("dfe8e8"))
	_fill(im, 1, 5, 2, 2, Color("dfe8e8"))
	_fill(im, 11, 3, 2, 2, Color("dfe8e8"))
	return _tex(im)


func _make_warm_wall() -> Texture2D:
	## 温馨屋的墙：奶白壁纸 + 腰线 + 护墙板（640x104）
	var im := _img(W, 104)
	_fill(im, 0, 0, W, 104, Color("f4ead6"))
	for x in range(0, W, 12):
		_fill(im, x, 0, 6, 50, Color("efe2c8"))
	for y in range(6, 48, 10):
		for x in range(6, W, 24):
			var ox := 12 if (y / 10) % 2 == 0 else 0
			_fill(im, x + ox, y, 2, 2, Color("e2d0ae"))
			_fill(im, x + ox + 1, y + 1, 1, 1, Color("d9c6a2"))
	# 顶部压暗
	for y in range(6):
		_fill(im, 0, y, W, 1, Color(0.55, 0.48, 0.38, 0.30 - y * 0.04))
	# 挂镜线
	_fill(im, 0, 48, W, 2, Color("d8c3a0"))
	_fill(im, 0, 50, W, 1, Color("b9a381"))
	# 护墙板
	_fill(im, 0, 51, W, 53, Color("fbf5e6"))
	for x in range(8, W, 64):
		_fill(im, x, 58, 56, 40, Color("f6eeda"))
		_fill(im, x, 58, 56, 1, Color("e6dabf"))
		_fill(im, x, 97, 56, 1, Color("ddd0b4"))
		_fill(im, x, 58, 1, 40, Color("e6dabf"))
		_fill(im, x + 55, 58, 1, 40, Color("ddd0b4"))
	# 踢脚线
	_fill(im, 0, 100, W, 4, Color("d5c4a2"))
	_fill(im, 0, 100, W, 1, Color("e9dcc2"))
	return _tex(im)


func _make_warm_floor() -> Texture2D:
	## 温馨屋的地面：暖色木地板 + 窗外透进来的光（640x216）
	var im := _img(W, 216)
	var base := Color("c19b6d")
	_fill(im, 0, 0, W, 216, base)
	var plank := 11
	for x in range(0, W, plank):
		var c := base.lerp(Color("d0ac7c"), float((x / plank) % 3) / 3.0)
		_fill(im, x, 0, plank, 216, c)
		_fill(im, x, 0, 1, 216, Color("9c7c50"))
		_fill(im, x + 1, 0, 1, 216, Color("d8b98d"))
	# 木纹
	for x in range(3, W, 6):
		for y in range((x * 3) % 26, 216, 23):
			_fill(im, x, y, 4, 1, Color(0.70, 0.58, 0.42, 0.35))
	# 拼缝（错开，短一些）
	for x in range(0, W, plank):
		for y in range((x * 5) % 46, 216, 46):
			_fill(im, x, y, plank, 1, Color("8f7249"))
	# 墙根阴影
	for y in range(14):
		_shopmix(im, 0, y, W, 1, Color(0.25, 0.18, 0.10), 0.30 * (1.0 - float(y) / 14.0))
	# 窗光
	for y in range(216):
		for x in range(300, 640):
			var d := Vector2((x - 470) / 190.0, (y - 60) / 260.0).length()
			if d < 1.0:
				_shopmix(im, x, y, 1, 1, Color(1.0, 0.95, 0.76), 0.34 * (1.0 - d) * (1.0 - d))
	# 两侧略暗
	for x in range(60):
		_shopmix(im, x, 0, 1, 216, Color(0.20, 0.15, 0.10), 0.22 * (1.0 - float(x) / 60.0))
		_shopmix(im, W - 1 - x, 0, 1, 216, Color(0.20, 0.15, 0.10), 0.22 * (1.0 - float(x) / 60.0))
	return _tex(im)


func _make_warm_rug() -> Texture2D:
	## 浅色地毯（240x66）
	var im := _img(240, 66)
	_fill(im, 0, 0, 240, 66, Color("e6d7bd"))
	_fill(im, 6, 6, 228, 54, Color("f0e4cd"))
	_fill(im, 6, 6, 228, 1, Color("d8c7a8"))
	_fill(im, 6, 59, 228, 1, Color("d8c7a8"))
	for x in range(14, 226, 16):
		_fill(im, x, 12, 8, 2, Color("dfcdae"))
		_fill(im, x, 52, 8, 2, Color("dfcdae"))
	for y in range(20, 50, 8):
		for x in range(20, 220, 20):
			_fill(im, x, y, 3, 3, Color("d7c3a2"))
	return _tex(im)


func _warm_wife() -> void:
	if warm_talked:
		_warm_choice()
		return
	warm_talked = true
	_say([
		{"text": "「回来了？」她没抬头，手里的针线没停。", "speaker": "妻子"},
		{"text": "「锅里有汤。先洗手。」"},
		{"text": "（她的声音和记忆里一模一样。你甚至能听见厨房里水烧开的声音。）"},
	])


func _warm_child() -> void:
	_say([
		{"text": "「爸爸！」她跑过来，抱住你的腿。", "speaker": "女儿"},
		{"text": "「你今天回来得好早。」"},
		{"text": "（她的手很小，很暖。你不敢动。）"},
	])


func _warm_window() -> void:
	_say([
		{"text": "（窗外是白天。街上有人在晾衣服，邮差骑车过去，铃铛响了两声。）"},
		{"text": "（这个季节，院子里的树应该刚发新芽。）"},
	])


func _warm_choice() -> void:
	menu_id = "warm_final"
	choice_cb = Callable(self, "_warm_choice_pick").bind()
	_fill_menu("汤在锅里。窗外还是白天。她在等你说一句什么。", [
		{"letter": "A", "text": "那就住下吧"},
		{"letter": "B", "text": "再坐一会儿"},
	])
func _warm_choice_pick(letter: String) -> void:
	menu_id = ""
	choice_cb = Callable()
	if letter == "B":
		_say([{"text": "（你又坐了一会儿。汤还是热的。她没有催你。）"}])
		return
	_say([
		{"text": "（你说，那就住下吧。）"},
		{"text": "（她笑了一下，把汤往你面前推了推。窗外的光一直没有斜过去。）"},
	])
	_ending("dream")
func _shop_leave_choice() -> void:
	menu_id = "shop_leave"
	choice_cb = Callable(self, "_shop_leave_pick").bind()
	_fill_menu("他等着你开口。灯芯很短了。", [
		{"letter": "A", "text": "「我也是被逼的——那时候我没有办法。」"},
		{"letter": "B", "text": "「我很痛苦，但我想弥补。」（看着他的眼睛）"},
	])
func _shop_leave_pick(letter: String) -> void:
	menu_id = ""
	choice_cb = Callable()
	if letter == "A":
		_say([
			{"text": "「我也是被逼的——那时候我没有办法。」"},
			{"speaker": "馆主", "mood": "neutral", "text": "「被逼的。」他把灯芯按下去一点。「这话我听过很多遍。被摆上架子的，个个都这么说。」"},
			{"text": "（你低头看自己的手。手背上的皮变成了布，指缝里漏出一点棉花。）"},
			{"text": "（你张着嘴，一直在喊同一句话。没有人再听得懂。）"},
		])
		_ending("bystander")
		return
	_say([
		{"text": "（你没有反驳。你看着他的眼睛。）"},
		{"text": "「我很痛苦，但我想弥补。」"},
		{"text": "（他什么也没说。灯芯『啪』地响了一声，然后是一阵白光。）"},
	])
	grave_anim_pending = true
func _spawn_shop_door() -> void:
	var d := _add_door(196, true)
	d["to"] = R.SHOP
	d["rec"] = ""
	d["label"] = "进纪念品商店"
	d["shop"] = true
	d["zone_h"] = 210


func _near_relic() -> String:
	if room != R.HALL or not can_move:
		return ""
	# 两件遗物挨得近，取最近的那一件，否则总被前一件抢走
	var best := ""
	var best_d := 18.0
	for k in RELIC_POS.keys():
		var dd: float = p_pos.distance_to(RELIC_POS[k])
		if dd < best_d:
			best_d = dd
			best = str(k)
	return best


func _open_relic(id: String) -> void:
	var d: Dictionary = SceneData.RELIC_CARDS.get(id, {})
	if d.is_empty():
		return
	relic_open = true
	relic_no.text = "遗物说明卡 · " + str(d.get("no", ""))
	relic_title.text = str(d.get("name", ""))
	relic_meta.text = str(d.get("meta", ""))
	var lines: Array = d.get("body", [])
	relic_body.text = "\n".join(lines)
	relic_root.visible = true
	_can_move(false)


func _close_relic() -> void:
	relic_open = false
	relic_root.visible = false
	_can_move(true)


func _near_mystery() -> bool:
	if room != R.STAIR:
		return false
	# 交互点就贴在他脚边，站在模型旁边就能听
	return p_pos.distance_to(myst_foot) < 44


func _open_mystery() -> void:
	choice_cb = Callable(self, "_mystery_choice").bind()
	menu_id = "mystery"
	_fill_menu("他在呢喃。听不清，像是隔着一层蜡。", [
		{"letter": "N", "text": "凑近去听"},
		{"letter": "O", "text": "退开，别听"},
	])


func _mystery_choice(letter: String) -> void:
	if letter == "N":
		_rec("N")
		whisper_heard = true
		_save_state()
		_say([
			{"text": "你凑近了半步。那声音不是从兜帽里出来的，是从他脚下的石头里。", "speaker": "", "mood": "neutral"},
			{"text": "「……你就站在那儿。别动。我数到第三次，你就该走了。」", "speaker": "神秘人", "mood": "cold"},
			{"text": "「第一次，你回头了。第二次，你没有。这是第三次。」", "speaker": "神秘人", "mood": "cold"},
			{"text": "（他一直没有抬头。呢喃停下的地方，墙纸后面透出一线很淡的光。）", "speaker": "", "mood": "neutral"},
		])
		return
	_rec("O")
	whisper_heard = false
	_save_state()
	_say([
		{"text": "你退了两步。那点声音立刻被楼梯自己的回声盖住，像从没响过。", "speaker": "", "mood": "neutral"},
		{"text": "（他没有追上来。但你也记住了：刚才那几句里，有一个数字。）", "speaker": "", "mood": "neutral"},
	])


func _talk_daughter() -> void:
	if child_talked:
		_say([
			{"text": "（她没有再看你。糖还在手里，纸被捏得更皱了。）", "speaker": "", "mood": "neutral"},
			{"speaker": "女", "mood": "fear", "text": "「我耻于有你这样的父亲。」"},
		])
		return
	_say([
		{"text": "（她还没有到你腰高。手里那包糖，纸皱得像被人反复捏过。）", "speaker": "", "mood": "neutral"},
		{"speaker": "女", "mood": "fear", "text": "「我耻于有你这样的父亲。」"},
		{"text": "（展厅东侧的墙上，慢慢显出一扇门的轮廓。门框是湿的，像刚从雾里被搬进来。）", "speaker": "", "mood": "neutral"},
	])
	child_talked = true
	obj_stage = 1
	_update_objective()
	_save_state()
	pending_shop_door = true


func _open_wife_choice() -> void:
	choice_cb = Callable(self, "_wife_choice").bind()
	menu_id = "wife_sit"
	_fill_menu("她离你不到一步。", [
		{"letter": "A", "text": "看着她的脸"},
		{"letter": "B", "text": "在她旁边坐下"},
	])
	menu_root.visible = true
	if menu_box.get_child_count() > 0:
		menu_box.get_child(0).grab_focus()


func _wife_choice(letter: String) -> void:
	if letter == "A":
		_stare("wife")
		return
	_sit_by_wife()


func _sit_by_wife() -> void:
	wife_sit_seen = true
	_save_state()
	_can_move(false)
	await _play_video("res://art/cg_wife_sit.ogv")
	_can_move(true)
	_say([
		{"text": "「我以嫁你为辱。」", "speaker": "妻", "mood": "sad"},
	])


func _play_video(path: String) -> void:
	# .ogv 不依赖导入缓存：优先用已导入资源，没有就直接让 Theora 从 res:// 读文件
	var vs: Resource = null
	if ResourceLoader.exists(path):
		vs = load(path)
	if vs == null:
		var th := VideoStreamTheora.new()
		th.file = path
		vs = th
	if vs == null:
		print("[video] missing: ", path)
		return
	if video_layer == null:
		video_layer = CanvasLayer.new()
		video_layer.layer = 20
		add_child(video_layer)
	var vp := VideoStreamPlayer.new()
	vp.stream = vs
	vp.expand = true
	vp.volume_db = 0.0
	var bus_i := 0
	var old_mute := AudioServer.is_bus_mute(bus_i)
	var old_db := AudioServer.get_bus_volume_db(bus_i)
	AudioServer.set_bus_mute(bus_i, false)
	AudioServer.set_bus_volume_db(bus_i, 0.0)
	vp.size = Vector2(W, H)
	vp.position = Vector2.ZERO
	video_layer.add_child(vp)
	video_player = vp
	video_skip = false
	vp.play()
	while vp != null and is_instance_valid(vp) and vp.is_playing() and not video_skip:
		await get_tree().process_frame
	if vp != null and is_instance_valid(vp):
		vp.stop()
		vp.queue_free()
	AudioServer.set_bus_mute(bus_i, old_mute)
	AudioServer.set_bus_volume_db(bus_i, old_db)
	video_player = null


func _play_grave_anim() -> void:
	_can_move(false)
	if FileAccess.file_exists("res://art/cg_grave.ogv"):
		await _play_video("res://art/cg_grave.ogv")
	_ending("grave")


func _stare(kind: String) -> void:
	stared[kind] = true
	_refresh_story_icons()
	if not STATUE_SAY.has(kind):
		return
	# 彩蛋：只有"连续两次点妻子"才触发；点别的蜡像会把计数清零
	if kind == "wife":
		# 从上次点她的位置走开了，就不算“连续”
		if wife_click > 0 and p_pos.distance_to(wife_click_pos) > 40:
			wife_click = 0
		wife_click += 1
		wife_click_pos = p_pos
		if wife_click >= 2:
			wife_click = 0
			_easter_wife()
			return
	else:
		wife_click = 0
	if kind == "teacher" and not mem_seen_teacher:
		mem_seen_teacher = true
		pending_mem_door = true
	# 微动：先让蜡像"动一下"，再推 CG
	if face_spr.has(kind):
		var sp2: Sprite2D = face_spr[kind]
		var orig: Texture2D = sp2.texture
		if not face_twitch.has(kind):
			face_twitch[kind] = _make_statue(kind, 1)
		sp2.texture = face_twitch[kind]
		await get_tree().create_timer(0.12).timeout
		sp2.texture = orig
	if not _show_cg("res://art/gaze_" + kind + ".png"):
		_hide_cg()
	_say(STATUE_SAY[kind])
	# 第二句之前，画面轻微动一下
	await get_tree().create_timer(0.9).timeout
	_cg_twitch()

func _make_wax() -> ImageTexture:
	## 640x360 的蜡面：上部是晃动的蜡边，下部整片蜡黄
	var im := Image.create(640, 360, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 20261203
	var base := 214
	var wob: Array[int] = []
	for x in range(640):
		var fx := float(x)
		var wave := sin(fx * 0.0123) * 7.0 + sin(fx * 0.0311 + 1.7) * 4.0 + sin(fx * 0.0071 + 0.4) * 9.0
		var noise := rnd.randf_range(-1.6, 1.6)
		wob.append(int(round(wave + noise)))
	# 7 列滑动平均，去掉锯齿（否则边缘像毛刷）
	var smooth: Array[int] = []
	for x in range(640):
		var sum := 0
		var cnt := 0
		for dx in range(-3, 4):
			var xx: int = x + dx
			if xx >= 0 and xx < 640:
				sum += wob[xx]
				cnt += 1
		smooth.append(int(round(float(sum) / float(cnt))))
	wob = smooth
	for x in range(640):
		var top: int = base + wob[x]
		# 边缘 3px 更亮，往下渐变到实心蜡黄
		for y in range(top, 360):
			var denom: float = maxf(1.0, float(360 - top))
			var k: float = float(y - top) / denom
			var c := Color("d9c49a").lerp(Color("b89b6d"), k)
			if y - top < 3:
				c = Color("efe0bd")
			im.set_pixel(x, y, c)

	return ImageTexture.create_from_image(im)

func _start_wax_fall() -> void:
	## 蜡从底部升起，1.0s 后定住
	if wax_spr == null:
		if wax_layer == null:
			wax_layer = CanvasLayer.new()
			wax_layer.layer = 12   # 世界之上、UI 之下
			add_child(wax_layer)
		wax_spr = Sprite2D.new()
		wax_spr.centered = false
		wax_spr.texture = _make_wax()
		wax_spr.position = Vector2(0, 360)
		wax_spr.z_index = 0
		wax_layer.add_child(wax_spr)
	wax_spr.visible = true
	wax_on = true
	wax_t = 0.0

func _update_wax(delta: float) -> void:
	if not wax_on or wax_spr == null:
		return
	wax_t += delta
	var k: float = clampf(wax_t / 1.0, 0.0, 1.0)
	# 先快后慢
	var e: float = 1.0 - pow(1.0 - k, 2.2)
	wax_spr.position.y = lerpf(360.0, -30.0, e)

func _stop_wax() -> void:
	wax_on = false
	if wax_spr != null:
		wax_spr.visible = false

func _easter_wife() -> void:
	easter_wife_n += 1
	## 彩蛋：不改 my_path、不改 death/cycle、不进结局分支
	print("[easter] wife x2")
	if not _show_cg("res://art/cg_easter_wife.png"):
		_hide_cg()
	_say([
		{"text": "你第二次伸手，指尖碰到的是她的手。"},
		{"text": "她转过来，问了一句：\"路上堵不堵？\""},
		{"text": "……", "speaker": "妻", "mood": "empty"},
		{"text": "你张了张嘴。这一次，她没有走。"},
	])

func _tween_world(dy: float) -> void:
	if deco == null or ysort == null:
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(deco, "position:y", dy, 0.18)
	tw.tween_property(ysort, "position:y", dy, 0.18)

func _end_say() -> void:
	dlg.visible = false
	portrait.visible = false
	speaker_label.visible = false
	speaker_label.text = ""
	_tween_world(0.0)
	_can_move(true)
	_eli_maybe_hint()
	# 跟女儿说完最后一句：东墙那扇门才显出来
	if pending_shop_door and room == R.WAX:
		pending_shop_door = false
		_spawn_shop_door()
	# 雾里那扇门：读完两句再进馆
	if fog_door_pending and room == R.FOG:
		fog_door_pending = false
		_go(R.HALL)
		return
	# 刚凝视完老师：立刻重建蜡像厅，让北墙那扇门出现
	if pending_mem_door and room == R.WAX:
		pending_mem_door = false
		spawn_override = p_pos
		_build()
		_say([{"text": "北墙上，多了一扇不属于这里的门。"}])
	if grave_anim_pending:
		grave_anim_pending = false
		_play_grave_anim()
	if pending_ending.is_empty():
		_hide_cg()
	if not pending_ending.is_empty():
		var p := pending_ending
		pending_ending = {}
		_finish_ending(p)

func _say(seq: Array) -> void:
	say_queue = seq
	say_i = 0
	dlg.visible = true
	prompt.visible = false
	_can_move(false)
	_tween_world(-58.0)
	_apply_line()

func _apply_line() -> void:
	if say_i >= say_queue.size():
		_end_say()
		return
	var it: Dictionary = say_queue[say_i]
	dlg_label.text = str(it.get("text", ""))
	var sp := str(it.get("speaker", ""))
	speaker_label.text = sp
	speaker_label.visible = sp != ""
	var mood := str(it.get("mood", "neutral"))
	var mt := _mood_portrait(sp, mood)
	var has_p: bool = mt != null or (sp == "你" and portrait_tex != null)
	portrait.visible = has_p
	if has_p:
		portrait.texture = mt if mt != null else portrait_tex
		portrait.modulate = _mood_color(mood)
		dlg_label.position = Vector2(84, 18)
		dlg_label.size = Vector2(382, 42)
		speaker_label.position = Vector2(238, 272)
	else:
		dlg_label.position = Vector2(14, 10)
		dlg_label.size = Vector2(450, 48)

func _mood_color(mood: String) -> Color:
	match mood:
		"sad":
			return Color(0.78, 0.85, 1.0)
		"angry":
			return Color(1.0, 0.78, 0.74)
		"empty":
			return Color(0.70, 0.72, 0.76)
		"annoyed":
			return Color(0.86, 0.84, 0.90)
		_:
			return Color(1, 1, 1)

func _next_line() -> void:
	say_i += 1
	_apply_line()

# 说话人 → 立绘文件名前缀（art/portrait/<stem>_<mood>.png，第二批蜡像立绘）
const SPEAKER_STEM := {
	"父 · 母": "parents", "妻": "wife", "女": "daughter", "老师": "teacher",
	"我": "self", "馆主": "keeper", "你": "player", "伊莱": "eli",
}

func _mood_portrait(speaker: String, mood: String) -> Texture2D:
	## 缺图逐级回落：情绪图 → neutral 图 → 根目录旧文件（仅男主）→ null（隐藏，绝不拿别人的脸）
	var stem := str(SPEAKER_STEM.get(speaker, ""))
	if stem == "":
		return null
	var cands := ["res://art/portrait/%s_%s.png" % [stem, mood], "res://art/portrait/%s_neutral.png" % stem]
	if stem == "player":
		cands.append("res://art/portrait_player_shirt_%s.png" % mood)
		cands.append("res://art/portrait_player_shirt.png")
		cands.append("res://art/portrait_player_%s.png" % mood)
		cands.append("res://art/portrait_player.png")
	for c in cands:
		var t := _try_tex(c)
		if t != null:
			return t
	# 最后兜底：该角色目录下的任意一张（按名排序取第一张），别让对话缺脸
	var dir := DirAccess.open("res://art/portrait")
	if dir != null:
		var names: Array[String] = []
		dir.list_dir_begin()
		var fn := dir.get_next()
		while fn != "":
			if fn.begins_with(stem + "_") and fn.ends_with(".png"):
				names.append(fn)
			fn = dir.get_next()
		dir.list_dir_end()
		names.sort()
		if not names.is_empty():
			return _try_tex("res://art/portrait/" + names[0])
	return null

func _load_portrait() -> void:
	var tex: Texture2D = null
	for p in ["res://art/portrait_player_cut.png", "res://art/portrait_player.png"]:
		if not ResourceLoader.exists(p) and not FileAccess.file_exists(p):
			continue
		if ResourceLoader.exists(p):
			var r := load(p)
			if r is Texture2D:
				tex = r
				break
		var im := Image.new()
		if im.load(p) == OK:
			im.convert(Image.FORMAT_RGBA8)
			var used := im.get_used_rect()
			tex = ImageTexture.create_from_image(im.get_region(used) if used.size.x >= 8 and used.size.y >= 8 else im)
			break
	if tex == null:
		print("[portrait] 载入失败")
		return
	portrait_tex = tex
	print("[portrait] ", portrait_tex.get_size())

func _show_dialog(text: String) -> void:
	_say([{"text": text}])


func _go(target: R) -> void:
	if fading:
		return
	fading = true
	_can_move(false)
	dlg.visible = false
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.22)
	tw.tween_callback(func() -> void:
		room = target
		_build()
	)
	tw.tween_property(fade, "color:a", 0.0, 0.22)
	tw.tween_callback(func() -> void:
		fading = false
		_can_move(true)
		_eli_maybe_hint()
		if pending_after_go != "":
			var pid := pending_after_go
			pending_after_go = ""
			_ending(pid)
	)

# ================================================================ 决策树
const NODES := {
	"n1":  {"room": 0, "pos": Vector2(320, 156), "pre": []},
	"n2c": {"room": 7, "pos": Vector2(180, 262), "pre": ["C"]},   # 浅层迷雾街区
	"n3d": {"room": 1, "pos": Vector2(520, 240), "pre": ["D"]},
	"n3e": {"room": 2, "pos": Vector2(178, 214), "pre": ["E", "I"]},
	"n4j": {"room": 2, "pos": Vector2(250, 250), "pre": ["J"]},
	"n5l": {"room": 2, "pos": Vector2(340, 288), "pre": ["L"]},
	"n6n": {"room": 2, "pos": Vector2(440, 220), "pre": ["N"]},
	"n5m": {"room": 2, "pos": Vector2(520, 268), "pre": ["M"]},
	"n6p": {"room": 3, "pos": Vector2(320, 172), "pre": ["S", "P"]},
	"n7t": {"room": 3, "pos": Vector2(190, 268), "pre": ["T"]},
	"n7u": {"room": 3, "pos": Vector2(520, 244), "pre": ["U"]},
	"n8":  {"room": 4, "pos": Vector2(320, 176), "pre": ["W", "X"]},
	"n9":  {"room": 4, "pos": Vector2(430, 252), "pre": ["Z2"]},
	"n10": {"room": 4, "pos": Vector2(350, 184), "pre": ["Z3"]},
}

# ================================================================
# 雾街：和馆外不是一张图 —— 夜里的街，一整排一模一样的店铺，
# 湿石板、水光、街对面的楼影压在画面下缘。
# ================================================================
func _tri(im: Image, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var mn := int(floor(min(a.y, min(b.y, c.y))))
	var mx := int(ceil(max(a.y, max(b.y, c.y))))
	mn = max(mn, 0)
	mx = min(mx, im.get_height() - 1)
	for y in range(mn, mx + 1):
		var xs: Array = []
		var edge: Array = [[a, b], [b, c], [c, a]]
		for e in edge:
			var p0: Vector2 = e[0]
			var p1: Vector2 = e[1]
			if absf(p1.y - p0.y) < 0.0001:
				continue
			var t: float = (float(y) + 0.5 - p0.y) / (p1.y - p0.y)
			if t < 0.0 or t > 1.0:
				continue
			xs.append(p0.x + (p1.x - p0.x) * t)
		if xs.size() < 2:
			continue
		xs.sort()
		var x0: int = int(floor(xs[0]))
		var x1: int = int(ceil(xs[xs.size() - 1]))
		for x in range(max(x0, 0), min(x1, im.get_width() - 1) + 1):
			im.set_pixel(x, y, col)

func _quad(im: Image, a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	_tri(im, a, b, c, col)
	_tri(im, a, c, d, col)

func _make_street_bg(dense: bool = false) -> ImageTexture:
	var im := _img(W, H)
	var vpx := float(W) * 0.5
	var vpy := 150.0
	var fog := Color("c3ccd5")
	var fog_low := Color("a8b3bf")

	# 1. 雾天底色：越靠地平线越白
	for y in range(0, H):
		var t := clampf(float(y) / vpy, 0.0, 1.0)
		var c: Color = Color("b9c3ce").lerp(fog, t)
		if y > int(vpy):
			c = fog_low.lerp(Color("6c7581"), clampf((float(y) - vpy) / 200.0, 0.0, 1.0))
		_fill(im, 0, y, W, 1, c)

	# 2. 路面：从灭点铺到画面底，两侧留人行道
	var road_l: Array = []
	var road_r: Array = []
	for i in range(0, 13):
		var t: float = float(i) / 12.0
		var y: float = lerpf(vpy, float(H) + 4.0, t)
		var half: float = lerpf(6.0, 190.0, pow(t, 1.55))
		road_l.append(Vector2(vpx - half, y))
		road_r.append(Vector2(vpx + half, y))
	for i in range(0, 12):
		var a0: Vector2 = road_l[i]
		var a1: Vector2 = road_l[i + 1]
		var b1: Vector2 = road_r[i + 1]
		var b0: Vector2 = road_r[i]
		var shade: Color = Color("59626d").lerp(Color("4a525c"), float(i) / 12.0)
		_quad(im, a0, a1, b1, b0, shade)
	# 湿路面的反光带
	for i in range(0, 12):
		var a0: Vector2 = road_l[i]
		var a1: Vector2 = road_l[i + 1]
		var t := float(i) / 12.0
		var inner: float = lerpf(1.0, 34.0, pow(t, 1.4))
		_quad(im,
			Vector2(vpx - inner * 0.5, a0.y), Vector2(vpx - inner * 0.5, a1.y),
			Vector2(vpx + inner * 0.5, a1.y), Vector2(vpx + inner * 0.5, a0.y),
			Color("6a7481").lerp(Color("5a636e"), t))
	# 路缘石
	for side in range(2):
		var sgn := -1.0 if side == 0 else 1.0
		for i in range(0, 12):
			var p0 := Vector2(vpx + sgn * lerpf(6.0, 190.0, pow(float(i) / 12.0, 1.55)), lerpf(vpy, H + 4.0, float(i) / 12.0))
			var p1 := Vector2(vpx + sgn * lerpf(6.0, 190.0, pow(float(i + 1) / 12.0, 1.55)), lerpf(vpy, H + 4.0, float(i + 1) / 12.0))
			var w: float = lerpf(1.0, 7.0, pow(float(i) / 12.0, 1.3))
			_quad(im, p0, p1, Vector2(p1.x + sgn * w, p1.y), Vector2(p0.x + sgn * w, p0.y), Color("7b8592").lerp(Color("5f6874"), float(i) / 12.0))

	# 3. 两侧连排小楼（远 → 近）
	var r_list := [0.10, 0.16, 0.24, 0.34, 0.46, 0.60, 0.76, 0.95]
	for side in range(2):
		var sgn := -1.0 if side == 0 else 1.0
		for k in range(0, r_list.size() - 1):
			var r0: float = r_list[k]
			var r1: float = r_list[k + 1]
			var e0: float = vpx + sgn * (26.0 + 300.0 * r0)
			var e1: float = vpx + sgn * (26.0 + 300.0 * r1)
			var y0: float = vpy + 206.0 * r0
			var y1: float = vpy + 206.0 * r1
			var hf: float = [1.0, 0.80, 1.14, 0.88, 1.06, 0.82, 1.0][k % 7]
			var h0: float = 250.0 * r0 * hf
			var h1: float = 250.0 * r1 * hf
			var near: float = float(k) / float(r_list.size() - 2)
			var wall: Color = Color("59636e").lerp(Color("454d57"), near)
			# 楼体
			_quad(im, Vector2(e0, y0), Vector2(e1, y1), Vector2(e1, y1 - h1), Vector2(e0, y0 - h0), wall)
			# 两栋之间的竖缝，读出"一栋一栋"
			_quad(im, Vector2(e0, y0), Vector2(e0 + sgn * max(1.5, 3.0 * r0), y0),
				Vector2(e0 + sgn * max(1.5, 3.0 * r0), y0 - h0), Vector2(e0, y0 - h0), wall.darkened(0.38))
			# 山墙（三角顶）
			var px0 := e0 + sgn * 12.0 * (0.4 + r0)
			var px1 := e1 + sgn * 12.0 * (0.4 + r1)
			_tri(im, Vector2(e0, y0 - h0), Vector2(e1, y1 - h1),
				Vector2((e0 + e1) * 0.5 + sgn * 10.0, (y0 - h0 + y1 - h1) * 0.5 - 26.0 * r1), wall.darkened(0.12))
			# 屋檐线
			_quad(im, Vector2(e0, y0 - h0), Vector2(e1, y1 - h1),
				Vector2(e1, y1 - h1 + 2.0 * r1 + 1.0), Vector2(e0, y0 - h0 + 2.0 * r0 + 1.0), wall.lightened(0.18))
			# 烟囱
			if k % 2 == 0:
				var cx: float = e0 + sgn * 10.0 * (0.3 + r0)
				var cy: float = y0 - h0 - 8.0 * r0
				_quad(im, Vector2(cx, cy), Vector2(cx + sgn * 8.0 * r0, cy),
					Vector2(cx + sgn * 8.0 * r0, cy - 16.0 * r0), Vector2(cx, cy - 16.0 * r0), wall.darkened(0.2))
			# 底层店面：暗窗 + 雨篷
			var sy0 := y0
			var sy1 := y1
			var sh0 := 62.0 * r0
			var sh1 := 62.0 * r1
			_quad(im, Vector2(e0, sy0), Vector2(e1, sy1), Vector2(e1, sy1 - sh1), Vector2(e0, sy0 - sh0), wall.darkened(0.28))
			var gw0 := 30.0 * r0 + 6.0
			var gw1 := 30.0 * r1 + 6.0
			_quad(im, Vector2(e0 + sgn * 10.0 * r0, sy0 - 8.0 * r0), Vector2(e1 + sgn * 10.0 * r1, sy1 - 8.0 * r1),
				Vector2(e1 + sgn * 10.0 * r1, sy1 - 8.0 * r1 - gw1), Vector2(e0 + sgn * 10.0 * r0, sy0 - 8.0 * r0 - gw0),
				Color("6f7a86").lerp(wall, 0.45))
			# 雨篷（横条纹）
			var aw0 := 7.0 * r0 + 2.0
			var aw1 := 7.0 * r1 + 2.0
			_quad(im, Vector2(e0, sy0 - sh0 + aw0), Vector2(e1, sy1 - sh1 + aw1),
				Vector2(e1, sy1 - sh1), Vector2(e0, sy0 - sh0), Color("5b4a48").lerp(wall, 0.25))
			# 窗（两层）+ 窗台花箱
			for row in range(2):
				var wy: float = y0 - h0 * (0.34 + 0.30 * float(row))
				var wx: float = e0 + sgn * 16.0 * (0.5 + r0)
				var ww: float = 20.0 * r0 + 2.0
				var wh: float = 26.0 * r0 + 3.0
				_quad(im, Vector2(wx, wy), Vector2(wx + sgn * ww, wy),
					Vector2(wx + sgn * ww, wy - wh), Vector2(wx, wy - wh), Color("8f9aa6").lerp(wall, 0.35))
				if row == 0:
					var bx: float = wx + sgn * ww * 0.5
					_quad(im, Vector2(bx - 7.0 * r0 - 1.0, wy + 2.0), Vector2(bx + 7.0 * r0 + 1.0, wy + 2.0),
						Vector2(bx + 7.0 * r0 + 1.0, wy + 5.0 * r0 + 1.0), Vector2(bx - 7.0 * r0 - 1.0, wy + 5.0 * r0 + 1.0), Color("3a3028"))
					_quad(im, Vector2(bx - 6.0 * r0, wy + 1.5), Vector2(bx + 6.0 * r0, wy + 1.5),
						Vector2(bx + 6.0 * r0, wy - 1.0 - 2.0 * r0), Vector2(bx - 6.0 * r0, wy - 1.0 - 2.0 * r0), Color("5e6f4a"))
					_fill(im, int(bx), int(wy - 1.0), 1, 1, Color("b46a72"))
					_fill(im, int(bx) - max(1, int(3.0 * r0)), int(wy - 1.0), 1, 1, Color("c98b6a"))
					_fill(im, int(bx) + max(1, int(3.0 * r0)), int(wy - 1.0), 1, 1, Color("a8c07a"))

	# 4. 路灯：沿两侧往雾里退
	var lamp_r := [0.92, 0.70, 0.52, 0.38, 0.27, 0.19]
	for side in range(2):
		var sgn := -1.0 if side == 0 else 1.0
		for k in range(lamp_r.size()):
			var r: float = lamp_r[k]
			var lx: float = vpx + sgn * (26.0 + 300.0 * r) * 1.06
			var ly: float = vpy + 206.0 * r
			var ph: float = 120.0 * r + 8.0
			_fill(im, int(lx) - max(1, int(2.0 * r)), int(ly - ph), max(2, int(3.0 * r)), int(ph), Color("2b323b"))
			var lan: float = max(2.0, 9.0 * r)
			_fill(im, int(lx - lan * 0.5), int(ly - ph - lan), int(lan), int(lan), Color("3a424d"))
			_fill(im, int(lx - lan * 0.4), int(ly - ph - lan + 1), max(1, int(lan * 0.8)), max(1, int(lan * 0.7)), Color("e8c98a"))
			_sprite_px_into(im, lx, ly - ph - lan * 0.6, 26.0 * r + 10.0, Color(1.0, 0.86, 0.62), 0.20)

	# 5. 雾层：越远越糊
	for y in range(0, H):
		var dy: float = absf(float(y) - vpy)
		var a: float = exp(-dy / (86.0 if not dense else 104.0)) * (0.86 if dense else 0.74)
		if y > int(vpy):
			a = max(a, clampf((float(y) - vpy) / 240.0, 0.0, 1.0) * (0.30 if dense else 0.16))
		for x in range(0, W):
			var c: Color = im.get_pixel(x, y)
			im.set_pixel(x, y, c.lerp(fog if y <= int(vpy) else Color("9aa5b1"), a))

	# 6. 尽头那扇发白的门
	var dx: int = int(vpx) - 16
	var dy: int = int(vpy) - 30
	_fill(im, dx - 2, dy - 2, 36, 62, Color("c9d2db"))
	_fill(im, dx, dy, 32, 58, Color("d8e0e8"))
	_fill(im, dx + 3, dy + 3, 26, 52, Color("aeb9c4"))
	return _tex(im)

func _sprite_px_into(im: Image, cx: float, cy: float, rad: float, col: Color, a: float) -> void:
	var r := int(rad)
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var d: float = sqrt(float(x * x + y * y)) / max(1.0, rad)
			if d > 1.0:
				continue
			var px: int = int(cx) + x
			var py: int = int(cy) + y
			if px < 0 or py < 0 or px >= im.get_width() or py >= im.get_height():
				continue
			var c: Color = im.get_pixel(px, py)
			im.set_pixel(px, py, c.lerp(col, a * (1.0 - d) * (1.0 - d)))

func _make_marker() -> ImageTexture:
	var im := _img(14, 14)
	var c := Color("e6b25c")
	for y in range(14):
		for x in range(14):
			var dx := absf(x - 6.5)
			var dy := absf(y - 6.5)
			if dx + dy < 6.2:
				_px(im, x, y, c if dx + dy > 3.4 else c.lightened(0.25))
	return _tex(im)

func _story_room() -> int:
	# 剧情节点按房间本身匹配；浅层雾有自己的 n2c
	return int(room)


func _draw_nodes() -> void:
	node_marks.clear()
	for id in NODES:
		var n: Dictionary = NODES[id]
		if int(n["room"]) != _story_room():
			continue
		var pos: Vector2 = n["pos"]
		var sp := _sprite(_make_marker(), pos + Vector2(-7, -40), -42)
		sp.name = "mark_" + str(id)
		var gl := _sprite_px(_glow(40, Color(1.0, 0.78, 0.42), 0.16), pos + Vector2(-20, -60), -43)
		node_marks.append({"id": str(id), "pos": pos, "room": int(room), "sprite": sp, "glow": gl})

func _node_open(pre: Array) -> bool:
	if pre.is_empty():
		return my_path.is_empty()
	if my_path.is_empty():
		return false
	return pre.has(str(my_path[my_path.size() - 1]))

func _refresh_nodes() -> void:
	for m in node_marks:
		var id := str(m["id"])
		var n: Dictionary = NODES[id]
		var vis := _node_open(n["pre"])
		m["sprite"].visible = vis
		m["glow"].visible = vis

func _open_menu(id: String) -> void:
	wife_click = 0
	if not SceneData.TREE_NODES.has(id):
		return
	menu_id = id
	choice_cb = Callable()
	var n: Dictionary = SceneData.TREE_NODES[id]
	_fill_menu(str(n["prompt"]), n["options"])

func _fill_menu(title: String, options: Array) -> void:
	menu_title.text = title
	for c in menu_box.get_children():
		c.queue_free()
	menu_letters.clear()
	menu_sel = 0
	for o in options:
		var b := Button.new()
		b.text = str(o["letter"]) + "　" + str(o["text"])
		b.custom_minimum_size = Vector2(300, 24)
		b.add_theme_font_size_override("font_size", 10)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(_on_choice.bind(menu_id, str(o["letter"])))
		menu_box.add_child(b)
		menu_letters.append(str(o["letter"]))
	menu_root.visible = true
	if menu_box.get_child_count() > 0:
		menu_box.get_child(0).grab_focus()
	_can_move(false)
	prompt.visible = false

func _on_choice(id: String, letter: String) -> void:
	menu_root.visible = false
	if choice_cb.is_valid():
		var cb := choice_cb
		choice_cb = Callable()
		cb.call(letter)
		return
	_choose(letter)

func _rec(letter: String) -> void:
	if letter == "":
		return
	my_path.append(letter)
	_save_state()
	_update_hud()
	_update_objective()
	_refresh_nodes()

func _qualified() -> bool:
	if my_path.size() < SceneData.TRUE_LINE.size():
		return false
	for i in range(SceneData.TRUE_LINE.size()):
		if str(my_path[i]) != str(SceneData.TRUE_LINE[i]):
			return false
	return true

func _choose(letter: String) -> void:
	_refresh_nodes()
	match letter:
		"A":
			_rec("A")
			_go(R.HALL)
		"B":
			_ending("sink")
		"C":
			_rec("C")
			spawn_override = Vector2(520, 312)
			_go(R.FOG)
		"F":
			_ending("lost_f")
		"G":
			_rec("G")
			_go(R.HALL)
		"H":
			_ending("lost_h")
		"J":
			_rec("J")
			cam.enabled = false
			_go(R.STAIRSIDE)
			p_pos = Vector2(250, 278)
		"K":
			_ending("quiet")
		"L":
			_rec("L")
			p_pos = Vector2(340, 316)
		"M":
			_rec("M")
			p_pos = Vector2(520, 292)
		"N":
			_rec("N")
			p_pos = Vector2(440, 244)
		"O":
			_ending("trapped")
		"P":
			_rec("P")
			_go(R.WAX)
		"Q":
			_ending("sad")
		"R":
			_ending("reckless")
		"S":
			_rec("S")
			_go(R.WAX)
		"T":
			_rec("T")
			p_pos = Vector2(190, 292)
		"U":
			_rec("U")
			p_pos = Vector2(520, 268)
		"V":
			_ending("assimilated")
		"W":
			_rec("W")
			_go(R.STREET)
		"Y":
			_ending("devoured")
		"Z1":
			if _qualified():
				_ending("true_we")
			else:
				_ending("dream", SceneData.DREAM_HEAD_Z1)
		"Z2":
			_rec("Z2")
			p_pos = Vector2(430, 276)
		"Z3":
			_rec("Z3")
			p_pos = Vector2(350, 204)
		"Z4":
			_rec("Z4")
			pending_after_go = "starve"
			_go(R.STAIR)
		"Z5":
			if _qualified():
				_ending("true_selfish")
			else:
				_ending("dream", SceneData.DREAM_HEAD_Z5)
		"Z6":
			_ending("changed")

# ================================================================ 结局
func _ending(id: String, head: Array = []) -> void:
	obj_stage = 3
	_update_objective()
	if not pending_ending.is_empty():
		return
	if not SceneData.ENDINGS.has(id):
		return
	var e: Dictionary = SceneData.ENDINGS[id]
	var lines: Array = head.duplicate()
	lines.append_array(e["lines"])
	var seq: Array = []
	for s in lines:
		seq.append({"text": str(s)})
	pending_ending = {"kind": str(e["kind"]), "title": str(e["title"])}
	var cg_path := "res://art/cg_" + id + ".png"
	if id == "grave":
		cg_path = "res://art/cg_true_end.png"
	if SceneData.ENDINGS.has(id):
		var want := str(SceneData.ENDINGS[id].get("cg", ""))
		if want != "" and (ResourceLoader.exists(want) or FileAccess.file_exists(want)):
			cg_path = want
	if (id == "true_we" or id == "true_selfish") and not ResourceLoader.exists(cg_path) and not FileAccess.file_exists(cg_path):
		cg_path = "res://art/cg_true_end.png"
	if not _show_cg(cg_path):
		_hide_cg()
	_say(seq)

func _finish_ending(p: Dictionary) -> void:
	if str(p.get("kind", "death")) != "true":
		_start_wax_fall()
	var kind := str(p["kind"])
	_hide_cg()
	if kind == "death":
		death_n += 1
	elif kind == "cycle":
		cycle_n += 1
	_save_state()
	_update_hud()
	card_title.text = "—— 结局 · " + str(p["title"]) + " ——"
	if kind == "true":
		card_body.text = "轮回 %d 次　·　死亡 %d 次" % [cycle_n, death_n]
		card_hint.text = "（F9 清空存档，可以从头再走一次。）"
		card.visible = true
	else:
		card_body.text = "死亡 %d 次　·　轮回 %d 次" % [death_n, cycle_n]
		card_hint.text = ""
		card.visible = true
		await get_tree().create_timer(2.6).timeout
		if card.visible and card_hint.text == "":
			card.visible = false
			_reset_run()

var f9_down_at := 0.0
var f9_hint_on := false

func _f9_tick() -> void:
	if f9_down_at <= 0.0:
		return
	if Input.is_key_pressed(KEY_F9):
		if not f9_hint_on and Time.get_ticks_msec() - f9_down_at > 420:
			f9_hint_on = true
			if dlg.visible or menu_root.visible or card.visible:
				pass
			else:
				prompt.text = "继续按住 F9 会清空存档。松手就是放弃。"
				prompt.visible = true
		if Time.get_ticks_msec() - f9_down_at > 1400:
			f9_down_at = 0.0
			f9_hint_on = false
			_clear_save()
			return
	else:
		f9_down_at = 0.0
		if f9_hint_on:
			f9_hint_on = false
			_update_prompt()

func _f9_confirm() -> void:
	if menu_root != null and menu_root.visible:
		return
	if dlg != null and dlg.visible:
		_end_say()
	menu_id = "f9_confirm"
	choice_cb = Callable(self, "_f9_pick").bind()
	_fill_menu("清空存档？死亡次数与轮回次数都会归零，不能撤回。", [
		{"letter": "A", "text": "是，清空"},
		{"letter": "B", "text": "算了"},
	])

func _f9_pick(letter: String) -> void:
	if str(letter).to_upper() == "A":
		_clear_save()
		menu_root.visible = false
		_can_move(true)
	else:
		menu_root.visible = false
		_can_move(true)
		_update_prompt()

func _clear_save() -> void:
	# 清档必须是"任意界面状态下都安全"的操作：先收掉所有叠层，再回起点
	if clear_busy:
		return
	clear_busy = true
	my_path.clear()
	death_n = 0
	cycle_n = 0
	eli_met = false
	eli_seen.clear()
	eli_hint.clear()
	eli_intro = false
	hall_track_hint = false
	wax_track_hint = false
	whisper_heard = false
	wife_sit_seen = false
	stared.clear()
	# 清档也要把"商店 / 楼梯 / 女儿"这些一次性剧情标记一起归零，否则重开档会少掉整条故事线
	shop_seen = false
	shop_done = false
	shop_item = ""
	shop_case_hits = 0
	stair_door_gone = false
	child_talked = false
	eli_waiting = false
	_set_eli_sulk(false)
	intro_pending = (room == R.OUT)
	pending_mem_door = false
	pending_ending = {}
	pending_after_go = ""
	_stop_wax()
	_save_state()
	if card.visible:
		card.visible = false
		card_hint.text = ""
	if menu_root.visible:
		menu_root.visible = false
	if dlg.visible:
		_end_say()
	spawn_override = Vector2.ZERO
	# 清档后先别急着弹“可以去找他”的提示，等这两句说完再提示
	eli_hint["gate"] = true
	_go(R.OUT)
	intro_pending = true
	await _wait_fade_done()
	clear_busy = false
	_say([{"text": "永久存档已清空。轮回从零开始。"},
		{"text": "（这次你从雾里重新站到门外。台阶、门、还有那些蜡像，都还没被数过。）"}])


func _wait_fade_done() -> void:
	## 等淡入淡出跑完；万一 tween 被打断，超时后强制复位，避免黑屏/看起来卡死
	var t := 0.0
	while fading and t < 1.6:
		await get_tree().process_frame
		t += get_process_delta_time()
	if fading:
		fading = false
		if fade != null:
			fade.color = Color(0, 0, 0, 0)
		_can_move(true)

func _reset_run() -> void:
	_stop_wax()
	my_path.clear()
	_save_state()
	pending_ending = {}
	_go(R.OUT)

# ================================================================ 存档
# ================================================================ 伊莱（镜像自我）
var stared := {}
var story_icons := {}
var ui_layer: CanvasLayer = null
var fairy_glow: Sprite2D = null
var myst_glow: Sprite2D = null
var myst_foot := Vector2.ZERO
var fairy_t := 0.0
var walk_bottom := FLOOR_BOTTOM
var void_hand: Node2D = null
var void_t := 0.0
var eye_root: Node2D = null
var eye_iris: Sprite2D = null
var eye_pupil: Sprite2D = null
var eye_lid_up: Sprite2D = null
var eye_lid_dn: Sprite2D = null
var eye_off := Vector2.ZERO
var void_hand_base_y := 324.0
var void_hand_base_scale := 0.82
var eye_squint := 0.0
var still_t := 0.0
var idle_t := 0.0
var hint_spr: Sprite2D = null
var eli_seen := {}          # 段名 -> true
var eli_hint := {}          # 段名 -> 已提示过"可以去找他"
var eli_intro := false      # 馆外那段身份介绍是否已经讲过
var eli_waiting := false    # 门口叫你没应之后，他站在原地等你留意
var eli_sulk := false       # 他略微不满的那一瞬（贴图压暗一档）
var intro_pending := false  # 进场后待播的伊莱身份介绍
var pending_after_go := ""  # 换场淡入结束后要接的结局 id
var eli_note: Label
var last_room := R.OUT
var mem_narrate := false
var eli_met := false

func _update_idle_hint(delta: float) -> void:
	## 连续 60s 没有任何交互，伊莱在房间另一侧半透明现身一次，6 秒后消失。不弹窗、不传送。
	if con_open or dlg.visible or menu_root.visible or card.visible:
		idle_t = 0.0
		return
	var moving := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D) \
		or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)
	if moving:
		idle_t = 0.0
		return
	idle_t += delta
	if idle_t < 60.0 or not _eli_room():
		return
	idle_t = 0.0
	if hint_spr != null:
		return
	var sp := _add_prop(_make_eli(), _eli_pos(), Vector2(18, 8), 18, 0)
	sp.modulate = Color(1, 1, 1, 0.35)
	hint_spr = sp
	await get_tree().create_timer(6.0).timeout
	if hint_spr != null:
		hint_spr.queue_free()
		hint_spr = null

func _eli_room() -> bool:
	# 忆室是"终于可以停下的地方"，他不该出现在那儿
	return room == R.OUT or room == R.HALL or room == R.STAIR or room == R.STREET \
		or room == R.WAX or room == R.FOG

func _eli_pos() -> Vector2:
	match room:
		R.OUT:
			return Vector2(420, 262)
		R.HALL:
			return Vector2(250, 282)
		R.STAIR:
			return Vector2(200, 302)
		R.STREET:
			return Vector2(510, 300)
		R.WAX:
			# 忆室那扇门出现后，他挪到门边等（同一场景始终只有一个伊莱）
			if mem_seen_teacher:
				return Vector2(126, 206)
			return Vector2(596, 300)
		R.FOG:
			return Vector2(396, 300)
	return Vector2.ZERO

const ELI_BY_ROOM := {
	R.OUT: ["gate"],
	R.HALL: ["hall"],
	R.STAIR: ["parents"],
	R.STREET: ["street"],
	R.WAX: ["wax_first", "wife_pre", "daughter", "teacher", "self"],
	R.FOG: ["fog"],
}

func _eli_next_seg() -> String:
	# 忆室的门一出现，先让他把门口这段说完
	if room == R.WAX and mem_seen_teacher and not eli_seen.has("mem_door"):
		return "mem_door"
	var pool: Array = ELI_BY_ROOM.get(room, [])
	for k in pool:
		if not eli_seen.has(k):
			return str(k)
	return ""

## 当前房间有新对话、且这一段还没提示过 → 冒一句心声（不阻塞、不强制）
func _set_eli_sulk(on: bool) -> void:
	eli_sulk = on
	if eli_spr != null and is_instance_valid(eli_spr):
		eli_spr.modulate = Color(0.80, 0.78, 0.84) if on else Color(1, 1, 1)

func _eli_maybe_hint() -> void:
	if eli_note == null or dlg.visible or fading:
		return
	var seg := _eli_next_seg()
	if seg == "" or eli_hint.has(seg) or not _eli_room():
		return
	eli_hint[seg] = true
	_save_state()
	_note("（他好像在那儿。过去说两句吧——不去也行。）")

func _note(txt: String) -> void:
	eli_note.text = txt
	eli_note.visible = true
	eli_note.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(eli_note, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.6)
	tw.tween_property(eli_note, "modulate:a", 0.0, 0.9)
	tw.tween_callback(func() -> void:
		eli_note.visible = false
	)

func _talk_eli() -> void:
	var seg := _eli_next_seg()
	if seg == "":
		# 这张图该说的都说了：不再拿别的地图的话来顶，免得每个场景像在复读
		_note("（他没有再看你。这张图里，他已经没有别的话要说。）")
		return
	eli_seen[seg] = true
	eli_met = true
	_save_state()
	var lines: Array = []
	for l in SceneData.ELI_DIALOGS[seg]:
		lines.append({"text": l["text"], "speaker": l["speaker"], "mood": l["mood"]})
	_say(lines)

const SAVE_PATH := "user://wax_25d_save.json"

var debug_no_save := false
var clear_busy := false  # 探针/测试用：置 true 就不写存档

func _save_state() -> void:
	if debug_no_save:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"death": death_n,
		"cycle": cycle_n,
		"path": my_path,
		"eli_met": eli_met,
		"eli_seen": eli_seen,
		"eli_hint": eli_hint,
		"wife_sit": wife_sit_seen,
		"whisper": whisper_heard,
		"stair_door_gone": stair_door_gone,
		"child_talked": child_talked,
		"shop_done": shop_done,
		"shop_seen": shop_seen,
		"shop_item": shop_item,
		"my_path": my_path,
		"stared": stared,
		"room": int(room),
		"pos": [p_pos.x, p_pos.y],
		"vol": vol_step,
		"muted": _muted,
	}))
	f.close()

func _update_hud() -> void:
	if hud == null:
		return
	var extra := ""
	if my_path.size() > 0:
		extra = "　　" + "/".join(my_path)
	hud.text = "死亡 %d　·　轮回 %d" % [death_n, cycle_n] + extra

func _load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return
	death_n = int(d.get("death", 0))
	cycle_n = int(d.get("cycle", 0))
	eli_met = bool(d.get("eli_met", d.get("carl_met", false)))   # 兼容旧档
	var cs = d.get("eli_seen", d.get("carl_seen", {}))
	if typeof(cs) == TYPE_DICTIONARY:
		eli_seen = cs
	var ch = d.get("eli_hint", {})
	if typeof(ch) == TYPE_DICTIONARY:
		eli_hint = ch
	wife_sit_seen = bool(d.get("wife_sit", false))
	whisper_heard = bool(d.get("whisper", false))
	stair_door_gone = bool(d.get("stair_door_gone", false))
	child_talked = bool(d.get("child_talked", false))
	shop_done = bool(d.get("shop_done", false))
	shop_seen = bool(d.get("shop_seen", false))
	shop_item = str(d.get("shop_item", ""))
	var mp = d.get("my_path", [])
	if typeof(mp) == TYPE_ARRAY:
		my_path = []
		for x in mp:
			my_path.append(str(x))
	var st = d.get("stared", null)
	if typeof(st) == TYPE_DICTIONARY:
		stared = {}
		for k in st.keys():
			stared[str(k)] = st[k]
	elif typeof(st) == TYPE_ARRAY:
		stared = {}
		for x in st:
			stared[str(x)] = true
	vol_step = clampi(int(d.get("vol", vol_step)), 1, 5)
	_muted = bool(d.get("muted", _muted))
	AudioServer.set_bus_mute(0, _muted)
	_apply_volume()
	var rr = int(d.get("room", -1))
	if rr >= 0 and rr != int(R.OUT):
		room = rr
		var pp = d.get("pos", [])
		if typeof(pp) == TYPE_ARRAY and pp.size() == 2:
			p_pos = Vector2(float(pp[0]), float(pp[1]))


# ---------------------------------------------------------------- 暂停 / 设置
func _build_pause() -> void:
	pause_root = Control.new()
	pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_root.visible = false
	ui_root.add_child(pause_root)

	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.02, 0.02, 0.03, 0.78)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(veil)

	var box := ColorRect.new()
	box.position = Vector2(150, 66)
	box.size = Vector2(340, 226)
	box.color = Color(0.055, 0.06, 0.075, 0.97)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(box)

	var edge := ColorRect.new()
	edge.position = Vector2(150, 66)
	edge.size = Vector2(340, 1)
	edge.color = Color(0.62, 0.55, 0.40, 0.55)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(edge)

	var t := Label.new()
	t.text = "暂 停"
	t.position = Vector2(150, 80)
	t.size = Vector2(340, 18)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", Color("d8c49a"))
	pause_root.add_child(t)

	var vb := VBoxContainer.new()
	vb.position = Vector2(190, 108)
	vb.size = Vector2(260, 150)
	vb.add_theme_constant_override("separation", 6)
	pause_root.add_child(vb)
	pause_vb = vb

	for item in [["继续", "resume"], ["音量 －", "voldown"], ["音量 ＋", "volup"], ["静音 开 / 关", "mute"]]:
		var b := Button.new()
		b.text = str(item[0])
		b.custom_minimum_size = Vector2(260, 24)
		b.add_theme_font_size_override("font_size", 10)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(_pause_act.bind(str(item[1])))
		vb.add_child(b)

	pause_info = Label.new()
	pause_info.position = Vector2(150, 248)
	pause_info.size = Vector2(340, 14)
	pause_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_info.add_theme_font_size_override("font_size", 8)
	pause_info.add_theme_color_override("font_color", Color("9aa0a8"))
	pause_root.add_child(pause_info)

	pause_keyhelp = Label.new()
	pause_keyhelp.text = "WASD/方向键 移动　F 交互　空格/回车 继续对话　Esc 暂停　F11 全屏　F9 清空存档"
	pause_keyhelp.position = Vector2(40, 328)
	pause_keyhelp.size = Vector2(560, 20)
	pause_keyhelp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_keyhelp.add_theme_font_size_override("font_size", 7)
	pause_keyhelp.add_theme_color_override("font_color", Color("8a8f98"))
	pause_root.add_child(pause_keyhelp)


func _vol_db() -> float:
	if vol_step <= 0:
		return -60.0
	return lerp(-30.0, 0.0, float(vol_step) / 5.0)


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, _vol_db())
	if pause_info != null:
		pause_info.text = "音量 %d / 5" % vol_step


func _open_pause() -> void:
	if pause_root == null:
		return
	paused = true
	pause_root.visible = true
	_can_move(false)
	_apply_volume()
	if pause_vb != null and pause_vb.get_child_count() > 0:
		pause_vb.get_child(0).grab_focus()


func _close_pause() -> void:
	paused = false
	pause_root.visible = false
	if not dlg.visible and not menu_root.visible:
		_can_move(true)


func _pause_act(id: String) -> void:
	match id:
		"resume":
			_close_pause()
		"voldown":
			vol_step = max(0, vol_step - 1)
			_apply_volume()
		"volup":
			vol_step = min(5, vol_step + 1)
			_apply_volume()
		"mute":
			_muted = not _muted
			AudioServer.set_bus_mute(0, _muted)
			_apply_volume()

# ----- 开局界面 -----
var title_pending := false
var title_nodes: Array = []

func _show_title() -> void:
	_show_cg("res://art/bg_wax.jpg")
	_build_title_text()
	menu_id = "title"
	choice_cb = Callable(self, "_title_pick").bind()
	_fill_menu(" ", [
		{"letter": "A", "text": "开始游戏"},
		{"letter": "B", "text": "继续（读取存档）"},
		{"letter": "C", "text": "清空存档"},
	])

func _build_title_text() -> void:
	var tl := CanvasLayer.new()
	tl.layer = 60
	add_child(tl)
	title_nodes.append(tl)
	var big := Label.new()
	big.text = "蜡　像　馆"
	big.add_theme_font_size_override("font_size", 36)
	big.add_theme_color_override("font_color", Color("efdfc4"))
	big.position = Vector2(int(W * 0.5) - 80, 14)
	tl.add_child(big)
	var sub := Label.new()
	sub.text = "回去的路"
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color("c0ab8f"))
	sub.position = Vector2(int(W * 0.5) - 28, 62)
	tl.add_child(sub)
	var ver := Label.new()
	ver.text = "v5.6"
	ver.add_theme_font_size_override("font_size", 9)
	ver.add_theme_color_override("font_color", Color("8a7a66"))
	ver.position = Vector2(W - 30, H - 16)
	tl.add_child(ver)

func _clear_title_text() -> void:
	for n in title_nodes:
		if is_instance_valid(n):
			n.free()
	title_nodes.clear()

func _title_start() -> void:
	title_pending = false
	_clear_title_text()
	_end_say()
	_hide_cg()
	# 统一入口：无论从哪进来，开始游戏都从馆外门廊起步
	pending_ending = {}
	pending_after_go = ""
	pending_mem_door = false
	spawn_override = Vector2(320, 200)
	intro_pending = true
	_go(R.OUT)
	p_pos = Vector2(320, 200)

func _title_confirm() -> void:
	menu_id = "title_confirm"
	choice_cb = Callable(self, "_title_confirm_pick").bind()
	_fill_menu("清空存档？死亡次数与轮回次数都会归零，不能撤回。", [
		{"letter": "A", "text": "是，清空"},
		{"letter": "B", "text": "算了，返回"},
	])

func _title_confirm_pick(letter: String) -> void:
	if letter == "A":
		_clear_save()
		_title_start()
	else:
		_show_title()

func _title_pick(letter: String) -> void:
	var lk := str(letter).strip_edges().to_upper()
	if lk == "C" or lk == "3":
		_title_confirm()
		return
	if lk == "B" or lk == "2":
		pass
	title_pending = false
	_clear_title_text()
	_end_say()
	_hide_cg()

	if FileAccess.file_exists("res://art/cg_open_anim.ogv"):
		await _play_video("res://art/cg_open_anim.ogv")

	intro_pending = (room == R.OUT and not eli_intro)


	# v5.0：开场过场——雾街尽头，小小背影走向楼门（art/cg_opening.png 存在才启用）
	if _show_cg("res://art/cg_opening.png"):
		_say([{"text": "雾里，一个小小的背影走进了那扇门。", "speaker": ""},
			{"text": "你追到门口的时候，门还留着一点余温。"}])
