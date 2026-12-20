# Verge 交接与后续开发指南（HANDOFF）

> 面向下一个接手 `/Users/jeffwu/go/src/github.com/jeffwubj/verge` 工作区的开发者 / Agent。
> 本文档提供项目现状、目录架构、合规红线以及全部待办事项的落地拆解。

---

## 1. 当前项目状态

- **仓库地址**：`https://github.com/jeffwubj/verge`（**PUBLIC 公开仓库**，`main` 分支）
- **本地路径**：`/Users/jeffwu/go/src/github.com/jeffwubj/verge`
- **Orca 绑定**：Repo ID `c0a145ca-271b-4edb-a2d5-56eced14461c`（`github:jeffwubj/verge`），主工作区 `main`
- **技术栈**：Swift 5（严格并发友好）+ SpriteKit + SwiftUI，iOS 17.0+，横屏专属，XcodeGen 管理工程（`project.yml`）
- **Bundle ID**：`net.hyperpurity.offtheclock`（公司团队 `VXR6S6V9Q8`，TestFlight / App Store 用），Display Name：`Off The Clock`（主屏幕短名；各语言见 `Sources/Localization/*.lproj/InfoPlist.strings`）。App Store 名称是 `Off The Clock: Escape`。旧 ID `com.jeffwubj.verge` 被免费个人团队占用，公司团队无法注册；`net.hyperpurity.verge` 是改名前的开发 ID，未发布。
- **构建状态**：已在 **iPhone 17 Pro（iOS 26.2）** 模拟器上零错误编译通过并实机启动验证（`BUILD SUCCEEDED`）
- **已实现功能**：
  - 核心跑酷物理：可变跳高、**土狼时间（0.10s）**、**跳跃缓冲（0.12s）**、**二段跳**、**下滑/俯冲翻滚**（低碰撞箱钻障 + 空中俯冲衔接滑铲）、**边缘完美起跳加速**、**能量冲刺（Surge Dash + 残影破障）**、踉跄恢复、墙面/坠落/轰炸死亡判定。
  - 关卡生成器：全部 7 类建筑事件（`roof` / `hallway` / `collapse` / `bomb` / `crane` / `billboard` / `leg`）、碎窗/鸽群/坍塌碎片、物理可达间距公式、**13pt 净空高空滑铲梁**（呼吸警示灯带）、**发光起跳边缘**。
  - 视觉氛围与 UI：4 套实时主题（灰雾 / 黄昏 / 赛博 / 暴雨）与对应天气粒子、速度线、视差背景（含巨型步行者、战机飞掠、母舰/黑塔彩蛋）、现代横屏 SwiftUI 主菜单/HUD/结算墓志铭卡片。
  - 控制方式：纯手势单拇指触控，无屏幕按键——轻触/长按跳跃（触地后约 90ms 提交，滑动手势不会误触跳跃）、下滑滑铲/空中速降（手指停在起点下方可延长滑铲）、右滑能量冲刺（能量 ≥ 50%，顶部 HUD 能量环亮起并随节拍脉动）；手势识别在纯 Swift 的 `Sources/Core/TouchGestureRecognizer.swift`（`VergeTests` 覆盖）。首次遇到横梁/能量就绪时以动画手势提示教学（`verge.coach.slideDone` / `verge.coach.dashDone`），DEBUG 启动参数 `--reset-coach`、`--show-coach=slide|dash`。硬件键盘（`Space/W/↑`、`S/↓`、`Shift/D/→`、`T` 切主题、`P/Esc` 暂停、`R` 重开）。

### 文件结构

```text
verge/
├── project.yml                         # XcodeGen 工程定义（可选引用 BundleAssets/*）
├── scripts/sync_assets.sh              # 可选本地素材同步脚本（读 CANABALT_DATA_DIR）
├── README.md                           # 对外项目说明
├── HANDOFF.md                          # 本文档
└── Sources/
    ├── Core/
    │   ├── GameConfig.swift            # 物理、动作、坐标与手感常量
    │   ├── GameTypes.swift             # GamePhase, SequenceType, ObstacleKind, HUDState, RunStats, MusicTrack
    │   ├── Theme.swift                 # 4 套 GameTheme & ThemePalette（含 UserDefaults 持久化）
    │   ├── AssetManifest.swift         # 统一纹理加载、精灵表切片与平铺缓存（缺失时 fallback）
    │   └── AudioManager.swift          # AVFoundation 音效池与循环 BGM 播放管理器
    ├── Gameplay/
    │   ├── PlayerController.swift      # 纯模拟物理与动作状态机（Y-up，无渲染耦合）
    │   ├── PlayerNode.swift            # 角色渲染、动画状态、残影/跳跃环/尘土 VFX
    │   ├── SequenceTypes.swift         # 区块数据结构（ObstacleInstance, WindowPane, SequenceChunk 等）
    │   ├── PropNodes.swift             # 建筑/走廊/塔吊/广告牌/障碍/鸽群/粒子构建器
    │   └── LevelBuilder.swift          # 7 类关卡程序化生成、对象回收与墓志铭
    ├── Atmosphere/
    │   ├── ParallaxBackground.swift    # 相机相对多图层视差背景、步行者、战机、暗角/扫描线
    │   └── WeatherEffects.swift        # 主题天气粒子（雨/余烬/霓虹/飘灰）与速度线
    ├── UI/
    │   ├── MenuOverlayView.swift       # VERGE 主菜单（主题切换、曲目选择、最高分、键位提示）
    │   ├── GameHUDView.swift           # 顶栏遥测、连击倒计时、浮动 Callout、底部滑铲/冲刺按键、暂停菜单
    │   └── GameOverView.swift          # 结算数据网格、新纪录标识、情境墓志铭
    └── Game/
        ├── VergeApp.swift              # @main 入口
        ├── GameContainerView.swift     # SKView 宿主、手势与键盘桥接、安全区适配
        └── GameScene.swift             # 主循环、镜头跟随/震屏/缩放、hitstop、事件调度
```

### 常用命令

```bash
cd /Users/jeffwu/go/src/github.com/jeffwubj/verge
./scripts/sync_assets.sh      # 仅本地开发用，可传 CANABALT_DATA_DIR=...
xcodegen generate
xcodebuild -project Verge.xcodeproj \
  -scheme Verge \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  build
```

---

## 2. 合规与工程红线（必读）

1. **严禁提交第三方专有素材**：`github.com/jeffwubj/verge` 是**公开仓库**。`BundleAssets/`、`Verge.xcodeproj/`、`DerivedData/` 已在 `.gitignore` 中；任何提交前必须确认没有 `.png` / `.caf` / `.mp3` 等原 Canabalt 版权资源混入。
2. **原创化目标**：完成下面的原创程序化/矢量美术与合成音效替换后，公开仓库即可脱离任何外部本地素材，开箱即享完整视听体验。
3. **验证习惯**：每次改动后至少跑一次 `xcodegen generate && xcodebuild`（模拟器），涉及 UI/视觉或关卡布局改动时用 `xcrun simctl io <SIM_ID> screenshot` 截屏复查。
4. **不要破坏现有坐标约定**：SpriteKit 为 **Y-up** 坐标系，逻辑视口高度 `GameConfig.worldHeight = 320`，`PlayerController.position` 与 `LevelBuilder.startingPlayerPosition` 均为角色碰撞箱**中心点**。

---

## 3. 待办开发路线（按优先级推荐执行）

用户明确表示**以下 4 大项全部要做**，建议按「先小后大、每项独立提交/PR」的节奏推进，也可在 Orca 中拆成多个子分支并行开发。

### Milestone 1：快速打磨（P0，建议最先做，预计 1 个小 PR）

- **修复角色遮挡层级**：
  - 现状：`Sources/Game/GameScene.swift`（第 104–110 行）中 `worldLayer.zPosition = 0`、`playerNode.zPosition = 12`、`foregroundLayer.zPosition = 20`，导致撞飞的障碍盒或部分前景元素会短暂盖住主角。
  - 目标：将碎玻璃/飞鸟/障碍盒等前景图层拆分，或将 `playerNode.zPosition` 提到撞飞障碍物之上（例如 `playerNode.zPosition = 22`，仅让极少量屏幕级闪光/天气覆盖），确保主角剪影在任何瞬间都清晰可读。
- **手感与真机/模拟器交互排查**：
  - 在交互式模拟器/真机上核验：连续小跳/大跳、边缘土狼跳、二段跳衔接俯冲滑铲、高空障碍钻过判定、冲刺破障 `hitstop`（35ms）和震屏力度。
  - 检查 `01` 菜单首次冷启动白屏闪烁（模拟器冷启动加载音效池/纹理时约 1–2s）：可优化为首帧先渲染背景渐变与 UI，音效 `preloadAll()` 异步/延后预热。
- **可选清理**：
  - 确认无需备份后，向用户确认是否删除旧仓库 `/Users/jeffwu/orca/workspaces/canabalt-ios/main/CanabaltRemix/`（保持原 `canabalt-ios` 仓库工作区干净）。

### Milestone 2：Verge 原创美术与合成音效（P1，彻底去专有素材，可并行拆 2 线）

目标是让任何人 `git clone` 公开仓库后，**不执行任何外部素材拷贝**即可拥有独特、精致、风格统一的 `Verge` 完整视听体验。

- **2A. 原创程序化/矢量美术引擎（替代 `AssetManifest` 外部 PNG）**：
  - 接入点：`Sources/Core/AssetManifest.swift`（已集中管理所有 `SKTexture` 获取和精灵表切片，上层几乎零入侵！）。
  - 建议方案：新增 `ProceduralArtGenerator.swift`（基于 `UIGraphicsImageRenderer` / `CoreGraphics` 像素网格绘制或矢量轮廓渲染），当 `BundleAssets/images/` 不存在（或作为默认模式 `"vergeOriginal"`，保留可选皮肤开关）时，程序化生成全套高清锐利剪影与发光细节纹理：
    - 主角跑酷动画帧（保持 38 帧索引语义 `0...15` 奔跑、`16...19` 跃起、`20...26` 下落、`27...37` 踉跄，或升级为更流畅的骨骼/剪影节点）
    - 4 套建筑外墙/屋顶/地板/窗户纹理 + 裂纹版（支持几何风、霓虹窗格、工业钢梁风格）
    - 屋顶装饰（空调箱、水塔、天线阵列、天窗、护栏、避雷针）与走廊门框
    - 塔吊、广告牌、飞鸟、烟雾、玻璃碎片、导弹与巨型机械腿剪影
    - 视差远景与中景天际线（随主题 `skyTop`/`skyBottom`/`accent` 自动配色）
  - 验收标准：完全清空 `BundleAssets/` 后启动 App，视觉完整度不输（甚至优于）当前截图，四套主题差异鲜明。

- **2B. 原创程序化音频与动态音乐（替代 `AudioManager` 外部 CAF/MP3）**：
  - 接入点：`Sources/Core/AudioManager.swift`（所有玩法事件已收口到 `playJump`、`playFootstep`、`playPerfect`、`playSlide`、`playDash`、`playWindowShatter`、`playBombExplode` 等方法）。
  - 建议方案：新增 `SynthAudioEngine.swift`（基于 `AVAudioEngine` + `AVAudioSourceNode` 或预合成 PCM `AVAudioPCMBuffer` 池，零外部音频文件依赖！）：
    - 合成短音效：脚步（清脆水泥/金属塔吊不同滤波噪声）、跳跃（上升扫频）、二段跳（双谐波泛音）、滑铲（低通摩擦噪声）、完美起跳（清亮五度/八度 Chime）、能量冲刺（Sub-bass 冲击 + 滤波风啸）、碎玻璃（高频随机瞬态颗粒）、导弹爆炸（低频包络 + 白噪衰减）。
    - 合成轻量化节奏循环（可选 3 种 BPM/情绪对应原有 3 首曲目槽位），并暴露**节拍回调（Beat Clock）**给 Milestone 3 做节奏联动！
    - 注意做好无头模拟器容错（音频引擎启动失败时不崩溃）。

### Milestone 3：核心玩法深化与长期留存（P2，可分模块迭代）

- **3A. 每日固定种子挑战（Daily Run）**：
  - 接入点：`Sources/Gameplay/LevelBuilder.swift` 目前使用 `Int.random(...)` / `Double.random(...)`。
  - 改造：引入可注入的确定性随机数生成器 `struct SeededRNG`（如 SplitMix64 / Xoshiro），支持两种模式：
    - `RunMode.endless`（经典随机）
    - `RunMode.daily(dateKey: "YYYY-MM-DD")`（全球同一天地图完全一致！主菜单加模式切换胶囊，独立保存每日最佳成绩）。
- **3B. 轻量任务 / 里程碑系统（Missions）**：
  - 新增 `Sources/Core/MissionStore.swift`（持久化至 `UserDefaults`）。
  - 同时活跃 3 个轻量目标，例如：「单局完成 3 次完美起跳」「滑铲钻过 4 个高空梁」「冲刺撞碎 2 个障碍」「累计奔跑 1500m」「在暴雨主题下达成 ×5 连击」。
  - 在 `GameHUDView`（或暂停/结算卡）展示简洁进度条，达成时弹出微光 Toast 并奖励进度等级。
- **3C. 外观 / 皮肤解锁（Skins）**：
  - 结合 `MissionStore` 等级/成就解锁纯视觉外观（不卖数值）：
    - 主角尾迹颜色 / 残影形状（棱镜、霓虹双线、余烬粒子、雷电弧）
    - 2–3 套额外主题（如「极光白昼」「赤红警报」「深海微光」）
    - 主菜单增加简洁的外观预览抽屉。
- **3D. 节奏联动（Beat Sync）**：
  - 连接 `SynthAudioEngine` 的 Beat Clock（或基于 BGM BPM 的软件节拍器）。
  - 节拍点微幅脉冲：起跳边缘光条亮度、赛博主题天际线灯窗、HUD 能量环呼吸；在节拍窗口内触发完美起跳/冲刺额外 `+1` 节奏连击加成。

### Milestone 4：工程质量与发布准备（P3）

- **单元测试**：将纯模拟模块（`PlayerController`、确定性 `SeededRNG`、间距可达性数学、`MissionStore`）抽为 Swift Package 或 `VergeTests` XcodeGen target，补齐核心回归测试并接入 GitHub Actions CI（`macos` runner 跑 `xcodegen` + `swift test` / simulator build）。
- **性能与真机调优**：检查 `GameScene` / `LevelBuilder` 在长局（3000m+）下的节点数、内存与帧率（确认 60/120fps 稳定无泄露，及时回收 `SKNode`）。
- **App Icon 与启动画面**：结合原创美术为 `Verge` 设计专属应用图标（Assets.xcassets）。
- **本地化清理**：统一中英文文案表（`String Catalog` 或轻量化本地化 struct），支持跟随系统语言切换。

---

## 4. 给新会话 Agent 的推荐开场指令

切换到 Orca 的 `verge` 工作区后，可以直接发送：

> 请先阅读仓库根目录的 `HANDOFF.md` 并检查当前 `git status` 和项目结构。按 Milestone 1 → Milestone 2 → Milestone 3 的顺序规划：先完成 Milestone 1（修复主角 `zPosition` 遮挡 + 冷启动首帧优化），编译并在模拟器截图验收；然后再给我一个 Milestone 2（原创程序化美术 + 合成音效）的并行拆分方案，等我确认或直接按 `/orchestration` 推进。
