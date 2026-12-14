<p align="center">
  <img src="docs/icon.png" width="104" alt="X87 键盘助手图标">
</p>
<h1 align="center">X87 键盘助手</h1>
<p align="center">一把外接键盘，在 Mac 本地用 Windows 快捷键，在 Moonlight 里交给远端 Windows。</p>
<p align="center">
  <a href="https://github.com/kaka5983/x87-keyboard-macos/releases/latest/download/X87-Keyboard-macOS-universal.zip"><strong>下载 macOS 通用版</strong></a>
  · <a href="docs/guide.md">安装和排错教程</a>
  · <a href="Resources/按键说明.txt">按键速查表</a>
  · <a href="https://github.com/kaka5983/x87-keyboard-macos/releases">版本记录</a>
</p>

**先看键盘型号。** 这是为蓝牙设备名 `X87 V2 BT1` 编写的 macOS 菜单栏应用。它只对绑定的键盘改键，Mac 内置键盘继续用原有快捷键。其他蓝牙通道、USB 和 2.4 GHz 接收器不在本版适配范围内。

**1.2.1 更新**：修复访达剪切失败后误移动其他文件、断连后 Ctrl 状态残留、快速打字误切输入法等问题。助手会复核键盘监听，切换应用时也会清理未完成的快捷键。[升级和验证步骤](docs/guide.md#更新)

| 在 X87 上按 | Mac 本地 | Moonlight 在前台 |
|---|---|---|
| `Ctrl+A`、`Ctrl+C`、`Ctrl+V` | 全选、复制、粘贴 | 将 Ctrl 组合键交给 Moonlight，避免触发本机微信截图 |
| `Caps Lock` | 轻按切换大小写；大写时 `Shift` + 字母临时小写 | 恢复原生 Caps Lock 键 |
| 单按 `Shift` | 切换 ABC 与简体拼音，可关闭 | 不触发助手的中英文切换 |
| `Alt+A` | 微信截图，需微信已运行且截图键设为 `Control+A` | 不转成微信截图 |
| `Alt+C`、`Alt+V` | 默认忽略，不输入 `ç`、`√`，可自行调整 | 不拦截 |

## 第一次使用

1. **下载应用。** 点击上方「下载 macOS 通用版」，或到 [Releases](https://github.com/kaka5983/x87-keyboard-macos/releases/latest) 下载 `X87-Keyboard-macOS-universal.zip`。`Source code` 是源码。
2. **安装。** 解压，把 `X87 键盘助手.app` 拖进「应用程序」。先只连接一把 `X87 V2 BT1`，再从「应用程序」打开。应用在屏幕顶部菜单栏显示 `X87`，没有主窗口。
3. **授权。** 打开「系统设置 → 隐私与安全性 → 辅助功能」（有些版本显示「设备控制和数据访问」），允许 **X87 键盘助手**。回到菜单栏点「重新检查」。
4. **试用。** 打开「文本编辑」，输入 `abc`，按 `Ctrl+A` 应全选。切到 ABC 后轻按 `Caps Lock`，再按 `a`、`Shift+A`，应输入 `Aa`。再按一次 `Caps Lock` 恢复。

发布包采用本地签名，未经过 Apple 公证。首次打开受阻、菜单栏显示 `X87 !`、键位相反、如何添加登录项等问题，请看 [图文步骤与排错表](docs/guide.md)。

## 常用快捷键

| 场景 | 按键 | 效果 |
|---|---|---|
| 编辑 | `Ctrl+Z` / `Ctrl+Y`、`Ctrl+S` / `Ctrl+F` | 撤销 / 重做、保存 / 查找 |
| 光标 | `Home` / `End`、`Ctrl+←` / `Ctrl+→` | 行首 / 行尾、按词移动；加 `Shift` 选中 |
| 窗口 | `Alt+Tab`、`Alt+F4`、`Win+←` / `Win+→` | 切换应用、关闭、窗口靠左 / 靠右 |
| 系统 | `Win+E`、`Win+I`、`Win+Shift+S` | 访达、系统设置、选区截图到剪贴板 |
| 访达 | `F2`、`Enter`、`Ctrl+X` 后 `Ctrl+V` | 重命名、打开、移动已确认剪切的文件；未确认时按普通粘贴处理 |
| 浏览器 | `F5`、`Ctrl+Shift+T`、`Ctrl+L` | 刷新、恢复标签、定位地址栏 |
| 独立终端 | `Ctrl+C`、`Ctrl+Shift+C/V` | 保留中断，复制粘贴另用带 Shift 的组合键 |

快捷键按应用环境转换，并非完整模拟 Windows。可在 `X87 → 按键对照和恢复方法` 离线查看[完整列表](Resources/按键说明.txt)。

## 兼容性与隐私

- **通用版**包含 `arm64` 与 `x86_64`，最低构建目标为 macOS 14。实际使用环境为 Apple 芯片 Mac、macOS 27.2.1 和 X87 V2 BT1。Intel 与其他系统版本未做实机验证。
- **权限**用于转换按键和调整窗口。应用没有联网模块，不保存输入内容；访达剪切仅检查选中状态、前台进程、剪贴板变化次数和类型，不读取文件名或文件内容。微信截图由微信完成，助手不需要录屏权限。
- **设备隔离**依赖 macOS 的 HID 事件来源接口，其中部分接口并未公开。系统升级后如果无法识别来源，助手会停止启用改键。无法匹配的键盘不会退回到全局改键。
- **退出**请用 `X87 → 退出 X87 键盘助手`，以撤销助手写入的设备映射。登录启动需要自己添加，卸载步骤见[教程](docs/guide.md#卸载和恢复)。

## 从源码构建

在 Mac 上安装 Xcode Command Line Tools，确保 `swiftc`、`make`、`python3` 可用。进入项目目录执行：

```sh
make test
make release
```

`make test` 检查按键规则、设备选择、断连与权限恢复、跨应用按键和访达剪切。文件测试使用独立的临时剪贴板；Moonlight 回送事件只发给测试进程本身，不需要连接远程电脑。`make release` 生成 `dist/X87-Keyboard-macOS-universal.zip` 和 `dist/SHA256SUMS.txt`，不改动已安装的应用。

反馈问题时请附上 macOS 版本、键盘蓝牙名称、前台应用、菜单栏状态及「按了什么 → 实际结果」。无需提供设备编号、输入记录或剪贴板内容。
