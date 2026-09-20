#!/usr/bin/env bash

# Export color codes so they are available to the xargs subshells
export GREEN="\033[0;32m"
export BLUE="\033[0;34m"
export RED="\033[0;31m"
export CYAN="\033[0;36m"
export YELLOW="\033[1;33m"
export RESET="\033[0m"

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

# ---------------------------------------------------------
# The Worker Function (Runs in parallel)
# ---------------------------------------------------------
process_url() {
    local raw_line="$1"
    
    # Extract the actual URL
    local url=$(echo "$raw_line" | grep -o 'http.*')

    # Exit the function early if no URL was found
    if [ -z "$url" ]; then
        return
    fi

    # Extract extension from URL (ignoring query parameters like ?id=1)
    local clean_url=$(echo "$url" | cut -d? -f1)
    local ext TARGET_FOLDER safe_name no_protocol
    
    # Determine the file extension
    if [[ "$clean_url" == *.* ]]; then
        ext="${clean_url##*.}"
        # Capitalize first letter for the folder name (e.g., js -> Js_files)
        local ext_cap="$(tr '[:lower:]' '[:upper:]' <<< ${ext:0:1})${ext:1}"
        TARGET_FOLDER="${ext_cap}_files"
    else
        ext="unknown"
        TARGET_FOLDER="Misc_files"
    fi

    # Create directory safely (mkdir -p is thread-safe)
    mkdir -p "$TARGET_FOLDER"

    # 1. Remove 'http://' or 'https://' from the URL
    no_protocol="${url#*://}"
    
    # 2. Replace slashes, question marks, ampersands, and equals with underscores
    safe_name=$(echo "$no_protocol" | tr '/?=&' '_')
    
    # 3. Ensure the file ends with the correct extension
    if [[ "$safe_name" != *.$ext ]]; then
        safe_name="${safe_name}.${ext}"
    fi

    echo -e "⬇️  Fetching: $url"
    
    # Set up the wget command in an array
    local WGET_CMD=("wget" "-q" "--timeout=10" "--tries=1")
    
    if [ -n "$COOKIE_FILE" ]; then
        WGET_CMD+=("--load-cookies" "$COOKIE_FILE")
    fi
    
    WGET_CMD+=("-O" "$TARGET_FOLDER/$safe_name" "$url")
    
    # Execute the download
    "${WGET_CMD[@]}"
    
    # 4. Check if the file is greater than 0 bytes
    if [ -s "$TARGET_FOLDER/$safe_name" ]; then
        echo -e "   ${GREEN}✅ Success: Saved to $TARGET_FOLDER/$safe_name${RESET}"
    else
        # Remove the file if it's 0 bytes or if wget failed/timed out
        rm -f "$TARGET_FOLDER/$safe_name"
        echo -e "   ${RED}⚠️ Removed: 0-byte, invalid link, or connection timed out.${RESET}"
    fi
}
# Export the function so xargs can use it in parallel subshells
export -f process_url

# ---------------------------------------------------------
# Main Script Logic
# ---------------------------------------------------------
export COOKIE_FILE=""
THREADS=10
URL_FILES=()

# Parse arguments
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -c) export COOKIE_FILE="$2"; shift 2 ;;
        -t) THREADS="$2"; shift 2 ;;
        -h|--help)
            echo "Usage: $0 [-c cookies_netscape.txt] [-t threads] <urls_file1.txt> [<urls_file2.txt> ...]"
            echo "  -c   Netscape formatted cookie file"
            echo "  -t   Number of concurrent downloads (Default: 10)"
            exit 0
            ;;
        -*)
            echo -e "${RED} Unknown parameter passed: $1${RESET}"
            exit 1
            ;;
        *)
            # Collect all non-flag arguments as input files
            URL_FILES+=("$1")
            shift
            ;;
    esac
done

print_banner

# Exit if no URL files were provided
if [ ${#URL_FILES[@]} -eq 0 ]; then
    echo -e "${RED}❌ Error: No input URL files provided!${RESET}"
    echo "Usage: $0 [-c cookies_netscape.txt] [-t threads] <urls_file1.txt> ..."
    exit 1
fi

# ---------------------------------------------------------
# PRE-FLIGHT CHECKS (Abort if files are missing)
# ---------------------------------------------------------
for URL_FILE in "${URL_FILES[@]}"; do
    if [ ! -f "$URL_FILE" ]; then
        echo -e "${RED}[-] Error: Target URL file '$URL_FILE'.${RESET}"
        exit 1
    fi
done

if [ -n "$COOKIE_FILE" ]; then
    if [ ! -f "$COOKIE_FILE" ]; then
        echo -e "${RED}❌ Error: Netscape cookie file '$COOKIE_FILE' not found! Aborting.${RESET}"
        exit 1
    fi
    echo -e "${GREEN}[+] Using Netscape cookie file: $COOKIE_FILE${RESET}"
fi

# ---------------------------------------------------------
# EXECUTE DOWNLOADS
# ---------------------------------------------------------
echo -e "${BLUE}🚀 Starting concurrent downloads ($THREADS threads) with a 10-second timeout...${RESET}"

for URL_FILE in "${URL_FILES[@]}"; do
    echo -e "${CYAN}[*] Processing file: $URL_FILE${RESET}"

    # Use xargs to process the lines concurrently
    grep -o 'http.*' "$URL_FILE" | xargs -P "$THREADS" -I {} bash -c 'process_url "$@"' _ "{}"
done

echo -e "${GREEN}🎉 All valid files downloaded and categorized successfully!${RESET}"

# ---------------------------------------------------------
# Retire.js Vulnerability Scanning
# ---------------------------------------------------------
if [ -d "Js_files" ] && [ "$(ls -A Js_files 2>/dev/null)" ]; then
    echo -e "\n${BLUE}🔍 Initiating Retire.js vulnerability scan on downloaded JavaScript files...${RESET}"
    
    if command -v retire >/dev/null 2>&1; then
        REPORT_FILE="RetireJS_Vulnerability_Report.txt"
        echo -e "${CYAN}[*] Running Retire.js (this might take a moment depending on file count)...${RESET}"
        
        # Change into Js_files, explicitly target raw JS files with --jspath, and safely output to text
        # '|| true' prevents the script from crashing if Retire.js exits with code 13 (vulnerabilities found)
        (cd Js_files && retire --jspath . --outputformat text --outputpath "../$REPORT_FILE") || true
        
        # Check if the report file was actually created and is not empty
        if [ -s "$REPORT_FILE" ]; then
            echo -e "${GREEN}✅ Retire.js scan complete! Vulnerabilities detected!${RESET}"
            echo -e "${GREEN}📂 Report saved to: $REPORT_FILE${RESET}"
        else
            echo -e "${YELLOW}✅ Retire.js scan complete, but no known vulnerabilities were found in these files.${RESET}"
            rm -f "$REPORT_FILE" # Clean up empty report
        fi
    else
        echo -e "${YELLOW}⚠️ 'retire' command not found.${RESET}"
        echo -e "${YELLOW}💡 Please install Retire.js using 'npm install -g retire' to enable automatic vulnerability scanning.${RESET}"
    fi
else
    echo -e "\n${YELLOW}⚠️ No JavaScript files were successfully downloaded, skipping Retire.js scan.${RESET}"
fi
