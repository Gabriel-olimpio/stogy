#!/bin/bash
set -euo pipefail

probe_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
repository="$(cd -- "$probe_directory/../.." && pwd -P)"
build="$(mktemp -d /private/tmp/StogySandboxMoveBuild.XXXXXXXX)"
app="$build/StogySandboxMove.app"
mkdir -p "$app/Contents/MacOS"

xcrun swiftc -swift-version 6 -parse-as-library \
    "$repository/StogyCore/Sources/StogyCore/MoveFile.swift" \
    "$repository/StogyCore/Sources/StogyCore/ApprovedMove.swift" \
    "$probe_directory/SandboxMoveApp.swift" \
    -o "$app/Contents/MacOS/StogySandboxMove"

fixture="$(mktemp -d "$HOME/StogySandboxMoveTest.XXXXXXXX")"
fixture="$(cd -- "$fixture" && pwd -P)"
mkdir -p "$fixture/Autorizada/Origem" "$fixture/Autorizada/Destino" "$fixture/Controle"
printf 'Dados fictícios do Stogy\n' > "$fixture/Autorizada/Origem/amostra.txt"
printf 'Controle fora da pasta autorizada\n' > "$fixture/Controle/preservado.txt"

info="$app/Contents/Info.plist"
plutil -create xml1 "$info"
plutil -insert CFBundleIdentifier -string dev.stogy.sandbox-move-poc "$info"
plutil -insert CFBundleName -string "Stogy Sandbox Move" "$info"
plutil -insert CFBundleExecutable -string StogySandboxMove "$info"
plutil -insert CFBundlePackageType -string APPL "$info"
plutil -insert CFBundleVersion -string 1 "$info"
plutil -insert StogyFixtureRoot -string "$fixture/Autorizada" "$info"

codesign --force --sign - --entitlements "$probe_directory/SandboxMove.entitlements" "$app"
codesign --verify --strict "$app"

printf 'App da prova: %s\nPasta de teste: %s\nLog da prova: %s\n' "$app" "$fixture" "$build/probe.log"
open -n --stdout "$build/probe.log" --stderr "$build/probe.log" "$app"
