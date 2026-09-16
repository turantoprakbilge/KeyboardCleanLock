#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <dlfcn.h>

#ifndef NX_SYSDEFINED
#define NX_SYSDEFINED 14
#endif

typedef int (*CGSSetSymbolicHotKeyEnabledFunc)(int, bool);
typedef bool (*CGSIsSymbolicHotKeyEnabledFunc)(int);

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property (strong) NSStatusItem *statusItem;
@property (strong) NSWindow *window;
@property (strong) NSView *cardView;
@property (strong) NSImageView *iconImageView;
@property (strong) NSTextField *titleLabel;
@property (strong) NSTextField *descriptionLabel;
@property (strong) NSButton *actionButton;
@property (strong) NSButton *settingsButton;
@property (strong) NSButton *inputMonitoringButton;
@property (strong) NSButton *relaunchButton;
@property (strong) NSTextField *permissionNoticeLabel;

@property CFMachPortRef eventTap;
@property CFRunLoopSourceRef eventTapSource;
@property BOOL keyboardLocked;

@property (strong) NSMutableArray<NSNumber *> *disabledHotKeyIDs;
@property EventHotKeyRef carbonHotKey1;
@property EventHotKeyRef carbonHotKey2;
@property EventHandlerRef carbonHandler;

@property (strong) NSTimer *permissionPollTimer;
@property (strong) NSTimer *watchdogTimer;
@property BOOL hasShownPermissionPrompt;
@end

static CGEventRef keyboardEventCallback(CGEventTapProxy proxy, CGEventType type,
                                        CGEventRef event, void *userInfo) {
    AppDelegate *delegate = (__bridge AppDelegate *)userInfo;
    if (!delegate || !delegate.keyboardLocked) {
        return event;
    }

    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        if (delegate.eventTap) {
            CGEventTapEnable(delegate.eventTap, true);
        }
        return event;
    }

    if (type == NX_SYSDEFINED) {
        NSEvent *nsEvent = [NSEvent eventWithCGEvent:event];
        if (nsEvent) {
            // Subtype 7 represents auxiliary mouse buttons. Allow mouse input to pass through.
            if (nsEvent.subtype == 7) {
                return event;
            }
        }
        // Discard all other system-defined auxiliary keys (media, volume, brightness, backlight, search)
        return NULL;
    }

    // Discard standard key presses, releases, and modifier flags (Shift, Cmd, Ctrl, Opt, CapsLock, Fn)
    return NULL;
}

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

    // Ensure clean state on startup
    self.disabledHotKeyIDs = [NSMutableArray array];
    [self restoreSystemHotKeys];
    [self unregisterCarbonHotKeys];

    // Automatically unlock if computer is going to sleep
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver:self
                                                           selector:@selector(unlockKeyboard)
                                                               name:NSWorkspaceWillSleepNotification
                                                             object:nil];

    NSImage *appIcon = [self bundleAppIcon];
    if (appIcon) {
        [NSApp setApplicationIconImage:appIcon];
    }

    [self setupStatusItem];
    [self buildWindow];
    [self updateUIState];

    if (![self hasAccessibilityPermission]) {
        NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
    }
    if (![self hasInputMonitoringPermission]) {
        CGRequestListenEventAccess();
    }

    // Periodically check if permission was granted in System Settings
    self.permissionPollTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                                target:self
                                                              selector:@selector(checkPermissionStatus)
                                                              userInfo:nil
                                                               repeats:YES];

    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (NSImage *)bundleAppIcon {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"AppIcon" ofType:@"icns"];
    if (!path) {
        path = [[NSBundle mainBundle] pathForResource:@"AppIcon" ofType:@"png"];
    }
    if (path) {
        return [[NSImage alloc] initWithContentsOfFile:path];
    }
    return [NSImage imageWithSystemSymbolName:@"keyboard.fill" accessibilityDescription:@"KeyboardCleanLock"];
}

- (void)setupStatusItem {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.menu = [self buildStatusMenu];
    [self updateStatusItemAppearance];
}

- (void)updateStatusItemAppearance {
    if (!self.statusItem || !self.statusItem.button) return;

    NSString *symbolName = self.keyboardLocked ? @"lock.fill" : @"keyboard";
    NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:@"KeyboardCleanLock"];
    if (img) {
        img.template = YES;
        self.statusItem.button.image = img;
    }
    self.statusItem.button.toolTip = self.keyboardLocked ? @"KeyboardCleanLock — Klavye Kilitli" : @"KeyboardCleanLock — Hazır";

    self.statusItem.menu = [self buildStatusMenu];
}

- (NSMenu *)buildStatusMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"KeyboardCleanLock"];

    NSString *statusTitle = self.keyboardLocked ? @"Durum: Klavye Kilitli 🔒" : @"Durum: Hazır ✅";
    NSMenuItem *statusItem = [[NSMenuItem alloc] initWithTitle:statusTitle action:nil keyEquivalent:@""];
    [statusItem setEnabled:NO];
    [menu addItem:statusItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSString *toggleTitle = self.keyboardLocked ? @"Klavyenin Kilidini Aç" : @"Klavyeyi Kilitle";
    NSMenuItem *toggleItem = [[NSMenuItem alloc] initWithTitle:toggleTitle action:@selector(toggleLock:) keyEquivalent:@"l"];
    toggleItem.target = self;
    [menu addItem:toggleItem];

    NSMenuItem *windowItem = [[NSMenuItem alloc] initWithTitle:@"Pencereyi Göster" action:@selector(showMainWindow:) keyEquivalent:@"o"];
    windowItem.target = self;
    [menu addItem:windowItem];

    NSMenuItem *resetItem = [[NSMenuItem alloc] initWithTitle:@"İzinleri Sıfırla (TCC Reset)" action:@selector(resetPermissions:) keyEquivalent:@""];
    resetItem.target = self;
    [menu addItem:resetItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"KeyboardCleanLock'tan Çık" action:@selector(quitApp:) keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];

    return menu;
}

- (void)showMainWindow:(id)sender {
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)quitApp:(id)sender {
    [self unlockKeyboard];
    [NSApp terminate:nil];
}

- (void)buildWindow {
    NSRect frame = NSMakeRect(0, 0, 560, 430);
    self.window = [[NSWindow alloc] initWithContentRect:frame
                                              styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable)
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    self.window.title = @"KeyboardCleanLock";
    self.window.releasedWhenClosed = NO;
    self.window.delegate = self;
    [self.window center];

    NSView *root = self.window.contentView;
    root.wantsLayer = YES;

    self.cardView = [[NSView alloc] initWithFrame:root.bounds];
    self.cardView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.cardView.wantsLayer = YES;
    self.cardView.layer.cornerRadius = 14.0;
    [root addSubview:self.cardView];

    // Center icon
    self.iconImageView = [[NSImageView alloc] initWithFrame:NSMakeRect((560 - 72) / 2, 320, 72, 72)];
    self.iconImageView.imageScaling = NSImageScaleProportionallyUpOrDown;
    [self.cardView addSubview:self.iconImageView];

    // Title
    self.titleLabel = [self labelWithText:@"" size:26 weight:NSFontWeightBold alignment:NSTextAlignmentCenter];
    self.titleLabel.frame = NSMakeRect(30, 270, 500, 34);
    [self.cardView addSubview:self.titleLabel];

    // Description
    self.descriptionLabel = [self labelWithText:@"" size:14 weight:NSFontWeightRegular alignment:NSTextAlignmentCenter];
    self.descriptionLabel.frame = NSMakeRect(30, 190, 500, 70);
    self.descriptionLabel.maximumNumberOfLines = 3;
    [self.cardView addSubview:self.descriptionLabel];

    // Action button (Lock / Unlock)
    self.actionButton = [NSButton buttonWithTitle:@"Klavyeyi Kilitle" target:self action:@selector(toggleLock:)];
    self.actionButton.bezelStyle = NSBezelStyleRounded;
    self.actionButton.controlSize = NSControlSizeLarge;
    self.actionButton.font = [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold];
    self.actionButton.frame = NSMakeRect((560 - 240) / 2, 125, 240, 46);
    [self.cardView addSubview:self.actionButton];

    // Permission notice
    self.permissionNoticeLabel = [self labelWithText:@"" size:12 weight:NSFontWeightMedium alignment:NSTextAlignmentCenter];
    self.permissionNoticeLabel.textColor = [NSColor systemOrangeColor];
    self.permissionNoticeLabel.frame = NSMakeRect(20, 68, 520, 42);
    self.permissionNoticeLabel.maximumNumberOfLines = 2;
    [self.cardView addSubview:self.permissionNoticeLabel];

    // Buttons container: 3 buttons
    CGFloat btnW = 160;
    CGFloat gap = 12;
    CGFloat totalW = btnW * 3 + gap * 2;
    CGFloat startX = (560 - totalW) / 2;

    self.settingsButton = [NSButton buttonWithTitle:@"1. Erişilebilirlik" target:self action:@selector(openAccessibilitySettings:)];
    self.settingsButton.bezelStyle = NSBezelStyleRounded;
    self.settingsButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    self.settingsButton.frame = NSMakeRect(startX, 22, btnW, 32);
    [self.cardView addSubview:self.settingsButton];

    self.inputMonitoringButton = [NSButton buttonWithTitle:@"2. Giriş İzleme" target:self action:@selector(openInputMonitoringSettings:)];
    self.inputMonitoringButton.bezelStyle = NSBezelStyleRounded;
    self.inputMonitoringButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    self.inputMonitoringButton.frame = NSMakeRect(startX + btnW + gap, 22, btnW, 32);
    [self.cardView addSubview:self.inputMonitoringButton];

    self.relaunchButton = [NSButton buttonWithTitle:@"Yeniden Başlat ⟳" target:self action:@selector(relaunchApp:)];
    self.relaunchButton.bezelStyle = NSBezelStyleRounded;
    self.relaunchButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    self.relaunchButton.frame = NSMakeRect(startX + (btnW + gap) * 2, 22, btnW, 32);
    [self.cardView addSubview:self.relaunchButton];
}

- (NSTextField *)labelWithText:(NSString *)text size:(CGFloat)size weight:(NSFontWeight)weight alignment:(NSTextAlignment)alignment {
    NSTextField *lbl = [NSTextField labelWithString:text];
    lbl.font = [NSFont systemFontOfSize:size weight:weight];
    lbl.alignment = alignment;
    lbl.lineBreakMode = NSLineBreakByWordWrapping;
    return lbl;
}

- (BOOL)hasAccessibilityPermission {
    return AXIsProcessTrusted();
}

- (BOOL)hasInputMonitoringPermission {
    return CGPreflightListenEventAccess();
}

- (BOOL)hasAllPermissions {
    return [self hasAccessibilityPermission] && [self hasInputMonitoringPermission];
}

- (void)openAccessibilitySettings:(id)sender {
    NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)openInputMonitoringSettings:(id)sender {
    CGRequestListenEventAccess();
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)relaunchApp:(id)sender {
    [self unlockKeyboard];
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/open"];
    task.arguments = @[@"-n", bundlePath];
    [task launchAndReturnError:nil];
    [NSApp terminate:nil];
}

- (void)resetPermissions:(id)sender {
    [self unlockKeyboard];
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
    task.arguments = @[@"reset", @"All", @"local.keyboard-clean-lock"];
    [task launchAndReturnError:nil];
    [task waitUntilExit];
    [self relaunchApp:nil];
}

- (void)checkPermissionStatus {
    if (self.keyboardLocked) return;
    [self updateUIState];
}

- (void)updateUIState {
    BOOL ax = [self hasAccessibilityPermission];
    BOOL listen = [self hasInputMonitoringPermission];
    BOOL allGranted = ax && listen;

    if (self.keyboardLocked) {
        self.window.level = NSFloatingWindowLevel;
        self.cardView.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.95 green:0.25 blue:0.20 alpha:0.12].CGColor;

        NSImage *lockImg = [NSImage imageWithSystemSymbolName:@"lock.fill" accessibilityDescription:@"Kilitli"];
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:56 weight:NSFontWeightSemibold];
        self.iconImageView.image = [lockImg imageWithSymbolConfiguration:config];
        self.iconImageView.contentTintColor = [NSColor systemRedColor];

        self.titleLabel.stringValue = @"Klavye Kilitlendi 🔒";
        self.titleLabel.textColor = [NSColor systemRedColor];

        self.descriptionLabel.stringValue = @"Harfler, yön tuşları, ses, parlaklık ve Spotlight dahil tüm tuşlar kilitlendi.\nKlavyenizi güvenle silebilirsiniz. Fareniz ve trackpad çalışmaktadır.";
        self.descriptionLabel.textColor = [NSColor labelColor];

        self.actionButton.title = @"Klavyenin Kilidini Aç";
        self.actionButton.hidden = NO;

        self.permissionNoticeLabel.stringValue = @"İşiniz bittiğinde fare veya trackpad ile yukarıdaki butona tıklayın.";
        self.permissionNoticeLabel.textColor = [NSColor secondaryLabelColor];
        self.settingsButton.hidden = YES;
        self.inputMonitoringButton.hidden = YES;
        self.relaunchButton.hidden = YES;
    } else {
        self.window.level = NSNormalWindowLevel;
        self.cardView.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.20 green:0.50 blue:0.95 alpha:0.08].CGColor;

        NSImage *kbImg = [NSImage imageWithSystemSymbolName:@"keyboard" accessibilityDescription:@"Klavye"];
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:56 weight:NSFontWeightRegular];
        self.iconImageView.image = [kbImg imageWithSymbolConfiguration:config];
        self.iconImageView.contentTintColor = [NSColor controlAccentColor];

        self.titleLabel.stringValue = @"Temizliğe Hazır";
        self.titleLabel.textColor = [NSColor labelColor];

        self.descriptionLabel.stringValue = @"MacBook klavyenizi temizlemeden önce kilitleyin. Kilitlendiğinde ses, arama, harfler ve yön tuşları dahil hiçbir tuş çalışmaz; fareniz çalışmaya devam eder.";
        self.descriptionLabel.textColor = [NSColor labelColor];

        self.actionButton.title = @"Klavyeyi Kilitle";
        self.actionButton.hidden = NO;

        if (!allGranted) {
            if (!ax && !listen) {
                self.permissionNoticeLabel.stringValue = @"⚠️ Erişilebilirlik ve Giriş İzleme izinleri gereklidir.\n1 ve 2 butonlarına tıklayarak izinleri açın, ardından 'Yeniden Başlat'a basın.";
            } else if (!ax) {
                self.permissionNoticeLabel.stringValue = @"⚠️ Erişilebilirlik izni gereklidir.\n'1. Erişilebilirlik' butonuna tıklayıp izin verin, ardından 'Yeniden Başlat'a basın.";
            } else {
                self.permissionNoticeLabel.stringValue = @"⚠️ Harfler ve yön tuşlarını kilitlemek için 'Giriş İzleme' izni gereklidir.\n'2. Giriş İzleme' butonuna tıklayıp izni açın ve 'Yeniden Başlat'a basın.";
            }
            self.permissionNoticeLabel.textColor = [NSColor systemOrangeColor];
            self.settingsButton.hidden = NO;
            self.inputMonitoringButton.hidden = NO;
            self.relaunchButton.hidden = NO;
        } else {
            self.permissionNoticeLabel.stringValue = @"✅ Tüm izinler aktif (Erişilebilirlik ve Giriş İzleme). Klavyeyi kilitleyebilirsiniz.";
            self.permissionNoticeLabel.textColor = [NSColor systemGreenColor];
            self.settingsButton.hidden = YES;
            self.inputMonitoringButton.hidden = YES;
            self.relaunchButton.hidden = YES;
        }
    }

    [self updateStatusItemAppearance];
}

- (void)toggleLock:(id)sender {
    if (self.keyboardLocked) {
        [self unlockKeyboard];
    } else {
        [self lockKeyboard];
    }
}

#pragma mark - HotKey & Interception Control

#ifndef kVK_Space
#define kVK_Space 0x31
#endif

static CGSSetSymbolicHotKeyEnabledFunc s_setSymbolicHotKeyEnabled = NULL;
static CGSIsSymbolicHotKeyEnabledFunc s_isSymbolicHotKeyEnabled = NULL;

static void initSymbolicHotKeyFuncs(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        s_setSymbolicHotKeyEnabled = (CGSSetSymbolicHotKeyEnabledFunc)dlsym(RTLD_DEFAULT, "CGSSetSymbolicHotKeyEnabled");
        s_isSymbolicHotKeyEnabled = (CGSIsSymbolicHotKeyEnabledFunc)dlsym(RTLD_DEFAULT, "CGSIsSymbolicHotKeyEnabled");
    });
}

static OSStatus carbonHotKeyHandler(EventHandlerCallRef nextHandler, EventRef theEvent, void *userData) {
    // Intercept and swallow the hotkey (e.g. Cmd+Space, Opt+Cmd+Space)
    return noErr;
}

- (void)disableSystemHotKeys {
    initSymbolicHotKeyFuncs();
    if (!s_setSymbolicHotKeyEnabled || !s_isSymbolicHotKeyEnabled) return;

    [self.disabledHotKeyIDs removeAllObjects];
    for (int i = 0; i < 256; i++) {
        if (s_isSymbolicHotKeyEnabled(i)) {
            s_setSymbolicHotKeyEnabled(i, false);
            [self.disabledHotKeyIDs addObject:@(i)];
        }
    }
}

- (void)restoreSystemHotKeys {
    initSymbolicHotKeyFuncs();
    if (!s_setSymbolicHotKeyEnabled) return;

    for (NSNumber *num in self.disabledHotKeyIDs) {
        s_setSymbolicHotKeyEnabled([num intValue], true);
    }
    [self.disabledHotKeyIDs removeAllObjects];
}

- (void)registerCarbonHotKeys {
    if (!self.carbonHandler) {
        EventTypeSpec eventType;
        eventType.eventClass = kEventClassKeyboard;
        eventType.eventKind = kEventHotKeyPressed;
        InstallApplicationEventHandler(&carbonHotKeyHandler, 1, &eventType, NULL, &_carbonHandler);
    }

    if (!self.carbonHotKey1) {
        EventHotKeyID hotKeyID1 = { 'LCK1', 1 };
        RegisterEventHotKey(kVK_Space, cmdKey, hotKeyID1, GetApplicationEventTarget(), 0, &_carbonHotKey1);
    }

    if (!self.carbonHotKey2) {
        EventHotKeyID hotKeyID2 = { 'LCK2', 2 };
        RegisterEventHotKey(kVK_Space, cmdKey | optionKey, hotKeyID2, GetApplicationEventTarget(), 0, &_carbonHotKey2);
    }
}

- (void)unregisterCarbonHotKeys {
    if (self.carbonHotKey1) {
        UnregisterEventHotKey(self.carbonHotKey1);
        self.carbonHotKey1 = NULL;
    }
    if (self.carbonHotKey2) {
        UnregisterEventHotKey(self.carbonHotKey2);
        self.carbonHotKey2 = NULL;
    }
    if (self.carbonHandler) {
        RemoveEventHandler(self.carbonHandler);
        self.carbonHandler = NULL;
    }
}

- (void)showPermissionAlert {
    BOOL ax = [self hasAccessibilityPermission];
    BOOL listen = [self hasInputMonitoringPermission];

    if (!ax) {
        NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
    }
    if (!listen) {
        CGRequestListenEventAccess();
    }

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;

    if (!ax && !listen) {
        alert.messageText = @"Erişilebilirlik ve Giriş İzleme İzni Gerekli";
        alert.informativeText = @"Klavyeyi tam olarak kilitleyebilmek (harfler, yön tuşları, ses ve medya tuşları dahil) için hem 'Erişilebilirlik' hem de 'Giriş İzleme' izinleri gereklidir.\n\n1. '1. Erişilebilirlik' ve '2. Giriş İzleme' butonlarına tıklayıp izinleri açın.\n2. Ardından 'Yeniden Başlat' butonuna tıklayın.";
        [alert addButtonWithTitle:@"1. Erişilebilirlik Ayarları"];
        [alert addButtonWithTitle:@"2. Giriş İzleme Ayarları"];
        [alert addButtonWithTitle:@"Yeniden Başlat ⟳"];
        [alert addButtonWithTitle:@"İptal"];

        NSModalResponse res = [alert runModal];
        if (res == NSAlertFirstButtonReturn) {
            [self openAccessibilitySettings:nil];
        } else if (res == NSAlertSecondButtonReturn) {
            [self openInputMonitoringSettings:nil];
        } else if (res == NSAlertThirdButtonReturn) {
            [self relaunchApp:nil];
        }
    } else if (!listen) {
        alert.messageText = @"Giriş İzleme (Input Monitoring) İzni Gerekli";
        alert.informativeText = @"Erişilebilirlik izni aktif, fakat harfler ve yön tuşlarının kilitlenebilmesi için macOS 'Giriş İzleme' (Input Monitoring) izni de gerekmektedir.\n\n1. 'Giriş İzleme Ayarlarını Aç' butonuna tıklayıp listede KeyboardCleanLock'ı aktif edin.\n2. Ardından 'Yeniden Başlat' butonuna tıklayın.";
        [alert addButtonWithTitle:@"Giriş İzleme Ayarlarını Aç"];
        [alert addButtonWithTitle:@"Yeniden Başlat ⟳"];
        [alert addButtonWithTitle:@"İptal"];

        NSModalResponse res = [alert runModal];
        if (res == NSAlertFirstButtonReturn) {
            [self openInputMonitoringSettings:nil];
        } else if (res == NSAlertSecondButtonReturn) {
            [self relaunchApp:nil];
        }
    } else {
        alert.messageText = @"Erişilebilirlik İzni Gerekli";
        alert.informativeText = @"Klavyeyi kilitleyebilmek için uygulamanın macOS Erişilebilirlik iznine sahip olması gerekmektedir.\n\n⚠️ ÖNEMLİ: Eğer Sistem Ayarları listesinde 'KeyboardCleanLock' zaten ekli görünüyorsa, listedeki 'KeyboardCleanLock'ı seçip alttaki eksi (-) butonu ile silin ve ardından uygulamayı tekrar ekleyip anahtarını açın.\n\nİşlemden sonra 'Yeniden Başlat' butonuna tıklayın.";
        [alert addButtonWithTitle:@"Erişilebilirlik Ayarlarını Aç"];
        [alert addButtonWithTitle:@"Yeniden Başlat ⟳"];
        [alert addButtonWithTitle:@"İptal"];

        NSModalResponse res = [alert runModal];
        if (res == NSAlertFirstButtonReturn) {
            [self openAccessibilitySettings:nil];
        } else if (res == NSAlertSecondButtonReturn) {
            [self relaunchApp:nil];
        }
    }
}

#pragma mark - Lock & Unlock Control

- (void)lockKeyboard {
    if (self.keyboardLocked) return;

    if (![self hasAllPermissions]) {
        [self showPermissionAlert];
        return;
    }

    // Attach session-level CGEventTap to swallow all keystrokes and media/volume keys
    CGEventMask mask = (1ULL << kCGEventKeyDown) |
                       (1ULL << kCGEventKeyUp) |
                       (1ULL << kCGEventFlagsChanged) |
                       (1ULL << NX_SYSDEFINED);

    self.eventTap = CGEventTapCreate(kCGSessionEventTap,
                                     kCGHeadInsertEventTap,
                                     kCGEventTapOptionDefault,
                                     mask,
                                     keyboardEventCallback,
                                     (__bridge void *)self);

    if (!self.eventTap) {
        [self showPermissionAlert];
        return;
    }

    self.eventTapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, self.eventTap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), self.eventTapSource, kCFRunLoopCommonModes);
    CGEventTapEnable(self.eventTap, true);

    // Disable all symbolic hotkeys (Spotlight Search, Mission Control, Dictation, etc.)
    [self disableSystemHotKeys];

    // Register Carbon hotkeys to consume Cmd+Space as secondary defense
    [self registerCarbonHotKeys];

    self.keyboardLocked = YES;

    // Watchdog timer to ensure event tap stays active
    self.watchdogTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                          target:self
                                                        selector:@selector(watchdogCheck)
                                                        userInfo:nil
                                                         repeats:YES];
    [self updateUIState];
}

- (void)watchdogCheck {
    if (self.keyboardLocked && self.eventTap) {
        if (!CGEventTapIsEnabled(self.eventTap)) {
            CGEventTapEnable(self.eventTap, true);
        }
    }
}

- (void)unlockKeyboard {
    // 1. Restore symbolic hotkeys (Spotlight, Mission Control, etc.)
    [self restoreSystemHotKeys];

    // 2. Unregister Carbon hotkeys
    [self unregisterCarbonHotKeys];

    // 3. Disable watchdog timer
    if (self.watchdogTimer) {
        [self.watchdogTimer invalidate];
        self.watchdogTimer = nil;
    }

    // 4. Disable and release event tap
    if (self.eventTapSource) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), self.eventTapSource, kCFRunLoopCommonModes);
        CFRelease(self.eventTapSource);
        self.eventTapSource = NULL;
    }

    if (self.eventTap) {
        CGEventTapEnable(self.eventTap, false);
        CFRelease(self.eventTap);
        self.eventTap = NULL;
    }

    self.keyboardLocked = NO;
    [self updateUIState];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self.window orderOut:nil];
    return NO;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self unlockKeyboard];
    if (self.permissionPollTimer) {
        [self.permissionPollTimer invalidate];
        self.permissionPollTimer = nil;
    }
}

@end

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "--status") == 0) {
            printf("TRUSTED: %d\n", AXIsProcessTrusted());
            return 0;
        }
        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
