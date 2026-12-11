#!/usr/bin/env bash
# Downloads the Stockfish 17 neural-network (NNUE) files the engine needs.
# They are too big for git (~75 MB), so they're fetched instead of committed.
# Stockfish names each net after the first 12 hex chars of its SHA-256,
# which lets us verify the download wasn't corrupted.
set -euo pipefail
DEST="$(cd "$(dirname "$0")/.." && pwd)/App/Resources/Engine"
mkdir -p "$DEST"
for NET in nn-1111cefa1111.nnue nn-37f18f62d772.nnue; do
  if [ ! -f "$DEST/$NET" ]; then
    echo "Downloading $NET..."
    curl -fL --retry 3 -o "$DEST/$NET.part" "https://tests.stockfishchess.org/api/nn/$NET"
    mv "$DEST/$NET.part" "$DEST/$NET"
  fi
  EXPECTED="${NET:3:12}"
  ACTUAL="$(shasum -a 256 "$DEST/$NET" | cut -c1-12)"
  if [ "$EXPECTED" != "$ACTUAL" ]; then
    echo "Checksum mismatch for $NET (got $ACTUAL)"; rm -f "$DEST/$NET"; exit 1
  fi
  echo "$NET OK"
done
