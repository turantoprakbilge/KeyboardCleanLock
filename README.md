# KeyboardCleanLock

MacBook klavyesini temizlik amacıyla kilitleyen hafif ve güvenli bir macOS uygulamasıdır. 

Üst menü çubuğunda (Menu Bar) yer alan klavye simgesi veya uygulama penceresi üzerinden tek tıkla klavye kilitlenebilir. Klavye kilitlendiğinde tüm tuşlar (harfler, sayılar, fonksiyon tuşları, ses/parlaklık ve medya tuşları, modifier tuşları) yutulur; fare ve trackpad çalışmaya devam eder.

## Özellikler

- **Tam Tuş Kilitleme:** `kCGEventKeyDown`, `kCGEventKeyUp`, `kCGEventFlagsChanged` ve `NX_SYSDEFINED` (medya tuşları, ses artır/azalt/sessiz, parlaklık, klavye aydınlatması vb.) sistem düzeyinde yutulur.
- **Spotlight ve Sistem Kısayolları Engelleme:** `Cmd + Space`, `Opt + Cmd + Space` ve arama tuşları CoreGraphics `CGSSetSymbolicHotKeyEnabled` ve Carbon `RegisterEventHotKey` ile kilit süresince tamamen devre dışı bırakılır, kilit açıldığında otomatik geri yüklenir.
- **Fare ve Trackpad Korunur:** Tuşlar kilitliyken bile fareniz veya trackpad'inizle "Klavyenin Kilidini Aç" butonuna rahatça tıklayabilirsiniz.
- **Kilit Esnasında Ön Planda Kalma:** Kilit aktifken pencere `NSFloatingWindowLevel` seviyesine çıkarak diğer pencerelerin arkasında kaybolmaz.
- **Menü Çubuğu Entegrasyonu:** Üst menü çubuğundaki klavye simgesi hem güncel durumu gösterir (kilitli/hazır) hem de sağ tık/tıklama ile hızlı kilit menüsü sunar.
- **Watchdog Timer:** Olası macOS event tap zaman aşımlarında filtreyi otomatik olarak devrede tutar.
- **Kalıcı İmzalama (Persistent TCC):** Yerel geliştirici sertifikası ile imzalanarak `/Applications/KeyboardCleanLock.app` içine kurulur; böylece her derlemede izin kaybı yaşanmaz.

## Kurulum ve İzin Gereksinimi

1. Projeyi derleyin ve kurun:
```sh
./make-app.sh
```
Bu komut uygulamayı derler, imzalar ve otomatik olarak `/Applications/KeyboardCleanLock.app` konumuna yerleştirir.

2. macOS Erişilebilirlik (Accessibility) İzni:
- **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** ekranına gidin.
- Listede **KeyboardCleanLock** yanındaki anahtarı açın (eğer daha önceden kalmış eski bir kayıt varsa, seçip alttaki eksi `-` butonu ile silin ve `/Applications` altındaki yeni uygulamayı ekleyin).
- Uygulama penceresindeki **"Yeniden Başlat ⟳"** butonuna tıklayın.

## Kullanım

- Uygulamayı Spotlight (`Cmd + Space`), Launchpad veya Finder → Uygulamalar üzerinden başlatabilirsiniz.
- Klavyenizi temizlemeden önce **"Klavyeyi Kilitle"** butonuna basın.
- Temizlik bittiğinde farenizle **"Klavyenin Kilidini Aç"** butonuna tıklayın.
