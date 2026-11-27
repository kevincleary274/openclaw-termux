#!/bin/bash
#
# OpenClaw-Termux Pro - Termux installer (fork)
#
# Installs the FORK from its GitHub repo: clones the repo and installs
# the CLI from the local checkout. It never runs
# `npm install -g openclaw-termux` - that would install UPSTREAM.
#
# One-liner (after you publish the fork repo and set REPO_URL):
#   REPO_URL=https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro \
#     curl -fsSL https://raw.githubusercontent.com/YOUR-GITHUB-USER/openclaw-termux-pro/main/install-termux.sh | bash
#
# Or clone first, then run the script from the checkout:
#   git clone https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
#   cd openclaw-termux-pro
#   bash install-termux.sh
#
# The repo URL can be given as the first argument or the REPO_URL
# environment variable. The default below is a placeholder: replace
# YOUR-GITHUB-USER with your GitHub username (see docs/BUILD-GUIDE.md).
#

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DEFAULT_REPO_URL="https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro"
REPO_URL="${1:-${REPO_URL:-$DEFAULT_REPO_URL}}"
CHECKOUT_DIR="$HOME/openclaw-termux-pro"

echo -e "${BLUE}"
echo "╔═══════════════════════════════════════════╗"
echo "║     OpenClaw-Termux Pro Installer         ║"
echo "║     AI Gateway for Android (fork)         ║"
echo "╚═══════════════════════════════════════════╝"
echo -e "${NC}"

# The placeholder repo does not exist. Fail fast with instructions
# instead of dying later on a confusing git clone error.
if [[ "$REPO_URL" == *"YOUR-GITHUB-USER"* ]]; then
    echo -e "${RED}Set your fork repo URL first.${NC}"
    echo ""
    echo "This installer defaults to a placeholder because the fork repo"
    echo "does not exist yet. Publish the fork on GitHub (see"
    echo "docs/BUILD-GUIDE.md, 'Publish the fork on GitHub'), then run:"
    echo ""
    echo "  REPO_URL=https://github.com/<your-username>/openclaw-termux-pro \\"
    echo "    curl -fsSL https://raw.githubusercontent.com/<your-username>/openclaw-termux-pro/main/install-termux.sh | bash"
    echo ""
    echo "Or clone the repo and run the script from the checkout:"
    echo ""
    echo "  git clone https://github.com/<your-username>/openclaw-termux-pro.git"
    echo "  cd openclaw-termux-pro"
    echo "  bash install-termux.sh"
    echo ""
    exit 1
fi

# Check if running in Termux
if [ ! -d "/data/data/com.termux" ] && [ -z "$TERMUX_VERSION" ]; then
    echo -e "${YELLOW}Warning:${NC} Not running in Termux - some features may not work"
fi

# Update and install packages
echo -e "\n${BLUE}[1/3]${NC} Installing required packages..."
pkg update -y
pkg install -y nodejs-lts git proot-distro

echo -e "  ${GREEN}✓${NC} Node.js $(node --version)"
echo -e "  ${GREEN}✓${NC} npm $(npm --version)"
echo -e "  ${GREEN}✓${NC} git installed"
echo -e "  ${GREEN}✓${NC} proot-distro installed"

# Get the fork checkout: reuse this script's own directory when it is
# already a checkout (the git-clone path), otherwise clone the repo.
echo -e "\n${BLUE}[2/3]${NC} Getting the fork source..."
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$SCRIPT_DIR/package.json" ] && [ -f "$SCRIPT_DIR/bin/openclawx" ]; then
    CHECKOUT_DIR="$SCRIPT_DIR"
    echo "  Using this checkout: $CHECKOUT_DIR"
elif [ -d "$CHECKOUT_DIR/.git" ]; then
    echo "  Reusing existing checkout: $CHECKOUT_DIR"
    git -C "$CHECKOUT_DIR" pull --ff-only || echo -e "  ${YELLOW}Warning:${NC} git pull failed, using the existing checkout as-is"
elif [ -e "$CHECKOUT_DIR" ]; then
    echo -e "  ${RED}Error:${NC} $CHECKOUT_DIR exists but is not a git checkout."
    echo "  Move it aside and run this script again."
    exit 1
else
    git clone "$REPO_URL" "$CHECKOUT_DIR"
    echo "  Cloned into $CHECKOUT_DIR"
fi

# Install the CLI from the LOCAL checkout. Never `npm install -g
# openclaw-termux`: that package is upstream, not this fork.
echo -e "\n${BLUE}[3/3]${NC} Installing openclawx from the local checkout..."
if ! npm install -g "$CHECKOUT_DIR"; then
    echo -e "  ${YELLOW}Plain install failed, retrying with --force (platform check)...${NC}"
    npm install -g --force "$CHECKOUT_DIR"
fi
if ! command -v openclawx >/dev/null 2>&1; then
    echo -e "  ${RED}Error:${NC} openclawx is not on PATH after install."
    echo "  Check the npm output above, then re-run this script."
    exit 1
fi
FORK_VERSION=$(node -e "console.log(require('$CHECKOUT_DIR/package.json').version)" 2>/dev/null || echo "?")
echo -e "  ${GREEN}✓${NC} openclawx $FORK_VERSION installed from $CHECKOUT_DIR"

echo -e "\n${GREEN}═══════════════════════════════════════════${NC}"
echo -e "${GREEN}Installation complete!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "  1. Run setup:      openclawx setup"
echo "  2. Run onboarding: openclawx onboard"
echo "  3. Start gateway:  openclawx start"
echo ""
echo -e "Dashboard: ${BLUE}http://127.0.0.1:18789${NC} (default port; gateway.port can change it)"
echo ""
echo -e "${YELLOW}Tip:${NC} Disable battery optimization for Termux in Android settings"
echo -e "${YELLOW}Tip:${NC} Run ${BLUE}termux-setup-storage${NC} if the gateway needs /sdcard access"
echo ""
