# webdavfetcher.koplugin

A KOReader plugin that fetches files from a WebDAV server. Designed for a "drop files in a folder, they appear on your reader" workflow.

Works with any WebDAV server, including Hetzner Storage Boxes.

Files are downloaded to the reader and optionally deleted from the server after successful download.

## Installation

Copy the `plugins/webdavfetcher.koplugin/` folder to your KOReader installation's `plugins/` directory:

```
# Kobo example
cp -r plugins/webdavfetcher.koplugin /media/$USER/KOBOeReader/.adds/koreader/plugins/
```

Restart KOReader.

## Configuration

**Option A: Via the KOReader UI**

1. Go to the menu and find **WebDAV fetcher** under Tools
2. Long-press the entry to open settings and fill in your WebDAV credentials

**Option B: Edit config file directly**

1. Copy the example config to your KOReader settings directory:
   ```
   cp plugins/webdavfetcher.koplugin/webdavfetcher_settings.lua.example \
      /media/$USER/KOBOeReader/.adds/koreader/settings/webdavfetcher_settings.lua
   ```
2. Edit `webdavfetcher_settings.lua` with your WebDAV credentials

## Usage

1. Place files in the remote WebDAV folder (e.g. `/books/inbox`)
2. On your reader, open the KOReader menu
3. Tap **WebDAV fetcher**
4. The plugin connects to the server and downloads all files

Subdirectories are fetched recursively and the directory structure is replicated on the reader. Hidden files and directories (dotfiles) are skipped.

Downloads go to a temporary file first, so a failed download never leaves a truncated file behind.

Progress is shown during download and can be interrupted by tapping the screen.

## Settings

| Setting | Description | Example |
|---------|-------------|---------|
| WebDAV address | Server URL | `https://uXXXXXX.your-storagebox.de` |
| Username | WebDAV username | `uXXXXXX` |
| Password | WebDAV password | |
| Remote folder | Path on the server to fetch from | `/books/inbox` |
| Local download folder | Relative to device home dir (empty = home dir) | `Books` |
| Delete files from server after download | Remove remote files after successful download (off by default) | |

## Hetzner Storage Box setup

1. Enable WebDAV in the Hetzner Robot panel for your Storage Box
2. Create a subfolder for your files (e.g. `books/inbox`)
3. Use `https://uXXXXXX.your-storagebox.de` as the WebDAV address
4. Username and password are your Storage Box credentials
