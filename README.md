# 永昌堡：铁血筑城

一款以明代温州**永昌堡**抗倭为背景的横版**经营 + 塔防**小游戏，使用 [Dora SSR](https://github.com/IppClub/Dora-SSR) 引擎 + TypeScript 开发。

白天招募族丁、耕作煮盐、修城造炮；入夜倭寇自东海登陆，凭城墙与敌台御敌。撑过 **8 个昼夜**即为通关。昼夜时长与全局节奏换算见 `docs/节奏与镜头.md`。

```
白天 66 秒：经营、建设、招募       黄昏警示 → 入夜：倭寇数波来袭
资源：白银 / 粮草 / 人口            地标：宗祠 · 盐课司 · 内城水门 · 主城墙 · 东门瓮城
角色：王叔杲（主角）· 农夫 · 灶丁 · 工匠 · 民兵 · 拳师
```

## 在线试玩与开发者日志

- **在线试玩 & 开发者日志门户（GitHub Pages）**：<https://jakfc.github.io/Dora-SSR-test1/>（无需安装引擎，打开浏览器即可直接游玩 WebAssembly 实机版、观看嘉靖三十七年史实四幕开场 CG，以及有声互动开发者日志）
- **竞赛开发者日志视频（1080p 有声成片）**：[`devlog/yongchangbao_devlog.mp4`](devlog/yongchangbao_devlog.mp4)
- **小红书系列开发日志（三篇独立专题）**：
  1. [开发日志 01：历史考据与玩法设计](docs/小红书开发日志_01_历史考据与玩法设计.md)
  2. [开发日志 02：国风美术与水墨开场 CG](docs/小红书开发日志_02_国风美术与水墨开场CG.md)
  3. [开发日志 03：实机战斗系统与网页试玩](docs/小红书开发日志_03_实机战斗系统与网页试玩.md)
- **本地打包静态网页版**：先运行 `dora cli build` 编译 `.lua`，再执行 `python tools/build_web.py` 生成独立静态包 `web_dist/`，双击其中的 `start_local.bat` 即可在本机浏览器离线启动。

## 快速开始

### 1. 安装引擎

下载并安装 **Dora SSR**（Windows 安装版即可）：

- 官方发布页：<https://github.com/IppClub/Dora-SSR/releases>
- 安装后从开始菜单启动 `Dora SSR`，它会同时开一个本机网页 IDE：<http://localhost:8866>

### 2. 放置工程

把本仓库克隆到引擎的工程目录下（目录名随意，例如 `yongchangbao`）：

```bash
cd "%AppData%\IppClub\DoraSSR"
git clone https://github.com/jakfc/Dora-SSR-test1.git yongchangbao
```

### 3. 编译并运行

仓库已预编译好 `init.lua` 与 `src/**/*.lua`，从原子派（AtomPie）或 Dora SSR 导入克隆后，直接打开 <http://localhost:8866> 选择 `init` 即可运行。若修改了 `.ts` 源码，请重新编译：

```bash
# Windows：在引擎安装目录下执行（或用开始菜单里的 dora 命令行）
dora cli build -p "%AppData%\IppClub\DoraSSR\yongchangbao"
dora cli buildrun -p "%AppData%\IppClub\DoraSSR\yongchangbao" --entry init
```

也可以直接打开 <http://localhost:8866>，在文件树里选中工程后点 **编译 / 运行**，入口选 `init`。

### 4. 操作

| 按键 | 作用 |
| --- | --- |
| `A` / `D` | 左右移动 |
| `E` | 交互（招募族丁、拾取工具、采集物资） |
| `J` | 麒麟步（突进） |
| `K` | 鸣鼓集结（族丁归位） |
| 鼠标点击/触摸 | 移动到指定位置 |

## 目录结构

```
init.ts                  游戏入口（先编译再运行）
tsconfig.json            TS 配置
src/
  config/GameConfig.ts   所有数值的唯一来源（时长、地图、波次、颜色……）
  config/GameState.ts    运行时状态（资源、昼夜、进度）
  config/Screen.ts       分辨率适配（按实际视口换算，勿再写死 1280x720）
  config/Assets.ts       美术资源接入层：所有贴图路径 + 目标尺寸都在这里
  entities/              Player / Villager / Enemy / DefenseTower
  scenes/                SceneManager / TitleScene / GameScene / GameOverScene
  ui/HudLayer.ts         HUD（顶栏、底栏、按钮、图标）
assets/                  美术资源（不含空白底，直接可用）
  bg/  buildings/  sprites/{player,villagers,enemies,props,tools}  ui/  ui/icons/
  gemini/                AI 出图原始稿（美术溯源自留，不影响运行）
docs/                    设计规范与素材文档
tools/                   素材生成、处理、校验脚本
.dora-types/Dora.d.ts    引擎导出的类型声明（提供编辑器补全，隐藏目录以避开引擎重复加载）
```

## 开发流程

1. 改 `src/**/*.ts` 或 `init.ts`；
2. **编译**：在 Web IDE 或终端执行 `dora cli build -p <工程路径>` 生成最新的 `init.lua` 与 `src/**/*.lua`；
3. 运行看效果，或抓帧核对：`dora cli agent preview -p <工程路径> --entry init --capture-at 1,4,9`；
4. 提交时请同时提交修改后的 `.ts` 源码以及对应的预编译 `.lua`（`init.lua`、`src/**/*.lua`）。

## 美术资源怎么接

所有贴图的路径、目标尺寸、对齐方式都集中在 **`src/config/Assets.ts`**：

- **换图不用改代码**：把同名文件放到对应路径即可（例如 `assets/sprites/player/player_idle_01.png`）；
- **文件缺失不报错**：会自动回退成程序化色块，所以可以一张一张慢慢补；
- 想改尺寸/对齐，改 `Assets.ts` 里对应条目的 `w` / `h` / `padTop` / `padBottom` / `cropTop`。

素材规格与待补清单：

- [`docs/美术素材清单与AI生成规范.md`](docs/美术素材清单与AI生成规范.md) —— 尺寸、色板、风格总规范
- [`docs/素材替换对照表.md`](docs/素材替换对照表.md) —— 全部 70+ 个资源 id ↔ 文件路径（`python tools/gen_asset_table.py` 自动生成）
- [`docs/待补美术资源清单.md`](docs/待补美术资源清单.md) —— 还缺哪些图、按什么规格画
- [`docs/地图改版说明.md`](docs/地图改版说明.md) —— 双岸登陆、战争迷雾、水田/盐田开垦、逐级建模的改版总纲
- [`docs/节奏与镜头.md`](docs/节奏与镜头.md) —— 游戏快慢（`GAME_SPEED`）与镜头远近（`WORLD_ZOOM`）怎么调
- [`docs/音频接入说明.md`](docs/音频接入说明.md) —— BGM / 音效清单，以及音量、限流怎么调

## 参与开发

见 [`CONTRIBUTING.md`](CONTRIBUTING.md)。简单说：从 `main` 切分支 → 提交前跑 `python tools/lint_assets.py` → 开 PR 等一个人 review。

## 代码许可

本项目全部源代码（`init.ts`、`src/`、`tools/`、`devlog/`）采用 **AGPL-3.0（GNU Affero General Public License v3.0）** 开源，详见 [`LICENSE`](LICENSE)。

## 资产许可

本项目团队原创及二次精修的美术贴图、四幕史实开场 CG 原画、游戏封面、音频文件与文档图片（位于 `assets/`、`docs/`、`devlog/cover_*.png`、`devlog/clips/`、`devlog/devlog_audio.mp3`、`devlog/yongchangbao_devlog.mp4`）统一采用 **CC BY 4.0（知识共享「署名 4.0 国际」许可协议）** 发布，署名「永昌堡：铁血筑城项目组」，详见 [`LICENSE-ASSETS.md`](LICENSE-ASSETS.md)。

- 您可以复制、传播、修改或基于上述团队原创资产进行再创作，只需保留原作者署名并标注许可协议链接。

## 第三方素材与 AIGC 声明

### 第三方素材声明

- 本项目**未使用任何未经授权的第三方商业美术、音频或代码素材**。
- 游戏运行时与内置 CJK 字体（`sarasa-mono-sc-regular` / 更纱黑体）由开源引擎 [Dora SSR](https://github.com/IppClub/Dora-SSR) 及其上游开源协议（含 SIL OFL 1.1 等）提供，作为独立运行环境依赖，不计入团队原创资产包。
- 开发过程中查阅的地方文献资料（本地 `参考/` 目录）仅用于明嘉靖三十七年史实考据，已通过 `.gitignore` 排除，**不随本仓库分发**。

### AIGC 声明

- **美术资源（AIGC 辅助生成 + 人工审校精修）**：`assets/` 目录下的背景、明代青砖建筑、角色逐帧精灵及四幕史实开场 CG 原画（`cg01`–`cg04`），采用 AI 图像生成模型（Gemini / NanoBanana 等 AIGC 工具）生成初稿，并由项目组完成统一 0° 平视透视规范、明代青砖水墨调色、白边去底清理、逐帧躯干重心对齐与人高比例验收后入库。
- **音频与旁白**：`assets/audio/` 目录下的 5 首场景 BGM 与 19 组游戏音效由项目组通过程序化合成脚本（`tools/generate_audio_assets.py`）生成；开发者日志网页及视频旁白使用 `edge-tts`（微软语音合成）生成。
- 上述经项目组审校与二次加工的团队成品，对外统一受 **CC BY 4.0** 资产许可约束。
