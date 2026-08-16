# Omarchy Marketplace Plugin

Browse and install community plugins from [omarchyplugins.com](https://omarchyplugins.com) directly from your Omarchy bar.

![Marketplace](https://omarchyplugins.com/assets/img/omarchy-plugin-marketplace-preview.png)

## Features

- **230+ community plugins** from the omarchyplugins.com registry
- **Search** by name, description, tags, or author
- **Category filtering** (Desktop, AI, Productivity, System, etc.)
- **One-click install** via `omarchy plugin add`
- **Auto-refresh** registry every hour
- **Installed status** tracking

## Installation

```bash
omarchy plugin add https://github.com/hendry/omarchy-marketplace-plugin --yes
```

## Usage

1. Click the marketplace icon (grid) in your bar
2. Browse featured plugins or search
3. Click **Get** to install any plugin
4. Installed plugins show a green checkmark

## How it works

- `fetch-registry.py` fetches the plugin registry from [HANCORE-linux/omarchy-plugin-marketplace](https://github.com/HANCORE-linux/omarchy-plugin-marketplace) and writes to `~/.local/state/omarchy/marketplace/`
- `Panel.qml` reads the cached registry and displays the marketplace UI
- Installation uses `omarchy plugin add <repo-url> --yes`

## Configuration

The plugin auto-refreshes the registry every hour. To refresh manually:

```bash
python3 ~/.config/omarchy/plugins/marketplace/fetch-registry.py
```

## License

MIT
