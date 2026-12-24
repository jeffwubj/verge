# 准点下班：逃离 / OFF THE CLOCK: ESCAPE (Verge)

[玩法扩展与开发计划](GAMEPLAY_VARIETY.md) · [上一轮关卡设计](GAMEPLAY_PLAN.md) · [交接文档](HANDOFF.md)

> **今天坚决不加班。** 晚上 9:55，推开办公室大门，甩开丢笔记本的暴怒老板，穿过九座城市的屋顶。跑丢公文包、跑掉皮鞋、脱到只剩白背心，也要准点逃离。

一款基于 **Swift + SpriteKit + SwiftUI** 的 iOS 17+ 横屏单手像素风无尽跑酷游戏（仓库名 `Verge`，Bundle ID `net.hyperpurity.offtheclock`）。当前版本 0.0.4（build 50），在 TestFlight 内测，尚未提交 App Store 正式审核。单机运行，无自建账号、无自建服务器。游戏本身离线可玩，进度只存在本机；玩家可选择登录 Game Center，登录后每局的逃离距离会以玩家的 Game Center 身份提交到 Apple 的两个排行榜（无尽为历史总榜，每日榜每天 00:00 UTC 重置）。不登录或离线时不提交任何数据。

桌面名称跟随系统语言，并保持短名以免主屏幕截断：简体中文「准点下班」、日本語「定時退社」、한국어「정시 퇴근」、English「Off The Clock」、Français「Fin de service」、Español「Fin de jornada」。游戏内标题带上逃离：准点下班：逃离、定時退社：脱出、정시 퇴근: 탈출、OFF THE CLOCK: ESCAPE、FIN DE SERVICE : ÉVASION、FIN DE JORNADA: ESCAPE。其他语言显示英文名。繁体中文设备使用简体中文文案。App Store 主名称是 Off The Clock: Escape。

---

## 游戏背景 / Story

主角是一位穿着**卡其风衣、西装皮鞋、拎着棕色公文包**的中年上班族。他终于忍无可忍，一脚推开办公室大门开始逃亡。背后是咆哮着疯狂甩出笔记本电脑的**巨型暴怒老板**，前方是办公桌、电脑、转椅、低垂荧光灯管，以及从天而降的「驳回」巨型印章。跑出写字楼后，路线穿过城市的街区、天桥、电车和江边。

跑得越远，他越狼狈——也越自由：

| 阶段 | 外观变化 | 触发 | 演出 |
|---|---|---|---|
| **0** | 卡其风衣 + 西装 + 皮鞋 + 公文包 | 开局 | 推开办公室大门，飘出一叠白纸 |
| **1** | 没了公文包 | ≥80m（或 ≥45m 跳跃/绊倒/冲刺） | 公文包甩飞 + 5 张文件漫天飘散 |
| **2** | 西装风衣还在，**光脚跑** | ≥220m（或 ≥180m） | 一双皮鞋向反方向弹出 |
| **3** | **脱掉风衣**，白衬衫 + 短领带 | ≥400m（或 ≥360m） | 风衣甩飞在身后 |
| **4** | 只剩**白色罗纹背心** + 光脚 + 飞汗 | ≥620m（或 ≥580m） | 衬衫和领带一起飞走 |

---

## 操作 / Controls

纯手势，无屏幕按钮：

- **轻触 / 长按**：跳跃。按住越久跳得越高，空中再点二段跳。落地后约 90ms 的判定窗口避免滑动被误认为起跳。滑铲中只要头顶站得起来，点一下就会跳起；头顶有遮挡时这一跳不会发生。
- **下滑**：地面滑铲（钻过低垂荧光灯管），空中速降。手指停在起点下方可延长滑铲。飞行撞上高墙时，松开手指可以沿墙面往下降，不会被往前的速度顶死在墙上。
- **右滑**：蓄力 ≥ **50%** 时冲刺，无敌并撞碎普通障碍，冲刺期间不会坠落。

开局有手势动画教学，顶部 HUD 显示蓄力环和百分比。模拟器 / iPad 键盘：`Space / W / ↑` 跳跃，`S / ↓` 滑铲 / 速降，`Shift / D / →` 冲刺，`T` 切换天气，`P / Esc` 暂停，`R` 重开。

---

## 玩法 / Gameplay

### 模式

- **无尽**：完整玩法。失误后，尚未生成的路段会放缓节奏。
- **每日**：按日期生成地图，记录当日最佳。保留旧版规则：没有下方的无尽专属互动，也不按个人失误调整难度。

### 九座城市

每座城市有自己的地形节奏、4 个约 400m 的街区，以及一个限时能力道具（只在无尽模式出现）。

| 城市 | 节奏 | 街区 | 能力道具 |
|---|---|---|---|
| 纽约 | 高空广告牌 | 格林威治红砖 · 布鲁克林大桥 · 时代广场 · 曼哈顿尖塔 | 变大，撞碎普通低障 |
| 洛杉矶 | 快节奏吊车 | 好莱坞影棚 · 405 高速公路 · 日落大道 · 圣莫尼卡海岸 | 慢动作 |
| 旧金山 | 高差大长坡 | 彩绘女士街 · 鲍威尔街缆车线 · 金门大桥 · 旧金山湾 | 弹簧鞋，落地弹起 |
| 东京 | 霓虹电车 | 涩谷十字路口 · 首都高速 · 山手线高架 · 东京塔 | 缩小，钻过所有横梁 |
| 伦敦 | 绵密缓落 | 维多利亚砖巷 · 牛津街 · 伦敦地铁高架 · 大本钟 | 雨伞滑翔 |
| 巴塞罗那 | 短屋顶节奏 | 哥特老城区 · 对角线大道 · 马赛克步道 · 地中海滨 | 三段跳 |
| 北京 | 经典早高峰 | 北京胡同 · 北京二环路 · 国贸 CBD · 长安街 | 公文包挡住一次绊倒或撞墙 |
| 上海 | 高密连廊 | 石库门里弄 · 延安高架 · 陆家嘴霓虹 · 外滩 | 磁铁，吸附附近工资 |
| 曼谷 | 密集横梁 | 素坤逸路 · BTS 轻轨高架 · 霓虹夜市 · 湄南河畔 | 加速，起跳弧线不变 |

纽约免费。其余 8 座城市用一个非消耗型内购「城市包」（`net.hyperpurity.offtheclock.cities.pack`，StoreKit 2）解锁。等级不限制城市。是否已购买只看 StoreKit 的购买记录，不在本机另存标记。主菜单点锁定的城市会打开购买页，页面上有「恢复购买」。本地测试用 `Verge.storekit`，它挂在 scheme 的 Run 上，不打进 App 包；要从 Xcode 启动才会生效。

### 五种天气

晴天（能量恢复 +25%）· 白天（基准）· 晚上（更快，卡点有节奏加成）· 雨（重力略低，有阵风，工资 ×1.15）· 雪（下落更慢，工资 ×1.20）。每座城市有默认推荐天气。

### 无尽模式的互动

主路只用跳跃和滑铲就能走完。奖励路线可以放弃，错过不罚：

- 上下分层路线：跳上金边上层拿工资，或留在下层按原节奏通过。
- 驳回章：落下前有警示灯和折线预告；抬起后湿墨区可滑过回能。
- 鸽群引路、遮阳棚借力弹跳、吊车滑轨蓄能、玻璃天窗、可冲破的隔断。
- 冲刺撞碎障碍部分返能；抓准时机右滑，把老板丢来的东西打回去。
- 追逐老板、办公室会议、末班车，以及三段两步式职场小剧情：找回文件、代打卡、赶末班车。
- 塌楼靠近时下沉，三种塌法各有不同的支撑时间。

### 局外成长与分享

- 等级职称：`实习生` → `专员` → `主管` → `经理` → `摸鱼宗师`。任务系统记录卡点边缘起跳、滑过灯管、冲刺撞飞办公桌、累计距离等目标。
- 5 种冲刺尾迹：`下班残影`、`PPT 幻彩`、`Excel 荧光线`、`咖啡热气`、`消息电弧`。
- 死亡后结算是一张「工资条」，显示逃离距离和本局工资，可分享到 X 或其他 App。每局自动录一段高光短片，可回放、保存到相册。录制失败不影响游戏。
- Game Center 排行榜（可选）：主菜单和工资条上的榜单按钮打开当前模式的排行榜。无尽模式提交到历史总榜，每日模式提交到每日榜（每天 00:00 UTC 重置，与每日地图同步）。只提交逃离距离（整数米）。本机最佳纪录仍以 `UserDefaults` 为准，不登录 Game Center 也能完整游玩。没有成就、好友或云存档。

---

## 资源与授权说明 / Assets

- `Assets/images/`：原创像素图（根目录 147 张，加上九座城市的 `city/<city>/` 素材共 296 张）。由 `scripts/generate_art.py`、`scripts/generate_powerups.py` 和 `scripts/generate_city_*.py` 确定性生成，随仓库提交并打入安装包。
- `Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`：原创像素风 App 图标，由 `scripts/generate_icon.swift` 生成。
- `Assets/sound/`：29 个 CC0 游戏音效。脚步、碎玻璃、撞击和塌落主要来自 Kenney Impact Sounds；跳跃用 phoenix1291 的「Sound effects Pack 2」，保留完整音高，不再压成低频闷响。其余提示音来自 rubberduck 的 CC0 包。已转成单声道 `.caf` 并随仓库提交。
- `Assets/music/`：RUOK 的 160BPM Electronic Loop、The Rush、Liquid Flame，均为 CC0。菜单和局内用同一段循环。正常速度下不经过变调处理；跑速起来后才加快，音高不变。文件缺失时回退到内置 `SynthAudioEngine`。
- 配乐与音效均为 CC0，可商用，署名不是必须。来源：[160BPM Electronic Loop](https://opengameart.org/content/160bpm-electronic-loop)、[The Rush](https://opengameart.org/content/the-rush)、[Liquid Flame](https://opengameart.org/content/liquid-flame)、[Impact Sounds](https://kenney.nl/assets/impact-sounds)、[100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx)、[100 CC0 SFX #2](https://opengameart.org/content/100-cc0-sfx-2)、[Sound effects Pack 2](https://opengameart.org/content/sound-effects-pack-2)。`scripts/generate_audio.py` 仍可合成备用音效，但当前安装包不用它。
- `BundleAssets/` 仍是本地忽略目录，不提交。

---

## 目录结构 / Architecture

```text
verge/
├── project.yml                  # XcodeGen 工程定义 (iOS 17+, 横屏)
├── Verge.entitlements           # Game Center 权限，由 project.yml 生成
├── Assets/images/               # 原创像素图，含 city/<city>/ 城市素材
├── Assets/sound/                # CC0 游戏音效（.caf）
├── Assets/music/                # CC0 循环配乐（.m4a）
├── scripts/                     # 美术/图标生成、资源审计、模拟器构建与截屏
├── Sources/
│   ├── Core/                    # 配置、状态、L10n、天气、城市与街区、任务、里程碑、手势、资源、音频、高光录制、Game Center
│   ├── Gameplay/                # 角色物理、关卡生成、节奏导演、分层路线、城市事件、老板、能力道具
│   ├── Atmosphere/              # 视差背景与天气粒子
│   ├── UI/                      # 主菜单、HUD、工资条结算、手势提示
│   └── Game/                    # App 入口、GameScene、镜头、高光导演
├── Tests/                       # 单元与回放测试（491 个用例）
└── .github/workflows/ci.yml     # 推送到 main 或提 PR 时跑模拟器测试
```

---

## 构建与测试 / Build & Run

环境要求：Xcode 17+、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。重新生成图片需要 Python 3 + Pillow；重新生成音频还需要 numpy、scipy、`afconvert` 和 `ffmpeg`。

```bash
# 校验资源与媒体守卫
scripts/check_assets.sh --guard

# 生成 Xcode 工程并运行测试
xcodegen generate
xcodebuild -project Verge.xcodeproj \
  -scheme Verge \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  test

# 构建、安装、启动并截屏到 /tmp/verge-verify/
scripts/verify_build.sh --shots 4
```
