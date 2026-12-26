# Audio Recorder for Linux (Wayland + Vulkan): the platform entry point around src_AudioRecorder (submodule).
#
#   scripts/build.sh                 Release into build/linux
#
# Shared first-party libraries: ONE checkout of each next to this repository (siblings), never a per-app copy.
# Override with -DVK_CANVAS_DIR=... -DFONT_ENGINE_DIR=... -DVKC_DIR=...
cmake_minimum_required(VERSION 3.22)
project(audio_recorder_linux LANGUAGES C CXX)

get_filename_component(MINERVARR_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(VK_CANVAS_DIR   "${MINERVARR_ROOT}/src_VkCanvasLbLaw"   CACHE PATH "src_VkCanvasLbLaw checkout (shared)")
set(FONT_ENGINE_DIR "${MINERVARR_ROOT}/src_VulkanFontEngine" CACHE PATH "src_VulkanFontEngine checkout (shared)")
set(VKC_DIR         "${MINERVARR_ROOT}/src_VkCompute"        CACHE PATH "src_VkCompute checkout (shared, optional)")
set(APP_SHELL_DIR   ${VK_CANVAS_DIR}/app_shell)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()
find_package(Threads REQUIRED)

# ---------- vk_canvas + app_shell (the framework the shared GUI sits on) ----------
# The engine and app_shell are portable; the Wayland glue is this repository's own working copy (glue/).
add_subdirectory(${VK_CANVAS_DIR} vk_canvas_build)

# What the app tells its shell. APP_SHELL_STATE_HOME names a directory under
# $HOME; empty keeps state beside the executable (a build tree stays one folder).
set(RECORDER_STATE_HOME "" CACHE STRING
    "Directory name under $HOME for settings/cache (e.g. .audio_recorder). Empty = beside the executable.")
set(APP_SHELL_APP_NAME     "audio_recorder"  CACHE STRING "" FORCE)
set(APP_SHELL_WIN_CLASS    "AudioRecorderMain" CACHE STRING "" FORCE)
set(APP_SHELL_WINDOW_TITLE "Audio Recorder"  CACHE STRING "" FORCE)
set(APP_SHELL_APP_ID       "audio-recorder"  CACHE STRING "" FORCE)
if(RECORDER_STATE_HOME)
    set(APP_SHELL_STATE_HOME "${RECORDER_STATE_HOME}" CACHE STRING "" FORCE)
endif()
add_subdirectory(${APP_SHELL_DIR} app_shell_build)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/glue glue_build)

# ---------- the essential code (engine, recorder_core, recorder_gui) ----------
set(RECORDER_GUI_LINK_LIBS app_shell app_shell_wayland vk_canvas_engine vk_canvas_text vk_canvas_wayland)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/src_AudioRecorder src_AudioRecorder_build)

# ---------- shaders ----------
# Compiled SPIR-V lands in <build>/assets/shaders, next to the executable, which
# is where the Wayland host's asset reader looks.
include(${RECORDER_SLANGC_CMAKE})
recorder_resolve_slangc()
include(${VK_CANVAS_DIR}/cmake/VceShaders.cmake)
set(SHADER_DIR ${CMAKE_BINARY_DIR}/assets/shaders)
# Canvas shaders (overlay/image/shape and the composite/tiling/coverage path) are
# owned by vk_canvas; only the text atlas shaders (text_*) stay in the font engine.
vce_compile_slang(recorder_shaders_font ${SHADER_DIR} ${FONT_ENGINE_DIR}/shaders_src
    text_vert text_frag)
vce_compile_slang_stage(recorder_shaders_compute ${SHADER_DIR} ${VK_CANVAS_DIR}/shaders_src
    compute tiling coverage)
vce_compile_slang(recorder_shaders_canvas ${SHADER_DIR} ${VK_CANVAS_DIR}/shaders_src
    composite_vert composite_frag
    overlay_vert overlay_frag image_vert image_frag shape_vert shape_frag)

# ---------- the app ----------
add_executable(audio_recorder
    bridge.cc
    linux_main.cc)
target_compile_options(audio_recorder PRIVATE -Wall -ffp-contract=off -fno-math-errno)
target_link_libraries(audio_recorder PRIVATE recorder_gui recorder_core Threads::Threads)
add_dependencies(audio_recorder recorder_shaders_font recorder_shaders_compute recorder_shaders_canvas)

# The one font the UI uses, where FileAssetReader looks for "fonts/cmu.ttf".
add_custom_command(TARGET audio_recorder POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory $<TARGET_FILE_DIR:audio_recorder>/fonts
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        ${RECORDER_FONT_FILE}
        $<TARGET_FILE_DIR:audio_recorder>/fonts/cmu.ttf)
