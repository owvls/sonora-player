# Sonora

An offline music player for iOS, written in Swift and SwiftUI. It plays music files stored on the phone: no account, no streaming.

## Features

- **Audio engine** on AVAudioEngine with two player decks: gapless playback, crossfade, a 6-band equalizer, loudness normalization, mono output, playback speed and a sleep timer.
- **Library**: songs, albums, artists, genres and playlists, with sorting, filtering, list and grid layouts, and pinned items.
- **Queue**: edit, reorder and remove, plus shuffle, smart shuffle and repeat.
- **Lyrics**: synced lyrics that follow the song, with a fullscreen view.
- **Now playing**: colours taken from the cover art, with a mini player that sits above the tab bar.
- **Import**: from the Files app, the share sheet ("Open in Sonora"), or by copying files into the app's folder from a computer.

## Build

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`.

```sh
brew install xcodegen
xcodegen generate
open Sonora.xcodeproj
```

Requires Xcode 16+ and iOS 18.

Every push to `main` also builds an unsigned `.ipa` on GitHub Actions (`.github/workflows/build.yml`). Download it from the run's artifacts and sign it with your own Apple ID to install it.

## Layout

```
Sources/
  Audio/         playback engine (decks, crossfade, EQ, loudness)
  Library/       file scanning, metadata, artwork, playlists
  DesignSystem/  colours, type scale, icons, shared components
  Features/      screens: home, search, library, collections, now playing, settings
```
