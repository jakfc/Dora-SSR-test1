import { Content, Node, Rect, Size, Sprite, Texture2D, Vec2 } from 'Dora';
import { frameScaleOf } from 'src/config/FrameScale';

/**
 * ============================================================
 *  美术资源接入层（唯一出口）
 * ============================================================
 *
 * 设计约定见 `docs/美术素材清单与AI生成规范.md`：
 *   - 所有图片放在项目根目录的 `assets/` 下，路径写在本文件的 `ART` 表里；
 *   - 表里是「设计像素」尺寸，引擎按当前窗口自动等比缩放；
 *   - 表中每一项都可缺失：文件不存在时自动回退到原来的程序化方块绘制，
 *     所以**换素材不需要改代码**，只要把同名文件放进对应路径即可。
 *
 * 换正式美术时的三种情况：
 *   1) 尺寸/构图与占位素材一致  → 直接覆盖同名文件，什么都不用改；
 *   2) 想改目标大小            → 改这一项的 h（内容显示高度）或 w（宽度）；
 *   3) 想换别的文件名/目录      → 改这一项的 path。
 *
 * 清晰度：同目录里若有 `<名字>@2x.png` 主稿，代码自动优先用它（见 hiPathOf），
 * 没有才退回 1x。显示大小只由 w/h 决定，与贴图分辨率无关 —— 补主稿不会改变画面尺寸。
 *
 * padTop / padBottom 是「占位素材实测的内容空白比例」：
 * 占位图按画布底部对齐、四周留白，所以按内容高度换算画布高度。
 * 正式美术若按画布满幅绘制（推荐），把这两项删掉即可（默认 0）。
 */

/** 总开关：改成 false 可一次性回到纯程序化绘制（对比用）。 */
export const USE_ART = true;

export interface ArtSpec {
	/** 相对项目根目录的图片路径。 */
	path: string;
	/** 目标「内容」显示高度（设计像素）。按纹理比例推算宽度，不会拉伸。 */
	h?: number;
	/** 目标显示宽度（设计像素）。给了 h 时以 h 为准。 */
	w?: number;
	/** 需要由调用方在运行时设定 size 的图（背景、UI 底板等）。 */
	stretch?: boolean;
	/** 锚点，默认 (0.5, 0) 即底边水平居中，正好贴地。 */
	ax?: number;
	ay?: number;
	/** 纹理顶部/底部留白占画布的比例（占位素材实测值，正式素材填 0）。 */
	padTop?: number;
	padBottom?: number;
	/** 从纹理顶部按比例裁掉（0~1），用于「城门开启」等状态。 */
	cropTop?: number;
	/** 需要水平镜像的素材。 */
	flipX?: boolean;
}

/**
 * 人高基准：所有立在地上的东西，高度都用「人」为单位标注。
 * 1 人 = 50 设计像素（族丁 villager_* 的画布高）。
 * 这张表就是「美术素材和人的对应关系」，改素材时照它量，别凭手感。
 */
export const PERSON_H = 50;

/**
 * 各资产相对人的身高目标值（单位：人）。
 * 只用管世界里的立物；UI/图标不参与。
 * `tools/audit_person_scale.py` 会拿实测值跟这里对账，差值超过 0.2 人就算不合格。
 */
export const PERSON_TARGET: Record<string, number> = {
	// 人：基准
	'villager_IDLE': 1.0,
	'villager_FARMER': 1.0,
	'villager_SALT_WORKER': 1.0,
	'villager_BUILDER': 1.0,
	'villager_MILITIA': 1.0,
	'villager_KUNG_FU': 1.0,
	'villager_ARCHER': 1.0,
	// 王叔杲是主角，比族丁高半个头
	'player_idle': 1.08,
	// 贼兵：斥候跟人差不多，武士高一头，头目要压人一头
	'enemy_SCOUT': 1.04,
	'enemy_SAMURAI': 1.24,
	'enemy_BOSS': 1.64,
	// 农具／道具：不得高过人的胸口（0.55）
	'tool_hoe': 0.52,
	'tool_shovel': 0.52,
	'tool_hammer': 0.52,
	'tool_spear': 0.52,
	'tool_manual': 0.52,
	'tool_bow': 0.52,
	'salvage_driftwood': 0.48,
	'salvage_salt_bag': 0.48,
	// 田：贴地，只到人膝盖
	'lm_paddy_lv0': 0.7,
	'lm_paddy_lv1': 0.7,
	'lm_paddy_lv2': 0.7,
	'lm_paddy_lv3': 0.7,
	'lm_saltflat_lv0': 1.0,
	'lm_saltflat_lv1': 1.0,
	'lm_saltflat_lv2': 1.0,
	'lm_saltflat_lv3': 1.0,
	// 民居：草屋 2 人、砖房 2.5 人、楼房 3 人（人进门必须明显矮一截）
	'lm_house_plot': 0.5,
	'lm_house_lv1': 3.0,
	'lm_house_lv2': 3.8,
	'lm_house_lv3': 4.6,
	// 城墙／敌台：墙 5.0 人，lv1 敌台拔高到 5.5~5.6 人、上墙段 4.2 人、lv2 5.1~5.2 人
	// ⚠ tower_arrow* 三行是第十二轮删箭塔后留下的退役记账：图还在盘上、登记还在，
	// 只是 src/ 里再没有代码取它们（账落 tools/_probe_assetcov.lua 的 DEAD 名单）。
	'lm_MAIN_WALL': 5.0,
	'lm_wall_segment': 5.0,
	'lm_wall_end_w': 5.0,
	'lm_wall_end_e': 5.0,
	'lm_barbican_wall': 5.0,
	'tower_arrow': 5.6,
	'tower_cannon': 5.5,
	'tower_arrow_onwall': 4.2,
	'tower_cannon_onwall': 4.2,
	'tower_arrow_lv2': 5.2,
	'tower_cannon_lv2': 5.1,
	// 官署／宗祠：3 人起步，升级逐级拔高
	'lm_SALT_OFFICE': 3.8,
	'lm_ANCESTRAL_HALL': 5.0,
	'lm_ANCESTRAL_HALL_lv3': 6.4,
	'lm_ANCESTRAL_HALL_lv4': 7.4,
	'lm_ANCESTRAL_HALL_lv5': 8.4,
	// 城门：门楼 4.36 人，门洞净空够两个人并排走
	'lm_INNER_GATE': 5.4,
	'lm_INNER_GATE_lv2': 6.0,
	'lm_INNER_GATE_lv3': 6.6,
	'lm_EAST_GATE': 6.0,
	'lm_EAST_GATE_lv2': 6.6,
	'lm_EAST_GATE_lv3': 7.2,
	'lm_EAST_OUTER_GATE': 6.0,
	'lm_EAST_OUTER_GATE_lv2': 6.6,
	'lm_EAST_OUTER_GATE_lv3': 7.2,
	'gate_portcullis': 1.75,
	'gate_cannon_body': 0.9,
	'gate_cannon_mount': 0.7,
	// 码头：桥面比人略高，桩子插在水里，总高约 3 人
	// 栈桥是低矮的水上平台：连桩带面 2 人高（比人高一点，人才走得上去）
	'lm_pier_W': 2.05,
	'lm_pier_E': 2.05,
	'lm_pier_W_damaged': 2.05,
	'lm_pier_E_damaged': 2.05,
	'lm_pier_W_broken': 2.05,
	'lm_pier_E_broken': 2.05,
};

/** 取某资产的目标身高（人）；不在表里的返回 0 表示不参与对账。 */
export function personTarget(id: string): number {
	const t = PERSON_TARGET[id];
	return t === undefined ? 0 : t;
}

export const ART: Record<string, ArtSpec> = {
	// ---------- 背景层 ----------
	'sky_day': { path: 'assets/bg/d01_sky_day.png', stretch: true, ax: 0, ay: 0 },
	'sky_dusk': { path: 'assets/bg/d02_sky_dusk.png', stretch: true, ax: 0, ay: 0 },
	'sky_night': { path: 'assets/bg/d03_sky_night.png', stretch: true, ax: 0, ay: 0 },
	'night_mask': { path: 'assets/bg/d07_night_mask.png', stretch: true, ax: 0, ay: 0 },
	// 地面横向平铺（每块 640x160 = 设计尺寸，正好等于 GROUND_Y）
	'ground_city': { path: 'assets/bg/d04_ground_fortress.png', w: 640, h: 160, stretch: true, ax: 0, ay: 0 },
	'ground_beach': { path: 'assets/bg/d05_ground_beach.png', w: 640, h: 160, stretch: true, ax: 0, ay: 0 },
	// 地面变体：与主图同尺寸、可无缝拼接，隔一块换一张，打散 640 像素的重复格子感
	'ground_beach_b': { path: 'assets/bg/d05_ground_beach_b.png', w: 640, h: 160, stretch: true, ax: 0, ay: 0 },
	'ground_beach_c': { path: 'assets/bg/d05_ground_beach_c.png', w: 640, h: 160, stretch: true, ax: 0, ay: 0 },
	'ground_city_b': { path: 'assets/bg/d04_ground_fortress_b.png', w: 640, h: 160, stretch: true, ax: 0, ay: 0 },
	// 地面碎屑（碎石 / 草丛 / 贝壳），透明底，随机撒在地面上打断重复感
	// 地面碎屑：单张小地物（石块 / 草簇 / 贝壳 / 木屑），散在滩涂上打散铺装的等距节拍
	'ground_decal_01': { path: 'assets/sprites/props/decal_rock_01.png', h: 10 },
	'ground_decal_02': { path: 'assets/sprites/props/decal_rock_02.png', h: 7 },
	'ground_decal_03': { path: 'assets/sprites/props/decal_grass_01.png', h: 14 },
	'ground_decal_04': { path: 'assets/sprites/props/decal_grass_02.png', h: 11 },
	'ground_decal_05': { path: 'assets/sprites/props/decal_shell_01.png', h: 6 },
	'ground_decal_06': { path: 'assets/sprites/props/decal_wood_01.png', h: 8 },
	'horizon': { path: 'assets/bg/d06_horizon_silhouette.png', w: 1280, h: 160, stretch: true, ax: 0, ay: 0 },
	// 大帽山：远景唯一的主峰剪影。不平铺、只摆一座，给整条海岸线一个可辨认的地理锚
	// （horizon 是 1280 宽的无缝带，重复感靠镜像压；主峰必须是「只有一个」才立得住）。
	// 尺寸只给 w：1x 画布 160×380（@2x 320×760），按宽高比推显示高 = 380，
	// base 落 GROUND_Y(104) ⇒ 峰顶离地 380、世界 y 484，仍在雾带顶 FOG_TOP(=GROUND_Y+420=524) 之下，
	// 不会穿出雾层。⚠ 改 w 要连带复核峰顶与雾带/屋影的关系，不要只看不顺眼就放大。
	'daluo_mountain': { path: 'assets/bg/b09_daluo_mountain.png', w: 160, ax: 0, ay: 0 },

	// 中景村舍 / 标题封面 / 结算画面
	'mid_houses': { path: 'assets/bg/d08_mid_houses.png', w: 1280, h: 160, stretch: true, ax: 0, ay: 0 },
	'title_bg': { path: 'assets/bg/d09_title_bg.png', stretch: true, ax: 0, ay: 0 },
	'cg_01': { path: 'assets/bg/cg01_wokou_raid.png', stretch: true, ax: 0.5, ay: 0.5 },
	'cg_02': { path: 'assets/bg/cg02_return_oath.png', stretch: true, ax: 0.5, ay: 0.5 },
	'cg_03': { path: 'assets/bg/cg03_eighteen_sections.png', stretch: true, ax: 0.5, ay: 0.5 },
	'cg_04': { path: 'assets/bg/cg04_barbican_dawn.png', stretch: true, ax: 0.5, ay: 0.5 },
	'over_victory': { path: 'assets/bg/d10_victory.png', stretch: true, ax: 0, ay: 0 },
	'over_defeat': { path: 'assets/bg/d11_defeat.png', stretch: true, ax: 0, ay: 0 },
	'fog_cloud': { path: 'assets/bg/b09_fog_cloud.png', w: 400, h: 400, stretch: true, ax: 0, ay: 0 },

	// ---------- 地标建筑：升级 = 换一座楼，每级都有独立模型 ----------
	'lm_ANCESTRAL_HALL': { path: 'assets/buildings/b01_shrine.png', w: 253, padBottom: 0.011 },
	'lm_ANCESTRAL_HALL_lv2': { path: 'assets/buildings/b01_shrine_lv2.png', w: 283, padBottom: 0.011 },
	'lm_ANCESTRAL_HALL_lv3': { path: 'assets/buildings/b01_shrine_lv3.png', w: 257, padBottom: 0.011 },
	'lm_ANCESTRAL_HALL_lv4': { path: 'assets/buildings/b01_shrine_lv4.png', w: 239, padBottom: 0.011 },
	'lm_ANCESTRAL_HALL_lv5': { path: 'assets/buildings/b01_shrine_lv5.png', w: 223, padBottom: 0.011 },
	'lm_SALT_OFFICE': { path: 'assets/buildings/b03_salt_office.png', w: 215 },
	'lm_INNER_GATE': { path: 'assets/buildings/b04_inner_water_gate.png', w: 185, padBottom: 0.003 },
	'lm_INNER_GATE_lv2': { path: 'assets/buildings/b04_inner_water_gate_lv2.png', w: 176, padBottom: 0.003 },
	'lm_INNER_GATE_lv3': { path: 'assets/buildings/b04_inner_water_gate_lv3.png', w: 165, padBottom: 0.003 },
	'lm_INNER_GATE_broken': { path: 'assets/buildings/b04_inner_water_gate_broken.png', w: 185, padBottom: 0.003 },
	'lm_MAIN_WALL': { path: 'assets/buildings/b05_main_wall.png', w: 281 },
	'lm_wall_segment': { path: 'assets/buildings/b05_wall_segment.png', w: 640, ax: 0 },
	'lm_wall_end_w': { path: 'assets/buildings/b05_wall_end_w.png', w: 160, ax: 0 },
	'lm_wall_end_e': { path: 'assets/buildings/b05_wall_end_e.png', w: 160, ax: 1 },
	'lm_barbican_wall': { path: 'assets/buildings/b05b_barbican_wall.png', w: 340, ax: 0 },
	'lm_EAST_GATE': { path: 'assets/buildings/b06_east_gate_barbican.png', w: 193, padBottom: 0.009 },
	// 东门开启后的状态：门洞吊闸升起，直接换开启态贴图
	'lm_EAST_GATE_open': { path: 'assets/buildings/b06_east_gate_open.png', w: 193, padBottom: 0.009 },
	// 城门被攻破（耐久归零）后的破损态
	'lm_EAST_GATE_broken': { path: 'assets/buildings/b06_east_gate_broken.png', w: 193, padBottom: 0.009 },
	'lm_EAST_GATE_lv2': { path: 'assets/buildings/b06_east_gate_lv2.png', w: 181, padBottom: 0.009 },
	'lm_EAST_GATE_lv3': { path: 'assets/buildings/b06_east_gate_lv3.png', w: 169, padBottom: 0.009 },
	// 东门瓮城外门（迎敌大门：常态 / 开启 / 破损 / Lv2 / Lv3）
	'lm_EAST_OUTER_GATE': { path: 'assets/buildings/b06b_outer_gate.png', w: 193, padBottom: 0.009 },
	'lm_EAST_OUTER_GATE_open': { path: 'assets/buildings/b06b_outer_gate_open.png', w: 193, padBottom: 0.009 },
	'lm_EAST_OUTER_GATE_broken': { path: 'assets/buildings/b06b_outer_gate_broken.png', w: 193, padBottom: 0.009 },
	'lm_EAST_OUTER_GATE_lv2': { path: 'assets/buildings/b06b_outer_gate_lv2.png', w: 181, padBottom: 0.009 },
	'lm_EAST_OUTER_GATE_lv3': { path: 'assets/buildings/b06b_outer_gate_lv3.png', w: 169, padBottom: 0.003 },
	// 民居：每级一座（lv0 是空地地基）
	'lm_house_plot': { path: 'assets/buildings/b12_house_plot.png', w: 43 },
	'lm_house_lv1': { path: 'assets/buildings/b12_house_lv1.png', w: 139 },
	'lm_house_lv2': { path: 'assets/buildings/b12_house_lv2.png', w: 187 },
	'lm_house_lv3': { path: 'assets/buildings/b12_house_lv3.png', w: 230 },
	// 水田：荒地 → 熟田，每级一张（东西两块水田共用）
	'lm_paddy_lv0': { path: 'assets/buildings/b02_paddy_lv0.png', w: 190, padBottom: 0.045 },
	'lm_paddy_lv1': { path: 'assets/buildings/b02_paddy.png', w: 190, padBottom: 0.045 },
	'lm_paddy_lv2': { path: 'assets/buildings/b02_paddy_lv2.png', w: 190, padBottom: 0.045 },
	'lm_paddy_lv3': { path: 'assets/buildings/b02_paddy_lv3.png', w: 190, padBottom: 0.045 },
	// 盐田：荒地 → 盐场，每级一张（东西两块盐田共用）
	'lm_saltflat_lv0': { path: 'assets/buildings/b10_saltflat_lv0.png', w: 470, padBottom: 0.03 },
	'lm_saltflat_lv1': { path: 'assets/bg/b10_outer_salt_flat.png', w: 470, padBottom: 0.03 },
	'lm_saltflat_lv2': { path: 'assets/buildings/b10_saltflat_lv2.png', w: 470, padBottom: 0.03 },
	'lm_saltflat_lv3': { path: 'assets/buildings/b10_saltflat_lv3.png', w: 470, padBottom: 0.03 },
	// 东门闸门：可上下滑动的铁闸（闭门落下 / 开门升起），与城门楼分开画，开关才不割裂
	'gate_portcullis': { path: 'assets/buildings/b06_east_gate_portcullis.png', w: 68 },
	// 门顶佛郎机炮（炮身 + 炮架分开便于两态换图）
	'gate_cannon_body': { path: 'assets/sprites/props/gate_cannon_body.png', w: 80, ay: 0.5 },
	'gate_cannon_mount': { path: 'assets/sprites/props/gate_cannon_mount.png', w: 70 },
	// 敌台：lv1 是低矮炮台、lv2 画布更宽更高，按可见内容同宽折算保持像素比例
	// tower_arrow* = 已退役的箭楼图（第十二轮用户令删箭塔，射箭职能搬到城墙栈道），
	// 登记保留是为了「图还在盘上」这件事有账可查；真要清理素材时照这三行删就不会误删。
	'tower_arrow': { path: 'assets/buildings/b07_tower_arrow.png', w: 112 },
	'tower_cannon': { path: 'assets/buildings/b08_tower_cannon.png', w: 110 },
	'tower_arrow_onwall': { path: 'assets/buildings/b07_tower_arrow_onwall.png', w: 112 },
	'tower_cannon_onwall': { path: 'assets/buildings/b08_tower_cannon_onwall.png', w: 112 },
	// 王家拳的气劲波（武师远程放波）。缺图时 Villager 退回程序化月牙，不会崩
	'fx_qi_wave': { path: 'assets/sprites/props/fx_qi_wave.png', w: 34, ay: 0.5 },
	'tower_arrow_lv2': { path: 'assets/buildings/b07_tower_arrow_lv2.png', w: 156 },
	'tower_cannon_lv2': { path: 'assets/buildings/b08_tower_cannon_lv2.png', w: 153 },
	'tower_cannon_broken': { path: 'assets/buildings/b08_tower_cannon_broken.png', w: 110 },
	// 东西海岸登陆点（同一张滩头图，摆在两头）
	'lm_coast': { path: 'assets/bg/b11_coast.png', w: 300 },
	// 两头的倭寇码头：完好时贼船靠岸，拆了就只剩散兵
	// 码头：id 必须跟 GameScene 的 `lm_pier_${side}` 对上（side 是 W/E）
	'lm_pier_W': { path: 'assets/buildings/b13_pier.png', w: 150 },
	'lm_pier_E': { path: 'assets/buildings/b13_pier.png', w: 150 },
	// 半毁：桥板拒起、栏杆断一截、桩子斜了——打到一半就能看出来
	'lm_pier_W_damaged': { path: 'assets/buildings/b13_pier_damaged.png', w: 150 },
	'lm_pier_E_damaged': { path: 'assets/buildings/b13_pier_damaged.png', w: 150 },
	'lm_pier_W_broken': { path: 'assets/buildings/b13_pier_broken.png', w: 150 },
	'lm_pier_E_broken': { path: 'assets/buildings/b13_pier_broken.png', w: 150 },

	// ---------- 角色 ----------
	'player_idle': { path: 'assets/sprites/player/player_idle_01.png', h: 54, padTop: 0.042, padBottom: 0.042 },
	'villager_IDLE': { path: 'assets/sprites/villagers/villager_idle_01.png', h: 50, padTop: 0.031, padBottom: 0.031 },
	'villager_FARMER': { path: 'assets/sprites/villagers/villager_farmer_01.png', h: 50, padTop: 0.031, padBottom: 0.031 },
	'villager_SALT_WORKER': { path: 'assets/sprites/villagers/villager_salt_worker_01.png', h: 50, padTop: 0.031, padBottom: 0.031 },
	'villager_BUILDER': { path: 'assets/sprites/villagers/villager_builder_01.png', h: 50, padTop: 0.031, padBottom: 0.031 },
	'villager_MILITIA': { path: 'assets/sprites/villagers/villager_militia_01.png', h: 50, padTop: 0.031, padBottom: 0.031 },
	'villager_KUNG_FU': { path: 'assets/sprites/villagers/villager_kung_fu_01.png', h: 50, padTop: 0.318, padBottom: 0.031 },
	'villager_ARCHER': { path: 'assets/sprites/villagers/villager_archer_01.png', h: 50, padTop: 0.036, padBottom: 0.031 },
	'enemy_SCOUT': { path: 'assets/sprites/enemies/enemy_scout_01.png', h: 52, padTop: 0.156, padBottom: 0.031 },
	'enemy_SAMURAI': { path: 'assets/sprites/enemies/enemy_samurai_01.png', h: 62, padTop: 0.443, padBottom: 0.031 },
	'enemy_BOSS': { path: 'assets/sprites/enemies/enemy_boss_01.png', h: 82, padTop: 0.457, padBottom: 0.023 },

	// ---------- 投射物 / 掉落物 / 特效 ----------
	'proj_arrow': { path: 'assets/sprites/props/proj_arrow.png', h: 10, ay: 0.5 },
	'proj_cannonball': { path: 'assets/sprites/props/proj_cannonball.png', h: 14, ay: 0.5 },
	'tool_hoe': { path: 'assets/sprites/tools/tool_hoe.png', h: 26, padTop: 0.188, padBottom: 0.042 },
	'tool_shovel': { path: 'assets/sprites/tools/tool_shovel.png', h: 26, padTop: 0.083, padBottom: 0.042 },
	'tool_hammer': { path: 'assets/sprites/tools/tool_hammer.png', h: 26, padTop: 0.042, padBottom: 0.042 },
	'tool_spear': { path: 'assets/sprites/tools/tool_spear.png', h: 26, padTop: 0.042, padBottom: 0.042 },
	'tool_manual': { path: 'assets/sprites/tools/tool_manual.png', h: 26, padTop: 0.042, padBottom: 0.042 },
	'tool_bow': { path: 'assets/sprites/tools/tool_bow.png', h: 26, padTop: 0.042, padBottom: 0.042 },
	'salvage_driftwood': { path: 'assets/sprites/tools/salvage_driftwood.png', h: 24 },
	'salvage_salt_bag': { path: 'assets/sprites/tools/salvage_salt_bag.png', h: 24 },
	'fx_shockwave': { path: 'assets/sprites/props/fx_shockwave.png', w: 90, h: 18, stretch: true },
	'fx_halo_loyalty': { path: 'assets/sprites/props/fx_halo_loyalty.png', w: 120, h: 120, stretch: true },
	'fx_torch_glow': { path: 'assets/sprites/props/fx_torch_glow.png', w: 130, h: 130, stretch: true },

	// 命中 / 施法特效
	'fx_slash': { path: 'assets/sprites/props/fx_slash.png', w: 33, h: 92, stretch: true, ay: 0.5 },
	// 投银时从钱袋里浮起的一小串碎银（袋子本体 → 银花上浮 → 飘向升级点）
	'fx_silver_pouch': { path: 'assets/sprites/props/fx_silver_pouch.png', h: 30 },
	'fx_silver_rise': { path: 'assets/sprites/props/fx_silver_rise.png', w: 22, h: 30 },
	'fx_arrow_hit': { path: 'assets/sprites/props/fx_arrow_hit.png', w: 44, h: 44, stretch: true, ay: 0.5 },
	'fx_cannon_hit': { path: 'assets/sprites/props/fx_cannon_hit.png', w: 60, h: 60, stretch: true, ay: 0.5 },
	'fx_recruit': { path: 'assets/sprites/props/fx_recruit.png', h: 200 },
	'fx_levelup': { path: 'assets/sprites/props/fx_levelup.png', h: 200 },
	'fx_dust': { path: 'assets/sprites/props/fx_dust.png', w: 64, h: 64, stretch: true, ay: 0.5 },
	'fx_gun_smoke': { path: 'assets/sprites/props/fx_gun_smoke_01.png', w: 96, h: 96, stretch: true, ay: 0.5 },
	'fx_gun_smoke_02': { path: 'assets/sprites/props/fx_gun_smoke_02.png', w: 96, h: 96, stretch: true, ay: 0.5 },
	'fx_gun_smoke_03': { path: 'assets/sprites/props/fx_gun_smoke_03.png', w: 96, h: 96, stretch: true, ay: 0.5 },
	'fx_gun_smoke_04': { path: 'assets/sprites/props/fx_gun_smoke_04.png', w: 96, h: 96, stretch: true, ay: 0.5 },

	// ---------- HUD 底板 / 控件 ----------
	'ui_top_bar': { path: 'assets/ui/e01_top_bar.png', stretch: true, ax: 0, ay: 0 },
	'ui_bottom_bar': { path: 'assets/ui/e02_bottom_bar.png', stretch: true, ax: 0, ay: 0 },
	'ui_modal': { path: 'assets/ui/e03_modal_dialog.png', stretch: true },
	'ui_btn_normal': { path: 'assets/ui/e04_btn_normal.png', stretch: true },
	'ui_btn_hover': { path: 'assets/ui/e04_btn_hover.png', stretch: true },
	'ui_btn_pressed': { path: 'assets/ui/e04_btn_pressed.png', stretch: true },
	'ui_btn_disabled': { path: 'assets/ui/e04_btn_disabled.png', stretch: true },
	'ui_bar_health': { path: 'assets/ui/e07_bar_health.png', stretch: true, ax: 0, ay: 0 },
	'ui_bar_stamina': { path: 'assets/ui/e08_bar_stamina.png', stretch: true, ax: 0, ay: 0 },
	'ui_prompt_bubble': { path: 'assets/ui/e09_prompt_bubble.png', stretch: true },
	'ui_cursor': { path: 'assets/ui/e12_cursor.png', w: 24 },
	'ui_bar_empty': { path: 'assets/ui/e10_bar_empty.png', w: 64, h: 8, stretch: true },
	'ui_boss_bar': { path: 'assets/ui/e11_boss_bar.png', w: 600, h: 24, stretch: true },

	// ---------- HUD 图标 ----------
	'icon_day': { path: 'assets/ui/icons/icon_day.png', h: 22 },
	'icon_night': { path: 'assets/ui/icons/icon_night.png', h: 22 },
	'icon_silver': { path: 'assets/ui/icons/icon_silver.png', h: 20 },
	'icon_grain': { path: 'assets/ui/icons/icon_grain.png', h: 20 },
	'icon_population': { path: 'assets/ui/icons/icon_population.png', h: 20 },
	'icon_east_gate': { path: 'assets/ui/icons/icon_east_gate.png', h: 20 },
	'icon_water_gate': { path: 'assets/ui/icons/icon_water_gate.png', h: 20 },
	'icon_shrine': { path: 'assets/ui/icons/icon_shrine.png', h: 20 },
	'icon_tower': { path: 'assets/ui/icons/icon_tower.png', h: 20 },
	'icon_op_attack': { path: 'assets/ui/icons/icon_op_attack.png', h: 22 },
	'icon_op_build': { path: 'assets/ui/icons/icon_op_build.png', h: 22 },
	'icon_op_move': { path: 'assets/ui/icons/icon_op_move.png', h: 22 },
	'icon_op_rest': { path: 'assets/ui/icons/icon_op_rest.png', h: 22 },
	'icon_role_villager': { path: 'assets/ui/icons/icon_role_villager.png', h: 22 },
	'icon_role_farmer': { path: 'assets/ui/icons/icon_role_farmer.png', h: 22 },
	'icon_role_salt': { path: 'assets/ui/icons/icon_role_salt.png', h: 22 },
	'icon_role_builder': { path: 'assets/ui/icons/icon_role_builder.png', h: 22 },
	'icon_role_militia': { path: 'assets/ui/icons/icon_role_militia.png', h: 22 },
	'icon_role_kungfu': { path: 'assets/ui/icons/icon_role_kungfu.png', h: 22 },
	'icon_role_archer': { path: 'assets/ui/icons/icon_role_archer.png', h: 22 },
	// 地标可置办的工具图标（HUD 提示用）
	'icon_tool_hoe': { path: 'assets/ui/icons/icon_tool_hoe.png', h: 22 },
	'icon_tool_shovel': { path: 'assets/ui/icons/icon_tool_shovel.png', h: 22 },
	'icon_tool_hammer': { path: 'assets/ui/icons/icon_tool_hammer.png', h: 22 },
	'icon_tool_spear': { path: 'assets/ui/icons/icon_tool_spear.png', h: 22 },
	'icon_tool_manual': { path: 'assets/ui/icons/icon_tool_manual.png', h: 22 },
};

/** 已经确认不存在的路径（避免每帧重复尝试加载）。 */
const missingPaths: Record<string, boolean> = {};

/** 1x 路径 → 已确认可用的 @2x 高清路径（缓存；空串表示没有高清图）。 */
const hiPathCache: Record<string, string> = {};

/**
 * 统一清晰度：同目录下若有 `<名字>@2x.png`，一律优先用它。
 * 显示大小只由 ART 里的 w/h 决定，与贴图分辨率无关，所以换高清图不会改变画面尺寸。
 */
function hiPathOf(path: string): string | undefined {
	const cached = hiPathCache[path];
	if (cached !== undefined) return cached.length > 0 ? cached : undefined;
	const hi = path.substring(0, path.length - 4) + '@2x.png';
	// 用 Content.exist 探测而不是 Texture2D()：后者失败会在引擎日志里刷 failed to load texture
	const ok = Content.exist(hi);
	hiPathCache[path] = ok ? hi : '';
	return ok ? hi : undefined;
}

/** 取实际使用的贴图：优先 @2x 高清图，其次 1x 原图。 */
function texOf(path: string): Texture2D.Type | undefined {
	const hi = hiPathOf(path);
	if (hi !== undefined) {
		const high = Texture2D(hi);
		if (high !== undefined && high.width > 0 && high.height > 0) return high;
	}
	if (!Content.exist(path)) {
		missingPaths[path] = true;
		return undefined;
	}
	const dim = Texture2D(path);
	if (dim === undefined || dim.width <= 0 || dim.height <= 0) {
		missingPaths[path] = true;
		return undefined;
	}
	return dim;
}

function specOf(id: string): ArtSpec | undefined {
	if (!USE_ART) return undefined;
	const spec = ART[id];
	if (spec === undefined || missingPaths[spec.path] === true) return undefined;
	return spec;
}

interface Fit {
	w: number;
	h: number;
	anchorY: number;
	crop: Rect.Type | undefined;
}

function fitOf(spec: ArtSpec, texW: number, texH: number): Fit {
	const padTop = spec.padTop ?? 0;
	const padBottom = spec.padBottom ?? 0;
	const cropTop = spec.cropTop ?? 0;
	const visible = 1 - cropTop;
	let w = 0;
	let h = 0;
	if (spec.h !== undefined) {
		// 以「内容高度」为基准，推回整张画布的显示高度
		h = (spec.h / Math.max(0.05, 1 - padTop - padBottom)) * visible;
		w = h * (texW / texH);
	} else if (spec.w !== undefined) {
		w = spec.w;
		h = w * (texH / texW) * visible;
	} else {
		w = texW;
		h = texH * visible;
	}
	const denom = cropTop > 0 ? visible : 1;
	const anchorY = spec.ay !== undefined ? spec.ay : padBottom / Math.max(0.05, denom);
	const crop = cropTop > 0 ? Rect(0, texH * cropTop, texW, texH * visible) : undefined;
	return { w, h, anchorY, crop };
}

/**
 * 按 id 造一个美术精灵（每次调用都是新实例，可重复挂到不同节点）。
 * 素材不存在时返回 undefined，调用方应回退到程序化绘制。
 */
export function artSprite(id: string, applySize = true): Sprite.Type | undefined {
	const spec = specOf(id);
	if (spec === undefined) return undefined;
	return artSpriteFromPath(spec.path, spec, applySize);
}

/** 按具体路径 + 尺寸规范造精灵（动画帧复用此函数）。 */
function artSpriteFromPath(path: string, spec: ArtSpec, applySize = true): Sprite.Type | undefined {
	const dim = texOf(path);
	if (dim === undefined) return undefined;
	const sprite = Sprite(dim);
	if (sprite === undefined) {
		missingPaths[path] = true;
		return undefined;
	}
	const fit = fitOf(spec, dim.width, dim.height);
	// 逐帧显示倍率：AI 出的动作帧常常只有站姿的 6~7 成高，
	// 同一族里就会看到「攻击变小 / 走路一高一低」。按该帧内容高与
	// 人高基准的比值放大；锚点不动，所以脚底依然钉在地上。
	const frameK = frameScaleOf(path);
	if (frameK !== 1) {
		fit.w *= frameK;
		fit.h *= frameK;
	}
	if (fit.crop !== undefined) sprite.textureRect = fit.crop;
	sprite.anchor = Vec2(spec.ax !== undefined ? spec.ax : 0.5, fit.anchorY);
	if (applySize) sprite.size = Size(fit.w, fit.h);
	if (spec.flipX === true) sprite.scaleX = -1;
	return sprite;
}

/** 素材是否存在（不产生节点）。 */
export function artReady(id: string): boolean {
	const spec = specOf(id);
	return spec !== undefined && texOf(spec.path) !== undefined;
}

/** 按 id 的设计显示尺寸；素材缺失时返回 undefined。 */
export function artSize(id: string): Size.Type | undefined {
	const spec = specOf(id);
	if (spec === undefined) return undefined;
	const dim = texOf(spec.path);
	if (dim === undefined) return undefined;
	const fit = fitOf(spec, dim.width, dim.height);
	return Size(fit.w, fit.h);
}

/**
 * 刷新一个「美术挂点」节点：按 id 放入精灵（同一 id 会复用，不重复创建）。
 * @returns 精灵实例；素材缺失时返回 undefined —— 调用方应回退到程序化绘制。
 */
export function artInto(holder: Node.Type, id: string, mirror?: Node.Type): Sprite.Type | undefined {
	// 「同 id 复用」的判据必须是「art 子节点真的还在」，不能只看 tag：
	// 实测 artHide 里的 `holder.tag = ''` 并不生效（引擎把空串 tag 赋值吞了），
	// 于是 hide 之后 tag 仍留着旧 id、子节点却被 removeAllChildren 摘光了。
	// 只看 tag 会让下一次同 id 的 artInto 整段跳过创建，然后 return 一个不存在的子节点，
	// 调用方误判成「素材缺失」而退回色块 —— 门顶炮（未架↔已架）与铁闸都是这个形状。
	const existing = holder.getChildByTag('art');
	if (holder.tag !== id || existing === undefined) {
		// 只换掉贴图本体，别把挂点下其它东西（水面倒影挂点）一起清掉
		if (existing !== undefined) existing.removeFromParent();
		holder.tag = id;
		const sprite = artSprite(id);
		if (sprite === undefined) {
			holder.visible = false;
			if (mirror !== undefined) mirror.removeAllChildren();
			return undefined;
		}
		sprite.tag = 'art';
		holder.addChild(sprite);
		holder.visible = true;
		// 水面倒影：同一张图再挂一份到镜像挂点上（镜像挂点自己已上下翻转）
		if (mirror !== undefined) {
			mirror.removeAllChildren();
			const m = artSprite(id);
			if (m !== undefined) {
				m.tag = 'art';
				mirror.addChild(m);
			}
		}
	}
	return holder.getChildByTag('art') as Sprite.Type | undefined;
}

/**
 * 素材的「原生朝向」：+1 = 这张图生成出来就朝右，-1 = 朝左。
 * 规范（docs/美术素材清单与AI生成规范.md）要求角色一律朝右，但倭寇是照左画的、
 * 盐工那张也出成了朝左。把差异集中在这里，实体代码就不需要各自猜方向。
 * 如果游戏里发现某个角色走路倒着走，只改这一张表即可。
 */
export const NATIVE_FACE: Record<string, number> = {
	'villager_SALT_WORKER': -1,
	'enemy_SCOUT': -1,
	'enemy_SAMURAI': -1,
	'enemy_BOSS': -1,
};

/** 镜像基准：+1 = 素材原本朝右（facingLeft 时要翻），-1 = 原本朝左（facingLeft 时不翻）。 */
function flipBaseOf(id: string): number {
	const spec = ART[id];
	const flipped = spec !== undefined && spec.flipX === true ? -1 : 1;
	const native = NATIVE_FACE[id] !== undefined ? NATIVE_FACE[id] : 1;
	return flipped * native;
}

/** 让精灵按朝向镜像（自动遵守素材的 flipX 约定与原生朝向）。 */
export function artFace(sprite: Sprite.Type, id: string, facingLeft: boolean): void {
	const base = flipBaseOf(id);
	sprite.scaleX = facingLeft ? -base : base;
}
/** 隐藏一个美术挂点（例如特效结束）。 */
export function artHide(holder: Node.Type): void {
	if (holder.tag !== '') {
		holder.removeAllChildren();
		holder.tag = '';
	}
	holder.visible = false;
}

/** 直接往场景里摆一个美术节点；素材缺失返回 undefined。 */
export function artAt(parent: Node.Type, id: string, x: number, y: number): Sprite.Type | undefined {
	const sprite = artSprite(id);
	if (sprite === undefined) return undefined;
	sprite.x = x;
	sprite.y = y;
	parent.addChild(sprite);
	return sprite;
}

/** 需要运行时设定尺寸的图（背景 / UI 底板）。 */
export function artStretch(id: string, w: number, h: number): Sprite.Type | undefined {
	const sprite = artSprite(id, false);
	if (sprite === undefined) return undefined;
	sprite.size = Size(w, h);
	return sprite;
}

/**
 * 等比「覆盖」尺寸：按较大的缩放比铺满 w×h。
 * 窗口宽高比和素材不一致时只裁边、不拉伸 —— 用于天空这类整屏背景，
 * 镜头拉近后云山不会被压扁变形。素材缺失时按 w×h 返回。
 */
export function artCoverSize(id: string, w: number, h: number): Size.Type {
	const base = artSize(id);
	const bw = base !== undefined && base.width > 0 ? base.width : w;
	const bh = base !== undefined && base.height > 0 ? base.height : h;
	const scale = Math.max(w / bw, h / bh);
	return Size(bw * scale, bh * scale);
}

/** 造一个等比铺满 w×h 的精灵（水平居中，底部贴齐节点原点）。 */
export function artCover(id: string, w: number, h: number): Sprite.Type | undefined {
	const sprite = artSprite(id, false);
	if (sprite === undefined) return undefined;
	const size = artCoverSize(id, w, h);
	sprite.size = size;
	sprite.x = (w - size.width) / 2;
	return sprite;
}

/**
 * ============================================================
 *  逐帧动画（D 组素材）
 * ============================================================
 *
 * 帧文件命名约定：`<prefix>_01.png`、`<prefix>_02.png` …… 从 1 连续编号，
 * 与同角色的静态单帧放在同一目录。动画前缀与角色静态 id 的对应关系：
 *   - 族丁： `villager_<小写职业>`（静止）、`_walk`、`_work`、`_attack`
 *   - 倭寇： `enemy_<小写类型>`（静止）、`_walk`、`_attack`、`_fall`
 *   - 王叔杲：`player_idle`、`player_walk`、`player_attack`、`player_qilin`、`player_hurt`
 *
 * 帧图缺失时自动退化：动画前缀没图就退回该角色的静态 id，静态 id 也没图
 * 才退回程序化方块。所以美术只要按命名把帧图丢进同目录，动画立刻生效。
 */

/** 单个前缀最多探测多少帧，防止写错编号时无限探测。 */
const ANIM_MAX_FRAMES = 12;

/** 临时动画调试开关。 */
const DEBUG_ANIM = false;

/** 「样式 id + 前缀」→ 已探测到的帧路径（缓存，避免每帧扫盘）。 */
const animFrameCache: Record<string, string[]> = {};

/** 取样式 id 所在目录，用于把动画前缀拼成同目录下的帧路径。 */
function dirOfSpec(spec: ArtSpec): string {
	// 注：Dora 的 TS 运行时不支持 String.lastIndexOf，改用 indexOf 循环。
	let last = -1;
	let idx = spec.path.indexOf('/');
	while (idx >= 0) {
		last = idx;
		idx = spec.path.indexOf('/', last + 1);
	}
	return last >= 0 ? spec.path.substring(0, last + 1) : '';
}

/** 探测某动画前缀的帧序列；无可用帧时返回空数组。 */
export function artAnimFrames(styleId: string, prefix: string): string[] {
	const key = `${styleId}|${prefix}`;
	const hit = animFrameCache[key];
	if (hit !== undefined) return hit;
	const out: string[] = [];
	const spec = specOf(styleId);
	if (spec !== undefined) {
		const dir = dirOfSpec(spec);
		for (let i = 1; i <= ANIM_MAX_FRAMES; i++) {
			const path = `${dir}${prefix}_${i < 10 ? '0' : ''}${i}.png`;
			// 先用 Content.exist 探路（不加载纹理）：否则「多探一帧」会在引擎日志里刷一堆
			// failed to load texture，既吵又白费一次磁盘/解码开销
			if (missingPaths[path] === true || !Content.exist(path)) {
				missingPaths[path] = true;
				break;
			}
			out.push(path);
		}
	}
	animFrameCache[key] = out;
	return out;
}

/** 该动画前缀有几帧（0 表示没有可用帧）。 */
export function artAnimCount(styleId: string, prefix: string): number {
	return artAnimFrames(styleId, prefix).length;
}

/**
 * 刷新一个动画挂点：把该前缀的所有帧精灵建好后只显示当前帧。
 * 同一挂点复用已建帧（不重复创建）；前缀变化时才重建。
 * @returns 当前可见的精灵；无可用帧时返回 undefined（调用方回退程序化绘制）。
 */
export function artAnimInto(
	holder: Node.Type,
	styleId: string,
	prefix: string,
	frame: number,
	mirror?: Node.Type
): Sprite.Type | undefined {
	const spec = specOf(styleId);
	const frames = spec !== undefined ? artAnimFrames(styleId, prefix) : [];
	// 倒影挂点用同一套帧：递归跑一次，镜像挂点自己负责上下翻
	if (mirror !== undefined) artAnimInto(mirror, styleId, prefix, frame);
	const n = frames.length;
	// 标签带帧数：帧序列变化（美术补图/换前缀）时自动重建
	const tag = `anim|${styleId}|${prefix}|${n}`;
	// ⚠ 判据不能只看 tag（与 artInto 的 existing 兜底同源，第七轮踩过）：
	//   artHide() 里 holder.tag = '' 在引擎**不生效**，但 removeAllChildren() 生效
	//   ⇒ 挂点已空、tag 却还留着旧值，只看 tag 会让下一次同 tag 调用整段跳过创建，
	//   逐帧 getChildByTag 全 miss ⇒ 返回 undefined、挂点 visible 仍是 artHide 设的 false
	//   ⇒ 角色默默退成程序化色块，编译与静态几何门禁**完全看不出来**。
	// 所以「有帧却查不到首帧」也必须判成脏：f1 是帧精灵的数字标签（1 起），
	// 只在 n > 0 时查它，避免无帧时每帧白跑一次 removeAllChildren。
	const stale = holder.tag !== tag || (n > 0 && holder.getChildByTag('f1') === undefined);
	if (stale) {
		holder.removeAllChildren();
		holder.tag = tag;
		if (spec === undefined || n === 0) {
			if (DEBUG_ANIM) print(`ANIMNONE ${tag}`);
			holder.visible = false;
			return undefined;
		}
		for (let i = 0; i < n; i++) {
			const sprite = artSpriteFromPath(frames[i], spec, true);
			if (sprite === undefined) {
				if (DEBUG_ANIM) print(`ANIMSKIP ${tag} i=${i} ${frames[i]}`);
				continue;
			}
			// 用数字标签（1 开始）索引帧，避免依赖运行时不支持的 node.children.length
			sprite.tag = `f${i + 1}`;
			sprite.visible = false;
			holder.addChild(sprite);
		}
		if (DEBUG_ANIM) print(`ANIMBUILD ${tag} made=${holder.getChildByTag('f1') !== undefined}`);
		holder.visible = true;
	}
	if (n === 0) return undefined;
	const idx = ((Math.floor(frame) % n) + n) % n;
	let visible: Sprite.Type | undefined = undefined;
	for (let i = 0; i < n; i++) {
		const s = holder.getChildByTag(`f${i + 1}`) as Sprite.Type | undefined;
		if (s === undefined) continue;
		s.visible = i === idx;
		if (i === idx) visible = s;
	}
	return visible;
}

/**
 * 让动画挂点整体镜像（在挂点原点＝脚底中心处翻转，不影响各帧对齐）。
 * 自动遵守素材的 flipX 约定。
 */
export function artAnimFace(holder: Node.Type, styleId: string, facingLeft: boolean): void {
	const base = flipBaseOf(styleId);
	holder.scaleX = facingLeft ? -base : base;
}

/**
 * 遍历一个美术挂点下的**全部**精灵：逐帧动画的 `f1..fN` 与静态单帧的 `art`。
 *
 * 为什么需要它：受击闪白要改的是「精灵自身的 blendFunc / color」，而
 * `Sprite.texture` 是 readonly ⇒ 没法造一张副本去同步帧，只能直接动本体；
 * 而动画每 0.08s 就换一张可见帧精灵，只动「当前那张」会把上一张永久留在叠加态。
 * 所以必须能把全部帧精灵一次性点亮／还原。帧精灵靠数字标签索引，
 * 绕开本项目运行时不支持的 `node.children.length`。
 */
export function artEachSprite(holder: Node.Type, visit: (sprite: Sprite.Type) => void): void {
	for (let i = 0; i < ANIM_MAX_FRAMES; i++) {
		const s = holder.getChildByTag(`f${i + 1}`) as Sprite.Type | undefined;
		if (s !== undefined) visit(s);
	}
	const single = holder.getChildByTag('art') as Sprite.Type | undefined;
	if (single !== undefined) visit(single);
}

/** 动画播放速率（帧/秒），按动作区分节奏。 */
/**
 * 各路动画的播放帧率（帧/秒）。
 * 行走帧率要和移动速度对得上：6 帧一个循环，若帧率太低，
 * 单位走的距离会比腿摆多好几倍，看上去「滑步」。
 * 族丁移速 130~185 设计单位/秒，13fps 时一个循环约 70 单位 ≈ 1.4 个身高，接近真实步幅。
 */
export const ANIM_FPS: Record<string, number> = {
	idle: 2,
	walk: 13,
	work: 6,
	attack: 13,
	fall: 8,
	qilin: 10,
	hurt: 4,
};

/**
 * 一次动作「整轮」的时长（秒）—— **和帧数无关**。
 * 按帧率播动画时，4 帧的倭寇和 6 帧的村民节奏会不一样（快的太快、慢的太慢）；
 * 改成按整轮时长算帧号，各族节奏就一致了。
 */
export const ANIM_CYCLE: Record<string, number> = {
	idle: 2.6,
	work: 1.2,
	walk: 0.62,
	// 0.22 = 主角出手窗口（slashFxTimer）的长度：改这个数要同时看玩家出手时长，
	// 否则 3 帧的出拳会播不完，看不到最后那下伸拳。
	attack: 0.22,
	qilin: 0.5,
	fall: 0.5,
	hurt: 0.3,
};

/** 走路一整轮循环对应的地面距离（设计像素）：脚步按位移推进，所以不会滑步。 */
export const WALK_STRIDE = 76;

/** 一次性动作：播完就停住（倒地、受伤），不要绕着圈。 */
function isOnceAnim(name: string): boolean {
	return name === 'fall' || name === 'hurt';
}

/**
 * 按「时间」推进动画，返回新的推进量（单位是帧）。
 * dt 请传**已经乘过 ANIM_TIME_SCALE** 的值。
 */
export function animAccByTime(name: string, acc: number, n: number, dt: number): number {
	if (n <= 0) return acc;
	const cycle = ANIM_CYCLE[name] !== undefined ? ANIM_CYCLE[name] : 0.6;
	return acc + (n * dt) / cycle;
}

/** 按「走过的距离」推进走路动画，返回新的推进量（单位是帧）。 */
export function animAccByMove(acc: number, n: number, movedPx: number): number {
	if (n <= 0) return acc;
	return acc + (n * movedPx) / WALK_STRIDE;
}

/**
 * 当前该显示第几帧（0 基）。
 * 换动作时要把推进量归零，出拳才会从第 1 帧起，而不是从半截开始。
 */
export function animFrameOf(name: string, acc: number, n: number): number {
	if (n <= 0) return 0;
	if (isOnceAnim(name) && acc >= n) return n - 1;
	const i = Math.floor(acc) % n;
	return i < 0 ? i + n : i;
}
