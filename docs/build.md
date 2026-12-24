# Linux build guide

[BloodDisk](../README.md) · [Windows build guide](windows.md#build-from-source) · [User guide](guide.md) · [Performance](../performance.md)

## Requirements

BloodDisk runs on x86-64 Linux. The desktop application uses Wayland or X11 and a Vulkan driver.
The [Linux download](https://github.com/TibixDev/blooddisk/releases/latest) requires glibc 2.38 or later and the runtime libraries below.
You only need the compiler and build tools to build from source.

| Component | Requirements |
| --- | --- |
| Compiler | [Blood 0.0.22](https://github.com/anomalyco/blood/tree/v0.0.22#get-started) and Clang 19 or later |
| Build tools | GNU Make, Bash, Git, curl, unzip and GNU coreutils |
| Desktop libraries | Wayland, XCB with RandR, xkbcommon, Fontconfig, FreeType and HarfBuzz |
| System library | libsystemd for the session bus |

The build uses the development headers for all the desktop libraries.
The [setup script](../tools/prepare) checks the system headers and the Freedesktop SDK in the system Flatpak installation.
If the headers are in a different folder, set `BLOODDISK_INCLUDE` to that folder.

### Optional desktop components

| Function | Component |
| --- | --- |
| **Browse…** | KDialog or Zenity |
| Open a folder | `xdg-open` |
| Select a file in the file manager | `busctl` and a file manager with `org.freedesktop.FileManager1` |
| **Move to Trash…** | GIO at `/usr/bin/gio` |
| Permanent removal of folders | A Linux kernel with the `statx` mount-root attribute |
| Chinese, Japanese and Korean file names | Noto Sans CJK or Droid Sans Fallback |

## Build the application

1. Open a terminal in the project folder.
2. Run `make`.
3. Run `./blooddisk`.

The first build uses the network to get the [Blood packages](../tools/package.lock) and wgpu-native.
The setup script checks the SHA-256 checksum of the wgpu-native archive.
It puts the packages and headers in `pkg/` in the project folder.

The script applies two patches to the local copy of the Blood UI toolkit.
One patch adds [mouse button actions and in-place zoom](../tools/linux-input.patch).
The other patch changes how the toolkit [resizes the window](../tools/resize.patch).
The script makes no changes to the system installation of Blood.

## Application menu

To add BloodDisk to your application menu, run `make desktop`.
The launcher uses the program and the icon in the project folder.
If you move the project folder, run `make desktop` again.

| Stack (default) | Orbit | Tiles |
| :---: | :---: | :---: |
| <img src="../assets/marks/stack.svg" alt="Stack" width="56"> | <img src="../assets/marks/orbit.svg" alt="Orbit" width="56"> | <img src="../assets/marks/tiles.svg" alt="Tiles" width="56"> |

| Task | Command |
| --- | --- |
| Use the Orbit icon for the launcher | `make desktop ICON=orbit` |
| Use the Tiles icon for one session | `./blooddisk --icon=tiles` |
| Remove the launcher | `make remove-desktop` |

## Development

| Command | Function |
| --- | --- |
| `make setup` | Get the dependencies and prepare the icons. |
| `make dev` | Build the development program `./blooddisk-dev`. |
| `make check` | Check the code with the Blood compiler and linter. |
| `make test` | Run the tests. |
| `make package` | Create the Linux archive and its SHA-256 checksum in `dist/`. |
| `make check-package` | Create the archive, extract it and test the scan, launcher and window. |
| `make run DIR=/usr/share/icons` | Open BloodDisk with the icons folder. |

The static wgpu library can be too large for the Blood test cache.
If Blood disables this cache, it still runs the tests.

### Linux releases

The [GitHub Actions workflow](../.github/workflows/ci.yml) runs on pull requests, pushes to `main` and version tags.
It checks the source, runs the tests and builds the archive on Ubuntu 24.04.
It tests the extracted program in a temporary folder.
The window test uses Vulkan and can run without a display.

To publish a release, set the same version in [the application](../app/package.blood) and [the build tools](../tools/package.blood).
Add the release notes to `docs/releases/<version>.md`.
After the checks pass on `main`, push a tag with the prefix `v` and that version.
For example, the tag for version `0.4.0` is `v0.4.0`.
The release job publishes the tested archive and its checksum on GitHub.

### Icons

The application uses [Lucide 0.577.0](https://github.com/lucide-icons/lucide/tree/0.577.0/icons).
The [Lucide license file](../assets/lucide/LICENSE) contains the ISC and MIT notices.

After a change to an SVG file, run `make`.
The [icon script](../tools/pack-icons) puts the SVG data in the program.
The [Blood SVG renderer](https://github.com/anomalyco/blood/tree/v0.0.22/pkg/svg) prepares the icons once for each window.
