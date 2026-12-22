# <img src="docs/logo.svg" alt="" width="40" align="absmiddle"> Harbor

An Android app that switches SteamVR base stations (lighthouses) on and off over Bluetooth,
so they don't have to be unplugged after every VR session. It works with both Valve Base
Station 2.0 and HTC Vive Base Station 1.0. If you use a Valve Index, HTC Vive or another SteamVR
headset with base stations, this is for you.

**[Download the latest APK](../../releases/latest)** · Android 12+ · [Wiki](../../wiki)

<p align="center">
  <img src="docs/screenshots/stations.png" alt="The station list, with On and Sleep buttons for all stations, each group and each station" width="250">
  <img src="docs/screenshots/room.png" alt="The Room tab: how many stations are connected, and each one's signal, response time, state and channel" width="250">
  <img src="docs/screenshots/help.png" alt="The Help tab, with tips for when stations don't show up or won't switch" width="250">
</p>

> [!WARNING]
> Harbor comes with no warranty, and that includes your base stations. Bricking one is very
> unlikely: Harbor only sends the same Bluetooth power commands that SteamVR's own power
> management uses, and it never touches a station's firmware or settings. Still, you use it at
> your own risk, and its author can't be held responsible if a station stops working.

## Features

- Finds the base stations near your phone.
- **Base Station 2.0:** shows whether a station is on, in standby or asleep, and switches it
  between the three.
- **Base Station 1.0:** wakes a station or puts it to sleep, using the ID printed on its back.
  Standby only exists on 2.0 stations, so a 1.0 is either on or asleep.
  Harbor saves the ID once a command with it goes through. 1.0 support follows the public
  protocol documentation but hasn't been tried on a real 1.0 station yet.
- Lets you give each station a nickname, like "Left of the TV".
- **Switching several at once:** the All stations card's **On** and **Sleep** buttons switch
  every station on or put them all to sleep, and each station in the list has its own **Sleep**
  button. A 1.0 joins in once its ID is saved.
- **Groups:** put stations in a group, like "Office", and switch the whole group on or to sleep.
- **Shortcuts:** long-press the Harbor icon for "All on" and "Sleep all", or drag them onto your
  home screen.
- **Room tab:** a live view of each station's signal and Bluetooth response time, in numbers
  and in words like "Strong" or "Slow", plus the state and channel of 2.0 stations. It shows how
  many stations are connected, says when one can't be reached, suggests moving closer when the
  signal is weak, and warns when two 2.0 stations share a channel. Harbor stays connected to
  the stations while the tab is open; everywhere else it connects only while it sends a command.
- **Help tab:** what Harbor needs, what to try when stations don't show up or won't switch,
  and how to update a base station's firmware.
- **Settings:** a light, dark or system theme; how long a scan lasts; how often the Room tab
  checks the stations; and standby instead of sleep for 2.0 stations when switching from the
  list or a shortcut. You can clear nicknames, the found stations, or every saved nickname,
  group and ID, and open a Bluetooth log to copy into a bug report.
- Needs only Android's Nearby devices permission, never your location, and has no internet
  permission.

### Ideas

Being looked into, with no promises: a Google Play release, an iPhone version, and a PC
companion that shows which tracker sees which station. Ideas and bug reports go in
[Issues](../../issues).

## Requirements

- Android 12 or newer
- A phone with Bluetooth Low Energy

### What about iPhone?

Harbor is Android-only for now. It's built with Flutter, and its Bluetooth library supports iOS
too, so an iPhone version is possible later. The project doesn't have an iOS build set up yet,
though, and it hasn't been tried on an iPhone. Building for iOS also needs a Mac with Xcode.

## Installing

Harbor is installed by sideloading the APK.

1. On your phone, download the latest `.apk` from the
   [Releases page](../../releases).
2. Open the downloaded file. If Android asks, allow your browser or file manager to install
   unknown apps.
3. Tap **Install**.

To update, install a newer APK over the old one. Your nicknames, groups, saved IDs and
settings stay.

## Building

Harbor is a Flutter app. With the [Flutter SDK](https://docs.flutter.dev/get-started/install)
installed:

```sh
flutter pub get
flutter run
```

Run the checks with `flutter analyze` and `flutter test`.

`flutter build apk` builds a release APK. It's signed with the key set in
`android/key.properties` if that file exists (git ignores it):

```properties
storeFile=/path/to/release.jks
storePassword=store-password
keyAlias=key-alias
keyPassword=key-password
```

Without it, release builds are signed with the debug key. The APKs on the Releases page use the
project's release key, and Android won't update an app with an APK signed by a different key.
To switch between a release and your own build, uninstall Harbor first.

## Documentation

The [wiki](../../wiki) covers using Harbor, troubleshooting,
how the app is built, and the Bluetooth protocol the base stations speak.

## License

Harbor is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License as published by the Free Software Foundation, either version 3
of the License, or (at your option) any later version.

Harbor is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without
even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See
[LICENSE](LICENSE) for the full text.

## AI

Claude helped write, test and debug this app, to save time during development.
