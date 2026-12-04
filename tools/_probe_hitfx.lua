-- 受击闪白 / 出手特效 / 武师范围与气劲波 的回归探针。
--
-- 本轮要钉死四件事，每件都可能悄悄坏而不被静态检查发现：
--   A. 闪白是**精灵级**的：把当前可见帧贴图自己的 blendFunc 切成叠加混合，而不是
--      在人身上套一个白色包络框（上一轮的 DrawNode 白框形态已被用户否掉）。
--      所以本段断言全部围绕「贴图本体被点亮、没污染其它帧、播完不残留」。
--   ⚠ 帧精灵是 tickAnim 里 artAnimInto 建的，不是构造函数建的：隔离实例上
--      必须先驱一帧 tickAnim，挂点下才有精灵可数。上一轮探针没驱就拿到 0 张，
--      看着像「闪白没生效」，其实是测试没搭好台。
--   B. 出手特效真的生成、播完真的回收。本项目运行时不支持 node.children.length，
--      所以只能从 Fx.fxLiveCount() 这个出口取数字（顺带守住「越积越多」的泄漏）。
--   C. 武师范围变大：震击半径 95 → 130，必须量出「120 / 130 掉血、160 不掉」这种边界。
--   D. 气劲波是远程档：拳长(92)之外、波程(240)之内才放，且**穿透上限 2** 必须咬得住
--      第三名不掉血 —— 穿透没有上限就是隐藏的平衡炸弹。
--
-- 手法沿用本仓库已验证的约定：
--   1) TS 的 private 在生成的 Lua 里仍是真成员，所以直调 updateCombat / tickWaves /
--      flash:tick 并读 waves 数组 —— 这是本探针唯一依赖的「越权」，用它换确定性数字；
--      ⚠ 手写 Lua 调 TS 方法必须用冒号（v.flash:tick(d)）：点调用会把第一个参数当 self，
--      报成「attempt to index a number value (local 'self')」，看着像源码 bug 其实是探针写法。
--   2) 不依赖活场景，全部在隔离实例上跑，免去镜头平移的坐标换算（本仓库连踩三次的坑）；
--   3) 每个阶段都落一次盘：探针中途报错时至少能看到它死在哪一步。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local AS = require('src.config.Assets')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')
local PL = require('src.entities.Player')
local FX = require('src.ui.Fx')

local GameConfig = GC.GameConfig
local gs = GS.GameState.instance

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'hitfx.txt')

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

local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (fails so far ' .. fails .. ')'
	local ok = Content:save(marker, table.concat(lines, '\n') .. '\n')
	if not ok then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

-- 世界层：特效与实体都挂这里，playFx 才拿得到 parent
local world = Node()
world:addTo(Director.entry)

-- TS 的类在生成的 Lua 里不是可直接调用的表：构造走 lualib_bundle.__TS__New
-- （实测 GameScene.lua:755 就是 `local tower = __TS__New(DefenseTower, ts)`）。
-- 写 VL.Villager(...) 会报 attempt to call a table value (field 'Villager')。
local lualib = require('lualib_bundle')

local function mkVillager(x, role)
	local v = lualib.__TS__New(VL.Villager, x, role)
	world:addChild(v.node)
	return v
end

local function mkEnemy(x)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, 'E')
	world:addChild(e.node)
	return e
end

-- 最小可用的 AI 上下文：只喂 updateCombat / tickWaves 真正读的字段
local function mkCtx(enemies)
	return {
		phase = 'NIGHT',
		dayTimer = 30,
		enemies = enemies,
		tools = {},
		projects = {},
		playerInAura = function(_) return false end,
		onProduceResource = function(_, _, _) end,
		onRepairBuilding = function(_, _) end,
		onSaltGathered = function(_) end,
		onCargoDropped = function(_) end,
	}
end

local fx = GameConfig.COMBAT_FX
local skill = GameConfig.KUNG_FU_SKILL
local wave = GameConfig.QI_WAVE

-- 本项目跑在 LuaJIT/5.1 上，math.round 不可靠，自己写一个
local function rnd(x)
	return math.floor(x + 0.5)
end

--------------------------------------------------------------------------
-- 0. 配置层：数值真的进表了（改数值不必再碰实体代码）
--------------------------------------------------------------------------
check(GameConfig.ROLES.KUNG_FU.attackRange == 92,
	'KUNG_FU.attackRange = 92（原 70）')
check(skill.radius == 130, 'KUNG_FU_SKILL.radius = 130（原写死 95）')
check(skill.everyHits == 3 and skill.damageRatio == 0.75 and skill.heal == 15,
	'震击回数/倍率/回血进表：3 / 0.75 / 15')
check(wave.range == 240 and wave.speed == 300 and wave.damage == 26
	and wave.cooldown == 1.7 and wave.pierce == 2 and wave.hitHalf == 16,
	'QI_WAVE 进表：240 / 300 / 26 / 1.7 / 2 / 16')
check(fx.hitFlashSeconds == 0.18,
	'闪白时长进表：0.18s（精灵级硬闪，不做淡出）')
check(fx.hitFlashAlpha == nil and fx.hitFlashPad == nil,
	'白框时代的包络参数（pad / alpha）已从配置退场')
check(fx.hitFlashRgb[1] == 255 and fx.parryFlashRgb[1] == 144,
	'普白与格挡钢青是两组独立色（躲开位运算的 RGB 三元组）')
flush('stage0-config')

--------------------------------------------------------------------------
-- A. 受击闪白：精灵级 —— 闪的是当前可见帧贴图本体，不是套在人身上的白框
--------------------------------------------------------------------------
-- 遍历挂点下全部帧精灵（artEachSprite 是本轮为闪白新开的出口）。
-- 闪白的权威证据有两个：flash.flashingSprites（模块自己数的叠加态张数）与
-- 帧精灵自身的 blendFunc / color（外部可读，证明改动真的落到了贴图节点上）。
local function litProbe(holder)
	local n, first = 0, nil
	AS.artEachSprite(holder, function(s)
		n = n + 1
		if first == nil and s.visible then first = s end
	end)
	return n, first
end

local function litRedCount(holder, red)
	local c = 0
	AS.artEachSprite(holder, function(s)
		if s.color.r == red then c = c + 1 end
	end)
	return c
end

local v = mkVillager(1000, 'KUNG_FU')
v:tickAnim(0.016)
local frames0, pre = litProbe(v.artNode)
local hpBefore = v.hp
v:takeDamage(10)
check(v.hp == hpBefore - 10, '族丁扣血照旧：-' .. tostring(10))
check(v.flash.active == true, '族丁受击后闪白在播（active）')
-- 形态回归：白框层必须彻底没了
check(v.flash.draw == nil, '闪白不再挂独立 DrawNode（用户否掉的白框形态已退场）')
check(frames0 > 0, '族丁美术挂点下有帧精灵，实测 ' .. tostring(frames0) .. ' 张')
check(pre ~= nil, '受击前已取得一张可见帧精灵')
check(v.flash.flashingSprites == 1,
	'闪白只点亮当前可见帧：应为 1 张，实测 ' .. tostring(v.flash.flashingSprites))
-- ⚠ 这里刻意不用 blendFunc 的引用比较当证据：本运行时每次读它都返回一个新的
--    包装对象（下面有一条特征断言钉死这件事），所以「换掉了／还原了」这种
--    两边都会是假结论。闪白到底落没落在贴图本体上，由 flashingSprites（模块
--    自己遍历真实精灵数出来的）与下面格挡闪的 color.r（数值可读）共同证明。
check(frames0 >= 1, '族丁挂点下的帧精灵可被外部遍历（闪白有落点）')

-- 格挡分色：钢青（144）必须落在精灵自身的 color 上，而且不能波及不可见的帧
v.flash:play(fx.hitFlashSeconds, true)
local _, pv = litProbe(v.artNode)
check(pv ~= nil and pv.color.r == 144,
	'格挡闪的钢青色落在精灵自身调色上，实测 r='
		.. tostring(pv ~= nil and pv.color.r))
local litRed = litRedCount(v.artNode, 144)
check(litRed == 1,
	'只有当前可见帧被染色，其余帧保持中性（否则轮播到它会无故发亮）：染色 '
		.. tostring(litRed) .. ' 张')

-- 归零：既不能留在叠加态，也不能把闪色粘在贴图上调
v.flash:tick(fx.hitFlashSeconds + 0.02)
check(v.flash.active == false, '族丁闪白按时长归零')
check(v.flash.flashingSprites == 0, '归零后没有帧精灵留在叠加态')
local _, av = litProbe(v.artNode)
check(av ~= nil and av.color.r == 255,
	'归零后帧精灵调色还原成中性白，实测 r='
		.. tostring(av ~= nil and av.color.r))
-- 特征断言：blendFunc 的引用比较在本运行时不可用 —— 同一张没被改过的帧精灵
-- 连读两次也不相等。这条把「为什么不用它」钉成了数字；如果哪天引擎把引用稳定了，
-- 这条会当场 FAIL 提醒我们可以把闪白升级成直接比对混合因子。
local idA = av ~= nil and av.blendFunc or nil
local idB = av ~= nil and av.blendFunc or nil
check(idA ~= nil and idA ~= idB,
	'blendFunc 每次读都是新包装对象 → 引用比较不可用，闪白证据走 flashingSprites / color')

-- 倭寇：同一套精灵级闪白 + 格挡分色
local e1 = mkEnemy(1060)
e1:tickAnim(0.016)
local _, epre = litProbe(e1.artNode)
e1:takeDamage(20)
check(e1.flash.active == true, '倭寇受击后闪白在播')
check(e1.flash.flashingSprites == 1,
	'倭寇只点亮当前可见帧，实测 ' .. tostring(e1.flash.flashingSprites))
check(epre ~= nil, '倭寇挂点下取得当前可见帧精灵（闪白落点在贴图本体上）')
e1.flash:play(fx.hitFlashSeconds, true)
check(e1.flash.isParry == true, '格挡闪走钢青色分支（与普白分开）')
local _, epv = litProbe(e1.artNode)
check(epv ~= nil and epv.color.r == 144,
	'倭寇格挡钢青落在精灵上，实测 r='
		.. tostring(epv ~= nil and epv.color.r))
e1.flash:tick(fx.hitFlashSeconds + 0.02)
check(e1.flash.active == false and e1.flash.flashingSprites == 0,
	'倭寇闪白按时长归零且不残留叠加态')

-- 主角
local p = lualib.__TS__New(PL.Player)
world:addChild(p.node)
p:tickAnim(0.016)
local _, ppre = litProbe(p.artNode)
p:takeDamage(12)
check(p.flash.active == true, '主角受击后闪白在播')
check(p.flash.draw == nil, '主角闪白同样没有白框层')
check(p.flash.flashingSprites == 1,
	'主角只点亮当前可见帧，实测 ' .. tostring(p.flash.flashingSprites))
check(ppre ~= nil, '主角挂点下取得当前可见帧精灵（闪白落点在贴图本体上）')
p.flash:tick(fx.hitFlashSeconds + 0.02)
check(p.flash.active == false and p.flash.flashingSprites == 0,
	'主角闪白按时长归零且不残留')

-- 弓手：第十三轮美术到货后已不再是色块 —— 闪白必须和乡兵/拳师走同一条精灵级 additive 路径。
-- ⚠ 这一段曾经写死成「弓手无素材、flashingSprites == 0」，那批图一到货就必然打红 ——
--    那是「期望值写死」类 FAIL（探针的锅），不是游戏 bug。深账（帧数 / 出图 / 尺寸 /
--    隐藏→重现 / tool_bow / 气劲波）由 tools/_probe_archerart.lua 管，这里只守
--    「换了分支，闪白形态没走样」，并且刻意用**能辨别的钢青色**定罪：
--    普白 hitFlashRgb 是 255，与中性白同值，拿它当证据就是「PASS 不等于假设正确」的老坑。
local arch = mkVillager(1080, 'ARCHER')
arch:tickAnim(0.016)
check(AS.artReady('villager_ARCHER') == true
	and AS.artAnimCount('villager_ARCHER', 'villager_archer') > 0, string.format(
	'弓手已有素材（artReady %s / base 帧 %d 张）⇒ refreshVisual 的 !hasArt 方块兜底对它不再触发',
	tostring(AS.artReady('villager_ARCHER')),
	AS.artAnimCount('villager_ARCHER', 'villager_archer')))
local aFrames0, apre = litProbe(arch.artNode)
check(aFrames0 > 0 and apre ~= nil,
	'弓手挂点下有帧精灵（驱帧后实测 ' .. tostring(aFrames0) .. ' 张，闪白有落点）')
arch:takeDamage(5)
check(arch.flash.active == true and arch.flash.flashingSprites == 1,
	'弓手闪白走精灵级：只点亮当前可见帧 1 张，实测 ' .. tostring(arch.flash.flashingSprites))
check(arch.flash.draw == nil, '弓手闪白同样没有白框 DrawNode 层（与乡兵/拳师同形态）')
arch.flash:play(fx.hitFlashSeconds, true)
local _, apv = litProbe(arch.artNode)
check(apv ~= nil and apv.color.r == fx.parryFlashRgb[1],
	'弓手格挡钢青落在精灵自身调色上：实测 r=' .. tostring(apv ~= nil and apv.color.r)
		.. '（配置 parryFlashRgb[1] = ' .. tostring(fx.parryFlashRgb[1]) .. '）')
local alit = litRedCount(arch.artNode, fx.parryFlashRgb[1])
check(alit == 1, '弓手只有当前可见帧被染钢青，其余帧保持中性：染色 ' .. tostring(alit) .. ' 张')
arch.flash:tick(fx.hitFlashSeconds + 0.02)
local _, aafter = litProbe(arch.artNode)
check(arch.flash.active == false and arch.flash.flashingSprites == 0
	and aafter ~= nil and aafter.color.r == 255,
	'弓手闪白按时长归零：不残留叠加态（0 张）、调色还原中性白（r='
		.. tostring(aafter ~= nil and aafter.color.r) .. '）')
flush('stageA-flash')

--------------------------------------------------------------------------
-- B. 出手特效：真的生成 + 播完回收
--------------------------------------------------------------------------
FX.clearFx()
check(FX.fxLiveCount() == 0, '起始特效存活数 = 0')

-- 族丁近战出手（武师在拳长内 → 拳风贴地圈）
local punchTarget = mkEnemy(1060)
local punchCtx = mkCtx({ punchTarget })
v.attackTimer = 0
v.attackCount = 0
v:updateCombat(0.016, punchCtx)
check(FX.fxLiveCount() >= 1,
	'族丁近战出手生成特效，存活数 = ' .. tostring(FX.fxLiveCount()))

-- 出手特效的淡出值域守护（踩过的坑：把 Node.opacity 当 0~255 写 → 卡在满不透明）
local o0 = FX.fxTopOpacity()
check(o0 > 0 and o0 <= 1.0,
	'出手特效起始不透明度在 0~1 内，实测 ' .. tostring(o0))
FX.tickFx(fx.slashLife * 0.5)
local o1 = FX.fxTopOpacity()
check(o1 >= 0 and o1 < o0,
	'出手特效确实在淡出而非卡满值：' .. tostring(o0) .. ' → ' .. tostring(o1))

-- 倭寇回敬一刀：倭寇只砍够得着的人，所以要在他刀口下放一个主角
local eSwing = mkEnemy(p.x + 20)
gs.phase = 'NIGHT'
gs.eastGateOpen = true
local beforeEnemy = FX.fxLiveCount()
p.invulnTimer = 0
eSwing.attackTimer = 0
eSwing:update(0.016)
check(FX.fxLiveCount() > beforeEnemy,
	'倭寇出手生成刀光，存活数 ' .. tostring(beforeEnemy) .. ' → '
		.. tostring(FX.fxLiveCount()))

-- 播完自动回收，不泄漏
FX.tickFx(math.max(fx.slashLife, fx.fistShockLife) + 0.05)
check(FX.fxLiveCount() == 0,
	'特效播完回收归零，实测 ' .. tostring(FX.fxLiveCount()))
flush('stageB-attackfx')

--------------------------------------------------------------------------
-- C. 武师震击半径：120 / 130 掉血，160 不掉
--------------------------------------------------------------------------
local master = mkVillager(1000, 'KUNG_FU')
local near = mkEnemy(1060) -- 拳长内的最近敌，吃正拳
local at120 = mkEnemy(1120)
local at130 = mkEnemy(1130)
local at160 = mkEnemy(1160)
local shockCtx = mkCtx({ near, at120, at130, at160 })
local snap = { near.hp, at120.hp, at130.hp, at160.hp }

master.attackTimer = 0
master.attackCount = skill.everyHits - 1 -- 这一拳正好凑满 N 记 → 触发震击
master:updateCombat(0.016, shockCtx)

local function dropOf(idx, ent)
	return snap[idx] - ent.hp
end
local expectShock = rnd(GameConfig.ROLES.KUNG_FU.attackDamage
	* skill.damageRatio * (1 + gs.moraleBonus))
check(dropOf(1, near) > 0, '正拳咬到最近敌，掉血 ' .. tostring(dropOf(1, near)))
check(dropOf(2, at120) == expectShock,
	'半径 130 → 120 单位处的贼吃震击 ' .. tostring(dropOf(2, at120))
		.. '（期望 ' .. tostring(expectShock) .. '）')
check(dropOf(3, at130) == expectShock,
	'边界 130 单位处仍吃震击（含等号）')
check(dropOf(4, at160) == 0,
	'160 单位处的贼不掉血（旧半径 95 时 120/130 也都不掉）')
check(master.hp <= master.maxHp and master.hp > 0, '震击回血没把血加穿上限')
flush('stageC-shockradius')

--------------------------------------------------------------------------
-- D. 气劲波：只在拳长外波程内放，穿透上限 2，飞满射程就散
--------------------------------------------------------------------------
local mw = mkVillager(1000, 'KUNG_FU')
mw.waveTimer = 0
mw.attackTimer = 0

-- D1. 距离 200（> 92 拳长，<= 240 波程）→ 放波
local far = mkEnemy(1200)
local farCtx = mkCtx({ far })
mw:updateCombat(0.016, farCtx)
check(#mw.waves == 1, '拳长之外、波程之内 → 腾出一道气劲波，waves = ' .. tostring(#mw.waves))
check(mw.waveTimer == wave.cooldown,
	'波走独立冷却 ' .. tostring(mw.waveTimer))
check(far.hp == far.maxHp, '波刚出手，目标还没掉血（不是瞬移命中）')

-- 推进到命中
local guard = 0
while #mw.waves > 0 and guard < 60 do
	mw:tickWaves(0.05, farCtx)
	guard = guard + 1
end
check(far.hp == far.maxHp - rnd(wave.damage * (1 + gs.moraleBonus)),
	'波咬中目标，掉血 ' .. tostring(far.maxHp - far.hp) .. '（期望 '
		.. tostring(rnd(wave.damage * (1 + gs.moraleBonus))) .. '）')
check(#mw.waves == 0, '波飞满射程后自行散去，waves = ' .. tostring(#mw.waves))

-- D2. 穿透上限：三名纵队，只有前两名掉血
mw.waveTimer = 0
mw.attackTimer = 0
local f1 = mkEnemy(1195)
local f2 = mkEnemy(1205)
local f3 = mkEnemy(1215)
local pierceCtx = mkCtx({ f1, f2, f3 })
mw:updateCombat(0.016, pierceCtx)
check(#mw.waves == 1, '纵队场景下同样腾出一道波')
guard = 0
while #mw.waves > 0 and guard < 60 do
	mw:tickWaves(0.05, pierceCtx)
	guard = guard + 1
end
check(f1.hp < f1.maxHp, '第一名被咬')
check(f2.hp < f2.maxHp, '第二名被咬（穿透生效）')
check(f3.hp == f3.maxHp,
	'第三名不掉血 —— 穿透上限 ' .. tostring(wave.pierce) .. ' 真的咬得住')
check(#mw.waves == 0, '咬满穿透名额后波立刻散掉')

-- D3. 波程之外不放波
mw.waveTimer = 0
mw.attackTimer = 0
local beyond = mkEnemy(1300) -- 距 300 > 240
mw:updateCombat(0.016, mkCtx({ beyond }))
check(#mw.waves == 0, '波程之外不放波（不会白攒冷却）')

-- D4. 冷却没到不放第二道
mw.waveTimer = 0
mw.attackTimer = 0
local cd = mkEnemy(1200)
local cdCtx = mkCtx({ cd })
mw:updateCombat(0.016, cdCtx)
local firstWave = #mw.waves
mw:updateCombat(0.016, cdCtx)
check(#mw.waves == firstWave,
	'冷却内不放第二道（独立冷却生效）')
mw.waveTimer = 0
mw:updateCombat(0.016, cdCtx)
check(#mw.waves == firstWave + 1, '冷却走完才放下一道')
flush('stageD-wave')

--------------------------------------------------------------------------
-- E. 平衡口径：武师远程档不该盖过近战主职与弓手
--------------------------------------------------------------------------
local punchDps = GameConfig.ROLES.KUNG_FU.attackDamage / GameConfig.ROLES.KUNG_FU.attackInterval
local waveDps = wave.damage * wave.pierce / wave.cooldown
local archerDps = GameConfig.ROLES.ARCHER.attackDamage / GameConfig.ROLES.ARCHER.attackInterval
local militiaDps = GameConfig.ROLES.MILITIA.attackDamage / GameConfig.ROLES.MILITIA.attackInterval
lines[#lines + 1] = string.format(
	'DPS 口径：武师拳 %.1f / 武师波满穿 %.1f / 乡兵 %.1f / 弓手单体 %.1f',
	punchDps, waveDps, militiaDps, archerDps)
check(waveDps < punchDps,
	string.format('波 DPS %.1f < 拳 DPS %.1f（远程只补空窗，不取代近战主职）', waveDps, punchDps))
check(waveDps < militiaDps * 3,
	'波满穿 DPS 仍在乡兵的同量级内，没变成免费 AOE 炮')
flush('stageE-balance')

lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. tostring(fails))
flush('final')
print('HITFX PROBE fails=' .. tostring(fails))
