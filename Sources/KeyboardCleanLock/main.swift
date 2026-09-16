import AppKit
import ApplicationServices
import SwiftUI

/// Owns the system event tap used to discard physical keyboard events while cleaning.
final class KeyboardShield: ObservableObject {
    @Published private(set) var isLocked = false
    @Published private(set) var errorMessage: String?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    func lock() {
        guard !isLocked else { return }

        let eventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: keyboardEventCallback,
            userInfo: nil
        )

        guard let eventTap else {
            errorMessage = "KeyboardCleanLock needs Input Monitoring permission. Open System Settings, allow it, then try again."
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        errorMessage = nil
        isLocked = true
    }

    func unlock() {
        guard let eventTap else { return }
        CGEvent.tapEnable(tap: eventTap, enable: false)
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        self.runLoopSource = nil
        self.eventTap = nil
        isLocked = false
    }

    deinit { unlock() }
}

/// Returning nil prevents the event from reaching macOS. Mouse events are never selected.
private func keyboardEventCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }
    return nil
}

@main
struct KeyboardCleanLockApp: App {
    @StateObject private var shield = KeyboardShield()

    var body: some Scene {
        WindowGroup {
            ContentView(shield: shield)
                .frame(minWidth: 520, minHeight: 390)
        }
        .windowResizability(.contentSize)

        MenuBarExtra(
            "Keyboard Clean Lock",
            systemImage: shield.isLocked ? "keyboard.badge.ellipsis.fill" : "keyboard"
        ) {
            MenuBarContent(shield: shield)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarContent: View {
    @ObservedObject var shield: KeyboardShield

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(
                shield.isLocked ? "Keyboard locked" : "Keyboard ready",
                systemImage: shield.isLocked ? "lock.fill" : "keyboard"
            )
            .font(.headline)

            Text(shield.isLocked
                 ? "Keys are ignored. Click below to unlock."
                 : "Lock the keyboard before cleaning it.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button(shield.isLocked ? "Unlock keyboard" : "Lock keyboard") {
                shield.isLocked ? shield.unlock() : shield.lock()
            }
            .keyboardShortcut(.defaultAction)

            if let errorMessage = shield.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()
            Button("Quit KeyboardCleanLock") { NSApplication.shared.terminate(nil) }
        }
        .padding()
        .frame(width: 280)
    }
}

private struct ContentView: View {
    @ObservedObject var shield: KeyboardShield

    var body: some View {
        ZStack {
            LinearGradient(
                colors: shield.isLocked ? [.red.opacity(0.95), .orange.opacity(0.86)] : [.indigo, .blue],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Image(systemName: shield.isLocked ? "keyboard.badge.ellipsis.fill" : "keyboard.fill")
                    .font(.system(size: 62, weight: .medium))
                    .symbolRenderingMode(.hierarchical)

                Text(shield.isLocked ? "Keyboard locked" : "Ready to clean")
                    .font(.system(size: 34, weight: .bold, design: .rounded))

                Text(shield.isLocked
                     ? "Every keyboard key is being ignored. Your mouse and trackpad still work."
                     : "Lock the keyboard before wiping it down. Your mouse and trackpad will keep working.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)

                if let errorMessage = shield.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: 440)
                }

                Button(action: { shield.isLocked ? shield.unlock() : shield.lock() }) {
                    Label(shield.isLocked ? "Unlock keyboard" : "Lock keyboard", systemImage: shield.isLocked ? "lock.open.fill" : "lock.fill")
                        .font(.title3.weight(.semibold))
                        .frame(minWidth: 220)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(shield.isLocked ? .black.opacity(0.8) : .indigo.opacity(0.85))
                .accessibilityHint(shield.isLocked ? "Unlocks the keyboard using your mouse or trackpad." : "Prevents keyboard input until you unlock it with your mouse or trackpad.")

                if shield.isLocked {
                    Text("To finish, click “Unlock keyboard” with your mouse or trackpad.")
                        .font(.footnote.weight(.medium))
                } else {
                    Text("First use: macOS may ask you to allow Input Monitoring.")
                        .font(.footnote.weight(.medium))
                }
            }
            .foregroundStyle(.white)
            .padding(34)
        }
    }
}
