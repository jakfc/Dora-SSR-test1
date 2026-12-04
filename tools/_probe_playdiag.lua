-- 一次性勘察探针 2（用完即删）：验证仿真台架的第二层承重件。
--   1) 合成键真能推动主角走路（而不是只能读状态）；
--   2) hud.callbacks 这扇「玩家动作口」能用冒号调用打通招募 / 三选一 / 战报；
--   3) Villager 的 public get（onWall）在生成的 Lua 里读得到布尔值；
--   4) 伤害归因（debug.getinfo 取调用者文件名）在真刀真枪的一夜里能分出 贼兵/族丁/陷阱；
--   5) 吞吐计时手段（entry 里没有 App 全局，得找替代品）。
-- 只读评测：不改 src/ 任何文件。
local Dora = require('Dora')
local Director = Dora.Director
local Node = Dora.Node
local Content = Dora.Content
local Path = Dora.Path
local Keyboard = Dora.Keyboard
local GC = require('src.config.GameConfig').GameConfig
local GS = require('src.config.GameState').GameState
local SceneMod = require('src.scenes.GameScene')
local EnemyMod = require('src.entities.Enemy')
local VillagerMod = require('src.entities.Villager')
local TrapMod = require('src.entities.Trap')
local ScreenMod = require('src.config.Screen')

local gs = GS.instance
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'playdiag.txt')

local lines = {}
local function say(text)
	lines[#lines + 1] = text
	print(text)
end

-- ---- 计时手段勘察 ----
say('T0 os 库类型 ' .. type(os) .. ' / os.clock ' .. type(os and os.clock)
	.. ' / os.time ' .. type(os and os.time)
	.. ' / os.date ' .. type(os and os.date))
local t0ok, t0val = pcall(function()
	return os.clock()
end)
say('T0 os.clock() ok=' .. tostring(t0ok) .. ' val=' .. tostring(t0val))
local dok, dval = pcall(function()
	return Director:getTotalFrames()
end)
say('T0 Director.getTotalFrames ok=' .. tostring(dok) .. ' val=' .. tostring(dval))
local sok, sval = pcall(function()
	return Director.timeFromStart
end)
say('T0 Director.timeFromStart ok=' .. tostring(sok) .. ' val=' .. tostring(sval))

-- ---- 构造器登记 + 伤害归因 ----
local vreg = {}
local eregs = {}
local vproto = VillagerMod.Villager.prototype
local eproto = EnemyMod.Enemy.prototype
local origVCtor = vproto.____constructor
vproto.____constructor = function(self, x, role)
	origVCtor(self, x, role)
	vreg[#vreg + 1] = self
end
local origECtor = eproto.____constructor
eproto.____constructor = function(self, etype, x, side)
	origECtor(self, etype, x, side)
	eregs[#eregs + 1] = self
end

local dmgBySource = {}
local function bump(tag, lost, asked)
	local rec = dmgBySource[tag]
	if rec == nil then
		rec = { hits = 0, amount = 0, asked = 0 }
		dmgBySource[tag] = rec
		say('D0 新归因桶 ' .. tag)
	end
	rec.hits = rec.hits + 1
	rec.amount = rec.amount + lost
	rec.asked = rec.asked + asked
end
local function callerTag()
	local ok, info = pcall(debug.getinfo, 3, 'S')
	if not ok or info == nil then
		return 'noframe'
	end
	local src = tostring(info.source)
	local name = string.match(src, '([^/\\]+)%.lua$')
	if name == nil then
		name = string.match(src, '([^/\\]+)$')
	end
	return name == nil and 'unknown' or name
end
local origTake = eproto.takeDamage
eproto.takeDamage = function(self, amount, knockback)
	local before = self.hp
	origTake(self, amount, knockback)
	local lost = before - self.hp
	if lost < 0 then
		lost = 0
	end
	bump(callerTag(), lost, amount)
end
local origTerrain = eproto.terrainDamage
eproto.terrainDamage = function(self, amount)
	local before = self.hp
	origTerrain(self, amount)
	local lost = before - self.hp
	if lost < 0 then
		lost = 0
	end
	bump('TRAP', lost, amount)
end

-- ---- schedule 拦截 + 合成键盘 ----
local captured = {}
local nodeMt = nil
local nodeMtSaved = nil
local function installScheduleTrap()
	local tmp = Node()
	nodeMt = getmetatable(tmp)
	if nodeMt == nil or type(nodeMt) ~= 'table' or type(nodeMt.__index) ~= 'function' then
		return false
	end
	nodeMtSaved = nodeMt.__index
	nodeMt.__index = function(self, k)
		if k == 'schedule' then
			return function(node, cb)
				captured[#captured + 1] = { node = node, cb = cb }
				return node ~= nil and cb ~= nil
			end
		end
		return nodeMtSaved(self, k)
	end
	return true
end

local HOLD = {}
local TAP = {}
local kbMt = getmetatable(Keyboard)
local kbSaved = kbMt.__index
kbMt.__index = function(self, k)
	if k == 'isKeyPressed' then
		return function(node, name)
			return HOLD[name] == true and node ~= nil
		end
	end
	if k == 'isKeyDown' then
		return function(node, name)
			return TAP[name] == true and node ~= nil
		end
	end
	return kbSaved(self, k)
end

local stageRoot = Node()
stageRoot:addTo(Director.entry)
ScreenMod.Screen.sync(stageRoot)
installScheduleTrap()
gs:setDifficulty('HARD')
gs:reset()
local sceneNode = SceneMod.GameScene()
if nodeMt ~= nil then
	nodeMt.__index = nodeMtSaved
end
local loop = nil
for i = 1, #captured do
	if captured[i].node == sceneNode then
		loop = captured[i].cb
	end
end
local rp = SceneMod.RogueProbe
local player = rp.player
local enemies = rp.enemies
local hud = rp.hud
say('B0 抓到回调=' .. #captured .. ' loop=' .. tostring(loop ~= nil)
	.. ' hud=' .. tostring(hud ~= nil) .. ' callbacks=' .. tostring(hud ~= nil and hud.callbacks ~= nil)
	.. ' 可视世界宽=' .. string.format('%.1f', ScreenMod.Screen.width))

local STEP_DT = 0.05
local GAME_STEP = STEP_DT * GC.GAME_SPEED
local simT = 0
local steps = 0
local lastErr = ''
local function clearKeys()
	HOLD['A'] = false
	HOLD['D'] = false
	HOLD['Space'] = false
	HOLD['L'] = false
	TAP['E'] = false
	TAP['J'] = false
	TAP['K'] = false
	TAP['F'] = false
end
local function stepN(n)
	for _ = 1, n do
		local ok, e = pcall(loop, STEP_DT)
		if not ok then
			lastErr = tostring(e)
			say('E0 步进报错 ' .. lastErr)
			return false
		end
		simT = simT + GAME_STEP
		steps = steps + 1
		clearKeys()
	end
	return true
end

local driver = Node()
driver:addTo(stageRoot)
local stage = 1
local function finish()
	say('Z 结束 steps=' .. steps .. ' 游戏秒=' .. string.format('%.2f', simT) .. ' 报错=' .. lastErr)
	local t1ok, t1val = pcall(function()
		return os.clock()
	end)
	if t1ok and t1val ~= nil and t0val ~= nil then
		say('Z os.clock 墙钟秒=' .. string.format('%.3f', t1val - t0val)
			.. ' 每步毫秒=' .. string.format('%.3f', (t1val - t0val) * 1000 / math.max(1, steps)))
	end
	for tag, rec in pairs(dmgBySource) do
		say('Z 归因 ' .. tag .. ' 次数=' .. rec.hits .. ' 实掉=' .. string.format('%.1f', rec.amount)
			.. ' 请求=' .. string.format('%.1f', rec.asked))
	end
	kbMt.__index = kbSaved
	vproto.____constructor = origVCtor
	eproto.takeDamage = origTake
	eproto.terrainDamage = origTerrain
	lines[#lines + 1] = 'REPORTED'
	Content:save(marker, table.concat(lines, '\n') .. '\n')
end

driver:schedule(function()
	if stage == 1 then
		-- C1 合成键推动主角
		local x0 = player.x
		for _ = 1, 40 do
			HOLD['D'] = true
			if not stepN(1) then
				break
			end
		end
		say('C1 按住 D 四十步：x ' .. string.format('%.1f', x0) .. ' -> ' .. string.format('%.1f', player.x)
			.. ' 位移=' .. string.format('%.1f', player.x - x0)
			.. ' 期望=' .. string.format('%.1f', GC.PLAYER.moveSpeed * GAME_STEP * 40))
		local x1 = player.x
		for _ = 1, 20 do
			HOLD['A'] = true
			if not stepN(1) then
				break
			end
		end
		say('C1 按住 A 二十步：x ' .. string.format('%.1f', x1) .. ' -> ' .. string.format('%.1f', player.x))
		stage = 2
		return false
	end
	if stage == 2 then
		-- C2 玩家动作口：站到宗祠按 E 档 0 = 投银招募
		player.x = GC.MAP_LANDMARKS.ANCESTRAL_HALL.x
		player.node.x = player.x
		stepN(2)
		local lm = player:findNearestLandmark()
		say('C2 站定后 findNearestLandmark=' .. tostring(lm)
			.. ' silver=' .. gs.silver .. ' freeSlots=' .. gs.freeSlots .. ' pop=' .. gs.populationCount)
		local silver0 = gs.silver
		hud.callbacks:onInteract(0)
		say('C2 按 E 档0 之后 silver ' .. silver0 .. ' -> ' .. gs.silver
			.. ' 招募队列=' .. #gs.recruits .. ' 捐银池=' .. gs:donationOf('HALL:RECRUIT'))
		stepN(150)
		say('C2 4.5 游戏秒后 活族丁=' .. #vreg .. ' 队列=' .. #gs.recruits .. ' pop=' .. gs.populationCount)
		stage = 3
		return false
	end
	if stage == 3 then
		-- C3 提前入夜 → 贼兵上滩 → 陷阱与伤害归因
		hud.callbacks:onSkipDay()
		stepN(4)
		say('C3 phase=' .. tostring(gs.phase) .. ' 贼兵构造=' .. #eregs .. ' 场上=' .. #enemies)
		stage = 4
		return false
	end
	if stage == 4 then
		-- C4 把一名贼兵搬到西滩鹿砦上，验陷阱归因与磨损
		if #enemies > 0 then
			local e = enemies[1]
			e.x = GC.TRAP.SLOTS[1].x
			e.node.x = e.x
			local hp0 = e.hp
			stepN(60)
			local snap = TrapMod.trapSnapshots()
			say('C4 贼兵钉在鹿砦 60 步：hp ' .. string.format('%.1f', hp0) .. ' -> ' .. string.format('%.1f', e.hp)
				.. ' terrainDamageTaken=' .. string.format('%.2f', e.terrainDamageTaken)
				.. ' terrainHits=' .. e.terrainHits .. ' slowed=' .. tostring(e.slowed)
				.. ' slowRemain=' .. string.format('%.3f', e.slowRemain))
			say('C4 陷阱 wear=' .. snap[1].wear .. '/' .. snap[1].durability
				.. ' trigger=' .. snap[1].triggerCount .. ' broken=' .. tostring(snap[1].broken))
		else
			say('C4 场上没贼兵，跳过陷阱段')
		end
		stage = 5
		return false
	end
	if stage == 5 then
		-- C5 隔离实例验 getter：onWall / garrisoned / carrying
		local lualib = require('lualib_bundle')
		local probeWorld = Node()
		probeWorld:addTo(stageRoot)
		local archer = lualib.__TS__New(VillagerMod.Villager, GC.MAP_LANDMARKS.MAIN_WALL.x, 'ARCHER')
		probeWorld:addChild(archer.node)
		archer:tickAnim(0.016)
		say('C5 隔离弓手 rawget(prototype,onWall)=' .. tostring(rawget(vproto, 'onWall'))
			.. ' 实例读 onWall=' .. tostring(archer.onWall)
			.. ' garrisoned=' .. tostring(archer.garrisoned)
			.. ' carrying=' .. tostring(archer.carrying)
			.. ' wallPostIdx=' .. tostring(archer.wallPostIdx))
		archer:boardWall(3)
		say('C5 boardWall(3) 之后 onWall=' .. tostring(archer.onWall)
			.. ' wallPostIdx=' .. tostring(archer.wallPostIdx)
			.. ' node.y=' .. string.format('%.1f', archer.node.y)
			.. ' 期望=' .. string.format('%.1f', GC.GROUND_Y + GC.WALL_WALK.lift)
			.. ' x=' .. string.format('%.1f', archer.x))
		archer:leaveWall()
		say('C5 leaveWall 之后 onWall=' .. tostring(archer.onWall) .. ' node.y=' .. string.format('%.1f', archer.node.y))
		probeWorld:removeFromParent()
		stage = 6
		return false
	end
	if stage == 6 then
		-- C6 肉鸽三选一的闸：addXp → openRogue → 模拟冻住 → onRogueChoose → 解闸
		local lv0 = gs.playerLevel
		gs:addXp(40)
		say('C6 addXp(40) 之后 level ' .. lv0 .. ' -> ' .. gs.playerLevel
			.. ' pending=' .. gs.roguePending .. ' offer=' .. #gs.rogueOffer)
		rp.openRogue()
		stepN(3)
		local timer0 = gs.dayTimer
		stepN(20)
		say('C6 闸门 rogueGate=' .. tostring(rp.rogueGate)
			.. ' 二十步后 dayTimer 变化=' .. string.format('%.3f', timer0 - gs.dayTimer)
			.. '（应为 0 = 模拟真被掐住）')
		local id0 = gs.rogueOffer[1]
		hud.callbacks:onRogueChoose(id0)
		stepN(3)
		say('C6 选卡 ' .. tostring(id0) .. ' 之后 stacks=' .. gs:rogueStack(tostring(id0))
			.. ' pending=' .. gs.roguePending .. ' rogueGate=' .. tostring(rp.rogueGate)
			.. ' player.maxHp=' .. tostring(player.maxHp) .. ' attackDamage=' .. tostring(player.attackDamage))
		stage = 7
		return false
	end
	if stage == 7 then
		-- C7 夜战推进：让第一夜跑完，看贼兵接战与归因
		local guard = enemies[1]
		if guard ~= nil then
			guard.x = GC.MAP_LANDMARKS.EAST_GATE.x - 40
			guard.node.x = guard.x
		end
		stepN(400)
		say('C7 夜战 400 步 day=' .. gs.day .. ' phase=' .. tostring(gs.phase)
			.. ' 场上贼兵=' .. #enemies .. ' 构造总数=' .. #eregs
			.. ' 击杀=' .. gs.totalKills .. ' hallHp=' .. gs.ancestralHallHp
			.. ' 外门=' .. gs.outerGateHp .. ' 内门=' .. gs.eastGateHp
			.. ' 水门=' .. gs.innerGateHp .. ' 主角downs=' .. player.downs)
		local snap = TrapMod.trapSnapshots()
		for i = 1, #snap do
			say('C7 陷阱 ' .. snap[i].id .. ' wear=' .. snap[i].wear .. '/' .. snap[i].durability
				.. ' trigger=' .. snap[i].triggerCount .. ' broken=' .. tostring(snap[i].broken))
		end
		stage = 8
		return false
	end
	if stage == 8 then
		-- C8 胜利战报口：把第一夜打完（清场）验 victoryGate 与 onVictoryModalConfirm
		for i = #enemies, 1, -1 do
			enemies[i]:takeDamage(99999, 0)
		end
		stepN(30)
		say('C8 清场后 victoryGate=' .. tostring(rp.victoryGate)
			.. ' wavesCleared=' .. gs.wavesCleared .. ' silver=' .. gs.silver .. ' day=' .. gs.day)
		hud.callbacks:onVictoryModalConfirm()
		stepN(4)
		say('C8 确认后 day=' .. gs.day .. ' phase=' .. tostring(gs.phase)
			.. ' dayTimer=' .. string.format('%.1f', gs.dayTimer) .. ' victoryGate=' .. tostring(rp.victoryGate))
		stage = 9
		return false
	end
	finish()
	return true
end)
