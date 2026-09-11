# Squamifer Orbit

Original geometric icon for Squamifer Update. Two curved update sweeps around a small scale-shaped mark; mint foreground on deep ink/teal. No Latest icon pixels or paths are reused. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

`script/generate_icon.swift` is the editable, deterministic vector source (AppKit Bézier paths). Run `swift script/generate_icon.swift` at repository root. It generates the transparent 1024×1024 `Orbit.png` and `design/Icon-preview.png`.

`SquamiferUpdate/Resources/App.icon` is the native Icon Composer asset consumed by Xcode 26, with a separate glass foreground layer and gradient background. Xcode produces the platform renditions, including dark/tinted appearances. The preview is a flat proof of geometry, not a screenshot of the OS glass rendering. Human perceptual acceptance remains pending.

UI direction: native AppKit split views, unified toolbar, system materials, semantic labels and compact information hierarchy. Retain native controls and accessibility, then evolve navigation around Updates, All Apps, History, Ignored and Settings. Avoid decorative glass behind dense text.
