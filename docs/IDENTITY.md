# Identity isolation

- Product / scheme: `Squamifer Update`.
- Xcode project and Swift module: `SquamiferUpdate` (spaces are inappropriate in Swift module names).
- App: `fr.squamifer.Update`.
- Tests: `fr.squamifer.Update.Tests`; target `SquamiferUpdate Tests`.
- Helper executable: `SquamiferUpdateUpdateInstaller`; target `UpdateInstaller`.
- Helper bundle/signing ID, launchd Label and Mach service: `fr.squamifer.Update.UpdateInstaller`.
- LaunchDaemon's relative BundleProgram is `Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller`, matching the signed nested executable.
- No committed Team ID. Build script reads local certificate OU and passes it to Xcode. The copy phase adds the actual team to the launch constraint before signing. Helper caller requirement derives team from its own signature and requires Apple's anchor and exact app identifier. Ad hoc helper rejects callers.
- All localized bundle names use the product name. Existing original copyright remains alongside fork attribution. Copyright headers and historical upstream documents intentionally retain Latest/Max Langer.
- Toolbar/Touch Bar identifiers use the fork namespace. UserDefaults and cache isolation follow the new bundle ID; no automatic migration from Latest.
- Self-update controller removed from storyboard. The replacement is explicitly configuration-gated and does not construct an updater in current builds. No upstream feed/key in Info.plist or built resources. Publisher Sparkle feed discovery still reads third-party apps' own `SUFeedURL` as required for the provider.
- Website/help actions use squamifer.fr; historical upstream README is in docs. Upstream fundraising and obsolete Travis configuration removed from active fork configuration.
