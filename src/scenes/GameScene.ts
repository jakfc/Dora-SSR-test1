import { Color, DrawNode, KeyName, Keyboard, Label, Node, Size, Sprite, Vec2 } from 'Dora';
import { SceneManager } from 'src/scenes/SceneManager';
import { EnemyType, GameConfig, GateMountId, LandmarkId, ProjectKind, TowerFocus, VillagerRole, rogueCardById } from 'src/config/GameConfig';
import { Screen } from 'src/config/Screen';
import { artAt, artCover, artCoverSize, artInto, artReady, artSize, artStretch } from 'src/config/Assets';
import { GameState, BuildProject } from 'src/config/GameState';
import { DefenseTower } from 'src/entities/DefenseTower';
import { Enemy } from 'src/entities/Enemy';
import { Player } from 'src/entities/Player';
import { Trap, clearTraps } from 'src/entities/Trap';
import { clearWallPosts, ToolDrop, Villager } from 'src/entities/Villager';
import { HudLayer, HouseFocus } from 'src/ui/HudLayer';
import { animateMoveY, playFx, pulseNode, tickFx } from 'src/ui/Fx';
import { soundBgm, soundSfx } from 'src/audio/Sound';

/**
 * 一道门的铁闸状态。两道门（东门内门 4980 / 瓮城外门 5320）各占一份，
 * 共用同一套缓动与同一张栅身素材 —— 开闭的语言必须一致，
 * 否则一道门是「平滑升闸」、另一道是「啪一下换整张图」，看着就是两处门不是一套城。
 */
interface GateLiftState {
	node: Node.Type;
	draw: DrawNode.Type;
	/** 门中心 x（世界坐标），缓动与装机都以此为准 */
	x: number;
	/** 0 = 落闸，1 = 提闸 */
	target: number;
	/** 当前插值位置 */
	lift: number;
	prev: number;
	/** 程序化铁栅只建一次，避免每次刷新叠一层 */
	built: boolean;
}

interface ScavengeDrop {
	x: number;
	kind: 'SALT' | 'WOOD';
	collected: boolean;
	node: Node.Type;
}

interface PendingSpawn {
	enemyType: EnemyType;
	triggerTime: number;
	side: 'W' | 'E';
}

/** 工地可视化：脚手架（随工期长高）+ 进度条 + 抡锤动画 + 竣工拆架 */
interface ProjectView {
	p: BuildProject;
	node: Node.Type;
	bar: DrawNode.Type;
	label: Label.Type;
	hammer: Sprite.Type | undefined;
	/** 脚手架本体（程序化木架，每帧重画） */
	scaffold: DrawNode.Type;
	/** 脚手架外框：anchor 锁左下角，size.height 恒等于当前架高（探针就量这个数） */
	scaffoldBox: Node.Type;
	/** 拆架计时：< 0 = 还在施工；>= 0 = 竣工后正在拆架 */
	teardown: number;
	/** 这项工程的落架高度（SCAFFOLD.maxHeight[kind]） */
	maxHeight: number;
}

interface FloatingText {
	label: Label.Type;
	timer: number;
}

/** 工具掉落物对应的美术 id（缺素材时回退到方块） */
const TOOL_ART: Partial<Record<VillagerRole, string>> = {
	FARMER: 'tool_hoe',
	SALT_WORKER: 'tool_shovel',
	BUILDER: 'tool_hammer',
	MILITIA: 'tool_spear',
	KUNG_FU: 'tool_manual',
	ARCHER: 'tool_bow',
};

/** 场上还活着的倭寇大将（给 HUD 显示血条用）。 */
const findBoss = (list: Enemy[]): Enemy | undefined => {
	for (const e of list) {
		if (!e.dead && e.type === 'BOSS') return e;
	}
	return undefined;
};

// ---------------- 击杀结算：经验 / 等级 / 肉鸽欠账 ----------------
// ⚠ 全项目只有这一处给经验。要加第二处，就得先想清楚「一具尸体给几次」。

/** 一次击杀的结算结果（主循环据此决定特效与弹面，探据此对账） */
export interface KillReward {
	/** 实际入账的经验（等级封顶后为 0 —— 那时 addXp 根本不累积） */
	xp: number;
	/** 本次触发的升级次数（0 = 只是攒经验） */
	levels: number;
	/** 饮血止渴：本次给主角补的气血 */
	heal: number;
	/** 缴获赃银：本次入裤的白银 */
	silver: number;
}

/**
 * 已结算过击杀之功的贼兵台账 —— 防双重计数的唯一凭据。
 * 主循环每帧都会扫到同一具尸体（倒地动画那 0.7s 里它一直在 enemies 里），
 * 没有这张台账就是「一具尸体给四十次经验」。
 */
const settledKills: Enemy[] = [];

const settledBefore = (enemy: Enemy): boolean => {
	for (let i = 0; i < settledKills.length; i++) {
		if (settledKills[i] === enemy) return true;
	}
	return false;
};

/** 清击杀台账：新场景开场、以及场上一个贼兵都不剩时调用（免得跨局认旧账） */
export function clearKillLedger(): void {
	settledKills.length = 0;
}

/** 台账里记着几具已入账的尸体（只给探针看，游戏逻辑不读） */
export function killLedgerSize(): number {
	return settledKills.length;
}

/**
 * 击杀经验口径：敌手 maxHp × PLAYER_XP.xpPerHp，不写死三个数。
 * ⚠ 取整方向必须与 GameConfig.PLAYER_XP 注释里的「现行」对齐：斥候 90→11、精锐 210→25、
 *   统领 780→94 —— 那是**四舍五入**（90 × 0.12 = 10.8 → 11）；用 floor 会得 10/25/93，
 *   与契约的书面数字差一格。tools/_probe_rogue.lua 的 A0 段有漂移哨兵盯着这三个数。
 */
export function killXpOf(maxHp: number): number {
	return Math.round(maxHp * GameConfig.PLAYER_XP.xpPerHp);
}

/**
 * 一名贼兵死亡的确证结算 —— 全项目唯一给经验的地方。
 *
 * 三条口径都写在 GameConfig.PLAYER_XP 的注释里，这里只是执行，不另立一套：
 *   1) 逃走的（escaped）不是战功，一律 0 经验；
 *   2) 谁杀的不管 —— Enemy 不追踪伤害来源，主角拳脚 / 族丁 / 炮台 / 弓手同样入账，
 *      硬做「最后一击归属」会牵动所有战斗结算，而守城本该算集体功劳；
 *   3) 同一具尸体只认一次（台账兜住主循环每帧重扫）。
 * healOnKill / silverOnKill 这两个旋钮也只在这里结算，Player.ts 不做。
 *
 * 只做「数值账」：特效、飘字与三选一弹面归调用方（主循环）。这样探针不必开场景就能
 * 正面裁决 A 段（单点结算），而不是拿节点树间接推断。
 */
export function settleEnemyDeath(enemy: Enemy, player: Player): KillReward {
	const empty: KillReward = { xp: 0, levels: 0, heal: 0, silver: 0 };
	if (enemy.escaped || !enemy.dead) return empty;
	if (settledBefore(enemy)) return empty;
	settledKills.push(enemy);

	const gs = GameState.instance;
	// 封顶与否必须在 addXp 之前判：到顶时 addXp 直接吞掉这笔（不存尾数），
	// 返回的 xp 照实报 0，免得调用方白放一次升级特效。
	const atCap = gs.playerLevel >= GameConfig.PLAYER_XP.maxLevel;
	const xp = killXpOf(enemy.maxHp);
	const levels = gs.addXp(xp);

	const heal = gs.rogueAdd('healOnKill');
	if (heal > 0) player.heal(heal); // 倒地中 heal 自己会忽略
	const silver = gs.rogueAdd('silverOnKill');
	if (silver > 0) gs.addSilver(silver);

	return { xp: atCap ? 0 : xp, levels, heal, silver };
}

/**
 * 运行时探针出口（tools/_probe_rogue.lua 用）。
 *
 * 为什么要有这一层：GameScene 的 waitingRogueModal / hud / player / enemies 全是闭包局部量，
 * 模块外面读不到；而「弹窗有没有真的闸住模拟」「保险有没有真的把面关掉」是致命级验收，
 * 不能靠肉眼，也不能只拿 dayTimer 的变化间接推断。
 * ⚠ 只做镜像与受控引用：游戏逻辑一律读闭包局部量，别让这个对象变成第二份真相。
 */
export const RogueProbe = {
	/** 当前是否有 GameScene 在册（新场景开场时置 true） */
	live: false,
	/** 两道闸门的镜像（真值仍是闭包局部量 waitingRogueModal / waitingVictoryModal） */
	rogueGate: false,
	victoryGate: false,
	hud: undefined as HudLayer | undefined,
	player: undefined as Player | undefined,
	enemies: undefined as Enemy[] | undefined,
	/** 受控开关：探针用它把弹面立起来 / 收回去，不必伪造一次真升级 */
	openRogue: undefined as (() => void) | undefined,
	closeRogue: undefined as (() => void) | undefined,
};

function drawRect(
	draw: DrawNode.Type,
	x: number,
	y: number,
	w: number,
	h: number,
	fillColor: number,
	borderColor?: number
): void {
	const verts = [Vec2(x, y), Vec2(x + w, y), Vec2(x + w, y + h), Vec2(x, y + h)];
	if (borderColor !== undefined) {
		draw.drawPolygon(verts, Color(fillColor), 1.5, Color(borderColor));
	} else {
		draw.drawPolygon(verts, Color(fillColor));
	}
}

/**
 * 核心横版战场场景
 */
export function GameScene(): Node.Type {
	const scene = Node();
	const gs = GameState.instance;

	// 1. 天空背景层（随昼夜变化）
	const skyDraw = DrawNode();
	scene.addChild(skyDraw);

	// 天空贴图：白天 / 黄昏 / 夜晚三张，按状态切换（缺素材时退回纯色天空）
	// 用 artCover 等比铺满：窗口宽高比与素材不一致时只裁边不拉伸，镜头拉近后云山不被压扁
	const skyArts: Array<{ id: string; sprite: Sprite.Type | undefined }> = [
		{ id: 'sky_day', sprite: artCover('sky_day', Screen.width, Screen.height) },
		{ id: 'sky_dusk', sprite: artCover('sky_dusk', Screen.width, Screen.height) },
		{ id: 'sky_night', sprite: artCover('sky_night', Screen.width, Screen.height) },
	];
	for (const item of skyArts) {
		if (item.sprite === undefined) continue;
		item.sprite.visible = false;
		scene.addChild(item.sprite);
	}

	// 2. 三层视差容器：远景 / 中景 / 主战场
	const farLayer = Node();
	const midLayer = Node();
	const worldLayer = Node();
	scene.addChild(farLayer);
	scene.addChild(midLayer);
	scene.addChild(worldLayer);

	// 战争迷雾（建在 worldLayer 内部、地标之后、角色之前：雾盖地不盖人）
	// 详见下方「战争迷雾」段：只有主角王叔杲能探路，族丁在雾里依然可见。

	// 新地图分区（一切布局都从配置推导，改坐标只需改 GameConfig）
	const LM = GameConfig.MAP_LANDMARKS;
	const westSeaEnd = LM.WEST_COAST.x; // 西岸：以西是海
	const eastSeaStart = LM.EAST_COAST.x; // 东岸：以东是海
	const cityMinX = LM.INNER_GATE.x + 60; // 堡内石板路（西起）
	const cityMaxX = LM.EAST_GATE.x - 60; // 堡内石板路（东止）

	// 远景：海天一线（西面的大罗山已撤，改为开阔海面与东西两头的倭船帆影）
	const farDraw = DrawNode();
	drawRect(farDraw, 0, GameConfig.GROUND_Y, GameConfig.MAP_WIDTH, 120, 0x332d3748);
	for (const jx of [430, 1060, 6800, 7280]) {
		farDraw.drawPolygon(
			[
				Vec2(jx - 26, GameConfig.GROUND_Y + 150),
				Vec2(jx + 26, GameConfig.GROUND_Y + 150),
				Vec2(jx + 14, GameConfig.GROUND_Y + 176),
				Vec2(jx - 14, GameConfig.GROUND_Y + 176),
			],
			Color(0x992c3e50)
		);
		farDraw.drawPolygon(
			[
				Vec2(jx, GameConfig.GROUND_Y + 150),
				Vec2(jx, GameConfig.GROUND_Y + 212),
				Vec2(jx + 22, GameConfig.GROUND_Y + 150),
			],
			Color(0x992c3e50)
		);
	}
	farLayer.addChild(farDraw);

	// 远景剪影贴图：横向平铺盖满整张大地图，隔块镜像以缓解重复感
	if (artAt(farLayer, 'horizon', 0, GameConfig.GROUND_Y) !== undefined) {
		farDraw.clear();
		for (let i = 1; i * 1280 < GameConfig.MAP_WIDTH + 1280; i++) {
			const flip = i % 2 === 1;
			const tile = artAt(farLayer, 'horizon', i * 1280 + (flip ? 1280 : 0), GameConfig.GROUND_Y);
			if (tile !== undefined && flip) tile.scaleX = -1;
		}
	}

	// 远景主峰：大帽山。horizon 是 1280 宽的无缝带、靠镜像平铺压重复感，而主峰「只有一座」才立得住，
	// 所以不平铺、只摆一次，给整条海岸线一个可辨认的地理锚（堡后抬头就认得出自己在哪一面）。
	// 落位一律从配置反推，不留魔法数：
	//   峰心 x = 堡内地标两道门的中间量（内城水门 INNER_GATE ↔ 东门内门 EAST_GATE 的中点），
	//   底沿 y = GROUND_Y，与 horizon / mid_houses 共用同一条基线；
	//   'daluo_mountain' 登记的是 ax:0, ay:0 ⇒ artAt 的 (x, y) 就是显示矩形的左下角，
	//   所以要减掉半个显示宽；显示宽/高走 artSize 实测（Assets.ts 改 w 会自动跟上）。
	// 160×380 的宽高比 ⇒ 显示高 380 ⇒ 峰顶世界 y = 484：露在屋影顶 264 之上、雾带顶
	// FOG_TOP(524) 之下。画序上它在 horizon 之后（同层后加者在前，不会被地平线剪影盖掉），
	// 而整层 farLayer 又早于 midLayer 加入场景 ⇒ 主峰永远在屋影背后。
	// 以上全部由一次性回归探针 tools/_probe_bgmountain.lua 用实测数字裁决，不靠观感。
	const peakSize = artSize('daluo_mountain');
	if (peakSize !== undefined) {
		const peakCenterX = (LM.INNER_GATE.x + LM.EAST_GATE.x) / 2;
		const peakNode = artAt(farLayer, 'daluo_mountain', peakCenterX - peakSize.width / 2, GameConfig.GROUND_Y);
		// tag 是给探针用的锚点（活场景里按字符串找节点，不做引用比较）；不参与任何玩法
		if (peakNode !== undefined) peakNode.tag = 'bg_daluo_peak';
	}

	// 中景：堡内河浃、屋舍远影
	const midDraw = DrawNode();
	for (let x = cityMinX; x < cityMaxX; x += 240) {
		drawRect(midDraw, x, GameConfig.GROUND_Y, 110, 75, 0x883b4a59);
		drawRect(midDraw, x - 8, GameConfig.GROUND_Y + 75, 126, 22, 0x882d3748);
	}
	midLayer.addChild(midDraw);

	// 中景贴图：堡内村舍屋影，横向平铺盖住程序化色块
	if (artAt(midLayer, 'mid_houses', 0, GameConfig.GROUND_Y) !== undefined) {
		for (let i = 1; i * 1280 < GameConfig.MAP_WIDTH; i++) {
			artAt(midLayer, 'mid_houses', i * 1280, GameConfig.GROUND_Y);
		}
		midDraw.clear();
	}

	// 主战场地面与地标建筑
	// 地平线以上是陆地（人站的地方）；地平线以下先露一小条地面断面（岸），
	// 再往下整片是前景水面，水里映着上面的城。
	// 【修】水面以前是从地平线往上画的 —— 等于把一层深蓝涂在天空和城区背后
	// （所以看起来“建筑背后一片纯深蓝”），而且倒影只能挂在泥土层上。
	// 现在水面线压到地平线以下，水与倒影都在下方，地面断面只剩一条薄岸。
	const SHORE_H = GameConfig.WATER.SHORE_BAND; // 地面断面高度（走人的那条地）
	const WATER_TOP = GameConfig.GROUND_Y; // 地平线（人物落脚线）
	const WATER_LINE = WATER_TOP - SHORE_H; // 前景水面上沿：倒影从这里往下翻
	const WATER_BOTTOM = -240; // 水一直画到屏幕外，滚动时不留缝
	const WATER_H = WATER_LINE - WATER_BOTTOM;
	const WATER_SPAN = WATER_LINE - Math.max(0, WATER_BOTTOM); // 屏幕里看得见的那一段
	const SHORE_Y = WATER_LINE;
	const groundDraw = DrawNode();
	// 地面断面：贴着地平线的一大条，下面会被水面盖掉，所以要用实色打底，
	// 否则贴图接缝处会直接露出空底（就是那个“地底白洞”）。
	drawRect(groundDraw, 0, SHORE_Y, GameConfig.MAP_WIDTH, SHORE_H, 0xff3b3026);
	// 两头入海、中间堡城：西岸以西是海，西岸~内城水门是滩涂，
	// 内城水门~东门之间是堡内石板路，东门~东岸又是滩涂，东岸以东复为海。
	drawRect(groundDraw, 0, SHORE_Y, westSeaEnd, SHORE_H, 0xff1e4e79);
	drawRect(groundDraw, eastSeaStart, SHORE_Y, GameConfig.MAP_WIDTH - eastSeaStart, SHORE_H, 0xff1e4e79);
	drawRect(groundDraw, westSeaEnd, GameConfig.GROUND_Y - 14, cityMinX - westSeaEnd, 14, 0xffb79f78);
	drawRect(groundDraw, cityMaxX, GameConfig.GROUND_Y - 14, eastSeaStart - cityMaxX, 14, 0xffb79f78);
	drawRect(groundDraw, cityMinX, GameConfig.GROUND_Y - 14, cityMaxX - cityMinX, 14, 0xff718096);
	worldLayer.addChild(groundDraw);

	// 地面 / 滩涂贴图：横向平铺（有素材时盖住程序化地面）
	// 同一张 640 宽的图铺满 7600 像素的地图，一眼就能看出「一格一格」。
	// 主角脚下标记环（放在村民之后，不会被别人遮住）
	const playerMarkDraw = DrawNode();
	worldLayer.addChild(playerMarkDraw);

	// 三招打散重复感：① 有变体图就轮换；② 隔块水平镜像；③ 每块 ±2 像素微抖。
	// 最后再撒一层地物碎屑（石块/草簇/贝壳），把等距的节拍彻底打乱。
	const groundArtNode = Node();
	worldLayer.addChild(groundArtNode);
	const GROUND_TILE = 640;
	const GROUND_TILE_ART_H = 160; // 地面贴图原生高度；底部那一截会被水面盖掉
	// 固定种子伪随机：同一局每次重绘结果一致（不会闪），但相邻两块取法不同
	const groundRand = (n: number): number => {
		const v = Math.sin(n * 127.1 + 311.7) * 43758.5453;
		return v - Math.floor(v);
	};
	if (artReady('ground_beach')) {
		let tileIndex = 0;
		// 一整条从头铺到尾，按「块中心」落在哪个区选滩涂/堡内石板。
		// 之前分三段各铺一次，段尾总会多出半块压到下一段上，接缝处就是一道垂直断层。
		for (let x = 0; x < GameConfig.MAP_WIDTH; x += GROUND_TILE) {
			const mid = x + GROUND_TILE / 2;
			const inCity = mid >= cityMinX && mid <= cityMaxX;
			const want = inCity ? 'ground_city' : 'ground_beach';
			const variants = inCity ? ['ground_city_b'] : ['ground_beach_b', 'ground_beach_c'];
			const pick = variants[Math.floor(groundRand(tileIndex * 3.7) * variants.length)];
			const id =
				pick !== undefined && artReady(pick) ? pick : artReady(want) ? want : 'ground_beach';
			// 一块正好占满 [x, x+640]：不加 y 抖动、也不做镜像翻转。
			// 镜像那套（scaleX=-1 再把 x 挪一格）在左下角锚点下会把图案甩到隔壁格，
			// 结果就是「原格空成白洞 + 隔壁双叠两张」。重复感交给变体图和碎屑层。
			artAt(groundArtNode, id, x, GameConfig.GROUND_Y - GROUND_TILE_ART_H);
			tileIndex++;
		}
		groundDraw.clear();
		// 两头海面重新盖回（铺贴图时不能让滩涂越界到海里）
		const seaDraw = DrawNode();
		drawRect(seaDraw, 0, SHORE_Y, westSeaEnd, SHORE_H, 0xff1e4e79);
		drawRect(seaDraw, eastSeaStart, SHORE_Y, GameConfig.MAP_WIDTH - eastSeaStart, SHORE_H, 0xff1e4e79);
		worldLayer.addChild(seaDraw);

		// 地物碎屑层：按种子撒在滩涂与堡内地面上，压掉贴图的等距节拍
		// 每件碎屑是一张独立小图（石块 / 草簇 / 贝壳 / 木屑），随机挑、随机缩放与透明度。
		const decalIds = [
			'ground_decal_01',
			'ground_decal_02',
			'ground_decal_03',
			'ground_decal_04',
			'ground_decal_05',
			'ground_decal_06',
		].filter((id) => artReady(id));
		if (decalIds.length > 0) {
			const decalNode = Node();
			worldLayer.addChild(decalNode);
			for (let i = 0; i < Math.floor(GameConfig.MAP_WIDTH / 110); i++) {
				const dx = 40 + groundRand(i * 1.7) * (GameConfig.MAP_WIDTH - 80);
				if (dx < westSeaEnd || dx > eastSeaStart) continue;
				// 只贴在地平线附近，别飘到天上去
				// 只贴在地平线往上这一小片岸带上（再往下就是水面了）
				const dy = GameConfig.GROUND_Y - 3 - groundRand(i * 2.9) * 18;
				const pick = decalIds[Math.floor(groundRand(i * 3.3) * decalIds.length)];
				const node = pick !== undefined ? artAt(decalNode, pick, dx, dy) : undefined;
				if (node === undefined) continue;
				// 每处随机镜像 + 随机缩放 + 随机透明度，看上去就不是同一张图
				const flip = groundRand(i * 4.1) < 0.5 ? -1 : 1;
				node.scaleX = flip * (0.7 + groundRand(i * 6.7) * 0.7);
				node.opacity = 0.45 + groundRand(i * 8.3) * 0.55;
			}
		}
	}

	// ---- 城前水面：地平线以下全是水，水里映着上面的城 ----
	// 只画可视区域那一段（横跨整张地图的渐变会很浪费）
	const waterDraw = DrawNode();
	worldLayer.addChild(waterDraw);
	const rippleDraw = DrawNode();
	worldLayer.addChild(rippleDraw);
	// 碎光层：水面零零星星的反光，一闪一闪
	const glintDraw = DrawNode();
	worldLayer.addChild(glintDraw);
	// 所有倒影挂点：每帧轻微摆一下 scaleX，水面才有「晃」的感觉
	const mirrorNodes: Node.Type[] = [];
	let waterClock = 0;

	/** 水位渐变：贴地平线处亮（远水反天光），越靠画面底部越深 */
	const paintWater = (left: number, width: number) => {
		waterDraw.clear();
		const deep = GameConfig.WATER.COLOR_DEEP;
		const top = GameConfig.WATER.COLOR_TOP;
		const steps = 12;
		for (let i = 0; i < steps; i++) {
			// 贴水面处取 top（远水反天光），越靠画面底部越深
			const t = i / (steps - 1);
			// 水在慢慢起伏：整片水色随时间和深度轻微呼吸，不是一张死渐变
			const swell = 1 + Math.sin(waterClock * 0.9 - t * 3.4) * GameConfig.WATER.SWELL;
			const r = Math.round((((top >>> 16) & 0xff) * (1 - t) + ((deep >>> 16) & 0xff) * t) * swell);
			const g = Math.round((((top >>> 8) & 0xff) * (1 - t) + ((deep >>> 8) & 0xff) * t) * swell);
			const b = Math.round(((top & 0xff) * (1 - t) + (deep & 0xff) * t) * swell);
			const col =
				0xff000000 |
				(Math.min(255, r) << 16) |
				(Math.min(255, g) << 8) |
				Math.min(255, b);
			const hStep = WATER_H / steps + 1;
			// 从水面线往下铺：i=0 贴水面（最亮），越往下越深
			drawRect(waterDraw, left, WATER_LINE - (WATER_H * (i + 1)) / steps, width, hStep, col);
		}
	};

	/** 波纹：几道横贯水面的亮线，跟着镜头只画可视区，缓慢漂移 */
	const tickWater = (dt: number) => {
		waterClock += dt;
		const left = cameraX - Screen.width / 2 - 60;
		const width = Screen.width + 120;
		paintWater(left, width);
		rippleDraw.clear();
		const n = GameConfig.WATER.RIPPLE_COUNT;
		for (let i = 0; i < n; i++) {
			const seed = groundRand(i * 3.3 + 1.1);
			const y = WATER_LINE - 5 - seed * (WATER_SPAN - 14);
			const len = width * (0.14 + groundRand(i * 7.7) * 0.42);
			const speed = 5 + groundRand(i * 2.1) * 8;
			const drift = ((waterClock * speed + seed * 1000) % (width + 320)) - 160;
			const alpha = 0x28 + Math.floor(groundRand(i * 5.5) * 0x34);
			drawRect(rippleDraw, left + drift, y, len, 2, (alpha << 24) | 0xdfefff);
			// 每道波纹底下再压一条更暗的，看着像水面的褶皱
			drawRect(rippleDraw, left + drift + 6, y + 2, len * 0.7, 1, ((alpha >>> 1) << 24) | 0x9fc0e8);
		}
		// 水岸亮边：贴着地平线的一条浅水反光，随水波轻微呼吸
		const shoreA = 0x30 + Math.floor((Math.sin(waterClock * 1.2) * 0.5 + 0.5) * 0x26);
		drawRect(rippleDraw, left, WATER_LINE - 2, width, 2, (shoreA << 24) | 0xffffff);
		drawRect(rippleDraw, left, WATER_LINE - 4, width, 1, (Math.floor(shoreA * 0.6) << 24) | 0xcfe8ff);
		// 碎光：位置/周期各不相同，淡入淡出地闪
		glintDraw.clear();
		const gn = GameConfig.WATER.GLINT_COUNT;
		for (let i = 0; i < gn; i++) {
			const ph = groundRand(i * 13.7);
			const cycle = 1.6 + ph * 2.8;
			const t = ((waterClock / cycle + ph) % 1 + 1) % 1;
			if (t > 0.36) continue; // 只在一小段周期里亮，才有「闪」的感觉
			const fade = Math.sin((t / 0.36) * Math.PI);
			const gx =
				left + 40 + groundRand(i * 2.3) * (width - 80) + Math.sin(waterClock * 0.6 + i) * 9;
			const gy = WATER_LINE - 8 - groundRand(i * 4.9) * (WATER_SPAN - 18);
			const gw = 4 + Math.floor(groundRand(i * 6.1) * 9);
			const ga = Math.floor(0x30 + fade * 0x82);
			drawRect(glintDraw, gx, gy, gw, 3, (ga << 24) | 0xf2f8ff);
		}
		// 倒影微摆：每个倒影左右各晃一点，看着就像水里在动
		for (let i = 0; i < mirrorNodes.length; i++) {
			const m = mirrorNodes[i];
			if (m === undefined) continue;
			m.scaleX = 1 + Math.sin(waterClock * 0.7 + i * 1.7) * 0.03;
		}
	};

	/**
	 * 倒影挂点：挂在源挂点底下，绕水面线上下翻一格。
	 * 因为是子节点，源挂点一动倒影自动跟着跑，不需要每帧同步坐标。
	 */
	const reflectOf = (parent: Node.Type): Node.Type => {
		const found = parent.getChildByTag('refl');
		if (found !== undefined) return found;
		const n = Node();
		n.tag = 'refl';
		mirrorNodes.push(n);
		// 源挂点原点在地平线上，水面线在地平线以下一格岸带：
		// 倒影从水面线往下翻，不会叠到上面那条地面断面上。
		n.y = -SHORE_H;
		n.scaleY = -GameConfig.WATER.REFLECT_SQUASH;
		n.opacity = GameConfig.WATER.REFLECT_OPACITY;
		parent.addChild(n);
		return n;
	};

	// 连续永昌堡城墙段（摆在静态地标之前作为背景主城墙：东西端头收柱 + 无缝墙段平铺）
	const cityWallNode = Node();
	worldLayer.addChild(cityWallNode);
	artAt(cityWallNode, 'lm_wall_end_w', cityMinX, GameConfig.GROUND_Y);
	artAt(cityWallNode, 'lm_wall_end_e', cityMaxX, GameConfig.GROUND_Y);
	const wallStart = cityMinX + 140;
	const wallEnd = cityMaxX - 140;
	const wallSegW = 640;
	for (let wx = wallStart; wx < wallEnd; wx += wallSegW) {
		const clampedX = wx + wallSegW > wallEnd ? Math.max(wallStart, wallEnd - wallSegW) : wx;
		artAt(cityWallNode, 'lm_wall_segment', clampedX, GameConfig.GROUND_Y);
		if (wx + wallSegW >= wallEnd) break;
	}
	// 瓮城口袋区围合墙身（连接东门内门 4980 与外门 5320）
	artAt(cityWallNode, 'lm_barbican_wall', LM.EAST_GATE.x, GameConfig.GROUND_Y);

	// 绘制静态地标（宗祠、水田、盐课司、主城墙、东西滩头）
	// 每级一块模型：升级后换的是「另一座楼」，不是同一个方块改数字。
	const landmarkDraw = DrawNode();
	worldLayer.addChild(landmarkDraw);
	const landmarkIds = Object.keys(GameConfig.MAP_LANDMARKS) as LandmarkId[];

	/** 地标 → 当前等级/状态对应的模型 id */
	const landmarkArtId = (id: LandmarkId): string => {
		if (id === 'ANCESTRAL_HALL') {
			const lv = gs.ancestralHallLevel;
			return lv <= 1 ? 'lm_ANCESTRAL_HALL' : `lm_ANCESTRAL_HALL_lv${lv}`;
		}
		if (id === 'INNER_GATE') {
			if (gs.innerGateHp <= 0) return 'lm_INNER_GATE_broken';
			const lv = gs.innerGateLevel;
			return lv <= 1 ? 'lm_INNER_GATE' : `lm_INNER_GATE_lv${lv}`;
		}
		if (id === 'EAST_GATE') {
			if (gs.eastGateHp <= 0) return 'lm_EAST_GATE_broken';
			// 开闭不换图：门楼本体一动就割裂（lv2/lv3 换 open 图会跳回 lv1 体积，
			// 实测高 -60.7 / 宽 +24 单位），开启态一律由闸门升降表达（见 equipPortcullis）。
			const lv = gs.eastGateLevel;
			return lv <= 1 ? 'lm_EAST_GATE' : `lm_EAST_GATE_lv${lv}`;
		}
		if (id === 'EAST_OUTER_GATE') {
			if (gs.outerGateHp <= 0) return 'lm_EAST_OUTER_GATE_broken';
			// 同上：外门也有自己的铁闸，两道门说同一种话
			const lv = gs.outerGateLevel;
			return lv <= 1 ? 'lm_EAST_OUTER_GATE' : `lm_EAST_OUTER_GATE_lv${lv}`;
		}
		if (id === 'WEST_PIER' || id === 'EAST_PIER') {
			const side = id === 'WEST_PIER' ? 'W' : 'E';
			if (!gs.pierAlive(side)) return `lm_pier_${side}_broken`;
			// 打到一半就换半毁素材，不用等它整座断掉
			const hp = gs.pierHpOf(side);
			if (hp * 2 <= gs.pierMaxHp) return `lm_pier_${side}_damaged`;
			return `lm_pier_${side}`;
		}
		if (id === 'WEST_COAST' || id === 'EAST_COAST') return 'lm_coast';
		const lmCfg = GameConfig.MAP_LANDMARKS[id];
		if (lmCfg.reclaimable === 'PADDY') return `lm_paddy_lv${gs.landLevelOf(id)}`;
		if (lmCfg.reclaimable === 'SALT') return `lm_saltflat_lv${gs.landLevelOf(id)}`;
		return `lm_${id}`;
	};

	const landmarkArtNodes: Partial<Record<LandmarkId, Node.Type>> = {};
	const landmarkArtRow: LandmarkId[] = [];
	for (const id of landmarkIds) {
		const lm = GameConfig.MAP_LANDMARKS[id];
		// 东门 / 内城水门 / 宗祠另用动态挂点（换门、换顶、破损态）
		if (id !== 'EAST_GATE' && id !== 'INNER_GATE' && id !== 'ANCESTRAL_HALL') {
			const holder = Node();
			holder.x = lm.x;
			holder.y = GameConfig.GROUND_Y;
			worldLayer.addChild(holder);
			landmarkArtNodes[id] = holder;
			landmarkArtRow.push(id);
		}
		const lbl = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		lbl.text = `${lm.name}\n(${lm.subtitle})`;
		lbl.x = lm.x;
		lbl.y = GameConfig.GROUND_Y + lm.height + 26;
		lbl.color = Color(0xfffefcbf);
		worldLayer.addChild(lbl);
	}

	/** 按当前等级/状态重刷静态地标模型（缺图时回退色块） */
	const refreshLandmarkArt = () => {
		landmarkDraw.clear();
		for (const id of landmarkArtRow) {
			const holder = landmarkArtNodes[id];
			if (holder === undefined) continue;
			const lm = GameConfig.MAP_LANDMARKS[id];
			if (artInto(holder, landmarkArtId(id), reflectOf(holder)) === undefined) {
				drawRect(
					landmarkDraw,
					lm.x - lm.width / 2,
					GameConfig.GROUND_Y,
					lm.width,
					lm.height,
					lm.color,
					0xff1a202c
				);
			}
		}
	};
	refreshLandmarkArt();

	// ---- 民居：人口之源（等级决定住得下多少人）----
	// 与地标同层，但必须在村民之前创建，否则屋子会盖在人头上。
	const houseDraw = DrawNode();
	worldLayer.addChild(houseDraw);
	const houseArtNodes: Node.Type[] = [];
	for (let i = 0; i < gs.houses.length; i++) {
		const n = Node();
		worldLayer.addChild(n);
		houseArtNodes.push(n);
	}

	/** 按等级重画民居；有美术就换贴图，缺美术时用色块（空地只画地基） */
	const houseLabels: Label.Type[] = [];
	const refreshHouses = () => {
		houseDraw.clear();
		for (let i = 0; i < gs.houses.length; i++) {
			const h = gs.houses[i];
			const node = houseArtNodes[i];
			if (node === undefined) continue;
			node.x = h.x;
			node.y = GameConfig.GROUND_Y;
			const artId = h.level <= 0 ? 'lm_house_plot' : `lm_house_lv${h.level}`;
			if (artInto(node, artId, reflectOf(node)) !== undefined) continue; // 有贴图就不用画色块
			if (h.level <= 0) {
				// 空地：只画一圈地基，等玩家投银起造
				drawRect(houseDraw, h.x - 40, GameConfig.GROUND_Y - 3, 80, 6, 0xff3b4a59, 0xffe2e8f0);
				continue;
			}
			const w = 64 + h.level * 16;
			const hh = 42 + h.level * 12;
			const wall = 0xffcbd5e0;
			const roof = h.level >= 3 ? 0xff7b341e : (h.level >= 2 ? 0xff9c4221 : 0xff4a5568);
			drawRect(houseDraw, h.x - w / 2, GameConfig.GROUND_Y, w, hh, wall, 0xff2d3748);
			drawRect(houseDraw, h.x - w / 2 - 7, GameConfig.GROUND_Y + hh, w + 14, 13, roof, 0xff1a202c);
			drawRect(houseDraw, h.x - 10, GameConfig.GROUND_Y, 20, hh * 0.5, 0xff744210);
			// 房子升级时同步刷新挂牌
			const lbl = houseLabels[i];
			if (lbl !== undefined) {
				lbl.text =
					h.level <= 0
						? '民居遗址\n(投银起造)'
						: `民居 Lv.${h.level}\n(可住 ${
							h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL
						} 人)`;
			}
		}
	};
	for (let i = 0; i < gs.houses.length; i++) {
		const h = gs.houses[i];
		const lbl = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		lbl.text =
			h.level <= 0
				? '民居遗址\n(投银起造)'
				: `民居 Lv.${h.level}\n(可住 ${
					h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL
				} 人)`;
		lbl.x = h.x;
		lbl.y = GameConfig.GROUND_Y + 100;
		lbl.color = Color(0xfffefcbf);
		worldLayer.addChild(lbl);
		houseLabels.push(lbl);
	}
	refreshHouses();

	// 动态城门绘制（东门与内城水门）
	const gatesDraw = DrawNode();
	worldLayer.addChild(gatesDraw);

	// 城门 / 宗祠贴图挂点（有素材时替代方块；同一挂点按状态切换 id，不会重复创建）
	const gateArtNode = Node(); // 东门门楼：只换等级 / 破损，形状不随开闭变
	const innerGateArtNode = Node(); // 内城水门：完好 / 破损
	const shrineArtNode = Node(); // 王氏宗祠：1 级 / 2 级
	// 铁闸门：只有栅身沿门洞上下滑，门楼本体一动不动。
	// 旧做法是整座门楼往上跳 90px + 换一张 cropTop 图，所以看着很割裂；
	// 而 lv2/lv3 门楼换 open 图还会跳回 lv1 体积（实测高 -60.7 / 宽 +24 单位）。
	// 行程 74 故意小于栅身显示高 87.7：提到底仍留 14 单位停在门洞上沿，像真的收进了闸槽。
	// 提满 87.7 会让整副铁栅悬到门楼立面上面 —— 闸门是画在门楼之上的（无遮罩），
	// 那样就成了一块挂在墙皮上的铁板，比留一截在门洞里更割裂。
	const PORTCULLIS_TRAVEL = 74;

	/** smoothstep 缓动曲线：起落有重量感，插值位置与落位公式共用 */
	const liftEase = (t: number): number => t * t * (3 - 2 * t);

	const makeGateLift = (x: number): GateLiftState => {
		const node = Node();
		node.x = x;
		// 初始 y 必须落在地平线上：缓动只在 lift 变化时写 y，
		// 开局若是闭门态（lift 一直是 0）栅身就会埋在地下，门洞里看不见栅栏。
		node.y = GameConfig.GROUND_Y;
		return { node, draw: DrawNode(), x, target: 0, lift: 0, prev: 0, built: false };
	};
	// 东门内门与瓮城外门：同一张栅身、同一条行程、同一个缓动，只是各站各的门
	const innerLift = makeGateLift(GameConfig.MAP_LANDMARKS.EAST_GATE.x);
	const outerLift = makeGateLift(GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x);
	// 第三副铁闸：内城水门（西墙唯一的门）。与两道东门共用同一套栅身、行程与缓动，
	// 只是站在 2350 那道门上。水门升降的判据是 gs.innerGateOpen / gs.innerGateHp，
	// 见 refreshEnvironmentVisuals 末尾的 equipPortcullis。
	const waterLift = makeGateLift(GameConfig.MAP_LANDMARKS.INNER_GATE.x);

	/**
	 * 一道门的铁闸缓动。提到顶 / 落到底各响一次尘烟，落地那下更实。
	 */
	const tickLift = (g: GateLiftState, rawDt: number): void => {
		const dt = Math.min(rawDt, 0.05);
		const speed = 1.7; // 每秒推进的比例，约 0.6 秒走完全程
		const before = g.lift;
		if (g.lift < g.target) g.lift = Math.min(g.target, g.lift + speed * dt);
		else if (g.lift > g.target) g.lift = Math.max(g.target, g.lift - speed * dt);
		if (g.lift === before) return;
		g.node.x = g.x;
		g.node.y = GameConfig.GROUND_Y + liftEase(g.lift) * PORTCULLIS_TRAVEL;
		if (g.lift === 0 && g.prev > 0) {
			playFx(worldLayer, 'fx_arrow_hit', g.x, GameConfig.GROUND_Y + 10, 0.34, 0.6, 14);
		} else if (g.lift === 1 && g.prev < 1) {
			playFx(worldLayer, 'fx_arrow_hit', g.x, GameConfig.GROUND_Y + PORTCULLIS_TRAVEL + 10, 0.26, 0.4, 12);
		}
		g.prev = g.lift;
	};

	/**
	 * 给一道门装闸门：位置交给每帧的滑轨插值，这里只管素材与开关目标。
	 * 破损时直接把栅身摘掉 —— 门都毁了还挂一副完好的铁闸，比不换图更割裂。
	 */
	const equipPortcullis = (g: GateLiftState, alive: boolean, open: boolean): void => {
		g.node.x = g.x;
		g.target = alive && open ? 1 : 0;
		g.draw.clear();
		if (!alive) {
			g.lift = 1;
			g.prev = 1;
			g.node.visible = false;
			return;
		}
		g.node.y = GameConfig.GROUND_Y + liftEase(g.lift) * PORTCULLIS_TRAVEL;
		g.node.visible = true;
		if (artInto(g.node, 'gate_portcullis') === undefined && !g.built) {
			// 无素材时的程序化铁栅门（落在门洞口，向上提入楼内）
			for (let i = -2; i <= 2; i++) {
				drawRect(g.draw, i * 12 - 3, 0, 6, PORTCULLIS_TRAVEL, 0xff2d3748, 0xff718096);
			}
			drawRect(g.draw, -34, PORTCULLIS_TRAVEL - 4, 68, 8, 0xff4a5568, 0xff1a202c);
			g.node.addChild(g.draw);
			g.built = true;
		}
	};

	const tickGate = (rawDt: number): void => {
		tickLift(innerLift, rawDt);
		tickLift(outerLift, rawDt);
		tickLift(waterLift, rawDt);
	};
	worldLayer.addChild(innerGateArtNode);
	worldLayer.addChild(gateArtNode);
	worldLayer.addChild(innerLift.node);
	worldLayer.addChild(outerLift.node);
	worldLayer.addChild(waterLift.node);
	worldLayer.addChild(shrineArtNode);

	// 夜间火把光点
	const torchDraw = DrawNode();
	worldLayer.addChild(torchDraw);

	// 火把光晕贴图挂点
	const torchArtNode = Node();
	// 拆断的栈桥残片（浪里散落的断板）：单独一层，开夜/刷新时重画
	const pierDebrisNode = Node();
	worldLayer.addChild(pierDebrisNode);
	worldLayer.addChild(torchArtNode);

	// 点击地面移动交互层
	// 注意：Node 一旦设置了 size，子节点坐标就会以「size 盒子的左下角」为原点，
	// 而盒子左下角 = 节点位置 - size * anchor。默认 anchor 是 (0.5,0.5)，
	// 会把整层内容向左下平移半个 size，导致地面与地标全部移出画面。
	// 世界层的子节点本来就使用「世界坐标」，因此 anchor 必须为 (0,0)。
	worldLayer.anchor = Vec2(0, 0);
	worldLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height);
	worldLayer.touchEnabled = true;

	// 实体容器
	const tools: ToolDrop[] = [];
	const scavenges: ScavengeDrop[] = [];
	const villagers: Villager[] = [];
	// 城墙垛口是模块级的全局名额，而族丁列表是场景局部的：每次搭场景都得把上一局
	// （或上一次「重整旗鼓」）留下的占位清干净，否则旧族丁在新场景里永久占着垛口。
	clearWallPosts();
	// 击杀台账也是模块级的：不清就是在「重整旗鼓」之后拿上一局的尸体再认一次账
	clearKillLedger();
	const enemies: Enemy[] = [];
	const towers: DefenseTower[] = [];
	const floatingTexts: FloatingText[] = [];
	let nextToolId = 1;

	// ---------- 战争迷雾 ----------
	// 层级：在地标之后、塔与人之前 —— 雾遮住未探明的地，但族丁不会被雾吞掉。
	// 只有主角王叔杲走过去才算「探明」（参考《王国：新大陆》：君主一人开路）。
	const fogLayer = Node();
	fogLayer.anchor = Vec2(0, 0);
	worldLayer.addChild(fogLayer);
	const fogDraw = DrawNode();
	fogLayer.addChild(fogDraw);
	const FOG_TOP = GameConfig.GROUND_Y + 420;
	const fogArtNodes: Record<string, Node.Type> = {};
	for (const z of GameConfig.FOG_ZONES) {
		const fNode = Node();
		fNode.anchor = Vec2(0, 0);
		fogLayer.addChild(fNode);
		fogArtNodes[z.id] = fNode;
		for (let fx = z.x; fx < z.x + z.width; fx += 400) {
			const tileW = Math.min(400, z.x + z.width - fx);
			const sp = artStretch('fog_cloud', tileW, FOG_TOP);
			if (sp !== undefined) {
				sp.x = fx;
				sp.y = 0;
				sp.opacity = 0.72;
				fNode.addChild(sp);
			}
		}
	}
	const fogLabels: Record<string, Label.Type> = {};
	for (const z of GameConfig.FOG_ZONES) {
		const lbl = Label('sarasa-mono-sc-regular', 22) as Label.Type;
		lbl.text = `${z.name}\n未 探 明`;
		lbl.x = z.x + z.width / 2;
		lbl.y = GameConfig.GROUND_Y + 150;
		lbl.color = Color(0xff718096);
		fogLayer.addChild(lbl);
		fogLabels[z.id] = lbl;
	}
	const refreshFogVisuals = () => {
		fogDraw.clear();
		for (const z of GameConfig.FOG_ZONES) {
			const explored = gs.isExplored(z.id);
			const fn = fogArtNodes[z.id];
			if (fn !== undefined) fn.visible = !explored;
			const lbl = fogLabels[z.id];
			if (lbl !== undefined) lbl.visible = !explored;
			if (explored) continue;
			drawRect(fogDraw, z.x, 0, z.width, FOG_TOP, 0xdd0b1220);
		}
	};
	// 初始就点亮西滩到宗祠这一段：不然西边的敌台糊在雾里，开局就看不到自家防线
	for (const z of GameConfig.FOG_ZONES) {
		if (z.x <= GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x) gs.revealZone(z.id);
	}
	refreshFogVisuals();

	/** 主角行至未探明地界边线即揭开迷雾（其余族丁走进去不算，雾里也看得见他们） */
	const revealFogAround = (xs: number[]) => {
		let changed = false;
		const reach = GameConfig.FOG_REVEAL_RADIUS;
		for (const z of GameConfig.FOG_ZONES) {
			if (gs.isExplored(z.id)) continue;
			for (const x of xs) {
				if (x >= z.x - reach && x <= z.x + z.width + reach) {
					gs.revealZone(z.id);
					hud.showToast(`探明新地界：${z.name}`, 2.2);
					changed = true;
					break;
				}
			}
		}
		if (changed) refreshFogVisuals();
	};

	for (const ts of gs.towers) {
		const tower = new DefenseTower(ts);
		towers.push(tower);
		worldLayer.addChild(tower.node);
	}

	// ---- 滩头鹿砦（第十九轮：替代两座盐田炮台）----
	// 用户原话「外边的炮台可以改成什么陷阱之类的，路过减速掉血」。
	// 与地标同层（worldLayer）才吃得到镜头平移与缩放；开局即布设 —— 不占筑城工匠、
	// 不排工期（滩头等不起工期）。⚠ 它**不进 towers** ⇒ towerFocusAt 看不见它 ⇒
	// [E] 的焦点自动归还盐田地标（用户那句「盐场交互实际上是给炮台了」就此结案）。
	// ⚠ 先 clearTraps()：重开一局会再建一次 GameScene，不清就攒出第二份陷阱 ——
	// 同一座滩头叠两层减速带，探针的 trapCount() 账也会翻倍。
	const traps: Trap[] = [];
	clearTraps();
	for (const slot of GameConfig.TRAP.SLOTS) {
		const trap = new Trap(slot);
		traps.push(trap);
		worldLayer.addChild(trap.node);
	}

	const player = new Player();
	worldLayer.addChild(player.node);

	worldLayer.onTapEnded((touch) => {
		// 屏蔽 HUD 顶栏 / 底部操作条上的点击（那两个条是 UI 单位，需换算成世界单位）
		const topGuard = Screen.uiToWorld(70);
		const bottomGuard = Screen.uiToWorld(80);
		if (touch.location.y >= bottomGuard && touch.location.y <= Screen.height - topGuard) {
			player.moveTargetX = Math.max(40, Math.min(GameConfig.MAP_WIDTH - 40, touch.location.x));
		}
	});

	// 夜间半透明遮罩（位于世界之上、HUD 之下）
	const nightMaskDraw = DrawNode();
	scene.addChild(nightMaskDraw);

	// 夜幕贴图（叠在世界之上、HUD 之下）
	const nightMaskArt = artStretch('night_mask', Screen.width, Screen.height);
	if (nightMaskArt !== undefined) {
		nightMaskArt.visible = false;
		scene.addChild(nightMaskArt);
	}

	// 初始 3 名闲置族丁
	const spawnVillager = (x: number, role: VillagerRole = 'IDLE') => {
		const v = new Villager(x, role);
		villagers.push(v);
		worldLayer.addChild(v.node);
		playFx(worldLayer, 'fx_recruit', x, GameConfig.GROUND_Y + 60, 0.5, 0.3, 16);
	};
	// 开局两名闲散族丁就在宗祠前（新地图的城心是宗祠@2620，不再从西海那头起步）
	// ⚠ 从三名降到两名是第二十轮「开局只有一间民居」的**配套**改动，不是削弱：
	//   populationCount = villagers.length，而 maxPopulation = min(housingCapacity, foodCapacity)。
	//   一间 lv1 民居 = 2 位、INITIAL_FOOD 120 / FOOD_PER_PERSON 25 = 4 位 ⇒ 上限 2。
	//   白送三人就是**开局超编**（freeSlots = 2 - 3 = -1），招丁与添丁全被 if (gs.freeSlots <= 0)
	//   拦成一句「住不下了」：玩家既看不见原因，也拿不到他要的第一条引导链。
	//   现在两人一间房严丝合缝 —— 想添人就得先投 6 两起造第二间，这正是用户要的
	//   「先是一个房子，然后能造三个房子」的入口。探针 _probe_reloc 的宗祠招丁档
	//   就是被这条超编拦红的（本轮实跑 159 断言 / 3 FAIL 里的两条）。
	spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 120, 'IDLE');
	spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 60, 'IDLE');

	const addFloatingText = (text: string, x: number, y: number, color = 0xfff6e05e) => {
		const lbl = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		lbl.text = text;
		lbl.x = x;
		lbl.y = y;
		lbl.color = Color(color);
		worldLayer.addChild(lbl);
		floatingTexts.push({ label: lbl, timer: 1.2 });
	};

	const spawnTool = (x: number, role: VillagerRole) => {
		const cfg = GameConfig.ROLES[role];
		const tNode = Node();
		tNode.x = x;
		tNode.y = GameConfig.GROUND_Y;

		const artId = TOOL_ART[role];
		if (artId === undefined || artAt(tNode, artId, 0, 0) === undefined) {
			const d = DrawNode();
			drawRect(d, -10, 4, 20, 18, cfg.color, 0xffffffff);
			tNode.addChild(d);
		}

		const l = Label('sarasa-mono-sc-regular', 12) as Label.Type;
		l.text = cfg.toolName;
		l.y = 32;
		l.color = Color(0xffffffff);
		tNode.addChild(l);

		worldLayer.addChild(tNode);
		tools.push({ id: nextToolId++, x, role, claimed: false, node: tNode });
		gs.toolsCrafted++;
		playFx(worldLayer, 'fx_recruit', x, GameConfig.GROUND_Y + 60, 0.45, 0.25, 14);
	};

	const spawnScavenge = (x: number, kind: 'SALT' | 'WOOD') => {
		const sNode = Node();
		sNode.x = x;
		sNode.y = GameConfig.GROUND_Y;

		const scavengeArtId = kind === 'SALT' ? 'salvage_salt_bag' : 'salvage_driftwood';
		if (artAt(sNode, scavengeArtId, 0, 0) === undefined) {
			const d = DrawNode();
			drawRect(d, -12, 2, 24, 20, kind === 'SALT' ? 0xffe2e8f0 : 0xff9c6644, 0xff1a202c);
			sNode.addChild(d);
		}

		const l = Label('sarasa-mono-sc-regular', 12) as Label.Type;
		l.text = kind === 'SALT' ? '无主盐包' : '漂流木料';
		l.y = 32;
		l.color = Color(0xfffefcbf);
		sNode.addChild(l);

		worldLayer.addChild(sNode);
		scavenges.push({ x, kind, collected: false, node: sNode });
	};

	const spawnDailyScavenges = () => {
		// 清理旧的未拾取物资
		for (const s of scavenges) {
			if (!s.collected) s.node.removeFromParent();
		}
		scavenges.length = 0;

		// 城外拾荒带拉长：从东门外的盐田滩涂一直铺到海岸
		const count = GameConfig.SCAVENGE_COUNT_PER_DAY;
		const spanMin = GameConfig.OUTER_ZONE_MIN_X + 150;
		const spanMax = GameConfig.OUTER_ZONE_MAX_X - 150;
		for (let i = 0; i < count; i++) {
			const base = spanMin + ((spanMax - spanMin) * i) / Math.max(1, count - 1);
			const x = base + ((gs.day * 29 + i * 41) % 60);
			spawnScavenge(x, i % 2 === 0 ? 'SALT' : 'WOOD');
		}
	};
	spawnDailyScavenges();

	let spawnQueue: PendingSpawn[] = [];
	let nightElapsed = 0;
	let foodConsumeTimer = 0;
	let waitingVictoryModal = false;
	// 肉鸽三选一的闸。与胜利战报各归各的：两张面语义不同（一张是「歇息」，一张是「择修」），
	// 合并成一个闸就会出现「战报面立着时选卡回调把闸一起解了」这类串味；
	// 但入口判定一律收在 modalBlocking() 里，不散成六处 ||。
	let waitingRogueModal = false;

	/** 弹窗闸的统一收口：凡是「玩家能推动世界」的入口都先问这一句 */
	const modalBlocking = (): boolean => waitingVictoryModal || waitingRogueModal;

	/** 把两道闸的真值镜像到 RogueProbe（只给探针看，游戏逻辑不读它） */
	const syncRogueProbeGate = (): void => {
		RogueProbe.rogueGate = waitingRogueModal;
		RogueProbe.victoryGate = waitingVictoryModal;
	};
	// 黄昏未归警告：每昼夜只弹一次
	let curfewWarnedDay = 0;
	// 调试探针：默认关闭。开发时改成 true 可在引擎日志里看到每秒态势（PROBE ...）
	const DEBUG_PROBE = false;
	// 调试注入：默认关闭。打开后会塞满银粮、把两名负盐灶户丢到远滩涂，方便一次性观察夜猎
	const DEBUG_SEED = false;
	let probeTimer = 1.0;
	let probeSeeded = false;
	let cameraX = GameConfig.CAMERA_MIN_X;

	const refreshEnvironmentVisuals = () => {
		skyDraw.clear();
		nightMaskDraw.clear();
		torchDraw.clear();
		gatesDraw.clear();
		// 火把光晕用 artAt 直接创建，每次刷新前先清空，避免重复叠加
		torchArtNode.removeAllChildren();
		// 断桥残片同理：先清空再按「哪一侧断了」重画，保证拆完一直是断的样子
		pierDebrisNode.removeAllChildren();
		if (!gs.pierAlive('W')) paintPierWreck('W');
		if (!gs.pierAlive('E')) paintPierWreck('E');
		// 注意：城门 / 宗祠挂点用 artInto，靠节点 tag 判断是否已建过精灵，
		// 这里千万不能 removeAllChildren，否则 tag 还在、精灵没了，城门会凭空消失。

		// 天空色调（铺满整个可视区域）
		const isDusk = gs.phase === 'DAY' && gs.dayTimer <= GameConfig.DUSK_WARNING_TIME;
		const skyColor =
			gs.phase === 'NIGHT' ? 0xff101829 : (isDusk ? 0xff7a5c3e : 0xff4a6fa5);
		drawRect(skyDraw, 0, 0, Screen.width, Screen.height, skyColor);

		// 天空 / 夜幕贴图（随窗口尺寸重设，按状态显隐）
		for (const item of skyArts) {
			if (item.sprite === undefined) continue;
			const cover = artCoverSize(item.id, Screen.width, Screen.height);
			item.sprite.size = cover;
			item.sprite.x = (Screen.width - cover.width) / 2;
			item.sprite.visible =
				item.id === 'sky_night'
					? gs.phase === 'NIGHT'
					: (item.id === 'sky_dusk' ? isDusk : gs.phase === 'DAY' && !isDusk);
		}
		if (nightMaskArt !== undefined) {
			nightMaskArt.visible = gs.phase === 'NIGHT';
		}

		if (gs.phase === 'NIGHT') {
			drawRect(nightMaskDraw, 0, 0, Screen.width, Screen.height, 0x440b1426);
			// 城墙火把与敌台灯笼（含盐田新敌台）
			const torchXs = [
				GameConfig.MAP_LANDMARKS.WEST_SALT_FLAT.x,
				GameConfig.MAP_LANDMARKS.WEST_PADDY.x,
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x,
				GameConfig.MAP_LANDMARKS.SALT_OFFICE.x,
				GameConfig.MAP_LANDMARKS.INNER_GATE.x,
				GameConfig.MAP_LANDMARKS.MAIN_WALL.x,
				GameConfig.MAP_LANDMARKS.EAST_GATE.x,
				GameConfig.MAP_LANDMARKS.EAST_PADDY.x,
				GameConfig.MAP_LANDMARKS.EAST_SALT_FLAT.x,
			];
			for (const tx of torchXs) {
				if (artAt(torchArtNode, 'fx_torch_glow', tx, GameConfig.GROUND_Y + 95) === undefined) {
					torchDraw.drawDot(Vec2(tx, GameConfig.GROUND_Y + 95), 14, Color(0x88f6ad55));
					torchDraw.drawDot(Vec2(tx, GameConfig.GROUND_Y + 95), 6, Color(0xfffefcbf));
				}
			}
		}

		// 王氏宗祠（升到 2 级后换用升级版贴图）
		const hallLm = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL;
		shrineArtNode.x = hallLm.x;
		shrineArtNode.y = GameConfig.GROUND_Y;
		const hallArtId = landmarkArtId('ANCESTRAL_HALL');
		if (artInto(shrineArtNode, hallArtId, reflectOf(shrineArtNode)) === undefined) {
			drawRect(
				gatesDraw,
				hallLm.x - hallLm.width / 2,
				GameConfig.GROUND_Y,
				hallLm.width,
				hallLm.height,
				hallLm.color,
				0xffe2e8f0
			);
		}

		// 内城水门（耐久归零后换成破损贴图）
		const innerLm = GameConfig.MAP_LANDMARKS.INNER_GATE;
		innerGateArtNode.x = innerLm.x;
		innerGateArtNode.y = GameConfig.GROUND_Y;
		if (gs.innerGateHp > 0) {
			if (artInto(innerGateArtNode, landmarkArtId('INNER_GATE'), reflectOf(innerGateArtNode)) === undefined) {
				drawRect(
					gatesDraw,
					innerLm.x - innerLm.width / 2,
					GameConfig.GROUND_Y,
					innerLm.width,
					innerLm.height,
					innerLm.color,
					0xffe2e8f0
				);
			}
		} else if (artInto(innerGateArtNode, 'lm_INNER_GATE_broken', reflectOf(innerGateArtNode)) === undefined) {
			drawRect(
				gatesDraw,
				innerLm.x - innerLm.width / 2,
				GameConfig.GROUND_Y,
				innerLm.width,
				32,
				0xff2d3748
			);
		}

		// 东门瓮城：门楼只按「等级 / 破损」换模型，开闭只体现为闸门升降
		const eastLm = GameConfig.MAP_LANDMARKS.EAST_GATE;
		gateArtNode.x = eastLm.x;
		gateArtNode.y = GameConfig.GROUND_Y;
		if (gs.eastGateHp <= 0) {
			if (artInto(gateArtNode, 'lm_EAST_GATE_broken', reflectOf(gateArtNode)) === undefined) {
				drawRect(
					gatesDraw,
					eastLm.x - eastLm.width / 2,
					GameConfig.GROUND_Y,
					eastLm.width,
					36,
					0xff2d3748
				);
			}
		} else if (artInto(gateArtNode, landmarkArtId('EAST_GATE'), reflectOf(gateArtNode)) === undefined) {
			drawRect(
				gatesDraw,
				eastLm.x - eastLm.width / 2,
				GameConfig.GROUND_Y,
				eastLm.width,
				eastLm.height,
				eastLm.color,
				0xfff6ad55
			);
		}

		// 闸门：三道门各装一副，开关只体现为栅身升降，门楼本体不动
		equipPortcullis(innerLift, gs.eastGateHp > 0, gs.eastGateOpen);
		equipPortcullis(outerLift, gs.outerGateHp > 0, gs.outerGateOpen);
		equipPortcullis(waterLift, gs.innerGateHp > 0, gs.innerGateOpen);
	};

	// ---- 营建工程：读秒施工 + 工地可视化 ----
	const projectLayer = Node();
	projectLayer.anchor = Vec2(0, 0);
	projectLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height);
	worldLayer.addChild(projectLayer);
	const projectViews: ProjectView[] = [];

	/**
	 * 画一帧脚手架：两根立杆 + 一层层往上码的横担 + 隔层换向的斜撑 + 顶部作业台，
	 * 脚边还有一堆随工期见底的木料。h 就是「现在搭到多高」，由工期百分比决定。
	 */
	const drawScaffold = (d: DrawNode.Type, h: number, materials: number): void => {
		const cfg = GameConfig.SCAFFOLD;
		const halfW = cfg.halfWidth;
		d.clear();
		if (h <= 1) return;
		// 立杆：左右各一根，从地面立到当前架高
		drawRect(d, -halfW, 0, cfg.poleWidth, h, cfg.woodColor, cfg.edgeColor);
		drawRect(d, halfW - cfg.poleWidth, 0, cfg.poleWidth, h, cfg.woodColor, cfg.edgeColor);
		// 横担与斜撑：搭到第几层就是第几层，斜撑隔层换向（看着像真绑的竹篍）
		const lifts = Math.floor(h / cfg.liftHeight);
		for (let i = 1; i <= lifts; i++) {
			const y = i * cfg.liftHeight;
			drawRect(d, -halfW - 4, y, halfW * 2 + 8, 3, cfg.woodColor, cfg.edgeColor);
			const y0 = y - cfg.liftHeight;
			if (i % 2 === 1) {
				d.drawSegment(Vec2(-halfW + 2, y0 + 2), Vec2(halfW - 2, y - 2), 1.2, Color(cfg.braceColor));
			} else {
				d.drawSegment(Vec2(halfW - 2, y0 + 2), Vec2(-halfW + 2, y - 2), 1.2, Color(cfg.braceColor));
			}
		}
		// 顶部作业台：工匠站的就是这块板，比横担厚一档
		drawRect(d, -halfW - 6, h, halfW * 2 + 12, 5, cfg.deckColor, cfg.edgeColor);
		// 脚边余料堆（摆在左侧，不与右边的锤子抢位）：工期越满，料越用光
		if (materials > 0.02) {
			drawRect(d, -halfW - 30, 0, 20, 12 * materials, cfg.braceColor, cfg.edgeColor);
		}
	};

	/** 工地可视化：脚手架随工期长高 + 进度条 + 抡锤动画 + 竣工拆架 */
	const syncProjectViews = (dt: number) => {
		const cfg = GameConfig.SCAFFOLD;
		// 已经不在施工队列里的工地：不是当场摘掉，而是先进「拆架」阶段，
		// 架子从顶往下逐层退（退到 0 高）才摘节点 —— 竣工那一刻看得见拆手架。
		for (let i = projectViews.length - 1; i >= 0; i--) {
			const view = projectViews[i];
			if (view.teardown < 0 && gs.projects.indexOf(view.p) < 0) {
				view.teardown = 0;
				view.bar.visible = false;
				view.label.visible = false;
				if (view.hammer !== undefined) view.hammer.visible = false;
				playFx(worldLayer, 'fx_dust', view.p.x, GameConfig.GROUND_Y + view.maxHeight, 0.4, 0.5, 10);
			}
			if (view.teardown < 0) continue;
			view.teardown += dt;
			const k = Math.max(0, 1 - view.teardown / cfg.teardownSeconds);
			const h = view.maxHeight * k;
			drawScaffold(view.scaffold, h, 0);
			view.scaffoldBox.size = Size(cfg.halfWidth * 2, h);
			// 拆架时木屑一件件往下掉，而不是贴图直接消失
			if (Math.random() < dt * 6) {
				playFx(
					worldLayer,
					'fx_dust',
					view.p.x + (Math.random() * 44 - 22),
					GameConfig.GROUND_Y + h,
					0.3,
					0.4,
					6
				);
			}
			if (view.teardown >= cfg.teardownSeconds) {
				view.node.removeFromParent();
				projectViews.splice(i, 1);
			}
		}

		for (const p of gs.projects) {
			let view: ProjectView | undefined = undefined;
			for (const v of projectViews) {
				if (v.p === p) view = v;
			}
			if (view === undefined) {
				const node = Node();
				node.x = p.x;
				node.y = GameConfig.GROUND_Y + p.targetLevel * 2;
				// 脚手架外框：漏设 anchor 就会被默认的 (0.5,0.5) 把子节点抬走半格
				const scaffoldBox = Node();
				scaffoldBox.anchor = Vec2(0, 0);
				scaffoldBox.tag = 'scaffold';
				const scaffold = DrawNode();
				scaffoldBox.addChild(scaffold);
				node.addChild(scaffoldBox);
				const bar = DrawNode();
				node.addChild(bar);
				const label = Label('sarasa-mono-sc-regular', 12) as Label.Type;
				label.y = 28;
				label.color = Color(0xff9ae6b4);
				node.addChild(label);
				const hammer = artAt(node, 'icon_tool_hammer', 56, 8);
				if (hammer !== undefined) {
					hammer.anchor = Vec2(0.5, 0.5);
					hammer.size = Size(30, 30);
				}
				worldLayer.addChild(node);
				view = {
					p,
					node,
					bar,
					label,
					hammer,
					scaffold,
					scaffoldBox,
					teardown: -1,
					maxHeight: cfg.maxHeight[p.kind],
				};
				projectViews.push(view);
			}

			const pct = Math.max(0, Math.min(1, 1 - p.remain / Math.max(0.001, p.total)));
			// 架高：开工那一刻就先立起一截杆子（不是等半天啥也没有），此后跟着百分比长
			const h = 6 + (view.maxHeight - 6) * pct;
			drawScaffold(view.scaffold, h, 1 - pct);
			view.scaffoldBox.size = Size(cfg.halfWidth * 2, h);

			view.bar.clear();
			drawRect(view.bar, -46, -10, 92, 10, 0xcc1a202c, 0xff4a5568);
			drawRect(view.bar, -45, -9, 90 * pct, 8, 0xff48bb78);
			const stalled = p.workers === 0 && gs.builderCount === 0;
			view.label.text = `${p.label} ${Math.floor(pct * 100)}%${
				p.workers > 0 ? ` · 匠${p.workers}` : stalled ? ' · 无匠停工' : ' · 无匠'
			}`;

			// 工匠在场才抡锤，抡得快慢随人数；锤子始终站在当层的作业台上
			if (view.hammer !== undefined) {
				view.hammer.y = h + 12;
				if (p.workers > 0) {
					const swing = Math.abs(Math.sin(p.hammerTimer * (6 + p.workers * 2)));
					view.hammer.angle = 40 - swing * 80;
				}
			}
			if (p.workers > 0 && Math.random() < dt * 3) {
				playFx(worldLayer, 'fx_arrow_hit', p.x + 30, GameConfig.GROUND_Y + h, 0.26, 0.35, 8);
				soundSfx('build_hammer');
			}
		}
	};

	/** 工程竣工结算（等级 / 耐久 / 贴图 / 特效） */
	const completeProject = (p: BuildProject) => {
		soundSfx('upgrade');
		if (p.kind === 'HALL_UPGRADE') {
			const oldHpBonus = gs.moraleHpBonus;
			gs.ancestralHallLevel++;
			gs.ancestralHallMaxHp += GameConfig.ANCESTRAL_HALL_HP_PER_LEVEL;
			gs.ancestralHallHp = Math.min(
				gs.ancestralHallMaxHp,
				gs.ancestralHallHp + GameConfig.ANCESTRAL_HALL_HP_PER_LEVEL
			);
			// 祠堂香火更旺：在册族人按角色基础血量同步长气血（现役也回血）
			const hpGain = gs.moraleHpBonus - oldHpBonus;
			if (hpGain > 0) {
				for (const v of villagers) {
					if (v.dead) continue;
					const gain = Math.round(GameConfig.ROLES[v.role].maxHp * hpGain);
					v.maxHp += gain;
					v.hp = Math.min(v.maxHp, v.hp + gain);
				}
				// 敌台同沾宗祠香火：已启用的弩炮/炮台气血同步增长
				for (const t of gs.towers) {
					if (!t.unlocked) continue;
					const gain = Math.round(GameConfig.TOWER_STATS[t.type].baseHp * hpGain);
					t.maxHp += gain;
					t.hp = Math.min(t.maxHp, t.hp + gain);
				}
			}
			refreshEnvironmentVisuals();
			playFx(
				worldLayer,
				'fx_levelup',
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x,
				GameConfig.GROUND_Y + 90,
				0.7,
				0.35,
				26
			);
			hud.showToast(
				`王氏宗祠竣工，升至 Lv.${gs.ancestralHallLevel}！族人士气 +${Math.round(
					gs.moraleBonus * 100
				)}%（攻速/伤害），气血 +${Math.round(gs.moraleHpBonus * 100)}%。`,
				2.8
			);
			return;
		}

		if (p.kind === 'EAST_GATE_UPGRADE') {
			gs.eastGateLevel++;
			gs.eastGateMaxHp += 350;
			gs.eastGateHp = gs.eastGateMaxHp;
			refreshEnvironmentVisuals();
			playFx(
				worldLayer,
				'fx_levelup',
				GameConfig.MAP_LANDMARKS.EAST_GATE.x,
				GameConfig.GROUND_Y + 120,
				0.7,
				0.35,
				26
			);
			hud.showToast(`东门瓮城加固竣工，升至 Lv.${gs.eastGateLevel}！`, 2.4);
			return;
		}

		if (p.kind === 'OUTER_GATE_UPGRADE') {
			gs.outerGateLevel++;
			gs.outerGateMaxHp += 380;
			gs.outerGateHp = gs.outerGateMaxHp;
			refreshEnvironmentVisuals();
			playFx(
				worldLayer,
				'fx_levelup',
				GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x,
				GameConfig.GROUND_Y + 120,
				0.7,
				0.35,
				26
			);
			hud.showToast(`外门加固竣工，升至 Lv.${gs.outerGateLevel}！`, 2.4);
			return;
		}

		if (p.kind === 'HOUSE_UPGRADE') {
			const idx = Number(p.towerId.replace('HOUSE:', ''));
			const house = gs.houses[idx];
			if (house !== undefined) {
				house.level = Math.min(GameConfig.HOUSE_MAX_LEVEL, house.level + 1);
				house.maxHp = GameConfig.HOUSE_BASE_HP + (house.level - 1) * 120;
				house.hp = house.maxHp;
				refreshHouses();
				playFx(worldLayer, 'fx_levelup', house.x, GameConfig.GROUND_Y + 70, 0.6, 0.3, 22);
				hud.showToast(
					`民居${house.level === 1 ? '落成' : `升至 Lv.${house.level}`}，可住 ${gs.housingCapacity} 人。`,
					2.4
				);
			}
			return;
		}

		if (p.kind === 'INNER_GATE_UPGRADE') {
			gs.innerGateLevel++;
			gs.innerGateMaxHp += 320;
			gs.innerGateHp = gs.innerGateMaxHp;
			refreshEnvironmentVisuals();
			playFx(
				worldLayer,
				'fx_levelup',
				GameConfig.MAP_LANDMARKS.INNER_GATE.x,
				GameConfig.GROUND_Y + 120,
				0.7,
				0.35,
				26
			);
			hud.showToast(`内城水门加固竣工，升至 Lv.${gs.innerGateLevel}！`, 2.4);
			return;
		}

		if (p.kind === 'LAND_RECLAIM') {
			const id = p.towerId as LandmarkId;
			const lm = GameConfig.MAP_LANDMARKS[id];
			const level = gs.landLevelOf(id) + 1;
			gs.landLevels[id] = level;
			refreshLandmarkArt();
			refreshEnvironmentVisuals();
			playFx(worldLayer, 'fx_levelup', lm.x, GameConfig.GROUND_Y + 60, 0.6, 0.3, 22);
			const kind = lm.reclaimable;
			const extra =
				kind === 'PADDY'
					? `每季多收 ${GameConfig.RECLAIM.PADDY_YIELD_PER_LEVEL} 石粮`
					: `每趟多出 ${GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL} 两盐银`;
			hud.showToast(`${lm.name}开垦至 Lv.${level}，${extra}。`, 2.8);
			return;
		}

		let tower: DefenseTower | undefined = undefined;
		for (const t of towers) {
			if (t.state.id === p.towerId) tower = t;
		}
		if (tower === undefined) return;
		if (p.kind === 'TOWER_UNLOCK' || p.kind === 'GATE_CANNON') {
			tower.state.unlocked = true;
			// 新敌台同样享受宗祠士气带来的气血加成
			const boosted = Math.round(
				GameConfig.TOWER_STATS[tower.state.type].baseHp * (1 + gs.moraleHpBonus)
			);
			if (boosted > tower.state.maxHp) {
				tower.state.maxHp = boosted;
				tower.state.hp = boosted;
			}
		} else {
			tower.state.level++;
			tower.state.maxHp += 120;
			tower.state.hp = tower.state.maxHp;
		}
		tower.refreshVisual();
		// 竣工的土花与光柱落在塔自己的挂点上：地面塔 = 地平线，门顶炮 = 门楼步道面
		playFx(worldLayer, 'fx_dust', tower.state.x, tower.state.mountY + 16, 0.45, 0.65, 14);
		playFx(worldLayer, 'fx_levelup', tower.state.x, tower.state.mountY + 90, 0.7, 0.35, 24);
		hud.showToast(`${p.label}竣工！`, 2.2);
	};

	/** 场上有没有活着的筑城工匠（读实体数组，点击当帧就准，不等每帧同步的快照） */
	const hasBuilderOnSite = (): boolean => {
		for (const v of villagers) {
			if (!v.dead && v.role === 'BUILDER') return true;
		}
		return false;
	};

	/**
	 * 这项工程是否必须「场上有活着的筑城工匠」才开工（第十九轮加）。
	 * 民居扩建在 BUILD_BUILDER_EXEMPT 名单里：自家木瓦的小事不该和筑城大工程共用同一道闸，
	 * 否则开局一个工匠都没有，玩家连一间房都扩不了 —— 人口卡死、经济连锁停摆，
	 * 这就是用户报「房子不能升级」的根因。
	 * ⚠ 只豁免工匠闸：投银、捐银池、工期长短、无工匠停摆（BUILD_STALL_WITHOUT_BUILDER）一律照旧。
	 * ⚠ 取值必须是 indexOf(kind) >= 0 这种数组读法（Dora 的 Lua 后端不支持对 record 做 pairs 迭代）。
	 */
	const requiresBuilder = (kind: ProjectKind): boolean =>
		GameConfig.BUILD_REQUIRES_BUILDER && GameConfig.BUILD_BUILDER_EXEMPT.indexOf(kind) < 0;

	/** 没工匠时给的那句话：说清去哪、花多少、怎么让人拿起锤子 */
	const noBuilderToast = (): string =>
		`场上没有筑城工匠，工程不开工：到王氏宗祠按 [E] 置办木锤（${GameConfig.ROLES.BUILDER.toolCost} ${GameConfig.SILVER_NAME}），让闲散族丁捡锤转匠。`;

	/** 发起一项营建工程：白银当场扣除，效果等工期走完才生效 */
	const beginProject = (
		kind: ProjectKind,
		label: string,
		x: number,
		seconds: number,
		targetLevel: number,
		towerId = ''
	): boolean => {
		if (gs.hasProject(kind, towerId)) {
			hud.showToast(`「${label}」已在施工中，等候工匠完工。`, 2.0);
			return false;
		}
		// 工匠门槛：没人筑城就不起工。上一道 throwSilverBuild 已经在扣银前拦住，
		// 这里是最后一道闸：任何绕过投银直接起工程的入口也休想开工。
		// ⚠ 闸按工程类型判定（requiresBuilder）：民居扩建在豁免名单里，其余工程照旧。
		if (requiresBuilder(kind) && !hasBuilderOnSite()) {
			hud.showToast(noBuilderToast(), 3.0);
			return false;
		}
		gs.startProject(kind, label, x, seconds, targetLevel, towerId);
		hud.showToast(GameConfig.HISTORICAL_QUOTES.PROJECT_STARTED, 2.4);
		return true;
	};

	const startNightPhase = () => {
		if (gs.phase === 'NIGHT') return;
		gs.phase = 'NIGHT';
		gs.duskWarned = false;
		// 入夜：号角 + 城门落锁，BGM 切夜间曲
		soundBgm('night');
		soundSfx('wave_horn');
		soundSfx('gate_open');
		// 入夜落闸：三道门一起落下铁闸（以前只锁瓮城两道门，西墙那道水门整夜敞着，
		// 三道门不说同一种话）。关门会把前线推到门外，这是真玩法不是装饰。
		const innerShut = gs.eastGateOpen && gs.eastGateHp > 0;
		const outerShut = gs.outerGateOpen && gs.outerGateHp > 0;
		const waterShut = gs.innerGateOpen && gs.innerGateHp > 0;
		if (innerShut || outerShut || waterShut) {
			if (innerShut) gs.eastGateOpen = false;
			if (outerShut) gs.outerGateOpen = false;
			if (waterShut) gs.innerGateOpen = false;
			refreshEnvironmentVisuals();
			// 哪几道门真的落了闸就说哪几道的名字：已经关着的门不能被谎称「刚落下」
			const shutNames: string[] = [];
			if (outerShut) shutNames.push('外门');
			if (innerShut) shutNames.push('内门');
			if (waterShut) shutNames.push('水门');
			hud.showToast(
				`暮鼓一响，${shutNames.join('、')}一起落闸。若还要出城拾荒，到门前按 [E] 再开门。`,
				2.6
			);
		}

		// 城墙栈道的名额：弓手比垛口多，就一定有人上不了墙。这句话在「换防那一刻」
		// 由场景说一次，不放进 Villager 的逐帧状态机里（实体拿不到 hud，逐帧说还会刷屏）。
		const wallSlots = GameConfig.WALL_WALK.postCount * GameConfig.WALL_WALK.slotsPerPost;
		let archerCount = 0;
		for (const v of villagers) {
			if (!v.dead && v.role === 'ARCHER') archerCount++;
		}
		if (archerCount > wallSlots) {
			hud.showToast(
				`城墙栈道 ${wallSlots} 个垛口已满编，超出 ${archerCount - wallSlots} 名弓手只能在地面列阵。`,
				2.8
			);
		}
		nightElapsed = 0;
		foodConsumeTimer = 0;

		// 宗祠春祭祈福：全体义师恢复 20% 血量
		for (const v of villagers) {
			v.healPercent(GameConfig.SPRING_BLESSING_HEAL_RATIO);
		}
		hud.showToast(GameConfig.HISTORICAL_QUOTES.SPRING_BLESSING, 3.2);

		// 装载本夜倭寇波次
		const wave = GameConfig.NIGHT_WAVES[gs.day - 1];
		spawnQueue = [];
		// 两面上岸的距离不一样（西岸离堡更近），把西面的登岸往后推一点，
		// 免得西面贼兵抢到城下时东面还在赶路、守城节奏完全对不上。
		const hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x;
		const eastTravel = GameConfig.SPAWN_EAST_X - hallX;
		const westTravel = hallX - GameConfig.SPAWN_WEST_X;
		for (let gi = 0; gi < wave.groups.length; gi++) {
			const g = wave.groups[gi];
			// 未显式指定登岸面时，按组序东西交替：倭寇两面夹击
			const side: 'W' | 'E' = g.side !== undefined ? g.side : gi % 2 === 0 ? 'W' : 'E';
			const stat = GameConfig.ENEMIES[g.enemyType];
			const gapSeconds =
				((eastTravel - westTravel) / Math.max(1, stat.moveSpeed)) *
				GameConfig.WEST_LANDING_DELAY_RATIO;
			const sideDelay = side === 'W' ? Math.max(0, gapSeconds) : 0;
			for (let i = 0; i < g.count; i++) {
				spawnQueue.push({
					enemyType: g.enemyType,
					triggerTime: g.delay + sideDelay + i * g.interval,
					side,
				});
			}
		}
		// —— 码头状态直接决定这一夜从哪一侧上来多少人 ——
		// 栈桥完好：那一侧成建制上岸，还额外多运一船人（LANDING_BONUS_COUNT）。
		// 栈桥被砸断：那一侧掉到散兵比例（BROKEN_SIDE_RATIO）。
		// 拆过码头：欠下的血债当夜就从那一侧摸黑还回来（每锤 1 人，拆断再补 REVENGE_COUNT 人）。
		for (const side of ['W', 'E'] as ('W' | 'E')[]) {
			const sideName = side === 'W' ? '西' : '东';
			const alive = gs.pierAlive(side);
			const revenge = gs.takePierRevenge(side);
			if (alive) {
				// 码头完好：多运一船人（从这一侧上岸）
				const bonus = GameConfig.PIER.LANDING_BONUS_COUNT;
				const type: 'SCOUT' | 'SAMURAI' = gs.day >= 4 ? 'SAMURAI' : 'SCOUT';
				for (let i = 0; i < bonus; i++) {
					spawnQueue.push({ enemyType: type, triggerTime: 1.2 + i * 0.5, side });
				}
			} else {
				// 码头断了：这一侧的贼兵按比例打散，剩下的才是摸上来的散兵
				const pile = spawnQueue.filter((q) => q.side === side);
				const keep = Math.max(0, Math.round(pile.length * GameConfig.PIER.BROKEN_SIDE_RATIO));
				let drop = pile.length - keep;
				if (drop > 0) {
					spawnQueue = spawnQueue.filter((q) => {
						if (q.side !== side || drop <= 0) return true;
						drop--;
						return false;
					});
					hud.showToast(`码头没了：${sideName}岸只摸上来 ${keep} 个散兵。`, 2.4);
				}
			}
			if (revenge > 0) {
				// 砸过的码头会讨债：债主是这一侧的贼众
				const type: 'SCOUT' | 'SAMURAI' = gs.day >= 4 ? 'SAMURAI' : 'SCOUT';
				for (let i = 0; i < revenge; i++) {
					spawnQueue.push({ enemyType: type, triggerTime: 0.8 + i * 0.7, side });
				}
				hud.showToast(
					`${sideName}岸火把连成一条线：砸码头的账，今夜连本带利 ${revenge} 个人回来！`,
					3.2
				);
			}
		}
		refreshEnvironmentVisuals();
	};

	/**
	 * 银袋抛物线：投银时飞向升级点（专用美术缺失时退回程序化小方块，不影响可读性）
	 */
	const silverThrows: {
		node: Node.Type;
		t: number;
		x0: number;
		y0: number;
		x1: number;
		y1: number;
	}[] = [];
	const spawnSilverThrow = (x0: number, x1: number) => {
		soundSfx('coin_silver');
		const n = Node();
		if (artAt(n, 'fx_silver_pouch', 0, 0) === undefined) {
			const d = DrawNode();
			drawRect(d, -8, -8, 16, 16, 0xfff6e05e, 0xff744210);
			n.addChild(d);
		}
		n.x = x0;
		n.y = GameConfig.GROUND_Y + 46;
		worldLayer.addChild(n);
		silverThrows.push({
			node: n,
			t: 0,
			x0,
			y0: GameConfig.GROUND_Y + 46,
			x1,
			y1: GameConfig.GROUND_Y + 34,
		});
	};

	/**
	 * 「钱袋子飘银」：银钱离袋时，从钱袋位置往上飘一枚银钱并逐渐化去。
	 * 配合 `-N 两` 飘字，让「我确实花了这笔银」看得见。
	 */
	const silverRises: { node: Node.Type; t: number }[] = [];
	const spawnSilverRise = (x: number, amount: number) => {
		const n = Node();
		if (artAt(n, 'fx_silver_rise', 0, 0) === undefined) {
			const d = DrawNode();
			drawRect(d, -5, -9, 10, 18, 0xfff6e05e, 0xff744210);
			n.addChild(d);
		}
		n.x = x;
		n.y = GameConfig.GROUND_Y + 38;
		worldLayer.addChild(n);
		silverRises.push({ node: n, t: 0 });
		addFloatingText(`-${amount} ${GameConfig.SILVER_NAME}`, x, GameConfig.GROUND_Y + 104, 0xfff6e05e);
	};

	/** 投银点账目：key → 显示名与所需总额（供 HUD 显示“还差多少”） */
	const donationBook: { key: string; label: string; cost: number }[] = [];
	const rememberDonation = (key: string, label: string, cost: number) => {
		for (const d of donationBook) {
			if (d.key === key) {
				d.label = label;
				d.cost = cost;
				return;
			}
		}
		donationBook.push({ key, label, cost });
	};

	/** 当前所有没捐满的池子，形如「招募族丁 40/80」；全都空了就返回空串 */
	const donationSummary = (): string => {
		const parts: string[] = [];
		for (const d of donationBook) {
			const have = gs.donationOf(d.key);
			if (have > 0) parts.push(`${d.label} ${have}/${d.cost}`);
		}
		return parts.join('  ');
	};

	/**
	 * 投一袋银两到升级点：捐满 cost 才动工，多投的留在池里下次接着攒。
	 * 所有升级/建造/置办/招募都走这里——“银两升级都得人跑过去扔”。
	 */
	const pulseArtAtX = (x: number, intensity = 0.07, dur = 0.30) => {
		if (Math.abs(x - GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x) < 40) {
			pulseNode(shrineArtNode, intensity, dur);
			return;
		}
		if (Math.abs(x - GameConfig.MAP_LANDMARKS.INNER_GATE.x) < 40) {
			pulseNode(innerGateArtNode, intensity, dur);
			return;
		}
		if (Math.abs(x - GameConfig.MAP_LANDMARKS.EAST_GATE.x) < 40) {
			pulseNode(gateArtNode, intensity, dur);
			return;
		}
		for (const id of landmarkArtRow) {
			if (Math.abs(x - GameConfig.MAP_LANDMARKS[id].x) < 40) {
				pulseNode(landmarkArtNodes[id], intensity, dur);
				return;
			}
		}
		for (let i = 0; i < gs.houses.length; i++) {
			if (Math.abs(x - gs.houses[i].x) < 30) {
				pulseNode(houseArtNodes[i], intensity, dur);
				return;
			}
		}
	};

	const throwSilver = (
		purpose: string,
		targetX: number,
		cost: number,
		label: string,
		onFull: () => void
	) => {
		rememberDonation(purpose, label, cost);
		// 银两的最小面额就是 1 两：还差多少就投多少，最后一袋可能只投 1 两。
		// 所以这里不再固定投一整袋，而是按差额截断。
		const remain = Math.max(1, cost - gs.donationOf(purpose));
		const bag = Math.min(GameConfig.SILVER_BAG, remain);
		if (gs.silver < bag) {
			hud.showToast(
				`白银不足，还差 ${remain} ${GameConfig.SILVER_NAME}（现有 ${gs.silver} ${GameConfig.SILVER_NAME}）。`,
				2.0
			);
			return;
		}
		gs.spendSilver(bag);
		spawnSilverRise(player.x + player.facing * 10, bag);
		spawnSilverThrow(player.x + player.facing * 18, targetX);
		pulseArtAtX(targetX, 0.06, 0.28);
		playFx(worldLayer, 'fx_arrow_hit', targetX, GameConfig.GROUND_Y + 46, 0.25, 0.3, 10);
		const total = gs.addDonation(purpose, bag);
		if (total >= cost) {
			gs.clearDonation(purpose);
			pulseArtAtX(targetX, 0.10, 0.38);
			onFull();
			return;
		}
		hud.showToast(
			`【${label}】已投 ${total}/${cost} ${GameConfig.SILVER_NAME}，继续投银。`,
			1.6
		);
	};

	/**
	 * 营建类投银：先确认场上有活着的筑城工匠，再谈钱。
	 * 没工匠就拦在扣银之前 —— 一袋都不扣、捐银池也不动，免得玩家白扔了钱才发现没人施工。
	 * 所有会起 beginProject 的入口（塔 / 门 / 祠 / 民居 / 开垦）都走这个，不用裸的 throwSilver。
	 * ⚠ 第一个形参 kind 是必填的：这道闸现在按「是哪项工程」放行与否，
	 * 少传就不知道该不该拦。全部调用点（开垦 / 塔升级 / 塔营建 / 门顶炮 / 民居 / 宗祠 /
	 * 水门 / 内城炮台营建 / 内城炮台升级 / 东门 / 外门）都已补齐 kind。
	 * ⚠ 豁免判定必须在扣银之前：这里只看闸，一分钱都不动，过了闸才交给 throwSilver。
	 */
	const throwSilverBuild = (
		kind: ProjectKind,
		purpose: string,
		targetX: number,
		cost: number,
		label: string,
		onFull: () => void
	): void => {
		if (requiresBuilder(kind) && !hasBuilderOnSite()) {
			hud.showToast(noBuilderToast(), 3.0);
			return;
		}
		throwSilver(purpose, targetX, cost, label, onFull);
	};

	/**
	 * 站到哪个民居旁交给 HUD 的民居焦点数据（第二十轮：接上断掉的那根线）。
	 * ⚠ HUD 侧（buildHouseButtons 的起造 / 扩建 / 施工中 / 已到顶四态）与工侧（completeProject
	 *   会 refreshHouses + 播 fx_levelup + 念「落成」）早就完备，唯独 hud.update 的第九形参
	 *   一直没传 ⇒ 面板永不出现，玩家只看到 3 秒 toast，于是「房子明明能升、却谁都升不了」。
	 *   上一轮建 HUD 的那一路自己就在注释里点了这一行是禁区，所以它没敢接。
	 * 与 towerFocusAt 同一套纯数据通路：HUD 不反向依赖实体类，只读这份快照。
	 */
	const houseFocusAt = (): HouseFocus | undefined => {
		const idx = houseInRange();
		if (idx < 0) return undefined;
		const house = gs.houses[idx];
		return {
			index: house.index,
			level: house.level,
			maxLevel: GameConfig.HOUSE_MAX_LEVEL,
			// 价目只有一条来源：与 handleInteract 的民居优先分支共用 houseUpgradeCost，
			// 面板念的银两与实际扣的银两不会各说一套
			cost: houseUpgradeCost(house.level),
			underProject: gs.hasProject('HOUSE_UPGRADE', `HOUSE:${house.index}`),
		};
	};

	/** 站在哪间民居的投银点旁（-1 = 不在任何民居旁） */
	const houseInRange = (): number => {
		let best = -1;
		let bestDist = GameConfig.PLAYER.interactRange;
		for (let i = 0; i < gs.houses.length; i++) {
			const d = Math.abs(gs.houses[i].x - player.x);
			if (d <= bestDist) {
				bestDist = d;
				best = i;
			}
		}
		return best;
	};

	/** 民居下一级要投多少银：空地起造最便宜，越往上越贵 */
	const houseUpgradeCost = (level: number): number => {
		if (level <= 0) return GameConfig.HOUSE_BUILD_COST;
		if (level >= 2) return GameConfig.HOUSE_UPGRADE_COST_LV3;
		return GameConfig.HOUSE_UPGRADE_COST_LV2;
	};

	/**
	 * 普通攻击（空格 / L / HUD「出拳」）：不位移的短打。
	 * 麒麟步是「冲过去一记重手」，这个是站着也能连的平A，两者冷却各算各的。
	 */
	/**
	 * 砍中码头：砸桥是「攻击行为」，不是「交互」。
	 * 每刀记 1 点人头债，砍断那一刻再额外记 REVENGE_COUNT——所以拆桥爽一时，当夜还账。
	 */
	/** 每侧被砸了几锤（用来算什么时候放人抢滩） */
	const pierHits: Record<string, number> = { W: 0, E: 0 };

	/**
	 * 砸栈桥当场招来的抢滩小队：不等天黑，岸边贼船立刻放人往岸上冲。
	 * 敲得越很，来得越多——拆断那一刻还有 BREAK_GUARD_COUNT 个一起上。
	 */
	const pierGuardWave = (side: 'W' | 'E', count: number): void => {
		const pierX = GameConfig.MAP_LANDMARKS[side === 'W' ? 'WEST_PIER' : 'EAST_PIER'].x;
		// 从码头再往岸上让一段，免得人卡在栈桥里
		const off = GameConfig.PIER.GUARD_SPAWN_OFFSET;
		const shoreX =
			side === 'W'
				? Math.min(GameConfig.MAP_WIDTH - 120, pierX + off)
				: Math.max(120, pierX - off);
		// 场上人太多就先不加：既防卡顿，也给玩家喘口气的余地
		const alive = enemies.filter((e) => !e.dead && !e.escaped).length;
		const room = Math.max(0, GameConfig.PIER.GUARD_ALIVE_CAP - alive);
		const n = Math.min(count, room);
		for (let i = 0; i < n; i++) {
			// 散兵占大头，但每三个夹一个武士——一上一下的压迫感差很多
			const type: EnemyType = i % 3 === 2 ? 'SAMURAI' : 'SCOUT';
			// 拉成一条抢滩纵列，不要堆在同一个像素上
			const stagger = 26 + i * 34;
			const enemy = new Enemy(type, side === 'W' ? shoreX + stagger : shoreX - stagger, side);
			enemies.push(enemy);
			worldLayer.addChild(enemy.node);
		}
		playFx(worldLayer, 'fx_shockwave', shoreX, GameConfig.GROUND_Y + 26, 0.6, 0.6, 0);
		playFx(worldLayer, 'fx_dust', shoreX, GameConfig.GROUND_Y + 24, 0.42, 0.55, 16);
		playFx(worldLayer, 'fx_torch_glow', shoreX, GameConfig.GROUND_Y + 60, 0.9, 0.35, 12);
		addFloatingText(`贼船在放人上岸！×${n}`, shoreX, GameConfig.GROUND_Y + 140, 0xfffc8181);
		soundSfx('drum_rally');
	};

	/**
	 * 拆断栈桥后的现场：浪里散板 + 余烟，桥永远看着是断的。
	 */
	const paintPierWreck = (side: 'W' | 'E'): void => {
		const pierX = GameConfig.MAP_LANDMARKS[side === 'W' ? 'WEST_PIER' : 'EAST_PIER'].x;
		for (let i = 0; i < 6; i++) {
			const dx = (i % 2 === 0 ? -1 : 1) * (18 + i * 21);
			// 浪里的断板：逐张半沉、不整齐，看着像散落的碎木
			artAt(pierDebrisNode, 'salvage_driftwood', pierX + dx, GameConfig.GROUND_Y + 6 + (i % 3) * 7);
		}
	};

	const damagePier = (side: 'W' | 'E', pierX: number, amount: number): void => {
		if (!gs.pierAlive(side)) return;
		const before = gs.pierHpOf(side);
		const after = Math.max(0, before - amount);
		gs.setPierHp(side, after);
		gs.addPierRevenge(side, 1);
		playFx(worldLayer, 'fx_arrow_hit', pierX, GameConfig.GROUND_Y + 46, 0.25, 0.3, 8);
		pulseArtAtX(pierX, 0.06, 0.22);
		soundSfx('build_hammer');
		const sideName = side === 'W' ? '西' : '东';
		// 血过半：外层换成「半毁」素材，不用等它整座断掉
		const maxHp = gs.pierMaxHp;
		if (before * 2 > maxHp && after * 2 <= maxHp) refreshEnvironmentVisuals();
		pierHits[side] += 1;
		pierGuardWave(side, GameConfig.PIER.GUARD_PER_HIT);
		if (after <= 0) {
			gs.addPierRevenge(side, GameConfig.PIER.REVENGE_COUNT);
			refreshEnvironmentVisuals();
			paintPierWreck(side);
			pierGuardWave(side, GameConfig.PIER.BREAK_GUARD_COUNT);
			hud.showToast(
				`【${sideName}滩倭寇码头】栈桥断成两截！${sideName}岸的贼船当场放人抢滩，这一夜的账也用不着等到天黑。`,
				3.0
			);
		} else {
			hud.showToast(`栈桥 ${after}/${gs.pierMaxHp}，岸上已经有人在放船了。`, 1.4);
		}
	};

	/**
	 * 攻击扫过的区间 [x0, x1] 碰到哪座码头，就把它当作受击目标。
	 * 判定把码头身位放宽 HIT_BOX_HALF，所以站在岸边原地出拳也够得着；
	 * 麒麟步则是从起手点到落点一路扫过去，能隔着半座桥打到。
	 */
	const attackPiers = (x0: number, x1: number, amount: number): boolean => {
		const lo = Math.min(x0, x1);
		const hi = Math.max(x0, x1);
		let hit = false;
		const piers: Array<{ id: LandmarkId; side: 'W' | 'E' }> = [
			{ id: 'WEST_PIER', side: 'W' },
			{ id: 'EAST_PIER', side: 'E' },
		];
		for (const p of piers) {
			const pierX = GameConfig.MAP_LANDMARKS[p.id].x;
			if (!gs.pierAlive(p.side)) continue;
			const half = GameConfig.PIER.HIT_BOX_HALF;
			if (hi < pierX - half || lo > pierX + half) continue;
			damagePier(p.side, pierX, amount);
			hit = true;
		}
		return hit;
	};

	const lightAttack = (): void => {
		if (modalBlocking()) return;
		const res = player.triggerLightAttack(enemies);
		if (!res.triggered) return;
		// 拳头也能砍栈桥：以主角为中心往朝向伸出 HIT_REACH
		// ⚠ 这里仍读 GameConfig.PLAYER.lightRange：轻拳的射程旋钮不在那十个强化契约里
		//   （契约只给了 attackRange），Player.triggerLightAttack 内部读的也是同一个原值。
		const reach = GameConfig.PLAYER.lightRange + GameConfig.PIER.HIT_REACH;
		attackPiers(player.x - GameConfig.PIER.HIT_BOX_HALF, player.x + player.facing * reach, GameConfig.PIER.HIT_DAMAGE);
		if (res.hitCount > 0) {
			// 命中才飘字，抡空不脏屏；命中的敌人头顶另起一个小火花
			addFloatingText(
				res.hitCount > 1 ? `连击 ×${res.hitCount}` : '中！',
				player.x + player.facing * 40,
				GameConfig.GROUND_Y + 78,
				0xfffbd38d
			);
		}
	};

	/**
	 * 麒麟步号令：主角一冲，冲锋扫过的整段都算攻击范围，而且这条防线上的敌台
	 * 会立刻替他出箭。主角自己不加伤害——「弟兄们看见卫所官冲阵，替你放箭」。
	 */
	const qilinAttack = (fromX: number): void => {
		// ① 扫过的整段都算攻击范围：从起手点到落点 + 刀刃余势
		// 走 player 的旋钮 getter（B 路口径）：梢子鞭长 / 力贯千斤 才吃得到码头与城墙伤害，
		// 以前这里读 GameConfig 原值，等于「人强化了、打出去的拳没强化」。
		const reach = player.attackRange + GameConfig.PIER.HIT_REACH;
		attackPiers(
			Math.min(fromX, player.x) - GameConfig.PIER.HIT_BOX_HALF,
			Math.max(fromX, player.x) + player.facing * reach,
			player.attackDamage
		);
		// ② 这一段城墙上的敌台应令发矢
		let fired = 0;
		for (const t of towers) {
			if (!t.state.unlocked || t.state.hp <= 0) continue;
			if (Math.abs(t.state.x - fromX) > GameConfig.QILIN.TOWER_RANGE) continue;
			if (t.forceFire(enemies, player.x)) fired++;
		}
		if (fired > 0) {
			addFloatingText(`敌台发矢 ×${fired}`, player.x, GameConfig.GROUND_Y + 128, 0xff90cdf4);
			playFx(worldLayer, 'fx_levelup', player.x, GameConfig.GROUND_Y + 110, 0.5, 0.3, 12);
		}
	};

	/** [F] 撒银退敌：给最近的倭寇一笔银子，让他掉头离场（头目只买得到一瞬喘息） */
	const bribeNearestEnemy = () => {
		if (modalBlocking()) return;
		let target: Enemy | undefined = undefined;
		let bestDist = GameConfig.BRIBE_RANGE;
		for (const e of enemies) {
			if (e.dead || e.escaped || e.bribed) continue;
			const d = Math.abs(e.x - player.x);
			if (d <= bestDist) {
				bestDist = d;
				target = e;
			}
		}
		if (target === undefined) {
			hud.showToast(`身侧百步没有可以买通的倭寇。`, 1.8);
			return;
		}
		const cost = GameConfig.BRIBE_COST[target.type];
		if (gs.silver < cost) {
			hud.showToast(`买命需 ${cost} ${GameConfig.SILVER_NAME}，库中不足！`, 1.8);
			return;
		}
		gs.spendSilver(cost);
		spawnSilverRise(player.x + player.facing * 10, cost);
		spawnSilverThrow(player.x + player.facing * 18, target.x);
		target.bribe();
		if (target.type === 'BOSS') {
			hud.showToast(`塞了 ${cost} ${GameConfig.SILVER_NAME}给倭酋，只撂得他踉跄一阵！`, 2.4);
		} else {
			hud.showToast(`付 ${cost} ${GameConfig.SILVER_NAME}买命，倭寇收银退兵。`, 2.0);
		}
	};

	/** 开垦荒地：水田 / 盐田从 0 级「荒地」逐级开荒，工期遂级增长 */
	const startReclaim = (id: LandmarkId, x: number) => {
		const lm = GameConfig.MAP_LANDMARKS[id];
		const kind = lm.reclaimable;
		if (kind !== 'PADDY' && kind !== 'SALT') return;
		const level = gs.landLevelOf(id);
		if (level >= GameConfig.RECLAIM.MAX_LEVEL) {
			hud.showToast(`${lm.name}已是上等熟田（Lv.${level}），再无可垦之地。`, 2.2);
			return;
		}
		if (gs.hasProject('LAND_RECLAIM', id)) {
			hud.showToast('这片荒地正在开垦中。', 2.0);
			return;
		}
		const cost = GameConfig.RECLAIM.COST[kind] * (level + 1);
		const seconds = GameConfig.RECLAIM.SECONDS[kind] * (1 + 0.25 * level);
		const label = `${lm.name} 开垦 Lv.${level + 1}`;
		throwSilverBuild('LAND_RECLAIM', `RECLAIM:${id}`, x, cost, label, () =>
			beginProject('LAND_RECLAIM', label, x, seconds, level + 1, id)
		);
	};

	/**
 * 站在哪座敌台旁边（塔不在 MAP_LANDMARKS 里，findNearestLandmark 量不到它）。
 * 只认 PLAYER.interactRange 内最近的一座；HUD 与 [E] 都调这个函数，
 * 面板与行为才不会各说一套。
 */
	const towerFocusAt = (x: number): TowerFocus | undefined => {
		let best: DefenseTower | undefined = undefined;
		let bestDist = GameConfig.PLAYER.interactRange;
		for (const t of towers) {
			// 门顶炮不参与焦点裁决：站到门口必须是「开关门 / 加固 / 架炮」三件事，
			// 被炮抢走焦点门就开不了了。它由那道门的交互面板代管（见 handleGateCannon）。
			if (t.state.gateMount !== undefined) continue;
			const d = Math.abs(x - t.state.x);
			if (d <= bestDist) {
				bestDist = d;
				best = t;
			}
		}
		if (best === undefined) return undefined;
		const st = best.state;
		const stats = GameConfig.TOWER_STATS[st.type];
		return {
			id: st.id,
			name: stats.name,
			unlocked: st.unlocked,
			level: st.level,
			maxLevel: GameConfig.TOWER_MAX_LEVEL,
			garrison: best.garrisonCount,
			capacity: best.garrisonCapacity,
			hp: st.hp,
			maxHp: st.maxHp,
			unlockCost: st.unlockCost,
			upgradeCost: stats.upgradeCost,
			type: st.type,
			damage: stats.damage,
			range: stats.range,
			splash: stats.splashRadius,
		};
	};

	/** 敌台交互：optionIndex 0 = 修筑 / 派族丁登塔，1 = 升级 */
	const handleTowerInteract = (towerId: string, optionIndex: number): void => {
		let tower: DefenseTower | undefined = undefined;
		for (const t of towers) {
			if (t.state.id === towerId) tower = t;
		}
		if (tower === undefined) return;
		const st = tower.state;
		const stats = GameConfig.TOWER_STATS[st.type];

		if (optionIndex === 1) {
			if (!st.unlocked) {
				hud.showToast(`${stats.name}还没修筑，先按 [E] 投银把台基垒起来。`, 2.2);
				return;
			}
			if (st.level >= GameConfig.TOWER_MAX_LEVEL) {
				hud.showToast(`${stats.name}已是 Lv.${st.level}，敌台美术只到两级，再升就没有图了。`, 2.4);
				return;
			}
			if (gs.hasProject('TOWER_UPGRADE', towerId)) {
				hud.showToast(`${stats.name}正在升级中。`, 2.0);
				return;
			}
			throwSilverBuild('TOWER_UPGRADE', `TOWER:${towerId}`, st.x, stats.upgradeCost, `${stats.name}升级`, () =>
				beginProject(
					'TOWER_UPGRADE',
					`${stats.name} Lv.${st.level + 1}`,
					st.x,
					GameConfig.CONSTRUCTION_SECONDS.TOWER_UPGRADE,
					st.level + 1,
					towerId
				)
			);
			return;
		}

		if (!st.unlocked) {
			if (gs.hasProject('TOWER_UNLOCK', towerId)) {
				hud.showToast(`${stats.name}正在施工中。`, 2.0);
				return;
			}
			throwSilverBuild('TOWER_UNLOCK', `TOWER:${towerId}`, st.x, st.unlockCost, `${stats.name}营建`, () =>
				beginProject(
					'TOWER_UNLOCK',
					stats.name,
					st.x,
					GameConfig.CONSTRUCTION_SECONDS.TOWER_UNLOCK,
					1,
					towerId
				)
			);
			return;
		}

		// 派人上塔：塔没人就不开火（DefenseTower 齐射前查名册）
		if (st.hp <= 0) {
			hud.showToast(`${stats.name}已被打塌，塔顶站不住人；升级宗祠的士气能把气血带回来。`, 2.6);
			return;
		}
		if (tower.isFull()) {
			hud.showToast(`${stats.name}驻兵已满 ${tower.garrisonCount}/${tower.garrisonCapacity}。`, 2.0);
			return;
		}
		let pick: Villager | undefined = undefined;
		let pickDist = 1e9;
		for (const v of villagers) {
			if (v.dead) continue;
			// 农/灶/匠各有活计，抽上塔就断了生产链；能拿枪的四类才算塔兵源
			if (v.role === 'FARMER' || v.role === 'SALT_WORKER' || v.role === 'BUILDER') continue;
			if (v.garrisonTowerId === towerId) continue;
			const d = Math.abs(v.x - st.x);
			if (d < pickDist) {
				pickDist = d;
				pick = v;
			}
		}
		if (pick === undefined) {
			hud.showToast('附近没有能上塔的壮丁（闲丁/乡兵/弓手/拳师），先去宗祠募丁。', 2.4);
			return;
		}
		if (!tower.assign(pick)) {
			hud.showToast('这名族丁上不去塔（塔已塌或名额已满）。', 2.0);
			return;
		}
		const who =
			pick.role === 'MILITIA'
				? '乡兵'
				: pick.role === 'ARCHER'
					? '弓手'
					: pick.role === 'KUNG_FU'
						? '拳师'
						: '闲散族丁';
		addFloatingText(`${who}登塔`, st.x, GameConfig.GROUND_Y + 150);
		hud.showToast(
			`${who}上了${stats.name}：驻兵 ${tower.garrisonCount}/${tower.garrisonCapacity}，有人才能开火。`,
			2.2
		);
	};

	/** 那道门上的炮位（GATE_CANNON_SLOTS 里配的那两门） */
	const gateCannonOf = (gate: GateMountId): DefenseTower | undefined => {
		for (const t of towers) {
			if (t.state.gateMount === gate) return t;
		}
		return undefined;
	};

	/**
	 * 门顶炮的一件事三种状态：未架 → 投银起工；已架无人 → 派炮手；已满员 → 报状态。
	 * 内外两道门共用这一段，所以两门炮说同一种话。门顶炮故意不进 towerFocusAt，
	 * 只能从门的交互面板或 [E] 分流进来 —— 这才与 interactHint 里那句「在门顶架佛郎机炮」对齐。
	 */
	const handleGateCannon = (gate: GateMountId, gateName: string): void => {
		const cannon = gateCannonOf(gate);
		if (cannon === undefined) {
			hud.showToast(`${gateName}没有炮位挂点（GATE_CANNON_SLOTS 里少配了一道门）。`, 2.4);
			return;
		}
		const st = cannon.state;
		if (!st.unlocked) {
			if (gs.hasProject('GATE_CANNON', st.id)) {
				hud.showToast(`${gateName}的炮正在吊装中，等工匠把脚手架拆了就能开火。`, 2.2);
				return;
			}
			throwSilverBuild(
				'GATE_CANNON',
				`GATE_CANNON:${st.id}`,
				st.x,
				GameConfig.GATE_CANNON.cost,
				`${gateName}顶架炮`,
				() =>
					beginProject(
						'GATE_CANNON',
						`${gateName}佛郎机炮`,
						st.x,
						GameConfig.CONSTRUCTION_SECONDS.GATE_CANNON,
						1,
						st.id
					)
			);
			return;
		}
		if (st.hp <= 0) {
			hud.showToast(`${gateName}的门顶炮已被打塌，炮架站不住人；升级宗祠的士气能把气血带回来。`, 2.8);
			return;
		}
		if (cannon.isFull()) {
			hud.showToast(
				`${gateName}门顶炮已有炮手 ${cannon.garrisonCount}/${cannon.garrisonCapacity}，一门炮只吃一名。`,
				2.0
			);
			return;
		}
		// 选人规则与地面塔完全一致：农/灶/匠不抽（抽走就断了生产链），能拿枪的四类才算炮手
		let pick: Villager | undefined = undefined;
		let pickDist = 1e9;
		for (const v of villagers) {
			if (v.dead) continue;
			if (v.role === 'FARMER' || v.role === 'SALT_WORKER' || v.role === 'BUILDER') continue;
			if (v.garrisonTowerId === st.id) continue;
			const d = Math.abs(v.x - st.x);
			if (d < pickDist) {
				pickDist = d;
				pick = v;
			}
		}
		if (pick === undefined) {
			hud.showToast('附近没有能上炮的壮丁（闲丁/乡兵/弓手/拳师），先去宗祠募丁。', 2.4);
			return;
		}
		if (!cannon.assign(pick)) {
			hud.showToast('这名族丁上不去炮位（炮已塌或名额已满）。', 2.0);
			return;
		}
		addFloatingText('炮手登门', st.x, st.mountY + GameConfig.GATE_CANNON.topLocal + 20);
		hud.showToast(
			`${gateName}门顶炮就位：炮手 ${cannon.garrisonCount}/${cannon.garrisonCapacity}，有人才能开火。`,
			2.2
		);
	};

	const handleInteract = (optionIndex = 0) => {
		if (modalBlocking()) return;

		// 民居优先：站到民居投银点旁就是「投银起造 / 扩建民居」
		const houseIdx = houseInRange();
		if (houseIdx >= 0) {
			const house = gs.houses[houseIdx];
			if (house.level >= GameConfig.HOUSE_MAX_LEVEL) {
				hud.showToast(`民居已达最高等级，可住 ${house.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL} 人。`, 2.0);
				return;
			}
			const key = `HOUSE:${house.index}`;
			if (gs.hasProject('HOUSE_UPGRADE', key)) {
				hud.showToast('这间民居正在施工中。', 2.0);
				return;
			}
			const cost = houseUpgradeCost(house.level);
			const targetLevel = house.level + 1;
			// 民居扩建是唯一豁免工匠闸的工程：零工匠也能起工（工期照旧要等，见 requiresBuilder）
			throwSilverBuild('HOUSE_UPGRADE', key, house.x, cost, house.level <= 0 ? '起造民居' : '扩建民居', () =>
				beginProject(
					'HOUSE_UPGRADE',
					`民居 Lv.${targetLevel}`,
					house.x,
					GameConfig.CONSTRUCTION_SECONDS.HOUSE_UPGRADE,
					targetLevel,
					key
				)
			);
			return;
		}

		// 敌台优先于地标：塔不在 MAP_LANDMARKS 里，不先接管就会掉进下面「请靠近…」的死胡同
		const towerFocus = towerFocusAt(player.x);
		if (towerFocus !== undefined) {
			handleTowerInteract(towerFocus.id, optionIndex);
			return;
		}

		const landmark = player.findNearestLandmark();
		if (!landmark) {
			hud.showToast('请靠近宗祠、民居、水田、盐田、盐课司、内城水门、主城墙、东门或滩头后再交互', 2.0);
			return;
		}

		// 两头的倭寇码头：完好时那一侧成建制上岸（还会多运一船人），
		// 砸断那一侧只剩散兵摸上来；但每砸一下记一个人头债，当夜就连本带利还回来。
		// 注意：砸桥是「攻击」不是「交互」——用普通攻击或麒麟步打，
		// 走到跟前按 [E] 只做一件事：花银两把断桥修回来。
		if (landmark === 'WEST_PIER' || landmark === 'EAST_PIER') {
			const side: 'W' | 'E' = landmark === 'WEST_PIER' ? 'W' : 'E';
			const sideName = side === 'W' ? '西' : '东';
			const pierX = GameConfig.MAP_LANDMARKS[landmark].x;
			if (!gs.pierAlive(side)) {
				const cost = GameConfig.PIER.REPAIR_SILVER;
				if (!gs.spendSilver(cost)) {
					hud.showToast(`修栈桥要 ${cost} ${GameConfig.SILVER_NAME}，库里不够。`, 1.8);
					return;
				}
				gs.setPierHp(side, gs.pierHpOf(side) + GameConfig.PIER.REPAIR_AMOUNT);
				refreshEnvironmentVisuals();
				playFx(worldLayer, 'fx_levelup', pierX, GameConfig.GROUND_Y + 40, 0.6, 0.3, 20);
				hud.showToast(
					`${sideName}岸栈桥复工：贼船又能靠岸（那一侧也会多运一船人上来）。`,
					2.6
				);
			} else {
				hud.showToast(
					`栈桥 ${gs.pierHpOf(side)}/${gs.pierMaxHp}。要拆它就对着桥出拳 [空格] 或麒麟步 [J]，别按 [E]。`,
					2.0
				);
			}
			return;
		}

		if (landmark === 'ANCESTRAL_HALL') {
			// 三档与 interactHint 逐字对齐：0 投银招募族丁 / 1 置办【木锤】派工匠 / 2 升级宗祠。
			// 工匠从内城水门整段搬来这里（第十九轮：「宗祠可以招募工匠，别去门那了」）。
			if (optionIndex === 2) {
				if (gs.ancestralHallLevel >= GameConfig.ANCESTRAL_HALL_MAX_LEVEL) {
					hud.showToast('王氏宗祠已达最高等级！', 2.0);
					return;
				}
				const cost = GameConfig.ANCESTRAL_HALL_UPGRADE_BASE_COST * gs.ancestralHallLevel;
				if (gs.hasProject('HALL_UPGRADE')) {
					hud.showToast('宗祠正在施工中，等候工匠完工。', 2.0);
					return;
				}
				// 等级越高工期越长（+20%/级）
				const hallSeconds =
					GameConfig.CONSTRUCTION_SECONDS.HALL_UPGRADE * (1 + 0.2 * (gs.ancestralHallLevel - 1));
				throwSilverBuild('HALL_UPGRADE', 'HALL:UPGRADE', GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, cost, '宗祠营建', () =>
					beginProject(
						'HALL_UPGRADE',
						`宗祠 Lv.${gs.ancestralHallLevel + 1}`,
						GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x,
						hallSeconds,
						gs.ancestralHallLevel + 1
					)
				);
				return;
			}

			// 置办木锤：从内城水门整段搬来，落点改成宗祠中心。置办是买家伙什、不是营建，
			// 所以走裸 throwSilver，不碰工匠闸也不排工期；捡锤转职由 Villager 的捡工具机制负责。
			if (optionIndex === 1) {
				const cost = GameConfig.ROLES.BUILDER.toolCost;
				throwSilver('TOOL:BUILDER', GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, cost, '置办木锤', () => {
					spawnTool(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, 'BUILDER');
					addFloatingText('置办【木锤】', GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, GameConfig.GROUND_Y + 80);
				});
				return;
			}

			if (gs.freeSlots <= 0) {
				hud.showToast(
					`住不下了（住房 ${gs.housingCapacity} / 口粮可养 ${gs.foodCapacity}），请投银起造民居或多种粮。`,
					2.6
				);
				return;
			}
			if (gs.recruits.length >= GameConfig.RECRUIT_MAX_PENDING) {
				hud.showToast('已有族人正在赶来报到的路上，稍候。', 2.0);
				return;
			}
			throwSilver(
				'HALL:RECRUIT',
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x,
				GameConfig.RECRUIT_VILLAGER_COST,
				'招募族丁',
				() => {
					gs.startRecruit();
					hud.showToast(
						`已递帖招揽族人，${GameConfig.RECRUIT_SECONDS.toFixed(0)} 秒后到宗祠报到。`,
						2.0
					);
				}
			);
		} else if (landmark === 'WEST_PADDY' || landmark === 'EAST_PADDY') {
			const lmX = GameConfig.MAP_LANDMARKS[landmark].x;
			if (optionIndex === 1) {
				startReclaim(landmark, lmX);
				return;
			}
			const cost = GameConfig.ROLES.FARMER.toolCost;
			throwSilver('TOOL:FARMER', lmX, cost, '置办锄头', () => {
				spawnTool(lmX, 'FARMER');
				addFloatingText('置办【锄头】', lmX, GameConfig.GROUND_Y + 80);
			});
		} else if (landmark === 'SALT_OFFICE') {
			const officeX = GameConfig.MAP_LANDMARKS.SALT_OFFICE.x;
			const cost = GameConfig.ROLES.SALT_WORKER.toolCost;
			throwSilver('TOOL:SALT_WORKER', officeX, cost, '置办盐铲', () => {
				spawnTool(officeX, 'SALT_WORKER');
				addFloatingText('置办【盐铲】', officeX, GameConfig.GROUND_Y + 80);
			});
		} else if (landmark === 'INNER_GATE') {
			// 第三道门也要开合：水门是西墙唯一的门，行为与两道东门同构。
			// 开着 ⇒ 族丁能出城往西、西面贼兵也直穿门洞去叩宗祠；关着 ⇒ 必须先砸开铁闸。
			// 摘掉木锤后这一支只剩三档，与 interactHint 逐字对齐：
			// 0 开关水门 / 1 加固水门 / 2 修筑内城炮台（[E] 的默认档 = 开关水门）。
			if (optionIndex === 0) {
				if (gs.innerGateHp <= 0) {
					hud.showToast('内城水门已毁，需由筑城工匠修复后方可开关！', 2.0);
					return;
				}
				gs.innerGateOpen = !gs.innerGateOpen;
				soundSfx('gate_open');
				pulseNode(innerGateArtNode, 0.06, 0.32);
				playFx(worldLayer, 'fx_arrow_hit', GameConfig.MAP_LANDMARKS.INNER_GATE.x, GameConfig.GROUND_Y + 42, 0.35, 0.55, 16);
				hud.showToast(
					gs.innerGateOpen
						? '水门已开启，族丁可出城往西。西面贼兵也会直穿门洞。'
						: '水门已关闭，西墙挡贼：来敌得先砸开铁闸才能进口。',
					2.0
				);
				refreshEnvironmentVisuals();
				return;
			}
			if (optionIndex === 1) {
				if (gs.innerGateLevel >= GameConfig.INNER_GATE_MAX_LEVEL) {
					hud.showToast('内城水门已达最高坚固等级！', 2.0);
					return;
				}
				if (gs.hasProject('INNER_GATE_UPGRADE')) {
					hud.showToast('内城水门正在加固中。', 2.0);
					return;
				}
				throwSilverBuild(
					'INNER_GATE_UPGRADE',
					'GATE:INNER',
					GameConfig.MAP_LANDMARKS.INNER_GATE.x,
					GameConfig.INNER_GATE_UPGRADE_COST,
					'内城水门加固',
					() =>
						beginProject(
							'INNER_GATE_UPGRADE',
							`内城水门 Lv.${gs.innerGateLevel + 1}`,
							GameConfig.MAP_LANDMARKS.INNER_GATE.x,
							GameConfig.CONSTRUCTION_SECONDS.INNER_GATE_UPGRADE,
							gs.innerGateLevel + 1
						)
				);
				return;
			}
			if (optionIndex === 2) {
				const innerTower = towers.find((t) => t.state.id === 'INNER_TOWER');
				if (!innerTower) return;
				if (!innerTower.state.unlocked) {
					// 价格从 TOWER_SLOTS 来：以前这里写死 150 两（配置是 7 两），
					// 开局只有 8 两、八夜总合也买不起，看起来就像「炮塔没有交互」。
					const cost = innerTower.state.unlockCost;
					if (gs.hasProject('TOWER_UNLOCK', 'INNER_TOWER')) {
						hud.showToast('内城炮台正在施工中。', 2.0);
						return;
					}
					throwSilverBuild('TOWER_UNLOCK', 'TOWER:INNER_TOWER', innerTower.state.x, cost, '内城炮台营建', () =>
						beginProject(
							'TOWER_UNLOCK',
							'内城佛郎机炮台',
							innerTower.state.x,
							GameConfig.CONSTRUCTION_SECONDS.TOWER_UNLOCK,
							1,
							'INNER_TOWER'
						)
					);
				} else {
					const cost = GameConfig.TOWER_STATS.CANNON.upgradeCost;
					if (gs.hasProject('TOWER_UPGRADE', 'INNER_TOWER')) {
						hud.showToast('炮台正在升级中。', 2.0);
						return;
					}
					throwSilverBuild('TOWER_UPGRADE', 'TOWER:INNER_TOWER', innerTower.state.x, cost, '内城炮台升级', () =>
						beginProject(
							'TOWER_UPGRADE',
							`内城炮台 Lv.${innerTower.state.level + 1}`,
							innerTower.state.x,
							GameConfig.CONSTRUCTION_SECONDS.TOWER_UPGRADE,
							innerTower.state.level + 1,
							'INNER_TOWER'
						)
					);
				}
				return;
			}
			// 木锤已整段搬去王氏宗祠（那里新的 optionIndex === 1 档）：内门这一支到此为止，
			// 按 [E]（默认档 0）只会开关水门，在门那儿再也买不到锤子。
		} else if (landmark === 'MAIN_WALL') {
			// 三档与 interactHint 逐字对齐：0 长枪→乡兵 / 1 红绸拳谱→拳师 / 2 弓→弓手。
			// 弓手此前是全项目的孤儿职业：有完整实现、有美术、有城墙垛口，却没有一个 UI 入口。
			// 置办不是营建：走裸 throwSilver，不占工匠闸、不排工期；捡弓转职由 Villager 的捡工具机制负责。
			const role: VillagerRole = optionIndex === 2 ? 'ARCHER' : optionIndex === 1 ? 'KUNG_FU' : 'MILITIA';
			const cfg = GameConfig.ROLES[role];
			throwSilver(`TOOL:${role}`, GameConfig.MAP_LANDMARKS.MAIN_WALL.x, cfg.toolCost, `置办${cfg.toolName}`, () => {
				spawnTool(GameConfig.MAP_LANDMARKS.MAIN_WALL.x, role);
				addFloatingText(
					`置办【${cfg.toolName}】`,
					GameConfig.MAP_LANDMARKS.MAIN_WALL.x,
					GameConfig.GROUND_Y + 80
				);
			});
		} else if (landmark === 'EAST_GATE') {
			// [E] 的第三件事：门顶架炮 / 派炮手（interactHint 早就答应了这句）
			if (optionIndex === 2) {
				handleGateCannon('EAST_GATE', '内门');
				return;
			}
			if (optionIndex === 1) {
				if (gs.eastGateLevel >= GameConfig.EAST_GATE_MAX_LEVEL) {
					hud.showToast('东门瓮城已达最高坚固等级！', 2.0);
					return;
				}
				const cost = GameConfig.EAST_GATE_UPGRADE_BASE_COST * gs.eastGateLevel;
				if (gs.hasProject('EAST_GATE_UPGRADE')) {
					hud.showToast('东门瓮城正在加固中。', 2.0);
					return;
				}
				const gateSeconds =
					GameConfig.CONSTRUCTION_SECONDS.EAST_GATE_UPGRADE * (1 + 0.15 * (gs.eastGateLevel - 1));
				throwSilverBuild('EAST_GATE_UPGRADE', 'GATE:EAST', GameConfig.MAP_LANDMARKS.EAST_GATE.x, cost, '东门加固', () =>
					beginProject(
						'EAST_GATE_UPGRADE',
						`东门 Lv.${gs.eastGateLevel + 1}`,
						GameConfig.MAP_LANDMARKS.EAST_GATE.x,
						gateSeconds,
						gs.eastGateLevel + 1
					)
				);
				return;
			}

			if (gs.eastGateHp <= 0) {
				hud.showToast('东门已毁，需由筑城工匠修复后方可开关！', 2.0);
				return;
			}
			gs.eastGateOpen = !gs.eastGateOpen;
			soundSfx('gate_open');
			pulseNode(gateArtNode, 0.06, 0.32);
			playFx(worldLayer, 'fx_arrow_hit', GameConfig.MAP_LANDMARKS.EAST_GATE.x, GameConfig.GROUND_Y + 42, 0.35, 0.55, 16);
			hud.showToast(gs.eastGateOpen ? '东门已开启，族丁可出城拾荒。' : '东门已关闭，瓮城严阵以待！', 2.0);
			refreshEnvironmentVisuals();
		} else if (landmark === 'EAST_OUTER_GATE') {
			// 外门以前根本没有交互分支：interactHint 写了三件事，面板上一件都没有，
			// outerGateLevel 也恒为 1（没有涨的机会）。这里把三件事全部接上。
			if (optionIndex === 2) {
				handleGateCannon('EAST_OUTER_GATE', '外门');
				return;
			}
			if (optionIndex === 1) {
				if (gs.outerGateLevel >= GameConfig.EAST_OUTER_GATE_MAX_LEVEL) {
					hud.showToast('外门已达最高坚固等级！', 2.0);
					return;
				}
				const cost = GameConfig.EAST_OUTER_GATE_UPGRADE_BASE_COST * gs.outerGateLevel;
				if (gs.hasProject('OUTER_GATE_UPGRADE')) {
					hud.showToast('外门正在加固中。', 2.0);
					return;
				}
				const outerSeconds =
					GameConfig.CONSTRUCTION_SECONDS.OUTER_GATE_UPGRADE * (1 + 0.15 * (gs.outerGateLevel - 1));
				throwSilverBuild('OUTER_GATE_UPGRADE', 'GATE:OUTER', GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x, cost, '外门加固', () =>
					beginProject(
						'OUTER_GATE_UPGRADE',
						`外门 Lv.${gs.outerGateLevel + 1}`,
						GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x,
						outerSeconds,
						gs.outerGateLevel + 1
					)
				);
				return;
			}

			if (gs.outerGateHp <= 0) {
				hud.showToast('外门已毁，需由筑城工匠修复后方可开关！', 2.0);
				return;
			}
			gs.outerGateOpen = !gs.outerGateOpen;
			soundSfx('gate_open');
			refreshEnvironmentVisuals();
			// 开关外门不是只看个样子：GameState.getFrontDefenseX 会因为它而把前线推到外门
			hud.showToast(
				gs.outerGateOpen
					? '外门已开启，瓮城放行。贼兵也会直接冲到内门跟前。'
					: '外门已关闭，贼兵得先砸开大门才能进口袋。',
				2.4
			);
		} else if (landmark === 'WEST_SALT_FLAT' || landmark === 'EAST_SALT_FLAT') {
			// 第十九轮：这一档原先是「盐田炮台营建」。两座塔已从 TOWER_SLOTS 整条撤掉，
			// 那段 towers.find(...) 永远找不到人，是彻头彻尾的死代码 —— 也正是用户抱怨
			// 「盐场交互实际上是给炮台了」的确切位置。现在按 interactHint 那句
			// 「置办【盐铲】派灶户晒盐 / 投银升级盐田 / 重布滩头鹿砦」拆成三档，逐字对上。
			const lmX = GameConfig.MAP_LANDMARKS[landmark].x;
			if (optionIndex === 1) {
				startReclaim(landmark, lmX);
				return;
			}
			if (optionIndex === 2) {
				// 重布滩头鹿砦：**裸 throwSilver** —— 陷阱不占筑城工匠、不排工期（设计决策写在
				// GameConfig.TRAP 的注释里），所以绝不能走 throwSilverBuild 那道工匠闸。
				const trap = traps.find((t) => t.homeLandmark === landmark);
				if (trap === undefined) {
					hud.showToast('这一滩的鹿砦不在册（TRAP.SLOTS 少配了一处）。', 2.4);
					return;
				}
				const before = trap.snapshot;
				const rearmCost = GameConfig.TRAP.rearmCost;
				throwSilver(`TRAP:${before.id}`, before.x, rearmCost, '重布鹿砦', () => {
					trap.rearm();
					addFloatingText('滩头鹿砦已重布', before.x, GameConfig.GROUND_Y + 46);
					soundSfx('upgrade');
					// 未损坏也允许重布（当作提前补强），但 toast 必须说清当前磨损状态，
					// 免得玩家花 4 两把一件全新的东西「补」了一遍却不知道省下了什么。
					hud.showToast(
						before.broken
							? `鹿砦已重布：先前磨穿的 ${before.wear}/${before.durability} 点补齐，尖木重新插满滩头。`
							: `鹿砦提前补强：原先已磨 ${before.wear}/${before.durability} 点（本还能再磨 ${before.durability - before.wear} 人），现回满 ${before.durability} 点。`,
						3.0
					);
				});
				return;
			}
			if (optionIndex === 0) {
				// 置办盐铲：扣钱方式与参数与盐课司那一档同源（共用捐银池 key 'TOOL:SALT_WORKER'）
				const toolCost = GameConfig.ROLES.SALT_WORKER.toolCost;
				throwSilver('TOOL:SALT_WORKER', lmX, toolCost, '置办盐铲', () => {
					spawnTool(lmX, 'SALT_WORKER');
					addFloatingText('置办【盐铲】', lmX, GameConfig.GROUND_Y + 80);
				});
				return;
			}
			// 兜底：面板只发 0/1/2，走到这里说明有人加了新档位却没接实现
			let saltCount = 0;
			for (const v of villagers) {
				if (!v.dead && v.role === 'SALT_WORKER') saltCount++;
			}
			hud.showToast(
				`灶户 ${saltCount} 名往来盐田背盐（每趟 ${GameConfig.SALT_FETCH.tripSilver} 银，田越熟出盐越多），天黑前务必召回！`,
				3.0
			);
		} else if (landmark === 'EAST_COAST' || landmark === 'WEST_COAST') {
			hud.showToast('滩头：倭寇由此东西两面登岸，天亮后便会涌入城外。', 2.6);
		}
	};

	// 选卡实现的转发口：真正的实现在 hud 之后就位（见下面 rogueChooseImpl = ...）。
	// 为什么要拐一道：TSTL 按源序出 Lua，写在 hud 之前的函数体若直接引用 hud，
	// 落到的是一个当时还不存在的 local（运行时 nil）；而 HudLayer 的回调又必须在构造时就能拿到。
	let rogueChooseImpl: (id: string) => void = () => {};

	const hud = new HudLayer({
		onSkipDay: () => {
			if (!modalBlocking() && gs.phase === 'DAY') {
				startNightPhase();
			}
		},
		onInteract: (optionIndex) => handleInteract(optionIndex),
		onTowerInteract: (towerId, optionIndex) => handleTowerInteract(towerId, optionIndex),
		onLightAttack: () => lightAttack(),
		onQilinStep: () => {
			if (modalBlocking()) return;
			const fromX = player.x;
			const res = player.triggerQilinStep(enemies);
			if (res.triggered) {
				addFloatingText('王家拳·麒麟步！', player.x, GameConfig.GROUND_Y + 108, 0xfff6ad55);
				qilinAttack(fromX);
			}
		},
		onRally: () => {
			if (modalBlocking()) return;
			const res = player.triggerRally(villagers);
			if (res.triggered) {
				hud.showToast(`鸣鼓集结！已召回/集结 ${res.recalledCount} 名族丁。`, 2.0);
			}
		},
		onBribe: () => bribeNearestEnemy(),
		onVictoryModalConfirm: () => {
			waitingVictoryModal = false;
			syncRogueProbeGate();
			gs.day++;
			gs.phase = 'DAY';
			// 装载本局白昼秒数（难度旋钮），不再写死 DAY_DURATION：普通档要天天长一半
			gs.dayTimer = gs.dayDuration;
			gs.duskWarned = false;
			spawnDailyScavenges();
			refreshEnvironmentVisuals();
			soundBgm('day');
		},
		/** 肉鸽三选一的选卡口：id 一定来自当前面上那张卡（HUD 不写死卡名，只传 ROGUE_CARDS 的 id） */
		onRogueChoose: (id: string) => rogueChooseImpl(id),
	});
	scene.addChild(hud.node);

	// ---- 肉鸽三选一弹窗：开面 / 关面 / 选定 ----
	const closeRogueModal = (): void => {
		waitingRogueModal = false;
		hud.hideRogueModal();
		syncRogueProbeGate();
	};

	/**
	 * 把欠下的升级选择摊成三选一。
	 * ⚠ 软锁防线（致命级）：弹面前先判候选是否为空。十张卡全叠满时 rollRogueOffer()
	 *   返回空表，那时弹面就是一块点不动的死板 —— 直接把欠账清掉、念一句，不立面。
	 */
	const openRogueModal = (): void => {
		if (gs.roguePending <= 0) return;
		if (gs.rogueOffer.length === 0) gs.rollRogueOffer();
		if (gs.rogueOffer.length === 0) {
			gs.roguePending = 0;
			closeRogueModal();
			hud.showToast('强化已尽，此级无增益。', 2.6);
			return;
		}
		waitingRogueModal = true;
		hud.showRogueModal(gs.rogueOffer, gs.roguePending);
		syncRogueProbeGate();
	};

	rogueChooseImpl = (id: string): void => {
		// 面没立着就不许选：免得别处绕过弹面偷拿强化
		if (!waitingRogueModal) return;
		if (gs.chooseRogue(id)) {
			// B 路口径：强化层数变了，把铜皮铁骨新增的上限补成当前气血
			player.onRogueChanged();
			const card = rogueCardById(id);
			if (card !== undefined) {
				hud.showToast(`得强化「${card.name}」×${gs.rogueStack(id)} —— ${card.desc}`, 2.8);
			}
		}
		// 选定即扣欠账，不给二次机会：还有余量就接着摊一批，没有就关面解闸
		if (gs.roguePending > 0 && gs.rogueOffer.length > 0) {
			hud.showRogueModal(gs.rogueOffer, gs.roguePending);
		} else {
			// 卡池抽干了却还欠着：当场清账，不留悬账
			if (gs.roguePending > 0) gs.roguePending = 0;
			closeRogueModal();
		}
	};

	// 探针出口登记（只镜像、只给引用，游戏逻辑不读）
	RogueProbe.live = true;
	RogueProbe.hud = hud;
	RogueProbe.player = player;
	RogueProbe.enemies = enemies;
	RogueProbe.openRogue = () => openRogueModal();
	RogueProbe.closeRogue = () => closeRogueModal();
	syncRogueProbeGate();
	refreshEnvironmentVisuals();
	soundBgm('day');

	// 窗口尺寸变化时重排 HUD 与背景（不重建场景，避免丢失游戏进度）
	SceneManager.setRelayout(() => {
		worldLayer.anchor = Vec2(0, 0);
		worldLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height);
		hud.relayout();
		refreshEnvironmentVisuals();
	});

	// 主循环 update 调度
	scene.schedule((dt: number) => {
		// 全局节奏：把 dt 整体乘上 GAME_SPEED，移动 / 攻速 / 工期 / 招募 /
		// 日夜循环 / 动画会一起放慢，手感一致。
		const clampedDt = Math.min(dt, 0.05) * GameConfig.GAME_SPEED;
		tickFx(clampedDt);
		tickWater(clampedDt);
		// 城门铁闸：帧级缓动升降（闸门作为独立杆件滑进气槽，不再换图不硬跳）
		tickGate(dt);

		if (waitingVictoryModal) {
			const boss = findBoss(enemies);
			hud.update(
				clampedDt,
				player.findNearestLandmark(),
				enemies.length,
				boss !== undefined ? boss.hp : 0,
				boss !== undefined ? boss.maxHp : 0,
				boss !== undefined ? GameConfig.ENEMIES.BOSS.name : ''
			);
			return false;
		}

		// 软锁防线第二道：面立着而候选已空（卡池在这一次选完被抽干、或被别处清掉）
		// —— 立刻关面解闸，本帧照常推进模拟，绝不让游戏停在一块点不动的板上。
		if (waitingRogueModal && gs.rogueOffer.length === 0) {
			gs.roguePending = 0;
			closeRogueModal();
			hud.showToast('强化已尽，此级无增益。', 2.4);
		}

		// 肉鸽三选一：照胜利战报的范式掐住模拟（贼兵 / 族丁 / 工期 / 昼夜一律不推进），
		// 但 tickGate 已在上面跑过、hud.update 在这里照跑 —— 否则弹窗自己点不动。
		if (waitingRogueModal) {
			const boss = findBoss(enemies);
			hud.update(
				clampedDt,
				player.findNearestLandmark(),
				enemies.length,
				boss !== undefined ? boss.hp : 0,
				boss !== undefined ? boss.maxHp : 0,
				boss !== undefined ? GameConfig.ENEMIES.BOSS.name : ''
			);
			return false;
		}

		// 1. 玩家输入与移动
		let moveInput = 0;
		if (Keyboard.isKeyPressed(KeyName.A) || Keyboard.isKeyPressed(KeyName.Left)) moveInput -= 1;
		if (Keyboard.isKeyPressed(KeyName.D) || Keyboard.isKeyPressed(KeyName.Right)) moveInput += 1;

		if (Keyboard.isKeyDown(KeyName.E)) handleInteract(0);
		// 普通攻击：空格或 L（按下即出，不等释放），快节奏连段
		if (Keyboard.isKeyPressed(KeyName.Space) || Keyboard.isKeyPressed(KeyName.L)) lightAttack();
		if (Keyboard.isKeyDown(KeyName.J)) {
			const fromX = player.x;
			const res = player.triggerQilinStep(enemies);
			if (res.triggered) {
				addFloatingText('王家拳·麒麟步！', player.x, GameConfig.GROUND_Y + 108, 0xfff6ad55);
				qilinAttack(fromX);
			}
		}
		if (Keyboard.isKeyDown(KeyName.K)) {
			const res = player.triggerRally(villagers);
			if (res.triggered) {
				hud.showToast(`鸣鼓集结！已召回/集结 ${res.recalledCount} 名族丁。`, 2.0);
			}
		}
		if (Keyboard.isKeyDown(KeyName.F)) bribeNearestEnemy();

		const nearestLandmark = player.update(clampedDt, moveInput);
		// 主角脚下标记：镜头拉近、人一多，一眼就能认出王叔杲
		playerMarkDraw.clear();
		// 主角脚下不再画黄色光圈/横线：不再用标记圈人，靠美术和镜头认主角
		for (const t of towers) t.setNearby(Math.abs(t.state.x - player.x) < 300);

		// 探路：只有主角王叔杲亲自走到未探明地界才算「探明」（族丁不算，但他们仍能从雾里被看见）
		revealFogAround([player.x]);

		// 2. 摄像机平滑跟随 + 三层视差滚动（按可视区域宽度动态限幅）
		const halfView = Screen.width / 2;
		const targetCamX = Math.max(
			halfView,
			Math.min(GameConfig.MAP_WIDTH - halfView, player.x)
		);
		cameraX += (targetCamX - cameraX) * Math.min(1, clampedDt * 8);
		const scroll = GameConfig.SCREEN_WIDTH / 2 - cameraX;
		const offset = Screen.offsetX + scroll;
		worldLayer.x = offset;
		midLayer.x = Screen.offsetX + scroll * 0.55;
		farLayer.x = Screen.offsetX + scroll * 0.25;

		// 3. 日夜状态机与波次刷怪
		if (gs.phase === 'DAY') {
			gs.dayTimer -= clampedDt;
			if (!gs.duskWarned && gs.dayTimer <= GameConfig.DUSK_WARNING_TIME) {
				gs.duskWarned = true;
				hud.showToast(GameConfig.HISTORICAL_QUOTES.DUSK_WARNING, 4.0);
			}
			if (gs.dayTimer <= 0) {
				startNightPhase();
			}
		} else {
			nightElapsed += clampedDt;
			const remainingQueue: PendingSpawn[] = [];
			for (const item of spawnQueue) {
				if (nightElapsed >= item.triggerTime) {
					const enemy = new Enemy(
						item.enemyType,
						item.side === 'E' ? GameConfig.SPAWN_EAST_X : GameConfig.SPAWN_WEST_X,
						item.side
					);
					enemies.push(enemy);
					worldLayer.addChild(enemy.node);
				} else {
					remainingQueue.push(item);
				}
			}
			spawnQueue = remainingQueue;

			// 夜晚作战粮草消耗
			foodConsumeTimer += clampedDt;
			if (foodConsumeTimer >= GameConfig.FOOD_CONSUME_INTERVAL) {
				foodConsumeTimer -= GameConfig.FOOD_CONSUME_INTERVAL;
				const combatCount =
					gs.getRoleCount('MILITIA') + gs.getRoleCount('KUNG_FU');
				if (combatCount > 0) {
					const wasLow = gs.isLowFood;
					gs.consumeFood(combatCount * GameConfig.FOOD_CONSUME_PER_COMBAT_UNIT);
					if (!wasLow && gs.isLowFood) {
						hud.showToast(GameConfig.HISTORICAL_QUOTES.LOW_FOOD_WARNING, 3.5);
					}
				}
			}
		}

		// 4. 城外散落物资拾取检测
		for (const item of scavenges) {
			if (item.collected) continue;
			let pickerX: number | undefined = undefined;
			if (Math.abs(player.x - item.x) <= 42) {
				pickerX = player.x;
			} else {
				for (const v of villagers) {
					if (!v.dead && Math.abs(v.x - item.x) <= 36) {
						pickerX = v.x;
						break;
					}
				}
			}
			if (pickerX !== undefined) {
				item.collected = true;
				item.node.removeFromParent();
				if (item.kind === 'SALT') {
					gs.addSilver(GameConfig.SCAVENGE_SALT_SILVER);
					addFloatingText(`+${GameConfig.SCAVENGE_SALT_SILVER} 白银`, item.x, GameConfig.GROUND_Y + 60);
				} else {
					if (gs.eastGateHp < gs.eastGateMaxHp) {
						gs.eastGateHp = Math.min(gs.eastGateMaxHp, gs.eastGateHp + GameConfig.SCAVENGE_WOOD_REPAIR);
					} else {
						gs.ancestralHallHp = Math.min(gs.ancestralHallMaxHp, gs.ancestralHallHp + GameConfig.SCAVENGE_WOOD_REPAIR);
					}
					addFloatingText(`+${GameConfig.SCAVENGE_WOOD_REPAIR} 修复`, item.x, GameConfig.GROUND_Y + 60, 0xff68d391);
				}
			}
		}

		// 4.5 营建工程：先按在场工匠数推进工期，再结算完工
		for (const p of gs.projects) p.workers = 0;
		for (const v of villagers) {
			if (v.dead || v.role !== 'BUILDER') continue;
			let best: BuildProject | undefined = undefined;
			let bestDist = GameConfig.BUILD_SITE_RADIUS;
			for (const p of gs.projects) {
				const d = Math.abs(p.x - v.x);
				if (d <= bestDist) {
					bestDist = d;
					best = p;
				}
			}
			if (best !== undefined) best.workers++;
		}
		const finishedProjects = gs.tickProjects(clampedDt);
		for (const p of finishedProjects) completeProject(p);
		syncProjectViews(clampedDt);

		// 5. 更新所有实体
		for (const v of villagers) {
			v.update(clampedDt, {
				phase: gs.phase,
				dayTimer: gs.dayTimer,
				enemies,
				tools,
				projects: gs.projects,
				playerInAura: (vx) => player.isInAura(vx),
				onProduceResource: (kind, amount, vx) => {
					addFloatingText(
						kind === 'FOOD' ? `+${amount} 粮` : `+${amount} 银`,
						vx,
						GameConfig.GROUND_Y + 72,
						kind === 'FOOD' ? 0xff68d391 : 0xfff6e05e
					);
					if (kind === 'SILVER' && amount >= GameConfig.SALT_FETCH.tripSilver) {
						addFloatingText(
							GameConfig.HISTORICAL_QUOTES.SALT_HAUL_ARRIVED,
							vx,
							GameConfig.GROUND_Y + 96,
							0xffe2e8f0
						);
					}
				},
				onRepairBuilding: (amount, vx) => {
					addFloatingText(`+${amount} 修筑`, vx, GameConfig.GROUND_Y + 72, 0xff63b3ed);
				},
				onSaltGathered: (vx) => {
					addFloatingText('装满盐担', vx, GameConfig.GROUND_Y + 72, 0xffe2e8f0);
					playFx(worldLayer, 'fx_recruit', vx, GameConfig.GROUND_Y + 46, 0.3, 0.3, 6);
				},
				onCargoDropped: (vx) => {
					spawnScavenge(vx, 'SALT');
					addFloatingText('弃担逃命！', vx, GameConfig.GROUND_Y + 72, 0xfffc8181);
				},
			});
		}

		// 5.2 招募读秒：到岗即生成族丁
		const arrivedRecruits = gs.tickRecruits(clampedDt);
		for (let i = 0; i < arrivedRecruits; i++) {
			soundSfx('recruit');
			spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 30, 'IDLE');
			addFloatingText(
				'+1 族丁',
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x,
				GameConfig.GROUND_Y + 120,
				0xff9ae6b4
			);
		}

		// 5.3 民居添丁：住房与粮食都有余裕时，民居自己慢慢走出人来（比交银招募慢得多）
		const bornFromHouses = gs.tickHouses(clampedDt);
		for (const born of bornFromHouses) {
			soundSfx('recruit');
			spawnVillager(born.x, 'IDLE');
			addFloatingText('+1 族丁', born.x, GameConfig.GROUND_Y + 110, 0xff9ae6b4);
		}

		// 清理阵亡族丁并同步快照（背着盐被杀 → 盐担失落城外）
		for (let i = villagers.length - 1; i >= 0; i--) {
			const v = villagers[i];
			if (!v.dead) continue;
			if (v.carrying) {
				spawnScavenge(v.x, 'SALT');
				addFloatingText(
					GameConfig.HISTORICAL_QUOTES.SALT_HAUL_LOST,
					v.x,
					GameConfig.GROUND_Y + 80,
					0xfffc8181
				);
			}
			villagers.splice(i, 1);
		}
		gs.villagers = villagers.map((v) => ({
			id: v.id,
			role: v.role,
			hp: v.hp,
			maxHp: v.maxHp,
			x: v.x,
		}));

		for (const t of towers) {
			t.update(clampedDt, enemies);
		}

		// 5.8 滩头鹿砦：先施加减速与地形伤，再让贼兵带着这一帧的减速走。
		// 顺序反过来的话，出带子的那一帧会先拿全额速度跑完位移、再被补上一个减速，
		// 实测位移就会比 moveSpeed × slowScale 多出一帧的量。
		// ⚠ 陷阱的 DrawNode 只在磨损档位变化时重画自己那一张（见 Trap.refreshVisual），
		// 不参与「每帧 clear + 各自画」的节奏 ⇒ 不会与 waterDraw / rippleDraw 互相抹掉。
		for (const trap of traps) {
			trap.tick(clampedDt, enemies);
		}

		for (const e of enemies) {
			e.update(clampedDt, villagers);
		}
		// 5.95 击杀结算：经验 / 饮血 / 缴获 —— 在「死亡成立」的那一刻入账，不在下面 splice 处。
		// 为什么不在 splice 处：那一支的条件把 escaped（买通退兵、坠海逃走）与 dead 混在同一句里，
		// 在那儿给经验会把「根本没打死」的也算成战功；而且尸体要等倒地动画放完才走那一支，
		// 等于把入账拖到 0.7s 之后，玩家早已忘了是谁死的。逃走的一律 0 经验。
		for (const e of enemies) {
			const reward = settleEnemyDeath(e, player);
			if (reward.xp > 0) {
				addFloatingText(`+${reward.xp} 功`, e.x, GameConfig.GROUND_Y + 92, 0xff9ae6b4);
			}
			if (reward.heal > 0) {
				addFloatingText(`+${reward.heal} 气血`, player.x, GameConfig.GROUND_Y + 122, 0xff68d391);
			}
			if (reward.silver > 0) {
				addFloatingText(`+${reward.silver} ${GameConfig.SILVER_NAME}`, player.x, GameConfig.GROUND_Y + 106, 0xfff6e05e);
			}
			if (reward.levels > 0) {
				// 升级那一刻的演出：沿用已把 fx_levelup 挂在主角身上的那套参数形状
				playFx(worldLayer, 'fx_levelup', player.x, GameConfig.GROUND_Y + 110, 0.5, 0.3, 12);
				hud.showToast(
					`${GameConfig.PLAYER.name} 境界提升 · Lv.${gs.playerLevel}（+${reward.levels} 级，择一强化）`,
					2.6
				);
				openRogueModal();
			}
		}
		// 场上一个贼兵都不剩就把击杀台账清空：尸体引用留着就是把上一战的账带到下一战
		if (enemies.length === 0) clearKillLedger();

		for (let i = enemies.length - 1; i >= 0; i--) {
			if (enemies[i].escaped || (enemies[i].dead && enemies[i].dying === 0)) enemies.splice(i, 1);
		}

		// 6.2 投银抛物线：银袋飞完落地，化一小簇银光
		for (let i = silverThrows.length - 1; i >= 0; i--) {
			const bag = silverThrows[i];
			bag.t += clampedDt / GameConfig.THROW_SECONDS;
			if (bag.t >= 1) {
				playFx(worldLayer, 'fx_levelup', bag.x1, GameConfig.GROUND_Y + 38, 0.26, 0.2, 6);
				bag.node.removeFromParent();
				silverThrows.splice(i, 1);
				continue;
			}
			bag.node.x = bag.x0 + (bag.x1 - bag.x0) * bag.t;
			bag.node.y =
				bag.y0 + (bag.y1 - bag.y0) * bag.t + Math.sin(bag.t * Math.PI) * 44;
		}

		// 6.3 钱袋飘银：银钱从钱袋往上飘，飘完化掉
		for (let i = silverRises.length - 1; i >= 0; i--) {
			const rise = silverRises[i];
			rise.t += clampedDt / 0.7;
			const k = Math.min(1, rise.t);
			const ease = 1 - (1 - k) * (1 - k);
			rise.node.y = GameConfig.GROUND_Y + 38 + ease * 58;
			rise.node.opacity = 1 - ease;
			rise.node.scaleX = 1 + ease * 0.35;
			if (k >= 1) {
				rise.node.removeFromParent();
				silverRises.splice(i, 1);
			}
		}

		// 6. 更新飘字
		for (let i = floatingTexts.length - 1; i >= 0; i--) {
			const ft = floatingTexts[i];
			ft.timer -= clampedDt;
			ft.label.y += 28 * clampedDt;
			if (ft.timer <= 0) {
				ft.label.removeFromParent();
				floatingTexts.splice(i, 1);
			}
		}

		// 7. 胜负判定
		if (gs.ancestralHallHp <= 0) {
			gs.isVictory = false;
			SceneManager.start('GAMEOVER');
			return true;
		}

		if (gs.phase === 'NIGHT' && spawnQueue.length === 0 && enemies.length === 0) {
			const wave = GameConfig.NIGHT_WAVES[gs.day - 1];
			gs.wavesCleared++;
			soundSfx('drum_rally');
			gs.addSilver(wave.rewardSilver);

			if (gs.day >= GameConfig.TOTAL_NIGHTS) {
				gs.isVictory = true;
				SceneManager.start('GAMEOVER');
				return true;
			}

			waitingVictoryModal = true;
			syncRogueProbeGate();
			hud.showVictoryModal(wave);
		}

		// 6.5 城外未归人数：黄昏看东门之外，入夜看内城水门之外
		let stragglers = 0;
		const safeLineX =
			gs.phase === 'NIGHT'
				? GameConfig.MAP_LANDMARKS.INNER_GATE.x
				: GameConfig.MAP_LANDMARKS.EAST_GATE.x;
		for (const v of villagers) {
			if (!v.dead && v.x > safeLineX) stragglers++;
		}
		if (
			gs.phase === 'DAY' &&
			gs.dayTimer <= GameConfig.DUSK_RETURN_SECONDS &&
			stragglers > 0 &&
			curfewWarnedDay !== gs.day
		) {
			curfewWarnedDay = gs.day;
			hud.showToast(GameConfig.HISTORICAL_QUOTES.CURFEW_WARNING, 3.4);
		}

		if (DEBUG_SEED && !probeSeeded) {
			probeSeeded = true;
			gs.silver = 5000;
			gs.food = 5000;
			// 两名背着盐的灶户被丢在远滩涂，天色马上转黄昏
			spawnVillager(4300, 'SALT_WORKER');
			spawnVillager(4520, 'SALT_WORKER');
			for (const v of villagers) {
				if (v.role === 'SALT_WORKER') {
					v.carrying = true;
					v.refreshVisual();
				}
			}
			spawnVillager(GameConfig.MAP_LANDMARKS.INNER_GATE.x, 'BUILDER');
			gs.dayTimer = 8;
		}
		probeTimer -= clampedDt;
		if (DEBUG_PROBE && probeTimer <= 0) {
			probeTimer = 1.0;
			const sw = villagers
				.filter((v) => v.role === 'SALT_WORKER')
				.map((v) => `${Math.round(v.x)}${v.carrying ? 'c' : ''}`);
			const bd = villagers.filter((v) => v.role === 'BUILDER').length;
			print(
				`PROBE d=${gs.day} ph=${gs.phase} t=${gs.dayTimer.toFixed(1)} pop=${gs.populationCount} sw=[${sw.join(
					','
				)}] builders=${bd} proj=${gs.projects.length} rec=${gs.recruits.length} straggle=${stragglers} enemy=${enemies.length} salv=${scavenges.length} hall=${gs.ancestralHallLevel} mor=${Math.round(
					gs.moraleBonus * 100
				)}/${Math.round(gs.moraleHpBonus * 100)} hpop=${gs.housingCapacity}/${gs.foodCapacity} houseLv=[${gs.houses
					.map((h) => h.level)
					.join(',')}] don=${donationSummary()}`
			);
		}

		const nightBoss = findBoss(enemies);
		hud.update(
			clampedDt,
			nearestLandmark,
			enemies.length,
			nightBoss !== undefined ? nightBoss.hp : 0,
			nightBoss !== undefined ? nightBoss.maxHp : 0,
			nightBoss !== undefined ? GameConfig.ENEMIES.BOSS.name : '',
			{
				projects: gs.projects.map((p) => ({
					label: p.label,
					pct: 1 - p.remain / Math.max(0.001, p.total),
					workers: p.workers,
				})),
				recruitRemain: gs.recruits.length > 0 ? gs.recruits[0].remain : 0,
				stragglers,
				housing: gs.housingCapacity,
				emptyLots: gs.houses.filter((h) => h.level <= 0).length,
				houseSpawn: gs.freeSlots > 0 ? gs.houseSpawnProgress : 0,
				donation: donationSummary(),
			},
			towerFocusAt(player.x),
			houseFocusAt()
		);
		return false;
	});

	return scene;
}
