# Off The Clock: Escape — App Store Connect 上线文案与配置手册（v0.0.4）

> 本文档整理了 App Store Connect 上线所需的全部可复制粘贴文案、内购配置、Game Center 排行榜配置、隐私声明与审核备注，覆盖 **6 种支持语言**（English、简体中文、日本語、한국어、Français、Español）。
>
> - **Bundle ID**: `net.hyperpurity.offtheclock`
> - **版本号**: `0.0.4`（请确认上传的 Build 号高于 App Store Connect 中已有最新 Build）
> - **分类**: Games → Action / Arcade
> - **设备支持**: 当前 `project.yml` 为 `TARGETED_DEVICE_FAMILY: "1,2"`（iPhone + iPad 通用，**必须上传 iPhone 6.9" 与 iPad 13" 截图**，均已生成在 `release/0.0.4/screenshots/` 下）。若后续只想上架 iPhone，可改为 `"1"`。
> - **价格**: 免费下载 + 单个非消耗型内购「城市包」解锁其余 8 座城市

---

## 1. 基础信息与审核配置（App Store Connect 通用）

| 项目 | 填写建议 |
|---|---|
| Primary Language | English (U.S.) |
| Primary Category | Games → Action |
| Secondary Category | Games → Arcade |
| Export Compliance | `ITSAppUsesNonExemptEncryption = NO`（已在 Info.plist 声明，无非豁免加密） |
| Content Rights | 不含第三方受版权保护素材（美术原创，音频为 CC0） |
| Age Rating | 4+（或勾选极少量卡通/幻想轻度冲突 -> 9+；无赌博、无真实暴力、无广告、无用户生成内容、无聊天） |
| App Privacy | **Data Not Collected**（无自建服务器、无追踪、无广告 SDK；本地进度仅存 `UserDefaults`；Game Center 为可选系统能力） |
| Photos Permission | 仅 `NSPhotoLibraryAddUsageDescription`（保存精彩高光短片到相册，只写不读） |
| App Review Sign-in | 无需登录即可完整游玩（纽约免费开放） |

### App Review Notes（可直接粘贴给苹果审核）
```text
Off The Clock: Escape is an offline-playable single-player endless rooftop runner. No account, login, or server is required.

Controls (gesture-only, no on-screen buttons):
- Tap / hold anywhere: Jump (tap again mid-air for double jump)
- Swipe down: Slide under low beams (fast-fall in mid-air)
- Swipe right (energy >= 50%): Surge Dash (smashes normal obstacles)
- Swipe up (energy = 100%): Take flight

In-App Purchase (Non-Consumable):
- Product ID: net.hyperpurity.offtheclock.cities.pack ("City Pack")
- New York is completely free. Tapping any locked city on the title screen opens the paywall showing all 8 unlockable cities, the localized App Store price, Buy button, and Restore Purchase button.
- Unlock status is verified strictly via StoreKit 2 Transaction.currentEntitlements.

Game Center (Optional):
- Only two leaderboards are used (no achievements, friends, or cloud saves):
  1. net.hyperpurity.offtheclock.endless.distance (Classic, All-time, meters)
  2. net.hyperpurity.offtheclock.daily.distance (Recurring, resets daily at 00:00 UTC, meters)
- The game is fully playable while signed out of Game Center or offline.

Photos Permission:
- Add-only Photos access is requested only when the player taps Save on the optional post-run highlight clip.
```

---

## 2. 内购商品配置（In-App Purchase）

- **Type**: Non-Consumable
- **Reference Name**: `City Pack`
- **Product ID**: `net.hyperpurity.offtheclock.cities.pack`
- **Reference Price**: `$2.99`（Tier 3）
- **Review Screenshot**: `release/0.0.4/iap/city-pack-review-iphone-2868x1320.png`
- **Promotional Image**: `release/0.0.4/iap/city-pack-promo-1024x1024.png`

| 语言 | Display Name | Description |
|---|---|---|
| English (en-US) | `City Pack` | Unlock Los Angeles, San Francisco, Tokyo, London, Barcelona, Beijing, Shanghai, and Bangkok. New York stays free. |
| 简体中文 (zh-Hans) | `城市包` | 解锁洛杉矶、旧金山、东京、伦敦、巴塞罗那、北京、上海和曼谷。纽约免费。 |
| 日本語 (ja) | `都市パック` | ロサンゼルス、サンフランシスコ、東京、ロンドン、バルセロナ、北京、上海、バンコクをアンロック。ニューヨークは無料です。 |
| 한국어 (ko) | `도시 팩` | 로스앤젤레스, 샌프란시스코, 도쿄, 런던, 바르셀로나, 베이징, 상하이, 방콕을 잠금 해제합니다. 뉴욕은 무료입니다. |
| Français (fr-FR) | `Pack de villes` | Débloquez Los Angeles, San Francisco, Tokyo, Londres, Barcelone, Pékin, Shanghai et Bangkok. New York reste gratuite. |
| Español (es-ES) | `Pack de ciudades` | Desbloquea Los Ángeles, San Francisco, Tokio, Londres, Barcelona, Pekín, Shanghái y Bangkok. Nueva York sigue siendo gratis. |

---

## 3. Game Center 排行榜配置

| Leaderboard ID | 类型 | 重置时间 | 分数格式 | 排序 | 图标 |
|---|---|---|---|---|---|
| `net.hyperpurity.offtheclock.endless.distance` | Classic | Never | Integer (meters, suffix `m`) | High to Low | `release/0.0.4/game-center/leaderboard-endless-1024x1024.png` |
| `net.hyperpurity.offtheclock.daily.distance` | Recurring | Daily **00:00 UTC** | Integer (meters, suffix `m`) | High to Low | `release/0.0.4/game-center/leaderboard-daily-1024x1024.png` |

**本地化名称**：
- **Endless Distance**:
  - EN: `Endless Distance` · ZH: `无尽逃离距离` · JA: `エンドレス距離` · KO: `무한 탈출 거리` · FR: `Distance infinie` · ES: `Distancia infinita`
- **Daily Distance**:
  - EN: `Daily Distance` · ZH: `每日逃离距离` · JA: `デイリー距離` · KO: `일일 탈출 거리` · FR: `Distance du jour` · ES: `Distancia diaria`

---

## 4. 各语言 App Store 产品页文案

### English (`en-US`) — 必选主语言

- **App Name** (≤30 chars): `Off The Clock: Escape`
- **Subtitle** (≤30 chars): `No Overtime Rooftop Runner`
- **Promotional Text** (≤170 chars):
  `It's 9:55 PM. Kick open the office door, dodge the angry boss's flying laptops, and sprint across 9 pixel-art cities. One thumb, pure chaos, zero overtime.`
- **Keywords** (≤100 chars):
  `runner,pixel,parkour,endless,rooftop,office,salaryman,arcade,one-hand,retro,reflex,city,escape`
- **What's New (0.0.4)**:
  `Refreshed pixel-art icon, richer missions & career achievements, new salary cosmetic shop (trails, auras & tints), upgraded City Pack showcase, and synthwave BGM tracks.`
- **Description**:
```text
No overtime today.

It is 9:55 PM. You have had enough. Kick open the office door, outrun an enraged boss hurling laptops behind you, and leap across the rooftops of nine iconic cities in this fast, comedic, one-thumb pixel-art endless runner.

The farther you escape, the messier — and freer — you get:
• Lose your briefcase in a burst of fluttering office memos.
• Kick off your dress shoes and bolt barefoot.
• Ditch your trench coat across the skyline.
• Sprint to freedom in just a white tank top.

PURE GESTURE CONTROLS
• Tap / Hold: Variable-height jump (tap again mid-air to double jump)
• Swipe Down: Slide under ceiling lights & beams (fast-fall in mid-air)
• Swipe Right (50%+ energy): Surge Dash through obstacles
• Swipe Up (100% energy): Take flight above the skyline

NINE CITIES & FIVE WEATHERS
New York is completely free, complete with rooftops, collapsing floors, billboards, and giant REJECT stamps. Unlock 8 more handcrafted cities with a single one-time City Pack purchase — Los Angeles, San Francisco, Tokyo, London, Barcelona, Beijing, Shanghai, and Bangkok — each featuring unique districts, pacing, and a signature temporary ability (giant mode, shrink, slow-mo, spring shoes, umbrella glide, triple jump, briefcase guard, coin magnet, and rush).

Play across Sunny, Day, Night, Rain, and Snow — every weather tweaks gravity, speed, wind gusts, energy recovery, and salary bonuses.

ENDLESS, DAILY & GAME CENTER
• Endless Mode: Adaptive pacing, split routes, crane charge rails, pigeon guides, boss parries, and workplace mini-stories.
• Daily Mode: One shared seeded map every day (00:00 UTC), synced with the Daily Game Center Leaderboard.
• Payslip & Highlights: Earn virtual salary every run, unlock trail skins, auras, and coat tints in the in-game shop, complete career achievements, replay auto-captured highlight clips, and share your escape.

No ads. No subscriptions. No account required. Fully playable offline.
```

---

### 简体中文 (`zh-Hans`)

- **App Name**: `准点下班：逃离`
- **Subtitle**: `今天坚决不加班的像素跑酷`
- **Promotional Text**:
  `晚上 9:55，推开办公室大门，甩开甩笔记本的暴怒老板！单手手势穿越九座像素城市屋顶，跑丢公文包、跑掉皮鞋，也要准点逃离！`
- **Keywords**:
  `跑酷,像素,上班族,解压,准点下班,单手,无尽,横版,街机,摸鱼,城市,挑战,复古`
- **What's New (0.0.4)**:
  `回归复古像素风主图标，升级任务与职场成就领奖体验、新增薪资外观商店（尾迹/光环/色调）与城市包展示页，并更新 Synthwave 配乐。`
- **Description**:
```text
今天坚决不加班。

晚上 9:55，你终于忍无可忍。一脚推开办公室大门，甩开在背后咆哮着疯狂丢笔记本电脑的暴怒老板，穿过九座城市的像素屋顶！

跑得越远，越狼狈——也越自由：
• 公文包甩飞，白纸漫天飘散
• 跑掉皮鞋，光脚狂奔
• 甩掉风衣，彻底放飞
• 最后只剩一件白背心冲向自由

纯粹手势操作（无屏幕按键）
• 轻触 / 长按：可变高度跳跃（空中再点二段跳）
• 下滑：地面滑铲钻横梁，空中速降
• 右滑（蓄力 ≥50%）：能量冲刺，无敌撞碎普通障碍
• 上滑（蓄力 100%）：满格起飞逃班

九座城市 × 五种天气
纽约免费开放，其余 8 座城市（洛杉矶、旧金山、东京、伦敦、巴塞罗那、北京、上海、曼谷）可通过一次买断「城市包」永久解锁。每座城市拥有 4 个特色街区、专属节奏与限时能力道具（巨人、缩小、慢动作、弹簧鞋、雨伞滑翔、三连跳、公文包护盾、吸金磁铁、极速冲刺）。

晴天、白天、晚上、雨、雪五种天气不仅改变画面氛围，还会实时影响重力、阵风、充能与薪水倍率。

无尽、每日与排行榜
• 无尽模式：上下分层奖励路线、驳回章湿墨回能、鸽群引路、吊车滑轨、boss 反击与职场小剧情。
• 每日模式：每日 00:00 UTC 刷新同一张随机地图，同步 Game Center 每日榜。
• 工资条与高光录像：每局结算挣取游戏内虚拟薪水，可在外观商店兑换尾迹、光环与色调；自动录制精彩短片，一键分享至 X 或其他应用。

无广告、无订阅、无需注册账号，完全支持离线游玩。
```

---

### 日本語 (`ja`)

- **App Name**: `定時退社：脱出`
- **Subtitle**: `残業ゼロのドット絵ランゲーム`
- **Promotional Text**:
  `21時55分、オフィスの扉を蹴破れ！怒る部長のノートPCをかわしながら、9つの都市の屋上を駆け抜ける片手操作ドット絵ランアクション。`
- **Keywords**:
  `ランゲーム,ドット絵,アクション,片手,エンドレス,会社員,脱出,レトロ,アーケード,スコア,ランキング,都市`
- **What's New (0.0.4)**:
  `ドット絵アプリアイコンに刷新、ミッション＆実績の報酬導線を強化、給料で交換できるコスメショップとシンセウェーブBGMをアップデート。`
- **Description**:
```text
今日は絶対に残業しない。

夜9時55分、限界を迎えたあなたはオフィスの扉を蹴破って飛び出した。背後からノートPCを投げつけてくる部長を振り切り、世界9都市のドット絵の屋上を駆け抜けろ！

走れば走るほどボロボロ、でも自由：
• カバンが吹き飛び、書類が舞う
• 革靴が脱げ、裸足で疾走
• コートを脱ぎ捨てて突き進む
• 最後は白いランニングシャツ1枚に！

シンプルな片手ジェスチャー
• タップ／長押し：ジャンプ（空中で二段ジャンプ）
• 下スワイプ：スライディング／急降下
• 右スワイプ（50%以上）：障害物を吹き飛ばすダッシュ
• 上スワイプ（100%）：空へ飛び立つ飛行脱出

9都市 × 5つの天気
ニューヨークは完全無料。1回購入の「都市パック」でロサンゼルス、サンフランシスコ、東京、ロンドン、バルセロナ、北京、上海、バンコクの8都市が永久アンロックされます。各都市には4つの街区と専用の期間限定能力が登場。

エンドレス・デイリー・Game Center対応。広告なし、サブスクなし、オフラインでも快適にプレイ可能。
```

---

### 한국어 (`ko`)

- **App Name**: `정시 퇴근: 탈출`
- **Subtitle**: `야근 탈출 픽셀 아트 러너`
- **Promotional Text**:
  `밤 9시 55분, 회사 문을 박차고 탈출하세요! 노트북을 던지는 부장을 피해 9개 도시의 옥상을 달리는 한 손 제스처 픽셀 러닝 게임.`
- **Keywords**:
  `러닝,픽셀,아케이드,한손,무한,회사원,퇴근,탈출,레트로,점프,랭킹,도시,액션`
- **What's New (0.0.4)**:
  `픽셀 아트 앱 아이콘 리뉴얼, 미션·업적 보상 표시 개선, 급여로 구매하는 꾸미기 상점 및 신스웨이브 BGM 업데이트.`
- **Description**:
```text
오늘은 절대 야근 안 해.

밤 9시 55분, 더 이상 참을 수 없다! 사무실 문을 발로 차고 뛰쳐나가 노트북을 집어던지는 부장을 따돌리며 세계 9개 도시의 픽셀 옥상을 질주하세요.

멀리 달릴수록 엉망이 되지만 그만큼 자유로워집니다:
• 서류가방이 날아가고 문서가 흩날림
• 구두가 벗겨지며 맨발 질주
• 코트까지 벗어 던지는 해방감
• 마지막엔 흰 러닝셔츠 한 장으로 탈출!

직관적인 한 손 제스처
• 탭 / 길게 누르기: 점프 (공중 탭 이단 점프)
• 아래로 스와이프: 슬라이딩 / 급강하
• 오른쪽 스와이프 (에너지 50%↑): 장애물 파괴 대시
• 위로 스와이프 (에너지 100%): 비행 탈출

9개 도시 × 5가지 날씨
뉴욕은 무료로 제공되며, '도시 팩' 1회 구매로 LA, 샌프란시스코, 도쿄, 런던, 바르셀로나, 베이징, 상하이, 방콕을 영구 잠금 해제할 수 있습니다.

광고 없음, 구독 없음, 회원가입 없음. 오프라인에서도 완전 플레이 가능하며 Game Center 리더보드를 지원합니다.
```

---

### Français (`fr-FR`)

- **App Name**: `Fin de service : Évasion`
- **Subtitle**: `Course sur les toits en pixels`
- **Promotional Text**:
  `21 h 55. Claquez la porte du bureau, esquivez les ordinateurs du patron et sprintez sur les toits de 9 villes en pixel art !`
- **Keywords**:
  `course,pixel,arcade,toits,bureau,infini,rétro,saut,réflexe,évasion,classement,ville`
- **What's New (0.0.4)**:
  `Nouvelle icône pixel art, missions et succès améliorés, boutique cosmétique (traînées, auras, teintes) et bande-son synthwave.`
- **Description**:
```text
Pas d'heures sup' aujourd'hui.

Il est 21 h 55. Vous craquez enfin. Poussez la porte du bureau, semez votre patron furieux qui lance des ordinateurs portables et traversez les toits de neuf villes emblématiques dans un jeu de course sans fin en pixel art.

• Touchez / maintenez : saut variable (double saut en l'air)
• Glissez vers le bas : glissade au sol, chute rapide en l'air
• Glissez à droite (énergie ≥ 50 %) : sprint destructeur
• Glissez vers le haut (100 %) : envol au-dessus de la ville

New York est gratuite. Débloquez 8 villes supplémentaires (Los Angeles, San Francisco, Tokyo, Londres, Barcelone, Pékin, Shanghai et Bangkok) avec le Pack de villes en un seul achat unique.

Mode Infini, défi Quotidien (00:00 UTC), classements Game Center, fiche de paie finale et clips des meilleurs moments. Sans pub, sans abonnement, jouable hors ligne.
```

---

### Español (`es-ES`)

- **App Name**: `Fin de jornada: Escape`
- **Subtitle**: `Corre por azoteas en píxeles`
- **Promotional Text**:
  `Son las 21:55. Sal corriendo de la oficina, esquiva los portátiles del jefe y cruza 9 ciudades pixel art con un solo dedo.`
- **Keywords**:
  `correr,pixel,arcade,azoteas,oficina,infinito,retro,salto,reflejos,escape,ciudad,ranking`
- **What's New (0.0.4)**:
  `Nuevo icono pixel art, misiones y logros mejorados, tienda de cosméticos (estelas, auras y tonos) y nueva banda sonora synthwave.`
- **Description**:
```text
Hoy no hay horas extra.

Son las 21:55 y ya no aguantas más. Abre la puerta de la oficina de una patada, deja atrás a un jefe furioso lanzando portátiles y salta por las azoteas de nueve ciudades icónicas en este endless runner pixel art lleno de humor.

• Toca / mantén: salto variable (doble salto en el aire)
• Desliza abajo: deslizamiento en suelo, caída rápida en el aire
• Desliza a la derecha (≥ 50 %): impulso que destroza obstáculos
• Desliza arriba (100 %): vuela sobre el horizonte

Nueva York es gratis. Desbloquea 8 ciudades más (Los Ángeles, San Francisco, Tokio, Londres, Barcelona, Pekín, Shanghái y Bangkok) con el Pack de ciudades en una sola compra única.

Modo Infinito, reto Diario (00:00 UTC), clasificaciones de Game Center, nómina final y repeticiones de tus mejores momentos. Sin anuncios, sin suscripciones y jugable sin conexión.
```
