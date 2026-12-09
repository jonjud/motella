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

## Room Geometry

Room-type pieces are generated as Models containing separate anchored parts:

- A walkable floor.
- Separate back, side, and front wall segments.
- A centered open doorway sized for a standard Roblox avatar.
- Side window openings with non-collidable glass.
- Basic room furniture for bedrooms and restaurants.
- Garden pieces use a low garden floor and planter shrubs instead of enclosing walls.

The room shell intentionally has no roof so players and builders can see into the interior while testing. All generated parts carry the owning piece ID and level attributes.

## Plot Selection and Rotation

- The currently selected owned plot is stored as `activePlot` and saved with player data.
- Returning players keep their selected plot after rejoining. If a saved plot has been claimed during a delayed data load, the plot restoration logic remaps the player's saved buildings to the replacement plot.
- Players can rotate new room and asset placements in 90-degree steps with the `R` key or the on-screen rotate button.
- Rotation is validated on the server and persisted with each placed piece.

## Multi-floor Building and Asset Palette

- Select any room or catalog piece from the bottom scrolling palette.
- Use the on-screen floor button to cycle through floors; desktop users can use Page Up and Page Down.
- The server receives the requested floor and applies the existing ownership, bounds, overlap, support, and maximum-floor validation.
- The placement preview reflects each asset's configured footprint and the selected rotation.
- Existing catalog templates are loaded from `ReplicatedStorage.Pieces`; missing templates should be checked in Studio before publishing.
