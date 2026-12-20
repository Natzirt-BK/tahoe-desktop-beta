# Tahoe Desktop · component beta

A macOS-inspired dock, window decorations, file manager and Firefox theme for KDE Plasma 6 on Linux. This repository is for people who want to build and test individual components. There is no whole-desktop installer yet.

| Component | What you can try | Validation on CachyOS |
| --- | --- | --- |
| [Dock](dock) | Magnification, application groups, folder popups and launch feedback | Native plugin built and 20 tests passed |
| [Desktop](desktop) | Unified Finder frame, glass region helper, KWin scripts and a Folder View fix | Two native geometry tests passed. New folders appeared on both Plasma desktops after a shell restart |
| [Finder](finder) | Dolphin toolbar, sidebar, columns, gallery and list changes | Verified cleanly against Dolphin 26.12.0 and KIO 6.33.0 (Plasma 6.8.4) |
| [Firefox](firefox/chrome) | Toolbar, tab and address bar animations, start page and Firefox View cards | Verified the address bar transition, navigation icon and start page gradient on Firefox 162 |
| [Konsole](desktop/konsole) | Light and dark translucent terminal profiles | A new Konsole session loaded the profile with MesloLGS Nerd Font |

## December 20 Dock update

Tap a Dock icon to open it, hold it for the context menu, or drag it to rearrange apps. A canceled touchscreen drag leaves the layout unchanged. During mouse and trackpad drags, magnification follows the pointer as neighboring icons slide aside. The Dock also shares a single hover label across icons.

## December 16 update

The native decoration uses a dark outer hairline and tighter titlebar blur. The wide Firefox toolbar places Reload 21.5 logical pixels inside the address group. The full Glass effect that adds an inner rim is separate from this component beta.

Finder uses a 52 px header, smaller sidebar icons and revised window controls. Firefox gets light and dark control colors and a clearer Add Favorite button. The Dock now accounts for the height of rotated filenames at fractional scale. The light Konsole profile and the desktop selection and rename patch are optional.

To check the Downloads fan after building, run `bash dock/native/tests/check-fan.sh build/dock/native/libmacosdockeffectsplugin.so`. It uses Xvfb, PyQt6 and the Plasma Folder View QML module with temporary files at 125% scale.

## December 15 update

The Finder patches now include the latest Dolphin 26.12.0 and KIO 6.33.0 changes. The KWin decoration recognizes the custom Finder executable and lets its toolbar provide the window buttons. A separate [Folder View patch](desktop/folder-view-6.8.4.patch) fixes new desktop items disappearing after Plasma starts. Firefox adds address bar, tab and menu transitions with reduced-motion support.

## Build and test

Use a separate Plasma session or test account. These commands run from the repository root and do not install anything into the system. Use a matching Plasma 6 development environment with CMake, a C++20 compiler, Qt 6 Quick, Widgets, QML, DBus and Test, KDE Frameworks 6 Service, Solid, I18n, KIO, WindowSystem, Config and CoreAddons, KDecoration3 and matching KWin development headers.

```sh
for component in desktop/native-decoration desktop/control-glass dock/native; do
    cmake -S "$component" -B "build/$component" -DBUILD_TESTING=ON || exit 1
    cmake --build "build/$component" --parallel 4 || exit 1
done
for component in desktop/native-decoration desktop/control-glass dock/native; do
    QT_QPA_PLATFORM=offscreen ctest --test-dir "build/$component" --output-on-failure || exit 1
done
```

CMake stages the Dock QML tests and the newly built plugin together in the build directory. To try the Dock in a test account with no existing copy, stage only the package files and add **macOS Dock Task Manager** through Plasma's widget picker.

```sh
mkdir -p build/widget
cp -R dock/metadata.json dock/contents build/widget/
cp build/dock/native/libmacosdockeffectsplugin.so build/widget/contents/ui/effects/
kpackagetool6 --type Plasma/Applet --install "$PWD/build/widget"
```

Remove the widget from your panel before uninstalling it with `kpackagetool6 --type Plasma/Applet --remove org.kde.plasma.macosdock`. The package shares its ID with the upstream Dock. This beta uses system Trash icons.

The decoration and control glass modules are developer builds. The latter needs a compatible panel integration. The optional [Glass effect](https://github.com/4v3ngR/kwin-effects-glass) is a separate project and needs to match your KWin version. Each KWin script under `desktop/kwin` has its own metadata and can be evaluated independently.

The native decoration uses internal KWin interfaces. It was built on KWin 6.8.4. Rebuild it against the installed KWin version after upgrades. To use Finder’s in-window controls, see the [stable executable path](finder/README.md). The green button requests fullscreen on supported windows. Hold Alt while clicking to toggle maximization.

## Check the Folder View patch

The patch targets Plasma Desktop 6.8.4. These commands modify a temporary copy of the installed file. Check your distribution’s path first.

```sh
patch_file="$PWD/desktop/folder-view-6.8.4.patch"
work=$(mktemp -d) || exit 1
cp /usr/share/plasma/plasmoids/org.kde.desktopcontainment/contents/ui/FolderViewLayer.qml "$work/" || exit 1
(
    cd "$work" || exit 1
    git apply --check "$patch_file" && git apply "$patch_file" && git apply --reverse "$patch_file"
)
```

To try it in a test session, apply the patch from the directory containing your staged `FolderViewLayer.qml` before packaging the widget. After a fresh Plasma Shell start, create and remove an empty folder on the desktop. Confirm the icon appears and disappears. Existing icons alone can hide this issue.

### Dock click handling

If using the Dock as a desktop widget, apply [the Dock host patch](desktop/dock-host-input-6.8.4.patch) to the staged Plasma 6.8.4 UI directory containing main.qml. The Dock renders in a separate window. Outside edit mode its invisible widget should let clicks reach desktop icons. Test selection on both sides of its saved boundary, drag selection and Dock hover.

### Optional desktop icon styling

The [appearance patch](desktop/folder-appearance-6.8.4.patch) updates selection and inline renaming on Plasma Desktop 6.8.4. It also changes desktop icon spacing and hides hover popups on the desktop. Run this from the repository root to test a copy.

```sh
appearance_patch="$PWD/desktop/folder-appearance-6.8.4.patch"
work=$(mktemp -d) || exit 1
ui=/usr/share/plasma/plasmoids/org.kde.desktopcontainment/contents/ui
cp "$ui/FolderItemDelegate.qml" "$ui/RenameEditor.qml" "$work/" || exit 1
(
    cd "$work" || exit 1
    git apply --check "$appearance_patch" &&
    git apply "$appearance_patch" &&
    git apply --reverse "$appearance_patch"
)
```

Apply the patch from the UI directory of your staged copy before packaging. In a test session, check selection, inline renaming and Escape in both light and dark modes.

## Firefox

Use a fresh Firefox 162 test profile. Open its profile directory from `about:support`, enable `toolkit.legacyUserProfileCustomizations.stylesheets` in `about:config`, then quit Firefox. Copy the entire `firefox/chrome` directory into the profile and reopen it in Standard density. In Customize Toolbar, position Share, New Tab and Firefox View together on the right. The public theme uses CSS gradients and site icons on overview cards. No patched Firefox resources are needed. Browser updates can change selectors.

To undo the theme, quit Firefox, remove the copied directory from the test profile and reset the preference.

## Scope and attribution

This beta excludes personal settings, wallpaper and icon packs, compiled plugins and the unfinished applications. A clean installation of the complete desktop has yet to be verified.

- The Dock adapts [Dominik Lübben’s macOS Dock plasmoid](https://github.com/DomiLuebben/macOS-Dock-Plasmoid-Plasma-6/tree/60d011bd9b1004169e5e7c4b0ef0f7591b362756). Tahoe changes include magnification, launch feedback and layout. See [Dock license](dock/LICENSE) and package metadata.
- The Finder patch modifies [KDE Dolphin](https://invent.kde.org/system/dolphin/-/tree/v26.12.0) (with optional [KIO 6.33.0](https://invent.kde.org/frameworks/kio/-/tree/v6.33.0) companion patch). Retain upstream copyright and license notices.
- Component license declarations are in their source headers and metadata. No blanket license is assigned to the repository.

Independent community project. Apple, KDE and Mozilla do not sponsor this project.
