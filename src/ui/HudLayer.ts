import { Color, DrawNode, Label, Node, Size, Sprite, Vec2 } from 'Dora';
import { GameConfig, GateMountId, LandmarkId, NightWaveConfig, TowerFocus, difficultyProfile, rogueCardById } from 'src/config/GameConfig';
import { GameState } from 'src/config/GameState';
import { Screen } from 'src/config/Screen';
import { artAt, artHide, artInto, artSprite, artStretch } from 'src/config/Assets';
import { soundIsMuted, soundSfx, soundToggleMuted } from 'src/audio/Sound';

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

export function createButton(
	text: string,
	w: number,
	h: number,
	bgColor: number,
	onClick: () => void,
	fontSize = 15,
	iconId: string | undefined = undefined,
	disabled = false
): Node.Type {
	const btn = Node();
	btn.size = Size(w, h);
	// 锚点必须是 (0,0)：引擎里带 size 的节点，其子节点原点 = 矩形左下角 =
	// position - anchor*size（实测：anchor 默认 (0.5,0.5) 时子节点 (0,0) 落在
	// position-(w/2,h/2)）。而全部调用点都按「x/y 是按钮左下角」来排：
	// 标题 W/2-120、弹窗 cx-110、技能键 w-20-btnW、地标键 b2.x = 前一个 x+宽。
	// 漏掉这行会让每个按钮整体左偏 w/2、下偏 h/2，且点击矩形跟着错位在
	// 可见按钮的左下方（点不中）。
	btn.anchor = Vec2(0, 0);
	btn.touchEnabled = true;

	// 按钮四态贴图（e04 一套）：普通 / 悬停 / 按下 / 作废。
	// 缺哪张就往回退：悬停/按下/作废都退到普通态，普通态也没才退到程序化方块。
	// 只建不显示的全套图层，切态只改 visible —— 避免每次 hover 都重新建精灵。
	const fitLayer = (art: Sprite.Type | undefined): Sprite.Type | undefined => {
		if (art === undefined) return undefined;
		art.anchor = Vec2(0, 0);
		art.size = Size(w, h);
		art.visible = false;
		btn.addChild(art);
		return art;
	};
	const layNormal = fitLayer(artStretch('ui_btn_normal', w, h));
	const layHover = fitLayer(artStretch('ui_btn_hover', w, h));
	const layPressed = fitLayer(artStretch('ui_btn_pressed', w, h));
	const layDisabled = fitLayer(artStretch('ui_btn_disabled', w, h));
	if (layNormal === undefined && layHover === undefined && layPressed === undefined && layDisabled === undefined) {
		const bg = DrawNode();
		drawRect(bg, 0, 0, w, h, bgColor, 0xffe2e8f0);
		btn.addChild(bg);
	}

	/** 切态：想要的态缺图就退到普通态；四条全缺（纯程序化）时什么都不做。 */
	const setState = (want: 'normal' | 'hover' | 'pressed' | 'disabled'): void => {
		const pick =
			want === 'disabled' ? (layDisabled !== undefined ? layDisabled : layNormal)
				: want === 'pressed' ? (layPressed !== undefined ? layPressed : layNormal)
					: want === 'hover' ? (layHover !== undefined ? layHover : layNormal)
						: layNormal;
		if (layDisabled !== undefined) layDisabled.visible = pick === layDisabled;
		if (layPressed !== undefined) layPressed.visible = pick === layPressed;
		if (layHover !== undefined) layHover.visible = pick === layHover;
		if (layNormal !== undefined) layNormal.visible = pick === layNormal;
	};

	const lbl = Label('sarasa-mono-sc-regular', fontSize) as Label.Type;
	lbl.text = text;
	lbl.color = Color(0xfffefcbf);
	lbl.x = w / 2;
	lbl.y = h / 2;
	btn.addChild(lbl);

	// 按钮左侧的工具小图标（有素材才显示）
	if (iconId !== undefined) {
		const icon = artSprite(iconId);
		if (icon !== undefined) {
			icon.anchor = Vec2(0, 0.5);
			icon.x = 10;
			icon.y = h / 2;
			btn.addChild(icon);
			lbl.x = w / 2 + 13;
		}
	}

	// 悬停 / 按下反馈（sfx_ui_hover 很短，靠 SFX_GAP 限流，不会连成一片）
	// ⚠ 引擎只有 onMouseMove（指针在节点内移动才回调），**没有 onMouseLeave**，
	// 所以悬停态靠「最后一次移动后 0.3s 内算 hover」的衰减计时器退出，
	// 否则鼠标离开后按钮会永远停在亮色态。
	let hoverTimer = 0;
	btn.onMouseMove(() => {
		soundSfx('ui_hover');
		if (disabled) return;
		setState('hover');
		hoverTimer = 0.3;
	});
	btn.onTapBegan(() => {
		if (!disabled) setState('pressed');
	});
	btn.onTapEnded(() => {
		soundSfx('ui_click');
		// 松手时指针通常还在按钮上，先回悬停态，再由计时器退回普通态
		if (!disabled) setState('hover');
		onClick();
	});
	btn.schedule((dt: number) => {
		if (hoverTimer > 0) {
			hoverTimer -= dt;
			if (hoverTimer <= 0 && !disabled) setState('normal');
		}
		return false;
	});
	// 作废态（已满级之类）：有图走 e04 灰态，没图就整体压不透明度，两条路都给个区分
	if (disabled) {
		btn.opacity = 0.6;
		setState('disabled');
	} else {
		setState('normal');
	}
	return btn;
}

export interface HudCallbacks {
	onSkipDay: () => void;
	onInteract: (optionIndex?: number) => void;
	/** 敌台交互：(塔 id, 0 = 修筑/派族丁登塔, 1 = 升级)。塔不是地标，走独立通道 */
	onTowerInteract: (towerId: string, optionIndex: number) => void;
	/** 普通攻击：短距离平A（空格 / L / 点按“拳”键） */
	onLightAttack: () => void;
	onQilinStep: () => void;
	onRally: () => void;
	onBribe: () => void;
	onVictoryModalConfirm: () => void;
	/** 肉鸽三选一：点中一张卡就交这个 id（选定即扣一次欠账，不给二次机会） */
	onRogueChoose: (id: string) => void;
}

/** 每帧交给 HUD 的额外态势（营建进度 / 招募读秒 / 城外未归人数 / 投银与民居） */
export interface HudExtraInfo {
	projects: { label: string; pct: number; workers: number }[];
	recruitRemain: number;
	stragglers: number;
	/** 民居：住得下多少人 / 其中几间还是空地 */
	housing: number;
	emptyLots: number;
	/** 民居自然添丁进度 0~1 */
	houseSpawn: number;
	/** 当前地标的投银进度（例：「宗祠营建 12/18 两」） */
	donation: string;
}

/**
 * 站到民居投银点旁边时交给 HUD 的民居焦点描述（第十九轮加）。
 * 民居不在 MAP_LANDMARKS 里，Player.findNearestLandmark() 永远量不到它，所以「站到民居旁」
 * 面板上原本一颗按钮都没有（只有 3 秒 toast）—— 与敌台 TowerFocus 同一条纯数据通路，
 * 不自创第二套：HUD 不反向依赖实体类，只读这份数据。
 * ⚠ 喂这份数据的 handoff 点在 GameScene 的 hud.update 调用行（那行在 A 路并发的禁区里），
 *   没传就等于民居面板不会出现；GameScene.handleInteract 的民居优先分支照旧能按 [E] 投银。
 */
export interface HouseFocus {
	/** gs.houses 的下标（也是捐银池 key 'HOUSE:i' 里的那个 i） */
	index: number;
	/** 当前等级（0 = 还是空地） */
	level: number;
	/** 等级上限（HOUSE_MAX_LEVEL） */
	maxLevel: number;
	/** 下一级要投多少银：与 GameScene.houseUpgradeCost 同一条价目 */
	cost: number;
	/** 这间正在施工中（按钮作废态，免得玩家重复投银） */
	underProject: boolean;
}

/** 肉鸽卡面尺寸（设计单位，与屏幕宽度无关；三张并排的总宽在 layout() 里按安全框缩放） */
const CARD_W = 196;
const CARD_H = 186;
const CARD_GAP = 14;

interface RogueCardParts {
	node: Node.Type;
	name: Label.Type;
	desc: Label.Type;
	stack: Label.Type;
	/** 这张卡面当前装的卡 id（'' = 空面）。选卡回调读它，不靠 node.tag（引擎会吞空串） */
	id: string;
}

/**
 * 一张可点的强化卡：卡名 / 一层效应 / 已叠 X 上限 Y。
 * 底板优先用按钮四态的普通态（e04，已在 ART 登记），缺图退到程序化方块 ——
 * 与 createButton 同一套「贴图兜底 + DrawNode 退化」的写法。
 * 文字一律由 showRogueModal 按 ROGUE_CARDS 填，这里不写死任何卡名与数值。
 */
function createRogueCard(onChoose: (id: string) => void): RogueCardParts {
	const card = Node();
	card.size = Size(CARD_W, CARD_H);
	// 同 createButton：带 size 的节点，子节点原点 = 矩形左下角 = position - anchor*size
	card.anchor = Vec2(0, 0);
	card.touchEnabled = true;
	card.opacity = 0.96;

	const art = artStretch('ui_btn_normal', CARD_W, CARD_H);
	if (art !== undefined) {
		art.anchor = Vec2(0, 0);
		art.size = Size(CARD_W, CARD_H);
		card.addChild(art);
	} else {
		const bg = DrawNode();
		drawRect(bg, 0, 0, CARD_W, CARD_H, 0xff1a202c, 0xff9ae6b4);
		card.addChild(bg);
	}

	const name = Label('sarasa-mono-sc-regular', 20) as Label.Type;
	name.color = Color(0xfff6e05e);
	name.anchor = Vec2(0.5, 0.5);
	name.x = CARD_W / 2;
	name.y = CARD_H - 34;
	card.addChild(name);

	const desc = Label('sarasa-mono-sc-regular', 15) as Label.Type;
	desc.color = Color(0xffe2e8f0);
	desc.anchor = Vec2(0.5, 0.5);
	desc.x = CARD_W / 2;
	desc.y = CARD_H / 2 - 4;
	desc.textWidth = CARD_W - 26;
	card.addChild(desc);

	const stack = Label('sarasa-mono-sc-regular', 13) as Label.Type;
	stack.color = Color(0xff9ae6b4);
	stack.anchor = Vec2(0.5, 0.5);
	stack.x = CARD_W / 2;
	stack.y = 26;
	card.addChild(stack);

	const parts: RogueCardParts = { node: card, name, desc, stack, id: '' };

	// 引擎只有 onMouseMove、没有 onMouseLeave（实测事实），所以悬停只做「点亮 + 音效」，
	// 按下与常态用 opacity 表达，不靠计时器退态 —— 卡面不必四态那么讲究。
	card.onMouseMove(() => {
		soundSfx('ui_hover');
		card.opacity = 1;
	});
	card.onTapBegan(() => {
		card.opacity = 0.86;
	});
	card.onTapEnded(() => {
		soundSfx('ui_click');
		card.opacity = 0.96;
		// 只认面上真装的那张卡：空面（id = ''）点下去什么都不会发生
		if (parts.id !== '') onChoose(parts.id);
	});
	return parts;
}

const TOP_BAR_HEIGHT = 64;
// 底栏已取消：地平线以下是城前水面，底栏会把整条倒影盖住。
// 想找回底栏把这里改回 76 即可（技能键会自动回到底部横排）。
const BOTTOM_BAR_HEIGHT = 0;

/**
 * 战斗 HUD 层：顶栏资源面板、底部操作条、地标快捷按钮、战报弹窗。
 * 所有元素位置由 `layout()` 依赖当前可视区域（Screen）计算，窗口尺寸变化时重新排布。
 */
export class HudLayer {
	public readonly node: Node.Type;
	private readonly topBg: DrawNode.Type;
	private readonly bottomBg: DrawNode.Type;
	private readonly topLabel: Label.Type;
	private readonly statusLabel: Label.Type;
	private readonly hintLabel: Label.Type;
	private readonly toastLabel: Label.Type;
	private readonly controlsLabel: Label.Type;
	private readonly skipDayBtn: Node.Type;
	private readonly extraActionNode: Node.Type;
	private readonly victoryModal: Node.Type;
	private readonly modalDim: DrawNode.Type;
	private readonly victoryBox: DrawNode.Type;
	private readonly victoryTitleLabel: Label.Type;
	private readonly victoryBodyLabel: Label.Type;
	private readonly confirmBtn: Node.Type;

	// ---- 肉鸽三选一弹窗（与胜利战报同一套盒子几何，两块面永远长一个样）----
	private readonly rogueModal: Node.Type;
	private readonly rogueDim: DrawNode.Type;
	private readonly rogueBox: DrawNode.Type;
	private readonly rogueModalArt: Sprite.Type | undefined;
	private readonly rogueTitleLabel: Label.Type;
	private readonly rogueHintLabel: Label.Type;
	private readonly rogueCardsNode: Node.Type;
	private readonly rogueCards: RogueCardParts[];
	/** 当前面上装的卡 id（关面时清空，免得闸外有人拿旧 id 偷选） */
	private rogueOfferIds: string[] = [];

	// ---- 顶栏修行区：Lv / 经验杆 / 难度口径 ----
	private readonly levelLabel: Label.Type;
	private readonly xpLabel: Label.Type;
	private readonly difficultyLabel: Label.Type;
	/** 经验杆的宿主节点：带 size，探针能直接量到矩形（DrawNode 的几何读不出来） */
	private readonly xpBarNode: Node.Type;
	private readonly xpBarBg: DrawNode.Type;
	private readonly xpBarFill: DrawNode.Type;
	/** layout() 算好的杆身宽高，update() 每帧按经验比例重画填充 */
	private xpBarW = 0;
	private xpBarH = 0;

	// —— 美术贴图（缺文件时全部回退为程序化绘制）——
	private readonly topBarArt: Sprite.Type | undefined;
	private readonly bottomBarArt: Sprite.Type | undefined;
	private readonly modalArt: Sprite.Type | undefined;
	private readonly dayIcon: Sprite.Type | undefined;
	private readonly nightIcon: Sprite.Type | undefined;
	private readonly silverIcon: Sprite.Type | undefined;
	private readonly grainIcon: Sprite.Type | undefined;
	private readonly popIcon: Sprite.Type | undefined;
	private readonly silverLabel: Label.Type;
	private readonly foodLabel: Label.Type;
	private readonly popLabel: Label.Type;
	// 工具小图标（提示条左侧）与 BOSS 血条
	private readonly hintIconNode: Node.Type;
	// 提示行的两条左界与基准折行宽：layout() 按当前安全框算好后存下来，update() 每帧
	// 按图标可见性切换时复用。update() 拿不到 layout() 里的 bx，以前这里写死 48 / 20，
	// 16:9 下 bx == 0 量不出差别，超宽屏（3440x1369 时 bx ≈ 265）就会把提示文字甩到
	// 底板左边外面的世界上。
	private hintBaseX = 20;
	private hintIconX = 48;
	private hintTextBaseW = 430;
	private readonly bossBar: Node.Type;
	private readonly bossBgArt: Sprite.Type | undefined;
	private readonly bossFill: DrawNode.Type;
	private readonly bossLabel: Label.Type;
	private bossWidth = 600;

	// 营建/招募读秒面板与黄昏未归警报
	private readonly leftPanel: DrawNode.Type;
	private readonly workLabel: Label.Type;
	private readonly alertLabel: Label.Type;
	private alertPulse = 0;

	private toastTimer = 0;
	private currentLandmark: LandmarkId | undefined = undefined;
	/** 当前焦点敌台 id（塔不是地标，单独记一份才能触发按钮重建） */
	private currentTower: string | undefined = undefined;
	/** 交互面板的状态指纹（见 extraSignature）：让人站着不动时也能在炮架好后换按钮 */
	private currentExtraSig = '';
	private callbacks: HudCallbacks;

	constructor(callbacks: HudCallbacks) {
		this.callbacks = callbacks;
		this.node = Node();

		// 顶栏背景（e01 贴图优先，缺素材则用方块）
		this.topBg = DrawNode();
		this.node.addChild(this.topBg);

		// 左侧信息/提示的半透明底板：字压在建筑和倒影上也能看清（文字重叠的治本办法）
		this.leftPanel = DrawNode();
		this.node.addChild(this.leftPanel);

		this.topBarArt = artStretch('ui_top_bar', Screen.uiWidth, TOP_BAR_HEIGHT);
		if (this.topBarArt !== undefined) {
			this.topBarArt.anchor = Vec2(0, 0);
			this.topBarArt.size = Size(Screen.uiWidth, TOP_BAR_HEIGHT);
			this.node.addChild(this.topBarArt);
		}

		this.topLabel = Label('sarasa-mono-sc-regular', 16) as Label.Type;
		this.topLabel.anchor = Vec2(0, 0.5);
		this.topLabel.color = Color(0xfffefcbf);
		this.node.addChild(this.topLabel);

		// 昼夜图标与资源图标（白银 / 粮草 / 族丁）
		this.dayIcon = artAt(this.node, 'icon_day', 0, 0);
		this.nightIcon = artAt(this.node, 'icon_night', 0, 0);
		this.silverIcon = artAt(this.node, 'icon_silver', 0, 0);
		this.grainIcon = artAt(this.node, 'icon_grain', 0, 0);
		this.popIcon = artAt(this.node, 'icon_population', 0, 0);
		if (this.dayIcon !== undefined) this.dayIcon.anchor = Vec2(0, 0.5);
		if (this.nightIcon !== undefined) this.nightIcon.anchor = Vec2(0, 0.5);
		if (this.silverIcon !== undefined) this.silverIcon.anchor = Vec2(0, 0.5);
		if (this.grainIcon !== undefined) this.grainIcon.anchor = Vec2(0, 0.5);
		if (this.popIcon !== undefined) this.popIcon.anchor = Vec2(0, 0.5);

		this.silverLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.silverLabel.anchor = Vec2(0, 0.5);
		this.silverLabel.color = Color(0xfff6e05e);
		this.node.addChild(this.silverLabel);

		// 营建/招募读秒
		this.workLabel = Label('sarasa-mono-sc-regular', 14) as Label.Type;
		this.workLabel.anchor = Vec2(0, 0.5);
		this.workLabel.color = Color(0xff9ae6b4);
		this.workLabel.visible = false;
		this.node.addChild(this.workLabel);

		// 黄昏未归 / 城外遇袭警报
		this.alertLabel = Label('sarasa-mono-sc-regular', 16) as Label.Type;
		this.alertLabel.color = Color(0xfffc8181);
		this.alertLabel.textWidth = Screen.uiWidth - 80;
		this.alertLabel.visible = false;
		this.node.addChild(this.alertLabel);

		this.foodLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.foodLabel.anchor = Vec2(0, 0.5);
		this.foodLabel.color = Color(0xfffefcbf);
		this.node.addChild(this.foodLabel);

		this.popLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.popLabel.anchor = Vec2(0, 0.5);
		this.popLabel.color = Color(0xffcbd5e0);
		this.node.addChild(this.popLabel);

		this.statusLabel = Label('sarasa-mono-sc-regular', 14) as Label.Type;
		this.statusLabel.anchor = Vec2(0, 0.5);
		this.statusLabel.color = Color(0xffcbd5e0);
		this.node.addChild(this.statusLabel);

		this.skipDayBtn = createButton('提前入夜', 112, 36, 0xff2b6cb0, () => {
			this.callbacks.onSkipDay();
		}, 14);
		this.node.addChild(this.skipDayBtn);

		// 中央飘字预警条
		this.toastLabel = Label('sarasa-mono-sc-regular', 20) as Label.Type;
		this.toastLabel.color = Color(0xfff6e05e);
		this.toastLabel.visible = false;
		this.node.addChild(this.toastLabel);

		// 底部交互提示条（e02 贴图优先）
		this.bottomBg = DrawNode();
		this.node.addChild(this.bottomBg);

		this.bottomBarArt =
			BOTTOM_BAR_HEIGHT > 0 ? artStretch('ui_bottom_bar', Screen.uiWidth, BOTTOM_BAR_HEIGHT) : undefined;
		if (this.bottomBarArt !== undefined) {
			this.bottomBarArt.anchor = Vec2(0, 0);
			this.bottomBarArt.size = Size(Screen.uiWidth, BOTTOM_BAR_HEIGHT);
			this.node.addChild(this.bottomBarArt);
		}

		this.hintLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.hintLabel.anchor = Vec2(0, 0.5);
		this.hintLabel.color = Color(0xfffefcbf);
		this.node.addChild(this.hintLabel);

		this.controlsLabel = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		this.controlsLabel.anchor = Vec2(0, 0.5);
		this.controlsLabel.color = Color(0xffa0aec0);
		this.controlsLabel.text = '操作：[A/D]或方向键/点击地面移动   [E] 十八号包干交互   [J] 王家拳·麒麟步   [K] 鸣鼓集结';
		this.node.addChild(this.controlsLabel);

		// 提示条左侧的工具图标挂点（水田→锄头、盐课司→盐铲）
		this.hintIconNode = Node();
		this.hintIconNode.visible = false;
		this.node.addChild(this.hintIconNode);

		// 倭寇大将血条（顶栏下方居中，无 BOSS 时隐藏）
		this.bossBar = Node();
		this.bossBar.visible = false;
		this.node.addChild(this.bossBar);

		this.bossFill = DrawNode();
		this.bossBar.addChild(this.bossFill);

		this.bossBgArt = artStretch('ui_boss_bar', 600, 24);
		if (this.bossBgArt !== undefined) {
			this.bossBgArt.anchor = Vec2(0, 0);
			this.bossBgArt.x = -300;
			this.bossBgArt.y = 0;
			this.bossBar.addChild(this.bossBgArt);
		}

		this.bossLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.bossLabel.anchor = Vec2(0.5, 0.5);
		this.bossLabel.color = Color(0xfffefcbf);
		this.bossLabel.y = 12;
		this.bossBar.addChild(this.bossLabel);

		// 底部右侧技能快捷按钮
		const btnE = createButton('[E] 交互', 92, 38, 0xff2f855a, () => this.callbacks.onInteract(0), 14);
		this.node.addChild(btnE);

		// 普通攻击：轻、快、可连段（麒麟步是位移重击，这个是站着也能打的平A）
		const btnP = createButton('[空格] 出拳', 100, 38, 0xff718096, () => this.callbacks.onLightAttack(), 14);
		this.node.addChild(btnP);

		const btnJ = createButton('[J] 麒麟步', 98, 38, 0xffc05621, () => this.callbacks.onQilinStep(), 14);
		this.node.addChild(btnJ);

		const btnK = createButton('[K] 集结', 92, 38, 0xff9b2c2c, () => this.callbacks.onRally(), 14);
		this.node.addChild(btnK);

		// [F] 撒银退敌：开一袋银子买命，让倭寇掉头
		const btnF = createButton('[F] 撒银', 92, 38, 0xffb7791f, () => this.callbacks.onBribe(), 14);
		this.node.addChild(btnF);

		// 静音开关：一把拧总音量，标签随状态翻转（点它切换）
		const muteLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		muteLabel.color = Color(0xfffefcbf);
		muteLabel.x = 22;
		muteLabel.y = 19;
		muteLabel.text = soundIsMuted() ? '音×' : '音♪';
		const btnM = Node();
		btnM.size = Size(44, 38);
		// 同 createButton：左下角语义，否则技能键整体左偏 22、下偏 19
		btnM.anchor = Vec2(0, 0);
		btnM.touchEnabled = true;
		const muteBg = artStretch('ui_btn_normal', 44, 38);
		if (muteBg !== undefined) {
			muteBg.anchor = Vec2(0, 0);
			muteBg.size = Size(44, 38);
			btnM.addChild(muteBg);
		} else {
			const bg = DrawNode();
			drawRect(bg, 0, 0, 44, 38, 0xff4a5568, 0xffe2e8f0);
			btnM.addChild(bg);
		}
		btnM.addChild(muteLabel);
		btnM.onMouseMove(() => soundSfx('ui_hover'));
		btnM.onTapEnded(() => {
			const muted = soundToggleMuted();
			muteLabel.text = muted ? '音×' : '音♪';
		});
		this.node.addChild(btnM);

		// 布局时再定位，这里先记录引用（静音键排在最左）
		this.skillButtons = [btnM, btnE, btnP, btnJ, btnK, btnF];

		// 地标多选项浮动按钮容器
		this.extraActionNode = Node();
		this.node.addChild(this.extraActionNode);

		// 胜利战报弹窗
		this.victoryModal = Node();
		this.victoryModal.visible = false;
		this.modalDim = DrawNode();
		this.victoryModal.addChild(this.modalDim);

		this.victoryBox = DrawNode();
		this.victoryModal.addChild(this.victoryBox);

		this.modalArt = artStretch('ui_modal', 600, 340);
		if (this.modalArt !== undefined) {
			this.modalArt.anchor = Vec2(0, 0);
			this.modalArt.size = Size(600, 340);
			this.victoryModal.addChild(this.modalArt);
		}

		this.victoryTitleLabel = Label('sarasa-mono-sc-regular', 26) as Label.Type;
		this.victoryTitleLabel.color = Color(0xfff6e05e);
		this.victoryModal.addChild(this.victoryTitleLabel);

		this.victoryBodyLabel = Label('sarasa-mono-sc-regular', 18) as Label.Type;
		this.victoryBodyLabel.color = Color(0xffe2e8f0);
		this.victoryModal.addChild(this.victoryBodyLabel);

		// 休整语义的家：这颗按钮就是「整备堡务、迎接翌晨」——一夜打完后的整队歇息，
		// 面板上唯一对应「休整 / 歇息」的既有按钮（icon_op_rest）。宽度 220 挂得下 22 的
		// 图标且文字不压上去；「提前入夜」不给：它的语义是把白昼跳到黑夜（紧接着就是打仗），
		// 不是歇息。只补第 7 形参，工厂自己会把文字让到 w/2 + 13，按钮尺寸与坐标一律不动。
		this.confirmBtn = createButton('整备堡务 · 迎接翌晨', 220, 48, 0xff2f855a, () => {
			this.victoryModal.visible = false;
			this.callbacks.onVictoryModalConfirm();
		}, 17, 'icon_op_rest');
		this.victoryModal.addChild(this.confirmBtn);

		this.node.addChild(this.victoryModal);

		// ---- 顶栏修行区：Lv / 经验读数 / 难度口径 ----
		this.levelLabel = Label('sarasa-mono-sc-regular', 16) as Label.Type;
		this.levelLabel.anchor = Vec2(0, 0.5);
		this.levelLabel.color = Color(0xfff6e05e);
		this.levelLabel.text = 'Lv.1';
		this.node.addChild(this.levelLabel);

		this.xpLabel = Label('sarasa-mono-sc-regular', 14) as Label.Type;
		this.xpLabel.anchor = Vec2(0, 0.5);
		this.xpLabel.color = Color(0xff9ae6b4);
		this.node.addChild(this.xpLabel);

		this.difficultyLabel = Label('sarasa-mono-sc-regular', 14) as Label.Type;
		this.difficultyLabel.anchor = Vec2(0, 0.5);
		this.difficultyLabel.color = Color(0xffcbd5e0);
		this.node.addChild(this.difficultyLabel);

		// 经验杆：宿主节点带 size（探针量得到），杆身与填充是它底下的 DrawNode。
		// 没用 ui_bar_* 贴图：那几张在 ART 里的语义家是体力条 / 空槽，不是经验杆；
		// 本项目口径 —— 没有合适贴图就 DrawNode 画杆，这不算降级。
		this.xpBarNode = Node();
		this.xpBarNode.anchor = Vec2(0, 0.5);
		this.xpBarBg = DrawNode();
		this.xpBarNode.addChild(this.xpBarBg);
		this.xpBarFill = DrawNode();
		this.xpBarNode.addChild(this.xpBarFill);
		this.node.addChild(this.xpBarNode);

		// ---- 肉鸽三选一弹窗（照胜利战报的范式：dim + 盒子贴图兜底 + DrawNode 退化）----
		this.rogueModal = Node();
		this.rogueModal.visible = false;
		this.rogueDim = DrawNode();
		this.rogueModal.addChild(this.rogueDim);
		this.rogueBox = DrawNode();
		this.rogueModal.addChild(this.rogueBox);
		this.rogueModalArt = artStretch('ui_modal', 600, 340);
		if (this.rogueModalArt !== undefined) {
			this.rogueModalArt.anchor = Vec2(0, 0);
			this.rogueModalArt.size = Size(600, 340);
			this.rogueModal.addChild(this.rogueModalArt);
		}
		this.rogueTitleLabel = Label('sarasa-mono-sc-regular', 24) as Label.Type;
		this.rogueTitleLabel.color = Color(0xfff6e05e);
		this.rogueTitleLabel.anchor = Vec2(0.5, 0.5);
		this.rogueTitleLabel.text = '境界提升';
		this.rogueModal.addChild(this.rogueTitleLabel);
		this.rogueHintLabel = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		this.rogueHintLabel.color = Color(0xffcbd5e0);
		this.rogueHintLabel.anchor = Vec2(0.5, 0.5);
		this.rogueModal.addChild(this.rogueHintLabel);

		// 卡面张数 = PLAYER_XP.choices，按配置建，不写死三张
		this.rogueCardsNode = Node();
		this.rogueCards = [];
		for (let i = 0; i < GameConfig.PLAYER_XP.choices; i++) {
			const parts = createRogueCard((id: string) => this.callbacks.onRogueChoose(id));
			this.rogueCardsNode.addChild(parts.node);
			this.rogueCards.push(parts);
		}
		this.rogueModal.addChild(this.rogueCardsNode);
		this.node.addChild(this.rogueModal);

		// 资源图标挂在顶栏文字之上，避免被贴图遮挡

		this.layout();
	}

	private readonly skillButtons: Node.Type[] = [];

	/** 窗口尺寸变化后重新排布 HUD 元素 */
	public relayout(): void {
		this.layout();
	}

	private layout(): void {
		// HUD 属于 UI 空间：单位就是设计单位，镜头拉近也不会把界面一起放大
		Screen.attachUi(this.node);
		// 横跨整块屏幕的底板用真实尺寸 w
		const w = Screen.uiWidth;
		const h = Screen.uiHeight;

		// 内容安全框：永远是居中的 1280x720 设计比例，随分辨率自动缩放。
		// 超宽屏（例如 3440x1369 的 2.5:1）时 uiWidth 会远大于设计宽 1280，
		// 以前直接拿 uiWidth 当「内容宽」排布，左侧信息与右侧资源就被推到屏幕
		// 两个角上——看起来就是「不居中、到处偏移」。现在内容一律排在这个框里，
		// 只有顶/底栏底板横跨全屏。
		const bx = Screen.uiBoxX;
		const bw = Screen.uiBoxW;
		const by = Screen.uiBoxY;
		const bh = Screen.uiBoxH;
		// 左右内容锚点：一律贴着安全框两边，绝不拿整屏宽 w 当内容宽。
		// 16:9 下 uiBoxRight == uiWidth 看不出差别；超宽屏下用 w 会把
		// 资源读数与技能键甩到屏幕右角、把左侧信息甩到左角。
		const right = Screen.uiBoxRight;
		const left = bx + 20;
		const cx = bx + bw / 2;
		const topY = by + bh;

		// 顶栏
		this.topBg.clear();
		if (this.topBarArt === undefined) {
			drawRect(this.topBg, 0, topY - TOP_BAR_HEIGHT, w, TOP_BAR_HEIGHT, 0xcc1a202c);
			drawRect(this.topBg, 0, topY - 2, w, 2, 0xff4a5568);
		} else {
			this.topBarArt.x = 0;
			this.topBarArt.y = topY - TOP_BAR_HEIGHT;
			this.topBarArt.size = Size(w, TOP_BAR_HEIGHT);
		}

		const rowY = topY - 22;
		this.topLabel.x = left;
		this.topLabel.y = rowY;
		this.statusLabel.x = left;
		this.statusLabel.y = topY - 46;

		// 第一行右侧：白银 / 粮草 / 族丁（图标 + 数字）
		const setIcon = (ic: Sprite.Type | undefined, x: number, y: number) => {
			if (ic === undefined) return;
			ic.x = x;
			ic.y = y;
		};
		if (this.dayIcon !== undefined) {
			this.dayIcon.x = left;
			this.dayIcon.y = rowY;
		}
		if (this.nightIcon !== undefined) {
			this.nightIcon.x = left;
			this.nightIcon.y = rowY;
		}
		if (this.dayIcon !== undefined) this.topLabel.x = bx + 50;

		setIcon(this.silverIcon, right - 470, rowY);
		this.silverLabel.x = this.silverIcon === undefined ? right - 470 : right - 444;
		this.silverLabel.y = rowY;

		setIcon(this.grainIcon, right - 330, rowY);
		this.foodLabel.x = this.grainIcon === undefined ? right - 330 : right - 304;
		this.foodLabel.y = rowY;

		setIcon(this.popIcon, right - 200, rowY);
		this.popLabel.x = this.popIcon === undefined ? right - 200 : right - 174;
		this.popLabel.y = rowY;

		this.skipDayBtn.x = right - 130;
		// 提前入夜挪进顶栏里：以前贴在 h-50（顶栏下面），正好压住建筑名
		// 顶栏占 topY-64..topY，按钮高 36 → 左下角取 670（=topY-50）才上下各留 14
		this.skipDayBtn.y = topY - 50;

		this.toastLabel.x = cx;
		this.toastLabel.y = topY - 102;

		this.workLabel.x = left;
		this.workLabel.y = topY - TOP_BAR_HEIGHT - 74;
		// 左侧信息栏底板：下移避让上方 extraActionNode 快捷按钮（按钮占 topY-110..topY-72）
		this.leftPanel.clear();
		const panelTop = topY - TOP_BAR_HEIGHT - 54;
		const panelBottom = topY - TOP_BAR_HEIGHT - 166;
		// 底板宽度固定，三行文字在框内折行。以前底板写死 420 而不限定文字宽，
		// 按键说明一行拉到 491 单位（736px）直接从底板右侧漏出去，
		// 字压在建筑和倒影上 —— 这块底板本来就是为了「字压在上面也能看清」，漏出去就白买了。
		const panelW = Math.min(460, bw - 16);
		const textW = panelW - 30;
		this.workLabel.textWidth = textW;
		// 提示行挂图标时整体右移 28 单位，折行宽度同步减 28：否则长文案（作坊 / 校场那两条
		// 本来就要折行）的右沿会漏出底板 10 单位 —— 这块底板就是为了「字压在上面也能看清」
		this.hintTextBaseW = textW;
		this.hintLabel.textWidth = this.hintIconNode.visible ? Math.max(120, textW - 28) : textW;
		this.controlsLabel.textWidth = textW;
		drawRect(this.leftPanel, bx + 8, panelBottom, panelW, panelTop - panelBottom, 0x8f0d1620);
		drawRect(this.leftPanel, bx + 8, panelBottom, 3, panelTop - panelBottom, 0xff4a5568);
		this.alertLabel.x = cx;
		this.alertLabel.y = topY - 132;
		this.alertLabel.textWidth = bw - 80;

		// 底部操作条
		this.bottomBg.clear();
		if (this.bottomBarArt === undefined) {
			drawRect(this.bottomBg, 0, by, w, BOTTOM_BAR_HEIGHT, 0xcc1a202c);
			drawRect(this.bottomBg, 0, by + BOTTOM_BAR_HEIGHT - 2, w, 2, 0xff4a5568);
		} else {
			this.bottomBarArt.x = 0;
			this.bottomBarArt.y = by;
			this.bottomBarArt.size = Size(w, BOTTOM_BAR_HEIGHT);
		}

		this.hintLabel.x = left;
		this.hintLabel.y = topY - TOP_BAR_HEIGHT - 112;
		this.hintIconNode.x = bx + 16;
		this.hintIconNode.y = topY - TOP_BAR_HEIGHT - 112;
		this.hintBaseX = left;
		this.hintIconX = bx + 48;
		if (this.hintIconNode.visible) this.hintLabel.x = bx + 48;
		// 底栏没了，按键提示也不能压在水面上：跟左边一列信息排在一起
		this.controlsLabel.x = left;
		this.controlsLabel.y = topY - TOP_BAR_HEIGHT - 148;

		// BOSS 血条：随安全框宽度自适应，居中贴在顶栏下方
		this.bossWidth = Math.min(600, bw - 240);
		this.bossBar.x = cx;
		this.bossBar.y = topY - TOP_BAR_HEIGHT - 30;
		if (this.bossBgArt !== undefined) {
			this.bossBgArt.size = Size(this.bossWidth, 24);
			this.bossBgArt.x = -this.bossWidth / 2;
		}

		// 底栏取消后，技能键改到右上角竖排，下方整条水面留空给倒影
		const skillGap = 8;
		let skillY = topY - TOP_BAR_HEIGHT - 12 - 38;
		for (let i = 0; i < this.skillButtons.length; i++) {
			const skillBtn = this.skillButtons[i];
			const btnW = skillBtn.size.width > 0 ? skillBtn.size.width : 92;
			skillBtn.x = right - 20 - btnW;
			skillBtn.y = skillY;
			skillY -= 38 + skillGap;
			// 右侧竖排压太多画幅：缩到 0.86、半透明，需要时才看清
			skillBtn.scaleX = 0.86;
			skillBtn.scaleY = 0.86;
			skillBtn.opacity = 0.88;
		}

		this.extraActionNode.x = left;
		this.extraActionNode.y = topY - TOP_BAR_HEIGHT - 46;

		// 胜利战报弹窗（永远在安全框正中）
		const boxW = Math.min(700, bw - 60);
		const boxH = Math.min(380, bh - 100);
		const boxX = bx + (bw - boxW) / 2;
		const boxY = by + (bh - boxH) / 2;

		this.modalDim.clear();
		drawRect(this.modalDim, 0, 0, w, h, 0xaa000000);

		this.victoryBox.clear();
		if (this.modalArt === undefined) {
			drawRect(this.victoryBox, boxX, boxY, boxW, boxH, 0xff1a202c, 0xfff6ad55);
		} else {
			this.modalArt.x = boxX;
			this.modalArt.y = boxY;
			this.modalArt.size = Size(boxW, boxH);
		}

		this.victoryTitleLabel.x = cx;
		this.victoryTitleLabel.y = boxY + boxH - 60;
		this.victoryBodyLabel.x = cx;
		this.victoryBodyLabel.y = boxY + boxH / 2 - 5;
		this.victoryBodyLabel.textWidth = boxW - 100;
		this.confirmBtn.x = cx - 110;
		this.confirmBtn.y = boxY + 30;

		// ---- 顶栏修行区：一律从安全框派生，绝不写死屏幕宽度的数 ----
		// 右侧资源簇的锚点是 right - 470（白银图标），修行区就贴着它左边留 14 单位间隙。
		const xpZoneW = 250;
		const lvW = 46;
		const xpNumW = 62;
		const zoneR = right - 470 - 14;
		const zoneL = zoneR - xpZoneW;
		this.levelLabel.x = zoneL;
		this.levelLabel.y = rowY;
		this.xpLabel.x = zoneR - xpNumW;
		this.xpLabel.y = rowY;
		this.xpBarH = 12;
		this.xpBarW = xpZoneW - lvW - xpNumW;
		this.xpBarNode.size = Size(this.xpBarW, this.xpBarH);
		this.xpBarNode.x = zoneL + lvW;
		this.xpBarNode.y = rowY;
		this.xpBarBg.clear();
		drawRect(this.xpBarBg, 0, 0, this.xpBarW, this.xpBarH, 0x8f0d1620, 0xff4a5568);
		// 难度口径：顶栏第二行的右端（statusLabel 在左，两者各占一头，互不相交）
		this.difficultyLabel.x = right - 300;
		this.difficultyLabel.y = topY - 46;

		// ---- 肉鸽三选一弹窗：与胜利战报同一套盒子几何 ----
		this.rogueDim.clear();
		drawRect(this.rogueDim, 0, 0, w, h, 0xaa000000);
		this.rogueBox.clear();
		if (this.rogueModalArt === undefined) {
			drawRect(this.rogueBox, boxX, boxY, boxW, boxH, 0xff1a202c, 0xff9ae6b4);
		} else {
			this.rogueModalArt.x = boxX;
			this.rogueModalArt.y = boxY;
			this.rogueModalArt.size = Size(boxW, boxH);
		}
		this.rogueTitleLabel.x = cx;
		this.rogueTitleLabel.y = boxY + boxH - 46;
		this.rogueHintLabel.x = cx;
		this.rogueHintLabel.y = boxY + boxH - 80;
		this.rogueHintLabel.textWidth = boxW - 80;
		// 三张卡并排：总宽超过盒宽就整体缩放（窄窗口的安全框也会变窄），
		// 但绝不改卡面本身的尺寸 —— 卡内文字是按 196x186 排的。
		const cardCount = this.rogueCards.length;
		const cardRowW = cardCount * CARD_W + (cardCount - 1) * CARD_GAP;
		const cardFit = cardRowW > 0 ? Math.min(1, (boxW - 48) / cardRowW) : 1;
		this.rogueCardsNode.scaleX = cardFit;
		this.rogueCardsNode.scaleY = cardFit;
		this.rogueCardsNode.x = cx - (cardRowW * cardFit) / 2;
		this.rogueCardsNode.y = boxY + 44;
		for (let i = 0; i < cardCount; i++) {
			this.rogueCards[i].node.x = i * (CARD_W + CARD_GAP);
			this.rogueCards[i].node.y = 0;
		}
	}
	public showToast(msg: string, duration = 3.0): void {
		this.toastLabel.text = msg;
		this.toastLabel.visible = true;
		this.toastTimer = duration;
	}

	public showVictoryModal(wave: NightWaveConfig): void {
		this.victoryTitleLabel.text = `${wave.title} · 捷报`;
		this.victoryBodyLabel.text =
			`${wave.historicalNote}\n\n` +
			`${wave.victorySpeech}\n\n` +
			`【战果赏银】 +${wave.rewardSilver} 白银`;
		this.victoryModal.visible = true;
	}

	/**
	 * 摊开一次三选一。卡面文字全部来自 ROGUE_CARDS，这里不写死任何卡名与数值。
	 * ⚠ 调用方（GameScene）必须保证 offer 非空才许弹面 —— 空表弹出来就是一块死板（软锁）。
	 * 候选不足 choices 张（卡池快见底）时多出来的格位直接置空不可点。
	 */
	public showRogueModal(offer: string[], pending: number): void {
		const gs = GameState.instance;
		this.rogueOfferIds = [];
		this.rogueTitleLabel.text = '境界提升 · 择一而修';
		this.rogueHintLabel.text =
			pending > 1
				? `连升数级，还欠 ${pending - 1} 次择选 —— 选定即入册，不可反悔`
				: '选定即入册，不可反悔';
		for (let i = 0; i < this.rogueCards.length; i++) {
			const parts = this.rogueCards[i];
			const id = i < offer.length ? offer[i] : undefined;
			const card = id === undefined ? undefined : rogueCardById(id);
			if (card === undefined) {
				parts.id = '';
				parts.node.visible = false;
				continue;
			}
			parts.id = card.id;
			parts.node.visible = true;
			parts.name.text = card.name;
			parts.desc.text = card.desc;
			parts.stack.text = `已叠 ${gs.rogueStack(card.id)} / 上限 ${card.maxStacks}`;
			this.rogueOfferIds.push(card.id);
		}
		this.rogueModal.visible = true;
	}

	/** 收面并清掉面上装的 id（免得闸外有人拿旧 id 偷选） */
	public hideRogueModal(): void {
		this.rogueModal.visible = false;
		this.rogueOfferIds = [];
		for (let i = 0; i < this.rogueCards.length; i++) {
			this.rogueCards[i].id = '';
			// 卡面本身留着下次复用，只藏整块弹窗
			this.rogueCards[i].node.visible = true;
		}
	}

	/** 只读探针出口：弹窗是否立着（闸的真值在 GameScene，这里只反映可点性） */
	public rogueModalVisible(): boolean {
		return this.rogueModal.visible;
	}

	/** 只读探针出口：面上当前装的卡 id（拷出来，不把内部数组交出去） */
	public rogueOfferOnStage(): string[] {
		return this.rogueOfferIds.slice(0);
	}

	public update(
		dt: number,
		nearestLandmark: LandmarkId | undefined,
		enemyCount: number,
		bossHp = 0,
		bossMaxHp = 0,
		bossName = '',
		info?: HudExtraInfo,
		towerFocus?: TowerFocus,
		houseFocus?: HouseFocus
	): void {
		if (this.toastTimer > 0) {
			this.toastTimer = Math.max(0, this.toastTimer - dt);
			if (this.toastTimer === 0) {
				this.toastLabel.visible = false;
			}
		}

		const gs = GameState.instance;
		const phaseText =
			gs.phase === 'DAY'
				? `白昼经营 (${Math.ceil(gs.dayTimer)}s)`
				: `黑夜抗倭 (余贼 ${enemyCount})`;

		this.topLabel.text = `第 ${gs.day}/${GameConfig.TOTAL_NIGHTS} 夜 · ${phaseText}`;
		this.topLabel.color = Color(0xfffefcbf);

		if (this.dayIcon !== undefined) this.dayIcon.visible = gs.phase === 'DAY';
		if (this.nightIcon !== undefined) this.nightIcon.visible = gs.phase === 'NIGHT';

		this.silverLabel.text = `${gs.silver} ${GameConfig.SILVER_NAME}`;
		this.foodLabel.text = `${gs.food}${gs.isLowFood ? ' 断粮!' : ''}`;
		this.foodLabel.color = Color(gs.isLowFood ? 0xfffc8181 : 0xfffefcbf);
		this.popLabel.text = `${gs.populationCount}/${gs.maxPopulation}`;

		// ---- 顶栏修行区：Lv / 经验杆 / 难度口径（每帧从共享 state 取，不缓存）----
		const xpNeed = gs.xpToNext();
		this.levelLabel.text = `Lv.${gs.playerLevel}`;
		// 封顶那一级 xpToNext() 返回 0：比例按满杆画，别除零，读数念「圆满」
		const xpRatio = xpNeed > 0 ? Math.max(0, Math.min(1, gs.playerXp / xpNeed)) : 1;
		this.xpLabel.text = xpNeed > 0 ? `${gs.playerXp}/${xpNeed}` : '圆满';
		this.difficultyLabel.text = difficultyProfile(gs.difficulty).name;
		this.xpBarFill.clear();
		if (xpRatio > 0) {
			drawRect(
				this.xpBarFill,
				1.5,
				2.5,
				Math.max(0, this.xpBarW - 3) * xpRatio,
				Math.max(0, this.xpBarH - 5),
				0xff68d391
			);
		}

		this.statusLabel.text =
			`宗祠: ${gs.ancestralHallHp}/${gs.ancestralHallMaxHp}   ` +
			`东门瓮城(${gs.eastGateOpen ? '开' : '闭'}): ${gs.eastGateHp}/${gs.eastGateMaxHp}   ` +
			// 水门现在也是能开合的一道门，不跟着标开闭就跟两道东门不说同一种话
			`内城水门(${gs.innerGateOpen ? '开' : '闭'}): ${gs.innerGateHp}/${gs.innerGateMaxHp}   ` +
			`农:${gs.getRoleCount('FARMER')} 灶:${gs.getRoleCount('SALT_WORKER')} 工:${gs.getRoleCount('BUILDER')} 兵:${gs.getRoleCount('MILITIA') + gs.getRoleCount('KUNG_FU')}`;

		// 两张弹窗任一块立着，「提前入夜」都得收起（以前只管战报）；
		// 肉鸽面还额外把技能键与交互面板一并藏起来 —— 闸已经在 GameScene 的回调里做了，
		// 这里让它们视觉上退场，免得玩家对着点不动的按钮反复试。
		const rogueUp = this.rogueModal.visible;
		this.skipDayBtn.visible = gs.phase === 'DAY' && !this.victoryModal.visible && !rogueUp;
		for (let i = 0; i < this.skillButtons.length; i++) {
			this.skillButtons[i].visible = !rogueUp;
		}
		this.extraActionNode.visible = !rogueUp;

		// 营建 / 招募读秒 / 投银 / 民居添丁
		if (info !== undefined) {
			const parts: string[] = [];
			for (const p of info.projects) {
				const pct = Math.max(0, Math.min(100, Math.floor(p.pct * 100)));
				parts.push(
					`施工 ${p.label} ${pct}%${
						p.workers > 0
							? ` (匠${p.workers})`
							: gs.builderCount === 0
								? ' (无匠停工)'
								: ' (无匠)'
					}`
				);
			}
			if (info.recruitRemain > 0) parts.push(`募丁中 ${info.recruitRemain.toFixed(1)}s`);
			if (info.donation.length > 0) parts.push(`捐银 ${info.donation}`);
			if (info.emptyLots > 0) {
				parts.push(`民居空地 ${info.emptyLots} 处待投银起造（住房 ${info.housing}）`);
			} else if (info.houseSpawn > 0) {
				parts.push(`民居添丁 ${Math.floor(info.houseSpawn * 100)}%`);
			}
			if (parts.length > 0) {
				this.workLabel.text = parts.join('   ·   ');
				this.workLabel.visible = true;
			} else {
				this.workLabel.visible = false;
			}
		} else {
			this.workLabel.visible = false;
		}

		// 黄昏未归 / 城外遇袭警报（闪烁）
		this.alertPulse += dt * 5;
		const dangerWindow = gs.phase === 'NIGHT' || gs.dayTimer <= GameConfig.DUSK_RETURN_SECONDS;
		if (info !== undefined && info.stragglers > 0 && dangerWindow) {
			this.alertLabel.visible = Math.sin(this.alertPulse) > -0.35;
			this.alertLabel.text =
				gs.phase === 'NIGHT'
					? `⚔ 城外还有 ${info.stragglers} 名族人正遭倭寇追杀！`
					: `⚠ 黄昏将至，城外还有 ${info.stragglers} 名族人未归（[K] 鸣鼓召回）`;
		} else {
			this.alertLabel.visible = false;
		}

		const towerId = towerFocus === undefined ? undefined : towerFocus.id;
		// 面板文案依赖的不只是「站在哪个地标」：门顶炮刚架好、门刚升级完，人还站在原地，
		// landmark 与 towerId 一个都没变，按钮就会停在旧文案上（「架门顶炮 (9两)」还在，
		// 点下去走的却已是派炮手分支）—— 这就是文案与逻辑的错位。
		// 把「会让按钮换分支」那几个状态折成一条签名纳入重建条件。
		const sig = this.extraSignature(gs, towerFocus, houseFocus);
		if (
			nearestLandmark !== this.currentLandmark ||
			towerId !== this.currentTower ||
			sig !== this.currentExtraSig
		) {
			this.currentLandmark = nearestLandmark;
			this.currentTower = towerId;
			this.currentExtraSig = sig;
			this.rebuildExtraButtons(nearestLandmark, towerFocus, houseFocus);
		}

		if (houseFocus !== undefined) {
			// 民居没有 interactHint 那条通路（它不是地标），所以这句话由面板自己按数据拼：
			// 说清花多少、多住几人、以及「不用工匠点头但工期照旧」这条第十九轮的豁免边界。
			const cap = GameConfig.HOUSE_CAPACITY_PER_LEVEL;
			this.hintLabel.text = houseFocus.underProject
				? `【民居 Lv.${houseFocus.level}】正在施工中，扩到 Lv.${Math.min(
						houseFocus.level + 1,
						houseFocus.maxLevel
					)} 后可多住 ${cap} 人。`
				: houseFocus.level >= houseFocus.maxLevel
					? `【民居 Lv.${houseFocus.level}】已达最高等级，可住 ${houseFocus.level * cap} 人。`
					: `【民居 ${houseFocus.level <= 0 ? '空地' : `Lv.${houseFocus.level}`}】投银${
							houseFocus.level <= 0 ? '起造' : '扩建'
						}民居（${houseFocus.cost} ${GameConfig.SILVER_NAME}）可多住 ${cap} 人：自家木瓦的小事不用工匠点头，工期照旧要等。`;
		} else if (towerFocus !== undefined) {
			// 一句话把兵种差异说清：箭楼是单体快射，炮台是一发盖一片的范围武器
			const punch =
				towerFocus.splash > 0
					? `${towerFocus.damage} 伤 / 溅射 ±${towerFocus.splash}`
					: `${towerFocus.damage} 伤 / 射程 ${towerFocus.range}`;
			this.hintLabel.text = towerFocus.unlocked
				? `【${towerFocus.name}】${punch} · 驻兵 ${towerFocus.garrison}/${towerFocus.capacity}：没人不开火`
				: `【${towerFocus.name}】${punch} · 投银修筑 ${towerFocus.unlockCost} ${GameConfig.SILVER_NAME}`;
		} else if (nearestLandmark) {
			const lm = GameConfig.MAP_LANDMARKS[nearestLandmark];
			this.hintLabel.text = `【${lm.name}】${lm.interactHint}`;
		} else {
			this.hintLabel.text = '沿永昌堡巡视防务：前往宗祠募丁、水田/盐课司造具、东门控制闸门。';
		}

		// 提示条左侧的标记图标。两条口径：
		//   水田 / 盐课司 保持原有的「要置办的家伙什」（锄头、盐铲），不动既有接线；
		//   盐田 / 宗祠 / 校场 这三处补「这块地养什么人」的职种标记 ——
		//   各自的 interactHint 就点名了那个人（盐田「派灶户晒盐」、宗祠第十九轮新加的
		//   「置办【木锤】派工匠」、校场「整备乡兵与王家拳武师」）。
		// 第十九轮：工匠从内城水门整段搬去王氏宗祠，icon_role_builder 也跟着从内门提示位
		//   搬到宗祠提示位（内门的 hint 现在只念开关 / 加固 / 修炮台，没点名任何职种）。
		// ⚠ 乡兵那张已在「派族丁登塔 / 派炮手上炮」上，所以校场这一格仍给拳师，不与任何
		//   已有图标重复；弓手（icon_role_archer）不占提示位（一格只能站一个人），它的家是
		//   校场面板新添的第三颗按钮「置办弓」的 iconId —— 见 rebuildExtraButtons 的 MAIN_WALL 档。
		// ⚠ 民居优先时这一格必须空着：面板在讲「投银扩建民居」，提示位却站着某个地标的职种，
		//   那就是另一种「文案-逻辑割裂」（民居本来就不是地标，MAP_LANDMARKS 里没它）。
		const hintIconId =
			houseFocus !== undefined
				? undefined
				: nearestLandmark === 'WEST_PADDY' || nearestLandmark === 'EAST_PADDY'
					? 'icon_tool_hoe'
					: nearestLandmark === 'SALT_OFFICE'
						? 'icon_tool_shovel'
						: nearestLandmark === 'WEST_SALT_FLAT' || nearestLandmark === 'EAST_SALT_FLAT'
							? 'icon_role_salt'
							: nearestLandmark === 'ANCESTRAL_HALL'
								? 'icon_role_builder'
								: nearestLandmark === 'MAIN_WALL'
									? 'icon_role_kungfu'
									: undefined;
		if (hintIconId === undefined) {
			artHide(this.hintIconNode);
		} else {
			artInto(this.hintIconNode, hintIconId);
		}
		// 左界走 layout() 存下来的安全框坐标（见 hintBaseX / hintIconX 的注释）
		this.hintLabel.x = this.hintIconNode.visible ? this.hintIconX : this.hintBaseX;
		this.hintLabel.textWidth = this.hintIconNode.visible
			? Math.max(120, this.hintTextBaseW - 28)
			: this.hintTextBaseW;

		// BOSS 血条：仅在大将存活时显示
		const bossAlive = bossMaxHp > 0 && bossHp > 0;
		this.bossBar.visible = bossAlive;
		if (bossAlive) {
			const ratio = Math.max(0, Math.min(1, bossHp / bossMaxHp));
			this.bossFill.clear();
			drawRect(
				this.bossFill,
				-this.bossWidth / 2 + 3,
				3,
				(this.bossWidth - 6) * ratio,
				18,
				0xffe53e3e,
				0xff7b341e
			);
			this.bossLabel.text = `${bossName}  ${Math.ceil(bossHp)}/${bossMaxHp}`;
		}
	}

	/**
	 * 交互面板的状态指纹：只挑「会让按钮换分支」的几项。
	 * ⚠ 千万别把 hp / 进度这类每帧变的塞进来，否则面板每帧重建一次。
	 * 门顶炮的 unlocked 是重点：它是「架门顶炮 ↔ 派炮手上炮」两颗按钮的唯一开关。
	 */
	private extraSignature(
		gs: GameState,
		towerFocus: TowerFocus | undefined,
		houseFocus?: HouseFocus
	): string {
		let sig =
			towerFocus === undefined
				? '-'
				: `${towerFocus.id}:${towerFocus.unlocked}:${towerFocus.level}`;
		for (const t of gs.towers) {
			if (t.gateMount !== undefined) {
				sig += `|${t.gateMount}:${t.unlocked ? 1 : 0}`;
			}
		}
		sig += `|G${gs.eastGateLevel}/${gs.outerGateLevel}`;
		// 民居：站的哪一间、当前几级、是否在施工中 —— 三项都会让那颗按钮换文案 / 换态。
		// ⚠ 只挑「会让按钮换分支」的项，别把每帧变的 hp / 进度塞进来（那就是每帧重建）。
		sig +=
			houseFocus === undefined
				? '|H-'
				: `|H${houseFocus.index}:${houseFocus.level}:${houseFocus.underProject ? 1 : 0}:${houseFocus.cost}`;
		return sig;
	}

	private rebuildExtraButtons(
		landmark: LandmarkId | undefined,
		tower: TowerFocus | undefined,
		house?: HouseFocus
	): void {
		this.extraActionNode.removeAllChildren();
		// 民居最优先：站到民居投银点旁就是「投银起造 / 扩建民居」，与 GameScene.handleInteract
		// 的分流同序（houseInRange 先于 towerFocusAt 与 findNearestLandmark）。
		if (house !== undefined) {
			this.buildHouseButtons(house);
			return;
		}
		// 敌台优先：塔与地标可能同时在 interactRange 内（例如东敌台 5530 与瓮城外门 5320），
		// 谁近谁说了算由 GameScene.towerFocusAt 统一裁决，这里只管照单渲染。
		if (tower !== undefined) {
			this.buildTowerButtons(tower);
			return;
		}
		if (!landmark) return;
		const gs = GameState.instance;

		if (landmark === 'ANCESTRAL_HALL') {
			// 三档与 MAP_LANDMARKS.ANCESTRAL_HALL.interactHint 逐字对齐：
			// 「投银招募族丁（1 两一人）/ 置办【木锤】(3银) 派工匠 / 升级宗祠」。
			const b1 = createButton(
				`招募族丁 (${GameConfig.RECRUIT_VILLAGER_COST}两)`,
				155,
				34,
				0xff2b6cb0,
				() => this.callbacks.onInteract(0),
				13,
				'icon_role_villager'
			);
			// 第二颗：置办木锤派工匠。工匠从内城水门整段搬来（第十九轮「别去门那了」），
			// 按钮跟着搬；图标沿用木锤那张，宽度与内门原来那颗一致（155），不改几何。
			const b2 = createButton(
				`置办木锤 (${GameConfig.ROLES.BUILDER.toolCost}两)`,
				155,
				34,
				0xffdd6b20,
				() => this.callbacks.onInteract(1),
				13,
				'icon_tool_hammer'
			);
			b2.x = 165;
			const b3 = createButton(
				`升级宗祠 Lv.${gs.ancestralHallLevel}→${Math.min(
					gs.ancestralHallLevel + 1,
					GameConfig.ANCESTRAL_HALL_MAX_LEVEL
				)} (士气↑)`,
				165,
				34,
				0xff805ad5,
				() => this.callbacks.onInteract(2),
				13,
				'icon_shrine'
			);
			b3.x = 330;
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
			this.extraActionNode.addChild(b3);
		} else if (landmark === 'INNER_GATE') {
			const innerTower = gs.towers.find((t) => t.id === 'INNER_TOWER');
			const towerUnlocked = innerTower !== undefined && innerTower.unlocked;
			const innerTowerCost = GameConfig.TOWER_SLOTS.find((s) => s.id === 'INNER_TOWER')?.unlockCost ?? 0;
			// 三档与 interactHint 逐字对齐：「开关水门 / 加固水门 / 修筑内城炮台」。
			// 木锤（原先的第 0 档）已整颗搬去宗祠：门那儿再也买不到工匠，索引也一并重排，
			// 不留「文案说第三件、代码干第四件」的错位。
			const b1 = createButton(
				// 开关水门与两道东门同色同图标（同一个绿、同一个 icon_op_move）
				gs.innerGateOpen ? '关闭水门' : '开启水门',
				115,
				34,
				0xff2f855a,
				() => this.callbacks.onInteract(0),
				13,
				'icon_op_move'
			);
			const b2 = createButton(
				`加固水门 Lv.${gs.innerGateLevel}→${Math.min(gs.innerGateLevel + 1, GameConfig.INNER_GATE_MAX_LEVEL)}`,
				170,
				34,
				0xff805ad5,
				() => this.callbacks.onInteract(1),
				13,
				'icon_water_gate'
			);
			b2.x = 125;
			// 这里以前写的是 gs.innerGateLevel（门的等级），炮台等级应该读塔自己的 state.level
			const b3 = createButton(
				towerUnlocked
					? `内城炮台 Lv.${innerTower !== undefined ? innerTower.level : 1}`
					: `解锁内城炮台 (${innerTowerCost}两)`,
				160,
				34,
				0xff4a5568,
				() => this.callbacks.onInteract(2),
				13,
				'icon_tower'
			);
			b3.x = 305;
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
			this.extraActionNode.addChild(b3);
		} else if (landmark === 'WEST_PADDY' || landmark === 'EAST_PADDY' || landmark === 'WEST_SALT_FLAT' || landmark === 'EAST_SALT_FLAT') {
			const isPaddy = landmark === 'WEST_PADDY' || landmark === 'EAST_PADDY';
			const kind = isPaddy ? 'PADDY' : 'SALT';
			const level = gs.landLevelOf(landmark);
			const toolText = isPaddy ? '置办锄头' : '置办盐铲';
			const toolIcon = isPaddy ? 'icon_tool_hoe' : 'icon_tool_shovel';
			const toolCost = isPaddy ? GameConfig.ROLES.FARMER.toolCost : GameConfig.ROLES.SALT_WORKER.toolCost;
			const b1 = createButton(
				`${toolText} (${toolCost}两)`,
				150,
				34,
				0xffdd6b20,
				() => this.callbacks.onInteract(0),
				13,
				toolIcon
			);
			const maxed = level >= GameConfig.RECLAIM.MAX_LEVEL;
			const nextCost = GameConfig.RECLAIM.COST[kind] * (level + 1);
			const b2 = createButton(
				maxed ? `熟田 Lv.${level}（已满）` : `开垦 Lv.${level}→${level + 1} (${nextCost}两)`,
				190,
				34,
				maxed ? 0xff4a5568 : 0xff2f855a,
				() => this.callbacks.onInteract(1),
				13,
				'icon_op_build',
				maxed
			);
			b2.x = 150;
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
		} else if (landmark === 'SALT_OFFICE') {
			const cost = GameConfig.ROLES.SALT_WORKER.toolCost;
			const b1 = createButton(
				`置办盐铲 (${cost}两)`,
				150,
				34,
				0xffdd6b20,
				() => this.callbacks.onInteract(0),
				13,
				'icon_tool_shovel'
			);
			this.extraActionNode.addChild(b1);
		} else if (landmark === 'MAIN_WALL') {
			// 三档与 MAP_LANDMARKS.MAIN_WALL.interactHint 逐字对齐：
			// 「置办【长枪】(3银) 乡兵 / 【红绸拳谱】(6银) 拳师 / 【弓】(1银) 弓手」。
			const b1 = createButton(
				`置办长枪 (${GameConfig.ROLES.MILITIA.toolCost}两)`,
				155,
				34,
				0xff3182ce,
				() => this.callbacks.onInteract(0),
				13,
				'icon_tool_spear'
			);
			const b2 = createButton(
				`置办拳谱 (${GameConfig.ROLES.KUNG_FU.toolCost}两)`,
				165,
				34,
				0xffe53e3e,
				() => this.callbacks.onInteract(1),
				13,
				'icon_tool_manual'
			);
			b2.x = 165;
			// 第三颗：弓手。这是全项目第一颗能买到弓的按钮 —— 弓手此前有实现、有美术、
			// 有城墙垛口，却没有一个 UI 入口（孤儿职业）。icon_role_archer 一直闲置，
			// 它的诚实家位置就是这颗按钮的 iconId（复用 createButton 已有的第 7 形参，不改几何）。
			const b3 = createButton(
				`置办弓 (${GameConfig.ROLES.ARCHER.toolCost}两)`,
				150,
				34,
				0xff38b2ac,
				() => this.callbacks.onInteract(2),
				13,
				'icon_role_archer'
			);
			b3.x = 330;
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
			this.extraActionNode.addChild(b3);
		} else if (landmark === 'EAST_GATE') {
			const b1 = createButton('开关东门', 115, 34, 0xff2f855a, () => this.callbacks.onInteract(0), 13, 'icon_op_move');
			const b2 = createButton('加固东门/敌台', 145, 34, 0xff805ad5, () => this.callbacks.onInteract(1), 13, 'icon_east_gate');
			b2.x = 125;
			// 第三颗：interactHint 早就写了「在内门顶架佛郎机炮」，以前面板上根本没有对应按钮
			const b3 = this.gateCannonButton(gs, 'EAST_GATE', 270);
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
			this.extraActionNode.addChild(b3);
		} else if (landmark === 'EAST_OUTER_GATE') {
			// 外门以前一整块面板都没有：hint 写了三件事，按钮一个都没得，
			// outerGateLevel 也永远停在 1。现在三件事与内门同序：开关 / 加固 / 架炮。
			const b1 = createButton('开关外门', 115, 34, 0xff2f855a, () => this.callbacks.onInteract(0), 13, 'icon_op_move');
			const b2 = createButton(
				`加固外门 Lv.${gs.outerGateLevel}→${Math.min(
					gs.outerGateLevel + 1,
					GameConfig.EAST_OUTER_GATE_MAX_LEVEL
				)}`,
				165,
				34,
				0xff805ad5,
				() => this.callbacks.onInteract(1),
				13,
				'icon_east_gate'
			);
			b2.x = 125;
			const b3 = this.gateCannonButton(gs, 'EAST_OUTER_GATE', 290);
			this.extraActionNode.addChild(b1);
			this.extraActionNode.addChild(b2);
			this.extraActionNode.addChild(b3);
		} else if (landmark === 'WEST_COAST' || landmark === 'EAST_COAST') {
			const b1 = createButton('东西登岸滩头', 140, 34, 0xff4a5568, () => this.callbacks.onInteract(0), 13, 'icon_op_move');
			this.extraActionNode.addChild(b1);
		}
	}

	/**
	 * 门面板上的「门顶炮」按钮，内外两道门共用一颗：
	 *   未架 → 「架门顶炮 (9两)」；已架 → 「派炮手上炮」；炮塔了 → 报一句待修。
	 * 这里不写实时炮手数：驻兵名册在 DefenseTower 实体上，TowerState 里没有，
	 * 硬拉会逼 HUD 反向依赖实体。点了之后的真实人数由 handleGateCannon 的 toast 报。
	 * ⚠ 门顶炮不进塔焦点表（GameScene.towerFocusAt 会跳过 gateMount），只能从门面板进来：
	 * 否则站到门口按 [E] 会被炮抢走焦点，门反倒开不了了。
	 */
	private gateCannonButton(gs: GameState, gate: GateMountId, x: number): Node.Type {
		const cannon = gs.towers.find((t) => t.gateMount === gate);
		if (cannon === undefined || !cannon.unlocked) {
			const btn = createButton(
				`架门顶炮 (${GameConfig.GATE_CANNON.cost}${GameConfig.SILVER_NAME})`,
				150,
				34,
				0xffdd6b20,
				() => this.callbacks.onInteract(2),
				13,
				'icon_tower'
			);
			btn.x = x;
			return btn;
		}
		if (cannon.hp <= 0) {
			const btn = createButton('门顶炮已塌', 150, 34, 0xff4a5568, () => this.callbacks.onInteract(2), 13, 'icon_tower');
			btn.x = x;
			return btn;
		}
		const btn = createButton(
			'派炮手上炮',
			150,
			34,
			0xff2b6cb0,
			() => this.callbacks.onInteract(2),
			13,
			'icon_role_militia'
		);
		btn.x = x;
		return btn;
	}

	/**
	 * 民居交互面板（第十九轮加）。「站到民居旁」以前只有 3 秒 toast，面板上一颗按钮都没有，
	 * 玩家根本看不见「房子能升级」这件事。现在照 TowerFocus 那套形状补一档，不自创第二套：
	 * 一颗按钮走 createButton 已有的第 7 形参 iconId 与第 8 形参 disabled，宽度按文字实测余量给。
	 */
	private buildHouseButtons(house: HouseFocus): void {
		const silver = GameConfig.SILVER_NAME;
		if (house.level >= house.maxLevel) {
			const btn = createButton(
				`民居 Lv.${house.level}（已到顶）`,
				230,
				34,
				0xff4a5568,
				() => this.callbacks.onInteract(0),
				13,
				'icon_op_build',
				true
			);
			this.extraActionNode.addChild(btn);
			return;
		}
		if (house.underProject) {
			const btn = createButton(
				`民居 Lv.${Math.min(house.level + 1, house.maxLevel)} 施工中`,
				230,
				34,
				0xff4a5568,
				() => this.callbacks.onInteract(0),
				13,
				'icon_op_build',
				true
			);
			this.extraActionNode.addChild(btn);
			return;
		}
		const btn = createButton(
			house.level <= 0
				? `投银起造民居 (${house.cost}${silver})`
				: `投银扩建民居 Lv.${house.level}→${house.level + 1} (${house.cost}${silver})`,
			230,
			34,
			0xff2f855a,
			() => this.callbacks.onInteract(0),
			13,
			'icon_op_build'
		);
		this.extraActionNode.addChild(btn);
	}

	/**
	 * 敌台交互面板。未修筑时只给一个「投银修筑」，修好后才给「派族丁登塔」与「升级」——
	 * 塔是兵器，没人爬上去就一件死兵器（DefenseTower 齐射前先查名册）。
	 */
	private buildTowerButtons(tower: TowerFocus): void {
		if (!tower.unlocked) {
			const b1 = createButton(
				`修筑${tower.name} (${tower.unlockCost}${GameConfig.SILVER_NAME})`,
				200,
				34,
				0xffdd6b20,
				() => this.callbacks.onTowerInteract(tower.id, 0),
				13,
				'icon_tower'
			);
			this.extraActionNode.addChild(b1);
			return;
		}

		const b1 = createButton(
			`派族丁登塔 ${tower.garrison}/${tower.capacity}`,
			175,
			34,
			0xff2b6cb0,
			() => this.callbacks.onTowerInteract(tower.id, 0),
			13,
			'icon_role_militia'
		);
		const maxed = tower.level >= tower.maxLevel;
		const b2 = createButton(
			maxed
				? `${tower.name} Lv.${tower.level}（已满）`
				: `升级 Lv.${tower.level}→${tower.level + 1} (${tower.upgradeCost}${GameConfig.SILVER_NAME})`,
			maxed ? 175 : 205,
			34,
			maxed ? 0xff4a5568 : 0xff805ad5,
			() => this.callbacks.onTowerInteract(tower.id, 1),
			13,
			'icon_op_build',
			maxed
		);
		b2.x = 175;
		this.extraActionNode.addChild(b1);
		this.extraActionNode.addChild(b2);
	}
}
