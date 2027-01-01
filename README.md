<div align="center">

# 🐉 MHWildsSteamPresence

**《怪物猎人：荒野》Steam 好友列表实时状态显示 Mod**  
*Real-time Steam Friends Rich Status for Monster Hunter Wilds (REFramework)*

<p>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/actions/workflows/build.yml">
    <img src="https://github.com/Emptysky281/MHWildsSteamPresence/actions/workflows/build.yml/badge.svg?branch=main" alt="Build Status">
  </a>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/releases/latest">
    <img src="https://flat.badgen.net/github/release/Emptysky281/MHWildsSteamPresence?label=Release&color=blue" alt="Latest Release">
  </a>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/releases">
    <img src="https://flat.badgen.net/github/assets-dl/Emptysky281/MHWildsSteamPresence?label=Downloads&color=green" alt="Downloads">
  </a>
  <img src="https://flat.badgen.net/static/Game/MH%20Wilds%20(2246340)/orange" alt="Monster Hunter Wilds">
  <img src="https://flat.badgen.net/static/Platform/Windows%20x64/0078D6" alt="Windows x64">
  <a href="https://www.nexusmods.com/monsterhunterwilds/mods/5791">
    <img src="https://flat.badgen.net/static/Nexus%20Mods/5791/da8e35" alt="Nexus Mods">
  </a>
  <a href="LICENSE">
    <img src="https://flat.badgen.net/static/License/MIT/green" alt="MIT License">
  </a>
</p>

<p>
  <b>简体中文</b> • <a href="README_EN.md">English</a>
</p>

<p>
  <a href="#-效果预览">效果预览</a> •
  <a href="#-核心特性">核心特性</a> •
  <a href="#-快速安装">快速安装</a> •
  <a href="#-配置与自定义">配置与自定义</a> •
  <a href="#-更新日志">更新日志</a> •
  <a href="#-技术架构">技术架构</a> •
  <a href="#-从源码编译">从源码编译</a> •
  <a href="#-常见问题">常见问题</a>
</p>

</div>

---

让你的 Steam 好友一眼看到你在《怪物猎人：荒野》里正在做什么——**正在讨伐哪条龙、任务类型（主线/自由/调查/活动/斗技）、当前队伍人数、正在使用的武器、是否在大集会所闲逛、正在哪张地图调查，还是在锻炼区域练招或野外遭遇战**。

> [!NOTE]
> 本项目的 Steam 客户端通信方案灵感源自《怪物猎人：世界》的 `MHWSteamPresence`，面向《怪物猎人：荒野》与 REFramework 从零重新设计与开源实现。

---

## ✨ 效果预览

当你在游戏中游玩时，你的 Steam 好友列表将实时呈现对应状态：

```text
● 你的 Steam 昵称
  游戏中 · MH荒野 - 狩猎锁刃龙中(4/4) · 太刀
```

| 🎮 游戏内场景 | 💬 中文版显示效果 (`ZH`) | 🌍 英文版显示效果 (`EN`) |
| :--- | :--- | :--- |
| **自由 / 调查任务（显示任务名与类型）** | `MH荒野 - 自由·黑炎的咆哮(2/4) · 太刀` | `MHWilds - Optional: Roar of the Black Flame (2/4) · LS` |
| **活动任务（默认隐藏前缀，直接显示任务名）** | `MH荒野 - 走出孤独，名为自由(1/4) · 笛子` | `MHWilds - Free from Solitude (1/4) · HH` |
| **狩猎任务（替换为目标怪物）** | `MH荒野 - 狩猎锁刃龙中(4/4) · 盾斧` | `MHWilds - Hunting Arkveld (4/4) · CB` |
| **大地图野外遭遇大型怪物交战** | `MH荒野 - 野外讨伐煌雷龙中(1/4) · 弓` | `MHWilds - Hunting Rey Dau (1/4) · Bow` |
| **在大集会所挂机 / 聚会** | `MH荒野 - 在大集会所闲逛中... · 笛子` | `MHWilds - Chilling in Grand Hub · HH` |
| **在各区域大地图探索调查** | `MH荒野 - 在天堑沙原调查中 · 大剑` | `MHWilds - Exploring Windward Plains · GS` |
| **锻炼区域 / 大本营 / 帐篷** | `MH荒野 - 在锻炼区域练招中... · 虫棍` | `MHWilds - Practicing in Training Area · IG` |
| **标题界面 / 选人 / 读盘中** | `Monster Hunter Wilds` | `Monster Hunter Wilds` |

> [!TIP]
> Steam 客户端对 `game_extra_info` 存在 **63 个 UTF-8 字节** 长度上限（1 个汉字占 3 字节）。本 Mod 会在 UTF-8 字符边界自动安全截断（绝不产生乱码），并在游戏内 REFramework 菜单中实时显示当前字节占用 `XX / 63`。

---

## 🌟 核心特性

| 特性 | 说明 |
| :--- | :--- |
| 🎯 **完整状态追踪** | 支持主线/自由/调查/实地调查/配信活动/斗技/挑战/支线等全类型任务真实标题、目标怪物、实时队伍人数（`players/maxPlayers`）、主副武器、大集会所（`ST502`）、各大地图探索与大本营、锻炼区域、帐篷、钓鱼、滚木桶、干饭、撸猪等。 |
| 🌍 **原生中英双语 & 一键切换 (`v1.3.0`)** | 提供独立的 **中文版 (`MHWildsSteamPresence-ZH.zip`)** 与 **英文版 (`MHWildsSteamPresence-EN.zip`)**，共用同一套核心代码；可在游戏内菜单一键切换 `English (EN)` / `中文 (ZH)`，英文版自带纯英文 ImGui 界面、英文状态文案与 14 武器英文简称。 |
| 🎨 **游戏内全量可视化自定义** | 按 `Insert` 打开 REFramework 菜单即可直接下拉/检索编辑**全部区域地图**、**全部大型怪物**、**全部 14 种武器**以及**各任务类型前缀**（支持留空隐藏前缀，如活动任务默认无前缀直接显示任务名），修改即实时生效并自动保存。 |
| 🦖 **野外遭遇战识别** | 即使未接任务，在大地图探索时与大型怪物交战也能自动识别并显示正在讨伐的目标怪物。 |
| 🧩 **零额外 Mod 依赖** | 仅需 [REFramework](https://github.com/praydog/REFramework)，无需安装 `_CatLib` 或 `reframework-d2d`。 |
| 🎛️ **INI 热重载 + 实时调试** | 支持手动编辑 `MHWildsSteamPresence.ini` 保存后 **1~2 秒自动热重载**；内置 `Debug Inspector` 实时查看当前地图枚举、任务标题来源、字节占用与 Steam 上报状态。 |
| 🛡️ **集会在线状态完整保留 & 安全保护** | 上报状态时自动读取并透传当前 Steam 集会 ID（`game_data_blob.lobby`）、`game_flags`、`owner_id` 与 `client_os_type`，且默认不清空游戏原生 Rich Presence，**完全不影响队友搜索/直连集会与 Steam 好友邀请**；运行时通过 PE/RTTI 动态校验 `steamclient64.dll` 虚表槽位，检测到游玩其他游戏时绝不覆盖。 |

---

## 📦 快速安装

### 前置条件
- Steam 正版 **Monster Hunter Wilds**（AppID `2246340`）
- 已安装 [REFramework](https://github.com/praydog/REFramework)（游戏根目录存在 `dinput8.dll`）

### 方法一：直接下载 Release / Nexus Mods（推荐）

1. 前往 [**GitHub Releases**](https://github.com/Emptysky281/MHWildsSteamPresence/releases/latest) 或 [**Nexus Mods**](https://www.nexusmods.com/monsterhunterwilds/mods/5791) 按语言选择下载：
   - **中文版**：`MHWildsSteamPresence-ZH.zip`（默认中文文案与中文配置）
   - **English Edition**：`MHWildsSteamPresence-EN.zip`（Pure English status templates, English ImGui UI & English aliases）
   - *注：两个版本共用同一套程序，随时可在游戏内菜单一键切换 `English (EN)` / `中文 (ZH)` 或在 INI 中修改 `Language=en` / `Language=zh`。*
2. 将压缩包内的 `reframework` 文件夹直接解压覆盖到游戏根目录（与 `MonsterHunterWilds.exe` 同级）：

```text
MonsterHunterWilds/
├── dinput8.dll                                  # REFramework
├── MonsterHunterWilds.exe
└── reframework/
    ├── autorun/
    │   └── MHWildsSteamPresence.lua             # 状态采集 + INI 热重载 + ImGui 菜单
    ├── data/
    │   └── MHWildsSteamPresence/
    │       └── MHWildsSteamPresence.ini         # 配置文件（UTF-8）
    └── plugins/
        └── MHWildsSteamPresence.dll             # 原生 C++ Steam IPC 插件
```

3. 启动游戏即可自动生效！按 `Insert` 可在 `Script Generated UI` → `MHWilds Steam Presence` 中查看连接状态与实时预览。

### 方法二：PowerShell 一键安装（源码构建用户）

```powershell
# 自动编译并打包
.\scripts\build.ps1

# 自动检测 Steam 荒野安装路径并部署（保留已有自定义 INI）
.\scripts\install.ps1
```

---

## ⚙️ 配置与自定义

配置文件位于 `reframework/data/MHWildsSteamPresence/MHWildsSteamPresence.ini`（**请保持 UTF-8 编码**），修改保存后无需重启游戏，约 1~2 秒内自动热重载；也可以直接在游戏内按 `Insert` 打开 REFramework 菜单可视化自定义所有区域、怪物、武器与任务类型名称。

### 常用开关与自定义方式

- **游戏内可视化自定义（推荐）**：按 `Insert` → `Script Generated UI` → `MHWilds Steam Presence`，直接展开：
  - `区域名称自定义 (Custom Locations)`：列出游戏内全部地图/大集会所/锻炼区域/帐篷，支持一键定位当前区域并自定义显示文案
  - `怪物/龙名称自定义 (Custom Monsters)`：列出全部大型怪物，支持关键字筛选与自定义讨伐称呼
  - `武器名称自定义 (Custom Weapons)`：列出全部 14 种武器，自定义简称或趣味名称
  - `任务类型名称自定义 (Custom Quest Types)`：自由修改各任务类型前缀；**留空即隐藏前缀**（例如 `活动任务` 默认留空直接显示任务名，`调查任务` 显示 `调查·`，`自由任务` 显示 `自由·`）
- 想把任务名直接替换成 **`狩猎xxx中`**：将 `ReplaceQuestWithTarget=1`
- 想在任务名前自动加上 **`自由·` / `调查·` / `主线·`**：将 `ShowQuestType=1`
- 想关闭武器后缀：将 `ShowWeapon=0`
- 想自由修改前缀腾出更多中文字数：编辑 `InQuestFormat` / `LocationFormat`（例如将 `MH荒野 - ` 缩短为 `荒野 - ` 或直接去掉）

<details>
<summary><b>📋 展开查看全部 <code>[General]</code> 配置项</b></summary>

| 键名 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `Language` | `zh` / `en` | 界面与动态状态文案语言（`zh` 中文 / `en` English，支持游戏内菜单一键切换） |
| `Enabled` | `1` | `1` 启用，`0` 暂停并恢复默认游戏名 |
| `PollMs` | `500` | 游戏状态轮询间隔（毫秒，范围 `200..10000`） |
| `ClearRichPresence` | `0` | 默认 `0` 保留游戏原生 Steam Rich Presence（确保好友加入/集会搜索不受影响）；仅在需要强制隐藏游戏自带副行状态时设为 `1` |
| `InQuestFormat` | `MH荒野 - {quest}({players}/{maxPlayers})` | 任务中的显示模板 |
| `ReplaceQuestWithTarget` | `0` | `1` 时若存在目标怪物，将 `{quest}` 替换为 `狩猎xxx中` |
| `ShowQuestType` | `0` | `1` 时自动在 `{quest}` 前附加 `{questType}·`（若该类型前缀为空则不附加） |
| `ShowFieldCombat` | `1` | 非任务野外遭遇大型怪物交战时显示讨伐目标 |
| `FieldCombatFormat` | `MH荒野 - 野外讨伐{targets}中({players}/{maxPlayers})` | 野外交战显示模板 |
| `ShowLocation` | `1` | 不在任务中时显示当前大集会所 / 地图调查 / 大本营 |
| `ShowActivity` | `1` | 显示帐篷整备、钓鱼、滚木桶、干饭、撸猪等特殊活动 |
| `LocationFormat` | `MH荒野 - {location}` | 非任务位置显示模板 |
| `ShowWeapon` | `1` | 自动在末尾追加 ` · {weapon}`（模板中已有 `{weapon}` 时不重复） |
| `IdleText` | `Monster Hunter Wilds` | 标题界面、选人界面、读盘中或关闭位置显示时的文字 |

</details>

<details>
<summary><b>🏷️ 展开查看全部模板占位符与自定义别名分段</b></summary>

#### 可用占位符
| 占位符 | 含义 |
| :--- | :--- |
| `{quest}` | 最终任务显示文本（受 `ReplaceQuestWithTarget` 与 `ShowQuestType` 控制） |
| `{title}` | 任务原名（已清除富文本标签，支持 `[QuestAlias]`） |
| `{questType}` | 任务类型简称（主线/自由/调查/实地调查/活动/斗技/挑战/支线，支持 `[QuestTypeAlias]`） |
| `{targets}` | 目标怪物名，多怪以 `、` 连接（支持 `[MonsterAlias]`） |
| `{hunt}` | `狩猎{targets}中`（无目标怪物时为空） |
| `{players}` / `{maxPlayers}` | 当前人数 / 人数上限（通常为 4，斗技大会为 2） |
| `{location}` | 最终位置文本（支持 `[LocationAlias]`） |
| `{stage}` | 当前地图原始本地化名称 |
| `{weapon}` / `{subWeapon}` | 当前主武器 / 副武器（支持 `[WeaponAlias]`） |
| `{hr}` | 当前猎人等级（HR） |
| `{lobbyPlayers}` | 当前大厅人数 |

#### 自定义别名分段
可在 INI 中按需自定义显示文案：
- `[LocationAlias]`：自定义大集会所、锻炼区域、各大地图及大本营文案（支持中文名或阶段枚举如 `ST502`）
- `[WeaponAlias]`：自定义 14 种武器简称
- `[QuestTypeAlias]`：自定义任务类型简称（留空则隐藏该类型前缀；默认将活动任务留空直接显示任务名，调查/自由任务保留 `调查·` / `自由·` 前缀）
- `[MonsterAlias]`：自定义怪物昵称（如 `锁刃龙 = 锁哥`）
- `[QuestAlias]`：自定义特定任务显示文案

</details>

---

## 📝 更新日志

| 版本 | 主要更新内容 |
| :--- | :--- |
| **v1.3.0** | 新增原生 **英文版（`MHWildsSteamPresence-EN.zip`）** 与 **中文版（`MHWildsSteamPresence-ZH.zip`）** 双发行包；新增 `Language=en/zh` 配置项与游戏内菜单一键中/英文切换；新增 Nexus Mods 页面联动与英文版 README。 |
| **v1.2.1** | 修复 Steam 集会在线状态覆写问题：发送 `CMsgClientGamesPlayed` 时自动透传 `lobby_steam_id`（`game_data_blob`）、`game_flags`、`owner_id` 与 `client_os_type`，并默认关闭 `ClearRichPresence`，不影响好友搜索/加入集会。 |
| **v1.2.0** | 类型安全多路径任务标题提取（完整支持配信活动任务 `STREAM_EVENTQUEST`）；支持任务类型前缀留空隐藏（活动任务默认无前缀直接显示任务名，避免 Steam 屏蔽词 `**`）；统一 INI 路径至 `reframework/data/MHWildsSteamPresence/`。 |
| **v1.1.0** | 修复大集会所（`ST502`）误识别为锻炼区域的问题；新增游戏内全量可视化自定义面板（全部区域/全部大型怪物/全部 14 种武器）。 |
| **v1.0.0** | 首个开源版本发布：原生 C++20 Steam IPC 插件 + 零额外依赖 REFramework Lua 脚本 + INI 热重载。 |

---

## 🏗️ 技术架构

```mermaid
flowchart LR
    Game["Monster Hunter Wilds\n(RE Engine)"]
    Lua["MHWildsSteamPresence.lua\n(REFramework Autorun)\n状态采集 · INI 热重载 · ImGui UI"]
    IPC["desired.json / status.json\n(仅状态变化时写入)"]
    Dll["MHWildsSteamPresence.dll\n(C++20 REFramework Plugin)\nPE/RTTI 虚表校验 · Protobuf · 自动修复"]
    Steam["steamclient64.dll\nIClientSharedConnection & IClientFriends"]
    Friends["Steam 好友列表\n实时状态展示"]

    Game --> Lua
    Lua -->|desired.json| IPC
    IPC -->|status.json| Lua
    IPC <--> Dll
    Dll --> Steam
    Steam --> Friends
```

**为什么采用「Lua 状态采集 + 零 Lua ABI 耦合的原生 C++ 插件」架构？**

- **升级极稳**：原生插件不直接耦合 REFramework 内部 Lua VM 二进制结构，REFramework 版本升级或点击 `Reset Scripts` 重载脚本时零崩溃风险。
- **热修极快**：若卡普空后续大型更新（Title Update）调整个别托管字段名，无需重新编译 DLL，仅调整 `.lua` 脚本即可立即适配。
- **零外部依赖**：C++ 侧纯 C++20 + Win32 API（静态链接 CRT `/MT`），无需额外安装运行库，克隆仓库即可一键编译。

---

## 🛠️ 从源码编译

### 环境要求
- Windows x64
- Visual Studio 2022 / 2026（含 MSVC x64 C++ 生成工具）或 CMake 3.20+

```powershell
# 方式一：一键脚本（自动编译 DLL + 测试工具并生成 dist/MHWildsSteamPresence-EN.zip 与 dist/MHWildsSteamPresence-ZH.zip）
.\scripts\build.ps1

# 方式二：标准 CMake 构建
cmake -S . -B build -A x64
cmake --build build --config Release
```

### 只读 Steam IPC 本机自检工具
在已启动并登录 Steam 客户端的环境中，可运行编译生成的只读检测工具校验本机 `steamclient64.dll` 接口兼容性（**仅读取校验，不会修改你的 Steam 状态**）：

```powershell
.\build\test_steam_ipc.exe
```

---

## ❓ 常见问题

<details>
<summary><b>游戏内 REFramework 菜单提示 <code>Plugin not detected</code>？</b></summary>

1. 确认 `MHWildsSteamPresence.dll` 已放入 `MonsterHunterWilds\reframework\plugins\` 目录。
2. 检查游戏目录下 `reframework\data\MHWildsSteamPresence\plugin.log` 中的日志输出。
3. 确认已安装适配当前荒野版本的最新版 [REFramework](https://github.com/praydog/REFramework)。

</details>

<details>
<summary><b>游戏内 REFramework 菜单中文显示为方框或英文？</b></summary>

脚本会自动尝试加载 `reframework/fonts/` 下的中文字体（`NotoSansCJKsc-Regular.otf` / `msyh.ttc` / `simhei.ttf`）。若未检测到中文字体，菜单会自动回退为英文界面以避免乱码，**这不会影响 Steam 好友列表中正常显示中文状态**。

</details>

<details>
<summary><b>修改了 <code>MHWildsSteamPresence.ini</code> 但没有生效？</b></summary>

请确认文件以 **UTF-8** 编码保存，并可在游戏内 REFramework 菜单展开 `Debug Inspector` 核对当前读取的 `INI Path` 与实时预览文本。

</details>

<details>
<summary><b>使用本 Mod 是否安全？会不会影响联机？</b></summary>

本工具仅只读采集本地游戏内状态，并向本地 Steam 客户端上报展示文案，**不修改任何游戏数值、存档或联机封包**。

</details>

---

<div align="center">

如果这个项目对你有帮助，欢迎点一个 ⭐ **Star** 支持！  
本项目基于 [MIT License](LICENSE) 开源，欢迎提交 Issue 与 Pull Request。

</div>
