# 资产许可与第三方素材 / AIGC 声明（Asset License & Attribution）

## 1. 资产许可（CC BY-NC-SA 4.0）

除另有说明外，本仓库中除源代码之外的所有创意与视听资产——包括但不限于：

- `assets/` 目录下的游戏背景、建筑贴图、人物/敌军逐帧精灵、UI 图标、音频（BGM/SFX）及四幕史实开场 CG（`cg01_wokou_raid.png` – `cg04_barbican_dawn.png`）；
- `docs/` 目录下的配图；
- `devlog/` 目录下的开发者日志视频、实机片段截图及旁白配音；

均依据 **知识共享 署名-非商业性使用-相同方式共享 4.0 国际许可协议（Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International, CC BY-NC-SA 4.0）** 授权使用：

- **协议全文**：<https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh-hans>
- **署名（BY）**：您必须以合理方式注明原作者为「**永昌堡：铁血筑城项目组 (jakfc)**」，提供许可链接并说明是否做了修改。
- **非商业性使用（NC）**：您不得将本作品及包含本资产的衍生包用于商业目的。
- **相同方式共享（SA）**：如果您再混合、转换或者基于本资产进行创作，您必须基于 **CC BY-NC-SA 4.0** 分发您的贡献。

---

## 2. 第三方素材声明

- 本项目**不包含任何未经授权的第三方商业美术、音效、音乐或专有代码素材**。
- 游戏运行时与内置字体（`sarasa-mono-sc-regular`）由开源 2D 引擎 [Dora SSR](https://github.com/IppClub/Dora-SSR)（MIT License）及对应开源字体许可（SIL Open Font License 1.1）提供。
- 本地文献资料目录 `参考/` 仅用于嘉靖三十七年永昌堡抗倭历史考据，未纳入 Git 版本库，亦不随项目分发。

---

## 3. AIGC 声明

- **美术贴图与开场 CG**：`assets/bg/`、`assets/buildings/`、`assets/sprites/`、`assets/ui/`、`assets/gemini/` 中的美术资源采用 AIGC 图像生成模型（Gemini / NanoBanana）辅助生成初稿，随后由项目组完成画风统一（0° 明代青砖水墨风）、去底清理、逐帧重心防抖对齐与比例规范校验。
- **音频与配音**：`assets/audio/` 中的 BGM 与音效由自研 Python 音频合成脚本（`tools/generate_audio_assets.py`）生成；`devlog/` 开发者日志旁白使用 `edge-tts` 语音合成技术生成。
- 本项目作者对全部 AIGC 辅助资产经过了人工筛选、编辑、规范化与版权合规审核，相关衍生资产统一按本文件中的 **CC BY-NC-SA 4.0** 协议开放非商业共享。
