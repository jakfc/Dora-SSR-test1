-- 营建门禁探针：三件事一次量清
--   1) 炮台（CANNON）到底是不是「范围武器 + 更贵 + 数值更高」，六座塔的类型分布；
--   2) 没有筑城工匠时，工期到底走不走（BUILD_STALL_WITHOUT_BUILDER）；有匠又会不会复工；
--   3) 脚手架有没有随工期一节节长高，竣工后有没有先拆架再摘节点。
--
-- 手法说明（都是踩过的坑）：
--   · 探针没有输入注入手段（tolua 的 onTapEnded 是注册器不是可重调处理器），所以
--     「点击投银」这一层只能靠生成的 Lua 当静态证据；这里量的是它下游的工期与画面。
--   · 工期推进用 gs:startProject + gs:tickProjects 直接驱动：GameScene 每帧也会 tick，
--     但无匠停摆时它一秒都不走，所以探针里的读数不会被双份推进污染。
--   · 脚手架高度量的是 tag=='scaffold' 那个外框的 size.height（GameScene 每帧把它
--     刷成当前架高），不去猜 DrawNode 的绘制指令 —— DrawNode 的几何读不出来。
--   · 遍历沿用 _probe_btnrect.lua 的修正版：带 size 的节点，其子节点原点 =
--     position - anchor*size（矩形左下角），漏掉这一步量出来的落位本身就错半格。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local GS = require('src.config.GameState')
local GC = require('src.config.GameConfig')
local SM = require('src.scenes.SceneManager')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local SceneManager = SM.SceneManager
local GameConfig = GC.GameConfig
local gs = GS.GameState.instance

SceneManager:register('TITLE', TitleScene.TitleScene)
SceneManager:register('GAME', GameScene.GameScene)
SceneManager:register('GAMEOVER', function()
	return GameOverScene.GameOverScene(gs.isVictory)
end)

gs:reset()
SceneManager:start('GAME')

Director.entry:onUpdate(function()
	SceneManager:tick()
	return false
end)

local searchPaths = Content.searchPaths
local projectRoot = nil
if searchPaths ~= nil then
	projectRoot = searchPaths[1]
end
if projectRoot == nil then
	projectRoot = Content.writablePath
end
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'build.txt')

local lines = {}
local fails = 0
local vw, vh = 0, 0
local camZoom = 1

local function check(cond, msg)
	if cond then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return cond
end

-- 找脚手架外框：返回 { h = 架高, w = 半宽*2, screenX, screenY }
local scaffoldInfo = nil
local textHits = {}

local function collect()
	scaffoldInfo = nil
	textHits = {}
	local vw2, vh2 = vw, vh
	local cz = camZoom

	local function walk(n, pOriginX, pOriginY, pAcc)
		local axw = pOriginX + (n.x or 0) * pAcc
		local ayw = pOriginY + (n.y or 0) * pAcc
		local acc = pAcc * (n.scaleX or 1)
		local okAn, an = pcall(function() return n.anchor end)
		local okSz, sz = pcall(function() return n.size end)
		local sw = okSz and sz.width or 0
		local sh = okSz and sz.height or 0
		local anx = okAn and an.x or 0
		local any = okAn and an.y or 0
		local lx = axw - anx * sw * acc
		local ly = ayw - any * sh * acc

		if n.tag == 'scaffold' and scaffoldInfo == nil then
			scaffoldInfo = {
				h = sh,
				w = sw,
				screenX = (lx + sw / 2) * cz + vw2 / 2,
				screenY = ly * cz + vh2 / 2,
			}
		end

		local ch = n.children
		if ch then
			for i = 1, #ch do
				local okT, t = pcall(function() return ch[i].text end)
				if okT and type(t) == 'string' and #t > 0 then
					textHits[#textHits + 1] = tostring(ch[i].visible) .. '|' .. t
				end
			end
			for i = 1, #ch do walk(ch[i], lx, ly, acc) end
		end
	end

	walk(Director.entry, 0, 0, 1)
end

local function hasText(sub)
	for i = 1, #textHits do
		if textHits[i]:find(sub, 1, true) ~= nil then return textHits[i] end
	end
	return nil
end

-- 开局快照里到底有几个工匠（正常应为 0：三名闲置族丁 + 王叔杲）
local function realBuilders()
	return gs.builderCount
end

local probeProject = nil
local h30, h95 = -1, -1
local teardownH, teardownGone = -1, false
local buildersAtStart = -1

local clock = 0
local stage = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	local cam = Director.currentCamera
	camZoom = cam.zoom
	vw, vh = View.size.width, View.size.height

	-- 阶段 0：配置对账（类型分布 + 炮台数值 + 工匠门槛开关）
	if stage == 0 and clock > 1.5 then
		lines[#lines + 1] = string.format('VIEW %.0fx%.0f camZoom %.4f', vw, vh, camZoom)
		local arrow = GameConfig.TOWER_STATS.ARROW
		local cannon = GameConfig.TOWER_STATS.CANNON
		local nArrow, nCannon, paidCannon = 0, 0, 0
		local costList = {}
		for i = 1, #GameConfig.TOWER_SLOTS do
			local s = GameConfig.TOWER_SLOTS[i]
			if s.defaultType == 'ARROW' then
				nArrow = nArrow + 1
			else
				nCannon = nCannon + 1
			end
			if not s.unlocked then
				costList[#costList + 1] = string.format('%s %s %d两', s.id, s.defaultType, s.unlockCost)
				if s.defaultType == 'CANNON' then
					paidCannon = paidCannon + 1
				end
			end
		end
		lines[#lines + 1] = string.format('SLOTS arrow=%d cannon=%d paidCannon=%d  %s',
			nArrow, nCannon, paidCannon, table.concat(costList, ' | '))
		check(nCannon >= 2, string.format('六座塔里炮台占 %d 座（不是清一色箭楼）', nCannon))
		check(paidCannon == nCannon, '花钱修的全是炮台（白送的三座才是箭楼）')
		check(cannon.damage > arrow.damage, string.format('炮台单发 %d > 箭楼 %d', cannon.damage, arrow.damage))
		check(cannon.splashRadius > 0 and arrow.splashRadius == 0,
			string.format('炮台溅射 ±%d、箭楼 %d（范围武器只属于炮台）',
				cannon.splashRadius, arrow.splashRadius))
		check(cannon.range > arrow.range, string.format('炮台射程 %d > 箭楼 %d', cannon.range, arrow.range))
		check(cannon.baseHp > arrow.baseHp, string.format('炮台台基血 %d > 箭楼 %d', cannon.baseHp, arrow.baseHp))
		check(cannon.cooldown > arrow.cooldown,
			string.format('炮台装填 %.1fs 慢于箭楼 %.1fs（范围武器的代价）', cannon.cooldown, arrow.cooldown))
		check(cannon.garrisonSlots == 1, string.format('炮台只吃 %d 名炮手（齐射发数=驻兵数，给两名等于双倍炮弹）',
			cannon.garrisonSlots))
		check(cannon.upgradeCost > arrow.upgradeCost,
			string.format('炮台升级 %d两 > 箭楼 %d两', cannon.upgradeCost, arrow.upgradeCost))
		check(GameConfig.BUILD_REQUIRES_BUILDER and GameConfig.BUILD_STALL_WITHOUT_BUILDER,
			'工匠门槛两个开关都开着（不开工 + 不停摆则无意义）')
		buildersAtStart = realBuilders()
		lines[#lines + 1] = string.format('START builders=%d projects=%d silver=%d pop=%d',
			buildersAtStart, #gs.projects, gs.silver, gs.populationCount)
		stage = 1
		clock = 0
		return false
	end

	-- 阶段 1：无匠停摆 / 有匠复工 / 匠没了再冻住
	if stage == 1 and clock > 0.4 then
		check(buildersAtStart == 0, string.format('开局工匠 %d 名（所以任何工程此刻都不该动工）', buildersAtStart))
		probeProject = gs:startProject('LAND_RECLAIM', '探针工地', 1200, 30, 1, 'WEST_SALT_FLAT')
		gs:tickProjects(1.0)
		check(math.abs(probeProject.remain - 30) < 0.001,
			string.format('无匠停工：投了 1 秒工期，remain 仍是 %.3f（一秒没走）', probeProject.remain))
		-- 借一名工匠上场（只改快照，GameScene 下一帧会覆写回来，所以三步连着在同一回调里做完）
		gs.villagers = { { id = 999, role = 'BUILDER', hp = 110, maxHp = 110, x = 1200 } }
		gs:tickProjects(1.0)
		check(probeProject.remain < 30 and probeProject.remain > 29,
			string.format('有匠复工：一秒走了 %.3f 秒（BUILD_RATE_IDLE %.1f 打底，在场匠 %d 名各加 %.1f）',
				30 - probeProject.remain, GameConfig.BUILD_RATE_IDLE, probeProject.workers,
				GameConfig.BUILD_RATE_PER_BUILDER))
		gs.villagers = {}
		local frozen = probeProject.remain
		gs:tickProjects(1.0)
		check(math.abs(probeProject.remain - frozen) < 0.001,
			string.format('工匠散伙后再冻住：又投 1 秒，remain 仍是 %.3f', probeProject.remain))
		stage = 2
		clock = 0
		return false
	end

	-- 阶段 2：脚手架跟着工期长高（30% -> 95%）
	if stage == 2 and clock > 0.5 then
		collect()
		check(scaffoldInfo ~= nil, '工地上一开工就立起了脚手架（tag=scaffold 的外框在场景树里）')
		if scaffoldInfo ~= nil then
			lines[#lines + 1] = string.format('SCAFFOLD h=%.1f w=%.1f screenX %.0f screenY %.0f',
				scaffoldInfo.h, scaffoldInfo.w, scaffoldInfo.screenX, scaffoldInfo.screenY)
		end
		probeProject.remain = probeProject.total * 0.5
		stage = 3
		clock = 0
		return false
	end

	if stage == 3 and clock > 0.4 then
		collect()
		h30 = scaffoldInfo ~= nil and scaffoldInfo.h or -1
		local hit = hasText('无匠停工')
		check(hit ~= nil, '工地牌子上写着「无匠停工」：' .. tostring(hit))
		probeProject.remain = probeProject.total * 0.05
		stage = 4
		clock = 0
		return false
	end

	if stage == 4 and clock > 0.4 then
		collect()
		h95 = scaffoldInfo ~= nil and scaffoldInfo.h or -1
		local maxH = GameConfig.SCAFFOLD.maxHeight.LAND_RECLAIM
		lines[#lines + 1] = string.format('GROW pct30 h=%.1f  pct95 h=%.1f  落架高度上限 %d', h30, h95, maxH)
		check(h95 > h30, string.format('工期从 50%% 推到 95%%，架高从 %.1f 长到 %.1f（一节节搭起来）', h30, h95))
		check(h95 <= maxH + 0.001, string.format('架高 %.1f 不超过 SCAFFOLD.maxHeight=%d', h95, maxH))
		-- 竣工：把 remain 压到 0，下一帧 GameScene 的 tickProjects 自己结算并触发拆架
		probeProject.remain = 0
		stage = 5
		clock = 0
		return false
	end

	-- 阶段 5：拆架 —— 节点不是当场消失，而是先退高再摘掉
	if stage == 5 and clock > 0.3 then
		collect()
		teardownH = scaffoldInfo ~= nil and scaffoldInfo.h or -1
		local maxH = GameConfig.SCAFFOLD.maxHeight.LAND_RECLAIM
		check(#gs.projects == 0, '工程已从施工队列里结算掉（projects=0）')
		check(scaffoldInfo ~= nil, string.format('竣工 0.3s 后脚手架还在拆（h=%.1f），不是贴图直接消失', teardownH))
		check(teardownH > 0 and teardownH < maxH,
			string.format('拆架中：架高 %.1f 已在 0 与落架上限 %d 之间（从上往下退）', teardownH, maxH))
		check(hasText('false|探针工地') ~= nil,
			'拆架时进度条与牌子已隐掉（visible=false 的「探针工地」标签）：' .. tostring(hasText('false|探针工地')))
		if scaffoldInfo ~= nil then
			lines[#lines + 1] = string.format('TEARDOWN h=%.1f', teardownH)
		end
		stage = 6
		clock = 0
		return false
	end

	-- 拆架实墙时间 = teardownSeconds / GAME_SPEED ≈ 1.83s，所以窗口给 2.4s
	if stage == 6 and clock > 2.4 then
		collect()
		teardownGone = scaffoldInfo == nil
		check(teardownGone, string.format('拆架 %.2fs 后工地节点已摘干净（scaffold=%s）',
			GameConfig.SCAFFOLD.teardownSeconds, tostring(scaffoldInfo)))
		lines[#lines + 1] = string.format('DONE builders=%d projects=%d landLv(WEST_SALT_FLAT)=%d',
			realBuilders(), #gs.projects, gs:landLevelOf('WEST_SALT_FLAT'))
		lines[#lines + 1] = string.format('SUMMARY fails=%d scaffold h30=%.1f h95=%.1f teardown=%.1f gone=%s',
			fails, h30, h95, teardownH, tostring(teardownGone))
		Content:save(marker, table.concat(lines, '\n'))
		print('BUILD_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
		return true
	end

	return false
end)
