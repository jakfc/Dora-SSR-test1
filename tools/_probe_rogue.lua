-- 经验单点结算 + 肉鸽三选一弹窗 + HUD 修行区 的运行时验收探针（A~J 十段）。
--
-- 为什么必须有活场景：F 段（弹窗真闸住模拟）与 G 段（绝不软锁）是致命级验收，只验
-- GameState 的数值根本验不到「update 里那次早返回有没有真的挡住贼兵与昼夜推进」。
-- 所以本探针一边开真 GAME 场景，一边依赖 GameScene 的两个模块级出口：
--   · settleEnemyDeath(enemy, player) —— 一次性数值结算（含去重账本），A~E 直调它；
--   · RogueProbe —— 只读镜像（闸门布尔 / hud / player / enemies 引用）+ 受控 open/close，
--     F~G 才能在活场景里正面裁决「面立着时模拟一动不动」与「保险真把面关掉了」。
--
-- 结构纪律（本项目血泪换来）：
--   1) 节点创建与挂载一律在文件作用域；schedule 回调里只读属性 / 算数字
--      （往 Director.entry 挂新节点会被引擎拒：Node.cpp:482 child already added）。
--   2) 分段用状态机 + 每段自己的时钟：「不动」与「恢复推进」都必须跨帧才量得出。
--   3) 测量体一律 pcall 兜住，任何一处抛错都不能让整轮落盘蒸发。
--   4) 期望值一律现算（round(maxHp × xpPerHp) / round(base × growth^(n-1))），
--      不拿常量冒充实测 —— 配置改了这些断言要当场红。
--   5) 差分证明：断言「闸中 x 不变」之前先断言「闸关着时它本来在变」，
--      否则一个根本没在推进的量也能把「不变」喂绿（历史坑：全绿却被一句白框打回）。
--   6) 借道活场景注入的敌手 / 工期 / 工匠快照，量完一律摘掉，并断言摘干净。
--   7) 表现层断言：值域本身写进断言、实测数字打进文案、与配置常量做容差对账。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path

local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local SCR = require('src.config.Screen')
local SM = require('src.scenes.SceneManager')
local GScene = require('src.scenes.GameScene')
local EnemyMod = require('src.entities.Enemy')
local PlayerMod = require('src.entities.Player')
local VillagerMod = require('src.entities.Villager')

local GameConfig = GC.GameConfig
local Screen = SCR.Screen
local SceneManager = SM.SceneManager
local Enemy = EnemyMod.Enemy
local Player = PlayerMod.Player
local Villager = VillagerMod.Villager
local gs = GS.GameState.instance
local XP = GameConfig.PLAYER_XP
local CARDS = GameConfig.ROGUE_CARDS
local RogueProbe = GScene.RogueProbe
local settleEnemyDeath = GScene.settleEnemyDeath
local killXpOf = GScene.killXpOf
local __TS__New = require('lualib_bundle').__TS__New

-- ===================== 隔离实例：建台全部在文件作用域 =====================
-- 先建探针自己的主角与乡兵，再 start('GAME')：Player 构造会把「贼兵的攻击目标」设到
-- 自己身上，顺序反过来就是让活场景的贼兵去打一个永不更新的假人。
VillagerMod.clearWallPosts()
local probePlayer = __TS__New(Player)
local probeMilitia = __TS__New(Villager, 4000, 'MILITIA')

SceneManager:register('GAME', GScene.GameScene)
gs:reset()
SceneManager:start('GAME')
Director.entry:onUpdate(function()
	SceneManager:tick()
	return false
end)

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then Content:mkdir(resultDir) end
local marker = Path(resultDir, 'rogue.txt')

local lines = {}
local fails = 0
local checks = 0

local function check(ok, msg)
	checks = checks + 1
	if ok then
		lines[#lines + 1] = 'OK   ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
end

-- 活场景现场的几个共享量（必须先于 dump 声明，否则 dump 抓到的是全局 nil）
local liveFoe, liveProj, g1Want, broken = nil, nil, 0, false
local startSnap, frozen, g2Frozen, cliveFrozen = {}, {}, {}, {}

--- 现场快照：本项目铁律「看起来可疑必须先实测再定罪」—— F/H 两段出现过互斥读数，
--- 所以每个关键节点都先打一行原始事实，再让断言去判。
local function dump(tag)
	local hud = RogueProbe.hud
	local off = {}
	for i = 1, #gs.rogueOffer do off[#off + 1] = tostring(gs.rogueOffer[i]) end
	local stg = hud:rogueOfferOnStage()
	local st = {}
	for i = 1, #stg do st[#st + 1] = tostring(stg[i]) end
	local okP, hasParent = pcall(function() return hud.node.parent ~= nil end)
	lines[#lines + 1] = string.format(
		'DUMP %s：gate=%s vicGate=%s modal=%s pending=%d offer[%d]=[%s] staged[%d]=[%s] '
		.. 'dayTimer=%.4f/dayDur=%.4f phase=%s day=%d hallHp=%d victory=%s '
		.. 'foeX=%s enemies=%d hudInTree=%s gs=%s singleton=%s Lv=%d xp=%d cb=%s',
		tag, tostring(RogueProbe.rogueGate), tostring(RogueProbe.victoryGate), tostring(hud:rogueModalVisible()),
		gs.roguePending, #gs.rogueOffer, table.concat(off, ','), #stg, table.concat(st, ','),
		gs.dayTimer, gs.dayDuration, tostring(gs.phase), gs.day, gs.ancestralHallHp, tostring(gs.isVictory),
		liveFoe ~= nil and string.format('%.4f', liveFoe.x) or 'nil',
		#RogueProbe.enemies, tostring(okP and hasParent), tostring(gs), tostring(GS.GameState.instance),
		gs.playerLevel, gs.playerXp, type(hud.callbacks.onRogueChoose))
end

local function section(title)
	lines[#lines + 1] = ''
	lines[#lines + 1] = '===== ' .. title .. ' ====='
end

--- 带 size 节点的真实矩形（子节点原点 = 矩形左下角 = position - anchor*size）
local function rectOf(n)
	if n == nil then
		return { l = 0, r = 0, b = 0, t = 0, w = -1, h = -1 }
	end
	local okAn, an = pcall(function() return n.anchor end)
	local okS, sz = pcall(function() return n.size end)
	local w = okS and sz.width or 0
	local h = okS and sz.height or 0
	local ax = okAn and an.x or 0.5
	local ay = okAn and an.y or 0.5
	local px = n.x or 0
	local py = n.y or 0
	return { l = px - ax * w, r = px + (1 - ax) * w, b = py - ay * h, t = py + (1 - ay) * h, w = w, h = h }
end

local function overlaps(a, b)
	return not (a.r <= b.l + 0.01 or b.r <= a.l + 0.01 or a.t <= b.b + 0.01 or b.t <= a.b + 0.01)
end

local function cardById(id)
	for i = 1, #CARDS do
		if CARDS[i].id == id then return CARDS[i] end
	end
	return nil
end

--- 升级门槛：round(base × growth^(n-1))，与 GameConfig.PLAYER_XP 同源现算
local function thresholdOf(lvl)
	return math.floor(XP.base * XP.growth ^ (lvl - 1) + 0.5)
end

--- 独立推导「从 level0 / xp0 起喂 amount 会停在哪儿」，逐层逆推与 GameState.addXp 互为对账。
--- A5 这类「一笔经验吃穿两级」的案子不能拿残余经验 == 全额，必须拿这份预测来验。
local function feedPredict(level0, xp0, amount)
	if level0 >= XP.maxLevel or amount <= 0 then
		return { level = level0, xp = xp0, levels = 0 }
	end
	local lvl = level0
	local xp = xp0 + amount
	local ups = 0
	while lvl < XP.maxLevel and xp >= thresholdOf(lvl) do
		xp = xp - thresholdOf(lvl)
		lvl = lvl + 1
		ups = ups + 1
	end
	return { level = lvl, xp = xp, levels = ups }
end

local function resetRogue()
	gs.playerLevel = 1
	gs.playerXp = 0
	gs.roguePending = 0
	gs.rogueOffer = {}
	gs.rogueStacks = {}
end

local function snapshotRogue()
	local st = {}
	for i = 1, #CARDS do
		st[CARDS[i].id] = gs:rogueStack(CARDS[i].id)
	end
	local off = {}
	for i = 1, #gs.rogueOffer do off[i] = gs.rogueOffer[i] end
	return { stacks = st, pending = gs.roguePending, offer = off, level = gs.playerLevel, xp = gs.playerXp }
end

--- 两份快照的第一处差异字段名；完全一致返回 nil（防作弊断言用「一字未动」）
local function diffRogue(a, b)
	for i = 1, #CARDS do
		local id = CARDS[i].id
		if a.stacks[id] ~= b.stacks[id] then return 'stacks[' .. id .. '] ' .. tostring(a.stacks[id]) .. '→' .. tostring(b.stacks[id]) end
	end
	if a.pending ~= b.pending then return 'pending ' .. tostring(a.pending) .. '→' .. tostring(b.pending) end
	if a.level ~= b.level then return 'level ' .. tostring(a.level) .. '→' .. tostring(b.level) end
	if a.xp ~= b.xp then return 'xp ' .. tostring(a.xp) .. '→' .. tostring(b.xp) end
	if #a.offer ~= #b.offer then return 'offer# ' .. tostring(#a.offer) .. '→' .. tostring(#b.offer) end
	for i = 1, #a.offer do
		if a.offer[i] ~= b.offer[i] then return 'offer[' .. i .. '] ' .. tostring(a.offer[i]) .. '→' .. tostring(b.offer[i]) end
	end
	return nil
end

local function inOfferOf(offer, id)
	for i = 1, #offer do
		if offer[i] == id then return true end
	end
	return false
end

-- ===================== A 单点结算 =====================
local function sectionA()
	section('A 单点结算：任何来源杀死都只给 round(maxHp × xpPerHp)，逃走的给 0')
	local scoutHp = GameConfig.ENEMIES.SCOUT.maxHp
	-- 取整方向：契约的「现行」是 round（90 × 0.12 = 10.8 → 11），不是 floor
	local want = math.floor(scoutHp * XP.xpPerHp + 0.5)
	check(killXpOf(scoutHp) == want,
		string.format('A0 口径：SCOUT maxHp %d × xpPerHp %.2f → %d，killXpOf() 实测 %d（不写死三个数）',
			scoutHp, XP.xpPerHp, want, killXpOf(scoutHp)))
	-- 漂移哨兵：公式算出来的三个数必须 == PLAYER_XP 注释里写下的「现行」
	local DOC = { { 'SCOUT', 11 }, { 'SAMURAI', 25 }, { 'BOSS', 94 } }
	for i = 1, #DOC do
		local t = DOC[i][1]
		local hp = GameConfig.ENEMIES[t].maxHp
		local exp = math.floor(hp * XP.xpPerHp + 0.5)
		check(exp == DOC[i][2] and killXpOf(hp) == DOC[i][2],
			string.format('A0 漂移哨兵 %s：maxHp %d → 公式 %d / killXpOf %d，PLAYER_XP 注释的现行是 %d'
				.. '（血量或取整口径一动，这条当场红）', t, hp, exp, killXpOf(hp), DOC[i][2]))
	end

	-- A1 主角拳（轻拳连段打死）
	resetRogue()
	local foe = __TS__New(Enemy, 'SCOUT', probePlayer.x + 24, 'E')
	local punches = 0
	while not foe.dead and punches < 60 do
		probePlayer.lightCooldownTimer = 0
		-- 每一记都把斥候拽回拳下：lightKnockback 会把它推开，走出 lightRange 后
		-- 后续拳全落空（实测 3 记就只剩 18/90）—— 这是「主角追着打」的必要动作，不是作伪
		foe.x = probePlayer.x + 20
		foe.node.x = foe.x
		local res = probePlayer:triggerLightAttack({ foe })
		punches = punches + 1
		if not res.triggered then break end
	end
	check(foe.dead == true,
		string.format('A1 主角拳：%d 记轻拳后斥候 dead=%s（hp %.1f / 上限 %.1f）',
			punches, tostring(foe.dead), foe.hp, foe.maxHp))
	local r1 = settleEnemyDeath(foe, probePlayer)
	check(gs.playerXp == want and r1.xp == want,
		string.format('A1 主角拳：入账 %d 经验（期望 %d），返回 xp %.1f levels %d',
			gs.playerXp, want, r1.xp, r1.levels))
	local r2 = settleEnemyDeath(foe, probePlayer)
	local r3 = settleEnemyDeath(foe, probePlayer)
	check(gs.playerXp == want and r2.xp == 0 and r3.xp == 0,
		string.format('A1 重复结算只认一次：再结算两次返回 xp %.1f / %.1f，累计 %d，台账 %d 具'
			.. '（主循环每帧都会重扫同一具尸体，没账本就是 %d 次）',
			r2.xp, r3.xp, gs.playerXp, GScene.killLedgerSize(), 40))

	-- A2 直接改 hp 归零（代表炮台 / 弓手 / 任何别处结算 —— Enemy 不追踪伤害来源）
	resetRogue()
	local foe2 = __TS__New(Enemy, 'SCOUT', 5200, 'E')
	foe2.hp = 0
	foe2.dead = true
	foe2.dying = 0.7
	local r4 = settleEnemyDeath(foe2, probePlayer)
	check(gs.playerXp == want and r4.xp == want,
		string.format('A2 别处结算（hp 归零）：入账 %d（期望 %d），返回 xp %.1f', gs.playerXp, want, r4.xp))

	-- A3 族丁打死（真乡兵 AI 出手，不是替身）
	resetRogue()
	local foe3 = __TS__New(Enemy, 'SCOUT', 4020, 'E')
	local ctx = {
		phase = 'NIGHT',
		dayTimer = 10,
		enemies = { foe3 },
		tools = {},
		projects = {},
		playerInAura = function() return false end,
		onProduceResource = function() end,
		onRepairBuilding = function() end,
		onSaltGathered = function() end,
		onCargoDropped = function() end,
	}
	local frames = 0
	while not foe3.dead and frames < 90 do
		probeMilitia:update(0.1, ctx)
		frames = frames + 1
	end
	check(foe3.dead == true and probeMilitia.attackCount > 0,
		string.format('A3 族丁：%d 帧 / 乡兵出手 %d 次后斥候倒地（hp %.1f）',
			frames, probeMilitia.attackCount, foe3.hp))
	local r5 = settleEnemyDeath(foe3, probePlayer)
	check(gs.playerXp == want and r5.xp == want,
		string.format('A3 族丁来源：入账 %d 经验（期望 %d），返回 xp %.1f levels %d —— 不做最后一击归属',
			gs.playerXp, want, r5.xp, r5.levels))

	-- A4 逃走的 / 还没死的：一律 0
	resetRogue()
	local flee = __TS__New(Enemy, 'SCOUT', 5300, 'E')
	flee.dead = true
	flee.escaped = true
	local r6 = settleEnemyDeath(flee, probePlayer)
	check(r6.xp == 0 and gs.playerXp == 0,
		string.format('A4 买通退兵：escaped=%s dead=%s → 入账 %d（应 0），返回 xp %.1f levels %d',
			tostring(flee.escaped), tostring(flee.dead), gs.playerXp, r6.xp, r6.levels))
	local alive = __TS__New(Enemy, 'SCOUT', 5350, 'E')
	local r7 = settleEnemyDeath(alive, probePlayer)
	check(r7.xp == 0 and gs.playerXp == 0,
		string.format('A4 未死的不入账：dead=%s → 返回 xp %.1f，playerXp %d',
			tostring(alive.dead), r7.xp, gs.playerXp))

	-- A5 三种敌手各自对账（期望值全部现算；杀统领的一笔会吃穿两级，所以要拿曲线预测对账）
	local ETYPES = { 'SCOUT', 'SAMURAI', 'BOSS' }
	for i = 1, #ETYPES do
		local t = ETYPES[i]
		resetRogue()
		local e = __TS__New(Enemy, t, 5400 + i * 30, 'E')
		e.hp = 0
		e.dead = true
		local exp = math.floor(GameConfig.ENEMIES[t].maxHp * XP.xpPerHp + 0.5)
		local pred = feedPredict(1, 0, exp)
		local r = settleEnemyDeath(e, probePlayer)
		check(r.xp == exp and r.levels == pred.levels
			and gs.playerLevel == pred.level and gs.playerXp == pred.xp,
			string.format('A5 %s：maxHp %d → 入账 %d，期望 floor…round(%d × %.2f) = %d；'
				.. '曲线预测 等级 1→%d（涨 %d 级）尾数 %d，实测 等级 %d（涨 %d 级）尾数 %d，欠账 %d',
				t, GameConfig.ENEMIES[t].maxHp, r.xp, GameConfig.ENEMIES[t].maxHp, XP.xpPerHp, exp,
				pred.level, pred.levels, pred.xp, gs.playerLevel, r.levels, gs.playerXp, gs.roguePending))
		check(gs.roguePending == pred.levels,
			string.format('A5 %s：涨几级就欠几次择选 —— 欠账 %d（预测 %d）', t, gs.roguePending, pred.levels))
	end

	-- A6 healOnKill / silverOnKill 只在这里结算（Player.ts 不做）
	resetRogue()
	local healCard = cardById('BLOOD_HEAL')
	local spoilCard = cardById('SPOILS_SILVER')
	gs.rogueStacks['BLOOD_HEAL'] = 1
	gs.rogueStacks['SPOILS_SILVER'] = 1
	probePlayer.hp = 100
	local silver0 = gs.silver
	local e6 = __TS__New(Enemy, 'SCOUT', 5600, 'E')
	e6.hp = 0
	e6.dead = true
	local r8 = settleEnemyDeath(e6, probePlayer)
	check(r8.heal == healCard.value and probePlayer.hp == 100 + healCard.value,
		string.format('A6 饮血止渴 %d 层：本次补气血 %.1f，主角 hp 100.0 → %.1f（卡值 %d）',
			1, r8.heal, probePlayer.hp, healCard.value))
	check(gs.silver - silver0 == spoilCard.value,
		string.format('A6 缴获赃银 %d 层：silver %.1f → %.1f（卡值 %d，差 %.1f）',
			1, silver0, gs.silver, spoilCard.value, gs.silver - silver0))
	probePlayer.hp = probePlayer.maxHp
end

-- ===================== B 升级曲线 =====================
local function sectionB()
	section('B 升级曲线：门槛 == round(base × growth^(n-1))，一笔经验能吃穿两级')
	for lvl = 1, 5 do
		resetRogue()
		gs.playerLevel = lvl
		local need = thresholdOf(lvl)
		check(gs:xpToNext() == need,
			string.format('B1 Lv.%d 门槛：xpToNext() 实测 %d，公式 round(%d × %.2f^%d) = %d',
				lvl, gs:xpToNext(), XP.base, XP.growth, lvl - 1, need))
		local lv = gs:addXp(need - 1)
		check(lv == 0 and gs.playerLevel == lvl and gs.playerXp == need - 1,
			string.format('B1 Lv.%d 喂 %d（差 1 点）：levels %d，level %d，xp %d，欠账 %d',
				lvl, need - 1, lv, gs.playerLevel, gs.playerXp, gs.roguePending))
		local lv2 = gs:addXp(1)
		check(lv2 == 1 and gs.playerLevel == lvl + 1 and gs.playerXp == 0 and gs.roguePending == 1,
			string.format('B1 Lv.%d 再补 1 点：levels %d → level %d，xp %d，欠账 %d',
				lvl, lv2, gs.playerLevel, gs.playerXp, gs.roguePending))
	end
	resetRogue()
	local lump = thresholdOf(1) + thresholdOf(2) + 3
	local lv3 = gs:addXp(lump)
	check(lv3 == 2 and gs.playerLevel == 3 and gs.roguePending == 2,
		string.format('B2 一笔 %d 经验（门槛 %d + %d）：levels %d，level %d，roguePending %d',
			lump, thresholdOf(1), thresholdOf(2), lv3, gs.playerLevel, gs.roguePending))
	check(gs.playerXp == lump - thresholdOf(1) - thresholdOf(2),
		string.format('B2 尾数留存：playerXp %d，期望 %d', gs.playerXp, lump - thresholdOf(1) - thresholdOf(2)))
	check(#gs.rogueOffer > 0 and #gs.rogueOffer <= XP.choices,
		string.format('B2 升级即摊候选 %d 张（choices %d，卡池 %d 张）', #gs.rogueOffer, XP.choices, #CARDS))
end

-- ===================== C 封顶 =====================
local function sectionC()
	section('C 封顶：到 maxLevel 后杀敌不再累积经验、不再欠择选')
	resetRogue()
	gs.playerLevel = XP.maxLevel
	check(gs:xpToNext() == 0,
		string.format('C Lv.%d（封顶）：xpToNext() 返回 %d（应 0，HUD 要念「圆满」而不是除零）',
			XP.maxLevel, gs:xpToNext()))
	local e = __TS__New(Enemy, 'BOSS', 5900, 'E')
	e.hp = 0
	e.dead = true
	local r = settleEnemyDeath(e, probePlayer)
	check(r.xp == 0 and r.levels == 0 and gs.playerXp == 0 and gs.roguePending == 0,
		string.format('C 封顶后杀统领：返回 xp %.1f levels %d，playerXp %d，roguePending %d（全应 0）',
			r.xp, r.levels, gs.playerXp, gs.roguePending))
	local lv = gs:addXp(9999)
	check(lv == 0 and gs.playerXp == 0 and gs.roguePending == 0,
		string.format('C 封顶后再喂 9999：levels %d，playerXp %d，roguePending %d（不存尾数、不欠账）',
			lv, gs.playerXp, gs.roguePending))
end

-- ===================== D 候选合法性 =====================
local function sectionD()
	section('D 候选合法性：存在 / 不重复 / 不超 choices / 不含已叠满；全叠满则空表')
	resetRogue()
	check(#CARDS >= XP.choices,
		string.format('D 卡池规模 %d 张 ≥ choices %d', #CARDS, XP.choices))
	for round = 1, 6 do
		local offer = gs:rollRogueOffer()
		local bad = nil
		local seen = {}
		for i = 1, #offer do
			local id = offer[i]
			local card = cardById(id)
			if card == nil then
				bad = '不存在:' .. tostring(id)
			else
				if seen[id] then bad = '重复:' .. tostring(id) end
				if gs:rogueStack(id) >= card.maxStacks then bad = '已叠满还被摊出:' .. tostring(id) end
			end
			seen[id] = true
		end
		check(#offer <= XP.choices and bad == nil,
			string.format('D%d 第 %d 批 %d 张（≤ %d）：%s', round, round, #offer, XP.choices,
				bad == nil and '全部合法' or ('违规 → ' .. bad)))
	end
	local fullId = CARDS[1].id
	gs.rogueStacks[fullId] = CARDS[1].maxStacks
	local leaked = 0
	local leakRounds = 30
	while leakRounds > 0 do
		leakRounds = leakRounds - 1
		local offer = gs:rollRogueOffer()
		for i = 1, #offer do
			if offer[i] == fullId then leaked = leaked + 1 end
		end
	end
	check(leaked == 0,
		string.format('D 已叠满的 %s（上限 %d）在 30 批候选里出现 %d 次（应 0）',
			fullId, CARDS[1].maxStacks, leaked))
	resetRogue()
	for i = 1, #CARDS do
		gs.rogueStacks[CARDS[i].id] = CARDS[i].maxStacks
	end
	local emptyOffer = gs:rollRogueOffer()
	check(#emptyOffer == 0,
		string.format('D %d 张全叠满：rollRogueOffer() 返回 %d 张（应 0 —— 这就是软锁防线的依据）',
			#CARDS, #emptyOffer))
end

-- ===================== E chooseRogue 防作弊 =====================
local function sectionE()
	section('E 防作弊：不在 offer 里的 id 被拒且一字不动；选定即扣欠账，不给二次机会')
	resetRogue()
	local offer = gs:rollRogueOffer()
	gs.roguePending = 1
	local cheatId = nil
	for i = 1, #CARDS do
		if not inOfferOf(offer, CARDS[i].id) then
			cheatId = CARDS[i].id
			break
		end
	end
	check(cheatId ~= nil, string.format('E 找到一个不在候选里的卡 id：%s', tostring(cheatId)))
	if cheatId ~= nil then
		local before = snapshotRogue()
		local okc = gs:chooseRogue(cheatId)
		local after = snapshotRogue()
		check(okc == false, string.format('E 选不在 offer 里的 %s：返回 %s（应 false）', cheatId, tostring(okc)))
		check(diffRogue(before, after) == nil,
			string.format('E 被拒后状态一字未动（层数 / 欠账 / 候选 / 等级 / 经验全对账）：%s',
				tostring(diffRogue(before, after))))
	end
	if #offer > 0 then
		local firstId = offer[1]
		gs.rogueStacks[firstId] = cardById(firstId).maxStacks
		local b2 = snapshotRogue()
		local okf = gs:chooseRogue(firstId)
		check(okf == false and diffRogue(b2, snapshotRogue()) == nil,
			string.format('E 已叠满的 %s 即便仍在 offer 里也不许选：返回 %s，差异 %s',
				firstId, tostring(okf), tostring(diffRogue(b2, snapshotRogue()))))
		gs.rogueStacks[firstId] = 0

		gs.roguePending = 0
		local b3 = snapshotRogue()
		local okn = gs:chooseRogue(firstId)
		check(okn == false and diffRogue(b3, snapshotRogue()) == nil,
			string.format('E 无欠账时不许选：返回 %s，差异 %s', tostring(okn), tostring(diffRogue(b3, snapshotRogue()))))

		gs.roguePending = 2
		local stack0 = gs:rogueStack(firstId)
		local oks = gs:chooseRogue(firstId)
		check(oks == true and gs:rogueStack(firstId) == stack0 + 1 and gs.roguePending == 1,
			string.format('E 正常选 %s：返回 %s，层数 %d → %d，欠账 2 → %d',
				firstId, tostring(oks), stack0, gs:rogueStack(firstId), gs.roguePending))
		local pend0 = gs.roguePending
		local stk0 = gs:rogueStack(firstId)
		local dup = gs:chooseRogue(firstId)
		check((dup == false and gs:rogueStack(firstId) == stk0 and gs.roguePending == pend0)
			or (dup == true and gs:rogueStack(firstId) == stk0 + 1 and gs.roguePending == pend0 - 1),
			string.format('E 二次选同一张 %s：返回 %s，层数 %d → %d，欠账 %d → %d（不许「加了层不扣账」）',
				firstId, tostring(dup), stk0, gs:rogueStack(firstId), pend0, gs.roguePending))
	end
end

-- ===================== 活场景现场 =====================
-- （上面已-forward declare 了 liveFoe / liveProj / startSnap / frozen 等量）

--- 塑一名筑城工匠快照，让 tickProjects 不因「全场无匠」而停摆（差分证明的前提）。
--- 主循环每帧会用真数组覆写它，所以只在「下一帧要看到它」的那些阶段末尾塑一次。
local function injectBuilder()
	for i = 1, #gs.villagers do
		if gs.villagers[i].id == 99998 then return false end
	end
	table.insert(gs.villagers, { id = 99998, role = 'BUILDER', hp = 110, maxHp = 110, x = 3400 })
	return true
end

local function prepareLive()
	resetRogue()
	-- 注入一名远滩涂的斥候：x 足够远，几秒内够不着任何建筑，只用来验「它有没有在走」
	liveFoe = __TS__New(Enemy, 'SCOUT', 6800, 'E')
	table.insert(RogueProbe.enemies, liveFoe)
	-- 开一处长工期 + 塞一名筑城工匠快照，让 remain 本来就该推进（差分证明的前提）
	liveProj = gs:startProject('HOUSE_UPGRADE', '探针工期', 3400, 600, 1, '')
	injectBuilder()
	-- 面上钉三张已知卡，H 段才好验 BODY_IRON 真生效
	gs.rogueOffer = { 'BODY_IRON', 'FIST_HEAVY', 'STEP_QILIN' }
	gs.roguePending = 1
	startSnap.foeX = liveFoe.x
	startSnap.dayTimer = gs.dayTimer
	startSnap.remain = liveProj.remain
	startSnap.builder = gs.builderCount
end

local function sectionDiff()
	section('F-差分 证明这三样本来源源不动地在推进（否则「不变」是喂绿）')
	-- 现场体检：探针的所有「不变」都建立在「场景还活着、gs 还是那个单例」上
	check(tostring(gs) == tostring(GS.GameState.instance),
		string.format('体检 gs 仍是 GameState 单例：探针手上 %s / 当前单例 %s', tostring(gs), tostring(GS.GameState.instance)))
	check(RogueProbe.hud.node.parent ~= nil,
		string.format('体检 hud 仍挂在场景树上（parent=%s）—— 场景没被切走', tostring(RogueProbe.hud.node.parent)))
	check(liveFoe.x < startSnap.foeX,
		string.format('差分 贼兵 x %.4f → %.4f（闸关着，应一直在走）', startSnap.foeX, liveFoe.x))
	check(gs.dayTimer < startSnap.dayTimer,
		string.format('差分 dayTimer %.4f → %.4f（白昼在流逝）', startSnap.dayTimer, gs.dayTimer))
	check(startSnap.builder >= 1,
		string.format('差分 工匠快照 %d 人（≥1 工期才不会停摆）', startSnap.builder))
	check(liveProj.remain < startSnap.remain,
		string.format('差分 工期 remain %.4f → %.4f（本来就该推进）', startSnap.remain, liveProj.remain))
	frozen.foeX = liveFoe.x
	frozen.dayTimer = gs.dayTimer
	frozen.remain = liveProj.remain
	RogueProbe.openRogue()
	check(RogueProbe.rogueGate == true and RogueProbe.hud:rogueModalVisible() == true,
		string.format('差分 面已立起：闸门镜像 %s，HUD visible %s',
			tostring(RogueProbe.rogueGate), tostring(RogueProbe.hud:rogueModalVisible())))
	-- 闸中主循环不跑同步，这一条能一直活到解闸后那一帧，于是「解闸后工期恢复推进」也是真推
	injectBuilder()
	dump('stage1-立面后')
end

-- ===================== F 弹窗真闸住模拟 =====================
local function sectionF()
	section('F 弹窗立着：贼兵 / 昼夜 / 工期一动不动，但 hud.update 照跑、输入全被闸')
	local hud = RogueProbe.hud
	check(RogueProbe.rogueGate == true,
		string.format('F 闸门镜像 %s（真值是 GameScene 闭包局部量 waitingRogueModal）', tostring(RogueProbe.rogueGate)))
	check(RogueProbe.victoryGate == false,
		string.format('F 两张闸各自独立：战报闸 %s 没被肉鸽面牵连', tostring(RogueProbe.victoryGate)))
	check(liveFoe.x == frozen.foeX,
		string.format('F 贼兵 x %.4f → %.4f（闸中应一丝不动）', frozen.foeX, liveFoe.x))
	check(gs.dayTimer == frozen.dayTimer,
		string.format('F dayTimer %.4f → %.4f（昼夜推进被掐）', frozen.dayTimer, gs.dayTimer))
	check(liveProj.remain == frozen.remain,
		string.format('F 工期 remain %.4f → %.4f（工期被掐）', frozen.remain, liveProj.remain))

	local p = RogueProbe.player
	local px0 = p.x
	local cd0 = p.lightCooldownTimer
	local sil0 = gs.silver
	local phase0 = gs.phase
	local food0 = gs.food
	hud.callbacks.onLightAttack()
	hud.callbacks.onQilinStep()
	hud.callbacks.onRally()
	hud.callbacks.onBribe()
	hud.callbacks.onInteract(0)
	hud.callbacks.onSkipDay()
	check(p.lightCooldownTimer == cd0 and p.x == px0,
		string.format('F 出拳 / 麒麟步被闸：lightCooldownTimer %.3f → %.3f，主角 x %.3f → %.3f',
			cd0, p.lightCooldownTimer, px0, p.x))
	check(gs.silver == sil0,
		string.format('F 撒银被闸：silver %.1f → %.1f', sil0, gs.silver))
	check(gs.phase == phase0 and gs.dayTimer == frozen.dayTimer,
		string.format('F 提前入夜被闸：phase %s → %s，dayTimer 仍是 %.4f', phase0, gs.phase, gs.dayTimer))
	check(gs.food == food0,
		string.format('F 交互被闸：food %.1f → %.1f（没有偷偷开工 / 招募）', food0, gs.food))
	check(hud.skillButtons[1].visible == false and hud.extraActionNode.visible == false,
		string.format('F 面立着时技能键与交互面板视觉上退场（第一颗 visible=%s，面板 visible=%s）',
			tostring(hud.skillButtons[1].visible), tostring(hud.extraActionNode.visible)))

	local staged = hud:rogueOfferOnStage()
	check(#staged == #gs.rogueOffer,
		string.format('F 面上装的卡 %d 张，与 gs.rogueOffer %d 张同数', #staged, #gs.rogueOffer))
	for i = 1, #staged do
		local card = cardById(staged[i])
		local parts = hud.rogueCards[i]
		check(card ~= nil and parts.name.text == card.name and parts.desc.text == card.desc,
			string.format('F 卡 %d（%s）：卡名「%s」/ 效应「%s」全部反解自 ROGUE_CARDS，没有写死',
				i, staged[i], tostring(parts.name.text), tostring(parts.desc.text)))
		check(parts.stack.text == string.format('已叠 %d / 上限 %d', gs:rogueStack(staged[i]), card.maxStacks),
			string.format('F 卡 %d 叠数行 = 「%s」', i, tostring(parts.stack.text)))
		check(parts.node.touchEnabled == true and parts.node.visible == true,
			string.format('F 卡 %d 可点且可见（touchEnabled=%s visible=%s）—— 弹窗自己没被闸掉',
				i, tostring(parts.node.touchEnabled), tostring(parts.node.visible)))
		local op = parts.node.opacity
		check(op > 0 and op <= 1.0,
			string.format('F 卡 %d opacity 实测 %.3f，落在值域 (0, 1.0]', i, op))
	end
	-- 闸中再打一次现场：stage2 抛过异常的话，这里能看出面还在不在
	dump('stage2-结尾')
	-- 为下一段的「hud.update 仍在跑」埋一个会变的值
	gs.playerLevel = 7
	gs.playerXp = 3
end

local function sectionF2()
	section('F2 闸中界面照旧刷新（早返回前仍调 hud.update，否则弹窗点不动）')
	local hud = RogueProbe.hud
	dump('stage3-开头')
	check(hud.levelLabel.text == 'Lv.7',
		string.format('F2 闸中立起后把 level 改成 7，驱动帧后 levelLabel = 「%s」（应 Lv.7 → 证明 hud.update 在跑）',
			tostring(hud.levelLabel.text)))
	check(hud.xpLabel.text == string.format('3/%d', thresholdOf(7)),
		string.format('F2 经验读数 = 「%s」，应 「3/%d」（xpToNext 现算，不是缓存）',
			tostring(hud.xpLabel.text), thresholdOf(7)))
	check(RogueProbe.rogueGate == true and hud:rogueModalVisible() == true,
		string.format('F2 闸门仍开着（镜像 %s，面 visible %s）', tostring(RogueProbe.rogueGate), tostring(hud:rogueModalVisible())))
	check(liveFoe.x == frozen.foeX and gs.dayTimer == frozen.dayTimer,
		string.format('F2 再多几帧依旧不动：贼兵 x %.4f，dayTimer %.4f', liveFoe.x, gs.dayTimer))
end

-- ===================== H 选完真生效 =====================
local function sectionH()
	section('H 选一张卡：层数 +1、铜皮铁骨把新增上限补成当前气血、面收起解闸')
	local hud = RogueProbe.hud
	local p = RogueProbe.player
	local card = cardById('BODY_IRON')
	local hp0 = p.hp
	local max0 = p.maxHp
	dump('stage3-选卡前')
	-- 分层定罪：先只动状态层（绕开 HUD），看 gs.chooseRogue 认不认这张卡
	local dOk, dRes = pcall(function() return gs:chooseRogue('BODY_IRON') end)
	lines[#lines + 1] = string.format('H 直调 gs.chooseRogue(BODY_IRON)：pcall=%s 返回=%s 层数=%d 欠账=%d offer=%d 闸门=%s',
		tostring(dOk), tostring(dRes), gs:rogueStack('BODY_IRON'), gs.roguePending, #gs.rogueOffer, tostring(RogueProbe.rogueGate))
	-- 把现场复原，好让 HUD 回调那条路单独走一遍
	gs.rogueStacks['BODY_IRON'] = 0
	gs.roguePending = 1
	gs.rogueOffer = { 'BODY_IRON', 'FIST_HEAVY', 'STEP_QILIN' }
	-- ⚠ 调用约定：HudCallbacks 把 onRogueChoose 声明成「方法」，TSTL 生成
	--   `onRogueChoose = function(____, id) ...`，多出一个 self 位。生产路径（HudLayer 自己）
	--   用的是冒号 `self.callbacks:onRogueChoose(id)`；探针必须照同样姿势调，
	--   点号调用会把卡 id 送进 self 位、id 收到 nil，状态层当场拒选（已踩过，现象是「毫无反应」）。
	local cbOk, cbErr = pcall(function() hud.callbacks:onRogueChoose('BODY_IRON') end)
	lines[#lines + 1] = 'H 经 HUD 回调选卡：pcall=' .. tostring(cbOk) .. ' err=' .. tostring(cbErr)
	dump('stage3-选卡后')
	check(gs:rogueStack('BODY_IRON') == 1,
		string.format('H 选 BODY_IRON 后层数 %d（应 1）', gs:rogueStack('BODY_IRON')))
	check(p.maxHp > GameConfig.PLAYER.maxHp,
		string.format('H maxHp %.1f > 配置基值 %.1f（值域断言，不只断言相等）', p.maxHp, GameConfig.PLAYER.maxHp))
	check(p.maxHp == GameConfig.PLAYER.maxHp + card.value,
		string.format('H maxHp %.1f == 配置 %.1f + 卡值 %d（容差对账）', p.maxHp, GameConfig.PLAYER.maxHp, card.value))
	check(p.hp > hp0,
		string.format('H 血量同步（B 路 onRogueChanged）：hp %.1f → %.1f，上限 %.1f → %.1f', hp0, p.hp, max0, p.maxHp))
	check(gs.roguePending == 0 and RogueProbe.rogueGate == false and hud:rogueModalVisible() == false,
		string.format('H 选完关面解闸：欠账 %d，闸门 %s，面 visible %s',
			gs.roguePending, tostring(RogueProbe.rogueGate), tostring(hud:rogueModalVisible())))
	check(#hud:rogueOfferOnStage() == 0,
		string.format('H 面收起后卡 id 清空（实测剩 %d 个）—— 闸外拿旧 id 也选不到东西', #hud:rogueOfferOnStage()))
	local b = snapshotRogue()
	hud.callbacks:onRogueChoose('FIST_HEAVY')
	check(diffRogue(b, snapshotRogue()) == nil,
		string.format('H 闸外选卡被拒（面没立着）：差异 %s', tostring(diffRogue(b, snapshotRogue()))))
end

local function sectionResume()
	section('H2/G 解闸后模拟恢复推进')
	local hud = RogueProbe.hud
	dump('stage4-开头')
	check(gs.dayTimer < frozen.dayTimer,
		string.format('解闸 dayTimer %.4f → %.4f（恢复流逝）', frozen.dayTimer, gs.dayTimer))
	check(liveFoe.x < frozen.foeX,
		string.format('解闸 贼兵 x %.4f → %.4f（恢复行走）', frozen.foeX, liveFoe.x))
	check(liveProj.remain < frozen.remain,
		string.format('解闸 工期 remain %.4f → %.4f（恢复施工）', frozen.remain, liveProj.remain))
	check(hud.skillButtons[1].visible == true and hud.extraActionNode.visible == true,
		string.format('解闸 技能键与交互面板恢复（第一颗 visible=%s，面板 visible=%s）',
			tostring(hud.skillButtons[1].visible), tostring(hud.extraActionNode.visible)))
end

-- ===================== G 绝不软锁 =====================
local function prepareG1()
	-- 十张全叠满，再把经验喂到「差 1 点升级」：下一具尸体到位就必然触发一次升级
	resetRogue()
	for i = 1, #CARDS do
		gs.rogueStacks[CARDS[i].id] = CARDS[i].maxStacks
	end
	gs.playerXp = thresholdOf(1) - 1
	local deadFoe = __TS__New(Enemy, 'SCOUT', 6900, 'E')
	deadFoe.hp = 0
	deadFoe.dead = true
	deadFoe.dying = 0
	table.insert(RogueProbe.enemies, deadFoe)
	g1Want = math.floor(GameConfig.ENEMIES.SCOUT.maxHp * XP.xpPerHp + 0.5)
end

local function sectionG1()
	section('G① 卡池全满时升级：主循环真跑了结算，但不弹面、欠账归零、模拟继续走')
	local hud = RogueProbe.hud
	local pred = feedPredict(1, thresholdOf(1) - 1, g1Want)
	check(gs.playerLevel == pred.level and gs.playerXp == pred.xp and pred.levels == 1,
		string.format('G① 生产链路真的跑了结算：门槛 %d 差 1 点 + 一具 %d 经验的尸体 → 等级 %d（预测 %d），'
			.. '尾数 %d（预测 %d）', thresholdOf(1), g1Want, gs.playerLevel, pred.level, gs.playerXp, pred.xp))
	check(hud:rogueModalVisible() == false and RogueProbe.rogueGate == false,
		string.format('G① 面没立起来：HUD visible=%s，闸门镜像=%s（卡池抽空时绝不弹空面）',
			tostring(hud:rogueModalVisible()), tostring(RogueProbe.rogueGate)))
	check(gs.roguePending == 0,
		string.format('G① 欠账被当场清零：roguePending %d（应 0，留着就是悬账）', gs.roguePending))
	check(#gs.rogueOffer == 0,
		string.format('G① 候选仍是空表：%d 张', #gs.rogueOffer))
end

local function prepareProd()
	-- 放开卡池，再验一次「生产链路自己会把面立起来」
	resetRogue()
	gs.playerXp = thresholdOf(1) - 1
	local deadFoe = __TS__New(Enemy, 'SCOUT', 6950, 'E')
	deadFoe.hp = 0
	deadFoe.dead = true
	deadFoe.dying = 0
	table.insert(RogueProbe.enemies, deadFoe)
end

local function sectionProd()
	section('生产链路自证：主循环杀敌 → 升级 → 自动摊三选一并立面（不经探针 openRogue）')
	local hud = RogueProbe.hud
	check(gs.playerLevel == 2 and gs.roguePending == 1,
		string.format('Prod 升级后欠账 %d（应 1），等级 %d', gs.roguePending, gs.playerLevel))
	check(RogueProbe.rogueGate == true and hud:rogueModalVisible() == true,
		string.format('Prod 面自动立起：闸门 %s，HUD visible %s',
			tostring(RogueProbe.rogueGate), tostring(hud:rogueModalVisible())))
	local staged = hud:rogueOfferOnStage()
	check(#staged == #gs.rogueOffer and #staged <= XP.choices and #staged > 0,
		string.format('Prod 面上 %d 张，与 gs.rogueOffer %d 张一致（choices %d）',
			#staged, #gs.rogueOffer, XP.choices))
	for i = 1, #staged do
		check(hud.rogueCards[i].id == staged[i],
			string.format('Prod 卡 %d 装的 id = %s（面与状态同源）', i, tostring(hud.rogueCards[i].id)))
	end
	-- G② 前置：面开着，然后把候选手工清空（模拟「被别处抽干」）
	gs.rogueOffer = {}
	g2Frozen.dayTimer = gs.dayTimer
	g2Frozen.foeX = liveFoe.x
end

local function sectionG2()
	section('G② 面开着而候选已空：保险当场关面，同一帧恢复模拟')
	local hud = RogueProbe.hud
	check(RogueProbe.rogueGate == false and hud:rogueModalVisible() == false,
		string.format('G② 保险关面：闸门 %s，HUD visible %s',
			tostring(RogueProbe.rogueGate), tostring(hud:rogueModalVisible())))
	check(gs.roguePending == 0,
		string.format('G② 悬账一并清掉：roguePending %d（应 0）', gs.roguePending))
	check(gs.dayTimer < g2Frozen.dayTimer,
		string.format('G② 同帧恢复推进：dayTimer %.4f → %.4f（绝不停在点不动的板上）',
			g2Frozen.dayTimer, gs.dayTimer))
	check(liveFoe.x < g2Frozen.foeX,
		string.format('G② 贼兵恢复行走：x %.4f → %.4f', g2Frozen.foeX, liveFoe.x))
end

-- ===================== C-live 封顶不冻结 =====================
local function prepareClive()
	resetRogue()
	gs.playerLevel = XP.maxLevel
	gs.playerXp = 0
	cliveFrozen.dayTimer = gs.dayTimer
	cliveFrozen.foeX = liveFoe.x
end

local function sectionClive()
	section('C-live 封顶后仍在跑的游戏：不弹面、不欠账、模拟照旧推进')
	local hud = RogueProbe.hud
	dump('stage8-开头')
	check(tostring(gs) == tostring(GS.GameState.instance) and hud.node.parent ~= nil,
		string.format('C-live 体检：gs=%s 单例=%s hud 在树上=%s',
			tostring(gs), tostring(GS.GameState.instance), tostring(hud.node.parent ~= nil)))
	check(hud:rogueModalVisible() == false and RogueProbe.rogueGate == false,
		string.format('C-live 没有面挡路：HUD visible %s，闸门 %s',
			tostring(hud:rogueModalVisible()), tostring(RogueProbe.rogueGate)))
	check(gs.dayTimer < cliveFrozen.dayTimer,
		string.format('C-live dayTimer %.4f → %.4f（封顶不会把游戏冻住）',
			cliveFrozen.dayTimer, gs.dayTimer))
	check(liveFoe.x < cliveFrozen.foeX,
		string.format('C-live 贼兵 %.4f → %.4f（照旧在走）', cliveFrozen.foeX, liveFoe.x))
	check(hud.xpLabel.text == '圆满',
		string.format('C-live 顶栏经验读数念「%s」（封顶时 xpToNext()==0，不能除零成 nan/inf）',
			tostring(hud.xpLabel.text)))
end

-- ===================== I / J HUD 落位与难度口径 =====================
local function liveBox()
	return {
		bx = Screen.uiBoxX, by = Screen.uiBoxY, bw = Screen.uiBoxW, bh = Screen.uiBoxH,
		right = Screen.uiBoxRight,
	}
end

local function measureTopBar(tag, box, hud)
	lines[#lines + 1] = ''
	lines[#lines + 1] = string.format('----- %s：uiWidth %.1f  安全框 x %.1f..%.1f  y %.1f..%.1f -----',
		tag, Screen.uiWidth, box.bx, box.right, box.by, box.by + box.bh)
	local lv = rectOf(hud.levelLabel)
	local bar = rectOf(hud.xpBarNode)
	local num = rectOf(hud.xpLabel)
	local diff = rectOf(hud.difficultyLabel)
	local top = rectOf(hud.topLabel)
	local sil = rectOf(hud.silverLabel)
	local grain = rectOf(hud.foodLabel)
	local pop = rectOf(hud.popLabel)
	local skip = rectOf(hud.skipDayBtn)
	local status = rectOf(hud.statusLabel)

	check(lv.w > 0 and lv.h > 0 and bar.w > 0 and bar.h > 0 and num.w > 0 and diff.w > 0,
		string.format('%s 四个新元素都量得到矩形：Lv %.1fx%.1f 杆 %.1fx%.1f 读数 %.1fx%.1f 难度 %.1fx%.1f'
			.. '（经验杆包在带 size 的宿主节点里，不是裸 DrawNode）',
			tag, lv.w, lv.h, bar.w, bar.h, num.w, num.h, diff.w, diff.h))

	check(lv.l >= box.bx - 0.5 and num.r <= box.right + 0.5 and bar.l >= box.bx - 0.5 and bar.r <= box.right + 0.5,
		string.format('%s 修行区 x %.2f..%.2f 整条落在内容安全框 %.2f..%.2f 内（不写死 48/20/1280）',
			tag, lv.l, num.r, box.bx, box.right))
	local topB = box.by + box.bh - 64
	local topT = box.by + box.bh
	check(lv.b >= topB - 0.5 and lv.t <= topT + 0.5 and bar.b >= topB - 0.5 and bar.t <= topT + 0.5
		and diff.b >= topB - 0.5 and diff.t <= topT + 0.5,
		string.format('%s 修行区 y：Lv %.2f..%.2f 杆 %.2f..%.2f 难度 %.2f..%.2f，顶栏带 %.2f..%.2f',
			tag, lv.b, lv.t, bar.b, bar.t, diff.b, diff.t, topB, topT))

	check(not overlaps(lv, bar) and not overlaps(bar, num) and not overlaps(lv, num) and not overlaps(lv, top),
		string.format('%s 修行区内部不相交：Lv %.2f..%.2f / 杆 %.2f..%.2f / 读数 %.2f..%.2f（标题右沿 %.2f）',
			tag, lv.l, lv.r, bar.l, bar.r, num.l, num.r, top.r))
	check(not overlaps(num, sil) and not overlaps(num, grain) and not overlaps(num, pop),
		string.format('%s 读数右沿 %.2f 未撞上白银 %.2f..%.2f / 粮草 %.2f..%.2f / 族丁 %.2f..%.2f',
			tag, num.r, sil.l, sil.r, grain.l, grain.r, pop.l, pop.r))
	check(num.r <= box.right - 470 - 14 + 0.5,
		string.format('%s 修行区右沿 %.2f ≤ 资源簇锚点 right-470-14 = %.2f（留 14 间隙，不抢位）',
			tag, num.r, box.right - 470 - 14))
	check(not overlaps(diff, status) and not overlaps(diff, skip),
		string.format('%s 难度文字 %.2f..%.2f 不与状态行 %.2f..%.2f / 跨行的提前入夜钮 %.2f..%.2f 相交',
			tag, diff.l, diff.r, status.l, status.r, skip.l, skip.r))

	local need = gs:xpToNext()
	local ratio = need > 0 and (gs.playerXp / need) or 1.0
	check(ratio >= 0 and ratio <= 1.0,
		string.format('%s 经验比例 %.4f（xp %d / 门槛 %d）落在值域 [0, 1]', tag, ratio, gs.playerXp, need))
	check(hud.levelLabel.text == string.format('Lv.%d', gs.playerLevel),
		string.format('%s Lv 文字 = 「%s」（反解自 gs.playerLevel %d）',
			tag, tostring(hud.levelLabel.text), gs.playerLevel))
	check(hud.xpLabel.text == (need > 0 and string.format('%d/%d', gs.playerXp, need) or '圆满'),
		string.format('%s 经验读数 = 「%s」，应「%s」', tag, tostring(hud.xpLabel.text),
			need > 0 and string.format('%d/%d', gs.playerXp, need) or '圆满'))
end

local function sectionIJ()
	section('I HUD 落位（1920x1080 + 等效 3440x1369 两遍）与 J 难度口径可见')
	local hud = RogueProbe.hud
	-- 先把修行区拉到一个「半程」状态再量：比例既不是 0 也不是 1，才验得出真在按经验走
	resetRogue()
	gs.playerXp = 25
	hud:update(0.016, nil, 0)
	check(hud.xpLabel.text == string.format('25/%d', thresholdOf(1)),
		string.format('I 半程读数 = 「%s」（应 25/%d）—— 证明读数真从 gs 取，不是卡满值',
			tostring(hud.xpLabel.text), thresholdOf(1)))
	measureTopBar('当前窗口', liveBox(), hud)

	-- 超宽屏等效复量：本项目反复踩过的坑 —— 写死的 48/20/1280 只在 16:9 下看不出来
	local fitUW = math.min(3440 / GameConfig.SCREEN_WIDTH, 1369 / GameConfig.SCREEN_HEIGHT)
	local uiWidthUW = 3440 / fitUW
	local realZoom = Screen.uiZoom
	Screen.uiZoom = View.size.width / uiWidthUW
	local boxUW = liveBox()
	local equiv = math.abs(Screen.uiWidth - uiWidthUW) <= 0.01
	check(equiv,
		string.format('等效性：伪造 uiZoom 后 uiWidth %.2f，真 3440 公式值 %.2f（水平等效；垂直不等效，只主张 X）',
			Screen.uiWidth, uiWidthUW))
	hud:relayout()
	hud:update(0.016, nil, 0)
	measureTopBar('3440x1369 等效', boxUW, hud)
	Screen.uiZoom = realZoom
	hud:relayout()
	hud:update(0.016, nil, 0)

	-- J 难度口径：文字必须等于 difficultyProfile(gs.difficulty).name，且跟着档位换
	local wantName = GC.difficultyProfile(gs.difficulty).name
	check(hud.difficultyLabel.text == wantName,
		string.format('J 顶栏难度文字「%s」== difficultyProfile(%s).name「%s」',
			tostring(hud.difficultyLabel.text), tostring(gs.difficulty), wantName))
	local other = nil
	for i = 1, #GC.DIFFICULTY_ORDER do
		if GC.DIFFICULTY_ORDER[i] ~= gs.difficulty then other = GC.DIFFICULTY_ORDER[i] end
	end
	check(other ~= nil and #GC.DIFFICULTY_ORDER >= 2,
		string.format('J 档位表 %d 档，找到对照档 %s', #GC.DIFFICULTY_ORDER, tostring(other)))
	if other ~= nil then
		local orig = gs.difficulty
		gs.difficulty = other
		hud:update(0.016, nil, 0)
		local want2 = GC.difficultyProfile(other).name
		check(hud.difficultyLabel.text == want2,
			string.format('J 切到 %s 后顶栏念「%s」（应「%s」—— 不写死、跟着档位走）',
				other, tostring(hud.difficultyLabel.text), want2))
		gs.difficulty = orig
		hud:update(0.016, nil, 0)
		check(hud.difficultyLabel.text == wantName,
			string.format('J 切回 %s 后顶栏念「%s」', tostring(orig), tostring(hud.difficultyLabel.text)))
	end
end

-- ===================== 清理：探针不许脏了活场景 =====================
local function cleanup()
	local list = RogueProbe.enemies
	for i = #list, 1, -1 do
		local e = list[i]
		if e == liveFoe or e.dead or e.escaped then
			pcall(function() e.node:removeFromParent() end)
			table.remove(list, i)
		end
	end
	if liveProj ~= nil then
		for i = #gs.projects, 1, -1 do
			if gs.projects[i] == liveProj then table.remove(gs.projects, i) end
		end
	end
	for i = #gs.villagers, 1, -1 do
		if gs.villagers[i].id == 99998 then table.remove(gs.villagers, i) end
	end
	pcall(function() RogueProbe.closeRogue() end)
	resetRogue()
	GScene.clearKillLedger()
	check(#RogueProbe.enemies == 0,
		string.format('清理 注入的敌手全部摘掉（场上剩 %d 名）', #RogueProbe.enemies))
	check(#gs.projects == 0,
		string.format('清理 探针工期已摘掉（gs.projects 剩 %d 处）', #gs.projects))
	check(GScene.killLedgerSize() == 0,
		string.format('清理 击杀台账已清空（剩 %d 具）', GScene.killLedgerSize()))
	check(#gs.villagers >= 0, string.format('清理 场上工匠快照 %d 条（真场景自己也会生人，不断言为 0）', #gs.villagers))
	local fakeLeft = 0
	for i = 1, #gs.villagers do
		if gs.villagers[i].id == 99998 then fakeLeft = fakeLeft + 1 end
	end
	check(fakeLeft == 0,
		string.format('清理 探针的假工匠快照已摘掉（剩 %d 条 id=99998，快照共 %d 条）', fakeLeft, #gs.villagers))
	dump('stage8-结尾')
end

-- ===================== 状态机：跨帧才量得出「不动」与「恢复」 =====================
local stage = 0
local clock = 0
-- ⚠ 末段必须有自己的帧窗口：曾经把 stage 8 写在「stage 7 同一次回调里」，
--   结果 C-live 的基线与断言同帧产生、「不动」被当成「冻住了」，读数自相矛盾。
local WAIT = { [0] = 1.2, [1] = 0.35, [2] = 0.6, [3] = 0.35, [4] = 0.35, [5] = 0.35, [6] = 0.3, [7] = 0.35, [8] = 0.45 }
local probe = Node()
probe:addTo(Director.entry)

local function runStage()
	if broken then return end
	if stage == 0 then
		if RogueProbe.live ~= true or RogueProbe.hud == nil then
			broken = true
			check(false, string.format('活场景没起来：RogueProbe.live=%s hud=%s —— 后续 F/G 段无法裁决',
				tostring(RogueProbe.live), tostring(RogueProbe.hud)))
			return
		end
		sectionA()
		sectionB()
		sectionC()
		sectionD()
		sectionE()
		prepareLive()
	elseif stage == 1 then
		sectionDiff()
	elseif stage == 2 then
		sectionF()
	elseif stage == 3 then
		sectionF2()
		sectionH()
	elseif stage == 4 then
		sectionResume()
		prepareG1()
	elseif stage == 5 then
		sectionG1()
		prepareProd()
	elseif stage == 6 then
		sectionProd()
	elseif stage == 7 then
		sectionG2()
		prepareClive()
	end
end

probe:schedule(function(dt)
	clock = clock + dt
	if clock < WAIT[stage] then return false end
	local ok, err = pcall(function() runStage() end)
	if not ok then
		fails = fails + 1
		checks = checks + 1
		lines[#lines + 1] = 'FAIL stage ' .. stage .. ' 抛错：' .. tostring(err)
	end
	clock = 0
	stage = stage + 1
	if stage == 9 then
		local ok2, err2 = pcall(function()
			sectionClive()
			sectionIJ()
			cleanup()
		end)
		if not ok2 then
			fails = fails + 1
			checks = checks + 1
			lines[#lines + 1] = 'FAIL 末段（C-live / I / J / 清理）抛错：' .. tostring(err2)
		end
		section(string.format('结论：断言 %d 条，FAIL %d 项', checks, fails))
		lines[#lines + 1] = fails == 0 and 'PASSED' or ('FAILED ' .. fails)
		Content:save(marker, table.concat(lines, '\n'))
		print('ROGUE_WRITTEN lines=' .. #lines .. ' checks=' .. checks .. ' fails=' .. fails)
		return true
	end
	return false
end)
