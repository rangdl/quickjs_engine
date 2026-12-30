import 'package:flutter_test/flutter_test.dart';
import 'package:quickjs_engine/quickjs/pomelo_engine.dart';

void main() {
  test('musicDefault (no policy) 16 MB default stack evaluates JS cleanly', () {
    final id = PomeloEngine.create(pluginId: 'stack-test-music', config: {});
    expect(id, greaterThan(0));
    final result = PomeloEngine.invoke(id, '1 + 2');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 3);
    PomeloEngine.destroy(id);
  });

  test('readerStrict default 1 MB stack engine evaluates JS and destroys cleanly', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-default',
      config: const {},
      stackPolicy: EngineStackPolicy.readerStrict,
    );
    expect(id, greaterThan(0));
    final result = PomeloEngine.invoke(id, '1 + 2');
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 3);
    PomeloEngine.destroy(id);
  });

  test('explicit 4 MB stack override under readerStrict evaluates deep recursion', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-4mb',
      config: {'stackSize': 4 * 1024 * 1024},
      stackPolicy: EngineStackPolicy.readerStrict,
    );
    expect(id, greaterThan(0));
    // 500 层：默认 1 MB 栈必溢出（由下方溢出用例覆盖 1000 层），4 MB 栈在不同 MSVC 编译参数下均稳定通过。
    const script = '(function f(n){ return n <= 0 ? 0 : 1 + f(n - 1); })(500)';
    final result = PomeloEngine.invoke(id, script);
    expect(result.ok, isTrue, reason: result.error);
    expect(result.value, 500);
    PomeloEngine.destroy(id);
  });

  test('readerStrict 1 MB stack overflows deep recursion as JS error, not crash', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-overflow',
      config: const {},
      stackPolicy: EngineStackPolicy.readerStrict,
    );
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

  test('readerStrict rejects stackSize below 512 KiB with -3', () {
    final id = PomeloEngine.create(
      pluginId: 'stack-test-invalid',
      config: {'stackSize': 256 * 1024},
      stackPolicy: EngineStackPolicy.readerStrict,
    );
    expect(id, -3);
  });
}
