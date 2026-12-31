# quickjs_engine 引擎补丁与参数说明

本仓库是独立的 QuickJS-NG Flutter 引擎插件（`quickjs_engine`），基于上游 `flutter_js` fork 二次开发，使用 Git submodule 分发给多个 Flutter 宿主项目共用。**插件本身不包含任何宿主项目的业务预设或项目命名配置，线程栈大小、栈余量与回退大小全部由调用方在 `PomeloEngine.create` 的 `config` 中直接传入数值。**

- 包版本：`0.1.7`（内嵌 QuickJS-NG `0.14.0` + 原生引擎宿主 `pomelo_engine_host.cpp`）
- 许可：MIT（见 `LICENSE`，含 flutter_js / QuickJS-NG 上游许可）

## 1. 相对 flutter_js 原始上游的既有补丁

- C++ 原生引擎线程宿主 `native/cxx/pomelo_engine_host.cpp`：`call` / `callAsync` / `push` 信封、`JS_SetInterruptHandler` 超时打断、`memoryLimit`。
- `lib/extensions/xhr.dart`：XHR 超时与网络错误分开回灌（`TimeoutException` → `"timeout"`）；响应按响应头 charset 解码（依赖 `charset`）。
- `native/cxx/quickjs/quickjs.c`：Windows `update_stack_limit()` 线程栈钳制（注释已按参数化表述更新）。
- 构建与测试：
  - MSVC `/utf-8`（`native/CMakeLists.txt`、`windows/CMakeLists.txt`），避免中文 Windows CP936 下编译失败；
  - `macos/quickjs_engine.podspec` 编译源码 forwarder 而非链接旧预编译 dylib（部署目标与 `Package.swift` 对齐为 `10.15`）；
  - `lib/quickjs/ffi.dart` 测试库自动搜索包内 `native/build/Release` 与 `Debug` 目录；
  - `pubspec.yaml` 设置 `publish_to: none`（通过 git submodule 分发，不发布 pub.dev）。

### 1.1 Android / Windows 预编译二进制分发（Pomelo-reader 提速）

- Android 默认直接使用随仓库提交的 `android/src/main/jniLibs/<abi>/libquickjs_c_bridge_plugin.so`（NDK 28.2、`c++_static`、android-21、strip-unneeded），不再在宿主构建里配置 `externalNativeBuild`（免 NDK/CMake 下载与 C++ 编译）。
- Windows 默认链接 `windows/prebuilt/x64/quickjs_c_bridge_plugin.dll`（MSVC Release），跳过 `add_subdirectory(../native)`。
- 修改 `native/cxx` 下 C/C++ 源码后：在子模块 Actions 手动运行 **`prebuilt-binaries`** 工作流自动重编并提交回 `main`（或本地按同参数编译替换二进制后提交）。iOS / macOS 仍保持源码 forwarder 编译不变。
- 本地临时切回源码编译：设置环境变量 `QUICKJS_BUILD_FROM_SOURCE=1`（Android 也支持 Gradle 属性 `-PquickjsBuildFromSource=true`）；若预编译文件缺失也会自动回退源码编译。

## 2. 原生线程栈参数（纯数值，无项目预设）

C ABI `pomelo_engine_create(const char* pluginId, const char* configJson)` 函数签名不变，从 `configJson` 读取以下数值键（单位字节）：

| JSON 键 | 未传时默认值 | 说明 |
|---|---|---|
| `stackSize` | `16 * 1024 * 1024`（16 MiB） | 主原生线程栈大小（仅 `> 0` 时生效） |
| `stackMargin` | `1024 * 1024`（1 MiB） | 原生帧预留余量；`stackSize > stackMargin` 时 `JS_SetMaxStackSize` 设为 `stackSize - stackMargin` |
| `fallbackStackSize` | `8 * 1024 * 1024`（8 MiB） | 主栈创建失败时的回退栈大小；仅当其 `> 0` 且 `< stackSize` 时回退尝试一次，`0` 表示严格不回退（也绝不回退到 pthread 默认小栈） |
| `minStackSize` | `0` | 最小允许栈大小；`> 0` 且显式传入的 `stackSize < minStackSize` 时，创建直接返回 `-3`（尚未创建线程/注册实例） |
| `memoryLimit` / `bridgePort` / `pushPort` | `0` | 内存上限与通信端口（保持原有语义） |

调用方示例（调用方自行决定数值组合）：

```dart
// 调用方需要严格 1 MiB 栈、256 KiB 余量、禁止回退时：
PomeloEngine.create(
  pluginId: pluginId,
  config: const {
    'stackSize': 1024 * 1024,
    'stackMargin': 256 * 1024,
    'minStackSize': 512 * 1024,
    'fallbackStackSize': 0,
  },
);
```

## 3. 构建与测试（Windows）

```powershell
flutter pub get
cmake -S native -B native/build -DCMAKE_BUILD_TYPE=Release
cmake --build native/build --config Release --parallel 8
flutter analyze
flutter test
```
