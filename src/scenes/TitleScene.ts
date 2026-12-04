import { Color, DrawNode, KeyName, Label, Node, Size, Vec2 } from 'Dora';
import { SceneManager } from 'src/scenes/SceneManager';
import {
	DEFAULT_DIFFICULTY,
	DIFFICULTY_ORDER,
	DifficultyId,
	GameConfig,
	difficultyProfile,
} from 'src/config/GameConfig';
import { GameState } from 'src/config/GameState';
import { Screen } from 'src/config/Screen';
import { artAt, artStretch } from 'src/config/Assets';
import { createButton } from 'src/ui/HudLayer';
import { soundBgm, soundSfx } from 'src/audio/Sound';
import { hasPlayedIntroCg, markIntroCgPlayed, setIntroCgNext } from 'src/scenes/IntroCgScene';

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

// ---------------------------------------------------------------------------
// 难度选择区：模块级状态 + 只读探针出口
//
// 为什么摆在模块级而不是只留在 TitleScene 闭包里：窗口尺寸一变，SceneManager 就
// 会重建本场景，闭包跟着蒸发；探针与 HUD 侧要问的是「标题面此刻选了哪一档、两张卡
// 摆在哪儿」，所以这里存**最近一次布局**的快照。
// ⚠ 出口报的永远是最近一次 TitleScene() 的几何：一次建多台场景（探针干的事）时，
//   每台建完就得立刻取快照，不然会被后一台盖掉。
// ---------------------------------------------------------------------------

/** 一张难度卡在 UI 空间的矩形（左下角 + 宽高），单位与设计分辨率一致 */
export interface TitleDiffCard {
	id: DifficultyId;
	/** 卡片左沿（UI 空间 x，0 = 可视区左边） */
	x: number;
	/** 卡片底沿（UI 空间 y） */
	y: number;
	w: number;
	h: number;
}

/** 「本局口径」摘要行的矩形与文案 */
export interface TitleDiffSummary {
	/** 文字中心点 x（该行走居中锚点） */
	x: number;
	y: number;
	/** 建台那一刻从 Label 读到的文字包围盒宽 / 高 */
	w: number;
	h: number;
	text: string;
}

/** 此刻选中的档（默认 = DEFAULT_DIFFICULTY，也就是 HARD） */
let diffSelected: DifficultyId = DEFAULT_DIFFICULTY;
/** 最近一次布局的两张卡矩形，顺序与 DIFFICULTY_ORDER 一致 */
let diffCards: TitleDiffCard[] = [];
/** 最近一次布局的摘要行矩形 */
let diffSummary: TitleDiffSummary = { x: 0, y: 0, w: 0, h: 0, text: '' };
/** 最近一次布局的卡面刷新回调（换选中档时重画底板 / 描边 / 前缀 / 摘要行） */
let diffPaint: ((id: DifficultyId) => void) | undefined = undefined;

/**
 * 「本局口径」摘要文案。数字一律取自 difficultyProfile()，UI 里绝不写死，
 * 所以日后调 INITIAL_SILVER / DAY_DURATION 或添第三档，这行自动跟上。
 * 尾巴那句「倭寇波次与敌军压力两档共用」是主控写进配置注释的既定口径：
 * 普通档只放宽两根旋钮，**不软化敌军**，UI 不许暗示普通档更软。
 */
export function titleDifficultySummaryText(id: DifficultyId): string {
	const profile = difficultyProfile(id);
	return `本局：起手银 ${profile.initialSilver} 两 · 白昼 ${profile.dayDuration} 秒 · 倭寇波次与敌军压力两档共用`;
}

/** 探针出口：当前选中的难度档（直接给语义值，不让探针去读颜色猜） */
export function titleProbeSelected(): DifficultyId {
	return diffSelected;
}

/** 探针出口：两张卡的矩形，顺序与 DIFFICULTY_ORDER 一致 */
export function titleProbeCards(): TitleDiffCard[] {
	return diffCards;
}

/** 探针出口：摘要行的矩形与当前文案 */
export function titleProbeSummary(): TitleDiffSummary {
	return {
		x: diffSummary.x,
		y: diffSummary.y,
		w: diffSummary.w,
		h: diffSummary.h,
		text: titleDifficultySummaryText(diffSelected),
	};
}

/** 在 DIFFICULTY_ORDER 上环形挪一格（键盘 ← / → 用） */
function shiftDifficulty(delta: number): DifficultyId {
	const order = DIFFICULTY_ORDER;
	const n = order.length;
	if (n === 0) return diffSelected;
	let idx = 0;
	for (let i = 0; i < n; i++) {
		if (order[i] === diffSelected) idx = i;
	}
	return order[((idx + delta) % n + n) % n];
}

/**
 * 选档：只改标题面状态（卡面底色 / 描边 / 前缀 + 摘要行），**不碰 GameState**。
 * 真正落局在点「开始筑堡抗倭」那一刻，所以来回换档不会写脏银钱与白昼。
 * 鼠标点卡、键盘 ← / →、运行时探针走的都是这一条路径（不复制逻辑，免得两边漂移）。
 */
export function titlePickDifficulty(id: DifficultyId): void {
	diffSelected = id;
	if (diffPaint !== undefined) diffPaint(id);
}

/**
 * 「开始筑堡抗倭」的前半段：setDifficulty → reset（顺序按主控契约；
 * reset 也从当前难度派生，两边幂等）。SceneManager.start('GAME') 留给调用方，
 * 探针可以只跑这一段来验「难度真落到局内」而不必把 TITLE 拆掉。
 */
export function titleBeginRun(): void {
	GameState.instance.setDifficulty(diffSelected);
	GameState.instance.reset();
}

/**
 * 主菜单场景：水墨背景、标题、难度选择区、《永昌堡史料图鉴》弹窗、开始按钮
 */
export function TitleScene(): Node.Type {
	const scene = Node();
	// 主题曲：只在标题场景响（切场景时声音模块会换曲）
	soundBgm('title');
	// 标题属于 UI 空间：单位与设计分辨率一致，镜头拉近时不会被一起放大
	Screen.attachUi(scene);
	// 可视区域尺寸与设计框偏移（窗口尺寸变化时本场景会被 SceneManager 重建）
	const W = Screen.uiWidth;
	const H = Screen.uiHeight;
	const OY = Screen.uiOffsetY;

	// 水墨风背景与城墙剪影
	const bg = DrawNode();
	drawRect(bg, 0, 0, W, H, 0xff161e29);
	// 远山剪影
	const ox = Screen.uiOffsetX;
	bg.drawPolygon(
		[
			Vec2(0, 140),
			Vec2(ox + 280, 420),
			Vec2(ox + 560, 220),
			Vec2(ox + 880, 380),
			Vec2(ox + 1280, 180),
			Vec2(W, 140),
		],
		Color(0xff222e3d)
	);
	// 城墙剪影（贴底铺满）
	drawRect(bg, 0, 0, W, 140, 0xff2d3748, 0xff4a5568);
	for (let x = 40; x < W; x += 90) {
		drawRect(bg, x, 140, 48, 28, 0xff2d3748, 0xff4a5568);
	}
	scene.addChild(bg);

	// 美术贴图：封面大图优先；没有封面就用夜色天空铺底 + 大罗山剪影 + 城墙地面
	// （连夜空都没有时保留上面的程序化水墨）
	const cover = artStretch('title_bg', W, H);
	const backdrop = cover !== undefined ? cover : artStretch('sky_night', W, H);
	if (backdrop !== undefined) {
		backdrop.anchor = Vec2(0, 0);
		backdrop.x = 0;
		backdrop.y = 0;
		backdrop.size = Size(W, H);
		scene.addChild(backdrop);
		bg.clear();
	}
	if (cover === undefined) {
		for (let i = 0; i < Math.ceil(W / 1280); i++) {
			artAt(scene, 'horizon', i * 1280, 140);
		}
		for (let i = 0; i < Math.ceil(W / 640) + 1; i++) {
			artAt(scene, 'ground_city', i * 640, 0);
		}
	}

	// 标题文案
	// ⚠ 三行整体往上抬了一格（530/468/422 → 596/542/502）：腾出 OY+372..468 这一带
	// 给难度选择区，而「开始 / 图鉴」两个按钮只需往下让 24 / 20 单位，不碰贴底的城墙剪影。
	const title = Label('sarasa-mono-sc-regular', 54) as Label.Type;
	title.text = '永昌堡：铁血筑城';
	title.x = W / 2;
	title.y = OY + 596;
	title.color = Color(0xfff6e05e);
	scene.addChild(title);

	const subtitle = Label('sarasa-mono-sc-regular', 20) as Label.Type;
	subtitle.text = GameConfig.HISTORICAL_QUOTES.TITLE_SUBTITLE;
	subtitle.x = W / 2;
	subtitle.y = OY + 542;
	subtitle.color = Color(0xffcbd5e0);
	scene.addChild(subtitle);

	const intro = Label('sarasa-mono-sc-regular', 16) as Label.Type;
	intro.text = '王叔杲辍试归乡，捐资七千余金，行“十八号分段包干”之制，筑城十一月，八挫倭锋。';
	intro.x = W / 2;
	intro.y = OY + 502;
	intro.color = Color(0xffa0aec0);
	scene.addChild(intro);

	// ---- 难度选择区（紧贴「开始筑堡抗倭」之上）----
	// 横向尺寸全部从 Screen.uiBox* 反推，绝不写死 1280：安全框是「永远按 1280x720
	// 比例居中」的那块矩形（uiBoxX = (uiWidth - 1280)/2，uiBoxW = min(uiWidth, 1280)），
	// 1920x1080 下它正好铺满 UI 空间，3440x1369 下它比 UI 空间窄 528 单位。
	// 两卡挂在同一根中轴（uiBoxCenterX）两侧，所以无论窗口多宽都不会越框、也不互相重叠。
	const CARD_MAX_W = 360; // 单卡上限：超宽屏不把卡拉成横幅
	const CARD_MIN_W = 150; // 单卡下限：极端窄框也不至于挤成一条缝
	const CARD_GAP = 24; // 两卡之间的缝
	const CARD_SIDE_PAD = 40; // 距安全框左右各留
	const CARD_H = 96;
	const CARD_Y = OY + 372;
	const SUMMARY_Y = OY + 346;
	const HEAD_Y = OY + 480;
	const START_Y = OY + 266;
	const CODEX_Y = OY + 200;

	// uiBoxCenterX 恒等于 uiWidth / 2（框是居中的），新元素统一走框口径，
	// 上面几行旧文案保留 W / 2 的写法 —— 两者是同一个数，不制造第二套坐标
	const centerX = Screen.uiBoxX + Screen.uiBoxW / 2;
	const innerW = Math.max(CARD_MIN_W * 2 + CARD_GAP, Screen.uiBoxW - CARD_SIDE_PAD * 2);
	const spanW = Math.min(innerW, CARD_MAX_W * 2 + CARD_GAP);
	const cardW = Math.max(CARD_MIN_W, (spanW - CARD_GAP) / 2);
	const groupW = cardW * 2 + CARD_GAP;
	const groupX = Screen.uiBoxX + (Screen.uiBoxW - groupW) / 2;

	const diffHead = Label('sarasa-mono-sc-regular', 14) as Label.Type;
	diffHead.text = '选择本局难度（鼠标点卡，或按 ← / → 换档）';
	diffHead.anchor = Vec2(0.5, 0.5);
	diffHead.x = centerX;
	diffHead.y = HEAD_Y;
	diffHead.color = Color(0xffa0aec0);
	scene.addChild(diffHead);

	const cards: TitleDiffCard[] = [];
	const paints: ((id: DifficultyId) => void)[] = [];
	for (let i = 0; i < DIFFICULTY_ORDER.length; i++) {
		const id = DIFFICULTY_ORDER[i];
		const profile = difficultyProfile(id);
		const cardX = groupX + i * (cardW + CARD_GAP);
		cards.push({ id: id, x: cardX, y: CARD_Y, w: cardW, h: CARD_H });

		// 卡片自己就是一个带 size 的可点节点：anchor (0,0) 让 x/y 就是左下角，
		// 与 createButton 同一套口径（子节点原点 = 矩形左下角）
		const card = Node();
		card.size = Size(cardW, CARD_H);
		card.anchor = Vec2(0, 0);
		card.x = cardX;
		card.y = CARD_Y;
		card.tag = 'diffCard:' + id;
		card.touchEnabled = true;

		const plate = DrawNode();
		card.addChild(plate);

		const nameLbl = Label('sarasa-mono-sc-regular', 19) as Label.Type;
		nameLbl.anchor = Vec2(0.5, 0.5);
		nameLbl.x = cardW / 2;
		nameLbl.y = CARD_H - 28;
		nameLbl.tag = 'diffName:' + id;
		card.addChild(nameLbl);

		const subLbl = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		subLbl.anchor = Vec2(0.5, 0.5);
		subLbl.x = cardW / 2;
		subLbl.y = CARD_H - 52;
		card.addChild(subLbl);

		const knobLbl = Label('sarasa-mono-sc-regular', 13) as Label.Type;
		knobLbl.anchor = Vec2(0.5, 0.5);
		knobLbl.x = cardW / 2;
		knobLbl.y = 22;
		knobLbl.text = `起手银 ${profile.initialSilver} 两 · 白昼 ${profile.dayDuration} 秒`;
		card.addChild(knobLbl);

		// 选中态三处同变，任一处都足以辨出：底色（暖/冷）、描边（金 0xfff6ad55 / 灰）、
		// 名前缀（「▸ 」/ 无），再加名字与副题的亮度差
		const paint = (sel: DifficultyId): void => {
			const on = sel === id;
			plate.clear();
			drawRect(plate, 0, 0, cardW, CARD_H, on ? 0xff3a2f14 : 0xff161e29, on ? 0xfff6ad55 : 0xff4a5568);
			nameLbl.text = on ? `▸ ${profile.name}` : profile.name;
			nameLbl.color = Color(on ? 0xfff6e05e : 0xffcbd5e0);
			subLbl.text = profile.subtitle;
			subLbl.color = Color(on ? 0xfffbd38d : 0xff718096);
			knobLbl.color = Color(on ? 0xffe2e8f0 : 0xffa0aec0);
		};
		paints.push(paint);

		card.onTapEnded(() => {
			soundSfx('ui_click');
			titlePickDifficulty(id);
		});
		scene.addChild(card);
	}

	// 本局口径摘要行：把两根旋钮的实际数值念给玩家看
	const summaryLbl = Label('sarasa-mono-sc-regular', 15) as Label.Type;
	summaryLbl.anchor = Vec2(0.5, 0.5);
	summaryLbl.x = centerX;
	summaryLbl.y = SUMMARY_Y;
	summaryLbl.tag = 'diffSummary';
	scene.addChild(summaryLbl);

	// 把这一台的几何交给探针出口，并按当前选中档刷第一遍卡面
	diffCards = cards;
	diffPaint = (sel: DifficultyId): void => {
		for (let i = 0; i < paints.length; i++) {
			paints[i](sel);
		}
		summaryLbl.text = titleDifficultySummaryText(sel);
		summaryLbl.color = Color(0xfff6e05e);
	};
	diffPaint(diffSelected);
	diffSummary = {
		x: summaryLbl.x,
		y: summaryLbl.y,
		w: summaryLbl.size.width,
		h: summaryLbl.size.height,
		text: titleDifficultySummaryText(diffSelected),
	};

	// 史料图鉴弹窗（内部按 1280x720 设计坐标布局，整体平移 offset）
	const codexModal = Node();
	codexModal.visible = false;
	codexModal.x = ox;
	codexModal.y = OY;
	const dim = DrawNode();
	drawRect(dim, 0, 0, W, H, 0xbb000000);
	codexModal.addChild(dim);

	const panel = DrawNode();
	drawRect(panel, 200, 100, 880, 520, 0xff1a202c, 0xfff6ad55);
	const panelArt = artStretch('ui_modal', 880, 520);
	if (panelArt !== undefined) {
		panelArt.anchor = Vec2(0, 0);
		panelArt.x = 200;
		panelArt.y = 100;
		panelArt.size = Size(880, 520);
		codexModal.addChild(panelArt);
		panel.clear();
	}
	codexModal.addChild(panel);

	const codexTitle = Label('sarasa-mono-sc-regular', 26) as Label.Type;
	codexTitle.text = '《永昌堡史料图鉴》';
	codexTitle.x = 640;
	codexTitle.y = 582;
	codexTitle.color = Color(0xfff6e05e);
	codexModal.addChild(codexTitle);

	let yPos = 520;
	for (const entry of GameConfig.HISTORY_CODEX) {
		const head = Label('sarasa-mono-sc-regular', 17) as Label.Type;
		head.anchor = Vec2(0, 0.5);
		head.x = 240;
		head.y = yPos;
		head.color = Color(0xfffbd38d);
		head.text = `【${entry.title}】 (${entry.period})`;
		codexModal.addChild(head);

		const body = Label('sarasa-mono-sc-regular', 15) as Label.Type;
		body.anchor = Vec2(0, 1);
		body.x = 240;
		body.y = yPos - 16;
		body.textWidth = 800;
		body.color = Color(0xffe2e8f0);
		body.text = entry.content;
		codexModal.addChild(body);

		yPos -= 96;
	}

	const closeBtn = createButton('关闭图鉴', 160, 44, 0xff9b2c2c, () => {
		codexModal.visible = false;
	}, 16);
	closeBtn.x = 560;
	closeBtn.y = 122;
	codexModal.addChild(closeBtn);

	const launchStartRun = (): void => {
		titleBeginRun();
		if (!hasPlayedIntroCg()) {
			markIntroCgPlayed();
			setIntroCgNext('GAME');
			SceneManager.start('INTRO_CG');
		} else {
			SceneManager.start('GAME');
		}
	};

	// 主菜单按钮
	const startBtn = createButton('开始筑堡抗倭', 240, 54, 0xffc05621, launchStartRun, 20);
	startBtn.x = centerX - 120;
	startBtn.y = START_Y;
	scene.addChild(startBtn);

	const SUB_GAP = 14;
	const CODEX_BTN_W = 178;
	const CG_BTN_W = 152;
	const subRowX = centerX - (CODEX_BTN_W + SUB_GAP + CG_BTN_W) / 2;

	const codexBtn = createButton('永昌堡史料图鉴', CODEX_BTN_W, 48, 0xff2b6cb0, () => {
		codexModal.visible = true;
	}, 17);
	codexBtn.x = subRowX;
	codexBtn.y = CODEX_Y;
	scene.addChild(codexBtn);

	const cgBtn = createButton('历史开场 CG', CG_BTN_W, 48, 0xff9c4221, () => {
		setIntroCgNext('TITLE');
		SceneManager.start('INTRO_CG');
	}, 17);
	cgBtn.x = subRowX + CODEX_BTN_W + SUB_GAP;
	cgBtn.y = CODEX_Y;
	scene.addChild(cgBtn);

	// 键盘：← / → 换档，回车开始。⚠ 返回键是 KeyName.Return，不是 Enter。
	// onKeyDown 只给本节点开键盘输入（keyboardEnabled），不接管鼠标分发，
	// 所以两张卡与两个按钮的点击照旧；弹窗是同级节点，也不抢键盘。
	scene.onKeyDown((key: KeyName) => {
		if (key === KeyName.Left) {
			titlePickDifficulty(shiftDifficulty(-1));
		} else if (key === KeyName.Right) {
			titlePickDifficulty(shiftDifficulty(1));
		} else if (key === KeyName.Return) {
			launchStartRun();
		}
	});

	scene.addChild(codexModal);
	return scene;
}
