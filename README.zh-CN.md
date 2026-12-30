# Brinkpad

沿 Mac 触控板边缘滑动，就能调节音量、亮度或打开常用应用。Brinkpad 是一款免费的开源菜单栏应用，支持 MacBook 内置触控板和妙控板。

[English](README.md) · [下载 Mac 版](https://github.com/liborvyleta/Brinkpad/releases/latest/download/Brinkpad.dmg) · [查看发行说明](https://github.com/liborvyleta/Brinkpad/releases)

## 使用触控板

| 位置 | 默认操作 |
| --- | --- |
| 右边缘 | 调节音量 |
| 左边缘 | 调节屏幕亮度 |
| 上边缘 | 调节键盘背光，也适用于没有背光调节键的 Mac |
| 下边缘 | 在快捷栏中选择应用、文件、链接或快捷指令，抬起手指即可打开 |
| 四角 | 默认关闭。可以设置为会议控制、音乐控制或自定义操作 |

音量和亮度默认像键盘按键一样分为 16 档，每档都有触感反馈。按住 ⌥ 键滑动可以微调。触控板中央仍可用于移动指针和滚动。在设置中可以为不同应用配置专属快捷栏，也可以在需要使用整块触控板的游戏或绘图应用中暂停边缘手势。

选择「视频通话」四角操作后，可以按压一角切换麦克风静音。菜单栏的静音图标表示所有实体麦克风和系统默认输入均已静音。如果一部分输入仍开启，菜单中的「麦克风静音」会显示为部分选中。选择「音乐」则可切换曲目、播放、暂停或静音。

## 安装与语言

1. 下载并打开 `Brinkpad.dmg`，将 Brinkpad 拖入「应用程序」文件夹。
2. 打开 Brinkpad。如果 macOS 因应用未经 Apple 公证而阻止打开，可前往「系统设置 → 隐私与安全性」，找到 Brinkpad，点按「仍要打开」。
3. 点按菜单栏中的 Brinkpad 图标，选择「设置…」。在「通用 → 语言」中可选择「简体中文」或「跟随系统」。切换语言后应用会自动重新启动。

支持 macOS 14 或更高版本，以及 Apple 芯片和 Intel Mac。模拟键盘快捷键和操作会议应用的按钮需要辅助功能权限。调节音量、亮度和麦克风静音无需授予此权限。

## 会议功能与设备支持

摄像头、举手和共享屏幕等操作通过前台会议应用的快捷键触发。FaceTime 的摄像头通过通话窗口中的按钮控制。

| 应用 | 开关摄像头 | 举手 | 共享屏幕 | 离开通话 |
| --- | --- | --- | --- | --- |
| Teams | ✓ | ✓ | ✓ | ✓ |
| Zoom | ✓ | ✓ | ✓ | ✓ |
| Google Meet | ✓ | ✓ | | |
| FaceTime | ✓ | | | |

背景虚化使用 macOS 自带的视频效果，需要配备 Apple 芯片的 Mac。上游已在 Teams 中测试此功能，其他会议应用的效果取决于 macOS 与应用支持情况。

触控板读取和亮度调节使用 macOS 私有框架，系统更新可能影响兼容性。屏幕亮度调节支持内置显示屏和 Apple 显示器。

## 隐私与更新

Brinkpad 无需账号。启用「检查更新」后，它会每天向 GitHub 查询最新版本号，有新版本时会在菜单栏中提示。可在「设置 → 通用」中关闭此选项。

## 从源码构建

安装 Xcode 26 或更高版本，然后运行以下命令。

```sh
git clone https://github.com/liborvyleta/Brinkpad.git
cd Brinkpad
swift test
scripts/build.sh --install
```

`--install` 会将构建结果安装到「应用程序」并启动。仅需生成 `build/Brinkpad.app` 时，运行 `scripts/build.sh` 即可。

[参与贡献](.github/CONTRIBUTING.md) · [反馈问题](https://github.com/liborvyleta/Brinkpad/issues) · [MIT 许可证](LICENSE)
