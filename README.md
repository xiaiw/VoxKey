# VoxKey

Windows 下按程序单独调音量的桌面小工具。不碰系统总音量，只调你指定的那个程序。

## 这是什么

游戏开黑、看片、听歌同时开着的时候，往往只想把其中一个的声音压低一点，但 Windows 音量条一拉，所有声音一起变小。VoxKey 解决的就是这件事：给每个程序配一套自己的高/低音量预设，用键盘热键一键切换，互不干扰。

## 功能

| 能力 | 说明 |
| --- | --- |
| 检测并选择 | 自动列出当前正在运行的可见程序，带程序图标，勾选即加入管理，已勾选的可再点一次取消 |
| 独立音量预设 | 每个程序各有高音、低音两个预设（0–100%），拖动滑块时实时听到变化，松手就停在该预设 |
| 模式 1：单键循环 | 同时管两个程序，一个键搞定。按一下：目标程序切到前台、音量拉到高预设，另一个自动最小化、压到低预设；再按一次反向循环 |
| 模式 2：彩色三键绑定 | 同时管两个程序。给每个程序指定「功能键 + 减音键 + 加音键」（默认功能键是 F9 和 F10），按功能键加减音键降一档，按功能键加音键升一档。程序 A 紫色、程序 B 玫红，一眼分得清 |
| 键盘可视化 | 全键盘布局图直接点键位绑定，紫色的键表示已绑定，灰色的表示被其他程序占用，白色的可用 |
| 切换悬浮提示 | 模式 1 按下切换键时，屏幕中下方弹出置顶卡片，写明哪个程序切到了前台、音量多少，以及另一个程序已最小化、音量多少；约 1.5 秒自动淡出，主窗口最小化时也照常显示 |
| 设置 | 左上角齿轮入口：5 种界面语言（简体中文 / 繁體中文 / English / 日本語 / 한국어）、开机自启开关、检查更新 |
| 托盘常驻 | 点 X 只是最小化，不退出、也不改音量。真正退出在托盘图标右键选「退出工具」，会把所有被管理程序的音量恢复到 100% |
| 后台省资源 | 最小化时自动降低内存占用，常驻后台但几乎不占资源 |

## 使用方法

1. 打开 VoxKey，点「检测并选择」，勾选你要管理的那两个程序。
2. 在程序卡片上拖动滑块，设定它的高音预设和低音预设。拖动的时候能实时听到音量变化。
3. 选择模式，二选一：
   - **模式 1（单键循环）**：点卡片上的键位按钮，在键盘图上点一个键，这个键就是循环切换键。
   - **模式 2（彩色三键绑定）**：先点程序区块，再点键盘图上想当「功能键」的那个键，它会变成紫色并提示「请依次选择音量加减键（先选的是减音键）」，然后依次点减音键、加音键。
4. 点最下方的「保存设置」，看到「✔ 保存成功」就存好了。1.5 秒后主窗口自动最小化，程序继续在后台运行。
5. 以后按你设好的热键就能切换音量，不用再打开窗口。

所有配置自动保存到 `%APPDATA%\VoxKey\config.json`，下次启动自动恢复。

## 系统要求

- Windows 10 1809 及以上，64 位
- 需要 .NET Framework 4.6 或更高（Windows 10/11 已自带）

## 下载与使用（免安装）

在 [Releases](../../releases) 页面下载最新版本的压缩包，解压到任意文件夹即可运行，无需安装。

> **路径必须全是英文。** 例如 `D:\VoxKey` 可以，`D:\我的工具\VoxKey` 不行。放在含中文的路径下启动会直接崩溃。

开机自启在软件里开启即可：点左上角齿轮 → 打开「开机自启」开关。

## 从源码构建

### 环境要求

- Flutter 3.38.x（stable）/ Dart 3.10.x
- Visual Studio 2022，安装时需勾选「使用 C++ 的桌面开发」（MSVC v143 + Windows 10/11 SDK）

### 构建

> **路径要求**：Flutter 的 shader 编译（impellerc）在含中文或非 ASCII 字符的项目路径下会失败，报 `ShaderCompilerException`。项目自带 `build_windows.bat` 会自动用 `subst` 临时映射一个纯 ASCII 盘符（默认 `V:`）后构建，用完自动释放。

```bat
build_windows.bat            :: Debug
build_windows.bat release    :: Release
```

产物位置：

- `build\windows\x64\runner\Debug\voxkey.exe`
- `build\windows\x64\runner\Release\voxkey.exe`

如果项目本来就放在纯英文路径下，也可以直接：

```bat
flutter pub get
flutter run -d windows
```

> 用 `build_windows.bat` 构建过之后，CMake 缓存里记录的是虚拟盘符路径。若之后改在真实路径构建，先执行一次 `flutter clean`。

## 项目结构

```
VoxKey/
├─ build_windows.bat              # 构建脚本（规避中文路径的 shader 编译问题）
├─ deploy_release.bat             # 把构建产物部署到纯英文运行目录
├─ pubspec.yaml
├─ assets/                        # 图标资源
├─ lib/
│  ├─ main.dart                   # 入口、主窗口、模式切换、状态栏
│  ├─ i18n/i18n.dart              # 5 种语言的界面文案
│  ├─ models/                     # 程序绑定、音频会话、热键、按键对等数据模型
│  ├─ services/
│  │  ├─ native_bridge.dart       # 与 C++ 侧的通道封装
│  │  ├─ config_store.dart        # 配置读写（%APPDATA%\VoxKey\config.json）
│  │  ├─ process_icon.dart        # 程序图标提取与缓存
│  │  └─ update_service.dart      # 检查更新（读 GitHub Releases）
│  ├─ state/app_state.dart        # 单一状态源：绑定、预设、热键、会话同步
│  ├─ theme/app_theme.dart        # 配色与主题
│  ├─ utils/keyboard_layout.dart  # 全键盘键位表
│  └─ widgets/                    # 绑定卡片、键盘布局、百分比选择、设置面板、程序选择对话框
├─ test/                          # 单元测试
└─ windows/runner/
   ├─ audio_sessions.h/.cpp       # WASAPI 会话枚举与音量读写
   ├─ hotkey_manager.h/.cpp       # 全局热键注册与回调
   ├─ key_hook.h/.cpp             # 键盘钩子（组合键处理）
   ├─ media_control.h/.cpp        # 系统媒体播放控制
   ├─ overlay_window.h/.cpp       # 模式 1 切换时弹出的置顶提示卡片
   ├─ tray_icon.h/.cpp            # 托盘图标与右键菜单
   ├─ process_info.h/.cpp         # 进程信息查询
   ├─ window_processes.h/.cpp     # 窗口与进程对应关系
   ├─ flutter_window.h/.cpp       # 通道实现
   ├─ main.cpp                    # 主窗口创建
   └─ resources/app_icon.ico      # 应用图标
```

## 技术实现

音量控制走 Windows 的 WASAPI 接口：`IMMDeviceEnumerator` → `IAudioSessionManager2` → `IAudioSessionEnumerator` → `IAudioSessionControl2` 枚举音频会话，拿到进程 PID 与可执行文件名，再用 `ISimpleAudioVolume::SetMasterVolume` / `GetMasterVolume` 读写会话级音量。程序重启导致 PID 变化时，按进程名回退匹配。

热键用 `RegisterHotKey(..., MOD_NOREPEAT)` 注册，`WM_HOTKEY` 回调转给 Dart 侧。注册前会先试探目标按键是否已被其他程序占用。

## 已知限制

- 独占模式（WASAPI Exclusive Mode）输出被某程序占用时，该程序的会话音量可能调不动。
- 系统保护进程和部分 UWP 应用拿不到进程名，这类会话不参与绑定匹配。
- 按键被其他程序占用时注册会失败，键盘图上以灰色标示，释放占用后重新检测即可。
- 程序没在运行时热键仍然注册，但此时没有对应会话可调。

## 许可证

[MIT License](LICENSE)