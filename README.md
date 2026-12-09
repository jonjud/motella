# Motella

Motella is a Roblox building and property management game focused on creating, owning, and expanding customizable spaces in a shared world.

## Project Goals

- Build realistic, fully walkable buildings with functional interiors.
- Let players purchase and expand their land.
- Connect plots through roads and shared spaces.
- Add vehicles and transportation.
- Provide building and customization tools.
- Maintain a scalable and optimized multiplayer experience.

## Repository Structure

```text
Motella/
├── .github/
│   └── workflows/
├── tools/
│   └── sync_place_sources.py
├── README.md
├── motella-xml.rbxlx
└── src/
    ├── Config.lua
    ├── Style.lua
    ├── HotelServer.server.lua
    ├── HotelClient.client.lua
    └── MotelAtmosphere.server.lua
```

## Development

The project is developed with Roblox Studio and Luau.

- `motella-xml.rbxlx` is the baseline Roblox place file.
- `src/` contains the canonical Luau scripts for review and version control.
- `tools/sync_place_sources.py` embeds the canonical source files into a copy of the Roblox place file.
- The source scripts map to Roblox services as described in [src/README.md](src/README.md).

### Build the latest Roblox place

Run locally:

```bash
python tools/sync_place_sources.py --input motella-xml.rbxlx --output build/Motella.rbxlx
```

GitHub Actions also runs **Build Synced Place** on pull requests and pushes to `main`. Download the `Motella-Place` artifact from the workflow run to open the latest synchronized `.rbxlx` in Roblox Studio.

The **Luau Syntax** workflow compiles every source file using a pinned Luau compiler.

## Planned Features

- [x] Basic land and plot system
- [x] Building and customization foundation
- [x] Walkable building interiors
- [x] Multiple plots per player
- [ ] Vehicle and transportation system
- [ ] Improved world streaming and optimization

## Project Status

Motella is under active development. Features and systems may change as the project evolves.

## License

All rights reserved unless otherwise specified.
