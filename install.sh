#!/usr/bin/env bash
# Enable, disable, or uninstall agy-statusline in ~/.gemini/antigravity-cli/settings.json.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/statusline.sh"
SETTINGS_FILE="${HOME}/.gemini/antigravity-cli/settings.json"

case "$SCRIPT_PATH" in
  "$HOME"/*) CMD_PATH="~/${SCRIPT_PATH#"$HOME"/}" ;;
  *)         CMD_PATH="$SCRIPT_PATH" ;;
esac

case "$CMD_PATH" in
  *" "*) CMD_VALUE="'${SCRIPT_PATH//\'/\'\\\'\'}'" ;;
  *)     CMD_VALUE="$CMD_PATH" ;;
esac

if ! command -v jq >/dev/null 2>&1; then
  echo "Error: jq is required. Install with: brew install jq" >&2
  exit 1
fi

chmod +x "$SCRIPT_PATH"

ACTION="enable"
STACK="false"
for arg in "$@"; do
  case "$arg" in
    --disable)   ACTION="disable" ;;
    --uninstall) ACTION="uninstall" ;;
    --stack)     STACK="true" ;;
    -h|--help)
      cat <<EOF
Usage: $(basename "$0") [--stack | --disable | --uninstall]

  (default)    Enable agy-statusline in ${SETTINGS_FILE}
  --stack      Show custom statusline below agy's built-in statusline
  --disable    Keep config in settings.json but disable custom statusline
  --uninstall  Remove statusLine config and revert to agy default
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$(dirname "$SETTINGS_FILE")"
if [ ! -f "$SETTINGS_FILE" ]; then
  printf '{}\n' > "$SETTINGS_FILE"
  chmod 600 "$SETTINGS_FILE"
fi

TMP_FILE="${SETTINGS_FILE}.tmp.$$"
trap 'rm -f "$TMP_FILE"' EXIT

case "$ACTION" in
  enable)
    if [ "$STACK" = "true" ]; then
      jq --arg cmd "$CMD_VALUE" \
        '.statusLine = {"type": "command", "command": $cmd, "enabled": true, "stack_with_default": true}' \
        "$SETTINGS_FILE" > "$TMP_FILE"
    else
      jq --arg cmd "$CMD_VALUE" \
        '.statusLine = {"type": "command", "command": $cmd, "enabled": true}' \
        "$SETTINGS_FILE" > "$TMP_FILE"
    fi
    ;;
  disable)
    jq '.statusLine.enabled = false' "$SETTINGS_FILE" > "$TMP_FILE"
    ;;
  uninstall)
    jq 'del(.statusLine)' "$SETTINGS_FILE" > "$TMP_FILE"
    ;;
esac

chmod 600 "$TMP_FILE"
mv "$TMP_FILE" "$SETTINGS_FILE"
trap - EXIT

echo "Updated ${SETTINGS_FILE} (${ACTION}):"
jq '.statusLine // "(removed — using built-in default)"' "$SETTINGS_FILE"
