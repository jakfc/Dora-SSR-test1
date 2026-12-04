-- 美术缺口核对探针：把 ART 表逐条对账到磁盘，量出「哪些图真的不在、
-- 哪些只有 1x 没有 @2x、哪些 PERSON_TARGET 登记了却没有对应美术」。
--
-- 为什么必须跑：Assets.ts 的 artSpriteFromPath 在文件缺失时会**静默回退成色块**，
-- 所以缺图不会报错、只会让画面里混进扁平色块 —— 这正是「风格不统一」的可验证来源。
-- 光看目录列表不算数，要以 ART 登记的 path 为准逐条 exist。

local ____Dora = require('Dora')
local Content = ____Dora.Content
local Path = ____Dora.Path
local Assets = require('src.config.Assets')
local ART = Assets.ART
local PERSON_TARGET = Assets.PERSON_TARGET

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'artgap.txt')

local lines = {}
local nMissing, nNo2x, nOrphanTarget, nTotal = 0, 0, 0, 0

-- ART 是 Record<string, ArtSpec>，Lua 侧就是普通表，可以 pairs
for id, spec in pairs(ART) do
	nTotal = nTotal + 1
	local p = spec.path
	if type(p) ~= 'string' then
		lines[#lines + 1] = 'NOPATH ' .. id
		nMissing = nMissing + 1
	else
		local base = Path(projectRoot, p)
		local exists = false
		local okE, res = pcall(function() return Content:exist(base) end)
		if okE then exists = res == true end
		if not exists then
			lines[#lines + 1] = string.format('MISSING  %-28s -> %s', id, p)
			nMissing = nMissing + 1
		else
			-- 有图再看 @2x：artSpriteFromPath 优先取 @2x，没有就退回 1x（不致命，只糊）
			-- Path:getFileName 在本引擎不存在，直接用字符串拆
			local dir, file = p:match('^(.-)([^/]+)$')
			local stem, ext = nil, nil
			if file ~= nil then
				stem, ext = file:match('^(.+)(%.[^%.]+)$')
			end
			if stem ~= nil and dir ~= nil and ext ~= nil then
				local hi = Path(projectRoot, dir .. stem .. '@2x' .. ext)
				local okH, resH = pcall(function() return Content:exist(hi) end)
				if not (okH and resH == true) then
					lines[#lines + 1] = string.format('NO@2x    %-28s -> %s%s', id, dir, file)
					nNo2x = nNo2x + 1
				end
			end
		end
	end
end

-- PERSON_TARGET 里登记了目标人高、但 ART 里没有同名条目的（对账工具会跳过 = 盲区）
for id, want in pairs(PERSON_TARGET) do
	if ART[id] == nil then
		lines[#lines + 1] = string.format('ORPHAN   %-28s 目标 %.2f 人，但 ART 无此 id', id, want)
		nOrphanTarget = nOrphanTarget + 1
	end
end

table.sort(lines)

local head = {
	string.format('ART 登记 %d 条', nTotal),
	string.format('缺图（运行时回退色块）: %d', nMissing),
	string.format('有图但无 @2x（清晰度降级）: %d', nNo2x),
	string.format('PERSON_TARGET 孤儿（无对应美术）: %d', nOrphanTarget),
	'---',
}
Content:save(marker, table.concat(head, '\n') .. '\n' .. table.concat(lines, '\n'))
print(string.format('ARTGAP total=%d missing=%d no2x=%d orphan=%d',
	nTotal, nMissing, nNo2x, nOrphanTarget))
