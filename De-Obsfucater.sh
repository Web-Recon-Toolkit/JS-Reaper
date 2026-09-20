#!/usr/bin/env bash
# ─────────────────────────────────────────────
#  deobfuscate.sh — Deobfuscate all JS files
#  using webcrack, in place, recursively, with multithreading
# ─────────────────────────────────────────────

# ── Exporting variables so parallel threads can access them ──
export GREEN="\033[0;32m"
export RED="\033[0;31m"
export YELLOW="\033[0;33m"
export CYAN="\033[0;36m"
export RESET="\033[0m"

# ── Banner ────────────────────────────────────
print_banner() {
    echo -e "${CYAN}"
    cat << "EOF"
           Tool By
         ____ ___ _  _ _  _    _    ____
        |  _ \_ _| |/ / |/ /  / \  |  _ \
        | |_) | || ' /| ' /  / _ \ | |_) |
        |  __/| || . \| . \ / ___ \|  __/
        |_|  |___|_|\_\_|\_/_/   \_\_|
EOF
    echo -e "${RESET}"
}

# ── Help Menu ─────────────────────────────────
usage() {
  print_banner
  echo -e "${CYAN}  JS Deobfuscator using webcrack (Recursive & Multithreaded)${RESET}"
  echo ""
  echo -e "  ${CYAN}Usage:${RESET}"
  echo -e "    $0 -d <directory> [-t threads]"
  echo -e "    $0 -h"
  echo ""
  echo -e "  ${CYAN}Arguments:${RESET}"
  echo -e "    -d, --dir      Path to folder containing .js files (Required)"
  echo -e "                   Note: This will recursively search all subfolders."
  echo -e "    -t, --threads  Number of concurrent workers (Default: 10)"
  echo ""
  echo -e "  ${CYAN}Examples:${RESET}"
  echo -e "    $0 -d ./my_js_files"
  echo -e "    $0 -d /tmp/target_js -t 20"
  echo ""
  exit 0
}

# ── Worker Function (Runs in parallel) ────────
process_file() {
  local f="$1"
  local LOG_DIR="$2"

  # Skip if not a regular file
  if [ ! -f "$f" ]; then
    echo -e "${YELLOW}[!] Skipping (not a file): $f${RESET}"
    echo "$f" >> "$LOG_DIR/skipped.log"
    return
  fi

  # Skip empty files
  if [ ! -s "$f" ]; then
    echo -e "${YELLOW}[!] Skipping (empty file): $f${RESET}"
    echo "$f" >> "$LOG_DIR/skipped.log"
    return
  fi

  local TMPFILE="${f}.tmp"
  local ERROR_MSG
  
  # Run webcrack, capture stderr separately
  ERROR_MSG=$(webcrack "$f" > "$TMPFILE" 2>&1)
  local EXIT_CODE=$?

  # webcrack exits 0 on success
  if [ $EXIT_CODE -ne 0 ]; then
    echo -e "${RED}[-] Failed: $f (exit $EXIT_CODE)${RESET}"
    echo "$f (exit $EXIT_CODE - $ERROR_MSG)" >> "$LOG_DIR/failed.log"
    rm -f "$TMPFILE"
    return
  fi

  # Check tmp file has content
  if [ ! -s "$TMPFILE" ]; then
    echo -e "${YELLOW}[!] webcrack produced empty output, keeping original: $f${RESET}"
    echo "$f (empty output)" >> "$LOG_DIR/failed.log"
    rm -f "$TMPFILE"
    return
  fi

  # Replace original with deobfuscated version
  mv "$TMPFILE" "$f"
  local SIZE=$(wc -c < "$f")
  echo -e "${GREEN}[✓] Done — $f (${SIZE} bytes)${RESET}"
  echo "$f" >> "$LOG_DIR/success.log"
}
# Export function so xargs subshells can use it
export -f process_file

# ── Argument Parsing ──────────────────────────
DIR=""
THREADS=10

while [[ "$#" -gt 0 ]]; do
    case $1 in
        -d|--dir) DIR="$2"; shift 2 ;;
        -t|--threads) THREADS="$2"; shift 2 ;;
        -h|--help) usage ;;
        *) echo -e "${RED}[-] Unknown parameter passed: $1${RESET}"; exit 1 ;;
    esac
done

# ── Checks ────────────────────────────────────

# Check if directory argument was provided
if [[ -z "$DIR" ]]; then
  print_banner
  echo -e "${RED}❌ Error: Target directory is mandatory! Please provide it using -d or --dir.${RESET}"
  echo -e "Use $0 -h for help.\n"
  exit 1
fi

if ! command -v webcrack &>/dev/null; then
  echo -e "${RED}[-] webcrack not found. Install it with:${RESET}"
  echo -e "    npm install -g webcrack"
  exit 1
fi

if [ ! -d "$DIR" ]; then
  echo -e "${RED}[-] Directory not found: $DIR${RESET}"
  exit 1
fi

# Count files recursively (safe against filenames with spaces)
TOTAL=$(find "$DIR" -type f -name "*.js" | wc -l | tr -d ' ')

if [ "$TOTAL" -eq 0 ]; then
  echo -e "${YELLOW}[!] No .js files found in: $DIR or its subfolders.${RESET}"
  exit 0
fi

# ── Execution ─────────────────────────────────
print_banner
echo -e "${CYAN}  JS Deobfuscator using webcrack${RESET}"
echo -e "  Directory : ${DIR} (Recursive)"
echo -e "  Files     : ${TOTAL}"
echo -e "  Threads   : ${THREADS}"
echo ""

# Create a temporary directory to safely aggregate multithreaded logs
TMP_LOG_DIR=$(mktemp -d -t deobfuscate_logs_XXXXXX)
touch "$TMP_LOG_DIR/success.log" "$TMP_LOG_DIR/failed.log" "$TMP_LOG_DIR/skipped.log"

# Find all JS files recursively and pass them securely to xargs running bash subshells
find "$DIR" -type f -name "*.js" -print0 | xargs -0 -P "$THREADS" -n 1 -I {} bash -c 'process_file "$1" "$2"' _ "{}" "$TMP_LOG_DIR"

# ── Summary Aggregation ───────────────────────
SUCCESS=$(wc -l < "$TMP_LOG_DIR/success.log" | tr -d ' ')
FAILED=$(wc -l < "$TMP_LOG_DIR/failed.log" | tr -d ' ')
SKIPPED=$(wc -l < "$TMP_LOG_DIR/skipped.log" | tr -d ' ')

echo ""
echo -e "─────────────────────────────────────────"
echo -e "  ${GREEN}Success : $SUCCESS${RESET}"
echo -e "  ${RED}Failed  : $FAILED${RESET}"
echo -e "  ${YELLOW}Skipped : $SKIPPED${RESET}"
echo -e "  Total   : $TOTAL"
echo -e "─────────────────────────────────────────"

# Print error details if any
if [ "$FAILED" -gt 0 ]; then
  echo ""
  echo -e "${RED}[!] Files that failed:${RESET}"
  while IFS= read -r e; do
    echo -e "    ${RED}• $e${RESET}"
  done < "$TMP_LOG_DIR/failed.log"
fi

echo ""

# Cleanup
rm -rf "$TMP_LOG_DIR"
