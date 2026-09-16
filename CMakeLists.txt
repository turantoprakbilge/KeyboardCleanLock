cmake_minimum_required(VERSION 3.16)
project(KeyboardCleanLock VERSION 1.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(WIN32)
    enable_language(RC)

    # Static C runtime to avoid missing MSVCP140.dll / VCRUNTIME140.dll on target machines
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

    set(SOURCES
        Sources/KeyboardCleanLockWindows/main.cpp
        Sources/KeyboardCleanLockWindows/Resource.rc
    )

    add_executable(KeyboardCleanLock WIN32 ${SOURCES})

    target_include_directories(KeyboardCleanLock PRIVATE
        Sources/KeyboardCleanLockWindows
    )

    target_link_libraries(KeyboardCleanLock PRIVATE
        user32
        gdi32
        shell32
        comctl32
        uxtheme
    )

    if(MSVC)
        target_compile_options(KeyboardCleanLock PRIVATE /W4 /O2)
    elseif(MINGW)
        target_compile_options(KeyboardCleanLock PRIVATE -Wall -O2)
        target_link_options(KeyboardCleanLock PRIVATE -static -mwindows)
    endif()
endif()
