# 准点下班：逃离 / OFF THE CLOCK: ESCAPE (Verge)

[玩法扩展与开发计划](GAMEPLAY_VARIETY.md) · [上一轮关卡设计](GAMEPLAY_PLAN.md)

> **今天坚决不加班。** 推开会议室大门，踩着办公室杂物，甩开丢笔记本的暴怒老板——哪怕跑丢公文包、跑掉皮鞋、脱到只剩白背心，也要准点逃离这栋写字楼！

一款基于 **Swift + SpriteKit + SwiftUI** 的 iOS 17+ 横屏单手像素风跑酷游戏（仓库名 `Verge`，Bundle ID `net.hyperpurity.offtheclock`）。

桌面名称跟随系统语言，并保持短名以免主屏幕截断：简体中文「准点下班」、日本語「定時退社」、한국어「정시 퇴근」、English「Off The Clock」、Français「Fin de service」、Español「Fin de jornada」。游戏内标题带上逃离：准点下班：逃离、定時退社：脱出、정시 퇴근: 탈출、OFF THE CLOCK: ESCAPE、FIN DE SERVICE : ÉVASION、FIN DE JORNADA: ESCAPE。其他语言显示英文名。繁体中文设备使用简体中文文案。App Store 主名称是 Off The Clock: Escape。

---

## 游戏背景 / Story

晚上 **9:55**，写字楼依然灯火通明。

主角是一位穿着**卡其色风衣、西装皮鞋、拎着棕色公文包**的中年上班族。他终于忍无可忍，一脚推开办公室大门开始逃亡！背后是咆哮着疯狂甩出笔记本电脑的**巨型暴怒老板**，天上悬着嗡嗡作响的**巨型吊扇**，前方随时会有**办公桌、台式电脑、白板、转椅、文件柜、饮水机、低垂荧光灯管**，甚至从天而降的**「驳回」巨型印章**和**发光笔记本电脑**。

跑得越远，他越狼狈——也越自由：

| 阶段 | 外观变化 | 触发 | 演出 |
|---|---|---|---|
| **0** | 卡其风衣 + 西装 + 皮鞋 + 公文包 | 开局 | 推开办公室大门，飘出一叠白纸 |
| **1** | 没了公文包 | ≥80m（或 ≥45m 跳跃/绊倒/冲刺） | 公文包甩飞 + 5 张文件漫天飘散 |
| **2** | 西装风衣还在，**光脚跑** | ≥220m（或 ≥180m） | 一双皮鞋向反方向弹出 |
| **3** | **脱掉风衣**，白衬衫 + 短领带 | ≥400m（或 ≥360m） | 风衣甩飞在身后 |
| **4** | 只剩**白色罗纹背心** + 光脚 + 飞汗 | ≥620m（或 ≥580m） | 衬衫和领带一起飞走 |

---

## 核心特色 / Features

- **纯单手手势操作（无底部按钮）**：
  - **轻触 / 长按**：跳跃（空中再点二段跳，按住越久跳越高）；落下后 90ms 判定窗口保证滑动不会误触发起跳。
  - **下滑**：地面滑铲（穿行低垂荧光灯管），空中速降；手指保持在起点下方可延长滑铲。
  - **右滑**：蓄力 ≥ **50%** 时发动**冲刺**（无敌撞碎办公障碍物，**冲刺期间不会跌落**，且空中结束冲刺会保留一段跳跃/土狼时间）。
- **新手与实时提示**：开局下滑手势动画提示、第一根低垂灯管前智能提示、顶部**实时蓄力环 + `XX%` 百分比 + 50% 阈值进度条**、满半格后 **`XX% · 右滑冲刺`** 动画提示。
- **7 套「打工人时刻表」主题**（支持标题页与局内实时切换）：
  `阴天早八 (MORNING)` · `晚六点下班 (6:00 PM)` · `深夜通宵 (OVERTIME)` · `台风通勤 (TYPHOON)` · `带薪休假 (PTO DAY)` · `DDL 警报 (DEADLINE)` · `凌晨三点 (3:00 AM)`
- **职场成长与收藏**：等级职称（`实习生` → `专员` → `主管` → `经理` → `摸鱼宗师`）、每日挑战与无尽模式、5 套办公室主题冲刺尾迹皮肤（`下班残影`、`PPT 幻彩`、`Excel 荧光线`、`咖啡热气`、`消息电弧`）、距离/分数里程碑横幅、黑色幽默职场墓志铭。
- **100% 原创自包含美术资源**：全部 **140 张像素图**由 `scripts/generate_art.py` 确定性生成并随仓库存放在 `Assets/images/` 中，无任何第三方专有图片依赖；App 图标由 `scripts/generate_icon.swift` 生成。

---

## 资源与授权说明 / Assets

- `Assets/images/`：全部 **140 张原创 Verge 像素图**，直接打入 Debug、Release、CI 与 TestFlight 包中。
- `Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`：原创 64×64 像素风 App 图标（晚霞、9:55 加班钟楼、绿灯 EXIT 与跳出的风衣上班族）。
- 音频：`BundleAssets/sound/` 与 `BundleAssets/music/` 仅作可选本地扩展（已 gitignore）；缺失时自动使用内置 `SynthAudioEngine` 合成音效与背景音乐。

---

## 目录结构 / Architecture

```text
verge/
├── project.yml                  # XcodeGen 工程定义 (iOS 17+, 横屏)
├── Assets/images/               # 140 张原创像素图（角色5阶段/办公障碍/老板/吊扇/钟楼/建筑）
├── scripts/
│   ├── generate_art.py          # 确定性像素美术生成器（含双骨骼 IK 跑步动画）
│   ├── generate_icon.swift      # 1024x1024 像素风 App 图标生成器
│   ├── check_assets.sh          # 资源清单、尺寸校验与媒体守卫
│   └── verify_build.sh          # 模拟器构建与截屏辅助脚本
├── Sources/
│   ├── Core/                    # 配置、状态、L10n 双语、主题、任务、里程碑、手势识别、资源加载、音频
│   ├── Gameplay/                # PlayerController, PlayerNode, LevelBuilder, PropNodes, SequenceTypes
│   ├── Atmosphere/              # ParallaxBackground, WeatherEffects (飘散白纸屑等)
│   ├── UI/                      # MenuOverlayView, GameHUDView, GameOverView, GestureCueView, CelebrationViews
│   └── Game/                    # VergeApp, GameContainerView, GameScene
└── Tests/                       # 单元测试（44 个用例）
```

---

## 构建与测试 / Build & Run

环境要求：Xcode 17+、[XcodeGen](https://github.com/yonaskolb/XcodeGen)，以及 Python 3 + Pillow（仅重新生成图片时需要）。

```bash
# 可选：重新生成原创像素图与 App 图标
python3 scripts/generate_art.py --out Assets/images
swift scripts/generate_icon.swift

# 校验资源与媒体守卫
scripts/check_assets.sh --guard

# 生成 Xcode 工程并运行单元测试
xcodegen generate
xcodebuild -project Verge.xcodeproj \
  -scheme Verge \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  test
```

### 键盘操作（模拟器 / iPad）

`Space / W / ↑` 跳跃 · `S / ↓` 滑铲 / 速降 · `Shift / D / →` 冲刺 · `T` 切换主题 · `P / Esc` 暂停 · `R` 重开
