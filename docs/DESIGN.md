# Squamifer Update — macOS 27

The main window returns to a simple two-pane utility: searchable list on the left, selected application's details on the right. A compact Updates / All filter replaces the extra navigation column. The footer carries the application/update counts and any errors; History and Settings have their own windows and Ignored is in the menu.

The detail hierarchy is icon/name/source, installed → available version, one primary action, then release notes. An outdated App Store application displays **Mettre à jour** with **dans Mac App Store** directly below. Current and check-only applications retain Open; catalog-only Homebrew matches explicitly say Catalogue Homebrew. Only eligible integrated updates enable Update All.

The window uses system sidebar material, a unified toolbar with a tracking separator and native glass buttons. Dense text has no added glass, opaque cards or decorative gradient. Native selection follows the user's accent, appearance and accessibility settings. The default window is 960 × 660 with a 330-point list; minimum content size is 820 × 540. The divider is adjustable from 300 to 420 points and restored between launches. macOS 27 touch scrolling and pull-to-refresh use public AppKit APIs.

## Original icon

Two curved update arrows surround a small scale-shaped Squamifer mark. Frosted white and mint foregrounds sit over a blue gradient. No Latest icon pixels or paths are reused. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

`script/generate_icon.swift` is the deterministic vector source (AppKit Bézier paths). Run `swift script/generate_icon.swift` at repository root. It generates independent transparent 1024 × 1024 masks `Orbit-Upper.png`, `Orbit-Lower.png` and `Scale.png`, plus `design/Icon-preview.png`.

`SquamiferUpdate/Resources/App.icon` is the editable native Icon Composer asset compiled by Xcode 27. Three glass foreground layers carry their own colors; macOS supplies the highlights, refraction, shadows and appearance variants. The preview is a flat geometry proof, not a screenshot of system glass. The compiled App.icns rendition is inspected separately during validation.

See [MACOS27](MACOS27.md) for executed checks and remaining human review. Automated inspection does not establish aesthetic acceptance or spoken VoiceOver quality.
