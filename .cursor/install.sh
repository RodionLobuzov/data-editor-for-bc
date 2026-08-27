#!/usr/bin/env bash
#
# Idempotent bootstrap for the Data Editor Tool Cloud Agent environment.
#
# Prepares everything needed to compile the AL apps on Linux:
#   1. Ensures the .NET SDK and the AL development tools are available.
#   2. Downloads the Business Central symbol packages (application + platform +
#      test framework) matching the app's target version and extracts the symbol
#      .app files into <repo>/.alpackages.
#   3. Works around a filename-casing issue in app.json on case-sensitive Linux.
#   4. Runs a verifying compile of both the app and the test app.
#
# Re-running is cheap: heavy steps are skipped when their outputs already exist.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# ----------------------------------------------------------------------------
# 0. Tooling on PATH.
# ----------------------------------------------------------------------------
export DOTNET_ROOT="${DOTNET_ROOT:-$HOME/.dotnet}"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export PATH="$DOTNET_ROOT:$DOTNET_ROOT/tools:$HOME/.dotnet:$HOME/.dotnet/tools:$PATH"

# ----------------------------------------------------------------------------
# 0.5 OS prerequisites (curl, unzip, and .NET's ICU dependency).
# ----------------------------------------------------------------------------
missing=()
command -v curl >/dev/null 2>&1 || missing+=(curl)
command -v unzip >/dev/null 2>&1 || missing+=(unzip)
if ! ldconfig -p 2>/dev/null | grep -q libicu; then missing+=(libicu-dev); fi
if [ "${#missing[@]}" -gt 0 ]; then
    echo ">>> Installing OS prerequisites: ${missing[*]}"
    if command -v sudo >/dev/null 2>&1; then SUDO=sudo; else SUDO=; fi
    $SUDO apt-get update -y
    $SUDO apt-get install -y --no-install-recommends ca-certificates "${missing[@]}"
fi

# ----------------------------------------------------------------------------
# 1. .NET 8 SDK (only if the image did not already provide it).
# ----------------------------------------------------------------------------
if ! command -v dotnet >/dev/null 2>&1 || ! dotnet --list-sdks 2>/dev/null | grep -q '^8\.'; then
    echo ">>> Installing .NET 8 SDK into \$HOME/.dotnet"
    export DOTNET_ROOT="$HOME/.dotnet"
    export PATH="$DOTNET_ROOT:$DOTNET_ROOT/tools:$PATH"
    curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
    bash /tmp/dotnet-install.sh --channel 8.0 --install-dir "$DOTNET_ROOT"
    rm -f /tmp/dotnet-install.sh
fi

# ----------------------------------------------------------------------------
# 2. AL development tools (the `al` CLI wrapping `alc`).
# ----------------------------------------------------------------------------
if ! command -v al >/dev/null 2>&1; then
    echo ">>> Installing Microsoft AL development tools"
    dotnet tool install --global Microsoft.Dynamics.BusinessCentral.Development.Tools
    export PATH="$HOME/.dotnet/tools:$PATH"
fi

# ----------------------------------------------------------------------------
# 3. Business Central symbols.
#    The app targets platform/application 25.0 (runtime 14.0). We pin a known
#    25.0 sandbox artifact and extract just the symbol .app files we need.
# ----------------------------------------------------------------------------
ARTIFACT_VERSION="25.0.23364.48438"
ART_BASE="https://bcartifacts-exdbf9fwegejdqak.b02.azurefd.net/sandbox/${ARTIFACT_VERSION}"
SYM_DIR="$REPO_ROOT/.alpackages"
CACHE_DIR="$HOME/.cache/bcartifacts/${ARTIFACT_VERSION}"
mkdir -p "$SYM_DIR" "$CACHE_DIR"

# Application + test-framework symbols live in the country (us) artifact;
# the platform "System" symbols live in the platform artifact.
US_APPS=(
    "System Application"
    "Base Application"
    "Application"
    "Business Foundation"
    "Library Assert"
    "Any"
    "System Application Test Library"
    "Tests-TestLibraries"
    "Library Variable Storage"
)

need_symbols=0
[ -f "$SYM_DIR/Microsoft_System_${ARTIFACT_VERSION}.app" ] || need_symbols=1
for name in "${US_APPS[@]}"; do
    [ -f "$SYM_DIR/Microsoft_${name}_${ARTIFACT_VERSION}.app" ] || need_symbols=1
done

if [ "$need_symbols" = "1" ]; then
    echo ">>> Fetching Business Central ${ARTIFACT_VERSION} symbols"
    if [ ! -f "$CACHE_DIR/us.zip" ]; then
        echo "    downloading country (us) artifact..."
        curl -fsSL -o "$CACHE_DIR/us.zip" "$ART_BASE/us"
    fi
    if [ ! -f "$CACHE_DIR/platform.zip" ]; then
        echo "    downloading platform artifact..."
        curl -fsSL -o "$CACHE_DIR/platform.zip" "$ART_BASE/platform"
    fi

    echo "    extracting System (platform) symbols..."
    unzip -j -o "$CACHE_DIR/platform.zip" \
        "ModernDev/program files/Microsoft Dynamics NAV/250/AL Development Environment/System.app" \
        -d "$SYM_DIR" >/dev/null
    mv -f "$SYM_DIR/System.app" "$SYM_DIR/Microsoft_System_${ARTIFACT_VERSION}.app"

    echo "    extracting application & test-framework symbols..."
    for name in "${US_APPS[@]}"; do
        unzip -j -o "$CACHE_DIR/us.zip" \
            "Applications.US/Microsoft_${name}_${ARTIFACT_VERSION}.app" \
            -d "$SYM_DIR" >/dev/null
    done
fi

# ----------------------------------------------------------------------------
# 4. Verifying build.
# ----------------------------------------------------------------------------
echo ">>> Verifying the environment by compiling the apps"
bash "$REPO_ROOT/.cursor/build.sh"

echo ""
echo "Environment ready. Rebuild anytime with: .cursor/build.sh"
