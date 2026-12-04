-- 城墙弓手的战位下调与巡逻寻敌（第二十一轮）回归探针（可持续复用）。
--
-- 用户原话：「然后弓箭手的位置稍微往下点，走在城墙的木头板子上，可以来回移动寻找怪物打」
-- 拆成两个可验证子目标：
--   1) 站位下调：WALL_WALK.lift 236 -> 177，脚底对齐城墙贴图里那条棕色木板带的顶边；
--   2) 巡逻寻敌：墙上不再钉死在垛口坐标，而是在战位左右 patrolHalfSpan 96 的箱子里来回走，
--      射程内有贼兵就立刻停下原地放箭；免疫近战、白天下墙、垛口名额、高地射程加成一样都不许破。
--
-- 「木头板子」是怎么量的（⚠ 可信度分级，别当像素实测读）：
--   GameScene 的城墙是纯贴图拼装（cityWallNode 上 artAt 平铺 lm_wall_end_w / lm_wall_segment
--   × N / lm_wall_end_e / lm_barbican_wall，base 全部落 GROUND_Y），y ≈ 330~354 区间零 drawRect
--   ⇒ 板面不是程序化画的，只可能烤在贴图里。引擎又没有像素回读（Dora.d.ts 里查不到 class Image
--   / getData / pixelData），所以板面位置只能靠视觉模型观测：b05_wall_segment.png 原生 640×250、
--   ART 规格 w:640 ⇒ 显示 1:1、显示高 250.0；观测到垂直分层自下而上 = 砖石墙主体（距底 0~58%）
--   → 棕色木板走道带（58%~70%）→ 齿状女墙（70%~96%），可踩面 = 木带**顶边**，距图底约 70%
--   （观测区间 68%~72%，b05_wall_end_w 落在同一区间 ⇒ 跨段踩面齐平）。
--   ⇒ 离地 250 × 0.70 = 175、世界 y = 279；观测带 = 离地 170~180（世界 274~284）。
--   ⚠ 第二次想按「八等分」换个框架复核的视觉请求**服务超时失败**，没有拿到独立第二意见，
--   所以下面 A 段把观测带写成**值域断言**，而不是拿 175 当唯一真值把探针写死。
--   lift = 177 = 板面 175 + 脚底与挂点原点的实测差 1.661（ay × h = 0.031 × 53.591；
--   改前对账：lift 236 ⇒ node.y 340、弓手脚底 338.339，差正好 1.661）。
--
-- 手法沿用本仓库已验证的约定（_probe_guardpost.lua / _probe_archerart.lua 的注释头，不重复踩）：
--   1) 文件作用域建台（创建 + addTo / addChild 全在顶层），本探针干脆不用 schedule，
--      直接在顶层驱帧 —— 避开「入口脚本的 schedule 回调里往 Director.entry 挂新节点」那条炸；
--   2) 隔离实例跑逻辑断言：类构造走 lualib.__TS__New、TS 的 public get 在 Lua 里是属性、
--      调 TS 方法用冒号、模块函数用点、帧精灵是 tickAnim 建的（造完先驱一帧再量几何）；
--   3) 隔离实例必须 world:addChild(v.node)，否则不被调度；
--   4) ctx 的回调必须多留一个 self 首参占位（function(____, ...)），否则参数整体错位一位假红；
--   5) 每 2~3 段落一次盘，终行 PASSED / FAILED n，轮询方要**等到终行**才算完。
--
-- 断言纪律：① 值域本身写进断言；② 实测数字进文案；③ 加「等于配置常量（容差）」把配置与渲染
--   对账；④ 巡逻/计时类加「半程已在动」；⑤ 每条「不该发生」配**独立搭台的新鲜对照组**
--   （第二十二轮铁证：复用已驱 60 帧的旧敌人会让它漂出攻击范围，把「索敌整个坏了」洗成假绿）。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GCM = require('src.config.GameConfig')
-- ⚠ require 回来的是**模块表**：配置对象在它下面的 .GameConfig 字段里，而 wallWalkPosts 是
--   挂在同一个模块表上的**模块级函数**（点调用）。指错一层不会当场崩，要到第一次索引才
--   「attempt to index a nil value」。
local GC = GCM.GameConfig
local GS = require('src.config.GameState')
local AS = require('src.config.Assets')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')
local lualib = require('lualib_bundle')

local gs = GS.GameState.instance
local ART = AS.ART
local GY = GC.GROUND_Y
local LM = GC.MAP_LANDMARKS
local walk = GC.WALL_WALK
local ARCH = GC.ROLES.ARCHER
local posts = GCM.wallWalkPosts()

-- 城墙几何：墙身图显示高（图元数据 640×250 + ART w:640 ⇒ 1:1）与观测到的木板带顶边
local WALL_IMG_H = 250
local DECK_Y = GY + WALL_IMG_H * 0.70
local DECK_LO = GY + WALL_IMG_H * 0.68
local DECK_HI = GY + WALL_IMG_H * 0.72
local OLD_LIFT = 236
local BODY_W = 22

local WALL_Y = GY + walk.lift
local MIN_X = posts[1]
local MAX_X = posts[#posts]
local HALF = walk.patrolHalfSpan
local WALL_RANGE = ARCH.attackRange * walk.rangeBonus
local GROUND_RANGE = ARCH.attackRange
local PATROL_SPEED = ARCH.moveSpeed * walk.patrolSpeedScale
local SPACING = (MAX_X - MIN_X) / (walk.postCount - 1)

-- ⚠ Content.searchPaths 是 Lua 表，索引起于 1：写 [0] 拿到 nil，Path(nil, …) 直接炸
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'wallpatrol.txt')

local lines = {}
local fails = 0
local total = 0

local function check(cond, msg)
	total = total + 1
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
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (asserts ' .. total .. ', fails so far ' .. fails .. ')'
	if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

-- ⚠ 本仓库的 Lua 静态检查按「声明形参个数」实参，默认值靠 `tol or 0.01` 兜不住 ⇒ 容差拆成具名函数
local function near(a, b)
	return math.abs(a - b) <= 0.01
end

local function nearTol(a, b, tol)
	return math.abs(a - b) <= tol
end

local function f2(x)
	return string.format('%.3f', x)
end

local function rnd(x)
	return math.floor(x + 0.5)
end

local world = Node()
world:addTo(Director.entry)

-- 满参声明 + 满参调用；帧精灵是 tickAnim 建的，所以造完先驱一帧
local function mkVillager(x, role)
	local v = lualib.__TS__New(VL.Villager, x, role)
	world:addChild(v.node)
	v:tickAnim(0.016)
	return v
end

local function mkEnemy(kind, x, side)
	local e = lualib.__TS__New(EN.Enemy, kind, x, side)
	world:addChild(e.node)
	e:tickAnim(0.016)
	return e
end

local function mkCtx(enemies, phase)
	return {
		phase = phase,
		dayTimer = 60,
		enemies = enemies,
		tools = {},
		projects = {},
		-- ⚠ Dora 把 TS 的**函数字段**转成带 self 的 Lua：调用点是冒号调用、定义点多吞一个首参
		--   ⇒ 手写 Lua 塞回调必须多留一个占位，否则参数整体错位一位（症状是「账面对了、通知累计 0」）
		playerInAura = function(____, _) return false end,
		onProduceResource = function(____, _, _, _) end,
		onRepairBuilding = function(____, _, _) end,
		onSaltGathered = function(____, _) end,
		onCargoDropped = function(____, _) end,
	}
end

-- TS 的垛口号是 0 基，Lua 数组是 1 基 ⇒ 换算只走这一个出口，别在各段手加 1
local function postX(i)
	return posts[i + 1]
end

-- 人物几何三件套：脚底 / 画布顶 / 假定内容顶（⚠ 不许拿 padTop 静态反推，一律读挂点上的真精灵）
local function footMetrics(v, styleId)
	local spr = nil
	AS.artEachSprite(v.artNode, function(s)
		if spr == nil and s.visible then spr = s end
	end)
	if spr == nil then
		return nil
	end
	local spec = ART[styleId]
	local pt = spec.padTop or 0
	local pb = spec.padBottom or 0
	local boxH = spr.height
	local ay = spr.anchor.y
	return {
		foot = v.node.y - ay * boxH,
		boxTop = v.node.y + (1 - ay) * boxH,
		contentTop = v.node.y + boxH * (1 - pt - ay),
		drop = ay * boxH,
		expectDrop = spec.h / (1 - pt - pb) * pb,
		specH = spec.h,
		h = boxH,
		w = spr.width,
		ay = ay,
		pt = pt,
		pb = pb,
	}
end

info(string.format('墙跨度 %d..%d，postCount %d ⇒ 间距 %s；lift %d ⇒ 步道 node.y %d；观测板面 %s（带 %s~%s）',
	MIN_X, MAX_X, walk.postCount, f2(SPACING), walk.lift, WALL_Y, f2(DECK_Y), f2(DECK_LO), f2(DECK_HI)))

--------------------------------------------------------------------------
-- A. 战位几何：脚底对齐木板面
--------------------------------------------------------------------------
lines[#lines + 1] = '=== A. 战位几何（脚底对齐木板带顶边）==='
gs:reset()
VL.clearWallPosts()
local aA = mkVillager(postX(0), 'ARCHER')
local aM = mkVillager(postX(1), 'MILITIA')
local aK = mkVillager(postX(2), 'KUNG_FU')
aA:boardWall(0)
aM:boardWall(1)
aK:boardWall(2)
aA.attackTimer = 0
aM.attackTimer = 0
aK.attackTimer = 0
aA:tickAnim(0.016)
aM:tickAnim(0.016)
aK:tickAnim(0.016)

check(near(aA.node.y, WALL_Y) and near(aM.node.y, WALL_Y) and near(aK.node.y, WALL_Y), string.format(
	'造台：三人同上一个 lift，node.y 实测 %s / %s / %s（期望 %g = GROUND_Y %g + lift %d）',
	f2(aA.node.y), f2(aM.node.y), f2(aK.node.y), WALL_Y, GY, walk.lift))
check(walk.lift > 0 and walk.lift <= WALL_IMG_H, string.format(
	'值域：lift %d 落在 (0, %d] 内（墙身图显示高 250，超过就是浮在女墙之上）', walk.lift, WALL_IMG_H))
check(walk.lift < OLD_LIFT, string.format(
	'⚠ 方向断言：lift %d 低于第十二轮的 %d ⇒ 人确实往下调了 %d 单位（用户那句「稍微往下点」）',
	walk.lift, OLD_LIFT, OLD_LIFT - walk.lift))

local mA = footMetrics(aA, 'villager_ARCHER')
local mM = footMetrics(aM, 'villager_MILITIA')
local mK = footMetrics(aK, 'villager_KUNG_FU')
check(mA ~= nil and mM ~= nil and mK ~= nil,
	'三人挂点下都取到可见帧精灵（弓手 / 乡兵 / 拳师）—— 量几何的前提是精灵真在')

if mA ~= nil then
	check(near(mA.foot, aA.node.y - mA.drop), string.format(
		'脚底公式对账：foot %s = node.y %s − ay %s × h %s（下沉量 %s）',
		f2(mA.foot), f2(aA.node.y), f2(mA.ay), f2(mA.h), f2(mA.drop)))
	check(nearTol(mA.drop, mA.expectDrop, 0.01), string.format(
		'配置 ↔ 渲染对账：脚底下沉实测 %s = ART.villager_ARCHER.h %d / (1 − padTop %s − padBottom %s) × padBottom 反推 %s',
		f2(mA.drop), mA.specH, f2(mA.pt), f2(mA.pb), f2(mA.expectDrop)))
	check(mA.foot >= DECK_LO and mA.foot <= DECK_HI, string.format(
		'⚠ 核心断言（观测带值域）：弓手脚底世界 y %s 落在木板带顶边的观测区间 [%s, %s] 内（中值 %s，偏差 %s）',
		f2(mA.foot), f2(DECK_LO), f2(DECK_HI), f2(DECK_Y), f2(mA.foot - DECK_Y)))
	check(nearTol(mA.foot, DECK_Y, 1.0), string.format(
		'对齐中值：脚底 %s 与板面顶边 %s 差 %s 单位（容差 1.0，人高 50 的 2%%）—— 踩在板上、没陷进板里',
		f2(mA.foot), f2(DECK_Y), f2(mA.foot - DECK_Y)))
	check(mA.foot > GY and mA.foot < GY + WALL_IMG_H, string.format(
		'值域：脚底 %s 在墙身图之内（离地 %s，图顶 %s）—— 既不悬空也不穿到地平线以下',
		f2(mA.foot), f2(mA.foot - GY), f2(GY + WALL_IMG_H)))
	check(mA.contentTop > GY and mA.contentTop < GY + WALL_IMG_H, string.format(
		'值域：头顶 %s（离地 %s）也在墙身图之内 ⇒ 人是站在垛口带里，不是穿出墙顶',
		f2(mA.contentTop), f2(mA.contentTop - GY)))
end

if mA ~= nil and mM ~= nil and mK ~= nil then
	check(math.abs(mA.foot - mM.foot) <= 0.05, string.format(
		'同僚对照：弓手脚底 %s vs 乡兵 %s（差 %s）⇒ 同一 lift 下两人的脚钉在同一条板面上',
		f2(mA.foot), f2(mM.foot), f2(mA.foot - mM.foot)))
	-- ⚠ 拳师不能拿「脚底齐平」当期望：它的 padTop 0.318 是乡兵的 10 倍 ⇒ 同一个 spec.h 50 反推出的
	--   画布高更大（h = 50 / (1 − pt − pb)），锚点 ay = padBottom 也就把脚底往下拽得更多。
	--   正确的对账是「脚底差必须等于两者下沉量之差」—— 注意符号：foot = node.y − drop，
	--   所以 mA.foot − mK.foot = mK.drop − mA.drop（下沉得多的人脚底更低）。上一版把符号写反了。
	check(nearTol(mA.foot - mK.foot, mK.drop - mA.drop, 0.01), string.format(
		'同僚对照（公式对账）：弓手脚底 %s vs 拳师 %s，差 %s = 下沉量之差 %s − %s',
		f2(mA.foot), f2(mK.foot), f2(mA.foot - mK.foot), f2(mK.drop), f2(mA.drop)))
	check(math.abs(mA.foot - mK.foot) <= 1.0, string.format(
		'同僚对照（值域）：弓手与拳师脚底差 %s ≤ 1.0 单位（人高 50 的 2%%）⇒ 站位下调没把某一族甩出板面',
		f2(mA.foot - mK.foot)))
	check(math.abs(mA.contentTop - mM.contentTop) <= 0.05, string.format(
		'同僚对照：假定内容顶 弓手 %s vs 乡兵 %s（差 %s）',
		f2(mA.contentTop), f2(mM.contentTop), f2(mA.contentTop - mM.contentTop)))
	check(math.abs(mA.boxTop - mM.boxTop) <= 0.5, string.format(
		'同僚对照：画布顶 弓手 %s vs 乡兵 %s（差 %s）⇒ 三件套齐平，站位下调没引入几何差',
		f2(mA.boxTop), f2(mM.boxTop), f2(mA.boxTop - mM.boxTop)))
end
flush('A')

--------------------------------------------------------------------------
-- B. 巡逻真的在动
--------------------------------------------------------------------------
lines[#lines + 1] = '=== B. 巡逻真的在动（无贼兵场）==='
gs:reset()
VL.clearWallPosts()
local pv = mkVillager(postX(2), 'ARCHER')
pv:boardWall(2)
local standB = pv.x
local emptyCtx = mkCtx({}, 'NIGHT')
local bFrames = 300
-- ⚠ 本仓库的 Lua 静态检查按**初始化值**推类型：`= 0` 推成 integer，往后赋 float 就报
--   「in assignment: got number, expected integer」⇒ 所有存偏离/路程的累加器一律 0.0 起。
local bMinX, bMaxX = pv.x, pv.x
local bFirstMove, bOutBox, bOutWall = 0, 0, 0
local bMaxDev = 0.0
local bWalkFrames, bFacingPos, bFacingNeg = 0, 0, 0
local bPathLen = 0.0
local bHalfMaxDev = 0.0
local bHalfFrame = math.floor(bFrames / 2)
for i = 1, bFrames do
	local prevX = pv.x
	pv:update(0.016, emptyCtx)
	bPathLen = bPathLen + math.abs(pv.x - prevX)
	if pv.x < bMinX then bMinX = pv.x end
	if pv.x > bMaxX then bMaxX = pv.x end
	local dev = math.abs(pv.x - standB)
	if dev > bMaxDev then bMaxDev = dev end
	if dev > 6 and bFirstMove == 0 then bFirstMove = i end
	-- 半程取样取「前半程的最大偏离」：单帧取样会刚好抽到她巡到端点折回战位的那一刻（假红）
	if i <= bHalfFrame and dev > bHalfMaxDev then bHalfMaxDev = dev end
	if dev > HALF + 0.01 then bOutBox = bOutBox + 1 end
	if pv.x < MIN_X - 0.01 or pv.x > MAX_X + 0.01 then bOutWall = bOutWall + 1 end
	if tostring(pv.artNode.tag):find('archer_walk', 1, true) ~= nil then bWalkFrames = bWalkFrames + 1 end
	if pv.facing > 0 then bFacingPos = bFacingPos + 1 else bFacingNeg = bFacingNeg + 1 end
end

check(near(standB, postX(2)) and pv.wallPostIdx == 2, string.format(
	'造台：boardWall(2) 后 x = %d（垛口 2 = %d）、wallPostIdx = %d', rnd(standB), postX(2), pv.wallPostIdx))
check(bMaxX - bMinX > 100, string.format(
	'⚠ 核心断言：300 帧内巡逻位移跨度 %s（%d..%d）—— 站桩的话跨度会是 0',
	f2(bMaxX - bMinX), rnd(bMinX), rnd(bMaxX)))
check(bOutBox == 0 and bMaxDev <= HALF, string.format(
	'始终在战位箱内：越界帧 %d，最大偏离战位 %s（半幅配置 %d）', bOutBox, f2(bMaxDev), HALF))
check(bOutWall == 0, string.format(
	'从未走出城墙：出墙帧 %d，实测 x 区间 %d..%d 落在墙跨度 %d..%d 内',
	bOutWall, rnd(bMinX), rnd(bMaxX), MIN_X, MAX_X))
check(bFirstMove > 0 and bFirstMove <= 30 and bHalfMaxDev > 20, string.format(
	'半程已在动：首次离开战位 6 单位是在第 %d 帧，前 %d 帧（半程）内最大偏离 %s ⇒ 真在巡，不是卡在某个值上',
	bFirstMove, bHalfFrame, f2(bHalfMaxDev)))
check(pv.onWall == true and pv.wallPostIdx == 2, string.format(
	'巡逻不丢战位归属：300 帧后 onWall %s / wallPostIdx %d', tostring(pv.onWall), pv.wallPostIdx))
check(bWalkFrames > 0, string.format(
	'走动时动画跟上：挂点 tag 里出现 walk 帧 %d 次（帧精灵是 tickAnim 建的，不是构造函数）', bWalkFrames))
check(bFacingPos > 0 and bFacingNeg > 0, string.format(
	'朝向真的翻过面：朝东 %d 帧 / 朝西 %d 帧（animPrevX 参与朝向判定）', bFacingPos, bFacingNeg))
check(nearTol(bPathLen / (bFrames * 0.016), PATROL_SPEED, PATROL_SPEED * 0.15), string.format(
	'速度对账：实测平均速率 %s = 路径长 %s / %g 秒，配置 patrolSpeedScale %g × 地面移速 %d = %d（容差 15%%）',
	f2(bPathLen / (bFrames * 0.016)), f2(bPathLen), bFrames * 0.016, walk.patrolSpeedScale,
	ARCH.moveSpeed, rnd(PATROL_SPEED)))
flush('B')

--------------------------------------------------------------------------
-- C. 有目标就停下打
--------------------------------------------------------------------------
lines[#lines + 1] = '=== C. 有目标就停下打 ==='
gs:reset()
VL.clearWallPosts()
local cA = mkVillager(postX(3), 'ARCHER')
cA:boardWall(3)
local cFoe = mkEnemy('SCOUT', postX(3) + 150, 'E')
local cCtx = mkCtx({ cFoe }, 'NIGHT')
local cStand = cA.x
-- ⚠ 造台距离必须在驱帧**之前**捕获：她的箭带 12 单位击退（ARROW_KNOCKBACK），
--   驱完 90 帧再读 |Δx| 会量到被推开后的 162，而不是造台时的 150（上一版就是这么糊的）
local cDist0 = math.abs(cFoe.x - cStand)
local cMaxDev = 0.0
local cPeakArrows = 0
for _ = 1, 90 do
	cA:update(0.016, cCtx)
	local dev = math.abs(cA.x - cStand)
	if dev > cMaxDev then cMaxDev = dev end
	local n = #cA.arrows
	if n > cPeakArrows then cPeakArrows = n end
end

check(cDist0 <= WALL_RANGE, string.format(
	'造台前提：驱帧前贼兵与弓手 |Δx| = %d ≤ 墙上射程 %s（180 × %g）—— 否则这条测不到「停下打」',
	rnd(cDist0), f2(WALL_RANGE), walk.rangeBonus))
check(cMaxDev <= 0.001, string.format(
	'⚠ 核心断言：有目标时 90 帧内 x 偏离战位最大 %s ⇒ 巡逻立刻停下、原地放箭', f2(cMaxDev)))
check(cA.attackCount >= 1 and cA.attackCount <= 3 and cPeakArrows > 0, string.format(
	'箭有产出：90 帧（%g 秒）放 %d 箭、飞行峰值 %d 支（射击间隔 %g 秒 ⇒ 该在 1~3 箭之间）',
	90 * 0.016, cA.attackCount, cPeakArrows, ARCH.attackInterval))
check(cA.x >= cStand - 1 and cA.x <= cStand + 1, string.format(
	'不许边退边射：x 既没退（≥ %s）也没扑上去（≤ %s），实测 %s —— 站着射才是墙上弓手的本职',
	f2(cStand - 1), f2(cStand + 1), f2(cA.x)))
check(cA.onWall == true and near(cA.node.y, WALL_Y), string.format(
	'仍在栈道上：onWall %s / node.y %s（期望 %g）', tostring(cA.onWall), f2(cA.node.y), WALL_Y))

-- 对照组（独立搭台、新鲜实例）：贼兵放在「巡到底也够不着」的距离，必须照旧巡逻且一箭不放。
-- 若没有这条，C 段的「停下」可能是「索敌整个坏了」的假绿。
gs:reset()
VL.clearWallPosts()
local ccA = mkVillager(postX(4), 'ARCHER')
ccA:boardWall(4)
local ccFoe = mkEnemy('SCOUT', postX(4) + 350, 'E')
local ccCtx = mkCtx({ ccFoe }, 'NIGHT')
local ccMinX, ccMaxX = ccA.x, ccA.x
for _ = 1, 90 do
	ccA:update(0.016, ccCtx)
	if ccA.x < ccMinX then ccMinX = ccA.x end
	if ccA.x > ccMaxX then ccMaxX = ccA.x end
end
check(350 - HALF > WALL_RANGE, string.format(
	'对照组造台：350 − 半幅 %d = %d 仍 > 墙上射程 %s ⇒ 巡到端点也够不着（差 %s）',
	HALF, 350 - HALF, f2(WALL_RANGE), f2(350 - HALF - WALL_RANGE)))
check(ccMaxX - ccMinX > 20 and ccA.attackCount == 0, string.format(
	'对照组：射程外她照旧来回走（跨度 %s）且一箭不放（attackCount %d）⇒ C 段的「停下」真是因为有目标',
	f2(ccMaxX - ccMinX), ccA.attackCount))
flush('C')

--------------------------------------------------------------------------
-- D. 免疫近战未被巡逻破坏（本次改动最大的风险面）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== D. 免疫近战未被巡逻破坏 ==='
local SCOUT_RANGE = GC.ENEMIES.SCOUT.attackRange
gs:reset()
VL.clearWallPosts()
local dA = mkVillager(postX(5), 'ARCHER')
dA:boardWall(5)
local dFoe = mkEnemy('SCOUT', postX(5), 'E')
local dCtx = mkCtx({ dFoe }, 'NIGHT')
local dHp0 = dA.hp
local dBadWall, dMinAbs = 0, 1e9
for _ = 1, 60 do
	dA:update(0.016, dCtx)
	dFoe:update(0.016, { dA })
	if dA.onWall == false or dA.wallPostIdx < 0 then dBadWall = dBadWall + 1 end
	local ad = math.abs(dFoe.x - dA.x)
	if ad < dMinAbs then dMinAbs = ad end
end
check(dMinAbs <= SCOUT_RANGE, string.format(
	'造台前提：贼兵贴到她正下方（最小 |Δx| = %s ≤ 斥候攻击范围 %d）—— 这正是「刀够得着」的形状',
	f2(dMinAbs), SCOUT_RANGE))
check(dA.hp == dHp0, string.format(
	'⚠ 核心断言：60 帧贴身一刀没掉（hp 保持 %d）—— 巡逻没把 onWall 弄丢，Enemy 的过滤照旧生效',
	dA.hp))
check(dBadWall == 0 and dA.wallPostIdx == 5, string.format(
	'巡逻/应敌期间战位归属一帧没丢：掉墙帧 %d、wallPostIdx 仍 %d', dBadWall, dA.wallPostIdx))
check(near(dA.node.y, WALL_Y), string.format(
	'画面侧证据：node.y 仍 %s（不是被踢回地面的 %g）', f2(dA.node.y), GY))
check(dA.attackCount > 0, string.format(
	'反假绿锚：她自己放了 %d 箭 ⇒ 她的 AI 与索敌都是活的，上面的「没掉血」不是「谁都坏了」',
	dA.attackCount))

-- 对照组 1（独立搭台、新鲜贼兵 + 平地 IDLE 族丁同 x）：必须照旧挨刀。
gs:reset()
VL.clearWallPosts()
local dG = mkVillager(LM.ANCESTRAL_HALL.x, 'IDLE')
local dBite = mkEnemy('SCOUT', LM.ANCESTRAL_HALL.x, 'E')
local dCtlCtx = mkCtx({ dBite }, 'NIGHT')
local gHp0 = dG.hp
check(math.abs(dBite.x - dG.x) <= SCOUT_RANGE, string.format(
	'对照组造台：平地族丁与新鲜贼兵 |Δx| = %d ≤ 斥候攻击范围 %d', rnd(math.abs(dBite.x - dG.x)), SCOUT_RANGE))
for _ = 1, 30 do
	dG:update(0.016, dCtlCtx)
	dBite:update(0.016, { dG })
end
check(dG.hp < gHp0, string.format(
	'对照组：平地族丁照旧挨刀（hp %d -> %d，掉 %d）⇒ 索敌本身是活的，D 段的免疫真是过滤生效',
	gHp0, dG.hp, gHp0 - dG.hp))

-- D2：贼兵从射程外逼近，她那一段真在巡逻 —— 巡逻帧 + 贴身帧全程不许掉血、不许掉墙。
-- 用 BOSS（780 血）当对手：斥候 90 血会被她几箭射死，对照组就搭不起来了。
gs:reset()
VL.clearWallPosts()
local pA = mkVillager(postX(4), 'ARCHER')
pA:boardWall(4)
local BOSS_RANGE = GC.ENEMIES.BOSS.attackRange
local pBoss = mkEnemy('BOSS', postX(4) + 260, 'E')
local pCtx = mkCtx({ pBoss }, 'NIGHT')
local pHp0 = pA.hp
local pPrevHp = pA.hp
local pMoved, pBadWall, pMeleeFrames, pMeleeDmg, pMinAbs = 0, 0, 0, 0, 1e9
for _ = 1, 900 do
	local prevX = pA.x
	pA:update(0.016, pCtx)
	pBoss:update(0.016, { pA })
	if math.abs(pA.x - prevX) > 0.5 then pMoved = pMoved + 1 end
	if pA.onWall == false or pA.wallPostIdx < 0 then pBadWall = pBadWall + 1 end
	local ad = math.abs(pBoss.x - pA.x)
	if ad < pMinAbs then pMinAbs = ad end
	if ad <= BOSS_RANGE then
		pMeleeFrames = pMeleeFrames + 1
		local dealt = pPrevHp - pA.hp
		if dealt > 0 then pMeleeDmg = pMeleeDmg + dealt end
	end
	pPrevHp = pA.hp
	if pBoss.dead then break end
end
check(pMoved > 0, string.format(
	'贼兵在射程外那一段她确实在巡逻：移动帧 %d（%d 帧里）', pMoved, 900))
check(pMinAbs <= BOSS_RANGE and pMeleeFrames > 0, string.format(
	'D2 造台有效性：倭酋真贴到脚下（最小 |Δx| = %s ≤ 其攻击范围 %d），贴身帧 %d',
	f2(pMinAbs), BOSS_RANGE, pMeleeFrames))
check(pMeleeDmg == 0 and pA.hp == pHp0, string.format(
	'⚠ 核心断言：贴身帧掉血合计 %d、全程 hp 保持 %d ⇒ 巡逻期间免疫近战一分未破',
	pMeleeDmg, pA.hp))
check(pBadWall == 0 and pA.wallPostIdx == 4, string.format(
	'巡逻 + 应敌全程没掉过墙：掉墙帧 %d、wallPostIdx 仍 %d、node.y %s', pBadWall, pA.wallPostIdx, f2(pA.node.y)))
flush('D')

--------------------------------------------------------------------------
-- E. 八人永不叠
--------------------------------------------------------------------------
lines[#lines + 1] = '=== E. 八人永不叠 ==='
gs:reset()
VL.clearWallPosts()
local squad = {}
for i = 1, walk.postCount + 2 do
	squad[#squad + 1] = mkVillager(LM.MAIN_WALL.x + i * 12, 'ARCHER')
end
local eCtx = mkCtx({}, 'NIGHT')
local eLo, eHi = {}, {}
for i = 1, #squad do
	eLo[i] = 1e9
	eHi[i] = -1e9
end
local eMinGap, eOutWall, eOutBox = 1e9, 0, 0
local eMaxDev = 0.0
for _ = 1, 300 do
	for i = 1, #squad do
		local v = squad[i]
		v:update(0.016, eCtx)
		if v.wallPostIdx >= 0 then
			if v.x < eLo[i] then eLo[i] = v.x end
			if v.x > eHi[i] then eHi[i] = v.x end
			if v.x < MIN_X - 0.01 or v.x > MAX_X + 0.01 then eOutWall = eOutWall + 1 end
			local dev = math.abs(v.x - v.wallStandX)
			if dev > HALF + 0.01 then eOutBox = eOutBox + 1 end
			if dev > eMaxDev then eMaxDev = dev end
		end
	end
	for i = 1, #squad do
		local a = squad[i]
		if a.wallPostIdx >= 0 then
			for j = i + 1, #squad do
				local b = squad[j]
				if b.wallPostIdx >= 0 then
					local g = math.abs(a.x - b.x)
					if g < eMinGap then eMinGap = g end
				end
			end
		end
	end
end
local eOnWall, eMinSpan, eIdxSeen, eDup = 0, 1e9, {}, false
for i = 1, #squad do
	local v = squad[i]
	if v.wallPostIdx >= 0 then
		eOnWall = eOnWall + 1
		local span = eHi[i] - eLo[i]
		if span < eMinSpan then eMinSpan = span end
		if eIdxSeen[v.wallPostIdx] then eDup = true end
		eIdxSeen[v.wallPostIdx] = true
	end
end
local eGround = #squad - eOnWall

check(eOnWall == walk.postCount and eGround == 2, string.format(
	'%d 名弓手只有 %d 人上墙（垛口名额 %d），超编 %d 人退回地面列阵', #squad, eOnWall, walk.postCount, eGround))
check(not eDup, '八人占的垛口号互不相同（占位表按位互斥，巡逻不抢位）')
check(eMinGap > BODY_W, string.format(
	'⚠ 核心断言：300 帧内任意两人最小 |Δx| = %s > 弓手身位 %d（理论下限 = 间距 %s − 2 × 半幅 %d = %s）',
	f2(eMinGap), BODY_W, f2(SPACING), HALF, f2(SPACING - 2 * HALF)))
check(eOutWall == 0, string.format('八人全程无人走出城墙：出墙人次 %d（墙跨度 %d..%d）', eOutWall, MIN_X, MAX_X))
check(eOutBox == 0 and eMaxDev <= HALF, string.format(
	'八人全程各自守在战位箱内：越界人次 %d，最大偏离 %s（半幅 %d）', eOutBox, f2(eMaxDev), HALF))
check(eMinSpan > 50, string.format('人人都在巡：八人里最小的巡逻跨度 %s（> 50）', f2(eMinSpan)))
flush('E')

--------------------------------------------------------------------------
-- F. 白天照旧全员下墙
--------------------------------------------------------------------------
lines[#lines + 1] = '=== F. 白天照旧全员下墙 ==='
gs:reset()
VL.clearWallPosts()
-- 用 0 号垛口（最西那位）：她的巡逻箱被墙西端夹成 [2410, 2410+96]，顺带验「端点只往城里那头走」，
-- 也让后面「让出的位能被接盘」这条有确定的期望值（claimWallPost 从 0 扫起）
local fv = mkVillager(postX(0), 'ARCHER')
fv:boardWall(0)
local fNight = mkCtx({}, 'NIGHT')
for _ = 1, 60 do fv:update(0.016, fNight) end
local fPatrolDev = math.abs(fv.x - fv.wallStandX)
check(fv.onWall == true and fPatrolDev > 6, string.format(
	'造台：入夜巡逻 60 帧后 onWall %s、偏离战位 %s（确实在巡，才谈得上「下墙」）',
	tostring(fv.onWall), f2(fPatrolDev)))
-- 端点夹逼必须在**还在墙上巡逻时**量：下墙后她就往校场走了，拿地面坐标去验巡逻箱是顺序错
check(fv.x >= MIN_X - 0.01 and fv.x <= MIN_X + HALF + 0.01, string.format(
	'端点战位的巡逻箱被墙西端夹住：巡逻中 x %s 落在 [%d, %d]（墙西端 %d + 半幅 %d）⇒ 最西那位只往城里那头走',
	f2(fv.x), MIN_X, MIN_X + HALF, MIN_X, HALF))
local fDay = mkCtx({}, 'DAY')
fv:update(0.016, fDay)
check(fv.onWall == false, string.format('天亮第一帧就下墙：onWall %s', tostring(fv.onWall)))
check(fv.wallPostIdx == -1, string.format('垛口号归还：wallPostIdx = %d（-1 = 不在墙上）', fv.wallPostIdx))
check(near(fv.node.y, GY), string.format('脚底落回地面一档：node.y %s = GROUND_Y %g', f2(fv.node.y), GY))
check(fv.wallPatrolTargetX == nil, string.format(
	'巡逻意图清空：wallPatrolTargetX = %s（不留幽灵站点，否则下次上墙会朝上一局的站点走）',
	tostring(fv.wallPatrolTargetX)))
local fMet = footMetrics(fv, 'villager_ARCHER')
check(fMet ~= nil and near(fMet.foot, GY - fMet.drop), string.format(
	'地面脚底对账：foot %s = GROUND_Y %g − 下沉量 %s（与墙上是同一套锚点口径）',
	f2(fMet and fMet.foot or 0), GY, f2(fMet and fMet.drop or 0)))
-- 校场（MAIN_WALL）在 4620，从墙西端 2410 走过去要 2210 单位 = 2210 / 140 ≈ 15.8 秒 = 987 帧，
-- 600 帧根本走不到（上一版就是这么假红的）⇒ 预算给到 1500 帧
for _ = 1, 1500 do fv:update(0.016, fDay) end
check(math.abs(fv.x - LM.MAIN_WALL.x) <= 40, string.format(
	'下墙后回校场操练：x %d 落在校场 %d 附近（列阵抖动 ±32 + 到站容差 6，预算 1500 帧）',
	rnd(fv.x), LM.MAIN_WALL.x))
-- 让出的垛口必须能被新人接上（下墙即让位，不等 clearWallPosts）
local fNew = mkVillager(postX(0), 'ARCHER')
fNew:update(0.016, fNight)
check(fNew.wallPostIdx == 0, string.format(
	'她让出的 0 号垛口立刻可被接盘：新弓手 claim 到 wallPostIdx %d（不等 clearWallPosts）', fNew.wallPostIdx))
flush('F')

--------------------------------------------------------------------------
-- G. 垛口占用表不脏读（巡逻与下墙往返后清表）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== G. 垛口占用表不脏读 ==='
local gOk, gErr = true, ''
for round = 1, 3 do
	gs:reset()
	VL.clearWallPosts()
	local crew = {}
	for i = 1, walk.postCount do
		crew[#crew + 1] = mkVillager(LM.MAIN_WALL.x + i * 9, 'ARCHER')
	end
	local nCtx = mkCtx({}, 'NIGHT')
	for _ = 1, 2 do
		for i = 1, #crew do
			crew[i]:update(0.016, nCtx)
			-- 巡两段再折回，制造「巡逻中 + 往返」的占位表压力
			crew[i]:update(0.016, nCtx)
		end
	end
	local seen, dup, cnt = {}, false, 0
	for i = 1, #crew do
		local v = crew[i]
		if v.wallPostIdx >= 0 then
			cnt = cnt + 1
			if seen[v.wallPostIdx] then dup = true end
			seen[v.wallPostIdx] = true
		end
	end
	if cnt ~= walk.postCount or dup then
		gOk = false
		gErr = gErr .. 'round ' .. round .. ' cnt ' .. cnt .. ' dup ' .. tostring(dup) .. '; '
	end
	local dCtx = mkCtx({}, 'DAY')
	for _ = 1, 2 do
		for i = 1, #crew do crew[i]:update(0.016, dCtx) end
	end
	local ok, err = pcall(function() VL.clearWallPosts() end)
	if not ok then
		gOk = false
		gErr = gErr .. 'round ' .. round .. ' clearWallPosts crashed: ' .. tostring(err) .. '; '
	end
end
check(gOk, string.format(
	'三轮「上墙巡逻 → 下墙 → clearWallPosts」往返全部干净（%s），不崩、不脏读、不重复占位',
	gOk and '无异常' or gErr))

gs:reset()
VL.clearWallPosts()
local gCrew = {}
for i = 1, walk.postCount do
	gCrew[#gCrew + 1] = mkVillager(LM.MAIN_WALL.x + i * 9, 'ARCHER')
end
local gCtx = mkCtx({}, 'NIGHT')
for _ = 1, 2 do
	for i = 1, #gCrew do gCrew[i]:update(0.016, gCtx) end
end
local gSeen, gCnt, gBadY = {}, 0, 0
for i = 1, #gCrew do
	local v = gCrew[i]
	if v.wallPostIdx >= 0 then
		gCnt = gCnt + 1
		gSeen[v.wallPostIdx] = true
		if not near(v.node.y, WALL_Y) then gBadY = gBadY + 1 end
	end
end
local gFull = true
for i = 0, walk.postCount - 1 do
	if gSeen[i] == nil then gFull = false end
end
check(gCnt == walk.postCount and gFull, string.format(
	'清表后重新 claim 拿满 %d 个位（实测上墙 %d，0..%d 全覆盖 %s）',
	walk.postCount, gCnt, walk.postCount - 1, tostring(gFull)))
check(gBadY == 0, string.format('重占的 %d 人 node.y 全部 = %g（偏差 %d 人）', gCnt, WALL_Y, gBadY))

-- 不靠 clearWallPosts：白天全员下墙后名额应自动归还（leaveWall 里 rec.holder === this 才擦）
local gDay = mkCtx({}, 'DAY')
for _ = 1, 2 do
	for i = 1, #gCrew do gCrew[i]:update(0.016, gDay) end
end
local gNight = mkCtx({}, 'NIGHT')
for _ = 1, 2 do
	for i = 1, #gCrew do gCrew[i]:update(0.016, gNight) end
end
local gSeen2, gCnt2, gDup2 = {}, 0, false
for i = 1, #gCrew do
	local v = gCrew[i]
	if v.wallPostIdx >= 0 then
		gCnt2 = gCnt2 + 1
		if gSeen2[v.wallPostIdx] then gDup2 = true end
		gSeen2[v.wallPostIdx] = true
	end
end
check(gCnt2 == walk.postCount and not gDup2, string.format(
	'昼夜往返不脏读：不调 clearWallPosts 也能重新拿满 %d 位（实测 %d，重复占位 %s）',
	walk.postCount, gCnt2, tostring(gDup2)))
flush('G')

--------------------------------------------------------------------------
-- H. 高地射程加成仍只在墙上吃
--------------------------------------------------------------------------
lines[#lines + 1] = '=== H. 射程加成仍只在墙上吃 ==='
gs:reset()
VL.clearWallPosts()
local hG = mkVillager(LM.MAIN_WALL.x, 'ARCHER')
local hFoeG = mkEnemy('SCOUT', LM.MAIN_WALL.x + 200, 'E')
local hDayCtx = mkCtx({ hFoeG }, 'DAY')
for _ = 1, 3 do hG:update(0.016, hDayCtx) end
check(hG.onWall == false and math.abs(hFoeG.x - LM.MAIN_WALL.x) == 200, string.format(
	'H1 造台：地面弓手（onWall %s）与贼兵 |Δx| = %d，地面射程 %d ⇒ 200 在射程外',
	tostring(hG.onWall), rnd(math.abs(hFoeG.x - LM.MAIN_WALL.x)), GROUND_RANGE))
check(200 > GROUND_RANGE and hG.attackCount == 0, string.format(
	'地面：200 > 射程 %d，3 帧放 %d 箭 ⇒ 地面吃不到加成', GROUND_RANGE, hG.attackCount))

local hW = mkVillager(postX(3), 'ARCHER')
hW:boardWall(3)
local hFoeW = mkEnemy('SCOUT', postX(3) + 200, 'E')
hW:update(0.016, mkCtx({ hFoeW }, 'NIGHT'))
check(nearTol(math.abs(hFoeW.x - hW.x), 200, 0.01) and 200 <= WALL_RANGE, string.format(
	'H2 造台：墙上 |Δx| = %s ≤ 墙上射程 %s（180 × %g）', f2(math.abs(hFoeW.x - hW.x)), f2(WALL_RANGE), walk.rangeBonus))
check(hW.attackCount == 1 and #hW.arrows == 1, string.format(
	'⚠ 核心断言：同一距离 200，上墙后首帧就放箭（attackCount %d、飞行 %d 支）⇒ 加成真在墙上生效',
	hW.attackCount, #hW.arrows))

local hP = mkVillager(postX(5), 'ARCHER')
hP:boardWall(5)
local hFoeP = mkEnemy('SCOUT', postX(5) + 250, 'E')
local hx0 = hP.x
for _ = 1, 3 do hP:update(0.016, mkCtx({ hFoeP }, 'NIGHT')) end
check(250 > WALL_RANGE and hP.attackCount == 0 and math.abs(hP.x - hx0) > 0.5, string.format(
	'墙上 250（> %s）：不放箭（%d）却继续巡逻（位移 %s）⇒ 加成不是把射程拉到无限',
	f2(WALL_RANGE), hP.attackCount, f2(math.abs(hP.x - hx0))))
check(nearTol(GROUND_RANGE * walk.rangeBonus, WALL_RANGE, 0.01)
	and nearTol(WALL_RANGE / GROUND_RANGE, walk.rangeBonus, 0.0001), string.format(
	'数值对账：墙上射程 %s = 地面 %d × rangeBonus %g（比值 %s）',
	f2(WALL_RANGE), GROUND_RANGE, walk.rangeBonus, f2(WALL_RANGE / GROUND_RANGE)))
check(WALL_RANGE > GROUND_RANGE and WALL_RANGE < 300, string.format(
	'值域：墙上射程 %s 落在 (%d, 300) 内（高地加成不是射程翻倍）', f2(WALL_RANGE), GROUND_RANGE))
flush('H')

--------------------------------------------------------------------------
-- I. 回归底线：只许 lift 变 + 新增巡逻键
--------------------------------------------------------------------------
lines[#lines + 1] = '=== I. 回归底线（配置未被顺手改）==='
check(ARCH.attackRange == 180, string.format('ROLES.ARCHER.attackRange 仍 %d', ARCH.attackRange))
check(ARCH.attackDamage == 14, string.format('ROLES.ARCHER.attackDamage 仍 %d', ARCH.attackDamage))
check(ARCH.attackInterval == 1.4, string.format('ROLES.ARCHER.attackInterval 仍 %g', ARCH.attackInterval))
check(ARCH.toolCost == 1, string.format('ROLES.ARCHER.toolCost 仍 %d（校场三档之一的价）', ARCH.toolCost))
check(ARCH.moveSpeed == 140, string.format(
	'ROLES.ARCHER.moveSpeed 仍 %d ⇒ 巡逻速度的基准没动（patrolSpeedScale 是它的倍数）', ARCH.moveSpeed))
check(walk.postCount == 8, string.format('WALL_WALK.postCount 仍 %d', walk.postCount))
check(walk.slotsPerPost == 1, string.format('WALL_WALK.slotsPerPost 仍 %d（一垛一人，没越界改成多人）', walk.slotsPerPost))
check(walk.rangeBonus == 1.15, string.format('WALL_WALK.rangeBonus 仍 %g', walk.rangeBonus))
check(walk.cityPad == 60, string.format('WALL_WALK.cityPad 仍 %d', walk.cityPad))
check(MIN_X == LM.INNER_GATE.x + walk.cityPad and MAX_X == LM.EAST_GATE.x - walk.cityPad, string.format(
	'墙跨度仍由地标推导：%d = 水门 %d + %d，%d = 东门内门 %d − %d',
	MIN_X, LM.INNER_GATE.x, walk.cityPad, MAX_X, LM.EAST_GATE.x, walk.cityPad))
check(HALF > 0 and HALF < SPACING / 2, string.format(
	'新键值域：patrolHalfSpan %d 落在 (0, 间距一半 %s) 内 ⇒ 相邻两人的巡逻箱永不重叠',
	HALF, f2(SPACING / 2)))
check(walk.patrolSpeedScale > 0 and walk.patrolSpeedScale <= 1, string.format(
	'新键值域：patrolSpeedScale %g 落在 (0, 1] 内（墙上不该比地面更机动）', walk.patrolSpeedScale))
check(2 * (WALL_RANGE + HALF) > SPACING, string.format(
	'覆盖对账：相邻两位的触达 2 ×（射程 %s + 半幅 %d）= %s > 间距 %s（多出 %s）⇒ 沿墙无射击死角',
	f2(WALL_RANGE), HALF, f2(2 * (WALL_RANGE + HALF)), f2(SPACING), f2(2 * (WALL_RANGE + HALF) - SPACING)))
flush('I')

lines[#lines + 1] = '断言总数 ' .. total
if fails == 0 then
	lines[#lines + 1] = 'PASSED'
else
	lines[#lines + 1] = 'FAILED ' .. fails
end
if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
	print('MARKER FINAL SAVE FAILED')
end

print('wallpatrol asserts ' .. total .. ' fails ' .. fails)
print('marker ' .. marker)
if fails ~= 0 then
	for i = 1, #lines do
		if lines[i]:find('FAIL', 1, true) == 1 then print(lines[i]) end
	end
end
