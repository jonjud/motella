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

- `motella-xml.rbxlx` is the current Roblox place file. Open it with Roblox Studio.
- `src/` contains the exported Luau scripts for review and version control.
- The source scripts map to Roblox services as described in [src/README.md](src/README.md).

When changing a script in `src/`, apply the corresponding change to the matching Script, LocalScript, or ModuleScript in Roblox Studio before publishing an updated place file. The source files are not automatically synchronized into the `.rbxlx` file.

## Planned Features

- [x] Basic land and plot system
- [x] Building and customization foundation
- [ ] Walkable building interiors
- [ ] Expanded land ownership
- [ ] Vehicle and transportation system
- [ ] Improved world streaming and optimization

## Project Status

Motella is under active development. Features and systems may change as the project evolves.

## License

All rights reserved unless otherwise specified.
