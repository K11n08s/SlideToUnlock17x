# NineUnlock – rootless (Dopamine) derlemesi

minh-ton/NineUnlock tweak'ini iOS 15+ rootless jailbreak'ler (Dopamine, /var/jb) icin
`iphoneos-arm64` mimarisiyle derler.

## Yamanin yaptiklari (`rootless/patch_rootless.py`)
- `THEOS_PACKAGE_SCHEME = rootless`, minimum iOS 15.0, eski SDK 11.2 zorunlulugu kaldirildi
- control: `Architecture: iphoneos-arm64`, surum `1.0.3+rootless`,
  `org.thebigboss.libcolorpicker` -> `ws.hbang.alderis (>= 1.2)` (rootless libcolorpicker shim'i)
- Kod icindeki `/Library/...` ve `/usr/bin/killall` yollari `ROOT_PATH_NS` / `ROOT_PATH` ile /var/jb'ye tasindi
- `/User/Library/Preferences` -> `/var/mobile/Library/Preferences`
- Kaldirilmis `openURL:` -> `openURL:options:completionHandler:`
- Tweak'in kullanmadigi colorpicker baglantisi kaldirildi; ayarlar paketi icin
  `rootless/libcolorpicker.tbd` stub'i ile baglanir (calisma aninda Alderis'in dylib'ini kullanir)

## GitHub Actions ile derleme
1. Bu klasorun icerigini yeni bir GitHub reposuna yukle (`.github` klasoru dahil).
2. Actions sekmesi -> "NineUnlock rootless derle" -> Run workflow.
3. Bitince calismanin sayfasindaki **Artifacts** bolumunden `NineUnlock-rootless-deb` zip'ini indir.

## Elle (Mac + Theos)
```
git clone https://github.com/minh-ton/NineUnlock && cd NineUnlock
rm -rf packages && cp -R /bu/klasor/rootless .
python3 rootless/patch_rootless.py
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
```
Not: arm64e icin yeni ABI yalnizca macOS'ta uretilebilir; Linux'ta derlenen arm64e dilimi
iOS 15+ SpringBoard'da yuklenmez.
