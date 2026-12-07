#!/usr/bin/env sh
# Windows' start-up entry (Windows Boot Manager), when Windows is really on this computer:
# prints its number and exits 0, or exits 1. An entry whose partition is gone (a drive Windows
# was on, since erased or removed) doesn't count; firmware keeps those until it next tidies up.
# graphite-admin has the same lines for windows-restart (it runs nothing from this folder).
efibootmgr 2>/dev/null |
    sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\{0,1\} Windows Boot Manager.*HD([0-9]*,GPT,\([0-9a-fA-F-]*\),.*/\1 \2/p' |
    while read -r number partition; do
        if [ -e "/dev/disk/by-partuuid/$(echo "$partition" | tr 'A-F' 'a-f')" ]; then
            echo "$number"
            exit 3
        fi
    done
[ $? -eq 3 ]
