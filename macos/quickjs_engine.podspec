#
# macOS counterpart of the iOS podspec — compiles the patched bridge source tree
# via forwarder files so CocoaPods and SwiftPM share the exact same native engine host
# implementation (previously CocoaPods linked a stale prebuilt dylib without
# the host's stack policy parameters).
#
Pod::Spec.new do |s|
  s.name             = 'quickjs_engine'
  s.version          = '0.1.0'
  s.summary          = 'quickjs-ng bridge with pomelo native engine host.'
  s.description      = <<-DESC
Forked from flutter_js / pomelo. Bundles quickjs-ng 0.14.0 and pomelo_engine_host
so JS rules run on QuickJS-NG with native engine threads across all platforms.
                       DESC
  s.homepage         = 'https://github.com/denisnadey/flutter_full_svg_support'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Denis Nadey' => 'denis.nadey@gmail.com' }
  s.source           = { :path => '.' }

  # Source files inside the pod directory; forwarders #include ../../../../../native/cxx/*.
  # Avoid linking Frameworks/libquickjs_c_bridge_plugin.dylib (pre-patch binary).
  s.source_files = [
    'quickjs_engine/Sources/quickjs_engine/**/*.swift',
    'quickjs_engine/quickjs_engine_native/Sources/quickjs_engine_native/*.{c,cpp}',
  ]
  s.public_header_files = []

  s.dependency 'FlutterMacOS'
  s.platform = :osx, '10.15'
  s.swift_version = '5.0'

  preprocessor_definitions = 'CONFIG_VERSION=\"ng-0.14.0\" $(inherited)'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'GCC_C_LANGUAGE_STANDARD' => 'c11',
    'CLANG_ENABLE_MODULES' => 'YES',
    'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/../native/cxx" "$(PODS_TARGET_SRCROOT)/../native/cxx/quickjs"',
    'GCC_PREPROCESSOR_DEFINITIONS' => preprocessor_definitions,
    'GCC_PREPROCESSOR_DEFINITIONS[config=Profile]' => "#{preprocessor_definitions} NDEBUG=1",
    'GCC_PREPROCESSOR_DEFINITIONS[config=Release]' => "#{preprocessor_definitions} NDEBUG=1",
    'WARNING_CFLAGS' => '-Wno-unused-function -Wno-unused-variable -Wno-unused-parameter -Wno-unused-but-set-variable',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/../Frameworks @loader_path/../Frameworks',
  }
end
