《永昌堡：铁血筑城》独立网页发行包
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
