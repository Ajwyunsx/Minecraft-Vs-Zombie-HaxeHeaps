# Minecraft Vs Zombies 2 (MVZ2) — Haxe + Heaps + HashLink 1:1 移植版

基于原版 Unity 工程 **`MinecraftVsZombies2Unity (release-0.7)`** 与 **`PVZEngineUnity (release-0.7)`**，使用 **Haxe 4 + Heaps 2.1 + HashLink 1.16** 完整 1:1 重写移植的跨平台桌面端实现。

> 本仓库已包含**全部 Haxe 源码、构建/打包脚本与完整运行时资源 `res/`**，克隆后配置好 Haxe + HashLink 即可直接编译运行与打包独立 `.exe`（无需 Unity 编辑器）。

---

## 一、项目特性与 1:1 复刻范围

### 1. 完整玩法与关卡内容（MVZ2 Release-0.7 全量）
- **核心引擎 (`src/pvzengine/`)**：30 TPS 固定逻辑步长、多层草坪网格（主位 / 承载位 / 保护位 / 升级位 / 工具位）、护盾与头盔护甲分层吸收、地形海拔 (`groundY`) 与水域/斜坡/悬空规则、寒冷/冰冻（火焰立即解冻）/睡眠/石化/魅惑异常状态、手动触发器械 (`[T]`)、传送带、18 种材质受击音效系统 (`ShellRegistry`)。
- **全部 8 大章节 & 118 关卡** (`StageRegistry` 直读 `res/metas/stages.xml`)：
  - 序章（白昼草坪）+ 7 大主线章节（万圣夜 / 梦境与噩梦世界 / 辉针城 / 梦殿大祀庙 / 圣辇船 / 地灵殿 / 妖怪之山），每章完整 1~11 关 + 无尽模式。
  - **全部 9 大 Boss（含粉红凋灵）**：科学怪人的怪物（二阶段钢铁形态）、瘦长鬼影（全部 7 种命运抉择弹窗）→ 梦魇收割者（黑幕与夹墙反推）、鬼人正邪（画面反转波与天邪鬼布）、凋灵 & 粉红凋灵、巨人（3 阶段 + 蛇尾 + 音符盒击晕）、红龙（龙息 + 木扇反弹大火球 + 船板击碎）、上锁的箱子（蓝图锁链锁定与解封）、克拉肯（3 阶段 + 陆海触手 + 洪流抽水 + 通关演职员表）。
  - **全部特殊模式**：6 个章节小游戏（打幽灵 / 打砖块 / 大麻烦小僵尸 / UFO 闪电战 / 重型武器 / 原始之力）、7 场 Boss 复仇战、17 关「我是僵尸」解谜（含双无尽）、7 章无尽模式（支持完整 JSON 布局与旗数存档续打）。
  - **全量扩展机制**：33 件制品（Artifacts）、7 个 Boss 诅咒（Curses）、3 档难度（简单/普通/困难）、12 种商店升级器械、52 种投射物、7 章专属小推车。

### 2. 完整 1:1 UI、着色器与视听表现
- **14 套外围与局内 UI**：主菜单与地下室（动态章节窗景）、幻想乡枢纽 + 全 8 张可拖动/缩放世界大地图（含下界传送门转场、章节转盘、梦境钥匙、噩梦盒）、剧情对话系统（30 套立绘 + CJK 自动换行）、选卡与制品/诅咒/难度侧栏、图鉴（231 条目公式动态解析）、香霖堂/村庄商店（25 商品 + 槽位升级）、音乐室（43 曲目黑胶可视化）、剧情档案室（238 段对话回放）、街机游戏箱（28 关）、统计与 14 项成就 + 弹窗提示、选项与局内暂停菜单、多玩家档案管理、图文帮助手册、命运抉择弹窗、通关奖励/笔记/失败结算界面、通关演职员表。
- **8 组 HXSL GPU 着色器** (`src/mvz2/heaps/shaders/`)：实体着色栈（受击/烧焦溶解/HSV/灰度/2D 光照图）、动态受光阴影、受光粒子、水面波纹焦散 (`PoolShader`)、梦魇黑幕 (`NightmareDarknessShader`)、体积光柱 (`VolumeLightShader`)、画面反转冲击波 (`ReverseShader`)、聚光灯 (`SpotLightShader`)。
- **全量导出资源 (`res/`)**：41 份 XML、1,221 张贴图、411 实体/护甲关节拼装 (`entity_visuals.json`)、9 套 Boss 骨骼 / 187 条 Unity 动画曲线 (`boss_anims.json`)、50 首 BGM、611 组 SFX（**437/437 WAV 已转为标准 16-bit PCM** 兼容 OpenAL）、24px 高清中文字体（2,410 字形，全仓 0 缺字）。
- **性能优化与 OBS 录屏友好**：内置 **30 / 60 / 120 FPS** 可选软件帧率上限（默认 **60 FPS**，可在选项/暂停菜单随时切换），防止 DirectX 11 窗口模式下 VSync 失效导致上千帧空转抢占 GPU 队列与 OBS 编码器；并针对实体阴影共享、血条/HUD/悬停提示做了脏检查防每帧重绘。

> 更详细的逐模块迁移记录与 286 项测试覆盖清单见 [MIGRATION_CHECKLIST.md](./MIGRATION_CHECKLIST.md)。

---

## 二、仓库目录结构

```text
.
├── src/                        # 84 个 Haxe 源文件
│   ├── Main.hx                 # Heaps hxd.App 主入口（UI 路由、30 TPS 逻辑步长、30/60/120 FPS 控帧）
│   ├── HeadlessVerify.hx       # 286 项端到端无头自动化回归与资源完整性测试套件
│   ├── pvzengine/              # PVZEngine 核心运行时（base / level / tools，21 个文件）
│   └── mvz2/
│       ├── data/               # XML/JSON 解析、图鉴目录、存档、CJK 换行（6 个文件）
│       ├── vanilla/            # 全部 7 章 + 升级 + Boss + 关卡/小游戏/无尽/IZ 逻辑（19 个文件）
│       └── heaps/              # Heaps 渲染器、音效、14 套 UI、8 组 HXSL 着色器（36 个文件）
├── res/                        # 运行时完整游戏资产（克隆即可直接运行与打包）
│   ├── metas/                  # 41 份原版 XML 配置与全 8 章剧情对话
│   ├── exported/               # 48 份导出 JSON（精灵切图、实体拼装、Boss 动画曲线、地图模型等）
│   ├── fonts/                  # 24px 高清中文字体图集 mvz2_cn.png + mvz2_cn.fnt
│   ├── sprites/                # 1,221 张 PNG 贴图
│   └── audio/                  # 50 首 BGM (music/) + 611 组 SFX (sfx/)，WAV 均已转 PCM16
├── tools/                      # 环境配置、发布打包、字体烘焙与 Unity 资源导出脚本
│   ├── setup_env.ps1           # 自动检测 Haxe/HashLink 并安装所需 haxelib
│   ├── package_release.ps1     # 一键回归测试 + 双后端编译 + 独立免环境打包 + 实机冒烟测试
│   ├── bake_cn_font.ps1        # 扫描全部 XML 与 .hx 重新烘焙高清中文字体（防 '?' 缺字）
│   ├── export_unity_assets.py  # 从原版 Unity 导出基础精灵切图与动画（仅二次提取时需要）
│   ├── port_all_assets.py      # 全量同步原版素材并自动转码 PCM16 WAV（仅二次提取时需要）
│   ├── export_entity_visuals.py# 递归解析 Unity Prefab 导出 entity_visuals.json
│   └── export_boss_anims.py    # 导出 Ch2–Ch7 全部 Boss .anim 动画曲线
├── compile_hl_dx.hxml          # Windows DirectX 11 + OpenAL 构建配置 -> bin/mvz2_dx.hl
├── compile_hl_sdl.hxml         # 跨平台 SDL3/OpenGL + OpenAL 构建配置 -> bin/mvz2_sdl.hl
├── compile_test.hxml           # 无头回归测试构建配置 -> bin/headless_verify.hl
├── compile_js.hxml             # HTML5/WebGL 构建与类型检查配置 -> bin/mvz2.js
├── compile_hl_c.hxml           # HashLink/C 原生 C 源码导出配置 -> build/hlc/mvz2.c
├── setup_env.bat               # Windows 一键环境检查与依赖安装入口
├── run.bat                     # Windows 开发模式一键编译并启动 (DirectX)
├── package.bat                 # Windows 一键打包独立发行版并执行实机冒烟测试
└── MIGRATION_CHECKLIST.md      # 完整迁移与验收报告
```

---

## 三、开发与打包前需要准备的环境和依赖（具体清单）

### 1. 必备基础工具链（开发运行 & Windows 独立打包必须安装）

| 组件 | 推荐/已验证版本 | 用途 | 获取方式 / 默认安装路径 |
| :--- | :--- | :--- | :--- |
| **Haxe** | **`4.3.7`** (`>= 4.3`) | Haxe 编译器与 `haxelib` 包管理器 | [haxe.org/download](https://haxe.org/download/)，Windows 默认装至 `C:\HaxeToolkit\haxe\` 并加入 `PATH` |
| **HashLink 运行时** | **`1.16.0`** (Windows x64) | 提供 `hl.exe` 虚拟机以及独立打包所需的 14 个原生 `.dll`/`.hdll` 运行库 | [hashlink.haxe.org](https://hashlink.haxe.org/) 或 GitHub Releases，解压至 **`C:\HaxeToolkit\hl\`**（或设置环境变量 `HASHLINK` 指向该目录） |

### 2. 必备 Haxelib 库（可通过 `setup_env.bat` 自动安装）

| Haxelib 名称 | 已验证版本 | 作用 |
| :--- | :--- | :--- |
| **`heaps`** | `2.1.0` | 核心 2D/3D 引擎、HXSL 着色器与资源框架（安装时自动带出依赖 `format 3.8.0`） |
| **`hldx`** | `1.16.0` | Windows DirectX 11/12 渲染与窗口后端（Windows 默认后端） |
| **`hlsdl`** | `1.16.0` | SDL3 + OpenGL 渲染与窗口后端（Windows 备选后端 / Linux & macOS 跨平台后端） |
| **`hlopenal`** | `1.16.0` | OpenAL 音频播放后端（播放 BGM 与 SFX） |

手动安装命令（或直接双击 `setup_env.bat`）：
```powershell
haxelib install heaps 2.1.0 --always
haxelib install hldx 1.16.0 --always
haxelib install hlsdl 1.16.0 --always
haxelib install hlopenal 1.16.0 --always
```

### 3. 可选工具（仅特定需求时需要）

| 组件 | 何时需要 | 说明 |
| :--- | :--- | :--- |
| **Windows PowerShell + 系统字体「微软雅黑 (`Microsoft YaHei`)」** | 修改了中文文本或 XML 对话，需要重新烘焙 `mvz2_cn.fnt` 时 | `tools\bake_cn_font.ps1` 调用 .NET `System.Drawing` 自动扫描 `res/metas/**/*.xml` 与 `src/**/*.hx` 生成 24px 高清字库 |
| **Python 3.8+**（仅需标准库，零第三方 pip 包） | 需要从原版 Unity `Assets/` 重新提取/增量同步素材时 | 用于运行 `tools\port_all_assets.py`、`export_entity_visuals.py`、`export_boss_anims.py`、`export_unity_assets.py` |
| **Visual Studio 2019 / 2022（含 C++ 桌面开发工具集）** | 仅当你希望使用 `compile_hl_c.hxml` 编译为纯原生 C/EXE（而非 `hl.exe + hlboot.dat` 字节码打包）时需要 | 默认 Windows 打包走 HashLink 官方标准 `MVZ2.exe + hlboot.dat` 方案，**不需要安装 Visual Studio** |

---

## 四、快速开发运行与自动化测试

### 1. 一键环境初始化
```bat
setup_env.bat
```
会自动检查 `haxe`、`hl.exe`、全部核心 DLL，并补齐缺失的 `heaps` / `hldx` / `hlsdl` / `hlopenal`。

### 2. 编译并运行游戏
- **DirectX 11 默认模式（推荐）**：直接双击 `run.bat`，或在终端执行：
  ```powershell
  haxe compile_hl_dx.hxml
  hl bin\mvz2_dx.hl
  ```
- **SDL3 / OpenGL 兼容模式**（部分核显/驱动下若 DirectX 异常，或跨平台运行）：
  ```powershell
  haxe compile_hl_sdl.hxml
  hl bin\mvz2_sdl.hl
  ```

### 3. 运行 286 项无头全量验证（逻辑 + Boss + 资产 + PCM16 音频 + 零缺字）
```powershell
haxe compile_test.hxml
hl bin\headless_verify.hl
```
全部通过时会输出 `ALL HEADLESS VERIFICATION TESTS PASSED!` 并以退出码 `0` 结束。

---

## 五、详细打包指南（发给他人免环境直接运行）

### 1. 一键打包命令（Windows 独立便携版 + ZIP）

直接双击 **`package.bat`**，或在仓库根目录运行 PowerShell：

```powershell
# 完整流程：跑 286 项无头测试 -> 编译 DX + SDL -> 组装 dist\MVZ2_Windows\ -> 脱 PATH 双后端实机冒烟测试 -> 压缩 ZIP
powershell -ExecutionPolicy Bypass -File tools\package_release.ps1 -SmokeTest

# 常用可选参数：
#   -NoZip          跳过约 856 MB 的 ZIP 压缩（仅生成 dist\MVZ2_Windows\ 目录，速度极快）
#   -SkipTests      跳过 HeadlessVerify 回归测试
#   -Renderer sdl   让双击 MVZ2.exe 默认启动 SDL/OpenGL 版而非 DirectX 版
#   -RebuildFont    打包前先重新运行 tools\bake_cn_font.ps1 烘焙中文字体
#   -Target web     额外编译 HTML5/WebGL 版到 dist\MVZ2_Web\（也支持 -Target all）
```

### 2. 独立发布包 (`dist/MVZ2_Windows/`) 里具体需要打包哪些东西？

如果要手动打包或做安装器（Inno Setup / NSIS / 7z 自解压），**缺一不可的完整文件清单**如下（均由 `tools\package_release.ps1` 自动组装）：

#### (1) 启动器与编译后的游戏字节码（4 个核心文件）
| 文件 | 来源 | 必须性 | 说明 |
| :--- | :--- | :--- | :--- |
| **`MVZ2.exe`** | 复制自 `C:\HaxeToolkit\hl\hl.exe` | **必须** | HashLink 官方独立打包约定：启动器会自动加载同目录的 `hlboot.dat` |
| **`hlboot.dat`** | 复制自 `bin\mvz2_dx.hl`（默认 DX）或 `bin\mvz2_sdl.hl` | **必须** | 双击 `MVZ2.exe` 时自动执行的主字节码（约 3.09 MB） |
| **`mvz2_dx.hl`** + `启动游戏_DirectX.bat` | `haxe compile_hl_dx.hxml` | 推荐保留 | 供用户显式切换 DirectX 11 渲染后端 |
| **`mvz2_sdl.hl`** + `启动游戏_OpenGL.bat` | `haxe compile_hl_sdl.hxml` | 推荐保留 | 供用户显式切换 SDL3/OpenGL 兼容后端（约 3.11 MB） |

#### (2) HashLink 1.16.0 原生运行库 DLL / HDLL（共 14 个，全部来自 `C:\HaxeToolkit\hl\`）
> 目标机器**无需安装 Haxe、HashLink 或任何额外环境**，全靠以下 14 个原生动态库与 `MVZ2.exe` 放在同一目录即可运行：

| 文件名 | 大小 | 所属模块 | 作用 |
| :--- | ---: | :--- | :--- |
| **`libhl.dll`** | ~480 KB | HashLink 核心 | HashLink 虚拟机核心运行时（**缺之无法启动**） |
| **`vcruntime140.dll`** | ~179 KB | VC++ Runtime | Visual C++ 运行库（保证干净 Windows 电脑不报缺 DLL） |
| **`directx.hdll`** | ~52 KB | DirectX 后端 | `hldx` DirectX 11 渲染与窗口绑定 |
| **`dx12.hdll`** | ~36 KB | DirectX 后端 | DirectX 12 绑定（随 HashLink 1.16 提供） |
| **`dxcompiler.dll`** | ~17.8 MB | DirectX 着色器 | DirectX Shader Compiler 运行时（编译 8 组 HXSL→HLSL 着色器**必需**） |
| **`dxil.dll`** | ~1.49 MB | DirectX 着色器 | DXIL 着色器校验库（与 `dxcompiler.dll` 配套） |
| **`sdl.hdll`** | ~57 KB | SDL/OpenGL 后端 | `hlsdl` 渲染与窗口绑定 |
| **`SDL3.dll`** | ~2.84 MB | SDL/OpenGL 后端 | SDL3 原生库（使用 OpenGL/SDL 后端时**必需**） |
| **`openal.hdll`** | ~41 KB | 音频后端 | `hlopenal` 音频绑定 |
| **`OpenAL32.dll`** | ~3.83 MB | 音频后端 | OpenAL Soft 音频混音与播放库（**缺之无声音或启动报错**） |
| **`fmt.hdll`** | ~657 KB | 媒体解码 | PNG 贴图、OGG 音频、压缩格式原生解码（**必需**） |
| **`heaps.hdll`** | ~236 KB | Heaps 引擎 | Heaps 引擎底层加速库 |
| **`ui.hdll`** | ~19 KB | 系统弹窗 | HashLink 原生 Windows 对话框与异常提示 |
| **`uv.hdll`** | ~288 KB | 系统 I/O | libuv 异步 I/O 运行库 |

#### (3) 游戏运行时资源目录 `res/`（必须完整保持相对路径！）
`MVZ2.exe` 通过 `hxd.Res.initLocal()` 直接读取同目录下的 `res/`，打包时必须原样包含以下 5 个子目录（总计约 917 MB）：
- **`res/metas/`**（41 个 `.xml`）：关卡表、实体/护甲/神器/诅咒/图鉴/商店/成就/音乐/演职员表与全 8 章剧情对话。
- **`res/exported/`**（48 个 `.json`）：`sprites.json`、`sprites_extra.json`、`entity_visuals.json`、`boss_anims.json`、`mapmodels.json`、`characters.json` 以及全部动画/预制体导出清单。
- **`res/fonts/`**（2 个文件）：`mvz2_cn.fnt` + `mvz2_cn.png`（2048×2048，24px 高清中文字体）。
- **`res/sprites/`**（1,221 张 `.png`）：全部章节场景、器械、怪物、Boss、特效、UI、大地图与立绘贴图。
- **`res/audio/`**（`music/` 50 首 BGM + `sfx/` 611 组音效）：全部音频文件（注意所有 `.wav` 均为标准 16-bit PCM）。

#### (4) 打包时**绝对不要**打进发布包的文件
- 玩家个人本地存档与设置：`mvz2_save.json`、`mvz2_options.json`、`mvz2_store_save.json`、`mvz2_users.json`（游戏首次运行时会在 exe 同目录自动生成）。
- 临时目录与源码缓存：`res/.tmp/`、`tools/__pycache__/`、`bin/headless_verify.hl`。

### 3. 打包完成后如何验证？
使用 `tools\package_release.ps1 -SmokeTest` 时，脚本会**临时剥离 `PATH` 中的 `HaxeToolkit` 和 `HashLink` 路径**，然后独立启动打包好的 `dist\MVZ2_Windows\MVZ2.exe`（DirectX）与 `MVZ2.exe mvz2_sdl.hl`（SDL/OpenGL）各 3 秒，校验进程存活且 `stderr` 长度为 `0`，从而 100% 证明发给没有装 Haxe 的电脑也能直接运行。

### 4. 其他目标平台打包说明
- **HTML5 / WebGL (`compile_js.hxml`)**：
  - 支持 `haxe compile_js.hxml --no-output` 快速做全量类型检查。
  - 注意：`Main.hx` 在非 HashLink 环境下走 `hxd.Res.initEmbed()`（会将 `res/` 内嵌进 JS），由于完整无损音频 + 贴图总计约 917 MB，**若真要部署网页版，建议先将 `res/audio/music/*.wav` 全部转为 `.ogg`/`.mp3`（可将音频体积从 780 MB 压至 ~60 MB）或改为 `hxd.Res.initPak()` 分包加载**，并通过本地 HTTP 服务器提供 `dist/MVZ2_Web/index.html`。
- **HashLink/C 原生 C 源码导出 (`compile_hl_c.hxml`)**：
  - 执行 `haxe compile_hl_c.hxml` 会在 `build/hlc/mvz2.c` 生成完整 C 源码，随后可在 Visual Studio 中链接 HashLink 1.16 的 `libhl.lib`、`directx.lib`、`openal.lib`、`fmt.lib`、`heaps.lib` 编译成不依赖 `hlboot.dat` 的纯原生 C 可执行文件。

---

## 六、二次开发与打包踩坑注意事项

1. **新增中文文字后必须重新烘焙字体（否则游戏里显示 `?`）**
   - 修改 `src/**/*.hx` 或 `res/metas/**/*.xml` 新增任何汉字/标点后，务必执行：
     ```powershell
     powershell -ExecutionPolicy Bypass -File tools\bake_cn_font.ps1
     ```
   - 然后跑一次 `hl bin\headless_verify.hl`，末尾会自动检查全仓 100% 字符覆盖（`missing=0`）。
2. **新增或替换 `.wav` 音效/BGM 必须为标准 16-bit PCM (`fmt=1, bits=16`)**
   - Heaps 的 `hxd.snd.WavData` **不支持 32-bit IEEE Float WAV (`fmt=3`) 和 8-bit WAV**，混入后会导致该音乐静音或解码失败。
   - 若替换了原版音频，可运行 `python tools\port_all_assets.py` 自动扫描并无损转换为标准 16-bit PCM WAV，并由 `HeadlessVerify` 校验 `437/437 PCM16`。
3. **重编前先清理旧 `.hl` 字节码**
   - `package_release.ps1` 会自动清理 `bin\*.hl`；手动编译时如果报错，请勿直接运行残留的旧 `bin\mvz2_dx.hl`。
4. **OBS 录屏推荐配置**
   - 游戏内置 **30 / 60 / 120 FPS** 帧率上限（默认 **60 FPS**，在「选项 / 暂停菜单 → 常规设置 → 帧率上限」切换），可避免高刷屏幕下 DX11 无上限跑帧抢占显卡导致 OBS 掉帧。
   - 录屏推荐使用 **60 FPS 或 30 FPS** 档位，OBS 优先选择「游戏捕获」或「窗口捕获 → Windows 10 (1903 及以上) WGC」。

---

## 七、操作按键说明

| 按键 / 操作 | 功能 |
| :--- | :--- |
| **鼠标左键** | 选卡 / 放置器械 / 收集红石、宝石与星之碎片 / 点击界面与对话 / 推动梦魇夹墙 |
| **鼠标右键** | 取消当前手持蓝图/工具；在大地图上**按住右键拖动视角** |
| **鼠标滚轮** | 世界大地图缩放、主菜单上下楼切换、图鉴/商店/档案/音乐室列表滚动 |
| **`1` ~ `9`、`0`** | 快速选择顶部 1~10 号器械蓝图槽 |
| **`Q`** | 铁镐（挖除已放置器械） |
| **`E`** | 星之碎片（激发器械大招） |
| **`T`** | 手动触发模式（驱动可手动触发器械，如雷鸣鼓、木风扇、砖块加农炮、弹射器、核弹等） |
| **`F`** | 切换 1x / 2x 战斗倍速 |
| **`A`** | 开关自动收集红石 |
| **`L`** | 切换昼夜 2D 光照模式 |
| **`M`** | 全局静音开关 |
| **`R`** | 快速重新开始当前关卡 |
| **`Space` / `Esc`** | 打开/关闭暂停菜单、返回上一级或跳过剧情对话 |

---

## 八、致谢与声明

- 本项目为基于开源 Unity 项目 **`MinecraftVsZombies2Unity (release-0.7)`** 与 **`PVZEngineUnity (release-0.7)`** 的 Haxe + Heaps 移植学习与复刻工程，游戏玩法设计、剧情文本、美术贴图与音频素材版权均归原版《Minecraft Vs Zombies 2》作者及相关版权方所有。
