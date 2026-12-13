# Finder-style Dolphin patch

Use the [Dolphin 26.08.3 source tree](https://invent.kde.org/system/dolphin/-/tree/v26.08.3). Start from a fresh checkout and save the absolute path to the patch before changing directories.

```sh
patch_file="$PWD/finder/tahoe.patch"
cd /path/to/dolphin-26.08.3
git apply --check "$patch_file" && git apply "$patch_file"
```

Follow Dolphin's upstream build instructions in an isolated prefix. Avoid replacing your distribution's file manager while testing. To undo the source changes, run `git apply --reverse --check "$patch_file"` followed by `git apply --reverse "$patch_file"` in the same tree.

The beta covers 34 source files. Optional integrations such as tags, smart folders and custom application icons may require additional desktop helpers. The public patch was checked against the source archive. A fresh binary build from the public repository remains unverified.
