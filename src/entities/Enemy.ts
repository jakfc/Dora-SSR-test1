import { Color, DrawNode, Label, Node, Size, Sprite, Vec2 } from 'Dora';
import { EnemyConfig, EnemyType, GameConfig } from 'src/config/GameConfig';
import { GameState } from 'src/config/GameState';
import { Villager } from 'src/entities/Villager';
import { animAccByMove, animAccByTime, animFrameOf, artAnimCount, artAnimInto, artHide, artReady, artStretch } from 'src/config/Assets';
import { soundSfx } from 'src/audio/Sound';
import { playFx } from 'src/ui/Fx';
import { HitFlashFx } from 'src/ui/HitFlash';

/**
 * 主角在倭寇眼里只认三件事：在哪、还活不活、挨刀会不会掉血。
 * 用这个结构而不是 import Player，是因为 Player 已经 import Enemy，
 * 反向引用会成环；主角进场时自己登记（见 Player 构造器）。
 */
export interface PlayerTarget {
	readonly x: number;
	readonly dead: boolean;
	takeDamage(amount: number, knockbackX: number): void;
}

let playerTarget: PlayerTarget | undefined = undefined;

/** 主角进场时登记一次，倭寇才知道该砍谁（传 undefined 可解除） */
export function setPlayerTarget(target: PlayerTarget | undefined): void {
	playerTarget = target;
}

/**
 * 怒吼纠集的持续秒数。GameConfig.ENEMIES.* 目前只给了半径/倍率/冷却，
 * 没有持续时间字段，先落成模块常量；主控把它搬进 GameConfig 后改这一行即可。
 */
const WAR_CRY_SECONDS = 4;
/** 同时挂着的吼声上限：防换场景时旧贼兵把广播表越撑越大 */
const WAR_CRY_MAX = 8;

/** 正在吼的贼兵（本人每帧刷新 warCryTimer，别人从这张表里读半径与倍率） */
const cryList: Enemy[] = [];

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
 * 倭寇敌人实体
 */
export class Enemy {
	public readonly type: EnemyType;
	/** 登岸方向：'E' 从东海（右）上岸向左推进，'W' 从西湾（左）上岸向右推进 */
	public readonly side: 'W' | 'E';
	/** 推进方向（-1 向左，+1 向右），登岸点到宗祠的方向 */
	/** 朝向：看实际位移，true = 朝右 */
	private faceRight = false;
	public readonly dir: number;
	public readonly node: Node.Type;
	private readonly bodyDraw: DrawNode.Type;
	private readonly nameLabel: Label.Type;
	private readonly artNode: Node.Type;
	private readonly barBgArt: Sprite.Type | undefined;
	/** 血条填充贴图（e07）；缺素材时为 undefined，退回 bodyDraw 上的程序化红条 */
	private readonly barFillArt: Sprite.Type | undefined;
	/**
	 * 受击闪白层。以前只有 hitFlashTimer 喂给方块分支的白色 fill —— 素材一接上，
	 * 贼兵挨打其实全程不闪；这一层画在精灵之上，有图没图都看得见。
	 */
	private readonly flash: HitFlashFx;

	public x: number;
	public hp: number;
	public maxHp: number;
	public dead = false;
	/** 收了银子退兵（走到海边自行退场，不计击杀） */
	public bribed = false;
	/** 已退场（被撁退而不算阵亡） */
	public escaped = false;
	/** 阵亡倒地动画剩余时间（>0 时尸体留在场上，倒完才移除） */
	public dying = 0;
	private bribeStunTimer = 0;
	private attackTimer = 0;
	private hitFlashTimer = 0;
	private animName = '';
	private animAcc = 0;
	private animPrevX: number;

	// ---- 精锐技能状态（全部读 GameConfig.ENEMIES.* 的可选字段，不硬编码数值）----
	/** 居合蓄力剩余秒数（>0 时原地顿住，不动手也不推进） */
	private chargeTimer = 0;
	/** 蓄力已满：下一刀吃 chargeDamageScale 倍率 */
	private chargePending = false;
	/** 正在贴身缠斗：收刀入鞘后归位，下次接战重新拔刀 */
	private engaged = false;
	/** 格挡命中时的钢青闪（区别于普通受击的白闪） */
	private parryFlash = false;
	/** 自己这嗓吼还剩几秒（同时也是「还在广播表里挂着」的凭证） */
	private warCryTimer = 0;
	/** 怒吼冷却剩余秒数 */
	private warCryCdTimer = 0;
	/** 被吼声提的速剩余秒数与倍数 */
	private hasteTimer = 0;
	private hasteScale = 1;
	/**
	 * 地形减速（滩头鹿砦等）的剩余秒数与倍率。
	 * 与怒吼提速**相乘合成**（见 speedScale()）：被吼过的精锐踩上鹿砦，两样都该生效，
	 * 谁也不许把谁抹掉。倒计时在 update() 里走，陷阱每帧续期（见 Trap.tick）。
	 */
	private slowTimer = 0;
	private slowScale = 1;
	/** 累计地形伤与实际次数（只给探针对账，游戏逻辑不读） */
	private terrainDamageSum = 0;
	private terrainHitCount = 0;

	constructor(type: EnemyType, spawnX = GameConfig.SPAWN_EAST_X, side: 'W' | 'E' = 'E') {
		this.type = type;
		this.side = side;
		this.dir = side === 'E' ? -1 : 1;
		this.x = spawnX;
		this.animPrevX = spawnX;
		const cfg = GameConfig.ENEMIES[type];
		this.maxHp = cfg.maxHp;
		this.hp = cfg.maxHp;

		this.node = Node();
		this.node.x = this.x;
		this.node.y = GameConfig.GROUND_Y;

		this.bodyDraw = DrawNode();
		this.node.addChild(this.bodyDraw);

		// 美术挂点：位于方块层之上、名字之下
		this.artNode = Node();
		this.node.addChild(this.artNode);

		// 受击闪白：闪的是贴图本体，所以传**美术挂点**而不是实体节点（血条与名字不会被卷进来）
		this.flash = new HitFlashFx(this.artNode);

		// 血条底框（e10 是空心边框，内部透明，程序化填色从后面透出来）
		const barW = cfg.width + 12;
		const barBg = artStretch('ui_bar_empty', barW, 10);
		if (barBg !== undefined) {
			barBg.anchor = Vec2(0, 0);
			barBg.x = -barW / 2;
			barBg.y = cfg.height + 3;
			this.node.addChild(barBg);
		}
		this.barBgArt = barBg;

		// 血条填充（e07 实心条）：比底框窄一圈（左右各 4、高 5），与程序化那条对齐；
		// 宽度每帧随血量改 size，所以这里先给个满血的初值。
		const barFill = artStretch('ui_bar_health', cfg.width + 8, 5);
		if (barFill !== undefined) {
			barFill.anchor = Vec2(0, 0);
			barFill.x = -cfg.width / 2 - 4;
			barFill.y = cfg.height + 5;
			this.node.addChild(barFill);
		}
		this.barFillArt = barFill;

		this.nameLabel = Label('sarasa-mono-sc-regular', type === 'BOSS' ? 16 : 12) as Label.Type;
		this.nameLabel.text = type === 'SCOUT' ? '倭探' : cfg.name;
		this.nameLabel.color = Color(type === 'BOSS' ? 0xfffeb2b2 : 0xffe2e8f0);
		this.nameLabel.y = cfg.height + 16;
		this.node.addChild(this.nameLabel);

		this.refreshVisual();
	}

	private refreshVisual(): void {
		const cfg = GameConfig.ENEMIES[this.type];
		const hw = cfg.width / 2;
		const fill = this.hitFlashTimer > 0 ? (this.parryFlash ? 0xff90cdf4 : 0xffffffff) : cfg.color;
		this.bodyDraw.clear();
		// 有美术素材（静态单帧或逐帧动画）时用精灵替掉方块倭寇
		const hasArt = artReady(`enemy_${this.type}`) || artAnimCount(`enemy_${this.type}`, `enemy_${this.type.toLowerCase()}`) > 0;
		if (!hasArt) {
			drawRect(this.bodyDraw, -hw, 0, cfg.width, cfg.height, fill, 0xff1a202c);
			// 倭刀指向目标：东面来敌朝左、西面来敌朝右
			if (this.dir === 1) {
				drawRect(this.bodyDraw, hw, cfg.height * 0.45, 16, 4, 0xffe2e8f0);
			} else {
				drawRect(this.bodyDraw, -hw - 16, cfg.height * 0.45, 16, 4, 0xffe2e8f0);
			}
		}
		// 血条（有底框素材时只画填充，底框由 e10 提供）
		const pct = Math.max(0, this.hp / this.maxHp);
		// 收银退兵的倭寇：名字变色，血条转成金色（不再流血）
		const baseName = this.type === 'SCOUT' ? '倭探' : cfg.name;
		if (this.bribed) {
			this.nameLabel.text = `${baseName}·收银退兵`;
			this.nameLabel.color = Color(0xfff6e05e);
		} else {
			let suffix = '';
			if (this.chargePending) suffix = '·居合·刀满';
			else if (this.chargeTimer > 0) suffix = '·居合';
			this.nameLabel.text = `${baseName}${suffix}`;
			let nameColor = this.type === 'BOSS' ? 0xfffeb2b2 : 0xffe2e8f0;
			if (this.chargeTimer > 0 || this.chargePending) nameColor = 0xfffff3c4;
			this.nameLabel.color = Color(nameColor);
		}
		if (this.barBgArt === undefined) {
			drawRect(this.bodyDraw, -hw - 4, cfg.height + 5, cfg.width + 8, 5, 0xff2d3748);
		}
		// 填充：常规走 e07 血条贴图（宽度随血量），「收银退兵」的金条继续走程序化 ——
		// 那张图是红的，染金要给 sprite 开调色，不值当为一条状态色引入新依赖
		const fillW = (cfg.width + 8) * pct;
		if (this.barFillArt !== undefined && !this.bribed) {
			this.barFillArt.visible = fillW > 0.5;
			if (this.barFillArt.visible) this.barFillArt.size = Size(fillW, 5);
		} else {
			if (this.barFillArt !== undefined) this.barFillArt.visible = false;
			drawRect(this.bodyDraw, -hw - 4, cfg.height + 5, fillW, 5, this.bribed ? 0xfff6e05e : 0xffe53e3e);
		}
		// 居合前摇：身前一道越拉越长的刀光，蓄满转成惨白（纯程序化，不依赖新贴图）
		const chargeSeconds = this.optNum(cfg.chargeSeconds, 0);
		if (chargeSeconds > 0 && (this.chargeTimer > 0 || this.chargePending)) {
			const progress = this.chargePending ? 1 : Math.max(0, 1 - this.chargeTimer / chargeSeconds);
			const reach = cfg.attackRange * progress;
			const bladeX = this.dir > 0 ? hw : -hw - reach;
			drawRect(this.bodyDraw, bladeX, cfg.height * 0.45, reach, 3, this.chargePending ? 0xfffff3c4 : 0xccffdca2);
			// 脚下压一层红光：隔老远也看得出「这刀要来了」
			drawRect(this.bodyDraw, -hw - 3, -3, cfg.width + 6, 6, 0x44e53e3e);
		}
		// 被吼声提了速：身后拖两道短风纹
		if (this.hasteTimer > 0) {
			const streak = cfg.width * 0.9;
			const backX = this.dir > 0 ? -hw - streak : hw;
			drawRect(this.bodyDraw, backX, cfg.height * 0.35, streak, 3, 0x99f6e05e);
			drawRect(this.bodyDraw, backX, cfg.height * 0.55, streak * 0.7, 3, 0x66f6e05e);
		}
		// 被鹿砦之类地形拖住脚：脚下压一道土黄、两侧各种一截断木屑。
		// 与怒吼的金黄横纹（在身侧、朝后）分得开，也刻意不占用受击闪白那两色，
		// 免得玩家把「踩到木头」读成「挨了一刀」或「被挡下了」。
		if (this.slowTimer > 0) {
			drawRect(this.bodyDraw, -hw - 4, -3, cfg.width + 8, 5, 0x66d69e2e);
			drawRect(this.bodyDraw, -hw - 9, 2, 5, 12, 0xff8b6f47);
			drawRect(this.bodyDraw, hw + 4, 2, 5, 12, 0xff8b6f47);
		}
	}

	/** 读可选配置字段（GameConfig.ENEMIES.* 里的技能项都是 ?: number） */
	private optNum(value: number | undefined, fallback: number): number {
		return value === undefined ? fallback : value;
	}

	/**
	 * 当前移速倍率 = 怒吼提速 × 地形减速。
	 *
	 * 以前这里只认 hasteTimer，于是「减速」根本没有可挂的出口：陷阱要么另立一套位移
	 * 公式（三处移动点各写一遍、彼此漂移），要么把怒吼提速覆盖掉。两个状态都乘在这
	 * 唯一出口上，才只有一份真相。
	 */
	private speedScale(): number {
		const h = this.hasteTimer > 0 ? this.hasteScale : 1;
		const s = this.slowTimer > 0 ? this.slowScale : 1;
		return h * s;
	}

	/**
	 * 施加地形减速（滩头鹿砦；以后的泥沼、竹签也用这一句）。
	 *
	 * 裁决口径：**取更强的一侧**（scale 更小者胜），并把计时器续到本次要求的秒数。
	 * 较弱的一侧来袭时只续命、不改写倍率 —— 两层地形叠在一起时不能互相踩，否则
	 * 「先踩鹿砦、再踩泥沼」的人会因为泥沼更弱而突然加快。
	 *
	 * ⚠ scale >= 1 根本不是减速，直接忽略（免得某个状态机把 1 当「清除」传进来，
	 *    反而给人挂上几秒的假减速）；下限 0.05，免得配置写坏把贼兵钉死在原地。
	 */
	public applySlow(scale: number, seconds: number): void {
		if (this.dead || this.escaped) return;
		if (scale >= 1 || seconds <= 0) return;
		const s = Math.max(0.05, scale);
		const wasSlowed = this.slowTimer > 0;
		if (!wasSlowed || s < this.slowScale) {
			this.slowScale = s;
			this.slowTimer = seconds;
		} else if (seconds > this.slowTimer) {
			this.slowTimer = seconds;
		}
		if (!wasSlowed) this.refreshVisual();
	}

	/** 是否正被地形拖着脚（探针出口，同时也是脚下土黄标记的开关） */
	public get slowed(): boolean {
		return this.slowTimer > 0;
	}

	/** 减速还剩几游戏秒（探针出口：值域必须落在陷阱给的余量之内） */
	public get slowRemain(): number {
		return this.slowTimer;
	}

	/** 累计地形伤（探针出口：拿它与实际掉血总量对账，证明确实绕过了格挡） */
	public get terrainDamageTaken(): number {
		return this.terrainDamageSum;
	}

	/** 地形伤实际作用了几次（探针出口） */
	public get terrainHits(): number {
		return this.terrainHitCount;
	}

	/**
	 * 地形伤（滩头鹿砦的尖木；以后的泥沼、竹签同理）：直接扣血。
	 *
	 * 三条口径：
	 *   1) **绕过格挡**：parryRatio 是「倭刀精锐吃刀有几率只掉一半血」的武技，鹿砦是插在
	 *      滩上的木头，没有格挡一说 ⇒ 绝不走 takeDamage()，也不碰 parryFlash。
	 *   2) **不闪白**：HitFlashFx 只有白（吃到了）与钢青（被挡下）两色，地形伤借用哪一色
	 *      都会与刀伤混淆。宁可让「血条缩短 + 脚下土黄标记 + 鹿砦自己在磨损」去说话，
	 *      也不制造第三种误读。
	 *   3) **死亡复用既有那一路**：倒地动画、赏银、击杀数全写在 collapse() 里，经验结算
	 *      归 GameScene.settleEnemyDeath（它有尸体台账）。自造一套就会出现「尸体不给经验」
	 *      或「双倍赏银」—— 那叫账本分裂，不是补丁。
	 */
	public terrainDamage(amount: number): void {
		if (this.dead || this.escaped) return;
		if (amount <= 0) return;
		this.terrainDamageSum += amount;
		this.terrainHitCount++;
		this.hp -= amount;
		if (this.hp <= 0) {
			this.collapse();
			return;
		}
		this.refreshVisual();
	}

	/**
	 * 接战前先问一句要不要拔刀蓄力（居合）。返回 true 表示这一帧被前摇吃掉，
	 * 调用方直接 return。只有配了 chargeSeconds 的精锐才有前摇；
	 * 已在缠斗（engaged）或已经蓄满（chargePending）时不重复起手。
	 */
	private tryBeginCharge(): boolean {
		const cfg = GameConfig.ENEMIES[this.type];
		const chargeSeconds = this.optNum(cfg.chargeSeconds, 0);
		if (chargeSeconds <= 0 || this.engaged || this.chargePending) return false;
		if (this.attackTimer > 0) return false;
		this.chargeTimer = chargeSeconds;
		this.refreshVisual();
		return true;
	}

	/** 这一刀的实际伤害：蓄满的居合吃 chargeDamageScale 倍率，出手即算接战 */
	private strikeDamage(): number {
		const cfg = GameConfig.ENEMIES[this.type];
		this.engaged = true;
		if (!this.chargePending) return cfg.attackDamage;
		this.chargePending = false;
		return cfg.attackDamage * this.optNum(cfg.chargeDamageScale, 1);
	}

	/**
	 * 怒吼纠集：冷却到了就吼一嗓子，同侧半径内的贼兵短暂提速（自己也算一份）。
	 * 吼声不靠时钟、只靠吼者每帧刷新 warCryTimer：吼者一死/一逃/一掉线，
	 * 别人下一帧就把它从广播表里摘掉，提速也就自然断掉。
	 */
	private tickWarCry(dt: number, cfg: EnemyConfig): void {
		const radius = this.optNum(cfg.warCryRadius, 0);
		const cooldown = this.optNum(cfg.warCryCooldown, 0);
		const scale = this.optNum(cfg.warCrySpeedScale, 1);
		if (radius > 0 && cooldown > 0 && this.warCryCdTimer <= 0) {
			this.warCryCdTimer = cooldown;
			this.warCryTimer = WAR_CRY_SECONDS;
			if (cryList.length >= WAR_CRY_MAX) cryList.splice(0, 1);
			cryList.push(this);
			this.hasteTimer = WAR_CRY_SECONDS;
			this.hasteScale = scale;
			soundSfx('wave_horn');
			this.refreshVisual();
		}
		if (this.warCryCdTimer > 0) this.warCryCdTimer = Math.max(0, this.warCryCdTimer - dt);
		if (this.warCryTimer > 0) this.warCryTimer = Math.max(0, this.warCryTimer - dt);
		if (this.hasteTimer > 0) {
			this.hasteTimer = Math.max(0, this.hasteTimer - dt);
			if (this.hasteTimer === 0) {
				this.hasteScale = 1;
				this.refreshVisual();
			}
		}
		// 听别人的嗓子：死人、逃兵、节点已不在场景里的（换场景残留）顺手摘掉
		for (let i = cryList.length - 1; i >= 0; i--) {
			const c = cryList[i];
			if (c.dead || c.escaped || c.bribed || c.warCryTimer <= 0 || c.node.parent === undefined) {
				cryList.splice(i, 1);
				continue;
			}
			if (c === this || c.side !== this.side) continue;
			const cCfg = GameConfig.ENEMIES[c.type];
			const cRadius = this.optNum(cCfg.warCryRadius, 0);
			if (cRadius <= 0 || Math.abs(c.x - this.x) > cRadius) continue;
			const cScale = this.optNum(cCfg.warCrySpeedScale, 1);
			const wasHasted = this.hasteTimer > 0;
			this.hasteTimer = Math.max(this.hasteTimer, c.warCryTimer);
			this.hasteScale = Math.max(this.hasteScale, cScale);
			if (!wasHasted) this.refreshVisual();
		}
	}

	/**
	 * 倭刀出手的一刀刀光：落在身前朝目标的一侧，用世界坐标报给特效层。
	 * 只在「真的挥出一刀」的分支里调，居合前摇不调 —— 否则蓄力会被看成已经出手。
	 * 叩门 / 砸墙 / 打宗祠也走这里：攻城同样是挥刀，不该默默掉血。
	 */
	private swingFx(targetX: number): void {
		const parent = this.node.parent;
		if (parent === undefined) return;
		const fx = GameConfig.COMBAT_FX;
		const body = GameConfig.ENEMIES[this.type];
		const dir = targetX >= this.x ? 1 : -1;
		playFx(
			parent,
			fx.slashArt,
			this.x + dir * (body.width / 2 + fx.slashOffsetX),
			GameConfig.GROUND_Y + fx.slashY,
			fx.slashLife,
			fx.slashGrow,
			0,
			dir < 0
		);
	}

	public takeDamage(amount: number, knockbackX = 0): void {
		if (this.dead) return;
		// 格挡：精锐吃刀有几率只掉一半血（parryRatio）。这记挡住了，连身位都没被推开。
		// 概率用 Math.random()：非存档向的即时战斗判定，不做可重现固定种子。
		const defCfg = GameConfig.ENEMIES[this.type];
		const parryRatio = this.optNum(defCfg.parryRatio, 0);
		const parried = parryRatio > 0 && Math.random() < parryRatio;
		this.parryFlash = parried;
		this.hp -= parried ? amount * 0.5 : amount;
		this.hitFlashTimer = GameConfig.COMBAT_FX.hitFlashSeconds;
		// 格挡闪钢青、吃到闪自，两色分开，玩家一眼能分辨这刀有没有被挡下
		this.flash.play(this.hitFlashTimer, parried);
		soundSfx(parried ? 'sword_slash' : 'hurt');
		if (knockbackX !== 0 && !parried) {
			this.x = Math.min(GameConfig.MAP_WIDTH - 40, this.x + knockbackX);
			this.node.x = this.x;
		}
		if (this.hp <= 0) {
			this.collapse();
			return;
		}
		this.refreshVisual();
	}

	/**
	 * 倒地的那一套动作 —— 全项目唯一入口（刀伤 takeDamage 与地形伤 terrainDamage 共用）。
	 *
	 * 为什么抽出来而不是在 terrainDamage 里再写一遍：这一支同时负责赏银、击杀数、
	 * 倒地动画计时与 'fall' 帧。两份写法迟早会漂移，漂移的结果就是「地上有尸体却
	 * 不给经验」或者「一具尸体发两遍赏银」。经验不在这里 —— 归 GameScene.settleEnemyDeath，
	 * 那里有尸体台账兜住「同一具尸体只认一次」。
	 */
	private collapse(): void {
		this.hp = 0;
		this.dead = true;
		// 死人不再挂着地形减速：update() 对 dead 直接早退，slowTimer 会冻在原地，
		// 探针就会读到「尸体仍在减速」这种自相矛盾的账。只清我自己新加的字段，
		// hasteTimer 一概不动（既有行为：吼过的贼兵死了，风纹就停在身上，无人读取）。
		this.slowTimer = 0;
		this.slowScale = 1;
		const cfg = GameConfig.ENEMIES[this.type];
		GameState.instance.addSilver(cfg.rewardSilver);
		GameState.instance.totalKills++;
		this.dying = 0.7;
		soundSfx('enemy_die');
		this.tickAnim(0);
	}

	/** 撁银买命：倭寇收钱掉头，头目收钱也只能被撁住一阵 */
	public bribe(): void {
		if (this.dead || this.bribed) return;
		this.bribed = true;
		if (this.type === 'BOSS') {
			this.bribeStunTimer = GameConfig.BRIBE_BOSS_STUN_SECONDS;
		} else {
			this.bribeStunTimer = 0;
		}
		this.refreshVisual();
	}

	/** 每帧推进倭寇动画；阵亡后只倒在地上，倒完自行退场。 */
	private tickAnim(dt: number): void {
		const styleId = `enemy_${this.type}`;
		const base = `enemy_${this.type.toLowerCase()}`;
		// 朝向看「这一帧往哪边挪」而不是出生侧：追击散兵会回头、退散会往海里跑，
		// 只看出生侧就会全程倒着走。
		const moveDx = this.x - this.animPrevX;
		const moving = Math.abs(moveDx) > 0.5;
		if (Math.abs(moveDx) > 0.2) this.faceRight = moveDx > 0;
		this.animPrevX = this.x;
		let name = 'idle';
		if (this.dead) {
			name = 'fall';
		} else if (this.attackTimer > 0) {
			name = 'attack';
		} else if (moving) {
			name = 'walk';
		}

		// 站立帧的命名是 `enemy_<type>_NN.png`（不带动作词），移动/出手/倒地才是 `_walk` / `_attack` / `_fall`
		let prefix = name === 'idle' ? base : `${base}_${name}`;
		let frames = artAnimCount(styleId, prefix);
		if (frames === 0 && name !== 'walk') {
			prefix = `${base}_walk`;
			frames = artAnimCount(styleId, prefix);
		}
		if (frames === 0) {
			prefix = base;
			frames = artAnimCount(styleId, prefix);
		}
		if (frames === 0) {
			artHide(this.artNode);
			return;
		}
		// 换动作就把推进量归零：出拳一定从第 1 帧起
		if (this.animName !== name) {
			this.animName = name;
			this.animAcc = 0;
		}
		const animDt = dt * GameConfig.ANIM_TIME_SCALE;
		// 走路按实际走过的距离推进（脚步跟地，不打滑）；其余按该动作的整轮时长推进
		this.animAcc =
			name === 'walk'
				? animAccByMove(this.animAcc, frames, Math.abs(moveDx))
				: animAccByTime(name, this.animAcc, frames, animDt);
		// 朝右有专门画好的帧（`*_r_NN`）就直接用：左右各一套贴图，比整体镜像干净
		const useRightArt = this.faceRight && artAnimCount(styleId, `${prefix}_r`) > 0;
		if (useRightArt) prefix = `${prefix}_r`;
		artAnimInto(this.artNode, styleId, prefix, animFrameOf(name, this.animAcc, frames));
		// 主图原生朝左：用左套图时朝右要翻；用右套图（原生朝右）时不翻
		this.artNode.scaleX = useRightArt ? 1 : this.faceRight ? -1 : 1;
	}

	public update(dt: number, villagers: Villager[]): void {
		// 阵亡：只播倒地动画，倒完移除节点（敌人已从战斗逻辑中除名）
		if (this.dead) {
			if (this.dying > 0) {
				this.dying = Math.max(0, this.dying - dt);
				this.tickAnim(dt);
				if (this.dying === 0) this.node.removeFromParent();
			}
			return;
		}
		if (this.escaped) return;

		this.tickAnim(dt);

		// 0. 收了银子就跑：头目只被撁住一阵，小兵直接掉头滚回海边
		if (this.bribed) {
			const cfg0 = GameConfig.ENEMIES[this.type];
			if (this.type === 'BOSS') {
				this.bribeStunTimer = Math.max(0, this.bribeStunTimer - dt);
				if (this.bribeStunTimer > 0) return;
				this.bribed = false;
				this.refreshVisual();
			} else {
				// 收银后退回自己登岸的那一头
				this.x += -this.dir * cfg0.moveSpeed * 1.3 * dt;
				this.node.x = this.x;
				if (this.x >= GameConfig.MAP_WIDTH - 130 || this.x <= 130) {
					this.escaped = true;
					this.node.removeFromParent();
				}
				return;
			}
		}

		if (this.attackTimer > 0) this.attackTimer = Math.max(0, this.attackTimer - dt);
		this.flash.tick(dt);
		if (this.hitFlashTimer > 0) {
			this.hitFlashTimer = Math.max(0, this.hitFlashTimer - dt);
			if (this.hitFlashTimer === 0) {
				this.parryFlash = false;
				this.refreshVisual();
			}
		}
		// 地形减速倒计时：陷阱每帧续期，贼兵一走出带子这几秒就走完。
		// 必须排在所有位移之前 —— 否则「这一帧出的带子」会白拿一次全额速度。
		if (this.slowTimer > 0) {
			this.slowTimer = Math.max(0, this.slowTimer - dt);
			if (this.slowTimer === 0) {
				this.slowScale = 1;
				this.refreshVisual();
			}
		}

		const cfg = GameConfig.ENEMIES[this.type];
		const gs = GameState.instance;

		// 怒吼纠集：精锐按冷却开喊（收钱退兵的贼兵走的是上面那条分支，不喊也听不见）
		this.tickWarCry(dt, cfg);

		// 居合蓄力中：原地顿住把势拉满，这一帧不出手、不叩门、不推进
		if (this.chargeTimer > 0) {
			this.chargeTimer = Math.max(0, this.chargeTimer - dt);
			if (this.chargeTimer === 0) {
				this.chargePending = true;
				soundSfx('sword_slash');
			}
			this.refreshVisual();
			return;
		}

		// 1.0 主角贴身上来动手：倭刀先回敬总指挥
		// 排在族丁之前：主角是主动进攻的一方，砍完能无伤走人就等于「白打」，
		// 这一档就是为了让出手付代价。只「在近处才打」，不追主角，所以不动波次节奏；
		// 族丁 / 夜袭猎杀 / 叩门 / 破内城水门 / 打宗祠的既有优先级顺序一概不改。
		if (playerTarget !== undefined && !playerTarget.dead) {
			if (Math.abs(playerTarget.x - this.x) <= cfg.attackRange) {
				if (this.tryBeginCharge()) return;
				if (this.attackTimer <= 0) {
					// 与族丁/猎杀分支同一拍：先占用 attackTimer，再结算这一刀
					this.attackTimer = cfg.attackInterval;
					const dmg = this.strikeDamage();
					// 击退方向按倭寇对着主角的朝向：把人往自己背后推
					const push = playerTarget.x >= this.x ? 1 : -1;
					this.swingFx(playerTarget.x);
					playerTarget.takeDamage(dmg, push * GameConfig.PLAYER.knockbackDistance);
				}
				return;
			}
		}

		// 1. 优先检查攻击范围内的我方族丁
		let targetVillager: Villager | undefined = undefined;
		let bestDist = cfg.attackRange;
		for (const v of villagers) {
			if (v.dead) continue;
			// 城墙栈道上的弓手够不着：贼兵全在平地，倭刀再长也砍不到离地 236 的人。
			// 这一条就是「上墙」的全部意义 —— 不给她加血、不加甲，只是让平地的刀与她无关。
			// ⚠ 近身索敌只按 |Δx| 判、不查高度，所以这个过滤必须显式写，不能指望几何自己成立。
			if (v.onWall) continue;
			// 驻塔的人同权免疫近战（第十九轮修）：塔比栈道更高，平地贼兵同样砍不到。
			// 漏掉这一条的后果不是「少挨一刀」而是整条防线自拆：炮手的 x 被钉在
			// garrisonStandX（就是塔/门楼的正下方），贼兵一走到门下必然 |Δx| ≤ attackRange
			// ⇒ 100% 被索敌 ⇒ 一刀下去 takeDamage 就把她踢下塔 ⇒ 炮台失去驻兵、从此不开火。
			// 用户报的「怪一到城门地下守炮的就下城」就是这条链，不是炮手自己怕死。
			if (v.garrisoned) continue;
			const d = Math.abs(v.x - this.x);
			if (d <= bestDist) {
				bestDist = d;
				targetVillager = v;
			}
		}

		if (targetVillager) {
			if (this.tryBeginCharge()) return;
			if (this.attackTimer <= 0) {
				this.attackTimer = cfg.attackInterval;
				this.swingFx(targetVillager.x);
				targetVillager.takeDamage(this.strikeDamage());
			}
			return;
		}

		// 1.5 夜袭猎杀：天黑后主动追杀滞留在城外的族丁（玩家可用 [K] 鸣鼓召回或派兵救援）
		if (gs.phase === 'NIGHT') {
			const wallX =
				this.side === 'E'
					? GameConfig.MAP_LANDMARKS.EAST_GATE.x
					: GameConfig.MAP_LANDMARKS.INNER_GATE.x;
			let straggler: Villager | undefined = undefined;
			let huntDist = GameConfig.ENEMY_HUNT_RANGE;
			for (const v of villagers) {
				if (v.dead) continue;
				// 同上：墙上的人不在平地猎杀名单里，栈道免疫近战
				if (v.onWall) continue;
				// 驻塔的也不算「滞留城外的落单者」：她在塔上操炮，不是迷路（与近身索敌同权）
				if (v.garrisoned) continue;
				// 只猎杀自己这一侧城外的人
				const outside = this.side === 'E' ? v.x > wallX : v.x < wallX;
				if (!outside) continue;
				const d = Math.abs(v.x - this.x);
				if (d <= huntDist) {
					huntDist = d;
					straggler = v;
				}
			}
			if (straggler !== undefined) {
				if (huntDist <= cfg.attackRange) {
					if (this.tryBeginCharge()) return;
					if (this.attackTimer <= 0) {
						this.attackTimer = cfg.attackInterval;
						this.swingFx(straggler.x);
						straggler.takeDamage(this.strikeDamage());
					}
				} else {
					const dir = straggler.x > this.x ? 1 : -1;
					// 还在追的路上：收刀入鞘，追上人重新接战时才拔刀
					this.engaged = false;
					this.chargePending = false;
					this.x += dir * cfg.moveSpeed * GameConfig.ENEMY_HUNT_SPEED_SCALE * this.speedScale() * dt;
					this.node.x = this.x;
				}
				return;
			}
		}

		// 没有活人在刀口上（去叩门、去凿墙、去推进）：收刀入鞘，
		// 下一次接战才重新拔刀蓄力，免得居合前摇被攻城动作吃掉。
		this.engaged = false;
		this.chargePending = false;

		// 2. 东面来敌：先叩东门（闭门且完好时）
		const eastGateX = GameConfig.MAP_LANDMARKS.EAST_GATE.x;
		if (this.side === 'E' && !gs.eastGateOpen && gs.eastGateHp > 0 && this.x >= eastGateX) {
			if (this.x - eastGateX <= cfg.attackRange + 24) {
				if (this.attackTimer <= 0) {
					this.attackTimer = cfg.attackInterval;
					this.swingFx(eastGateX);
					gs.eastGateHp = Math.max(0, gs.eastGateHp - cfg.attackDamage);
				}
				return;
			}
		}

		// 2b. 西面来敌：叩内城水门（闭门且完好时）—— 与上面那段东门同构、方向取反。
		// 西面贼从 -x 上岸、往 +x 推，所以它是从门的西侧叩：判据 this.x <= innerGateX，
		// 叩门距离用 innerGateX - this.x（东面是 this.x - eastGateX）。
		// swingFx(innerGateX) 必须留着：刀光是上一轮刚接好的表现层，叩门没有刀光就是哑巴攻城。
		const innerGateX = GameConfig.MAP_LANDMARKS.INNER_GATE.x;
		if (this.side === 'W' && !gs.innerGateOpen && gs.innerGateHp > 0 && this.x <= innerGateX) {
			if (innerGateX - this.x <= cfg.attackRange + 24) {
				if (this.attackTimer <= 0) {
					this.attackTimer = cfg.attackInterval;
					this.swingFx(innerGateX);
					gs.innerGateHp = Math.max(0, gs.innerGateHp - cfg.attackDamage);
				}
				return;
			}
		}

		// 3. 内城水门：以前这里无条件凿门、不看开合 —— 两道东门都能挡，西墙这道门却挡不住，
		// 逻辑层与画面层对同一件事的认知是相反的（门关着、铁闸落着，贼却直接穿过去凿）。
		// 现在关门掉血归上面的 2b 叩门分支，这里只负责放行：门开着或已被凿毁 ⇒ 直穿而过。

		// 4. 攻击王氏宗祠（两端来敌都得先打到城中）
		const hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x;
		if (Math.abs(this.x - hallX) <= cfg.attackRange + 36) {
			if (this.attackTimer <= 0) {
				this.attackTimer = cfg.attackInterval;
				this.swingFx(hallX);
				gs.ancestralHallHp = Math.max(0, gs.ancestralHallHp - cfg.attackDamage);
			}
			return;
		}

		// 朝宗祠推进（东面来敌向左，西面来敌向右）
		this.x =
			this.side === 'E'
				? Math.max(hallX, this.x - cfg.moveSpeed * this.speedScale() * dt)
				: Math.min(hallX, this.x + cfg.moveSpeed * this.speedScale() * dt);
		this.node.x = this.x;
	}
}
