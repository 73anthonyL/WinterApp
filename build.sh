#!/bin/zsh
# Build and run WinterApp
cd "$(dirname "$0")"
swiftc -O WinterApp.swift -o WinterApp || exit 1
echo "Build succeeded ❄︎  Use the ❄︎ menu bar icon to pause, change the snow amount or quit"
./WinterApp
