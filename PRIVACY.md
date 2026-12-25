# Privacy Policy / 隐私政策 — Off The Clock: Escape (准点下班：逃离)

**Effective Date / 生效日期:** December 25, 2026  
**Bundle ID:** `net.hyperpurity.offtheclock`

---

## English

**Off The Clock: Escape** is a single-player, offline-playable game. We respect your privacy and do **not** collect, store, sell, or share any personal data.

### 1. Data Collection & Tracking
- **No developer servers:** The game has no custom backend, no accounts, no login system, and no third-party analytics or advertising SDKs.
- **No tracking:** `NSPrivacyTracking` is `false`. We do not track you across apps or websites.
- **Local storage only:** Your best scores, distance records, missions, achievements, settings, and in-game cosmetic items are stored locally on your device using `UserDefaults`. Uninstalling the app deletes this local data.

### 2. Optional Apple Services
- **Game Center (Optional):** If you choose to sign in to Game Center, the game submits only your integer escape distance (in meters) to Apple's Endless and Daily leaderboards. You can play completely offline or while signed out. Game Center data is handled directly by Apple under [Apple's Privacy Policy](https://www.apple.com/legal/privacy/).
- **In-App Purchases (StoreKit 2):** The optional one-time **City Pack** purchase (`net.hyperpurity.offtheclock.cities.pack`) is processed entirely by Apple's App Store. We never receive or store your payment information.

### 3. Photos Permission (Add-Only)
- Optional post-run highlight clips are recorded locally on your device and deleted automatically unless you choose to save them.
- The app requests **add-only** Photos access (`NSPhotoLibraryAddUsageDescription`) solely when you tap **Save** to export a clip to your Photos library. The app never reads or browses your existing photos.

### 4. Device APIs
In accordance with Apple's Required Reason API declarations (`PrivacyInfo.xcprivacy`), the app uses:
- **UserDefaults** (`CA92.1`): saving local game progress and preferences.
- **System Boot Time** (`35F9.1`): accurate frame timing and animation intervals.
- **Disk Space** (`E174.1`): checking free storage before starting optional highlight clip recording.

### 5. Children's Privacy
Because the game does not collect any personal information, we do not knowingly collect data from children or any other users.

### 6. Contact
If you have any questions about this Privacy Policy, please open an issue at:  
https://github.com/jeffwubj/verge/issues

---

## 简体中文

**《准点下班：逃离》（Off The Clock: Escape）** 是一款单机、支持离线游玩的跑酷游戏。我们尊重您的隐私，**不会**收集、存储、出售或共享任何个人数据。

### 1. 数据收集与追踪
- **无自建服务器：** 游戏没有自建后端、没有账号系统、没有广告，也不接入任何第三方统计或追踪 SDK。
- **无跨应用追踪：** `NSPrivacyTracking` 为 `false`。
- **仅本地存储：** 最高纪录、任务、成就、外观与设置均仅保存在您设备本地的 `UserDefaults` 中，卸载应用即会删除。

### 2. 可选的 Apple 服务
- **Game Center（可选）：** 仅在您主动登录 Game Center 后，游戏会将逃离距离（整数米）提交至 Apple 的无尽榜与每日榜。不登录或离线也可完整游玩。相关数据由 Apple 依照 [Apple 隐私政策](https://www.apple.com/legal/privacy/) 处理。
- **应用内购买（StoreKit 2）：** 可选的一次买断「城市包」（`net.hyperpurity.offtheclock.cities.pack`）完全由 Apple App Store 处理，我们不会接触或保存任何支付信息。

### 3. 相册权限（仅写入）
- 可选的精彩高光短片仅在设备本地录制，若未保存会自动删除。
- 仅当您点击「保存」时，应用才会请求**仅添加照片**权限（`NSPhotoLibraryAddUsageDescription`），绝不会读取您相册中的已有内容。

### 4. 系统 API 说明
- **UserDefaults**（`CA92.1`）：保存本地进度与设置。
- **System Boot Time**（`35F9.1`）：用于动画与帧间隔计时。
- **Disk Space**（`E174.1`）：在录制高光短片前检测剩余存储空间。

### 5. 联系方式
如对本隐私政策有任何疑问，请通过 GitHub Issues 联系我们：  
https://github.com/jeffwubj/verge/issues
