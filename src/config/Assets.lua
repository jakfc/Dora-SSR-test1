-- [ts]: Assets.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__StringSubstring = ____lualib.__TS__StringSubstring -- 1
local ____exports = {} -- 1
local hiPathOf, texOf, fitOf, artSpriteFromPath, missingPaths, hiPathCache -- 1
local ____Dora = require("Dora") -- 1
local Content = ____Dora.Content -- 1
local Rect = ____Dora.Rect -- 1
local Size = ____Dora.Size -- 1
local Sprite = ____Dora.Sprite -- 1
local Texture2D = ____Dora.Texture2D -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____FrameScale = require("src.config.FrameScale") -- 2
local frameScaleOf = ____FrameScale.frameScaleOf -- 2
function hiPathOf(path) -- 361
	local cached = hiPathCache[path] -- 362
	if cached ~= nil then -- 362
		return #cached > 0 and cached or nil -- 363
	end -- 363
	local hi = __TS__StringSubstring(path, 0, #path - 4) .. "@2x.png" -- 364
	local ok = Content:exist(hi) -- 366
	hiPathCache[path] = ok and hi or "" -- 367
	return ok and hi or nil -- 368
end -- 368
function texOf(path) -- 372
	local hi = hiPathOf(path) -- 373
	if hi ~= nil then -- 373
		local high = Texture2D(hi) -- 375
		if high ~= nil and high.width > 0 and high.height > 0 then -- 375
			return high -- 376
		end -- 376
	end -- 376
	if not Content:exist(path) then -- 376
		missingPaths[path] = true -- 379
		return nil -- 380
	end -- 380
	local dim = Texture2D(path) -- 382
	if dim == nil or dim.width <= 0 or dim.height <= 0 then -- 382
		missingPaths[path] = true -- 384
		return nil -- 385
	end -- 385
	return dim -- 387
end -- 387
function fitOf(spec, texW, texH) -- 404
	local padTop = spec.padTop or 0 -- 405
	local padBottom = spec.padBottom or 0 -- 406
	local cropTop = spec.cropTop or 0 -- 407
	local visible = 1 - cropTop -- 408
	local w = 0 -- 409
	local h = 0 -- 410
	if spec.h ~= nil then -- 410
		h = spec.h / math.max(0.05, 1 - padTop - padBottom) * visible -- 413
		w = h * (texW / texH) -- 414
	elseif spec.w ~= nil then -- 414
		w = spec.w -- 416
		h = w * (texH / texW) * visible -- 417
	else -- 417
		w = texW -- 419
		h = texH * visible -- 420
	end -- 420
	local denom = cropTop > 0 and visible or 1 -- 422
	local anchorY = spec.ay ~= nil and spec.ay or padBottom / math.max(0.05, denom) -- 423
	local crop = cropTop > 0 and Rect(0, texH * cropTop, texW, texH * visible) or nil -- 424
	return {w = w, h = h, anchorY = anchorY, crop = crop} -- 425
end -- 425
function artSpriteFromPath(path, spec, applySize) -- 439
	if applySize == nil then -- 439
		applySize = true -- 439
	end -- 439
	local dim = texOf(path) -- 440
	if dim == nil then -- 440
		return nil -- 441
	end -- 441
	local sprite = Sprite(dim) -- 442
	if sprite == nil then -- 442
		missingPaths[path] = true -- 444
		return nil -- 445
	end -- 445
	local fit = fitOf(spec, dim.width, dim.height) -- 447
	local frameK = frameScaleOf(path) -- 451
	if frameK ~= 1 then -- 451
		fit.w = fit.w * frameK -- 453
		fit.h = fit.h * frameK -- 454
	end -- 454
	if fit.crop ~= nil then -- 454
		sprite.textureRect = fit.crop -- 456
	end -- 456
	sprite.anchor = Vec2(spec.ax ~= nil and spec.ax or 0.5, fit.anchorY) -- 457
	if applySize then -- 457
		sprite.size = Size(fit.w, fit.h) -- 458
	end -- 458
	if spec.flipX == true then -- 458
		sprite.scaleX = -1 -- 459
	end -- 459
	return sprite -- 460
end -- 460
--- 总开关：改成 false 可一次性回到纯程序化绘制（对比用）。
____exports.USE_ART = true -- 29
--- 人高基准：所有立在地上的东西，高度都用「人」为单位标注。
-- 1 人 = 50 设计像素（族丁 villager_* 的画布高）。
-- 这张表就是「美术素材和人的对应关系」，改素材时照它量，别凭手感。
____exports.PERSON_H = 50 -- 57
--- 各资产相对人的身高目标值（单位：人）。
-- 只用管世界里的立物；UI/图标不参与。
-- `tools/audit_person_scale.py` 会拿实测值跟这里对账，差值超过 0.2 人就算不合格。
____exports.PERSON_TARGET = { -- 64
	villager_IDLE = 1, -- 66
	villager_FARMER = 1, -- 67
	villager_SALT_WORKER = 1, -- 68
	villager_BUILDER = 1, -- 69
	villager_MILITIA = 1, -- 70
	villager_KUNG_FU = 1, -- 71
	villager_ARCHER = 1, -- 72
	player_idle = 1.08, -- 74
	enemy_SCOUT = 1.04, -- 76
	enemy_SAMURAI = 1.24, -- 77
	enemy_BOSS = 1.64, -- 78
	tool_hoe = 0.52, -- 80
	tool_shovel = 0.52, -- 81
	tool_hammer = 0.52, -- 82
	tool_spear = 0.52, -- 83
	tool_manual = 0.52, -- 84
	tool_bow = 0.52, -- 85
	salvage_driftwood = 0.48, -- 86
	salvage_salt_bag = 0.48, -- 87
	lm_paddy_lv0 = 0.7, -- 89
	lm_paddy_lv1 = 0.7, -- 90
	lm_paddy_lv2 = 0.7, -- 91
	lm_paddy_lv3 = 0.7, -- 92
	lm_saltflat_lv0 = 1, -- 93
	lm_saltflat_lv1 = 1, -- 94
	lm_saltflat_lv2 = 1, -- 95
	lm_saltflat_lv3 = 1, -- 96
	lm_house_plot = 0.5, -- 98
	lm_house_lv1 = 3, -- 99
	lm_house_lv2 = 3.8, -- 100
	lm_house_lv3 = 4.6, -- 101
	lm_MAIN_WALL = 5, -- 105
	lm_wall_segment = 5, -- 106
	lm_wall_end_w = 5, -- 107
	lm_wall_end_e = 5, -- 108
	lm_barbican_wall = 5, -- 109
	tower_arrow = 5.6, -- 110
	tower_cannon = 5.5, -- 111
	tower_arrow_onwall = 4.2, -- 112
	tower_cannon_onwall = 4.2, -- 113
	tower_arrow_lv2 = 5.2, -- 114
	tower_cannon_lv2 = 5.1, -- 115
	lm_SALT_OFFICE = 3.8, -- 117
	lm_ANCESTRAL_HALL = 5, -- 118
	lm_ANCESTRAL_HALL_lv3 = 6.4, -- 119
	lm_ANCESTRAL_HALL_lv4 = 7.4, -- 120
	lm_ANCESTRAL_HALL_lv5 = 8.4, -- 121
	lm_INNER_GATE = 5.4, -- 123
	lm_INNER_GATE_lv2 = 6, -- 124
	lm_INNER_GATE_lv3 = 6.6, -- 125
	lm_EAST_GATE = 6, -- 126
	lm_EAST_GATE_lv2 = 6.6, -- 127
	lm_EAST_GATE_lv3 = 7.2, -- 128
	lm_EAST_OUTER_GATE = 6, -- 129
	lm_EAST_OUTER_GATE_lv2 = 6.6, -- 130
	lm_EAST_OUTER_GATE_lv3 = 7.2, -- 131
	gate_portcullis = 1.75, -- 132
	gate_cannon_body = 0.9, -- 133
	gate_cannon_mount = 0.7, -- 134
	lm_pier_W = 2.05, -- 137
	lm_pier_E = 2.05, -- 138
	lm_pier_W_damaged = 2.05, -- 139
	lm_pier_E_damaged = 2.05, -- 140
	lm_pier_W_broken = 2.05, -- 141
	lm_pier_E_broken = 2.05 -- 142
} -- 142
--- 取某资产的目标身高（人）；不在表里的返回 0 表示不参与对账。
function ____exports.personTarget(id) -- 146
	local t = ____exports.PERSON_TARGET[id] -- 147
	return t == nil and 0 or t -- 148
end -- 146
____exports.ART = { -- 151
	sky_day = {path = "assets/bg/d01_sky_day.png", stretch = true, ax = 0, ay = 0}, -- 153
	sky_dusk = {path = "assets/bg/d02_sky_dusk.png", stretch = true, ax = 0, ay = 0}, -- 154
	sky_night = {path = "assets/bg/d03_sky_night.png", stretch = true, ax = 0, ay = 0}, -- 155
	night_mask = {path = "assets/bg/d07_night_mask.png", stretch = true, ax = 0, ay = 0}, -- 156
	ground_city = { -- 158
		path = "assets/bg/d04_ground_fortress.png", -- 158
		w = 640, -- 158
		h = 160, -- 158
		stretch = true, -- 158
		ax = 0, -- 158
		ay = 0 -- 158
	}, -- 158
	ground_beach = { -- 159
		path = "assets/bg/d05_ground_beach.png", -- 159
		w = 640, -- 159
		h = 160, -- 159
		stretch = true, -- 159
		ax = 0, -- 159
		ay = 0 -- 159
	}, -- 159
	ground_beach_b = { -- 161
		path = "assets/bg/d05_ground_beach_b.png", -- 161
		w = 640, -- 161
		h = 160, -- 161
		stretch = true, -- 161
		ax = 0, -- 161
		ay = 0 -- 161
	}, -- 161
	ground_beach_c = { -- 162
		path = "assets/bg/d05_ground_beach_c.png", -- 162
		w = 640, -- 162
		h = 160, -- 162
		stretch = true, -- 162
		ax = 0, -- 162
		ay = 0 -- 162
	}, -- 162
	ground_city_b = { -- 163
		path = "assets/bg/d04_ground_fortress_b.png", -- 163
		w = 640, -- 163
		h = 160, -- 163
		stretch = true, -- 163
		ax = 0, -- 163
		ay = 0 -- 163
	}, -- 163
	ground_decal_01 = {path = "assets/sprites/props/decal_rock_01.png", h = 10}, -- 166
	ground_decal_02 = {path = "assets/sprites/props/decal_rock_02.png", h = 7}, -- 167
	ground_decal_03 = {path = "assets/sprites/props/decal_grass_01.png", h = 14}, -- 168
	ground_decal_04 = {path = "assets/sprites/props/decal_grass_02.png", h = 11}, -- 169
	ground_decal_05 = {path = "assets/sprites/props/decal_shell_01.png", h = 6}, -- 170
	ground_decal_06 = {path = "assets/sprites/props/decal_wood_01.png", h = 8}, -- 171
	horizon = { -- 172
		path = "assets/bg/d06_horizon_silhouette.png", -- 172
		w = 1280, -- 172
		h = 160, -- 172
		stretch = true, -- 172
		ax = 0, -- 172
		ay = 0 -- 172
	}, -- 172
	daluo_mountain = {path = "assets/bg/b09_daluo_mountain.png", w = 160, ax = 0, ay = 0}, -- 178
	mid_houses = { -- 181
		path = "assets/bg/d08_mid_houses.png", -- 181
		w = 1280, -- 181
		h = 160, -- 181
		stretch = true, -- 181
		ax = 0, -- 181
		ay = 0 -- 181
	}, -- 181
	title_bg = {path = "assets/bg/d09_title_bg.png", stretch = true, ax = 0, ay = 0}, -- 182
	cg_01 = {path = "assets/bg/cg01_wokou_raid.png", stretch = true, ax = 0.5, ay = 0.5}, -- 183
	cg_02 = {path = "assets/bg/cg02_return_oath.png", stretch = true, ax = 0.5, ay = 0.5}, -- 184
	cg_03 = {path = "assets/bg/cg03_eighteen_sections.png", stretch = true, ax = 0.5, ay = 0.5}, -- 185
	cg_04 = {path = "assets/bg/cg04_barbican_dawn.png", stretch = true, ax = 0.5, ay = 0.5}, -- 186
	over_victory = {path = "assets/bg/d10_victory.png", stretch = true, ax = 0, ay = 0}, -- 187
	over_defeat = {path = "assets/bg/d11_defeat.png", stretch = true, ax = 0, ay = 0}, -- 188
	fog_cloud = { -- 189
		path = "assets/bg/b09_fog_cloud.png", -- 189
		w = 400, -- 189
		h = 400, -- 189
		stretch = true, -- 189
		ax = 0, -- 189
		ay = 0 -- 189
	}, -- 189
	lm_ANCESTRAL_HALL = {path = "assets/buildings/b01_shrine.png", w = 253, padBottom = 0.011}, -- 192
	lm_ANCESTRAL_HALL_lv2 = {path = "assets/buildings/b01_shrine_lv2.png", w = 283, padBottom = 0.011}, -- 193
	lm_ANCESTRAL_HALL_lv3 = {path = "assets/buildings/b01_shrine_lv3.png", w = 257, padBottom = 0.011}, -- 194
	lm_ANCESTRAL_HALL_lv4 = {path = "assets/buildings/b01_shrine_lv4.png", w = 239, padBottom = 0.011}, -- 195
	lm_ANCESTRAL_HALL_lv5 = {path = "assets/buildings/b01_shrine_lv5.png", w = 223, padBottom = 0.011}, -- 196
	lm_SALT_OFFICE = {path = "assets/buildings/b03_salt_office.png", w = 215}, -- 197
	lm_INNER_GATE = {path = "assets/buildings/b04_inner_water_gate.png", w = 185, padBottom = 0.003}, -- 198
	lm_INNER_GATE_lv2 = {path = "assets/buildings/b04_inner_water_gate_lv2.png", w = 176, padBottom = 0.003}, -- 199
	lm_INNER_GATE_lv3 = {path = "assets/buildings/b04_inner_water_gate_lv3.png", w = 165, padBottom = 0.003}, -- 200
	lm_INNER_GATE_broken = {path = "assets/buildings/b04_inner_water_gate_broken.png", w = 185, padBottom = 0.003}, -- 201
	lm_MAIN_WALL = {path = "assets/buildings/b05_main_wall.png", w = 281}, -- 202
	lm_wall_segment = {path = "assets/buildings/b05_wall_segment.png", w = 640, ax = 0}, -- 203
	lm_wall_end_w = {path = "assets/buildings/b05_wall_end_w.png", w = 160, ax = 0}, -- 204
	lm_wall_end_e = {path = "assets/buildings/b05_wall_end_e.png", w = 160, ax = 1}, -- 205
	lm_barbican_wall = {path = "assets/buildings/b05b_barbican_wall.png", w = 340, ax = 0}, -- 206
	lm_EAST_GATE = {path = "assets/buildings/b06_east_gate_barbican.png", w = 193, padBottom = 0.009}, -- 207
	lm_EAST_GATE_open = {path = "assets/buildings/b06_east_gate_open.png", w = 193, padBottom = 0.009}, -- 209
	lm_EAST_GATE_broken = {path = "assets/buildings/b06_east_gate_broken.png", w = 193, padBottom = 0.009}, -- 211
	lm_EAST_GATE_lv2 = {path = "assets/buildings/b06_east_gate_lv2.png", w = 181, padBottom = 0.009}, -- 212
	lm_EAST_GATE_lv3 = {path = "assets/buildings/b06_east_gate_lv3.png", w = 169, padBottom = 0.009}, -- 213
	lm_EAST_OUTER_GATE = {path = "assets/buildings/b06b_outer_gate.png", w = 193, padBottom = 0.009}, -- 215
	lm_EAST_OUTER_GATE_open = {path = "assets/buildings/b06b_outer_gate_open.png", w = 193, padBottom = 0.009}, -- 216
	lm_EAST_OUTER_GATE_broken = {path = "assets/buildings/b06b_outer_gate_broken.png", w = 193, padBottom = 0.009}, -- 217
	lm_EAST_OUTER_GATE_lv2 = {path = "assets/buildings/b06b_outer_gate_lv2.png", w = 181, padBottom = 0.009}, -- 218
	lm_EAST_OUTER_GATE_lv3 = {path = "assets/buildings/b06b_outer_gate_lv3.png", w = 169, padBottom = 0.003}, -- 219
	lm_house_plot = {path = "assets/buildings/b12_house_plot.png", w = 43}, -- 221
	lm_house_lv1 = {path = "assets/buildings/b12_house_lv1.png", w = 139}, -- 222
	lm_house_lv2 = {path = "assets/buildings/b12_house_lv2.png", w = 187}, -- 223
	lm_house_lv3 = {path = "assets/buildings/b12_house_lv3.png", w = 230}, -- 224
	lm_paddy_lv0 = {path = "assets/buildings/b02_paddy_lv0.png", w = 190, padBottom = 0.045}, -- 226
	lm_paddy_lv1 = {path = "assets/buildings/b02_paddy.png", w = 190, padBottom = 0.045}, -- 227
	lm_paddy_lv2 = {path = "assets/buildings/b02_paddy_lv2.png", w = 190, padBottom = 0.045}, -- 228
	lm_paddy_lv3 = {path = "assets/buildings/b02_paddy_lv3.png", w = 190, padBottom = 0.045}, -- 229
	lm_saltflat_lv0 = {path = "assets/buildings/b10_saltflat_lv0.png", w = 470, padBottom = 0.03}, -- 231
	lm_saltflat_lv1 = {path = "assets/bg/b10_outer_salt_flat.png", w = 470, padBottom = 0.03}, -- 232
	lm_saltflat_lv2 = {path = "assets/buildings/b10_saltflat_lv2.png", w = 470, padBottom = 0.03}, -- 233
	lm_saltflat_lv3 = {path = "assets/buildings/b10_saltflat_lv3.png", w = 470, padBottom = 0.03}, -- 234
	gate_portcullis = {path = "assets/buildings/b06_east_gate_portcullis.png", w = 68}, -- 236
	gate_cannon_body = {path = "assets/sprites/props/gate_cannon_body.png", w = 80, ay = 0.5}, -- 238
	gate_cannon_mount = {path = "assets/sprites/props/gate_cannon_mount.png", w = 70}, -- 239
	tower_arrow = {path = "assets/buildings/b07_tower_arrow.png", w = 112}, -- 243
	tower_cannon = {path = "assets/buildings/b08_tower_cannon.png", w = 110}, -- 244
	tower_arrow_onwall = {path = "assets/buildings/b07_tower_arrow_onwall.png", w = 112}, -- 245
	tower_cannon_onwall = {path = "assets/buildings/b08_tower_cannon_onwall.png", w = 112}, -- 246
	fx_qi_wave = {path = "assets/sprites/props/fx_qi_wave.png", w = 34, ay = 0.5}, -- 248
	tower_arrow_lv2 = {path = "assets/buildings/b07_tower_arrow_lv2.png", w = 156}, -- 249
	tower_cannon_lv2 = {path = "assets/buildings/b08_tower_cannon_lv2.png", w = 153}, -- 250
	tower_cannon_broken = {path = "assets/buildings/b08_tower_cannon_broken.png", w = 110}, -- 251
	lm_coast = {path = "assets/bg/b11_coast.png", w = 300}, -- 253
	lm_pier_W = {path = "assets/buildings/b13_pier.png", w = 150}, -- 256
	lm_pier_E = {path = "assets/buildings/b13_pier.png", w = 150}, -- 257
	lm_pier_W_damaged = {path = "assets/buildings/b13_pier_damaged.png", w = 150}, -- 259
	lm_pier_E_damaged = {path = "assets/buildings/b13_pier_damaged.png", w = 150}, -- 260
	lm_pier_W_broken = {path = "assets/buildings/b13_pier_broken.png", w = 150}, -- 261
	lm_pier_E_broken = {path = "assets/buildings/b13_pier_broken.png", w = 150}, -- 262
	player_idle = {path = "assets/sprites/player/player_idle_01.png", h = 54, padTop = 0.042, padBottom = 0.042}, -- 265
	villager_IDLE = {path = "assets/sprites/villagers/villager_idle_01.png", h = 50, padTop = 0.031, padBottom = 0.031}, -- 266
	villager_FARMER = {path = "assets/sprites/villagers/villager_farmer_01.png", h = 50, padTop = 0.031, padBottom = 0.031}, -- 267
	villager_SALT_WORKER = {path = "assets/sprites/villagers/villager_salt_worker_01.png", h = 50, padTop = 0.031, padBottom = 0.031}, -- 268
	villager_BUILDER = {path = "assets/sprites/villagers/villager_builder_01.png", h = 50, padTop = 0.031, padBottom = 0.031}, -- 269
	villager_MILITIA = {path = "assets/sprites/villagers/villager_militia_01.png", h = 50, padTop = 0.031, padBottom = 0.031}, -- 270
	villager_KUNG_FU = {path = "assets/sprites/villagers/villager_kung_fu_01.png", h = 50, padTop = 0.318, padBottom = 0.031}, -- 271
	villager_ARCHER = {path = "assets/sprites/villagers/villager_archer_01.png", h = 50, padTop = 0.036, padBottom = 0.031}, -- 272
	enemy_SCOUT = {path = "assets/sprites/enemies/enemy_scout_01.png", h = 52, padTop = 0.156, padBottom = 0.031}, -- 273
	enemy_SAMURAI = {path = "assets/sprites/enemies/enemy_samurai_01.png", h = 62, padTop = 0.443, padBottom = 0.031}, -- 274
	enemy_BOSS = {path = "assets/sprites/enemies/enemy_boss_01.png", h = 82, padTop = 0.457, padBottom = 0.023}, -- 275
	proj_arrow = {path = "assets/sprites/props/proj_arrow.png", h = 10, ay = 0.5}, -- 278
	proj_cannonball = {path = "assets/sprites/props/proj_cannonball.png", h = 14, ay = 0.5}, -- 279
	tool_hoe = {path = "assets/sprites/tools/tool_hoe.png", h = 26, padTop = 0.188, padBottom = 0.042}, -- 280
	tool_shovel = {path = "assets/sprites/tools/tool_shovel.png", h = 26, padTop = 0.083, padBottom = 0.042}, -- 281
	tool_hammer = {path = "assets/sprites/tools/tool_hammer.png", h = 26, padTop = 0.042, padBottom = 0.042}, -- 282
	tool_spear = {path = "assets/sprites/tools/tool_spear.png", h = 26, padTop = 0.042, padBottom = 0.042}, -- 283
	tool_manual = {path = "assets/sprites/tools/tool_manual.png", h = 26, padTop = 0.042, padBottom = 0.042}, -- 284
	tool_bow = {path = "assets/sprites/tools/tool_bow.png", h = 26, padTop = 0.042, padBottom = 0.042}, -- 285
	salvage_driftwood = {path = "assets/sprites/tools/salvage_driftwood.png", h = 24}, -- 286
	salvage_salt_bag = {path = "assets/sprites/tools/salvage_salt_bag.png", h = 24}, -- 287
	fx_shockwave = {path = "assets/sprites/props/fx_shockwave.png", w = 90, h = 18, stretch = true}, -- 288
	fx_halo_loyalty = {path = "assets/sprites/props/fx_halo_loyalty.png", w = 120, h = 120, stretch = true}, -- 289
	fx_torch_glow = {path = "assets/sprites/props/fx_torch_glow.png", w = 130, h = 130, stretch = true}, -- 290
	fx_slash = { -- 293
		path = "assets/sprites/props/fx_slash.png", -- 293
		w = 33, -- 293
		h = 92, -- 293
		stretch = true, -- 293
		ay = 0.5 -- 293
	}, -- 293
	fx_silver_pouch = {path = "assets/sprites/props/fx_silver_pouch.png", h = 30}, -- 295
	fx_silver_rise = {path = "assets/sprites/props/fx_silver_rise.png", w = 22, h = 30}, -- 296
	fx_arrow_hit = { -- 297
		path = "assets/sprites/props/fx_arrow_hit.png", -- 297
		w = 44, -- 297
		h = 44, -- 297
		stretch = true, -- 297
		ay = 0.5 -- 297
	}, -- 297
	fx_cannon_hit = { -- 298
		path = "assets/sprites/props/fx_cannon_hit.png", -- 298
		w = 60, -- 298
		h = 60, -- 298
		stretch = true, -- 298
		ay = 0.5 -- 298
	}, -- 298
	fx_recruit = {path = "assets/sprites/props/fx_recruit.png", h = 200}, -- 299
	fx_levelup = {path = "assets/sprites/props/fx_levelup.png", h = 200}, -- 300
	fx_dust = { -- 301
		path = "assets/sprites/props/fx_dust.png", -- 301
		w = 64, -- 301
		h = 64, -- 301
		stretch = true, -- 301
		ay = 0.5 -- 301
	}, -- 301
	fx_gun_smoke = { -- 302
		path = "assets/sprites/props/fx_gun_smoke_01.png", -- 302
		w = 96, -- 302
		h = 96, -- 302
		stretch = true, -- 302
		ay = 0.5 -- 302
	}, -- 302
	fx_gun_smoke_02 = { -- 303
		path = "assets/sprites/props/fx_gun_smoke_02.png", -- 303
		w = 96, -- 303
		h = 96, -- 303
		stretch = true, -- 303
		ay = 0.5 -- 303
	}, -- 303
	fx_gun_smoke_03 = { -- 304
		path = "assets/sprites/props/fx_gun_smoke_03.png", -- 304
		w = 96, -- 304
		h = 96, -- 304
		stretch = true, -- 304
		ay = 0.5 -- 304
	}, -- 304
	fx_gun_smoke_04 = { -- 305
		path = "assets/sprites/props/fx_gun_smoke_04.png", -- 305
		w = 96, -- 305
		h = 96, -- 305
		stretch = true, -- 305
		ay = 0.5 -- 305
	}, -- 305
	ui_top_bar = {path = "assets/ui/e01_top_bar.png", stretch = true, ax = 0, ay = 0}, -- 308
	ui_bottom_bar = {path = "assets/ui/e02_bottom_bar.png", stretch = true, ax = 0, ay = 0}, -- 309
	ui_modal = {path = "assets/ui/e03_modal_dialog.png", stretch = true}, -- 310
	ui_btn_normal = {path = "assets/ui/e04_btn_normal.png", stretch = true}, -- 311
	ui_btn_hover = {path = "assets/ui/e04_btn_hover.png", stretch = true}, -- 312
	ui_btn_pressed = {path = "assets/ui/e04_btn_pressed.png", stretch = true}, -- 313
	ui_btn_disabled = {path = "assets/ui/e04_btn_disabled.png", stretch = true}, -- 314
	ui_bar_health = {path = "assets/ui/e07_bar_health.png", stretch = true, ax = 0, ay = 0}, -- 315
	ui_bar_stamina = {path = "assets/ui/e08_bar_stamina.png", stretch = true, ax = 0, ay = 0}, -- 316
	ui_prompt_bubble = {path = "assets/ui/e09_prompt_bubble.png", stretch = true}, -- 317
	ui_cursor = {path = "assets/ui/e12_cursor.png", w = 24}, -- 318
	ui_bar_empty = {path = "assets/ui/e10_bar_empty.png", w = 64, h = 8, stretch = true}, -- 319
	ui_boss_bar = {path = "assets/ui/e11_boss_bar.png", w = 600, h = 24, stretch = true}, -- 320
	icon_day = {path = "assets/ui/icons/icon_day.png", h = 22}, -- 323
	icon_night = {path = "assets/ui/icons/icon_night.png", h = 22}, -- 324
	icon_silver = {path = "assets/ui/icons/icon_silver.png", h = 20}, -- 325
	icon_grain = {path = "assets/ui/icons/icon_grain.png", h = 20}, -- 326
	icon_population = {path = "assets/ui/icons/icon_population.png", h = 20}, -- 327
	icon_east_gate = {path = "assets/ui/icons/icon_east_gate.png", h = 20}, -- 328
	icon_water_gate = {path = "assets/ui/icons/icon_water_gate.png", h = 20}, -- 329
	icon_shrine = {path = "assets/ui/icons/icon_shrine.png", h = 20}, -- 330
	icon_tower = {path = "assets/ui/icons/icon_tower.png", h = 20}, -- 331
	icon_op_attack = {path = "assets/ui/icons/icon_op_attack.png", h = 22}, -- 332
	icon_op_build = {path = "assets/ui/icons/icon_op_build.png", h = 22}, -- 333
	icon_op_move = {path = "assets/ui/icons/icon_op_move.png", h = 22}, -- 334
	icon_op_rest = {path = "assets/ui/icons/icon_op_rest.png", h = 22}, -- 335
	icon_role_villager = {path = "assets/ui/icons/icon_role_villager.png", h = 22}, -- 336
	icon_role_farmer = {path = "assets/ui/icons/icon_role_farmer.png", h = 22}, -- 337
	icon_role_salt = {path = "assets/ui/icons/icon_role_salt.png", h = 22}, -- 338
	icon_role_builder = {path = "assets/ui/icons/icon_role_builder.png", h = 22}, -- 339
	icon_role_militia = {path = "assets/ui/icons/icon_role_militia.png", h = 22}, -- 340
	icon_role_kungfu = {path = "assets/ui/icons/icon_role_kungfu.png", h = 22}, -- 341
	icon_role_archer = {path = "assets/ui/icons/icon_role_archer.png", h = 22}, -- 342
	icon_tool_hoe = {path = "assets/ui/icons/icon_tool_hoe.png", h = 22}, -- 344
	icon_tool_shovel = {path = "assets/ui/icons/icon_tool_shovel.png", h = 22}, -- 345
	icon_tool_hammer = {path = "assets/ui/icons/icon_tool_hammer.png", h = 22}, -- 346
	icon_tool_spear = {path = "assets/ui/icons/icon_tool_spear.png", h = 22}, -- 347
	icon_tool_manual = {path = "assets/ui/icons/icon_tool_manual.png", h = 22} -- 348
} -- 348
missingPaths = {} -- 352
hiPathCache = {} -- 355
local function specOf(id) -- 390
	if not ____exports.USE_ART then -- 390
		return nil -- 391
	end -- 391
	local spec = ____exports.ART[id] -- 392
	if spec == nil or missingPaths[spec.path] == true then -- 392
		return nil -- 393
	end -- 393
	return spec -- 394
end -- 390
--- 按 id 造一个美术精灵（每次调用都是新实例，可重复挂到不同节点）。
-- 素材不存在时返回 undefined，调用方应回退到程序化绘制。
function ____exports.artSprite(id, applySize) -- 432
	if applySize == nil then -- 432
		applySize = true -- 432
	end -- 432
	local spec = specOf(id) -- 433
	if spec == nil then -- 433
		return nil -- 434
	end -- 434
	return artSpriteFromPath(spec.path, spec, applySize) -- 435
end -- 432
--- 素材是否存在（不产生节点）。
function ____exports.artReady(id) -- 464
	local spec = specOf(id) -- 465
	return spec ~= nil and texOf(spec.path) ~= nil -- 466
end -- 464
--- 按 id 的设计显示尺寸；素材缺失时返回 undefined。
function ____exports.artSize(id) -- 470
	local spec = specOf(id) -- 471
	if spec == nil then -- 471
		return nil -- 472
	end -- 472
	local dim = texOf(spec.path) -- 473
	if dim == nil then -- 473
		return nil -- 474
	end -- 474
	local fit = fitOf(spec, dim.width, dim.height) -- 475
	return Size(fit.w, fit.h) -- 476
end -- 470
--- 刷新一个「美术挂点」节点：按 id 放入精灵（同一 id 会复用，不重复创建）。
-- 
-- @returns 精灵实例；素材缺失时返回 undefined —— 调用方应回退到程序化绘制。
function ____exports.artInto(holder, id, mirror) -- 483
	local existing = holder:getChildByTag("art") -- 489
	if holder.tag ~= id or existing == nil then -- 489
		if existing ~= nil then -- 489
			existing:removeFromParent() -- 492
		end -- 492
		holder.tag = id -- 493
		local sprite = ____exports.artSprite(id) -- 494
		if sprite == nil then -- 494
			holder.visible = false -- 496
			if mirror ~= nil then -- 496
				mirror:removeAllChildren() -- 497
			end -- 497
			return nil -- 498
		end -- 498
		sprite.tag = "art" -- 500
		holder:addChild(sprite) -- 501
		holder.visible = true -- 502
		if mirror ~= nil then -- 502
			mirror:removeAllChildren() -- 505
			local m = ____exports.artSprite(id) -- 506
			if m ~= nil then -- 506
				m.tag = "art" -- 508
				mirror:addChild(m) -- 509
			end -- 509
		end -- 509
	end -- 509
	return holder:getChildByTag("art") -- 513
end -- 483
--- 素材的「原生朝向」：+1 = 这张图生成出来就朝右，-1 = 朝左。
-- 规范（docs/美术素材清单与AI生成规范.md）要求角色一律朝右，但倭寇是照左画的、
-- 盐工那张也出成了朝左。把差异集中在这里，实体代码就不需要各自猜方向。
-- 如果游戏里发现某个角色走路倒着走，只改这一张表即可。
____exports.NATIVE_FACE = {villager_SALT_WORKER = -1, enemy_SCOUT = -1, enemy_SAMURAI = -1, enemy_BOSS = -1} -- 522
--- 镜像基准：+1 = 素材原本朝右（facingLeft 时要翻），-1 = 原本朝左（facingLeft 时不翻）。
local function flipBaseOf(id) -- 530
	local spec = ____exports.ART[id] -- 531
	local flipped = spec ~= nil and spec.flipX == true and -1 or 1 -- 532
	local native = ____exports.NATIVE_FACE[id] ~= nil and ____exports.NATIVE_FACE[id] or 1 -- 533
	return flipped * native -- 534
end -- 530
--- 让精灵按朝向镜像（自动遵守素材的 flipX 约定与原生朝向）。
function ____exports.artFace(sprite, id, facingLeft) -- 538
	local base = flipBaseOf(id) -- 539
	sprite.scaleX = facingLeft and -base or base -- 540
end -- 538
--- 隐藏一个美术挂点（例如特效结束）。
function ____exports.artHide(holder) -- 543
	if holder.tag ~= "" then -- 543
		holder:removeAllChildren() -- 545
		holder.tag = "" -- 546
	end -- 546
	holder.visible = false -- 548
end -- 543
--- 直接往场景里摆一个美术节点；素材缺失返回 undefined。
function ____exports.artAt(parent, id, x, y) -- 552
	local sprite = ____exports.artSprite(id) -- 553
	if sprite == nil then -- 553
		return nil -- 554
	end -- 554
	sprite.x = x -- 555
	sprite.y = y -- 556
	parent:addChild(sprite) -- 557
	return sprite -- 558
end -- 552
--- 需要运行时设定尺寸的图（背景 / UI 底板）。
function ____exports.artStretch(id, w, h) -- 562
	local sprite = ____exports.artSprite(id, false) -- 563
	if sprite == nil then -- 563
		return nil -- 564
	end -- 564
	sprite.size = Size(w, h) -- 565
	return sprite -- 566
end -- 562
--- 等比「覆盖」尺寸：按较大的缩放比铺满 w×h。
-- 窗口宽高比和素材不一致时只裁边、不拉伸 —— 用于天空这类整屏背景，
-- 镜头拉近后云山不会被压扁变形。素材缺失时按 w×h 返回。
function ____exports.artCoverSize(id, w, h) -- 574
	local base = ____exports.artSize(id) -- 575
	local bw = base ~= nil and base.width > 0 and base.width or w -- 576
	local bh = base ~= nil and base.height > 0 and base.height or h -- 577
	local scale = math.max(w / bw, h / bh) -- 578
	return Size(bw * scale, bh * scale) -- 579
end -- 574
--- 造一个等比铺满 w×h 的精灵（水平居中，底部贴齐节点原点）。
function ____exports.artCover(id, w, h) -- 583
	local sprite = ____exports.artSprite(id, false) -- 584
	if sprite == nil then -- 584
		return nil -- 585
	end -- 585
	local size = ____exports.artCoverSize(id, w, h) -- 586
	sprite.size = size -- 587
	sprite.x = (w - size.width) / 2 -- 588
	return sprite -- 589
end -- 583
--- 单个前缀最多探测多少帧，防止写错编号时无限探测。
local ANIM_MAX_FRAMES = 12 -- 608
--- 临时动画调试开关。
local DEBUG_ANIM = false -- 611
--- 「样式 id + 前缀」→ 已探测到的帧路径（缓存，避免每帧扫盘）。
local animFrameCache = {} -- 614
--- 取样式 id 所在目录，用于把动画前缀拼成同目录下的帧路径。
local function dirOfSpec(spec) -- 617
	local last = -1 -- 619
	local idx = (string.find(spec.path, "/", nil, true) or 0) - 1 -- 620
	while idx >= 0 do -- 620
		last = idx -- 622
		idx = (string.find( -- 623
			spec.path, -- 623
			"/", -- 623
			math.max(last + 1 + 1, 1), -- 623
			true -- 623
		) or 0) - 1 -- 623
	end -- 623
	return last >= 0 and __TS__StringSubstring(spec.path, 0, last + 1) or "" -- 625
end -- 617
--- 探测某动画前缀的帧序列；无可用帧时返回空数组。
function ____exports.artAnimFrames(styleId, prefix) -- 629
	local key = (styleId .. "|") .. prefix -- 630
	local hit = animFrameCache[key] -- 631
	if hit ~= nil then -- 631
		return hit -- 632
	end -- 632
	local out = {} -- 633
	local spec = specOf(styleId) -- 634
	if spec ~= nil then -- 634
		local dir = dirOfSpec(spec) -- 636
		do -- 636
			local i = 1 -- 637
			while i <= ANIM_MAX_FRAMES do -- 637
				local path = ((((dir .. prefix) .. "_") .. (i < 10 and "0" or "")) .. tostring(i)) .. ".png" -- 638
				if missingPaths[path] == true or not Content:exist(path) then -- 638
					missingPaths[path] = true -- 642
					break -- 643
				end -- 643
				out[#out + 1] = path -- 645
				i = i + 1 -- 637
			end -- 637
		end -- 637
	end -- 637
	animFrameCache[key] = out -- 648
	return out -- 649
end -- 629
--- 该动画前缀有几帧（0 表示没有可用帧）。
function ____exports.artAnimCount(styleId, prefix) -- 653
	return #____exports.artAnimFrames(styleId, prefix) -- 654
end -- 653
--- 刷新一个动画挂点：把该前缀的所有帧精灵建好后只显示当前帧。
-- 同一挂点复用已建帧（不重复创建）；前缀变化时才重建。
-- 
-- @returns 当前可见的精灵；无可用帧时返回 undefined（调用方回退程序化绘制）。
function ____exports.artAnimInto(holder, styleId, prefix, frame, mirror) -- 662
	local spec = specOf(styleId) -- 669
	local frames = spec ~= nil and ____exports.artAnimFrames(styleId, prefix) or ({}) -- 670
	if mirror ~= nil then -- 670
		____exports.artAnimInto(mirror, styleId, prefix, frame) -- 672
	end -- 672
	local n = #frames -- 673
	local tag = (((("anim|" .. styleId) .. "|") .. prefix) .. "|") .. tostring(n) -- 675
	local stale = holder.tag ~= tag or n > 0 and holder:getChildByTag("f1") == nil -- 683
	if stale then -- 683
		holder:removeAllChildren() -- 685
		holder.tag = tag -- 686
		if spec == nil or n == 0 then -- 686
			if DEBUG_ANIM then -- 686
				print("ANIMNONE " .. tag) -- 688
			end -- 688
			holder.visible = false -- 689
			return nil -- 690
		end -- 690
		do -- 690
			local i = 0 -- 692
			while i < n do -- 692
				do -- 692
					local sprite = artSpriteFromPath(frames[i + 1], spec, true) -- 693
					if sprite == nil then -- 693
						if DEBUG_ANIM then -- 693
							print((((("ANIMSKIP " .. tag) .. " i=") .. tostring(i)) .. " ") .. frames[i + 1]) -- 695
						end -- 695
						goto __continue63 -- 696
					end -- 696
					sprite.tag = "f" .. tostring(i + 1) -- 699
					sprite.visible = false -- 700
					holder:addChild(sprite) -- 701
				end -- 701
				::__continue63:: -- 701
				i = i + 1 -- 692
			end -- 692
		end -- 692
		if DEBUG_ANIM then -- 692
			print((("ANIMBUILD " .. tag) .. " made=") .. tostring(holder:getChildByTag("f1") ~= nil)) -- 703
		end -- 703
		holder.visible = true -- 704
	end -- 704
	if n == 0 then -- 704
		return nil -- 706
	end -- 706
	local idx = (math.floor(frame) % n + n) % n -- 707
	local visible = nil -- 708
	do -- 708
		local i = 0 -- 709
		while i < n do -- 709
			do -- 709
				local s = holder:getChildByTag("f" .. tostring(i + 1)) -- 710
				if s == nil then -- 710
					goto __continue69 -- 711
				end -- 711
				s.visible = i == idx -- 712
				if i == idx then -- 712
					visible = s -- 713
				end -- 713
			end -- 713
			::__continue69:: -- 713
			i = i + 1 -- 709
		end -- 709
	end -- 709
	return visible -- 715
end -- 662
--- 让动画挂点整体镜像（在挂点原点＝脚底中心处翻转，不影响各帧对齐）。
-- 自动遵守素材的 flipX 约定。
function ____exports.artAnimFace(holder, styleId, facingLeft) -- 722
	local base = flipBaseOf(styleId) -- 723
	holder.scaleX = facingLeft and -base or base -- 724
end -- 722
--- 遍历一个美术挂点下的**全部**精灵：逐帧动画的 `f1..fN` 与静态单帧的 `art`。
-- 
-- 为什么需要它：受击闪白要改的是「精灵自身的 blendFunc / color」，而
-- `Sprite.texture` 是 readonly ⇒ 没法造一张副本去同步帧，只能直接动本体；
-- 而动画每 0.08s 就换一张可见帧精灵，只动「当前那张」会把上一张永久留在叠加态。
-- 所以必须能把全部帧精灵一次性点亮／还原。帧精灵靠数字标签索引，
-- 绕开本项目运行时不支持的 `node.children.length`。
function ____exports.artEachSprite(holder, visit) -- 736
	do -- 736
		local i = 0 -- 737
		while i < ANIM_MAX_FRAMES do -- 737
			local s = holder:getChildByTag("f" .. tostring(i + 1)) -- 738
			if s ~= nil then -- 738
				visit(s) -- 739
			end -- 739
			i = i + 1 -- 737
		end -- 737
	end -- 737
	local single = holder:getChildByTag("art") -- 741
	if single ~= nil then -- 741
		visit(single) -- 742
	end -- 742
end -- 736
--- 各路动画的播放帧率（帧/秒）。
-- 行走帧率要和移动速度对得上：6 帧一个循环，若帧率太低，
-- 单位走的距离会比腿摆多好几倍，看上去「滑步」。
-- 族丁移速 130~185 设计单位/秒，13fps 时一个循环约 70 单位 ≈ 1.4 个身高，接近真实步幅。
____exports.ANIM_FPS = { -- 752
	idle = 2, -- 753
	walk = 13, -- 754
	work = 6, -- 755
	attack = 13, -- 756
	fall = 8, -- 757
	qilin = 10, -- 758
	hurt = 4 -- 759
} -- 759
--- 一次动作「整轮」的时长（秒）—— **和帧数无关**。
-- 按帧率播动画时，4 帧的倭寇和 6 帧的村民节奏会不一样（快的太快、慢的太慢）；
-- 改成按整轮时长算帧号，各族节奏就一致了。
____exports.ANIM_CYCLE = { -- 767
	idle = 2.6, -- 768
	work = 1.2, -- 769
	walk = 0.62, -- 770
	attack = 0.22, -- 773
	qilin = 0.5, -- 774
	fall = 0.5, -- 775
	hurt = 0.3 -- 776
} -- 776
--- 走路一整轮循环对应的地面距离（设计像素）：脚步按位移推进，所以不会滑步。
____exports.WALK_STRIDE = 76 -- 780
--- 一次性动作：播完就停住（倒地、受伤），不要绕着圈。
local function isOnceAnim(name) -- 783
	return name == "fall" or name == "hurt" -- 784
end -- 783
--- 按「时间」推进动画，返回新的推进量（单位是帧）。
-- dt 请传**已经乘过 ANIM_TIME_SCALE** 的值。
function ____exports.animAccByTime(name, acc, n, dt) -- 791
	if n <= 0 then -- 791
		return acc -- 792
	end -- 792
	local cycle = ____exports.ANIM_CYCLE[name] ~= nil and ____exports.ANIM_CYCLE[name] or 0.6 -- 793
	return acc + n * dt / cycle -- 794
end -- 791
--- 按「走过的距离」推进走路动画，返回新的推进量（单位是帧）。
function ____exports.animAccByMove(acc, n, movedPx) -- 798
	if n <= 0 then -- 798
		return acc -- 799
	end -- 799
	return acc + n * movedPx / ____exports.WALK_STRIDE -- 800
end -- 798
--- 当前该显示第几帧（0 基）。
-- 换动作时要把推进量归零，出拳才会从第 1 帧起，而不是从半截开始。
function ____exports.animFrameOf(name, acc, n) -- 807
	if n <= 0 then -- 807
		return 0 -- 808
	end -- 808
	if isOnceAnim(name) and acc >= n then -- 808
		return n - 1 -- 809
	end -- 809
	local i = math.floor(acc) % n -- 810
	return i < 0 and i + n or i -- 811
end -- 807
return ____exports -- 807