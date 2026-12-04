-- [ts]: PixelFx.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local BlendFunc = ____Dora.BlendFunc -- 2
local Content = ____Dora.Content -- 4
local Node = ____Dora.Node -- 5
local Rect = ____Dora.Rect -- 6
local Size = ____Dora.Size -- 7
local Sprite = ____Dora.Sprite -- 8
local Texture2D = ____Dora.Texture2D -- 9
local Vec2 = ____Dora.Vec2 -- 11
local texCache = {} -- 72
local activeList = {} -- 73
local function loadTextureCached(path) -- 75
	local cached = texCache[path] -- 76
	if cached ~= nil then -- 76
		return cached -- 77
	end -- 77
	if not Content:exist(path) then -- 77
		return nil -- 78
	end -- 78
	local tex = Texture2D(path) -- 79
	if tex ~= nil then -- 79
		texCache[path] = tex -- 81
	end -- 81
	return tex -- 83
end -- 75
local function applyFrameRect(sprite, spec, idx) -- 86
	local col = idx % spec.cols -- 87
	local row = math.floor(idx / spec.cols) -- 88
	sprite.textureRect = Rect(col * spec.frameW, row * spec.frameH, spec.frameW, spec.frameH) -- 89
end -- 86
--- 在世界/UI 节点下播放一个由 pixelfx 导出的逐帧像素特效。
-- 贴图缺失时安全返回 undefined，不抛错。
function ____exports.playPixelFx(parent, spec, x, y, opts) -- 96
	if parent == nil or spec.frames <= 0 or spec.cols <= 0 or spec.fps <= 0 then -- 96
		return nil -- 104
	end -- 104
	local tex = loadTextureCached(spec.path) -- 106
	if tex == nil then -- 106
		return nil -- 107
	end -- 107
	local holder = Node() -- 109
	holder.x = x -- 110
	holder.y = y -- 111
	if (opts and opts.angle) ~= nil then -- 111
		holder.angle = opts.angle -- 112
	end -- 112
	if (opts and opts.zOrder) ~= nil then -- 112
		holder.order = opts.zOrder -- 113
	end -- 113
	local sprite = Sprite( -- 115
		tex, -- 115
		Rect(0, 0, spec.frameW, spec.frameH) -- 115
	) -- 115
	if sprite == nil then -- 115
		return nil -- 116
	end -- 116
	sprite.filter = "Point" -- 118
	local pivotX = spec.pivotX ~= nil and spec.pivotX or spec.frameW * 0.5 -- 119
	local pivotY = spec.pivotY ~= nil and spec.pivotY or spec.frameH * 0.5 -- 120
	sprite.anchor = Vec2(pivotX / spec.frameW, 1 - pivotY / spec.frameH) -- 121
	local scale = (opts and opts.scale) ~= nil and opts.scale or 2 -- 123
	sprite.size = Size(spec.frameW * scale, spec.frameH * scale) -- 124
	if (opts and opts.facingLeft) == true then -- 124
		sprite.scaleX = -1 -- 126
	end -- 126
	if (opts and opts.additive) == true then -- 126
		sprite.blendFunc = BlendFunc("SrcAlpha", "One") -- 129
	end -- 129
	if (opts and opts.opacity) ~= nil then -- 129
		sprite.opacity = opts.opacity -- 132
	end -- 132
	holder:addChild(sprite) -- 135
	parent:addChild(holder) -- 136
	local ____temp_14 -- 138
	if (opts and opts.loop) ~= nil then -- 138
		____temp_14 = opts.loop -- 138
	else -- 138
		____temp_14 = spec.loop == true -- 138
	end -- 138
	local loop = ____temp_14 -- 138
	local entry = { -- 139
		holder = holder, -- 140
		sprite = sprite, -- 141
		spec = spec, -- 142
		loop = loop, -- 143
		elapsed = 0, -- 144
		lastIdx = 0, -- 145
		done = false -- 146
	} -- 146
	activeList[#activeList + 1] = entry -- 148
	return { -- 150
		node = holder, -- 151
		stop = function(self) -- 152
			if entry.done then -- 152
				return -- 153
			end -- 153
			entry.done = true -- 154
			entry.holder:removeFromParent(true) -- 155
		end, -- 152
		isDone = function(self) -- 157
			return entry.done -- 158
		end -- 157
	} -- 157
end -- 96
--- 推进全部 pixelfx 特效帧；在主循环 `tickFx(dt)` 内自动调用。
function ____exports.tickPixelFx(dt) -- 164
	do -- 164
		local i = #activeList - 1 -- 165
		while i >= 0 do -- 165
			do -- 165
				local item = activeList[i + 1] -- 166
				if item.done then -- 166
					__TS__ArraySplice(activeList, i, 1) -- 168
					goto __continue21 -- 169
				end -- 169
				item.elapsed = item.elapsed + dt -- 171
				local rawIdx = math.floor(item.elapsed * item.spec.fps) -- 172
				local idx = rawIdx -- 173
				if item.loop then -- 173
					idx = (rawIdx % item.spec.frames + item.spec.frames) % item.spec.frames -- 175
				elseif rawIdx >= item.spec.frames then -- 175
					item.done = true -- 177
					item.holder:removeFromParent(true) -- 178
					__TS__ArraySplice(activeList, i, 1) -- 179
					goto __continue21 -- 180
				end -- 180
				if idx ~= item.lastIdx then -- 180
					item.lastIdx = idx -- 183
					applyFrameRect(item.sprite, item.spec, idx) -- 184
				end -- 184
			end -- 184
			::__continue21:: -- 184
			i = i - 1 -- 165
		end -- 165
	end -- 165
end -- 164
--- 清空全部活动中的 pixelfx 特效节点（切换场景时随 `clearFx()` 调用）。
function ____exports.clearPixelFx() -- 190
	for ____, item in ipairs(activeList) do -- 191
		if not item.done then -- 191
			item.done = true -- 193
			item.holder:removeFromParent(true) -- 194
		end -- 194
	end -- 194
	__TS__ArraySplice(activeList, 0, #activeList) -- 197
end -- 190
return ____exports -- 190