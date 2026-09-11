#!/usr/bin/env python3
"""Add an explicit source/resource reference without rewriting Xcode's project format."""
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
from pathlib import Path
import hashlib,sys
path, target = sys.argv[1:]
project=Path(__file__).resolve().parent.parent/'SquamiferUpdate.xcodeproj/project.pbxproj'
s=project.read_text()
file_id=hashlib.sha256(path.encode()).hexdigest()[:24].upper()
build_id=hashlib.sha256((path+target).encode()).hexdigest()[:24].upper()
phase={'app':'50290E6D1E53EB6A00133E3D','test':'50C81D651FBADC5900324C2E','helper':'5050620D2F0DBE5900998F84'}[target]
if build_id in s: sys.exit(0)
name=Path(path).name
s=s.replace('/* End PBXBuildFile section */',f'\t\t{build_id} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_id}; }};\n/* End PBXBuildFile section */')
if file_id not in project.read_text():
 s=s.replace('/* End PBXFileReference section */',f'\t\t{file_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = SOURCE_ROOT; }};\n/* End PBXFileReference section */')
 start=s.index('50290E681E53EB6A00133E3D = {');at=s.index('children = (',start)+len('children = (');s=s[:at]+f'\n\t\t\t\t{file_id} /* {name} */,'+s[at:]
start=s.index(phase+' /* Sources */ = {');at=s.index('files = (',start)+len('files = (');s=s[:at]+f'\n\t\t\t\t{build_id} /* {name} in Sources */,'+s[at:]
project.write_text(s)
