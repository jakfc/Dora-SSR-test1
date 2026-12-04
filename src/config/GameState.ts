import {
	GameConfig,
	DifficultyId,
	difficultyProfile,
	DEFAULT_DIFFICULTY,
	rogueCardById,
	GateMountId,
	LandmarkId,
	ProjectKind,
	RogueCard,
	RogueStatKey,
	TowerType,
	VillagerRole,
} from 'src/config/GameConfig';

export type DayPhase = 'DAY' | 'NIGHT';

/** 在建工程：升级宗祠／加固城门／修筑敌台都不是瞬间完成，需要工期与工匠。 */
export interface BuildProject {
	kind: ProjectKind;
	towerId: string; // 敌台工程对应的 TowerState.id，非敌台工程为空串
	label: string; // 例：「王氏宗祠 Lv.3」
	x: number; // 施工点世界坐标（工匠据此站位）
	remain: number; // 剩余秒数
	total: number; // 总工期
	targetLevel: number;
	workers: number; // 在场工匠数（每帧刷新）
	hammerTimer: number; // 挥锤动画节拍
}

/** 招募队列：交银后原地读秒，到点族丁才到岗。 */
export interface RecruitJob {
	remain: number;
	total: number;
}

/** 民居：人口之源。人慢慢从这里添丁，也可花银子招募。 */
export interface HouseState {
	index: number;
	x: number;
	level: number;
	hp: number;
	maxHp: number;
}

export interface TowerState {
	id: string;
	x: number;
	type: TowerType;
	unlocked: boolean;
	/** 营建这塔的银两（来自 TOWER_SLOTS.unlockCost）：场景不能再写死价格，
		否则会出现「配置 7 两、实收 150 两」这种永远买不起的死交互 */
	unlockCost: number;
	level: number;
	hp: number;
	maxHp: number;
	/**
	 * 架在哪道门的门楼上（undefined = 地面 / 墙上敌台）。
	 * 门顶炮不进 HUD 的塔焦点表：站到门口按 [E] 必须是「开关门 / 加固 / 架炮」，
	 * 若被焦点表抢走就变成「派炮手」，门反倒开不了了 —— 那是比缺按钮更严重的割裂。
	 */
	gateMount?: GateMountId;
	/** 塔节点的世界 y：地面塔 = GROUND_Y，门顶炮 = 炮架底离地高度 */
	mountY: number;
	/** 弩口 / 炮口的局部高度（弹丸从这里出发，探针按同一个数断言炮口位置） */
	mouthY: number;
	/** 驻兵落脚的局部 y */
	deckY: number;
	/** 驻兵相对塔心的局部 x：门顶炮要让炮手站到炮侧，不骑在炮管上 */
	deckX: number;
}

export interface VillagerSnapshot {
	id: number;
	role: VillagerRole;
	hp: number;
	maxHp: number;
	x: number;
}

/**
 * 全局单例游戏状态
 */
export class GameState {
	private static _instance: GameState | undefined = undefined;

	public static get instance(): GameState {
		if (!GameState._instance) {
			GameState._instance = new GameState();
		}
		return GameState._instance;
	}

	// ---- 难度（标题面选定；reset() **保留**它，并据它派生资源与白昼）----
	public difficulty: DifficultyId = DEFAULT_DIFFICULTY;

	// 资源
	public silver = GameConfig.INITIAL_SILVER;
	public food = GameConfig.INITIAL_FOOD;

	// 日夜与波次
	public day = 1;
	public phase: DayPhase = 'DAY';
	/** 本局白昼秒数（难度旋钮）；每天亮从它重新装载 dayTimer */
	public dayDuration = GameConfig.DAY_DURATION;
	public dayTimer = GameConfig.DAY_DURATION;
	public duskWarned = false;

	// ---- 主角修行：经验 / 等级 / 肉鸽强化 ----
	public playerXp = 0;
	public playerLevel = 1;
	/** 已选强化 id → 层数；没选过的 id 不入表（取值一律走 rogueStack） */
	public rogueStacks: Record<string, number> = {};
	/** 升级那一刻摊开的候选卡 id，选定后清空 */
	public rogueOffer: string[] = [];
	/** 欠着几次选择（连升两级只弹一回面，选完一张接着摊下一批） */
	public roguePending = 0;

	// 核心建筑与防线
	public ancestralHallLevel = 1;
	public ancestralHallMaxHp = GameConfig.ANCESTRAL_HALL_BASE_HP;
	public ancestralHallHp = GameConfig.ANCESTRAL_HALL_BASE_HP;

	public innerGateLevel = 1;
	public innerGateMaxHp = GameConfig.INNER_GATE_BASE_HP;
	public innerGateHp = GameConfig.INNER_GATE_BASE_HP;
	// ---- 内城水门（西墙唯一的门）----
	// 与东门瓮城那两道门说同一种话：开着的时侯族丁能出城、贼兵也能直穿而过；
	// 关着且完好时西面来敌必须先砸开门（Enemy 的叩门分支），getWestDefenseX 据此推前线。
	public innerGateOpen = true;

	public eastGateLevel = 1;
	public eastGateMaxHp = GameConfig.EAST_GATE_BASE_HP;
	public eastGateHp = GameConfig.EAST_GATE_BASE_HP;
	public eastGateOpen = true;

	// ---- 东向瓮城外门（大门，先挨打的那道）----
	// 外门与内门各自独立耐久：外门破后贼兵掉进口袋，还要再凿一次内门。
	public outerGateLevel = 1;
	public outerGateMaxHp = GameConfig.EAST_OUTER_GATE_BASE_HP;
	public outerGateHp = GameConfig.EAST_OUTER_GATE_BASE_HP;
	public outerGateOpen = true;

	// ---- 两头的倭寇码头 ----
	// 血量 > 0 就是栈桥还好好的：那一侧的贼船能靠岸、夜暂成建制。
	// 被打到 0 就是栈桥断了：那一侧只能来散兵。修回来又变成建制夜暂。
	public pierMaxHp = GameConfig.PIER.MAX_HP;
	public westPierHp = GameConfig.PIER.MAX_HP;
	public eastPierHp = GameConfig.PIER.MAX_HP;

	public pierHpOf(side: 'W' | 'E'): number {
		return side === 'W' ? this.westPierHp : this.eastPierHp;
	}

	public setPierHp(side: 'W' | 'E', hp: number): void {
		const clamped = Math.max(0, Math.min(this.pierMaxHp, Math.round(hp)));
		if (side === 'W') this.westPierHp = clamped;
		else this.eastPierHp = clamped;
	}

	/** 这一侧还有没有能靠船的码头 */
	public pierAlive(side: 'W' | 'E'): boolean {
		return this.pierHpOf(side) > 0;
	}

	/**
	 * 拆码头欠下的血债：入夜后这一侧要额外还回来的人数。
	 * 砸一锤记 1 人，拆断那一刻再额外记 REVENGE_COUNT 人。
	 */
	public pierRevenge = { W: 0, E: 0 };

	public addPierRevenge(side: 'W' | 'E', count: number): void {
		if (count <= 0) return;
		this.pierRevenge[side] += count;
	}

	/** 取走并清零某一侧的报复人数 */
	public takePierRevenge(side: 'W' | 'E'): number {
		const n = this.pierRevenge[side];
		this.pierRevenge[side] = 0;
		return n;
	}

	public towers: TowerState[] = [];

	// 营建工程与招募队列
	public projects: BuildProject[] = [];
	public recruits: RecruitJob[] = [];

	// 族丁快照列表（由实体管理器同步，供 HUD 与跨系统读取）
	public villagers: VillagerSnapshot[] = [];

	/** 民居（人口容量 + 自然添丁） */
	public houses: HouseState[] = [];
	/** 可开垦地块等级（LandmarkId → 已开垦等级，0 = 荒地未开垦） */
	public landLevels: Record<string, number> = {};
	/** 地图迷雾：已探索的迷雾区 id */
	public explored: Record<string, boolean> = {};
	/** 已投入的银两（按目标 id 累计，例：'HALL'、'EAST_GATE'、'TOWER:INNER_TOWER'、'HOUSE:0'） */
	public donations: Record<string, number> = {};
	/** 民居自然添丁计时 */
	private houseSpawnTimer = 0;
	/** 下一名新丁从哪间民居出现（轮流） */
	private houseSpawnCursor = 0;

	// 战绩统计
	public totalKills = 0;
	public wavesCleared = 0;
	public toolsCrafted = 0;
	public silverEarned = 0;
	public isVictory = false;

	private constructor() {
		this.reset();
	}

	/**
	 * 选定难度并立刻把旋钮落进本局（标题面用）。
	 * ⚠ 游戏中途调用会重写银钱与白昼，所以只应该在 TITLE 场景按；
	 *   与 reset() 的调用顺序不限（reset 也从当前难度派生，两边幂等）。
	 */
	public setDifficulty(id: DifficultyId): void {
		this.difficulty = id;
		const profile = difficultyProfile(id);
		this.silver = profile.initialSilver;
		this.dayDuration = profile.dayDuration;
		this.dayTimer = profile.dayDuration;
	}

	/** 某张强化已叠几层（没选过 = 0） */
	public rogueStack(id: string): number {
		return this.rogueStacks[id] ?? 0;
	}

	/** 升到下一级还需多少经验；等级封顶返回 0 */
	public xpToNext(): number {
		const cfg = GameConfig.PLAYER_XP;
		if (this.playerLevel >= cfg.maxLevel) return 0;
		return Math.round(cfg.base * Math.pow(cfg.growth, this.playerLevel - 1));
	}

	/**
	 * 加经验并结算升级，返回本次触发的升级次数（0 = 只是攒经验）。
	 * 封顶后不再累积（不存尾数，免得解封时瞬间连升好几级）。
	 */
	public addXp(amount: number): number {
		const cfg = GameConfig.PLAYER_XP;
		if (amount <= 0) return 0;
		if (this.playerLevel >= cfg.maxLevel) return 0;
		this.playerXp += amount;
		let levels = 0;
		// 一笔经验吃穿多级是允许的（杀了个倭酋统领），所以用 while 逐层扣
		while (this.playerLevel < cfg.maxLevel && this.playerXp >= this.xpToNext()) {
			this.playerXp -= this.xpToNext();
			this.playerLevel += 1;
			levels += 1;
		}
		if (levels > 0) {
			this.roguePending += levels;
			if (this.rogueOffer.length === 0) this.rollRogueOffer();
		}
		return levels;
	}

	/**
	 * 摊开一批候选：按 weight 加权、不重复、剔除已叠满层数的卡，最多 choices 张。
	 * 卡池抽空（全部叠满）时返回空表 —— 调用方据此不得弹空面。
	 */
	public rollRogueOffer(): string[] {
		const cfg = GameConfig.PLAYER_XP;
		const cards = GameConfig.ROGUE_CARDS;
		const picked: string[] = [];
		for (let k = 0; k < cfg.choices; k++) {
			const eligible: RogueCard[] = [];
			let total = 0;
			for (let i = 0; i < cards.length; i++) {
				const c = cards[i];
				let dup = false;
				for (let j = 0; j < picked.length; j++) {
					if (picked[j] === c.id) dup = true;
				}
				if (dup) continue;
				if (this.rogueStack(c.id) >= c.maxStacks) continue;
				eligible.push(c);
				total += c.weight;
			}
			if (eligible.length === 0) break;
			let roll = total > 0 ? Math.random() * total : 0;
			// 兜底取最后一张：权重全 0 或浮点误差导致 roll 没归零时不至于丢候选
			let idx = eligible.length - 1;
			for (let i = 0; i < eligible.length; i++) {
				roll -= eligible[i].weight;
				if (roll <= 0) {
					idx = i;
					break;
				}
			}
			picked.push(eligible[idx].id);
		}
		this.rogueOffer = picked;
		return picked;
	}

	/**
	 * 玩家从候选里挑一张：记层数、扣一次欠账、有余量就接着摊下一批。
	 * @returns 是否生效（id 不在候选里 / 已叠满 / 没欠账 均返回 false，不偷改状态）
	 */
	public chooseRogue(id: string): boolean {
		if (this.roguePending <= 0) return false;
		let inOffer = false;
		for (let i = 0; i < this.rogueOffer.length; i++) {
			if (this.rogueOffer[i] === id) inOffer = true;
		}
		if (!inOffer) return false;
		const card = rogueCardById(id);
		if (card === undefined) return false;
		if (this.rogueStack(id) >= card.maxStacks) return false;
		this.rogueStacks[id] = this.rogueStack(id) + 1;
		this.roguePending = Math.max(0, this.roguePending - 1);
		this.rogueOffer = [];
		if (this.roguePending > 0) this.rollRogueOffer();
		return true;
	}

	/** 该旋钮的累计乘数：所有作用它的卡按已选层数连乘（没选 = 1） */
	public rogueMul(stat: RogueStatKey): number {
		const cards = GameConfig.ROGUE_CARDS;
		let m = 1;
		for (let i = 0; i < cards.length; i++) {
			const c = cards[i];
			if (c.stat !== stat) continue;
			const stacks = this.rogueStack(c.id);
			for (let k = 0; k < stacks; k++) m *= c.value;
		}
		return m;
	}

	/** 该旋钮的累计加值（绝对单位 = 每层值 × 层数） */
	public rogueAdd(stat: RogueStatKey): number {
		const cards = GameConfig.ROGUE_CARDS;
		let a = 0;
		for (let i = 0; i < cards.length; i++) {
			const c = cards[i];
			if (c.stat !== stat) continue;
			a += c.value * this.rogueStack(c.id);
		}
		return a;
	}

	public reset(): void {
		// ⚠ 故意**不重置 this.difficulty**：难度是「跨局输入」而不是「局内状态」。
		//   标题面可能先 setDifficulty 再 reset，也可能先 reset 再 setDifficulty，
		//   两种顺序都必须成立，所以这里从当前难度派生，而不是写回顶层常量。
		const profile = difficultyProfile(this.difficulty);
		this.silver = profile.initialSilver;
		this.food = GameConfig.INITIAL_FOOD;

		this.day = 1;
		this.phase = 'DAY';
		this.dayDuration = profile.dayDuration;
		this.dayTimer = profile.dayDuration;
		this.duskWarned = false;

		// 修行从零升（肉鸽层数不跨局保留，否则第二局开局就带着一堆强化）
		this.playerXp = 0;
		this.playerLevel = 1;
		this.rogueStacks = {};
		this.rogueOffer = [];
		this.roguePending = 0;

		this.ancestralHallLevel = 1;
		this.ancestralHallMaxHp = GameConfig.ANCESTRAL_HALL_BASE_HP;
		this.ancestralHallHp = GameConfig.ANCESTRAL_HALL_BASE_HP;

		this.innerGateLevel = 1;
		this.innerGateMaxHp = GameConfig.INNER_GATE_BASE_HP;
		this.innerGateHp = GameConfig.INNER_GATE_BASE_HP;
		this.innerGateOpen = true;

		this.eastGateLevel = 1;
		this.eastGateMaxHp = GameConfig.EAST_GATE_BASE_HP;
		this.eastGateHp = GameConfig.EAST_GATE_BASE_HP;
		this.eastGateOpen = true;

		this.outerGateLevel = 1;
		this.outerGateMaxHp = GameConfig.EAST_OUTER_GATE_BASE_HP;
		this.outerGateHp = GameConfig.EAST_OUTER_GATE_BASE_HP;
		this.outerGateOpen = true;

		this.pierMaxHp = GameConfig.PIER.MAX_HP;
		this.pierRevenge = { W: 0, E: 0 };
		this.westPierHp = GameConfig.PIER.MAX_HP;
		this.eastPierHp = GameConfig.PIER.MAX_HP;

		const geo = GameConfig.TOWER_GEOMETRY;
		this.towers = GameConfig.TOWER_SLOTS.map((slot) => {
			const stats = GameConfig.TOWER_STATS[slot.defaultType];
			return {
				id: slot.id,
				x: slot.x,
				type: slot.defaultType,
				unlocked: slot.unlocked,
				unlockCost: slot.unlockCost,
				level: 1,
				hp: stats.baseHp,
				maxHp: stats.baseHp,
				// 地面 / 墙上敌台：节点坐在地平线上，炮口与驻兵用塔自身的局部几何
				mountY: GameConfig.GROUND_Y,
				mouthY: geo.mouthY,
				deckY: geo.bodyTop,
				deckX: 0,
			};
		});
		// 门顶炮：与地面炮台同一套 DefenseTower 兵器，只是挂点搬到门楼上、
		// 由那道门的交互面板代管。开局一律未架（要花 GATE_CANNON.cost 投银起工）。
		for (const slot of GameConfig.GATE_CANNON_SLOTS) {
			const stats = GameConfig.TOWER_STATS[slot.type];
			this.towers.push({
				id: slot.id,
				x: GameConfig.MAP_LANDMARKS[slot.gate].x,
				type: slot.type,
				unlocked: false,
				unlockCost: GameConfig.GATE_CANNON.cost,
				level: 1,
				hp: stats.baseHp,
				maxHp: stats.baseHp,
				gateMount: slot.gate,
				mountY: GameConfig.GROUND_Y + slot.mountGround,
				mouthY: GameConfig.GATE_CANNON.mouthLocal,
				// 炮手与炮同坐在门楼步道面上（局部 0），横向让到炮侧
				deckY: 0,
				deckX: GameConfig.GATE_CANNON.standoffX,
			});
		}

		this.projects = [];
		this.recruits = [];
		this.villagers = [];
		this.houses = GameConfig.HOUSE_SLOTS.map((slot, i) => ({
			index: i,
			x: slot.x,
			level: slot.level,
			hp: GameConfig.HOUSE_BASE_HP,
			maxHp: GameConfig.HOUSE_BASE_HP,
		}));
		this.donations = {};
		this.houseSpawnTimer = 0;
		this.houseSpawnCursor = 0;

		// 可开垦地块开局默认荒地（level 0），再按 RECLAIM.START_LEVEL 覆盖少数例外。
		// 盐田两片开局 lv1 ⇒ 灶户买了盐铲就能马上出城取盐（否则文案承诺的收益永远到不了账）。
		this.landLevels = {};
		for (const id of Object.keys(GameConfig.MAP_LANDMARKS) as LandmarkId[]) {
			if (GameConfig.MAP_LANDMARKS[id].reclaimable !== undefined) this.landLevels[id] = 0;
		}
		const startLevels = GameConfig.RECLAIM.START_LEVEL;
		for (const id of Object.keys(startLevels)) {
			const lv = startLevels[id];
			// 只给已登记为可开垦的地块盖章，免得配置写错一个 id 就静默造出一个幽灵地块
			if (this.landLevels[id] === undefined) continue;
			this.landLevels[id] = Math.max(0, Math.min(GameConfig.RECLAIM.MAX_LEVEL, lv));
		}
		// 迷雾：城堡核心区开局已亮，四野待探索
		this.explored = {};
		for (const z of GameConfig.FOG_ZONES) this.explored[z.id] = z.startRevealed === true;
		this.totalKills = 0;
		this.wavesCleared = 0;
		this.toolsCrafted = 0;
		this.silverEarned = 0;
		this.isVictory = false;
	}

	/**
	 * 人口上限 = min(住房容量, 粮食可养人口)。
	 * 房屋决定住得下多少人，粮食决定养得起多少人；宗祠升级只管士气不再管人口。
	 */
	public get maxPopulation(): number {
		const byHouse = this.housingCapacity;
		const byFood = this.foodCapacity;
		return byHouse < byFood ? byHouse : byFood;
	}

	/** 住房容量：所有民居等级之和 × 每级可住人数 */
	public get housingCapacity(): number {
		let total = 0;
		for (const h of this.houses) total += h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL;
		return total;
	}

	/** 粮食可养人口：每 FOOD_PER_PERSON 粮草养活 1 人 */
	public get foodCapacity(): number {
		return Math.floor(this.food / GameConfig.FOOD_PER_PERSON);
	}

	/** 宗祠士气：攻击加成（每级 +12%） */
	public get moraleBonus(): number {
		return (this.ancestralHallLevel - 1) * GameConfig.MORALE_ATTACK_PER_LEVEL;
	}

	/** 宗祠士气：气血上限加成（每级 +8%） */
	public get moraleHpBonus(): number {
		return (this.ancestralHallLevel - 1) * GameConfig.MORALE_HP_PER_LEVEL;
	}

	/** 还能容纳多少新丁（含已在路上的招募队列） */
	public get freeSlots(): number {
		return this.maxPopulation - this.populationCount - this.recruits.length;
	}

	// ---- 民居与添丁 ----

	/**
	 * 民居自然添丁：住房与粮食都有余裕时，过 HOUSE_SPAWN_SECONDS 从民居走出1名新丁。
	 * @returns 本帧应新添的族丁数与其出生坐标（调用方负责真正生成）。
	 */
	public tickHouses(dt: number): { x: number }[] {
		const born: { x: number }[] = [];
		if (this.freeSlots <= 0 || this.houses.length === 0) {
			this.houseSpawnTimer = 0;
			return born;
		}
		this.houseSpawnTimer += dt;
		while (this.houseSpawnTimer >= GameConfig.HOUSE_SPAWN_SECONDS && this.freeSlots > 0) {
			this.houseSpawnTimer -= GameConfig.HOUSE_SPAWN_SECONDS;
			// ⚠ 空地不会添丁（第二十轮：开局只有一间真房，另三处是待起造的空地）：
			//   轮流指针落到还没起造的宅基地就往后挪一格。freeSlots > 0 已经保证至少有一间
			//   真房（容量只由已建民居贡献），所以这个循环必然在绕一圈内退出，不会死循环。
			let homeIdx = this.houseSpawnCursor % this.houses.length;
			for (let tries = 0; tries < this.houses.length && this.houses[homeIdx].level <= 0; tries++) {
				homeIdx = (homeIdx + 1) % this.houses.length;
			}
			const house = this.houses[homeIdx];
			this.houseSpawnCursor++;
			born.push({ x: house.x + 26 });
		}
		return born;
	}

	/** 民居自然添丁进度（0~1，HUD 显示用） */
	public get houseSpawnProgress(): number {
		return Math.max(0, Math.min(1, this.houseSpawnTimer / GameConfig.HOUSE_SPAWN_SECONDS));
	}

	// ---- 捐银（投银升级 / 招兵 / 贿赂） ----

	public donationOf(key: string): number {
		const v = this.donations[key];
		return v === undefined ? 0 : v;
	}

	/** 投一袋银子进捐银池（上限不超过所需额） */
	public addDonation(key: string, amount: number): number {
		const next = this.donationOf(key) + amount;
		this.donations[key] = next;
		return next;
	}

	/** 捐银到位后清空该池 */
	public clearDonation(key: string): void {
		this.donations[key] = 0;
	}

	/** 城外（内城水门以西，或瓮城外门以东）尚在人世的族丁数，用于黄昏未归警报。 */
	public get stragglerCount(): number {
		const westWallX = GameConfig.MAP_LANDMARKS.INNER_GATE.x;
		// 瓮城口袋（内门与外门之间）算城墙上的人，不算城外：
		// 那里有门顶炮台与城头弓手盖着，不是贼兵嘴边的散人。
		const eastWallX = GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x;
		let count = 0;
		for (const v of this.villagers) {
			if (v.hp > 0 && (v.x < westWallX || v.x > eastWallX)) count++;
		}
		return count;
	}

	// ---- 营建工程 ----

	public hasProject(kind: ProjectKind, towerId = ''): boolean {
		for (const p of this.projects) {
			if (p.kind === kind && p.towerId === towerId) return true;
		}
		return false;
	}

	public startProject(
		kind: ProjectKind,
		label: string,
		x: number,
		seconds: number,
		targetLevel: number,
		towerId = ''
	): BuildProject {
		const project: BuildProject = {
			kind,
			towerId,
			label,
			x,
			remain: seconds,
			total: seconds,
			targetLevel,
			workers: 0,
			hammerTimer: 0.6,
		};
		this.projects.push(project);
		return project;
	}

	/**
	 * 推进所有工程。返回本帧完工的工程列表，调用方负责结算效果与画面刷新。
	 */
	/**
	 * 场上活着的筑城工匠数。没工匠的工地不开工、也不推进（见下面 tickProjects 的停摆规则）。
	 * 读的是每帧同步的快照，所以比实体数组晚一帧 —— 对工期判定没有影响。
	 */
	public get builderCount(): number {
		return this.getRoleCount('BUILDER');
	}

	public tickProjects(dt: number): BuildProject[] {
		if (this.projects.length === 0) return [];
		// 工匠门槛：全场一个工匠都不剩，工期就彻底停摆 —— 连 BUILD_RATE_IDLE 那点
		// 「自动 trickle」也不给，否则没人也能把炮台长出来。
		const stalled = GameConfig.BUILD_STALL_WITHOUT_BUILDER && this.builderCount === 0;
		const done: BuildProject[] = [];
		for (let i = this.projects.length - 1; i >= 0; i--) {
			const p = this.projects[i];
			let rate = GameConfig.BUILD_RATE_IDLE + p.workers * GameConfig.BUILD_RATE_PER_BUILDER;
			if (rate > GameConfig.BUILD_RATE_MAX) rate = GameConfig.BUILD_RATE_MAX;
			if (stalled) rate = 0;
			p.remain -= rate * dt;
			// 停摆时抡锤时钟也跟着冻住（工地上的脚手架与锤子都不该动）
			if (!stalled) p.hammerTimer += dt;
			if (p.remain <= 0) {
				p.remain = 0;
				this.projects.splice(i, 1);
				done.push(p);
			}
		}
		return done;
	}

	// ---- 招募读秒 ----

	public startRecruit(): void {
		this.recruits.push({
			remain: GameConfig.RECRUIT_SECONDS,
			total: GameConfig.RECRUIT_SECONDS,
		});
	}

	/** 推进招募队列，返回本帧到岗的族丁数量。 */
	public tickRecruits(dt: number): number {
		if (this.recruits.length === 0) return 0;
		let arrived = 0;
		for (let i = this.recruits.length - 1; i >= 0; i--) {
			const r = this.recruits[i];
			r.remain -= dt;
			if (r.remain <= 0) {
				this.recruits.splice(i, 1);
				arrived++;
			}
		}
		return arrived;
	}

	public get populationCount(): number {
		return this.villagers.length;
	}

	public get isLowFood(): boolean {
		return this.food <= 0;
	}

	// ---- 开垦与迷雾 ----

	/** 地块当前开垦等级（0 = 荒地） */
	public landLevelOf(id: string): number {
		const v = this.landLevels[id];
		return v === undefined ? 0 : v;
	}

	/** 地块是否已开垦（等级 ≥ 1，可以派人产出） */
	public isLandReady(id: string): boolean {
		return this.landLevelOf(id) > 0;
	}

	/** 某类可开垦地块（PADDY 水田 / SALT 盐田），供族丁就近择地劳作 */
	public landPlots(kind: 'PADDY' | 'SALT'): LandmarkId[] {
		const out: LandmarkId[] = [];
		for (const id of Object.keys(GameConfig.MAP_LANDMARKS) as LandmarkId[]) {
			if (GameConfig.MAP_LANDMARKS[id].reclaimable === kind) out.push(id);
		}
		return out;
	}

	/** 水田总开垦等级（HUD 展示：粮产加成） */
	public get paddyLevels(): number {
		let total = 0;
		for (const id of this.landPlots('PADDY')) total += this.landLevelOf(id);
		return total;
	}

	/** 盐田总开垦等级（HUD 展示：盐产出盐加成） */
	public get saltLevels(): number {
		let total = 0;
		for (const id of this.landPlots('SALT')) total += this.landLevelOf(id);
		return total;
	}

	public isExplored(zoneId: string): boolean {
		return this.explored[zoneId] === true;
	}

	/** 揭开一片迷雾；返回是否为新揭开 */
	public revealZone(zoneId: string): boolean {
		if (this.explored[zoneId] === true) return false;
		this.explored[zoneId] = true;
		return true;
	}

	/** 尚有迷雾未揭开的区域数 */
	public get foggedCount(): number {
		let n = 0;
		for (const z of GameConfig.FOG_ZONES) {
			if (this.explored[z.id] !== true) n++;
		}
		return n;
	}

	public addSilver(amount: number): void {
		if (amount <= 0) return;
		this.silver += amount;
		this.silverEarned += amount;
	}

	public spendSilver(amount: number): boolean {
		if (this.silver < amount) return false;
		this.silver -= amount;
		return true;
	}

	public addFood(amount: number): void {
		if (amount <= 0) return;
		this.food += amount;
	}

	public consumeFood(amount: number): void {
		this.food = Math.max(0, this.food - amount);
	}

	/** 东面防线：两道瓮城门都关着才守得住；任一门被破或开着，敌锋直指宗祠 */
	public getFrontDefenseX(): number {
		const sealed = this.outerGateHp > 0 && !this.outerGateOpen
			&& this.eastGateHp > 0 && !this.eastGateOpen;
		if (sealed) {
			return GameConfig.EAST_OUTER_GATE_DEFENSE_X;
		}
		if (this.outerGateHp > 0 && !this.outerGateOpen) {
			return GameConfig.EAST_OUTER_GATE_DEFENSE_X;
		}
		if (this.eastGateHp > 0 && !this.eastGateOpen) {
			return GameConfig.EAST_GATE_DEFENSE_X;
		}
		return GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 60;
	}

	/**
	 * 西面防线：内城水门是西墙唯一的门，与东面瓮城同构、方向相反。
	 * 西面贼从 -x 来、往 +x 走，所以「挡在门外」时守军顶在门城里的一侧（+x）：
	 *   · 门完好且关着 ⇒ 前线推到 INNER_GATE_DEFENSE_X（2420 = 门中点 2350 往城里 70）；
	 *   · 门开着或已被凿毁 ⇒ 退到宗祠一侧（东面用 ANCESTRAL_HALL.x + 60，西面对称取 -60 = 3180）。
	 * 调用点共两处，都在 Villager：乡兵夜战列阵（updateCombat）与弓手地面列阵位
	 * （archerFormationX）。两处都按「westSide ⇒ rearX = frontX + attackRange」算后退，
	 * 与本函数的方向一致，没有被符号搞反。
	 */
	public getWestDefenseX(): number {
		if (this.innerGateHp > 0 && !this.innerGateOpen) {
			return GameConfig.INNER_GATE_DEFENSE_X;
		}
		return GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 60;
	}

	public getRoleCount(role: VillagerRole): number {
		let count = 0;
		for (const v of this.villagers) {
			if (v.role === role) count++;
		}
		return count;
	}
}
