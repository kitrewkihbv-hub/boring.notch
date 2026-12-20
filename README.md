<h1 align="center">
  <br>
  <a href="http://theboring.name"><img src="https://framerusercontent.com/images/RFK4vs0kn8pRMuOO58JeyoemXA.png?scale-down-to=256" alt="Boring Notch" width="150"></a>
  <br>
  Boring Notch
  <br>
</h1>


<p align="center">
  <a title="Crowdin" target="_blank" href="https://crowdin.com/project/boring-notch"><img src="https://badges.crowdin.net/boring-notch/localized.svg"></a>
  <img src="https://github.com/TheBoredTeam/boring.notch/actions/workflows/cicd.yml/badge.svg" alt="TheBoringNotch Build & Test" style="margin-right: 10px;" />
  <a href="https://discord.gg/c8JXA7qrPm">
    <img src="https://dcbadge.limes.pink/api/server/https://discord.gg/c8JXA7qrPm?style=flat" alt="Discord Badge" />
  </a>
  <a href="https://www.ko-fi.com/alexander5015">
    <img src="https://srv-cdn.himpfen.io/badges/kofi/kofi-flat.svg" alt="Ko-Fi" />
  </a>
</p>

<p align="center">
  <a href="https://trendshift.io/repositories/14815?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-14815" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/14815" alt="TheBoredTeam%2Fboring.notch |    Trendshift" width="250" height="55"/></a>
</p>
<!--Welcome to **Boring.Notch**, the coolest way to make your MacBook's notch the star of the show! Forget about those boring status bars—our notch turns into a dynamic music control center, complete with a snazzy visualizer and all the music controls you need. It's like having a mini concert right at the top of your screen! -->

Say hello to **Boring Notch**, the coolest way to make your MacBook’s notch the star of the show! Say goodbye to boring status bars: with Boring Notch, your notch transforms into a dynamic music control center, complete with a vibrant visualizer and all the essential music controls you need. But that’s just the start! Boring Notch also offers calendar integration, a handy file shelf with AirDrop support, a complete MacOS HUD replacement and more!

<p align="center">
  <img src="https://github.com/user-attachments/assets/2d5f69c1-6e7b-4bc2-a6f1-bb9e27cf88a8" alt="Demo GIF" />
</p>

<!--https://github.com/user-attachments/assets/19b87973-4b3a-4853-b532-7e82d1d6b040-->
---
<!--## Table of Contents
- [Installation](#installation)
- [Usage](#usage)
- [Roadmap](#-roadmap)
- [Building from Source](#building-from-source)
- [Contributing](#-contributing)
- [Join our Discord Server](#join-our-discord-server)
- [Star History](#star-history)
- [Buy us a coffee!](#buy-us-a-coffee)
- [Acknowledgments](#-acknowledgments)-->

> **Ad-hoc test builds:** The GitHub Actions Dynamic Island test artifact is not notarized and is signed without an Apple Developer identity. To allow its bundled media frameworks to load, that test build opts out of hardened runtime library validation; the app sandbox and other hardened runtime protections remain enabled. This weakens protection against loading untrusted libraries. The normal project entitlements and release-signing workflow do not include this exception.

## iPhone-style Dynamic Island

The Dynamic Island home combines the app's selected media controller with a clock, battery status, and quick 1, 5, 10, and 30 minute island timers. The three dots switch between Now Playing, clock/timer, and Shelf (when enabled); the tray icon also opens Shelf, and the gear opens Settings. On displays with a physical notch, the expanded card sits below the camera housing. The compact media activity shows artwork, a scrolling title when needed, remaining time when the source provides a duration, and a decorative animated equalizer; system HUDs remain available. The Shelf uses the same rounded island surface with the original file and quick-share functionality. Drag files from Finder or the Shelf onto its Trash icon to move the actual original files to macOS Trash (not just remove Shelf shortcuts); unsuccessful Shelf moves remain on the Shelf. Text, web links and promised-file copies are not accepted by this Trash target.

When idle and not hovered, the software island fades away; move the pointer to the top center to reveal it again. Playing media alone does not keep it visible: move the pointer to the top center to see the compact media pill, and click it to expand. Timers and temporary system notifications can still appear without hovering; a paused track remains available inside the expanded home. A physical camera notch is part of the display and cannot disappear. Hovering reveals the compact pill; click it to expand. The expanded island stays open until you click outside; dragging files does not count as an outside click. It returns to the pill, which fades after the pointer leaves unless a timer or system notification is active. Classic mode retains its hover-to-open setting, and the optional animated face follows the existing setting. macOS Reduce Motion reduces the island's movement.

In **Settings → Media → Media controls**, drag controls into the five slots or use the slot menus to choose them. The same layout applies to the Dynamic Island and classic players. An empty slot stays empty. Shuffle, repeat, seeking, volume and favorite commands depend on the selected source and what the current media app supports; volume and favorite are limited to supported apps. System Now Playing transport commands go through the MediaRemote adapter; seeking uses the app's long-running process first and falls back to the adapter if the seek function is unavailable. Both use private macOS APIs and depend on the active player; Safari and websites may not expose next, previous or shuffle, and in those cases use the website's controls. The island also supports lyrics and media appearance settings. When enabled, Calendar and Mirror add their own island pages; Calendar and Reminders need macOS permission, and the mirror only starts the camera after you click it. Lyrics may use a web lookup that sends the track title and artist to LRCLIB. Settings that conflict with the island's fixed hover-to-reveal and click-to-expand interaction remain classic-only.

The last island page dot opens **System**: Restart, Shut down, and a scrollable list of running regular apps. Click an app to open Activity Monitor, then search for its name or PID and choose whether to quit it; the app is not automatically selected or quit. Force quitting can lose unsaved work. Finder, background processes, and Boring Notch itself are excluded from the island list. Restart and shut down use macOS System Events with a narrowly scoped Automation sandbox exception; macOS may ask for Automation permission, and open apps can cancel the request. These controls request a normal shutdown, not a forced power-off.

**Building from source:** run `mediaremote-adapter/rebuild.sh` with CMake installed before building the Xcode project. This replaces the legacy bundled framework with the pinned upstream adapter source (commit `18af4719f360334c00b64d7f3ff536530b4a479f`), including its fix for seek commands exiting before delivery. The test-build workflow runs this automatically. The tracked prebuilt framework is the original upstream artifact and does not include that fix until rebuilt.

The quick-timer buttons and the plus button start a separate **island timer**, not a timer in Apple Clock. Set a custom duration with the plus button; choose, import, preview, or remove a ringtone in **Settings → Timer**. Imported files are copied into the app container (maximum 100 MB). While the app is running, the alarm plays the full sound with the selected volume and play count (1–10); cancel the finished timer to stop it. For an alert delivered while the app is closed, macOS plays a converted notification sound once, at the system notification volume, limited to the first 29 seconds. If a sound file is missing, playback falls back to a system alert. The countdown starts immediately. macOS asks for notification permission so an alert can be scheduled when the app is closed; if permission or scheduling fails, the app warns you and the timer can still sound while Boring Notch is running. Pause, resume, and cancel are available on the timer page. The clock icon opens Apple Clock for its own timers. Notification, Focus, sound, and sleep settings can affect alerts. Test the timer on your Mac before relying on it. The home uses the original Boring Notch media source selected under **Settings → Media**. Select **Now Playing** for the system-wide media session, including compatible video apps and browsers. It depends on macOS and on each app reporting playback and supporting commands; it is not a guarantee for every app. The original compatibility check may mark Now Playing unavailable and fall back to Apple Music. This build does not add the Übersicht widget's MacTube bridge or browser AppleScript polling.

If Boring Notch exits unexpectedly after its code begins running, the next successful launch shows the last recorded startup step and offers to open Console or copy the details. The record is stored locally. A force quit, shutdown, or system termination can also produce this notice; the checkpoint is not the cause of the exit. It cannot diagnose attempts blocked by macOS before the app starts.

On an existing installation, the settings window appears once after upgrading to help you find the new layout. Open the app again to bring Settings forward; the island itself is at the top center of the selected display.

Turn off **Settings → Appearance → iPhone-style Dynamic Island home** to restore the classic home with its calendar, camera, lyrics, and configurable media controls. Shelf and system notifications work in either style.

## Installation

**System Requirements:**
- macOS **14 Sonoma** or later
- Apple Silicon or Intel Mac

---

### Option 1: Download and Install Manually

<a href="https://github.com/TheBoredTeam/boring.notch/releases/latest/download/boringNotch.dmg" target="_self"><img width="200" src="https://github.com/user-attachments/assets/e3179be1-8416-4b8a-b417-743e1ecc67d6" alt="Download for macOS" /></a>

Once downloaded, open the `.dmg` and move **Boring Notch** to your `/Applications` folder.

> [!IMPORTANT]
> We don't have an Apple Developer account (yet 👀), so macOS will warn you that Boring Notch is from an unidentified developer on first launch. This is expected behavior.
>
> You'll need to bypass this before the app will open. You only need to do this once. Use one of the methods below.

---

#### Recommended: Terminal (Always Works)

This is the quickest and easiest method. It only requires a single command and works consistently for all users. System Settings can sometimes fail and won't work for non-admin users.

After moving Boring Notch to your Applications folder, run:

```bash
xattr -dr com.apple.quarantine "/Applications/Boring Notch.app"
```

Then open the app normally.

---

#### Alternative: System Settings

> [!NOTE]
> This method doesn't work for all users. If this doesn't work, use the Terminal method above.

1. Try to open the app — you'll see a security warning.
2. Click **OK** to dismiss it.
3. Open **System Settings** > **Privacy & Security**.
4. Scroll to the bottom and click **Open Anyway** next to the Boring Notch warning.
5. Confirm if prompted.

---

### Option 2: Install via Homebrew

You can also install using [Homebrew](https://brew.sh). The Homebrew installation automatically bypasses the macOS security warning described above.

```bash
brew install --cask TheBoredTeam/boring-notch/boring-notch
```

## Usage

- Launch the app, and voilà—your notch is now the coolest part of your screen.
- Hover over the notch to see it expand and reveal all its secrets.
- Use the controls to manage your music like a rockstar.
- Click the star in your menu bar to customize your notch to your heart's content.

## 📋 Roadmap
- [x] Playback live activity 🎧
- [x] Calendar integration 📆
- [x] Reminders integration ☑️
- [x] Mirror 📷
- [x] Charging indicator and current percentage 🔋
- [x] Customizable gesture control 👆🏻
- [x] Shelf functionality with AirDrop 📚
- [x] Notch sizing customization, finetuning on different display sizes 🖥️
- [x] System HUD replacements (volume, brightness, backlight) 🎚️💡⌨️
- [ ] Bluetooth Live Activity (connect/disconnect for bluetooth devices) 
- [ ] Weather integration ⛅️
- [ ] Customizable Layout options 🛠️
- [ ] Lock Screen Widgets 🔒
- [ ] Extension system 🧩
- [ ] Notifications (under consideration) 🔔
<!-- - [ ] Clipboard history manager 📌 `Extension` -->
<!-- - [ ] Download indicator of different browsers (Safari, Chromium browsers, Firefox) 🌍 `Extension`-->
<!-- - [ ] Customizable function buttons 🎛️ -->
<!-- - [ ] App switcher 🪄 -->

<!-- ## 🧩 Extensions
> [!NOTE]
> We’re hard at work on some awesome extensions! Stay tuned, and we’ll keep you updated as soon as they’re released. -->

## Building from Source

### Prerequisites

- **macOS 15.6 or later**
- **Xcode 26 or later**

### Installation

1. **Clone the Repository**:
   ```bash
   git clone https://github.com/TheBoredTeam/boring.notch.git
   cd boring.notch
   ```

2. **Open the Project in Xcode**:
   ```bash
   open boringNotch.xcodeproj
   ```

3. **Build and Run**:
    - Click the "Run" button or press `Cmd + R`. Watch the magic unfold!

## 🤝 Contributing

We’re all about good vibes and awesome contributions! Read [CONTRIBUTING.md](CONTRIBUTING.md) to learn how you can join the fun!

## Join our Discord Server

<a href="https://discord.gg/GvYcYpAKTu" target="_blank"><img src="https://iili.io/28m3GHv.png" alt="Join The Boring Server!" style="height: 60px !important;width: 217px !important;" ></a>

## Star History
<!-- BROKEN: GitHub now restricts the stargazer API for privacy reasons
<a href="https://www.star-history.com/#TheBoredTeam/boring.notch&Timeline">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
 </picture>
</a>
-->
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-dark.svg">
   <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg">
   <img src="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg" alt="TheBoredTeam/boring.notch GitHub star history">
 </picture>

## Support us on Ko-fi!
<!-- <a href="https://www.buymeacoffee.com/jfxh67wvfxq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-red.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a> -->
<a href="https://www.ko-fi.com/alexander5015" target="_blank"><img src="https://github.com/user-attachments/assets//a76175ef-7e93-475a-8b67-4922ba5964c2" alt="Support us on Ko-fi" style="height: 70px !important;width: 346px !important;" ></a>

## 🎉 Acknowledgments

We would like to express our gratitude to the authors and maintainers of the open-source projects that made this possible. 

## Notable Projects
- **[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)** –  An open-source project that allowed us to use the Now Playing source in macOS 15.4+
- **[NotchDrop](https://github.com/Lakr233/NotchDrop)** – An open-source project that has been instrumental in developing the first version of the "Shelf" feature in Boring Notch.

For a full list of licenses and attributions, please see the [Third-Party Licenses](./THIRD_PARTY_LICENSES.md) file.

### Icon credits: [@maxtron95](https://github.com/maxtron95)
### Website credits: [@himanshhhhuv](https://github.com/himanshhhhuv)

- **SwiftUI**: For making us look like coding wizards.
- **You**: For being awesome and checking out **boring.notch**!

