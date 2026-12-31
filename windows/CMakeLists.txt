cmake_minimum_required(VERSION 3.14)

set(PROJECT_NAME "quickjs_engine")
project(${PROJECT_NAME} LANGUAGES CXX C)

set(PLUGIN_NAME "${PROJECT_NAME}_plugin")

# Pomelo-reader patch: 默认链接仓库内置的预编译 quickjs_c_bridge_plugin.dll；
# 设 QUICKJS_BUILD_FROM_SOURCE=1 或预编译文件缺失时回退源码编译。
set(QUICKJS_PREBUILT_DLL "${CMAKE_CURRENT_SOURCE_DIR}/prebuilt/x64/quickjs_c_bridge_plugin.dll")
set(QUICKJS_USE_PREBUILT OFF)
if(NOT DEFINED ENV{QUICKJS_BUILD_FROM_SOURCE} OR NOT "$ENV{QUICKJS_BUILD_FROM_SOURCE}" STREQUAL "1")
  if(EXISTS "${QUICKJS_PREBUILT_DLL}")
    set(QUICKJS_USE_PREBUILT ON)
  endif()
endif()

if(QUICKJS_USE_PREBUILT)
  add_library(quickjs_c_bridge_plugin SHARED IMPORTED GLOBAL)
  set_target_properties(quickjs_c_bridge_plugin PROPERTIES
    IMPORTED_LOCATION "${QUICKJS_PREBUILT_DLL}"
  )
else()
  add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../native" "${CMAKE_BINARY_DIR}/quickjs_engine_native")
endif()

add_library(${PLUGIN_NAME} SHARED "quickjs_engine_plugin.cpp")
if(MSVC)
  target_compile_options(${PLUGIN_NAME} PRIVATE /utf-8)
endif()
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin)

set(quickjs_engine_bundled_libraries
  $<TARGET_FILE:quickjs_c_bridge_plugin>
  PARENT_SCOPE
)
