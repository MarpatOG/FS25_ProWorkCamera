# FS25 Pro Work Camera

FS25 Pro Work Camera is a Farming Simulator 25 mod that improves vehicle camera behavior during field work and maneuvering.

## What the Mod Does

- Adds automatic camera rotation based on vehicle steering.
- Supports separate behavior for inside and outside vehicle cameras.
- Can switch the camera when driving forward or reversing.
- Adds quick-look actions for forward, backward, left, and right views.
- Adds hold-direction controls so the camera can keep its global direction while the vehicle turns.
- Saves camera preferences per vehicle in the savegame.
- Saves global configuration in the user profile under `modSettings/FS25_ProWorkCamera/config.xml`.

## Default Controls

- `Right Shift + P` - cycle Pro Work Camera mode.
- `Right Shift + Up` - look forward.
- `Right Shift + Down` - look backward.
- `Right Shift + Left` - look left.
- `Right Shift + Right` - look right.
- `Right Shift + K` - hold camera direction while pressed.
- `Right Shift + L` - toggle hold camera direction.
- `Right Shift + O` - toggle rear camera behavior.
- `Right Shift + I` - toggle auto-center.
- `Right Shift + M` - toggle smooth rotation.
- `Right Shift + J` - cab peek forward while pressed.
- `Right Shift + U` - toggle cab peek forward.

Controls can also be changed in the game's input settings.

## Install

Use the ready-to-copy zip archive from `dist/`:

1. Copy `dist/FS25_ProWorkCamera.zip`.
2. Paste it into the Farming Simulator 25 mods folder.
3. Enable `Pro Work Camera` for the savegame.

## Project Layout

- `FS25_ProWorkCamera/` - mod source folder.
- `FS25_ProWorkCamera/modDesc.xml` - mod metadata, input bindings, and source file registration.
- `FS25_ProWorkCamera/lua/` - Lua implementation.
- `FS25_ProWorkCamera/l10n/` - localization files.
- `FS25_ProWorkCamera/modIcon.dds` - mod icon shown by the game.
- `dist/` - packaged zip archives that can be copied into the game mods folder.
