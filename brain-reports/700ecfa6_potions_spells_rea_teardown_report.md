# 《Potions & Spells: Witch Games》v0.10.0 深度逆向架构拆解报告（REA 证据驱动方法论）

> [!NOTE]
> **声明与分析边界**：本报告严格用于软件工程、Unity 移动游戏架构、商业化与 LiveOps 系统设计的学习交流。全程采用静态结构与元数据解析，**未执行任何动态 Hook、DRM/内购绕过或服务端探测**，并对配置文件中的疑似 API Key / ClientToken 进行了脱敏处理。

---

## 0. 执行摘要与 `morluto/rea` 工程适配说明

### 0.1 工具链路实况（透明披露）
- **目标工具 `morluto/rea`（Reverse Engineer Anything / `rea-agents`）获取受阻**：本次尝试通过 `npx rea-agents@latest` 与 `git clone https://github.com/morluto/rea.git` 拉取上游工具时，当前终端环境变量配置的本地代理 `http://127.0.0.1:7890` 返回 `HTTP/1.1 200 Connection established` 后在 TLS 握手阶段中断（`curl (35): schannel: failed to receive handshake, SSL/TLS connection failed`），导致无法在线下载 `rea-agents` 与上游反编译依赖（JADX / Apktool）。同时本机预装的同类 MCP 服务 `craft-anything`（v0.6.1）当前处于 `clean-room` 只读模式。
- **REA 方法论完整落地**：依据 `morluto/rea` 项目的核心 `SKILL.md` 规范——即**证据台账（Evidence Ledger）、观测与推断严格分离（Observation vs. Inference）、置信度评级（Confidence）、搜索边界与局限声明（Search Boundaries & Limitations）、遗留未知项（Remaining Unknowns）**——我们编写了 6 套可复现的本地二进制解析脚本（覆盖 ZIP/APK 字节完整性审计、Android Binary XML 解码、APK Signing Block 解析、DEX 字节码索引解析、Unity 6.3 IL2CPP Metadata **v39** 完整结构逆向、UnityFS LZ4 区块解压以及 ARM64 ELF64 符号/依赖解析），实现了对目标安装包从底层字节到顶层业务逻辑的**全栈静态拆解**。

### 0.2 目标包体核心画像一览

| 维度 | 观测值（已验证） | 证据 ID |
| :--- | :--- | :--- |
| **游戏名称 / 包名** | `Potions & Spells` / `com.rogueharbour.potionsandspells` | `E001`, `E003` |
| **研发/发行方标识** | `Rogue Harbour`（商店侧为 All Aces Games，自有中台名 **Armoury** / **RogueOps** / **RogueBackend**） | `E009`, `E011` |
| **版本与构建信息** | `versionName = 0.10.0`，`versionCode = 2032`，`minSdk = 32` (Android 12L)，`targetSdk = 36` (Android 16) | `E001`, `E003` |
| **安装包格式与体积** | XAPK v2（366.91 MB / 384,729,340 B）= `base.apk`（343.36 MB）+ `config.arm64_v8a.apk`（41.37 MB） | `E001`, `E002` |
| **游戏引擎与版本** | **Unity `6000.3.23f1`**（Unity 6.3），IL2CPP Metadata **v39**，URP 2D + GPU Driven + Burst | `E007`, `E008`, `E010` |
| **代码规模（托管层）** | `ScriptingAssemblies.json` 213 个引用；IL2CPP 实际编译保留 **167 个程序集**、**19,918 个类型**、**147,037 个方法**、**84,797 个字段**；其中工作室自有代码 **43 个 DLL / 3,024 个非编译器类**（`Assembly-CSharp.dll` 占 1,974 类 / 20,906 方法） | `E007`, `E010` |
| **原生层规模（ARM64）** | 23 个 `.so`（解压后 133.24 MB），核心为 `libil2cpp.so`（101.23 MB）与 `libunity.so`（22.58 MB） | `E014` |
| **DEX 层规模（Java/Kotlin）** | 13 个根 DEX + `assets/audience_network/classes.dex`（12 个完整可读，含 **64,506 类 / 660,119 方法**，绝大部分为广告聚合与第三方 SDK） | `E005` |
| **资源包架构** | 3 个内置场景（`Bootstrap` / `Main` / `Reset`）+ `data.unity3d`（解压后 652+ MB）+ **49 个独立 UnityFS AssetBundle**（80.79 MB，含 3,222 项清单资产） | `E008`, `E009`, `E013` |
| **核心玩法定位** | 2D 奇幻女巫模拟经营/放置（Idle Tycoon）+ 纸娃娃换装 + 房间家具装修 + 农场/宠物孵化 + 塔罗收集 + **6 款内置休闲小游戏** | `E011`, `E012`, `E013` |
| **关键异常发现** | `base.apk` 内部存在**两处总计 34.64 MB 的全零空洞**（疑似下载/传输分片未落盘），同时发布包残留多处 **Soft-Launch/开发态配置**（Unity Services `develop` 环境、AppLovin `verbose_logging=true`、`DebuggerUI`、`RemoteSaveSnapshotSystem` 等） | `E002`, `E007`, `E011` |

---

## 1. XAPK 封装结构与字节级完整性取证

### 1.1 分包结构与校验哈希（`E001`, `E002`）
XAPK v2 本质为标准 ZIP 容器，包含 3 个文件：

| 文件名 | 字节数 | 体积 | SHA-256（前 16 位） | CRC 完整性状态 |
| :--- | ---: | ---: | :--- | :--- |
| 原文件 `Potions+...+0.10.0_APKPure.xapk` | 384,729,340 | 366.91 MB | `38ce1154d7d33878...` | 内部 `base.apk` 校验失败 |
| `com.rogueharbour.potionsandspells.apk` (`base`) | 343,357,279 | 327.45 MiB | `c79211a6a3ac21f4...` | **2,154/2,158 项完整，4 项受损** |
| `config.arm64_v8a.apk` (`base__abi`) | 41,367,503 | 39.45 MiB | `bcd2419502c0d4bf...` | **25/25 项 100% 完整** |
| `manifest.json` | 4,087 | 4.0 KB | — | 100% 完整 |

> [!WARNING]
> **重要取证发现（`E002`，高置信度观测）**：对 `base.apk` 执行全文件 4 KB 滑动扫描发现**两处大面积 `0x00` 全零填充空洞**，总计 **34.64 MB**：
> 1. **空洞 #1**：`0x07a4e000 .. 0x08b6b000`（17,944,576 B = **17.11 MB**），命中 `assets/bin/Data/data.unity3d`（位于 `[0x009ee2a8 .. 0x0930745a]`）尾部区间。其头部 `UnityFS` 目录表、`globalgamemanagers`、`level0~2`、`sharedassets0~2` 均完整可读，仅影响 `resources.assets.resS` 尾部压缩流。
> 2. **空洞 #2**：`0x0f49b000 .. 0x10623000`（18,382,848 B = **17.53 MB**），命中 `classes10.dex` 尾部、整个 `classes11.dex` 以及 `classes12.dex` 大部分区域（两者的 ZIP Local File Header 均为全零 `0000...`）。
>
> **工程推断（中-高置信度）**：此特征高度吻合多线程下载器/微信文件传输预分配稀疏文件后两个 ~17–18 MB 分片未完成写入。由于 `global-metadata.dat`、`libil2cpp.so`、`AndroidManifest.xml`、`resources.arsc`、全部 49 个 `AssetBundle` 与 23 个 `.so` 库均 **100% 完整无损**，本包体仍足以完成极高精度的架构与逻辑拆解，但若将该 `.xapk` 直接安装至真机，运行时读取 `classes11/12.dex` 或尾部资源流大概率会触发 `VerifyError` / 资源加载崩溃。

### 1.2 APK 签名机制（`E004`）
- `META-INF/` 下无传统 v1 JAR 签名文件（`.RSA/.SF` 列表为空），符合 `minSdk = 32` 仅启用现代签名方案的 Google Play 规范。
- `base.apk` 与 `arm64.apk` 均包含完整的 `APK Sig Block 42`（12,280 B）：
  - `0x7109871a`：**APK Signature Scheme v2**
  - `0xf05368c0`：**APK Signature Scheme v3**（证书主题含 `Google Inc. / Android` —— 为 Google Play App Signing 托管签名，并附带 `stamp-cert-sha256`、`com.android.stamp.source = https://play.google.com/store`、`com.android.stamp.type = STAMP_TYPE_DISTRIBUTION_APK`）
  - `0x6dff800d`：Google Play Source Stamp v2 块
  - `0x2146444e`：Google Play Frosting / 元数据块（仅 `base.apk`）
  - `0x42726577`：4 KB 对齐填充块（Verity Padding）

---

## 2. 系统总体架构全景图

基于 IL2CPP v39 元数据、AndroidManifest、DEX 包树、AssetBundle 清单与原生 ELF 依赖的交叉验证，整套系统的分层架构如下：

```mermaid
flowchart TD
    subgraph AndroidLayer["Android Native & DEX 层 (SDK 32-36)"]
        App["SafeDKApplication (AppLovin 广告质检外壳)"]
        Act["UnityPlayerActivity (主入口)"]
        AdSDK["12+ 广告聚合 SDK (MAX / AdMob / Meta / Pangle / Mintegral / IronSource / Moloco / BidMachine / Bigo / InMobi / Vungle / Fyber)"]
        PlatformSDK["平台服务 (Play Billing 8.0 / Play Games v2 / Firebase 23.0 / Singular 12.11 / Facebook / Helpshift)"]
    end

    subgraph NativeLayer["ARM64 Native 层 (config.arm64_v8a.apk / 133 MB)"]
        Unity["libunity.so (Unity 6000.3.23f1) + libswappywrapper.so"]
        IL2CPP["libil2cpp.so (101.23 MB) + global-metadata.dat (v39 / 15.46 MB)"]
        Burst["lib_burst_generated.so (URP GPUDriven / 2D Animation Burst)"]
        NativeBridge["libFirebaseCppApp-13_8_0.so / libunitycoherencenative.so (Unity Ads VM) / libpglarmor.so (Pangle)"]
    end

    subgraph ArmouryLayer["Rogue Harbour 自研通用中台 (Armoury.* / 42 DLLs)"]
        SaveCloud["Armoury.Saving 管线 + Armoury.Cloud (PlayFab) + Armoury.Aws (S3) + RemoteSaveSnapshots"]
        LiveOps["Armoury.RogueOps (AWS DynamoDB 指标同步 + 事件触发 Campaign) + CrontabParser + GameClock"]
        Monetize["Armoury.Economy + RFM 鲸鱼分层 + Armoury.Offers (XML 工厂/级联) + Armoury.Gachapon (保底/去重) + UserPrivilege"]
        ContentEngine["Armoury.Sideloading (S3 热更) + Armoury.Guidance + Armoury.Storyboard + Armoury.Goals + Armoury.Paperdoll"]
        Telemetry["Armoury.Analytics + RogueHarbourPublisherAnalytics + Singular + UnityAnalytics + GDPR"]
    end

    subgraph GameLayer["《Potions & Spells》业务层 (Assembly-CSharp 1,974类 + CaravanShopRotation)"]
        CoreLoop["核心经营循环 (IngredientShelf -> ProductGenerator/Cauldron -> Recipe -> SpecialOrder -> Cash/XP)"]
        MetaLoop["中长线养成 (Witches 人才/Spine染色 + 家具房间装修 + 农场/CraftingSkills + Hatchery 宠物蛋 + Tarot 22张牌)"]
        MiniGames["6 款内置小游戏 (WaterSort / MergeDice / ConnectCrystal / Memory / Plinko / Bakery Scrub)"]
        LiveContent["49 个 AssetBundle (11 个 LTE 限时活动 + 12 星座 Season Pass + 15 套时装主题)"]
    end

    App --> Act --> Unity --> IL2CPP
    IL2CPP --> ArmouryLayer --> GameLayer
    Unity --> Burst
    Act --> AdSDK
    Act --> PlatformSDK
    AdSDK --> NativeBridge
    PlatformSDK --> NativeBridge
    LiveOps --> Monetize
    ContentEngine --> LiveContent
```

---

## 3. Android 宿主层、权限与第三方 SDK 矩阵

### 3.1 `AndroidManifest.xml` 关键解剖（`E003`）
完整反编译 `base/AndroidManifest.xml`（72,124 B）得到组件分布：**101 个 Activity、16 个 Service、16 个 BroadcastReceiver、15 个 ContentProvider、31 项 `<meta-data>`、18 项权限、36 项 `<queries>`**。

- **Application 外壳**：`android:name="com.safedk.android.SafeDKApplication"` —— 接入了 **AppLovin SafeDK（Ad Quality）** 字节码插桩，用于在运行时监控第三方广告素材质量与崩溃归因。
- **主入口**：`com.unity3d.player.UnityPlayerActivity`（`exported=true`，全屏渲染，支持刘海屏 `notch.config=portrait|landscape`，`unity.render-outside-safearea=true`）。
- **隐私与权限边界（18 项）**：
  - 基础网络与硬件：`INTERNET`、`ACCESS_NETWORK_STATE`、`ACCESS_WIFI_STATE`、`VIBRATE`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`POST_NOTIFICATIONS`。
  - 商店与内购：`com.android.vending.BILLING`（Google Play Billing 8.0.0）、`com.android.vending.CHECK_LICENSE`。
  - 广告与 Privacy Sandbox：`AD_ID`、`ACCESS_ADSERVICES_TOPICS`、`ACCESS_ADSERVICES_ATTRIBUTION`、`ACCESS_ADSERVICES_AD_ID`、`ACCESS_ADSERVICES_CUSTOM_AUDIENCE`、`com.amazon.privacypass.ATTEST`（配套 `res/xml/ad_services_config.xml` 对所有 SDK 开放了 `allowAllToAccess="true"`）。
  - 归因安装来源：`BIND_GET_INSTALL_REFERRER_SERVICE`、`com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE`。
  - **正向观察**：未申请定位（`ACCESS_FINE_LOCATION`）、通讯录、相机、麦克风、外部存储读写等高敏感权限。
- **值得关注的配置与工程痕迹**：
  - `applovin.sdk.verbose_logging = true`：生产包开启了 AppLovin 详细日志。
  - `android:extractNativeLibs = true`：原生库会在安装时解压到文件系统（而非 mmap 直读）。
  - `com.facebook.FacebookContentProvider`（`exported=true`）与 `com.adjust.sdk.AdjustReferrerReceiver`（`exported=true`，残留 Adjust 的 `INSTALL_REFERRER` 接收器，尽管主力归因已使用 Singular 12.11.0，在 `GameAnalyticsObserverManager` 中也可见 `OnGameLoaded_Adjust` 历史钩子）。

### 3.2 第三方 SDK 全量清单（交叉验证 DEX + `.properties` + `META-INF` + Native `.so`）（`E003`, `E005`, `E006`, `E014`）

在 12 个完整 DEX（总计 **64,506 类 / 660,119 方法**）中，绝大多数类体积来自重度混合变现（Hybrid-Casual）广告聚合矩阵：

| 类别 | SDK / 组件 | 已验证版本 / 标识 | 规模（DEX 类数 / 原生库） |
| :--- | :--- | :--- | :--- |
| **广告聚合与质检** | AppLovin MAX + SafeDK | `MaxSdk.Scripts.dll` + `SafeDKApplication` | `com.applovin.*` (~1,650 类) + `com.safedk` (283 类) + `libapplovin-native-crash-reporter.so` (0.80 MB) |
| **广告变现网络 (12+)** | Google AdMob / GMA + UMP | `play-services-ads 25.5.0`, `ump 4.0.0` | `com.google.android.*` (10,842 类含 GMS) |
| | Meta Audience Network | 动态加载 `assets/audience_network/classes.dex` (5.20 MB) | `com.facebook.ads` (3,715 类) + `Armoury.FacebookAudienceNetwork.dll` |
| | Mintegral (MBridge) | `com.mbridge.msdk` | 2,895 类 + `assets/mbridge_download_dialog_view.xml` |
| | ByteDance Pangle | `pangle 8.3.0.4` | `com.bytedance.sdk` (2,628 类) + `libtt_ugen_layout.so` / `libpglarmor.so` / `libnms.so` / `libapminsight*.so` |
| | Moloco Ads | `com.moloco.sdk` + `mraid.js` | 2,584 类 + Jetpack Compose / Ktor 依赖 |
| | BidMachine (ExploreStack) | `gam 3.8.0.3`, `gam_dynamic 3.8.0.0` | `io.bidmachine.*` (~4,500+ 类含内置 `media3` + `explorestack.protobuf`) |
| | Bigo Ads | `sg.bigo.ads` | 1,728 类 + `assets/template/*` (6 套视频/试玩模板) |
| | InMobi | `com.inmobi.media` | 1,495 类 |
| | Fyber / DT Exchange (Inneractive) | `com.fyber.inneractive` | 1,409 类 + `assets/fyb_*` / `ia_*` |
| | Unity Ads & IronSource LevelPlay | `com.unity3d.ads` + `com.ironsource.*` + AdQuality | `com.unity3d.ads/services` (1,685 类) + `com.ironsource.*` (1,342 类) + `libunitycoherencenative.so` |
| | Vungle (Liftoff) | `com.vungle.ads` | 584 类 |
| | IAB Open Measurement (OMID) | `omsdk-v1.js`, `omid-session-client-v1.js` | `com.iab.omid` (808 类) |
| **归因与埋点** | Singular SDK | `12.11.0` (`git commit 03ae108`, `2026-01-26`) | `SingularSDK.dll` + `Armoury.Singular.dll` |
| | Firebase Analytics + Crashlytics | Java `23.0.0` / C++ `13.8.0` (`potions-and-spells-475314`) | `libFirebaseCppApp-13_8_0.so` (3.95 MB) + Crashlytics 4 个 `.so` |
| | Unity Services (Core / Analytics / IAP) | Core `1.18.0` / Analytics `6.3.0` / IAP `5.1.2` | `UnityServicesProjectConfiguration.json` (`environment=develop`) |
| | Facebook SDK | App ID `fb838783132334754` | `Facebook.Unity.dll` (213 类) |
| | Amplitude (历史/混合管道) | `com.amplitude.*`（`AmplitudeSDKCore.dll` 已被 IL2CPP 裁剪） | DEX 残留 + `GameAnalyticsObserverManager` 含 Amplitude 事件预处理器 |
| **支付/账号/客服** | Google Play Billing | `8.0.0` | `com.android.billingclient` (149 类) |
| | Google Play Games Services v2 | `21.0.0` / Unity Plugin `2.1.0` / App ID `537891703586` | `Google.Play.Games.dll` (84 类) |
| | PlayFab (Microsoft) | 完整 Client SDK | `PlayFab.dll` (849 类 / 3,267 方法) |
| | Helpshift X | 客服工单 + Webchat + FAQ | `Helpshift` (13 C# 类) + `assets/helpshift/*.js` |
| **渲染/动画/UI 插件** | Spine 2D + Timeline | `spine-csharp` + `spine-unity` + `spine-timeline` | 373 类（甚至连 `spine-unity-examples.dll` 104 类都编进了包体！） |
| | DOTween Pro + DemiLib | 补间动画 | 144 类 |
| | TheraBytes BetterUI + UI Extensions | 响应式自适应 UI + 扩展控件 | 241 类（编入 `Assembly-CSharp.dll`） |
| | RTLTMPro + Lofelt NiceVibrations | 阿语/希伯来语从右到左排版 + 精细触觉震动 | 19 + 14 类 |

---

## 4. Unity 6.3 引擎层、ARM64 原生层与 IL2CPP v39 逆向

### 4.1 Unity 运行时配置与构建痕迹（`E007`, `E009`）
- **精确引擎版本**：`6000.3.23f1`（经 `data.unity3d` 头部、49 个 AssetBundle `UnityFS v8` 头部及 `AndroidManifest` 中的 `com.google.unity.ads.UNITY_VERSION` 三重交叉验证）。
- **`boot.config` 渲染与 GC 调优**：
  - `gfx-threading-mode=4`（多线程图形作业渲染）
  - `gc-max-time-slice=3`（启用增量 GC，单帧最大切片 3 ms，保障 2D 经营界面滑动流畅不掉帧）
  - `hdr-display-enabled=0`、`androidStartInFullscreen=1`、`android-preferred-data-location=1`
  - `build-guid=0dc5554000d34889ae580a6bf53519a7`，`unity_app_guid=8cf4f54d-858d-48be-8c9a-ab01cdf30aa8`
- **构建场景表（从 `data.unity3d` 解压 `globalgamemanagers` 实测，仅 3 个场景！）**：
  1. `Assets/#CONTENT/Scenes/Bootstrap.unity`（启动引导、初始化 Armoury 中台与云端/热更）
  2. `Assets/#CONTENT/Scenes/Main.unity`（全游戏单一主场景，地图/房间/小游戏/弹窗均动态加载）
  3. `Assets/#CONTENT/Scenes/Reset.unity`（云存档冲突解决、PlayFab Token 过期或应用后台超时时的安全热重启场景 —— 经 `DefaultCloudConflictResolver.resetScene` 与 `PotionsCloudAuthenticationSystem` 佐证）
- **重要证伪（REA 交叉核验案例 #1）**：
  - `ScriptingAssemblies.json` 列出了 213 个程序集，其中赫然出现 `MCPForUnity.Runtime.dll`（AI 开发辅助工具）、`Unity.Recorder.dll`、`AmplitudeSDKCore.dll`。
  - 但直接解析 `global-metadata.dat` 实际编入的 **167 个 IL2CPP Image** 后确认：这几个开发/未使用程序集已因 `unity.strip-engine-code = true` 被 Managed Code Stripping **完全剥离（0 个类型残留）**。仅靠查看 `ScriptingAssemblies.json` 会误判它们仍在运行时生效！
  - 反之，`spine-unity-examples.dll`（104 类）、`Armoury.DebuggerUI.dll`（17 类）、`Armoury.RemoteSaveSnapshots.dll`（5 类）以及 `UnityServicesProjectConfiguration.json` 中的 `environment-name = "develop"` **确实真实留存在编译产物中**。

### 4.2 ARM64 原生 `.so` 库深度剖析（`E014`）
`config.arm64_v8a.apk` 包含 23 个全部 stripped 的 AArch64 ELF64 库（解压总计 133.24 MB）：
- **`libil2cpp.so`（101.23 MB，2,416 导出符号）**：由 Android NDK Clang 18.0.3 + LLD 18.0.3（开启 `+pgo +bolt +lto +mlgo` 极致优化）编译。
- **`libunity.so`（22.58 MB）+ `libmain.so`（0.01 MB）+ `libswappywrapper.so`（0.22 MB）**：Unity 6.3 引擎核心与 Google Swappy 帧节奏控制库。
- **`lib_burst_generated.so`（0.36 MB，509 导出符号）**：经导出函数名验证，全部为 `Unity.RenderPipelines.GPUDriven.Runtime`（`InstanceDataSystemBurst`、`CullingJob`、`GPUResidentDrawerBurst`）、`Unity.2D.Animation` 与 `Unity.Collections` 的 Burst SIMD 作业函数，工作室业务代码未编写自定义 Burst Job。
- **重要证伪（REA 交叉核验案例 #2）**：
  - `libunitycoherencenative.so`（0.49 MB，Clang 14.0.6）容易被误判为多人联机引擎 *Coherence.io*。
  - 通过直接提取其 ELF 动态符号表与 `.rodata` 字符串（`Java_com_unity3d_coherence_CoherenceBridge_vmCreate`、`vmInvokeMain`、`AdsBridge::version`、`Lcom/unity3d/coherence/CoherenceInitConfig`），**100% 证实其为 Unity Ads 新一代原生容器/广告桥接运行时（Unity Coherence Ads Bridge）**，本游戏并无实时多人同步联机。
- **Pangle 原生安全与布局套件**：`libtt_ugen_layout.so`（0.42 MB，动态广告卡片布局引擎）、`libnms.so`（0.30 MB）、`libapminsighta/b.so`（0.22 MB，火山引擎 APM 崩溃监控）、`libpglarmor.so`（导出 `PglCryptUtils_bc` 加密接口）、`libbuffer_pgl.so`、`libfile_lock_pgl.so`。

### 4.3 IL2CPP Metadata v39 逆向结果（`E010`）
Unity 6.3 将 `global-metadata.dat` 升级至 **Version 39**（魔数 `0xFAB11BAF`，头部长度 380 字节，由 31 组 `(offset, size, count)` 三元组构成，`Il2CppImageDefinition` 将 `typeStart`/`typeCount` 压缩打包为 `<HH`，`Il2CppTypeDefinition` 压缩至 76 字节）。完整解码得出：
- **总规模**：167 个 Image、19,918 个 TypeDefinition、147,037 个 Method、84,797 个 Field、26,089 个 Property、1,309 个 Event、24,645 条字符串字面量。
- **工作室自研代码模块化程度极高（43 个独立程序集）**：

| 模块层级 | 代表程序集 | 有效类数 | 方法数 | 核心职责 |
| :--- | :--- | ---: | ---: | :--- |
| **游戏核心业务** | `Assembly-CSharp.dll` | 1,974 | 20,906 | 经营主循环、地图、女巫、家具、农场、宠物、塔罗、6 款小游戏、UI、埋点观察者 |
| **轮换商店模块** | `Game.CaravanShopRotation.dll` | 11 | 61 | 独立抽离的商队商店权重轮换/去重/限购算法 |
| **Armoury 核心库** | `Armoury.dll` | 457 | 3,256 | 存档管线、货币钱包、RFM 分层、动态数值、广告抽象、时间窗规则、GDPR、通用工具 |
| **商业化与抽卡** | `Armoury.Offers.dll` / `Gachapon.dll` / `Economy.UnityIAP.dll` / `ShopUI.dll` / `UserPrivilege.dll` | 164 | 1,359 | XML 驱动动态礼包工厂、多规则保底抽卡、本地 ASN.1/X.509 票据校验、VIP/特权时效 |
| **LiveOps 与叙事** | `Armoury.RogueOps.dll` / `Storyboard.dll` / `Goals.dll` / `Guidance.dll` / `CrontabParser.dll` | 153 | 1,473 | 事件触发运营活动、用户指标同步、可视化剧情演出、任务目标引擎、新手箭头引导、Cron 调度 |
| **云端/热更/基础** | `Armoury.Cloud.dll` / `Sideloading.dll` / `Aws.dll` / `BackendSupport.dll` / `GameClock.dll` / `RemoteSaveSnapshots.dll` | 91 | 1,038 | PlayFab 云存档/冲突解决、AWS S3 签名请求与资源热更、防篡改时钟、远程存档快照 |
| **UI 与工具链** | `Armoury.UIEntities.dll` / `UITools.dll` / `DebuggerUI.dll` / `DataValidation.dll` / `Paperdoll.dll` / `Tooltip.dll` | 104 | 756 | 统一弹窗实体管理、纸娃娃图层合成、资产数据校验特性、内置作弊/钱包调试器 |
| **数据与客服桥** | `Armoury.RogueHarbourPublisherAnalytics.*` (6个DLL) / `Singular.dll` / `PlayerSupport.dll` / `Notification.dll` | 24 | 256 | 发行侧统一埋点适配（含 `.Soda` 扩展）、Singular 归因、Helpshift 客服、本地推送 |

---

## 5. 游戏核心玩法、系统设计深度拆解

通过对 `Assembly-CSharp.dll` 中 **1,974 个类**、**106 个 `DynamicNumber` 条件引擎类**、**170 个 `popup_*` 界面标识** 以及 `guidance`/`storyboard` 教程资产（`E011`, `E012`, `E013`）的关联还原，完整梳理出《Potions & Spells》的玩法闭环与数值框架。

### 5.1 核心主循环：女巫药剂工坊放置经营（Idle Tycoon + 轻操作）

```mermaid
flowchart LR
    subgraph Input["原料采集与供应"]
        IG["IngredientGenerator<br/>(花圃/蘑菇丛/草药园)"]
        Shelf["IngredientShelfService<br/>(原料货架容量上限)"]
        Drag["手动拖拽 / 自动分配<br/>(DragAndDropIngredient)"]
    end

    subgraph Produce["工坊生产与角色增益"]
        PG["ProductGenerator<br/>(坩埚/蒸馏器/附魔台)"]
        Witch["WitchService + Spine染色<br/>(星级/天赋 Talent 匹配建筑)"]
        Costume["Paperdoll 换装 + Familiar<br/>(帽子/服装/法杖/魔宠加成)"]
    end

    subgraph Output["配方升级与订单变现"]
        Recipe["RecipeService<br/>(CostCurve 曲线升级 + 自动/手动售卖)"]
        Order["SpecialOrder<br/>(特殊订单按 CashTime 结算)"]
        Wallet["Vault / WalletInventory<br/>(Cash / RecipePoints / Diamonds)"]
    end

    subgraph Meta["长线扩展与目标驱动"]
        Chapter["ChapterQuestService<br/>(主线章节 + 子任务 + 支线 + 魔法树成长)"]
        Room["WitchRoomService<br/>(女巫房间家具装修套装加成)"]
        Farm["FarmingService + CraftingSkills<br/>(花园/水晶农场 -> 缝纫/木工锻造图纸)"]
        Daily["Tarot 塔罗 / Hatchery 孵蛋 / Bakery 烘焙 / 6大内置小游戏"]
    end

    IG --> Shelf --> Drag --> PG
    Witch --> PG
    Costume --> Witch
    PG --> Recipe --> Order --> Wallet
    Wallet --> Chapter --> IG
    Wallet --> Room --> Witch
    Wallet --> Farm --> Costume
    Daily --> Wallet
```

1. **建筑与地块状态机（`Game.Map` & `BuildingService`）**：
   - 地块支持自由移动、交换（`BuildingSwappingHelper`）与镜像翻转（`FlipBuildingCommand`），建筑采用有限状态机（`LockedBuildingState` → `UnAvailableBuildingState` → `AvailableBuildingState` → `UnlockedBuildingState` / `BrokenBuildingMapObjectView` 修复态）。
   - 建筑模型（`BuildingModel`）按组件组合复用：可挂载 `ProductGenerator`（药水/法术生产）、`CurrencyGenerator`（纯金币/魔力产出，支持 `LevellableCurrencyGeneratorModel`）、`IngredientGenerator`（原料产出）、`FarmingGenerator`（多地块种植）、`IAPBuildingModel`（付费功能建筑，如 `OfflineChestMapObjectView` 离线宝箱 / 塔罗屋）、`MagicTreeBuildingMapObjectView`（随主线章节成长的魔法树）。
2. **原料货架 → 配方合成 → 特殊订单**：
   - 玩家从原料建筑采集素材存入 `IngredientShelfService`，并通过手势拖拽（`DragAndDropIngredient` / `PlotIngredientMenuView`）将指定原料投入生产站，首次合成需满足 `RecipeStaticData.RequireManualCraftFirst`，随后逐步解锁自动生产与 `AutoLevel`（自动升级）机制。
   - 配方升级由 `RecipeBuyMultiplierService`（x1/x10/Max 批量购买）和 `RecipeStaticData.CostCurve` 曲线驱动；`SpecialOrder`（特殊订单）则按当前女巫数量与产物范围动态生成目标，以 `RewardCashTime`（折算若干分钟当前秒产）发放奖励，确保数值随中后期自动通胀对齐。
   - **章节演进节奏**（来自 `assets/guidance` 85 个引导资产）：
     - `CH01`：投放原料 → 售卖药水 → 升级坩埚 → 摆放装饰 → 切换女巫 → 建造祭坛 → 更改女巫天赋；
     - `CH02`：蘑菇丛 → 商店 → 免费宝箱 → 穿戴装备 → 家具购买/摆放 → 领取消耗类金罐（Pot of Gold）；
     - `CH03`：草药园 → 王国宝箱 → 装备升级 → 家具商店 → 爱情蒸馏器（Love Distillery）→ 离线宝箱 → 公告栏；
     - `CH04–CH05`：配方书 → 农场建筑 → 宁静水池（Tranquil Pool）→ 农耕与工艺制造解锁；
     - `CH06–CH08+`：烘焙坊（Bakery）→ 活动传送门 & 商队（Caravan）→ 赠送甜点（Gift Treats）→ 水晶种植（Crystal Planting），一直延伸至 `CH14_00 Sidequests`。

### 5.2 角色、换装、房间装修与收集深度（`E011`, `E012`, `E013`）
- **女巫养成与 Spine 动态外观系统**：
  - `WitchSpineColorController` 支持 **10 组精细部位实时染色**（`SkinTone`、`Blush`、`EyeShadowFar/Near`、`EyeColorFar/Near`、`HairColor`、`HairHighlightColor`、`FacialMarking1/2`）。
  - `SpineSkinController` + `SpineAtlasOptimizer` 在运行时动态拼装换装皮肤并异步重打包压缩图集（`TryCompressRuntimeAtlas`），兼顾换装自由度与移动端 DrawCall/内存开销。
  - 女巫具备天赋（`Talent`）与星级（`Stars`），将女巫指派到天赋匹配的工坊可触发加成（见 `StationHasMatchingTalentDynamicNumber`）；还可通过 `RerollTickets`（82 个主题重掷券资产）重掷女巫外貌/天赋，并喂食烘焙坊产出的甜点（`ApplyHeartAccumulatorToWitchCommand` / `ApplyStarToWitchCommand`）提升好感与星级。
  - 换装槽位覆盖 **帽子（`_rh` / Hats 62 件）、服饰（`_ou` / Outfits 100+ 件）、法杖（`_wa` / Wands 35+ 件）与魔宠（Familiars）**，拥有独立的碎片升级机制（`CostumePieceShardCost`）。
- **女巫房间装修与试衣/展厅购物车（`Game.Furniture`）**：
  - 全包体仅 `assets/furniture` 一个 Bundle 就高达 **23.81 MB / 1,386 个资产（1,175 个家具 Prefab + 210 张贴图）**，涵盖 30+ 风格主题（`vampirecrypt` 58件、`starhaven` 52件、`observatory` 52件、`cottage` 52件、`murder` 50件、`circus` 50件、`halloween` 44件、十二星座套装、赛博街机 `arcade`、缝纫室、占星房等）。
  - 分类枚举：`Wallpaper`、`Floor`、`WallObject`、`FloorObject`、`Decoration`；且专门内置了 **家具展厅购物车系统（`FurnitureShowroomService` + `popup_furniture_showroom_cart`）**，允许玩家先预览搭配房间（甚至在预览中显示女巫），再一键结算购买！同时集齐 `FurnitureSetModel` 可解锁全局数值加成（`SetModifier`）。
- **农场 + 双制造技能树（`Game.Farming` & `Game.CraftingSkills`）**：
  - 农场包含花园魔力与水晶魔力（`MIGRATION_GARDEN_MANA_FLOOR` / `MIGRATION_CRYSTAL_MANA_FLOOR`），地块状态机为 `Locked → Unlockable → Empty → Seeded → ReadyToHarvest`。
  - 种植产出的材料用于驱动 **裁缝（`TailoringGachapon` / Outfit）与木工（`WoodworkingGachapon` / Furniture）** 两套 `CraftingSkill` 技能树：制造积累经验升级技能，解锁更高的魔力上限、新地块及随机图纸池（`CraftingRandomBlueprint`）。
- **魔宠孵化系统（`Game.FirstEgg` & `Hatchery`）**：
  - 孵化屋（`HatcheryNestGeneratorModel`）包含 11 种主题蛋（`egg_gloomy`、`egg_gooey`、`egg_halloween`、`egg_lunar`、`egg_magic`、`egg_pawprint`、`egg_samhain`、`egg_summer`、`egg_winter`、`egg_woodland`），孵蛋支持**钻石即时孵化**与**激励视频减时**（`HatcheryHatchNowPopup`），蛋池接入了公开概率展示（`HatcheryEggOddsPopup`）。
  - 工作室还专门为“第一颗魔宠蛋”打造了独立的 6 屏情感化引导流 `Game.FirstEgg`（`Nest → Reminder → Reveal → Naming → Reward → Mystery`），支持拖拽放蛋、裂纹光效演出与自定义/随机宠物取名（`FamiliarNameService`）。
- **塔罗牌收集系统（`Game.Tarot`）**：
  - 完整包含 **22 张大阿卡纳牌（`tarot_00` ~ `tarot_21`）** 独立高清卡面与图标，绑定塔罗建筑（`TarotBuildingMapObjectView`）进行每日抽牌，集齐牌组解锁 `TarotSetModel.SetModifier` 全局增益，并配套独立的 `TarotPass` 商业化特权（缩减冷却 `special_desc/tarot_vip_cooldown`）。

### 5.3 六大内置休闲小游戏矩阵（混合休闲留存引擎）（`E011`, `E012`）
极具特色的架构设计：工作室在放置模拟经营主框架内，基于统一框架 **`MiniGameService` / `MiniGameModel` / `MiniGameStartPopupBase`**（统一管理每日免费次数 `FreePlays`、Cron 刷新周期、广告额外次数 `AdsPlays`、钻石重置成本、三层奖励池 `Primary/Secondary/TertiaryRewardPool` 以及付费**一键扫荡 `MiniGameAutoplayOfferPanel`**），直接整合了 **6 种高粘性休闲小游戏玩法**：

| # | 小游戏玩法 | 核心命名空间 / 控制类 | 玩法机制与代码证据 |
| :--- | :--- | :--- | :--- |
| 1 | **倒水排序（Potion Mixer / Water Sort）** | `WaterSortPuzzleGame.BottleCodes` + `PotionMixerGameManager` | 经典分色药水瓶倒水谜题；通过 Shader 属性（`Color1~4`, `FillAmount`, `SARM`）渲染分层液体，校验顶层颜色匹配并触发清空粒子特效 |
| 2 | **连线合成水晶（Connect Crystal）** | `ConnectCrystalLevelBehaviour` + `ConnectMergeSelection` + `Ilumisoft.MergeDice.ConnectGameMode` | 限定回合（`Turns`）内滑动连线同级水晶合并升级，达成 `Primary/SecondaryRewardScoreThreshold` 得分档位领奖 |
| 3 | **骰子合成（Merge Dice）** | `Ilumisoft.MergeDice.DefaultGameMode` + `DiceMiniGamePopup` + `DiceGameTile` | 经典合并骰子棋盘，复用自 Unity Asset Store 的 `Ilumisoft.MergeDice` 模板并深度接入游戏奖励池与限时倒计时 |
| 4 | **翻牌配对记忆（Memory Match）** | `DTT.MinigameMemory.Card` + `MemoryMiniGamePopup` + `MemoryWinterEventMiniGamePopup` | 基于 `DTT.MinigameMemory` 改造，支持按时间/回合结算（`PrimaryRewardTime`、`RemoveTurnOnMatch`），并针对冬季/萨温节活动做了专属换皮（`lte_samhain/memory_tutorial_02a.png`） |
| 5 | **弹珠台掉落（Plinko）** | `PlinkoMiniGamePopup` | 左右往复移动投币落入底部多档奖槽（`_minXLimit/_maxXLimit`、`_dropButton`、`_rewardIndex`），纯随机爽感抽奖 |
| 6 | **烘焙坊擦拭/揉面（Bakery Scrubbing）** | `BakeryMiniGamePopup` + `ScrubbingMechanic` | 手势连续滑动摩擦累积 `_scrubValue` 至 `MaxScrubbingValue` 烘焙出不同稀有度甜点（`assets/bakery/Pastries/` 含 80+ 甜点贴图），用于喂养女巫提升好感/星级 |

### 5.4 数据驱动的动态数值与条件引擎（`Game.DynamicNumbers` + `Armoury.Guidance/Storyboard`）
整个游戏最值得学习的工程架构之一，是高度解耦的 **106 个 `DynamicNumber` 响应式条件节点**：
- 任何系统状态（如 `BuildingConstructed`、`Currency`、`StationHasMatchingTalent`、`EggsHatched`、`FurniturePiecesPlaced`、`CurrentChapterNumber`、`MiniGamesCompleted`、`ActiveLTE`、`UserPrivilege`、`FirstEggState` 等）都实现统一的 `DynamicNumber` 接口，支持比较运算符（`NumberConditionModel`：`lhsType / rhsType / comparison`）与一键自动寻路跳转（`INavigableDynamicNumber.CreateNavigateToAction`）。
- 同一套条件引擎同时复用于：**主线/支线/每日/赛季/活动任务（`Armoury.Goals`）**、**商店商品可见性与解锁锁（`ShopItemModel.conditions`）**、**剧情与教学演出触发器（`Armoury.Storyboard` 的 `SkitClipModel` / `UIClipModel` / 椭圆遮罩聚光灯 `stencilShowcasedObjects`）**、**手势箭头引导（`Armoury.Guidance`）** 以及 **弹窗礼包精准推送（`Armoury.Offers`）**。

---

## 6. 商业化、经济系统与 LiveOps 运营引擎拆解

### 6.1 货币体系与商业化产品矩阵（`E011`, `E012`, `E013`）
结合 `assets/shop` 反序列化数据、`GameShopSystem` 及字符串字面量，商业化设计呈现非常成熟的 **F2P 混合变现（IAA + IAP + 订阅/通行证）** 格局：

1. **多维度货币与耗材**：
   - **软货币**：`Cash`（金币，主线经营核心产出）、`RecipePoints`（配方点数）、`FurnitureTokens`（家具代币）、`GardenFarmCurrency` / `CrystalFarm`（双农场魔力）、`EventCurrency` / `lunar_currency`（限时活动代币）。
   - **硬货币**：`Diamonds`（钻石，首充双倍 `diamond_05_first` / `diamond_50_first` + `shop/diamonds/x2bonus`，并提供激励视频免费领钻 `free_diamond`）。
   - **时间加速耗材**：`CashTimewarps`（`timewarp_4hr_c`）、`RecipeTimewarps`（`timewarp_4hr_r`）、`Farm` 浇水加速（`garden_plot_timewarp_1hr`）。
2. **多层级 VIP 与功能通行证体系（`Armoury.UserPrivilege` 统一驱动）**：
   - `Bundles.ad_remover`（永久/周期免广告特权）
   - `Bundles.autoplay_minigame_all`（全部小游戏一键扫荡特权，在每次进入小游戏界面内嵌 `MiniGameAutoplayOfferPanel` 转化！）
   - `Bundles.tarot_pass` / `Bundles.vip_tarot_pass`（塔罗牌加速/多抽特权）
   - `Bundles.season_pass` / `Bundles.vip_season_pass`（十二星座赛季高级通行证 + `FastTrack` 直升跳级 + 结束前 `LastChance` 补买弹窗）
   - `Bundles.vip_basic_30d`（30 天基础月卡，每日发放钻石/家具币/免广告券 `VIPDailyRewardPopup`）
   - `HighPriorityBundles.vip_ultra_pass`（顶配大合集通行证）
3. **经典 F2P 强转化组件全覆盖**：
   - **存钱罐（`Game.PiggyBank`）**：按比例自动蓄积 `Cash` 与 `RecipePoints`。
   - **丰饶之罐（`Game.AbundanceJar`）**：带动态经济倍率公式（`AbundanceJarMath.CalculateBaseCap / CalculateEconomyMultiplier / CalculatePayout`）和章节重算上限的进阶存钱/返利罐。
   - **连环阶梯礼包（`Game.ChainedOffers`）**：经典“免费 → 付费 → 免费 → 高价付费”链式解锁 UI（`ChainedPurchaseEntry`）。
   - **动态轮换商队商店（`Game.CaravanShopRotation.dll`）**：按权重、历史曝光去重（`ExcludeIfSeen`）、限购（`SalesCap`）、章节/货币门槛自动定时刷新。
   - **地图随机激励点（PIR = Periodic/Player Incentivized Reward，`Game.Economy.PIRSystem`）**：在主地图定时刷出 **乌鸦（`PIRRavenController`）、精灵光球（`PIRTheWispsController`）、金罐（`PIRPotOfGoldController`）、魔宠蛋（`HatcheryEggMapPIRController`）**，通过激励视频提供倍率翻倍（`AdWatchMultiplier`），且支持首次加速免费（`FirstBoostIsFree`）以及免广告用户的每日直领上限（`AdRemoverMaxClaimsPerDay`）。
   - **激励广告反向转化免广告（`RewardedAdGateService`）**：非常细腻的商业化闭环！系统追踪玩家单次会话与生命周期观广告次数（`LifetimeAdWatches`、`SessionAdWatchesCount`），在指定广告点位（`AdPlacementType`: `PIR / WelcomeBack / MiniGame / EconomyBooster / ShopPurchase`）播完激励视频后，按冷却与次数阈值自动弹出 `popup_ad_remover_upsell` 推销免广告包，并完整埋点漏斗（`Shown → ClickedBuy → Purchased`）。

### 6.2 工业级抽卡引擎（`Armoury.Gachapon.dll`）与 RFM 鲸鱼定价引擎（`Armoury.Offers` + `RFM`）（`E011`, `E012`）
- **规则化抽卡系统（`ModifiableGachaponService`）**：
  - 并非简单随机表，而是支持插件式规则管线（`IGachaponRule`）：
    - **`PityRule` / `PityPerTemplatePerRound`**：持久化保底计数器（`PERSISTENT_KEY_PITY_COUNTER`），随未中次数动态调整权重（软/硬保底）。
    - **`NoDuplicatesRule`**：自动排除玩家已拥有项（防止抽重）。
    - **`ForceSourceForRange`**：在指定抽数区间 `[StartIndex, EndIndex]` 强制命中特定池（用于新手前 N 抽必出高光奖励）。
    - **`MaximumCapacityRule`**：超过持有上限时自动裁剪或转化数量。
    - **`AwardableQuantityRangeRule`**：按正则匹配动态浮动物品发放数量。
- **RFM 动态定价与 XML 礼包工厂（`Armoury.Economy.RFM` & `Armoury.Offers`）**：
  - 实现了标准的 **RFM 消费分层模型（`RfmModel`: `RecencyValue`、`FrequencyValue`、`MinMonetaryValue`、`MaxMonetaryValue`）**！
  - 通过 `ScalablePurchasableTemplate` 与 `ScalablePurchasableFactory`，同一份运营礼包模板可根据玩家历史消费能力自动映射不同的价格档位（`PriceListId`，含低于最低档/高于最高档的兜底策略 `BelowMinimumPriceFallbackId` / `AboveMaximumPriceFallbackId`），并按 `ScaleCoefficient` 等比缩放礼包内钻石与道具数量！
  - `OfferRequestCascade`（ORC 级联器）支持把多组 XML 定义的礼包按“最近购买/未购买/优先级”瀑布流筛选，配合 `RemindAtRelative` 提醒器与 `ILastChanceHandler` 倒计时返场机制，实现全自动千人千面弹窗推销。

### 6.3 十二星座赛季与 11 个限时活动（LiveOps 工业化管线）（`E008`, `E013`）
仅 0.10.0 包体内就已预置了**全年周期的 LiveOps 骨架**：
- **12 个完整星座赛季包（`assets/seasons/sea_aries` ~ `sea_pisces`）**：每个赛季包均采用高度标准化的 10–12 资产模板（`Shop/Bundles.asset`、`Furniture.asset`、`Outfit.asset`、`SeasonOffers.asset`、`SeasonShop.asset` + 背景/徽章/弹窗图），由 `SeasonPassService` 按 UTC 绝对时间窗无缝自动切换，支持全年 12 期滚动运营而无需发版。
- **11 个限时主题活动包（`assets/events/lte_*`）**：
  - **4 个大型独立地图活动**（1.5–2.6 MB，含专属 `Tiles/` 地图切片、7 日登录图标与完整 11 项活动商店配置）：`lte_winter`（冬季/圣诞，2.55 MB）、`lte_samhain`（萨温节，2.13 MB，依赖 `lte_halloween`）、`lte_halloween`（万圣节，1.72 MB）、`lte_summer`（夏日，1.54 MB）。
  - **4 个中型主题活动**（0.35–0.53 MB）：`lte_pagan`、`lte_bug`、`lte_picnic`、`lte_bakery`（依赖 6 个其它事件/商店包）。
  - **3 个月相循环短活动**（0.03–0.11 MB，含月相蛋与 3 阶月相货币）：`lte_newmoon`、`lte_fullmoon`、`lte_lunar`。
- **Cron 表达式调度器（`Armoury.CrontabParser.dll`）**：商店刷新、小游戏次数重置、激励视频冷却、活动周期均支持标准 Crontab 表达式解析。

---

## 7. 云后端、存档管线、热更新、安全与埋点架构

### 7.1 多后端协同架构（PlayFab + AWS S3/DynamoDB + RogueBackend）（`E011`, `E012`）

```mermaid
sequenceDiagram
    participant Client as 客户端 (Unity 6.3 + Armoury)
    participant S3 as AWS S3 (Sideloading / 客服资源 / 快照)
    participant PF as Microsoft PlayFab
    participant RO as RogueOps (AWS API + DynamoDB)
    participant RB as RogueBackend (活动/排行榜服务)

    Client->>S3: 拉取 PrimaryCatalogMirror (XmlCatalog) 并比对哈希
    S3-->>Client: 按需静默下载/缓存加密 AssetBundle 与配置 Overlay
    Client->>PF: DeviceId / Google Play Games / Facebook / GameCenter 登录认证
    PF-->>Client: 返回 SessionTicket + TitleData + TitleNews(公告邮件) + PlayerData(分片存档)
    Client->>PF: ExecuteCloudScript 校验存档合法性 & 拉取 IAP 恢复记录
    Client->>RB: Authenticate -> GetEvents / GetLeaderboard / AddScore / SetPanorin
    Client->>RO: 拉取 Campaigns.xml & UserMetricsFlags -> 定时/切后台回传 UserMetrics (DynamoDB)
    Note over Client,RO: 本地 EventTriggeredCampaignsSystem 监听游戏埋点 -> 实时下发 RFM 动态礼包/弹窗
```

1. **Microsoft PlayFab（主力账号、云存档、邮件与标题数据）**：
   - 多源账号绑定（`CloudAuthenticationSystem`）：支持 `DeviceIdAuthenticator`、`GooglePlay`（`Armoury.Cloud.GooglePlay.dll`）、`FacebookAuthenticator`、`GameCenterAuthenticator`（iOS）。
   - 存档冲突仲裁（`DefaultCloudConflictResolver`）：支持 `useLocal` / `useRemote` / `abort` 弹窗选择，切档后直接加载 `Reset.unity` 重启状态机。
   - **存档分片与防超限机制（`ICloudSaveSplitter` / `SimpleKeySplitter` / `PlayerDataWritingStep`）**：PlayFab 单 Key 有体积上限，Armoury 通过正则分组（`RegexSaveDataGroup`）与 Key 拆分器将存档拆为多个组并附带 `CloudScriptValidatedWritingStep` 服务端校验。
2. **自研 RogueOps（AWS API + DynamoDB）**：
   - 由 `Armoury.RogueOps.ServerError.DYNAMO_REJECTED_ERROR_CODE` 可直接证实其后端存储基于 **AWS DynamoDB**。
   - 客户端本地聚合用户行为指标（`First / MostRecent / Min / Max / Sum / Count`），定时与失焦上报，并拉取 XML 规则的 `CampaignList` 在端侧零延迟触发精准运营活动与礼包。
3. **自研 RogueBackend（活动排期与排行榜微服务）**：
   - 提供独立 HTTP 会话认证（`Cookie` + `SessionTicket`）、活动拉取（`EventsRequest`）、分页排行榜（`LeadersRequest`、`GetUserLeaderboardRequest`、`AddScoreRequest`、`GetUserScoreByPositionRequest`）及维护状态检测（`PotionsEventBackendSystem.IsDownForMaintenance`）。
4. **自研 AWS S3 签名客户端与热更新（`Armoury.Aws.dll` & `Armoury.Sideloading.dll`）**：
   - `Armoury.Aws` 手写了完整的 **AWS Signature Version 4** 签名器（`CreateCanonicalRequest / CreateStringToSign / CreateSigningKey / Hash256 / HMAC`），支撑玩家支持资源（已观测 URL：`https://rh-player-support-site.s3.us-west-2.amazonaws.com/Potions+And+Spells/game_card.jpeg`）、`RemoteSaveSnapshotSystem`（QA 远程存档快照上传/下载到 S3）以及 `SideloaderSystem`（基于多镜像 `PrimaryCatalogMirror` + `XmlCatalog` 哈希校验与本地加密缓存的 AssetBundle/文本热更系统）。

### 7.2 模块化责任链存档管线（`Armoury.Saving`）（`E011`）
`DefaultSaveService` + `DefaultSaveMediator` 采用优先级排序的 **管道过滤器（Pipeline）架构**，每个业务系统注册为独立步骤（`ISaveStep` / `ILoadStep`），按优先级串联执行：
`数据收集 (SaveMetaDataDonatingStep / 各 Service)` → `正则分组 (GroupingStep)` → `缺失键保护 (ReAddRemovedKeysStep)` → `JSON 序列化 (JsonSerializationStep)` → `UTF-8 / Base64 编码` → `压缩 (CompressionStep)` → `加密 (EncryptionStep)` → `本地文件落盘 (FileWritingStep)` / `快照备份 (CreateSnapshotOnSaveStep)` / `PlayFab 云同步 (CloudScriptValidatedWritingStep)`，并配备 `Armoury.SaveQueue.dll` 防并发写冲突与 `DefaultRecoveryStep` 损坏兜底。

### 7.3 安全、内购验签与反作弊机制（`E011`, `E012`）
- **内购收据校验**：内置 `Armoury.Security` + `LipingShare.LCLib.Asn1Processor`（完整 ASN.1 / PKCS#7 / X.509 RSA-SHA1/SHA256 证书链与本地收据验签器）+ `PlayFabIapRestoreSource` 云端库存核销。
- **反时间篡改（`Armoury.GameClock` & `UserPrivilege`）**：区分 `Foreground / Background / TimeSkip` 更新类型；VIP 特权与 Sideloader 支持强制校验网络时间（`DoesRequireInternetTime`、`YieldOnInternetTime`、`requireInternetTime`），防止玩家修改系统本地时间白嫖离线收益、VIP 时长或刷小游戏冷却。
- **PlayFab 会话保活校验（`PlayFabConnectionValidator`）**：检测最大会话时长与过期 Token，后台唤醒超期（`RESUME_FROM_SUSPEND_WHILE_GAME_STALE_RESTART_REASON`）会强制重载 `Reset.unity`。
- **发布包工程安全/配置隐患（学习交流向代码审计发现）**：
  1. `Armoury.DebuggerUI.dll`（含 `WalletPanel`、`CurrencyModal` 加减乘除改货币、`ShopPanel`）与 `PIRDebugger`（`OnGUI` 强制触发随机奖励）、`SideloaderDebugPanel`、`RemoteSaveSnapshotSystem`（S3 快照面板）均未通过编译宏剥离出 Release DLL（需进一步在原生汇编中核实入口激活条件是否已锁死）。
  2. `UnityServicesProjectConfiguration.json` 中 `com.unity.services.core.environment-name` 仍为 `"develop"`，`AndroidManifest.xml` 中 `applovin.sdk.verbose_logging = true`。
  3. `assets/google-services-desktop.json`（Firebase 项目 `potions-and-spells-475314`）随 APK 打包分发（Firebase 客户端配置通常公开，但 `desktop` 命名表明为 Unity Editor 桌面联调配置文件随 StreamingAssets 一并打入移动端包体）。
  4. `assets/guidance/Backup/`（30 个备份文件）、`assets/storyboard/Sequences/Backup/`（56 个带日期与 `~Test` 的备份文件）以及 `spine-unity-examples.dll`（104 个示例类）均未剔除，带来无谓包体膨胀。

### 7.4 全链路数据埋点体系（`GameAnalyticsObserverManager`）（`E012`）
`GameAnalyticsObserverManager`（单类即定义 **195 个常量/字段、71 个方法**）通过观察者模式统一接管全游戏遥测，并向 **Firebase Analytics + Singular + Unity Analytics + Facebook AppEvents + PlayFab + RogueOps（及预留 Amplitude 适配层）** 多路分发：
- **每条事件自动附加的通用玩家画像上下文**：`ActiveTestGroups`（A/B 测试分组）、`TimePlayedMinutes`、`GameplayDay`、`CurrencyBalanceDiamonds`、`CurrencyBalanceRecipePoints`、`BuildingsUnlocked`、`WitchesUnlocked`、`TotalRealMoneySpent`、`TotalIapPurchaseCount`、`TotalAdsWatchCount`、`CurrentLTE`、`ATT_Status`。
- **经济源汇审计（Source / Sink）**：`GameEconomyAnalyticsObserver` 精细记录每一笔虚拟币获取（`CreateEconomySourceEvents`）、消耗（`CreateEconomySinkEvent`）、广告展示变现收入（`FIREBASE_EVENT_AD_IMPRESSION` 携带 eCPM `Revenue`、平台、聚合源、广告位）以及冷启动 6 阶段加载耗时（`PARAM_LOAD_TIME_1 ~ 6`）与卡章自愈上报（`chapter_stuck_recovery`）。

---

## 8. REA 证据台账、置信度与局限性声明

严格遵循 `morluto/rea` 规范，将本次所有核心结论与原始产物一一锚定：

### 8.1 证据台账（Evidence Ledger）

| 证据 ID | 来源工件与定位 | 验证方式 | 置信度 | 支撑的核心结论 |
| :--- | :--- | :--- | :--- | :--- |
| `E001` | 原 `.xapk` 根目录 `manifest.json` | .NET ZipFile 直接读取 | **Confirmed** | 包名 `com.rogueharbour.potionsandspells`，v0.10.0 (`2032`)，minSdk 32 / targetSdk 36，双分包架构 |
| `E002` | `base.apk` 字节流 `0x07a4e000..0x08b6b000` & `0x0f49b000..0x10623000` | Python SHA-256 + 4KB 零块扫描 + ZIP CentralDir 映射 | **Confirmed** | 发现总计 34.64 MB 两处全零空洞，精准定位受损的 4 个 ZIP 条目与完整无损范围 |
| `E003` | `unpacked/base/AndroidManifest.xml` → `analysis/base_AndroidManifest.xml` | 自研 AXML 二进制 XML 解码器 | **Confirmed** | 101 Activity / 16 Service / 16 Receiver / 15 Provider / 31 Meta-data / 18 Permissions，`SafeDKApplication` 入口 |
| `E004` | `base.apk` & `arm64.apk` 尾部 `APK Sig Block 42` | 二进制块 ID 枚举 | **Confirmed** | 无 v1 签名，启用 v2 + v3 Google Play App Signing + Source Stamp v2 |
| `E005` | 12 个完整 `.dex`（`classes*.dex` + `audience_network/classes.dex`） | DEX v035/v037 头部与 `class_def` 解析 | **Confirmed** | 64,506 类 / 660,119 方法，完整还原 12+ 广告网络与 Jetpack/Ktor/Compose 宿主依赖 |
| `E006` | `*.properties`、`info.txt`、`META-INF/*.version`、`res/xml/*` | 文本与 AXML 解码 | **Confirmed** | Billing 8.0.0、Firebase 23.0.0、GMA 25.5.0、Singular 12.11.0（2026-01-26 构建）、Privacy Sandbox 全开 |
| `E007` | `assets/bin/Data/boot.config`、`ScriptingAssemblies.json`、`RuntimeInitializeOnLoads.json`、`UnityServicesProjectConfiguration.json` | JSON/文本直读 | **Confirmed** | 增量 GC 3ms、多线程渲染、Unity Services `develop` 环境、36 个启动 Hook、213 个引用程序集 |
| `E008` | `assets/Android.manifest` + 49 个 `.manifest` + UnityFS 头部 | 批量清单解析与字节头读取 | **Confirmed** | Unity `6000.3.23f1`、`UnityFS v8` (LZ4 压缩 `0x243`)、80.79 MB / 3,222 项资产、12 星座 + 11 LTE 活动 |
| `E009` | `data.unity3d` 内部 `globalgamemanagers`（12.61 MB） | 纯 Python LZ4 解压前 13.5 MB | **Confirmed** | 确证 14 个内部节点（总解压 652+ MB）与全部 3 个场景 `Bootstrap / Main / Reset` |
| `E010` | `assets/bin/Data/Managed/Metadata/global-metadata.dat`（15.46 MB） | 自研 IL2CPP **v39** 完整解析器 | **Confirmed** | 167 Image / 19,918 Type / 147,037 Method / 84,797 Field / 24,582 可读字面量；证伪 `MCPForUnity` 实际已裁剪 |
| `E011` | `analysis/studio_classes_outline.txt`（9,103 行） | 全量类/字段/属性/方法导出 | **Confirmed** | 完整还原 Armoury 42 DLL 中台、核心经营/农场/装修/孵蛋/塔罗、6 大内置小游戏、RFM/Gachapon/RogueOps/Saving 管线 |
| `E012` | `analysis/il2cpp_all_literals.txt` & `06_final_details.txt` | 字符串字面量与目标类定向检索 | **Confirmed** | 170 个弹窗 ID、186 个埋点事件/参数键、PlayFab 路由、AWS S3 URL、VIP/Bundle SKU 命名规范 |
| `E013` | `assets/shop`、`seasons/sea_scorpio`、`guidance`、`storyboard` 解压节点 | UnityFS LZ4 解压 + SerializedFile v22 数据段提取 | **Confirmed** | 验证真实商品模型（`diamond_50_first`、`starter_bundle`、`timewarp_4hr_c/r`、`holiday/outfit_gachapon`）与剧本节点结构 |
| `E014` | `unpacked/arm64/lib/arm64-v8a/*.so`（23 个 ELF64 文件） | 自研 ELF64 节表/`DT_NEEDED`/`.dynsym`/`.comment` 解析 | **Confirmed** | NDK Clang 18.0.3 + BOLT/LTO 编译 `libil2cpp.so`；通过导出符号证伪 `libunitycoherencenative.so` 实为 Unity Ads VM |

### 8.2 搜索边界、局限性与待解未知项（Limitations & Remaining Unknowns）
- **局限 #1（静态分析边界）**：本次未运行游戏真机进程，也未对 `libil2cpp.so` 101 MB ARM64 机器码进行 Ghidra/IDA 函数级反编译，因此**具体数学公式常数**（如 `AbundanceJarMath` 精确系数、`PityRule` 保底曲线参数、`RFM` 档位阈值）与**运行时从 PlayFab / RogueOps / S3 动态下发的远程 JSON/XML 数值配置表**无法仅凭本地元数据获取。
- **局限 #2（原包体空洞影响）**：`classes11.dex`、`classes12.dex` 与 `classes10.dex` 尾部受损，导致这 2–3 个 DEX 中的 Java/Kotlin 类未能计入统计（鉴于其余 12 个 DEX 几乎全为广告 SDK 且核心游戏逻辑 100% 在 IL2CPP C# 层，对游戏核心架构分析影响极小，但部分广告适配器子包可能不完整）。同样 `data.unity3d` 尾部空洞影响 `resources.assets.resS` 部分流式纹理/音频提取，不影响元数据结构。
- **遗留未知项（Remaining Unknowns）**：
  1. `Armoury.DebuggerUI` 与 `RemoteSaveSnapshotSystem` 在 `libil2cpp.so` 机器码层是否被 `#if DEVELOPMENT_BUILD` 锁死入口，或仍存在手势/按键触发路径（需用 Ghidra/IDA 反汇编 `DebugUI` 与 `Bootstrap` 调用链确认）。
  2. `PotionsEventBackendSystem` 的生产环境 `serverURL`、`PlayFabSharedSettings.TitleId` 及 `RogueOpsEnvironment.ApiUrl` 序列化在 `resources.assets` 的具体 ScriptableObject 实例中（受限于未做 Unity TypeTree 全对象反序列化，若需进一步提取可针对 `resources.assets` 前 117 MB 无损段定向解析 `PlayFabSharedSettings` / `RogueBackendData` / `ArmouryInfo`）。
  3. 玩家完整本地存档 JSON Schema 的实际字段样例与加密密钥派生方式（`EncryptionStep` 在 `libil2cpp.so` 中的具体实现）。

---

## 9. 附录：本机复现脚本清单 & `morluto/rea` 接入指南

### 9.1 本次生成的本地分析工件（均可直接复用）
所有解包产物、解析脚本与中间输出均保存在 `C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown\`：
- 脚本集：`scripts/01_android_layer.py`、`02_unity_configs_and_bundles.py`、`03_il2cpp_metadata.py`、`04_deep_architecture_and_native.py`、`05_gameplay_economy_deep_dive.py`、`06_final_details.py`
- 结构化数据：`analysis/base_AndroidManifest.xml`、`analysis/studio_classes_outline.txt`（完整 3,024 类大纲）、`analysis/il2cpp_all_literals.txt`（24,582 条字面量）、`analysis/unity_bundles.json`、`analysis/android_layer_summary.json`、`analysis/native_and_unityfs.json`

### 9.2 当代理恢复后使用 `morluto/rea` 做进一步函数级反编译的命令
若希望针对上述“遗留未知项”（例如用 Ghidra 反编译 `libil2cpp.so` 中特定函数或用 JADX 查看某广告/桥接 Java 类），待本机代理 `127.0.0.1:7890` TLS 恢复正常后，可执行：

```powershell
# 1. 安装并配置 morluto/rea MCP 服务与技能
npx.cmd rea-agents setup

# 2. 检查本机反编译工具链健康状态（JDK / JADX / Apktool / Ghidra）
npx.cmd rea-agents doctor
npx.cmd rea-agents doctor --provider ghidra
```

> [!TIP]
> 针对 Unity IL2CPP 游戏，将 `morluto/rea` 与 **Ghidra** + **Il2CppDumper（支持 Metadata v39 的分支）** 配合使用时，先恢复 `libil2cpp.so` 函数符号再交给 REA 的 Ghidra Provider 追踪调用图，分析效率最高。
