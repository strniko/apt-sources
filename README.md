# Music Assistant Community APT Repository

An unofficial, APT repository for the Linux `.deb` releases of [the Music Assistant Companion App](https://github.com/music-assistant/desktop-app).

> [!NOTE]
> **This project is not affiliated with, endorsed by, or supported by Music Assistant.**
> It republishes upstream `.deb` binaries without modifying them. The upstream project identifies its code as Apache-2.0; see its repository for the applicable licence and notices.

## How it works

A scheduled GitHub Actions workflow:

1. Queries the GitHub Releases API for the latest non-prerelease release.
2. Selects the upstream AMD64 and ARM64 Debian packages.
3. Requires the SHA-256 digest reported by GitHub's release API and verifies it.
4. Checks the Debian package structure, package version, and architecture.
5. Generates `Packages`, `Packages.gz`, and `Release` metadata.
6. Signs the repository metadata with this repository's dedicated OpenPGP key.
7. Deploys the static repository to GitHub Pages.

Only the latest stable package for each architecture is published. This is
sufficient for normal APT upgrades and avoids retaining every historical binary.
The workflow builds the published tree from scratch; no persistent runner
filesystem or local server is required.

## Installation

### Option 1: Quick installation (recommended)

The easiest way to add this repo to your sources is to run the following command:
```bash
curl -fsSL https://raw.githubusercontent.com/strniko/apt-sources/refs/heads/main/install.sh | bash
```

This script automatically configures the APT repository, installs its signing key, updates the package lists, and installs the Music Assistant Companion App.

### Option 2: Manual installation

If you prefer to configure the repository manually, follow these steps.

1. Download and install the repository signing key

```bash
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://strniko.github.io/apt-sources/public.key \
  -o /tmp/strniko-archive-key.asc

gpg --show-keys --with-fingerprint /tmp/strniko-archive-key.asc

sudo gpg --dearmor --yes \
  -o /etc/apt/keyrings/strniko-archive-keyring.gpg \
  /tmp/strniko-archive-key.asc

sudo chmod 0644 /etc/apt/keyrings/strniko-archive-keyring.gpg
rm /tmp/strniko-archive-key.asc
```

2. Configure the APT repository

Create `/etc/apt/sources.list.d/strniko.sources` with the following contents:

```text
Types: deb
URIs: https://strniko.github.io/apt-sources/
Suites: stable
Components: main
Architectures: amd64 arm64
Signed-By: /etc/apt/keyrings/strniko-archive-keyring.gpg
```

3. Update package lists and inspect the installation candidates for the Music Assistant Companion App

```bash
sudo apt update
apt-cache policy music-assistant
```

4. Install the Music Assistant Companion App

```bash
sudo apt install music-assistant
```

## Security model and limitations

- The GitHub Actions workflow verifies the asset SHA-256 digest supplied by
  GitHub's Releases API. This establishes consistency with GitHub's API
  response; it is not an independent upstream maintainer signature.
- APT verifies the signed repository metadata. The repository signing key
  authenticates this community repository, not the upstream developer.
- The package is not rebuilt or modified. Its maintainer scripts and declared
  dependencies are those supplied upstream.
- Only the latest stable package is retained for each architecture.
- GitHub Pages has published-site size and bandwidth limits. This repository
  is intentionally small, but usage should be monitored if adoption grows.
- The scheduled workflow runs daily. A newly published upstream release may
  therefore take up to roughly 24 hours to appear.

## Security and Warranty

> [!Warning]
> This repo is supposed to be viewed as a private project that just so happens to be able to be used by the general public.
> I do not guarantee that any of this is working or secure.
> Any part of this implementation may change or cease to exist at any point in time and possibly unannounced.
> I do not, have never and do not plan on providing any kind of warranty for this project.
> If you do use this, be aware, that you do so at your own risk.