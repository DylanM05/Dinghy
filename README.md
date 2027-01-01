<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/dinghy-logo-dark.svg">
    <img src="docs/assets/dinghy-logo-light.svg" alt="Dinghy" width="360">
  </picture>
</h1>

Dinghy is an iPhone app for managing Docker containers on your own servers. It’s designed to connect directly over your network or VPN. You don't need a Dinghy account.

> [!NOTE]
> Dinghy is in **early development**.

See the [wiki](docs/wiki/Home.md) for a first look at the app, or follow [open pull requests](https://github.com/DylanM05/Dinghy/pulls) to see what's in progress.

## Run locally

Open `Dinghy.xcodeproj` in Xcode, select an iPhone simulator and press **⌘R**. The welcome screen shows the version and build number. Server connections are still in development.

See [Build and run](docs/development.md#build-and-run) for requirements and test commands.

## Contributing

Read the [contribution guide](CONTRIBUTING.md) before opening a pull request. The [development standards](docs/development.md) cover Swift, API clients, and safe handling of container actions.

## Licence

Copyright © 2026 DylanM05 and contributors.

Dinghy's original code and documentation in this repository are licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). Dinghy comes without warranty.

See the [branding policy](BRANDING.md) for the project name and artwork.
