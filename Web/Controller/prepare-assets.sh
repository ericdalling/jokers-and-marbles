#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
python3 "$root/scripts/prepare-approved-assets.py"
mkdir -p "$root/Web/Controller/assets"
cp "$root/Assets/Approved/Materials/"{maple,walnut}.jpg "$root/Web/Controller/assets/"
cp "$root/Assets/Approved/Models/master-piece.glb" "$root/Web/Controller/assets/"
cp "$root/Assets/Branding/JokersAndMarbles-AppIcon-1024.png" "$root/Web/Controller/assets/game-icon.png"
python3 "$root/scripts/prepare-card-faces.py"
