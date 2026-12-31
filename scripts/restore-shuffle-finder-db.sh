#!/bin/zsh
# Puts back the iTunesSD Finder wrote (backup taken just before iVox's round-2 write) and removes iVox's test files.
set -euo pipefail
V=/Volumes/IPOD/iPod_Control
B=$HOME/Documents/iVox-ipod-backups/iVox-backup-20261231-195656-829/iTunes
[ -d "$V" ] || { echo "iPod not mounted"; exit 1; }
cp -p "$B/iTunesSD" "$V/iTunes/iTunesSD"
rm -f "$V/iTunes/iTunesStats" "$V/Music/F00/IVOX0001.m4a" "$V/Speakable/Tracks/22F4CCA18658C7B5.wav" "$V/Speakable/Playlists/EDC2AE90262FF740.wav"
rm -rf "$V/iVox"
cmp "$B/iTunesSD" "$V/iTunes/iTunesSD" && echo "restored Finder database"
ls -R "$V/Music" "$V/Speakable/Tracks" "$V/Speakable/Playlists"
