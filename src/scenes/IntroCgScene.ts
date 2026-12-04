import { Color, DrawNode, KeyName, Label, Node, Size, Vec2 } from 'Dora';
import { SceneManager } from 'src/scenes/SceneManager';
import { Screen } from 'src/config/Screen';
import { artSize, artStretch } from 'src/config/Assets';
import { createButton } from 'src/ui/HudLayer';
import { soundBgm, soundSfx } from 'src/audio/Sound';

interface CgBeat {
	artId: string;
	seal: string;
	era: string;
	title: string;
	caption: string;
	duration: number;
	bgm: 'night' | 'title' | 'day';
	sfxAt: { t: number; id: string }[];
	scale0: number;
	scale1: number;
	dx0: number;
	dx1: number;
	dy0: number;
	dy1: number;
}

const CG_BEATS: CgBeat[] = [
	{
		artId: 'cg_01',
		seal: '壹',
		era: '明嘉靖三十七年（1558）春',
		title: '东海焚烟 · 先烈捐躯',
		caption: '嘉靖三十七年，倭寇屡犯温州永嘉场，沿海烽烟四起。\n族长王沛殉国梅头，乡贤王德血战金岙捐躯，英桥悲愤满城。',
		duration: 6.8,
		bgm: 'night',
		sfxAt: [
			{ t: 0.25, id: 'wave_horn' },
			{ t: 2.3, id: 'sword_slash' },
		],
		scale0: 1.0,
		scale1: 1.07,
		dx0: 20,
		dx1: -20,
		dy0: -6,
		dy1: 6,
	},
	{
		artId: 'cg_02',
		seal: '贰',
		era: '明嘉靖三十七年夏',
		title: '辍试归乡 · 散财七千金',
		caption: '王叔果上《请筑堡疏》请建御倭石城；\n弟王叔杲毅然辍试归乡，散尽家财七千余金，亲自主持筑堡大计。',
		duration: 6.8,
		bgm: 'title',
		sfxAt: [
			{ t: 0.35, id: 'drum_rally' },
		],
		scale0: 1.02,
		scale1: 1.09,
		dx0: -12,
		dx1: 12,
		dy0: -10,
		dy1: 10,
	},
	{
		artId: 'cg_03',
		seal: '叁',
		era: '嘉靖三十七年夏 — 三十八年春',
		title: '十八号包干 · 十一月成城',
		caption: '全族立「十八号分段包干制」，寒暑不辍、众志成城；\n仅用十一个月依大罗山筑起石堡，设四城门、四水门、十二敌台。',
		duration: 6.8,
		bgm: 'day',
		sfxAt: [
			{ t: 0.4, id: 'build_hammer' },
			{ t: 2.0, id: 'build_hammer' },
			{ t: 3.6, id: 'build_hammer' },
			{ t: 5.0, id: 'upgrade' },
		],
		scale0: 1.05,
		scale1: 1.05,
		dx0: -32,
		dx1: 32,
		dy0: 0,
		dy1: 0,
	},
	{
		artId: 'cg_04',
		seal: '肆',
		era: '嘉靖三十八年（1559）· 战幕将启',
		title: '环海楼立 · 铁血永昌',
		caption: '内迁盐课司、辟田自给，东踞环海楼瓮城扼守东海要冲。\n今夜倭潮再临——请君执掌永昌堡，亲手续写「八挫倭锋」！',
		duration: 6.8,
		bgm: 'night',
		sfxAt: [
			{ t: 0.5, id: 'cannon_fire' },
			{ t: 2.9, id: 'wave_horn' },
		],
		scale0: 1.0,
		scale1: 1.08,
		dx0: 0,
		dx1: 0,
		dy0: 14,
		dy1: -14,
	},
];

let nextAfterCg: 'GAME' | 'TITLE' = 'GAME';
let playedOnce = false;

export function setIntroCgNext(nextScene: 'GAME' | 'TITLE'): void {
	nextAfterCg = nextScene;
}

export function hasPlayedIntroCg(): boolean {
	return playedOnce;
}

export function markIntroCgPlayed(): void {
	playedOnce = true;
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

/** Precompute byte end offsets for every UTF-8 codepoint so TSTL substring slices cleanly. */
function utf8Boundaries(s: string): number[] {
	const ends: number[] = [];
	let i = 0;
	while (i < s.length) {
		const b = s.charCodeAt(i);
		let step = 1;
		if (b >= 0xf0) step = 4;
		else if (b >= 0xe0) step = 3;
		else if (b >= 0xc0) step = 2;
		i += step;
		if (i > s.length) i = s.length;
		ends.push(i);
	}
	return ends;
}

function clamp01(v: number): number {
	return v < 0 ? 0 : v > 1 ? 1 : v;
}

/**
 * Real-history 4-act Ming Dynasty Yongchang Fortress Opening CG (~27s total).
 */
export function IntroCgScene(): Node.Type {
	const scene = Node();
	Screen.attachUi(scene);

	const W = Screen.uiWidth;
	const H = Screen.uiHeight;
	const boxX = Screen.uiBoxX;
	const boxW = Screen.uiBoxW;
	const boxY = Screen.uiBoxY;
	const boxH = Screen.uiBoxH;
	const centerX = Screen.uiBoxCenterX;

	const topBarH = Math.max(66, boxY + 66);
	const botBarH = Math.max(154, boxY + 154);

	// Fullscreen ink base
	const baseBg = DrawNode();
	drawRect(baseBg, 0, 0, W, H, 0xff050910);
	scene.addChild(baseBg);

	// Animated painting stage
	const imgLayer = Node();
	imgLayer.x = W / 2;
	imgLayer.y = H / 2;
	scene.addChild(imgLayer);

	// Cinema letterbox bars
	const bars = DrawNode();
	drawRect(bars, 0, H - topBarH, W, topBarH, 0xee070d16);
	drawRect(bars, 0, H - topBarH, W, 2, 0x88e0a94b);
	drawRect(bars, 0, 0, W, botBarH, 0xf2070d16);
	drawRect(bars, 0, botBarH - 2, W, 2, 0x99e0a94b);
	scene.addChild(bars);

	// Top-left chapter seal & title
	const topPadX = boxX + 44;
	const sealY = H - topBarH + 14;
	const sealBox = DrawNode();
	drawRect(sealBox, topPadX, sealY, 38, 38, 0xffc93b34, 0xfff7b29e);
	scene.addChild(sealBox);

	const sealLbl = Label('sarasa-mono-sc-regular', 21) as Label.Type;
	sealLbl.anchor = Vec2(0.5, 0.5);
	sealLbl.x = topPadX + 19;
	sealLbl.y = sealY + 19;
	sealLbl.color = Color(0xfffff6e6);
	scene.addChild(sealLbl);

	const eraLbl = Label('sarasa-mono-sc-regular', 13) as Label.Type;
	eraLbl.anchor = Vec2(0, 0.5);
	eraLbl.x = topPadX + 52;
	eraLbl.y = sealY + 29;
	eraLbl.color = Color(0xffe0a94b);
	scene.addChild(eraLbl);

	const beatTitleLbl = Label('sarasa-mono-sc-regular', 20) as Label.Type;
	beatTitleLbl.anchor = Vec2(0, 0.5);
	beatTitleLbl.x = topPadX + 52;
	beatTitleLbl.y = sealY + 9;
	beatTitleLbl.color = Color(0xfffff6e6);
	scene.addChild(beatTitleLbl);

	// Top-right progress dots
	const dotsDraw = DrawNode();
	scene.addChild(dotsDraw);

	// Subtitles inside bottom bar
	const captionLbl = Label('sarasa-mono-sc-regular', 21) as Label.Type;
	captionLbl.anchor = Vec2(0.5, 1);
	captionLbl.x = centerX;
	captionLbl.y = botBarH - 24;
	captionLbl.textWidth = Math.min(980, boxW - 100);
	captionLbl.color = Color(0xfff5efe2);
	scene.addChild(captionLbl);

	const hintLbl = Label('sarasa-mono-sc-regular', 13) as Label.Type;
	hintLbl.anchor = Vec2(0, 0.5);
	hintLbl.x = boxX + 36;
	hintLbl.y = Math.max(22, boxY + 22);
	hintLbl.text = '点击画面 / [空格] 下一幕';
	hintLbl.color = Color(0xff9eb0c4);
	scene.addChild(hintLbl);

	// Click-to-advance backdrop layer (under skip button)
	const tapArea = Node();
	tapArea.size = Size(W, H);
	tapArea.anchor = Vec2(0, 0);
	tapArea.touchEnabled = true;
	scene.addChild(tapArea);

	let finished = false;
	const finishCg = (): void => {
		if (finished) return;
		finished = true;
		playedOnce = true;
		const dest = nextAfterCg;
		nextAfterCg = 'GAME';
		SceneManager.start(dest);
	};

	const skipBtn = createButton('跳过序章 [ESC]', 168, 38, 0xff2d3748, finishCg, 15);
	skipBtn.x = boxX + boxW - 204;
	skipBtn.y = Math.max(12, boxY + 12);
	scene.addChild(skipBtn);

	// Black transition curtain
	const curtain = DrawNode();
	drawRect(curtain, 0, 0, W, H, 0xff000000);
	scene.addChild(curtain);

	let beatIdx = -1;
	let beatTime = 0;
	let currentEnds: number[] = [];
	let currentCaption = '';
	let sfxFired: boolean[] = [];
	let activeSprite: ReturnType<typeof artStretch> | undefined = undefined;
	let coverW = W;
	let coverH = H;

	const drawDots = (active: number): void => {
		dotsDraw.clear();
		const rX = boxX + boxW - 120;
		const rY = H - topBarH + 33;
		for (let i = 0; i < CG_BEATS.length; i++) {
			const dx = rX + i * 22;
			const on = i === active;
			drawRect(dotsDraw, dx, rY - 4, on ? 14 : 8, 8, on ? 0xffe0a94b : 0xff4a5568);
		}
	};

	const enterBeat = (idx: number): void => {
		if (idx >= CG_BEATS.length) {
			finishCg();
			return;
		}
		beatIdx = idx;
		beatTime = 0;
		const b = CG_BEATS[idx];
		sfxFired = [];
		for (let i = 0; i < b.sfxAt.length; i++) sfxFired.push(false);

		sealLbl.text = b.seal;
		eraLbl.text = b.era;
		beatTitleLbl.text = b.title;
		currentCaption = b.caption;
		currentEnds = utf8Boundaries(currentCaption);
		captionLbl.text = '';
		drawDots(idx);

		imgLayer.removeAllChildren();
		const baseSize = artSize(b.artId);
		const bw = baseSize !== undefined && baseSize.width > 0 ? baseSize.width : 1280;
		const bh = baseSize !== undefined && baseSize.height > 0 ? baseSize.height : 720;
		const midH = Math.max(240, H - topBarH - botBarH + 40);
		const sc = Math.max(W / bw, midH / bh);
		coverW = bw * sc;
		coverH = bh * sc;
		activeSprite = artStretch(b.artId, coverW, coverH);
		if (activeSprite !== undefined) {
			activeSprite.anchor = Vec2(0.5, 0.5);
			activeSprite.x = 0;
			activeSprite.y = (botBarH - topBarH) / 2;
			imgLayer.addChild(activeSprite);
		}
		soundBgm(b.bgm);
	};

	const advanceAction = (): void => {
		if (beatIdx < 0 || finished) return;
		const b = CG_BEATS[beatIdx];
		// If still revealing text, reveal immediately first; otherwise step to next act
		const typeSpeed = 16; // chars/sec
		const revealEnd = currentEnds.length / typeSpeed;
		if (beatTime < revealEnd - 0.15) {
			beatTime = revealEnd;
			captionLbl.text = currentCaption;
		} else {
			enterBeat(beatIdx + 1);
		}
	};

	tapArea.onTapEnded(() => {
		soundSfx('ui_click');
		advanceAction();
	});

	scene.onKeyDown((key: KeyName) => {
		if (key === KeyName.Escape) {
			finishCg();
		} else if (key === KeyName.Space || key === KeyName.Return || key === KeyName.Right) {
			soundSfx('ui_click');
			advanceAction();
		}
	});

	enterBeat(0);

	scene.schedule((dt: number) => {
		if (finished || beatIdx < 0) return false;
		const step = dt > 0.1 ? 0.1 : dt;
		beatTime += step;
		const b = CG_BEATS[beatIdx];
		const p = clamp01(beatTime / b.duration);

		// Ken Burns drift
		if (activeSprite !== undefined) {
			const s = b.scale0 + (b.scale1 - b.scale0) * p;
			activeSprite.scaleX = s;
			activeSprite.scaleY = s;
			activeSprite.x = b.dx0 + (b.dx1 - b.dx0) * p;
			activeSprite.y = (botBarH - topBarH) / 2 + b.dy0 + (b.dy1 - b.dy0) * p;
		}

		// Timed historical SFX
		for (let i = 0; i < b.sfxAt.length; i++) {
			if (!sfxFired[i] && beatTime >= b.sfxAt[i].t) {
				sfxFired[i] = true;
				soundSfx(b.sfxAt[i].id);
			}
		}

		// Typewriter subtitle reveal (UTF-8 character aligned)
		const nChars = Math.min(currentEnds.length, Math.floor(beatTime * 16));
		captionLbl.text = nChars <= 0 ? '' : currentCaption.substring(0, currentEnds[nChars - 1]);

		// Curtain fade at edges of each act
		const fadeIn = clamp01(1 - beatTime / 0.65);
		const fadeOut = clamp01((beatTime - (b.duration - 0.55)) / 0.55);
		curtain.opacity = Math.max(fadeIn, fadeOut);

		if (beatTime >= b.duration) {
			enterBeat(beatIdx + 1);
		}
		return false;
	});

	return scene;
}
