#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp_root=${RUNNER_TEMP:-"$repo/.pixi"}
mkdir -p -- "$temp_root"
consumer=$(mktemp -d "$temp_root/mojogram-consumer.XXXXXX")
trap 'rm -rf -- "$consumer"' EXIT
cp -- "$repo/tests/consumer/"{main.mojo,pixi.toml} "$consumer/"
cd -- "$consumer"

if [[ $# == 0 ]]; then
    pixi add mojogram --path "$repo"
elif [[ $# == 2 && $1 == --tag ]]; then
    pixi add mojogram --git https://github.com/Esposus/Mojogram.git --tag "$2"
else
    printf 'Usage: %s [--tag TAG]\n' "$0" >&2
    exit 2
fi

pixi list --locked mojogram
pixi run --locked mojo build main.mojo -o consumer
pixi run --locked ./consumer

awk '
    $0 == "```mojo" { example = 1; next }
    example && $0 == "```" { exit }
    example { print }
' "$repo/README.md" > quickstart.mojo
test -s quickstart.mojo
pixi run --locked mojo build quickstart.mojo -o quickstart
if env -u TOKEN pixi run --locked ./quickstart > quickstart.log 2>&1; then
    printf 'Quickstart should report a missing token\n' >&2
    exit 1
fi
if ! grep -Fq 'Set TOKEN before starting the bot' quickstart.log; then
    cat quickstart.log >&2
    exit 1
fi
printf 'README quickstart passed\n'
