import { BlendFunc, BlendOp, Color, Node, Sprite } from 'Dora';
import { GameConfig } from 'src/config/GameConfig';
import { artEachSprite } from 'src/config/Assets';

/**
 * ============================================================
 *  受击闪白（族丁 / 倭寇 / 主角共用）—— 精灵级
 * ============================================================
 *
 * 闪的是**人物贴图自己的轮廓**，不是套在他身上的白框。
 *
 * 为什么只能走叠加混合：
 *   - 引擎没有 2D 的 shader 材质接口（`Material3D` 只服务 Model3D），
 *     所以没法在片元里做 `mix(texel, white, k)` 这种标准白化；
 *   - `Sprite.color` 是**乘法**调色（Dora 文档：设成白 = 无变化），只能压暗、提不亮；
 *   - `Sprite.texture` 是 readonly，造不出「同贴图副本」去叠一层，
 *     而动画每 0.08s 就换一张可见帧精灵，副本根本追不上帧。
 *   ⇒ 唯一不动美术、不碰 shader 的做法：把当前可见帧精灵的 blendFunc 切成
 *     SrcAlpha + One，让它把自己再叠一遍 —— 贴图轮廓原地发亮，亮部直接饱和成白。
 *
 * 为什么是硬闪、不做淡出：叠加混合下把亮度衰减到 0 等于「人物不画了」，
 * 会看见人消失一下。所以亮满一小戛（`COMBAT_FX.hitFlashSeconds`）再啪地恢复。
 *
 * 为什么要遍历全部帧精灵：只点亮「当前那张」会把上一张永久留在叠加态，
 * 下次轮播到它就无故发亮。所以点亮与还原都走 artEachSprite。
 *
 * 探针友好：`flashingSprites` 是「此刻有几张帧精灵处于叠加态」，
 * 断言它能直接判「闪的是精灵本体、没污染别的帧、播完不残留」——
 * 这比读 DrawNode 的 opacity 强，因为 DrawNode 画了什么探针读不到。
 */

/** 叠加混合缓存：BlendFunc 要在引擎跑起来之后才建，不能放模块顶层 */
let additiveCache: BlendFunc.Type | undefined = undefined;
/** Sprite 的默认混合（SrcAlpha + InvSrcAlpha，即标准 alpha 混合）：闪白结束必须还原成它 */
let normalCache: BlendFunc.Type | undefined = undefined;
/** 乘法调制的中性色（白）：还原时把闪色洗掉 */
let whiteCache: Color.Type | undefined = undefined;

/** 取「只加亮不遮挡」的混合函数（与 PixelFx / 气劲波的 additive 同一档）。 */
export function additiveBlend(): BlendFunc.Type {
	if (additiveCache === undefined) {
		additiveCache = BlendFunc(BlendOp.SrcAlpha, BlendOp.One);
	}
	return additiveCache;
}

function normalBlend(): BlendFunc.Type {
	if (normalCache === undefined) {
		normalCache = BlendFunc(BlendOp.SrcAlpha, BlendOp.InvSrcAlpha);
	}
	return normalCache;
}

function whiteColor(): Color.Type {
	if (whiteCache === undefined) {
		whiteCache = Color(255, 255, 255, 255);
	}
	return whiteCache;
}

/**
 * 一层贴在人物贴图上的受击闪白。
 * 用法：实体构造时 `new HitFlashFx(this.artNode)`（传**美术挂点**，不是实体节点）；
 * `takeDamage` 里 `play()`；每帧 `tick(dt)`。
 * 挂点下没有精灵（还没补图）时什么都不做 —— 那种角色由实体的程序化方块分支负责闪。
 */
export class HitFlashFx {
	/** 美术挂点：帧精灵与静态单帧都在这儿 */
	private readonly holder: Node.Type;
	/** 剩余闪白秒数（游戏秒） */
	private timer = 0;
	/** 这一次闪白的总长 */
	private total = 0;
	/** 格挡闪（钢青）而不是普白：区分「被挡下」与「吃到了」 */
	private parry = false;
	/** 脏标记：非闪白期间 tick 直接返回，不去遍历 12 个标签 */
	private dirty = false;
	/** 上一次 apply 实际点亮了几张帧精灵 */
	private applied = 0;

	constructor(holder: Node.Type) {
		this.holder = holder;
	}

	/** 播一次闪白。seconds 传 0 时用配置默认时长。 */
	public play(seconds = 0, parry = false): void {
		const cfg = GameConfig.COMBAT_FX;
		this.total = seconds > 0 ? seconds : cfg.hitFlashSeconds;
		this.timer = this.total;
		this.parry = parry;
		this.dirty = true;
		this.apply();
	}

	/** 每帧推进：到点就把所有帧精灵还原成默认混合。 */
	public tick(dt: number): void {
		if (!this.dirty && this.timer <= 0) return;
		if (this.timer > 0) {
			this.timer = Math.max(0, this.timer - dt);
		}
		this.apply();
		if (this.timer <= 0) this.dirty = false;
	}

	/** 还剩几秒 */
	public get remain(): number {
		return this.timer;
	}

	/** 是否正在闪 */
	public get active(): boolean {
		return this.timer > 0;
	}

	/** 是否格挡闪（探针断言分色用） */
	public get isParry(): boolean {
		return this.parry;
	}

	/**
	 * 此刻处于叠加态的帧精灵张数。
	 * 探针靠它判三件事：闪的是精灵本体（> 0）、没污染其它帧（== 1）、
	 * 播完不残留（== 0）。
	 */
	public get flashingSprites(): number {
		return this.applied;
	}

	private apply(): void {
		const cfg = GameConfig.COMBAT_FX;
		const on = this.timer > 0;
		let lit = 0;
		if (on) {
			const rgb = this.parry ? cfg.parryFlashRgb : cfg.hitFlashRgb;
			const tint = Color(rgb[0], rgb[1], rgb[2], 255);
			const additive = additiveBlend();
			artEachSprite(this.holder, (s: Sprite.Type): void => {
				if (s.visible) {
					s.blendFunc = additive;
					s.color = tint;
					lit++;
				} else {
					// 不可见的帧必须保持默认，否则轮播到它时会无故发亮
					s.blendFunc = normalBlend();
					s.color = whiteColor();
				}
			});
		} else {
			const normal = normalBlend();
			const white = whiteColor();
			artEachSprite(this.holder, (s: Sprite.Type): void => {
				s.blendFunc = normal;
				s.color = white;
			});
		}
		this.applied = lit;
	}
}
