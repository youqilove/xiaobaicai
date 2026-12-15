extends RefCounted
## ============================================================
## 场景内容数据表 —— 「故事脚本」的代码形态（v2.5 痕迹层全量版）
##
## 设定要点：
##   - 不同时空的男主进入同一座蜡像馆；痕迹交叉乱序摆放
##   - 其他时空的痕迹开局即存在；也有同时空在场的「身影」：
##     看得到背影、听得到低语，但无法真正接触
##   - 馆内大部分蜡像没有脸；5 尊有脸的蜡像散落群中：
##     父母合体 / 妻子 / 女儿 / 老师 / 男主自己
##   - 交互 = 接近浮现 [F] 提示 → 按 F → 选择（触发/离开），不强制
##
## 表结构：
##   ZONES         = 触发点（kind: lore/door 走F交互；room_title 自动）
##   TREE_NODES    = 决策树支点 N1→N10（按男主路径动态启用）
##   ENDINGS       = 13 类结局（9 假=死 / 2 伪=轮回 / 2 真）
##   FIGURES       = 同时空在场的身影（只能聆听）
##   FACE_STATUES  = 5 尊有脸蜡像（只能凝视）
##   TIMELINES     = 其他时空五线（⑩听者+母亲 / ⑦推门者 / ⑫疏离者 / ⑭直奔者 / Y对话者=馆长）
##   TL_TRACE_LAYER = 痕迹层（六条来源线的全部痕迹，按"发现节奏"落位）
##   DAUGHTER_TRACE_LAYER = 寻人线痕迹（v3.5 主线·寻女，沿深度恶化，男主笔迹）
##   DREAD_CFG     = 恐惧导演（v3.5：拖延/错选 → 不致命的环境违规；分房间 BGM；音效清单）
##   MY_TRACES     = 男主自己的痕迹
## ============================================================

# ---------------- 世界基础 ----------------
# v3.6：世界东扩出忆室（x 6160–7640），与馆无物理连通，唯一进出 = 蜡像厅长廊的木门
const WORLD_RECT := Rect2(-3160, 0, 17760, 920)
const SPAWN_POS := Vector2(-2350, 560)     # v3.8：街面可走带
const CHECKPOINT_POS := Vector2(-2350, 560)
const LOBBY_POS := Vector2(4160, 640)

# ---------------- 房间地面 ----------------
const ROOM_FLOORS := [
        # v4.1：一屏一房间——每间 1280×720，bg 0.5 倍 1:1 铺满不裁切
        {"id": "outside", "rect": Rect2(-3120, 40, 1280, 720), "color": Color(0.09, 0.10, 0.13)},
        {"id": "stair", "rect": Rect2(120, 40, 1280, 720), "color": Color(0.14, 0.15, 0.21)},
        {"id": "hall", "rect": Rect2(3400, 40, 1280, 720), "color": Color(0.13, 0.12, 0.15)},
        {"id": "wax", "rect": Rect2(6680, 40, 1280, 720), "color": Color(0.17, 0.13, 0.12)},
        {"id": "street", "rect": Rect2(9960, 40, 1280, 720), "color": Color(0.14, 0.14, 0.14)},
        {"id": "alcove", "rect": Rect2(4000, 800, 100, 80), "color": Color(0.13, 0.12, 0.15)},
        # 忆室：漫射暖黄的地板（唯一一块暖色的地面）
        {"id": "memory", "rect": Rect2(13240, 40, 1280, 720), "color": Color(0.30, 0.24, 0.17)},
]

# ---------------- 地形（v3.8：图即地图） ----------------
# norm = 原图百分比坐标（视觉模型逐图分析）；game_manager 换算成世界坐标建碰撞墙/障碍
# wall_y：墙脚线 y%——0 到该线为墙体不可走；obstacles：挡路家具 c=中心 [x,y]、s=宽/深 [x,y]（原图比例）
# side_walls：左右建筑立面的分界 x%（街道两侧楼体不可走入）
const TERRAIN := {
        "outside": {
                "tint": Color(0.70, 0.72, 0.86),
                "wall_y": 0.60,
                "obstacles": [
                        {"n": "右下石墩", "c": [0.92, 0.88], "s": [0.05, 0.05]},
                        {"n": "左尖塔基座", "c": [0.24, 0.62], "s": [0.06, 0.08]},
                        {"n": "门灯柱", "c": [0.70, 0.82], "s": [0.02, 0.03]},
                ],
        },
        "stair": {
                "tint": Color(0.64, 0.66, 0.82),
                "wall_y": 0.07,
                "obstacles": [
                        {"n": "中央深井", "c": [0.50, 0.55], "s": [0.24, 0.34]},
                        {"n": "石碑", "c": [0.48, 0.68], "s": [0.07, 0.12]},
                ],
        },
        "hall": {
                "tint": Color(0.76, 0.75, 0.82),
                "wall_y": 0.55,
                "obstacles": [
                        {"n": "接待柜台", "c": [0.22, 0.60], "s": [0.16, 0.12]},
                        {"n": "长椅·后", "c": [0.48, 0.62], "s": [0.18, 0.05]},
                        {"n": "长椅·前", "c": [0.46, 0.72], "s": [0.26, 0.06]},
                ],
        },
        "wax": {
                "tint": Color(0.82, 0.73, 0.68),
                "wall_y": 0.38,
                "obstacles": [
                        {"n": "基座远左", "c": [0.32, 0.45], "s": [0.12, 0.08]},
                        {"n": "基座远右", "c": [0.63, 0.45], "s": [0.12, 0.08]},
                        {"n": "基座中左", "c": [0.22, 0.55], "s": [0.14, 0.10]},
                        {"n": "基座中右", "c": [0.72, 0.55], "s": [0.14, 0.10]},
                        {"n": "像中景左1", "c": [0.15, 0.72], "s": [0.08, 0.10]},
                        {"n": "像中景左2", "c": [0.27, 0.68], "s": [0.08, 0.10]},
                        {"n": "像中景右1", "c": [0.63, 0.68], "s": [0.08, 0.10]},
                        {"n": "像中景右2", "c": [0.78, 0.70], "s": [0.08, 0.10]},
                        {"n": "像前景左", "c": [0.06, 0.88], "s": [0.12, 0.16]},
                        {"n": "像前景右", "c": [0.93, 0.85], "s": [0.12, 0.16]},
                        {"n": "座前景左", "c": [0.17, 0.92], "s": [0.12, 0.12]},
                        {"n": "座前景右", "c": [0.70, 0.95], "s": [0.13, 0.12]},
                ],
        },
        "memory": {
                "tint": Color(1.0, 0.95, 0.88),
                "wall_y": 0.39,
                "obstacles": [
                        {"n": "壁炉", "c": [0.15, 0.38], "s": [0.16, 0.30]},
                        {"n": "落地灯", "c": [0.26, 0.40], "s": [0.04, 0.06]},
                        {"n": "沙发", "c": [0.38, 0.42], "s": [0.17, 0.14]},
                        {"n": "茶几", "c": [0.42, 0.52], "s": [0.12, 0.08]},
                        {"n": "钢琴", "c": [0.63, 0.40], "s": [0.10, 0.18]},
                        {"n": "盆栽", "c": [0.76, 0.52], "s": [0.06, 0.10]},
                ],
        },
        "street": {
                "tint": Color(0.60, 0.63, 0.76),
                "wall_y": 0.60, "side_walls": [0.25, 0.75],
                "obstacles": [
                        {"n": "左路灯", "c": [0.31, 0.62], "s": [0.03, 0.03]},
                        {"n": "右路灯", "c": [0.66, 0.60], "s": [0.03, 0.03]},
                        {"n": "左花坛", "c": [0.30, 0.82], "s": [0.08, 0.06]},
                        {"n": "右花盆", "c": [0.94, 0.85], "s": [0.06, 0.06]},
                        {"n": "雾门框", "c": [0.71, 0.62], "s": [0.10, 0.05]},
                ],
        },
}

# ---------------- 墙体 ----------------
const WALLS := [
        # v4.1：每间 1280×720 独立成盒；门全部走黑场传送（物理墙全封）
        Rect2(-3160, 0, 40, 800),
        Rect2(-3160, 0, 1280, 40),
        Rect2(-3160, 760, 1280, 40),
        Rect2(-1880, 0, 40, 800),
        Rect2(120, 0, 1280, 40),
        Rect2(80, 0, 40, 800),
        Rect2(120, 760, 1280, 40),
        Rect2(1400, 0, 40, 800),
        Rect2(3400, 0, 1280, 40),
        Rect2(3360, 0, 40, 800),
        Rect2(3400, 760, 600, 40),
        Rect2(4000, 760, 100, 40),
        Rect2(4100, 760, 580, 40),
        Rect2(4680, 0, 40, 800),
        Rect2(6680, 0, 1280, 40),
        Rect2(6640, 0, 40, 800),
        Rect2(6680, 760, 1280, 40),
        Rect2(7960, 0, 40, 800),
        Rect2(9960, 0, 1280, 40),
        Rect2(9920, 0, 40, 800),
        Rect2(9960, 760, 1280, 40),
        Rect2(11240, 0, 40, 800),
        # 忆室（封闭盒，进出只靠木门传送）
        Rect2(13240, 0, 1280, 40),
        Rect2(13240, 760, 1280, 40),
        Rect2(13200, 0, 40, 800),
        Rect2(14520, 0, 40, 800),
]
const HIDDEN_DOOR := Rect2(4000, 760, 100, 40)

# ---------------- 关卡门（顺序解锁） ----------------
const DOORS := {
        # v3.9：楼梯间↔长廊的门（房间拉开后靠传送；楼梯侧的蜡封会挡住这一侧的交互点）
        "door_a": {
                "rect": Rect2(1400, 520, 40, 120),
                "to": {"left": Vector2(1340, 580), "right": Vector2(3520, 580)},
                "locked_lines": [],
        },
        "door_b": {
                "rect": Rect2(4680, 520, 40, 120),
                "to": {"left": Vector2(4620, 580), "right": Vector2(6740, 580)},
                "locked_lines": [
                        "你推了推展厅的门。门纹丝不动——里面有人隔着门缝打量你，然后走开了。",
                        "（去无尽楼梯。楼梯的尽头，有你要找的东西。）",
                ],
        },
        "door_c": {
                "rect": Rect2(7960, 520, 40, 120),
                "to": {"left": Vector2(7900, 580), "right": Vector2(10080, 580)},
                "locked_lines": [
                        "门把手住你的手，像在拒绝。",
                        "门后传来雾气流动的声音，很远的街道上有人在哭。",
                        "（蜡像厅的事，似乎还没有了结。）",
                ],
        },
}

# ---------------- 场景道具 ----------------
# kind: stairway / statue(有脸群演) / keeper / faceless(无脸蜡像) / taboo(禁忌蜡像)
const PROPS := [
        {"kind": "front_gate", "pos": Vector2(-2493, 507)},   # v3.8：图内博物馆正门 (49%,62%)
        {"kind": "stairway", "pos": Vector2(255, 300)},
        # 蜡像厅·无脸的大多数
        {"kind": "faceless", "pos": Vector2(6830, 300)},
        {"kind": "faceless", "pos": Vector2(6888, 380)},
        {"kind": "faceless", "pos": Vector2(7021, 180)},
        {"kind": "faceless", "pos": Vector2(7295, 420)},
        {"kind": "faceless", "pos": Vector2(7395, 180)},
        {"kind": "faceless", "pos": Vector2(7553, 300)},
        {"kind": "faceless", "pos": Vector2(7677, 420)},
        {"kind": "faceless", "pos": Vector2(7810, 220)},
        # 有脸的群演（衬托5尊主角蜡像）
        {"kind": "statue", "pos": Vector2(6790, 751)},   # v3.8 锚定图内基座·前景左
        {"kind": "statue", "pos": Vector2(7904, 731)},   # 基座·前景右
        {"kind": "statue", "pos": Vector2(7711, 607)},   # 基座·中景右2
        {"kind": "keeper", "pos": Vector2(7470, 220)},   # 初始：墙脚阴影（换位见 keeper_stages）
        {"kind": "statue_taboo", "pos": Vector2(7860, 300)},
        {"kind": "wax_door", "pos": Vector2(6746, 110)},
        {"kind": "fog_door", "pos": Vector2(10911, 505)},   # v3.8：走廊尽头雾门框
        # —— 忆室陈设（v3.6，m_ 前缀由 _add_memory_prop 绘制，全是安静的布景） ——
        {"kind": "m_rug", "pos": Vector2(6113, 466)},
        {"kind": "m_piano", "pos": Vector2(6417, 331)},
        {"kind": "m_fire", "pos": Vector2(5857, 316)},
        {"kind": "m_sofa", "pos": Vector2(6125, 347)},
        {"kind": "m_lamp", "pos": Vector2(5985, 331)},
        {"kind": "m_table", "pos": Vector2(6171, 426)},
        {"kind": "m_window", "pos": Vector2(6672, 237)},   # 墙饰·落地窗（雨）
        {"kind": "m_plant", "pos": Vector2(6568, 426)},
        {"kind": "m_photo", "pos": Vector2(5776, 253)},   # 墙饰·左墙画框
        {"kind": "m_wood_door", "pos": Vector2(5701, 420)},
]

# ---------------- 墙面环境文字 ----------------
const WORLD_TEXTS := [
        {"text": "蜡　像　馆", "pos": Vector2(-1975, 70), "size": 34, "color": Color(0.55, 0.5, 0.42, 0.5)},
        {"text": "蜡　像　馆", "pos": Vector2(3957, 70), "size": 40, "color": Color(0.55, 0.5, 0.42, 0.5)},
        {"text": "别回头　　别回头　　别回头", "pos": Vector2(617, 110), "size": 26, "color": Color(0.55, 0.3, 0.28, 0.4)},
        {"text": "永　恒　之　美", "pos": Vector2(7254, 100), "size": 30, "color": Color(0.7, 0.6, 0.4, 0.35)},
        {"text": "出　口　→", "pos": Vector2(10582, 140), "size": 26, "color": Color(0.6, 0.6, 0.6, 0.3)},
]

# ---------------- 触发点 ----------------
# kind=lore/choice/door：F交互（接近浮现[F]提示，按F弹出选择，可离开）
# kind=loop/room_title：自动触发（机械陷阱/氛围）
const ZONES := [
        # —— 楼梯间 ——
        {"id": "lore_marks", "kind": "lore", "pos": Vector2(928, 480), "hint": "调查台阶刻痕",
                "lines": [
                        "台阶边缘刻着一排正字计数，一笔一画排得整整齐齐。",
                        "数到第三十七画，笔画开始发抖——最后一画没有收笔。",
                        "刻痕的手法和你数数时的习惯一模一样——可你从没来过这里。",
                ]},
        {"id": "lore_scribble", "kind": "lore", "pos": Vector2(592, 320), "hint": "看墙上的字",
                "lines": [
                        "墙上爬满了不同笔迹的字：『别回头』『别回头』『别回头』……",
                        "其中有一行明显更新：『——想往下走的人，先想清楚自己带了什么。』",
                ]},
        {"id": "tl2_writing", "kind": "lore", "pos": Vector2(465, 250), "hint": "看那行仓促的字迹",
                "lines": [
                        "墙上有一行仓促的字迹，笔画末端凝着蜡滴：",
                        "【字迹】我在下行口停住了。我怕了。我逃回了大厅——然后呢？我好像忘了什么很重要的事。",
                        "【字迹】折返不是出口。折返不是出口。折返不是——",
                ]},
        # —— 大厅·锁门 ——
        {"id": "door_a_zone_stair", "kind": "door", "door_id": "door_a", "pos": Vector2(1380, 580)},
        {"id": "door_a_zone_hall", "kind": "door", "door_id": "door_a", "pos": Vector2(3520, 580)},
        {"id": "door_b_zone", "kind": "door", "door_id": "door_b", "pos": Vector2(4620, 580)},
        {"id": "door_b_zone_wax", "kind": "door", "door_id": "door_b", "pos": Vector2(6740, 580)},
        {"id": "door_c_zone", "kind": "door", "door_id": "door_c", "pos": Vector2(7900, 580)},
        {"id": "door_c_zone_street", "kind": "door", "door_id": "door_c", "pos": Vector2(10080, 580)},
        # —— 大厅·隐藏凹室（通道已被『对话者』的馆制献祭打开——馆里开着的每一条通道，背后都少一个人）——
        {"id": "alcove", "kind": "lore", "pos": Vector2(4057, 830), "hint": "查看蜡壳",
                "lines": [
                        "凹室里立着半融化的蜡壳，轮廓酷似你。",
                        "【留下的字迹】我触碰了禁忌蜡像。蜡漫上来的时候，我听见身后有门轴转动的声音。",
                        "【字迹】我不知道这算牺牲还是逃跑。笔停在这里。",
                ]},
        # —— 蜡像厅 ——
        {"id": "lore_statues", "kind": "lore", "pos": Vector2(6896, 300), "hint": "环视展厅",
                "lines": [
                        "展厅里立满了蜡像。你数了数——每一尊都没有脸。",
                        "光滑的蜡面上，五官的位置只剩模糊的凹陷。",
                        "但人群里，散落着几尊不一样的。它们有脸。",
                ]},
        {"id": "tl3_statue", "kind": "lore", "pos": Vector2(7183, 300), "hint": "看那尊蜡像的铭牌",
                "lines": [
                        "人群里有一尊无脸蜡像，姿势却和你平时站立的姿势一模一样。",
                        "铭牌上刻着一行小字：『我信了馆主。现在我连脸都不要了。——别信他』",
                ]},
        {"id": "lore_keeper", "kind": "lore", "pos": Vector2(7495, 300), "hint": "听馆主说话",
                "lines": [
                        "馆主从阴影里走出，声音像蜡一样温软：",
                        "「欢迎。你的脸，我好像见过很多次了。」",
                        "他没有回答你是谁。他只是微笑。",
                ]},
        # —— 迷雾街道 ——
        {"id": "street_in", "kind": "lore", "pos": Vector2(10106, 300), "hint": "观察街道",
                "lines": [
                        "街道两侧的房子一模一样，连窗台上的花盆都一模一样。",
                        "雾里飘着蜡的碎屑。墙上的字迹一直延伸到地上：『别信出口。』",
                        "那不是你的字。可你莫名觉得眼熟。",
                ]},
        # —— 进关标题卡（自动）——
        {"id": "gate_carving", "kind": "lore", "pos": Vector2(-2462, 545), "hint": "看门框下的刻字",
                "lines": [
                        "门框下缘刻着一行几乎被雾气磨平的小字：",
                        "『门只认得走过弯路的人。』",
                ]},
        {"id": "door_carving", "kind": "lore", "pos": Vector2(12050, 640), "hint": "看门板上的刻痕",
                "lines": [
                        "不知是谁在门板上刻了十个词，笔画里灌满了蜡：",
                        "『回头。看。碰壁。直走。探索。靠近。听。信墙。看蜡像。走出口。』",
                        "落款只有一行小字：——做到了这些的人，门才认得他。",
                ]},
        {"id": "title_outside", "kind": "room_title", "title": "馆外 · 街道浅", "skip_if": "", "pos": Vector2(-2651, 580), "size": Vector2(3583, 120)},
        {"id": "title_stair", "kind": "room_title", "title": "无尽楼梯", "skip_if": "", "pos": Vector2(1299, 560), "size": Vector2(3566, 160)},
        {"id": "title_wax", "kind": "room_title", "title": "蜡像厅", "skip_if": "", "pos": Vector2(6763, 580), "size": Vector2(3566, 120)},
        {"id": "title_street", "kind": "room_title", "title": "迷雾街道", "skip_if": "", "pos": Vector2(10051, 580), "size": Vector2(3566, 120)},
]

# ---------------- 同时空在场的身影（看得见，够不着） ----------------
const FIGURES := [
        {"id": "fig_stair", "pos": Vector2(204, 650), "hint": "聆听",
                "lines": [
                        "楼梯口的阴影里，立着一个背对着你的身影。轮廓和你一模一样。",
                        "他似乎在自言自语——「这次……这次我一定要走到底。」",
                        "你朝他走近。他没有任何反应，仿佛你只是空气。",
                ]},
        {"id": "fig_wax", "pos": Vector2(6971, 420), "hint": "聆听",
                "lines": [
                        "蜡像群前站着一个模糊的身影，正仰头看着什么。",
                        "「原来……是这样来的。」那声音很轻，像隔着一层雾。",
                        "你想问他在看哪一尊。他缓缓转过身——你却看不清他的脸。",
                ]},
        {"id": "fig_street", "pos": Vector2(10801, 420), "hint": "聆听",
                "lines": [
                        "雾里有个身影走走停停，嘴里反复念着什么。",
                        "「……别数了。数到多少次都一样的。……」",
                        "你们之间只隔着三步。你却觉得，隔着的是整个世界。",
                ]},
]

# ---------------- 5 尊有脸的蜡像（散落在无脸群中） ----------------
const FACE_STATUES := [
        {"id": "face_parents", "pos": Vector2(7123, 379), "kind": "parents", "hint": "凝视那尊连体蜡像",
                "lines": [
                        "两具躯干黏成一块，各自向外伸着一条手臂，两个头颅偏向不同的方向。",
                        {"text": "你靠近的瞬间，两片蜡色的嘴唇同时动了："},
                        {"text": "「我后悔生下了你。」", "speaker": "parents", "mood": "angry"},
                ]},
        {"id": "face_wife", "pos": Vector2(6995, 466), "kind": "single", "hint": "凝视她的脸",
                "lines": [
                        "她低着头，连睫毛的纹路都清清楚楚。",
                        {"text": "你还没开口，蜡的嘴唇先动了："},
                        {"text": "「我以嫁你为辱。」", "speaker": "wife", "mood": "sad"},
                ]},
        {"id": "face_daughter", "pos": Vector2(7519, 595), "kind": "single", "hint": "蹲下来看她",
                "lines": [
                        "她很小，手里攥着一颗糖，被蜡封住了。玻璃纸拧的角还露在外面。",
                        "这种糖，你只在一家小店买过。",
                        {"text": "她没有抬头。可你听见她说："},
                        {"text": "「我耻于有你这样的父亲。」", "speaker": "daughter", "mood": "fear"},
                ]},
        {"id": "face_teacher", "pos": Vector2(7519, 379), "kind": "single", "hint": "凝视他的手势",
                "lines": [
                        "他保持着讲课的手势——指向这间展厅的出口。",
                        {"text": "他望着你，蜡面上裂开一道细缝，像是在开口："},
                        {"text": "「众人皆厌，我以你为耻。」", "speaker": "teacher", "mood": "broken"},
                ]},
        # v3.8：进门左手第一尊——进场即见（核心悬念）
        {"id": "face_self", "pos": Vector2(6905, 612), "kind": "single", "hint": "凝视那张脸",
                "lines": [
                        "这张脸，是你的脸。可你明明站在这里。",
                        {"text": "蜡像也看着你。你们同时开口，说出同一句话："},
                        {"text": "「凡我所至，皆成辜负。」", "speaker": "self", "mood": "neutral"},
                ]},
]

# ---------------- 痕迹位置（其他时空的遗产） ----------------
const TRACE_SPOTS := {
        "supply": Vector2(297, 420),
        "tip": Vector2(465, 250),
        "wax_statue": Vector2(7183, 430),
        "sacrifice": Vector2(4065, 845),
        "chaos": Vector2(10490, 530),
}

# ---------------- 其他时空（五线正典，2026-12-01 定稿） ----------------
# legacy 痕迹：supply_relic(楼梯遗物) / return_writing(折返字迹) / trusted_statue(铭牌蜡像)
#               sacrifice_wax(蜡壳+开路) / chaos_writings(街道字迹堆) —— 演示机制挂靠，文案沿用
const TIMELINES := {
        "tl_listener": {"name": "时空⑩·听者（与他的母亲）", "path": "C→G→D→I→J→L→N→S→T→W：听了最后一程细语，睁着眼走到门前——回头进了无尽楼梯，饿死在里面", "traces": ["supply_relic", "chaos_writings", "tl_footprints_turn", "tl_notice", "tl_lunchbox", "tl_door_prints", "tl_echo_pits", "tl_heard_marks", "tl_bald_pencil", "tl_unbroken_trail", "tl_wet_note", "tl_scratch_door", "tl_first_loop_writing"]},
        "tl_pusher": {"name": "时空⑦·推门者", "path": "A→D→I→J→L→N→S→U→X：从碰壁开始步步全对——只是推门进来时，没有先回头", "traces": ["tl_push_marks", "tl_door_prints", "tl_neat_prints", "tl_stone_arrow", "tl_handrail_knot", "tl_straight_trail", "tl_dust_wipe", "tl_embrace_statue", "tl_still_prints"]},
        "tl_loner": {"name": "时空⑫·疏离者", "path": "C→G→D→I→J→M→P→U→X：绕开所有能靠近的东西，独自走完全程——最后一个人回了无尽楼梯", "traces": ["return_writing", "tl_bypass_prints", "tl_big_steps", "tl_hatch_smear", "tl_full_circle", "tl_clean_handle", "tl_smooth_wall"]},
        "tl_direct": {"name": "时空⑭·直奔者", "path": "C→G→E→J→L→N→S→U→X：跳过了那次碰壁，其余全对——门不认没被拒绝过的人", "traces": ["tl_straight_line", "tl_door_prints", "tl_edge_pause", "tl_fluent_trail", "tl_knee_prints", "tl_toes_square", "tl_attention_statue"]},
        "tl_curator": {"name": "Y线·对话者（他成了馆长）", "path": "C→G→D→I→J→M→P→U→Y：与蜡像对话，留下来。馆主就是他——这一条，游戏内永不解释", "traces": ["sacrifice_wax", "trusted_statue", "tl_same_hand", "tl_bowing_statue", "tl_ledger", "tl_warm_pot", "tl_blank_plate"]},
}

# kind: supply=遗物(交互) / tip=字迹(视觉) / trap=蜡像(视觉) / sacrifice=蜡壳+开门 / chaos=字迹堆(视觉)
const TIMELINE_TRACES := {
        "supply_relic": {"kind": "supply", "spot": "supply"},
        "return_writing": {"kind": "tip", "spot": "tip"},
        "trusted_statue": {"kind": "trap", "spot": "wax_statue"},
        "sacrifice_wax": {"kind": "sacrifice", "spot": "sacrifice"},
        "chaos_writings": {"kind": "chaos", "spot": "chaos"},
}

# ---------------- 痕迹层（TL_TRACE_LAYER，2026-12-01 全量落位） ----------------
# 六条来源线 × 32 处调查点；同一节点的多人痕迹按"发现节奏"沿动线排序。
# 发现节奏示例——背影区四连：绕开(⑫)→停顿(⑭)→鼓励(⑦)→抵达(⑩)；
# 楼梯深处三联：正字(母亲·诚实数圈)→重复字迹(⑩·不承认循环)→光滑墙根(⑫·什么都不留)；
# 雾街门前三连：干净门把(⑫·没试)→并拢鞋尖(⑭·闭眼站定)→抓痕门框(⑩·睁眼硬闯)。
# visual: mark=痕迹印 / writing=墙上字迹(配 world_text) / paper=纸片 / relic=遗物(配 label) / statue=姿势蜡像(配 pose)
const TL_TRACE_LAYER := {
        # —— 大厅（动线：门口→地面→长椅→前台） ——
        "tl_push_marks": {"visual": "mark", "pos": Vector2(4040, 485), "hint": "看门合页上的推痕",
                "lines": ["合页上一道干脆的推痕——从外面毫不犹豫推开的那种。"]},
        "tl_straight_line": {"visual": "mark", "pos": Vector2(3865, 640), "hint": "看地上的脚印",
                "lines": ["一串脚印从馆门直通楼梯口，没有在任何展品前弯过一次。"]},
        "tl_lunchbox": {"visual": "relic", "label": "保温饭盒", "pos": Vector2(3989, 650), "hint": "看长椅上的饭盒",
                "lines": [
                        "长椅上有个保温饭盒，便签只三个字：『趁热吃』。",
                        "盒底摸上去还是温的。",
                ]},
        "tl_ledger": {"visual": "paper", "label": "登记簿", "pos": Vector2(3682, 575), "hint": "翻看前台登记簿",
                "lines": [
                        "登记簿写满很多页，笔迹都一样，很稳——",
                        "第一页和最后一页没有任何区别。",
                ]},
        "tl_door_prints": {"visual": "mark", "pos": Vector2(4622, 650), "hint": "看展厅门把上的掌印",
                "lines": [
                        "门把手上一枚没干透的掌印，推了一半，又缩回去了。",
                        "门把上叠着两个掌印，第二个轻得多——被拒过的人第二次收了力。",
                        "门把上还有一片干净的空白——有人从头到尾，没有碰过这扇门。",
                ]},
        # —— 无尽楼梯·浅段（回声→脚印） ——
        "tl_echo_pits": {"visual": "mark", "pos": Vector2(693, 560), "hint": "摸墙上的凹点",
                "lines": [
                        "墙上有几处指节敲出的凹点，间距均匀——",
                        "像在用回声量这条楼梯。",
                ]},
        "tl_neat_prints": {"visual": "mark", "pos": Vector2(827, 300), "hint": "看台阶上的脚印",
                "lines": ["灰尘里的脚印每一步都踩在台阶正中央，没有一次踩空。"]},
        # —— 背影区四连（绕开→停顿→鼓励→抵达） ——
        "tl_bypass_prints": {"visual": "mark", "pos": Vector2(777, 430), "hint": "看影子前的脚印",
                "lines": [
                        "灰尘上的脚印在影子前转了个方向，绕开了——",
                        "没有停顿，没有犹豫。",
                ]},
        "tl_edge_pause": {"visual": "mark", "pos": Vector2(667, 380), "hint": "看影子边缘的浮尘",
                "lines": [
                        "影子旁的浮尘有个干净的半圆——",
                        "有人在边缘停了一下，然后一次跨了进去。",
                ]},
        "tl_stone_arrow": {"visual": "relic", "label": "石子箭头", "pos": Vector2(524, 430), "hint": "看地上的石子",
                "lines": ["用石子摆的小箭头，指向背影的方向——留给后来的人。"]},
        "tl_heard_marks": {"visual": "writing", "world_text": "听到了", "pos": Vector2(423, 390), "hint": "看指甲刻的小字",
                "lines": ["指甲刻的小字：『听到了』。"]},
        # —— 呢喃处（绳结→铅笔） ——
        "tl_handrail_knot": {"visual": "relic", "label": "绳结", "pos": Vector2(373, 520), "hint": "看扶手上的绳结",
                "lines": ["扶手上挂着一枚打得很端正的绳结，位置显眼。"]},
        "tl_bald_pencil": {"visual": "relic", "label": "秃头铅笔", "pos": Vector2(474, 560), "hint": "捡起台阶上的铅笔",
                "lines": ["笔尖磨秃的铅笔，滚在台阶角落。"]},
        # —— 光路段三连（⑩一路不断 → ⑦没有回头 → ⑭一遍过：习惯一模一样） ——
        "tl_unbroken_trail": {"visual": "mark", "pos": Vector2(718, 110), "hint": "看墙纸上的指痕",
                "lines": ["墙纸上的指痕一路不断，直到光出现的地方。"]},
        "tl_straight_trail": {"visual": "mark", "pos": Vector2(651, 140), "hint": "看另一段指痕",
                "lines": ["墙纸上的指痕笔直，没有一处回头。"]},
        "tl_fluent_trail": {"visual": "mark", "pos": Vector2(785, 140), "hint": "看再一段指痕",
                "lines": ["墙纸上的指痕笔直流畅——摸墙的人一遍过，中途没有犹豫。"]},
        # —— 深处（大步→蹭痕→三联墙） ——
        "tl_big_steps": {"visual": "mark", "pos": Vector2(878, 620), "hint": "看台阶中央的脚印",
                "lines": ["台阶中央一串脚印，间距很大——走的人不想在楼梯里多待一秒。"]},
        "tl_hatch_smear": {"visual": "mark", "pos": Vector2(208, 545), "hint": "看舱口边的蹭痕",
                "lines": ["楼梯尽头的舱口边一道新鲜的蹭痕——有人从深处自己爬了上来。"]},
        "tl_first_loop_writing": {"visual": "writing", "world_text": "这是第一遍。\n这是第一遍。\n这是第一遍。", "pos": Vector2(263, 620), "hint": "看写了一遍又一遍的字",
                "lines": [
                        "同一面墙上，同一句话写了一遍又一遍，笔迹一遍比一遍乱：",
                        "『这是第一遍』",
                ]},
        "tl_smooth_wall": {"visual": "mark", "pos": Vector2(962, 680), "hint": "摸转角的墙根",
                "lines": [
                        "转角的墙根被坐得光滑。",
                        "没有字，没有刻痕，没有任何想告诉别人的东西。",
                ]},
        # —— 蜡像厅·观察三式（隔着一步的圆→蹲视的膝印→抹开的浮尘） ——
        "tl_full_circle": {"visual": "mark", "pos": Vector2(6929, 660), "hint": "看底座前的浮尘",
                "lines": [
                        "蜡像底座前的浮尘留下一个完整的圆——",
                        "有人绕着它看了一整圈，始终隔着一步。",
                ]},
        "tl_knee_prints": {"visual": "mark", "pos": Vector2(7162, 660), "hint": "看底座前的膝印",
                "lines": ["蜡像底座前两个浅浅的膝印——有人蹲下来平视过它，看得很认真。"]},
        "tl_dust_wipe": {"visual": "mark", "pos": Vector2(7362, 660), "hint": "看被抹开的浮尘",
                "lines": ["蜡像底座前的浮尘被抹开一小块，像有人蹲下来平视过它。"]},
        "tl_wet_note": {"visual": "paper", "pos": Vector2(7569, 660), "hint": "捡起那张湿烂的纸",
                "lines": ["被水浸烂的纸，只认得出三个字：『听见了』。"]},
        # —— 蜡像厅·三尊姿势蜡像（拥抱→立正→低头） ——
        "tl_embrace_statue": {"visual": "statue", "pose": "embrace", "pos": Vector2(7112, 420), "hint": "看这尊蜡像的姿势",
                "lines": [
                        "人群里有一尊无脸蜡像，保持着拥抱的姿势。",
                        "怀里没有人。五官的位置很平整，站姿很安详。",
                ]},
        "tl_attention_statue": {"visual": "statue", "pose": "attention", "pos": Vector2(7536, 420), "hint": "看这尊蜡像的站姿",
                "lines": [
                        "这尊无脸蜡像站得笔直，双手贴在裤缝——",
                        "像一个终于排到队伍最前面的人。",
                ]},
        "tl_bowing_statue": {"visual": "statue", "pose": "bowing", "pos": Vector2(7694, 660), "hint": "看这尊蜡像低下的头",
                "lines": [
                        "一尊无脸蜡像微微低着头，像在听对面的人说话。",
                        "对面什么都没有，只有一块被坐平的浮尘。",
                ]},
        # —— 蜡像厅·馆主的痕迹 ——
        "tl_same_hand": {"visual": "mark", "pos": Vector2(7927, 500), "hint": "看岔口墙上的划痕",
                "lines": [
                        "墙上一道朝门的划痕，一道朝馆里的划痕，深浅相同——",
                        "像同一只手先后划的。",
                ]},
        "tl_warm_pot": {"visual": "relic", "label": "蜡壶", "pos": Vector2(6746, 680), "hint": "摸工作台上的蜡壶",
                "lines": ["台上的蜡壶摸上去还是温的——刚浇过一尊新的。"]},
        "tl_blank_plate": {"visual": "paper", "pos": Vector2(7960, 700), "hint": "看那块门牌",
                "lines": [
                        "馆长室的门牌上没有名字。",
                        "字的位置是平的，像被蜡填过。",
                ]},
        # —— 迷雾街道（启事→折返脚印→门前三连：没试→站定→硬闯） ——
        "tl_notice": {"visual": "paper", "pos": Vector2(10061, 160), "hint": "看墙上贴的寻人启事",
                "lines": [
                        "寻人启事被雾洇过，照片只剩一片白。",
                        "字迹很稳：『于蜡像馆走失』。",
                        "翻过来，背面还有一行，字迹一样稳：『妈妈来接你。』",
                ]},
        "tl_footprints_turn": {"visual": "mark", "pos": Vector2(10298, 600), "hint": "看雾里的脚印",
                "lines": ["脚印在门前掉了个头，走进雾里，没有再回来。"]},
        "tl_clean_handle": {"visual": "mark", "pos": Vector2(11039, 540), "hint": "看门把",
                "lines": ["门把上没有手汗的印子——有人找到了门，看了一眼，转身就走。"]},
        "tl_toes_square": {"visual": "mark", "pos": Vector2(11112, 180), "hint": "看门前并拢的鞋印",
                "lines": ["脚印在门前并拢停住——闭眼的人是自己站定的。"]},
        "tl_still_prints": {"visual": "mark", "pos": Vector2(11158, 340), "hint": "看另一串停在门前的脚印",
                "lines": ["脚印走到门前并拢停住——没有折返，没有翻越。"]},
        "tl_scratch_door": {"visual": "mark", "pos": Vector2(10947, 180), "hint": "看门框上的抓痕",
                "lines": [
                        "门框内侧全是抓痕，最深的一道停在门缝前——",
                        "抓痕的主人睁着眼。",
                ]},
}

# ---------------- 寻人线痕迹层（DAUGHTER_TRACE_LAYER，v3.5 主线·寻女） ----------------
# 男主笔迹（其他时空的「他」也是追着孩子进来的），沿深度恶化：越深越疲惫，最后停笔。
# 铁律：全是残句/物件，没有收件人、没有解释；男主读时只觉得「眼熟得可怕」。
# tint = 比其他痕迹略歪、略急的笔迹色。
const DAUGHTER_TRACE_TINT := Color(0.86, 0.66, 0.44, 0.7)
const DAUGHTER_TRACE_LAYER := {
        "d_gate_writing": {"visual": "writing", "tint": DAUGHTER_TRACE_TINT, "world_text": "她进去了。我跟丢了。", "pos": Vector2(-2002, 260),
                "hint": "看门边那行急字", "lines": [
                        "门框旁有一行写得很急的字，笔画都是歪的：『她进去了。我跟丢了。』",
                        "字迹眼熟得可怕。你追到门口的时候，手也在抖。",
                ]},
        "d_small_shoe": {"visual": "relic", "label": "很小的鞋", "pos": Vector2(3716, 560),
                "hint": "看地上那只很小的鞋", "lines": [
                        "地上有一只很小的鞋。左边那只。",
                        "鞋头朝着无尽楼梯的方向。",
                        "你把它捡起来，又放下——你不敢想它是谁的。",
                ]},
        "d_stair_writing": {"visual": "writing", "tint": DAUGHTER_TRACE_TINT, "world_text": "前面有小孩的脚步声。我追。", "pos": Vector2(305, 200),
                "hint": "看台阶上的字", "lines": [
                        "台阶上有一行用铅笔匆匆写的字：『前面有小孩的脚步声。我追。』",
                        "『追』字的最后一笔拖得很长，像人已经在跑了。",
                ]},
        "d_steps_stop": {"visual": "writing", "tint": DAUGHTER_TRACE_TINT, "world_text": "脚步声停了。", "pos": Vector2(507, 540),
                "hint": "看墙根的那句话", "lines": [
                        "墙根写着：『脚步声停了。』",
                        "只有这四个字。没有写停在哪里，也没有写接下来去了哪。",
                ]},
        "d_face_forgotten": {"visual": "writing", "tint": DAUGHTER_TRACE_TINT, "world_text": "我不记得她的脸了。", "pos": Vector2(6863, 150),
                "hint": "看入口墙上的字", "lines": [
                        "展厅入口的墙上写着：『我不记得她的脸了。』",
                        "『我看着这些没有脸的蜡像，想不起来。』——第二行是后来补的，字更小。",
                ]},
        "d_dont_find_her": {"visual": "writing", "tint": DAUGHTER_TRACE_TINT, "world_text": "别找她。找她的都会留在这", "pos": Vector2(7661, 160),
                "hint": "看那尊小蜡像旁的字", "lines": [
                        "小蜡像旁边的墙上写着：『别找她。找她的都会留在这』",
                        "这一行没有写完。最后一个字缺了半边，像笔被什么东西打断了。",
                ]},
        "d_small_footprints": {"visual": "mark", "pos": Vector2(7245, 720),
                "hint": "看那串很小的脚印", "lines": [
                        "浮尘上有一串很小的脚印，朝着展厅角落的方向去——",
                        "不是朝着出口。",
                        "脚印很小，间距很急，像一个孩子在跑。",
                ]},
}

# ---------------- 遗物说明卡（策展人视角） ----------------
# 每张卡：编号 / 名称 / 年代材质 / 正文若干行（玩家读到的就是这些字）
const RELIC_CARDS := {
        "ticket": {
                "no": "〇〇一",
                "name": "家庭票 · 四人份（未使用）",
                "meta": "一八八九年秋 · 薄卡纸、钢印、铅笔",
                "body": [
                        "票根没有撕。日期是一八八九年十月十二日，星期六。",
                        "背面有铅笔写的四个字：「爸爸，星期六。」笔画歪，最后一个字还描过一遍。",
                        "十月十二日那天没有人来。据登记簿，那一阵他只在月中回过一次家；",
                        "这张票就在家里搁着，搁到那年冬天，然后就没有人了。",
                        "附注：本馆不收藏后悔，只收藏后悔留下来的东西。",
                ],
        },
        "papers": {
                "no": "〇〇二",
                "name": "退还的抽印本三册、手写成果目录一页",
                "meta": "一八八九至一八九三年 · 纸、墨水、邮戳",
                "body": [
                        "三册抽印本的收件地址都被划掉了。划得很用力，纸背都透了。",
                        "目录上列着十七项。最后一项旁边画过一个勾，又被另一支笔涂掉。",
                        "出事前的几年，他每天都留到很晚。他想用足够大的成果，把更早的那件事盖住。",
                        "他确实做出了一些成果——但那件事一直没有走，只是被压在纸下面。",
                        "馆方按：他没有把这件事怪在任何一个人头上。",
                        "因为没有人可以说，那是他之外的谁选的。",
                ],
        },
}

# ---------------- 恐惧导演（DREAD_CFG，v3.5） ----------------
# 玩家不动的时候，馆在动。全部不致命：不扣血、不改路径、不触发结局。
# rooms：按玩家 x 坐标分房间（x 上限）；bgm：分房间 BGM 文件名（art/ 下，缺省回退 bgm.ogg）
# idle_seconds：无输入累计多久触发下一条违规；violations：每房间按顺序各触发一次
const DREAD_CFG := {
        "idle_seconds": 20.0,
        "rooms": [
                # v3.6.8：馆外用雨声当环境主声（bgm_rain）；bgm_outside 文件留着备用（真结局等）
                {"id": "outside", "x_max": -1880, "bgm": "bgm_rain", "statue_ok": false},
                {"id": "stair", "x_max": 1400, "bgm": "bgm_stair", "statue_ok": false},
                {"id": "hall", "x_max": 4680, "bgm": "bgm_hall", "statue_ok": true},
                {"id": "wax", "x_max": 7960, "bgm": "bgm_wax", "statue_ok": true},
                {"id": "street", "x_max": 11240, "bgm": "bgm_street", "statue_ok": false},
                # 忆室：恐惧导演在这里永远不触发（_update_dread 对 memory 直接跳过）
                {"id": "memory", "x_max": 99999, "bgm": "bgm_memory", "statue_ok": false},
        ],
        "violations": ["candle_out", "whisper", "statue_behind", "keeper_closer", "heartbeat", "child_laugh"],
        "keeper_stages": [Vector2(7651, 220), Vector2(7815, 534), Vector2(7939, 690)],
        # 音效文件名（art/ 下，ogg/mp3/wav 任一；缺省静默，不影响运行）
        "sfx": {
                "whisper": ["whisper_1", "whisper_2", "whisper_3"],
                "child_laugh": "child_laugh",
                "candle_out": "candle_out",
                "heartbeat": "heartbeat",
                "footstep": "footstep",
                "footstep_echo": "footstep_echo",
        },
}

# ---------------- 忆室（v3.6，用户 16:13 全文设定 → 剧情_忆室_设定_全文.md） ----------------
# 内部恒定美好、不变质；零痕迹、零彩蛋、零线索；恐惧导演在这里永不触发；不写 GlobalState。
# 流程节点：和老师蜡像对峙结束之后、前往自身蜡像之前——凝视过老师蜡像，长廊的木门才出现。
const MEMORY_ROOM := {
        "unlock_flag": "face_teacher",                 # 看过老师蜡像
        "door_hall_pos": Vector2(7927, 88),            # 蜡像厅北墙东端的木门（画面）
        "door_hall_interact": Vector2(7927, 150),      # 长廊一侧按 F 的位置
        "door_hall_hint": "那扇不起眼的木门",
        "door_hall_lines": [
                "长廊尽头有一扇木门。和灰旧冰冷的墙面格格不入——它是暖色的。",
                "门缝里透出很轻的钢琴声，还有雨。",
        ],
        "enter_pos": Vector2(5716, 450),               # v3.8：木门内侧（壁炉左侧）               # 推门后：站在忆室木门内侧
        "enter_lines": [
                "门在你身后合上。",
                "雨声、琴声、壁炉的噼啪——都很轻。",
                "这里没有蜡的味道。",
        ],
        "exit_interact": Vector2(5713, 420),
        "exit_hint": "推开木门，回到长廊",
        "return_pos": Vector2(7927, 210),              # 回到长廊
        "exit_lines": [
                "你推开木门。琴声、雨声、暖意，在门缝合上的那一瞬全部切断。",
        ],
        "console_pos": Vector2(6223, 505),               # v3.8：茶几旁
        "console_hint": "看茶几上的掌机",
        "bgm": "bgm_memory",                           # 忆室主旋律：钢琴独奏
        "bgm_console": "bgm_console",                  # 掌机方块的同源变奏
        "ambient": ["amb_rain", "amb_fireplace"],      # 可选叠加层：细雨 / 壁炉噼啪（循环）
        # 安静的布景（规则 1：没有隐藏剧情、线索、彩蛋——只是看看）
        "lore": [
                {"pos": Vector2(5776, 330), "hint": "看墙上的全家福",
                        "lines": ["一幅色调柔和的全家福。", "画面稳定，没有变。"]},
                {"pos": Vector2(6123, 500), "hint": "看茶几上的东西",
                        "lines": ["半杯温水，一本摊开的薄书。", "你拿起书又放下——没有折角，没有批注，只是看到一半。"]},
                {"pos": Vector2(6568, 480), "hint": "看窗边的绿植",
                        "lines": ["窗台上的绿植，长得很安稳。", "窗外只有雨。"]},
                {"pos": Vector2(5857, 458), "hint": "看壁炉",
                        "lines": ["壁炉里的火很小，很稳。", "你站了一会儿。什么都没有发生。"]},
                {"pos": Vector2(6417, 425), "hint": "看钢琴",
                        "lines": ["浅原木色的钢琴，琴盖合着。", "琴声不知道从哪里来——你也不想知道。"]},
        ],
}

# ---------------- 男主自己的痕迹（蓝色，跨轮回永久保存） ----------------
const MY_TRACES := {
        "my_marks": {"kind": "marks", "pos": Vector2(137, 560), "hint": "看你刻下的数字", "lines": [
                "台阶上有新的刻痕：『四十七……四十八……』",
                "刻到这里就断了。——这是你自己留下的。",
        ]},
        "my_tip": {"kind": "writing", "pos": Vector2(465, 320), "hint": "看你留下的字", "lines": [
                "你的字迹：『我折返了。前面有路，但没人说它是出口。』",
                "——这是你自己留下的。你盯着这行字看了很久：它的笔迹，和墙上那些陌生的字迹几乎一模一样。",
        ]},
        "my_statue": {"kind": "statue", "pos": Vector2(7411, 300), "hint": "看这尊新蜡像", "lines": [
                "蜡像群里多了一尊新的，眉眼和你一模一样。这次，真的是你。",
                "——这是你自己留下的。",
        ]},
        "my_sacrifice": {"kind": "sacrifice", "pos": Vector2(4028, 845), "hint": "看你的蜡壳", "lines": [
                "凹室里又多了一具蜡壳，它身边刻着：『我也来过。』",
                "——这是你自己留下的。",
        ]},
}

const MY_CHAOS_LINES := [
        "（你用颤抖的手写下：到底第几次了。）",
        "（你写：折返的人也没能出去。）",
        "（你写：别数了。）",
        "（你写：快——）",
]

const TL5_CHAOS_LINES := [
        "别进来。",
        "睁着眼走到门前的那个人，后来也没能出去。",
        "出口是假的。出口是假的。",
        "数不清了。",
]

# ---------------- 开场与通用文本 ----------------
# v3.5 主线·寻女：男主是追着女儿进馆的。不写名字、不写「女儿」二字——
# 玩家从「小小的背影 / 闭着眼都认得的走路姿势」自己得出「孩子」。
# 「她没有回头」= 全作第一次「回头」母题的倒置：她没回头，所以他必须在 N1 学会回头。
const OPENING_LINES := [
        "雾很重。",
        "街角有个小小的背影，拐进了那栋楼。她走路的姿势，你闭着眼都认得。",
        "你喊了一声。她没有回头。门在她身后合上，没锁。",
        "你追到门口。门缝里透出暖黄的光，空气是蜡的味道。",
        "这条街你不认识。可你只知道一件事——她在里面。",
        "（WASD / 方向键移动。走近有 [F] 提示的东西，按 F 决定是否互动。对话/CG：点击 或 空格/回车/E。F9 清空永久存档。）",
]

const RELIC_DIALOGS := {
        "supply": [
                "地上摆着一份食物和水，压着一张蜡质的字条。布包叠得很整齐——放东西的人习惯把每件事做完。",
                "【字条】往下走到底的人，什么都没找到。只有饿。",
                "【字条】别问是谁放的。（背面还有一行小字）替我看看更深处。",
        ],
}

# ---------------- 决策树主线（N1→N10，2026-12-01 定稿，选项名严格用树上的字母） ----------------
# 真线（唯一）：C→G→D→I→J→L→N→S→U→X；结果资格制：Z1/Z5 人人可见可选，资格只决定结果
const TRUE_LINE := ["C", "G", "D", "I", "J", "L", "N", "S", "U", "X"]

# pre = 出现条件（男主路径的最后一个字母）；空数组 = 仅在开局路径为空时出现
const TREE_NODES := {
        "n1": {"pre": [], "pos": Vector2(-2092, 420), "prompt": "馆门就在眼前。她进去还不到一分钟。雾从身后漫过来。",
                "options": [
                        {"letter": "A", "text": "推门，进入蜡像馆"},
                        {"letter": "B", "text": "在门前止步"},
                        {"letter": "C", "text": "回头，走进身后的雾里"},
                ]},
        "n2c": {"pre": ["C"], "pos": Vector2(-2994, 400), "prompt": "街道两侧的店铺一模一样，连窗台上的花盆都一模一样。墙上贴着一张寻人启事，照片被雾洇成一片白。",
                "options": [
                        {"letter": "F", "text": "在雾中走动"},
                        {"letter": "G", "text": "原地观察"},
                ]},
        "n3d": {"pre": ["D"], "pos": Vector2(4264, 400), "prompt": "展厅的门拒绝了你。（往西走，是无尽楼梯的入口。）",
                "options": [
                        {"letter": "H", "text": "待在大厅，哪儿也不去"},
                ]},
        "n3e": {"pre": ["E", "I"], "pos": Vector2(238, 300), "prompt": "下行口就在眼前，台阶一级级沉进黑暗里。",
                "options": [
                        {"letter": "J", "text": "探索楼梯"},
                        {"letter": "K", "text": "对着楼梯唱歌"},
                ]},
        "n4j": {"pre": ["J"], "pos": Vector2(280, 620), "prompt": "楼梯深处立着一个背影，背对着你，一动不动。",
                "options": [
                        {"letter": "L", "text": "靠近神秘背影"},
                        {"letter": "M", "text": "远离背影，向更深处走去"},
                ]},
        "n5l": {"pre": ["L"], "pos": Vector2(423, 660), "prompt": "背影的呢喃很轻，像从很远的年代传来。",
                "options": [
                        {"letter": "N", "text": "聆听呢喃"},
                        {"letter": "O", "text": "转身离开"},
                ]},
        "n6n": {"pre": ["N"], "pos": Vector2(575, 620), "prompt": "呢喃停了。面前的墙纸下，透出一线很淡的光。",
                "options": [
                        {"letter": "R", "text": "无视提示，向楼下走去"},
                        {"letter": "S", "text": "思考提示，闭眼摸墙走光路"},
                ]},
        "n5m": {"pre": ["M"], "pos": Vector2(718, 700), "prompt": "楼梯的深处分成两截：一截向上，一截向下。",
                "options": [
                        {"letter": "P", "text": "踏上向上的阶梯"},
                        {"letter": "Q", "text": "踏下向下的阶梯"},
                ]},
        "n6p": {"pre": ["S", "P"], "pos": Vector2(7012, 150), "prompt": "展厅。满屋的蜡像没有脸，人群里散落着几尊有脸的。",
                "options": [
                        {"letter": "T", "text": "平复心情，聆听周围细碎的声音"},
                        {"letter": "U", "text": "探索，观察周围的蜡像"},
                ]},
        "n7t": {"pre": ["T"], "pos": Vector2(7062, 700), "prompt": "细碎的声音越来越多，蜡像们好像在朝你围过来。",
                "options": [
                        {"letter": "V", "text": "继续聆听"},
                        {"letter": "W", "text": "进入角落里突然出现的门"},
                ]},
        "n7u": {"pre": ["U"], "pos": Vector2(7860, 340), "prompt": "你看清了蜡像们没有脸的原因。（出口的门，就在展厅东侧。）",
                "options": [
                        {"letter": "Y", "text": "与蜡像对话"},
                ]},
        "n8": {"pre": ["W", "X"], "pos": Vector2(11075, 380), "prompt": "雾街的尽头，立着一扇门。",
                "options": [
                        {"letter": "Z1", "text": "闭上眼睛探索"},
                        {"letter": "Z2", "text": "睁着眼向前走"},
                ]},
        "n9": {"pre": ["Z2"], "pos": Vector2(11203, 460), "prompt": "雾的更深处还有一扇门。你推了推——纹丝不动。",
                "options": [
                        {"letter": "Z3", "text": "在门前等着"},
                        {"letter": "Z4", "text": "回头，回无尽楼梯"},
                ]},
        "n10": {"pre": ["Z3"], "pos": Vector2(11203, 300), "prompt": "那个和你长得一样的人，闭着眼推开了门。",
                "options": [
                        {"letter": "Z5", "text": "为了你好，推开他"},
                        {"letter": "Z6", "text": "公平，目送他离开"},
                ]},
}

# ---------------- 结局（9 假结局=死 / 2 伪结局=轮回 / 2 真结局） ----------------
# kind: death=死亡+1，永久锁真结局门；cycle=轮回+1；true=通关结算
const ENDINGS := {
        "violence": {"kind": "death", "title": "拒绝暴力", "cg": "",
                "lines": [
                        "你把玻璃砸了。碎片还在响的时候，你的手已经开始变硬。",
                        "第二天，柜台上多了一只小丑玩偶，摆在你砸开的那一格。",
                        "它一直在喊同一句话：不是我，不是我。",
                        "没有人打碎它。它本来就在那儿。",
                ]},
        "goods": {"kind": "death", "title": "货架上的商品", "cg": "",
                "lines": [
                        "你砸开了橱窗。玻璃落下来，没有声音。",
                        "柜台上那盏灯照着你，也照着空出来的那一格。",
                        "第二天，那一格里摆着一件新的东西，标价签上写着「本人」。",
                ]},
        "bystander": {"kind": "death", "title": "口喊无关的旁观者", "cg": "",
                "lines": [
                        "你站在门槛上，什么也没做。",
                        "后来你只记得自己一直在喊，喊给谁听，已经不知道了。",
                        "再后来，展厅角落多了一尊小丑。不会动，也不会再喊。",
                ]},
        "grave": {"kind": "true", "title": "我来看你了", "cg": "",
                "lines": [
                        "一阵白光闪过。",
                        "你睁开眼，发现自己站在一面墓碑前。",
                        "妻子穿着一身黑色的衣服，站在你旁边，没有看你。",
                        "你想起来了：今天是女儿去世的一周年。",
                        "你们是来扫墓的。",
                        "你蹲下去，把手放在石头上。石头是凉的，和那天一样。",
                        "「我来看你了。」",
                ]},
        "sink": {"kind": "death", "title": "沉睡", "cg": "res://art/cg_stair_return.png",
                "lines": [
                        "你在门前停住了。你靠着门坐下来，想先歇一歇。",
                        "雾漫过来，像一床被子。",
                        "你睡着了，再也没有醒。",
                ]},
        "lost_f": {"kind": "death", "title": "迷失", "cg": "",
                "lines": [
                        "你在雾里乱走。",
                        "相同的店铺，相同的窗台，相同的角度——",
                        "你再也找不到来时的路。",
                ]},
        "lost_h": {"kind": "death", "title": "迷失", "cg": "",
                "lines": [
                        "你决定待在大厅里，哪儿也不去。",
                        "大厅的蜡味越来越浓。你数着天花板上的裂纹，数着数着——",
                        "忘了自己为什么要数。",
                ]},
        "quiet": {"kind": "death", "title": "保持安静", "cg": "",
                "lines": [
                        "你对着楼梯唱起歌来。",
                        "楼梯间安静得可怕——你的歌声没有激起任何回音，像被什么东西一口吞掉了。",
                        "你再也没有能发出声音。",
                ]},
        "trapped": {"kind": "death", "title": "困死", "cg": "",
                "lines": [
                        "你退开了。背影缓缓消失。",
                        "楼梯间的出口，不知什么时候没有了。",
                        "你被困在了这里。",
                ]},
        "sad": {"kind": "death", "title": "悲伤", "cg": "",
                "lines": [
                        "你踏上下行的阶梯。一级，又一级。",
                        "每一阶都刻着一段你忘掉的记忆。",
                        "走到底的时候，你已经想不起自己为什么要走了。",
                ]},
        "reckless": {"kind": "death", "title": "鲁莽", "cg": "",
                "lines": [
                        "你没有理会那些提示，径直向楼下走去。",
                        "楼梯无穷无尽。",
                ]},
        "assimilated": {"kind": "death", "title": "同化", "cg": "res://art/cg_wax_trust.png", "my_trace": "my_statue",
                "lines": [
                        "你停下来，继续听那些细碎的声音。",
                        "蜡像们围了过来。蜡漫过你的脚踝、膝盖、胸口——",
                        "你成了它们中的一个。",
                ]},
		"starve": {"kind": "death", "title": "饥饿", "cg": "res://art/cg_stair_starve.jpg", "my_trace": "my_marks",
			"lines": [
				"你回头，回到无尽楼梯。",
				"第2遍路过那具尸体的时候，你发现旁边多了『新鲜的肉』。",
				"你已经想不起来，第一遍路过时，它是什么样子。",
				"……",
				"倒下之前，你在台阶上刻下走过的级数。四十七……四十八……",
			]},
        "changed": {"kind": "cycle", "title": "改变", "cg": "",
                "lines": [
                        "你目送他离开。",
                        "雾，散了。你被传送回蜡像馆外。",
                        "门口躺着一个晕倒的人。你认得那张脸。",
                        "（轮回没有停。下一个『他』，已经在门口了。）",
                ]},
        "devoured": {"kind": "cycle", "title": "异化", "cg": "",
                "lines": [
                        "你开口，和蜡像说话。",
                        "没想到它们一一应答。馆里的空位那么多——",
                        "它们说，缺一个管事的人。",
                        "你留下来了。",
                ]},
        "true_we": {"kind": "true", "title": "我们在", "cg": "res://art/cg_true_end.png",
                "lines": [
                        "你闭上眼睛，走向那扇门。",
                        "这一次，门没有等你看清它——门开了。",
                        "门外，他们都在。",
                        "「我们在。」",
                ]},
        "true_selfish": {"kind": "true", "title": "自私鬼", "cg": "res://art/cg_true_end.png",
                "lines": [
                        "雾里走来一个人，和你长得一模一样。他闭着眼，摸向那扇门。",
                        "你趁他没进门，一把推开他。",
                        "你进了门。门在你身后关上。",
                        "你推开门——他们都在门外等你。",
                        "（这扇门，是从别人手里抢来的。）",
                ]},
        "dream": {"kind": "death", "title": "梦", "cg": "res://art/cg_dream.png",
                "lines": DREAM_TAIL},   # 前半（90% 与真结局一致）由 _run_ending 的 extra_head 拼入
}

# 假结局·梦：真/假前 90% 一致，分叉在最后一帧（15:41 拍板）
# v3.5：女儿已死。假结局里她「在」，但手里没有糖；真结局门外根本没有她。
const DREAM_HEAD_Z1 := [
        "你闭上眼睛，走向那扇门。",
        "门开了。",
        "门外，他们都在。",
        "她手里没有糖。你没有注意到。",
]
const DREAM_HEAD_Z5 := [
        "雾里走来一个人，和你长得一模一样。他闭着眼，摸向那扇门。",
        "你趁他没进门，一把推开他。",
        "你进了门。门在你身后关上。",
        "你推开门——他们都在门外等你。",
        "她手里没有糖。你没有注意到。",
]
const DREAM_TAIL := [
        "画面一黑。",
        "再睁眼时，你站在蜡像馆的大厅中央。",
        "所有人都仰着头看你。",
        "你已经是一尊蜡像。",
]

# ============ 伊莱（Eli）：男主剥离出的镜像自我 ============
# 细框眼镜、浅色学术衬衫、恒定温和微笑。不消失、不跟随、不指路、不预警、不安慰。
# 台词固定两段：先平静翻出一段痛苦回忆 → 最后只给一句极简指令。
const ELI_NAME := "伊莱"

const ELI_DIALOGS := {
        "gate": [
                {"text": "「好久不见。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你在这条街上站了很久。你以为是你在等门开。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「门早就开了。是你还不想进去。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「进去以后，你就得承认自己为什么会站在这里。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「我在里面等你。不急。」", "speaker": "伊莱", "mood": "neutral"},
        ],
                "street": [
                {"text": "「两边一模一样，对不对。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你数过几家？数到第五家，就没再往下数了。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「别回头看橱窗。里面的灯是给你看的，不是给你进的。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「尽头那扇门开着。走过去，别停。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "memory": [
                {"text": "「这里很暖。比你记得的那几年都暖。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「在这儿你什么都不用做，也没人会怪你。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「……可你知道这不是真的。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "hall": [
                {"text": "「你来了。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「这栋楼里没有钟。你注意到没有——你走进来这么久，一次都没听到过。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「因为你不想知道现在几点。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「往前走吧。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "parents": [
                {"text": "「他们一直站在一起。你分不开他们，对不对。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你小时候考砸过一次。那晚他们没骂你，只坐在客厅里，谁都不说话。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你那天学会了，犯错要自己先认，免得让他们开口。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你也说点什么吧。我听着。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「我也没办法，我只想好好的生活。是现实生活压垮了我。」", "speaker": "你", "mood": "sad"},
                {"text": "「……」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「说到底，你优先顾及的只有你自己。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "（他没有提高声音。他甚至还在笑。）", "speaker": "", "mood": "neutral"},
                {"text": "「去那里吧。」", "speaker": "伊莱", "mood": "neutral"},
        {"text": "（他说的是楼梯上面。展厅那扇从里面反锁的门，就是他说的「那里」。）", "speaker": "", "mood": "neutral"},
        ],
        "fog": [
                {"text": "「你第一次走这条街，是为了找她。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「那时候你也数店。数到第五家就停了——和今天一样。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你读博那会儿就这样，认准一条路，宁可绕远也不肯问人。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「后来你把她弄丢了。你连报警都没敢去。」", "speaker": "伊莱", "mood": "sad"},
                {"text": "（他没有说下去。雾把两个人的呼吸都压得很低。）", "speaker": "", "mood": "neutral"},
        ],
        "mem_door": [
                {"text": "「门出现了。就在你盯着老师看的那会儿。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「你要进去，我不拦你。里面很暖，暖得像有人替你把日子过好了。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「但你得知道——进去的人，出来的时候少一样东西。」", "speaker": "伊莱", "mood": "sad"},
                {"text": "「上一次你少的是『想出去』。这一次，你自己称一称。」", "speaker": "伊莱", "mood": "sad"},
                {"text": "（他没有跟过来。他只是站在门口，看着你，像在看一份还没归档的材料。）", "speaker": "", "mood": "neutral"},
        ],
        "wax_first": [
                {"text": "「先别急着往里走。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「多看看他们。你认得出来的。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「尤其是那位穿长裙的夫人，和拿手杖的那位老师。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「看久一点。别怕——他们比你更怕被看。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "（走到蜡像前按 F，可以看得更近。）", "speaker": "", "mood": "neutral"},
        ],
        "wife_pre": [
                {"text": "「她从来不问你去了哪里。你觉得那是信任。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「还是因为她问过一次，你的脸色让她再也不敢问。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「继续走吧。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "daughter": [
                {"text": "「这一尊，你可以不看。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「但你每次都会看。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「往前走吧。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "teacher": [
                {"text": "「他从来没有为难过你。这一点你一直很清楚，所以更难办。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「他只是按规矩办事。规矩没有为你改过，也没有害过你。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「继续走吧。」", "speaker": "伊莱", "mood": "neutral"},
        ],
        "self": [
                {"text": "「到最后，你只需要看着你自己。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「我不会替你判。我只是站在这里，让你没法假装没看见我。」", "speaker": "伊莱", "mood": "neutral"},
                {"text": "「走到终点吧。」", "speaker": "伊莱", "mood": "neutral"},
        ],
}

# 前史：只读背景常量，不进任何实时台词
const BACKSTORY := {
        "era": "十九世纪末，欧洲小城。",
        "before": "博士读了七年。导师的补贴低，但合规矩，也没有恶意。家里为供他读书押上了太多，退路被沉没成本锁死。",
        "fault": "他在论文里造了假。毕业四五年后被人翻出来：学位撤销、教职开除、学会除名。",
        "accident": "举家迁离的路上，一辆车失误撞上来。女儿没有活下来。交警判他没有责任。",
        "guilt": "他愧疚的不是那辆车，是——如果不造假，就不会走那条路。",
        "promise": "东窗事发之前，女儿说过想一家人一起去蜡像馆。他一直忙，一次一次往后推，推到女儿死。",
        "after_fault": "造假之后他一直不安，于是每天把自己按在桌子上，想做出足够大的成果把那件事盖住。他确实做出了一些成果。",
        "realize": "直到被翻出来的那天他才明白：用成果去补造假，是荒谬的，也是徒劳的。",
        "blame": "他甚至不知道该怪谁——因为每一步都是他自己选的。",
}
