# KeyboardCleanLock

**KeyboardCleanLock**, klavyenizi temizlik amacıyla kilitleyen hafif, modern ve güvenli bir çapraz platform (macOS & Windows) uygulamasıdır.

Klavye kilitlendiğinde harfler, sayılar, yön tuşları, fonksiyon tuşları, ses/parlaklık ve medya tuşları dahil **tüm tuş vuruşları sistem düzeyinde bloke edilir**; fare ve dokunmatik yüzey (trackpad) kesintisiz çalışmaya devam eder.

---

## 🚀 Özellikler

- **Tam Tuş Kilitleme:**
  - **macOS:** `kCGEventKeyDown`, `kCGEventKeyUp`, `kCGEventFlagsChanged` ve `NX_SYSDEFINED` (medya tuşları, ses artır/azalt/sessiz, parlaklık vb.) sistem düzeyinde yutulur. Spotlight (`Cmd + Space`), Mission Control ve sistem sembolik kısayolları kilit süresince kapatılır.
  - **Windows:** `WH_KEYBOARD_LL` düşük seviyeli klavye kancası ile harfler, yön tuşları, Windows tuşu (Başlat menüsü), `Alt + Tab`, `Ctrl + Esc` ve tüm multimedya tuşları engellenir.
- **Fare ve Trackpad Serbesttir:** Tuşlar kilitliyken bile fareniz veya trackpad'inizle "Klavyenin Kilidini Aç" butonuna rahatça tıklayabilirsiniz.
- **Kilit Anında En Üstte Kalma (Always on Top):** Kilit aktifken pencere diğer pencerelerin arkasında kaybolmaz, kilit açma butonu her zaman ekranda görünür.
- **Menü Çubuğu / Sistem Tepsisi (Tray) Entegrasyonu:**
  - **macOS:** Üst menü çubuğundaki durum simgesi üzerinden anlık durum takibi ve kilit açma/kapama.
  - **Windows:** Görev çubuğunun sağ altındaki sistem tepsisi (System Tray) simgesi ve sağ tık menüsü.
- **Sıfır Dış Bağımlılık (Standalone):**
  - Ek çalışma zamanı (Runtime - .NET, Python vb.) gerektirmez, doğrudan yerel C++/Objective-C Win32/Cocoa API'leri ile çalışır.
- **GitHub Actions CI/CD:** Her push ve release işleminde hem macOS (`KeyboardCleanLock-macOS.zip`) hem de Windows (`KeyboardCleanLock-Windows.zip`) sürümleri GitHub sunucularında otomatik derlenir.

---

## 🍏 macOS Kurulum ve Kullanım

### 1. Derleme ve Kurulum
```sh
./make-app.sh
```
Bu komut uygulamayı yerel geliştirici sertifikasıyla imzalar ve doğrudan `/Applications/KeyboardCleanLock.app` konumuna kurar.

### 2. İzinler
macOS Catalina ve sonrasında tüm tuşların engellenebilmesi için iki izin gereklidir:
1. **Erişilebilirlik (Accessibility):** `Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik` -> `KeyboardCleanLock` açılır.
2. **Giriş İzleme (Input Monitoring):** `Sistem Ayarları → Gizlilik ve Güvenlik → Giriş İzleme` -> `KeyboardCleanLock` açılır.
3. Uygulamadaki **"Yeniden Başlat ⟳"** butonuna basılarak hazır hale gelinir.

---

## 🪟 Windows Kurulum ve Kullanım

### 1. Hazır Binary İndirme
GitHub Actions veya [Releases](../../releases) sayfasından `KeyboardCleanLock-Windows.zip` dosyasını indirip doğrudan `KeyboardCleanLock.exe`yi çalıştırabilirsiniz.

### 2. Kaynak Koddan Derleme

#### Seçenek A: Batch Script ile (MSVC veya MinGW)
Visual Studio Developer Command Prompt veya MinGW terminalinde:
```cmd
windows\build.bat
```

#### Seçenek B: CMake ile
```cmd
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
```
Çıktı `build\Release\KeyboardCleanLock.exe` olarak üretilir.

---

## 🛠 Proje Mimarisi

```text
KeyboardCleanLock/
├── Sources/
│   ├── KeyboardCleanLock/          # macOS kaynak kodları (Objective-C, Cocoa, Carbon)
│   │   └── main.m
│   └── KeyboardCleanLockWindows/   # Windows kaynak kodları (C++, Win32 API)
│       ├── main.cpp
│       ├── Resource.h
│       ├── Resource.rc
│       └── app.manifest
├── windows/
│   └── build.bat                   # Windows tek tıkla derleme betiği
├── .github/workflows/
│   └── build.yml                   # Otomatik macOS & Windows GitHub Actions derleme iş akışı
├── CMakeLists.txt                  # Çapraz platform CMake yapılandırması
├── Resources/
│   ├── AppIcon.ico                 # Windows simgesi
│   ├── AppIcon.icns                # macOS simgesi
│   ├── AppIcon.png
│   └── Info.plist
├── make-app.sh                     # macOS derleme ve dağıtım betiği
└── README.md
```

## 📄 Lisans
MIT License - Copyright © 2026 KeyboardCleanLock.
