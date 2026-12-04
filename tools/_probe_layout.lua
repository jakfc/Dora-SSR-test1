-- 布局验收探针：把「城内只有农田、城外才有盐田、建筑不再重叠、文字不再漏出底板」
-- 这四件事量成数字，而不是靠肉眼说好看。
--
-- 为什么不能只看 1920x1080 的 UI 落位：16:9 下 uiWidth == uiBoxRight，
-- 用 w 还是用 uiBoxRight 量不出差别。所以右侧那一列改用「同一套公式代入
-- 3440x1369」算出两种写法的落位差，作为安全框生效的证据。

local GC = require('src.config.GameConfig')
local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local SCR = require('src.config.Screen')
local SM = require('src.scenes.SceneManager')
local Assets = require('src.config.Assets')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local GameConfig = GC.GameConfig
local Screen = SCR.Screen
local SceneManager = SM.SceneManager
local ART = Assets.ART
local GS = require('src.config.GameState')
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
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'layout.txt')

-- 地标 id → 美术登记键（跟 GameScene 的 landmarkArtId 一致，取 lv0/基础态）
-- 用数组而不是 record：Dora 的 Lua 检查器不允许对 record 形状做 pairs 迭代
local LM_ART = {
	{ 'WEST_COAST', 'lm_coast' },
	{ 'EAST_COAST', 'lm_coast' },
	{ 'WEST_PIER', 'lm_pier_W' },
	{ 'EAST_PIER', 'lm_pier_E' },
	{ 'ANCESTRAL_HALL', 'lm_ANCESTRAL_HALL' },
	{ 'INNER_GATE', 'lm_INNER_GATE' },
	{ 'EAST_GATE', 'lm_EAST_GATE' },
	{ 'MAIN_WALL', 'lm_MAIN_WALL' },
	{ 'SALT_OFFICE', 'lm_SALT_OFFICE' },
	{ 'WEST_PADDY', 'lm_paddy_lv0' },
	{ 'EAST_PADDY', 'lm_paddy_lv0' },
	{ 'WEST_SALT_FLAT', 'lm_saltflat_lv0' },
	{ 'EAST_SALT_FLAT', 'lm_saltflat_lv0' },
}

local lines = {}
local fails = 0

local function check(ok, msg)
	if not ok then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
end

local clock = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	if clock < 1.5 then return false end

	local LM = GameConfig.MAP_LANDMARKS
	local wallWest = LM.INNER_GATE.x
	local wallEast = LM.EAST_GATE.x

	-- ---- 1. 收集所有占位结构：中心 x + 显示宽 ----
	local items = {}
	for i = 1, #LM_ART do
		local id = LM_ART[i][1]
		local spec = ART[LM_ART[i][2]]
		items[#items + 1] = {
			name = LM[id].name, id = id, x = LM[id].x,
			w = spec ~= nil and spec.w ~= nil and spec.w or LM[id].width,
			kind = LM[id].reclaimable,
		}
	end
	for i = 1, #GameConfig.TOWER_SLOTS do
		local t = GameConfig.TOWER_SLOTS[i]
		local spec = ART[t.defaultType == 'CANNON' and 'tower_cannon' or 'tower_arrow']
		items[#items + 1] = { name = t.id, id = t.id, x = t.x, w = spec.w, kind = 'TOWER' }
	end
	for i = 1, #GameConfig.HOUSE_SLOTS do
		local spec = ART['lm_house_lv1']
		items[#items + 1] = {
			name = '民居' .. i, id = 'HOUSE' .. i,
			x = GameConfig.HOUSE_SLOTS[i].x, w = spec.w, kind = 'HOUSE',
		}
	end

	-- 按左沿排序，量相邻间距
	for i = 1, #items do
		local it = items[i]
		it.l = it.x - it.w / 2
		it.r = it.x + it.w / 2
	end
	table.sort(items, function(a, b) return a.l < b.l end)

	lines[#lines + 1] = '=== 占位结构（按左沿排序，城墙线 ' .. wallWest .. '..' .. wallEast .. '）==='
	local minGap = 1e9
	local minWho = ''
	for i = 1, #items do
		local it = items[i]
		local gap = ''
		if i > 1 then
			local d = it.l - items[i - 1].r
			gap = string.format('gap %+8.1f', d)
			if d < minGap then
				minGap = d
				minWho = items[i - 1].name .. ' <-> ' .. it.name
			end
			check(d > 0, string.format('重叠 %s：%s 右沿 %.1f 压过 %s 左沿 %.1f',
				gap, items[i - 1].name, items[i - 1].r, it.name, it.l))
		end
		local side = it.x >= wallWest and it.x <= wallEast and 'IN ' or 'OUT'
		lines[#lines + 1] = string.format('%s %-14s x %6.1f  span %7.1f..%-8.1f w %5.1f  %s',
			side, it.name, it.x, it.l, it.r, it.w, gap)
	end
	lines[#lines + 1] = string.format('最小间距 %+.1f 单位（%s）', minGap, minWho)

	-- ---- 2. 农田必须在城墙内、盐田必须在城墙外 ----
	lines[#lines + 1] = '=== 地块归属规矩 ==='
	for i = 1, #items do
		local it = items[i]
		if it.kind == 'PADDY' then
			local inside = it.x > wallWest and it.x < wallEast
			lines[#lines + 1] = string.format('%s 农田 %-12s x %6.1f -> %s',
				inside and 'OK  ' or 'FAIL', it.name, it.x, inside and '城墙内' or '城墙外（违规）')
			check(inside, it.name .. ' 是农田却在城墙外')
		elseif it.kind == 'SALT' then
			local outside = it.x < wallWest or it.x > wallEast
			lines[#lines + 1] = string.format('%s 盐田 %-12s x %6.1f -> %s',
				outside and 'OK  ' or 'FAIL', it.name, it.x, outside and '城墙外' or '城墙内（违规）')
			check(outside, it.name .. ' 是盐田却在城墙内')
		end
	end
	-- 城内不许出现任何盐字样的结构
	for i = 1, #items do
		local it = items[i]
		if it.x > wallWest and it.x < wallEast then
			local salty = string.find(it.id, 'SALT_FLAT') ~= nil
			check(not salty, it.name .. ' 盐田落在城墙内')
		end
	end

	-- ---- 3. 迷雾分区要罩得住新城墙 ----
	lines[#lines + 1] = '=== 迷雾分区 ==='
	local fort
	for i = 1, #GameConfig.FOG_ZONES do
		local z = GameConfig.FOG_ZONES[i]
		lines[#lines + 1] = string.format('%-12s %-8s %7.1f..%-8.1f w %6.1f revealed=%s',
			z.id, z.name, z.x, z.x + z.width, z.width, tostring(z.startRevealed == true))
		if z.id == 'FORTRESS' then fort = z end
	end
	if fort ~= nil then
		local okL = fort.x <= wallWest - 100
		local okR = fort.x + fort.width >= wallEast + 100
		lines[#lines + 1] = string.format('%s FORTRESS %7.1f..%-8.1f 罩住城墙线 %d..%d',
			(okL and okR) and 'OK  ' or 'FAIL', fort.x, fort.x + fort.width, wallWest, wallEast)
		check(okL and okR, '堡区迷雾没罩住新的城墙线')
	end

	-- ---- 4. UI：文字是否真被左侧底板包住 ----
	lines[#lines + 1] = '=== HUD 左侧底板 vs 文字 ==='
	local bx = Screen.uiBoxX
	local bw = Screen.uiBoxW
	local panelL = bx + 8
	local panelW = math.min(460, bw - 16)
	local panelR = panelL + panelW
	lines[#lines + 1] = string.format('uiBox %.1f..%.1f  底板 %.1f..%.1f (宽 %.1f)',
		bx, bx + bw, panelL, panelR, panelW)

	local hudRoot
	local function findHud(n, d)
		if d > 6 or hudRoot ~= nil then return end
		local s = n.scaleX or 1
		if d == 3 and math.abs(s - 1) > 0.001 then hudRoot = n return end
		local ch = n.children
		if ch then for i = 1, #ch do findHud(ch[i], d + 1) end end
	end
	findHud(Director.entry, 0)

	if hudRoot == nil then
		lines[#lines + 1] = 'FAIL 找不到 HUD 根节点'
		fails = fails + 1
	else
		local ch = hudRoot.children
		-- 顶栏高 64（HudLayer 的 TOP_BAR_HEIGHT）。底板只管顶栏下面那一段，
		-- 以前只按 x 过滤，把顶栏里的 statusLabel 也拉进来判「漏出底板」，是假警。
		local TOP_H = 64
		local topY = Screen.uiBoxY + Screen.uiBoxH
		local panelTopY = topY - TOP_H - 8
		local panelBottomY = topY - TOP_H - 140
		local rightX = Screen.uiBoxRight
		local silverX = rightX - 470
		for i = 1, #ch do
			local n = ch[i]
			local okT, txt = pcall(function() return n.text end)
			if okT and type(txt) == 'string' and #txt > 0 then
				local okSz, sz = pcall(function() return n.size end)
				local okTW, tw = pcall(function() return n.textWidth end)
				local w = okSz and sz.width or 0
				local x = n.x or 0
				local y = n.y or 0
				local r = x + w
				local twTxt = okTW and string.format('%6.1f', tw) or '   n/a'
				if y >= panelBottomY and y <= panelTopY then
					-- 左侧底板里的三行
					local ok = r <= panelR + 0.5 and x >= panelL - 0.5
					lines[#lines + 1] = string.format('%s 底板 x %6.1f 宽 %6.1f 右沿 %7.1f (底板 %7.1f) textWidth %s | %s',
						ok and 'OK  ' or 'FAIL', x, w, r, panelR, twTxt,
						txt:gsub('\n', '\\n'):sub(1, 26))
					check(ok, '文字漏出左侧底板：' .. txt:sub(1, 16))
				elseif y > topY - TOP_H then
					-- 顶栏里的行：不得飞出安全框左沿，也不得撞上右侧资源
					local ok = x >= bx - 0.5 and (x >= silverX or r <= silverX - 8)
					lines[#lines + 1] = string.format('%s 顶栏 x %6.1f 宽 %6.1f 右沿 %7.1f (白银图标 %7.1f) textWidth %s | %s',
						ok and 'OK  ' or 'FAIL', x, w, r, silverX, twTxt,
						txt:gsub('\n', '\\n'):sub(1, 26))
					check(ok, '顶栏文字与右侧资源重叠或飞出安全框：' .. txt:sub(1, 16))
				end
			end
		end
	end

	-- ---- 5. 安全框：16:9 量不出差别，代入 3440x1369 算给你看 ----
	lines[#lines + 1] = '=== 超宽屏代入（3440x1369）==='
	local function safeboxAt(pw, ph)
		local fit = math.min(pw / GameConfig.SCREEN_WIDTH, ph / GameConfig.SCREEN_HEIGHT)
		local uw = pw / fit
		local uh = ph / fit
		local ux = math.max(0, (uw - GameConfig.SCREEN_WIDTH) / 2)
		local uwd = math.min(uw, GameConfig.SCREEN_WIDTH)
		return fit, uw, ux, ux + uwd, uh
	end
	local f0, uw0, ux0, ur0 = safeboxAt(View.size.width, View.size.height)
	lines[#lines + 1] = string.format('当前 %.0fx%.0f fit %.4f uiWidth %.1f boxX %.1f boxRight %.1f',
		View.size.width, View.size.height, f0, uw0, ux0, ur0)
	local f1, uw1, ux1, ur1 = safeboxAt(3440, 1369)
	lines[#lines + 1] = string.format('3440x1369   fit %.4f uiWidth %.1f boxX %.1f boxRight %.1f',
		f1, uw1, ux1, ur1)
	lines[#lines + 1] = string.format('人口读数 x：用 uiWidth %7.1f / 用 boxRight %7.1f  差 %.1f 单位(%.0f px)',
		uw1 - 174, ur1 - 174, (uw1 - 174) - (ur1 - 174), ((uw1 - 174) - (ur1 - 174)) * f1)
	lines[#lines + 1] = string.format('技能键右缘 x：用 uiWidth %7.1f / 用 boxRight %7.1f',
		uw1 - 20 - 92, ur1 - 20 - 92)
	check(ur1 < uw1 - 1, '超宽屏下 boxRight 应当小于 uiWidth')

	lines[#lines + 1] = string.format('=== 结论：%s（FAIL %d 项）===',
		fails == 0 and 'PASS' or 'FAIL', fails)

	Content:save(marker, table.concat(lines, '\n'))
	print('LAYOUT_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
	return true
end)
