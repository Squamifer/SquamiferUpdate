#!/usr/bin/env python3
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
"""Write Finder layout inside our mounted build image, without scripting Finder.

Requires Python 3.10+, ds-store 1.3.3 and mac-alias 2.2.3 (see requirements-release.txt).
The background alias must be made on the image's filesystem, not on the build folder.
"""
import argparse
import os
import stat
from pathlib import Path
from ds_store import DSStore
from mac_alias import Alias


def configure(root):
    assert (root / 'Squamifer Update.app').is_dir()
    assert (root / 'Applications').is_symlink()
    assert (root / 'Documentation').is_dir()
    background = root / '.background' / 'background.tiff'
    assert background.is_file()
    # Build/cache folders may carry Finder's hidden flag. Never inherit it into an installer.
    # Do not follow Applications (or any other symlink) onto the host filesystem.
    for path in [root, *root.rglob('*')]:
        flags = path.lstat().st_flags
        if flags & stat.UF_HIDDEN:
            os.chflags(path, flags & ~stat.UF_HIDDEN, follow_symlinks=False)
    with DSStore.open(str(root / '.DS_Store'), 'w+') as store:
        store['.']['vSrn'] = ('long', 1)
        store['.']['icvl'] = ('type', b'icnv')
        store['.']['bwsp'] = dict(WindowBounds='{{180, 140}, {760, 520}}', ShowStatusBar=False,
            ShowTabView=False, ShowToolbar=False, ShowPathbar=False, ShowSidebar=False,
            ContainerShowSidebar=False, PreviewPaneVisibility=False, SidebarWidth=0)
        store['.']['icvp'] = dict(viewOptionsVersion=1, backgroundType=2,
            backgroundColorRed=1.0, backgroundColorGreen=1.0, backgroundColorBlue=1.0,
            backgroundImageAlias=Alias.for_file(str(background)).to_bytes(),
            # Finder rejects the entire icon-view configuration at gridSpacing >= 100.
            # https://dmgbuild.readthedocs.io/en/latest/settings.html#grid-spacing
            gridOffsetX=0.0, gridOffsetY=0.0, gridSpacing=72.0, arrangeBy='none',
            showIconPreview=False, showItemInfo=False, labelOnBottom=True,
            textSize=13.0, iconSize=88.0, scrollPositionX=0.0, scrollPositionY=0.0)
        for name, point in [('Squamifer Update.app', (200, 250)), ('Applications', (560, 250)), ('Documentation', (651, 417))]:
            store[name]['Iloc'] = point
    # Verify the persisted records before converting the image to read-only.
    with DSStore.open(str(root / '.DS_Store'), 'r') as store:
        assert store['.']['bwsp']['WindowBounds'] == '{{180, 140}, {760, 520}}'
        assert store['Applications']['Iloc'] == (560, 250)
        assert store['.']['icvp']['backgroundType'] == 2
        assert 0 < store['.']['icvp']['gridSpacing'] < 100


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mounted_image', type=Path)
    configure(parser.parse_args().mounted_image.resolve())
