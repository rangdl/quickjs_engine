import 'package:flutter_test/flutter_test.dart';
import 'package:quickjs_engine/quickjs/pomelo_engine.dart';

/// 严格 1 MiB 栈参数（由调用方直接传入数值，引擎包本身不含任何项目预设）。
const smallStackConfig = <String, Object?>{
  'stackSize': 1024 * 1024,
  'stackMargin': 256 * 1024,
  'minStackSize': 512 * 1024,
  'fallbackStackSize': 0,
};

void main() {
  test('omitted config uses built-in defaults and evaluates JS cleanly', () {
    final id = PomeloEngine.create(pluginId: 'stack-test-omitted-config');
    expect(id, greaterThan(0));
    final result = PomeloEngine.invoke(id, '1 + 2');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 3);
    PomeloEngine.destroy(id);
  });

  test('empty config map uses built-in defaults', () {
    final id = PomeloEngine.create(pluginId: 'stack-test-default', config: const {});
    expect(id, greaterThan(0));
    final result = PomeloEngine.invoke(id, '1 + 2');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 3);
    PomeloEngine.destroy(id);
  });

  test('explicit 1 MB stack with 256 KiB margin evaluates JS cleanly', () {
    final id = PomeloEngine.create(pluginId: 'stack-test-1mb', config: smallStackConfig);
    expect(id, greaterThan(0));
    final result = PomeloEngine.invoke(id, '1 + 2');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 3);
    PomeloEngine.destroy(id);
  });

  test('explicit 4 MB stackSize override evaluates 500-level recursion', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-4mb',
      config: {...smallStackConfig, 'stackSize': 4 * 1024 * 1024},
    );
    expect(id, greaterThan(0));
    const script = '(function f(n){ return n <= 0 ? 0 : 1 + f(n - 1); })(500)';
    final result = PomeloEngine.invoke(id, script);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 500);
    PomeloEngine.destroy(id);
  });

  test('1 MB stack overflows deep recursion as JS error, not crash', () {
    final id = PomeloEngine.create(pluginId: 'stack-test-overflow', config: smallStackConfig);
    expect(id, greaterThan(0));
    const script = '(function f(n){ return n <= 0 ? 0 : 1 + f(n - 1); })(1000)';
    final result = PomeloEngine.invoke(id, script);
    expect(result.ok, isFalse);
    expect('${result.error}', contains('call stack'));
    final after = PomeloEngine.invoke(id, '40 + 2');
    expect(after.ok, isTrue, reason: after.error);
    expect(after.value, 42);
    PomeloEngine.destroy(id);
  });

  test('stackSize below minStackSize is rejected with -3', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-invalid',
      config: {...smallStackConfig, 'stackSize': 256 * 1024},
    );
    expect(id, -3);
  });
}
