(() => {
  'use strict';

  const TOTAL_DURATION = 156.0;
  const isRecordMode = new URLSearchParams(window.location.search).get('record') === '1';

  const SPRITE_FRAMES = {
    farmer: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_farmer_walk_0${i}.png`),
    salt: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_salt_worker_walk_0${i}.png`),
    builder: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_builder_walk_0${i}.png`),
    militia: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_militia_walk_0${i}.png`),
    archer: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_archer_walk_0${i}.png`),
    kungfu: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/villagers/villager_kung_fu_walk_0${i}.png`),
    scout: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/enemies/enemy_scout_walk_0${i}.png`),
    samurai: [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/enemies/enemy_samurai_walk_0${i}.png`),
    boss: [
      '../assets/sprites/enemies/enemy_boss_01.png',
      '../assets/sprites/enemies/enemy_boss_walk_02.png',
      '../assets/sprites/enemies/enemy_boss_walk_04.png',
      '../assets/sprites/enemies/enemy_boss_walk_05.png',
      '../assets/sprites/enemies/enemy_boss_walk_06.png',
      '../assets/sprites/enemies/enemy_boss_attack_01.png',
    ],
    player: [1, 2, 3].map((i) => `../assets/sprites/player/player_attack_0${i}.png`),
  };

  const PLAYER_WALK = [1, 2, 3, 4, 5, 6].map((i) => `../assets/sprites/player/player_walk_0${i}.png`);
  const PLAYER_ATK = [1, 2, 3].map((i) => `../assets/sprites/player/player_attack_0${i}.png`);
  const PLAYER_QILIN = [1, 2, 3].map((i) => `../assets/sprites/player/player_qilin_0${i}.png`);

  const CHAPTERS = [
    { start: 0, end: 18, act: 0 },
    { start: 18, end: 51, act: 1 },
    { start: 51, end: 84, act: 2 },
    { start: 84, end: 130, act: 3 },
    { start: 130, end: 147, act: 4 },
    { start: 147, end: 156, act: 5 },
  ];

  const SUBTITLES = [
    [0.0, 8.35, '明嘉靖三十七年，温州永嘉场——我们把一座真实抗倭古堡，做成了横版策略动作防御游戏。'],
    [8.35, 18.0, '《永昌堡：铁血筑城》基于 Dora SSR 引擎开发，150 项手绘 2× 国风素材构建完整抗倭战役。'],
    [18.0, 26.65, '一切玩法源于真实史料：王氏族人以「十八号分段包干制」，历时十一个月建成石堡，八挫倭锋。'],
    [26.65, 35.05, '堡内水田保粮、城外滩涂晒盐——高收益伴随着黄昏未归遭倭寇截杀的高风险。'],
    [35.05, 42.75, '在 8000 单位东西对称海域中，只有主角王叔杲能亲自揭开战争迷雾，探明两岸前哨。'],
    [42.75, 51.0, '东向环海楼构建「外门 + 内门 + 城墙木栈道」双闸杀伤口袋，两门佛郎机炮压阵迎敌。'],
    [51.0, 59.25, '白天 66 秒统筹耕作、煮盐与营建；黄昏 10 秒鸣鼓催归、落闸布防；入夜迎战八波倭潮。'],
    [59.25, 67.5, '七大族丁各取工具各司其职——新实装的城墙弓手入夜登上木栈道巡逻放箭，免疫平地近战。'],
    [67.5, 76.15, '王叔杲可施展连段轻拳与麒麟步号令齐射，并从十张肉鸽强化卡中三选一构筑流派。'],
    [76.15, 84.0, '还能孤军深入砸毁 520 血倭寇栈桥削减夜袭兵力，直面斥候、居合精锐与倭酋统领。'],
    [84.0, 92.2, '【实机演示 01】标题界面提供「普通 · 捐资筑堡」与「困难 · 八挫倭锋」双历史档位选择。'],
    [92.2, 103.2, '【实机演示 02】开局播放四幕手绘水墨史实开场 CG：先烈捐躯、辍试散财、十八号包干筑城，直至环海楼迎敌。'],
    [103.2, 112.0, '【实机演示 03】白昼巡视王氏宗祠与民居，地面以下呈现动态潮汐、光斑与城楼水面倒影。'],
    [112.0, 120.0, '【实机演示 04】东门瓮城双铁闸平滑升降，城墙木栈道弓手与门顶佛郎机炮共同扼守要冲。'],
    [120.0, 130.0, '【实机演示 05】入夜四方受敌！炮火烟团、栈道箭雨、王家拳震击与双门铁闸协同退敌。'],
    [130.0, 138.75, '美术上，全堡统一明代青砖手绘风格，宗祠、城门与民居每次升级都换新貌，亲眼见证古堡崛起。'],
    [138.75, 147.0, '从白昼水面倒影到黑夜火炮硝烟，再到流畅的手绘逐帧动作，我们想让抗倭历史真正活在画面里。'],
    [147.0, 156.0, '八战八捷，倭患终靖——感谢各位评审与玩家观看《永昌堡：铁血筑城》开发者日志！'],
  ];

  const CLIPS = [
    {
      start: 84.0,
      end: 92.2,
      badge: '实机演示 · 01 / 05 · 标题画面与双难度抉择',
      metrics: 'Dora SSR 实机录制 · TitleScene',
      title: '双难度历史口径',
      text: '「困难 · 八挫倭锋」还原 8 两起手银与 66 秒白昼；「普通 · 捐资筑堡」放宽银钱与日长，但倭潮强度分毫不让。',
    },
    {
      start: 92.2,
      end: 103.2,
      badge: '实机演示 · 02 / 05 · 嘉靖三十七年史实四幕开场 CG',
      metrics: 'Dora SSR 实机录制 · IntroCgScene',
      title: '四幕手绘水墨史实序章',
      text: '四幅明代青砖水墨原画配运镜与号角鼓声，演绎梅头金岙捐躯、辍试散财七千金、十八号包干筑城史实。',
      hideCallout: true,
    },
    {
      start: 103.2,
      end: 112.0,
      badge: '实机演示 · 03 / 05 · 白昼经营与水面倒影',
      metrics: 'Dora SSR 实机录制 · Day Phase',
      title: '宗祠核心与城前水镜',
      text: '王叔杲巡视宗祠、水田与民居，调派农夫、工匠与灶户；地平线以下以多层波动绘制城楼真实水面倒影。',
    },
    {
      start: 112.0,
      end: 120.0,
      badge: '实机演示 · 04 / 05 · 瓮城双闸与栈道弓手',
      metrics: 'Dora SSR 实机录制 · East Barbican',
      title: '环海楼口袋防线',
      text: '内门与外门共用平滑升降铁闸，黄昏时分城墙弓手登上离地 177 单位木栈道巡逻警戒，门顶架设佛郎机炮。',
    },
    {
      start: 120.0,
      end: 130.0,
      badge: '实机演示 · 05 / 05 · 入夜抗倭激战',
      metrics: 'Dora SSR 实机录制 · Night Combat',
      title: '火炮、箭雨、王家拳协同退敌',
      text: '四帧炮口烟喷发轰击滩头贼阵，城墙弓手居高放箭，王叔杲施展麒麟步号令齐射迎战倭酋统领！',
    },
  ];

  const stage = document.getElementById('stage');
  const acts = [0, 1, 2, 3, 4, 5].map((i) => document.getElementById(`act-${i}`));
  const pills = Array.from(document.querySelectorAll('.pill'));
  const clockBadge = document.getElementById('clockBadge');
  const subtitleText = document.getElementById('subtitleText');
  const progressFill = document.getElementById('progressFill');
  const progressTrack = document.getElementById('progressTrack');
  const interactiveControls = document.getElementById('interactiveControls');

  const kpiCards = Array.from(document.querySelectorAll('#kpiRow .kpi-card'));
  const sub1a = document.getElementById('sub-1a');
  const sub1b = document.getElementById('sub-1b');
  const sub2a = document.getElementById('sub-2a');
  const sub2b = document.getElementById('sub-2b');
  const pillarCards = [1, 2, 3].map((i) => document.getElementById(`pillar-${i}`));
  const spotlightBeam = document.getElementById('spotlightBeam');
  const zoneCards = Array.from(document.querySelectorAll('#zoneCards .zone-card'));

  const playerLive = document.getElementById('playerLiveSprite');
  const fxSlash = document.getElementById('fxSlash');
  const fxShock = document.getElementById('fxShock');
  const actionArena = document.querySelector('.action-arena');
  const actionModePill = document.getElementById('actionModePill');

  const videos = [0, 1, 2, 3, 4].map((i) => document.getElementById(`vid-${i}`));
  const clipBadge = document.getElementById('clipBadge');
  const clipMetrics = document.getElementById('clipMetrics');
  const clipCallout = document.getElementById('clipCallout');
  const calloutTitle = document.getElementById('calloutTitle');
  const calloutText = document.getElementById('calloutText');

  const animImgs = Array.from(document.querySelectorAll('.anim-sprite'));

  function fitStage() {
    if (isRecordMode) {
      stage.style.transform = 'none';
      return;
    }
    const sx = window.innerWidth / 1920;
    const sy = window.innerHeight / 1080;
    const s = Math.min(sx, sy);
    stage.style.transform = `scale(${s.toFixed(4)})`;
  }
  window.addEventListener('resize', fitStage);
  fitStage();

  if (isRecordMode) {
    document.body.classList.add('record-mode');
    interactiveControls.classList.add('hidden');
  }

  function formatMMSS(sec) {
    const s = Math.max(0, Math.floor(sec));
    const mm = String(Math.floor(s / 60)).padStart(2, '0');
    const ss = String(s % 60).padStart(2, '0');
    return `${mm}:${ss}`;
  }

  function updateSprites(t) {
    const idx8 = Math.floor(t * 10);
    for (const img of animImgs) {
      const key = img.dataset.anim;
      const frames = SPRITE_FRAMES[key];
      if (!frames || frames.length === 0) continue;
      const src = frames[idx8 % frames.length];
      if (!img.getAttribute('src').endsWith(src)) {
        img.setAttribute('src', src);
      }
    }
  }

  function renderTimeline(t) {
    const clamped = Math.max(0, Math.min(TOTAL_DURATION, t));

    // Clock & Progress
    clockBadge.textContent = `${formatMMSS(clamped)} / ${formatMMSS(TOTAL_DURATION)}`;
    progressFill.style.width = `${((clamped / TOTAL_DURATION) * 100).toFixed(3)}%`;

    // Subtitle
    let sub = SUBTITLES[SUBTITLES.length - 1][2];
    for (const [s0, s1, txt] of SUBTITLES) {
      if (clamped >= s0 && clamped < s1) {
        sub = txt;
        break;
      }
    }
    subtitleText.textContent = sub;

    // Active Chapter
    let activeAct = 5;
    for (const ch of CHAPTERS) {
      if (clamped >= ch.start && clamped < ch.end) {
        activeAct = ch.act;
        break;
      }
    }
    acts.forEach((el, idx) => el.classList.toggle('active', idx === activeAct));
    pills.forEach((p, idx) => p.classList.toggle('active', idx === activeAct));

    // Animate sprites at deterministic time
    updateSprites(clamped);

    // ACT 0: Ken Burns & KPI stagger (0 - 18s)
    if (activeAct === 0) {
      const p = clamped / 18.0;
      const act0 = acts[0];
      act0.style.setProperty('--kb-scale', (1.0 + p * 0.08).toFixed(4));
      act0.style.setProperty('--kb-y', `${(-p * 18).toFixed(1)}px`);
      act0.style.setProperty('--cloud-a-x', `${(80 + p * 260).toFixed(1)}px`);
      act0.style.setProperty('--cloud-b-x', `${(1060 - p * 210).toFixed(1)}px`);
      kpiCards.forEach((card, i) => {
        card.classList.toggle('show', clamped >= 1.8 + i * 0.9);
      });
    }

    // ACT 1: Subscene 1A (18-35) vs 1B (35-51)
    if (activeAct === 1) {
      const is1A = clamped < 35.0;
      sub1a.classList.toggle('active', is1A);
      sub1b.classList.toggle('active', !is1A);
      if (is1A) {
        const lt = clamped - 18.0;
        const activeIdx = lt < 5.6 ? 0 : lt < 11.3 ? 1 : 2;
        pillarCards.forEach((c, i) => c.classList.toggle('active', i === activeIdx));
      } else {
        const lt = clamped - 35.0;
        const p = Math.min(1, lt / 15.5);
        spotlightBeam.style.setProperty('--spot-left', `${(2 + p * 74).toFixed(2)}%`);
        const zIdx = Math.min(3, Math.floor((lt / 16.0) * 4));
        zoneCards.forEach((c, i) => c.classList.toggle('active', i === zIdx));
      }
    }

    // ACT 2: Subscene 2A (51-67.5) vs 2B (67.5-84)
    if (activeAct === 2) {
      const is2A = clamped < 67.5;
      sub2a.classList.toggle('active', is2A);
      sub2b.classList.toggle('active', !is2A);
      if (!is2A) {
        const lt = (clamped - 67.5) % 4.5;
        let pSrc = PLAYER_WALK[Math.floor(lt * 10) % PLAYER_WALK.length];
        let px = 220 + (lt / 1.8) * 140;
        let slashOp = 0;
        let shockOp = 0;
        let mode = '巡城步法 · [A/D] 移动巡防';
        if (lt >= 1.8 && lt < 2.9) {
          const k = Math.floor((lt - 1.8) * 9) % PLAYER_ATK.length;
          pSrc = PLAYER_ATK[k];
          px = 360;
          slashOp = lt > 2.0 && lt < 2.6 ? 0.92 : 0;
          mode = '王家拳连段 · [空格] 短拳破防';
        } else if (lt >= 2.9) {
          const k = Math.floor((lt - 2.9) * 8) % PLAYER_QILIN.length;
          pSrc = PLAYER_QILIN[k];
          px = 360 + ((lt - 2.9) / 1.6) * 160;
          shockOp = lt > 3.1 && lt < 4.1 ? 0.85 : 0;
          mode = '王家拳·麒麟步 · [J] 突进号令敌台齐射 (1.6×)';
        }
        playerLive.setAttribute('src', pSrc);
        actionArena.style.setProperty('--px', `${px.toFixed(1)}px`);
        actionArena.style.setProperty('--slash-op', String(slashOp));
        actionArena.style.setProperty('--shock-op', String(shockOp));
        actionModePill.textContent = mode;
      }
    }

    // ACT 3: Real Gameplay Clips (58-92)
    let activeClipIdx = -1;
    if (activeAct === 3) {
      for (let i = 0; i < CLIPS.length; i++) {
        if (clamped >= CLIPS[i].start && clamped < CLIPS[i].end) {
          activeClipIdx = i;
          break;
        }
      }
      if (activeClipIdx === -1) activeClipIdx = CLIPS.length - 1;
      const meta = CLIPS[activeClipIdx];
      clipBadge.textContent = meta.badge;
      clipMetrics.textContent = meta.metrics;
      clipCallout.classList.toggle('hidden', Boolean(meta.hideCallout));
      calloutTitle.textContent = meta.title;
      calloutText.textContent = meta.text;
    }

    videos.forEach((v, i) => {
      v.classList.toggle('active', i === activeClipIdx);
    });

    return activeClipIdx;
  }

  // Deterministic seek API for Playwright frame-by-frame capture
  window.__seekTo = async function (tSeconds) {
    const activeClipIdx = renderTimeline(tSeconds);
    if (activeClipIdx >= 0) {
      const vid = videos[activeClipIdx];
      const meta = CLIPS[activeClipIdx];
      const dur = Number.isFinite(vid.duration) && vid.duration > 0.1 ? vid.duration : 5.5;
      // Play gently at 0.75x speed so live gameplay actions remain relaxed and readable
      const localT = ((tSeconds - meta.start) * 0.75) % dur;
      if (Math.abs(vid.currentTime - localT) > 0.008) {
        await new Promise((resolve) => {
          let done = false;
          const finish = () => {
            if (done) return;
            done = true;
            vid.removeEventListener('seeked', finish);
            resolve();
          };
          vid.addEventListener('seeked', finish, { once: true });
          vid.currentTime = Math.min(dur - 0.02, Math.max(0, localT));
          setTimeout(finish, 300);
        });
      }
    }
    return true;
  };

  // Interactive Mode Loop
  if (!isRecordMode) {
    let curT = 0;
    let playing = true;
    let lastTs = performance.now();
    let lastClipPlaying = -1;

    const btnPlayPause = document.getElementById('btnPlayPause');
    const btnPrev = document.getElementById('btnPrev');
    const btnNext = document.getElementById('btnNext');
    const btnAudio = document.getElementById('btnAudio');

    // Optional live BGM in interactive browser mode
    let bgmAudio = null;
    let audioOn = false;

    function syncInteractiveVideos(clipIdx) {
      if (clipIdx === lastClipPlaying) return;
      videos.forEach((v, i) => {
        if (i === clipIdx && playing) {
          v.loop = true;
          v.playbackRate = 0.75;
          v.currentTime = 0;
          v.play().catch(() => {});
        } else {
          v.pause();
        }
      });
      lastClipPlaying = clipIdx;
    }

    function jumpTo(t) {
      curT = Math.max(0, Math.min(TOTAL_DURATION - 0.05, t));
      lastClipPlaying = -1;
      const cIdx = renderTimeline(curT);
      syncInteractiveVideos(cIdx);
      if (bgmAudio && Math.abs(bgmAudio.currentTime - curT) > 0.25) {
        bgmAudio.currentTime = curT;
      }
    }

    pills.forEach((pill) => {
      pill.addEventListener('click', () => {
        const ch = CHAPTERS[Number(pill.dataset.jump)];
        if (ch) jumpTo(ch.start);
      });
    });

    progressTrack.addEventListener('click', (e) => {
      const rect = progressTrack.getBoundingClientRect();
      const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
      jumpTo(ratio * TOTAL_DURATION);
    });

    btnPlayPause.addEventListener('click', () => {
      playing = !playing;
      btnPlayPause.textContent = playing ? '暂停' : '播放';
      if (!playing) {
        videos.forEach((v) => v.pause());
        if (bgmAudio) bgmAudio.pause();
      } else {
        lastTs = performance.now();
        lastClipPlaying = -1;
        if (bgmAudio && audioOn) bgmAudio.play().catch(() => {});
      }
    });

    btnPrev.addEventListener('click', () => {
      const curIdx = CHAPTERS.findIndex((c) => curT >= c.start && curT < c.end);
      const target = Math.max(0, (curIdx === -1 ? CHAPTERS.length - 1 : curIdx) - 1);
      jumpTo(CHAPTERS[target].start);
    });

    btnNext.addEventListener('click', () => {
      const curIdx = CHAPTERS.findIndex((c) => curT >= c.start && curT < c.end);
      const target = Math.min(CHAPTERS.length - 1, (curIdx === -1 ? 0 : curIdx) + 1);
      jumpTo(CHAPTERS[target].start);
    });

    btnAudio.addEventListener('click', () => {
      if (!bgmAudio) {
        bgmAudio = new Audio('devlog_audio.mp3');
        bgmAudio.loop = true;
        bgmAudio.volume = 0.85;
      }
      audioOn = !audioOn;
      btnAudio.textContent = audioOn ? '配音：开' : '配音：关';
      if (audioOn && playing) {
        bgmAudio.currentTime = curT;
        bgmAudio.play().catch(() => {});
      } else {
        bgmAudio.pause();
      }
    });

    window.addEventListener('keydown', (e) => {
      if (e.code === 'Space') {
        e.preventDefault();
        btnPlayPause.click();
      } else if (e.code === 'ArrowLeft') {
        btnPrev.click();
      } else if (e.code === 'ArrowRight') {
        btnNext.click();
      } else if (e.key >= '1' && e.key <= '6') {
        jumpTo(CHAPTERS[Number(e.key) - 1].start);
      }
    });

    function tick(now) {
      const dt = Math.min(0.1, (now - lastTs) / 1000);
      lastTs = now;
      if (playing) {
        curT += dt;
        if (curT >= TOTAL_DURATION) curT = 0;
        const cIdx = renderTimeline(curT);
        syncInteractiveVideos(cIdx);
      }
      requestAnimationFrame(tick);
    }

    renderTimeline(0);
    requestAnimationFrame(tick);
  } else {
    renderTimeline(0);
  }
})();
