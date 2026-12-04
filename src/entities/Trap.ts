import { Color, DrawNode, Label, Node, Vec2 } from 'Dora';
import { GameConfig, LandmarkId } from 'src/config/GameConfig';
import { Enemy } from 'src/entities/Enemy';

/**
 * ============================================================
 *  滩头鹿砦（第十九轮新增）—— 替代原先摆在两片盐田东头的两座佛郎机炮台
 * ============================================================
 *
 * 用户原话：「外边的炮台可以改成什么陷阱之类的，路过减速掉血」。
 *
 * 为什么是鹿砦而不是别的：
 *   1) 炮台坐在盐田东头，把 [E] 的焦点抢走了（用户原话「外边盐场的交互实际上是给炮台了」）；
 *      鹿砦**不是塔** ⇒ 不进 `towers`、不进 `towerFocusAt` ⇒ 焦点自动归还盐田地标；
 *   2) 炮台要吃一名炮手常年驻在城墙外，而滩头防御要的恰恰是「不占人、自动生效」的东西。
 *      鹿砦开局即布设、不占筑城工匠、不排工期（滩头等不起工期），
 *      磨坏后在所属盐田的面板上投银重布（**裸 throwSilver**，不走 throwSilverBuild）。
 *
 * 数值一律吃 GameConfig.TRAP（平衡口径已写在那段注释里，此处不重复、不改动）：
 *   斥候穿带 1.82 秒掉 32.7（36%）、精锐 2.30 秒掉 41.3（20%）、统领 3.03 秒掉 54.5（7%）。
 *
 * 画法为什么是程序化：盘上 492 张 PNG 里**零陷阱素材**（待补清单见 docs/），
 * 所以用 DrawNode 画交叉的尖木。磨损必须看得出差别 —— 「看不出坏了」等于机制不存在，
 * 于是：根数随磨损递减、木色发灰、坏透断成两段歪在地上，外加一行状态字。
 *
 * 探针出口：registry 是模块级数组，trapById / trapSnapshots / trapCount 全部只读它。
 * ⚠ 别把状态藏进闭包：藏了就等于探针看不见（本项目既有血泪）。
 */

/**
 * 减速余量（游戏秒）。陷阱每帧给带子里的贼兵续期，贼兵一走出带子这几秒自己走完。
 *
 * 为什么只给 0.2 而不给 1 秒：陷阱磨坏 / 被重布的那一刻必须「啪」地恢复脚程。
 * 余量太长会让一件已经失效的鹿砦继续拖住人，机制就对玩家说不清了。
 * 导出是为了探针能把「slowRemain 的值域」写成断言，而不是只断言「> 0」。
 */
export const SLOW_GRACE_SECONDS = 0.2;

/** 满编时交叉的尖木根数 */
const LOG_TOTAL = 4;
/** 木料被磨旧后趋的灰败色（磨损）与彻底报废色 */
const WORN_GRAY = 0xff6b6b6b;
const BROKEN_GRAY = 0xff545a5e;

/** 模块级注册表：GameScene 建台时推入，探针只读它 */
const registry: Trap[] = [];

/** 取 0xAARRGGBB 的一个通道（与 GameScene.paintWater 同一套位运算口径） */
function channel(v: number, shift: number): number {
	return (v >>> shift) & 0xff;
}

/** 两色线性插值（alpha 恒取不透明，与项目其它程序化画法一致） */
function mixColor(a: number, b: number, t: number): number {
	const k = Math.max(0, Math.min(1, t));
	const r = Math.round(channel(a, 16) * (1 - k) + channel(b, 16) * k);
	const g = Math.round(channel(a, 8) * (1 - k) + channel(b, 8) * k);
	const bl = Math.round(channel(a, 0) * (1 - k) + channel(b, 0) * k);
	return 0xff000000 | (r << 16) | (g << 8) | bl;
}

/**
 * 画一根带尖头的木桩：从 (bx,by) 到 (tx,ty)，粗细由 baseW 收到 tipW。
 *
 * ⚠ 两条 DrawNode 纪律：描边半径是**半宽**（这里 0.8 = 1.6 单位粗的暗边）；
 *    drawPolygon 的顶点必须按边界顺序、绝不自相交 —— 所以杆身是梯形、尖头是独立三角形。
 */
function drawPole(
	draw: DrawNode.Type,
	bx: number,
	by: number,
	tx: number,
	ty: number,
	baseW: number,
	tipW: number,
	fill: number,
	border: number
): void {
	const dx = tx - bx;
	const dy = ty - by;
	const len = Math.sqrt(dx * dx + dy * dy);
	if (len <= 0.001) return;
	// 法线（+Y 朝上的左手系里）：(-dy, dx) / len
	const nx = -dy / len;
	const ny = dx / len;
	const hb = baseW / 2;
	const ht = tipW / 2;
	draw.drawPolygon(
		[
			Vec2(bx + nx * hb, by + ny * hb),
			Vec2(tx + nx * ht, ty + ny * ht),
			Vec2(tx - nx * ht, ty - ny * ht),
			Vec2(bx - nx * hb, by - ny * hb),
		],
		Color(fill),
		0.8,
		Color(border)
	);
	// 尖头：顺杆方向再延长一截，收成三角形（凸多边形）
	const ex = tx + (dx / len) * 7;
	const ey = ty + (dy / len) * 7;
	draw.drawPolygon([Vec2(tx + nx * ht, ty + ny * ht), Vec2(ex, ey), Vec2(tx - nx * ht, ty - ny * ht)], Color(border));
}

/** 一座陷阱的只读快照（探针与 HUD 都用它，不去碰私有字段） */
export interface TrapSnapshot {
	id: string;
	x: number;
	homeLandmark: LandmarkId;
	/** 已磨掉几点（0 = 全新） */
	wear: number;
	durability: number;
	/** wear >= durability ⇒ 已报废，不再施加任何效果 */
	broken: boolean;
	/** 累计踩过几名贼兵（探针账：与 wear 应当一致） */
	triggerCount: number;
}

/**
 * 滩头鹿砦实体。一座 = 一个 x 上宽 2×radius 的减速掉血带子。
 */
export class Trap {
	public readonly id: string;
	public readonly x: number;
	public readonly homeLandmark: LandmarkId;
	/** 场景节点：必须挂进 worldLayer，才吃得到镜头平移与缩放（与地标同层） */
	public readonly node: Node.Type;

	private readonly draw: DrawNode.Type;
	private readonly wearLabel: Label.Type | undefined;
	private wearValue = 0;
	private durabilityValue: number;
	private triggerCountValue = 0;
	private brokenFlag = false;
	/**
	 * 此刻正站在带子里的贼兵名册。
	 * 磨损按「人」扣而不是按「帧」扣：新踩上来的一人才 +1，同一人连踩一百帧也只 +1；
	 * 走出带子再回来算第二次踩（木头已经被他那一次踩松了）。
	 */
	private contacts: Enemy[] = [];
	/** 视觉档位缓存：只在档位变化时重画，不参与「每帧 clear + 各自画」的节奏 */
	private lastBucket = -999;

	constructor(slot: { id: string; x: number; homeLandmark: LandmarkId }) {
		const cfg = GameConfig.TRAP;
		this.id = slot.id;
		this.x = slot.x;
		this.homeLandmark = slot.homeLandmark;
		// 开局耐久与「能磨多少名」同源：startDurability 让「重布后回满」能对账
		this.durabilityValue = cfg.startDurability;

		this.node = Node();
		this.node.x = this.x;
		this.node.y = GameConfig.GROUND_Y;

		this.draw = DrawNode();
		this.node.addChild(this.draw);

		this.wearLabel = Label('sarasa-mono-sc-regular', 11);
		if (this.wearLabel !== undefined) {
			this.wearLabel.y = cfg.bodyHeight + 14;
			this.wearLabel.color = Color(0xffecc94b);
			this.wearLabel.visible = false;
			this.node.addChild(this.wearLabel);
		}

		this.refreshVisual();
		registry.push(this);
	}

	/** 只读快照（探针出口） */
	public get snapshot(): TrapSnapshot {
		return {
			id: this.id,
			x: this.x,
			homeLandmark: this.homeLandmark,
			wear: this.wearValue,
			durability: this.durabilityValue,
			broken: this.brokenFlag,
			triggerCount: this.triggerCountValue,
		};
	}

	/** 此刻带子里站着几名贼兵（探针出口：验「同一人连踩多帧只扣一次磨损」） */
	public get contactCount(): number {
		return this.contacts.length;
	}

	/** 状态字（探针出口：磨损/报废必须说得出口，也便于断言视觉真的随状态变了） */
	public get wearText(): string {
		const label = this.wearLabel;
		return label === undefined ? '' : label.visible ? label.text : '';
	}

	/** 磨损比例（0~1） */
	private ratio(): number {
		if (this.durabilityValue <= 0) return 1;
		return Math.max(0, Math.min(1, this.wearValue / this.durabilityValue));
	}

	/** 当前该画几根尖木（refreshVisual 与 bucket 共用同一个算法，避免两处各写一套） */
	private polesRemaining(): number {
		if (this.brokenFlag) return 1;
		return Math.max(1, LOG_TOTAL - Math.floor(this.ratio() * LOG_TOTAL + 0.0001));
	}

	/** 视觉档位：变了才重画。坏透用 -1 单独占一档，保证「断了」一定会重画一次 */
	private bucket(): number {
		if (this.brokenFlag) return -1;
		return this.polesRemaining() * 4 + (this.wearValue > 0 ? 1 : 0);
	}

	/**
	 * 满血复位（wear = 0、broken = false）。
	 *
	 * 返回值语义：本次调用**是否真的改变了状态**（原来是旧的/坏的 → true；
	 * 本来就全新 → false）。调用方用它决定 toast 怎么说，不影响复位本身。
	 */
	public rearm(): boolean {
		const wasWorn = this.wearValue > 0 || this.brokenFlag;
		this.wearValue = 0;
		this.brokenFlag = false;
		// 名册清空：重布后站在带子里的人算「新踩上来」，木头是新的
		this.contacts.length = 0;
		this.refreshVisual();
		return wasWorn;
	}

	/**
	 * 每帧：对带子里（|Δx| ≤ radius）还活着的贼兵施加 ① 减速 ② 地形伤。
	 *
	 * 三条口径：
	 *   1) 死人与已逃走的（坠海/退场）不算，也不扣磨损；
	 *   2) 每名贼兵**每帧只扣一次磨损**：先查「本帧已计入的 next」再查上一帧名册，
	 *      即使调用方在同一帧里把同一个人塞了两次，也只加一次 wear；
	 *   3) 报废后（wear >= durability）不再施加任何效果 —— 减速与掉血一起断，
	 *      玩家才会去盐田面板上投银重布。
	 *
	 * ⚠ 本函数不碰任何 DrawNode 的每帧 clear：视觉只在档位变化时重画，
	 *    所以不会与场景里「每帧 clear + 各自画」的那几张（waterDraw / rippleDraw）互相抹掉。
	 */
	public tick(dt: number, enemies: Enemy[]): void {
		if (this.brokenFlag) {
			if (this.contacts.length > 0) this.contacts.length = 0;
			return;
		}
		const cfg = GameConfig.TRAP;
		const radius = cfg.radius;
		const next: Enemy[] = [];
		for (const e of enemies) {
			if (e.dead || e.escaped) continue;
			if (Math.abs(e.x - this.x) > radius) continue;
			// 新踩上来的人才扣磨损（本帧已计 / 上一帧在册 两种情况都不再扣）
			let counted = false;
			for (const n of next) {
				if (n === e) {
					counted = true;
					break;
				}
			}
			if (!counted) {
				for (const c of this.contacts) {
					if (c === e) {
						counted = true;
						break;
					}
				}
			}
			if (!counted) {
				this.wearValue++;
				this.triggerCountValue++;
			}
			e.applySlow(cfg.slowScale, SLOW_GRACE_SECONDS);
			e.terrainDamage(cfg.damagePerSecond * dt);
			next.push(e);
		}
		this.contacts = next;
		if (this.wearValue >= this.durabilityValue) {
			this.brokenFlag = true;
			this.contacts.length = 0;
		}
		if (this.bucket() !== this.lastBucket) this.refreshVisual();
	}

	/** 重画鹿砦本体与状态字（只在档位变化时被 tick 调用，或 rearm 后强制一次） */
	public refreshVisual(): void {
		const cfg = GameConfig.TRAP;
		const d = this.draw;
		d.clear();
		const ratio = this.ratio();
		const broken = this.brokenFlag;
		const bw = cfg.bodyWidth;
		const bh = cfg.bodyHeight;
		// 木色随磨损发灰：坏透就是一堆死木头
		const wood = broken ? mixColor(cfg.color, BROKEN_GRAY, 1) : mixColor(cfg.color, WORN_GRAY, ratio * 0.75);
		const bark = broken ? mixColor(cfg.borderColor, BROKEN_GRAY, 1) : mixColor(cfg.borderColor, WORN_GRAY, ratio * 0.6);

		// 被踩烂的一小片滩涂底：让木头不悬在空气里
		d.drawPolygon(
			[Vec2(-bw / 2 - 8, -2), Vec2(bw / 2 + 8, -2), Vec2(bw / 2 + 8, 3), Vec2(-bw / 2 - 8, 3)],
			Color(0x662d3748)
		);

		// 交叉的尖木：满编 4 根，每磨掉四分之一少一根，坏透只剩一根断桩
		const remaining = this.polesRemaining();
		for (let i = 0; i < remaining; i++) {
			const t = remaining === 1 ? 0.5 : i / (remaining - 1);
			const bx = -bw / 2 + bw * t;
			const lean = i % 2 === 0 ? -1 : 1;
			const tipX = bx + lean * bh * 0.5;
			const tipY = broken ? bh * 0.6 : bh;
			drawPole(d, bx, 0, tipX, tipY, 5, 3, wood, bark);
		}

		if (broken) {
			// 坏了：捆木头的横档断了，两段歪在地上
			d.drawSegment(Vec2(-bw / 2 - 2, 4), Vec2(-2, 9), 1.2, Color(bark));
			d.drawSegment(Vec2(3, 8), Vec2(bw / 2 + 2, 3), 1.2, Color(bark));
		} else {
			d.drawSegment(Vec2(-bw / 2 - 3, bh * 0.42), Vec2(bw / 2 + 3, bh * 0.42), 1.4, Color(bark));
		}

		// 磨损过半后地上多两截断木屑
		if (ratio >= 0.5 || broken) {
			drawPole(d, -bw / 2 - 6, 0, -bw / 2 + 2, 8, 3, 2, bark, bark);
			drawPole(d, bw / 2 + 6, 0, bw / 2 - 2, 7, 3, 2, bark, bark);
		}

		const label = this.wearLabel;
		if (label !== undefined) {
			if (broken) {
				label.text = `鹿砦已废 · 投 ${cfg.rearmCost} ${GameConfig.SILVER_NAME}重布`;
				label.color = Color(0xfffc8181);
				label.visible = true;
			} else if (this.wearValue > 0) {
				label.text = `鹿砦余 ${this.durabilityValue - this.wearValue}/${this.durabilityValue}`;
				label.color = Color(0xffecc94b);
				label.visible = true;
			} else {
				label.visible = false;
			}
		}
		this.lastBucket = this.bucket();
	}
}

/** 按 id 取一座陷阱（探针与场景交互用；没有则 undefined） */
export function trapById(id: string): Trap | undefined {
	for (const t of registry) {
		if (t.id === id) return t;
	}
	return undefined;
}

/** 全部陷阱的只读快照 */
export function trapSnapshots(): TrapSnapshot[] {
	const list: TrapSnapshot[] = [];
	for (const t of registry) list.push(t.snapshot);
	return list;
}

/** 在册陷阱座数 */
export function trapCount(): number {
	return registry.length;
}

/**
 * 清空注册表。GameScene 建台前调用一次：
 * 重开一局（GameOver → 新 GameScene）会再建一批陷阱，不清就会攒出第二份，
 * 同一座滩头会出现两层叠加的减速带，探针的 trapCount() 账也会翻倍。
 */
export function clearTraps(): void {
	registry.length = 0;
}
