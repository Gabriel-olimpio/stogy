#!/bin/bash
set -euo pipefail

probe_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
repository="$(cd -- "$probe_directory/../.." && pwd -P)"
mode="${1:-}"
if [[ -n "$mode" && "$mode" != "--bookmarks" ]]; then
    printf 'Uso: bash %s [--bookmarks]\n' "$0" >&2
    exit 2
fi
build="$(mktemp -d /private/tmp/StogySandboxMoveBuild.XXXXXXXX)"
app="$build/StogySandboxMove.app"
mkdir -p "$app/Contents/MacOS"

xcrun swiftc -swift-version 6 -parse-as-library \
    "$repository/StogyCore/Sources/StogyCore/MoveFile.swift" \
    "$repository/StogyCore/Sources/StogyCore/ApprovedMove.swift" \
    "$repository/StogyCore/Sources/StogyCore/FolderBookmarkStore.swift" \
    "$probe_directory/SandboxBookmarkProbe.swift" \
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
if [[ "$mode" == "--bookmarks" ]]; then
    plutil -replace CFBundleIdentifier -string dev.stogy.sandbox-bookmarks-poc "$info"
    plutil -insert StogyBookmarkID -string "$(uuidgen)" "$info"
fi

codesign --force --sign - --entitlements "$probe_directory/SandboxMove.entitlements" "$app"
codesign --verify --strict "$app"

printf 'App da prova: %s\nPasta de teste: %s\nLog da prova: %s\n' "$app" "$fixture" "$build/probe.log"
if [[ "$mode" == "--bookmarks" ]]; then
    open -n -W --stdout "$build/probe.log" --stderr "$build/probe.log" "$app"
    grep -Fq 'PASS: bookmark salvo após a seleção.' "$build/probe.log" || exit 1
    open -n -W --stdout "$build/restore.log" --stderr "$build/restore.log" "$app" --args --restore-bookmark
    cat "$build/restore.log"
    grep -Fq 'PASS: acesso bloqueado após fechar o escopo.' "$build/restore.log"
else
    open -n --stdout "$build/probe.log" --stderr "$build/probe.log" "$app"
fi
