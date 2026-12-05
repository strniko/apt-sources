#!/usr/bin/env bash
set -euo pipefail

REPO_KEY_URL="https://strniko.github.io/apt-sources/public.key"
KEYRING="/etc/apt/keyrings/strniko-archive-keyring.gpg"
SOURCE_FILE="/etc/apt/sources.list.d/strniko.sources"

ARCH="$(dpkg --print-architecture)"

case "$ARCH" in
    amd64|arm64)
        ;;
    *)
        echo "Error: Unsupported architecture: $ARCH"
        echo "Supported architectures: amd64, arm64"
        exit 1
        ;;
esac

for cmd in curl gpg dpkg sudo; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: Required command '$cmd' not found."
        exit 1
    fi
done

sudo -v

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading repository signing key..."

curl -fsSL "$REPO_KEY_URL" -o "$TMP_DIR/archive-key.asc"

echo
echo "Please verify the repository signing key fingerprint:"
echo

gpg --show-keys --with-fingerprint "$TMP_DIR/archive-key.asc"

echo
read -r -p "Do you trust this signing key and want to continue? [y/N] " CONFIRM

case "$CONFIRM" in
    y|Y|yes|YES)
        ;;
    *)
        echo "Installation aborted."
        exit 1
        ;;
esac

echo
echo "Installing repository signing key..."

gpg --dearmor --yes \
    --output "$TMP_DIR/archive-keyring.gpg" \
    "$TMP_DIR/archive-key.asc"

sudo install -d -m 0755 /etc/apt/keyrings
sudo install -m 0644 \
    "$TMP_DIR/archive-keyring.gpg" \
    "$KEYRING"

echo "Configuring APT repository..."

sudo tee "$SOURCE_FILE" >/dev/null <<EOF
Types: deb
URIs: https://strniko.github.io/apt-sources/
Suites: stable
Components: main
Architectures: amd64 arm64
Signed-By: $KEYRING
EOF

echo
echo "Updating package lists..."

sudo apt update

echo
echo "Installing the Music Assistant Companion App..."

sudo apt install -y music-assistant

echo
echo "=============================================="
echo " Installation completed successfully!"
echo "=============================================="
echo
echo "You can now launch the Music Assistant Companion App."
