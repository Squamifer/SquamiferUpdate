# Squamifer Update — macOS 27

The main window returns to a simple two-pane utility: searchable list on the left, selected application's details on the right. A compact Updates / All filter replaces the extra navigation column. The footer carries the application/update counts and any errors; History and Settings have their own windows and Ignored is in the menu.

The detail hierarchy is icon/name/source, installed → available version, one primary action, then release notes. An outdated App Store application displays **Mettre à jour** with **dans Mac App Store** directly below. Current and check-only applications retain Open; catalog-only Homebrew matches explicitly say Catalogue Homebrew. Only eligible integrated updates enable Update All.

The window uses system sidebar material, a unified toolbar with a tracking separator and native glass buttons. Dense text has no added glass, opaque cards or decorative gradient. Native selection follows the user's accent, appearance and accessibility settings. The default window is 960 × 660 with a 330-point list; minimum content size is 820 × 540. The divider is adjustable from 300 to 420 points and restored between launches. macOS 27 touch scrolling and pull-to-refresh use public AppKit APIs.

## Original icon

Two fine update arrows sit on a green disc inside a glass lens, over a plain deep blue background. The lens gathers a soft green light into its rim. The construction follows the glass lens of Apple Maps; no Apple or Latest icon pixels, paths or symbols are reused. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

`script/generate_icon.swift` is the source of the icon. Run `xcrun swift script/generate_icon.swift` at repository root. It writes the vector layers (`Arrows`, `Core`, `Lens`, `Light`) and `icon.json` of the Icon Composer document `SquamiferUpdate/Resources/App.icon`, then renders `design/Icon-preview.png` with the renderer bundled with Xcode.

Colors are set for the default, dark and tinted appearances. macOS supplies the highlights, refraction and shadows, applies the tint chosen by the user and derives the clear appearances. In tinted and clear appearances only brightness remains, so the disc is darker there to keep the arrows readable. The drawing in `design/github-header.svg` is a flat approximation.

See [MACOS27](MACOS27.md) for executed checks and remaining human review. Automated inspection does not establish aesthetic acceptance or spoken VoiceOver quality.
