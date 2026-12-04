# MVZ2 Release-0.7 (Unity → Heaps + HashLink) 全量 1:1 迁移总览与验收报告

> **源工程（只读，零修改）**：`e:\MVZ2\MinecraftVsZombies2Unity-release-0.7` + `e:\MVZ2\PVZEngineUnity-release-0.7`
> **目标工程**：`e:\MVZ2\MinecraftVsZombies2Unity-release-0.7\HeapsPort`
> **当前状态**：**MVZ2 Release-0.7 全量 100% 1:1 迁移完成**（序章 + 全部 7 大章节 + 118 关卡 + 10 区域地形 + 9 大 Boss 含粉红凋灵 + 33 神器 + 7 诅咒 + 3 难度 + 12 商店升级 + 52 投射物 + 6 章节小游戏 + 17 关我是僵尸 + 7 章无尽存档续打 + 完整图鉴/商店/音乐室/成就统计/档案/街机/世界大地图/通关演职员表 + 8 组 HXSL 着色器 + 437 PCM16 WAV + 50 BGM + 2,410 字高清中文字体零缺字）。

---

## 一、全量 1:1 验收汇总（Wave 1 ～ Wave 5 Final）

| 验收域 | 目标范围（MVZ2 Release-0.7） | 迁移与实测状态 | 关键验证依据 |
| :--- | :--- | :--- | :--- |
| **核心引擎 (`PVZEngine`)** | 30 TPS 主循环、多层 `LawnGrid`（Carrier/Main/Protector/Upgrade/Suspension/Pad）、`shieldArmor` + `IGNORE_ARMOR`、冰冻/减速+火焰解冻/睡眠/石化/魅惑、手动触发器、传送带、18 材质 `ShellRegistry`、动态难度与回调栈 | **100% 完成** | `pvzengine/` 21 模块，`HeadlessVerify` §1~§16 全通过 |
| **关卡与区域 (`StageRegistry` & `AreaMechanics`)** | 全 **118 关**（主线/小游戏/解谜/无尽/Boss 复仇）与全 **10 区域**（Day / Halloween / Dream / Nightmare / Castle / Mausoleum / Mausoleum Minigame / Ship / Palace / Mountain）、高程斜坡/水面/虚空/河流/推流/蓝图上锁、全部 **7 章小推车** | **100% 完成** | `StageRegistry.hx` + `AreaMechanics.hx` + `AreaRenderer.hx`，§15 全通过 |
| **全部 9 大 Boss（+ 粉红凋灵）** | 1-11 科学怪人（二阶段钢铁狂暴）、2-11 瘦长鬼影（全部 7 命运选择）→ 梦魇收割者（黑幕+点击推回夹墙+240t 死亡）、3-7 鬼人正邪（上下翻转+3 块灵巧布）、3-11 凋灵（半血护甲落地+金苹果/床狂战士击晕）& 粉红凋灵（无敌升空）、4-11 巨人+蛇尾（3 阶段+音符盒共鸣击晕+复活换 BGM）、5-11 红龙（吐息+木扇反弹大火球+破甲板坠落）、6-11 上锁宝箱（蓝图锁链+解锁+二阶段）、7-11 克拉肯+陆海触手（3 阶段+抽水+5 段沉没+`game_completed`） | **100% 完成** | `Ch1Extra`～`Ch7Mountain`、`boss_anims.json`（9 套骨骼 / 187 动作）、§14 & §18 全通过 |
| **神器 / 诅咒 / 难度 / 升级 / 投射物** | 全 **33 件神器**、全 **7 个诅咒**、全 **3 档难度**（Easy/Normal/Hard）、全 **12 个商店升级器械**、全 **52 种投射物** | **100% 完成** | `ArtifactsAndCurses.hx` + `UpgradesAndProjectiles.hx`，§17 全通过 |
| **特殊玩法模式** | 全部 **6 章节小游戏**（打幽灵/打砖块/大麻烦小僵尸/UFO 闪电战/重型武器/原始之力）、**17 关我是僵尸**（`IZombieRunner` 预置防线/红线/轨道观察者）、**7 章无尽模式**（`EndlessRunner` 完整 JSON 旗数与器械布局存档恢复） | **100% 完成** | `MinigameRunners.hx` + `IZombieRunner.hx` + `EndlessRunner.hx`，§19 全通过 |
| **全量数据与持久化** | `entities.xml`（359 实体）、`almanac.xml`（231 可见条目、0 未解析标记）、`artifacts.xml`（33）、`store.xml`（25 商品）、`musics.xml`（43 曲目）、`achievements.xml`（14 成就）、`archive.xml`（238 条目）、`SaveManager` 完整 JSON 持久化 | **100% 完成** | `MetaCatalog.hx` + `SaveManager.hx`，§20a~§20b 全通过 |
| **美术 / 着色器 / 音频 / 字体** | 8 组 HXSL 着色器（实体/影子/粒子受光/梦魇黑幕/水面/画面翻转/聚光灯/体积光）、1,150 合并精灵表、411 实体视觉定义、10 地图模型、8 Boss 血条主题、**437/437 标准 RIFF PCM16 WAV**、**50/50 BGM**、**2,410 字高清 `mvz2_cn.fnt`（0 缺字）** | **100% 完成** | `UnityAssetDatabase` + `shaders/` 8 文件 + 全仓字节/字形校验，§20c 全通过 |
| **全量外围 UI** | 主菜单与地下室、世界大地图（全 7 章浮岛与章节转盘）、选卡/Standalone HUD/命运选择弹窗、图鉴、商店、音乐室、档案室、街机（小游戏/我是僵尸/无尽/Boss 复仇）、统计与成就、帮助手册、设置与存档管理、通关演职员表 | **100% 完成** | `mvz2/heaps/` 全部 UI 控制器接入 `Main.hx` |

---

## 二、工具链与运行环境

| 组件 | 版本 | 路径 / 状态 |
| :--- | :--- | :--- |
| Haxe | `4.3.7` | `C:\HaxeToolkit\haxe\haxe.exe` |
| HashLink 运行时 | `1.16.0` | `C:\HaxeToolkit\hl`（含 DirectX / DX12 / SDL3 / OpenAL 等 14 个运行时 DLL/HDLL） |
| `heaps` | `2.1.0` | 已安装至 `haxelib` |
| `format` | `3.8.0` | 已安装至 `haxelib` |
| `hldx` / `hlsdl` / `hlopenal` | `1.16.0` | 已安装至 `haxelib`（Windows DirectX + 跨平台 SDL/OpenGL + OpenAL） |

---

## 三、全量模块清单（共 84 个 `.hx` 源文件）

### 1. 构建脚本与入口（2 个 `.hx` + 5 套构建配置）

| 文件 | 用途 |
| :--- | :--- |
| `HeapsPort/src/Main.hx` | Heaps `hxd.App` 主入口（30 TPS 固定逻辑步长、可选 30/60/120 FPS 软件帧率上限防止 DX11 空转抢占 OBS/GPU、全局 UI 路由、输入/倍速/暂停/静音/重开、全部 7 章与特殊模式调度） |
| `HeapsPort/src/HeadlessVerify.hx` | **286 项端到端无头回归与资产完整性测试套件（286/286 PASS）** |
| `HeapsPort/compile_hl_dx.hxml` / `compile_hl_sdl.hxml` | Windows DirectX (`bin/mvz2_dx.hl`) 与 SDL/OpenGL (`bin/mvz2_sdl.hl`) 构建配置 |
| `HeapsPort/compile_js.hxml` / `compile_hl_c.hxml` | HTML5/WebGL 类型检查与输出、HashLink/C 原生 C 源码导出 |
| `HeapsPort/compile_test.hxml` | 无头测试套件构建配置（输出 `bin/headless_verify.hl`） |
| `HeapsPort/tools/package_release.ps1` / `package.bat` | 一键回归测试、双后端编译、自包含发布包组装与脱 `PATH` 双 GPU 实机冒烟测试 |

### 2. PVZEngine 核心运行时层（21 个 `.hx`）

- `src/pvzengine/base/` (5)：`CallbackSystem.hx`、`Definition.hx`、`NamespaceID.hx`、`PropertyMap.hx`、`PropertyModifier.hx`
- `src/pvzengine/level/` (13)：`Armor.hx`、`Buff.hx`、`Conveyor.hx`、`Damage.hx`、`Entity.hx`、`EntityBehaviour.hx`、`EntityDefinition.hx`、`EntityTypes.hx`、`LawnGrid.hx`、`LevelEngine.hx`、`SeedPack.hx`、`ShellRegistry.hx`、`StageDefinition.hx`
- `src/pvzengine/tools/` (3)：`FrameTimer.hx`、`Rng.hx`、`Vec3.hx`

### 3. MVZ2 数据解析、存档与导出资产层（6 个 `.hx`）

- `src/mvz2/data/` (6)：`MetaCatalog.hx`、`MetaLoader.hx`、`SaveManager.hx`、`TalkData.hx`、`TextWrap.hx`、`UnityAssetData.hx`

### 4. MVZ2 全章节玩法与模式层（19 个 `.hx`）

- 核心内容 (4)：`src/mvz2/vanilla/{Behaviours,PrologueStageRunner,VanillaContent,VanillaIDs}.hx`
- 全章节行为、神器、诅咒、升级与投射物 (10)：
  - `src/mvz2/vanilla/chapters/ChapterBootstrap.hx`
  - `src/mvz2/vanilla/chapters/ArtifactsAndCurses.hx`（33 神器 + 7 诅咒 + 3 难度规则）
  - `src/mvz2/vanilla/chapters/UpgradesAndProjectiles.hx`（12 商店升级器械 + 52 投射物）
  - `src/mvz2/vanilla/chapters/Ch1Extra.hx`（万圣夜扩充与科学怪人 Boss）
  - `src/mvz2/vanilla/chapters/Ch2Dream.hx`（梦境/梦魇、瘦长鬼影 7 命运 & 梦魇收割者）
  - `src/mvz2/vanilla/chapters/Ch3Castle.hx`（辉针城、鬼人正邪、凋灵 & 粉红凋灵）
  - `src/mvz2/vanilla/chapters/Ch4Mausoleum.hx`（神灵庙、音符盒共鸣、3 阶段巨人 & 蛇尾）
  - `src/mvz2/vanilla/chapters/Ch5Ship.hx`（圣辇船、弹性云/重力板/木扇、红龙 & 破甲板坠落）
  - `src/mvz2/vanilla/chapters/Ch6Palace.hx`（地灵殿、锁链解封 & 上锁宝箱）
  - `src/mvz2/vanilla/chapters/Ch7Mountain.hx`（妖怪之山、水流/洪水、克拉肯 & 陆海触手 & 通关）
- 全关卡与特殊模式调度 (5)：`src/mvz2/vanilla/stages/{AreaMechanics,EndlessRunner,IZombieRunner,MinigameRunners,StageRegistry}.hx`

### 5. Heaps 渲染、特效、音频、UI 与 HXSL 着色器层（36 个 `.hx`）

- **8 组 HXSL 着色器** (`src/mvz2/heaps/shaders/`)：
  - `EntityShader.hx`、`EntityShadowShader.hx`、`ParticleLightShader.hx`、`NightmareDarknessShader.hx`、`PoolShader.hx`、`ReverseShader.hx`、`SpotLightShader.hx`、`VolumeLightShader.hx`
- **渲染、音频与特效** (`src/mvz2/heaps/`)：
  - `AreaRenderer.hx`、`AssetBank.hx`、`AudioPlayer.hx`、`ChapterEffects.hx`、`EntityView.hx`、`EntityViewRegistry.hx`、`LevelRenderer.hx`、`LightingPass.hx`、`MapPortal.hx`、`UnityParticleSystem.hx`
- **完整游戏 UI** (`src/mvz2/heaps/`)：
  - `MainMenuUI.hx`、`MainlineUI.hx`、`WorldMapUI.hx`、`BlueprintChooserUI.hx`、`LevelHud.hx`、`FateChoiceUI.hx`、`TalkUI.hx`、`StageResultUI.hx`、`AlmanacUI.hx`、`StoreUI.hx`、`ArcadeUI.hx`、`ArchiveUI.hx`、`MusicRoomUI.hx`、`StatsAchievementsUI.hx`、`HelpManualUI.hx`、`OptionsDialogUI.hx`、`UserProfileUI.hx`、`CreditsUI.hx`

---

## 四、全量真实资产统计（`HeapsPort/res/`）

| 资产类别 | 数量 / 规格 | 自动化校验结果 |
| :--- | :--- | :--- |
| 原版 XML 配置与全章节剧情 | **41** 个 `.xml` | `MetaCatalog` / `MetaLoader` / `TalkDatabase` 全部直读，0 未解析图鉴标记 |
| 贴图与导出精灵表 | **1,221** 张 `.png`；`sprites.json` (81) + `sprites_extra.json` (1,069) = **1,150** 合并精灵表 | `UnityAssetDatabase.loadAll()` 全量加载通过 |
| 实体/Boss/地图/血条元数据 | `entity_visuals.json` **411** 条；`boss_anims.json` **9 套 Boss 骨骼 / 187 动作**；`mapmodels.json` **10** 张；`progressbars.xml` **8** 套；`characters.json` **30** 套立绘 | 全量零缺失校验通过 |
| 音效与背景音乐 | **437** 个 `.wav` + **218** 个 `.ogg`（含 `res/audio/music/` 全部 **50/50** BGM） | **437/437 WAV 均为标准 RIFF PCM16 (`fmt=1, bits=16`)**，OpenAL 零解码失败 |
| 高清中文字体 | `res/fonts/mvz2_cn.fnt`（**2,410** 字形） | 扫描全部 **41 XML + 84 `.hx` = 125 文件**，**0 缺字 (`missing=0`)** |

---

## 五、最终验证与发布产物记录

1. **Master 无头回归与资产校验（`haxe compile_test.hxml` + `C:\HaxeToolkit\hl\hl.exe bin\headless_verify.hl`）**：
   - 结果：**`286 / 286 PASS`，`0 FAIL`，退出码 `0`**
   - 覆盖 Wave 1 全部 142 项（序章 10 波通关、万圣夜 12 器械、1-11 科学怪人端到端 Boss 战）+ Wave 5 新增 144 项（118 关卡 / 10 区域 / 7 小推车 / 多层网格与护盾异常 / 33 神器 / 7 诅咒 / 3 难度 / 12 商店升级 / 52 投射物 / 其余 8 大 Boss + 粉红凋灵实战周期 / 6 小游戏 / 17 我是僵尸 / 7 无尽 JSON 存档恢复 / `MetaCatalog` 0 未解析标记 / `SaveManager` / `UnityAssetDatabase` / 437 WAV PCM16 / 50 BGM / 2,410 字形零缺字）。
2. **HTML5/WebGL 静态类型检查（`haxe compile_js.hxml --no-output`）**：
   - 结果：**退出码 `0`**（零编译错误）。
3. **双 GPU 后端独立编译、打包与脱 `PATH` 实机冒烟测试（`tools\package_release.ps1 -SmokeTest`）**：
   - 结果：**退出码 `0`**
   - 脱 `PATH` 实机 DirectX 冒烟测试（`dist\MVZ2_Windows\MVZ2.exe` / `hlboot.dat`）：**`Alive=True | StderrLen=0`**
   - 脱 `PATH` 实机 SDL/OpenGL 冒烟测试（`dist\MVZ2_Windows\MVZ2.exe mvz2_sdl.hl`）：**`Alive=True | StderrLen=0`**
4. **工作区洁净度校验**：
   - 原始 Unity `Assets/` 目录零修改；`HeapsPort/` 无临时调试文件残留。

### 发布产物明细

| 产物路径 | 大小 | 说明 |
| :--- | :--- | :--- |
| `HeapsPort/bin/headless_verify.hl` | `1.00 MB` (`1,046,523 B`) | 286 项无头全量回归测试字节码 |
| `HeapsPort/bin/mvz2_dx.hl` | `2.94 MB` (`3,085,617 B`) | Windows DirectX + OpenAL 字节码 |
| `HeapsPort/bin/mvz2_sdl.hl` | `2.96 MB` (`3,106,032 B`) | 跨平台 SDL/OpenGL + OpenAL 字节码 |
| `HeapsPort/dist/MVZ2_Windows/MVZ2.exe` | `0.13 MB` (`138,240 B`) | 免安装自包含启动器（含 `hlboot.dat` 2.94 MB + 14 Runtime DLL/HDLL + 完整 `res/`） |
| `HeapsPort/dist/MVZ2_HeapsPort_Windows.zip` | **`856.32 MB`** (`897,912,217 B`) | Windows 完整独立发布压缩包 |

### 启动与操作说明
- **推荐启动**：解压 `HeapsPort/dist/MVZ2_HeapsPort_Windows.zip` 后直接双击 `MVZ2.exe`（DirectX 默认），或执行 `MVZ2.exe mvz2_sdl.hl`（SDL/OpenGL 后端）；开发目录可直接运行 `HeapsPort/run.bat`。
- **常用键位**：`左键` 选关/收集红石/选卡/放置/铲除/推动梦魇夹墙，`右键`/`Esc` 取消选择或暂停，`1-8` 快捷选卡，`Q` 镐子，`E` 星之碎片大招，`T` 主动触发器械，`Space` 暂停，`F` 1x/2x 倍速，`A` 自动收集红石，`L` 昼夜光照，`M` 静音，`R` 重开。
