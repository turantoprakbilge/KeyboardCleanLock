# KeyboardCleanLock

**KeyboardCleanLock** is a lightweight, standalone cross-platform utility (**macOS & Windows**) that temporarily locks keyboard input so you can safely clean your keyboard without triggering accidental keystrokes or shortcuts.

While locked, all keystrokes — including letters, numbers, arrow keys, function keys, volume/brightness, and media keys — are intercepted at the OS level, while the mouse and trackpad remain fully functional.

## Features

- **System-Level Key Interception:**
  - **macOS (Objective-C / Cocoa / Carbon):** Intercepts `kCGEventKeyDown`, `kCGEventKeyUp`, `kCGEventFlagsChanged`, and `NX_SYSDEFINED` (media, volume, and brightness keys) and suppresses system shortcuts such as Spotlight (`Cmd + Space`) and Mission Control while active.
  - **Windows (C++ / Win32):** Uses a low-level keyboard hook (`WH_KEYBOARD_LL`) to block standard keys, navigation keys, Windows key, `Alt + Tab`, `Ctrl + Esc`, and multimedia keys.
- **Mouse & Trackpad Unblocked:** Click **Unlock Keyboard** at any time with your mouse or trackpad.
- **Always-on-Top Lock Window:** Keeps the unlock control visible above other windows while locked.
- **Menu Bar / System Tray Integration:** Quick lock/unlock controls from the macOS menu bar or Windows system tray.
- **Zero External Runtime Dependencies:** Native compiled binaries using OS APIs directly (no .NET, Electron, or Python runtime required).
- **Automated CI/CD:** GitHub Actions builds both macOS and Windows binaries automatically on push/release.

## macOS Setup & Build

### Build & Install
```sh
./make-app.sh
```
Compiles, signs with a local certificate, and installs to `/Applications/KeyboardCleanLock.app`.

### Required Permissions
On macOS Catalina and later, grant both permissions so all key events can be intercepted:
1. **Accessibility:** `System Settings → Privacy & Security → Accessibility` → enable `KeyboardCleanLock`.
2. **Input Monitoring:** `System Settings → Privacy & Security → Input Monitoring` → enable `KeyboardCleanLock`.
3. Click **Restart** inside the app to apply permissions.

## Windows Setup & Build

### Build with Batch Script (MSVC or MinGW)
From a Visual Studio Developer Command Prompt or MinGW shell:
```cmd
windows\build.bat
```

### Build with CMake
```cmd
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
```
Output binary: `build\Release\KeyboardCleanLock.exe`.

## Project Structure

```text
KeyboardCleanLock/
├── Sources/
│   ├── KeyboardCleanLock/          # macOS app (Objective-C, Cocoa, Carbon)
│   │   └── main.m
│   └── KeyboardCleanLockWindows/   # Windows app (C++, Win32 API)
│       ├── main.cpp
│       ├── Resource.h
│       ├── Resource.rc
│       └── app.manifest
├── windows/build.bat               # Windows build script
├── CMakeLists.txt                  # Cross-platform CMake config
├── Resources/                      # App icons & Info.plist
├── make-app.sh                     # macOS build & bundle script
└── README.md
```

## License

MIT — see [LICENSE](LICENSE).
