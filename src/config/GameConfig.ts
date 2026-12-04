/**
 * 《永昌堡：铁血筑城》全局配置
 * 包含地图坐标、地标定义、职业属性、敌人属性、8夜波次表与历史文案
 */

export type VillagerRole =
	| 'IDLE'
	| 'FARMER'
	| 'SALT_WORKER'
	| 'BUILDER'
	| 'MILITIA'
	| 'ARCHER'
	| 'KUNG_FU';

export type EnemyType = 'SCOUT' | 'SAMURAI' | 'BOSS';

/**
 * 难度档位。HARD 就是本作**现行口径**（一直玩的那套数值），NORMAL 只放宽两根旋钮：
 * 开局启动银、白昼秒数。
 * ⚠ 波次表、敌型血量/攻击、建筑耐久、造价两档**共用**，一律不缩放 ——
 *   「普通档软化敌军」是另一件事，未经拍板不准顺手乘个 0.8 进去。
 */
export type DifficultyId = 'NORMAL' | 'HARD';

export interface DifficultyProfile {
	id: DifficultyId;
	/** 档位标题（选择面上那颗按钮/卡片的名字） */
	name: string;
	/** 一句话定位 */
	subtitle: string;
	/** 详情文案：说清这两档到底差在哪两根旋钮上 */
	description: string;
	/** 开局白银 */
	initialSilver: number;
	/** 白昼秒数 */
	dayDuration: number;
}

/**
 * 肉鸽强化作用的旋钮。每一项都对应 GameConfig.PLAYER 里一个**真实存在**的字段，
 * 不发明 Player 没有的维度（那样会要求手部锚点一类的新机制）。
 */
export type RogueStatKey =
	| 'fistDamage'
	| 'lightDamage'
	| 'attackRange'
	| 'moveSpeed'
	| 'maxHp'
	| 'cooldown'
	| 'knockback'
	| 'auraRadius'
	| 'healOnKill'
	| 'silverOnKill';

export interface RogueCard {
	id: string;
	name: string;
	/** 卡面文案：写**一层**的效应；多层由显示端按 stacks 换算，不在文案里写死总账 */
	desc: string;
	stat: RogueStatKey;
	/** 每层的乘数（<1 = 更快/更省）或加值（绝对单位），语义由 stat 决定 */
	value: number;
	/** 最多叠几层（抽卡时会剔除已叠满的） */
	maxStacks: number;
	/** 抽候选时的相对权重（不必归一化） */
	weight: number;
}

/**
 * 敌台分型：第十二轮用户令「箭塔都删了」，三座开局白送的 ARROW 敌台已从
 * TOWER_SLOTS 撤掉、TOWER_STATS.ARROW 一并删除，射箭职能整体搬到城墙栈道的垛口
 * （见 WALL_WALK）。只剩这一型，但联合类型的写法保留：TOWER_STATS 仍按分型索引，
 * 将来要加回第二种塔不必改所有取值点。
 */
export type TowerType = 'CANNON';

/** 能架门顶炮的门：瓮城两道门，外门先挨打，内门是第二道 */
export type GateMountId = 'EAST_GATE' | 'EAST_OUTER_GATE';

/**
 * 站在敌台旁边时交给 HUD 的焦点描述。
 * 塔不在 MAP_LANDMARKS 里，Player.findNearestLandmark() 永远量不到它，
 * 所以敌台的按钮面板与 [E] 分流都吃这一份纯数据（HUD 不反向依赖实体类）。
 */
export interface TowerFocus {
	id: string;
	name: string;
	unlocked: boolean;
	level: number;
	maxLevel: number;
	/** 塔上现有驻兵 / 驻兵名额（TOWER_STATS[type].garrisonSlots） */
	garrison: number;
	capacity: number;
	hp: number;
	maxHp: number;
	unlockCost: number;
	upgradeCost: number;
	/** 塔种：ARROW = 单体快射，CANNON = 范围溅射 */
	type: TowerType;
	/** 单发伤害（CANNON 的这一发会同时落在溅射半径内的每一个敌人身上） */
	damage: number;
	range: number;
	/** > 0 就是范围武器；ARROW 为 0 */
	splash: number;
}

/**
 * 门顶炮挂点。x 不在这里写死，由所在门的地标中心推导：
 * 改地标 x 时挂点自动跟上，不会出现「炮留在原地、门搬走了」。
 */
export interface GateCannonSlotConfig {
	id: string;
	gate: GateMountId;
	type: TowerType;
	/** 炮架底离地平线的世界单位（口径见 GameConfig.GATE_CANNON 的推导注释） */
	mountGround: number;
}

/** 营建/升级工程类型（读秒施工，见 CONSTRUCTION_SECONDS） */
export type ProjectKind =
	| 'HALL_UPGRADE'
	| 'EAST_GATE_UPGRADE'
	| 'INNER_GATE_UPGRADE'
	| 'TOWER_UNLOCK'
	| 'TOWER_UPGRADE'
	| 'HOUSE_UPGRADE'
	| 'LAND_RECLAIM'
	// 门顶炮：在瓮城的门楼上架一门佛郎机炮（兵器，仍要炮手爬上去才开火）
	| 'GATE_CANNON'
	// 外门加固：以前只有内门能加固，outerGateLevel 恒为 1、外门永远只有基础耐久
	| 'OUTER_GATE_UPGRADE';

export type LandmarkId =
	| 'WEST_COAST'
	| 'WEST_SALT_FLAT'
	| 'WEST_PADDY'
	| 'INNER_GATE'
	| 'ANCESTRAL_HALL'
	| 'SALT_OFFICE'
	| 'MAIN_WALL'
	// 东向瓮城两道门：外门（大门，迎敌面）先挨打，内门是第二道
	| 'EAST_OUTER_GATE'
	| 'EAST_GATE'
	| 'EAST_PADDY'
	| 'EAST_SALT_FLAT'
	| 'EAST_COAST'
	// 两头的倭寇码头：建起来才有鬼子上岸，被拆了就只来散兵
	| 'WEST_PIER'
	| 'EAST_PIER';

export interface LandmarkConfig {
	id: LandmarkId;
	name: string;
	subtitle: string;
	x: number;
	width: number;
	height: number;
	color: number; // ARGB 0xAARRGGBB
	description: string;
	interactHint: string;
	/** 可开垦地块：水田（产粮）或盐田（产银）；不填即为普通建筑地标 */
	reclaimable?: 'PADDY' | 'SALT';
}

export interface FogZoneConfig {
	id: string;
	name: string;
	/** 迷雾区中心世界坐标 */
	x: number;	/** 迷雾区宽度 */
	width: number;
	/** 开局是否已亮（城堡核心区是亮的） */
	startRevealed?: boolean;
}

/** 两头倭寇码头（被打塔 → 那一侧只剩散兵） */
export interface PierConfig {
	MAX_HP: number;
	OFFSET_WEST: number;
	OFFSET_EAST: number;
	SABOTAGE_DAMAGE: number;
	REPAIR_AMOUNT: number;
	LANDING_BONUS_COUNT: number;
	BROKEN_SIDE_RATIO: number;
	REVENGE_DELAY_SECONDS: number;
	REVENGE_COUNT: number;
	/** 对码头出拳/麒麟步的伤害与判定范围 */
	HIT_DAMAGE: number;
	HIT_BOX_HALF: number;
	HIT_REACH: number;
	/** 砸码头当场招来的抢滩小队（不等到夜里） */
	HITS_PER_GUARD: number;
	GUARD_PER_HIT: number;
	GUARD_ALIVE_CAP: number;
	GUARD_WAVE_MAX: number;
	BREAK_GUARD_COUNT: number;
	GUARD_SPAWN_OFFSET: number;
	// 旧字段（保留兼容）：语义同 SABOTAGE_DAMAGE / REPAIR_AMOUNT，
	// REPAIR_SILVER 是主角修栈桥一次要花的银两。
	HIT_HP: number;
	REPAIR_HP: number;
	REPAIR_SILVER: number;
	SQUAD_PER_FULL_PIER: number;
}

export interface RoleConfig {
	role: VillagerRole;
	name: string;
	toolName: string;
	toolCost: number;
	color: number;
	maxHp: number;
	moveSpeed: number;
	attackDamage: number;
	attackRange: number;
	attackInterval: number;
	produceInterval: number;
	produceAmount: number;
	repairPerSec: number;
	description: string;
}

export interface EnemyConfig {
	type: EnemyType;
	name: string;
	maxHp: number;
	/** 精锐技能（仅 SAMURAI/BOSS 用）：居合蓄力秒数，0 = 无此技能 */
	chargeSeconds?: number;
	/** 蓄力完成后那一刀的伤害倍数 */
	chargeDamageScale?: number;
	/** 怒吼纠集半径（周围同侧贼兵短暂提速），0 = 无此技能 */
	warCryRadius?: number;
	/** 怒吼给同伴的提速倍数 */
	warCrySpeedScale?: number;
	/** 怒吼冷却秒数 */
	warCryCooldown?: number;
	/** 格挡减伤比例（0~1），0 = 不会格挡 */
	parryRatio?: number;
	moveSpeed: number;
	attackDamage: number;
	attackRange: number;
	attackInterval: number;
	rewardSilver: number;
	width: number;
	height: number;
	color: number;
}

export interface WaveSpawnGroup {
	enemyType: EnemyType;
	count: number;
	interval: number;
	delay: number;
	/** 登岸面：W 从西湾上岸（向右推进），E 从东海上岸（向左推进）；缺省按组序自动东西交替 */
	side?: 'W' | 'E';
}

export interface NightWaveConfig {
	night: number;
	title: string;
	historicalNote: string;
	victorySpeech: string;
	rewardSilver: number;
	groups: WaveSpawnGroup[];
}

export interface HistoryCodexEntry {
	title: string;
	period: string;
	content: string;
}

export const GameConfig = {
	/**
	 * 启动时把窗口设成这个像素尺寸（窗口化，1920x1080 = 标准 16:9 全高清）。
	 * 设成 0 就不动窗口尺寸，由玩家自己拉。
	 * 为什么写死：窗口如果不符 16:9，UI 空间会被撑成比设计框更宽/更高的一块，
	 * 四角 UI 就会看上去偏移。1920x1080 下 UI 空间正好 = 设计框 1280x720（零留白）。
	 */
	WINDOW_WIDTH: 1920,
	WINDOW_HEIGHT: 1080,
	/** 启动时是否全屏；窗口化用 false */
	WINDOW_FULLSCREEN: false,

	// 视图与地图空间常量 (1D 逻辑，2D 卷轴)
	SCREEN_WIDTH: 1280,
	SCREEN_HEIGHT: 720,
	// 大地图：西海 — 西滩（盐田）— 城堡（内城水门 / 盐课司 / 水田 / 宗祠 / 民居 / 主墙 / 东门）— 东滩（盐田）— 东海
	// 左右两头都是倭寇上岸点，永昌堡夹在中间，两面受敌（参考《王国：新大陆》）。
	// 分工规矩：【城墙里只有农田（水田），城墙外才有盐田】——水田要人护着才敢种，
	// 盐田必须在滩涂上（靠海水晒盐），两者不能混放。改坐标前先查这条。
	MAP_WIDTH: 8000,
	// 地平线（人物落脚线）。可视世界高度 = CAMERA_VIEW_HEIGHT / WORLD_ZOOM ≈ 416 单位，
	// 而这个值就是「地平线离屏幕底边的高度」：
	//   GROUND_Y / 416 = 地面（岸 + 城前水面）占屏比
	// 现在 104/416 ≈ 25%：岸 6% + 水 19%，上面 75% 全留给天和城。
	// 想再压地面就继续调小；地面要厚一点就调大（别超过 200，否则人会被挤到画面中间）。
	GROUND_Y: 104,
	// 地平线以下这一条不再是滩涂土块，而是城前的水面：
	// 上面的门楼、宗祠、民居会在水里留一道倒影。
	WATER: {
		// 岸带高度：地平线往下这一小条才是看得见的实地，再往下都被水面盖住。
		// 26 ≈ 屏幕高度的 6%（原来是 60/30，地上一直显得太厚）。
		SHORE_BAND: 26,
		// 倒影纵向压缩（真实水面倒影总被压扁）与透明度
		REFLECT_SQUASH: 0.72,
		REFLECT_OPACITY: 0.42,
		// 水色：贴地平线处亮、越靠画面底部越深
		COLOR_TOP: 0xff3c6f9c,
		COLOR_DEEP: 0xff0b1a2b,
		// 水面波纹条数（横贯可视区域，缓慢漂移）
		RIPPLE_COUNT: 11,
		// 水面碎光（一闪一闪的反光点）个数
		GLINT_COUNT: 34,
		// 整片水色的「呼吸」幅度：0.13 = 明暗±13%，抢眼但不把倒影洗掉
		SWELL: 0.13,
	},
	// ------- 镜头构图基准（设计单位）-------
	// 分辨率变化时锁死这两个数：超宽屏只会多看到两边，不会把画面挤成中间一条窄带。
	// 屏幕竖着看：地平线在 GROUND_Y（底往上 128），下面是水面（宽 31%），上面是城与天。
	CAMERA_VIEW_WIDTH: 960,
	CAMERA_VIEW_HEIGHT: 520,
	CAMERA_MIN_X: 480,
	// 东向扩 400 单位给瓮城腾地方（外门 5320 + 围合口袋），跟着海岸线一起东推
	CAMERA_MAX_X: 7520,
	SAFE_LINE_X: 2350,
	SPAWN_EAST_X: 7820,
	SPAWN_WEST_X: 260,
	/** 东岸到宗祠的路比西岸长；西岸贼兵按这个比例延后登岸（1 = 完全抵平路程差） */
	WEST_LANDING_DELAY_RATIO: 0.6,
	OUTER_ZONE_MIN_X: 600,
	OUTER_ZONE_MAX_X: 7500,

	// 初始资源与建筑参数
	INITIAL_SILVER: 8,
	INITIAL_FOOD: 120,
	INITIAL_MAX_POPULATION: 8,
	POPULATION_PER_HALL_LEVEL: 4,
	// 招人降到 1 两：自然添丁必须同步放缓（22 → 45 秒），否则民居白送的人
	// 比花钱招的还快，人口上限（min(住房, 口粮)）会瞬间被堆爆、粮草先崩。
	RECRUIT_VILLAGER_COST: 1,

	// ---- 民居（人口之源）----
	// 人口上限 = min(住房容量, 粮食能养活的人数)；人慢慢从民居自然添丁，或花银子招募
	// ---- 民居阶梯（第二十轮：开局只有一间，另三处是待投银起造的空地）----
	// 用户令「先是一个房子，然后能造三个房子」+「房子还能升二级」。
	// 间距实测 170 单位（3480/3650/3820/3990，不是旧注释写的 ~31）：而 PLAYER.interactRange 95
	// ⇒ 170 < 95×2，所以两间交界那一小段两边都够得到，但 houseInRange 取最近者 ⇒ 面板只会
	// 出一颗按钮，不会打架。一间都不能拆：住房容量就是人口上限本身。
	// ⚠ 旧版四间全 level 1 ⇒ 下面这五处代码全是**死代码**（磁盘上没一块空地）：
	//   houseUpgradeCost(level<=0) 的起造价、refreshHouses 的 lm_house_plot 空地基建画法、
	//   挂牌「民居遗址(投银起造)」、hud.update 的 emptyLots 统计、buildHouseButtons 的
	//   「投银起造民居」分支。⇒ 玩家一间新的都造不出来，容量被冻在 4×2=8，这就是「卡人口」。
	// 人口账（maxPopulation = min(housingCapacity, foodCapacity)，见 GameState:478）：
	//   住房侧：1 间 lv1 = 2 人 → 四间全 lv1 = 8 人 → 四间全 lv3 = **24 人**（旧版冻在 8）。
	//   粮食侧：INITIAL_FOOD 120 / FOOD_PER_PERSON 25 = 4 人，而水田开局荒地 ⇒ 农夫零产粮、
	//     consumeFood 每战斗单位还扣粮 ⇒ 上限会从 4 往下塔。所以**开局真正的瓶颈是粮食**：
	//     一间房（2 人）会让住房侧先卡住，投 6 两起造第二间即回到 4 人与粮食持平。
	//   ⚠ INITIAL_MAX_POPULATION(8) 与 POPULATION_PER_HALL_LEVEL(4) 全项目零引用，是死配置
	//     （宗祠升级只管士气、早就不管人口了）—— 留着只会被误当成人头上限读。
	HOUSE_SLOTS: [
		{ x: 3480, level: 1 },
		{ x: 3650, level: 0 },
		{ x: 3820, level: 0 },
		{ x: 3990, level: 0 },
	],
	HOUSE_MAX_LEVEL: 3,
	// 每级民居可住的族丁数（lv1=2, lv2=4, lv3=6）
	HOUSE_CAPACITY_PER_LEVEL: 2,
	HOUSE_BASE_HP: 400,
	// 民居升级：直接投银（一袋 2 两，可连投）
	HOUSE_BUILD_COST: 6,
	HOUSE_UPGRADE_COST_LV2: 8,
	HOUSE_UPGRADE_COST_LV3: 18,
	// 民居自然添丁：每间民居每过这么多秒添一名族丁（有空位且粮食够时）
	// 招人已经降到 1 两，所以「白送」的添丁必须慢于「花钱」的招募，
	// 否则玩家会完全不碰经济：靠等就有兵。
	HOUSE_SPAWN_SECONDS: 45,
	// 每个族丁要占的口粮：粮食决定人口上限
	FOOD_PER_PERSON: 25,

	// ---- 投银（银两升级都要人跑过去扔到升级点）----
	// 银两的单位就是「两」，最低面额 1 两：投银时按还差多少截断，
	// 最后一袋可能只投 1 两；所有花费/收益都写成整两，不再有「一袋＝四十两」的大面额。
	SILVER_NAME: '两',
	// 一次投银的默认袋重（不够时按差值截断，最少 1 两）
	SILVER_BAG: 2,
	// 掷出银袋的抛物线飞行时间
	THROW_SECONDS: 0.45,
	THROW_RANGE: 150,

	// ---- 撒银退敌：给倭寇钱，让他们放弃追击 ----
	BRIBE_RANGE: 300,
	BRIBE_COST: { SCOUT: 2, SAMURAI: 4, BOSS: 12 } as Record<string, number>,
	// 收钱后退回海边的秒数（BOSS 只买“愕一下”的喘息时间）
	BRIBE_RETREAT_SECONDS: 8,
	BRIBE_BOSS_STUN_SECONDS: 3.5,

	ANCESTRAL_HALL_BASE_HP: 1000,
	ANCESTRAL_HALL_UPGRADE_BASE_COST: 9,
	ANCESTRAL_HALL_MAX_LEVEL: 5,
	ANCESTRAL_HALL_HP_PER_LEVEL: 300,
	SPRING_BLESSING_HEAL_RATIO: 0.2,
	// 宗祠升级不再加人口，而是提士气：每级 +12% 攻击、+8% 气血上限
	MORALE_ATTACK_PER_LEVEL: 0.12,
	MORALE_HP_PER_LEVEL: 0.08,

	// 夜袭猎杀：天黑后倭寇会主动追杀滞留在城外的族丁（此距离内）
	// 范围要给得大：倭寇从海岸登岸，晚归的人正好在他们前方，能真被咬上
	ENEMY_HUNT_RANGE: 900,
	// 追杀时的血狂加速（否则肯定追不上负盐的灶户，威慎无从谈起）
	ENEMY_HUNT_SPEED_SCALE: 1.9,

	// 营建读秒：升级 / 建造不再瞬间完成，须等工期走完（有工匠在场会快很多）
	CONSTRUCTION_SECONDS: {
		HALL_UPGRADE: 16,
		EAST_GATE_UPGRADE: 14,
		INNER_GATE_UPGRADE: 14,
		INNER_GATE_REPAIR: 0,
		TOWER_UNLOCK: 12,
		TOWER_UPGRADE: 10,
		HOUSE_UPGRADE: 12,
		LAND_RECLAIM: 12,
		GATE_CANNON: 10,
		OUTER_GATE_UPGRADE: 15,
	} as Record<ProjectKind, number>,
	// 工期推进速率：基础自动推进 + 每名在场工匠加成，上限
	BUILD_RATE_IDLE: 0.3,
	BUILD_RATE_PER_BUILDER: 0.7,
	BUILD_RATE_MAX: 2.5,
	BUILD_SITE_RADIUS: 70,
	// 工匠门槛：场上没有活着的筑城工匠，就不许开工（投银也被拦住，一袋都不扣）。
	// 没工匠的工地不是「慢慢自己长出来」，而是彻底停摆 —— 工期一秒不走。
	BUILD_REQUIRES_BUILDER: true,
	BUILD_STALL_WITHOUT_BUILDER: true,
	/**
	 * 豁免「场上必须有活着的筑城工匠才开工」这道闸的工程类型（第十九轮加）。
	 * 民居扩建是自家木瓦的小事，不该和筑城大工程共用同一道闸：否则开局没工匠时
	 * 玩家连一间房都扩不了，人口卡死、经济连锁停摆（用户报「房子不能升级」的根因）。
	 * ⚠ **只豁免工匠闸**：投银、捐银池、工期、超宽屏落位一律照旧，不因此白送任何东西。
	 * 取值方式：`GameConfig.BUILD_BUILDER_EXEMPT.indexOf(kind) >= 0`（Dora 的 Lua 后端
	 * 不支持对 record 做 pairs 迭代，所以存成数组而不是集合）。
	 */
	BUILD_BUILDER_EXEMPT: ['HOUSE_UPGRADE'] as ProjectKind[],

	// ---- 工地脚手架：工期走到哪，架子搭到哪；竣工从上往下逐层拆掉 ----
	SCAFFOLD: {
		// 各类工程的落架高度（世界单位）：脚手架最高就搭到这么高，随工期百分比一节节长
		maxHeight: {
			HALL_UPGRADE: 150,
			EAST_GATE_UPGRADE: 200,
			INNER_GATE_UPGRADE: 190,
			TOWER_UNLOCK: 132,
			TOWER_UPGRADE: 132,
			HOUSE_UPGRADE: 92,
			LAND_RECLAIM: 40,
			// 门顶炮的架子正好搭到炮身顶（mount 200 + topLocal 74.5），
			// 工人顺着架子把炮抬上门楼，竣工拆架后露出的就是架好的炮
			GATE_CANNON: 274,
			// 外门与内门同高（门楼顶沿实测同为 404.6），架子照抄内门的 200
			OUTER_GATE_UPGRADE: 200,
		} as Record<ProjectKind, number>,
		// 架体半宽 / 立杆粗 / 每层横担间距（搭到第几层就是第几层）
		halfWidth: 32,
		poleWidth: 4,
		liftHeight: 20,
		// 竣工拆架的秒数：架子从顶退到底，退干净才把工地节点摘掉。
		// 这是「游戏秒」：主循环的 dt 先乘过 GAME_SPEED（0.6），所以实墙时间 =
		// teardownSeconds / GAME_SPEED ≈ 1.83 秒（探针就是按这个数卡的等待窗口）。
		teardownSeconds: 1.1,
		woodColor: 0xffb08b5a,
		braceColor: 0xff8b6f47,
		edgeColor: 0xff5a3d22,
		deckColor: 0xffc9a06a,
	},

	// 招募读秒：付款后过几秒族丁才到宗祠报到
	RECRUIT_SECONDS: 3.0,
	RECRUIT_MAX_PENDING: 3,

	// ---- 灶户取盐：出城到盐田装盐，再背回盐课司入库（来回一趟约 30 余秒，黄昏前须赶回） ----
	SALT_FETCH: {
		gatherSeconds: 3.0,
		// 负盐跑得慢（也很容易被倭寇追上），天黑狂奔时仍背负着担子
		carrySpeedScale: 0.62,
		panicSpeedScale: 1.35,
		// 夜里近处出现倭寇（比这还近）时，灶户会弃担逃命（盐担失落城外，可捡回）
		dropSaltThreatRange: 520,
		yardOffsetMin: -260,
		yardOffsetMax: 260,
		tripSilver: 6,
		dropSilverIfCaught: 3,
	},
	// 黄昏回城：白天剩余时间少于这个秒数时，城外族丁开始往城里跑
	DUSK_RETURN_SECONDS: 12,
	CURFEW_ALERT_SECONDS: 10,

	INNER_GATE_BASE_HP: 600,
	INNER_GATE_UPGRADE_COST: 7,
	INNER_GATE_MAX_LEVEL: 3,
	// 西面贼兵从 -x 上岸、往 +x 推，所以水门「城里的一侧」在 +x：这道界是门中点 2350
	// 往城里让 70 = 2420，与东面 EAST_GATE_DEFENSE_X（4980 - 70 = 4910）同一套规矩、
	// 方向相反。以前这里照抄东面的减号写成 2280，落在门外侧（贼兵站着的那一侧），
	// GameState.getWestDefenseX 一旦用它就会把守军推到墙外去。
	INNER_GATE_DEFENSE_X: 2420,

	// 东向瓮城：外门（大门）先挨打，内门是第二道。两道门都有独立耐久，
	// 外门被打穿后贼兵还要再凿一次内门，这段口袋就是弓手与门顶炮台的射杀区。
	EAST_OUTER_GATE_BASE_HP: 900,
	EAST_OUTER_GATE_UPGRADE_BASE_COST: 9,
	EAST_OUTER_GATE_MAX_LEVEL: 3,
	// 外门中点 5320 往西 70：贼兵叩门站位
	EAST_OUTER_GATE_DEFENSE_X: 5250,
	EAST_GATE_BASE_HP: 800,
	// ---- 两头的倭寇码头 ----
	// 倭船就泊在这里。码头被打塌（HP=0）：那一侧只剩散兵零星摸上来；
	// 只要码头还在，夜暂时那一侧的人就是成建制上岸。
	PIER: {
		// 栈桥是实木桥体，砍起来得费点功夫：520 血 / 一刀 45 ≈ 12 刀才断
		MAX_HP: 520,
		// 码头美术相对交互点往海里让多少：让到「栈桥右端正好接上岸线」为止
		// （岸线 = 西 600 / 东 7450，码头贴图宽 220，所以让 70 刚好贴岸）
		OFFSET_WEST: 70,
		OFFSET_EAST: 70,
		// 主角拆码头一下多少伤害 / 修一次补多少
		SABOTAGE_DAMAGE: 45,
		REPAIR_AMOUNT: 60,
		// 码头完好时，从这一侧上岸的额外兵力（相当于「码头运兵」）
		LANDING_BONUS_COUNT: 2,
		// 码头没了以后，这一侧只留多少比例的原波次（剩下的是散兵）
		BROKEN_SIDE_RATIO: 0.35,
		// 码头被拆后，多久（秒）对方会补一次拆后报复的散兵
		REVENGE_DELAY_SECONDS: 25,
		// 每砸一锤欠下的血债（人）；拆断那一刻再额外记 REVENGE_COUNT 人
		REVENGE_COUNT: 3,
		// 对码头出拳/麒麟步一下多少伤害（和拆桥同一档）
		HIT_DAMAGE: 45,
		// 码头受击判定半宽（世界单位）：原地站着打也要够得着
		HIT_BOX_HALF: 96,
		// 攻击伸出码头的额外距离（出拳的刀刃/冲刺的余势）
		HIT_REACH: 46,
		// 每砸中一锤，岸边贼船立刻放人抢滩（不等到夜里）
		HITS_PER_GUARD: 1,
		// 每锤当场上滩的人数（众目睽睽：砸一下就一船人扑上来）
		GUARD_PER_HIT: 3,
		// 同时存活的抢滩兵上限（多了会卡，也给玩家翻盘余地）
		GUARD_ALIVE_CAP: 18,
		// 抢滩小队开局人数上限（拆断前的零碎回击）
		GUARD_WAVE_MAX: 6,
		// 拆断那一刻的报复人数（当场就冲上来）
		BREAK_GUARD_COUNT: 6,
		// 抢滩小队的出生点相对码头再往岸上让多少（免得生在栈桥里）
		GUARD_SPAWN_OFFSET: 90,
		// 旧字段保留（有老代码引用），语义同 SABOTAGE_DAMAGE / REPAIR_AMOUNT
		HIT_HP: 45,
		REPAIR_HP: 60,
		REPAIR_SILVER: 2,
		SQUAD_PER_FULL_PIER: 3,
	} as PierConfig,
	EAST_GATE_UPGRADE_BASE_COST: 8,
	EAST_GATE_MAX_LEVEL: 3,
	// 外门加固的两个键在 423~424 行（EAST_OUTER_GATE_BASE_HP 旁边）已经备好，
	// 这里不要再写一遗：同名重复键在对象字面量里是 TS1117，整个中枢一坏就会下游连片误报。
	// 瓮城内门中点 4980 往西 70：与 EAST_GATE.x 同步改，否则族丁会停在门外
	EAST_GATE_DEFENSE_X: 4910,

	// 敌台防御塔配置（**只剩内城炮台一座**，要投银 + 工期才立得起来）
	// 第十二轮用户令「箭塔都删了吧，把射箭的都放到城墙上面那个栈道上」：原先开局白送的
	// 三座 ARROW 敌台（WEST_TOWER 2150 / WALL_TOWER 4400 / EAST_TOWER 5530）已经整条撤掉，
	// 射箭的职能搬到城墙栈道的 8 个垛口位（见 WALL_WALK）。
	// 第十九轮用户令「外边的炮台改成陷阱」：两座**盐田炮台**（WEST_SALT_TOWER 1620 /
	// EAST_SALT_TOWER 6550）也已整条撤掉，换成滩头鹿砦（见 TRAP）。两条理由：
	//   1) 它们立在盐田东头 185~220 单位处，而 [E] 的裁决顺序是「民居 → 敌台 → 地标」，
	//      站到滩头上按 E 出的是炮台面板（用户原话：「外边盐场的交互实际上是给炮台了」）；
	//   2) 炮台要吃一名炮手常年驻守（garrisonSlots: 1），摆在城墙外的滩头本就是送死位。
	// ⚠ 陷阱**不进 towerFocusAt**（它不是塔）⇒ 盐田面板自动归还，焦点割裂一并消失。
	// 塔一律不压建筑中心：以前两座盐田塔正好坐在盐田中心、INNER_TOWER 坐在民居上。
	// 炮台只吃一名炮手 —— 齐射发数 = 驻兵数，给两名等于双倍炮弹，那不叫「贵一点」叫破坏。
	TOWER_SLOTS: [
		{ id: 'INNER_TOWER', x: 2770, defaultType: 'CANNON' as TowerType, unlocked: false, unlockCost: 12 },
	],
	// 只剩佛郎机炮台一型（箭楼那档随箭塔一起删了）。
	// splashRadius 这个字段必须留着且 > 0：towerFocusAt 不分型地读它交给 HUD 判范围武器。
	TOWER_STATS: {
		CANNON: {
			name: '佛郎机炮台',
			// 范围武器：一发 78 伤落在 ±130 的带子里，一船人挤着上岸时这才是清场兵器。
			// 代价是贵（12~15 两）与慢（2.8 秒一炮）：单体 DPS 78/2.8 ≈ 28，约等于不到
			// 三名弓手（弓手 14/1.4 = 10），但它一发覆盖 260 单位宽的带子，且不必有人
			// 常年守在台上（一名炮手即可），弓手那 10 DPS 是「人站着射」换来的。
			baseHp: 560,
			range: 560,
			damage: 78,
			splashRadius: 130,
			cooldown: 2.8,
			upgradeCost: 14,
			color: 0xff4a5568,
			// 一门炮只吃一名炮手：DefenseTower 的齐射发数 = 驻兵数，给两名等于双倍炮弹
			garrisonSlots: 1,
		},
	},
	// 敌台等级上限：美术只有两级（lv1 台基 / lv2 加高敌楼，见 DefenseTower 的
	// level >= 2 ? '_lv2' : base），再升就没有图了，所以封顶 2；
	// 要开第三级必须先补 tower_cannon_lv3 素材（箭楼那三张图已随箭塔退役，
	// 登记还在 Assets.ts 上，账落在 tools/_probe_assetcov.lua 的 DEAD 名单里）。
	TOWER_MAX_LEVEL: 2,
	// 塔身几何（世界单位，全部相对塔自身的局部原点）。以前这些数写死在 DefenseTower
	// 顶部，地面塔与门顶炮共用同一套常量却无处对账 —— 挪到这里，实体里只留引用。
	TOWER_GEOMETRY: {
		/** 台基顶面 = 驻兵落脚高度 */
		bodyTop: 105,
		/** 弩口 / 炮口的局部高度 */
		mouthY: 116,
		/** 塔顶驻兵的横向间距：一个族丁身位（躯干宽 22），两名并排不叠 */
		garrisonSpacing: 22,
		/** 塔号标签高度：有人驻守时抬一档，别让塔顶的兵挡住字 */
		labelY: 150,
		labelYManned: 172,
		/** 佛郎机弹丸飞行速度（箭速与弓手共用 Villager.ARROW_FLIGHT_SPEED） */
		cannonFlightSpeed: 480,
	},
	// ---- 城墙栈道：弓手的战位（第十二轮「把射箭的都放到城墙上面那个栈道上」）----
	// 实测基准（tools/_survey_wall.lua 一次性勘察量到的绝对数字，不是静态推导）：
	//   GROUND_Y = 104；lm_wall_segment / lm_wall_end_w / lm_wall_end_e / lm_barbican_wall
	//   四张墙身图的显示高一律 250.0（宽 640 / 160 / 160 / 340，等比不拉伸），
	//   所以女墙顶沿的离地高 = 250.0、世界 y = 354.0；lm_MAIN_WALL 249.8（差 0.2，忽略）。
	//   对照：lm_INNER_GATE 270.4（顶 374.4）、tower_cannon 275.0（顶 379.0）—— 墙比门矮、
	//   比炮台矮。第二十一轮起弓手踩的是木板带顶边（离地 175），头顶离地约 225，整个人落在
	// 女墙带（离地 175~240）之内 ⇒ 读起来是「人贴在垛口内侧的栈道上」，不再浮到墙顶之上。
	// lift 的历史：第十二轮写死 236 = 女墙顶沿 250 - 14，那是「让小腿压进女墙带」的纯推导，
	// 从没量过木板带在哪 —— 用户这轮一句「走在城墙的木头板子上」正好打在这个缺口上。
	// 现在的 177 见 lift 字段自己的注释（板面顶边 175 + 脚底与挂点原点的实测差 1.661）。
	// ⚠ 墙是纯背景拼装（cityWallNode 在 worldLayer 里先于族丁 addChild），族丁永远画在墙
	// 之上，女墙不可能真遮住脚 —— 抬高只是让重叠量看着像「踩在栈道上」，观感是否自然只能玩家判。
	//
	// 平衡账（项目纪律：差异化必须把口径写进注释，不能只改数字）：
	//   墙上弓手免疫近战是实打实的增益（Enemy 的贴身搜索与夜袭猎杀都跳过 onWall 的人，
	//   贼兵全在平地），代价是三样：
	//   1) 名额有限：postCount * slotsPerPost = 8 个垛口位，第 9 名弓手只能回地面列阵；
	//   2) 走不出战位：第二十一轮起她在垛口附近来回巡逻找贼兵，但半幅只有 patrolHalfSpan 96，
	//      救急、补位、追逃兵照样轮不到她，鸣鼓 [K] 也不喊她下墙（代价从「不动」变成「走不远」）；
	//   3) 只覆盖墙外方向：8 个位均匀铺在城墙两端 2410..4920（间距 358.6），射程 180 * 1.15 = 207，
	//      巡逻把沿墙触达再推 96 = 207 + 96 = 303：最西那位够到水门（2350）、最东那位够到东门内门
	//      （4980），墙根两侧 303 之外不管。相邻两位触达 303 × 2 = 606 > 间距 358.6 ⇒ 沿墙无死角
	//      （改前站桩时是 207 × 2 = 414，本来也重叠，所以巡逻买到的是「够得着更远的贼」，不是补缝）。
	//   总火力：8 × (14 伤 / 1.4s) = 80 DPS（还没算宗祠士气与断粮的乘数）。
	//   对比被删掉的三座箭楼：3 × 2 驻兵 × (22 / 1.1) = 120 DPS，名义上少 40 DPS；
	//   但那 6 名驻兵上了箭楼就再干不了别的，而这 8 个垛口本来就是弓手自己的输出位——
	//   换战位不额外吞人力，还白送免疫近战与 1.15 倍射程。开局不花银、不排工期、不要工匠。
	WALL_WALK: {
		/**
		 * 栈道木板步道面相对地平线的抬高（契约与 boardTower 的 lift 一致 = 相对 GROUND_Y）。
		 * 第二十一轮下调，用户原话「弓箭手的位置稍微往下点，走在城墙的木头板子上」。
		 * ⚠ 板面位置的量法与它的可信度：引擎没有像素回读（Dora.d.ts 里查不到 class Image /
		 *   getData / pixelData），墙身也没有程序化绘制（GameScene 只在 cityWallNode 上 artAt
		 *   平铺四张墙图，y ≈ 330~354 区间零 drawRect），所以板面只可能烤在贴图里，只能靠
		 *   视觉模型观测 —— 这是**观测值，不是逐像素实测**，置信度中等，两次问法给出同一区间。
		 *   b05_wall_segment.png 原生 640×250、ART 规格 w:640 ⇒ 显示 1:1、显示高 250.0；
		 *   垂直分层自下而上 = 砖石墙主体（距底 0~58%）→ 棕色木板走道带（58%~70%）→ 齿状女墙
		 *   （70%~96%）；可踩的面是木带**顶边**，距图底约 70%（观测区间 68%~72%）
		 *   ⇒ 离地 250 × 0.70 = 175、世界 y = 104 + 175 = 279。b05_wall_end_w 同法观测落在同一
		 *   区间（跨段踩面齐平，平铺不会错位）。观测带换算成离地就是 170~180。
		 * lift = 177 = 板面离地 175 + 脚底与挂点原点的实测差 1.661：
		 *   人物帧精灵锚点 ay = padBottom，画布显示高 h = spec.h / (1 - padTop - padBottom)
		 *   = 50 / (1 - 0.036 - 0.031) = 53.591 ⇒ 脚底在 node.y 之下 ay × h = 0.031 × 53.591
		 *   = 1.661（改前实测对账：lift 236 ⇒ node.y 340、弓手脚底 338.339，差正好 1.661）。
		 * 取 177 而不是 176.661 是往上凑整：脚底落在板面顶边之上 0.34 单位，人是「踩在板上」，
		 * 不是陷进板里 0.66 单位。⚠ 改这个数必须重算脚底差，别拿它当观感旋钮随手拧。
		 */
		lift: 177,
		/** 垛口位数量：均匀铺满城墙跨度，首尾正好落在两端墙上的收柱 */
		postCount: 8,
		/** 每个垛口站几名弓手。1 = 一垛一人（弓手身位 22 宽，垛口间距 358，用不着并排） */
		slotsPerPost: 1,
		/** 高地射程倍数：站上 250 单位高的墙头，视野与抛射都该远过地面列阵 */
		rangeBonus: 1.15,
		/** 城墙两端内缩：与 GameScene 的 cityMinX / cityMaxX 同一套来源（门中点往城里 60） */
		cityPad: 60,
		/**
		 * 巡逻半幅（世界单位）：弓手在自家垛口左右各走这么远就翻面（第二十一轮「可以来回移动寻找怪物打」）。
		 * 取 96 的三笔账：
		 *   · 不叠人：垛口间距 358.6，两名相邻弓手各走 96 后最近还剩 358.6 - 96 - 96 = 166.6 空档，
		 *     是弓手身位 22 的 7.6 倍。半幅的硬上限是间距的一半 179.3（超过就会两位弓手贴脸），
		 *     96 只用到上限的 54%，留了一倍余量给以后调数值；
		 *   · 火力：射程 207 + 半幅 96 = 303 就是每位弓手的沿墙触达（见上面代价 3)）；
		 *   · 节奏：一个来回 2 × 96 / 70 = 2.74 秒 ≈ 两轮射击间隔（1.4s × 2 = 2.8s），
		 *     读起来是「走两步、停手射一箭」，不是满墙乱跑，也不是半天不动。
		 * 巡逻箱还要被 wallWalkPosts() 的首尾两位再夹一道（Villager.wallPatrolLo / Hi），
		 * 所以最西与最东那两位实际只往城里那头走 —— 绝不走出城墙。
		 */
		patrolHalfSpan: 96,
		/**
		 * 巡逻移速 = 地面移速的这个倍数（ROLES.ARCHER.moveSpeed 140 × 0.5 = 70 单位/秒）。
		 * 只给一半：墙头的本职是射、不是机动，跟地面一样快就会「巡到停不下来」而漏掉射击窗口；
		 * 而且 70 × 1.4s（一轮射击）= 98 正好跟 patrolHalfSpan 96 同量级 ⇒ 走位与射击同拍。
		 * ⚠ 这个倍数只作用于巡逻，不影响她白昼在地面列阵/操练的移速（那条走 moveToward 默认 1）。
		 */
		patrolSpeedScale: 0.5,
	},
	// ---- 门顶炮台：炮不再单独站地，而是架在瓮城两道门的门楼上 ----
	GATE_CANNON: {
		// 抬高口径 = 「炮架底离地平线的世界单位」（相对 GROUND_Y，不是相对门中心）。
		// 口径必须是离地高：门中心是逻辑坐标、探针量不到，而门楼顶沿实测 404.6、
		// 墙线女墙实测 354.0，只有离地高才能直接断言「炮口压在女墙之上、炮顶不穿屋顶」。
		// ⚠ 旧字段写的是 mountHeightInner 196 / mountHeightOuter 206，注释号称「相对门中心」——
		// 那两个数按门中心（y ≈ 252.9）算会抬到 448.9，高出屋顶 44 单位，炮会浮在瓦面上。
		// 数本来就是照地平线定的，错的是口径注释，所以数值保留量级、字段改名并写明基准。
		// 由炮的实测尺寸（炮架 70×35、炮身 80×45）反解安全区：
		//   炮口 ≥ 女墙 354   ⇒ mount ≥ 354 − 104 − mouthLocal(52) = 198
		//   炮顶 ≤ 屋顶 404.6 ⇒ mount ≤ 404.6 − 104 − topLocal(74.5) = 226.1
		// 两道门各取 200 / 208（见 GATE_CANNON_SLOTS），都在安全区内，外门再高 8 单位做出入感。
		// 炮口相对炮架底的局部高度：让 45 高炮身严丝合缝卡进 35 高木炮架顶部的铁箍凹槽里，不悬空
		mouthLocal: 34,
		// 炮身顶相对炮架底的局部高度 = mouthLocal + 45 / 2（探针拿它检「不穿屋顶」）
		topLocal: 56.5,
		// 炮手站位的局部 x：炮身半宽 40，站到 46 才不骑在炮管上
		standoffX: 46,
		// 架一门炮的银（工期见 CONSTRUCTION_SECONDS.GATE_CANNON）
		cost: 9,
		// 同一道门最多几门炮。1 = 门楼正中一门。
		// ⚠ 旧注释写「左右各一」却把值设成 1，是文案与数值的自相矛盾：一门炮一张图，
		// 要左右各一必须在 GATE_CANNON_SLOTS 里同批加挂点（x 各偏 45），代码不会自动分裂。
		maxPerGate: 1,
	},
	// 门顶炮挂点：x 取所在门的地标中心，抬高 mountGround 见上面的安全区推导（356/360 >= 女墙 354，顶 378.5/382.5 <= 屋顶 404.6）。
	GATE_CANNON_SLOTS: [
		{ id: 'GATE_CANNON_EAST', gate: 'EAST_GATE' as GateMountId, type: 'CANNON' as TowerType, mountGround: 218 },
		{ id: 'GATE_CANNON_OUTER', gate: 'EAST_OUTER_GATE' as GateMountId, type: 'CANNON' as TowerType, mountGround: 222 },
	] as GateCannonSlotConfig[],
	// ---- 炮口烟：开火那一瞬的四帧烟团（地面炮台与门顶炮共用一件特效）----
	MUZZLE_SMOKE: {
		// 四帧轮播。⚠ 素材表里第一帧的 id 不带 _01 后缀（后三帧才带），
		// 照下标推 id 会推出一个不存在的 'fx_gun_smoke_01'，所以帧名逐条写死在这里。
		frames: [
			'fx_gun_smoke',
			'fx_gun_smoke_02',
			'fx_gun_smoke_03',
			'fx_gun_smoke_04',
		] as string[],
		// 每帧几秒：这是游戏秒（主循环的 dt 已乘过 GAME_SPEED 0.6），
		// 四帧走完的实墙时间 = 4 * 0.07 / 0.6 ≈ 0.47 秒。
		stepSeconds: 0.07,
		// 烟团相对塔心的局部 x：炮口探出炮架一截，烟从那里喷出来
		muzzleX: 28,
		// 四帧走完时烟团向上飘的总高度
		rise: 26,
	},
	// 麒麟步是「号令」不是「砍人」：主角冲过去的那一段防线上，敌台会立刻替你发箭。
	QILIN: {
		// 算「这一段防线」的距离：敌台与主角出发点的水平距离
		TOWER_RANGE: 560,
		// 号令加持下的出箭威力倍数（比常驻自动开火重一点，才值一个指令）
		DAMAGE_SCALE: 1.6,
	},

	// ---- 镜头取景 ----
	// 镜头拉近的旋钮只有一个：Screen.WORLD_ZOOM（见 src/config/Screen.ts）。
	// 那里同时按窗口像素尺寸做适配，保证任何分辨率下取景一致、界面不被放大。

	// 全局节奏：1 = 原速。作用在每一帧的 dt 上，移动 / 攻速 / 工期 / 招募 /
	// 日夜循环 / 动画速度会整体同步放慢，调一个数字即可改全局节奏。
	GAME_SPEED: 0.6,
	// 动画补偿：GAME_SPEED 会把 dt 整体缩小，若动画时钟也跟着变慢，
	// 6 帧的走路循环就会掉到 ~8fps 而显得卡顿。这里把动画时钟还原回真实时间。
	ANIM_TIME_SCALE: 1 / 0.6,

	// ---- 开垦：水田与盐田起始都是荒地，须投银 + 工期开垦才能产出 ----
	RECLAIM: {
		MAX_LEVEL: 3,
		// 升到下一级需投的白银（每级累加）
		COST: { PADDY: 6, SALT: 7 } as Record<string, number>,
		// 开垦一级的基础工期（秒），每级 +25%
		SECONDS: { PADDY: 11, SALT: 13 } as Record<string, number>,
		// 每级水田追加的粮产（在农夫 ROLES.FARMER.produceAmount 基础上叠加）
		PADDY_YIELD_PER_LEVEL: 15,
		// 每级盐田追加的每趟出盐白银
		SALT_YIELD_PER_LEVEL: 6,
		/**
		 * 开局已开垦到几级（缺省 = 0 荒地）。第十九轮加：
		 * 盐课司的文案承诺「置办【盐铲】→ 闲置族丁转为灶户，出城取盐」，但两片盐田
		 * 开局都是荒地 ⇒ 灶户进了 `!yardReady` 分支只能白天空守宗祠，**一分钱也赚不到**。
		 * 这是文案与机制的割裂：玩家照提示买了盐铲，得到的是一个吃口粮的空壳职业。
		 * 两片都给 lv1（不是 lv3）：保留「投银升级到 lv3」的成长空间，
		 * 一趟收益 = tripSilver(6) + 级数 × 6 ⇒ lv1 得 12 银、lv3 得 24 银。
		 * ⚠ 水田仍开局荒地：农夫线没有被用户点到，开垦那一环仍是工匠的活。
		 */
		START_LEVEL: { WEST_SALT_FLAT: 1, EAST_SALT_FLAT: 1 } as Record<string, number>,
	},

	// ---- 地图迷雾：未探索区域盖着黑幕，人走到跟前才揭形（《王国》式开拓感）----
	FOG_ZONES: [
		{ id: 'WEST_WILD', name: '西滩荒野', x: 600, width: 1650, startRevealed: false },
		// 堡区东端跟着瓮城外门一起推到 5430（外门 5320 外沿 5400）
		{ id: 'FORTRESS', name: '永昌堡', x: 2250, width: 3180, startRevealed: true },
		// 东滩荒野从瓮城外沿起，一直铺到东海码头
		{ id: 'EAST_WILD', name: '东滩荒野', x: 5430, width: 2020, startRevealed: false },
		{ id: 'EAST_SEA', name: '东海', x: 7450, width: 550, startRevealed: false },
	] as FogZoneConfig[],
	// 迷雾揭开半径：族丁踏入区域边线以内（或贴边这个距离）才揭开，不会轻易望穿荒滩
	FOG_REVEAL_RADIUS: 120,

	// 日夜循环常量
	TOTAL_NIGHTS: 8,
	DAY_DURATION: 66,
	DUSK_WARNING_TIME: 10,
	FOOD_CONSUME_INTERVAL: 5,
	FOOD_CONSUME_PER_COMBAT_UNIT: 2,

	// 城外拾荒刷新
	SCAVENGE_SALT_SILVER: 4,
	SCAVENGE_WOOD_REPAIR: 2,
	SCAVENGE_COUNT_PER_DAY: 4,

	// 主角王叔杲参数
	PLAYER: {
		name: '王叔杲',
		title: '筑堡总指挥',
		// 开局站在宗祠台阶前（宗祠 3240 外沿 3366、民居甲 3480 外沿 3410 之间的空地）
		startX: 3388,
		moveSpeed: 320,
		interactRange: 95,
		dashDistance: 110,
		attackRange: 120,
		attackDamage: 45,
		knockbackDistance: 65,
		attackCooldown: 1.2,
		// 普通攻击（Space / L / 点按“拳”键）：短距离平A，快、轻、可连段，不位移
		lightRange: 82,
		lightDamage: 24,
		lightKnockback: 22,
		lightCooldown: 0.42,
		auraRadius: 250,
		auraAttackSpeedBonus: 0.3,
		auraDuration: 5.0,
		rallyCooldown: 4.0,
		color: 0xffd97706,
		// ---- 主角血量：近身挨打要付代价，不能平白无故无伤砍人 ----
		maxHp: 200,
		// 受击后的无敌帧（防止被一群人在一帧里抽干）
		hurtInvulnSeconds: 0.6,
		// 倒地多久后在宗祠醒来（不直接 GameOver，而是丢一段工期）
		reviveDelaySeconds: 6,
		// 醒来时回多少比例的血
		reviveHpRatio: 0.4,
		// 血低于这个比例进入捧命：攻速与伤害上升，风险换输出
		desperateThreshold: 0.3,
		desperateAttackScale: 1.5,
	},

	// ---- 主角修行：经验曲线 ----
	// ⚠ 经验是**全堡守土之功**：任何一名贼兵被干掉（主角拳脚 / 族丁 / 炮台 / 弓手）都入账。
	//   不做「最后一击归属」的记账 —— Enemy 本来也不追踪伤害来源，硬加会牵动所有战斗结算；
	//   而且守城本就该算集体功劳。要改成「只有主角亲手杀才给经验」必须另行拍板。
	PLAYER_XP: {
		/** 1→2 级所需经验；之后每级 = base × growth^(等级-1) */
		base: 40,
		growth: 1.3,
		/** 等级封顶：到顶后击杀不再累积（不做无限堆叠，免得后期数值失控） */
		maxLevel: 12,
		/** 每次升级摊开几张候选，玩家挑一张 */
		choices: 3,
		/**
		 * 击杀经验 = 敌手 maxHp × xpPerHp，**不写死三个数**：
			以后调浪人斥候/倭刀精锐/倭酋统领的血量，经验自动跟上（零漂移）。
			现行口径：斥候 90→11、精锐 210→25、统领 780→94。
		 */
		xpPerHp: 0.12,
	},

	// ---- 肉鸽强化卡池（升级时三选一）----
	// 独立顶层块而非塞进 PLAYER：同一张表里加分支字段会撞 TS1117/TS2339（既有教训）。
	// 每张卡只作用一个旋钮，便于 Player 端逐个 getter 乘/加，也便于探针逐旋钮对账。
	ROGUE_CARDS: [
		{ id: 'FIST_HEAVY', name: '力贯千斤', desc: '重拳伤害 +25%', stat: 'fistDamage', value: 1.25, maxStacks: 3, weight: 10 },
		{ id: 'FIST_QUICK', name: '连环快拳', desc: '轻拳伤害 +20%', stat: 'lightDamage', value: 1.2, maxStacks: 3, weight: 10 },
		{ id: 'FIST_REACH', name: '梢子鞭长', desc: '出手距离 +18', stat: 'attackRange', value: 18, maxStacks: 3, weight: 8 },
		{ id: 'BODY_IRON', name: '铜皮铁骨', desc: '气血上限 +40', stat: 'maxHp', value: 40, maxStacks: 4, weight: 10 },
		{ id: 'STEP_QILIN', name: '麒麟健步', desc: '移速 +12%', stat: 'moveSpeed', value: 1.12, maxStacks: 3, weight: 8 },
		{ id: 'BREATH_SHORT', name: '换气归元', desc: '拳脚与号令冷却 -15%', stat: 'cooldown', value: 0.85, maxStacks: 3, weight: 9 },
		{ id: 'ARM_SHOCK', name: '震字诀', desc: '击退距离 +20', stat: 'knockback', value: 20, maxStacks: 2, weight: 6 },
		{ id: 'DRUM_WIDE', name: '鼓角相闻', desc: '集结光环半径 +40', stat: 'auraRadius', value: 40, maxStacks: 2, weight: 7 },
		{ id: 'BLOOD_HEAL', name: '饮血止渴', desc: '每杀一敌回 4 气血', stat: 'healOnKill', value: 4, maxStacks: 2, weight: 7 },
		{ id: 'SPOILS_SILVER', name: '缴获赃银', desc: '每杀一敌 +1 白银', stat: 'silverOnKill', value: 1, maxStacks: 2, weight: 6 },
	] as RogueCard[],

	// 关键地标配置 (MAP_LANDMARKS)
	MAP_LANDMARKS: {
		WEST_COAST: {
			id: 'WEST_COAST',
			name: '西湾登陆点',
			subtitle: '倭寇西面登岸处',
			x: 300,
			width: 300,
			height: 80,
			color: 0xff1e4e79,
			description: '西面海域，倭寇船只由此登岸，向西城墙横推。',
			interactHint: '西海前哨：倭寇亦从此面上岸，两面受敌。',
		},
		ANCESTRAL_HALL: {
			id: 'ANCESTRAL_HALL',
			name: '王氏宗祠',
			subtitle: '江南故宫 · 核心',
			x: 3240,
			width: 180,
			height: 180,
			color: 0xff9b2c2c,
			description: '英桥王氏宗祠，基地核心。耐久归零则堡破人亡。',
			interactHint: '[E] 投银招募族丁（1 两一人）/ 置办【木锤】(3银) 派工匠 / 升级宗祠',
		},
		WEST_PADDY: {
			id: 'WEST_PADDY',
			name: '堡内西水田',
			subtitle: '荒地 · 待开垦',
			x: 2990,
			width: 190,
			height: 44,
			color: 0xff68a357,
			description: '内城水门东侧的堡内荒滩。城墙护着，倭寇上不了手；须由工匠投银开垦成水田，农夫方能耕作产粮。',
			interactHint: '[E] 投银开垦水田，再置办【锄头】派农夫耕作。',
			reclaimable: 'PADDY',
		},
		SALT_OFFICE: {
			id: 'SALT_OFFICE',
			name: '永嘉场盐课司',
			subtitle: '白银命脉',
			// 紧贴内城水门（西墙根）：灶户出门就往西滩盐田走，单程 1380 单位，
			// 比以前放在堡区东头短一大截，才赶得上黄昏前回城
			x: 2580,
			width: 170,
			height: 130,
			color: 0xffd6b36a,
			description: '灶户须出城赴盐田装盐，再背回盐课司入库。一趟来回三十余秒，黄昏来不及回城的盐丁会被倭寇所杀。',
			interactHint: '[E] 置办【盐铲】 (3白银) -> 闲置族丁转为灶户，出城取盐',
		},
		INNER_GATE: {
			id: 'INNER_GATE',
			name: '内城水门与作坊',
			subtitle: '第二道防线',
			x: 2350,
			width: 130,
			height: 190,
			color: 0xff5a6772,
			description: '工匠作坊与水门铁闸。所有营建与升级工程都在此调度，工匠越多工期越短。铁闸与东门瓮城同构：开着族丁能出城往西拾荒，关着就把西面来敌挡在门外。',
			interactHint: '[E] 开关水门 / 加固水门 / 修筑内城炮台',
		},
		MAIN_WALL: {
			id: 'MAIN_WALL',
			name: '主城墙 · 校场',
			subtitle: '十八号包干分段',
			x: 4620,
			width: 180,
			height: 150,
			color: 0xff718096,
			description: '依十八号分段包干制筑成的主墙校场，可整备乡兵与王家拳武师。',
			interactHint: '[E] 置办【长枪】(3银) 乡兵 / 【红绸拳谱】(6银) 拳师 / 【弓】(1银) 弓手',
		},
		EAST_OUTER_GATE: {
			id: 'EAST_OUTER_GATE',
			name: '东门瓮城 · 外门',
			subtitle: '大门 · 迎敌面',
			// 与内门 4980 之间留 133 单位的口袋（围合区），
			// 贼兵破门先陷在这段口袋里，被门顶炮台与城墙弓手夹射
			x: 5320,
			width: 160,
			height: 230,
			color: 0xff3f4a5c,
			description: '瓮城大门，东向第一道防线。门外是滩涂，门内是口袋：放贼兵进来再关门歼灭。',
			interactHint: '[E] 开关外门 / 加固外门 / 在外门顶架佛郎机炮',
		},
		EAST_GATE: {
			id: 'EAST_GATE',
			name: '环海楼 · 东门内门',
			subtitle: '内门 · 第二道核心防线',
			// 瓮城内门：从 4880 东推到 4980，给外门与口袋腾出地方
			x: 4980,
			width: 140,
			height: 220,
			color: 0xff4a5568,
			description: '环海楼踞瓮城内门，永昌堡东向最后一道核心防线。外门若破，此处是唯一的墙。入夜前务必关闭城门！',
			interactHint: '[E] 开关内门 / 加固内门 / 在内门顶架佛郎机炮',
		},
		EAST_PADDY: {
			id: 'EAST_PADDY',
			name: '堡内东水田',
			subtitle: '荒地 · 待开垦',
			x: 4190,
			width: 190,
			height: 44,
			color: 0xff68a357,
			description: '民居街东头的堡内荒滩，同样在城墙之内；须投银开垦成水田，农夫方能耕作产粮。',
			interactHint: '[E] 投银开垦水田，再置办【锄头】派农夫耕作。',
			reclaimable: 'PADDY',
		},
		WEST_SALT_FLAT: {
			id: 'WEST_SALT_FLAT',
			name: '西滩盐田',
			subtitle: '盐田 · 灶户取盐处',
			x: 1200,
			width: 470,
			height: 28,
			color: 0xffb79f78,
			description: '西面滩涂，**开局已开垦成盐田**（第十九轮修：文案曾承诺「置办盐铲 → 出城取盐」，但开局是荒地 ⇒ 灶户一分钱也赚不到）。等级越高、每趟出盐越多，可投银升到 Lv.3。',
			interactHint: '[E] 置办【盐铲】派灶户晒盐 / 投银升级盐田 / 重布滩头鹿砦',
			reclaimable: 'SALT',
		},
		EAST_SALT_FLAT: {
			id: 'EAST_SALT_FLAT',
			name: '东滩盐田',
			subtitle: '盐田 · 灶户取盐处',
			// 城墙外 200 单位的孤悬滩涂：灶户走这里单程 3400+，
			// 是西滩盐田之外的备选扩产地，路上随时可能撞上夜袭
			x: 6050,
			width: 560,
			height: 28,
			color: 0xffb79f78,
			description: '东面滩涂，灶户在此装盐（**开局已开垦**）；散落无主盐包(+4银)与漂流木料(+2修复)。黄昏前须全员撤回城内。',
			interactHint: '[E] 置办【盐铲】派灶户晒盐 / 投银升级盐田 / 重布滩头鹿砦',
			reclaimable: 'SALT',
		},
		EAST_COAST: {
			id: 'EAST_COAST',
			name: '东海登陆点',
			subtitle: '倭寇东面登岸处',
			x: 7700,
			width: 300,
			height: 80,
			color: 0xff1e4e79,
			description: '倭寇船只夜袭登岸之所，黑夜降临时倭寇由此涌来。',
			interactHint: '东海前哨，严防倭寇夜袭。',
		},
		// 两头的栈桥码头：倭寇靠岸下人的地方。
		// 拆了它，对面就只剩没码头的散兵摸上来；修回来，成建制的贼船又会靠岸。
		WEST_PIER: {
			id: 'WEST_PIER',
			name: '西滩倭寇码头',
			subtitle: '贼船靠岸的栈桥',
			x: 560,
			width: 220,
			height: 150,
			color: 0xff4a3b28,
			description: '西面这一段栈桥一直留着没动：贼船靠在这里，鬼子从这里下滩。',
			interactHint: '对淮栈桥出拳 [空格] 或麒麟步 [J] 可砍断它；按 [E] 花 2 两修桥。',
		},
		EAST_PIER: {
			id: 'EAST_PIER',
			name: '东滩倭寇码头',
			subtitle: '贼船靠岸的栈桥',
			x: 7440,
			width: 220,
			height: 150,
			color: 0xff4a3b28,
			description: '东面这一段栈桥一直留着没动：贼船靠在这里，鬼子从这里下滩。',
			interactHint: '对淮栈桥出拳 [空格] 或麒麟步 [J] 可砍断它；按 [E] 花 2 两修桥。',
		},
	} as Record<LandmarkId, LandmarkConfig>,

	// ---------- 战斗表现层（受击闪白 / 出手特效）----------
	/**
	 * 受击与出手的数值，**纯表现层、不碰任何伤害判定**。
	 *
	 * ⚠ 闪白是**精灵级**的：把当前可见帧精灵的 blendFunc 切成叠加混合（SrcAlpha + One），
	 * 于是闪的是人物贴图自己的轮廓，而不是套在他身上的一个白框。
	 * 引擎没有 2D 的 shader 材质接口（只有 Material3D），`Sprite.color` 又是乘法调色
	 * （只能压暗、提不亮），所以「贴图自己发亮」只能走叠加混合这一条路，
	 * 代价是零新素材、零 shader 风隙。
	 * 还没补图的角色走实体的程序化方块分支（Enemy.refreshVisual 里的 hitFlashTimer fill）。
	 */
	COMBAT_FX: {
		/** 闪白持续秒数（游戏秒）。贼兵以前是硬编码 0.1，一并收进这里。
		 * 精灵级闪白是**硬闪**（不做淡出）：叠加混合下把亮度衰减到 0 等于把人物本身抹掉，
		 * 所以只能亮满一小戛再啪地恢复。0.18s ≈ 11 帧，干脆且不糊。 */
		hitFlashSeconds: 0.18,
		/** 普白闪色 RGB 三元组。用三元组而不是 0xAARRGGBB 是为了躲开位运算：
		 * TS→Lua 的位运算符在这个子集里不可靠，而 Color(r,g,b,a) 是确定可用的重载。
		 * 叠加混合下它是**乘法调制**：255 就是贴图自身亮度翻倍。 */
		hitFlashRgb: [255, 255, 255],
		/** 格挡闪色（钢青）：与普白分开，玩家一眼能看出「这刀被挡了」 */
		parryFlashRgb: [144, 205, 243],
		/** 近战出手的刀光素材与落位（相对出手者、朝目标方向） */
		slashArt: 'fx_slash',
		slashOffsetX: 26,
		slashY: 32,
		slashLife: 0.2,
		slashGrow: 0.35,
		/** 武师拳风的贴地冲击圈：读得出「重手」，与刀光分开两套素材 */
		fistShockArt: 'fx_shockwave',
		fistShockLife: 0.26,
		fistShockGrow: 0.7,
	},

	/**
	 * 王家拳武师的震击（每 N 记拳触发一次）。
	 * 这几项以前是写死在 Villager.updateCombat 里的 95 / 0.75 / 15 / 3，
	 * 「范围大一点」要动的就是这里的 radius —— 收进配置后改数值不必再碰实体代码。
	 * ⚠ 平衡口径：震击是 0.75 倍率的**追加**范围伤害，不吃冷却，所以它的 DPS
	 * 约等于 44×0.75×(命中人数)/（3×0.9s）。半径从 95 提到 130 会让一批挤在门前的贼
	 * 同时被扫到，这是武师贵到 6 两的理由，但别再往上加 —— 弓手与炮台的分工会被压掉。
	 */
	KUNG_FU_SKILL: {
		/** 震击半径（世界单位，原 95） */
		radius: 130,
		/** 震击伤害倍率（相对 attackDamage） */
		damageRatio: 0.75,
		/** 每几记拳触发一次震击 */
		everyHits: 3,
		/** 震击同时回血（武师能顶住倭刀精锐的本钱） */
		heal: 15,
	},

	/**
	 * 王家拳武师的气劲波（远程档）。
	 * ⚠ 平衡口径：波 26 伤 / 1.7s 冷却 / 穿透 2 名，**只补「够不着」的空窗**，
	 * 不让武师变成第二个弓手 —— 他的主输出仍是近身 44 伤 / 0.9s（≈49 DPS），
	 * 波满打满算也只贡献 26×2/1.7 ≈ 31 DPS，而且要等他腾得出手。
	 * 波速与射程的单位都是世界单位（与 ROLES.*.attackRange 同口径）。
	 */
	QI_WAVE: {
		/** 出手射程（世界单位）：明显超出武师的 92 拳长，够到弓手 180 之前 */
		range: 240,
		/** 波飞行速度（世界单位/秒）：比箭的 680 慢得多，看得见一道气 */
		speed: 300,
		/** 单道波的伤害（另吃士气与光环加成，与拳同源） */
		damage: 26,
		/** 独立冷却（游戏秒）：与近身拳的 0.9s 互不占用 */
		cooldown: 1.7,
		/** 一道波最多穿透几名敌人 */
		pierce: 2,
		/** 出手点高度（族丁躯干 0~52 的胸口，与弓手出手点同档） */
		mouthY: 30,
		/** 波的显示宽/高（设计像素）；缺图时程序化兜底画同一组尺寸 */
		width: 34,
		height: 46,
		/** 命中判定半宽（世界单位） */
		hitHalf: 16,
	},

	/**
	 * 滩头鹿砦（第十九轮新增，**替代**原先那两座盐田炮台）。
	 *
	 * 为什么拿陷阱换炮台：
	 *   1) 炮台坐在盐田东头，把 [E] 的焦点抢走了，玩家想去盐场却摸到炮台面板；
	 *   2) 炮台要人常年驻在城墙外，而滩头防御要的恰恰是「不占人、自动生效」的东西。
	 *
	 * ⚠ 平衡口径（算好的账，不许顺手调）：贼兵穿过陷阱带（宽 = 2 × radius = 120）
	 *   耗时 = 120 / (moveSpeed × slowScale)，掉血 = 耗时 × damagePerSecond：
	 *     斥候   90 血 @120 → 1.82 秒 → 掉 32.7 血 = **36%**
	 *     精锐  210 血 @ 95 → 2.30 秒 → 掉 41.3 血 = 20%
	 *     统领  780 血 @ 72 → 3.03 秒 → 掉 54.5 血 =  7%
	 *   ⇒ 定位是「滩头削薄登陆队」：对杂兵最狠、对头目聊胜于无，正合守城杂兵海的形状。
	 *   另一半价值在减速：斥候在带子里多停 0.82 秒，INNER_TOWER（28 DPS）能多咬 23 血。
	 *
	 * 开局即布设（不占筑城工匠、不排工期：滩头等不起工期），
	 * 磨坏后在所属盐田的面板上投银重布（裸 throwSilver，不走 throwSilverBuild）。
	 */
	TRAP: {
		/** 触发半径（世界单位）：贼兵走进 |Δx| ≤ 60 就算踩上（覆盖宽 120 的带子） */
		radius: 60,
		/** 踩上后的移速倍率：与怒吼提速同源，都乘在 Enemy.speedScale() 这一个出口上 */
		slowScale: 0.55,
		/** 减速期间每秒掉血（游戏秒）。地形伤，不吃士气与忠义光环加成 */
		damagePerSecond: 18,
		/** 一座陷阱能磨多少名贼兵（每人踩满一次扣 1，不管实际掉了几血） */
		durability: 12,
		/** 重布一座的银。一趟盐入库 12 银 ⇒ 三趟盐够重布七次，可持续但不白送 */
		rearmCost: 4,
		/** 布设点：沿用原两座盐田塔的 x（对贼兵本就是必经之路） */
		SLOTS: [
			{ id: 'WEST_SALT_TRAP', x: 1620, homeLandmark: 'WEST_SALT_FLAT' as LandmarkId },
			{ id: 'EAST_SALT_TRAP', x: 6550, homeLandmark: 'EAST_SALT_FLAT' as LandmarkId },
		] as Array<{ id: string; x: number; homeLandmark: LandmarkId }>,
		/** 每座开局耐久（= durability，拆成两个字段是为了「重布后回满」可对账） */
		startDurability: 12,
		// ---- 程序化画法（盘上 492 张图里**零陷阱素材**，待补清单见 docs/待补美术资源清单.md）----
		bodyWidth: 54,
		bodyHeight: 30,
		color: 0xff8b6f47,
		borderColor: 0xff4a3b28,
	},

	// 族丁职业属性配置
	ROLES: {
		IDLE: {
			role: 'IDLE',
			name: '闲置族丁',
			toolName: '无',
			toolCost: 0,
			color: 0xffcbd5e0,
			maxHp: 80,
			moveSpeed: 130,
			attackDamage: 5,
			attackRange: 40,
			attackInterval: 1.5,
			produceInterval: 0,
			produceAmount: 0,
			repairPerSec: 0,
			description: '在宗祠附近待命，会自动拾取场上空闲工具转职。',
		},
		FARMER: {
			role: 'FARMER',
			name: '水田农夫',
			toolName: '锄头',
			toolCost: 2,
			color: 0xff48bb78,
			maxHp: 90,
			moveSpeed: 135,
			attackDamage: 6,
			attackRange: 40,
			attackInterval: 1.5,
			produceInterval: 5,
			produceAmount: 15,
			repairPerSec: 0,
			description: '白昼于堡内水田耕作，每5秒产出15粮草；入夜躲回宗祠。',
		},
		SALT_WORKER: {
			role: 'SALT_WORKER',
			name: '盐场灶户',
			toolName: '盐铲',
			toolCost: 3,
			color: 0xffecc94b,
			maxHp: 90,
			moveSpeed: 135,
			attackDamage: 6,
			attackRange: 40,
			attackInterval: 1.5,
			produceInterval: 3.0, // 在盐田装满一擔盐所需秒数
			produceAmount: 6, // 背回盐课司一趟入库白银
			repairPerSec: 0,
			description: '白昼出城到城外盐田装盐，再背回盐课司入库(每趟6银)。负重跑得慢，黄昏前赶不回来就会死在城外。',
		},
		BUILDER: {
			role: 'BUILDER',
			name: '筑城工匠',
			toolName: '木锤',
			toolCost: 3,
			color: 0xffed8936,
			maxHp: 110,
			moveSpeed: 150,
			attackDamage: 10,
			attackRange: 45,
			attackInterval: 1.4,
			produceInterval: 0,
			produceAmount: 0,
			repairPerSec: 15,
			description: '全天候巡检受损城门与敌台，每秒修复15点耐久；有在建工程时会先赶去工地，每名在场工匠使工期快 70%。',
		},
		MILITIA: {
			role: 'MILITIA',
			name: '永嘉场乡兵',
			toolName: '长枪',
			// 近战比弓箭手贵一倍有余，但顶得住、砍得重：远程脆、近战厚的分工
			toolCost: 3,
			color: 0xff4299e1,
			maxHp: 220,
			moveSpeed: 165,
			attackDamage: 28,
			attackRange: 65,
			attackInterval: 1.0,
			produceInterval: 0,
			produceAmount: 0,
			repairPerSec: 0,
			description: '白昼巡逻校场，夜晚列阵最前线防线持枪迎敌。',
		},
		ARCHER: {
			role: 'ARCHER',
			name: '弓手',
			toolName: '弓',
			// 最便宜的一档：1 两就能拉起一条弓线，但血薄、单发轻
			toolCost: 1,
			color: 0xff38b2ac,
			maxHp: 70,
			moveSpeed: 140,
			attackDamage: 14,
			// 远过乡兵的 65 与敌台的 420 之下的中间档：站在墙后能射到门前
			attackRange: 180,
			attackInterval: 1.4,
			produceInterval: 0,
			produceAmount: 0,
			repairPerSec: 0,
			description: '堡内最便宜的兵（1 两一张弓）。入夜登上城墙栈道的垛口远射：站在离地 236 的步道面上，平地贼兵够不着，射程还吃 1.15 倍高地加成；垛口只有 8 个，超编的只能退回地面列阵，那才是怕贴身的处境。白昼下墙回校场操练。',
		},
		KUNG_FU: {
			role: 'KUNG_FU',
			name: '王家拳武师',
			toolName: '红绸拳谱',
			// 最贵的一档，也是唯一能顶住倭刀精锐的近战核心
			toolCost: 6,
			color: 0xffe53e3e,
			maxHp: 320,
			moveSpeed: 185,
			attackDamage: 44,
			// 拳长从 70 提到 92：武师是全场最贵的一档（6 两），出手距离也该压过乡兵的 65
			attackRange: 92,
			attackInterval: 0.9,
			produceInterval: 0,
			produceAmount: 0,
			repairPerSec: 0,
			description:
				'精锐护堡武师。拳长 92，每 3 记拳触发半径 130 的范围震击并回血 15；够不着时还能隔 240 单位放一道气劲波（26 伤、穿透 2 名），远近两档都拿得起。',
		},
	} as Record<VillagerRole, RoleConfig>,

	// 倭寇敌人配置
	ENEMIES: {
		SCOUT: {
			type: 'SCOUT',
			name: '浪人斥候',
			maxHp: 90,
			moveSpeed: 120,
			attackDamage: 14,
			attackRange: 50,
			attackInterval: 1.1,
			rewardSilver: 1,
			width: 28,
			height: 52,
			color: 0xff9f7aea,
		},
		SAMURAI: {
			type: 'SAMURAI',
			name: '倭刀精锐',
			maxHp: 210,
			moveSpeed: 95,
			attackDamage: 26,
			attackRange: 60,
			attackInterval: 1.25,
			rewardSilver: 2,
			width: 34,
			height: 62,
			color: 0xffc53030,
			// ---- 精锐技能（第二夜起出场，所以技能从第二夜就开始咬人）----
			// 居合蓄力：原地顿住，下一刀翻倍。玩家看得见前摇，也能利用这几秒
			chargeSeconds: 0.6,
			chargeDamageScale: 2.0,
			// 怒吼纠集：四周同侧贼兵短暂提速，把散兵拧成一股
			warCryRadius: 260,
			warCrySpeedScale: 1.35,
			warCryCooldown: 9,
			// 格挡：吃一刀有几率只掉一半血，逼玩家多补一下而不是一刀秒
			parryRatio: 0.22,
		},
		BOSS: {
			type: 'BOSS',
			name: '倭酋统领',
			maxHp: 780,
			moveSpeed: 72,
			attackDamage: 48,
			attackRange: 75,
			attackInterval: 1.5,
			rewardSilver: 8,
			width: 48,
			height: 82,
			color: 0xff742a2a,
			// 头目只带怒吼与格挡，不带居合：他要的是压迫感，不是爆发
			warCryRadius: 340,
			warCrySpeedScale: 1.25,
			warCryCooldown: 12,
			parryRatio: 0.3,
		},
	} as Record<EnemyType, EnemyConfig>,

	// 8 夜波次配置（八挫倭锋）
	NIGHT_WAVES: [
		{
			night: 1,
			title: '第一夜 · 初试堡墙',
			historicalNote: '嘉靖三十七年，王叔杲辍试归乡，倡议筑堡自卫，初成东垣。',
			victorySpeech: '「堡墙初立，小股倭探已退。然贼势方炽，速整农桑盐课以备大敌！」',
			rewardSilver: 4,
			groups: [
				{ enemyType: 'SCOUT', count: 4, interval: 1.8, delay: 0.5 },
				{ enemyType: 'SCOUT', count: 2, interval: 2.0, delay: 3.0 },
			],
		},
		{
			night: 2,
			title: '第二夜 · 滩涂夜袭',
			historicalNote: '贼众借潮汐登岸龙湾，直扑环海楼瓮城。',
			victorySpeech: '「乡兵用命，东门无恙。盐课既入堡，军资渐丰！」',
			rewardSilver: 5,
			groups: [
				{ enemyType: 'SCOUT', count: 6, interval: 1.5, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 2, interval: 2.5, delay: 5.0 },
			],
		},
		{
			night: 3,
			title: '第三夜 · 十八号齐心',
			historicalNote: '王氏宗族依“十八号分段包干”之制，轮番登城御敌。',
			victorySpeech: '「十八号族人同心协力，倭奴虽众，难越雷池一步！」',
			rewardSilver: 6,
			groups: [
				{ enemyType: 'SCOUT', count: 7, interval: 1.4, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 4, interval: 2.0, delay: 4.0 },
			],
		},
		{
			night: 4,
			title: '第四夜 · 倭酋叩关',
			historicalNote: '倭酋率精锐夜攻环海楼，炮石齐发，火光照彻永嘉场。',
			victorySpeech: '「斩却倭酋前锋，环海楼巍然屹立！然大股贼寇尚在海上窥伺。」',
			rewardSilver: 9,
			groups: [
				{ enemyType: 'SCOUT', count: 6, interval: 1.3, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 4, interval: 1.8, delay: 3.5 },
				{ enemyType: 'BOSS', count: 1, interval: 1.0, delay: 9.0 },
			],
		},
		{
			night: 5,
			title: '第五夜 · 断粮之忧',
			historicalNote: '贼围堡外，欲断我粮道，幸赖堡内水田自给不绝。',
			victorySpeech: '「堡中有田有盐，久困不乱。贼计既穷，其势必急！」',
			rewardSilver: 8,
			groups: [
				{ enemyType: 'SCOUT', count: 9, interval: 1.2, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 6, interval: 1.7, delay: 3.0 },
			],
		},
		{
			night: 6,
			title: '第六夜 · 铁闸怒潮',
			historicalNote: '东门激战正酣，内城水门铁闸与十二敌台互为犄角。',
			victorySpeech: '「敌台箭雨如蝗，佛郎机炮震海，倭寇丧胆而逃！」',
			rewardSilver: 9,
			groups: [
				{ enemyType: 'SCOUT', count: 10, interval: 1.0, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 8, interval: 1.5, delay: 2.5 },
			],
		},
		{
			night: 7,
			title: '第七夜 · 血战金岙志',
			historicalNote: '念及王沛梅头殉国、王德金岙捐躯之烈，全堡义师无不奋勇当先。',
			victorySpeech: '「先烈忠魂佑我英桥！明夜乃最后一战，务求全胜！」',
			rewardSilver: 11,
			groups: [
				{ enemyType: 'SCOUT', count: 12, interval: 0.9, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 10, interval: 1.4, delay: 2.0 },
			],
		},
		{
			night: 8,
			title: '第八夜 · 八挫倭锋',
			historicalNote: '永昌堡建成后八次击退倭寇大举进犯，保一方黎民平安，名垂青史。',
			victorySpeech: '「八战八捷，倭患终靖！永昌堡铁血之名，从此永镇东南海疆！」',
			rewardSilver: 15,
			groups: [
				{ enemyType: 'SCOUT', count: 12, interval: 0.85, delay: 0.5 },
				{ enemyType: 'SAMURAI', count: 10, interval: 1.3, delay: 2.0 },
				{ enemyType: 'BOSS', count: 2, interval: 4.5, delay: 8.0 },
			],
		},
	] as NightWaveConfig[],

	// 史料图鉴与背景文案
	HISTORY_CODEX: [
		{
			title: '英桥忠烈 · 王沛与王德',
			period: '明嘉靖三十七年（1558）',
			content: '嘉靖年间倭寇屡犯温州龙湾永嘉场。英桥王氏族长王沛于梅头迎敌殉国，乡贤王德于金岙力战捐躯，忠义精神激起全族筑堡抗倭之志。',
		},
		{
			title: '请筑堡疏 · 散财筑城',
			period: '嘉靖三十七年夏',
			content: '王叔果上《请筑堡疏》请建御倭之堡；其弟王叔杲毅然辍试归乡，捐资七千余金，亲自主持筑堡大计。',
		},
		{
			title: '十八号分段包干制',
			period: '筑城方略（历时11个月）',
			content: '永昌堡将城墙与防务划为十八号分段包干，全族分工协作，仅用十一个月便筑成石城，设四城门（东环海楼带瓮城）、四水门、十二敌台。',
		},
		{
			title: '堡内自给 · 八挫倭锋',
			period: '嘉靖三十八年以后',
			content: '堡内迁入永嘉场盐课司与巡检司，辟水田以自给，外联大罗山、东海之险，先后八次击退倭寇大举进犯，保全一方生灵。',
		},
	] as HistoryCodexEntry[],

	HISTORICAL_QUOTES: {
		TITLE_SUBTITLE: '明嘉靖三十七年 · 温州龙湾永嘉场',
		DUSK_WARNING: '黄昏钟响！天色将暗，请速按 [K] 召回城外族丁并关闭东门！',
		CURFEW_WARNING: '日头将落，仍有族丁滞留城外！天黑前赶不回内城，必遭倭寇毒手——速按 [K] 鸣鼓召回！',
		SALT_HAUL_LOST: '盐担失落城外……',
		SALT_HAUL_ARRIVED: '盐担入库',
		PROJECT_STARTED: '工程已开工，工匠会赶去施工（在工地左近可加快工期）。',
		SPRING_BLESSING: '宗祠春祭祈福生效：全体义师恢复 20% 气血！',
		LOW_FOOD_WARNING: '堡内粮草告罄！义师饥疲，攻击速度减半！',
		VICTORY_EPILOGUE: '嘉靖三十七年始筑，十一个月功成；四门十二敌台，八挫倭锋，永昌之名震于浙东。',
		DEFEAT_EPILOGUE: '宗祠倾颓，英桥沦陷……然忠义未泯，来日再聚族人，重筑永昌！',
	},
};

/**
 * 城墙栈道的垛口位（世界 x 列表）。
 * 由城墙的实际跨度推导，绝不手写死一组数：两端与 GameScene 铺墙时用的 cityMinX /
 * cityMaxX 同一套来源（INNER_GATE.x + cityPad / EAST_GATE.x - cityPad），改地标坐标
 * 站位自动跟上，不会飘到墙外。实测跨度 2410..4920，postCount 8 → 间距 358.6，
 * 首尾两位正好踩在两端的收柱上（lm_wall_end_w 跨 2410..2570、lm_wall_end_e 跨 4760..4920）。
 * 首次调用算一次并缓存：每帧要为全体弓手查位，不能重算。
 */
let wallWalkPostCache: number[] | undefined = undefined;

export function wallWalkPosts(): number[] {
	if (wallWalkPostCache !== undefined) return wallWalkPostCache;
	const walk = GameConfig.WALL_WALK;
	const lm = GameConfig.MAP_LANDMARKS;
	const minX = lm.INNER_GATE.x + walk.cityPad;
	const maxX = lm.EAST_GATE.x - walk.cityPad;
	const n = Math.max(1, Math.floor(walk.postCount));
	const step = n > 1 ? (maxX - minX) / (n - 1) : 0;
	const list: number[] = [];
	for (let i = 0; i < n; i++) list.push(Math.round(minX + step * i));
	wallWalkPostCache = list;
	return list;
}

/**
 * 难度档位表。**HARD 的两根旋钮直接读顶层常量**（INITIAL_SILVER / DAY_DURATION），
 * NORMAL 用倍数推导 —— 都不抄数字，所以日后调基准值不必记得同步这张表（零漂移）。
 * 放在 GameConfig 对象之外：对象字面量里引用 GameConfig 自身会撞上 const 尚未初始化的
 * 死区（TDZ），这也是 wallWalkPosts() 用函数而不是字段的原因。
 */
let difficultyProfileCache: Record<DifficultyId, DifficultyProfile> | undefined = undefined;

export function difficultyProfiles(): Record<DifficultyId, DifficultyProfile> {
	if (difficultyProfileCache !== undefined) return difficultyProfileCache;
	difficultyProfileCache = {
		NORMAL: {
			id: 'NORMAL',
			name: '普通 · 捐资筑堡',
			subtitle: '银钱宽裕 · 白昼悠长',
			description:
				'起手银钱是困难档的 2.5 倍，白昼长一半：够你多招几轮族丁、多试几次错。' +
				'倭寇的波次与凶狠程度一分不让 —— 八夜连挫倭锋照旧，只是白天更从容。',
			initialSilver: Math.round(GameConfig.INITIAL_SILVER * 2.5),
			dayDuration: Math.round(GameConfig.DAY_DURATION * 1.5),
		},
		HARD: {
			id: 'HARD',
			name: '困难 · 八挫倭锋',
			subtitle: '史实口径 · 一分不让',
			description:
				'本作现行全部数值：捐资七千余金折成起手八两，白昼六十六秒，八夜连挫倭锋。' +
				'招一人、固一门都要算计，这才是王叔杲当年真过的日子。',
			initialSilver: GameConfig.INITIAL_SILVER,
			dayDuration: GameConfig.DAY_DURATION,
		},
	};
	return difficultyProfileCache;
}

export function difficultyProfile(id: DifficultyId): DifficultyProfile {
	return difficultyProfiles()[id];
}

/** 标题面默认停在哪一档：HARD = 本作既有口径，不让老玩家在没留意时滑进普通档 */
export const DEFAULT_DIFFICULTY: DifficultyId = 'HARD';

/** 选择面的展示顺序：先易后难，读法顺（不做「隐藏档位」，两档都摆在明面上） */
export const DIFFICULTY_ORDER: DifficultyId[] = ['NORMAL', 'HARD'];

/** 按 id 查卡（rogueOffer 存的是 id 字符串，不是对象，免得快照里塞结构体） */
export function rogueCardById(id: string): RogueCard | undefined {
	const cards = GameConfig.ROGUE_CARDS;
	for (let i = 0; i < cards.length; i++) {
		if (cards[i].id === id) return cards[i];
	}
	return undefined;
}
