```
███╗   ███╗██████╗ ███████╗    ██╗  ██╗ █████╗ ██████╗ ███████╗
████╗ ████║██╔══██╗██╔════╝    ██║ ██╔╝██╔══██╗██╔══██╗██╔════╝
██╔████╔██║██║  ██║█████╗█████╗█████╔╝ ███████║██████╔╝█████╗  
██║╚██╔╝██║██║  ██║██╔══╝╚════╝██╔═██╗ ██╔══██║██╔═══╝ ██╔══╝  
██║ ╚═╝ ██║██████╔╝███████╗    ██║  ██╗██║  ██║██║     ███████╗
╚═╝     ╚═╝╚═════╝ ╚══════╝    ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝     ╚══════╝
```

# mde-kape

**Forensic Artifact Collector via MDE Live Response**

A self-contained PowerShell script that deploys [KAPE (Kroll Artifact Parser and Extractor)](https://www.kroll.com/en/services/cyber-risk/incident-response-litigation-support/kroll-artifact-parser-extractor-kape) to a remote Windows endpoint through **Microsoft Defender for Endpoint (MDE) Live Response**, collects triage artifacts, and returns a ready-to-retrieve zip — no external script dependencies.

---

## Overview

`mde-kape` automates the full KAPE triage lifecycle over MDE Live Response:

1. Uploads KAPE to the target via the Live Response library
2. Extracts and runs KAPE with the **KapeTriage** compound target against `C:\`
3. Zips the collected artifacts
4. Cleans up and prints the `getfile` retrieval command

---

## Prerequisites

- Microsoft Defender for Endpoint tenant with **Live Response** enabled
- KAPE license and binary — obtain from [Kroll](https://www.kroll.com/en/services/cyber-risk/incident-response-litigation-support/kroll-artifact-parser-extractor-kape)
- KAPE packaged as **`kape.zip`** (see note below — the repo ships `kape.7z`)
- PowerShell 5.1+ on the target endpoint

---

## Setup

### 1. Prepare kape.zip

> **Note:** The repository ships `kape.7z`. The script expects `kape.zip`. Convert before uploading:
> ```powershell
> # Extract kape.7z with 7-Zip, then repack:
> Compress-Archive -Path .\kape\* -DestinationPath kape.zip
> ```

### 2. Configure the script

Open `kape-kape.ps1` and update the placeholders:

```powershell
$CimId       = 'INC-ID-XXX'   # Your incident / case ID
$SkipCleanup = $false          # Set $true to keep extracted files after collection
$TargetString = 'KapeTriage'   # KAPE compound target — change if needed
```

### 3. Upload to the MDE Live Response library

In the MDE portal, upload both files to the Live Response library:

```
putfile kape.zip
putfile kape-kape.ps1
```

---

## Usage

Connect to the target host via MDE Live Response, then run:

```
run kape-kape.ps1
```

When complete, the script prints the retrieval command:

```
getfile "C:\Windows\Temp\kape_<CIM-ID>_<COMPUTERNAME>_<timestamp>.zip"
```

---

## Workflow

| Step | Action |
|---|---|
| 1 | Verifies `kape.zip` exists in the MDE downloads directory |
| 2 | Kills any running KAPE process and removes leftover directories |
| 3 | Extracts `kape.zip` via `tar.exe`, falling back to `Expand-Archive` |
| 4 | Runs KAPE: `--tsource C:` `--target KapeTriage` `--gui false` |
| 5 | Tails the KAPE run log to show live progress |
| 6 | Zips the artifact output to `C:\Windows\Temp\` |
| 7 | Removes extraction and output directories (unless `$SkipCleanup = $true`) |
| 8 | Prints the `getfile` command for artifact retrieval |

---

## Output

Artifacts are delivered as a single zip:

```
C:\Windows\Temp\kape_<CIM-ID>_<COMPUTERNAME>_<timestamp>.zip
```

---

## Limitations

- The script expects `kape.zip`; the repo ships `kape.7z` — manual conversion required before upload
- Replace `INC-ID-XXX` with your actual incident ID before uploading to the library
- KAPE targets are fixed to `KapeTriage` by default; modify `$TargetString` for other targets
- Subject to MDE Live Response file size and session limits

---

## Disclaimer

This tool is intended for **authorized incident response and forensic investigations only**. Ensure you have proper authorization before deploying on any endpoint. KAPE is a third-party tool — refer to [Kroll's licensing terms](https://www.kroll.com) for usage rights.
