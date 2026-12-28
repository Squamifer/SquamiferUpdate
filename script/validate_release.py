#!/usr/bin/env python3
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
"""Read-only structural/signature validation. Does not alter Gatekeeper settings."""
import argparse
import hashlib
import json
import pathlib
import plistlib
import re
import subprocess


def run(*args, check=True):
    result = subprocess.run(args, capture_output=True)
    if check and result.returncode:
        raise RuntimeError(f'{args[0]} failed: {result.stderr.decode(errors="replace")}')
    return result


def require(condition, message):
    if not condition:
        raise ValueError(message)


def validate(app, mode):
    require(app.is_dir() and app.suffix == '.app', 'Expected an existing .app bundle')
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    require(info['CFBundleIdentifier'] == 'fr.squamifer.Update', 'Wrong bundle identifier')
    require(info['CFBundleName'] == 'Squamifer Update', 'Wrong bundle name')
    require(re.fullmatch(r'\d+\.\d+\.\d+', info['CFBundleShortVersionString']), 'Release version must be numeric')
    require(re.fullmatch(r'[1-9]\d*', info['CFBundleVersion']), 'Build must be a positive integer')
    require(not info.get('NSAppTransportSecurity', {}).get('NSAllowsArbitraryLoads'), 'Global ATS exception')
    require(info.get('SquamiferSelfUpdateEnabled') == 'YES', 'Release self-update gate missing')
    require(info.get('SUFeedURL') == 'https://github.com/Squamifer/SquamiferUpdate/releases/latest/download/appcast.xml', 'Foreign self-update feed')
    require(info.get('SUPublicEDKey') == '5z9KoB9ObncJIo7Ne/zsASi9wF+RZhprpe8c1r6bk6I=', 'Wrong Sparkle signing key')
    require(info.get('SURequireSignedFeed') and info.get('SUVerifyUpdateBeforeExtraction'), 'Signed feed/archive validation must be enabled')
    require(info.get('SUSignedFeedFailureExpirationInterval') == 0, 'Unsigned feed fallback must stay disabled')
    require(not any(k in info for k in ('SUPublicDSAKey', 'SUPublicDSAKeyFile')), 'Legacy signing key')
    require(not info.get('SUEnableAutomaticChecks') and not info.get('SUAutomaticallyUpdate'), 'Automatic self-update enabled')
    for name in ('LICENSE.md', 'LEGAL.md', 'Sparkle-LICENSE', 'ReleaseManifest.json'):
        require((app / 'Contents/Resources' / name).stat().st_size > 0, f'Missing {name}')
    manifest = json.loads((app / 'Contents/Resources/ReleaseManifest.json').read_text())
    require(re.fullmatch(r'[0-9a-f]{40}', manifest['commit']), 'Missing source commit')
    require(manifest['configuration'] == 'Release', 'Not a Release build')
    require(manifest.get('selfUpdateEnabled') is True, 'Self-update manifest mismatch')
    require(manifest['version'] == info['CFBundleShortVersionString'] and manifest['build'] == info['CFBundleVersion'], 'Manifest version mismatch')
    require(manifest['signing'] == {'local': 'development-local', 'unsigned': 'ad-hoc-unnotarized'}.get(mode, 'developer-id'), 'Incorrect artifact mode')
    run('codesign', '--verify', '--deep', '--strict', str(app))
    top = run('codesign', '-d', '--verbose=4', str(app)).stderr.decode()
    team = re.search(r'^TeamIdentifier=([A-Z0-9]{10})$', top, re.M)
    expected_authority = 'Apple Development:' if mode == 'local' else 'Developer ID Application:'
    if mode == 'unsigned':
        require(team is None and 'Signature=adhoc' in top and 'Authority=' not in top, 'Expected explicitly ad hoc code')
        team = None
        require(not (app / 'Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller').exists(), 'Unsigned release must omit privileged helper')
        require(not (app / 'Contents/Library/LaunchDaemons/fr.squamifer.Update.UpdateInstaller.plist').exists(), 'Unsigned release must omit daemon')
    else:
        require(team is not None, 'Missing signing team')
        team = team[1]
        require(expected_authority in top, 'Wrong certificate type')
        daemon = plistlib.loads((app / 'Contents/Library/LaunchDaemons/fr.squamifer.Update.UpdateInstaller.plist').read_bytes())
        require(daemon['BundleProgram'] == 'Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller', 'Wrong helper path')
        require(daemon['Label'] == 'fr.squamifer.Update.UpdateInstaller' and daemon['MachServices'] == {'fr.squamifer.Update.UpdateInstaller': True}, 'Wrong daemon/service identity')
        require(daemon['SpawnConstraint'] == {'signing-identifier': 'fr.squamifer.Update.UpdateInstaller', 'team-identifier': team}, 'Wrong helper spawn constraint')
        require((app / daemon['BundleProgram']).is_file(), 'Missing helper')
    require(not (app / 'Contents/Resources/SquamiferUpdateUpdateInstaller').exists(), 'Stale helper in Resources')
    # macOS refuses App Intents connections from code without a team, so only signed packages may offer the actions.
    offers_actions = (app / 'Contents/Resources/Metadata.appintents/extract.actionsdata').is_file()
    require(offers_actions == (mode != 'unsigned'), 'Shortcuts actions must be offered by team-signed packages only')
    binaries = []
    magic = {bytes.fromhex(x) for x in ('feedface', 'cefaedfe', 'feedfacf', 'cffaedfe', 'cafebabe', 'bebafeca', 'cafebabf', 'bfbafeca')}
    for path in sorted(app.rglob('*')):
        if path.is_symlink() or not path.is_file():
            continue
        with path.open('rb') as handle:
            is_macho = handle.read(4) in magic
        if not is_macho:
            continue
        relative = str(path.relative_to(app))
        require('XCTest' not in relative and '.debug.dylib' not in relative and '__preview' not in relative, 'Test/debug code packaged')
        run('codesign', '--verify', '--strict', str(path))
        details = run('codesign', '-d', '--verbose=4', str(path)).stderr.decode()
        if mode == 'unsigned':
            require('Signature=adhoc' in details and 'TeamIdentifier=not set' in details and 'Authority=' not in details, f'Unexpected nested identity: {relative}')
        else:
            require(f'TeamIdentifier={team}\n' in details, f'Unexpected nested team: {relative}')
            require(expected_authority in details, f'Unexpected nested authority: {relative}')
        require(re.search(r'^CodeDirectory .*flags=.*runtime', details, re.M), f'Hardened runtime missing: {relative}')
        if mode in ('distribution', 'notarized'):
            require(re.search(r'^Timestamp=', details, re.M), f'Secure timestamp missing: {relative}')
        entitlements = run('codesign', '-d', '--entitlements', '-', '--xml', str(path)).stdout
        ent = {}
        if entitlements.strip():
            ent = plistlib.loads(entitlements)
            for key in ('com.apple.security.get-task-allow', 'com.apple.security.cs.allow-unsigned-executable-memory'):
                require(not ent.get(key), f'Unsafe release entitlement {key}: {relative}')
            library_exception = ent.get('com.apple.security.cs.disable-library-validation', False)
            require(not library_exception or (mode == 'unsigned' and relative == 'Contents/MacOS/Squamifer Update'), f'Unexpected library validation exception: {relative}')
        if mode == 'unsigned' and relative == 'Contents/MacOS/Squamifer Update':
            require(ent.get('com.apple.security.cs.disable-library-validation') is True, 'Ad hoc main executable needs the documented Sparkle loading exception')
        archs = run('lipo', '-archs', str(path)).stdout.decode().split()
        require('arm64' in archs, f'Apple Silicon architecture missing: {relative}')
        dependencies = run('otool', '-L', str(path)).stdout.decode()
        require('/PrivateFrameworks/CommerceKit' not in dependencies and '/PrivateFrameworks/StoreFoundation' not in dependencies, 'Private installer linked')
        binaries.append({'path': relative, 'architectures': archs})
    require(len(binaries) >= (6 if mode == 'unsigned' else 7), 'Expected app and Sparkle nested code')
    assessment = run('spctl', '--assess', '--type', 'execute', '--verbose=4', str(app), check=False)
    evidence = (assessment.stdout + assessment.stderr).decode(errors='replace').strip()
    if mode == 'notarized':
        run('xcrun', 'stapler', 'validate', str(app))
        require(assessment.returncode == 0 and 'source=Notarized Developer ID' in evidence and 'override=' not in evidence.lower() and 'disabled' not in evidence.lower(), 'Gatekeeper notarization not established')
    return {'app': str(app), 'mode': mode, 'commit': manifest['commit'], 'team': team, 'binaries': binaries,
            'gatekeeperStatus': assessment.returncode, 'gatekeeperEvidence': evidence,
            'notarizationValidated': mode == 'notarized', 'adHocLibraryValidationException': mode == 'unsigned'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app', type=pathlib.Path)
    parser.add_argument('--mode', choices=('local', 'unsigned', 'distribution', 'notarized'), required=True)
    parser.add_argument('--dmg', type=pathlib.Path)
    args = parser.parse_args()
    report = validate(args.app.resolve(), args.mode)
    if args.dmg:
        run('hdiutil', 'verify', str(args.dmg))
        run('codesign', '--verify', '--strict', str(args.dmg))
        dmg_signature = run('codesign', '-d', '--verbose=4', str(args.dmg)).stderr.decode()
        if args.mode == 'unsigned':
            require('Signature=adhoc' in dmg_signature and 'Authority=' not in dmg_signature, 'Unexpected DMG identity')
        else:
            require(f'TeamIdentifier={report["team"]}\n' in dmg_signature, 'DMG team differs')
        if args.mode == 'notarized':
            run('xcrun', 'stapler', 'validate', str(args.dmg))
            assessment = run('spctl', '--assess', '--type', 'open', '--context', 'context:primary-signature', '--verbose=4', str(args.dmg), check=False)
            evidence = (assessment.stdout + assessment.stderr).decode(errors='replace')
            require(assessment.returncode == 0 and 'source=Notarized Developer ID' in evidence and 'override=' not in evidence.lower() and 'disabled' not in evidence.lower(), 'DMG Gatekeeper notarization not established')
            report['dmgGatekeeperEvidence'] = evidence.strip()
        with args.dmg.open('rb') as handle:
            digest = hashlib.file_digest(handle, 'sha256').hexdigest() if hasattr(hashlib, 'file_digest') else hashlib.sha256(handle.read()).hexdigest()
        report.update(dmg=str(args.dmg), sha256=digest)
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
