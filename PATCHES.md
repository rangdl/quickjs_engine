# quickjs_engine 共享仓说明与栈参数文档

本仓库是 **pomelo（音乐播放器）** 与 **pomelo-reader（柚子阅读）** 共同维护的 QuickJS-NG 引擎插件唯一来源，通过 Git submodule 挂载在两边主项目的 `packages/quickjs_engine` 目录。

- 包版本：`0.1.7`（内嵌 QuickJS-NG `0.14.0` + `pomelo_engine_host.cpp` + `PomeloEngine` FFI）
- 许可：MIT（见 `LICENSE`，含 flutter_js / QuickJS-NG 上游许可）
- 历史：2026-12-28 pomelo-reader 曾整包 fork 上游 pomelo 的 `packages/quickjs_engine` 并打 1 MB 栈补丁；2026-12-30 两边重新合并为独立共享仓，原 11 处差异全部消除或参数化。

## 1. 相对 flutter_js 原始上游的主要既有补丁（两项目共同保留）

- C++ 原生引擎线程宿主 `pomelo_engine_host.cpp`：`call` / `callAsync` / `push` 信封、`JS_SetInterruptHandler` 超时打断、`memoryLimit`。
- `lib/extensions/xhr.dart`：XHR 超时与网络错误分开回灌（`TimeoutException` → `"timeout"`）；响应按响应头 charset 解码（GBK 兜底，依赖 `charset`）。
- `native/cxx/quickjs/quickjs.c`：Windows `update_stack_limit()` 线程栈钳制。
- macOS CocoaPods `macos/quickjs_engine.podspec`：不链接旧的预编译 dylib，改为与 iOS 一致编译 Swift 源和 forwarder C/C++ 源码（部署目标对齐 `Package.swift` 的 `10.15`）。

## 2. 原生线程栈策略参数化（消除两个 App 的分叉点）

原 C ABI `pomelo_engine_create(const char* pluginId, const char* configJson)` 函数签名不变，通过 `configJson` 可选整型字段控制：

| JSON 字段 | 默认值（不传时） | 说明 |
|---|---|---|
| `stackSize` | `16 * 1024 * 1024`（16 MiB） | 原生线程栈字节数（仅当 `> 0` 生效） |
| `stackMargin` | `1024 * 1024`（1 MiB） | 预留的 C++/平台栈余量字节数 |
| `minJsStackSize` | `0`（不强制下限） | `> 0` 时 JS 最大栈设为 `max(minJsStackSize, stackSize - stackMargin)`；为 0 时保持 `stackSize > stackMargin` 才设上限的原逻辑 |
| `minStackSize` | `0`（不额外拒绝） | `> 0` 时，显式传入的 `stackSize` 若小于该值，`pomelo_engine_create` 在创建线程前直接返回 `-3` |
| `allowStackFallback` | `1`（允许回退） | `1`：Windows 失败且 >8MB 回退 8MB，POSIX 依次尝试 `{want, 8MB, 4MB}`；`0`：严格只按指定 `stackSize` 创建（仍设 64KB guard，绝不回退 pthread 默认小栈） |

Dart 侧通过 `EngineStackPolicy` 传入 `PomeloEngine.create` 的可选 `stackPolicy` 参数（调用方 `config` 里的显式键优先于策略默认值）：

- **音乐播放器默认**：不传 `stackPolicy`（或显式传 `EngineStackPolicy.musicDefault`），行为与原 pomelo 完全一致。
- **阅读器**：传 `stackPolicy: EngineStackPolicy.readerStrict`（1 MiB 默认栈、256 KiB 余量、768 KiB 默认 JS 栈上限、512 KiB 最小栈拒绝 `-3`、禁止回退）。复杂规则单源升级时照常传 `config: {'stackSize': 4 * 1024 * 1024}`（此时 JS 栈上限 3.75 MiB）。

## 3. 构建与测试

Windows 本地构建与测试（`lib/quickjs/ffi.dart` 会自动搜索包内 `native/build/Release` 与 `Debug`，无需手动设 `LIBQUICKJSC_TEST_PATH`）：

```powershell
flutter pub get
cmake -S native -B native/build -DCMAKE_BUILD_TYPE=Release
cmake --build native/build --config Release --parallel 8
flutter analyze
flutter test
```
