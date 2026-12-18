# Aseprite Hot Reload

Watches open `.aseprite` / `.ase` files and applies external changes in place as
one undoable step, preserving undo history. Syncs layers, frames, cels,
palettes, tags, slices, tilemaps, background layers, and grid settings from disk.

## Install

Build the zip, then install via *Edit → Preferences → Extensions → Add
Extension*:

```sh
zip -r aseprite-hot-reload.aseprite-extension package.json hot_reload.lua README.md
```

Or unzip into `~/.config/aseprite/extensions/aseprite-hot-reload/`
(Linux/FreeBSD; see Aseprite docs for other platforms) and restart Aseprite.

## First run permission

On first sprite read, Aseprite asks for read access:

1. Check **Don't show this specific alert again for this script**.
2. Click **Allow Read Access**.

Checking the box prevents repeated prompts. If denied, the watcher pauses until
re-enabled via *File → Scripts → Hot Reload: Enable/Disable*.

## Usage

When a sprite is saved externally (e.g. by the Aseprite MCP server), its open
document updates automatically within a fraction of a second.

*File → Scripts* commands:

- **Hot Reload: Enable/Disable** — pause/resume automatic syncing.
- **Hot Reload: Sync Open Sprites Now** — check for changes immediately.

## Behaviour and limitations

- Only open `.aseprite` / `.ase` files are watched.
- Changes are applied in one `app.transaction()`; undo history is kept.
- Unsaved local edits are overwritten by the file on disk (undoable).
- Linked cels sync as independent cels; extension-defined custom properties on
  layers, cels, tags, and slices are not copied.
- Reloads leave the document marked modified; avoid saving unless you want to
  overwrite the file on disk.
- Polling defaults to `0.35`s (`interval` preference, minimum `0.1`);
  partially written files (header length mismatch) are skipped until the next
  poll.
