# Finder-style Dolphin patch

Use the [Dolphin 26.12.0 source tree](https://invent.kde.org/system/dolphin/-/tree/v26.12.0). Start from a fresh checkout and save the absolute path to the patch before changing directories.

```sh
patch_file="$PWD/finder/tahoe.patch"
cd /path/to/dolphin-26.12.0
git apply --check "$patch_file" && git apply "$patch_file"
```

Optional companion patch `finder/kio-6.33.0.patch` targets [KIO 6.33.0](https://invent.kde.org/frameworks/kio/-/tree/v6.33.0) (`KF6KIOFileWidgets`) for Tahoe sidebar icon/tag refinements:

```sh
kio_patch="$PWD/finder/kio-6.33.0.patch"
cd /path/to/kio-6.33.0
git apply --check "$kio_patch" && git apply "$kio_patch"
```

Follow Dolphin's upstream build instructions in an isolated prefix. Avoid replacing your distribution's file manager while testing. When pairing with KWin window-decoration rules that match the Finder executable path, keep the launched binary at a stable path (e.g. `~/.local/lib/tahoe-finder/dolphin-tahoe-toolbar`) while storing versioned libraries alongside it so KWin suppresses duplicate titlebars.

To undo either source patch, run `git apply --reverse --check` followed by `git apply --reverse` in the same tree.

Both patches were verified to apply and reverse cleanly against fresh upstream `v26.12.0` and `v6.33.0` archives on CachyOS (Plasma 6.8.4). Optional integrations such as tags, smart folders and custom application icons may require additional desktop helpers.

### Check both patches

Run the following from the repository root with the upstream Dolphin 26.12.0 and KIO 6.33.0 source archives. The script applies and reverses both patches in temporary directories. To verify that the patches contain every local source change, append the two modified source roots in the same order. Each must contain a clean `src/` directory without build output.

```sh
finder/verify-patches.sh /path/to/dolphin.tar.gz /path/to/kio.tar.gz
```

Optional file-operation sounds use local files in `~/.local/share/sounds/bigsur/stereo/` and either `pw-play` or `paplay`. Sound assets are excluded. Missing files are skipped.
