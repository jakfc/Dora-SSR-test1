import { Color, DrawNode, Label, Node, Vec2 } from 'Dora';
import { GameConfig, VillagerRole, wallWalkPosts } from 'src/config/GameConfig';
import { GameState, BuildProject } from 'src/config/GameState';
import { Enemy } from 'src/entities/Enemy';
import { animAccByMove, animAccByTime, animFrameOf, artAnimCount, artAnimFace, artAnimInto, artHide, artReady, artSprite } from 'src/config/Assets';
import { soundSfx } from 'src/audio/Sound';
import { playFx } from 'src/ui/Fx';
import { additiveBlend, HitFlashFx } from 'src/ui/HitFlash';

export interface ToolDrop {
	id: number;
	x: number;
	role: VillagerRole;
	claimed: boolean;
	node: Node.Type;
}

/** 王家拳武师腾出的一道气劲波：横向推进、一路上咬中若干贼，每人只咬一次 */
interface QiWave {
	/** 波当前的世界 x */
	x: number;
	/** 推进方向：+1 向右，-1 向左 */
	dir: number;
	/** 已飞行秒数 */
	elapsed: number;
	/** 最长存活秒数（射程/波速 + 一点余量） */
	life: number;
	/** 这一道的伤害 */
	damage: number;
	/** 已咬中的贼（同一道波不重复咬同一个） */
	hitList: Enemy[];
	/** 有美术素材时这道波的精灵（否则回退到 waveDraw 上的程序化月牙） */
	art: Node.Type | undefined;
}

/** 弓手射出的一支箭。终点用世界坐标存，画的时候再换算成射手节点的局部坐标 */
interface ArcherArrow {
	target: Enemy;
	/** 起点（世界坐标） */
	startX: number;
	startY: number;
	/** 终点：逐帧追着目标刷新，跑动的贼也会被咬住 */
	targetX: number;
	targetY: number;
	elapsed: number;
	duration: number;
	damage: number;
	/** 有美术素材时这支箭的精灵节点（否则回退到 DrawNode 画一道箭影） */
	art: Node.Type | undefined;
}

/**
 * 箭矢飞行速度（世界单位/秒）。
 * 敌台箭楼与弓手共用一个箭速，所以只写在这里由 DefenseTower 引入，免得两处各存一份。
 * TODO(主控): 要当可调平衡数值的话，请挪进 GameConfig 并删掉这个常量。
 */
export const ARROW_FLIGHT_SPEED = 680;

/** 弓手出手点高度（族丁躯干 0~52 的胸口，与程序化画法同源；站位几何，非平衡数值） */
const ARCHER_MOUTH_Y = 34;

/** 箭影的半长与描边半径（无贴图时的回退画法，与敌台箭影同档） */
const ARROW_STREAK_HALF = 8;
const ARROW_STREAK_RADIUS = 2;

/** 列阵站位的横向间距（沿用乡兵列阵的那个 16；站位几何，非平衡数值） */
const RANK_SPACING = 16;

/** 箭矢命中的击退（与乡兵近战同档：把贼推开一点，脆皮才拉得开距离） */
const ARROW_KNOCKBACK = 12;

export interface VillagerUpdateContext {
	phase: 'DAY' | 'NIGHT';
	dayTimer: number;
	enemies: Enemy[];
	tools: ToolDrop[];
	projects: BuildProject[];
	playerInAura: (x: number) => boolean;
	onProduceResource: (kind: 'FOOD' | 'SILVER', amount: number, x: number) => void;
	onRepairBuilding: (amount: number, x: number) => void;
	onSaltGathered: (x: number) => void;
	onCargoDropped: (x: number) => void;
}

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
		draw.drawPolygon(verts, Color(fillColor), 1, Color(borderColor));
	} else {
		draw.drawPolygon(verts, Color(fillColor));
	}
}

/**
 * 一个垛口的占位记录。holder = undefined 表示空着。
 * 为什么要「记录包一层」而不是直接写 (Villager | undefined)[]：Dora 的 TS→Lua
 * 检查器禁止数组元素类型含 undefined（Lua 数组存不下 nil，TS100046），但记录里的属性
 * 可以 —— 于是「让出垛口」是一次属性赋值，不碰数组长度。
 */
interface WallPostClaim {
	holder: Villager | undefined;
}

/**
 * 城墙栈道的垛口占名表：下标 = 垛口号，值 = 占位记录。名额是整面墙的全局资源，
 * 单个弓手自己数不清，所以放模块级。
 * ⚠ 存引用而不是存 id：存 id 的话阵亡后旧 id 会继续占位，而引用能当场验出 dead。
 * 取位时校验老主人还作不作数（空 / 阵亡 / 位不对 / 就是自己）即可自愈，不必谁来回收。
 * ⚠ 遍历长度必须取 wallWalkPosts().length，不能取这张表的 #t：没写过的数组槽读出来
 * 是 nil，拿 #wallPostOwners 当名额会飘。
 * ⚠ 换场景必须调 clearWallPosts()：重整旗鼓后旧族丁既没死也没下墙，不清就是永久占位。
 */
const wallPostOwners: WallPostClaim[] = [];

/** 取第 i 个垛口的占位记录，没有就当场建一条（只建不删，长度永远不超过垛口数） */
function wallPostClaim(i: number): WallPostClaim {
	const rec = wallPostOwners[i];
	if (rec !== undefined) return rec;
	const made: WallPostClaim = { holder: undefined };
	wallPostOwners[i] = made;
	return made;
}

/**
 * 清空全部垛口占位：GameScene 每次搭场景时调一次。
 * 模块级的表认不得新族丁，而旧族丁不会自己下墙 —— 不清就是在「重整旗鼓」之后
 * 一个弓手都上不了墙。探针造隔离实例前也要先调它，否则上一轮的占位会脏读。
 */
export function clearWallPosts(): void {
	const posts = wallWalkPosts();
	for (let i = 0; i < posts.length; i++) wallPostClaim(i).holder = undefined;
}

/**
 * 族丁实体与职业 AI 状态机
 */
export class Villager {
	private static nextId = 1;

	public readonly id: number;
	public readonly node: Node.Type;
	private readonly bodyDraw: DrawNode.Type;
	private readonly roleLabel: Label.Type;
	private readonly artNode: Node.Type;
	private readonly projDraw: DrawNode.Type;

	public role: VillagerRole = 'IDLE';
	public x: number;
	public hp: number;
	public maxHp: number;
	public dead = false;
	/** 灶户是否已经背着一擔盐（负盐跑得慢，路上被截会丢担） */
	public carrying = false;
	/**
	 * 驻守的敌台 id；undefined = 不在塔上。
	 * Enemy 若不想打塔上的人，判这个字段（或下面的 garrisoned）即可。
	 */
	public garrisonTowerId: string | undefined = undefined;
	/** 塔上站位（世界 x） */
	private garrisonStandX = 0;
	/** 相对地平线的抬高：塔顶驻兵才非零 */
	private garrisonLift = 0;
	/**
	 * 城墙栈道的垛口号（-1 = 不在墙上）。与 garrisonTowerId 互不相干：
	 * 塔的归属会触发 takeDamage 的「被近身就落地」与 DefenseTower 的名册仲裁，
	 * 而墙上弓手既不属于任何塔、也不该被平地的刀「打成落地」（贼根本够不着她）。
	 * 所以两套抬高各归各的零，syncNodePos 把两者相加。
	 */
	private wallPostIdx = -1;
	/** 垛口站位（世界 x），只在墙上时有意义 */
	private wallStandX = 0;
	/** 栈道抬高（离地高 = GROUND_Y + wallLift），下墙归零 */
	private wallLift = 0;
	/**
	 * 巡逻的下一站 x（世界坐标），只在墙上时有意义；undefined = 这一趟还没起步。
	 * 第二十一轮加：用户要「在战位附近来回移动寻找怪物打」，所以墙上不再钉死在垛口那一个点。
	 * ⚠ 上墙 / 下墙 / 转职都必须把它清成 undefined，否则下次上墙会朝上一局的站点走。
	 * 巡逻箱本身不缓存：由 wallStandX ± WALL_WALK.patrolHalfSpan 现算，改配置自动跟上。
	 */
	private wallPatrolTargetX: number | undefined = undefined;
	/** 飞行中的箭 */
	private arrows: ArcherArrow[] = [];
	/** 飞行中的气劲波（武师远程档） */
	private waves: QiWave[] = [];
	/** 气劲波的独立冷却：与近身拳的 0.9s 互不占用 */
	private waveTimer = 0;
	/** 震击演出的总长，用来算这一帧衰到第几成 */
	private shockwaveTotal = 0;
	/** 气劲波与震击环的画布：叠加混合，压在精灵之上，所以有贴图也看得见 */
	private readonly waveDraw: DrawNode.Type;
	/** 受击闪白层（以前族丁挨打只有 soundSfx('hurt')，没有任何视觉反馈） */
	private readonly flash: HitFlashFx;

	private wanderTargetX: number;
	private rallyTargetX: number | undefined = undefined;
	private rallyTimer = 0;
	private saltTimer = 0;

	private produceTimer = 0;
	private attackTimer = 0;
	private attackCount = 0;
	private repairAccum = 0;
	private shockwaveTimer = 0;

	// 逐帧动画状态
	private animName = '';
	private animAcc = 0;
	private animPrevX: number;
	/** 朝向：+1 向右，-1 向左。由实际位移推出，走路时转身 */
	private facing = 1;

	constructor(startX: number, role: VillagerRole = 'IDLE') {
		this.id = Villager.nextId++;
		this.x = startX;
		this.animPrevX = startX;
		this.wanderTargetX = startX;
		const cfg = GameConfig.ROLES[role];
		this.role = role;
		// 宗祠士气：每级 +8% 气血上限，新丁生来就带
		const hpScale = 1 + GameState.instance.moraleHpBonus;
		this.maxHp = Math.round(cfg.maxHp * hpScale);
		this.hp = this.maxHp;

		this.node = Node();
		this.node.x = this.x;
		this.node.y = GameConfig.GROUND_Y;

		this.bodyDraw = DrawNode();
		this.node.addChild(this.bodyDraw);

		// 美术挂点：位于方块层之上、职业名之下
		this.artNode = Node();
		this.node.addChild(this.artNode);

		// 箭矢层：弓手射出去的箭画在这里（每帧重画）
		this.projDraw = DrawNode();
		this.node.addChild(this.projDraw);

		// 气劲波 / 震击环：叠加混合（只加亮不遮挡），画在精灵之上
		this.waveDraw = DrawNode();
		this.waveDraw.blendFunc = additiveBlend();
		this.node.addChild(this.waveDraw);

		// 受击闪白：把当前可见帧精灵切成叠加混合，闪的是袍子本体不是外框
		this.flash = new HitFlashFx(this.artNode);

		this.roleLabel = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		this.roleLabel.y = 62;
		this.node.addChild(this.roleLabel);

		this.refreshVisual();
	}

	public changeRole(newRole: VillagerRole): void {
		this.role = newRole;
		// 改行先下墙：栈道战位是弓手的本职，转成别的职业还挂着栈道抬高（WALL_WALK.lift）就是个幽灵
		this.leaveWall();
		const cfg = GameConfig.ROLES[newRole];
		const ratio = this.maxHp > 0 ? this.hp / this.maxHp : 1;
		this.maxHp = Math.round(cfg.maxHp * (1 + GameState.instance.moraleHpBonus));
		this.hp = Math.max(20, Math.round(this.maxHp * ratio));
		this.produceTimer = 0;
		this.attackTimer = 0;
		this.attackCount = 0;
		this.carrying = false;
		this.saltTimer = 0;
		this.refreshVisual();
	}

	public orderRally(targetX: number, duration = 4.0): void {
		this.rallyTargetX = targetX + ((this.id % 5) - 2) * 18;
		this.rallyTimer = duration;
	}

	/** 是否在塔上驻守 */
	public get garrisoned(): boolean {
		return this.garrisonTowerId !== undefined;
	}

	/**
	 * 是否站在城墙栈道上。Enemy 的贴身索敌与夜袭猎杀都跳过这个标记的人
	 * （贼兵全在平地，只按 |Δx| 判不查高度，不显式过滤就会「人在墙头被刀砍」）。
	 * ⚠ TS 的 public get 在生成的 Lua 里是属性（v.onWall），不是方法。
	 */
	public get onWall(): boolean {
		return this.wallPostIdx >= 0;
	}

	/**
	 * 登上敌台驻守：站位由 DefenseTower 算好（世界 x + 相对地平线的抬高）。
	 * 塔上的人站桩不动，也不自己开火 —— 那座塔的齐射由 DefenseTower 统一驱动。
	 */
	public boardTower(towerId: string, standX: number, lift: number): void {
		// 上塔先下墙：两套抬高不能同时挂着
		this.leaveWall();
		this.garrisonTowerId = towerId;
		this.garrisonStandX = standX;
		this.garrisonLift = lift;
		this.x = standX;
		this.animPrevX = standX;
		this.rallyTimer = 0;
		this.rallyTargetX = undefined;
		this.syncNodePos();
		this.refreshVisual();
	}

	/** 离开敌台落回地面：原地解除驻守，之后交回各自的职业状态机 */
	public leaveTower(): void {
		if (this.garrisonTowerId === undefined) return;
		this.garrisonTowerId = undefined;
		this.garrisonLift = 0;
		this.rallyTimer = 0;
		this.rallyTargetX = undefined;
		this.syncNodePos();
		this.refreshVisual();
	}

	/**
	 * 抢一个垛口位：已在墙上就返回自己那位；满员返回 -1（超编的弓手退回地面列阵）。
	 * 遇位先验老主人还作不作数：阵亡 / 被重置 / 被人手动挪走都算作废，直接接盘。
	 */
	private claimWallPost(): number {
		if (this.wallPostIdx >= 0) return this.wallPostIdx;
		const posts = wallWalkPosts();
		for (let i = 0; i < posts.length; i++) {
			const rec = wallPostClaim(i);
			const owner = rec.holder;
			if (
				owner === undefined ||
				owner.dead ||
				owner.wallPostIdx !== i ||
				owner === this
			) {
				rec.holder = this;
				this.wallPostIdx = i;
				return i;
			}
		}
		return -1;
	}

	/**
	 * 登上城墙栈道：站到第 idx 个垛口。lift 的契约与 boardTower 一致（相对 GROUND_Y），
	 * 数值来自 GameConfig.WALL_WALK.lift（木板带顶边离地 175 + 脚底锚点实测差 1.661 ⇒ 177，
	 * 完整推导与它的观测可信度写在 WALL_WALK.lift 的注释里）。
	 */
	public boardWall(idx: number): void {
		const posts = wallWalkPosts();
		const safeIdx = Math.max(0, Math.min(posts.length - 1, idx));
		const standX = posts[safeIdx];
		this.leaveTower();
		this.wallPostIdx = safeIdx;
		wallPostClaim(safeIdx).holder = this;
		this.wallStandX = standX;
		this.wallLift = GameConfig.WALL_WALK.lift;
		// 巡逻目标归零：上墙这一帧人就站在垛口上，往哪头先巡由 patrolWall 按 id 奇偶现定
		this.wallPatrolTargetX = undefined;
		this.x = standX;
		this.animPrevX = standX;
		this.rallyTimer = 0;
		this.rallyTargetX = undefined;
		this.syncNodePos();
		this.refreshVisual();
	}

	/** 下墙回到地面：抬高归零、让出垛口，之后交回弓手状态机（白昼回校场操练） */
	public leaveWall(): void {
		if (this.wallPostIdx < 0) return;
		const idx = this.wallPostIdx;
		const rec = wallPostClaim(idx);
		if (rec.holder === this) rec.holder = undefined;
		this.wallPostIdx = -1;
		this.wallStandX = 0;
		this.wallLift = 0;
		this.wallPatrolTargetX = undefined;
		this.syncNodePos();
		this.refreshVisual();
	}

	/**
	 * 巡逻箱左沿：战位往西 patrolHalfSpan，但绝不早于城墙最西那个垛口（wallWalkPosts() 首位）。
	 * 每次现算不缓存：垛口表是配置推导的缓存数组，改 cityPad / postCount 自动跟上。
	 */
	private wallPatrolLo(): number {
		const posts = wallWalkPosts();
		return Math.max(posts[0], this.wallStandX - GameConfig.WALL_WALK.patrolHalfSpan);
	}

	/** 巡逻箱右沿：战位往东 patrolHalfSpan，但绝不晚于城墙最东那个垛口（wallWalkPosts() 末位） */
	private wallPatrolHi(): number {
		const posts = wallWalkPosts();
		const last = posts.length - 1;
		return Math.min(posts[last], this.wallStandX + GameConfig.WALL_WALK.patrolHalfSpan);
	}

	/**
	 * 墙上巡逻：在自家垛口的巡逻箱里来回走，找能打的贼兵（第二十一轮「可以来回移动寻找怪物打」）。
	 * 只有「射程内没有活目标」时才会被 updateArcher 派到这里 —— 有目标那条分支早已 return，
	 * 所以这里的每一帧都是在**找**目标，不是在边打边退：站着射才是墙上弓手的本职。
	 * ⚠ 免疫近战全靠「走位期间绝不碰 wallPostIdx / wallStandX，也从不调 leaveWall」：
	 *   onWall 恒真，Enemy 的贴身索敌与夜袭猎杀才照旧跳过她（这两处过滤是本次改动的最大风险面）。
	 */
	private patrolWall(dt: number): void {
		const lo = this.wallPatrolLo();
		const hi = this.wallPatrolHi();
		let target = this.wallPatrolTargetX;
		if (target === undefined) {
			// 起步方向按 id 奇偶错开：八个人同往东会走成一支齐步队，看着像抽搐
			target = this.id % 2 === 0 ? hi : lo;
		}
		if (this.moveToward(target, dt, GameConfig.WALL_WALK.patrolSpeedScale)) {
			// 到端点（moveToward 的 6 单位内就算到站）就翻面，往另一头再巡
			target = target >= hi ? lo : hi;
		}
		this.wallPatrolTargetX = target;
	}

	/** 塔齐射时叫驻兵做一个张弓/操炮的动作（纯表现，不出弹） */
	public markTowerShot(): void {
		if (this.dead || this.garrisonTowerId === undefined) return;
		this.attackTimer = GameConfig.ROLES[this.role].attackInterval;
	}

	public healPercent(ratio: number): void {
		if (this.dead) return;
		this.hp = Math.min(this.maxHp, this.hp + Math.round(this.maxHp * ratio));
		this.refreshVisual();
	}

	public takeDamage(amount: number): void {
		if (this.dead) return;
		// 塔上被近身：阵型已乱，落回地面应战（贼打不到塔身，只会打到塔下的人）。
		// ⚠ 城墙栈道上的人不走这条：她不属于任何塔，leaveTower 对她的 wallLift 一无所知，
		// 而平地贼兵根本够不到墙上的人（Enemy 的贴身搜索与夜袭猎杀都跳过 onWall），
		// 所以「被打就落地」这条对墙上弓手根本不成立，也不能让它把垛口让出去。
		// 第十九轮修：「挨一刀就弃塔」整条摘掉。原写法配合 Enemy 的未过滤索敌，
		// 造成用户报的「怪一到城门地下，守炮的就自己跳下城」—— 炮台随即失去驻兵、从此不开火。
		// 塔上的人现在由 Enemy 两处索敌同权免疫近战（与 onWall 一样），平地的刀够不到她；
		// 而塔真被攻破时，驻兵由 DefenseTower.releaseAll() 统一接回地面（:455），
		// 本就不需要这里抢着弃守 ⇒ 删掉它不会留下「塔塌人还钉在半空」的孤儿。
		this.flash.play();
		this.hp -= amount;
		if (this.hp <= 0) {
			this.hp = 0;
			this.dead = true;
			// 阵亡要让出垛口：墙上死了人不能把名额一起带走，否则八个弓手死一轮墙就永远满编
			this.leaveWall();
			soundSfx('enemy_die');
			this.node.removeFromParent();
			return;
		}
		soundSfx('hurt');
		this.refreshVisual();
	}

	public refreshVisual(): void {
		const cfg = GameConfig.ROLES[this.role];
		this.bodyDraw.clear();
		// 有美术素材时按职业换精灵
		// 有美术素材（静态单帧或逐帧动画）时用精灵替掉程序化方块
		const hasArt =
			artReady(`villager_${this.role}`) ||
			artAnimCount(`villager_${this.role}`, `villager_${this.role.toLowerCase()}`) > 0;
		if (!hasArt) {
			// 还没补图的角色（弓手至今是色块）：闪白只能做在方块上，
			// 与 Enemy.refreshVisual 里 hitFlashTimer 的白色 fill 同一口径 ——
			// 不然就是我又批评过的「半成品：计时器在跑、身上不闪」。
			const lit = this.flash.active;
			// 躯干
			drawRect(this.bodyDraw, -11, 0, 22, 40, lit ? 0xffffffff : cfg.color, 0xff1a202c);
			// 头部
			drawRect(this.bodyDraw, -7, 40, 14, 12, lit ? 0xffffffff : 0xfffbd38d);
		}
		// 背上的一擔盐（灶户负盐状态）
		if (this.carrying) {
			drawRect(this.bodyDraw, -19, 24, 13, 15, 0xffe2e8f0, 0xff4a5568);
			drawRect(this.bodyDraw, -19, 37, 13, 3, 0xffd6b36a);
		}
		// 武师拳气的方块版只服务「无贴图兜底」：有精灵时它藏在人背后根本看不见，
		// 真正看得见的范围环走 waveDraw 叠加混合（见 tickWaves）
		if (this.shockwaveTimer > 0) {
			const r = GameConfig.KUNG_FU_SKILL.radius;
			drawRect(this.bodyDraw, -r / 2, 4, r, 18, 0x77fc8181, 0xffe53e3e);
		}
		// 血条
		if (this.hp < this.maxHp) {
			const pct = Math.max(0, this.hp / this.maxHp);
			drawRect(this.bodyDraw, -14, 54, 28, 4, 0xff2d3748);
			drawRect(this.bodyDraw, -14, 54, 28 * pct, 4, 0xff48bb78);
		}
		const onTower = this.garrisonTowerId !== undefined;
		const label = this.carrying ? '灶户·负盐' : cfg.name;
		// 墙上弓手单独标一口：垛口上站的人和地面列阵的人得一眼分得清
		this.roleLabel.text = this.onWall ? `${label}·上墙` : onTower ? `${label}·驻塔` : label;
		this.roleLabel.textWidth = 150; // 不设宽度会被裁成半截字
		this.roleLabel.color = Color(
			this.onWall ? 0xff68d391 : onTower ? 0xff63b3ed : this.carrying ? 0xfff6e05e : 0xffe2e8f0
		);
	}

	/** 每帧推进角色动画：按当前动作挑前缀，缺帧时逐级回退。 */
	private tickAnim(dt: number): void {
		const dx = this.x - this.animPrevX;
		const moving = Math.abs(dx) > 0.5;
		if (moving) this.facing = dx > 0 ? 1 : -1;
		this.animPrevX = this.x;
		let name = 'idle';
		if (this.attackTimer > 0) name = 'attack';
		else if (moving) name = 'walk';
		else if (
			this.carrying ||
			this.role === 'FARMER' ||
			this.role === 'SALT_WORKER' ||
			this.role === 'BUILDER'
		) {
			name = 'work';
		}

		const styleId = `villager_${this.role}`;
		const base = `villager_${this.role.toLowerCase()}`;
		// 站立帧的命名是 `villager_<role>_NN.png`（不带动作词），移动/劳作才是 `_walk` / `_work`
		let prefix = name === 'idle' ? base : `${base}_${name}`;
		let frames = artAnimCount(styleId, prefix);
		if (frames === 0 && name !== 'walk' && name !== 'work') {
			// 先退到劳作帧（静止的劳作帧比走路帧安静得多）
			prefix = `${base}_work`;
			frames = artAnimCount(styleId, prefix);
		}
		if (frames === 0 && name !== 'walk') {
			// 该动作没有专属帧：退到走路帧，好歹还在动
			prefix = `${base}_walk`;
			frames = artAnimCount(styleId, prefix);
		}
		if (frames === 0) {
			// 连走路帧也没有：退回静态单帧
			prefix = base;
			frames = artAnimCount(styleId, prefix);
		}
		if (frames === 0) {
			artHide(this.artNode);
			return;
		}
		// 换动作就把推进量归零：出拳/劳作一定从第 1 帧起，不从半截插入
		if (this.animName !== name) {
			this.animName = name;
			this.animAcc = 0;
		}
		const animDt = dt * GameConfig.ANIM_TIME_SCALE;
		// 走路按实际走过的距离推进（脚步跟地，不打滑）；其余按该动作的整轮时长推进
		this.animAcc =
			name === 'walk'
				? animAccByMove(this.animAcc, frames, Math.abs(dx))
				: animAccByTime(name, this.animAcc, frames, animDt);
		// 站立/劳作时把帧错开（用 id），免得一村人同手同脚
		const idleOffset = name === 'walk' || name === 'attack' ? 0 : this.id % Math.max(1, frames);
		artAnimInto(this.artNode, styleId, prefix, animFrameOf(name, this.animAcc, frames) + idleOffset);
		// 村民也要转身：以前这里的挂点从不镜像，向左走的人一直倒着走
		artAnimFace(this.artNode, styleId, this.facing < 0);
	}

	private moveToward(targetX: number, dt: number, speedScale = 1): boolean {
		const speed = GameConfig.ROLES[this.role].moveSpeed * speedScale;
		const diff = targetX - this.x;
		if (Math.abs(diff) <= 6) {
			return true;
		}
		const step = Math.sign(diff) * Math.min(Math.abs(diff), speed * dt);
		this.x = Math.max(60, Math.min(GameConfig.MAP_WIDTH - 60, this.x + step));
		return false;
	}

	public update(dt: number, ctx: VillagerUpdateContext): void {
		if (this.dead) return;

		this.tickAnim(dt);
		// 两张画布每帧先各清一次，再让箭、波、震击环分别画上去
		// （tickArrows 原来自己清 projDraw，现在提到这里，免得两边互相擦掉）
		this.projDraw.clear();
		this.waveDraw.clear();
		this.tickArrows(dt);
		this.tickWaves(dt, ctx);
		// 方块分支的闪白靠 refreshVisual 重绘，所以亮完要补一次，否则白会粘在身上
		const flashWasLit = this.flash.active;
		this.flash.tick(dt);
		if (flashWasLit && !this.flash.active) this.refreshVisual();

		if (this.attackTimer > 0) this.attackTimer = Math.max(0, this.attackTimer - dt);
		if (this.waveTimer > 0) this.waveTimer = Math.max(0, this.waveTimer - dt);
		if (this.shockwaveTimer > 0) {
			this.shockwaveTimer = Math.max(0, this.shockwaveTimer - dt);
			if (this.shockwaveTimer === 0) this.refreshVisual();
		}

		// 驻塔期间站桩：不移动、不干活、不自己开火（塔的齐射由 DefenseTower 驱动）
		if (this.garrisonTowerId !== undefined) {
			this.x = this.garrisonStandX;
			this.syncNodePos();
			return;
		}

		// 栈道上的弓手不能像驻塔那样早退：上墙的意义就是在墙头放箭，还得往下走职业状态机。
		// 战位从第二十一轮起是「垛口左右的巡逻箱」而不是垛口那一个点（用户要来回移动找贼兵打），
		// 但集结意图照样清掉：鸣鼓 [K] 不把她喊下墙（召回是给城外的人保命用的，墙上的人本来就安全），
		// 所以这里直接把集结清掉，不留到天亮下墙后才发作。
		const pinnedToWall = this.wallPostIdx >= 0;
		if (pinnedToWall) {
			this.rallyTimer = 0;
			this.rallyTargetX = undefined;
		}

		// 鸣鼓集结优先移动
		if (this.rallyTimer > 0 && this.rallyTargetX !== undefined) {
			this.rallyTimer -= dt;
			const arrived = this.moveToward(this.rallyTargetX, dt);
			if (arrived || this.rallyTimer <= 0) {
				this.rallyTimer = 0;
				this.rallyTargetX = undefined;
			}
			this.syncNodePos();
			return;
		}

		switch (this.role) {
			case 'IDLE':
				this.updateIdle(dt, ctx);
				break;
			case 'FARMER':
				this.updateFarmer(dt, ctx);
				break;
			case 'SALT_WORKER':
				this.updateSaltWorker(dt, ctx);
				break;
			case 'BUILDER':
				this.updateBuilder(dt, ctx);
				break;
			case 'MILITIA':
			case 'KUNG_FU':
				this.updateCombat(dt, ctx);
				break;
			case 'ARCHER':
				this.updateArcher(dt, ctx);
				break;
			default:
				// 新身份没接进状态机时宁可原地待命，也别被误当农夫/工匠使唤
				break;
		}

		// 墙上的人不再被钉死在垛口坐标（第二十一轮），改由 patrolWall 带着走；这里只留一道硬闸：
		// 任何分支把 x 弄出巡逻箱都当场夹回来 ⇒「绝不走出城墙」与「绝不越战位半步」同时成立。
		// ⚠ 这道夹不能省：它是 patrolWall 之外唯一还能兜住 x 的地方（比如以后有人直接在
		//   职业状态机里对墙上的人调 moveToward），删掉就等于把「不叠人 / 不下墙」押在自觉上。
		if (pinnedToWall) {
			const lo = this.wallPatrolLo();
			const hi = this.wallPatrolHi();
			this.x = Math.max(lo, Math.min(hi, this.x));
		}
		this.syncNodePos();
	}

	private updateIdle(dt: number, ctx: VillagerUpdateContext): void {
		// 优先寻找场上未被拾取的工具
		let nearestTool: ToolDrop | undefined = undefined;
		let bestDist = Infinity;
		for (const tool of ctx.tools) {
			if (tool.claimed) continue;
			const d = Math.abs(tool.x - this.x);
			if (d < bestDist) {
				bestDist = d;
				nearestTool = tool;
			}
		}

		if (nearestTool) {
			const arrived = this.moveToward(nearestTool.x, dt);
			if (arrived && !nearestTool.claimed) {
				nearestTool.claimed = true;
				nearestTool.node.removeFromParent();
				this.changeRole(nearestTool.role);
			}
			return;
		}

		// 在宗祠附近徘徊
		const hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x;
		if (this.moveToward(this.wanderTargetX, dt)) {
			const offset = ((this.id * 37) % 120) - 60;
			this.wanderTargetX = hallX + (Math.abs(this.x - hallX) > 20 ? 0 : offset);
		}
	}

	private updateFarmer(dt: number, ctx: VillagerUpdateContext): void {
		if (ctx.phase === 'NIGHT') {
			const shelterX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + ((this.id % 5) - 2) * 20;
			this.moveToward(shelterX, dt, GameConfig.SALT_FETCH.panicSpeedScale);
			return;
		}

		// 东西各一片水田，按 id 分派；只有开垦过的田才出粮，荒地先回宗祠等待
		const paddyId = this.id % 2 === 0 ? 'WEST_PADDY' : 'EAST_PADDY';
		const paddy = GameConfig.MAP_LANDMARKS[paddyId];
		if (!GameState.instance.isLandReady(paddyId)) {
			const idleX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + ((this.id % 5) - 2) * 20;
			this.moveToward(idleX, dt);
			return;
		}
		const bonus = GameState.instance.landLevelOf(paddyId) * GameConfig.RECLAIM.PADDY_YIELD_PER_LEVEL;

		const workX = paddy.x + ((this.id % 5) - 2) * 22;
		if (this.moveToward(workX, dt)) {
			const cfg = GameConfig.ROLES.FARMER;
			this.produceTimer += dt;
			if (this.produceTimer >= cfg.produceInterval) {
				this.produceTimer -= cfg.produceInterval;
				GameState.instance.addFood(cfg.produceAmount + bonus);
				soundSfx('farm_hoe');
				ctx.onProduceResource('FOOD', cfg.produceAmount + bonus, this.x);
			}
		}
	}

	/**
	 * 灶户取盐：出城到盐田装盐 -> 背盐回盐课司入库（一趟 120 银）。
	 * 负盐跑得慢，黄昏/入夜自动往回赶；赶不回来就会死在城外，盐担也会失落。
	 */
	private updateSaltWorker(dt: number, ctx: VillagerUpdateContext): void {
		const cfg = GameConfig.ROLES.SALT_WORKER;
		const hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + ((this.id % 5) - 2) * 20;
		const officeX = GameConfig.MAP_LANDMARKS.SALT_OFFICE.x + ((this.id % 5) - 2) * 24;
		// 按 id 分派东西两片盐田；未开垦的盐田出不了盐
		const yardId = this.id % 2 === 0 ? 'WEST_SALT_FLAT' : 'EAST_SALT_FLAT';
		const yardBaseX = GameConfig.MAP_LANDMARKS[yardId].x;
		const yardX = yardBaseX + ((this.id % 7) - 3) * 90;
		const isNight = ctx.phase === 'NIGHT';
		const yardReady = GameState.instance.isLandReady(yardId);

		// 自己那半边盐田还没开垦：白天空守宗祠，入夜照旧回城避难
		if (!yardReady && !isNight) {
			this.moveToward(hallX, dt);
			return;
		}

		// 入库结算
		const deposit = () => {
			const level = GameState.instance.landLevelOf(yardId);
			const gain =
				GameConfig.SALT_FETCH.tripSilver + level * GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL;
			GameState.instance.addSilver(gain);
			ctx.onProduceResource('SILVER', gain, this.x);
			this.carrying = false;
			this.saltTimer = 0;
			this.refreshVisual();
		};

		if (isNight) {
			// 天黑后往内城狂奔；背着一担盐跑得更慢，近处有倭寇就会弃担逃命
			if (this.carrying) {
				let threat = Infinity;
				for (const e of ctx.enemies) {
					if (e.dead) continue;
					const d = Math.abs(e.x - this.x);
					if (d < threat) threat = d;
				}
				if (threat < GameConfig.SALT_FETCH.dropSaltThreatRange) {
					this.carrying = false;
					this.refreshVisual();
					ctx.onCargoDropped(this.x);
				}
			}
			const fleeScale =
				GameConfig.SALT_FETCH.panicSpeedScale *
				(this.carrying ? GameConfig.SALT_FETCH.carrySpeedScale : 1);
			if (this.moveToward(hallX, dt, fleeScale) && this.carrying) {
				deposit();
			}
			return;
		}

		if (this.carrying) {
			if (this.moveToward(officeX, dt, GameConfig.SALT_FETCH.carrySpeedScale)) {
				deposit();
			}
			return;
		}

		// 掂量一下来回脚程：只留 25% 余量就敢再跑一趟（撑不住就会被天黑吃掉）
		const tripTime =
			(Math.abs(yardX - officeX) * 2) / cfg.moveSpeed + GameConfig.SALT_FETCH.gatherSeconds;
		if (ctx.dayTimer <= tripTime * 0.75) {
			this.moveToward(officeX, dt);
			return;
		}

		if (this.moveToward(yardX, dt)) {
			this.saltTimer += dt;
			if (this.saltTimer >= GameConfig.SALT_FETCH.gatherSeconds) {
				this.saltTimer = 0;
				this.carrying = true;
				soundSfx('farm_hoe');
				this.refreshVisual();
				ctx.onSaltGathered(this.x);
			}
		}
	}

	private updateBuilder(dt: number, ctx: VillagerUpdateContext): void {
		const gs = GameState.instance;
		const eastGateX = GameConfig.MAP_LANDMARKS.EAST_GATE.x;
		const waterGateX = GameConfig.MAP_LANDMARKS.INNER_GATE.x;

		// 0. 有在建工程时优先赶去工地（进度由主循环按在场工匠数推进）
		let site: BuildProject | undefined = undefined;
		let siteDist = Infinity;
		for (const p of ctx.projects) {
			// 夜里不冒险出城施工：东面出东门（> eastGateX），西面出水门（< waterGateX）。
			// 两边同构、方向相反：铁闸落下来的时侯工匠也过不去，夜里干脆不接城外的工地。
			if (ctx.phase === 'NIGHT' && (p.x > eastGateX || p.x < waterGateX)) continue; // 夜里不冒险出城施工
			const d = Math.abs(p.x - this.x);
			if (d < siteDist) {
				siteDist = d;
				site = p;
			}
		}
		if (site !== undefined) {
			this.moveToward(site.x + ((this.id % 3) - 1) * 26, dt);
			return;
		}

		const eastBreached = gs.eastGateHp <= 0 || (ctx.phase === 'NIGHT' && gs.eastGateOpen);
		const maxSafeX = eastBreached ? GameConfig.MAP_LANDMARKS.INNER_GATE.x : GameConfig.MAP_LANDMARKS.EAST_GATE.x;
		// 西界与东界同构、方向相反：水门是西墙唯一的门。
		//   · 门完好且关着 ⇒ 门替工匠挡住西面的贼，安全区的左界顶到门口（INNER_GATE.x）；
		//   · 门开着（夜里开着等于把西墙让给贼兵）或被凿毁 ⇒ 左界退到宗祠一侧。
		// 第十九轮同步：城外的两座滩头炮台（WEST_SALT_TOWER 1620 / EAST_SALT_TOWER 6550）
		// 已整条撤掉换成滩头鹿砦（见 GameConfig.TRAP）⇒ **城外现在一座塔也没有**，
		// 唯一那座 INNER_TOWER 2770 在城墙之内。所以「城外的塔不在可修名单里」这条
		// 旧限制现在已经没有对象可言，工匠的修缮目标只剩三道门与宗祠（名单见下）。
		// ⚠ 陷阱也不需要修缮：它走的是「磨坏了投银重布」那条路（在盐田面板按 [E] 第三档），
		//   不占筑城工匠、不排工期 ⇒ 工匠不会被滩头鹿砬骗走工时。
		const westBreached = gs.innerGateHp <= 0 || (ctx.phase === 'NIGHT' && gs.innerGateOpen);
		const minSafeX = westBreached
			? GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x
			: GameConfig.MAP_LANDMARKS.INNER_GATE.x;

		// 查找受损建筑
		let repairTargetX: number | undefined = undefined;
		let repairKind: 'EAST' | 'INNER' | 'HALL' | 'TOWER' | undefined = undefined;
		let repairTowerIdx = -1;

		if (!eastBreached && gs.eastGateHp < gs.eastGateMaxHp) {
			repairTargetX = GameConfig.MAP_LANDMARKS.EAST_GATE.x - 20;
			repairKind = 'EAST';
		} else if (gs.innerGateHp < gs.innerGateMaxHp) {
			repairTargetX = GameConfig.MAP_LANDMARKS.INNER_GATE.x - 20;
			repairKind = 'INNER';
		} else if (gs.ancestralHallHp < gs.ancestralHallMaxHp) {
			repairTargetX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 20;
			repairKind = 'HALL';
		} else {
			for (let i = 0; i < gs.towers.length; i++) {
				const t = gs.towers[i];
				if (t.unlocked && t.x >= minSafeX && t.x <= maxSafeX && t.hp < t.maxHp) {
					repairTargetX = t.x;
					repairKind = 'TOWER';
					repairTowerIdx = i;
					break;
				}
			}
		}

		if (repairTargetX !== undefined && repairKind !== undefined) {
			if (this.moveToward(repairTargetX, dt)) {
				const rate = GameConfig.ROLES.BUILDER.repairPerSec;
				this.repairAccum += rate * dt;
				if (this.repairAccum >= 5) {
					const heal = Math.floor(this.repairAccum);
					this.repairAccum -= heal;
					if (repairKind === 'EAST') {
						gs.eastGateHp = Math.min(gs.eastGateMaxHp, gs.eastGateHp + heal);
					} else if (repairKind === 'INNER') {
						gs.innerGateHp = Math.min(gs.innerGateMaxHp, gs.innerGateHp + heal);
					} else if (repairKind === 'HALL') {
						gs.ancestralHallHp = Math.min(gs.ancestralHallMaxHp, gs.ancestralHallHp + heal);
					} else if (repairKind === 'TOWER' && repairTowerIdx >= 0) {
						const t = gs.towers[repairTowerIdx];
						t.hp = Math.min(t.maxHp, t.hp + heal);
					}
					ctx.onRepairBuilding(heal, this.x);
				}
			}
			return;
		}

		// 默认在内城作坊巡逻
		const patrolX = GameConfig.MAP_LANDMARKS.INNER_GATE.x - 40 + ((this.id % 3) - 1) * 25;
		this.moveToward(patrolX, dt);
	}

	private updateCombat(dt: number, ctx: VillagerUpdateContext): void {
		const cfg = GameConfig.ROLES[this.role];
		const gs = GameState.instance;

		// 寻找最近敌人
		let nearestEnemy: Enemy | undefined = undefined;
		let bestDist = Infinity;
		for (const e of ctx.enemies) {
			if (e.dead) continue;
			const d = Math.abs(e.x - this.x);
			if (d < bestDist) {
				bestDist = d;
				nearestEnemy = e;
			}
		}

		// 武师可以把交锋距离撑到气劲波的射程；其他职业只认自己的拳长/枪长
		const skill = GameConfig.KUNG_FU_SKILL;
		const wave = GameConfig.QI_WAVE;
		const isMaster = this.role === 'KUNG_FU';
		const engageRange = isMaster ? Math.max(cfg.attackRange, wave.range) : cfg.attackRange;

		// 若敌人在防线内或攻击范围内，迎敌交锋
		const canEngage =
			nearestEnemy !== undefined &&
			(bestDist <= engageRange || nearestEnemy.x <= GameConfig.SAFE_LINE_X + 60);

		if (canEngage && nearestEnemy) {
			// 拳长之外、波程之内：武师腾一道气劲波，同时继续逼近（不是站桩炮台）
			if (isMaster && bestDist > cfg.attackRange && bestDist <= wave.range) {
				if (this.waveTimer <= 0) {
					this.waveTimer = wave.cooldown;
					this.fireQiWave(nearestEnemy, Math.round(wave.damage * (1 + gs.moraleBonus)));
				}
				this.moveToward(nearestEnemy.x, dt);
				return;
			}
			if (bestDist > cfg.attackRange) {
				this.moveToward(nearestEnemy.x, dt);
			} else if (this.attackTimer <= 0) {
				// 攻速计算：断粮减半，忠义光环 +30%，宗祠士气每级 +12%
				let speedMult = 1.0;
				if (gs.isLowFood) speedMult *= 0.5;
				if (ctx.playerInAura(this.x)) speedMult *= 1 + GameConfig.PLAYER.auraAttackSpeedBonus;
				speedMult *= 1 + gs.moraleBonus;

				this.attackTimer = cfg.attackInterval / speedMult;
				this.attackCount++;
				soundSfx('sword_slash');

				const dir = nearestEnemy.x >= this.x ? 1 : -1;
				const moraleDmg = 1 + gs.moraleBonus;
				const fx = GameConfig.COMBAT_FX;
				// 出手特效：打在目标身上，而不是自己身前，才看得出「打到了谁」。
				// 武师用贴地冲击圈（重手）、乡兵用刀光（快手），两套素材分开。
				playFx(
					this.node.parent,
					isMaster ? fx.fistShockArt : fx.slashArt,
					nearestEnemy.x,
					GameConfig.GROUND_Y + fx.slashY,
					isMaster ? fx.fistShockLife : fx.slashLife,
					isMaster ? fx.fistShockGrow : fx.slashGrow,
					0,
					dir < 0
				);
				nearestEnemy.takeDamage(Math.round(cfg.attackDamage * moraleDmg), dir * 12);

				// 王家拳武师每 N 记拳触发范围震击并回血（半径/倍率/回数都在 KUNG_FU_SKILL）
				if (isMaster && this.attackCount % skill.everyHits === 0) {
					this.shockwaveTimer = 0.25;
					this.shockwaveTotal = 0.25;
					for (const e of ctx.enemies) {
						if (!e.dead && e !== nearestEnemy && Math.abs(e.x - this.x) <= skill.radius) {
							e.takeDamage(
								Math.round(cfg.attackDamage * skill.damageRatio * moraleDmg),
								dir * 24
							);
						}
					}
					this.hp = Math.min(this.maxHp, this.hp + skill.heal);
					this.refreshVisual();
				}
			}
			return;
		}

		// 无近敌时：白天巡逻校场，夜晚按单双号分守东西两线
		const targetX =
			ctx.phase === 'DAY'
				? GameConfig.MAP_LANDMARKS.MAIN_WALL.x + ((this.id % 5) - 2) * 26
				: (this.id % 2 === 0 ? gs.getWestDefenseX() : gs.getFrontDefenseX()) +
					((this.id % 5) - 2) * 16;
		this.moveToward(targetX, dt);
	}

	/**
	 * 弓手：远程输出，绝不跟人贴脸。
	 * - 只在 ROLES.ARCHER.attackRange（墙上再乘 WALL_WALK.rangeBonus）以内放箭，
	 *   射程外不主动上前抢乡兵的活；墙上的「主动」只体现在巡逻：只在自家垛口左右
	 *   patrolHalfSpan 的箱子里来回走找贼兵，走不出战位、更走不出城墙；
	 * - 有贼兵进射程就立刻停下原地放箭（巡逻只在无目标那一支被调用）；
	 * - 怕贴身只在地面成立：被压到刀够得着的位置才边退边射，退到刀长以外才停；
	 *   墙上的人不许退，贼兵根本够不着她，站着射就是本职；
	 * - 伤害与攻速吃同一套加成（断粮减半、忠义光环、宗祠士气），但只算在箭上。
	 */
	private updateArcher(dt: number, ctx: VillagerUpdateContext): void {
		const cfg = GameConfig.ROLES.ARCHER;
		const walk = GameConfig.WALL_WALK;
		const gs = GameState.instance;

		// 昼夜换防：入夜抢一个垛口上墙，天亮下墙回校场操练。
		// 名额是整面墙的全局资源（wallPostOwners），抢不到位数的超编弓手退回地面列阵；
		// 「垛口已满编」这句话由 GameScene 在 startNightPhase 里说一次，不在这里逐帧刷。
		if (ctx.phase === 'NIGHT') {
			if (!this.onWall) {
				const idx = this.claimWallPost();
				if (idx >= 0) this.boardWall(idx);
			}
		} else if (this.onWall) {
			this.leaveWall();
		}

		// 高地射程加成只有真站在栈道上才吃
		const range = cfg.attackRange * (this.onWall ? walk.rangeBonus : 1);

		let nearestEnemy: Enemy | undefined = undefined;
		let bestDist = Infinity;
		for (const e of ctx.enemies) {
			if (e.dead) continue;
			const d = Math.abs(e.x - this.x);
			if (d < bestDist) {
				bestDist = d;
				nearestEnemy = e;
			}
		}

		if (nearestEnemy !== undefined && bestDist <= range) {
			const foe = nearestEnemy;
			if (this.attackTimer <= 0) {
				let speedMult = 1.0;
				if (gs.isLowFood) speedMult *= 0.5;
				if (ctx.playerInAura(this.x)) speedMult *= 1 + GameConfig.PLAYER.auraAttackSpeedBonus;
				speedMult *= 1 + gs.moraleBonus;

				this.attackTimer = cfg.attackInterval / speedMult;
				this.attackCount++;
				this.shootArrow(foe, Math.round(cfg.attackDamage * (1 + gs.moraleBonus)));
			}
			// 怕贴身只在地面成立：墙上的人贼兵够不着，站着射就是她的本职，不许边退边射
			if (!this.onWall && bestDist < GameConfig.ENEMIES[foe.type].attackRange) {
				const away = foe.x >= this.x ? -1 : 1;
				this.moveToward(this.x + away * cfg.attackRange, dt);
			}
			return;
		}

		// 场上没敌（或敌在射程外）：墙上的在自家战位附近来回巡逻找贼兵，地面的守住后排位，
		// 两边都不许追着射程外的贼跑出去抢乡兵的活
		if (this.onWall) {
			this.patrolWall(dt);
			return;
		}
		this.moveToward(this.archerFormationX(ctx), dt);
	}

	/**
	 * 弓手的地面列阵位：永远在乡兵身后，不抢前沿站位。
	 * 现在这只是「超编弓手的退路」—— 垛口只有 WALL_WALK.postCount 个，抢不到位的才在地面列阵；
	 * 白昼全员下墙回校场操练走的也是这里。
	 * 夜里后退的量正好等于弓手自己的射程 —— 前沿守到哪，箭雨就覆盖到哪；
	 * 西线贼从 -x 来（后退是 +x），东线贼从 +x 来（后退是 -x）。
	 */
	private archerFormationX(ctx: VillagerUpdateContext): number {
		const jitter = ((this.id % 5) - 2) * RANK_SPACING;
		if (ctx.phase === 'DAY') {
			// 白天在校场操练：站主墙一线，用更密的间距跟乡兵错开
			return GameConfig.MAP_LANDMARKS.MAIN_WALL.x + jitter;
		}
		const gs = GameState.instance;
		const westSide = this.id % 2 === 0;
		const frontX = westSide ? gs.getWestDefenseX() : gs.getFrontDefenseX();
		const rearX = westSide
			? frontX + GameConfig.ROLES.ARCHER.attackRange
			: frontX - GameConfig.ROLES.ARCHER.attackRange;
		return rearX + jitter;
	}

	/**
	 * 武师腾出一道气劲波：沿朝向推进，一路上咬中不超过 pierce 名贼，每人只咬一次。
	 * 缺图时画程序化月牙（叠加混合，夜里也看得见），所以素材没到也能先上手。
	 */
	private fireQiWave(target: Enemy, damage: number): void {
		const wave = GameConfig.QI_WAVE;
		// 同屏波数封顶：防「一个武师每 1.7s 攒一道、越攒越多」把节点表撑爆
		if (this.waves.length >= 6) return;
		soundSfx('shockwave');
		const dir = target.x >= this.x ? 1 : -1;
		const projArt = artSprite('fx_qi_wave');
		if (projArt !== undefined) {
			projArt.x = dir * 10;
			projArt.y = wave.mouthY;
			if (dir < 0) projArt.scaleX = -Math.abs(projArt.scaleX);
			this.node.addChild(projArt);
		}
		this.waves.push({
			x: this.x + dir * 10,
			dir,
			elapsed: 0,
			life: wave.range / wave.speed + 0.1,
			damage,
			hitList: [],
			art: projArt,
		});
	}

	/** 推进气劲波：位移 → 判咬 → 画。波与震击环共用 waveDraw 这张叠加画布。 */
	private tickWaves(dt: number, ctx: VillagerUpdateContext): void {
		const wave = GameConfig.QI_WAVE;

		// 震击环：以武师为中心向两侧撑开，随剩余时间淡出
		if (this.shockwaveTimer > 0 && this.shockwaveTotal > 0) {
			const k = 1 - this.shockwaveTimer / this.shockwaveTotal;
			const r = GameConfig.KUNG_FU_SKILL.radius * (0.55 + 0.45 * k);
			this.waveDraw.drawEllipse(
				Vec2(0, 16),
				r,
				13 + 8 * k,
				Color(252, 129, 129, Math.round(190 * (1 - k)))
			);
			this.waveDraw.drawEllipse(
				Vec2(0, 16),
				r * 0.55,
				7 + 5 * k,
				Color(255, 245, 210, Math.round(220 * (1 - k)))
			);
		}

		if (this.waves.length === 0) return;

		const remaining: QiWave[] = [];
		for (const w of this.waves) {
			w.elapsed += dt;
			w.x += w.dir * wave.speed * dt;

			// 咬人：同一道波不重复咬同一个，咬满 pierce 名就散
			for (const e of ctx.enemies) {
				if (e.dead || w.hitList.length >= wave.pierce) continue;
				let already = false;
				for (const h of w.hitList) {
					if (h === e) {
						already = true;
						break;
					}
				}
				if (already) continue;
				if (Math.abs(e.x - w.x) > wave.hitHalf) continue;
				w.hitList.push(e);
				const push = e.x >= this.x ? 1 : -1;
				e.takeDamage(w.damage, push * 20);
				playFx(this.node.parent, 'fx_arrow_hit', e.x, GameConfig.GROUND_Y + 28, 0.2, 0.4, 0);
			}

			const fade = Math.max(0, 1 - w.elapsed / w.life);
			const localX = w.x - this.node.x;
			if (w.art !== undefined) {
				w.art.x = localX;
				w.art.y = wave.mouthY;
				// Node.opacity 是 0~1 值域（不是 Color 的 0~255）
				w.art.opacity = fade;
			} else {
				// 程序化月牙：竖着的椭圆外晕 + 亮芯，读起来是「一团气推过去」
				const rx = 7 + 4 * (1 - fade);
				this.waveDraw.drawEllipse(
					Vec2(localX, wave.mouthY),
					rx,
					wave.height / 2,
					Color(190, 235, 255, Math.round(200 * fade))
				);
				this.waveDraw.drawEllipse(
					Vec2(localX, wave.mouthY),
					rx * 0.5,
					wave.height * 0.3,
					Color(255, 255, 255, Math.round(230 * fade))
				);
			}

			// 散波：飞满射程、咬满人数、或者寿元到了
			const spent = Math.abs(w.x - this.x) >= wave.range;
			if (w.elapsed >= w.life || spent || w.hitList.length >= wave.pierce) {
				if (w.art !== undefined) w.art.removeFromParent();
			} else {
				remaining.push(w);
			}
		}
		this.waves = remaining;
	}

	/** 放一支箭：弹道与敌台箭楼同款（固定飞行时间 + 逐帧追目标），只是射程短得多。 */
	private shootArrow(target: Enemy, damage: number): void {
		soundSfx('arrow_shoot');
		// 贴脸也留一小段飞行时间，免得看起来像瞬移；下限取斥候的身位宽
		const dist = Math.max(GameConfig.ENEMIES.SCOUT.width, Math.abs(target.x - this.x));
		const projArt = artSprite('proj_arrow');
		if (projArt !== undefined) {
			projArt.x = 0;
			projArt.y = ARCHER_MOUTH_Y;
			this.node.addChild(projArt);
		}
		this.arrows.push({
			target,
			startX: this.x,
			startY: this.node.y + ARCHER_MOUTH_Y,
			targetX: target.x,
			targetY: GameConfig.GROUND_Y + GameConfig.ENEMIES[target.type].height * 0.5,
			elapsed: 0,
			duration: dist / ARROW_FLIGHT_SPEED,
			damage,
			art: projArt,
		});
	}

	/** 推进飞行中的箭：终点用世界坐标存，画的时候才减掉节点位置（塔上/地上都画得对） */
	private tickArrows(dt: number): void {
		if (this.arrows.length === 0) return;

		const remaining: ArcherArrow[] = [];
		for (const a of this.arrows) {
			a.elapsed += dt;
			const t = Math.min(1, a.elapsed / a.duration);
			if (!a.target.dead) {
				a.targetX = a.target.x;
				a.targetY = GameConfig.GROUND_Y + GameConfig.ENEMIES[a.target.type].height * 0.5;
			}
			const worldX = a.startX + (a.targetX - a.startX) * t;
			const worldY = a.startY + (a.targetY - a.startY) * t;
			const localX = worldX - this.node.x;
			const localY = worldY - this.node.y;

			if (a.art !== undefined) {
				a.art.x = localX;
				a.art.y = localY;
			} else {
				this.projDraw.drawSegment(
					Vec2(localX - ARROW_STREAK_HALF, localY),
					Vec2(localX + ARROW_STREAK_HALF, localY),
					ARROW_STREAK_RADIUS,
					Color(0xfffefcbf)
				);
			}

			if (t >= 1) {
				if (a.art !== undefined) {
					a.art.removeFromParent();
				}
				this.applyArrowHit(a, worldX, worldY);
			} else {
				remaining.push(a);
			}
		}
		this.arrows = remaining;
	}

	private applyArrowHit(a: ArcherArrow, hitX: number, hitY: number): void {
		soundSfx('arrow_hit');
		if (a.target.dead) return; // 目标先断了，这一箭就落空
		const dir = a.target.x >= this.x ? 1 : -1;
		a.target.takeDamage(a.damage, dir * ARROW_KNOCKBACK);
		playFx(this.node.parent, 'fx_arrow_hit', hitX, hitY);
	}

	/** 把实体坐标写回节点：塔上驻兵与栈道弓手的 node.y 都要抬起来（以前从不写 y）。
	 * 两套抬高互不相干、各归各的零，这里相加就是当前站面的离地高。 */
	private syncNodePos(): void {
		this.node.x = this.x;
		this.node.y = GameConfig.GROUND_Y + this.garrisonLift + this.wallLift;
	}
}
