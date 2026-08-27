#!/usr/bin/env bash
#
# Compile the Data Editor Tool app and its test app with the AL compiler.
#
# Assumes symbols are already present in <repo>/.alpackages (see install.sh).
# Safe to run repeatedly; it is the canonical "build" command for this repo in a
# Cloud Agent. Outputs the packaged .app files to <repo>/.output.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# Make dotnet / al available whether or not they are already on PATH.
export DOTNET_ROOT="${DOTNET_ROOT:-/usr/share/dotnet}"
[ -d "$HOME/.dotnet" ] && DOTNET_ROOT="$HOME/.dotnet"
export PATH="$DOTNET_ROOT:$DOTNET_ROOT/tools:/usr/local/dotnet-tools:$HOME/.dotnet/tools:$PATH"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1

SYM_DIR="$REPO_ROOT/.alpackages"
OUT_DIR="$REPO_ROOT/.output"
mkdir -p "$OUT_DIR"

if [ ! -d "$SYM_DIR" ] || [ -z "$(ls -A "$SYM_DIR" 2>/dev/null)" ]; then
    echo "Symbols not found in $SYM_DIR. Run .cursor/install.sh first." >&2
    exit 1
fi

# Locate the analyzer DLLs shipped with the AL tools so the project ruleset is
# enforced (CodeCop + UICop + PerTenantExtensionCop, matching an AL-Go PTE build).
AL_CMD="$(command -v al || true)"
ANALYZER_DLL="$(find /usr/local/dotnet-tools "$HOME/.dotnet/tools" -name 'Microsoft.Dynamics.Nav.CodeCop.dll' 2>/dev/null | head -1 || true)"
ANALYZER_ARGS=()
if [ -n "$ANALYZER_DLL" ]; then
    ANALYZER_DIR="$(dirname "$ANALYZER_DLL")"
    ANALYZER_ARGS=(
        "/analyzer:$ANALYZER_DIR/Microsoft.Dynamics.Nav.CodeCop.dll"
        "/analyzer:$ANALYZER_DIR/Microsoft.Dynamics.Nav.UICop.dll"
        "/analyzer:$ANALYZER_DIR/Microsoft.Dynamics.Nav.PerTenantExtensionCop.dll"
    )
fi

compile_project() {
    local project="$1" out_file="$2" ruleset_arg=()
    if [ -f "$project/.codeAnalysis/al.ruleset.json" ]; then
        ruleset_arg=("/ruleset:$project/.codeAnalysis/al.ruleset.json")
    fi
    echo ">>> Compiling $project -> $out_file"
    al compile -- \
        "/project:$project" \
        "/packagecachepath:$SYM_DIR" \
        "/out:$out_file" \
        "${ruleset_arg[@]}" \
        "${ANALYZER_ARGS[@]}" \
        /errorsonlyinconsole
}

# 1) Main app. Its output is also copied into .alpackages so the test app (which
#    depends on it) can resolve it.
APP_OUT="$OUT_DIR/Volodymyr Dvernytskyi_Data Editor Tool.app"
compile_project "Source" "$APP_OUT"
cp -f "$APP_OUT" "$SYM_DIR/"

# 2) Test app.
compile_project "Test" "$OUT_DIR/Volodymyr Dvernytskyi_Data Editor Tool - Tests.app"

echo ""
echo "Build succeeded. Packaged apps:"
ls -lh "$OUT_DIR"/*.app
