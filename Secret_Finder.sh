#!/usr/bin/env bash

# Terminal Colors
RED="\033[0;31m"
GREEN="\033[0;32m"
BLUE="\033[0;34m"
YELLOW="\033[1;33m"
CYAN="\033[0;36m"
RESET="\033[0m"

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

TARGET_DIR=""
OUT_DIR="scan_output"

# Argument parsing to make -dir mandatory and handle optional -out
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -dir) TARGET_DIR="$2"; shift 2 ;;
        -out) OUT_DIR="$2"; shift 2 ;;
        -h|--help)
            print_banner
            echo -e "Usage: $0 -dir <directory_with_js_files> [-out <output_base_dir>]"
            exit 0
            ;;
        *)
            echo -e "${RED}[-] Unknown parameter: $1${RESET}"
            exit 1
            ;;
    esac
done

# Enforce mandatory -dir flag
if [[ -z "$TARGET_DIR" ]]; then
    print_banner
    echo -e "${RED}[-] Error: The -dir flag is mandatory.${RESET}"
    echo -e "${RED}Usage: $0 -dir <directory_with_js_files> [-out <output_base_dir>]${RESET}"
    exit 1
fi

# Output files
TRUFFLE_OUT="$OUT_DIR/trufflehog_secrets.json"
XNL_ENDPOINTS="$OUT_DIR/xnlinkfinder_endpoints.txt"
XNL_PARAMS="$OUT_DIR/xnlinkfinder_params.txt"
VULN_OUT="$OUT_DIR/js_vuln_report.json"

mkdir -p "$OUT_DIR"
print_banner

# 1. TruffleHog
echo -e "${BLUE}[*] Running TruffleHog secret scan...${RESET}"
if command -v trufflehog &> /dev/null; then
    trufflehog filesystem "$TARGET_DIR" --no-update --only-verified --json > "$TRUFFLE_OUT" 2>/dev/null
    echo -e "${GREEN}[+] TruffleHog secrets saved to: $TRUFFLE_OUT${RESET}"
else
    echo -e "${RED}[-] trufflehog not found!${RESET}"
fi

# 2. xnLinkFinder
echo -e "\n${BLUE}[*] Running xnLinkFinder...${RESET}"
if command -v xnLinkFinder &> /dev/null; then
    xnLinkFinder -i "$TARGET_DIR" -o "$XNL_ENDPOINTS" -op "$XNL_PARAMS" -ow >/dev/null 2>&1
    echo -e "${GREEN}[+] Endpoints saved to: $XNL_ENDPOINTS${RESET}"
    echo -e "${GREEN}[+] Parameters saved to: $XNL_PARAMS${RESET}"
else
    echo -e "${RED}[-] xnLinkFinder not found!${RESET}"
fi

# 3. Expanded JS Analyzer (XSS, Prototype Pollution, DOM Clobbering & Node.js RCE)
echo -e "\n${BLUE}[*] Running high-speed ripgrep scan on '$TARGET_DIR'...${RESET}"
echo -e "${YELLOW}[!] Parsing results into JSON format, please wait...${RESET}"

# Added location.pathname/href and dynamic global window/document property access (DOM Clobbering vectors)
export SOURCES="location\.hash|location\.search|location\.pathname|location\.href|document\.referrer|window\.name|URLSearchParams|postMessage|window\.\[|document\.\["

# Added Node.js child_process methods, constructor.prototype, and dangerous URI assignments
export SINKS="innerHTML|outerHTML|document\.write|eval\(|setTimeout\(|setInterval\(|Object\.assign|__proto__|constructor\.prototype|exec\(|execSync\(|spawn\(|spawnSync\(|fork\(|execFile\(|\.href\s*=|location\s*="

export TARGET_DIR
export OUTPUT_FILE="$VULN_OUT"

python3 - << 'EOF'
import os
import subprocess
import json

sources = os.environ["SOURCES"]
sinks = os.environ["SINKS"]
target_dir = os.environ["TARGET_DIR"]
out_file = os.environ["OUTPUT_FILE"]

# Find files containing sources
find_cmd = f"rg -i -l '{sources}' '{target_dir}' | xargs -r rg -i -l '{sinks}'"
try:
    vuln_files_raw = subprocess.check_output(find_cmd, shell=True, text=True).strip()
except subprocess.CalledProcessError:
    vuln_files_raw = ""

results = []

if vuln_files_raw:
    for file_path in vuln_files_raw.split('\n'):
        if not file_path.strip(): continue
        
        # Extract matched lines (with -M 150 constraint)
        try:
            src_lines = subprocess.check_output(["rg", "-i", "-n", "-M", "150", sources, file_path], text=True).strip().split('\n')
        except subprocess.CalledProcessError:
            src_lines = []
            
        try:
            sink_lines = subprocess.check_output(["rg", "-i", "-n", "-M", "150", sinks, file_path], text=True).strip().split('\n')
        except subprocess.CalledProcessError:
            sink_lines = []
            
        results.append({
            "file": file_path,
            "sources_found": src_lines,
            "sinks_found": sink_lines
        })

# Write output to JSON
with open(out_file, "w") as f:
    json.dump(results, f, indent=4)

if results:
    print(f"\n\033[0;32m[+] JS Analyzer Scan Complete! {len(results)} vulnerable files found.\033[0m")
else:
    print(f"\n\033[0;32m[✔] No vulnerable logic found.\033[0m")

print(f"\033[0;32m[+] Clean JSON report saved to: {out_file}\033[0m")
EOF
