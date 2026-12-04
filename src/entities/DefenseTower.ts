import { Color, DrawNode, Label, Node, Sprite, Vec2 } from 'Dora';
import { GameConfig } from 'src/config/GameConfig';
import { GameState, TowerState } from 'src/config/GameState';
import { Enemy } from 'src/entities/Enemy';
import { Villager } from 'src/entities/Villager';
import { artHide, artInto, artSprite } from 'src/config/Assets';
import { playFx } from 'src/ui/Fx';
import { soundSfx } from 'src/audio/Sound';

interface Projectile {
	x: number;
	y: number;
	targetX: number;
	speed: number;
	elapsed: number;
	duration: number;
	startX: number;
	startY: number;
	damage: number;
	splashRadius: number;
	/** 有美术素材时该弹道的精灵节点（否则回退到 DrawNode 绘制）。 */
	art: Node.Type | undefined;
}

/**
 * 塔身几何一律从 GameConfig.TOWER_GEOMETRY 取（旧版写死在这里，地面塔与门顶炮
 * 共用同一套常量却无处对账，TODO(主控) 已在第七轮关掉）。
 * 局部坐标均相对塔自身原点：地面塔的原点在地平线，门顶炮的原点在炮架底。
 */
const GEO = GameConfig.TOWER_GEOMETRY;
const TOWER_BODY_TOP = GEO.bodyTop;
const GARRISON_SPACING = GEO.garrisonSpacing;
const LABEL_Y = GEO.labelY;
const LABEL_Y_MANNED = GEO.labelYManned;

/** 炮口烟的一帧推进与飘升（四帧轮播，素材缺失则 holder 里什么都没有，不报错） */
interface SmokePuff {
	holder: Node.Type;
	sprite: Sprite.Type | undefined;
	frame: number;
	elapsed: number;
	baseY: number;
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
		draw.drawPolygon(verts, Color(fillColor), 1.5, Color(borderColor));
	} else {
		draw.drawPolygon(verts, Color(fillColor));
	}
}

/**
 * 敌台佛郎机炮台。箭楼那一档已于第十二轮按用户令删除：三座开局白送的 ARROW
 * 敌台从 TOWER_SLOTS 撤走，射箭职能整体搬到城墙栈道的垛口（GameConfig.WALL_WALK）。
 */
export class DefenseTower {
	public readonly state: TowerState;
	/** 玩家是否走到跟前：空位标签只在近处显示 */
	private nearby = false;
	public readonly node: Node.Type;
	private readonly bodyDraw: DrawNode.Type;
	private readonly projDraw: DrawNode.Type;
	private readonly titleLabel: Label.Type;
	private readonly artNode: Node.Type;
	/** 门顶炮专用：炮架与炮身分两个挂点，便于两态换图与单独定位炮轴 */
	private readonly mountHolder: Node.Type;
	private readonly bodyHolder: Node.Type;
	/** 两态提示层：必须挂在 artNode 之上，否则暗罩/战旗会被塔身贴图盖掉 */
	private readonly overlayDraw: DrawNode.Type;

	private cooldownTimer = 0;
	private projectiles: Projectile[] = [];
	private smokes: SmokePuff[] = [];
	/**
	 * 塔上驻兵名册。塔不再是自动开火的机器：没得人爬上去，它就是一件死兵器。
	 * 名额取 GameConfig.TOWER_STATS[type].garrisonSlots。
	 */
	private garrisonList: Villager[] = [];

	constructor(state: TowerState) {
		this.state = state;

		this.node = Node();
		this.node.x = state.x;
		// 地面塔坐在地平线上；门顶炮坐在门楼的步道面上（state.mountY 已由配置推到安全区）
		this.node.y = state.mountY;

		this.bodyDraw = DrawNode();
		this.node.addChild(this.bodyDraw);

		// 美术挂点
		this.artNode = Node();
		this.node.addChild(this.artNode);

		// 门顶炮的两张图（地面塔永远不碰这两个节点）
		this.mountHolder = Node();
		this.node.addChild(this.mountHolder);
		this.bodyHolder = Node();
		this.node.addChild(this.bodyHolder);

		this.overlayDraw = DrawNode();
		this.node.addChild(this.overlayDraw);

		this.projDraw = DrawNode();
		this.node.addChild(this.projDraw);

		this.titleLabel = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		this.titleLabel.y = 148;
		this.node.addChild(this.titleLabel);

		this.refreshVisual();
	}

	public setNearby(v: boolean): void {
		if (this.nearby === v) return;
		this.nearby = v;
		this.refreshVisual();
	}

	// ---------------- 驻兵 ----------------

	/** 这座塔的驻兵名额（GameConfig.TOWER_STATS[type].garrisonSlots） */
	public get garrisonCapacity(): number {
		return GameConfig.TOWER_STATS[this.state.type].garrisonSlots;
	}

	/** 塔上现有几名驻兵 */
	public get garrisonCount(): number {
		return this.garrisonList.length;
	}

	/** 塔上有没有人 */
	public hasGarrison(): boolean {
		return this.garrisonList.length > 0;
	}

	/** 名额已满 */
	public isFull(): boolean {
		return this.garrisonList.length >= this.garrisonCapacity;
	}

	/** 现在能不能再上人（已修好、没打塌、还有空位） */
	public canBoard(): boolean {
		return this.state.unlocked && this.state.hp > 0 && !this.isFull();
	}

	/** 这名族丁是否就在这座塔上 */
	public hasVillager(villager: Villager): boolean {
		return this.garrisonIndexOf(villager) >= 0;
	}

	/** 驻兵名册（副本，场景做 HUD / 交互面板可直接遍历） */
	public garrisonVillagers(): Villager[] {
		const list: Villager[] = [];
		for (const v of this.garrisonList) list.push(v);
		return list;
	}

	/**
	 * 派一名族丁上塔。成功返回 true。
	 * 拒绝的情况：人已死、塔未修好/已打塌、名额已满、或他本来就在这座塔上。
	 * 从别的塔调人时这里先把人请下来，原塔下一帧自行清名册。
	 */
	public assign(villager: Villager): boolean {
		if (villager.dead || !this.canBoard()) return false;
		if (villager.garrisonTowerId === this.state.id) return false;
		if (villager.garrisonTowerId !== undefined) villager.leaveTower();
		const slot = this.garrisonList.length;
		this.garrisonList.push(villager);
		villager.boardTower(
			this.state.id,
			this.state.x + this.garrisonOffsetX(slot) + this.state.deckX,
			// boardTower 吃的是「相对地平线的抬高」，而 deckY 是塔自身的局部高度：
			// 地面塔 mountY == GROUND_Y，两者相等；门顶炮差一个 mountY，
			// 不换算的话炮手会站在门脚下的地上，炮却在头顶 200 单位上。
			this.state.mountY - GameConfig.GROUND_Y + this.state.deckY
		);
		this.refreshVisual();
		return true;
	}

	/** 把一名族丁请下塔（落回塔基原地）。不在本塔返回 false */
	public release(villager: Villager): boolean {
		const idx = this.garrisonIndexOf(villager);
		if (idx < 0) return false;
		this.garrisonList.splice(idx, 1);
		villager.leaveTower();
		this.refreshVisual();
		return true;
	}

	/** 弃守/塔塌：全员落回地面，名册清空，不留野指针 */
	public releaseAll(): void {
		for (const v of this.garrisonList) v.leaveTower();
		this.garrisonList = [];
		this.refreshVisual();
	}

	private garrisonIndexOf(villager: Villager): number {
		for (let i = 0; i < this.garrisonList.length; i++) {
			if (this.garrisonList[i] === villager) return i;
		}
		return -1;
	}

	/** 第 slot 个驻兵相对塔心的横向站位（居中排开） */
	private garrisonOffsetX(slot: number): number {
		return (slot - (this.garrisonCapacity - 1) / 2) * GARRISON_SPACING;
	}

	/** 清掉阵亡或已被调去别塔的驻兵；名册真的变了才重画塔 */
	private pruneGarrison(): void {
		const kept: Villager[] = [];
		for (const v of this.garrisonList) {
			if (v.dead || v.garrisonTowerId !== this.state.id) continue;
			kept.push(v);
		}
		if (kept.length !== this.garrisonList.length) {
			this.garrisonList = kept;
			this.refreshVisual();
		}
	}

	public refreshVisual(): void {
		this.bodyDraw.clear();
		this.overlayDraw.clear();
		const stats = GameConfig.TOWER_STATS[this.state.type];
		// 门顶炮走独立画法：它骑在门楼上，不能拿地面塔那堆台基矩形去画
		if (this.state.gateMount !== undefined) {
			this.refreshGateCannon();
			return;
		}
		if (!this.state.unlocked) {
			artHide(this.artNode);
			this.artNode.y = 0;
			// 空位不是一条白条：石砌台基 + 四根标高的木栅，远远看到就知道「这里还能修」
			drawRect(this.bodyDraw, -30, 0, 60, 10, 0xff6b7280, 0xff1a202c);
			drawRect(this.bodyDraw, -24, 10, 48, 14, 0xff556170, 0xff1a202c);
			for (const sx of [-20, -8, 6, 18]) {
				drawRect(this.bodyDraw, sx, 24, 4, 22, 0xff8b6f47, 0xff3b3026);
			}
			drawRect(this.bodyDraw, -22, 44, 44, 5, 0xff8b6f47, 0xff3b3026);
			this.titleLabel.text = '炮台空位(未修)';
			this.titleLabel.color = Color(0xffa0aec0);
			this.titleLabel.y = 62;
			// 只有走到跟前才报字，不然一片「炮台空位」挡着城墙
			this.titleLabel.visible = this.nearby;
			return;
		}

		// 石砌敌台底座 + 炮位
		// 有美术素材时用精灵替掉程序化炮台（2 级换升级版贴图；骑墙的敌台 lv1 用上墙段）
		// 只剩佛郎机炮台一型，但 baseArt 这个中间变量必须留着：assetcov 的
		// 「敌台分型/上墙/二级」规则挂的锚点就是下面两段 `${baseArt}_…` 模板字面量，
		// 改成拼死的 id 会让那条规则打 RULE-STALE、把整套素材账目拖脏。
		const baseArt = 'tower_cannon';
		// 骑墙判据：WALL_TOWER 那座箭楼已随箭塔一起删了，只剩内城炮台坐在城墙上
		const isOnWall = this.state.id === 'INNER_TOWER';
		const artId =
			this.state.hp <= 0
				? `${baseArt}_broken`
				: this.state.level >= 2
					? `${baseArt}_lv2`
					: isOnWall
						? `${baseArt}_onwall`
						: baseArt;
		this.artNode.y = this.state.hp > 0 && this.state.level < 2 && isOnWall ? 205 : 0;
		const towerArt = artInto(this.artNode, artId);
		const manned = this.garrisonList.length > 0;
		const pct = Math.max(0, this.state.hp / this.state.maxHp);
		if (towerArt === undefined) {
			drawRect(this.bodyDraw, -28, 0, 56, 105, 0xff4a5568, 0xffa0aec0);
			drawRect(this.bodyDraw, -32, 105, 64, 24, stats.color, 0xffe2e8f0);
			// 炮管探出炮架一截：只剩炮台一型，不用再分型
			drawRect(this.bodyDraw, 12, 112, 26, 8, 0xff1a202c);
			if (!manned) {
				drawRect(this.overlayDraw, -32, 0, 64, TOWER_BODY_TOP + 24, 0x99121a24);
			} else {
				drawRect(this.overlayDraw, -9, TOWER_BODY_TOP - 34, 18, 30, 0xffe53e3e, 0xfff6e05e);
			}
			drawRect(this.bodyDraw, -26, TOWER_BODY_TOP + 29, 52, 5, 0xff2d3748);
			drawRect(this.bodyDraw, -26, TOWER_BODY_TOP + 29, 52 * pct, 5, 0xff63b3ed);
			this.titleLabel.y = manned ? LABEL_Y_MANNED : LABEL_Y;
		} else {
			// 有美术素材时不画程序化棕色女墙与半透明黑罩，改为轻微压暗表现无人驻守，文字与血条贴合塔顶上方
			towerArt.color = Color(manned ? 0xffffffff : 0xffa6b6c8);
			const topY =
				this.state.level < 2 && isOnWall
					? 285
					: this.state.level >= 2
						? 255
						: 280;
			drawRect(this.bodyDraw, -26, topY + 6, 52, 5, 0xff2d3748);
			drawRect(this.bodyDraw, -26, topY + 6, 52 * pct, 5, 0xff63b3ed);
			this.titleLabel.y = topY + (manned ? 28 : 22);
		}

		this.titleLabel.text = manned
			? `${stats.name} Lv.${this.state.level} · 驻兵 ${this.garrisonList.length}/${this.garrisonCapacity}`
			: `${stats.name} Lv.${this.state.level} · 无人驻守`;
		this.titleLabel.color = Color(manned ? 0xfffefcbf : 0xffa0aec0);
	}

	/**
	 * 门顶炮的视觉：炮架骑在门楼步道面上，炮身轴心 = state.mouthY。
	 * 炮架与炮身分两个挂点，是为了「未架 / 已架」两态只增减炮身而门楼本体永远不动 ——
	 * 跟两道门的铁闸说同一种话：建筑不跳体积，只有兵器在变。
	 */
	private refreshGateCannon(): void {
		const gc = GameConfig.GATE_CANNON;
		const stats = GameConfig.TOWER_STATS[this.state.type];
		// 地面塔那张台基贴图在门顶不适用，先摘干净
		artHide(this.artNode);
		this.artNode.y = 0;
		if (!this.state.unlocked) {
			artHide(this.mountHolder);
			artHide(this.bodyHolder);
			// 空炮位：两根木桩加一道横木，远远就看得出「这门楼预备架炮」
			drawRect(this.bodyDraw, -30, 0, 60, 6, 0xff6b7280, 0xff1a202c);
			for (const sx of [-26, 21]) {
				drawRect(this.bodyDraw, sx, 6, 5, 26, 0xff8b6f47, 0xff3b3026);
			}
			this.titleLabel.text = '门顶炮位(未架)';
			this.titleLabel.color = Color(0xffa0aec0);
			this.titleLabel.y = gc.topLocal + 12;
			this.titleLabel.visible = this.nearby;
			return;
		}
		this.mountHolder.y = 0;
		const mountArt = artInto(this.mountHolder, 'gate_cannon_mount');
		if (mountArt === undefined) {
			drawRect(this.bodyDraw, -35, 0, 70, 35, 0xff4a5568, 0xff1a202c);
		}
		// 炮身挂点的 ay = 0.5（贴图垂直居中），所以 holder.y 直接就是炮轴高度
		this.bodyHolder.y = this.state.mouthY;
		const bodyArt = artInto(this.bodyHolder, 'gate_cannon_body');
		if (bodyArt === undefined) {
			drawRect(this.bodyDraw, -40, this.state.mouthY - 22, 80, 45, stats.color, 0xff1a202c);
		}
		// 无炮手时用与地面塔一致的精灵微暗染色，绝不画半透明灰黑大罩块或炮手红黄方框
		const manned = this.garrisonList.length > 0;
		const tint = Color(manned ? 0xffffffff : 0xff9fb0c4);
		if (mountArt !== undefined) mountArt.color = tint;
		if (bodyArt !== undefined) bodyArt.color = tint;
		if (mountArt === undefined && bodyArt === undefined && !manned) {
			drawRect(this.overlayDraw, -42, 0, 84, gc.topLocal, 0x99121a24);
		}
		const pct = Math.max(0, this.state.hp / this.state.maxHp);
		drawRect(this.bodyDraw, -26, gc.topLocal + 8, 52, 5, 0xff2d3748);
		drawRect(this.bodyDraw, -26, gc.topLocal + 8, 52 * pct, 5, 0xff63b3ed);
		this.titleLabel.text = manned
			? `门顶${stats.name} · 炮手 ${this.garrisonList.length}/${this.garrisonCapacity}`
			: `门顶${stats.name} · 无炮手`;
		this.titleLabel.color = Color(manned ? 0xfffefcbf : 0xffa0aec0);
		this.titleLabel.y = gc.topLocal + 20;
		// 门楼上的标签只在跟前显示：两道门相距 340 单位，常显会叠成两行字墙
		this.titleLabel.visible = this.nearby;
	}

	/** 开火那一瞬的炮口烟：四帧轮播，播完自动摘掉 holder */
	private spawnMuzzleSmoke(targetX: number): void {
		const smoke = GameConfig.MUZZLE_SMOKE;
		if (smoke.frames.length === 0) return;
		const holder = Node();
		holder.x = (targetX >= this.state.x ? 1 : -1) * smoke.muzzleX;
		holder.y = this.state.mouthY;
		this.node.addChild(holder);
		this.smokes.push({
			holder,
			sprite: artInto(holder, smoke.frames[0]),
			frame: 0,
			elapsed: 0,
			baseY: this.state.mouthY,
		});
	}

	private tickSmoke(dt: number): void {
		if (this.smokes.length === 0) return;
		const smoke = GameConfig.MUZZLE_SMOKE;
		const last = smoke.frames.length - 1;
		const kept: SmokePuff[] = [];
		for (const s of this.smokes) {
			s.elapsed += dt;
			const frame = Math.floor(s.elapsed / smoke.stepSeconds);
			if (frame >= smoke.frames.length) {
				s.holder.removeFromParent(true);
				continue;
			}
			if (frame !== s.frame) {
				s.frame = frame;
				s.sprite = artInto(s.holder, smoke.frames[frame]);
			}
			const u = last > 0 ? frame / last : 1;
			s.holder.y = s.baseY + smoke.rise * u;
			if (s.sprite !== undefined) {
				s.sprite.opacity = 1 - u * 0.75;
			}
			kept.push(s);
		}
		this.smokes = kept;
	}

	public update(dt: number, enemies: Enemy[]): void {
		// 更新飞行中的弹道（以塔自身为局部坐标系）
		this.projDraw.clear();
		// 烟必须在任何 early return 之前推：塔被打塌时，已经在飞的烟不能冻在半空
		this.tickSmoke(dt);
		const remaining: Projectile[] = [];
		// 弹丸落点的局部高度：地面塔算回来还是 28，门顶炮则要一路降到地平线。
		// 不换算的话炮弹会停在半空（局部 28 = 世界 332），而炸光却在地面 142。
		const landY = GameConfig.GROUND_Y + 28 - this.state.mountY;
		for (const p of this.projectiles) {
			p.elapsed += dt;
			const t = Math.min(1, p.elapsed / p.duration);
			p.x = p.startX + (p.targetX - p.startX) * t;
			// 佛郎机弹道的高抛弧（箭那种 24 单位的平射弧随箭塔一起删了）
			const arc = Math.sin(t * Math.PI) * 55;
			p.y = p.startY * (1 - t) + landY * t + arc;

			const localX = p.x - this.state.x;
			if (p.art !== undefined) {
				p.art.x = localX;
				p.art.y = p.y;
			} else {
				// 缺图兜底：炮弹画成一颗暖黄亮点
				this.projDraw.drawDot(Vec2(localX, p.y), 6, Color(0xfff6ad55));
			}

			if (t >= 1) {
				if (p.art !== undefined) {
					p.art.removeFromParent();
				}
				this.applyImpact(p, enemies);
			} else {
				remaining.push(p);
			}
		}
		this.projectiles = remaining;

		// 名册自愈：驻兵阵亡或被调去别的塔，这里就把他请出名册
		this.pruneGarrison();

		if (!this.state.unlocked || this.state.hp <= 0) {
			// 塔被打塌：塔顶的人跟着落回地面，不跟着兵器一起埋
			if (this.garrisonList.length > 0) this.releaseAll();
			return;
		}

		if (this.cooldownTimer > 0) {
			this.cooldownTimer = Math.max(0, this.cooldownTimer - dt);
			return;
		}

		// 无人驻守的塔不开火：敌台是兵器，得有人爬上去才打得出去
		if (this.garrisonList.length === 0) return;

		const stats = GameConfig.TOWER_STATS[this.state.type];
		// 齐射：几名驻兵就在射程内挑几个最近的敌人，一人一矢；没那许多人就少射几矢
		const volley: Enemy[] = [];
		for (let shot = 0; shot < this.garrisonList.length; shot++) {
			let target: Enemy | undefined = undefined;
			let bestDist = stats.range;
			for (const e of enemies) {
				if (e.dead || this.alreadyInVolley(volley, e)) continue;
				const d = Math.abs(e.x - this.state.x);
				if (d <= bestDist) {
					bestDist = d;
					target = e;
				}
			}
			if (target === undefined) break;
			volley.push(target);
		}

		if (volley.length === 0) return;

		this.cooldownTimer = stats.cooldown;
		for (const v of this.garrisonList) v.markTowerShot();
		for (const e of volley) this.shoot(e, 1);
	}

	private alreadyInVolley(volley: Enemy[], e: Enemy): boolean {
		for (const picked of volley) {
			if (picked === e) return true;
		}
		return false;
	}

	/**
	 * 麒麟步号令：不管冷却，立刻朝主角冲过去那一段最多的敌人放一发。
	 * 只打自己射程内的目标：这段城墙上没敌台，号令就没回应。
	 * 返回是否真的出了手。
	 */
			public forceFire(enemies: Enemy[], preferX: number): boolean {
		if (!this.state.unlocked || this.state.hp <= 0) return false;
		// 号令也要有人接：空塔没人替主角放出这一箭
		if (this.garrisonList.length === 0) return false;
		const stats = GameConfig.TOWER_STATS[this.state.type];
		let target: Enemy | undefined = undefined;
		let best = stats.range + 1;
		for (const e of enemies) {
			if (e.dead) continue;
			if (Math.abs(e.x - this.state.x) > stats.range) continue;
			const d = Math.abs(e.x - preferX);
			if (d <= best) {
				best = d;
				target = e;
			}
		}
		if (target === undefined) return false;
		// 号令加速：下一次自动开火只等一半冷却
		this.cooldownTimer = stats.cooldown * 0.5;
		for (const v of this.garrisonList) v.markTowerShot();
		this.shoot(target, GameConfig.QILIN.DAMAGE_SCALE);
		return true;
	}

	/** 出一发炮弹。scale 是威力倍数，号令时 > 1。 */
	private shoot(target: Enemy, scale: number): void {
		const stats = GameConfig.TOWER_STATS[this.state.type];
		const mouth = this.state.mouthY;
		soundSfx('cannon_fire');
		// 炮口烟：以前开火只有一声炮响加落点炸光，发射那一瞬连烟都没有
		this.spawnMuzzleSmoke(target.x);
		// 宗祠士气亦鼓舞炮手：每级 +12% 威力
		const dmg = Math.round(
			stats.damage *
				(1 + 0.25 * (this.state.level - 1)) *
				(1 + GameState.instance.moraleBonus) *
				scale
		);
		const speed = GEO.cannonFlightSpeed;
		const dist = Math.max(40, Math.abs(target.x - this.state.x));
		const projArt = artSprite('proj_cannonball');
		if (projArt !== undefined) {
			projArt.x = 0;
			projArt.y = mouth;
			this.node.addChild(projArt);
		}
		this.projectiles.push({
			x: this.state.x,
			y: mouth,
			startX: this.state.x,
			startY: mouth,
			targetX: target.x,
			speed,
			elapsed: 0,
			duration: dist / speed,
			damage: dmg,
			splashRadius: GameConfig.TOWER_STATS.CANNON.splashRadius,
			art: projArt,
		});
	}

	private applyImpact(p: Projectile, enemies: Enemy[]): void {
		// 炮弹落点炸开一下（素材缺失则什么都不画）
		soundSfx('cannon_hit');
		playFx(
			this.node.parent,
			'fx_cannon_hit',
			p.targetX,
			GameConfig.GROUND_Y + 38,
			0.3,
			0.35,
			0
		);
		if (p.splashRadius > 0) {
			for (const e of enemies) {
				if (!e.dead && Math.abs(e.x - p.targetX) <= p.splashRadius) {
					e.takeDamage(p.damage, 18);
				}
			}
			return;
		}

		let hit: Enemy | undefined = undefined;
		let bestDist = 45;
		for (const e of enemies) {
			if (e.dead) continue;
			const d = Math.abs(e.x - p.targetX);
			if (d < bestDist) {
				bestDist = d;
				hit = e;
			}
		}
		if (hit) {
			hit.takeDamage(p.damage, 6);
		}
	}
}
