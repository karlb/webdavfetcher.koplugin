# webdavfetcher.koplugin

A KOReader plugin that fetches files from a WebDAV server. Designed for a "drop files in a folder, they appear on your reader" workflow.

Files are downloaded to the reader and optionally deleted from the server after successful download.

## Installation

Copy the `webdavfetcher.koplugin` folder to KOReader's `plugins` directory on your device (e.g. `.adds/koreader/plugins/` on Kobo). Restart KOReader.

## Configuration

**Option A: Via the KOReader UI**

1. Go to the menu and find **WebDAV fetcher** under Tools
2. Long-press the entry to open settings and fill in your WebDAV credentials

**Option B: Edit config file directly**

1. Copy the example config to your KOReader settings directory:
   ```
   cp webdavfetcher_settings.lua.example \
      /media/$USER/KOBOeReader/.adds/koreader/settings/webdavfetcher_settings.lua
   ```
2. Edit `webdavfetcher_settings.lua` with your WebDAV credentials

## Usage

1. Place files in the remote WebDAV folder (e.g. `/books/inbox`)
2. On your reader, open the KOReader menu
3. Tap **WebDAV fetcher**
4. The plugin connects to the server and downloads all files

Subdirectories are fetched recursively and the directory structure is replicated on the reader. Hidden files and directories (dotfiles) are skipped, except for `.adds` which is where Kobo stores KOReader and its plugins — this allows you to use the plugin to install or update other plugins (and itself).

Downloads go to a temporary file first, so a failed download never leaves a truncated file behind.

Progress is shown during download and can be interrupted by tapping the screen.

## Updating plugins via WebDAV

Because the `.adds` directory is not skipped, you can use the plugin to update itself (or install/update other KOReader plugins) over the air. Place the plugin files on your WebDAV server mirroring the device path:

```
<remote folder>/.adds/koreader/plugins/webdavfetcher.koplugin/main.lua
<remote folder>/.adds/koreader/plugins/webdavfetcher.koplugin/_meta.lua
```

The next time you run the fetcher, it will download the updated files into the correct location on the device. Restart KOReader afterwards to load the new version.

## Settings

| Setting | Description | Example |
|---------|-------------|---------|
| WebDAV address | Server URL | `https://uXXXXXX.your-storagebox.de` |
| Username | WebDAV username | `uXXXXXX` |
| Password | WebDAV password | |
| Remote folder | Path on the server to fetch from | `/books/inbox` |
| Local download folder | Relative to device home dir (empty = home dir) | `Books` |
| Delete files from server after download | Remove remote files after successful download (off by default) | |

## Compatibility

Tested with KOReader 2025.10 on Kobo Forma. Uses only standard KOReader APIs and should work on any device KOReader supports.
