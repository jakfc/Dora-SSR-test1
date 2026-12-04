-- [ts]: Sound.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ArrayIndexOf = ____lualib.__TS__ArrayIndexOf -- 1
local ____exports = {} -- 1
local sfxFilePath, SFX_DIR, SFX_FILES, sfxReady, missing -- 1
local ____Dora = require("Dora") -- 15
local Audio = ____Dora.Audio -- 15
local Content = ____Dora.Content -- 15
function sfxFilePath(id) -- 101
	local file = SFX_FILES[id] -- 102
	if file == nil then -- 102
		return nil -- 103
	end -- 103
	if sfxReady[id] == nil then -- 103
		local path = SFX_DIR .. file -- 105
		local ok = Content:exist(path) -- 106
		sfxReady[id] = ok -- 107
		if not ok then -- 107
			missing[#missing + 1] = id -- 108
		end -- 108
	end -- 108
	if sfxReady[id] ~= true then -- 108
		return nil -- 110
	end -- 110
	return SFX_DIR .. file -- 111
end -- 111
--- 缺哪些音频素材（逗号分隔），调试用
function ____exports.soundReportMissing() -- 193
	local out = "" -- 194
	local i = 0 -- 195
	while i < #missing do -- 195
		if i > 0 then -- 195
			out = out .. "," -- 197
		end -- 197
		out = out .. missing[i + 1] -- 198
		i = i + 1 -- 199
	end -- 199
	return out -- 201
end -- 193
SFX_DIR = "assets/audio/sfx/" -- 17
local BGM_DIR = "assets/audio/bgm/" -- 18
SFX_FILES = { -- 21
	arrow_shoot = "sfx_arrow_shoot.wav", -- 22
	arrow_hit = "sfx_arrow_hit.wav", -- 23
	cannon_fire = "sfx_cannon_fire.wav", -- 24
	cannon_hit = "sfx_cannon_hit.wav", -- 25
	sword_slash = "sfx_sword_slash.wav", -- 26
	qilin_punch = "sfx_qilin_punch.wav", -- 27
	shockwave = "sfx_shockwave.wav", -- 28
	hurt = "sfx_hurt.wav", -- 29
	enemy_die = "sfx_enemy_die.wav", -- 30
	coin_silver = "sfx_coin_silver.wav", -- 31
	build_hammer = "sfx_build_hammer.wav", -- 32
	farm_hoe = "sfx_farm_hoe.wav", -- 33
	upgrade = "sfx_upgrade.wav", -- 34
	recruit = "sfx_recruit.wav", -- 35
	drum_rally = "sfx_drum_rally.wav", -- 36
	gate_open = "sfx_gate_open.wav", -- 37
	wave_horn = "sfx_wave_horn.wav", -- 38
	ui_click = "sfx_ui_click.wav", -- 39
	ui_hover = "sfx_ui_hover.wav" -- 40
} -- 40
--- 背景乐 id -> 文件名
local BGM_FILES = { -- 44
	title = "bgm_title.wav", -- 45
	day = "bgm_day.wav", -- 46
	night = "bgm_night.wav", -- 47
	victory = "bgm_victory.wav", -- 48
	defeat = "bgm_defeat.wav" -- 49
} -- 49
--- 同一个音效两次播放的最小间隔（秒）。
-- 混战里几十个兵同时挥刀，不节流会糊成噪音又爆音。
local SFX_GAP = { -- 56
	build_hammer = 0.34, -- 57
	farm_hoe = 0.4, -- 58
	sword_slash = 0.14, -- 59
	qilin_punch = 0.22, -- 60
	arrow_shoot = 0.14, -- 61
	cannon_fire = 0.3, -- 62
	hurt = 0.22, -- 63
	enemy_die = 0.05, -- 64
	coin_silver = 0.1, -- 65
	ui_hover = 0.25 -- 66
} -- 66
local SFX_GAP_DEFAULT = 0.05 -- 68
local sfxOn = true -- 70
local bgmOn = true -- 71
local muted = false -- 72
local clock = 0 -- 73
local currentBgm = "" -- 74
local bgmToken = "" -- 75
sfxReady = {} -- 77
local lastPlay = {} -- 78
missing = {} -- 79
--- 进游戏前调用一次：提前确认音频文件是否存在，缺什么会在控制台报出来
function ____exports.soundPreload() -- 82
	for id in pairs(SFX_FILES) do -- 83
		sfxFilePath(id) -- 84
	end -- 84
	for id in pairs(BGM_FILES) do -- 86
		if not Content:exist(BGM_DIR .. BGM_FILES[id]) then -- 86
			missing[#missing + 1] = "bgm:" .. id -- 88
		end -- 88
	end -- 88
	if #missing > 0 then -- 88
		print("[Sound] 缺少音频素材：" .. ____exports.soundReportMissing()) -- 92
	end -- 92
end -- 82
--- 每帧推进内部时钟（只给节流用，不影响玩法时间）
function ____exports.soundTick(dt) -- 97
	clock = clock + dt -- 98
end -- 97
--- 放一个音效（自动节流；素材缺失或静音时什么也不做）
function ____exports.soundSfx(id) -- 115
	if not sfxOn or muted then -- 115
		return -- 116
	end -- 116
	local gap = SFX_GAP[id] == nil and SFX_GAP_DEFAULT or SFX_GAP[id] -- 117
	local last = lastPlay[id] -- 118
	if last ~= nil and clock - last < gap then -- 118
		return -- 119
	end -- 119
	local path = sfxFilePath(id) -- 120
	if path == nil then -- 120
		return -- 121
	end -- 121
	lastPlay[id] = clock -- 122
	Audio:play(path) -- 123
end -- 115
--- 放一个音效，且只在镜头附近响（远处山头上的厮杀不必吵到玩家）。
-- 
-- @param x 事件世界坐标；viewCenterX/viewWidth 为当前可视区域
function ____exports.soundSfxNear(id, x, viewCenterX, viewWidth) -- 130
	if math.abs(x - viewCenterX) > viewWidth * 0.62 then -- 130
		return -- 131
	end -- 131
	____exports.soundSfx(id) -- 132
end -- 130
--- 切换背景乐（同一首重复调用不会重头播；素材缺失则静默）
function ____exports.soundBgm(id) -- 136
	if currentBgm == id then -- 136
		return -- 137
	end -- 137
	local file = BGM_FILES[id] -- 138
	if file == nil then -- 138
		return -- 139
	end -- 139
	local path = BGM_DIR .. file -- 140
	if not Content:exist(path) then -- 140
		if __TS__ArrayIndexOf(missing, "bgm:" .. id) < 0 then -- 140
			missing[#missing + 1] = "bgm:" .. id -- 142
		end -- 142
		return -- 143
	end -- 143
	currentBgm = id -- 145
	bgmToken = path -- 146
	if bgmOn and not muted then -- 146
		Audio:playStream(path, true, 1) -- 149
	end -- 149
end -- 136
function ____exports.soundStopBgm() -- 153
	if currentBgm == "" then -- 153
		return -- 154
	end -- 154
	currentBgm = "" -- 155
	bgmToken = "" -- 156
	Audio:stopStream(0.8) -- 157
end -- 153
--- 静音开关：一把拧总音量，BGM 与音效同时静/响
function ____exports.soundSetMuted(value) -- 161
	muted = value -- 162
	Audio.globalVolume = muted and 0 or 1 -- 163
end -- 161
function ____exports.soundIsMuted() -- 166
	return muted -- 167
end -- 166
function ____exports.soundToggleMuted() -- 170
	____exports.soundSetMuted(not muted) -- 171
	if not muted and currentBgm ~= "" and bgmToken ~= "" then -- 171
		Audio:playStream(bgmToken, true, 0.6) -- 174
	end -- 174
	return muted -- 176
end -- 170
function ____exports.soundSetSfxEnabled(value) -- 179
	sfxOn = value -- 180
end -- 179
function ____exports.soundSetBgmEnabled(value) -- 183
	bgmOn = value -- 184
	if not value then -- 184
		Audio:stopStream(0.4) -- 186
	elseif not muted and bgmToken ~= "" then -- 186
		Audio:playStream(bgmToken, true, 0.4) -- 188
	end -- 188
end -- 183
return ____exports -- 183