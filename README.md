# qr_gps: GPS Plus Code + QR for EdgeTX

An EdgeTX telemetry script that shows your model's last known GPS position as a
[Plus Code](https://plus.codes) and as a QR code. If you crash or lose a model,
scan the QR code with your phone and Google Maps opens right where it is.
You don't have to type in any coordinates.

![Screen preview (demo coordinates)](docs/screen.png)

*Preview with demo coordinates. The font on the radio looks different.*

## Supported radios

Tested on the **RadioMaster Pocket** (128×64 B&W screen).

It should work on other EdgeTX radios with the same 128×64 B&W screen (Zorro,
Boxer, TX12, ...), but these haven't been tested yet. Color-screen radios aren't
supported. If you get it working on another radio, see [Contributing](#contributing).

## Features

- 11-digit Plus Code (about 3×3 m) that matches Google's reference implementation
- A QR code linking to Google Maps (`https://maps.google.com/?q=<code>`): scan it and the spot opens on the map
- Keeps showing the **last known position** after the GPS signal is lost
- One file with no libraries: it includes its own small QR encoder (29×29, error correction level M)
- Small memory footprint, which matters on B&W radios
- Works on EdgeTX 2.8 and newer, both before 2.11 (Lua 5.2) and from 2.11 on (Lua 5.3 with 32-bit numbers)

On Android the link opens in the Google Maps app. On iPhone it opens in the
Google Maps app if it's installed, otherwise in the browser.

## Requirements

- An EdgeTX radio with a 128×64 B&W screen
- A GPS on the model that sends telemetry to the radio (for example ELRS/CRSF from Betaflight or INAV).
  The sensor has to be named `GPS`, which is the default for CRSF.

## Installation

1. Copy `SCRIPTS/TELEMETRY/qr_gps.lua` to the same folder on the radio's SD card.
2. Go to **MDL → Telemetry → Discover new**, so the `GPS` sensor shows up.
3. Go to **MDL → Display**, pick a free screen, set its type to **Script** and choose `qr_gps`.
4. On the main screen, press **TELE** to open it.

> EdgeTX only lists telemetry scripts whose names are 6 characters or shorter.
> If you rename the file, keep it within that limit.

## Settings

The settings are at the top of `qr_gps.lua`:

| Variable | Default | Meaning |
|---|---|---|
| `DEMO` | `false` | Set to `true` to show fixed demo coordinates instead of real GPS (for photos and screenshots). **Set it back to `false` before flying.** |
| `DEMO_LAT`, `DEMO_LON` | Eiffel Tower | Demo coordinates |
| `SENSOR` | `"GPS"` | Name of the telemetry sensor |
| `URL` | `"https://maps.google.com/?q="` | Link prefix in the QR code. The `+` in the Plus Code is added as `%2B` automatically. Keep the link short: the QR code holds at most 42 bytes. |

## Screen messages

| Message | Meaning |
|---|---|
| `No GPS sensor` | There's no `GPS` sensor. Run *Discover new* in the telemetry settings. |
| `Waiting for GPS fix...` | The sensor exists but hasn't sent any coordinates yet. |
| `DEMO code` | Demo mode is on. |

## How it works

- **Plus Code.** The coordinates are converted into whole cells of 1/40000° × 1/32000°
  and then written out as base-20 digits. All the math is done with integers, so the
  result stays exact even with the single-precision numbers used by EdgeTX 2.11 and newer.
- **QR code.** The script builds a version 3-M QR code (29×29) in byte mode with
  Reed–Solomon error correction. It tries all 8 masks and keeps the one with the
  lowest penalty. The QR code is rebuilt only when the Plus Code changes.
  Each module is drawn 2 px wide, so the code fills 58 px of the 64 px screen height.

## Contributing

Have a different radio? Fork the repo and add support for your screen.
Pull requests are welcome, and so are reports of radios you've tested it on.

## Credits

- Open Location Code (Plus Codes) was created by Google ([spec](https://github.com/google/open-location-code)).
- The QR encoding follows ISO/IEC 18004. The encoder's structure is based on
  [Nayuki's QR Code generator](https://www.nayuki.io/page/qr-code-generator-library).

## License

[MIT](LICENSE)
