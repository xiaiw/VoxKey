cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "audio_sessions.cpp"
  "flutter_window.cpp"
  "hotkey_manager.cpp"
  "key_hook.cpp"
  "main.cpp"
  "media_control.cpp"
  "overlay_window.cpp"
  "process_info.cpp"
  "tray_icon.cpp"
  "utils.cpp"
  "window_processes.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
target_link_libraries(${BINARY_NAME} PRIVATE "ole32.lib")
# 进程图标提取（shell32）、媒体会话控制（WinRT -> windowsapp.lib）
target_link_libraries(${BINARY_NAME} PRIVATE "shell32.lib" "user32.lib" "gdi32.lib")
target_link_libraries(${BINARY_NAME} PRIVATE "windowsapp.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# C++/WinRT（SMTC 媒体会话）头文件位于 Windows SDK 的 cppwinrt 目录
if(MSVC)
  file(GLOB _WINRT_SDK_DIRS "C:/Program Files (x86)/Windows Kits/10/Include/10.0.*")
  if(_WINRT_SDK_DIRS)
    list(SORT _WINRT_SDK_DIRS)
    list(REVERSE _WINRT_SDK_DIRS)
    list(GET _WINRT_SDK_DIRS 0 _WINRT_SDK_DIR)
    if(EXISTS "${_WINRT_SDK_DIR}/cppwinrt/winrt/base.h")
      target_include_directories(${BINARY_NAME} PRIVATE "${_WINRT_SDK_DIR}/cppwinrt")
    endif()
  endif()
  # C++/WinRT 头文件在 /W4 下可能产生第三方告警，单文件关闭 warnings-as-errors
  set_source_files_properties("media_control.cpp" PROPERTIES COMPILE_OPTIONS "/WX-")
endif()

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# 源码含中文注释，强制以 UTF-8 解析，避免在 GBK(936) 代码页下被误读
if(MSVC)
  target_compile_options(${BINARY_NAME} PRIVATE "/utf-8")
endif()
