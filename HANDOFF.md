# 准点下班：逃离 交接文档（HANDOFF）

> 面向下一个接手本仓库的开发者或 Agent。玩法说明见 [README](README.md)，玩法设计与验收见 [GAMEPLAY_VARIETY](GAMEPLAY_VARIETY.md)。本文只写工程现状、红线和容易踩坑的地方。

## 1. 项目现状

- 仓库：`https://github.com/jeffwubj/verge`，**公开**，`main` 分支。
- 技术栈：Swift 5 + SpriteKit + SwiftUI，iOS 17+，iPhone / iPad，仅横屏。工程由 XcodeGen 从 `project.yml` 生成，`Verge.xcodeproj/` 不入库。
- Bundle ID `net.hyperpurity.offtheclock`，公司团队 `VXR6S6V9Q8`。App Store 名称 `Off The Clock: Escape`，主屏幕短名按语言见 `Sources/Localization/*.lproj/InfoPlist.strings`。
- 版本 0.0.4（build 50），TestFlight 内测中，未提交正式审核。上传新包前先确认 App Store Connect 里最新的 build 号。
- 单机：无自建账号、无自建服务器、无广告。唯一的内购是城市包，见下文。游戏离线可玩，进度和设置只存 `UserDefaults`，本机纪录仍以 `UserDefaults` 为准。`PrivacyInfo.xcprivacy` 随包提交。
- Game Center（可选）：只有两个距离排行榜，没有成就、好友、挑战或云存档。玩家登录 Game Center 后，每局结束时把逃离距离（整数米）以玩家的 Game Center 身份提交给 Apple；不登录、拒绝登录或离线时什么都不提交，游戏照常运行。实现见 `Sources/Core/GameCenterManager.swift`。
- CI：`.github/workflows/ci.yml` 在推送到 `main` 或提 PR 时，在 macOS runner 上生成工程并跑模拟器测试。

### 已实现的玩法

- 核心跑酷：可变跳高、土狼时间、跳跃缓冲、二段跳、滑铲与空中速降、能量冲刺撞障、踉跄恢复。手势识别在纯 Swift 的 `Sources/Core/TouchGestureRecognizer.swift`。
- 两种模式：`RunMode.endless` 与 `RunMode.daily(dateKey:)`（`Sources/Core/SeededRNG.swift`）。每日模式走旧版生成规则，`GameScene` 里多处用 `hud.runMode.isDaily` 关掉无尽专属功能。
- 9 座城市（`CityProfile`）、每城 4 个街区（`CityDistrict`）、5 种天气（`Theme`）。天气修正速度、重力、工资和能量。
- 无尽专属：`PatternDirector` 节奏排程、分层路线、驳回章湿墨、鸽群引路、遮阳棚、吊车滑轨、冲刺返能、老板反击、追逐老板、办公室会议、末班车、职场小剧情、每城一个能力道具、塌楼。
- 局外：等级职称与任务（`MissionStore`）、里程碑、5 种尾迹皮肤、工资条结算与分享、高光录像（`HighlightRecorder`，失败不影响游戏）。
- 音频：`AudioManager` 优先播放 `Assets/sound/*.caf` 与 `Assets/music/*.m4a`，缺失时回退 `SynthAudioEngine`。当前这两处是 CC0 素材，不是 `BundleAssets` 里的旧录音，也不是 `scripts/generate_audio.py` 的合成结果。配乐是 160BPM Electronic Loop（160）、The Rush（110）、Liquid Flame（125）；`SynthAudioEngine.tempo` 已改成这三首的速度。Liquid Flame 原文件结尾有约 2 秒静音，入库前已裁掉。脚步使用 Kenney 的完整水泥地脚步，不再从冲击点裁成短促切片。正常速度下 `AVAudioUnitTimePitch` 处于 bypass，跑速起来后才加快，音高保持不变。

### Game Center 排行榜

| 排行榜 ID | 类型 | 分数 |
|---|---|---|
| `net.hyperpurity.offtheclock.endless.distance` | 经典榜，历史总榜 | 无尽模式逃离距离，整数米，越高越好 |
| `net.hyperpurity.offtheclock.daily.distance` | 循环榜，每天重置 | 每日模式逃离距离，整数米，越高越好 |

- 两个排行榜必须先在 App Store Connect 里创建，ID 与上表完全一致，否则提交会失败（失败被静默忽略）。每日榜要设成循环榜，**重置时间为 00:00 UTC**，与每日地图的日期键 `RunMode.todayDateKey`（同样按 UTC 换日）对齐。
- Game Center 权限由 `project.yml` 的 `entitlements` 块生成到 `Verge.entitlements`（`com.apple.developer.game-center`），每次 `xcodegen generate` 都会重写该文件，文件入库。签名描述文件需要开启 Game Center。
- 只有签名构建才能真正登录和提交。CI 和 `scripts/verify_build.sh` 用 `CODE_SIGNING_ALLOWED=NO` 构建，只能验证未登录路径：游戏正常运行、按钮不崩溃。真机签名包要另外手测登录、提交和两个榜单的显示。
- 登录界面只在主菜单或结算卡上弹出；跑局中 GameKit 要求登录时先挂起，回到菜单或结算再弹。iOS 18 及以上用 `GKAccessPoint.shared.trigger(leaderboardID:)` 打开当前模式的排行榜。打开前要把 `isActive` 设为 `true`，否则点击没有反应；面板关掉后再设回 `false`，避免浮标挡住 HUD。iOS 17 仍弹出 `GKGameCenterViewController`。不要在 iOS 26 及以上再 present 这个旧界面，它在那些系统上打不开 Game Center。
- 点排行榜时如果没登录，而 GameKit 也不给登录界面，游戏会提示去 设置 > Game Center 登录。已登录但排行榜没有出现时，也会提示，而不是点了没反应。
- 调试用的 `--game-over-demo` 不提交分数。

### 城市包

纽约免费，其余 8 座城市由一个非消耗型内购解锁：`net.hyperpurity.offtheclock.cities.pack`。`CityPackStore`（`Sources/Core/CityPackStore.swift`）是唯一的购买状态来源，只认 `Transaction.currentEntitlements` 里已验证、未退款的交易，不在 `UserDefaults` 里存「已购买」。`GameCity.isPlayable(ownsCityPack:)` 是唯一的门禁判断，菜单、`GameScene.applyCity`、`GameCity.loadSaved()` 和 `--city` 启动参数都走它。等级不参与城市解锁；`GameCity.requiredLevel` 只是旧元数据。天气和皮肤不收费。`Verge.storekit` 只用于本地测试，不进任何 target。TestFlight 用户要买城市包，App Store Connect 里的商品必须已创建并定价。

### 文件结构

```text
Sources/
├── Core/        配置、HUD 状态、L10n、天气、城市与街区、任务、里程碑、手势、资源加载、音频、高光录制
├── Gameplay/    PlayerController（纯模拟）、PlayerNode、LevelBuilder 及各扩展、PatternDirector、
│                SplitRoute、城市事件、ChaseBoss、BossParry、RunAbility、WorkdayStory
├── Atmosphere/  ParallaxBackground、WeatherEffects
├── UI/          MenuOverlayView、GameHUDView、GameOverView（工资条）、GestureCueView、CelebrationViews
├── Game/        VergeApp、GameContainerView、GameScene、ViewportCamera、HighlightDirector
└── Localization/*.lproj/InfoPlist.strings
Tests/           VergeTests，491 个用例（含 GameCenterTests、CityPackTests）
scripts/         generate_art.py、generate_powerups.py、generate_city_*.py、generate_icon.swift、
                 generate_audio.py、check_assets.sh、sync_assets.sh、verify_build.sh
```

## 2. 合规与工程红线

1. **严禁提交第三方专有素材。** 仓库公开。`BundleAssets/` 已在 `.gitignore` 中，里面可能有旧的本地音频，任何时候都不要 `git add -f`。可提交的音频只有 `Assets/sound/` 与 `Assets/music/` 里授权允许再分发的文件；当前是 CC0。不要把授权不明或禁止再分发的音频放进仓库。提交前跑 `scripts/check_assets.sh --guard`：只允许这些原创目录和 `Sources/Assets.xcassets/` 里的媒体文件。
2. **不要提交签名文件、账号信息、`*.xcarchive`、`*.ipa` 或构建产物。**
3. **坐标约定。** SpriteKit 是 Y-up，逻辑视口高度 `GameConfig.worldHeight = 320`。`PlayerController.position` 和 `LevelBuilder.startingPlayerPosition` 都是角色碰撞箱的中心点。
4. **每日模式的地图不能被无尽模式的逻辑改动。** 新的无尽功能要在 `isDaily` 上关掉，并且不能消耗每日模式使用的随机流。
5. **主路必须可走。** 普通跳跃和滑铲要能通过主路，不要求满能量、卡点起跳或二段跳。奖励路线没走不增加致死判定。

## 3. 验证

```bash
scripts/check_assets.sh --guard
xcodegen generate
xcodebuild -project Verge.xcodeproj -scheme Verge -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO test
scripts/verify_build.sh --shots 4      # 截屏在 /tmp/verge-verify/，要逐张看
```

- 缺资源时运行时会用占位图或静音，构建通过不代表资源加载正常。改 `AssetManifest`、`AudioManager` 或素材后要跑资源审计。
- 关卡生成类改动可在测试前设 `TEST_RUNNER_VERGE_SAMPLE_ALL=1`，让 `EndlessInteractionTests` 抽样九城。模拟器音频不可用时设 `TEST_RUNNER_VERGE_HEADLESS_AUDIO=1`。
- 模拟器不能代替真机性能结论。长局帧率、内存和高光录像要在真机上看。
- 调试启动参数：`--reset-coach`、`--show-coach=slide|dash`。

## 4. 待办

- 玩法方向以 `GAMEPLAY_VARIETY.md` 的阶段三、阶段四为准。文档里的基线 build 号早于当前版本，动手前先对照代码确认哪些已经做完。
- 让新玩家在前几局就看出城市和路线的差异，优先于继续堆长期收集内容。
