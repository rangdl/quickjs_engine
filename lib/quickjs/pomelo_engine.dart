import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'ffi.dart' show quickjsBridgeLibrary;

/// Pomelo QuickJS FFI 引擎宿主（原生大栈线程）的 Dart 绑定。
///
/// 每个引擎对应一个 C++ 原生线程上的 JSRuntime/JSContext（线程栈大小、栈余量与
/// 回退大小均由调用方通过 [PomeloEngine.create] 的 `config` 指定）。
/// Dart 侧通过阻塞 FFI `invoke` 执行 JS；JS 通过 Native Port 向回调服务
/// isolate 发 `call` / `push`，回调服务用 [PomeloEngine.completeCall] 回复。
///
/// 死锁规则：回调服务 isolate 只能调用 [completeCall] 等非阻塞接口，
/// 绝不能在回调处理中调用 [invoke]（引擎线程正在等这次回复）。
class PomeloEngine {
  PomeloEngine._();

  static bool _apiInitialized = false;

  static void initDartApi() {
    if (_apiInitialized) return;
    final rc = _pomeloInitDartApi(NativeApi.initializeApiDLData);
    if (rc != 0) {
      throw StateError('pomelo_init_dart_api 失败: $rc');
    }
    _apiInitialized = true;
  }

  /// 创建引擎，返回 engineId。`config` 数值字段（单位均为字节）：
  ///
  /// - `stackSize`：原生线程栈大小（默认 16 MiB）；
  /// - `stackMargin`：原生调用预留余量，JS 栈上限为 `stackSize - stackMargin`（默认 1 MiB）；
  /// - `fallbackStackSize`：主栈创建失败时的回退栈大小，须小于 `stackSize` 才尝试，`0` 表示不回退（默认 8 MiB）；
  /// - `minStackSize`：显式 `stackSize` 的最小允许值，小于它直接返回 `-3`（默认 0 不额外限制）；
  /// - `memoryLimit` / `bridgePort` / `pushPort`：运行时内存上限与通信端口。
  ///
  /// [config] 本身也可不传（默认空表）；任何未提供的字段都由原生层使用上述默认值。
  static int create({
    required String pluginId,
    Map<String, Object?> config = const <String, Object?>{},
  }) {
    initDartApi();
    final idPtr = pluginId.toNativeUtf8();
    final cfgPtr = jsonEncode(config).toNativeUtf8();
    try {
      return _pomeloEngineCreate(idPtr, cfgPtr);
    } finally {
      malloc.free(idPtr);
      malloc.free(cfgPtr);
    }
  }

  static void destroy(int engineId) {
    _pomeloEngineDestroy(engineId);
  }

  static void interrupt(int engineId) {
    _pomeloInterrupt(engineId);
  }

  /// 在引擎线程执行一段 JS，返回统一信封解析结果。
  static PomeloInvokeResult invoke(
    int engineId,
    String code, {
    String argsJson = '',
    int timeoutMs = 30000,
  }) {
    final codePtr = code.toNativeUtf8();
    final argsPtr = argsJson.toNativeUtf8();
    final outPtr = malloc<Pointer<Utf8>>();
    outPtr.value = nullptr;
    try {
      final rc = _pomeloInvoke(engineId, codePtr, argsPtr, timeoutMs, outPtr);
      if (rc != 0) {
        return PomeloInvokeResult.error(
          rc == -2 ? 'ENGINE_DESTROYED' : 'ENGINE_ERROR',
          rc == -2 ? '引擎已销毁' : '引擎调用失败($rc)',
        );
      }
      final out = outPtr.value;
      if (out.address == 0) {
        return PomeloInvokeResult.error('ENGINE_ERROR', '引擎返回空结果');
      }
      final text = out.toDartString();
      _pomeloFreeString(out);
      outPtr.value = nullptr;
      return _parseEnvelope(text);
    } finally {
      malloc.free(codePtr);
      malloc.free(argsPtr);
      if (outPtr.value.address != 0) {
        _pomeloFreeString(outPtr.value);
      }
      malloc.free(outPtr);
    }
  }

  /// 回调服务 isolate 回复 JS 的 call/callAsync（非阻塞）。
  static void completeCall(int engineId, int callId, String responseJson) {
    final ptr = responseJson.toNativeUtf8();
    try {
      _pomeloCompleteCall(engineId, callId, ptr);
    } finally {
      malloc.free(ptr);
    }
  }

  static PomeloInvokeResult _parseEnvelope(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        if (decoded['ok'] == true) {
          return PomeloInvokeResult.ok(decoded['value']);
        }
        final err = decoded['error'];
        if (err is Map) {
          return PomeloInvokeResult.error(
            err['code'] is String ? err['code'] as String : null,
            '${err['message'] ?? 'JS 执行失败'}',
            stack: err['stack'] is String ? err['stack'] as String : null,
          );
        }
        return PomeloInvokeResult.error(null, 'JS 执行失败');
      }
    } catch (_) {
      // 落到下面。
    }
    return PomeloInvokeResult.error('ENGINE_ERROR', '引擎返回非法信封');
  }
}

class PomeloInvokeResult {
  PomeloInvokeResult.ok(this.value)
    : ok = true,
      error = null,
      code = null,
      stack = null;

  PomeloInvokeResult.error(this.code, this.error, {this.stack})
    : ok = false,
      value = null;

  final bool ok;
  final dynamic value;
  final String? error;
  final String? code;
  final String? stack;
}

typedef _InitDartApiNative = Int32 Function(Pointer<Void>);
typedef _InitDartApiDart = int Function(Pointer<Void>);

typedef _EngineCreateNative = Int32 Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _EngineCreateDart = int Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _EngineDestroyNative = Void Function(Int32);
typedef _EngineDestroyDart = void Function(int);

typedef _EngineInvokeNative =
    Int32 Function(
      Int32,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Int32,
      Pointer<Pointer<Utf8>>,
    );
typedef _EngineInvokeDart =
    int Function(
      int,
      Pointer<Utf8>,
      Pointer<Utf8>,
      int,
      Pointer<Pointer<Utf8>>,
    );

typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

typedef _InterruptNative = Void Function(Int32);
typedef _InterruptDart = void Function(int);

typedef _CompleteCallNative = Void Function(Int32, Int64, Pointer<Utf8>);
typedef _CompleteCallDart = void Function(int, int, Pointer<Utf8>);

final _InitDartApiDart _pomeloInitDartApi = quickjsBridgeLibrary
    .lookup<NativeFunction<_InitDartApiNative>>('pomelo_init_dart_api')
    .asFunction();

final _EngineCreateDart _pomeloEngineCreate = quickjsBridgeLibrary
    .lookup<NativeFunction<_EngineCreateNative>>('pomelo_engine_create')
    .asFunction();

final _EngineDestroyDart _pomeloEngineDestroy = quickjsBridgeLibrary
    .lookup<NativeFunction<_EngineDestroyNative>>('pomelo_engine_destroy')
    .asFunction();

final _EngineInvokeDart _pomeloInvoke = quickjsBridgeLibrary
    .lookup<NativeFunction<_EngineInvokeNative>>('pomelo_invoke')
    .asFunction();

final _FreeStringDart _pomeloFreeString = quickjsBridgeLibrary
    .lookup<NativeFunction<_FreeStringNative>>('pomelo_free_string')
    .asFunction();

final _InterruptDart _pomeloInterrupt = quickjsBridgeLibrary
    .lookup<NativeFunction<_InterruptNative>>('pomelo_interrupt')
    .asFunction();

final _CompleteCallDart _pomeloCompleteCall = quickjsBridgeLibrary
    .lookup<NativeFunction<_CompleteCallNative>>('pomelo_complete_call')
    .asFunction();
