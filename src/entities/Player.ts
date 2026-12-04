import { Color, DrawNode, Label, Node, Vec2 } from 'Dora';
import { GameConfig, LandmarkId } from 'src/config/GameConfig';
import { GameState } from 'src/config/GameState';
import { Enemy, setPlayerTarget } from 'src/entities/Enemy';
import { Villager } from 'src/entities/Villager';
import { animAccByMove, animAccByTime, animFrameOf, artAnimCount, artAnimFace, artAnimInto, artHide, artReady } from 'src/config/Assets';
import { playFx } from 'src/ui/Fx';
import { HitFlashFx } from 'src/ui/HitFlash';
import { soundSfx } from 'src/audio/Sound';

/** 主角贴边余量（世界坐标夹取）：沿用原有的 40 设计像素留白，不另起新数值 */
const PLAYER_EDGE_MARGIN = 40;
/** 倒地时把受伤帧纵向压扁的比例（纯视觉：没有专门的躺下帧，先靠压扁读出「躺着」的轮廓） */
const PRONE_SQUASH = 0.45;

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
 * 主角：筑堡总指挥 · 王叔杲
 */
export class Player {
	public readonly node: Node.Type;
	private readonly bodyDraw: DrawNode.Type;
	private readonly fxDraw: DrawNode.Type;
	private readonly nameLabel: Label.Type;
	private readonly artNode: Node.Type;

	public x: number = GameConfig.PLAYER.startX;
	public facing = 1; // 1 = 右, -1 = 左
	public moveTargetX: number | undefined = undefined;

	// ---- 主角血量：近身挨打要付代价（基础值来自 GameConfig.PLAYER，肉鸽层数经契约叠加）----
	/** 当前气血。上限见 maxHp getter；HUD 血条读这三个：hp / maxHp / dead */
	public hp: number = GameConfig.PLAYER.maxHp;
	/**
	 * 上一次已知的气血上限，onRogueChanged 靠它算「这次强化补了几点血」。
	 * 构造末尾对齐到当时的 maxHp（零层数 = 基础值），所以第一次调用不会白补。
	 */
	private lastMaxHp: number = GameConfig.PLAYER.maxHp;
	/** 倒地中（不是永久死亡，读秒后在宗祠复活） */
	public dead = false;
	/** 被放倒的次数（今晚丢了几段工期），HUD/结算可用 */
	public downs = 0;
	/** 受击无敌剩余秒数 */
	private invulnTimer = 0;
	/** 倒地复活读秒 */
	private reviveTimer = 0;
	/** 受伤演出剩余秒数（决定这一帧播 player_hurt 还是别的） */
	private hurtShowTimer = 0;
	/** 受击闪白层：主角挨倭刀也得有痛感反馈（原来只有 hurt 帧与压扁） */
	private readonly flash: HitFlashFx;

	public attackCooldownTimer = 0;
	public lightCooldownTimer = 0;
	public rallyCooldownTimer = 0;
	public auraTimer = 0;
	private slashFxTimer = 0;
	private animName = '';
	private animAcc = 0;
	private animPrevX: number = GameConfig.PLAYER.startX;

	constructor() {
		// 倭寇要知道该砍谁：主角进场时把自己登记成「可被攻击的目标」
		setPlayerTarget(this);
		this.node = Node();
		this.node.x = this.x;
		this.node.y = GameConfig.GROUND_Y;

		this.fxDraw = DrawNode();
		this.node.addChild(this.fxDraw);

		this.bodyDraw = DrawNode();
		this.node.addChild(this.bodyDraw);

		// 美术挂点：位置在方块层之上、姓名牌之下
		this.artNode = Node();
		this.node.addChild(this.artNode);

		// 受击闪白：乌纱袍本体发亮（传美术挂点，姓名牌不参与）
		this.flash = new HitFlashFx(this.artNode);

		this.nameLabel = Label('sarasa-mono-sc-regular', 16) as Label.Type;
		this.nameLabel.text = GameConfig.PLAYER.name;
		this.nameLabel.color = Color(0xfffff3c4);
		this.nameLabel.y = 86;
		this.node.addChild(this.nameLabel);

		// 气血与上限对齐一次：maxHp 现在是 getter（含已选强化的加值），
		// 所以「带着层数进场」也要满血起步；零层数时它逐位等于基础值，不改变原行为。
		this.lastMaxHp = this.maxHp;
		this.hp = this.maxHp;
		this.redrawBody();
	}

	// ================= 肉鸽强化契约访问器 =================
	// 命名与 GameConfig.ROGUE_CARDS 的 stat 一一对应；HUD / GameScene 侧一律按这些名字读，
	// 不要再直接读 GameConfig.PLAYER.* —— 那条路绕过了层数，会变成「卡选了没反应」。
	// ⚠ 回归底线：rogueMul 无卡返回 1、rogueAdd 无卡返回 0，所以未选任何强化时
	//    每个访问器都逐位等于 GameConfig.PLAYER.* 的原值（tools/_probe_roguestats.lua A 段逐个对账）。
	// 取值一律现从 GameState.instance 取，不缓存：层数是运行中变的，缓存就是「选了卡要等重启才生效」。

	/** 重拳伤害（麒麟步）：力贯千斤 ×1.25/层 */
	public get attackDamage(): number {
		return GameConfig.PLAYER.attackDamage * GameState.instance.rogueMul('fistDamage');
	}

	/** 轻拳伤害（平A）：连环快拳 ×1.2/层 */
	public get lightDamage(): number {
		return GameConfig.PLAYER.lightDamage * GameState.instance.rogueMul('lightDamage');
	}

	/** 出手距离：梢子鞭长 +18/层。麒麟步的前出判定、落点扫掠都读它 */
	public get attackRange(): number {
		return GameConfig.PLAYER.attackRange + GameState.instance.rogueAdd('attackRange');
	}

	/** 移速：麒麟健步 ×1.12/层 */
	public get moveSpeed(): number {
		return GameConfig.PLAYER.moveSpeed * GameState.instance.rogueMul('moveSpeed');
	}

	/** 重拳击退距离：震字诀 +20/层（轻拳的 lightKnockback 契约没给卡，仍读原值） */
	public get knockbackDistance(): number {
		return GameConfig.PLAYER.knockbackDistance + GameState.instance.rogueAdd('knockback');
	}

	/** 忠义光环半径：鼓角相闻 +40/层。isInAura 与光环圆环演出都读它 */
	public get auraRadius(): number {
		return GameConfig.PLAYER.auraRadius + GameState.instance.rogueAdd('auraRadius');
	}

	/** 重拳冷却（麒麟步）：换气归元 ×0.85/层（<1 = 更快） */
	public get attackCooldown(): number {
		return GameConfig.PLAYER.attackCooldown * GameState.instance.rogueMul('cooldown');
	}

	/** 轻拳冷却：与重拳共用换气归元这一张卡 */
	public get lightCooldown(): number {
		return GameConfig.PLAYER.lightCooldown * GameState.instance.rogueMul('cooldown');
	}

	/** 鸣鼓集结冷却：也吃换气归元（号令同样是喘气的活儿） */
	public get rallyCooldown(): number {
		return GameConfig.PLAYER.rallyCooldown * GameState.instance.rogueMul('cooldown');
	}

	/**
	 * 气血上限 = 基础 + 铜皮铁骨 ×层数。
	 * 以前是 readonly 字段，改成 getter 后 hpRatio / desperate / heal / revive 的夹取
	 * 全部自动跟上（它们读的都是 this.maxHp，不是常量）。
	 * ⚠ 层数变化后必须调 onRogueChanged()，否则涨的上限只是一条空杆。
	 */
	public get maxHp(): number {
		return GameConfig.PLAYER.maxHp + GameState.instance.rogueAdd('maxHp');
	}

	/**
	 * 强化层数变化后由外部（选卡结算点）调用：把新增的气血上限补成当前血量。
	 * 旧值怎么来的：private lastMaxHp 记住上一次已知的上限，构造末尾 = 当时的 maxHp；
	 * 每次调用先算 delta = 新上限 - lastMaxHp，再把 lastMaxHp 推到新值。
	 * 三条口径：
	 *   - 只加不减（契约里没有降上限的卡；真出现了就走下面的夹取，不回补）；
	 *   - 倒地中不补：复活时 hp 按 maxHp × reviveHpRatio 重装，本来就吃到了新上限，
	 *     这里再补就是双重受益；但 lastMaxHp 照样推进，免得复活后翻旧账；
	 *   - 结果一律夹在 [0, 新上限]。
	 */
	public onRogueChanged(): void {
		const newMax = this.maxHp;
		const delta = newMax - this.lastMaxHp;
		this.lastMaxHp = newMax;
		if (delta <= 0 || this.dead) return;
		this.hp = Math.max(0, Math.min(newMax, this.hp + delta));
		this.redrawFx();
	}

	// ---- 对外接口：HudLayer 画血条读 hp / maxHp / dead，倒计时与闪烁读下面这几个 getter ----

	/** 血条比例 0~1 */
	public get hpRatio(): number {
		return this.maxHp > 0 ? Math.max(0, Math.min(1, this.hp / this.maxHp)) : 0;
	}

	/** 搏命状态：血掉到 desperateThreshold 以下（倒地时不算） */
	public get desperate(): boolean {
		return !this.dead && this.hp <= this.maxHp * GameConfig.PLAYER.desperateThreshold;
	}

	/**
	 * 搏命倍率：出拳伤害与出手间隔都按它缩放；GameScene 打码头/城墙也该乘这个。
	 * ⚠ 与肉鸽是**复合**关系，不是互相覆盖，实际合成为：
	 *   出手伤害 = PLAYER.attackDamage × rogueMul('fistDamage') × attackScale
	 *   出手间隔 = PLAYER.attackCooldown × rogueMul('cooldown') ÷ attackScale
	 * 乘除都只作用在各自的访问器上，顺序不产生覆盖（搏命不改层数、层数不改血量阈值）。
	 */
	public get attackScale(): number {
		return this.desperate ? GameConfig.PLAYER.desperateAttackScale : 1;
	}

	/** 倒地后还剩几秒醒来（没倒地返回 0），HUD 倒计时用 */
	public get reviveRemain(): number {
		return this.dead ? Math.max(0, this.reviveTimer) : 0;
	}

	/** 受击无敌还剩几秒，HUD 血条闪烁用 */
	public get invulnRemain(): number {
		return this.invulnTimer;
	}

	/**
	 * 挨一记倭刀。无敌期内（含刚复活那一段）直接吞掉，
	 * 免得被几个贼兵在同一帧里抽干。击退一律继续用 MAP_WIDTH 夹坐标。
	 */
	public takeDamage(amount: number, knockbackX = 0): void {
		if (this.dead || amount <= 0) return;
		if (this.invulnTimer > 0) return;
		this.hp -= amount;
		this.invulnTimer = GameConfig.PLAYER.hurtInvulnSeconds;
		// 受伤演出窗口 = 无敌帧长度（player_hurt 只有一帧，播完停住）
		this.hurtShowTimer = GameConfig.PLAYER.hurtInvulnSeconds;
		this.flash.play();
		soundSfx('hurt');
		if (knockbackX !== 0) {
			this.x = Math.max(
				PLAYER_EDGE_MARGIN,
				Math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, this.x + knockbackX)
			);
			this.node.x = this.x;
		}
		if (this.hp <= 0) {
			this.hp = 0;
			this.dead = true;
			this.downs++;
			this.reviveTimer = GameConfig.PLAYER.reviveDelaySeconds;
			this.moveTargetX = undefined;
			// 光环跟着人一起倒下去，别让倒地中的主角还在给族人提速
			this.auraTimer = 0;
			this.nameLabel.text = `${GameConfig.PLAYER.name}·倒地`;
			// 'player_down' 还没排进 Sound.ts 的 SFX_FILES，素材到位前是静默的
			soundSfx('player_down');
		}
		this.redrawFx();
	}

	/** 加血（宗祠祈福之类的外部结算用）；扶不起倒地中的人 */
	public heal(amount: number): void {
		if (this.dead || amount <= 0) return;
		this.hp = Math.min(this.maxHp, this.hp + amount);
		this.redrawFx();
	}

	/** 读秒到头：在王氏宗祠重新站起来，带 reviveHpRatio 的血 */
	private revive(): void {
		this.dead = false;
		this.reviveTimer = 0;
		this.hp = Math.max(1, Math.round(this.maxHp * GameConfig.PLAYER.reviveHpRatio));
		this.x = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x;
		this.node.x = this.x;
		this.moveTargetX = undefined;
		// 刚醒给一段无敌，免得在宗祠门口被守着的贼兵当场再放倒
		this.invulnTimer = GameConfig.PLAYER.hurtInvulnSeconds;
		this.hurtShowTimer = 0;
		this.nameLabel.text = GameConfig.PLAYER.name;
		soundSfx('upgrade');
		playFx(this.node.parent, 'fx_shockwave', this.x, GameConfig.GROUND_Y + 4, 0.3, 0.8, 0);
		this.redrawBody();
	}

	private redrawBody(): void {
		this.bodyDraw.clear();
		// 有美术素材（静态单帧或逐帧动画）时用精灵替掉方块小人
		if (artReady('player_idle') || artAnimCount('player_idle', 'player') > 0) {
			return;
		}
		// 官袍躯干
		drawRect(this.bodyDraw, -16, 0, 32, 54, GameConfig.PLAYER.color, 0xfffff3c4);
		// 头部与明代乌纱帽
		drawRect(this.bodyDraw, -10, 54, 20, 16, 0xfffbd38d);
		drawRect(this.bodyDraw, -13, 68, 26, 8, 0xff1a202c);
		// 佩剑朝向指示
		const swordX = this.facing > 0 ? 14 : -34;
		drawRect(this.bodyDraw, swordX, 26, 20, 5, 0xffe2e8f0);
	}

	private redrawFx(): void {
		this.fxDraw.clear();
		// 搏命：名字变红 + 身后一层血色底光（fxDraw 在精灵下层，所以做成大一圈的包络）
		this.nameLabel.color = Color(this.desperate ? 0xfff56565 : 0xfffff3c4);
		if (this.desperate) {
			drawRect(this.fxDraw, -22, -3, 44, 62, 0x55e53e3e);
		}
		if (this.auraTimer > 0) {
			// 忠义光环范围提示圆环：半径跟着鼓角相闻一起长
			const r = this.auraRadius;
			const segments = 32;
			for (let i = 0; i < segments; i++) {
				const a1 = (i / segments) * Math.PI * 2;
				const a2 = ((i + 1) / segments) * Math.PI * 2;
				this.fxDraw.drawSegment(
					Vec2(Math.cos(a1) * r, 24 + Math.sin(a1) * 28),
					Vec2(Math.cos(a2) * r, 24 + Math.sin(a2) * 28),
					1.5,
					Color(0x66f6ad55)
				);
			}
		}
		// 【已删】出拳时身前那个黄框：它是美术没到位时的「攻击范围占位框」
		// （fill 0x88fefcbf / 描边 0xfff6e05e，110x40）。现在拳头有刀光特效，
		// 再挂个黄框就成了「人物身前有个黄框框」，整块去掉。
	}

	/** 每帧推进主角动画：预步 / 普通攻击 / 行走 / 站立，缺帧逐级回退。 */
	private tickAnim(dt: number): void {
		const moveDx = this.x - this.animPrevX;
		const moving = Math.abs(moveDx) > 0.5;
		this.animPrevX = this.x;
		let name = 'idle';
		if (this.dead || this.hurtShowTimer > 0) name = 'hurt';
		else if (this.slashFxTimer > 0) name = this.auraTimer > 0 ? 'qilin' : 'attack';
		else if (moving) name = 'walk';

		let prefix = `player_${name}`;
		let frames = artAnimCount('player_idle', prefix);
		if (frames === 0 && name !== 'walk') {
			prefix = 'player_attack';
			frames = artAnimCount('player_idle', prefix);
		}
		if (frames === 0) {
			prefix = 'player_idle';
			frames = artAnimCount('player_idle', prefix);
		}
		if (frames === 0) {
			artHide(this.artNode);
			this.artNode.scaleY = this.dead ? PRONE_SQUASH : 1;
			return;
		}
		// 换动作就把推进量归零：出拳/麒麟步一定从第 1 帧起，不从半截插入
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
		artAnimInto(this.artNode, 'player_idle', prefix, animFrameOf(name, this.animAcc, frames));
		artAnimFace(this.artNode, 'player_idle', this.facing < 0);
		// 倒地就把身形压扁：没有专门的躺下帧，压扁至少看得出「人不在站着」
		this.artNode.scaleY = this.dead ? PRONE_SQUASH : 1;
	}

	public update(dt: number, moveInput: number): LandmarkId | undefined {
		// 无敌/受伤演出要先于动画推进：hurtShowTimer 决定这一帧播哪套帧
		if (this.invulnTimer > 0) {
			this.invulnTimer = Math.max(0, this.invulnTimer - dt);
		}
		if (this.hurtShowTimer > 0) {
			this.hurtShowTimer = Math.max(0, this.hurtShowTimer - dt);
		}
		this.tickAnim(dt);
		this.flash.tick(dt);
		if (this.attackCooldownTimer > 0) {
			this.attackCooldownTimer = Math.max(0, this.attackCooldownTimer - dt);
		}
		if (this.lightCooldownTimer > 0) {
			this.lightCooldownTimer = Math.max(0, this.lightCooldownTimer - dt);
		}
		if (this.rallyCooldownTimer > 0) {
			this.rallyCooldownTimer = Math.max(0, this.rallyCooldownTimer - dt);
		}
		if (this.auraTimer > 0) {
			this.auraTimer = Math.max(0, this.auraTimer - dt);
		}
		if (this.slashFxTimer > 0) {
			this.slashFxTimer = Math.max(0, this.slashFxTimer - dt);
		}

		if (this.dead) {
			// 倒地：不能移动、不能出手、不能交互，读满 reviveDelaySeconds 在宗祠醒来
			this.reviveTimer -= dt;
			if (this.reviveTimer <= 0) {
				this.revive();
			}
			this.redrawFx();
			return undefined;
		}

		let dir = moveInput;
		if (dir !== 0) {
			this.moveTargetX = undefined;
		} else if (this.moveTargetX !== undefined) {
			const diff = this.moveTargetX - this.x;
			if (Math.abs(diff) <= 8) {
				this.moveTargetX = undefined;
			} else {
				dir = diff > 0 ? 1 : -1;
			}
		}

		if (dir !== 0) {
			const newFacing = dir > 0 ? 1 : -1;
			if (newFacing !== this.facing) {
				this.facing = newFacing;
				this.redrawBody();
			}
			this.x += dir * this.moveSpeed * dt;
			this.x = Math.max(PLAYER_EDGE_MARGIN, Math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, this.x));
		}

		this.node.x = this.x;
		this.redrawFx();
		return this.findNearestLandmark();
	}

	public findNearestLandmark(): LandmarkId | undefined {
		// 倒地中不给交互提示（HUD 的操作面板也就跟着没有）
		if (this.dead) return undefined;
		let bestId: LandmarkId | undefined = undefined;
		let bestDist = GameConfig.PLAYER.interactRange;
		const landmarks = GameConfig.MAP_LANDMARKS;
		const keys = Object.keys(landmarks) as LandmarkId[];
		for (const key of keys) {
			if (key === 'WEST_COAST' || key === 'EAST_COAST') {
				continue;
			}
			const lm = landmarks[key];
			const dist = Math.abs(this.x - lm.x);
			if (dist <= bestDist) {
				bestDist = dist;
				bestId = key;
			}
		}
		return bestId;
	}

	/**
	 * J 键 / 攻击按钮：王家拳 · 麒麟步
	 */
	public triggerQilinStep(enemies: Enemy[]): { triggered: boolean; hitCount: number } {
		if (this.dead) return { triggered: false, hitCount: 0 };
		if (this.attackCooldownTimer > 0) {
			return { triggered: false, hitCount: 0 };
		}

		// 搏命时攻速与伤害一起抬：冷却除以倍率，伤害乘倍率。
		// 冷却的装载值 = PLAYER.attackCooldown × rogueMul('cooldown') ÷ attackScale
		this.attackCooldownTimer = this.attackCooldown / this.attackScale;
		soundSfx('qilin_punch');
		soundSfx('shockwave');
		this.auraTimer = GameConfig.PLAYER.auraDuration;
		this.slashFxTimer = 0.22;
		this.moveTargetX = undefined;

		const oldX = this.x;
		this.x = Math.max(
			PLAYER_EDGE_MARGIN,
			Math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, this.x + this.facing * GameConfig.PLAYER.dashDistance)
		);
		this.node.x = this.x;

		// 刀光必须画在「冲拳之后」的位置：先位移再出光，否则光会留在起手点、
		// 人已经窜出去一个身位，看起来就是「特效位置不对」。
		// y 是特效的「中心」（fx_slash 用 ay:0.5），所以给胸口高度：
		// 弧顶刚过头、弧底扫到脚，不再是以前那样浮在头顶上。
		playFx(
			this.node.parent,
			'fx_slash',
			this.x + this.facing * 40,
			GameConfig.GROUND_Y + 32,
			0.26,
			0.35,
			0,
			this.facing < 0
		);
		// 脚踏地皮的一圈冲击波：冲刺落点分脚，不是浮在半空
		playFx(this.node.parent, 'fx_shockwave', this.x, GameConfig.GROUND_Y + 4, 0.3, 0.8, 0);
		// 身后补一道残影，让 110 像素的位移有轨迹感
		playFx(
			this.node.parent,
			'fx_slash',
			(oldX + this.x) / 2,
			GameConfig.GROUND_Y + 30,
			0.2,
			0.6,
			0,
			this.facing < 0
		);

		let hitCount = 0;
		const reach = this.attackRange;
		for (const enemy of enemies) {
			if (enemy.dead) continue;
			const dx = enemy.x - oldX;
			const inFront = this.facing > 0 ? dx >= -20 && dx <= reach + 50 : dx <= 20 && dx >= -(reach + 50);
			const nearEnd = Math.abs(enemy.x - this.x) <= reach;
			if (inFront || nearEnd) {
				enemy.takeDamage(
					this.attackDamage * this.attackScale,
					this.facing * this.knockbackDistance
				);
				hitCount++;
			}
		}

		this.redrawFx();
		return { triggered: true, hitCount };
	}

	/**
	 * 普通攻击：短平快的一拳，原地出手、可连按（Space / L / 点按「拳」键）。
	 * 与麒麟步的区别：麒麟步是带 110 像素突进的爆发技（冷却长），
	 * 普通攻击是站桩小连段（冷却短、伤害低、无位移），用来补刀和打断。
	 */
	public triggerLightAttack(enemies: Enemy[]): { triggered: boolean; hitCount: number } {
		if (this.dead) return { triggered: false, hitCount: 0 };
		if (this.lightCooldownTimer > 0) {
			return { triggered: false, hitCount: 0 };
		}
		// 装载值 = PLAYER.lightCooldown × rogueMul('cooldown') ÷ attackScale
		this.lightCooldownTimer = this.lightCooldown / this.attackScale;
		soundSfx('sword_slash');
		// 复用 attack 帧：slashFxTimer 期间 tickAnim 会切到 player_attack_* 动画
		this.slashFxTimer = Math.max(this.slashFxTimer, 0.16);
		this.moveTargetX = undefined;

		playFx(
			this.node.parent,
			'fx_slash',
			this.x + this.facing * 30,
			GameConfig.GROUND_Y + 30,
			0.18,
			0.28,
			0,
			this.facing < 0
		);

		let hitCount = 0;
		const range = GameConfig.PLAYER.lightRange;
		for (const enemy of enemies) {
			if (enemy.dead) continue;
			const dx = enemy.x - this.x;
			const inFront =
				this.facing > 0 ? dx >= -16 && dx <= range : dx <= 16 && dx >= -range;
			if (inFront) {
				enemy.takeDamage(
					this.lightDamage * this.attackScale,
					this.facing * GameConfig.PLAYER.lightKnockback
				);
				hitCount++;
			}
		}
		this.redrawFx();
		return { triggered: true, hitCount };
	}

	/**
	 * K 键 / 号令按钮：鸣鼓集结
	 */
	public triggerRally(villagers: Villager[]): { triggered: boolean; recalledCount: number } {
		if (this.dead) return { triggered: false, recalledCount: 0 };
		if (this.rallyCooldownTimer > 0) {
			return { triggered: false, recalledCount: 0 };
		}
		this.rallyCooldownTimer = this.rallyCooldown;
		soundSfx('drum_rally');
		let recalledCount = 0;

		for (const v of villagers) {
			if (v.dead) continue;
			if (v.x > GameConfig.MAP_LANDMARKS.EAST_GATE.x) {
				// 城外的族人：直接召回内城水门之内的安全区（盐田/海岸很远，得跑一阵）
				v.orderRally(
					GameConfig.MAP_LANDMARKS.INNER_GATE.x - 60 + ((v.id % 5) - 2) * 22,
					8.0
				);
				recalledCount++;
			} else if (v.role === 'MILITIA' || v.role === 'KUNG_FU') {
				v.orderRally(this.x, 3.0);
				recalledCount++;
			}
		}
		return { triggered: true, recalledCount };
	}

	/**
	 * 忠义光环是否罩住这个 x。半径读 auraRadius 访问器（鼓角相闻 +40/层），
	 * 所以这张卡是真的把族丁吃到的提速范围铺开，不是空杆。
	 */
	public isInAura(targetX: number): boolean {
		return this.auraTimer > 0 && Math.abs(targetX - this.x) <= this.auraRadius;
	}
}
