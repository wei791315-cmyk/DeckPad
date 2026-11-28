# DeckPad — 专为 13 英寸 iPad Pro（M5）定制的本地 Steam 游戏主机 App

**DeckPad** 是一款面向 iPad Pro 大屏比例（4:3 OLED）深度定制的独立 iPadOS 应用，借鉴 Steam Big Picture 大屏模式的沉浸式主机交互体验，让你在 **不依赖远程串流、无需越狱** 的前提下，直接在 iPad Pro 本地登录 Steam 账号、下载并运行兼容的 Windows PC 游戏。

## 核心特性

- **13 英寸 iPad Pro 专属大屏界面**（`app/Sources/DeckPad/`）：
  - 顶栏浮动主机导航（`首页` · `Steam 库` · `下载` · `系统与引擎`）+ 实时 JIT/手柄/Steam 状态徽章。
  - 全幅 Hero Spotlight 焦点展示区 + 4 列（横屏）/ 3 列（竖屏）自适应封面书架，支持触控、手柄（含 L1/R1 切页）与键鼠指针。
  - 双栏 Steam 扫码 / 账号密码登录与游戏库同步，去除冗余第三方入口，聚焦 Steam 与本地 Windows 游戏。
  - 专属引擎与就绪控制台：直观展示 JIT 状态、签名布局、微软 VC++ 运行库与物理内存。
- **原创 DeckPad 图标**：深空钛金与曜石玻璃悬浮棱镜光环设计（1024×1024 标准/深色/着色三套图标，位于 `app/Assets.xcassets/AppIcon.appiconset/`）。
- **底层转译运行时**：基于开源 **Madeira**（FEX-Emu x86→ARM64 + Wine ARM64EC + DXMT / D3D12→Metal）与 **Porthole** 预编译引擎包（`engine-pack-f8ceca8-r0`）+ **StikJIT 1.5.0**。

## 如何在没有 Mac 的情况下云端编译出 `.ipa`

1. 将本仓库推送到你的 **GitHub 公开仓库**（GitHub Actions `xcode-27` Apple Silicon 运行器对公开仓库免费）。
2. 进入仓库 **Actions → Build DeckPad IPA**，等待约 3–5 分钟即可自动产出 **`DeckPad-1.0.0-1-unsigned.ipa`**。
3. 下载该 `.ipa` 到 Windows 电脑，使用 **`iloader`**（或 Sideloadly / SideStore）连接你的 iPad Pro 用 Apple ID 签名侧载即可。

> **签名提示**：
> - 免费 Apple ID（7 天重签）：签名时若提示 App ID 超限，可去掉可选扩展（`F4MemoryHost` / `F4Activity` / `F4Tunnel`），配合 App Store 免费的 **LocalDevVPN** 即可启用本地 JIT。
> - 付费 Apple 开发者账号（688 元/年）：完整保留全部扩展、大内存权限（`Increased Memory Limit` + `Extended Virtual Addressing`）与 1 年免重签，最能发挥 13 英寸 M5 iPad Pro 的大内存优势。

## 开源许可与致谢

本项目遵循 **GPL-3.0-or-later**（含 `LICENSE-EXCEPTION.md`）开源许可，底层转译引擎与运行时架构基于 [willfaust/Madeira](https://github.com/willfaust/Madeira)、[tylerkaska112/Porthole](https://github.com/tylerkaska112/Porthole) 与 [StikDebug/StikJIT](https://github.com/StikDebug/StikJIT)。
