# Matrix Music v8.0 (Flutter)

Native Android background music player built with **Flutter**, **`just_audio`**, and **`audio_service`** — designed with the warm editorial liquid-glass UI and synced with your existing **MongoDB Atlas** Render backend (`https://matrix-music-w2il.onrender.com`).

## Key Features
- **True Screen-Off Playback:** Native Android `AudioService` + `just_audio` (no WebView suspend!).
- **Exact Queue Rules:**
  1. **Album → Next Album:** Finishes every track in an album, then automatically moves to the next album.
  2. **Playlist (200–300+ songs) → Finish All, then Autoplay:** Plays strictly inside the playlist (normal or Shuffle, zero repeats) until all songs end, then starts recommended tracks.
  3. **Jump-to-Song Queue Preservation (`A, B, C, D` → tap `Z`):** Starts **`Z`** immediately and preserves **`A, B, C, D`** right behind it in your Queue.
- **Reliable Audio Sources (no bot blocks):**
  - Local / offline MP3, M4A, FLAC, WAV files from your phone.
  - Direct HTTP / self-hosted audio URLs.
  - Built-in **Audius** open catalog search & stream (free, no API key required).
- **Unlimited CSV / TXT / HTTP JSON Import & Export** with zero song cap.
- **Warm Editorial Liquid-Glass UI** + customizable **3-stop gradient themes**.
- **Searchable Settings + In-App Playback Log Viewer** (zero fake toggles).
- **Account Sync** tied to your email via salted SHA-256 hash on MongoDB Atlas (never stores plaintext passwords).

## How to Build the APK on GitHub Actions
1. Create a new GitHub repo (e.g., `Karthik407-stack/matrix-v8-flutter`) and upload the **contents** of this zip (make sure `pubspec.yaml`, `lib/`, and `.github/` are at the repo root).
2. Open the **Actions** tab → click **Build Matrix v8 Flutter APK** → wait for the green checkmark.
3. Scroll to **Artifacts** → download **`matrix-v8-flutter-apk`**, unzip, and install **`app-debug.apk`**.
