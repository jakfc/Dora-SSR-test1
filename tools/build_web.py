# -*- coding: utf-8 -*-
"""打包《永昌堡：铁血筑城》为可独立部署运行的静态网页（在线试玩 + 开发者日志）。

输出目录：web_dist/
  - index.html        双标签门户（在线试玩游戏 / 开发者日志）
  - start_local.bat   Windows 一键本地启动脚本
  - play/             Dora SSR v1.10.2 官方 WebAssembly 网页运行时 + 编译后游戏包
  - devlog/           开发者日志网页与成片视频
  - assets/           开发者日志页面引用的静态美术资源
  - .nojekyll         GitHub Pages 禁用 Jekyll 处理
"""
from __future__ import annotations

import glob
import gzip
import hashlib
import json
import os
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import quote

PROJ = Path(__file__).resolve().parent.parent
OUT = PROJ / "web_dist"
DORA_WWW = Path(os.environ.get("DORA_WWW", r"C:\Users\jakfc\AppData\Local\Programs\Dora SSR\www"))
WEB_PLAYER = DORA_WWW / "web-player"

REQUIRED_RUNTIME_FILES = [
    "dora-player-runtime.js",
    "dora-player-runtime.wasm",
    "dora-player-runtime.data",
    "dora-web-features.json",
    "audio-worklet.js",
    "dora-audio-mixer.wasm",
    "dora-logo.png",
    "LICENSE-Dora.txt",
    "LICENSES.3rdparty.md",
    "NOTICE.txt",
]


def read_runtime_asset(name: str) -> bytes:
    plain = WEB_PLAYER / name
    gz = WEB_PLAYER / (name + ".gz")
    if gz.exists():
        with gzip.open(gz, "rb") as f:
            return f.read()
    if plain.exists():
        return plain.read_bytes()
    raise FileNotFoundError(f"Missing Dora web-player asset: {plain}")


def extract_play_html() -> str:
    """Extract Dora SSR's official ze('http', false) HTML template from www/assets/Service-*.js.gz."""
    candidates = sorted(glob.glob(str(DORA_WWW / "assets" / "Service-*.js.gz")))
    if not candidates:
        candidates = sorted(glob.glob(str(DORA_WWW / "assets" / "Service-*.js")))
    if not candidates:
        raise FileNotFoundError(f"Cannot find Service-*.js(.gz) in {DORA_WWW / 'assets'}")

    src_path = Path(candidates[0])
    if src_path.suffix == ".gz":
        text = gzip.open(src_path, "rt", encoding="utf-8").read()
    else:
        text = src_path.read_text(encoding="utf-8")

    i0 = text.find("function ze(")
    i1 = text.find("var Be=[", i0)
    if i0 < 0 or i1 < 0:
        raise RuntimeError("Failed to locate ze() template function in Service bundle")
    frag = text[i0:i1]

    start_marker = "],[`"
    a0 = frag.find(start_marker)
    a1 = frag.rfind("`])")
    if a0 < 0 or a1 < 0:
        raise RuntimeError("Failed to parse raw template array in ze()")

    raw_src = frag[a0 + len(start_marker) : a1]
    parts = raw_src.split("`,`")
    if len(parts) != 3:
        raise RuntimeError(f"Expected 3 template chunks in ze(), got {len(parts)}")

    html = parts[0] + "false" + parts[1] + "dora-player-runtime.js" + parts[2]
    # Unescape single-level JS template literal escapes (\\ -> \, \/ -> /) from the raw array
    html = re.sub(r"\\(.)", lambda m: m.group(1), html)
    html = html.replace('<meta charset="utf-8">', '<meta charset="utf-8">\n\t<link rel="icon" href="data:,">')
    html = html.replace("<title>Dora SSR Web Player</title>", "<title>永昌堡：铁血筑城 · 在线试玩</title>")
    return html


def patch_runtime_js(js_bytes: bytes) -> bytes:
    """Apply Dora SSR's Pe() non-Godot adapter so Web Player boots cleanly without COOP/COEP."""
    text = js_bytes.decode("utf-8")
    old = "if(!globalThis.crossOriginIsolated)return;"
    new = "if(Module.doraGodotEnabled===false||!globalThis.crossOriginIsolated)return;"
    if new in text:
        return text.encode("utf-8")
    cnt = text.count(old)
    if cnt != 1:
        raise RuntimeError(f"Unexpected occurrence count ({cnt}) for optional Godot adapter in dora-player-runtime.js")
    return text.replace(old, new, 1).encode("utf-8")


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def collect_game_files() -> list[tuple[str, Path]]:
    """Collect compiled Lua game code + runtime 1x assets (skipping gemini drafts and @2x duplicates)."""
    files: list[tuple[str, Path]] = []

    init_lua = PROJ / "init.lua"
    if not init_lua.exists():
        raise FileNotFoundError("Missing compiled entry init.lua! Run `dora cli build` first.")
    files.append(("init.lua", init_lua))

    src_dir = PROJ / "src"
    for p in sorted(src_dir.rglob("*.lua")):
        rel = p.relative_to(PROJ).as_posix()
        files.append((rel, p))

    assets_dir = PROJ / "assets"
    for p in sorted(assets_dir.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(PROJ).as_posix()
        # Exclude reference AI raw images and @2x textures (Assets.ts falls back cleanly to 1x)
        if rel.startswith("assets/gemini/"):
            continue
        if "@2x" in p.name:
            continue
        files.append((rel, p))

    return files


def build_play_dir(play_dir: Path) -> tuple[int, int]:
    play_dir.mkdir(parents=True, exist_ok=True)
    runtime_files: dict[str, bytes] = {}

    for name in REQUIRED_RUNTIME_FILES:
        data = read_runtime_asset(name)
        if name == "dora-player-runtime.js":
            data = patch_runtime_js(data)
        runtime_files[name] = data
        (play_dir / name).write_bytes(data)

    runtime_manifest = json.loads(read_runtime_asset("runtime.json").decode("utf-8"))
    engine_ver = runtime_manifest["engineVersion"]

    play_html = extract_play_html().encode("utf-8")
    runtime_files["index.html"] = play_html
    (play_dir / "index.html").write_bytes(play_html)

    game_entries = []
    game_files = collect_game_files()
    total_game_bytes = 0
    for rel_posix, src_path in game_files:
        data = src_path.read_bytes()
        total_game_bytes += len(data)
        digest = sha256_hex(data)
        url_rel = f"assets/{digest}/{rel_posix}"
        dst = play_dir / url_rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(data)
        encoded_url = "/".join(quote(seg, safe="") for seg in url_rel.split("/"))
        game_entries.append({
            "path": rel_posix,
            "url": encoded_url,
            "size": len(data),
            "sha256": digest,
            "startup": True,
        })

    web_manifest = {
        "format": "dora-web-game",
        "version": 1,
        "engineVersion": engine_ver,
        "profile": "dora-preset",
        "entry": "init.lua",
        "files": game_entries,
    }
    manifest_bytes = json.dumps(web_manifest, ensure_ascii=False, indent=2).encode("utf-8")
    runtime_files["dora-web-manifest.json"] = manifest_bytes
    (play_dir / "dora-web-manifest.json").write_bytes(manifest_bytes)

    runtime_manifest["files"] = {
        name: {"size": len(buf), "sha256": sha256_hex(buf)}
        for name, buf in sorted(runtime_files.items())
    }
    (play_dir / "runtime.json").write_bytes(json.dumps(runtime_manifest, ensure_ascii=False).encode("utf-8"))

    return len(game_files), total_game_bytes


def collect_devlog_referenced_assets() -> set[str]:
    """Find every assets/... path referenced statically or dynamically by devlog/."""
    refs: set[str] = set()
    devlog_src = PROJ / "devlog"
    pat = re.compile(r"\.\./(assets/[A-Za-z0-9_./@-]+\.(?:png|jpg|webp|mp3|wav|mp4))")
    for fname in ("index.html", "style.css", "app.js"):
        txt = (devlog_src / fname).read_text(encoding="utf-8")
        refs.update(pat.findall(txt))

    # Expand dynamic sprite sequence templates from app.js
    for i in range(1, 7):
        refs.add(f"assets/sprites/villagers/villager_farmer_walk_0{i}.png")
        refs.add(f"assets/sprites/villagers/villager_salt_worker_walk_0{i}.png")
        refs.add(f"assets/sprites/villagers/villager_builder_walk_0{i}.png")
        refs.add(f"assets/sprites/villagers/villager_militia_walk_0{i}.png")
        refs.add(f"assets/sprites/villagers/villager_archer_walk_0{i}.png")
        refs.add(f"assets/sprites/villagers/villager_kung_fu_walk_0{i}.png")
        refs.add(f"assets/sprites/enemies/enemy_scout_walk_0{i}.png")
        refs.add(f"assets/sprites/enemies/enemy_samurai_walk_0{i}.png")
        refs.add(f"assets/sprites/player/player_walk_0{i}.png")
    for i in range(1, 4):
        refs.add(f"assets/sprites/player/player_attack_0{i}.png")
        refs.add(f"assets/sprites/player/player_qilin_0{i}.png")
    refs.update({
        "assets/sprites/enemies/enemy_boss_01.png",
        "assets/sprites/enemies/enemy_boss_walk_02.png",
        "assets/sprites/enemies/enemy_boss_walk_04.png",
        "assets/sprites/enemies/enemy_boss_walk_05.png",
        "assets/sprites/enemies/enemy_boss_walk_06.png",
        "assets/sprites/enemies/enemy_boss_attack_01.png",
    })
    return refs


def build_devlog_and_assets(out_dir: Path) -> int:
    src_devlog = PROJ / "devlog"
    dst_devlog = out_dir / "devlog"
    shutil.copytree(src_devlog, dst_devlog, dirs_exist_ok=True)

    refs = sorted(collect_devlog_referenced_assets())
    copied = 0
    for rel in refs:
        src = PROJ / rel
        if not src.exists():
            raise FileNotFoundError(f"Devlog referenced missing asset: {rel}")
        dst = out_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        copied += 1
    return copied


PORTAL_HTML = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>《永昌堡：铁血筑城》· 在线试玩与开发者日志</title>
  <link rel="icon" href="data:," />
  <style>
    :root {
      --bg: #080f1a;
      --bar: #0c1726;
      --gold: #e0a94b;
      --vermilion: #c93b34;
      --text: #f4ece0;
      --muted: #9eb0c4;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%;
      height: 100%;
      overflow: hidden;
      background: var(--bg);
      color: var(--text);
      font-family: "Microsoft YaHei", "PingFang SC", system-ui, sans-serif;
    }
    header.portal-bar {
      height: 52px;
      padding: 0 20px;
      background: linear-gradient(180deg, #101e31 0%, var(--bar) 100%);
      border-bottom: 1px solid rgba(224, 169, 75, 0.35);
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 16px;
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 10px;
      white-space: nowrap;
    }
    .seal {
      width: 30px;
      height: 30px;
      display: grid;
      place-items: center;
      background: var(--vermilion);
      border: 1px solid #f7b29e;
      border-radius: 5px;
      font-weight: 700;
      font-size: 13px;
      color: #fff6e6;
      letter-spacing: 1px;
    }
    .brand-name {
      font-size: 16px;
      font-weight: 700;
      color: #fff6e6;
      letter-spacing: 0.5px;
    }
    .brand-sub {
      font-size: 12px;
      color: var(--muted);
    }
    .tabs {
      display: flex;
      align-items: center;
      gap: 8px;
      background: rgba(5, 10, 18, 0.65);
      border: 1px solid rgba(224, 169, 75, 0.25);
      padding: 4px;
      border-radius: 999px;
    }
    .tab-btn {
      border: 0;
      background: transparent;
      color: var(--muted);
      font-size: 14px;
      font-weight: 600;
      padding: 6px 18px;
      border-radius: 999px;
      cursor: pointer;
      transition: background 140ms ease, color 140ms ease;
    }
    .tab-btn:hover { color: #fff6e6; }
    .tab-btn.active {
      background: var(--gold);
      color: #161006;
    }
    .actions {
      display: flex;
      align-items: center;
      gap: 10px;
      white-space: nowrap;
    }
    .action-link {
      font-size: 13px;
      color: #f6e7c8;
      text-decoration: none;
      padding: 6px 12px;
      border-radius: 6px;
      border: 1px solid rgba(224, 169, 75, 0.35);
      background: rgba(224, 169, 75, 0.1);
    }
    .action-link:hover {
      background: rgba(224, 169, 75, 0.22);
    }
    main.stage-wrap {
      position: relative;
      width: 100%;
      height: calc(100vh - 52px);
      background: #050a11;
    }
    iframe#stageFrame {
      width: 100%;
      height: 100%;
      border: 0;
      display: block;
    }
    .hint-pill {
      position: absolute;
      right: 14px;
      bottom: 12px;
      z-index: 10;
      font-size: 12px;
      color: #e9decb;
      background: rgba(8, 15, 25, 0.78);
      border: 1px solid rgba(224, 169, 75, 0.3);
      padding: 5px 12px;
      border-radius: 999px;
      pointer-events: none;
    }
    .hint-pill.hidden { display: none; }
    @media (max-width: 860px) {
      .brand-sub, .actions .hide-sm { display: none; }
      header.portal-bar { padding: 0 10px; }
      .tab-btn { padding: 6px 12px; font-size: 13px; }
    }
  </style>
</head>
<body>
  <header class="portal-bar">
    <div class="brand">
      <span class="seal">永昌</span>
      <span class="brand-name">永昌堡：铁血筑城</span>
      <span class="brand-sub">明嘉靖三十七年抗倭史实策略动作塔防</span>
    </div>

    <div class="tabs" role="tablist">
      <button class="tab-btn active" id="tabPlay" data-tab="play">在线试玩游戏</button>
      <button class="tab-btn" id="tabDevlog" data-tab="devlog">开发者日志（有声版）</button>
    </div>

    <div class="actions">
      <a class="action-link" href="devlog/yongchangbao_devlog.mp4" download>下载 1080p 视频</a>
      <a class="action-link hide-sm" href="https://github.com/jakfc/Dora-SSR-test1" target="_blank" rel="noopener">GitHub 源码</a>
    </div>
  </header>

  <main class="stage-wrap">
    <iframe id="stageFrame" src="play/index.html" allow="autoplay; fullscreen" allowfullscreen></iframe>
    <div class="hint-pill" id="playHint">操作：A/D 或鼠标点击移动 · E 交互筑堡 · 空格/J 武艺招式 · K 鸣鼓集结 · 点击画面激活声音</div>
  </main>

  <script>
    (function () {
      const frame = document.getElementById('stageFrame');
      const tabPlay = document.getElementById('tabPlay');
      const tabDevlog = document.getElementById('tabDevlog');
      const playHint = document.getElementById('playHint');

      function setTab(mode, pushUrl) {
        const isDevlog = mode === 'devlog';
        tabPlay.classList.toggle('active', !isDevlog);
        tabDevlog.classList.toggle('active', isDevlog);
        playHint.classList.toggle('hidden', isDevlog);
        const targetSrc = isDevlog ? 'devlog/index.html' : 'play/index.html';
        if (!frame.getAttribute('src') || frame.getAttribute('src') !== targetSrc) {
          frame.setAttribute('src', targetSrc);
        }
        if (pushUrl) {
          const url = new URL(window.location.href);
          if (isDevlog) url.searchParams.set('tab', 'devlog');
          else url.searchParams.delete('tab');
          window.history.replaceState(null, '', url.toString());
        }
      }

      tabPlay.addEventListener('click', () => setTab('play', true));
      tabDevlog.addEventListener('click', () => setTab('devlog', true));

      const initTab = new URLSearchParams(window.location.search).get('tab');
      if (initTab === 'devlog') setTab('devlog', false);
    })();
  </script>
</body>
</html>
"""


START_LOCAL_BAT = """@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 正在启动《永昌堡：铁血筑城》本地网页服务器 http://localhost:8080 ...
start "" "http://localhost:8080"
python -m http.server 8080
pause
"""


README_WEB_TXT = """《永昌堡：铁血筑城》独立网页发行包
====================================

目录说明：
- index.html        双标签门户页（默认进入「在线试玩游戏」，可一键切换「开发者日志」）
- play/             基于 Dora SSR WebAssembly 的可玩游戏网页包
- devlog/           有声互动开发者日志网页 + 1080p 成片视频 (yongchangbao_devlog.mp4)
- start_local.bat   Windows 本地一键启动脚本（自动启动本地 HTTP 服务并打开浏览器）

运行方式：
1. 线上部署：将本目录完整部署至 GitHub Pages、Cloudflare Pages、Vercel 或任意静态网站服务器，通过 HTTPS 访问 index.html。
2. 本地试玩：双击 start_local.bat（需本机已安装 Python），或在本目录执行：
   python -m http.server 8080
   然后用现代浏览器打开 http://localhost:8080/。
   （请勿直接双击 file:// 打开，浏览器禁止 file:// 下加载 WebAssembly 与视频资源。）
"""


def main() -> int:
    if not WEB_PLAYER.exists():
        raise FileNotFoundError(f"Dora SSR web-player directory not found: {WEB_PLAYER}")

    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True, exist_ok=True)

    n_game, game_bytes = build_play_dir(OUT / "play")
    n_devlog_assets = build_devlog_and_assets(OUT)

    (OUT / "index.html").write_text(PORTAL_HTML, encoding="utf-8")
    (OUT / ".nojekyll").write_text("", encoding="utf-8")
    (OUT / "start_local.bat").write_text(START_LOCAL_BAT.replace("\n", "\r\n"), encoding="utf-8")
    (OUT / "README-Web.txt").write_text(README_WEB_TXT, encoding="utf-8")

    total_files = 0
    total_size = 0
    oversized = []
    for p in OUT.rglob("*"):
        if p.is_file():
            sz = p.stat().st_size
            total_files += 1
            total_size += sz
            if sz >= 50 * 1024 * 1024:
                oversized.append((p.relative_to(OUT).as_posix(), sz))

    print(f"WEB_DIST READY -> {OUT}")
    print(f"  Game files packed : {n_game} files ({game_bytes / 1024 / 1024:.2f} MB uncompressed)")
    print(f"  Devlog assets     : {n_devlog_assets} files copied")
    print(f"  Total output      : {total_files} files, {total_size / 1024 / 1024:.2f} MB")
    if oversized:
        print("ERROR oversized files (>=50MB):", oversized)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
