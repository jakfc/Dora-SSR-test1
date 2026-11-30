import { App, Size } from 'Dora';
import { GameConfig } from 'src/config/GameConfig';

/**
 * 启动时把窗口设成配置好的尺寸（默认 1920x1080 窗口化）。
 *
 * 为什么要写死尺寸：UI 空间 = 窗口尺寸 / 等比缩放，窗口不符 16:9 时
 * UI 空间会比设计框（1280x720）更宽或更高，四角 UI 就会看起来"偏移"。
 * 1920x1080 下 UI 空间正好等于设计框，零留白，UI 天然居中。
 *
 * 只在启动时调一次；玩家之后手动拖窗口/最大化仍然由 `Screen.sync()` 自适应。
 *
 * ⚠️ 实测（1.10.2.9 引擎）：运行时的 `App.winSize = Size(w, h)` **不生效**
 * （设 1600x900 后读回来还是 1920x1080）。真正管用的开关是引擎配置库：
 * `C:\Users\jakfc\AppData\Roaming\IppClub\DoraSSR\dora.db` 的 Config 表
 * `winWidth / winHeight / winX / winY / fullScreen`，**下次启动生效**。
 * 用 `python tools/set_window.py 1920 1080` 一条命令改（同时居中摆窗）。
 * 这里保留调用是为了将来引擎修好这个 API 时自动生效。
 */
export function applyWindowSettings(): void {
	const w = GameConfig.WINDOW_WIDTH;
	const h = GameConfig.WINDOW_HEIGHT;
	if (w <= 0 || h <= 0) return;
	// 全屏开关（Android/iOS 上设置无效，引擎会忽略）
	App.fullScreen = GameConfig.WINDOW_FULLSCREEN === true;
	if (App.fullScreen) return;
	const cur = App.winSize;
	if (cur === undefined || cur.width !== w || cur.height !== h) {
		// 见文件头注释：本引擎版本上这句不生效，真正的开关在 dora.db，
		// 用 tools/set_window.py 设置后重启引擎即可。
		App.winSize = Size(w, h);
	}
}
