-- ============================================================================
-- 滩头鹿砦（第十九轮：替代两座盐田炮台）的回归探针 —— 手写 Lua，可持续复用。
--
-- 用户原话：
--   「外边的炮台可以改成什么陷阱之类的，路过减速掉血」
--   「外边盐场的交互实际上是给炮台了」
--
-- 这一条探针同时结两笔账：
--   1) 机制账（A~G）：减速真生效、地形伤真掉血、真绕过格挡、磨损真失效、
--      重布真恢复、经验真不分裂；
--   2) 焦点账（H）：两座盐田炮台撤掉后，[E] 的焦点自动归还盐田地标 ——
--      用 HUD 的 toast 文案正面裁决（站在 2770 出的是炮台的话术、站在 1620 出的是
--      「请靠近…」），不靠静态推导。
--
-- 手法沿用本仓库已验证的约定（_probe_guardpost.lua 的头注，此处不重复踩）：
--   1) 文件作用域建台：创建 + addTo 全在顶层；
--   2) 类构造走 lualib.__TS__New；public get 在生成的 Lua 里是**属性**不是方法；
--      TS 实例方法必须冒号调用（e:update），模块级函数用点调用（TP.trapById）；
--   3) Content.searchPaths 是 Lua 表，索引起于 1；require('src.config.GameConfig')
--      回来的是模块表，配置对象在它下面的 .GameConfig 字段里；
--   4) 给 ctx 塞回调要多留一个首参占位（本探针不需要 ctx，故未用到）；
--   5) 每段落一次盘，终行必须是 PASSED / FAILED n，轮询方要等到终行。
--
-- 断言纪律（47/47 全绿却被一句「怎么是白框啊」打回之后定下的）：
--   ① 值域本身写进断言；② 实测数字打进文案；③ 与配置常量做容差对账；
--   ④ **每条「不该发生」必须配对照组** —— 只断言「没掉血」可能是「整个机制坏了」的假绿；
--   ⑤ 引用相等/不相等这类两边都可能假的比较一律不写（节点父子只判 nil，不比引用）。
-- ============================================================================

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GCM = require('src.config.GameConfig')
local GC = GCM.GameConfig
local GSMOD = require('src.config.GameState')
local GSNC = require('src.scenes.GameScene')
local SMOD = require('src.scenes.SceneManager')
local BOOT = require('src.config.Boot')
local SND = require('src.audio.Sound')
local EN = require('src.entities.Enemy')
local TP = require('src.entities.Trap')
local lualib = require('lualib_bundle')

local gs = GSMOD.GameState.instance

-- ⚠ Content.searchPaths 索引起于 1（写 [0] 拿到 nil，Path(nil, …) 直接炸）
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'trap.txt')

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

local function rnd(x)
	return math.floor(x + 0.5)
end

local function fmt2(x)
	return string.format('%.3f', x)
end

local function fmt1(x)
	return string.format('%.1f', x)
end

local DT = 0.016
local TRAP_X = GC.TRAP.SLOTS[1].x
local BAND_W = GC.TRAP.radius * 2
local WANT_RATE = GC.ENEMIES.SCOUT.moveSpeed * GC.TRAP.slowScale

-- 文件作用域建台：隔离实例的宿主节点（挂父节点是隔离实例的铁律）
local world = Node()
world:addTo(Director.entry)

local function mkEnemy(typeName, x, side)
	local e = lualib.__TS__New(EN.Enemy, typeName, x, side)
	world:addChild(e.node)
	e:tickAnim(DT)
	return e
end

local function mkTrap(slotIndex)
	local t = lualib.__TS__New(TP.Trap, GC.TRAP.SLOTS[slotIndex])
	world:addChild(t.node)
	return t
end

--------------------------------------------------------------------------
-- 0. 真场景建台（A / F / H 三段要的是「GameScene 那三处接线」，不是隔离实例）
--------------------------------------------------------------------------
gs:reset()
BOOT.applyWindowSettings()
SND.soundPreload()
local bootOk, bootErr = pcall(function()
	SMOD.SceneManager:register('GAME', GSNC.GameScene)
	SMOD.SceneManager:start('GAME')
end)
lines[#lines + 1] = '=== 0. 真 GameScene 建台 ==='
check(bootOk, 'GameScene 经 SceneManager:start("GAME") 构建成功（实测 ok=' .. tostring(bootOk) .. '）')
if not bootOk then
	lines[#lines + 1] = 'BOOT-STACK: ' .. tostring(bootErr)
end
flush('boot')

--------------------------------------------------------------------------
-- A. 建台账：座数 / id / x / homeLandmark / 挂层 / 开局满编
--------------------------------------------------------------------------
lines[#lines + 1] = '=== A. 建台账 ==='
if bootOk then
	local snaps = TP.trapSnapshots()
	check(TP.trapCount() == 2, 'A1 建台账：trapCount() == 2（实测 ' .. TP.trapCount() .. '）—— GameScene 按 TRAP.SLOTS 建了两座，且 clearTraps() 挡住了重开一局攒双份')
	check(#snaps == TP.trapCount(), 'A2 两本账同数：trapSnapshots() ' .. #snaps .. ' 条 == trapCount() ' .. TP.trapCount())
	for i = 1, 2 do
		local slot = GC.TRAP.SLOTS[i]
		local s = snaps[i]
		check(s.id == slot.id, 'A3-' .. i .. ' id 逐字一致：实测 ' .. tostring(s.id) .. ' == 配置 ' .. tostring(slot.id))
		check(s.x == slot.x, 'A4-' .. i .. ' x 实测 == 配置 x：' .. s.x .. ' == ' .. slot.x)
		check(s.homeLandmark == slot.homeLandmark, 'A5-' .. i .. ' homeLandmark 对得上：实测 ' .. tostring(s.homeLandmark) .. ' == 配置 ' .. tostring(slot.homeLandmark))
		local live = TP.trapById(slot.id)
		check(live ~= nil, 'A6-' .. i .. ' trapById("' .. tostring(slot.id) .. '") 拿得到实例（探针出口不是空的）')
		if live ~= nil then
			check(live.node.x == slot.x, 'A7-' .. i .. ' 节点世界 x 与配置对账：实测 ' .. live.node.x .. ' == ' .. slot.x)
			check(live.node.parent ~= nil, 'A8-' .. i .. ' 陷阱节点已挂台（worldLayer）⇒ 吃得到镜头平移与缩放')
			check(live.snapshot.wear == 0 and live.snapshot.broken == false, 'A9-' .. i .. ' 开局满编：实测 wear=' .. live.snapshot.wear .. ' broken=' .. tostring(live.snapshot.broken) .. '（全新鹿砦开局就该有效）')
			check(live.snapshot.durability == GC.TRAP.durability and live.snapshot.durability == GC.TRAP.startDurability, 'A10-' .. i .. ' 耐久三方对账：实测 ' .. live.snapshot.durability .. ' == TRAP.durability ' .. GC.TRAP.durability .. ' == TRAP.startDurability ' .. GC.TRAP.startDurability)
			check(live.snapshot.triggerCount == 0, 'A11-' .. i .. ' 开局累计踩过 0 名（实测 ' .. live.snapshot.triggerCount .. '）')
		end
	end
	check(TP.trapById('WEST_SALT_TOWER') == nil, 'A12 旧盐田塔 id 在陷阱册里查无此人（trapById 返回 nil）—— 陷阱不是塔，不会冒充它')
else
	fails = fails + 1
	lines[#lines + 1] = 'FAIL A 段：场景没建起来，建台账无从裁决'
end
flush('A')

--------------------------------------------------------------------------
-- B. 减速真生效（含值域、与配置常量的容差对账、半径外对照组）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== B. 减速真生效 ==='
local trapB = mkTrap(1)
local eIn = mkEnemy('SCOUT', TRAP_X - 45, 'W')
local eOutB = mkEnemy('SCOUT', TRAP_X + 200, 'W')
local xIn0 = eIn.x
local xOut0 = eOutB.x
local xMid = eIn.x
for i = 1, 30 do
	trapB:tick(DT, { eIn, eOutB })
	eIn:update(DT, {})
	eOutB:update(DT, {})
	if i == 15 then
		xMid = eIn.x
	end
end
local secsB = 30 * DT
local distIn = eIn.x - xIn0
local rateIn = distIn / secsB
local distOut = eOutB.x - xOut0
local rateOut = distOut / secsB

check(eIn.slowed == true, 'B1 带子里的斥候 slowed == true（实测 ' .. tostring(eIn.slowed) .. '）')
check(eIn.slowRemain > 0 and eIn.slowRemain <= TP.SLOW_GRACE_SECONDS, 'B2 减速余量值域：实测 slowRemain=' .. fmt2(eIn.slowRemain) .. ' 落在 (0, 余量 ' .. TP.SLOW_GRACE_SECONDS .. '] 之内 —— 不是「卡满值」也不是「已经过期」')
check(nearTol(rateIn, WANT_RATE, 0.5), 'B3 核心断言：实测位移/秒 ' .. fmt2(rateIn) .. ' == moveSpeed ' .. GC.ENEMIES.SCOUT.moveSpeed .. ' × slowScale ' .. GC.TRAP.slowScale .. ' = ' .. fmt2(WANT_RATE) .. '（容差 0.5）')
check(nearTol(xMid - xIn0, distIn / 2, 2), 'B4 半程已在动：15 帧走了 ' .. fmt2(xMid - xIn0) .. ' ≈ 全程 ' .. fmt2(distIn) .. ' 的一半 —— 减速是持续状态，不是开头一次性推一把')
check(rateOut > rateIn, 'B5 方向断言：半径外那名的速率 ' .. fmt2(rateOut) .. ' 明显高于带子里的 ' .. fmt2(rateIn) .. '（同种同帧数，差别只能来自陷阱）')
check(eOutB.slowed == false and eOutB.slowRemain == 0, 'B6 对照组：半径外的贼兵 slowed == false 且 slowRemain == 0（实测 ' .. tostring(eOutB.slowed) .. ' / ' .. eOutB.slowRemain .. '）')
check(nearTol(rateOut, GC.ENEMIES.SCOUT.moveSpeed, 0.5), 'B7 对照组量对：半径外实测 ' .. fmt2(rateOut) .. ' == 原 moveSpeed ' .. GC.ENEMIES.SCOUT.moveSpeed .. ' ⇒ B3 的 66 不是「索敌/位移整个坏了」的假绿')
check(trapB.snapshot.wear == 1, 'B8 同帧两名只有一名踩上：wear == 1（实测 ' .. trapB.snapshot.wear .. '），半径外那名不消耗木头')
flush('B')

--------------------------------------------------------------------------
-- C. 掉血真发生且量对（穿带一趟 = damagePerSecond × 实际暴露秒）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== C. 掉血真发生且量对 ==='
local trapC = mkTrap(1)
local eCross = mkEnemy('SCOUT', TRAP_X - GC.TRAP.radius - 10, 'W')
local dmgSum = 0
local exposedFrames = 0
for _ = 1, 400 do
	local hpBefore = eCross.hp
	trapC:tick(DT, { eCross })
	local applied = hpBefore - eCross.hp
	if applied > 0 then
		exposedFrames = exposedFrames + 1
		dmgSum = dmgSum + applied
	end
	eCross:update(DT, {})
	if exposedFrames > 0 and eCross.x > TRAP_X + GC.TRAP.radius then
		break
	end
end
local exposedSecs = exposedFrames * DT
local wantDmg = GC.TRAP.damagePerSecond * exposedSecs
local pct = dmgSum / GC.ENEMIES.SCOUT.maxHp * 100
local wantCrossSecs = BAND_W / WANT_RATE

check(dmgSum > 0, 'C1 掉血真发生：穿带一趟累计 ' .. fmt2(dmgSum) .. ' 血（> 0）')
check(nearTol(dmgSum, wantDmg, 0.05), 'C2 量对：累计 ' .. fmt2(dmgSum) .. ' == damagePerSecond ' .. GC.TRAP.damagePerSecond .. ' × 暴露秒 ' .. fmt2(exposedSecs) .. ' = ' .. fmt2(wantDmg) .. '（容差 0.05）')
check(nearTol(pct, 36, 2), 'C3 平衡口径复核：斥候 90 血穿带掉 ' .. fmt1(pct) .. '% ≈ 契约写的 36%（容差 2 个百分点）')
check(nearTol(exposedSecs, wantCrossSecs, 0.1), 'C4 路程口径：暴露 ' .. fmt2(exposedSecs) .. ' 秒 ≈ 带宽 ' .. BAND_W .. ' / 减速后速率 ' .. fmt2(WANT_RATE) .. ' = ' .. fmt2(wantCrossSecs) .. '（容差 0.1）')
check(eCross.terrainDamageTaken > 0 and near(eCross.terrainDamageTaken, dmgSum), 'C5 两本账对得上：Enemy.terrainDamageTaken ' .. fmt2(eCross.terrainDamageTaken) .. ' == 陷阱侧累计 ' .. fmt2(dmgSum) .. '，实际作用 ' .. eCross.terrainHits .. ' 帧 == 暴露帧数 ' .. exposedFrames)
check(nearTol(eCross.hp + dmgSum, GC.ENEMIES.SCOUT.maxHp, 0.001), 'C6 血条账：剩血 ' .. fmt2(eCross.hp) .. ' + 掉血 ' .. fmt2(dmgSum) .. ' == maxHp ' .. GC.ENEMIES.SCOUT.maxHp)
check(eCross.dead == false, 'C7 一趟磨不死斥候（剩 ' .. fmt2(eCross.hp) .. ' 血）—— 陷阱是「滩头削薄」，不是滩头秒杀')

local eOutC = mkEnemy('SCOUT', TRAP_X + 200, 'W')
for _ = 1, 60 do
	trapC:tick(DT, { eOutC })
	eOutC:update(DT, {})
end
check(eOutC.terrainHits == 0 and eOutC.terrainDamageTaken == 0, 'C8 对照组：半径外的贼兵 terrainHits == 0、累计地形伤 == 0（实测 ' .. eOutC.terrainHits .. ' / ' .. eOutC.terrainDamageTaken .. '）')
check(near(eOutC.hp, GC.ENEMIES.SCOUT.maxHp), 'C9 对照组量对：半径外满血 ' .. fmt2(eOutC.hp) .. ' == 90 ⇒ C1 的掉血真是「踩上了」，不是陷阱无条件放毒')
check(eOutC.x > TRAP_X + 200, 'C10 对照组画面侧：它照旧朝宗祠推进（x ' .. rnd(eOutC.x) .. '），陷阱没把人钉死在原地')
flush('C')

--------------------------------------------------------------------------
-- D. 绕过格挡（正面对账 + 刀伤对照组 + 生成 Lua 的源码断言）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== D. 绕过格挡 ==='
local dSam = mkEnemy('SAMURAI', TRAP_X, 'W')
dSam.hp = 5000
for _ = 1, 300 do
	dSam:terrainDamage(10)
end
check(near(dSam.hp, 2000), 'D1 核心断言：300 次 × 10 地形伤后剩血 ' .. fmt2(dSam.hp) .. ' == 5000 - 300×10 = 2000（一分不省 ⇒ 格挡没参与）')
check(near(dSam.terrainDamageTaken, 3000) and dSam.terrainHits == 300, 'D2 账目自洽：terrainDamageTaken ' .. fmt2(dSam.terrainDamageTaken) .. ' / terrainHits ' .. dSam.terrainHits .. ' == 3000 / 300')

local dBlade = mkEnemy('SAMURAI', TRAP_X, 'W')
dBlade.hp = 5000
for _ = 1, 300 do
	dBlade:takeDamage(10)
end
local bladeLoss = 5000 - dBlade.hp
check(bladeLoss < 3000 and bladeLoss > 2500, 'D3 对照组（证明格挡机制活着、我的台架看得见它）：300 次刀伤实掉 ' .. fmt2(bladeLoss) .. ' < 3000，省下 ' .. fmt2(3000 - bladeLoss) .. ' ≈ 格挡 ' .. rnd((3000 - bladeLoss) / 5) .. ' 次（parryRatio ' .. GC.ENEMIES.SAMURAI.parryRatio .. ' × 300 ≈ 66）')
check(dBlade.terrainHits == 0, 'D4 两本账不串：刀伤不写 terrainHits（实测 ' .. dBlade.terrainHits .. '）')

-- ⚠ entry 脚本里没有 `projectDir`（那是 execute_command Lua 模式才有的全局），
--   拿它拼路径会 Path(nil, …) 当场炸；一律用上面 searchPaths[1] 取到的 projectRoot。
local enemyLua = Content:load(Path(projectRoot, 'src/entities/Enemy.lua'))
check(enemyLua ~= nil, 'D5 生成的 src/entities/Enemy.lua 可读（源码断言的根据）')
local tb = enemyLua ~= nil and enemyLua:find('function Enemy.prototype.terrainDamage(self, amount)', 1, true) or nil
check(tb ~= nil, 'D6 生成 Lua 里确有 terrainDamage（接线存在，不是只写在 TS 注释里）')
local tblock = ''
if tb ~= nil then
	local nx = enemyLua:find('\nfunction Enemy.prototype.', tb + 10, true)
	tblock = enemyLua:sub(tb, nx ~= nil and (nx - 1) or #enemyLua)
end
check(tblock:find('self:collapse()', 1, true) ~= nil, 'D7 源码断言：terrainDamage 的死亡分支调 self:collapse() —— 复用既有倒地路径，不自造一套')
check(tblock:find('takeDamage', 1, true) == nil, 'D8 源码断言：terrainDamage 全程不调 takeDamage ⇒ 绕过格挡是结构性的，不靠运气')
check(tblock:find('parryFlash', 1, true) == nil, 'D9 源码断言：terrainDamage 不碰 parryFlash ⇒ 不会把「踩到木头」误报成「被挡下」的钢青闪')
check(tblock:find('flash', 1, true) == nil, 'D10 源码断言：terrainDamage 不调 HitFlashFx ⇒ 地形伤不借刀伤的闪色（表现层与刀伤可辨）')
local ss = enemyLua ~= nil and enemyLua:find('function Enemy.prototype.speedScale(self)', 1, true) or nil
local sblock = ''
if ss ~= nil then
	local nx2 = enemyLua:find('\nfunction Enemy.prototype.', ss + 10, true)
	sblock = enemyLua:sub(ss, nx2 ~= nil and (nx2 - 1) or #enemyLua)
end
check(sblock:find('h * s', 1, true) ~= nil, 'D11 源码断言：speedScale() 已是提速 × 减速的相乘合成（实测函数体含 "h * s"）')
-- 登记（不是要求）：既有不一致 —— 收银退兵那行没乘 speedScale。本次按契约不动它，
-- 若日后有人统一了，这条会当场 FAIL 提醒把契约一起升级。
check(enemyLua ~= nil and enemyLua:find('cfg0.moveSpeed * 1.3 * dt', 1, true) ~= nil, 'D12 登记既有事实：退兵位移行仍是 cfg0.moveSpeed * 1.3 * dt（未乘 speedScale）—— 越界改它等于动退兵节奏，本次不碰')

local dPin = mkEnemy('SCOUT', TRAP_X, 'W')
dPin.hp = 5
dPin:terrainDamage(10)
local hitsAfterDeath = dPin.terrainHits
dPin:terrainDamage(10)
dPin:terrainDamage(0)
check(dPin.dead == true and near(dPin.hp, 0), 'D13 少量血被地形伤打死：dead == true、hp == ' .. fmt2(dPin.hp))
check(dPin.terrainHits == hitsAfterDeath, 'D14 死人不再吃地形伤：terrainHits 停在 ' .. dPin.terrainHits .. '（打死之后两次调用没加账）')
check(near(dPin.slowRemain, 0) and dPin.slowed == false, 'D15 倒地即摘减速：实测 slowRemain=' .. fmt2(dPin.slowRemain) .. ' slowed=' .. tostring(dPin.slowed) .. ' —— 探针不会读到「尸体仍在减速」的矛盾账')
flush('D')

--------------------------------------------------------------------------
-- E. 磨损与失效（同一人连踩只扣一次 / 磨穿后彻底断效 / 对照组）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== E. 磨损与失效 ==='
local trapE = mkTrap(1)
local eStay = mkEnemy('SCOUT', TRAP_X - 45, 'W')
for _ = 1, 40 do
	trapE:tick(DT, { eStay })
	eStay:update(DT, {})
end
check(trapE.snapshot.wear == 1 and trapE.snapshot.triggerCount == 1, 'E1 同一人连踩 40 帧只扣一次：wear ' .. trapE.snapshot.wear .. ' / triggerCount ' .. trapE.snapshot.triggerCount)
check(trapE.contactCount == 1, 'E2 名册账：contactCount == 1（实测 ' .. trapE.contactCount .. '）—— 他还站在带子里')

local trapF = mkTrap(1)
local wearMid = -1
local slowedMid = false
local hpMid = -1
for i = 1, 12 do
	local ei = mkEnemy('SCOUT', TRAP_X - 45, 'W')
	trapF:tick(DT, { ei })
	ei:update(DT, {})
	if i == 6 then
		wearMid = trapF.snapshot.wear
		slowedMid = ei.slowed
		hpMid = ei.hp
	end
end
local snapF = trapF.snapshot
check(wearMid == 6 and slowedMid == true and hpMid < GC.ENEMIES.SCOUT.maxHp, 'E3 半程已在动：磨到第 6 名时 wear ' .. wearMid .. '、第 6 名仍被减速（slowed ' .. tostring(slowedMid) .. '、剩血 ' .. fmt2(hpMid) .. '）—— 不是到最后一刻才生效')
check(snapF.wear == 12 and snapF.durability == 12, 'E4 磨穿：wear ' .. snapF.wear .. ' == durability ' .. snapF.durability)
check(snapF.broken == true, 'E5 磨穿即报废：broken == true（实测 ' .. tostring(snapF.broken) .. '）')
check(snapF.triggerCount == snapF.wear, 'E6 两本账对账：triggerCount ' .. snapF.triggerCount .. ' == wear ' .. snapF.wear .. '（每人踩满一次扣 1）')

local e13 = mkEnemy('SCOUT', TRAP_X - 45, 'W')
local hp13 = e13.hp
for _ = 1, 5 do
	trapF:tick(DT, { e13 })
	e13:update(DT, {})
end
check(e13.slowed == false and e13.slowRemain == 0, 'E7 报废后不再减速：第 13 名实测 slowed ' .. tostring(e13.slowed) .. ' / slowRemain ' .. e13.slowRemain)
check(near(e13.hp, hp13), 'E8 报废后不再掉血：第 13 名剩血 ' .. fmt2(e13.hp) .. ' == 起手 ' .. fmt2(hp13))
check(trapF.snapshot.wear == 12 and trapF.snapshot.triggerCount == 12 and trapF.contactCount == 0, 'E9 报废后账目冻结：wear ' .. trapF.snapshot.wear .. ' / triggerCount ' .. trapF.snapshot.triggerCount .. ' / contactCount ' .. trapF.contactCount)
check(e13.x > TRAP_X - 45, 'E10 对照组：第 13 名照旧自己往前走（x ' .. rnd(e13.x) .. '）⇒ E7/E8 的「没效果」是陷阱断了，不是他被别的东西钉住')

local trapCtl = mkTrap(1)
local eCtl = mkEnemy('SCOUT', TRAP_X - 45, 'W')
trapCtl:tick(DT, { eCtl })
check(eCtl.slowed == true and eCtl.hp < GC.ENEMIES.SCOUT.maxHp, 'E11 对照组（全新陷阱同场同帧）：slowed ' .. tostring(eCtl.slowed) .. '、剩血 ' .. fmt2(eCtl.hp) .. ' ⇒ E7~E9 确实是「这座坏了」，不是整套机制坏了')
local trapEast = mkTrap(2)
local eEast = mkEnemy('SCOUT', GC.TRAP.SLOTS[2].x, 'E')
trapEast:tick(DT, { eEast })
check(eEast.slowed == true and eEast.hp < GC.ENEMIES.SCOUT.maxHp, 'E12 东滩那座同样咬人：x ' .. GC.TRAP.SLOTS[2].x .. ' 上的贼兵 slowed ' .. tostring(eEast.slowed) .. '、剩血 ' .. fmt2(eEast.hp))
flush('E')

--------------------------------------------------------------------------
-- F. 重布（满血复位 + 效果恢复 + 磨损文案真的随状态变）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== F. 重布 ==='
local rearmRet = trapF:rearm()
local snapR = trapF.snapshot
check(rearmRet == true, 'F1 rearm() 对已报废的一座返回 true（实测 ' .. tostring(rearmRet) .. '）—— 本次真的改变了状态')
check(snapR.wear == 0 and snapR.broken == false, 'F2 满血复位：wear ' .. snapR.wear .. ' / broken ' .. tostring(snapR.broken))
check(snapR.durability == GC.TRAP.durability, 'F3 耐久没被改写：' .. snapR.durability .. ' == 配置 ' .. GC.TRAP.durability)
check(snapR.triggerCount == 12, 'F4 历史累计账不清零：triggerCount 仍 ' .. snapR.triggerCount .. '（重布补的是木头，不是抹掉战史）')
local eAfter = mkEnemy('SCOUT', TRAP_X - 45, 'W')
trapF:tick(DT, { eAfter })
check(eAfter.slowed == true and eAfter.hp < GC.ENEMIES.SCOUT.maxHp, 'F5 效果恢复：重布后第一名又被减速掉血（slowed ' .. tostring(eAfter.slowed) .. '、剩血 ' .. fmt2(eAfter.hp) .. '）')
check(trapF.snapshot.wear == 1, 'F6 重布后从头开始磨：wear ' .. trapF.snapshot.wear)
-- rearm() 的返回值语义：本次调用是否真的改变了状态（旧的/坏的 → true；本来就全新 → false）
local rearmAgain = trapF:rearm()
check(rearmAgain == true and trapF.snapshot.wear == 0, 'F7 有磨损时重布：返回 ' .. tostring(rearmAgain) .. ' 且 wear 清零成 ' .. trapF.snapshot.wear)
local rearmPristine = trapF:rearm()
check(rearmPristine == false and trapF.snapshot.wear == 0, 'F8 对全新的一座重布：返回 ' .. tostring(rearmPristine) .. '（没改变状态）、wear 仍 ' .. trapF.snapshot.wear .. '，调用方据此换一套 toast 说法')

local visTxtFresh = trapCtl.wearText
local visSnap = trapCtl.snapshot
check(visSnap.wear == 1 and visTxtFresh ~= '' and visTxtFresh:find('余') ~= nil, 'F9 磨损的视觉差别（探针出口）：磨 1 点后状态字 "' .. visTxtFresh .. '"（含「余」），全新时是空串')
for _ = 1, 11 do
	local ev = mkEnemy('SCOUT', TRAP_X - 45, 'W')
	trapCtl:tick(DT, { ev })
	ev:update(DT, {})
end
check(trapCtl.snapshot.broken == true and trapCtl.wearText:find('已废') ~= nil, 'F10 报废的视觉差别：状态字 "' .. trapCtl.wearText .. '"（含「已废」）——「看不出坏了」等于机制不存在')
check(trapCtl:rearm() == true and trapCtl.wearText == '', 'F11 重布后状态字收回：wearText 回到空串（实测 "' .. trapCtl.wearText .. '"）')
flush('F-iso')

--------------------------------------------------------------------------
-- G. 经验不分裂（陷阱杀人 → 走既有倒地路径 → settleEnemyDeath 照数入账）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== G. 经验不分裂 ==='
local player = GSNC.RogueProbe.player
local trapG = mkTrap(1)
local eKill = mkEnemy('SCOUT', TRAP_X, 'W')
local kills0 = gs.totalKills
local silver0G = gs.silver
local xp0 = gs.playerXp
local level0 = gs.playerLevel
local framesG = 0
for i = 1, 400 do
	trapG:tick(0.05, { eKill })
	framesG = i
	if eKill.dead then
		break
	end
end
check(eKill.dead == true and near(eKill.hp, 0), 'G1 陷阱真能磨死一名斥候：dead ' .. tostring(eKill.dead) .. '、hp ' .. fmt2(eKill.hp) .. '（' .. framesG .. ' 帧 × 0.05 秒）')
check(eKill.dying > 0 and eKill.escaped == false, 'G2 走的是既有倒地路径：dying ' .. fmt2(eKill.dying) .. ' > 0、escaped ' .. tostring(eKill.escaped) .. ' —— 不是自造一套「凭空消失」')
check(gs.totalKills == kills0 + 1, 'G3 击杀数入账：totalKills ' .. kills0 .. ' → ' .. gs.totalKills)
check(gs.silver == silver0G + GC.ENEMIES.SCOUT.rewardSilver, 'G4 赏银走既有那份：silver ' .. silver0G .. ' → ' .. gs.silver .. '（+ rewardSilver ' .. GC.ENEMIES.SCOUT.rewardSilver .. '）')
local wantXp = GSNC.killXpOf(GC.ENEMIES.SCOUT.maxHp)
check(wantXp == rnd(GC.ENEMIES.SCOUT.maxHp * GC.PLAYER_XP.xpPerHp), 'G5 经验口径复核：killXpOf(90) ' .. wantXp .. ' == round(maxHp 90 × xpPerHp ' .. GC.PLAYER_XP.xpPerHp .. ')')
if player ~= nil then
	local reward = GSNC.settleEnemyDeath(eKill, player)
	check(reward.xp == wantXp, 'G6 核心断言：陷阱杀死的贼兵经 settleEnemyDeath 结算出 ' .. reward.xp .. ' 经验 == killXpOf 的期望 ' .. wantXp)
	check(reward.levels == 0 and gs.playerLevel == level0, 'G7 这一笔不该顺手升级：levels ' .. reward.levels .. '、等级仍 ' .. gs.playerLevel)
	check(gs.playerXp - xp0 == wantXp, 'G8 经验账本真涨了：playerXp ' .. xp0 .. ' → ' .. gs.playerXp .. '（+' .. (gs.playerXp - xp0) .. '）')
	local again = GSNC.settleEnemyDeath(eKill, player)
	check(again.xp == 0, 'G9 同一具尸体只认一次：二次结算 xp ' .. again.xp .. '（台账兜住了）')
	local eAlive = mkEnemy('SCOUT', TRAP_X + 300, 'W')
	for _ = 1, 60 do
		trapG:tick(DT, { eAlive })
		eAlive:update(DT, {})
	end
	local noReward = GSNC.settleEnemyDeath(eAlive, player)
	check(eAlive.dead == false and near(eAlive.hp, GC.ENEMIES.SCOUT.maxHp), 'G10 对照组：半径外那名没死（dead ' .. tostring(eAlive.dead) .. '、hp ' .. fmt2(eAlive.hp) .. '）')
	check(noReward.xp == 0, 'G11 对照组：没死的贼兵结算 0 经验（实测 ' .. noReward.xp .. '）⇒ G6 的 11 点不是「谁都给经验」')
else
	fails = fails + 1
	lines[#lines + 1] = 'FAIL G6~G11：RogueProbe.player 缺席，单点结算无从裁决'
end
flush('G')

--------------------------------------------------------------------------
-- H. 撤塔后焦点归还盐田（用 toast 文案正面裁决）+ 盐田第三档真走裸 throwSilver
--------------------------------------------------------------------------
lines[#lines + 1] = '=== H. 焦点归还 + 重布接线 ==='
local hud = GSNC.RogueProbe.hud
if not bootOk or hud == nil or player == nil then
	fails = fails + 1
	lines[#lines + 1] = 'FAIL H 段：场景 / hud / player 未就位，焦点裁决无从进行'
else
	local toastOf = function()
		return hud.toastLabel.text
	end
	-- H-1 塔册结构：1 座地面塔 + 2 门顶炮，盐田塔已整条撤掉
	local ground = 0
	local mounted = 0
	local groundId = ''
	local groundX = -1
	local saltTowerFound = ''
	for i = 1, #gs.towers do
		local t = gs.towers[i]
		if t.gateMount ~= nil then
			mounted = mounted + 1
		else
			ground = ground + 1
			groundId = tostring(t.id)
			groundX = t.x
		end
		if t.id == 'WEST_SALT_TOWER' or t.id == 'EAST_SALT_TOWER' then
			saltTowerFound = saltTowerFound .. tostring(t.id) .. ','
		end
	end
	check(#gs.towers == 3, 'H1 塔册总数：gs.towers ' .. #gs.towers .. ' 条 == 3（1 地面 + 2 门顶）')
	check(ground == 1 and mounted == 2, 'H2 组成对账：地面塔 ' .. ground .. ' 座、门顶炮 ' .. mounted .. ' 门')
	check(groundId == 'INNER_TOWER' and groundX == 2770, 'H3 唯一地面敌台仍是内城炮台：id ' .. groundId .. ' / x ' .. groundX)
	check(saltTowerFound == '', 'H4 两座盐田炮台已整条撤掉（塔册里查无 WEST/EAST_SALT_TOWER，实测 "' .. saltTowerFound .. '"）')
	check(TP.trapById('WEST_SALT_TRAP') ~= nil and TP.trapById('EAST_SALT_TRAP') ~= nil, 'H5 陷阱在册而不在塔册 ⇒ towerFocusAt 天生看不见它')

	-- H-6 焦点仲裁机制本身还活着：站在 INNER_TOWER 脚下按 [E] 出的是炮台话术
	player.x = 2770
	hud.callbacks:onInteract(1)
	local toastTower = toastOf()
	check(toastTower:find('还没修筑') ~= nil, 'H6 正面对照：站在 2770 按 [E] 的第二档，toast = "' .. toastTower .. '"（含「还没修筑」）⇒ 塔焦点仲裁还活着，H7 的 nil 不是「整套裁决坏了」')

	-- H-7 原盐田塔旧址（1620）：焦点已归还，谁也没抢
	player.x = 1620
	local westTrap = TP.trapById('WEST_SALT_TRAP')
	local wearBefore = westTrap.snapshot.wear
	local silverBefore = gs.silver
	hud.callbacks:onInteract(1)
	local toastOld = toastOf()
	check(toastOld:find('请靠近') ~= nil, 'H7 结案断言：站在西滩原炮台址 x=1620 按 [E]，toast = "' .. toastOld .. '" —— 出的是「没有可交互对象」，不再是炮台面板（用户那句「盐场交互实际上是给炮台了」的确切位置）')
	check(westTrap.snapshot.wear == wearBefore and gs.silver == silverBefore, 'H8 1620 上既没起工程也没扣银：wear ' .. westTrap.snapshot.wear .. ' / silver ' .. gs.silver)
	check(player:findNearestLandmark() == nil, 'H9 几何事实：x=1620 不在任何地标 95 内（findNearestLandmark 实测 nil）—— 陷阱立在滩上，盐田面板的中心在 ' .. GC.MAP_LANDMARKS.WEST_SALT_FLAT.x)

	-- H-10 盐田中心：面板归还给盐田，第三档真去重布鹿砦（不占工匠）
	player.x = GC.MAP_LANDMARKS.WEST_SALT_FLAT.x
	check(player:findNearestLandmark() == 'WEST_SALT_FLAT', 'H10 站在盐田中心 x=' .. player.x .. ' 量到的是 WEST_SALT_FLAT（实测 ' .. tostring(player:findNearestLandmark()) .. '）')
	-- 先把这座磨穿，好让「重布」有东西可补
	for _ = 1, 12 do
		local eb = mkEnemy('SCOUT', TRAP_X - 45, 'W')
		westTrap:tick(DT, { eb })
		eb:update(DT, {})
	end
	check(westTrap.snapshot.broken == true, 'H11 前置：西滩鹿砦已被磨穿（broken ' .. tostring(westTrap.snapshot.broken) .. '、wear ' .. westTrap.snapshot.wear .. '）')
	local silverR0 = gs.silver
	hud.callbacks:onInteract(2)
	local donMid = gs:donationOf('TRAP:WEST_SALT_TRAP')
	local toastMid = toastOf()
	check(gs.silver == silverR0 - GC.SILVER_BAG, 'H12 第一袋投下去：silver ' .. silverR0 .. ' → ' .. gs.silver .. '（袋重 SILVER_BAG ' .. GC.SILVER_BAG .. '）')
	check(donMid == GC.SILVER_BAG, 'H13 捐银池 key 用的是 TRAP: 前缀：donationOf("TRAP:WEST_SALT_TRAP") == ' .. donMid .. '（未到位，故尚未重布）')
	check(westTrap.snapshot.broken == true and toastMid:find('重布鹿砦') ~= nil, 'H14 未到全额不提前生效、但 toast 已认下这笔：仍 broken ' .. tostring(westTrap.snapshot.broken) .. '，toast = "' .. toastMid .. '"（含「重布鹿砦」）')
	hud.callbacks:onInteract(2)
	local toastRearm = toastOf()
	check(westTrap.snapshot.wear == 0 and westTrap.snapshot.broken == false, 'H15 第二袋到位即重布：wear ' .. westTrap.snapshot.wear .. ' / broken ' .. tostring(westTrap.snapshot.broken))
	check(gs:donationOf('TRAP:WEST_SALT_TRAP') == 0, 'H16 到位后池子清空：donationOf == ' .. gs:donationOf('TRAP:WEST_SALT_TRAP'))
	check(toastRearm:find('鹿砦已重布') ~= nil, 'H17 toast 说的是鹿砦："' .. toastRearm .. '"')
	-- 关键区别：场上零工匠时重布照样成功（裸 throwSilver），而开垦被工匠闸拦住
	local hasBuilderGate = GC.BUILD_REQUIRES_BUILDER == true
	check(hasBuilderGate, 'H18 前提成立：BUILD_REQUIRES_BUILDER == true ⇒ H19 的拦截不是白拦')
	local silverR1 = gs.silver
	check(silverR1 >= GC.SILVER_BAG, 'H19 前提成立：剩银 ' .. silverR1 .. ' >= 一袋 ' .. GC.SILVER_BAG .. ' ⇒ 下面的「没扣钱」不是因为穷')
	hud.callbacks:onInteract(1)
	local toastReclaim = toastOf()
	check(toastReclaim:find('筑城工匠') ~= nil, 'H20 对照组（同一座盐田、同一个零工匠场面）：开垦档 toast = "' .. toastReclaim .. '"（含「筑城工匠」）⇒ 场上当真没有工匠')
	check(gs.silver == silverR1 and gs:donationOf('RECLAIM:WEST_SALT_FLAT') == 0, 'H21 对照组账：开垦被拦在扣钱之前 —— silver 仍 ' .. gs.silver .. '、RECLAIM 池 ' .. gs:donationOf('RECLAIM:WEST_SALT_FLAT'))
	-- 提前补强：全新的一座也允许重布，但 toast 要说清当前磨损
	local silverR2 = gs.silver
	hud.callbacks:onInteract(2)
	hud.callbacks:onInteract(2)
	local toastPre = toastOf()
	local spentPre = silverR2 - gs.silver
	check(westTrap.snapshot.wear == 0, 'H22 全新的一座也允许提前补强：wear 仍 ' .. westTrap.snapshot.wear)
	check(toastPre:find('提前补强') ~= nil, 'H23 提前补强的 toast 说清了状态："' .. toastPre .. '"')
	check(spentPre == GC.TRAP.rearmCost, 'H24 两袋恰好凑成 rearmCost：实扣 ' .. spentPre .. ' == TRAP.rearmCost ' .. GC.TRAP.rearmCost .. '（袋重 ' .. GC.SILVER_BAG .. '）')
	player.x = GC.PLAYER.startX
end
flush('H')

--------------------------------------------------------------------------
-- I. 炮台数值未被牵连 + TRAP 契约数值未被顺手调
--------------------------------------------------------------------------
lines[#lines + 1] = '=== I. 契约数值对账 ==='
check(#GC.TOWER_SLOTS == 1, 'I1 TOWER_SLOTS 只剩 1 条（实测 ' .. #GC.TOWER_SLOTS .. '）')
local ts1 = GC.TOWER_SLOTS[1]
check(ts1.id == 'INNER_TOWER' and ts1.x == 2770 and ts1.defaultType == 'CANNON', 'I2 那一条仍是 INNER_TOWER @2770 / CANNON（实测 ' .. tostring(ts1.id) .. ' / ' .. ts1.x .. ' / ' .. tostring(ts1.defaultType) .. '）')
check(ts1.unlockCost == 12 and ts1.unlocked == false, 'I3 unlockCost 仍 12、开局仍未解锁（实测 ' .. ts1.unlockCost .. ' / ' .. tostring(ts1.unlocked) .. '）')
local cn = GC.TOWER_STATS.CANNON
check(cn.name == '佛郎机炮台' and cn.damage == 78 and cn.splashRadius == 130 and cn.cooldown == 2.8, 'I4 炮台数值一字未动：' .. cn.name .. ' / damage ' .. cn.damage .. ' / splashRadius ' .. cn.splashRadius .. ' / cooldown ' .. cn.cooldown)
check(cn.baseHp == 560 and cn.range == 560 and cn.upgradeCost == 14 and cn.garrisonSlots == 1, 'I5 炮台其余字段一字未动：baseHp ' .. cn.baseHp .. ' / range ' .. cn.range .. ' / upgradeCost ' .. cn.upgradeCost .. ' / garrisonSlots ' .. cn.garrisonSlots)
local tr = GC.TRAP
check(tr.radius == 60 and tr.slowScale == 0.55 and tr.damagePerSecond == 18, 'I6 陷阱契约未被顺手调：radius ' .. tr.radius .. ' / slowScale ' .. tr.slowScale .. ' / damagePerSecond ' .. tr.damagePerSecond)
check(tr.durability == 12 and tr.rearmCost == 4 and tr.startDurability == 12, 'I7 耐久与银价未被顺手调：durability ' .. tr.durability .. ' / rearmCost ' .. tr.rearmCost .. ' / startDurability ' .. tr.startDurability)
check(tr.bodyWidth == 54 and tr.bodyHeight == 30 and tr.color == 0xff8b6f47 and tr.borderColor == 0xff4a3b28, 'I8 程序化画法参数与配置对账：bodyWidth ' .. tr.bodyWidth .. ' / bodyHeight ' .. tr.bodyHeight .. ' / color ' .. string.format('0x%08x', tr.color) .. ' / borderColor ' .. string.format('0x%08x', tr.borderColor))
-- 契约里那三条平衡账（斥候 36% / 精锐 20% / 统领 7%）用配置自己复算一遍，防漂移
local scoutSecs = BAND_W / (GC.ENEMIES.SCOUT.moveSpeed * tr.slowScale)
local samSecs = BAND_W / (GC.ENEMIES.SAMURAI.moveSpeed * tr.slowScale)
local bossSecs = BAND_W / (GC.ENEMIES.BOSS.moveSpeed * tr.slowScale)
local scoutPct = scoutSecs * tr.damagePerSecond / GC.ENEMIES.SCOUT.maxHp * 100
local samPct = samSecs * tr.damagePerSecond / GC.ENEMIES.SAMURAI.maxHp * 100
local bossPct = bossSecs * tr.damagePerSecond / GC.ENEMIES.BOSS.maxHp * 100
check(nearTol(scoutPct, 36, 1), 'I9 斥候口径复算：' .. fmt1(scoutPct) .. '% ≈ 契约 36%（' .. fmt2(scoutSecs) .. ' 秒 × 18 = ' .. fmt2(scoutSecs * tr.damagePerSecond) .. ' 血）')
check(nearTol(samPct, 20, 1), 'I10 精锐口径复算：' .. fmt1(samPct) .. '% ≈ 契约 20%（' .. fmt2(samSecs) .. ' 秒 → ' .. fmt2(samSecs * tr.damagePerSecond) .. ' 血）')
check(nearTol(bossPct, 7, 1), 'I11 统领口径复算：' .. fmt1(bossPct) .. '% ≈ 契约 7%（' .. fmt2(bossSecs) .. ' 秒 → ' .. fmt2(bossSecs * tr.damagePerSecond) .. ' 血）')
check(nearTol(scoutSecs, 1.82, 0.02) and nearTol(samSecs, 2.30, 0.02) and nearTol(bossSecs, 3.03, 0.02), 'I12 穿带秒数与契约注释对账：斥候 ' .. fmt2(scoutSecs) .. '/1.82、精锐 ' .. fmt2(samSecs) .. '/2.30、统领 ' .. fmt2(bossSecs) .. '/3.03')
check(#GC.TRAP.SLOTS == 2 and GC.TRAP.SLOTS[1].id == 'WEST_SALT_TRAP' and GC.TRAP.SLOTS[2].id == 'EAST_SALT_TRAP', 'I13 SLOTS 两条 id 逐字：' .. tostring(GC.TRAP.SLOTS[1].id) .. ' / ' .. tostring(GC.TRAP.SLOTS[2].id))
check(GC.MAP_LANDMARKS.WEST_SALT_FLAT.interactHint:find('重布滩头鹿砦') ~= nil, 'I14 interactHint 已承诺第三档："' .. GC.MAP_LANDMARKS.WEST_SALT_FLAT.interactHint .. '"')
check(TP.SLOW_GRACE_SECONDS > 0 and TP.SLOW_GRACE_SECONDS <= 0.5, 'I15 减速余量值域：' .. TP.SLOW_GRACE_SECONDS .. ' 秒 ∈ (0, 0.5] —— 坏了/重布后必须很快恢复脚程，不能挂成一整秒')
flush('I')

lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. fails)
Content:save(marker, table.concat(lines, '\n') .. '\n')
print('TRAP PROBE fails=' .. fails .. ' lines=' .. #lines)
