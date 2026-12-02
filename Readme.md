# JavaScript Reconnaissance & Analysis Toolkit.

## 🎯 Purpose of the Toolkit
Modern web applications are built heavily on client-side JavaScript. This means that API routes, hidden parameters, and sometimes even hardcoded secrets (API keys, AWS credentials) are exposed directly to the user if you know how to look for them.

This repository is a **Complete 4-Step JavaScript Pipeline** designed for Bug Bounty Hunters and Pentesters. It automates the entire process: from crawling for JS files, downloading them concurrently, deobfuscating unreadable code, and finally scanning them for secrets and DOM-based vulnerabilities.

---

## 🛠️ The 4-Step Workflow

### 1️⃣ `JsExtractor.py` (The Endpoint Crawler)
**What it does:** A powerful Python wrapper around **Katana** that actively crawls a list of target URLs to find hidden endpoints and JavaScript files.
**Added  Feature:** Katana is incredibly noisy. This script automatically parses the massive raw output, extracts **only** the high-value targets (`.js`, `.php`, `.json`), saves them into neat categorized lists, and **auto-cleans (deletes)** the messy raw Katana file. It also supports 3 different ways of passing authentication cookies.

**Usage:**
```bash
./JsExtractor.py -l live_subdomains.txt -cN my_cookies.txt
```

### 2️⃣ `Downloader.sh` (The Concurrent Fetcher)
**What it does:** Takes the `js_urls` FILE  and downloads the physical files to your local machine so you can read the source code.
**Added Feature:** It uses massive concurrency (`xargs -P`) to download dozens of files simultaneously instead of a slow loop. It auto-sorts files into folders (e.g., `Js_files/`) and automatically runs **Retire.js** to scan for outdated, vulnerable JavaScript libraries the second the download finishes.

**Usage:**
```bash
./Downloader.sh -t 20 js_urls.txt
```

### 3️⃣ `De-Obsfucater.sh` (The Code Unpacker)
**What it does:** Developers often minify or obfuscate their JavaScript to make it unreadable. This script targets a directory of JS files and attempts to reverse the obfuscation using `webcrack`.
**Added Feature:** It operates **in-place, recursively, and concurrently**. You just point it at the `Js_files/` directory, and it will spawn multiple threads to deobfuscate every single file at blinding speed, replacing the unreadable file with a beautiful, indented, human-readable version.

**Usage:**
```bash
./De-Obsfucater.sh -d Js_files/ -t 20
```

### 4️⃣ `Secret_Finder.sh` (The Vulnerability Scanner)
**What it does:** The final step. It scans your freshly downloaded, deobfuscated JavaScript files for hardcoded secrets, hidden API endpoints, and dangerous DOM sinks.
**Added Unique Feature:** It acts as a wrapper for three powerful tools at once:
1.  **TruffleHog:** Scans for verified API keys and secrets.
2.  **xnLinkFinder:** Extracts hidden endpoints and parameters from the JS code.
3.  **Custom RipGrep Analyzer:** A lightning-fast custom Python/RipGrep engine that searches the code for dangerous DOM Sources and Sinks (e.g., `innerHTML`, `eval()`, `postMessage`) and outputs a clean JSON report highlighting potential DOM XSS or Prototype Pollution vectors!

**Usage:**
```bash
./Secret_Finder.sh -dir Js_files/ -out scan_results/
```

---

## ⚙️ Complete Installation Guide

To run the full pipeline seamlessly, you need to install the core tools that these scripts wrap.

**1. Install Go Tools (Katana)**
```bash
go install github.com/projectdiscovery/katana/cmd/katana@latest
```

**2. Install Node.js Tools (Retire.js & Webcrack)**
```bash
sudo apt update && sudo apt install npm -y
sudo npm install -g retire
sudo npm install -g webcrack
```

**3. Install Python Tools (xnLinkFinder)**
```bash
pip3 install xnLinkFinder
```

**4. Install System Utilities (RipGrep & TruffleHog)**
```bash
# Install RipGrep (Required for Secret_Finder.sh)
sudo apt install ripgrep -y

# Install TruffleHog
curl -sSfL https://raw.githubusercontent.com/trufflesecurity/trufflehog/main/scripts/install.sh | sh -s -- -b /usr/local/bin
```

**5. Make all scripts executable**
Navigate to the directory and run:
```bash
chmod +x *.sh *.py
```

You are now ready to hunt!
