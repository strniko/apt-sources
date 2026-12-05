#!/usr/bin/env bash
set -Eeuo pipefail

readonly UPSTREAM_REPO="music-assistant/desktop-app"
readonly API_URL="https://api.github.com/repos/${UPSTREAM_REPO}/releases/latest"
readonly WORK_DIR="${RUNNER_TEMP:-/tmp}/music-assistant-apt-build"
readonly PUBLIC_DIR="${GITHUB_WORKSPACE:-.}/public"
readonly KEYRING_DIR="${RUNNER_TEMP:-/tmp}/ma-apt-gnupg"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
log() { printf '==> %s\n' "$*"; }

: "${GH_TOKEN:?GitHub token was not provided}"
: "${APT_SIGNING_KEY:?Set the APT_SIGNING_KEY GitHub Actions secret}"
: "${APT_SIGNING_KEY_PASSPHRASE:?Set the APT_SIGNING_KEY_PASSPHRASE GitHub Actions secret}"
: "${APT_SIGNING_FINGERPRINT:?Set the APT_SIGNING_FINGERPRINT repository variable}"

rm -rf "$WORK_DIR" "$PUBLIC_DIR" "$KEYRING_DIR"
mkdir -p "$WORK_DIR/downloads" "$PUBLIC_DIR" "$KEYRING_DIR"
chmod 700 "$KEYRING_DIR"
export GNUPGHOME="$KEYRING_DIR"

log "Fetching latest stable upstream release"
release_json="$WORK_DIR/release.json"
curl --fail --silent --show-error --location \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer ${GH_TOKEN}" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  "$API_URL" -o "$release_json"

tag="$(jq -er '.tag_name' "$release_json")"
release_version="${tag#v}"
[[ "$(jq -r '.draft' "$release_json")" == "false" ]] || die "Upstream release is a draft"
[[ "$(jq -r '.prerelease' "$release_json")" == "false" ]] || die "Latest release is a prerelease"

log "Upstream release: ${tag}"

declare -A asset_suffix=( [amd64]="_amd64.deb" [arm64]="_arm64.deb" )
declare -A package_seen=()

mkdir -p "$PUBLIC_DIR/pool/main/m/music-assistant-desktop"

for deb_arch in amd64 arm64; do
  suffix="${asset_suffix[$deb_arch]}"
  asset="$(jq -cer --arg suffix "$suffix" \
    '[.assets[] | select(.name | endswith($suffix))] | sort_by(.name) | last' \
    "$release_json")" || die "No ${deb_arch} .deb asset found in release ${tag}"

  asset_name="$(jq -er '.name' <<<"$asset")"
  asset_url="$(jq -er '.browser_download_url' <<<"$asset")"
  digest="$(jq -r '.digest // empty' <<<"$asset")"
  [[ "$digest" == sha256:* ]] || die "GitHub did not provide a SHA-256 digest for ${asset_name}; refusing to publish an unverifiable asset"

  deb_path="$WORK_DIR/downloads/$asset_name"
  log "Downloading ${asset_name}"
  curl --fail --silent --show-error --location \
    -H "Authorization: Bearer ${GH_TOKEN}" \
    "$asset_url" -o "$deb_path"

  expected_sha="${digest#sha256:}"
  actual_sha="$(sha256sum "$deb_path" | awk '{print $1}')"
  [[ "$actual_sha" == "$expected_sha" ]] || die "SHA-256 mismatch for ${asset_name}"

  dpkg-deb --info "$deb_path" >/dev/null || die "${asset_name} is not a valid Debian package"
  pkg_name="$(dpkg-deb -f "$deb_path" Package)"
  pkg_version="$(dpkg-deb -f "$deb_path" Version)"
  pkg_arch="$(dpkg-deb -f "$deb_path" Architecture)"

  [[ "$pkg_arch" == "$deb_arch" ]] || die "${asset_name}: expected architecture ${deb_arch}, got ${pkg_arch}"
  dpkg --compare-versions "$pkg_version" eq "$release_version" \
    || die "${asset_name}: package version ${pkg_version} does not match release ${release_version}"

  if [[ -z "${common_package_name:-}" ]]; then
    common_package_name="$pkg_name"
  elif [[ "$pkg_name" != "$common_package_name" ]]; then
    die "Package name differs between architectures: ${pkg_name} vs ${common_package_name}"
  fi

  cp "$deb_path" "$PUBLIC_DIR/pool/main/m/music-assistant-desktop/"
  log "Validated ${pkg_name} ${pkg_version} (${pkg_arch})"
done

log "Generating APT package indexes"
for deb_arch in amd64 arm64; do
  index_dir="$PUBLIC_DIR/dists/stable/main/binary-${deb_arch}"
  mkdir -p "$index_dir"
  (
    cd "$PUBLIC_DIR"
    dpkg-scanpackages --arch "$deb_arch" pool /dev/null \
      > "$index_dir/Packages"
  )
  gzip --best --no-name --force "$index_dir/Packages"
done

log "Generating Release metadata"
cat > "$WORK_DIR/apt-ftparchive.conf" <<EOF
APT::FTPArchive::Release {
  Origin "Music Assistant Community APT";
  Label "Music Assistant Community APT";
  Suite "stable";
  Codename "stable";
  Architectures "amd64 arm64";
  Components "main";
  Description "Unofficial community APT repository for Music Assistant Desktop";
};
EOF

apt-ftparchive -c "$WORK_DIR/apt-ftparchive.conf" release \
  "$PUBLIC_DIR/dists/stable" > "$PUBLIC_DIR/dists/stable/Release"

log "Importing repository signing key"
printf '%s' "$APT_SIGNING_KEY" | gpg --batch --import

log "Inspecting imported signing key"
gpg --batch --list-secret-keys --keyid-format LONG
gpg --batch --with-colons --list-secret-keys "$APT_SIGNING_FINGERPRINT"

gpg --batch --export --armor "$APT_SIGNING_FINGERPRINT" > "$PUBLIC_DIR/public.key"
gpg --batch --yes --pinentry-mode loopback \
  --passphrase "$APT_SIGNING_KEY_PASSPHRASE" \
  --local-user "$APT_SIGNING_FINGERPRINT" \
  --clearsign \
  --output "$PUBLIC_DIR/dists/stable/InRelease" \
  "$PUBLIC_DIR/dists/stable/Release"
gpg --batch --yes --pinentry-mode loopback \
  --passphrase "$APT_SIGNING_KEY_PASSPHRASE" \
  --local-user "$APT_SIGNING_FINGERPRINT" \
  --armor --detach-sign \
  --output "$PUBLIC_DIR/dists/stable/Release.gpg" \
  "$PUBLIC_DIR/dists/stable/Release"

cp docs/index.html "$PUBLIC_DIR/index.html"
cp docs/robots.txt "$PUBLIC_DIR/robots.txt"
touch "$PUBLIC_DIR/.nojekyll"

log "Repository built successfully"
printf 'Upstream release: %s\nPackage: %s\nArchitectures: amd64 arm64\n' \
  "$tag" "$common_package_name" | tee "$PUBLIC_DIR/BUILD-INFO.txt"
