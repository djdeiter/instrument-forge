#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p dist
rojo build default.project.json -o dist/InstrumentForge.rbxmx
