#!/usr/bin/env python3
import os
import sys
import subprocess
import shutil
import argparse
import re

# Color codes for terminal output
GREEN = "\033[0;32m"
BLUE = "\033[0;34m"
RED = "\033[0;31m"
CYAN = "\033[0;36m"
YELLOW = "\033[1;33m"
RESET = "\033[0m"

def print_banner():
    banner = rf"""{CYAN}
           Tool By
         ____ ___ _  _ _  _    _    ____
        |  _ \_ _| |/ / |/ /  / \  |  _ \
        | |_) | || ' /| ' /  / _ \ | |_) |
        |  __/| || . \| . \ / ___ \|  __/
        |_|  |___|_|\_\_|\_/_/   \_\_|
{RESET}"""
    print(banner)

def check_katana():
    """Checks if Katana is installed and available in the system PATH."""
    if not shutil.which("katana"):
        print(f"{RED}[-] Error: 'katana' is not installed or not in your PATH.{RESET}")
        sys.exit(1)

def parse_netscape_cookie(file_path):
    """Parses a Netscape format cookie file and converts it to a standard cookie string."""
    if not os.path.isfile(file_path):
        print(f"{RED}[-] Error: Netscape cookie file '{file_path}' not found.{RESET}")
        sys.exit(1)

    cookies = []
    with open(file_path, "r", encoding="utf-8") as f:
        for line in f:
            if not line.strip() or line.startswith("#"):
                continue

            parts = line.strip().split("\t")
            if len(parts) >= 7:
                name = parts[5]
                value = parts[6]
                cookies.append(f"{name}={value}")

    cookie_str = "; ".join(cookies)
    print(f"{GREEN}[+] Successfully parsed {len(cookies)} cookies from Netscape file.{RESET}")
    return cookie_str

def parse_normal_cookie(file_path):
    """Reads a normal text file containing a raw cookie string."""
    if not os.path.isfile(file_path):
        print(f"{RED}[-] Error: Normal cookie file '{file_path}' not found.{RESET}")
        sys.exit(1)

    with open(file_path, "r", encoding="utf-8") as f:
        content = f.read().strip()
        content = content.replace('\n', '; ').replace('\r', '')
        content = re.sub(r';\s*;', ';', content)

    print(f"{GREEN}[+] Successfully loaded normal cookie file.{RESET}")
    return content

def run_katana(target_list, output_file, cookie_str):
    """Runs the Katana web crawler command."""
    print(f"{BLUE}[*] Starting Katana enumeration on: {target_list}{RESET}")

    cmd = [
        "katana",
        "-silent",
        "-list", target_list,
        "-c", "50",
        "-rl", "100",
        "-o", output_file
    ]

    if cookie_str:
        print(f"{GREEN}[+] Injecting Cookies into Katana headers.{RESET}")
        cmd.extend(["-H", f"Cookie: {cookie_str}"])
    else:
        print(f"{YELLOW}[!] No cookies provided. Running Katana without authentication.{RESET}")

    try:
        subprocess.run(cmd, check=True)
        print(f"{GREEN}[+] Katana scan complete! Raw endpoints saved to: {output_file}{RESET}")
    except KeyboardInterrupt:
        print(f"\n{YELLOW}[!] Scan interrupted by user (Ctrl+C). Saving partial results...{RESET}")
    except subprocess.CalledProcessError as e:
        print(f"\n{RED}[-] Katana exited with an error: {e}{RESET}")
        print(f"{YELLOW}[!] Attempting to salvage gathered partial results...{RESET}")

def filter_endpoints(input_file, php_out, js_out, json_out):
    """Parses the Katana output and extracts specific extensions using regex."""
    if not os.path.isfile(input_file):
        print(f"{RED}[-] Error: Raw endpoints file '{input_file}' not found or is empty. Cannot filter.{RESET}")
        return

    print(f"{BLUE}[*] Filtering endpoints for PHP, JS, and JSON extensions...{RESET}")

    php_urls = set()
    js_urls = set()
    json_urls = set()

    php_regex = re.compile(r'\.php([?#].*)?$', re.IGNORECASE)
    js_regex = re.compile(r'\.js([?#].*)?$', re.IGNORECASE)
    json_regex = re.compile(r'\.json([?#].*)?$', re.IGNORECASE)

    with open(input_file, 'r', encoding='utf-8') as f:
        for line in f:
            url = line.strip()
            if not url:
                continue

            if php_regex.search(url):
                php_urls.add(url)
            elif js_regex.search(url):
                js_urls.add(url)
            elif json_regex.search(url):
                json_urls.add(url)

    def save_file(urls_set, filename, label):
        if urls_set:
            sorted_urls = sorted(urls_set)
            with open(filename, 'w', encoding='utf-8') as out_f:
                for u in sorted_urls:
                    out_f.write(u + "\n")
            print(f"{GREEN}[+] Extracted {len(sorted_urls)} {label} URLs -> {filename}{RESET}")
        else:
            print(f"{YELLOW}[!] No {label} URLs found.{RESET}")

    save_file(php_urls, php_out, "PHP")
    save_file(js_urls, js_out, "JS")
    save_file(json_urls, json_out, "JSON")

def cleanup_raw_file(file_path):
    """Deletes the temporary raw endpoints file."""
    if os.path.isfile(file_path):
        try:
            os.remove(file_path)
        except OSError as e:
            print(f"{RED}[-] Failed to remove temporary file '{file_path}': {e}{RESET}")

def main():
    print_banner()

    parser = argparse.ArgumentParser(description="Automate Katana crawling and filter endpoints by extensions.")

    parser.add_argument("-l", "--list", required=True, help="File containing target URLs (e.g., live_urls.txt)")

    cookie_group = parser.add_mutually_exclusive_group()
    cookie_group.add_argument("-c", "--cookie", help="Raw Cookie string directly in the terminal")
    cookie_group.add_argument("-cN", "--cookie-netscape", help="Path to a Netscape format cookie file")
    cookie_group.add_argument("-cF", "--cookie-file", help="Path to a normal raw text cookie file")

    parser.add_argument("-o", "--out", default="all_endpoints.txt", help="Katana raw output file (Default: all_endpoints.txt)")
    parser.add_argument("-oP", default="php_urls.txt", help="Output file for PHP URLs (Default: php_urls.txt)")
    parser.add_argument("-oJ", default="js_urls.txt", help="Output file for JS URLs (Default: js_urls.txt)")
    parser.add_argument("-oJson", default="json_urls.txt", help="Output file for JSON URLs (Default: json_urls.txt)")

    args = parser.parse_args()

    check_katana()

    if not os.path.isfile(args.list):
        print(f"{RED}[-] Error: Target list file '{args.list}' not found!{RESET}")
        sys.exit(1)

    final_cookie_str = ""
    if args.cookie:
        final_cookie_str = args.cookie
    elif args.cookie_netscape:
        final_cookie_str = parse_netscape_cookie(args.cookie_netscape)
    elif args.cookie_file:
        final_cookie_str = parse_normal_cookie(args.cookie_file)

    try:
        # Step 1: Run Katana
        run_katana(args.list, args.out, final_cookie_str)

        # Step 2: Filter the output
        filter_endpoints(args.out, args.oP, args.oJ, args.oJson)
    finally:
        # Step 3: Remove raw file regardless of success or Ctrl+C
        cleanup_raw_file(args.out)

    print(f"{CYAN}[*] All tasks completed successfully!{RESET}")

if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print(f"\n{RED}[-] Script aborted globally by user.{RESET}")
        sys.exit(1)
