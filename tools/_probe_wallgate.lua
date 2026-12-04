-- 内城水门开合 / 箭塔退场 / 弓手上城墙栈道 的回归探针（第十二轮落地，可持续复用）。
--
-- 三段各钉死一类「静态检查抓不到」的漂移：
--   A. 水门开合是真玩法：gs.innerGateOpen 决定 GameState.getWestDefenseX 的方向、
--      决定西来敌是叩门掉血还是直穿而过，还决定第三副铁闸的 y。
--      ⚠ 铁闸必须量节点 y，不能只断言字段：target 由 equipPortcullis 写、y 由每帧
--      tickLift 插值，字段对了画面照样可以不动（上一轮「计时器在跑、身上不闪」的教训）。
--   B. 箭塔整条退场：TOWER_SLOTS 只剩三座炮台，活场景 gs.towers = 3 敌台 + 2 门顶炮，
--      TOWER_STATS.ARROW 必须是 nil（留着就是给未来的分型埋雷）。
--   C. 弓手上墙：垛口是全局名额，抬高必须精确等于 GROUND_Y + WALL_WALK.lift，
--      上墙的人免疫近战（Enemy 跳过 onWall）却仍然放箭（startY 带上抬高），
--      天亮下墙归零，多轮昼夜不泄漏。
--
-- 手法沿用本仓库已验证的约定：
--   1) 隔离实例跑 A/B/C 的逻辑断言（免镜头平移的坐标换算，本仓库连踩三次的坑）；
--      只有铁闸升降必须跑活场景，因为滑轨插值关在 GameScene 的局部闭包里；
--   2) TS 的 private 在生成的 Lua 里仍是真成员：直读 wallPostIdx / arrows / startY；
--      ⚠ 手写 Lua 调 TS 方法必须用冒号（v:update(d, ctx)），点调用会把首参当 self；
--   3) public get 在生成的 Lua 里是属性（v.onWall），不是方法；
--   4) 类构造走 lualib.__TS__New，写 VL.Villager(...) 会报 attempt to call a table value；
--   5) 隔离实例必须自己挂父节点，且帧精灵是 tickAnim 建的，要先驱一帧；
--   6) 每阶段落一次盘：探针中途报错时至少能看到它死在哪一步；终行 PASSED / FAILED n。
--
-- 断言纪律（47/47 全绿却被一句「怎么是白框啊」打回之后定下的）：
--   ① 值域本身写进断言（不只写 > 0）；② 实测数字进文案；③ 加一条「等于配置常量（容差）」
--   把配置与渲染对账；④ 动画类加一条「半程已在动」；⑤ 引用相等/不相等这种两边都可能假
--   的比较一律不写。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')
local SM = require('src.scenes.SceneManager')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local GameConfig = GC.GameConfig
local gs = GS.GameState.instance
local lualib = require('lualib_bundle')

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'wallgate.txt')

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

-- ⚠ 本仓库的 Lua 静态检查按「声明形参个数」实参，默认值靠 `tol or 0.01` 兜不住
-- （少传一个就是 wrong number of arguments），所以把容差拆成两个具名函数。
local function near(a, b)
	return math.abs(a - b) <= 0.01
end

local function nearTol(a, b, tol)
	return math.abs(a - b) <= tol
end

local function rnd(x)
	return math.floor(x + 0.5)
end

local GY = GameConfig.GROUND_Y
local LM = GameConfig.MAP_LANDMARKS
local walk = GameConfig.WALL_WALK
local gateX = LM.INNER_GATE.x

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

lines[#lines + 1] = '=== A. 内城水门开合 ==='
gs:reset()
check(gs.innerGateOpen == true,
	'gs.innerGateOpen 存在且 reset 后为 true（实测 ' .. tostring(gs.innerGateOpen) .. '）')

gs.innerGateOpen = true
gs.innerGateHp = GameConfig.INNER_GATE_BASE_HP
local openX = gs:getWestDefenseX()
gs.innerGateOpen = false
local shutX = gs:getWestDefenseX()
gs.innerGateHp = 0
local brokenX = gs:getWestDefenseX()
gs:reset()

check(shutX == GameConfig.INNER_GATE_DEFENSE_X, string.format(
	'关门且完好 => 西线防线 = INNER_GATE_DEFENSE_X %d（实测 %d）',
	GameConfig.INNER_GATE_DEFENSE_X, shutX))
check(openX == LM.ANCESTRAL_HALL.x - 60, string.format(
	'开门 => 防线退到宗祠一侧 %d（实测 %d；东面同构取 +60，西面必须取 -60）',
	LM.ANCESTRAL_HALL.x - 60, openX))
check(brokenX == openX, string.format(
	'破门且关门 => 同样退到宗祠一侧 %d（门毁了，关不关是一回事）', brokenX))
check(shutX < openX, string.format(
	'关门 %d 比开门 %d 更靠西（西面贼从 -x 来，防线得先挡在门外侧）', shutX, openX))
check(shutX > gateX and shutX < LM.ANCESTRAL_HALL.x, string.format(
	'关门防线 %d 落在门 %d 与宗祠 %d 之间（值域断言，不是只写不等）',
	shutX, gateX, LM.ANCESTRAL_HALL.x))

local scoutCfg = GameConfig.ENEMIES.SCOUT

gs:reset()
gs.innerGateOpen = false
local hp0 = gs.innerGateHp
local e1 = mkEnemy(gateX - scoutCfg.attackRange, 'W')
e1:update(0.016, {})
local hp1 = gs.innerGateHp
check(hp1 == hp0 - scoutCfg.attackDamage, string.format(
	'关门：西来敌在门外 x=%d 叩门，水门耐久 %d -> %d（每刀 %d）',
	gateX - scoutCfg.attackRange, hp0, hp1, scoutCfg.attackDamage))
e1:update(0.016, {})
check(gs.innerGateHp == hp1, '攻速冷却内不敲第二刀（attackTimer 真被叩门占用）')
for _ = 1, 150 do e1:update(0.016, {}) end
check(gs.innerGateHp < hp1, string.format(
	'冷却走完再掉血：%d -> %d（叩门是真掉血，不是只播刀光）', hp1, gs.innerGateHp))

gs:reset()
gs.innerGateOpen = true
local passHp = gs.innerGateHp
local e2 = mkEnemy(gateX - 30, 'W')
local x2 = e2.x
for _ = 1, 60 do e2:update(0.016, {}) end
check(gs.innerGateHp == passHp, string.format(
	'开门：同一位置的水门一刀不掉（保持 %d）—— 开合是真挡贼的语言', passHp))
check(e2.x > x2 + 20, string.format(
	'开门：西来敌直穿门洞往城里推进（x %d -> %d）', x2, rnd(e2.x)))
flush('stageA-gate')

lines[#lines + 1] = '=== B. 箭塔退场 ==='
local slots = GameConfig.TOWER_SLOTS
local nArrowSlot, nCannonSlot = 0, 0
for i = 1, #slots do
	if slots[i].defaultType == 'ARROW' then nArrowSlot = nArrowSlot + 1 end
	if slots[i].defaultType == 'CANNON' then nCannonSlot = nCannonSlot + 1 end
end
check(#slots == 1 and nArrowSlot == 0 and nCannonSlot == 1, string.format(
	'TOWER_SLOTS 共 %d 座：ARROW %d / CANNON %d（三座箭楼已随箭塔撤、两座盐田塔已随鹿砦撤 ⇒ 只剩 INNER_TOWER）',
	#slots, nArrowSlot, nCannonSlot))
check(GameConfig.TOWER_STATS.ARROW == nil,
	'TOWER_STATS.ARROW 已删（读出来是 nil），只剩 CANNON 一型')
check(GameConfig.TOWER_STATS.CANNON.splashRadius > 0, string.format(
	'CANNON.splashRadius = %d 仍在（towerFocusAt 不分型读它，删掉就是 nil 索引）',
	GameConfig.TOWER_STATS.CANNON.splashRadius))

local archerDps = GameConfig.ROLES.ARCHER.attackDamage / GameConfig.ROLES.ARCHER.attackInterval
local wallSlots = walk.postCount * walk.slotsPerPost
local wallDps = wallSlots * archerDps
check(nearTol(wallDps, 80, 0.5), string.format(
	'栈道名义火力 %.1f DPS（%d 位 × %.2f）—— 与 WALL_WALK 注释里那笔账对得上',
	wallDps, wallSlots, archerDps))
check(walk.lift > 0 and walk.lift <= 250, string.format(
	'lift %d 落在 (0, 250] 值域内（墙身实测显示高 250，超过就是浮在女墙之上）', walk.lift))
check(walk.rangeBonus > 1 and walk.rangeBonus <= 1.5, string.format(
	'rangeBonus %.2f 落在 (1, 1.5] 值域内（高地加成不是免费射程翻倍）', walk.rangeBonus))
flush('stageB-slots')

lines[#lines + 1] = '=== C. 弓手上城墙栈道 ==='
VL.clearWallPosts()
local posts = GC.wallWalkPosts()
check(#posts == walk.postCount, string.format(
	'wallWalkPosts() 给出 %d 个垛口（配置 postCount %d）', #posts, walk.postCount))
check(posts[1] == gateX + walk.cityPad, string.format(
	'最西垛口 %d = 水门 %d + cityPad %d（由配置推导，不是手写死）',
	posts[1], gateX, walk.cityPad))
check(posts[#posts] == LM.EAST_GATE.x - walk.cityPad, string.format(
	'最东垛口 %d = 东门内门 %d - cityPad %d', posts[#posts], LM.EAST_GATE.x, walk.cityPad))
local mono = true
for i = 2, #posts do
	if posts[i] <= posts[i - 1] then mono = false end
end
check(mono, '垛口位严格递增（均匀铺开，不会两位叠在同一处）')
local postRow = {}
for i = 1, #posts do postRow[#postRow + 1] = tostring(posts[i]) end
lines[#lines + 1] = '垛口 x：' .. table.concat(postRow, ' ')

local WALL_Y = GY + walk.lift

gs:reset()
VL.clearWallPosts()
local squad = {}
for i = 1, walk.postCount + 2 do
	squad[#squad + 1] = mkVillager(LM.MAIN_WALL.x + i * 12, 'ARCHER')
end
local nightCtx = mkCtx({}, 'NIGHT')
for _ = 1, 8 do
	for i = 1, #squad do squad[i]:update(0.016, nightCtx) end
end
local onWallCount, groundCount, dupPost, badY, badX = 0, 0, false, 0, 0
local seen = {}
for i = 1, #squad do
	local v = squad[i]
	if v.wallPostIdx >= 0 then
		onWallCount = onWallCount + 1
		if seen[v.wallPostIdx] then dupPost = true end
		seen[v.wallPostIdx] = true
		if not near(v.node.y, WALL_Y) then badY = badY + 1 end
		if not nearTol(v.x, posts[v.wallPostIdx + 1], 0.5) then badX = badX + 1 end
	else
		groundCount = groundCount + 1
	end
end
check(onWallCount == walk.postCount and groundCount == 2, string.format(
	'夜晚 %d 名弓手只有 %d 人上墙（垛口名额 %d），超编 %d 人退回地面列阵',
	#squad, onWallCount, walk.postCount, groundCount))
check(not dupPost, '没有两人挤同一个垛口（占位表按位互斥）')
check(badY == 0, string.format(
	'墙上 %d 人的 node.y 全部 = GROUND_Y %g + lift %d = %g（偏差 %d 人）',
	onWallCount, GY, walk.lift, WALL_Y, badY))
check(badX == 0, '墙上的人 x 钉在自己那个垛口（站桩战位，鸣鼓 [K] 也不喊她下墙）')

gs:reset()
VL.clearWallPosts()
local shooter = mkVillager(posts[1], 'ARCHER')
local prey = mkEnemy(posts[1] + 150, 'E')
local sCtx = mkCtx({ prey }, 'NIGHT')
shooter:update(0.016, sCtx)
check(shooter.onWall == true, '单人夜晚上墙（onWall 是属性，不是方法）')
check(#shooter.arrows == 1, string.format(
	'敌在 150 处、墙上射程 %d：上墙那一帧就放出一箭（飞行中 %d 支）',
	rnd(GameConfig.ROLES.ARCHER.attackRange * walk.rangeBonus), #shooter.arrows))
local fly = shooter.arrows[1]
check(near(fly.startY, WALL_Y + 34), string.format(
	'箭的出手 y = %g（= 墙上 node.y %g + 出手高 34）—— 抬高真的带进了弹道',
	fly.startY, WALL_Y))
local wantTargetY = GY + GameConfig.ENEMIES.SCOUT.height * 0.5
check(near(fly.targetY, wantTargetY), string.format(
	'箭的落点 y = %g（离地 %g），落差 %g —— 是陡落弹道，不是平着飘过去',
	fly.targetY, wantTargetY - GY, fly.startY - fly.targetY))
local preyHp = prey.hp
for _ = 1, 40 do shooter:update(0.016, sCtx) end
check(#shooter.arrows == 0, string.format('箭飞完回收（飞行数组回到 %d 支，不攒着泄漏）', #shooter.arrows))
check(prey.hp == preyHp - GameConfig.ROLES.ARCHER.attackDamage, string.format(
	'箭命中掉血 %d -> %d（每箭 %d）', preyHp, prey.hp, GameConfig.ROLES.ARCHER.attackDamage))

gs:reset()
VL.clearWallPosts()
local target = mkVillager(posts[2], 'ARCHER')
local blade = mkEnemy(posts[2], 'W')
local iCtx = mkCtx({ blade }, 'NIGHT')
local tgtHp = target.hp
local bladeX0 = blade.x
for _ = 1, 60 do
	target:update(0.016, iCtx)
	blade:update(0.016, { target })
end
check(target.hp == tgtHp, string.format(
	'贼兵就站在同一 x %d 的墙根下，一刀没砍到墙上弓手（hp 保持 %d）', posts[2], tgtHp))
check(target.onWall == true and near(target.node.y, WALL_Y), string.format(
	'她也没被打下墙（node.y 仍 %g，不是被打成落地的 %g）', WALL_Y, GY))
check(blade.x > bladeX0 + 20, string.format(
	'贼兵径直往城里推进（x %d -> %d），没在墙根跟一个够不着的人耗', bladeX0, rnd(blade.x)))

local dayCtx = mkCtx({}, 'DAY')
for _ = 1, 4 do target:update(0.016, dayCtx) end
check(target.onWall == false, '天亮下墙（onWall 归 false）')
check(near(target.node.y, GY), string.format(
	'下墙后 node.y = %g = GROUND_Y（抬高归零，不留幽灵抬高）', target.node.y))

gs:reset()
VL.clearWallPosts()
local crew = {}
for i = 1, walk.postCount + 2 do
	crew[#crew + 1] = mkVillager(posts[1] + i * 20, 'ARCHER')
end
local kids0 = {}
for i = 1, #crew do kids0[i] = #crew[i].node.children end
local perCycle = {}
for cycle = 1, 3 do
	local cN = mkCtx({}, 'NIGHT')
	for _ = 1, 6 do
		for i = 1, #crew do crew[i]:update(0.016, cN) end
	end
	local on = 0
	for i = 1, #crew do if crew[i].onWall then on = on + 1 end end
	perCycle[cycle] = on
	local cD = mkCtx({}, 'DAY')
	for _ = 1, 6 do
		for i = 1, #crew do crew[i]:update(0.016, cD) end
	end
	local still = 0
	for i = 1, #crew do if crew[i].onWall then still = still + 1 end end
	check(still == 0, string.format('第 %d 轮天亮全员下墙（还挂在墙上的 %d 人）', cycle, still))
end
check(perCycle[1] == walk.postCount and perCycle[2] == walk.postCount and perCycle[3] == walk.postCount,
	string.format('三轮夜晚上墙人数恒定 %d / %d / %d（名额既不越用越少，也不靠泄漏凑数）',
		perCycle[1], perCycle[2], perCycle[3]))
local leak = 0
for i = 1, #crew do
	if #crew[i].node.children ~= kids0[i] then leak = leak + 1 end
	if not near(crew[i].node.y, GY) then leak = leak + 1 end
end
check(leak == 0, string.format(
	'多轮昼夜后子节点数与 y 都没长（异常 %d 人：上墙不该每次新建精灵）', leak))

gs:reset()
VL.clearWallPosts()
local dual = mkVillager(posts[3], 'ARCHER')
dual:update(0.016, mkCtx({}, 'NIGHT'))
check(dual.onWall == true, '先上墙（作为互斥测试的起点）')
dual:boardTower('INNER_TOWER', posts[3] + 40, 180)
check(dual.wallPostIdx == -1 and near(dual.node.y, GY + 180), string.format(
	'上塔自动下墙：wallPostIdx 归 -1、node.y = %g（两套抬高不同时挂）', dual.node.y))
dual:leaveTower()
dual:boardWall(3)
check(dual.garrisonTowerId == nil and dual.wallPostIdx == 3 and near(dual.node.y, WALL_Y),
	'反之亦然：上墙自动离塔，且抬高精确回到 GROUND_Y + lift')
dual:changeRole('MILITIA')
check(dual.onWall == false and near(dual.node.y, GY), string.format(
	'改行先下墙（转了职还挂 %g 的抬高就是幽灵）', WALL_Y))

gs:reset()
VL.clearWallPosts()
local victim = mkVillager(posts[4], 'ARCHER')
victim:update(0.016, mkCtx({}, 'NIGHT'))
local freedIdx = victim.wallPostIdx
victim:takeDamage(999999)
check(victim.dead and victim.wallPostIdx == -1, '阵亡即让位（墙上死人不能把名额一起带走）')
local heir = mkVillager(posts[4], 'ARCHER')
heir:update(0.016, mkCtx({}, 'NIGHT'))
check(heir.wallPostIdx == freedIdx, string.format(
	'新弓手接走刚腾出的第 %d 号垛口（实测 %d）—— 占位表存引用能自愈', freedIdx, heir.wallPostIdx))

gs:reset()
VL.clearWallPosts()
local tough = mkVillager(posts[5], 'ARCHER')
tough:update(0.016, mkCtx({}, 'NIGHT'))
tough:takeDamage(10)
check(tough.onWall == true and near(tough.node.y, WALL_Y), string.format(
	'墙上活着挨一刀（-10）仍留在垛口，node.y 还是 %g：takeDamage 的 leaveTower 碰不到她的抬高', WALL_Y))
flush('stageC-wall')

SM.SceneManager:register('TITLE', TitleScene.TitleScene)
SM.SceneManager:register('GAME', GameScene.GameScene)
SM.SceneManager:register('GAMEOVER', function()
	return GameOverScene.GameOverScene(gs.isVictory)
end)
gs:reset()
SM.SceneManager:start('GAME')
Director.entry:onUpdate(function()
	SM.SceneManager:tick()
	return false
end)

-- 行程 74 写在 GameScene 的局部常量 PORTCULLIS_TRAVEL 里，不导出：这里镜像一份，
-- 两边不同步时下面这条断言会直接爆，而不是默默错量（同 tools/_probe_gategeom.lua 的做法）。
local TRAVEL = 74
local probe = Node()
probe:addTo(Director.entry)

local stage = 0
local frame = 0
local liftNode = nil
local midFall = 0
local yOpen, yShut = 0, 0

local function findWaterLift()
	local hits = {}
	local function visit(n)
		local p = n.position
		if math.abs(p.x - gateX) < 0.5 and math.abs(p.y - (GY + TRAVEL)) < 1.5 then
			hits[#hits + 1] = n
		end
		local cs = n.children
		if cs ~= nil then
			for i = 1, #cs do visit(cs[i]) end
		end
	end
	visit(Director.entry)
	return hits
end

probe:schedule(function(_)
	frame = frame + 1
	if stage == 0 then
		if frame >= 3 then
			local hits = findWaterLift()
			if #hits >= 1 then
				check(#hits == 1, string.format(
					'x 约 %d 且 y 约 %g 的构件恰好 %d 个（多一个就是有别的节点冒充铁闸）',
					gateX, GY + TRAVEL, #hits))
				liftNode = hits[1]
				yOpen = liftNode.position.y
				check(nearTol(yOpen, GY + TRAVEL, 1.5), string.format(
					'水门铁闸·开门提满 y = %g（期望 %g = GROUND_Y %g + 行程 %d）',
					yOpen, GY + TRAVEL, GY, TRAVEL))
				check(liftNode.visible == true, '完好门的铁闸可见（只有破损才摘掉栅身）')
				gs.dayTimer = 0.05
				stage = 1
			elseif frame > 240 then
				check(false, '240 帧内没找到提满状态的水门铁闸挂点（第三副闸门没装上）')
				stage = 9
			end
		end
	elseif stage == 1 then
		local y = liftNode.position.y
		if y < GY + TRAVEL - 1 and y > GY + 1 then midFall = y end
		if nearTol(y, GY, 0.5) then
			yShut = y
			check(gs.innerGateOpen == false, '入夜自动落闸把水门也纳入了（startNightPhase 三道门说同一种话）')
			check(midFall > 0, string.format('落闸途中量到中间值 %g（不是 1 帧跳到 0，缓动真在动）', midFall))
			check(nearTol(yShut, GY, 0.5), string.format(
				'水门铁闸·落闸 y = %g（期望 %g = 地平线，栅身底沿落在门洞口）', yShut, GY))
			stage = 9
		elseif frame > 420 then
			check(false, string.format('入夜后铁闸没落到底（%d 帧，最后 y = %g）', frame, liftNode.position.y))
			stage = 9
		end
	end

	if stage == 9 then
		lines[#lines + 1] = '=== 活场景账 ==='
		local nTower, nGate, nArrow = 0, 0, 0
		for i = 1, #gs.towers do
			local t = gs.towers[i]
			if t.gateMount ~= nil then nGate = nGate + 1 else nTower = nTower + 1 end
			if t.type == 'ARROW' then nArrow = nArrow + 1 end
		end
		check(nArrow == 0, string.format('活场景 gs.towers 里 ARROW 型 %d 座（必须 0）', nArrow))
		check(nTower == 1 and nGate == 2, string.format(
			'gs.towers = %d 座敌台 + %d 门门顶炮（期望 1 + 2：箭楼与盐田塔都没偷偷长回来）', nTower, nGate))
		local gHp = gs.innerGateHp
		check(gHp == GameConfig.INNER_GATE_BASE_HP, string.format(
			'入夜落闸后水门耐久 %d（开局 %d）：铁闸挡着，贼兵还没砸开门', gHp, GameConfig.INNER_GATE_BASE_HP))
		lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. tostring(fails))
		flush('final')
		print('WALLGATE PROBE fails=' .. tostring(fails))
		return true
	end
	return false
end)
