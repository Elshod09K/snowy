# Snowy ❄️

Snow for your desktop. A native Mac app that lets winter settle on your windows, widgets, and bottom Dock.

Sweep a pile with your pointer. Pick up a shovel. Make a little mess.

![An illustrated Snowy desktop with snow resting on overlapping windows and a bottom Dock](docs/snowy.svg)

## This fork

This is a fork of [Snowy](https://github.com/soloiaros/snowy-mac) by Yaroslav Solovev (MIT). It changes the Mac app; the Windows app and the website in this repository are the original's, untouched.

What it adds:

- **Snow that builds up the real way.** Piles grow only where flakes land. They hold their shape up to the angle of repose (about 38°) and slide when steeper, and strong wind carries surface snow along.
- **Snow on the desktop floor, with no depth limit.** Half the flakes fall behind your windows and land on the floor. Leave it running and the drift keeps rising.
- **Heavy snowfall.** A storm setting with far more flakes, faster fall and swinging gusts.
- **A shovel that digs.** In deep floor snow the shovel cuts a pit and banks the snow beside it; lift it away and the walls slump back in.
- **Snowballs and snowmen.** Choose **Cursor Tool → Snowball**, hold **⌥ Option** and move through settled snow to roll a ball. Release Option to drop or throw it. Stack three, biggest at the bottom, and the top one gets a face.
- **Your own falling picture.** **Falling Item → Picture…** makes any image fall and spin in place of snowflakes.
- **Decorations stand in the snow.** Floor snow runs behind trees, houses and snowmen, with a thin lip in front of them.

No clicks are intercepted; the app only reads the pointer position and the Option key.

## Get it

It needs an **Apple Silicon Mac with macOS 14 or later**.

**The easy way.** Paste this into Terminal. Snowy installs and opens with no warning from macOS:

```sh
curl -fsSL https://snowy.elshod.xyz/install.sh | bash
```

The [script](site/install.sh) downloads the latest release, checks it against its published SHA-256 and its code signature, and copies it into Applications.

**Or by hand.** Download [Snowy-macOS-arm64.zip](https://github.com/Elshod09K/snowy/releases/latest/download/Snowy-macOS-arm64.zip), unzip it, and drag **Snowy.app** into **Applications**. The app is not notarized by Apple, so macOS blocks it the first time: try to open it once, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

A snowflake appears in the menu bar. This build does not update itself; run the install line again, or download a newer zip from the [releases page](https://github.com/Elshod09K/snowy/releases).

### Safety

- The app is signed with the macOS **hardened runtime**, so other software cannot inject code into it or attach to it.
- Every release carries a `.sha256` file. Check a download with `shasum -a 256 -c Snowy-macOS-arm64.zip.sha256`.
- It is signed locally, not with an Apple Developer ID, and it is not notarized. That is why a browser download shows the warning.
- It needs no account and no admin password. It reads the pointer position, the Option key and public window positions; it does not read clicks or keystrokes.

## Let it snow

Click the snowflake in your menu bar to make yourself comfortable:

- Choose **Light**, **Steady**, **Flurry**, or **Heavy**.
- Brush snow away with the **Glove**, or choose **Shovel** for a proper clear-out.
- Open **Wind…** and stretch or rotate the arrow to change its strength and direction.
- **Pause** the weather or **Clear Settled Snow** whenever you like.

Snow collects on window tops, widgets, Spotlight, and a bottom-positioned Dock. Moving windows push it around; closing Spotlight lets its uncovered snow fall. Side-positioned Docks are intentionally left out.

Choose **Open Snowy…** in the snowflake menu to apply a wallpaper, select a pixel-art preset, or build your own desktop scene. Props catch snow and can slide when swept. In **Edit Scene**, place individual pieces and attach string lights to the desktop edges and widgets. Finder icon anchors are optional and require Accessibility access. The **Guide** includes **Replay Walkthrough**.

The desktop stays clickable. Snowy reads public window bounds for snow and widgets. Finder icon anchors use Accessibility only when enabled. Snowy keeps your settings and imported wallpapers on your Mac and checks GitHub for signed updates.

## Build it yourself

With only Apple's Command Line Tools (`xcode-select --install`), no Xcode needed:

```sh
git clone https://github.com/Elshod09K/snowy.git
cd snowy
./scripts/build-local.sh
open build/Snowy.app
```

The script compiles the app, adds a local signature, and leaves `Snowy.app` and a zip of it in `build/`. The shader is shipped as source and compiled at launch. With Xcode 16 or later and its Metal toolchain, the original `./scripts/build-app.sh` also works.

## Windows 11 beta (original Snowy)

Choose [Windows Beta](https://snowy.aauburn.com/#download-windows) for x64 or ARM64. Open the setup file and follow the installer. Snowy lives in the system tray near the clock. The beta is unsigned, so Windows SmartScreen may warn or block it. [Windows build and update instructions](windows/README.md)

## A desktop in your browser (original Snowy)

The [website](https://snowy.aauburn.com) has its own movable windows, a bottom Dock, and snow you can push around. There may also be someone thawing out for December. All downloads are pay what you want, including $0. Optional support uses [Polar hosted checkout](website/docs/payments.md).

Run it locally with **Node.js 22 or later**. No packages need installing.

```sh
npm --prefix website run dev
```

Open the address printed by the server. To make the static site, run `npm --prefix website run build`; the result goes into `website/dist/`. See the [Cloudflare deployment guide](website/docs/deployment.md) to publish it.

## A few rough edges

Window corners and some Dock bounds are estimates because macOS doesn’t expose every visible outline. Custom window shapes and system updates can need adjustments. The app has bounded simulation and rendering budgets, respects Low Power Mode and Reduced Motion, and pauses for sleep or fullscreen content. These are design choices, not a battery-life claim.

If something behaves oddly, [open an issue](https://github.com/Elshod09K/snowy/issues) with your macOS version, screen setup, Dock position, and steps to reproduce it.

## Contributing

```sh
swift test
npm --prefix website ci --ignore-scripts
npm --prefix website test
npm --prefix website run build
```

The tests run headlessly. They don’t open the app, inspect your desktop, or run benchmarks. See [CONTRIBUTING.md](CONTRIBUTING.md) for the project layout and release steps, and [the architecture notes](docs/architecture.md) for the physics and resource limits.

## Credits and license

The readable, personal repository style was inspired by [Window Sweaters](https://github.com/saragordic/window-sweaters). Snowy has its own implementation and artwork; it does not include Window Sweaters or JankyBorders code.

Snowy is by Yaroslav Solovev; this fork's changes are by Elshod. Code and original artwork use the [MIT license](LICENSE). The user-provided sound clip is excluded from that license.
