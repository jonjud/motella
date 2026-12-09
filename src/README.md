# Luau Source Layout

These files are exported from the current `motella-xml.rbxlx` place for code review and version control.

| File | Roblox location | Instance type |
|---|---|---|
| `Config.lua` | ReplicatedStorage | ModuleScript |
| `Style.lua` | ReplicatedStorage | ModuleScript |
| `HotelServer.server.lua` | ServerScriptService | Script |
| `MotelAtmosphere.server.lua` | ServerScriptService | Script |
| `HotelClient.client.lua` | StarterPlayer > StarterPlayerScripts | LocalScript |

## Applying Changes

1. Open `motella-xml.rbxlx` in Roblox Studio.
2. Find the matching instance using the Roblox location above.
3. Copy the corresponding source file into that instance.
4. Test in Studio before publishing or exporting a new `.rbxlx` file.

The repository's source files and the embedded scripts in the place file are separate until they are synchronized manually. A source-only pull request does not change the playable place file by itself.
