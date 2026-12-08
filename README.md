# SlideToUnlock17x

iOS 9 style lock screen for rootless jailbreaks (Dopamine) on iOS 15 – 17.

## Features
- **Slide to unlock** – iOS 9 label with glint, scaled to the screen width. Swipe right to unlock.
- **iOS 9 notifications** – no platters, thin separators, blur behind the list, square banners.
- **Smart hiding** – the slider steps aside while notifications or the player are visible.
- **iOS 9 lock sound**
- **iOS 9 music player** (experimental, off by default)

All options live in Settings → SlideToUnlock17x. Turning a module on or off needs a respring.

## Building
The included GitHub Actions workflow builds the package on macOS (required for the arm64e ABI used on A12+ devices).
Run it from the Actions tab and download `SlideToUnlock17x-deb` from the run's Artifacts.

Local build with Theos on macOS:
```
make clean package FINALPACKAGE=1
```
The project targets the iPhoneOS 16.5 SDK from theos/sdks, which includes the private Preferences framework.

## Notes
- Remove other lock screen tweaks that do the same job before installing.
- If SpringBoard ever fails to start, Dopamine boots into safe mode; uninstall the package from Sileo there.

## License
MIT. See [LICENSE](LICENSE).
