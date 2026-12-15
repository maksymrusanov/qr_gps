# qr_gps — GPS Plus Code + QR for EdgeTX

EdgeTX telemetry script for radios with a 128×64 black-and-white screen
(RadioMaster Pocket, Zorro, Boxer, TX12, ...). It shows the model's last known
GPS position as a [Plus Code](https://plus.codes) and as a QR code you can scan
with a phone to find a crashed or lost model.

![Screen preview (demo coordinates)](docs/screen.png)

*Preview with demo coordinates; the font on the radio looks different.*

## Features

- 11-character Plus Code (about 3×3 m), matching Google's reference implementation
- QR code linking to `https://plus.codes/<code>`: scan it and open the spot in Google Maps
- Keeps showing the **last known position** after the GPS signal is lost
- One file, no libraries: has its own tiny QR encoder (25×25, error correction level M)
- Small memory footprint, which matters on B&W radios
- Works on EdgeTX 2.8+ (Lua 5.2) and 2.11+ (Lua 5.3 with 32-bit numbers)

## Requirements

- A radio with a 128×64 B&W screen running EdgeTX
- A GPS on the model with telemetry to the radio (e.g. ELRS/CRSF from Betaflight or INAV).
  The sensor has to be named `GPS`, which is the default for CRSF.

## Installation

1. Copy `SCRIPTS/TELEMETRY/qr_gps.lua` to the same folder on the radio's SD card.
2. **MDL → Telemetry → Discover new**, so the `GPS` sensor shows up.
3. **MDL → Display**: pick a free screen, set the type to **Script** and choose `pcode`.
4. On the main screen, press **TELE** to open it.

## Settings

The settings are at the top of `pcode.lua`:

| Variable | Default | Meaning |
|---|---|---|
| `DEMO` | `false` | `true` shows fixed demo coordinates (for photos and screenshots). **Set it back to `false` before flying.** |
| `DEMO_LAT`, `DEMO_LON` | Eiffel Tower | The demo coordinates |
| `SENSOR` | `"GPS"` | Name of the telemetry sensor |
| `URL` | `"HTTPS://PLUS.CODES/"` | Link prefix in the QR code. It must stay uppercase, otherwise it won't fit the QR code. |

## Screen messages

| Message | Meaning |
|---|---|
| `No GPS sensor` | There's no `GPS` sensor. Run *Discover new* in the telemetry settings. |
| `Waiting for GPS fix...` | The sensor exists but hasn't sent any coordinates yet. |
| `DEMO code` | Demo mode is on. |

## How it works

- **Plus Code.** The coordinates are converted to whole cells of 1/40000° × 1/32000°,
  then written out as base-20 digits. Everything uses integer math, so the result
  is correct even with the single-precision numbers of EdgeTX 2.11+.
- **QR code.** It's a QR code version 2-M in alphanumeric mode with Reed–Solomon
  error correction. All 8 masks are tried and the one with the lowest penalty is
  kept. The QR code is rebuilt only when the Plus Code changes.

## Credits

- Open Location Code / Plus Codes is by Google ([spec](https://github.com/google/open-location-code)).
- The QR encoding follows ISO/IEC 18004. The structure of the encoder is inspired by
  [Nayuki's QR Code generator](https://www.nayuki.io/page/qr-code-generator-library).

## License

[MIT](LICENSE)

---

## По-русски

Телеметрический скрипт EdgeTX для пультов с ч/б экраном 128×64 (RadioMaster
Pocket и похожих). Показывает последнюю известную GPS-позицию модели в виде
Plus Code и QR-кода. Отсканируйте QR телефоном, и Google Maps откроет точку,
где лежит модель.

**Установка:** скопируйте `SCRIPTS/TELEMETRY/pcode.lua` на SD-карту пульта.
Затем в MDL → Telemetry нажмите *Discover new*, а в MDL → Display выберите
тип экрана *Script* и скрипт `pcode`. Экран открывается кнопкой TELE.

`DEMO = true` включает демо-координаты для фото. **Перед полётом верните `false`.**
