"""
构建百度 AI 互动应用赛道合规的 H5 离线压缩包：baidu_submit/yongchangbao_baidu_h5.zip

核心处理：
1. 复用 tools/build_web.py 的工程脚本/资源收集逻辑（init.lua + src/**/*.lua + 1x assets/）。
2. 解压 Dora SSR v1.10.2 WebAssembly 运行时，并将超过 10MB 单文件上限的
   dora-player-runtime.wasm (13.4MB) 与 dora-player-runtime.data (17.8MB)
   切分为 <= 6.5MB 的 .bin 分片（dora-rt-wasm-*.bin / dora-rt-data-*.bin）。
3. 注入 baidu-bootstrap.js（拦截 fetch / XHR / WebAssembly.instantiateStreaming 无缝重组分片，
   并挂载 Web Audio visibilitychange 前后台静音恢复与 AudioContext 追踪）。
4. 生成符合百度《互动应用包规范》《端能力》《交互规范 I2/I3/I4/I7/I9》的入口 index.html：
   - 首个 <script> 含 E13 Gamepad 兜底与 W9 WebGL2 getInternalformatParameter 兜底；
   - 精确 viewport meta（含 viewport-fit=cover）；
   - 禁止长按选中、背景纯深蓝 #080f1a 铺满、顶部 44px+安全区与底部 86px 避让；
   - 附带 game-texts.json 确保静态中文文案可抽取。
"""

from __future__ import annotations

import gzip
import hashlib
import json
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_web  # noqa: E402

WEB_PLAYER_DIR = Path(r"C:\Users\jakfc\AppData\Local\Programs\Dora SSR\www\web-player")
OUT_ZIP = ROOT / "baidu_submit" / "yongchangbao_baidu_h5.zip"
CHUNK_BYTES = 6 * 1024 * 1024  # 6 MB (< 10 MB 单文件硬上限)


def read_player_file(name: str) -> bytes:
    gz = WEB_PLAYER_DIR / f"{name}.gz"
    if gz.is_file():
        return gzip.decompress(gz.read_bytes())
    raw = WEB_PLAYER_DIR / name
    if raw.is_file():
        return raw.read_bytes()
    raise FileNotFoundError(f"Missing Dora SSR web-player file: {name}")


def split_bytes(blob: bytes, chunk_size: int = CHUNK_BYTES) -> list[bytes]:
    return [blob[i:i + chunk_size] for i in range(0, len(blob), chunk_size)]


def build_bootstrap_js(chunk_manifest: dict) -> str:
    manifest_json = json.dumps(chunk_manifest, ensure_ascii=False)
    return f"""(function () {{
  "use strict";

  var CHUNKS = {manifest_json};
  var origFetch = window.fetch.bind(window);
  var activeAudioContexts = new Set();

  if (typeof window.AudioContext === "function") {{
    var OrigAC = window.AudioContext;
    var WrappedAC = function () {{
      var args = Array.prototype.slice.call(arguments);
      var ctx = Reflect.construct(OrigAC, args, new.target || OrigAC);
      activeAudioContexts.add(ctx);
      return ctx;
    }};
    WrappedAC.prototype = OrigAC.prototype;
    window.AudioContext = WrappedAC;
  }}
  if (typeof window.webkitAudioContext === "function") {{
    var OrigWAC = window.webkitAudioContext;
    var WrappedWAC = function () {{
      var args = Array.prototype.slice.call(arguments);
      var ctx = Reflect.construct(OrigWAC, args, new.target || OrigWAC);
      activeAudioContexts.add(ctx);
      return ctx;
    }};
    WrappedWAC.prototype = OrigWAC.prototype;
    window.webkitAudioContext = WrappedWAC;
  }}

  document.addEventListener("visibilitychange", function () {{
    activeAudioContexts.forEach(function (ctx) {{
      try {{
        if (document.hidden) {{
          if (ctx.state === "running") ctx.suspend().catch(function () {{}});
        }} else {{
          if (ctx.state === "suspended") ctx.resume().catch(function () {{}});
        }}
      }} catch (e) {{}}
    }});
  }});

  function matchChunkEntry(urlInput) {{
    try {{
      var s = typeof urlInput === "string" ? urlInput : (urlInput && urlInput.url) || "";
      if (!s) return null;
      var u = new URL(s, document.baseURI);
      var name = u.pathname.split("/").pop();
      return Object.prototype.hasOwnProperty.call(CHUNKS, name) ? {{ name: name, info: CHUNKS[name] }} : null;
    }} catch (e) {{
      return null;
    }}
  }}

  function loadMergedBuffer(info, onProgress) {{
    var total = info.totalBytes;
    var loaded = 0;
    var parts = new Array(info.parts.length);
    var p = Promise.resolve();
    info.parts.forEach(function (partPath, idx) {{
      p = p.then(function () {{
        return origFetch("./" + partPath).then(function (resp) {{
          if (!resp.ok) throw new Error("Failed chunk " + partPath + ": " + resp.status);
          return resp.arrayBuffer();
        }}).then(function (buf) {{
          parts[idx] = new Uint8Array(buf);
          loaded += buf.byteLength;
          if (typeof onProgress === "function") onProgress(loaded, total);
        }});
      }});
    }});
    return p.then(function () {{
      var out = new Uint8Array(total);
      var offset = 0;
      for (var i = 0; i < parts.length; i++) {{
        out.set(parts[i], offset);
        offset += parts[i].byteLength;
      }}
      return out.buffer;
    }});
  }}

  window.fetch = function (input, init) {{
    var hit = matchChunkEntry(input);
    if (!hit) return origFetch(input, init);
    return loadMergedBuffer(hit.info).then(function (buf) {{
      return new Response(buf, {{
        status: 200,
        statusText: "OK",
        headers: {{ "Content-Type": hit.info.mime }}
      }});
    }});
  }};

  if (typeof WebAssembly !== "undefined" && typeof WebAssembly.instantiateStreaming === "function") {{
    WebAssembly.instantiateStreaming = function (source, importObject) {{
      return Promise.resolve(source).then(function (resp) {{
        return resp.arrayBuffer();
      }}).then(function (buf) {{
        return WebAssembly.instantiate(buf, importObject);
      }});
    }};
  }}

  var origOpen = XMLHttpRequest.prototype.open;
  var origSend = XMLHttpRequest.prototype.send;

  XMLHttpRequest.prototype.open = function (method, url) {{
    this._baiduChunkHit = matchChunkEntry(url);
    this._baiduChunkUrl = url;
    return origOpen.apply(this, arguments);
  }};

  XMLHttpRequest.prototype.send = function () {{
    var hit = this._baiduChunkHit;
    if (!hit) return origSend.apply(this, arguments);
    var xhr = this;
    loadMergedBuffer(hit.info, function (loaded, total) {{
      try {{
        var pe = new ProgressEvent("progress", {{ lengthComputable: true, loaded: loaded, total: total }});
        if (typeof xhr.onprogress === "function") xhr.onprogress(pe);
        xhr.dispatchEvent(pe);
      }} catch (e) {{}}
    }}).then(function (buf) {{
      var rt = xhr.responseType || "";
      var payload = buf;
      if (rt === "blob") payload = new Blob([buf], {{ type: hit.info.mime }});
      else if (rt === "" || rt === "text") payload = new TextDecoder().decode(new Uint8Array(buf));
      Object.defineProperty(xhr, "readyState", {{ configurable: true, get: function () {{ return 4; }} }});
      Object.defineProperty(xhr, "status", {{ configurable: true, get: function () {{ return 200; }} }});
      Object.defineProperty(xhr, "statusText", {{ configurable: true, get: function () {{ return "OK"; }} }});
      Object.defineProperty(xhr, "response", {{ configurable: true, get: function () {{ return payload; }} }});
      if (rt === "" || rt === "text") {{
        Object.defineProperty(xhr, "responseText", {{ configurable: true, get: function () {{ return String(payload); }} }});
      }}
      var rsc = new Event("readystatechange");
      if (typeof xhr.onreadystatechange === "function") xhr.onreadystatechange(rsc);
      xhr.dispatchEvent(rsc);
      var le = new ProgressEvent("load", {{ lengthComputable: true, loaded: buf.byteLength, total: buf.byteLength }});
      if (typeof xhr.onload === "function") xhr.onload(le);
      xhr.dispatchEvent(le);
      var lee = new ProgressEvent("loadend", {{ lengthComputable: true, loaded: buf.byteLength, total: buf.byteLength }});
      if (typeof xhr.onloadend === "function") xhr.onloadend(lee);
      xhr.dispatchEvent(lee);
    }}).catch(function (err) {{
      Object.defineProperty(xhr, "readyState", {{ configurable: true, get: function () {{ return 4; }} }});
      Object.defineProperty(xhr, "status", {{ configurable: true, get: function () {{ return 500; }} }});
      var ee = new ProgressEvent("error");
      if (typeof xhr.onerror === "function") xhr.onerror(ee);
      xhr.dispatchEvent(ee);
      console.error("[BaiduBootstrap] XHR chunk error:", err);
    }});
  }};
}})();
"""


def build_index_html() -> str:
    return """<!doctype html>
<html lang="zh-CN" data-dora-state="booting">
<head>
  <meta charset="utf-8">
  <script>
    // §5.9 E13: 端内禁用 Gamepad API 兼容兜底
    if (typeof navigator !== "undefined" && typeof navigator.getGamepads !== "function") {
      navigator.getGamepads = function () { return []; };
    }
    if (typeof navigator !== "undefined" && typeof navigator.webkitGetGamepads !== "function") {
      navigator.webkitGetGamepads = function () { return []; };
    }
    // §5.10 W9: 百度 App WebView WebGL2 getInternalformatParameter 兜底
    if (typeof WebGL2RenderingContext !== "undefined" && WebGL2RenderingContext.prototype && !WebGL2RenderingContext.prototype.__doraIfpPatched) {
      var origIfp = WebGL2RenderingContext.prototype.getInternalformatParameter;
      WebGL2RenderingContext.prototype.getInternalformatParameter = function (target, internalformat, pname) {
        try {
          if (typeof origIfp === "function") {
            return origIfp.call(this, target, internalformat, pname);
          }
        } catch (e) {}
        return new Int32Array([0]);
      };
      WebGL2RenderingContext.prototype.__doraIfpPatched = true;
    }
  </script>
  <link rel="icon" href="data:,">
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, minimum-scale=1, user-scalable=no, viewport-fit=cover">
  <title>永昌堡：铁血筑城</title>
  <style>
    * {
      -webkit-touch-callout: none;
      -webkit-user-select: none;
      user-select: none;
      box-sizing: border-box;
    }
    html, body {
      width: 100%;
      height: 100%;
      margin: 0;
      overflow: hidden;
      background: #080f1a;
      touch-action: none;
    }
    #canvas {
      display: block;
      width: 100%;
      height: 100%;
      background: #080f1a;
    }
    #canvas:focus { outline: none; }
    #status {
      position: fixed;
      inset: 0;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: max(env(safe-area-inset-top), 44px) 24px 86px;
      color: #e8e2d0;
      background: #080f1a;
      font: 14px system-ui, -apple-system, sans-serif;
    }
    #status-content { width: min(340px, 100%); text-align: center; }
    #engine-brand { display: flex; justify-content: center; margin-bottom: 20px; }
    #engine-logo { display: block; width: 96px; height: 96px; object-fit: contain; }
    #game-title {
      font-size: 22px;
      font-weight: 700;
      letter-spacing: 3px;
      color: #f0cd86;
      margin-bottom: 8px;
    }
    #status-message {
      min-height: 1.5em;
      font-size: 13px;
      line-height: 1.6;
      color: #aeb6bf;
      overflow-wrap: anywhere;
    }
    [hidden] { display: none !important; }
    #storage-wait { margin-top: 14px; line-height: 1.5; }
    #storage-wait button {
      margin: 4px;
      padding: 8px 14px;
      border-radius: 6px;
      border: 1px solid rgba(240, 205, 134, 0.4);
      background: #142033;
      color: #f0cd86;
    }
    #progress-track {
      height: 4px;
      margin-top: 14px;
      overflow: hidden;
      border-radius: 2px;
      background: rgba(255, 255, 255, 0.14);
    }
    #progress-bar {
      width: 100%;
      height: 100%;
      border-radius: inherit;
      background: #d7b044;
      transform: scaleX(0);
      transform-origin: left;
      transition: transform 120ms ease-out;
    }
    html[data-dora-progress="indeterminate"] #progress-bar {
      width: 38%;
      animation: dora-progress 1.15s ease-in-out infinite;
    }
    html[data-dora-state="faulted"] #progress-track { display: none; }
    html[data-dora-state="running"] #status,
    html[data-dora-state="stopped"] #status { display: none; }
    @keyframes dora-progress {
      from { transform: translateX(-105%); }
      to { transform: translateX(365%); }
    }
  </style>
</head>
<body>
  <canvas id="canvas" tabindex="0"></canvas>
  <div id="status" role="status">
    <div id="status-content">
      <div id="engine-brand"><img id="engine-logo" src="dora-logo.png" alt="永昌堡" width="96" height="96"></div>
      <div id="game-title">永昌堡：铁血筑城</div>
      <div id="status-message">正在载入海防古堡资源…</div>
      <div id="storage-wait" hidden>
        <p>本地存档读取较慢，可继续等待或刷新页面重试。</p>
        <button id="storage-continue" type="button">继续等待</button>
        <button id="storage-reload" type="button">刷新重试</button>
      </div>
      <div id="progress-track"><div id="progress-bar" role="progressbar" aria-label="加载进度"></div></div>
    </div>
  </div>
  <script>
    performance.mark("dora-shell-ready");
    window.doraSetProgress = function(value, detail) {
      var root = document.documentElement;
      var bar = document.getElementById("progress-bar");
      var message = document.getElementById("status-message");
      if (root.dataset.doraState === "faulted") return;
      if (detail) message.textContent = detail;
      if (!Number.isFinite(value)) {
        root.dataset.doraProgress = "indeterminate";
        bar.removeAttribute("aria-valuenow");
        return;
      }
      var progress = Math.max(0, Math.min(1, value));
      root.dataset.doraProgress = "determinate";
      bar.style.transform = "scaleX(" + progress + ")";
      bar.setAttribute("aria-valuemin", "0");
      bar.setAttribute("aria-valuemax", "100");
      bar.setAttribute("aria-valuenow", String(Math.round(progress * 100)));
    };
    window.doraSetState = function(state, detail) {
      performance.mark("dora-state-" + state);
      if (document.documentElement.dataset.doraState === "faulted") return;
      if (state === "faulted") {
        console.error("[DoraWeb] Runtime failed:", detail || "Dora SSR failed to start.");
        if (typeof Module !== "undefined") Module.doraStartupFailed = true;
      }
      if (state === "faulted" || state === "running" || state === "stopped") {
        document.getElementById("storage-wait").hidden = true;
      }
      document.documentElement.dataset.doraState = state;
      var message = document.getElementById("status-message");
      if (state === "faulted") message.textContent = detail || "加载异常，请刷新重试。";
      else if (state === "stopping") message.textContent = "正在暂停引擎…";
      else if (state === "ready") window.doraSetProgress(1, "即将进入嘉靖三十七年…");
      window.dispatchEvent(new CustomEvent("dora-statechange", { detail: { state: state, message: detail || "" } }));
    };
    window.addEventListener("dora-storage-wait", function(event) {
      var state = document.documentElement.dataset.doraState;
      document.getElementById("storage-wait").hidden = !(event.detail && event.detail.state === "slow")
        || (state !== "booting" && state !== "ready");
    });
    document.getElementById("storage-continue").addEventListener("click", function() {
      window.dispatchEvent(new Event("dora-storage-wait-continue"));
    });
    document.getElementById("storage-reload").addEventListener("click", function() {
      window.location.reload();
    });
    window.addEventListener("error", function(event) {
      var state = document.documentElement.dataset.doraState;
      if (state !== "booting" && state !== "ready") return;
      if (event.filename !== new URL("dora-player-runtime.js", document.baseURI).href) return;
      var err = event.error;
      window.doraSetState("faulted", String((err && err.message) || err || event.message || "启动失败"));
    });
    var Module = {
      doraGodotEnabled: false,
      canvas: document.getElementById("canvas"),
      setStatus: function(status) {
        var match = /\\((\\d+)\\/(\\d+)\\)/.exec(status || "");
        if (match && Number(match[2]) > 0) {
          window.doraSetProgress((Number(match[1]) / Number(match[2])) * 0.5, "正在加载游戏引擎…");
        } else if (status && status !== "Running...") {
          window.doraSetProgress(NaN, status);
        }
      },
      doraReportProgress: function(loaded, total, detail) {
        window.doraSetProgress(total > 0 ? 0.5 + (loaded / total) * 0.48 : NaN, detail || "正在载入游戏资产…");
      },
      onRuntimeInitialized: function() { window.doraSetState("ready"); },
      onAbort: function(reason) { window.doraSetState("faulted", String(reason || "Runtime aborted")); },
      onExit: function(status) {
        if (status !== 0 && document.documentElement.dataset.doraState !== "faulted") {
          window.doraSetState("faulted", "Dora SSR exited with code " + status);
        }
      }
    };
    window.doraSetProgress(0, "正在加载游戏引擎…");
    window.doraStop = function() {
      if (document.documentElement.dataset.doraState !== "running") return false;
      window.doraSetState("stopping");
      if (window.DoraWebPlatform && window.DoraWebPlatform.dispose) window.DoraWebPlatform.dispose();
      Module.ccall("dora_web_stop", null, [], []);
      return true;
    };
    window.addEventListener("dora-stop-request", window.doraStop);
  </script>
  <script src="baidu-bootstrap.js"></script>
  <script src="dora-player-runtime.js"></script>
</body>
</html>
"""


def build_game_texts() -> dict:
    return {
        "title": "永昌堡：铁血筑城",
        "subtitle": "明嘉靖三十七年温州抗倭史实筑城策略塔防",
        "difficulty": ["史实·八挫倭锋", "休闲·从容筑城"],
        "prologue_acts": [
            "明嘉靖三十七年（1558年），倭寇大举登陆温州永嘉场，官军溃退，致仕乡绅王德率族人与倭搏战殉国。",
            "王德从弟王叔杲辍试归乡，悲痛立誓不再坐待外援，散财七千金，上《请筑堡疏》率英桥王氏筑城自保。",
            "族人男女齐心，垦水田以充军粮，煮海盐以易银饷，采青灰花岗石于昼夜赶工合龙城墙与内外水门。",
            "翌年三月环海楼瓮城落成，双闸铁门配佛郎机重炮镇守东门，倭寇八度来攻终不能克，永昌堡固若金汤。",
        ],
        "buildings": ["宗祠", "内城水门", "东门瓮城·环海楼", "盐课司", "稻田农舍", "永昌武馆", "瞭望哨台"],
        "roles": ["王叔杲", "农夫", "灶丁", "筑城工匠", "永昌民兵", "永昌拳师", "墙头弩手", "佛郎机炮手"],
        "actions": ["开始筑城", "跳过序章", "巩固城防", "招募族丁", "释放麒麟突进", "焚毁东海倭寇泊位"],
    }


def main():
    if not WEB_PLAYER_DIR.is_dir():
        raise FileNotFoundError(f"Dora SSR web-player not found at {WEB_PLAYER_DIR}")

    OUT_ZIP.parent.mkdir(parents=True, exist_ok=True)
    if OUT_ZIP.exists():
        OUT_ZIP.unlink()

    wasm_bytes = read_player_file("dora-player-runtime.wasm")
    data_bytes = read_player_file("dora-player-runtime.data")
    wasm_parts = split_bytes(wasm_bytes)
    data_parts = split_bytes(data_bytes)

    chunk_manifest = {
        "dora-player-runtime.wasm": {
            "totalBytes": len(wasm_bytes),
            "mime": "application/wasm",
            "parts": [f"dora-rt-wasm-{i}.bin" for i in range(len(wasm_parts))],
        },
        "dora-player-runtime.data": {
            "totalBytes": len(data_bytes),
            "mime": "application/octet-stream",
            "parts": [f"dora-rt-data-{i}.bin" for i in range(len(data_parts))],
        },
    }

    with tempfile.TemporaryDirectory(prefix="yongchangbao-baidu-") as tmp:
        stage = Path(tmp)

        (stage / "index.html").write_text(build_index_html(), encoding="utf-8")
        (stage / "baidu-bootstrap.js").write_text(build_bootstrap_js(chunk_manifest), encoding="utf-8")
        (stage / "game-texts.json").write_text(json.dumps(build_game_texts(), ensure_ascii=False, indent=2), encoding="utf-8")

        for i, chunk in enumerate(wasm_parts):
            (stage / f"dora-rt-wasm-{i}.bin").write_bytes(chunk)
        for i, chunk in enumerate(data_parts):
            (stage / f"dora-rt-data-{i}.bin").write_bytes(chunk)

        for fname in (
            "dora-web-features.json",
            "audio-worklet.js",
            "dora-audio-mixer.wasm",
            "dora-logo.png",
            "runtime.json",
        ):
            (stage / fname).write_bytes(read_player_file(fname))

        runtime_js = read_player_file("dora-player-runtime.js").decode("utf-8")
        probe_target = 'global.document?.createElement("audio")'
        if probe_target not in runtime_js:
            raise RuntimeError("Expected HTMLAudio capability probe not found in dora-player-runtime.js")
        runtime_js = runtime_js.replace(probe_target, '({canPlayType:function(){return "probably"}})')
        (stage / "dora-player-runtime.js").write_text(runtime_js, encoding="utf-8")

        entries = build_web.collect_game_files()
        asset_base = stage / "assets"
        manifest_files = []
        for rel_posix, src_file in entries:
            raw_bytes = src_file.read_bytes()
            digest = hashlib.sha256(raw_bytes).hexdigest()
            rel_url = f"assets/{digest}/{rel_posix}"
            out_path = asset_base / digest / rel_posix
            out_path.parent.mkdir(parents=True, exist_ok=True)
            out_path.write_bytes(raw_bytes)
            manifest_files.append({
                "path": rel_posix,
                "url": rel_url,
                "size": len(raw_bytes),
                "sha256": digest,
                "startup": rel_posix.endswith(".lua") or rel_posix.startswith("assets/audio/") or "cg" in rel_posix,
            })

        rt_json = json.loads(read_player_file("runtime.json").decode("utf-8"))
        manifest = {
            "format": "dora-web-game",
            "version": 1,
            "engineVersion": rt_json.get("engineVersion", "1.10.2"),
            "profile": "dora-preset",
            "entry": "init.lua",
            "files": manifest_files,
        }
        (stage / "dora-web-manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

        # Sanity check all archive paths are pure ASCII & space-free
        with zipfile.ZipFile(OUT_ZIP, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            for p in sorted(stage.rglob("*")):
                if p.is_dir():
                    continue
                arc = p.relative_to(stage).as_posix()
                if any(ord(c) > 127 for c in arc) or " " in arc:
                    raise ValueError(f"Non-ASCII or space in zip path: {arc}")
                comp = zipfile.ZIP_STORED if p.suffix.lower() in {".png", ".jpg", ".jpeg", ".mp3", ".ogg"} else zipfile.ZIP_DEFLATED
                zf.write(p, arcname=arc, compress_type=comp)

    print(f"Built {OUT_ZIP} ({OUT_ZIP.stat().st_size / 1048576:.2f} MB), game files={len(manifest_files)}")


if __name__ == "__main__":
    main()
