-- 驻塔炮手不弃塔 / 盐田开局可采 的回归探针（第十九轮用户四项之二，可持续复用）。
--
-- 用户原话：
--   1)「怪一到城门地下守炮的就下城了」
--   3)「盐农不去盐场采集，没有产生银两收益」
--
-- 定罪（改前的磁盘事实）：
--   A. Enemy 两处索敌（:522 贴身、:551 夜袭猎杀）只过滤了 `v.onWall`，**漏了 `v.garrisoned`**。
--      炮手的 x 被钉在 garrisonStandX（就是门楼正下方），贼兵一走到门下必然 |Δx| ≤ attackRange
--      ⇒ 100% 被索敌 ⇒ takeDamage 里无条件 `this.leaveTower()` 把她踢下塔 ⇒ 炮台失去驻兵、
--      从此不开火。原注释「贼打不到塔身，只会打到塔下的人」这个前提是**错的**：
--      Enemy 全仓零 'tower' 引用，它根本不打塔，它打的就是塔上那个人。
--   B. 盐田两片开局 level 0（GameState.reset 把所有 reclaimable 地块写成 0），
--      而 Villager.updateSaltWorker 的 `!yardReady` 分支让灶户白天空守宗祠 ⇒ 买了盐铲也零收益。
--      盐课司文案却承诺「置办【盐铲】→ 出城取盐」= 文案与机制割裂。
--
-- 手法沿用本仓库已验证的约定（_probe_wallgate.lua 的注释头，此处不重复踩）：
--   1) 隔离实例跑逻辑断言；类构造走 lualib.__TS__New；public get 在 Lua 里是属性不是方法；
--      调 TS 方法必须用冒号；帧精灵是 tickAnim 建的，造完先驱一帧；
--   2) 隔离实例必须自己挂父节点；
--   3) 每阶段落一次盘，终行 PASSED / FAILED n；轮询方要**等到终行**才算完。
--
-- 断言纪律（47/47 全绿却被一句「怎么是白框啊」打回之后定下的）：
--   ① 值域本身写进断言；② 实测数字进文案；③ 加一条「等于配置常量（容差）」对账；
--   ④ **每条「不该发生」的断言必须配一个对照组**——只断言「炮手没掉血」可能是
--      「索敌整个坏了」的假绿，所以必须同时证明平地的人照旧挨刀。
--   ⑤ 引用相等/不相等这种两边都可能假的比较一律不写。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GCM = require('src.config.GameConfig')
-- ⚠ require 回来的是**模块表**，配置对象在它下面的 GameConfig 字段里：
--   直接拿模块表读 GC.MAP_LANDMARKS 会得到 nil（既有探针的别名就是 `local GameConfig = GC.GameConfig`）
local GC = GCM.GameConfig
local GS = require('src.config.GameState')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')

local gs = GS.GameState.instance
local lualib = require('lualib_bundle')

-- ⚠ Content.searchPaths 是 Lua 表，索引起于 1：写 [0] 拿到 nil，Path(nil, …) 直接炸
-- （既有探针还带 `or Content.writablePath` 兜底，这里照拄）
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'guardpost.txt')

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

-- ⚠ 本仓库的 Lua 静态检查按「声明形参个数」实参，默认值靠 `tol or 0.01` 兜不住，
-- 所以把容差拆成两个具名函数。
local function near(a, b)
	return math.abs(a - b) <= 0.01
end

local function rnd(x)
	return math.floor(x + 0.5)
end

local GY = GC.GROUND_Y
local LM = GC.MAP_LANDMARKS

local world = Node()
world:addTo(Director.entry)

local function mkVillager(x, role)
	local v = lualib.__TS__New(VL.Villager, x, role)
	world:addChild(v.node)
	v:tickAnim(0.016)
	return v
end

local function mkEnemy(x, side)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, side)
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
		-- ⚠ Dora 把 TS 的**函数字段**转成 `function(____, ...)`：调用点生成冒号调用
		--   `ctx:onProduceResource("SILVER", gain, self.x)`，定义点多吞一个 self（实测
		--   GameScene.lua:3484 `onProduceResource = function(____, kind, amount, vx)`）。
		--   所以手写 Lua 的回调**必须多留一个首参占位**，否则参数整体错位一位：
		--   kind 收到 ctx 表、amount 收到 "SILVER"（上一轮就是这样假红了 1 条）。
		playerInAura = function(____, _) return false end,
		onProduceResource = function(____, _, _, _) end,
		onRepairBuilding = function(____, _, _) end,
		onSaltGathered = function(____, _) end,
		onCargoDropped = function(____, _) end,
	}
end

-- 塔上驻守的抬高契约：boardTower 的 lift 相对 GROUND_Y（与 boardWall 同源）
local LIFT = 120

--------------------------------------------------------------------------
-- A. 驻塔的人免疫平地近战，且挨打不弃塔
--------------------------------------------------------------------------
lines[#lines + 1] = '=== A. 驻塔炮手不弃塔（问题 1）==='
gs:reset()

-- A1 炮手站在门楼正下方，贼兵贴到同一 x：一刀都不该落到她身上
local gunner = mkVillager(LM.EAST_GATE.x, 'MILITIA')
gunner:boardTower('PROBE_TOWER', LM.EAST_GATE.x, LIFT)
check(gunner.garrisoned == true, string.format(
	'造台：驻塔后 garrisoned == true（garrisonTowerId %s）', tostring(gunner.garrisonTowerId)))
check(near(gunner.node.y, GY + LIFT), string.format(
	'造台：node.y = %g = GROUND_Y %g + lift %d（抬高契约是相对地平线）',
	gunner.node.y, GY, LIFT))

local raider = mkEnemy(LM.EAST_GATE.x, 'E')
check(math.abs(raider.x - gunner.x) <= GC.ENEMIES.SCOUT.attackRange, string.format(
	'造台前提：贼兵与炮手 |Δx| = %d ≤ 斥候攻击范围 %d —— 这正是「到城门地下」的形状',
	rnd(math.abs(raider.x - gunner.x)), GC.ENEMIES.SCOUT.attackRange))

local gunnerHp0 = gunner.hp
for _ = 1, 60 do
	gunner:update(0.016, mkCtx({ raider }, 'NIGHT'))
	raider:update(0.016, { gunner })
end
check(gunner.hp == gunnerHp0, string.format(
	'炮手一刀没挨（hp 保持 %d）—— 塔比栈道更高，平地的倭刀够不着', gunnerHp0))
check(gunner.garrisonTowerId == 'PROBE_TOWER', string.format(
	'⚠ 核心断言：炮手仍在塔上（garrisonTowerId = %s，不是 nil）—— 这就是用户要的「不下城」',
	tostring(gunner.garrisonTowerId)))
check(near(gunner.node.y, GY + LIFT), string.format(
	'画面侧证据：node.y 仍 %g，没有被踢回地面 %g（不是只改字段不动画面）', gunner.node.y, GY))

-- A2 对照组（防假绿）：站平地的人**必须**照旧挨刀。
--    若索敌整个坏了，A1 也会「没掉血」⇒ 没有这条对照，A1 的 PASS 一文不值。
--    ⚠ 上一版这里把对照做错了（探针造台错，不是产品 bug）：复用了 A1 里已经推进 60 帧的
--    raider，它的 x 早离开 EAST_GATE，与新建的族丁 |Δx| > 斥候 attackRange 50 ⇒ 索敌不到
--    ⇒ 平地人也「没挨刀」，这条对照直接假红。现在改成：**全新贼兵 + 同 x + IDLE**
--    （IDLE 不主动接敌，不会把「互砍」混进对照；放在宗祠一带也不会走着走着出了范围）
local footman = mkVillager(LM.ANCESTRAL_HALL.x, 'IDLE')
local biter = mkEnemy(LM.ANCESTRAL_HALL.x, 'E')
check(math.abs(biter.x - footman.x) <= GC.ENEMIES.SCOUT.attackRange, string.format(
	'对照组造台：|Δx| = %d ≤ 斥候攻击范围 %d（上一版就是栽在这一句不成立）',
	rnd(math.abs(biter.x - footman.x)), GC.ENEMIES.SCOUT.attackRange))
local footHp0 = footman.hp
for _ = 1, 30 do
	footman:update(0.016, mkCtx({ biter }, 'NIGHT'))
	biter:update(0.016, { footman })
end
check(footman.hp < footHp0, string.format(
	'对照组：平地族丁挨了刀（hp %d -> %d，掉 %d）⇒ 索敌本身是活的，A1 的免疫真是过滤生效',
	footHp0, footman.hp, footHp0 - footman.hp))

-- A3 夜袭猎杀（:551 那条过滤）：驻塔的不算「滞留城外的落单者」
gs:reset()
gs.phase = 'NIGHT'
local hunter = mkEnemy(LM.EAST_GATE.x + 120, 'E')
local keeper = mkVillager(LM.EAST_GATE.x, 'KUNG_FU')
keeper:boardTower('PROBE_TOWER_2', LM.EAST_GATE.x, LIFT)
check(gs.phase == 'NIGHT', '造台：gs.phase = NIGHT（猎杀分支读的是 GameState，不是 ctx）')
local keeperHp0 = keeper.hp
local huntRange = GC.ENEMY_HUNT_RANGE
check(math.abs(hunter.x - keeper.x) <= huntRange, string.format(
	'造台前提：|Δx| = %d ≤ 猎杀范围 %d —— 否则这条断言测不到猎杀分支',
	rnd(math.abs(hunter.x - keeper.x)), huntRange))
for _ = 1, 40 do
	keeper:update(0.016, mkCtx({ hunter }, 'NIGHT'))
	hunter:update(0.016, { keeper })
end
check(keeper.hp == keeperHp0 and keeper.garrisonTowerId == 'PROBE_TOWER_2', string.format(
	'夜袭猎杀跳过驻塔者（hp 保持 %d、仍在 %s）—— 她在塔上操炮，不是迷路',
	keeperHp0, tostring(keeper.garrisonTowerId)))

-- A4 takeDamage 直接调用（绕过索敌）：弃塔逻辑确实被摘掉了
local bruise = mkVillager(LM.INNER_GATE.x, 'MILITIA')
bruise:boardTower('PROBE_TOWER_3', LM.INNER_GATE.x, LIFT)
local bruiseHp0 = bruise.hp
bruise:takeDamage(10)
check(bruise.garrisonTowerId == 'PROBE_TOWER_3', string.format(
	'直接挨一刀也不弃塔（garrisonTowerId 仍 %s）—— takeDamage 里的 leaveTower 已摘',
	tostring(bruise.garrisonTowerId)))
check(bruise.hp == bruiseHp0 - 10, string.format(
	'但血照掉（%d -> %d）：免疫的是「平地够不着」，不是给她加甲', bruiseHp0, bruise.hp))

-- A5 孤儿防线：塔真被攻破时，releaseAll 逐个调 leaveTower 把人接回地面。
--    我删掉了 takeDamage 里的弃塔，必须正面证明**正规出口仍然好使**，
--    否则就是「塔塌了人还钉在半空」。
local survivor = mkVillager(LM.INNER_GATE.x + 30, 'MILITIA')
survivor:boardTower('PROBE_TOWER_4', LM.INNER_GATE.x + 30, LIFT)
survivor:leaveTower()
check(survivor.garrisoned == false and survivor.garrisonTowerId == nil, string.format(
	'leaveTower 仍能把人接走（garrisoned == false、id = %s）⇒ releaseAll 的落地链没断',
	tostring(survivor.garrisonTowerId)))
check(near(survivor.node.y, GY), string.format(
	'落地后 node.y = %g = GROUND_Y（抬高归零，不留幽灵抬高）', survivor.node.y))

-- A6 墙上弓手的旧免疫不被我这次改动打红（wallgate 已有，此处作回归锚）
gs:reset()
VL.clearWallPosts()
local archer = mkVillager(LM.MAIN_WALL.x, 'ARCHER')
archer:boardWall(1)
local blade = mkEnemy(LM.MAIN_WALL.x, 'W')
local archerHp0 = archer.hp
for _ = 1, 40 do
	archer:update(0.016, mkCtx({ blade }, 'NIGHT'))
	blade:update(0.016, { archer })
end
check(archer.hp == archerHp0 and archer.onWall == true, string.format(
	'垛口弓手照旧免疫近战且不掉落（hp %d、onWall true）—— 本次只加过滤，没动 onWall 那条',
	archerHp0))

flush('A')

--------------------------------------------------------------------------
-- B. 盐田开局可采，灶户真跑出一趟银
--------------------------------------------------------------------------
lines[#lines + 1] = '=== B. 盐田开局可采（问题 3）==='
gs:reset()

local saltCfg = GC.RECLAIM
check(saltCfg.START_LEVEL ~= nil, 'RECLAIM.START_LEVEL 已登记（开局开垦例外的唯一来源）')
check(gs:isLandReady('WEST_SALT_FLAT') == true, string.format(
	'⚠ 核心断言：西滩盐田 reset 后即可采（isLandReady true，等级 %d）—— 灶户不再空守宗祠',
	gs:landLevelOf('WEST_SALT_FLAT')))
check(gs:isLandReady('EAST_SALT_FLAT') == true, string.format(
	'东滩同样（等级 %d）—— 灶户按 id 奇偶分派两片滩，只开一片会有一半人闲着',
	gs:landLevelOf('EAST_SALT_FLAT')))
check(gs:landLevelOf('WEST_SALT_FLAT') > 0 and gs:landLevelOf('EAST_SALT_FLAT') > 0,
	'值域：两片盐田开局等级都 > 0（不只断言相等，配置写成 0 会当场红）')
check(gs:landLevelOf('WEST_SALT_FLAT') <= saltCfg.MAX_LEVEL, string.format(
	'开局等级不超过 RECLAIM.MAX_LEVEL %d（实测 %d）—— 不能一开局就给到顶，成长空间要留住',
	saltCfg.MAX_LEVEL, gs:landLevelOf('WEST_SALT_FLAT')))

-- 水田必须仍是荒地：我只被点到盐，顺手开水田就是偷偷改农夫线
check(gs:isLandReady('WEST_PADDY') == false and gs:isLandReady('EAST_PADDY') == false, string.format(
	'水田照旧开局荒地（西 %d / 东 %d）⇒ START_LEVEL 只点名盐田，没顺手放开农夫线',
	gs:landLevelOf('WEST_PADDY'), gs:landLevelOf('EAST_PADDY')))

-- 灶户真跑一趟：驱帧直到 gs.silver 增加，记录用了多少帧（= 节奏量）
local saltId = 0
local saltWorker = mkVillager(LM.ANCESTRAL_HALL.x, 'SALT_WORKER')
saltId = saltWorker.id
-- 复刻 Villager 的分派：id 偶数去西滩、奇数去东滩；站位再按 id%7 抖动
local yardId = (saltId % 2 == 0) and 'WEST_SALT_FLAT' or 'EAST_SALT_FLAT'
local yardX = LM[yardId].x + ((saltId % 7) - 3) * 90
local officeX = LM.SALT_OFFICE.x + ((saltId % 5) - 2) * 24
local scfg = GC.ROLES.SALT_WORKER
local tripTime = (math.abs(yardX - officeX) * 2) / scfg.moveSpeed + GC.SALT_FETCH.gatherSeconds

check(yardX ~= nil and officeX ~= nil, string.format(
	'造台：灶户 id=%d 分派到 %s（盐田 x %d）、盐课司 x %d，单程 %d 单位',
	saltId, yardId, rnd(yardX), rnd(officeX), rnd(math.abs(yardX - officeX))))
check(tripTime * 0.75 < 60, string.format(
	'脚程闸放行：来回一趟约 %g 秒、闸值 %g 秒 < 本次给的 dayTimer 60 秒 ⇒ 她敢出门'
		.. '（这也是普通档白昼 %d 秒能多跑一趟的原因）',
	tripTime, tripTime * 0.75, gs.dayDuration))

local silver0 = gs.silver
local startX = saltWorker.x
local gathered = false
local frames = 0
local produced = 0
-- 诊断用：把回调**实际收到**的参数镜像成可读字段（静态推导猜不动就实测定罪）
local seenKind = 'NEVER_CALLED'
local seenAmount = -1
local ctxB = mkCtx({}, 'DAY')
ctxB.onSaltGathered = function(____, _) gathered = true end
ctxB.onProduceResource = function(____, kind, amount, _)
	seenKind = tostring(kind)
	seenAmount = tonumber(amount) or -1
	if kind == 'SILVER' then produced = produced + amount end
end
for i = 1, 6000 do
	saltWorker:update(0.016, ctxB)
	frames = i
	if gs.silver > silver0 then break end
end
local wantGain = GC.SALT_FETCH.tripSilver + gs:landLevelOf(yardId) * saltCfg.SALT_YIELD_PER_LEVEL

check(gathered == true, '灶户真的走到盐田装上了盐（onSaltGathered 被调）—— 不再空守宗祠')
check(math.abs(saltWorker.x - yardX) < math.abs(startX - yardX) or gathered, string.format(
	'她朝盐田走了（x %d -> %d，盐田在 %d）', rnd(startX), rnd(saltWorker.x), rnd(yardX)))
check(gs.silver == silver0 + wantGain, string.format(
	'⚠ 核心断言：一趟入库 +%d 银（%d -> %d），等于 tripSilver %d + 等级 %d × 每级 %d = %d',
	gs.silver - silver0, silver0, gs.silver, GC.SALT_FETCH.tripSilver,
	gs:landLevelOf(yardId), saltCfg.SALT_YIELD_PER_LEVEL, wantGain))
check(gs.silver > silver0, '值域：本局银两确实增长了（改前这里是 0 增长，用户看到的「没有收益」）')
check(produced == gs.silver - silver0, string.format(
	'场景侧通知与账面对账：onProduceResource 累计 %d == 实际入账 %d（回调实收 kind=%s amount=%g）',
	produced, gs.silver - silver0, seenKind, seenAmount))
check(frames < 6000, string.format(
	'一趟在预算内跑完（%d 帧 ≈ %g 秒模拟时间，上限 6000 帧）', frames, frames * 0.016))
check(saltWorker.carrying == false, string.format(
	'入库后盐担卸下（carrying false）—— 不是背着盐把银两凭空变出来'))

-- 对照组（防假绿）：把盐田开垦等级打回 0，灶户必须退回「空守宗祠」的老行为。
-- 若没有这条，B 段的收益可能是「不管盐田什么状态都能赚」的假象。
gs:reset()
gs.landLevels['WEST_SALT_FLAT'] = 0
gs.landLevels['EAST_SALT_FLAT'] = 0
local idleSalt = mkVillager(LM.ANCESTRAL_HALL.x, 'SALT_WORKER')
local idleSilver0 = gs.silver
local idleGathered = false
local ctxC = mkCtx({}, 'DAY')
ctxC.onSaltGathered = function(____, _) idleGathered = true end
for _ = 1, 600 do
	idleSalt:update(0.016, ctxC)
end
check(idleGathered == false and gs.silver == idleSilver0, string.format(
	'对照组：盐田等级 0 时灶户装不了盐也不入库（gathered false、银 %d 不变）'
		.. ' ⇒ B 段的收益真是「开局开垦」带来的，不是无条件送钱', gs.silver))
check(math.abs(idleSalt.x - LM.ANCESTRAL_HALL.x) < 200, string.format(
	'对照组画面侧：她仍守在宗祠一带（x %d，宗祠在 %d），没有往盐田走一步',
	rnd(idleSalt.x), rnd(LM.ANCESTRAL_HALL.x)))

flush('B')

--------------------------------------------------------------------------
-- C. 难度旋钮对盐业节奏的影响（顺带对账，不改数值）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== C. 两档白昼下的盐业趟数 ==='
gs:reset()
gs:setDifficulty('HARD')
local hardDay = gs.dayDuration
local hardSilver = gs.silver
gs:setDifficulty('NORMAL')
local normDay = gs.dayDuration
check(normDay > hardDay, string.format(
	'普通档白昼更长（%d 秒 vs 困难 %d 秒）—— 脚程闸 %g 秒放行窗口更宽，能多跑一趟',
	normDay, hardDay, tripTime * 0.75))
check(gs.silver == GCM.difficultyProfile('NORMAL').initialSilver, string.format(
	'切档后起手银跟着该档走（实测 %d = NORMAL 档的 initialSilver %d）—— '
		.. '上一版这里写死「等于困难档的 %d」是探针期望值错：setDifficulty 的契约就是重写旋钮',
	gs.silver, GCM.difficultyProfile('NORMAL').initialSilver, hardSilver))
check(gs:isLandReady('WEST_SALT_FLAT') == true,
	'切档后盐田仍可采（setDifficulty 不重置 landLevels，免得切个难度把开垦进度抹掉）')

lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. fails)
Content:save(marker, table.concat(lines, '\n') .. '\n')
print('GUARDPOST PROBE fails=' .. fails)
