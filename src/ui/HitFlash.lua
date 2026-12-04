-- [ts]: HitFlash.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__SetDescriptor = ____lualib.__TS__SetDescriptor -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local BlendFunc = ____Dora.BlendFunc -- 1
local Color = ____Dora.Color -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
local ____Assets = require("src.config.Assets") -- 3
local artEachSprite = ____Assets.artEachSprite -- 3
--- 叠加混合缓存：BlendFunc 要在引擎跑起来之后才建，不能放模块顶层
local additiveCache = nil -- 33
--- Sprite 的默认混合（SrcAlpha + InvSrcAlpha，即标准 alpha 混合）：闪白结束必须还原成它
local normalCache = nil -- 35
--- 乘法调制的中性色（白）：还原时把闪色洗掉
local whiteCache = nil -- 37
--- 取「只加亮不遮挡」的混合函数（与 PixelFx / 气劲波的 additive 同一档）。
function ____exports.additiveBlend() -- 40
	if additiveCache == nil then -- 40
		additiveCache = BlendFunc("SrcAlpha", "One") -- 42
	end -- 42
	return additiveCache -- 44
end -- 40
local function normalBlend() -- 47
	if normalCache == nil then -- 47
		normalCache = BlendFunc("SrcAlpha", "InvSrcAlpha") -- 49
	end -- 49
	return normalCache -- 51
end -- 47
local function whiteColor() -- 54
	if whiteCache == nil then -- 54
		whiteCache = Color(255, 255, 255, 255) -- 56
	end -- 56
	return whiteCache -- 58
end -- 54
--- 一层贴在人物贴图上的受击闪白。
-- 用法：实体构造时 `new HitFlashFx(this.artNode)`（传**美术挂点**，不是实体节点）；
-- `takeDamage` 里 `play()`；每帧 `tick(dt)`。
-- 挂点下没有精灵（还没补图）时什么都不做 —— 那种角色由实体的程序化方块分支负责闪。
____exports.HitFlashFx = __TS__Class() -- 67
local HitFlashFx = ____exports.HitFlashFx -- 67
HitFlashFx.name = "HitFlashFx" -- 67
function HitFlashFx.prototype.____constructor(self, holder) -- 81
	self.timer = 0 -- 71
	self.total = 0 -- 73
	self.parry = false -- 75
	self.dirty = false -- 77
	self.applied = 0 -- 79
	self.holder = holder -- 82
end -- 81
function HitFlashFx.prototype.play(self, seconds, parry) -- 86
	if seconds == nil then -- 86
		seconds = 0 -- 86
	end -- 86
	if parry == nil then -- 86
		parry = false -- 86
	end -- 86
	local cfg = GameConfig.COMBAT_FX -- 87
	self.total = seconds > 0 and seconds or cfg.hitFlashSeconds -- 88
	self.timer = self.total -- 89
	self.parry = parry -- 90
	self.dirty = true -- 91
	self:apply() -- 92
end -- 86
function HitFlashFx.prototype.tick(self, dt) -- 96
	if not self.dirty and self.timer <= 0 then -- 96
		return -- 97
	end -- 97
	if self.timer > 0 then -- 97
		self.timer = math.max(0, self.timer - dt) -- 99
	end -- 99
	self:apply() -- 101
	if self.timer <= 0 then -- 101
		self.dirty = false -- 102
	end -- 102
end -- 96
function HitFlashFx.prototype.apply(self) -- 129
	local cfg = GameConfig.COMBAT_FX -- 130
	local on = self.timer > 0 -- 131
	local lit = 0 -- 132
	if on then -- 132
		local rgb = self.parry and cfg.parryFlashRgb or cfg.hitFlashRgb -- 134
		local tint = Color(rgb[1], rgb[2], rgb[3], 255) -- 135
		local additive = ____exports.additiveBlend() -- 136
		artEachSprite( -- 137
			self.holder, -- 137
			function(s) -- 137
				if s.visible then -- 137
					s.blendFunc = additive -- 139
					s.color = tint -- 140
					lit = lit + 1 -- 141
				else -- 141
					s.blendFunc = normalBlend() -- 144
					s.color = whiteColor() -- 145
				end -- 145
			end -- 137
		) -- 137
	else -- 137
		local normal = normalBlend() -- 149
		local white = whiteColor() -- 150
		artEachSprite( -- 151
			self.holder, -- 151
			function(s) -- 151
				s.blendFunc = normal -- 152
				s.color = white -- 153
			end -- 151
		) -- 151
	end -- 151
	self.applied = lit -- 156
end -- 129
__TS__SetDescriptor( -- 129
	HitFlashFx.prototype, -- 129
	"remain", -- 129
	{get = function(self) -- 129
		return self.timer -- 107
	end}, -- 107
	true -- 107
) -- 107
__TS__SetDescriptor( -- 107
	HitFlashFx.prototype, -- 107
	"active", -- 107
	{get = function(self) -- 107
		return self.timer > 0 -- 112
	end}, -- 112
	true -- 112
) -- 112
__TS__SetDescriptor( -- 112
	HitFlashFx.prototype, -- 112
	"isParry", -- 112
	{get = function(self) -- 112
		return self.parry -- 117
	end}, -- 117
	true -- 117
) -- 117
__TS__SetDescriptor( -- 117
	HitFlashFx.prototype, -- 117
	"flashingSprites", -- 117
	{get = function(self) -- 117
		return self.applied -- 126
	end}, -- 126
	true -- 126
) -- 126
return ____exports -- 126