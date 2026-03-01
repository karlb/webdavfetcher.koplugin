# fetchepubs.koplugin

A KOReader plugin that fetches EPUB files from a WebDAV server and deletes them after successful download. Designed for a "drop EPUBs in a folder, they appear on your Kobo" workflow.

Works with any WebDAV server, including Hetzner Storage Boxes.

## Installation

Copy the `plugins/fetchepubs.koplugin/` folder to your KOReader installation's `plugins/` directory:

```
# Kobo example
cp -r plugins/fetchepubs.koplugin /media/$USER/KOBOeReader/.adds/koreader/plugins/
```

Restart KOReader.

## Configuration

**Option A: Via the KOReader UI**

1. Go to the menu and find **Fetch EPUBs** under Tools
2. Open **Settings** and fill in your WebDAV credentials

**Option B: Edit config file directly**

1. Copy the example config to your KOReader settings directory:
   ```
   cp plugins/fetchepubs.koplugin/fetchepubs_settings.lua.example \
      /media/$USER/KOBOeReader/.adds/koreader/settings/fetchepubs_settings.lua
   ```
2. Edit `fetchepubs_settings.lua` with your WebDAV credentials

## Usage

1. Place EPUB files in the remote WebDAV folder (e.g. `/books/inbox`)
2. On your Kobo, open the KOReader menu
3. Go to **Fetch EPUBs** > **Fetch new books**
4. The plugin connects to the server, downloads all EPUBs, and deletes the remote copies

Subdirectories are fetched recursively and the directory structure is replicated on the reader.

Progress is shown during download and can be interrupted by tapping the screen.

## Settings

| Setting | Description | Example |
|---------|-------------|---------|
| WebDAV address | Server URL | `https://uXXXXXX.your-storagebox.de` |
| Username | WebDAV username | `uXXXXXX` |
| Password | WebDAV password | |
| Remote folder | Path on the server to fetch from | `/books/inbox` |
| Local download folder | Relative to device home dir (empty = home dir) | `Books` |

## Hetzner Storage Box setup

1. Enable WebDAV in the Hetzner Robot panel for your Storage Box
2. Create a subfolder for your EPUBs (e.g. `books/inbox`)
3. Use `https://uXXXXXX.your-storagebox.de` as the WebDAV address
4. Username and password are your Storage Box credentials
