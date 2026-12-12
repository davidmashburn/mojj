#!/bin/sh
# Run ONLY inside a fresh private mount/network namespace (see linux.py).
set -eu
empty=$1
uid=$2
gid=$3
prefix=$4
guest_home=$5
shift 5
for target in "$prefix/.pixi" "$prefix/python" "$prefix/src" "$guest_home"; do
    /usr/bin/mount --bind "$empty" "$target"
    /usr/bin/mount -o remount,bind,ro "$target"
done
# Drop privileges before executing the clean-environment, external Python probe.
exec /usr/bin/setpriv --reuid "$uid" --regid "$gid" --clear-groups "$@"
