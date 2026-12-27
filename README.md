# Corniche

A small open-world game set in Port Asal, a made-up harbour town on the Mediterranean. Walk along the sea at golden hour,
take any car you like, get into trouble, and wake up at the hospital.

![Port Asal at golden hour](media/golden-hour.jpg)

| | |
|---|---|
| ![Driving along the seafront at night](media/night.jpg) | ![Trouble on the promenade](media/trouble.jpg) |

It contains blood and gun violence and is meant for adults.

## Play it

1. Get [Godot 4.8](https://godotengine.org/download) (free).
2. Download this repository: **Code**, then **Download ZIP**, or `git clone`.
3. Open Godot, choose **Import**, pick `game/project.godot`, and press the play button. The first start takes a minute or two, because Godot prepares the pictures and models once.

Made and tested on a Mac with an M4 chip and 16 GB, where it runs at about 45 to 60 frames a second in full screen.
Nobody has tried it on Windows or Linux yet. If it is slow, lower `PIXELS` in `game/main.gd`.

## Keys

| | |
|---|---|
| W A S D, mouse | walk and look |
| Shift | run |
| F | get in or out of a car |
| W S, A D, Space | drive and brake, steer, handbrake |
| 1 2 3 4, mouse wheel | hands free, pistol, submachine gun, shotgun |
| Right mouse, left mouse, R | aim, shoot, reload |
| T | hold it to move the sun |
| Esc | pause; then F switches between full screen and window |

## What is in it

- A seafront and four blocks of houses, alleys, a market, a clock tower, from late afternoon into the night
- 32 cars and 36 people who follow the streets, wait at junctions and zebra crossings, honk, go round you, and run when there is trouble
- Cars with weight, tyres and an engine you can hear working; they get bullet holes, smoke, burn and explode
- Volumetric clouds in a sky with real light scattering, light beams in the haze, puddles that mirror the street, motion blur, light through skin, climbing plants grown by code
- Bodies that fall by physics, blood, money to pick up, a health bar, and a hospital

Not in it yet: police, missions, a map.

## How it is made

Everything is code. Python scripts in `tools/` build the houses, cars and guns in Blender and make the sounds and effect pictures.
Godot puts the city together at start-up from `game/world/`. You do not need Blender to play; the finished files are in `game/assets/`.

- `tools/test.sh` plays the game with simulated keys and runs about a hundred checks (Mac, Godot in Applications)
- `tools/check.sh` takes pictures from fixed cameras and measures the speed
- `tools/trailer/` films the trailer, writes its music and cuts it (needs ffmpeg)

## Is it safe to run?

The game never goes online, starts no other program and stores nothing outside its own Godot folder. A check in `tools/test.sh` keeps it that way.
All of it is plain text code and media files, with no compiled programs, so you can read everything before you run it.

## Licence

The code and everything made for this game: [MIT](LICENSE). The people, one car, textures, fonts and some recordings come from others
and keep their own licences. [CREDITS.md](CREDITS.md) lists every one of them; the licence texts are in `licences/` or linked there.
