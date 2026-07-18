# Sleep

<p align="left">
    <img src="https://img.shields.io/badge/macOS-15.0+-000000.svg?style=flat&logo=apple&logoColor=white" alt="macOS 15.0+">
    <img src="https://img.shields.io/badge/Swift-5.5+-F05138.svg?style=flat&logo=swift&logoColor=white" alt="Swift 5.5+">
    <img src="https://img.shields.io/badge/License-MIT-blue.svg?style=flat" alt="MIT License">
</p>

**Sleep** is an incredibly lightweight, entirely native macOS menu bar application designed to quickly prevent or allow your Mac to sleep. Built with pure Swift and modern AppKit, it elegantly blends into the macOS ecosystem.

<br>

## ✨ Features

- **Native Apple Aesthetic**: Designed with pixel-perfect native SF Symbols and modern macOS geometry. It dynamically adapts to light, dark, and tinted system UI modes seamlessly.
- **One-Time Authorization**: Utilizes a secure, intelligent mechanism to bypass continuous password prompts. Upon the first launch, it inserts a managed `sudoers` rule for `pmset`. Subsequent toggles are instant and silent.
- **Zero Overhead**: Built strictly with native AppKit. No heavy background daemons, no Electron, and no unnecessary tracking. It simply toggles your system's built-in power management flags.
- **Global Localization**: Supports 13 major languages out-of-the-box, ensuring users worldwide see their native OS terminology.

## 🛠 How it Works

Unlike traditional keep-awake apps that create dummy caffeinate processes or run continuous loops, **Sleep** interacts directly with macOS's core power management utility: `pmset`.

When you toggle the app, it runs:
```bash
sudo pmset -a disablesleep 1
```
or 
```bash
sudo pmset -a disablesleep 0
```

To prevent the macOS terminal from asking for your administrator password every time you click the menu bar icon, the application requests administrative privileges **exactly once** via an official OS prompt to create a specific configuration in `/private/etc/sudoers.d/sleepmode-pmset`. This allows your user account to execute *only* the `disablesleep` commands securely, without a password.

## 🚀 Installation & Building

1. Clone this repository:
   ```bash
   git clone https://github.com/sadowy0/Sleep.git
   ```
2. Open the project in Xcode:
   ```bash
   open Sleep.xcodeproj
   ```
3. Build and Run the project (`Cmd + R`), or use the provided script to build a Release version:
   ```bash
   ./scripts/build_and_run.sh
   ```

## 🌍 Supported Languages

The application is fully localized in: English, Polish, Spanish, French, German, Italian, Portuguese, Russian, Chinese, Japanese, Korean, Arabic, and Hindi. Translations use accurate, native system terminology (e.g. *Ruhezustand*, *Reposo*, *Veille*).

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
