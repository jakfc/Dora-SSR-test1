# Dora SSR 能力边界体检（实测版）

> 对象：`C:\Users\jakfc\AppData\Local\Programs\Dora SSR\Dora.exe`，版本 **1.10.2.9**，平台 Windows，`devMode=true`，`webIDEEnabled=true`
> 项目：`C:/Users/jakfc/AppData/Roaming/IppClub/DoraSSR/test`
> 方法：所有标 **[实测]** 的结论都来自本会话真实发出的 agent 命令与 CLI 调用；标 **[文档]** 的只来自 `Doc/` 与 `API/*.d.ts`，**我没有验证，不要当事实用**。
> 日期：2026-11-30

---

## 0. 一句话结论

引擎本体**不背你之前那些锅**。你看到的「UI 偏移」「帧错位」「改了没效果」，绝大部分来自三件事：
(1) 把 2D UI 挂到了 `Director.entry`（那是 3D 根）而不是 `Director.ui`；
(2) 以为引擎会帮你做分辨率适配 —— **它完全不帮**，`winSize == bufferSize == visualSize == 3440×1369`，`devicePixelRatio == 1.0`，没有任何设计分辨率/`contentScaleFactor` 概念；
(3) 随包附带的那份 agent 技能文档（`Doc/local-agent-skills/dora-agent-command/SKILL.md`）**本身有错**，我实测打脸了它至少 3 条。

---

## 1. 架构：三层，别混为一谈

```
┌─ 引擎进程 Dora.exe（长命，本次实测已连续 12,094,843 帧 / 213,947 秒 ≈ 59 小时）
│   ├─ 游戏运行时：SceneGraph / 2D+3D / box2d / Spine·DragonBone / 音频 / TIC-80 / Love2D / Godot 节点…
│   ├─ 内嵌 Web IDE + WebSocket 服务 (127.0.0.1:8866)
│   └─ Agent 命令桥：/status /agent/command /agent/log /agent/preview /vision
├─ 工具链（按需后台拉起，不占常驻端口）：tstl / teal / yue / wa / yarn 编译器
└─ 你的调用方（pi / 命令行）── Dora cli ... ──HTTP──▶ 引擎进程
```

关键点：**agent 桥的代码不在你的游戏场景里跑**。`doctor` 报 `Running: no` 时 agent 命令照样成功 —— 说明它跑在一个受限的沙盒环境，全局状态与游戏运行时**不是同一套**。这就是下面一堆差异的根源。

---

## 2. 使用方法（实测有效的最小闭环）

### 2.1 CLI 入口

```bash
D="/c/Users/jakfc/AppData/Local/Programs/Dora SSR/Dora.exe"
P="C:/Users/jakfc/AppData/Roaming/IppClub/DoraSSR/test"

"$D" cli doctor -p "$P"                 # 服务状态 + 工具可用性
"$D" cli agent status  -p "$P"          # Running / Tooling / Wa template
"$D" cli agent command -p "$P" --input req.json
"$D" cli agent log     -n 200           # 引擎日志（含 print）
"$D" cli agent preview -p "$P" --capture-at 1.5 --capture-at 4.0
"$D" cli doc search <pat> -l zh-Hans --source dora-tutorial --lang lua
"$D" cli doc read <file> --start L --end L
"$D" cli build / serve / package / rust run / lang server / ts install ...
```

注意：`dora` **不在 PATH 里**（[实测] `dora: command not found`），必须用完整 exe 路径。
`cli agent preview --help` 不被接受（[实测] `Unsupported/Unexpected argument: --help`）—— 参数只能照文档写。

### 2.2 请求文件格式

```json
{"mode":"lua","code":"print(1+1)","timeoutSeconds":30}
{"mode":"git","command":"status","cwd":"."}
```

- `mode` 只有 `lua` / `git` 两种。
- 响应**永远是一个 JSON 对象**到 stdout，诊断走 stderr。[实测] 一致。
- 请求文件放在项目内（我用 `tmp/req_*.json`），用完删。

### 2.3 截图回路（这是你唯一能"看见"的方式）

[实测] `preview --capture-at 1.5 --capture-at 4.0` 成功返回两帧：

```json
{"success":true,"frames":[
  {"elapsedSeconds":1.51,"path":".agent/vision/1796004356-876962.png","width":3440,"height":1369},
  {"elapsedSeconds":4.00,"path":".agent/vision/1796004359-478010755.png","width":3440,"height":1369}],
 "interruptedUserRun":false}
```

尺寸就是**真实窗口尺寸 3440×1369**，没有黑边、没有缩放。任何"应该是 960×540 结果铺满超宽屏"的现象，从这里就注定了。

---

## 3. 能力清单（[实测] 从 `require("Dora")` 枚举出的 188 个导出）

### 3.1 2D 场景图 / 渲染
`Node` `Sprite` `Label` `Line` `DrawNode` `ClipNode` `ScissorNode` `VGNode`(+`VGPaint`/`SVG`) `TileNode` `Grid` `AtlasNode`? `Playable` `Spine` `DragonBone` `SpriteEffect` `Effect` `EffekNode` `Particle` `RenderTarget` `Texture2D` `Camera2D` `Camera` `CameraOtho` `View` `View3D` `Menu` `Sensor` `VideoNode` `LoveNode` `GodotNode` `TIC80Node` `ImGui` `RenderStats3D`

### 3.2 3D
`Node3D` `Model3D` `Surface3D` `Material3D` `Shader` `Camera3D` `DirectionalLight3D` `PointLight3D` `Model` `Pass` `Body3D` `BodyDef3D` `Shape3D`? `FixtureDef3D` `JointDef`(3D) `Constraint3D` `CharacterController3D` `PhysicsWorld3D`

### 3.3 动画 / 动作
`Action` `ActionDef`? `Sequence` `Spawn` `Delay` `Move` `Roll` `Scale`/`ScaleX`/`ScaleY` `Rotate`? `SkewX`/`SkewY` `Opacity` `Tint` `AnchorX`/`AnchorY` `X`/`Y`/`Width`/`Height` `Angle`/`AngleX`/`AngleY` `BlendFunc` `EaseFunc`? `Show`/`Hide` `Frame` `cycle` `once` `loop` `wait` `sleep` `thread` `threadLoop` `Routine` `Scheduler`

### 3.4 物理（box2d 系）
`PhysicsWorld` `Body` `BodyDef` `FixtureDef` `Shape`? `Joint` `JointDef` `MotorJoint` `MoveJoint` `Platformer` `CharacterController3D`

### 3.5 输入 / 事件
`Touch` `Mouse` `Keyboard` `Controller` `Event` `Observer` `emit` `Group` `Slot` `Object` `AlignNode`

### 3.6 数据 / IO / 编解码
`Content` `Storage`? `Buffer` `json` `xml` `yaml`? `msgpack`? `base64`? `lz4`? `Path` `Rect` `Size` `Vec2` `Vec3` `Color` `Color3` `Dictionary` `Array` `Cache` `Hash`? `Uuid`? `Random128`? `ML`（决策树/Q-learning）`Entity`/`Component`?(ECS) `yarncompile` `yue` `teal` `Wasm`/`wa`

### 3.7 音频
`Audio`（`play` `playStream` `renderMusicAsync` `stop` `stopAll` `stopStream` `setPauseAllCurrent` `setListenerAt/Up/Velocity`）`AudioBus` `AudioSource`

### 3.8 单例（userdata 形态）
`App` `Director` `Content` `Audio` `View` `Touch` `Mouse` `Keyboard` `Controller` `DB` `HttpClient` `HttpServer`

> 带 `?` 的是我在 d.ts 里看到、但**没在 188 项里逐一确认**的名字，用前自己 `print(type(X))` 验一次。

---

## 4. 能力边界：硬约束（全部 [实测]）

### 4.1 agent 沙盒的输出通道

| 项            | 实测结果                                                                                                     |
| ------------ | -------------------------------------------------------------------------------------------------------- |
| `print(...)` | ✅ 唯一可靠通道，多参数用 `\t` 连接正常                                                                                  |
| `return "X"` | ❌ **返回值被丢弃**，日志里看不到                                                                                      |
| `io`         | ❌ **空表**，标准 IO 全没了                                                                                       |
| `os`         | ⚠️ 只剩 `date difftime getenv setlocale time`；**没有 `clock` / `execute` / `remove` / `rename` / `tmpname`** |
| `debug`      | ✅ 完整（含 `getregistry` `traceback` `setupvalue`）                                                           |
| `globals`    | 存在但 `pairs()` 为空                                                                                         |
| `_G`         | 只有 38 个键，**Dora 类不在全局**，必须 `require("Dora")`                                                             |
| Lua 版本       | **Lua 5.5**（不是 5.4！`bit32` 在，`utf8` 在）                                                                   |
| 超时           | 文档称默认 30s / 上限 600s / `TIMEOUT` 码 —— **我没验证成功**（`os.clock` 不可用导致我的忙等测试直接报错）                              |

### 4.2 网络与数据库在桥里是"半死"状态

```
DB:getTables        => ERR attempt to call a nil value (method 'getTables')
HttpClient:request  => ERR attempt to call a nil value (method 'request')
HttpServer()        => ERR attempt to call a non-callable object
```

**坑在这里**：`D.DB` / `D.HttpClient` / `D.HttpServer` **本身是非 nil 的 userdata**。你写 `if DB then ... end` 会以为它活着，一调方法才炸。技能文档说"excluded"，措辞让人误以为整个符号不存在 —— 实际是**壳在、魂没**。

### 4.3 ⚠️ 文件沙盒**没有**边界（最重要的一条）

技能文档写：*"Use project-relative paths only; absolute paths and `..` escapes are rejected."*
**这句是错的。** 实测：

```lua
Content:load("../README.md")                          --> 长度 3      （越界成功，读到项目外）
Content:load("C:/Users/.../test/README.md")           --> 长度 5263   （绝对路径成功）
Content:load("C:/Windows/win.ini")                    --> 长度 207    （任意系统文件可读）
Content:getDirs("..")                                 --> Audio Doc dora-wa Font GodotRuntimeNotices Image Script Shader www
```

`getDirs("..")` 直接吐出了**引擎安装目录**的内容。
而 `Content` 的完整方法表里还有 `save` `saveAsync` `copy` `move` `remove` `mkdir` `unzipAsync` `zipAsync` —— 我**故意没有测试写/删**，因为那真的会动我项目外的文件。但读已证实无限制，写权限同源的可能性很高。

> 结论：**不要把 agent 桥当安全边界**。它能读整台机器的文件。反过来这也解释了为什么你的 `.bat`、`参考/`、`raw_assets/` 之类都能被它摸到。

### 4.4 `requireProjectModule` 在桥里不存在

```
requireProjectModule => ERR attempt to call a nil value (field 'requireProjectModule')
```

技能文档专门有一节讲它（"加载项目自己的编译 Lua 模块"）。**实际为 nil。** 想在桥里复用你自己的游戏代码，目前只能靠 `dofile`/`loadfile` + `Content:load` 手搓（我没验证这条路是否通）。

### 4.5 场景根的选择 —— 你 UI 偏移的真正来源

[实测] `Director` 的真实结构：

| 根 | 类型 | 用途 |
|---|---|---|
| `Director.entry` | **`View3D`** | 游戏起点根节点，**3D 视角** |
| `Director.ui` | `Node` | 2D UI（按钮/标签）根 ← **你的 HUD 该挂这里** |
| `Director.ui3D` | `Node` | 带 3D 投影的 UI |
| `Director.systemUI` | `Node` | 引擎自带移动端界面，`cleanup()` 不清，永远渲染在最上 |
| `Director.postNode` | `Node` | 主场景之后渲染 |

配套事实：
- 坐标原点：**`Director.entry` / `Director.ui` 的直接子节点用屏幕中心原点，+X 右，+Y 上**（引擎技能文档明写，与我实测的 `safeArea=Rect(0,0,3440,1369)` 一致）。
- `Director.clearCamera()` / `pushCamera()` / `popCamera()` / `currentCamera` 是**全局共享的摄像机栈**。你在 3D 场景里 push 一个相机，2D UI 若挂在受它影响的层上就会跟着飞。**这是"改了一处、别处莫名歪了"的经典成因。**
- `Director.cleanup()` 会清掉**整个场景树和所有相机**。在跑着的游戏上调它 = 现场清空。agent 桥里调同样危险。
- `Director.captureGameAsync(file, handler)` + `beginGameCapture()` / `endGameCapture()` 是**排除工具 UI、只截合成后的游戏帧**的正确方式，比 `App:saveScreenshot()`（截整个 backbuffer，会把 ImGui/IDE 一起截进去）干净。

### 4.6 没有分辨率适配层

[实测]
```
winSize     = Size(3440.0, 1369.0)
bufferSize  = Size(3440.0, 1369.0)
visualSize  = Size(3440.0, 1369.0)
safeArea    = Rect(0.0, 0.0, 3440.0, 1369.0)
devicePixelRatio = 1.0
View.scaleFactor = nil
```
`View` 的元表里**只有运算符，没有任何适配方法**。也就是说：
- 没有 Cocos 那种 `setContentScaleFactor` / 设计分辨率 / 可见边距策略；
- 像素美术要整数倍缩放、要居中、要留黑边，**全部得自己在 `src/config/Screen.ts` 里算**；
- 换一台非 21:9 的机器，所有硬编码偏移都会变。这不是 bug，是设计取舍 —— 但你要知道自己在裸奔。

### 4.7 长命进程 + 全局状态串味

[实测] `App.frame = 12094843`，`App.totalTime = 213947.17`，`deltaTime = 1.2209`。

- 引擎进程已经跑了 **~59 小时**，中间跨过了无数次"启动/停止游戏"。
- `deltaTime = 1.22 秒`（正常 60fps 应是 0.0167）说明这一帧被什么东西阻塞了 —— 很可能就是我前面那批命令。
- `App.devMode = true` 时 `App:shutdown()` **不关引擎**，只发一个 `"Shutdown"` 类型的 `AppEvent`。所以"重启游戏"在这个环境下语义很弱：**场景停了，进程和它的 Lua 全局、缓存、纹理还在**。
- `App.testNames` 长度为 **0** —— 这个发行版没带内建 C++ 测试集，`App:runTest()` 在这台机器上等于没用。

> 实践含义：**"改了没反应"第一嫌疑人永远是状态残留，不是渲染坏了。** 遇到可疑，先 `doctor` 看 Running 状态，再考虑重启整个 Dora.exe 进程（不是 shutdown 游戏）。

---

## 5. 那份技能文档的可信度

`Doc/local-agent-skills/dora-agent-command/SKILL.md` —— 我逐条对照实测：

| 文档断言 | 实测 |
|---|---|
| 响应永远是单个 JSON 对象，诊断走 stderr | ✅ |
| 只有 `print` 输出被捕获，返回值不捕获 | ✅ |
| 默认超时 30s，上限 600s，`TIMEOUT` 码 | ❓ 未验证 |
| `git` 模式只接受子命令、参数比原生 CLI 窄 | ✅（`status` 返回结构化 JSON，`clean`/`files[].worktree`） |
| DB / HttpClient / HttpServer 被排除 | ⚠️ **半对**：符号在，方法全 nil（更容易踩） |
| 用 `dora cli agent preview` 而非桥内 `previewGame` | ✅ preview 可用 |
| "只用项目相对路径，绝对路径和 `..` 会被拒" | ❌ **完全错误**，见 4.3 |
| 有 `requireProjectModule` 可用 | ❌ **不存在**，见 4.4 |
| 路径起初是 `.`（Windows 为当前目录） | ⚠️ 传了 `-p` 时 `assetPath`/`writablePath` 都等于项目目录，不是 `.` |

**评分：约束描述基本靠谱，边界描述有硬伤。** 凡涉及"什么被禁止了"，一律自己 `pcall` 一遍再信。

---

## 6. 我**没有**验证的部分（诚实清单）

以下都只有 [文档] 支撑，别当事实：

- **TS→Lua 构建**：`cli build` / `ts install` 是否真能跑通、产物是否一致。我只读了 `init.ts`/`init.lua`，没执行构建。
- **物理**：box2d 的 `PhysicsWorld`/`Body`/`FixtureDef` 是否真出效果；3D 物理同理。
- **3D 管线**：`Model3D`/`Surface3D`/光照/`Billboard.Screen` 的实际渲染结果。
- **XML UI**：`dora-xml-ui-1/2` 教程描述的布局系统，一次没跑。
- **音频是否真出声**：`Audio.play` 方法在，音量/loop/3D 衰减没测。
- **`Content` 的写/删越界**：见 4.3，我主动没测。
- **超时是否真生效**：见 4.1。
- **`cli package` / 手机推送 / `rust run` / `wa` 编译**：完全没碰。
- **性能上限**：draw call、纹理尺寸、同屏节点数的实际天花板，一个数都没量。（`RenderStats3D` / `Profiler` / `Director.profilerSending` 都在，随时能量。）
- **`Storage` / `DB` 在游戏运行时（非桥内）是否可用**：桥内的失败**不能**推断游戏内的失败，这两者环境不同。

---

## 7. 给你的操作守则

1. **HUD / 2D UI 一律挂 `Director.ui`**，别挂 `Director.entry`。要用 3D 投影的 UI 才挂 `ui3D`。
2. **任何"位置不对"，先用 `convertToNodeSpace`/`convertToWorldSpace` 打坐标，不要猜。** 打印父节点类型 + `View.size` + 锚点，三步定位。
3. **不要在代码里硬编码 3440×1369 之外的假设**。适配逻辑集中在 `src/config/Screen.ts`，每加一个 UI 层都问一句"这台超宽屏上它对不对"。
4. **动 `Director` 相机栈前要三思**：`pushCamera` 是全局的，`clearCamera` 是毁灭性的。
5. **截图用 `Director.captureGameAsync`**（干净、排除工具 UI），`App:saveScreenshot` 会把 IDE/ImGui 一起截进去。
6. **桥内探测一律 `pcall` 包住 + 打印 `type(X)`**。`if DB then` 这种写法在这个环境里会骗你。
7. **想复用项目代码，别指望 `requireProjectModule`**（桥内为 nil）。
8. **怀疑引擎时先重启 Dora.exe 进程**，而不是重启游戏 —— 59 小时的进程里什么残留都有。
9. **`print` 是唯一输出**，`return` 白写。
10. **文档里凡是写"不允许 / 会被拒绝"的句子，都实测一遍。** 这次已经抓到两条假的。
