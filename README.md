# MenuBarStats

A lightweight [Hammerspoon](https://www.hammerspoon.org/) Spoon that puts two small meters in your Mac’s menu bar. Check CPU load and memory pressure at a glance, then click to see what’s using resources.

![Illustration of the compact meters and menu showing a memory pressure warning, network speeds and disk space](docs/preview.svg)

- See CPU and memory usage without opening Activity Monitor.
- Copy your local or public IPv4 address with one click.
- Find the top five processes by CPU or memory and select one in Activity Monitor.
- Check upload and download speeds and available disk space.

## Table of Contents

- [Installation](#installation)
- [Usage](#usage)
  - [Read the meters](#read-the-meters)
  - [Inspect a process](#inspect-a-process)
  - [Change the ranking](#change-the-ranking)
  - [Check network and disk usage](#check-network-and-disk-usage)
- [Privacy and permissions](#privacy-and-permissions)
- [License](#license)

## Installation

Install [Hammerspoon](https://www.hammerspoon.org/) and open it once. Clone this repository into your Spoons directory.

```sh
git clone https://github.com/charleskan/MenuBarStats.git ~/.hammerspoon/Spoons/MenuBarStats.spoon
```

Add these lines to `~/.hammerspoon/init.lua`, creating the file if necessary.

```lua
hs.loadSpoon("MenuBarStats")
spoon.MenuBarStats:start()
```

Choose **Reload Config** from the Hammerspoon menu. Keep Hammerspoon running to see the meters.

## Usage

### Read the meters

The meters update every two seconds. Length shows usage. Color shows whether the system needs attention.

| Meter | Length | Green | Yellow | Red |
| --- | --- | --- | --- | --- |
| C | CPU usage | Below 75% | 75% to under 90% | 90% or higher |
| M | Estimated RAM usage | Normal pressure | Warning | Critical |

A long green memory bar means macOS is using much of your RAM and still reports normal memory pressure. Gray means the pressure reading is unavailable. Hover for percentages or click for details.

### Inspect a process

Open **Top 5 by CPU** or **Top 5 by Memory** and choose a process. MenuBarStats opens Activity Monitor, filters by name and checks the process ID before selecting the row. It never quits processes.

If the process is missing, the helper may switch to **View → All Processes**. It leaves the search filter in place. Clear the search field to see the full list again.

### Change the ranking

Choose **Settings…**, select **CPU** or **Memory**, then click **Save**. The choice persists across reloads. Memory ranking uses resident set size (RSS) from `ps`, which can differ from Activity Monitor’s Memory column.

### Check network and disk usage

The arrows show download and upload rates on the primary interface. Allow about six seconds for the first sample. Click **Local IPv4** or **Outbound IPv4** to copy the address. A VPN or proxy can change the outbound address.

The bottom row shows free space and the percentage used on the startup volume. Disk status turns yellow at 90% used and red at 95%.

## Privacy and permissions

- **Public IP lookup** contacts [ipify](https://www.ipify.org/) over HTTPS at startup and when the primary IPv4 interface or address changes. Opening the menu refreshes a successful result after five minutes. The service sees your outbound IP. The request includes no process list or system metrics.
- **Activity Monitor integration** uses AppleScript and System Events. Allow Hammerspoon access under **System Settings → Privacy & Security → Accessibility** and approve macOS Automation prompts when requested. Keep the PID column visible. The helper relies on the English Activity Monitor interface and its accessibility layout, which may vary by macOS version or language.

## License

[MIT](LICENSE)
