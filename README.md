# Internet Speed — Omarchy bar widget

![Internet Speed in the Omarchy bar](screenshot.png)

Live download and upload throughput in the Omarchy bar.

It reads `/proc/net/dev` once a second and counts only the interface that
carries the default route. That follows the path to the internet — Wi-Fi,
Ethernet, or a VPN — instead of adding up virtual bridges and containers.

```
󰇚 1.3MB  󰕒 42kB
```

- Left click opens a popup with the full rates and the interface in use.
- Vertical bars show a single speedometer icon; hover for the rates.
- Rates are bytes per second by default; enable **Show in bits** in the widget
  settings for Mbit/s.

## Install

```bash
omarchy plugin add https://github.com/aphi1618/omarchy-netspeed.git --enable
```

The installer asks which bar section you want. To do it non-interactively:

```bash
omarchy plugin add https://github.com/aphi1618/omarchy-netspeed.git --yes --enable
omarchy bar put netspeed --section right
```

## Update

```bash
omarchy plugin update netspeed
```

## Remove

```bash
omarchy plugin disable netspeed
omarchy plugin remove netspeed
```

## Settings

Both settings are part of the manifest schema and can be changed from the
widget settings:

| Key | Default | Meaning |
|---|---|---|
| `showUpload` | `true` | Show the upload rate beside the download rate |
| `bits` | `false` | Show bits per second instead of bytes per second |

## How it works

- `/proc/net/dev` supplies the byte counters; the change between two samples
  divided by elapsed time is the rate.
- `/proc/net/route` supplies the default-route interface. If there is none
  (for example an IPv6-only network), every non-loopback interface is summed.
- A reconnecting interface can reset its counters; the negative delta is
  ignored for that tick.

## License

MIT — see [LICENSE](LICENSE).
