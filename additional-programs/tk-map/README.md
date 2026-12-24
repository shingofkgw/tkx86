# TK-Map ver.1

A P program for TKx86. A map of the world, in text mode.

It starts with the whole world on one screen. Zoom in, and roads, railways and cities appear.
Load the map of a city into another drawer, and you can go on zooming,
down to its streets, stations and sights.

The map is made only of characters: each one is a pattern of 2x4 dots,
so the screen of 80x24 characters becomes 160x96 dots.

![TK-Map](../../screenshots/tk-map.png)

![TK-Map Kyoto](../../screenshots/tk-map-kyoto.png)

## Get it

TK-Map needs two drawers: the program and the world data. City maps are extra, one drawer for each.

1. Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer. This is TK-Map.
2. Download [world/tkx86p.bin](world/tkx86p.bin), and load it into another empty drawer. This is the world data.
3. Download [cities/kyoto/tkx86p.bin](cities/kyoto/tkx86p.bin), and load it into another empty drawer. This is the map of Kyoto, as a sample.

See "Bring Data in from Windows or Linux" in the [Manual](../../docs/manual.md).
Give them any name and note. TK-Map finds the world data and the city maps in the Cabinets by itself.
They are Data: if you Run one, it only says what it is.

TK-Map needs a 386 or newer CPU and VGA.

## Make a map of your city

[City Map Data Maker for TK-Map](https://shingofkgw.github.io/tkx86/webtools/map-data-maker.html)

This web page makes the map of a city in the browser.
Choose a city from the list, or enter a latitude and longitude, and download `tkx86p.bin`.
Load it into an empty drawer, as you did with Kyoto.

- **16 km** shows the center of a city in detail. **32 km** takes in the towns around it.
- A small map can lie inside a large one: go into Sydney (32 km), then into a part of it (16 km).
- TK-Map can use up to 64 city maps.

## Use it

| Key | |
|---|---|
| Arrows | move the `+` |
| Space | zoom in |
| Shift | zoom out |
| Esc | quit |
| Ctrl + H | where the map data comes from |

A city that has a map is shown in green. Put the `+` near it and press Space:
the `+` jumps to the city, and Space takes you closer until you are in its streets.

To see Kyoto: from the first screen, press Right 7 times, then Space again and again.

The bottom line shows the latitude and longitude of the `+`, and the width of the screen in km.

## On the map

| Color | |
|---|---|
| dark blue | sea |
| light blue | lakes and rivers |
| yellow | roads |
| brown | small streets |
| red | railways |
| green | subways |
| gray | borders |

Sights have a small sign in front of the name. There are 17 kinds, such as temple, castle, church, museum, bridge and ruins.

## Limits

- One map is one drawer (64 KB). In a large city, some small streets are left out to make it fit.
- The world data is simple. Away from the cities that you load, only the main roads, railways and rivers are drawn.
- Names are in the Latin alphabet.

## Credits and licenses

- **World data**, and the roads, railways and city names in the program:
  made with [Natural Earth](https://www.naturalearthdata.com/). Public domain.
- **City maps** ([cities/](cities/), and every map made with the City Map Data Maker):
  Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  under the [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
  If you share a city map, keep this notice with it.
- TK-Map itself (all the other files) was written by Claude (AI). Free to use, change and share. There is no warranty.

## For engineers

- 386, real mode. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- Memory: world data at 2000:0000, city map at 3000:0000, dots at 4000:0000,
  the map data that comes with the program at 6000:0000, a table of shapes at 7000:0000.
- Text mode 80x25 in 512-character mode: one set is the letters, the other is the 256 patterns of 2x4 dots.
- The world is 40960 x 40960 units, in the Mercator projection.
- A data drawer (P): [src/datastub.asm](src/datastub.asm) (256 bytes) + `TKMAP1` + a header, layers of lines and areas, and names.
  TK-Map looks at byte 256 of every P drawer when it starts.
  The format is in [src/tkmap_fmt.py](src/tkmap_fmt.py).
- The drawers are read with the BIOS (INT 13h), as Wa-pro does ([src/hdd.inc](src/hdd.inc)).

Build (in this folder):

```
nasm -f bin -i src/ src/tkmap.asm -o bin/tkx86p.bin
```

The signs (`src/pics.inc`): `python3 src/mksigns.py src/pics.inc`

The world data needs Python 3 with Shapely, and these files of Natural Earth 1:10m as GeoJSON in one folder (here `ne/`):
`ne_10m_land`, `ne_10m_minor_islands`, `ne_10m_lakes`, `ne_10m_rivers_lake_centerlines`,
`ne_10m_admin_0_boundary_lines_land`, `ne_10m_roads`, `ne_10m_railroads`, `ne_10m_populated_places_simple`.

```
mkdir out
nasm -f bin src/datastub.asm -o out/stub_world.bin
python3 src/mkworld.py ne out 57650 2
```

It makes `out/world.bin` (this is `world/tkx86p.bin`), and `body.bin` and `lat.inc`, which go into `src/`.

The City Map Data Maker is one HTML file: [webtools/map-data-maker.html](../../webtools/map-data-maker.html).
It gets the map from the Overpass API of OpenStreetMap, and makes the drawer in the browser.
