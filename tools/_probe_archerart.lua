-- 弓手出图 / 气劲波改用真图 / tool_bow 接线语义 / 隐藏→重现 的正面验真探针（第十三轮）。
--
-- 这一批美术到货后有两件「以前靠程序化兜底」的东西理论上该自愈：
--   1) 弓手不再是色块（Villager.refreshVisual 的 !hasArt 方块分支该整个跳过）；
--   2) 武师气劲波改用 fx_qi_wave 真图（fireQiWave 的 art 分支，不再画 waveDraw 月牙）。
-- 「理论上该自愈」不是结论。帧解析那段代码是完全泛型的，所以弓手不需要新代码就能出图
-- —— 但泛型回退链同时意味着：**只要 01 号帧断号，attack 前缀就会静悄悄退到 walk 帧**，
-- 画面看着「有图」其实是走图。本探针把这类静默退级量成数字。
--
-- 三段各钉死一类静态检查抓不到的漂移：
--   A. 注册表与帧数：artReady / artAnimCount 各前缀探到几帧，把数字写进文案。
--      ⚠ 「探到 0 帧」有两种含义：命名约定本来不带 idle（弓手静止帧叫 villager_archer_01），
--        或者真的断号。所以每条都同时量 base / _idle / _walk / _work / _attack 五个前缀。
--   B. 出图与分支：造隔离实例、**先 tickAnim 驱帧**（帧精灵是 artAnimInto 在 tickAnim 里建的，
--      不是构造函数建的 —— 不驱帧就是 0 张，那是「探针没搭台」，上一轮踩过），再量
--      artNode 下的帧精灵张数 / 可见张数 / box 尺寸 / 挂点 tag。
--      「走的是精灵分支而不是方块分支」用可读证据裁决：artNode.visible 与可见帧精灵；
--      并配一条**控制组**（刻意 artHide 之后 0 张 + visible=false）证明这两条信号真的能分辨两个分支
--      —— DrawNode 画了什么探针读不出来，方块层有没有真被跳过只能靠人眼，已写进残留清单。
--   C. 几何对账：同一 lift（垛口 236 ⇒ 离地 340）下量弓手 / 乡兵 / 拳师的头顶与脚底世界 y，
--      并逐态（idle/walk/attack）对账 dw/dh —— 「换态体积跳变」是最隐蔽的几何割裂。
--      ⚠ 引擎按 `h / (1 - padTop - padBottom)` 反推**画布**显示高，所以 padTop 的错误不会让
--        「盒高」露馅，只会让「图里的人」比同僚高/矮：探针能量的是画布与假定内容顶，
--        「图内真实人高」需要 PIL（tools/sync_spec_padding.py / gen_frame_scale.py），
--        本探针只能把它标成待办，不能拿数值断言冒充看过画面。
--   D. tool_bow：量「表里有映射」与「真挂上了节点」是不是同一件事。
--   E. 气劲波：波用的是贴图精灵还是程序化月牙 —— 证据是「art 非空 + 可见 + 实测 34×46
--      与 QI_WAVE.width/height 对账 + 每帧被 art 分支推到 localX + opacity 在 0~1 且半程已降」。
--   F. 隐藏→重现：已知全局陷阱（artHide 里 `holder.tag = ''` 被引擎吞、removeAllChildren 生效）
--      必须正面验。判据用 getChildByTag('art') ~= undefined，不只看 tag 字符串。
--   G. 弓手闪白：这批图到货后 !hasArt 兜底对弓手不再触发，闪白必须走**精灵级 additive**。
--      ⚠ 引用比较（blendFunc == / ~=）在本运行时不可判定，禁止拿来当证据；
--        真证据是 flash.flashingSprites（模块自己数真实精灵）+ 可读的 sprite.color.r 数值。
--
-- 断言纪律（47/47 全绿却被一句「怎么是白框啊」打回之后定下的）：
--   ① 值域本身写进断言；② 实测数字进文案；③ 加一条「等于配置常量（容差）」把配置与渲染对账；
--   ④ 动画类加一条「半程已在动」；⑤ 「两边都可能假」的比较一律不写，改成特征断言。
--
-- 手法沿用本仓库已验证的约定：隔离实例挂自己的 world 节点（免镜头平移的坐标换算）、
-- 类构造走 lualib.__TS__New、public get 当属性读、调 TS 方法用冒号、每阶段落一次盘。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local AS = require('src.config.Assets')
local FR = require('src.config.FrameScale')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')
local lualib = require('lualib_bundle')

local GameConfig = GC.GameConfig
local gs = GS.GameState.instance
local ART = AS.ART
local GY = GameConfig.GROUND_Y
local walk = GameConfig.WALL_WALK
local wave = GameConfig.QI_WAVE
local fx = GameConfig.COMBAT_FX
local WALL_Y = GY + walk.lift

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'archerart.txt')

local lines = {}
local fails = 0

local function check(cond, msg)
	if cond then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return cond
end

local function info(msg)
	lines[#lines + 1] = 'INFO ' .. msg
end

local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (fails so far ' .. fails .. ')'
	if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

-- ⚠ 本仓库的 Lua 静态检查按「声明形参个数」实参，默认值兜不住 ⇒ 容差拆成两个具名函数
local function near(a, b)
	return math.abs(a - b) <= 0.01
end

local function nearTol(a, b, tol)
	return math.abs(a - b) <= tol
end

local function f2(x)
	return string.format('%.3f', x)
end

local world = Node()
world:addTo(Director.entry)

-- ⚠ Dora 的 Lua 静态检查按「声明形参个数」实参：可选形参与 `side or 'E'` 这种默认值写法
-- 都会被判 wrong number of arguments（上一版就栽在这儿），所以三个助手一律满参声明、满参调用。
local function mkVillager(x, role)
	local v = lualib.__TS__New(VL.Villager, x, role)
	world:addChild(v.node)
	v:tickAnim(0.016)
	return v
end

local function mkEnemy(x)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, 'E')
	world:addChild(e.node)
	e:tickAnim(0.016)
	return e
end

local function mkCtx(enemies, phase)
	return {
		phase = phase or 'NIGHT',
		dayTimer = 30,
		enemies = enemies or {},
		tools = {},
		projects = {},
		playerInAura = function(_) return false end,
		onProduceResource = function(_, _, _) end,
		onRepairBuilding = function(_, _) end,
		onSaltGathered = function(_) end,
		onCargoDropped = function(_) end,
	}
end

-- 挂点下的帧精灵账：总张数 / 可见张数 / 第一张可见精灵 / box 宽高极值
local function spriteStats(holder)
	local total, vis = 0, 0
	local first = nil
	local minW, maxW, minH, maxH = 0, 0, 0, 0
	AS.artEachSprite(holder, function(s)
		total = total + 1
		if total == 1 then
			minW, maxW, minH, maxH = s.width, s.width, s.height, s.height
		else
			if s.width < minW then minW = s.width end
			if s.width > maxW then maxW = s.width end
			if s.height < minH then minH = s.height end
			if s.height > maxH then maxH = s.height end
		end
		if s.visible then
			vis = vis + 1
			if first == nil then first = s end
		end
	end)
	return total, vis, first, minW, maxW, minH, maxH
end

-- 静态单帧（tag=='art'）在整棵子树里的出现次数：弓手身上若挂了 tool_bow / 第二张角色图，就在这儿露出来
local function countStaticArtUnder(n)
	local hits = 0
	local cs = n.children
	if cs ~= nil then
		for i = 1, #cs do
			local c = cs[i]
			if c.tag == 'art' then hits = hits + 1 end
			hits = hits + countStaticArtUnder(c)
		end
	end
	return hits
end

local function childTags(n)
	local out = {}
	local cs = n.children
	if cs ~= nil then
		for i = 1, #cs do out[#out + 1] = tostring(cs[i].tag) end
	end
	return table.concat(out, ',')
end

--------------------------------------------------------------------------
-- A. 注册表与帧数（磁盘 → ART → 前缀探帧）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== A. 弓手族帧数账 ==='
local archerSpec = ART['villager_ARCHER']
check(archerSpec ~= nil and archerSpec.h == 50 and archerSpec.padTop == 0.036
	and archerSpec.padBottom == 0.031, string.format(
	'ART.villager_ARCHER = h %s / padTop %s / padBottom %s（读出来就是注册表当前值）',
	tostring(archerSpec and archerSpec.h), tostring(archerSpec and archerSpec.padTop),
	tostring(archerSpec and archerSpec.padBottom)))
check(AS.artReady('villager_ARCHER') == true,
	"artReady('villager_ARCHER') == true（主稿贴图真的加载出来了，不是只在表里挂个路径）")

local nBase = AS.artAnimCount('villager_ARCHER', 'villager_archer')
local nIdle = AS.artAnimCount('villager_ARCHER', 'villager_archer_idle')
local nWalk = AS.artAnimCount('villager_ARCHER', 'villager_archer_walk')
local nWork = AS.artAnimCount('villager_ARCHER', 'villager_archer_work')
local nAtk = AS.artAnimCount('villager_ARCHER', 'villager_archer_attack')
info(string.format('弓手族帧数：base %d / _idle %d / _walk %d / _work %d / _attack %d',
	nBase, nIdle, nWalk, nWork, nAtk))

check(nWalk >= 1 and nWalk <= 12, string.format(
	'走族帧探到 %d 张，落在 [1, 12] 值域内（ANIM_MAX_FRAMES 12）—— 不是 0 才算真到货', nWalk))
check(nWalk == 6, string.format(
	'走族帧实测 %d 张（盘上是 walk_01..06 六张 ⇒ 断号就会少于 6）', nWalk))
-- ⚠ 本轮最要紧的一条：attack 前缀只要 01 号帧断号，artAnimCount 就从 0 起探并静默退到 walk 帧，
--    画面「有图」但出手永远在走路 —— 那是真缺口，必须用数字掐死。
check(nAtk >= 1 and nAtk <= 12, string.format(
	'出手帧探到 %d 张，落在 [1, 12] 值域内（0 张 = 01 号帧断号 ⇒ tickAnim 会静默退到 walk）', nAtk))
check(nAtk == 2, string.format(
	'出手帧实测 %d 张（盘上 attack_01/02 两张都在 ⇒ 出手走的是自己的帧，不是走路帧）', nAtk))
check(nBase == 1, string.format(
	'站立帧（base 前缀 villager_archer_NN）实测 %d 张 —— 命名约定不带动作词，idle 走这条', nBase))
check(nIdle == 0, string.format(
	"'villager_archer_idle' 前缀 %d 张：0 是**约定**而不是缺图（族丁静止帧叫 <role>_01），"
		.. 'tickAnim 里 idle 用的就是 base 前缀', nIdle))
check(nWork == 0, string.format(
	"'villager_archer_work' 前缀 %d 张：0 合理 —— 弓手不接劳作活，tickAnim 的 work 分支只给 "
		.. 'FARMER/SALT_WORKER/BUILDER/负盐灶户', nWork))

local mWalk = AS.artAnimCount('villager_MILITIA', 'villager_militia_walk')
local mAtk = AS.artAnimCount('villager_MILITIA', 'villager_militia_attack')
local kWalk = AS.artAnimCount('villager_KUNG_FU', 'villager_kung_fu_walk')
info(string.format('同僚对照：乡兵 walk %d / attack %d；拳师 walk %d', mWalk, mAtk, kWalk))
check(mWalk >= 1 and mAtk >= 1 and kWalk >= 1, string.format(
	'对照族没被这批新图打回 0 帧（乡兵 %d/%d，拳师 %d）', mWalk, mAtk, kWalk))

-- @2x 清晰度账：artSpriteFromPath 优先 @2x，缺 @2x 只退清晰度、不致命，但必须记账
local stems = {
	'villager_archer_01', 'villager_archer_walk_01', 'villager_archer_walk_02',
	'villager_archer_walk_03', 'villager_archer_walk_04', 'villager_archer_walk_05',
	'villager_archer_walk_06', 'villager_archer_attack_01', 'villager_archer_attack_02',
}
local no2x = {}
for i = 1, #stems do
	local hi = Path(projectRoot, 'assets/sprites/villagers/' .. stems[i] .. '@2x.png')
	if not Content:exist(hi) then no2x[#no2x + 1] = stems[i] end
end
check(#no2x == 0, string.format(
	'弓手 %d 张帧都配了 @2x 高清图（缺 @2x 的 %d 张：%s）',
	#stems, #no2x, table.concat(no2x, ' ')))
flush('stageA-frameres')

--------------------------------------------------------------------------
-- B. 弓手真的出图（隔离实例 + 驱帧 + 分支裁决）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== B. 弓手出图与分支裁决 ==='
gs:reset()
VL.clearWallPosts()
local arch = mkVillager(1000, 'ARCHER')
local tIdle, vIdle = spriteStats(arch.artNode)
check(tIdle > 0, string.format(
	'驱帧后弓手挂点下有帧精灵：idle 态 %d 张（其中可见 %d 张）—— 帧精灵是 tickAnim 建的，'
		.. '不驱帧就是 0 张，那是探针没搭台', tIdle, vIdle))
check(vIdle == 1, string.format(
	'idle 态恰好 1 张可见（artAnimInto 建全部帧、只点亮当前那张），实测 %d 张', vIdle))
check(arch.artNode.visible == true, string.format(
	'弓手美术挂点 visible == true（实测 %s）—— !hasArt 分支走 artHide 时这里是 false',
	tostring(arch.artNode.visible)))
check(tostring(arch.artNode.tag) == 'anim|villager_ARCHER|villager_archer|1', string.format(
	'挂点 tag = %s（前缀与帧数都写进 tag ⇒ 走的是 base 站立帧，不是回退链的下一级）',
	tostring(arch.artNode.tag)))

-- hasArt 表达式在探针侧原样重算：与 Villager.refreshVisual 里的判定同一套操作数
local hasArtRecomputed = AS.artReady('villager_ARCHER')
	or AS.artAnimCount('villager_ARCHER', 'villager_archer') > 0
check(hasArtRecomputed == true, string.format(
	'refreshVisual 的 hasArt 判定重算 = %s（artReady %s || base 帧数 %d > 0）⇒ !hasArt 方块分支整个跳过',
	tostring(hasArtRecomputed), tostring(AS.artReady('villager_ARCHER')), nBase))

-- 控制组：证明「artNode.visible + 帧精灵张数」这两条信号真的能分辨两个分支
local ctrlHolder = Node()
world:addChild(ctrlHolder)
AS.artHide(ctrlHolder)
local ct = spriteStats(ctrlHolder)
check(ct == 0 and ctrlHolder.visible == false, string.format(
	'控制组：artHide 之后挂点下 %d 张精灵、visible = %s —— 这就是「无素材走方块分支」的可读形状，'
		.. '弓手的稳态与它相反，所以裁决信号有效', ct, tostring(ctrlHolder.visible)))

-- 换态：走路 / 出手各驱一帧，量前缀与帧数
arch.x = arch.x + 40
arch:tickAnim(0.016)
local tWalk, vWalk = spriteStats(arch.artNode)
check(tWalk == nWalk and vWalk == 1, string.format(
	'移动后走 walk 前缀：建 %d 张、点亮 %d 张（应等于 A 段探到的 %d 帧）', tWalk, vWalk, nWalk))
check(tostring(arch.artNode.tag) == 'anim|villager_ARCHER|villager_archer_walk|' .. tostring(nWalk),
	string.format('walk 态挂点 tag = %s（前缀真的是 _walk，不是静默退级）', tostring(arch.artNode.tag)))
arch.attackTimer = 0.2
arch:tickAnim(0.016)
local tAtk, vAtk = spriteStats(arch.artNode)
check(tAtk == nAtk and vAtk == 1, string.format(
	'出手态建 %d 张、点亮 %d 张（attack 前缀 %d 帧 ⇒ 出手用的是自己的帧，没退到走路帧）',
	tAtk, vAtk, nAtk))
check(tostring(arch.artNode.tag) == 'anim|villager_ARCHER|villager_archer_attack|' .. tostring(nAtk),
	string.format('attack 态挂点 tag = %s', tostring(arch.artNode.tag)))
-- 转身：弓手没有 NATIVE_FACE 条目，朝左时挂点整体镜像
arch.facing = -1
arch:tickAnim(0.016)
check(arch.artNode.scaleX == -1, string.format(
	'朝左时挂点 scaleX = %s（弓手不在 NATIVE_FACE 名单里 ⇒ 翻 -1 就是正解）',
	tostring(arch.artNode.scaleX)))
flush('stageB-outart')

--------------------------------------------------------------------------
-- C. 尺寸与头顶/脚底对账（同一 lift：弓手 vs 乡兵 vs 拳师）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== C. 几何对账（离地 ' .. tostring(walk.lift) .. ' 的步道面）==='
-- 引擎按 fitOf 反推：画布显示高 = h / (1 - padTop - padBottom)，宽 = 高 × 纹理宽高比；
-- 锚点 ay = padBottom（没写 ay 时），所以脚底在挂点原点下方 ay*boxH，
-- 「假定内容顶」= node.y + boxH * (1 - padTop - ay)。
local function personBox(id, spr, nodeY)
	local spec = ART[id]
	local h, w = spr.height, spr.width
	local ay = spr.anchor.y
	local pt = spec.padTop or 0
	local pb = spec.padBottom or 0
	return {
		id = id, w = w, h = h, ay = ay, padTop = pt, padBottom = pb,
		foot = nodeY - ay * h,
		boxTop = nodeY + (1 - ay) * h,
		contentTop = nodeY + h * (1 - pt - ay),
		-- 内容高（引擎假定值）：应当正好等于 spec.h
		contentH = h * (1 - pt - pb),
	}
end

gs:reset()
VL.clearWallPosts()
local aWall = mkVillager(0, 'ARCHER')
aWall:boardWall(0)
local mWall = mkVillager(0, 'MILITIA')
mWall:boardWall(1)
local kWall = mkVillager(0, 'KUNG_FU')
kWall:boardWall(2)
check(near(aWall.node.y, WALL_Y) and near(mWall.node.y, WALL_Y) and near(kWall.node.y, WALL_Y),
	string.format('三人同上一个 lift：node.y 实测 %g / %g / %g（期望 %g = GROUND_Y %g + lift %d）',
		aWall.node.y, mWall.node.y, kWall.node.y, WALL_Y, GY, walk.lift))

aWall.attackTimer = 0
aWall:tickAnim(0.016)
mWall:tickAnim(0.016)
kWall:tickAnim(0.016)
local _, _, aSpr = spriteStats(aWall.artNode)
local _, _, mSpr = spriteStats(mWall.artNode)
local _, _, kSpr = spriteStats(kWall.artNode)
check(aSpr ~= nil and mSpr ~= nil and kSpr ~= nil,
	'三人挂点下都取到可见帧精灵（弓手 / 乡兵 / 拳师）')

local A = personBox('villager_ARCHER', aSpr, aWall.node.y)
local M = personBox('villager_MILITIA', mSpr, mWall.node.y)
local K = personBox('villager_KUNG_FU', kSpr, kWall.node.y)
info(string.format('画布 box：弓手 %s×%s｜乡兵 %s×%s｜拳师 %s×%s',
	f2(A.w), f2(A.h), f2(M.w), f2(M.h), f2(K.w), f2(K.h)))
info(string.format('脚底世界 y：弓手 %s｜乡兵 %s｜拳师 %s（女墙顶沿实测 354）',
	f2(A.foot), f2(M.foot), f2(K.foot)))
info(string.format('画布顶世界 y：弓手 %s｜乡兵 %s｜拳师 %s',
	f2(A.boxTop), f2(M.boxTop), f2(K.boxTop)))
info(string.format('假定内容顶世界 y：弓手 %s｜乡兵 %s｜拳师 %s',
	f2(A.contentTop), f2(M.contentTop), f2(K.contentTop)))

-- 配置 ↔ 渲染对账：画布高必须等于 h/(1-padTop-padBottom)，宽必须等于高 × 128/192
local expAH = 50 / (1 - 0.036 - 0.031)
local expAW = expAH * (128 / 192)
check(nearTol(A.h, expAH, 0.05) and nearTol(A.w, expAW, 0.05), string.format(
	'弓手渲染尺寸与注册表对账：实测 %s×%s，配置反推 %s×%s（h 50 / padTop 0.036 / padBottom 0.031 / 画布 128×192）',
	f2(A.w), f2(A.h), f2(expAW), f2(expAH)))
local designSize = AS.artSize('villager_ARCHER')
check(designSize ~= nil and nearTol(A.h, designSize.height, 0.02)
	and nearTol(A.w, designSize.width, 0.02), string.format(
	'帧精灵实测 = artSize() 设计尺寸 %s×%s（两张账一致 ⇒ 不是 frameScale 偷偷放大了）',
	f2(designSize and designSize.width or 0), f2(designSize and designSize.height or 0)))

-- 「弓手被缩得比同僚矮」这条指控：拿乡兵当基准量 dw/dh
local dhAM, dwAM = A.h - M.h, A.w - M.w
check(math.abs(dhAM) <= 0.5 and math.abs(dwAM) <= 0.5, string.format(
	'弓手 vs 乡兵画布 box：dh %s / dw %s（基准乡兵 %s×%s）—— 弓手没有被缩矮，也没有虚胖',
	f2(dhAM), f2(dwAM), f2(M.w), f2(M.h)))
-- 头顶与脚底：同一 lift 下必须齐平
check(math.abs(A.contentTop - M.contentTop) <= 0.05, string.format(
	'弓手 vs 乡兵「假定内容顶」世界 y：%s vs %s（差 %s）⇒ 注册表假定的头高齐平',
	f2(A.contentTop), f2(M.contentTop), f2(A.contentTop - M.contentTop)))
check(math.abs(A.foot - M.foot) <= 0.05, string.format(
	'弓手 vs 乡兵脚底世界 y：%s vs %s（差 %s）⇒ 两人的脚都钉在步道面上',
	f2(A.foot), f2(M.foot), f2(A.foot - M.foot)))
check(math.abs(A.boxTop - M.boxTop) <= 0.5, string.format(
	'弓手画布顶 %s 只比乡兵 %s 高 %s ⇒「弓尖顶到别人头上」不成立（同一垛口间距 358，本来也不同列）',
	f2(A.boxTop), f2(M.boxTop), f2(A.boxTop - M.boxTop)))
-- 内容高必须正好等于 spec.h（padTop/padBottom 的定义就是「把这段空白剔掉」）
check(nearTol(A.contentH, 50, 0.05) and nearTol(M.contentH, 50, 0.05)
	and nearTol(K.contentH, 50, 0.05), string.format(
	'三族「引擎假定的内容高」都 = spec.h 50：%s / %s / %s ⇒ pad 表自洽，人高基准没破',
	f2(A.contentH), f2(M.contentH), f2(K.contentH)))
-- 拳师是这套表里唯一的离群值：同一张 128×192 画布，padTop 却是乡兵的 10 倍
check(K.h > M.h * 1.3, string.format(
	'拳师画布高 %s 比乡兵 %s 大 %s%%（padTop 0.318 vs 0.031）—— 它靠的是「图里只占 125px」这条几何事实，'
		.. 'FrameScale 里 kung_fu_walk 0.694 = 125/180 同源佐证；弓手 0.036 与乡兵 0.031 同量级，不需要动',
	f2(K.h), f2(M.h), f2((K.h / M.h - 1) * 100)))

-- 换态体积跳变：同一族逐态对账 dw/dh（最隐蔽的几何割裂）
local function stateBox(v, setup)
	setup(v)
	v:tickAnim(0.016)
	local total, vis, spr = spriteStats(v.artNode)
	return total, vis, spr
end
local _, _, aIdleSpr = stateBox(aWall, function(v) v.attackTimer = 0 end)
local _, _, aWalkSpr = stateBox(aWall, function(v) v.attackTimer = 0; v.x = v.x + 30 end)
local _, _, aAtkSpr = stateBox(aWall, function(v) v.attackTimer = 0.2 end)
check(aIdleSpr ~= nil and aWalkSpr ~= nil and aAtkSpr ~= nil,
	'弓手三态都取到可见帧精灵（idle / walk / attack）')
check(nearTol(aWalkSpr.height, aIdleSpr.height, 0.05)
	and nearTol(aWalkSpr.width, aIdleSpr.width, 0.05), string.format(
	'弓手 idle→walk 无体积跳变：dh %s / dw %s（%s×%s → %s×%s）',
	f2(aWalkSpr.height - aIdleSpr.height), f2(aWalkSpr.width - aIdleSpr.width),
	f2(aIdleSpr.width), f2(aIdleSpr.height), f2(aWalkSpr.width), f2(aWalkSpr.height)))
check(nearTol(aAtkSpr.height, aIdleSpr.height, 0.05)
	and nearTol(aAtkSpr.width, aIdleSpr.width, 0.05), string.format(
	'弓手 idle→attack 无体积跳变：dh %s / dw %s（乡兵 attack 靠 FrameScale 1.579/1.714 才不跳，'
		.. '弓手表里没条目 ⇒ 只能靠画布本身一致）',
	f2(aAtkSpr.height - aIdleSpr.height), f2(aAtkSpr.width - aIdleSpr.width)))
-- 同态内多帧之间也必须同尺寸，否则轮播一眼看得出「一高一低」
local wTotal, _, _, minW, maxW, minH, maxH = spriteStats(aWall.artNode)
check(wTotal >= 1 and nearTol(maxW - minW, 0, 0.02) and nearTol(maxH - minH, 0, 0.02), string.format(
	'当前态挂点下 %d 张帧的宽高极差：dw %s / dh %s（0 = 帧间不跳）',
	wTotal, f2(maxW - minW), f2(maxH - minH)))

-- FRAME_SCALE 出账情况（只记事实，不当成「已对齐」的证据）
local fsArcher, fsMilitia = 0, 0
for k in pairs(FR.FRAME_SCALE) do
	if k:find('archer', 1, false) ~= nil then fsArcher = fsArcher + 1 end
	if k:find('militia', 1, false) ~= nil then fsMilitia = fsMilitia + 1 end
end
check(fsArcher == 0, string.format(
	'特征：FRAME_SCALE 里 archer 条目 %d 条（乡兵 %d 条）⇒ 0 条有两种可能：弓手帧本来就齐高，'
		.. '或生成器没为新图重出账。box 已实测一致，但「图内真实人高」只能跑 '
		.. 'tools/gen_frame_scale.py --report 复核 —— 这条 PASS 不等于对齐', fsArcher, fsMilitia))

-- 女墙压脚：弓手脚底离地 234.3，女墙顶沿实测 354 ⇒ 脚在女墙之下 15.7 单位
check(A.foot < 354 and A.foot > 354 - 40, string.format(
	'弓手脚底世界 y %s 落在女墙顶沿 354 之下 %s 单位（值域 (314, 354)）—— 数值上「女墙压得住脚」，'
		.. '但「压得自不自然」只有人眼能判', f2(A.foot), f2(354 - A.foot)))
flush('stageC-geometry')

--------------------------------------------------------------------------
-- D. tool_bow：表里有映射 ≠ 挂上了节点
--------------------------------------------------------------------------
lines[#lines + 1] = '=== D. tool_bow 接线语义 ==='
local bowSpec = ART['tool_bow']
check(bowSpec ~= nil and bowSpec.h == 26 and bowSpec.padTop == 0.042
	and bowSpec.padBottom == 0.042, string.format(
	'ART.tool_bow = h %s / padTop %s / padBottom %s',
	tostring(bowSpec and bowSpec.h), tostring(bowSpec and bowSpec.padTop),
	tostring(bowSpec and bowSpec.padBottom)))
check(AS.artReady('tool_bow') == true, "artReady('tool_bow') == true（48×48 主稿真能加载）")
local bowSize = AS.artSize('tool_bow')
local expBowH = 26 / (1 - 0.042 - 0.042)
check(bowSize ~= nil and nearTol(bowSize.height, expBowH, 0.05)
	and nearTol(bowSize.width, expBowH, 0.05), string.format(
	'tool_bow 设计尺寸 %s×%s = 26/(1-0.084) %s（48×48 画布 ⇒ 宽高相等）',
	f2(bowSize and bowSize.width or 0), f2(bowSize and bowSize.height or 0), f2(expBowH)))
-- 复刻 GameScene.spawnTool 的取用方式（artAt 到 GROUND_Y 的掉落物节点）
local dropNode = Node()
dropNode.x = 1500
dropNode.y = GY
world:addChild(dropNode)
local dropSpr = AS.artAt(dropNode, 'tool_bow', 0, 0)
check(dropSpr ~= nil, 'artAt(节点, tool_bow) 真的造出了精灵（掉落物路径不是只写在表里）')
check(dropSpr ~= nil and dropSpr.visible == true
	and nearTol(dropSpr.height, expBowH, 0.05), string.format(
	'掉落物上的弓：visible %s / 实测 %s×%s（与配置 h 26 反推的 %s 对账）',
	tostring(dropSpr ~= nil and dropSpr.visible), f2(dropSpr ~= nil and dropSpr.width or 0),
	f2(dropSpr ~= nil and dropSpr.height or 0), f2(expBowH)))
-- 弓手身上到底有没有挂这张弓：整棵子树里找静态单帧（tag=='art'）
local archStatics = countStaticArtUnder(arch.node)
info('弓手实体子节点 tag：' .. childTags(arch.node) .. '（挂点下是 f1..fN 帧精灵）')
check(archStatics == 0, string.format(
	'弓手子树里静态单帧（tag=art）%d 个 ⇒ **手上没有单独挂 tool_bow**：src/ 里 TOOL_ART 的唯一消费者是 '
		.. 'GameScene.ts:821 spawnTool（工具掉落物），角色手里的弓是画在 128×192 主稿里的。'
		.. '这不是缺图，是语义不同 —— 要不要「手上一张独立弓」属于新机制，交主控定', archStatics))
flush('stageD-tool')

--------------------------------------------------------------------------
-- E. 气劲波改用真图（不再画程序化月牙）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== E. 气劲波用真图 ==='
check(AS.artReady('fx_qi_wave') == true, "artReady('fx_qi_wave') == true（68×92 主稿真能加载）")
local waveSize = AS.artSize('fx_qi_wave')
check(waveSize ~= nil and nearTol(waveSize.width, wave.width, 0.02)
	and nearTol(waveSize.height, wave.height, 0.02), string.format(
	'气劲波设计尺寸 %s×%s 与 QI_WAVE.width %d / height %d 对账（ART 只给 w 34 ⇒ 高按 68×92 宽高比推 %s）',
	f2(waveSize and waveSize.width or 0), f2(waveSize and waveSize.height or 0),
	wave.width, wave.height, f2(waveSize and waveSize.height or 0)))

gs:reset()
local master = mkVillager(1000, 'KUNG_FU')
master.waveTimer = 0
master.attackTimer = 0
local foe = mkEnemy(1200)
local wCtx = mkCtx({ foe }, 'NIGHT')
master:updateCombat(0.016, wCtx)
check(#master.waves == 1, '拳长之外、波程之内 → 腾出一道波，waves = ' .. tostring(#master.waves))
local w1 = master.waves[1]
check(w1 ~= nil and w1.art ~= nil, string.format(
	'这道波带的是**贴图精灵**（art %s）—— nil 就是还在走 waveDraw 程序化月牙',
	tostring(w1 ~= nil and w1.art ~= nil)))
local wart = w1.art
check(wart ~= nil and wart.visible == true, '波精灵 visible == true')
check(wart ~= nil and nearTol(wart.width, wave.width, 0.05)
	and nearTol(wart.height, wave.height, 0.05), string.format(
	'波精灵实测 %s×%s（配置 %d×%d，容差 0.05）⇒ 真图按竖月牙的宽高比显示，没被拉方',
	f2(wart ~= nil and wart.width or 0), f2(wart ~= nil and wart.height or 0),
	wave.width, wave.height))
check(wart ~= nil and nearTol(wart.anchor.y, 0.5, 0.001), string.format(
	'波精灵 anchor.y = %s（ART.fx_qi_wave 的 ay 0.5 ⇒ 竖直居中，落位才按中心算）',
	f2(wart ~= nil and wart.anchor.y or 0)))
check(wart ~= nil and nearTol(wart.y, wave.mouthY, 0.01), string.format(
	'波出手点的局部 y = %s = QI_WAVE.mouthY %d（胸口高度，与弓手出手点同档）',
	f2(wart ~= nil and wart.y or 0), wave.mouthY))
local op0 = wart ~= nil and wart.opacity or 0
check(op0 > 0 and op0 <= 1.0, string.format(
	'波起始不透明度 %s 落在 (0, 1] 值域内 —— Node.opacity 不是 Color 的 0~255（历史坑）', f2(op0)))

-- 半程：opacity 已在降、x 已被 art 分支推到 localX（证明是精灵在动，不是 DrawNode 在画月牙）
for _ = 1, 9 do master:tickWaves(0.05, wCtx) end
local life0 = w1.life
local expectFade = math.max(0, 1 - 0.45 / life0)
check(#master.waves == 1, '半程后波还在（没提前散掉）')
local op1 = wart.opacity
check(op1 > 0 and op1 < 1.0 and op1 < op0, string.format(
	'半程不透明度已降：%s → %s（期望 ≈ %s，按 1 - 0.45/life %s）⇒ 真在淡出，不是卡满值',
	f2(op0), f2(op1), f2(expectFade), f2(life0)))
check(nearTol(op1, expectFade, 0.06), string.format(
	'淡出量与配置对账：实测 %s vs 反推 %s（容差 0.06）', f2(op1), f2(expectFade)))
check(nearTol(wart.x, w1.x - master.node.x, 0.05), string.format(
	'波精灵每帧被 art 分支推到 localX：实测 x %s vs w.x %s - node.x %s（差 %s）'
		.. ' ⇒ 位移走的是精灵，不是程序化月牙',
	f2(wart.x), f2(w1.x), f2(master.node.x), f2(wart.x - (w1.x - master.node.x))))
check(nearTol(wart.y, wave.mouthY, 0.01),
	'推进中 y 仍钉在出手高 ' .. tostring(wave.mouthY) .. '（波不上下飘）')
check(wart.parent ~= nil, '波挂在武师实体节点下（parent 非空）')

-- 朝左的那一道：dir < 0 时 scaleX 取负，波不能倒着推
local foeL = mkEnemy(800)
master.waveTimer = 0
master.attackTimer = 0
master:updateCombat(0.016, mkCtx({ foeL }, 'NIGHT'))
local wl = master.waves[#master.waves]
check(wl ~= nil and wl.art ~= nil and wl.dir == -1, string.format(
	'敌在左侧 → 新波 dir = %s 且带贴图 art %s',
	tostring(wl ~= nil and wl.dir or 0), tostring(wl ~= nil and wl.art ~= nil)))
check(wl ~= nil and wl.art ~= nil and wl.art.scaleX < 0, string.format(
	'左向波的精灵 scaleX = %s（< 0 ⇒ 月牙被翻过来推，不是拿背面推）',
	f2(wl ~= nil and wl.art ~= nil and wl.art.scaleX or 0)))

-- 散波回收：飞满射程后 art 必须 removeFromParent，否则精灵留在身上越积越多
local guard = 0
local beforeDrop = #master.waves
while #master.waves > 0 and guard < 80 do
	master:tickWaves(0.05, wCtx)
	guard = guard + 1
end
check(#master.waves == 0, string.format(
	'波按射程/寿元散尽（%d 道 → 0 道，%d 次 tick）', beforeDrop, guard))
check(wart.parent == nil, '散波后第一道波的精灵 parent 已空（removeFromParent 生效，不泄漏在身上）')
check(wl ~= nil and wl.art ~= nil and wl.art.parent == nil,
	'第二道（左向）波的精灵同样回收干净')
flush('stageE-qiwave')

--------------------------------------------------------------------------
-- F. 隐藏→重现（artHide 吞 tag 的全局陷阱）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== F. 隐藏→重现 ==='
local h1 = Node()
world:addChild(h1)
local s1 = AS.artInto(h1, 'villager_ARCHER')
local tagBefore = tostring(h1.tag)
check(s1 ~= nil and h1:getChildByTag('art') ~= nil, string.format(
	'静态挂点首次 artInto：返回 %s / getChildByTag(art) %s',
	tostring(s1 ~= nil), tostring(h1:getChildByTag('art') ~= nil)))
AS.artHide(h1)
local tagAfterHide = tostring(h1.tag)
check(h1:getChildByTag('art') == nil,
	'artHide 之后 getChildByTag(art) == nil（removeAllChildren 是真的生效了）')
check(tagAfterHide == 'villager_ARCHER', string.format(
	'特征定罪：artHide 里 `holder.tag = \'\'` 被引擎吞 —— 首次 tag %s、hide 后仍是 %s。'
		.. '所以「复用判据」只看 tag 必然假绿，必须看 getChildByTag', tagBefore, tagAfterHide))
local s2 = AS.artInto(h1, 'villager_ARCHER')
check(s2 ~= nil and h1:getChildByTag('art') ~= nil and h1.visible == true, string.format(
	'同 id 隐藏→重现：artInto 返回 %s / 子精灵 %s / visible %s ⇒ 现有的 `|| existing === undefined` '
		.. '判据真的把它救回来了（不是静默返回 nil 退成色块）',
	tostring(s2 ~= nil), tostring(h1:getChildByTag('art') ~= nil), tostring(h1.visible)))

-- 动画挂点的同一陷阱：artAnimInto 的判据只有 `holder.tag !== tag`，没有 existing 兜底
local h2 = Node()
world:addChild(h2)
local a1 = AS.artAnimInto(h2, 'villager_ARCHER', 'villager_archer_walk', 1)
check(a1 ~= nil and h2:getChildByTag('f1') ~= nil, string.format(
	'动画挂点首次建帧：返回 %s / f1 %s（%d 张帧）',
	tostring(a1 ~= nil), tostring(h2:getChildByTag('f1') ~= nil), nWalk))
AS.artHide(h2)
-- 特征定罪：artHide 里 `holder.tag = ''` 被引擎吞 ⇒ tag 仍留着旧值，这正是「只看 tag」会漏的原因
local animTagAfterHide = tostring(h2.tag)
check(h2:getChildByTag('f1') == nil and animTagAfterHide:match('^anim|villager_ARCHER') ~= nil,
	string.format('特征：artHide 后 f1 已没了（removeAllChildren 生效）而 tag 仍是 %s（清空 tag 的那句被引擎吞）⇒ 判据只看 tag 必然漏', animTagAfterHide))
-- 主控已在 Assets.ts 补上 existing 兜底（`n > 0 && getChildByTag('f1') === undefined` 也判脏），
-- 所以这条从「潜在缺口豁免」翻转成**硬断言**：动画挂点的隐藏→重现必须真自愈。
local a2 = AS.artAnimInto(h2, 'villager_ARCHER', 'villager_archer_walk', 1)
local t2, v2 = spriteStats(h2)
check(a2 ~= nil and h2.visible == true and t2 == nWalk and v2 == 1, string.format(
	'动画挂点 artHide→重现：返回 %s / visible %s / 帧精灵 %d 张（注册表 %d 张）/ 可见 %d 张 ⇒ artAnimInto 的 existing 兜底生效，不再默默退成色块',
	tostring(a2 ~= nil), tostring(h2.visible), t2, nWalk, v2))

-- 挂点 tag 形如 `anim|villager_ARCHER|villager_archer_walk|6`：拆出前缀与帧数，断言就「状态无关」——
-- 不管这一帧恰好是 idle(1 帧) 还是 walk(6 帧)，都拿注册表对账，而不是拿上一次的张数写死。
-- ⚠ 上一版就是拿 idle 的 1 去比「再上墙时」的 walk 6 ⇒ 假 FAIL（探针期望值写死，不是游戏 bug）。
local function aliveAt(v, label)
	local total, vis, spr = spriteStats(v.artNode)
	local prefix, n = tostring(v.artNode.tag):match('^anim|villager_ARCHER|(.+)|(%d+)$')
	local cfgN = prefix ~= nil and AS.artAnimCount('villager_ARCHER', prefix) or 0
	check(prefix ~= nil and n ~= nil and tonumber(n) == cfgN and total == cfgN
		and vis == 1 and spr ~= nil and v.artNode.visible == true, string.format(
		'%s：挂点前缀 %s / tag 帧数 %s / 注册表帧数 %d / 挂点下 %d 张 / 点亮 %d 张 / '
			.. '可见精灵 %s / 挂点 visible %s ⇒ 走的是精灵分支（退成色块的形状是 0 张 + visible false）',
		label, tostring(prefix), tostring(n), cfgN, total, vis, tostring(spr ~= nil),
		tostring(v.artNode.visible)))
	return cfgN
end

-- 弓手的真实往返：上墙 → 下墙 → 再上墙，帧精灵必须真的在
gs:reset()
VL.clearWallPosts()
local rider = mkVillager(0, 'ARCHER')
rider:update(0.016, mkCtx({}, 'NIGHT'))
check(rider.onWall == true and near(rider.node.y, WALL_Y), string.format(
	'夜晚上墙：onWall %s / node.y %g（期望步道面 %g）', tostring(rider.onWall), rider.node.y, WALL_Y))
aliveAt(rider, '首次上墙后')
rider:update(0.016, mkCtx({}, 'DAY'))
check(rider.onWall == false and near(rider.node.y, GY), string.format(
	'天亮下墙：onWall %s / node.y %g = GROUND_Y %g', tostring(rider.onWall), rider.node.y, GY))
aliveAt(rider, '下墙后（refreshVisual 对 hasArt 角色不碰挂点，帧精灵该原样在）')
rider:update(0.016, mkCtx({}, 'NIGHT'))
check(rider.onWall == true and near(rider.node.y, WALL_Y),
	string.format('再上墙：onWall %s / node.y %g（回到步道面 %g，不留幽灵抬高）',
		tostring(rider.onWall), rider.node.y, WALL_Y))
aliveAt(rider, '再上墙后（隐藏→重现路径）')
check(#rider.node.children == 5, string.format(
	'往返后实体子节点数仍是 %d（bodyDraw/artNode/projDraw/waveDraw/roleLabel）⇒ 每次上墙不新建精灵',
	#rider.node.children))
flush('stageF-hide')

--------------------------------------------------------------------------
-- G. 弓手闪白走精灵级 additive（!hasArt 兜底对它已失效）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== G. 弓手闪白 = 精灵级 additive ==='
gs:reset()
VL.clearWallPosts()
local lit = mkVillager(1000, 'ARCHER')
local lt0, lv0, ls0 = spriteStats(lit.artNode)
check(ls0 ~= nil and lt0 > 0, '闪白前先驱帧：弓手挂点下 ' .. tostring(lt0) .. ' 张（可见 '
	.. tostring(lv0) .. ' 张）—— 没搭台就会拿到 0 张')
local hp0 = lit.hp
lit:takeDamage(10)
check(lit.hp == hp0 - 10, '弓手扣血照旧 ' .. tostring(hp0) .. ' → ' .. tostring(lit.hp))
check(lit.flash.active == true, '弓手受击后闪白在播（active）')
check(lit.flash.flashingSprites == 1, string.format(
	'弓手闪白点亮 %d 张帧精灵（应为 1：只闪当前可见那张，不污染其它帧）—— 这批图到货前这里是 0，'
		.. '因为 !hasArt 角色没有精灵可闪', lit.flash.flashingSprites))
check(lit.flash.draw == nil, '闪白没有独立 DrawNode 层（用户否掉的白框形态已退场）')
local litR = 0
AS.artEachSprite(lit.artNode, function(s)
	if s.color.r == fx.hitFlashRgb[1] then litR = litR + 1 end
end)
check(ls0 ~= nil and ls0.color.r == fx.hitFlashRgb[1] and litR == 1, string.format(
	'普白色落在精灵自身调色上：当前帧 r = %d，配置 hitFlashRgb[1] = %d，染成该色的帧 %d 张（应 1）',
	ls0 ~= nil and ls0.color.r or -1, fx.hitFlashRgb[1], litR))
-- 半程：硬闪不做淡出（叠加混合下降到 0 = 人消失一下）
lit.flash:tick(fx.hitFlashSeconds * 0.5)
check(lit.flash.active == true and lit.flash.remain > 0
	and lit.flash.remain < fx.hitFlashSeconds, string.format(
	'半程仍在闪：remain %s 落在 (0, %s)（硬闪一小戛，不做淡出）',
	f2(lit.flash.remain), f2(fx.hitFlashSeconds)))
check(lit.flash.flashingSprites == 1, '半程仍只点亮 1 张（没随帧轮播累积）')
-- 格挡分色：钢青 144 必须落在精灵上，且不波及不可见的帧
lit.flash:play(fx.hitFlashSeconds, true)
local _, _, pv = spriteStats(lit.artNode)
check(lit.flash.isParry == true, '格挡闪走钢青分支')
check(pv ~= nil and pv.color.r == fx.parryFlashRgb[1], string.format(
	'格挡钢青色落在精灵自身：实测 r = %d，配置 parryFlashRgb[1] = %d',
	pv ~= nil and pv.color.r or -1, fx.parryFlashRgb[1]))
local parryLit = 0
AS.artEachSprite(lit.artNode, function(s)
	if s.color.r == fx.parryFlashRgb[1] then parryLit = parryLit + 1 end
end)
check(parryLit == 1, string.format(
	'只有当前可见帧被染钢青，其余帧保持中性（否则轮播到它会无故发亮）：染色 %d 张', parryLit))
-- 归零：不残留叠加态、不残留闪色
lit.flash:tick(fx.hitFlashSeconds + 0.02)
check(lit.flash.active == false and lit.flash.flashingSprites == 0, string.format(
	'弓手闪白按时长归零：active %s / 叠加态 %d 张', tostring(lit.flash.active),
	lit.flash.flashingSprites))
local _, _, av = spriteStats(lit.artNode)
check(av ~= nil and av.color.r == 255, string.format(
	'归零后帧精灵调色还原成中性白：实测 r = %d', av ~= nil and av.color.r or -1))
-- 特征断言：blendFunc 的引用比较在本运行时不可用 ⇒ 禁止拿它当证据
local bfA = av ~= nil and av.blendFunc or nil
local bfB = av ~= nil and av.blendFunc or nil
check(bfA ~= nil and bfA ~= bfB,
	'特征：同一张精灵连读两次 blendFunc 也不相等 ⇒ 引用比较不可判定，闪白证据只能走 '
		.. 'flashingSprites / color.r')
flush('stageG-flash')

lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. tostring(fails))
flush('final')
print('ARCHERART PROBE fails=' .. tostring(fails))
