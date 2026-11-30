# -*- coding: utf-8 -*-
"""设置 Dora 引擎启动窗口的尺寸/位置（下一次启动生效）。

为什么不用代码设：实测 1.10.2.9 引擎里运行时的 `App.winSize = Size(w, h)`
**不生效**（设 1600x900 后读回来仍是原尺寸），真正管用的是引擎配置库
`dora.db` 的 Config 表：`winWidth / winHeight / winX / winY / fullScreen`。

用法：
    python tools/set_window.py 1920 1080          # 1920x1080，自动居中
    python tools/set_window.py 1600 900           # 任意尺寸
    python tools/set_window.py 1920 1080 --x 0 --y 0
    python tools/set_window.py --fullscreen 1     # 全屏
    python tools/set_window.py --show             # 只看当前值

注意：
  - 引擎退出时会把当前窗口尺寸/位置写回 dora.db，所以拖过窗口之后这里的值
    会跟着变；想固定成 1920x1080 就再跑一次本命令。
  - 窗口被最大化时尺寸不受这里控制，先还原窗口再设。
"""
import os
import sqlite3
import sys

DB = os.path.join(os.environ.get('APPDATA', ''), 'IppClub', 'DoraSSR', 'dora.db')
KEYS = ('winWidth', 'winHeight', 'winX', 'winY', 'fullScreen')
# 桌面分辨率，用来把窗口摆到中间
SCREEN_W, SCREEN_H = 3440, 1440


def set_key(cur, k, v):
    if cur.execute('select 1 from Config where name=?', (k,)).fetchone():
        cur.execute('update Config set value_num=? where name=?', (float(v), k))
    else:
        cur.execute('insert into Config (name, value_num) values (?,?)', (k, float(v)))


def main():
    args = sys.argv[1:]
    if not os.path.exists(DB):
        print('找不到引擎配置库：%s' % DB)
        return
    con = sqlite3.connect(DB)
    if not args or args[0] == '--show':
        for r in con.execute(
                'select name, value_num, value_bool from Config where name in (%s)'
                % ','.join('?' * len(KEYS)), KEYS):
            print('  %-12s %s' % (r[0], r[1] if r[1] is not None else r[2]))
        return
    if args[0] == '--fullscreen':
        on = args[1] not in ('0', 'false', 'off')
        con.execute('update Config set value_bool=? where name=?', (1 if on else 0, 'fullScreen'))
        con.commit()
        print('全屏 = %s（下次启动生效）' % on)
        return
    w, h = int(args[0]), int(args[1])
    x = (SCREEN_W - w) // 2
    y = (SCREEN_H - h) // 2
    if '--x' in args:
        x = int(args[args.index('--x') + 1])
    if '--y' in args:
        y = int(args[args.index('--y') + 1])
    set_key(con, 'winWidth', w)
    set_key(con, 'winHeight', h)
    set_key(con, 'winX', max(0, x))
    set_key(con, 'winY', max(0, y))
    con.execute('update Config set value_bool=0 where name=?', ('fullScreen',))
    con.commit()
    print('已设为 %dx%d @ (%d,%d) 窗口化 —— 重启引擎生效' % (w, h, max(0, x), max(0, y)))
    print('  16:9 时 UI 空间 = 1280x720，零留白；其他比例四角 UI 自动贴屏幕边缘。')


if __name__ == '__main__':
    try:
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    except Exception:
        pass
    main()
