# Requires -Version 7.0

# Refresh PATH from Windows so terminals inherit recent WinGet changes.
$env:Path = @(
	[Environment]::GetEnvironmentVariable('Path', 'Machine'),
	[Environment]::GetEnvironmentVariable('Path', 'User'),
	$env:Path
) -join ';'
$env:Path = ($env:Path -split ';' | Where-Object { $_ } | Select-Object -Unique) -join ';'

$profileTimer = [System.Diagnostics.Stopwatch]::StartNew()

# Starship Init (Cached execution)
$starshipCache = "$HOME\.starship-init-cache.ps1"
$starshipCmd = Get-Command starship -ErrorAction SilentlyContinue

if ($starshipCmd -and (
		-not (Test-Path $starshipCache) -or
		($starshipCmd.Source -and (Get-Item $starshipCmd.Source).LastWriteTime -gt (Get-Item $starshipCache -ErrorAction SilentlyContinue).LastWriteTime)
	)) {
	& starship init powershell --print-full-init | Out-File -FilePath $starshipCache -Encoding utf8
}

if (Test-Path $starshipCache) {
	try { . $starshipCache } catch {}
}

# Fast PSReadLine Setup
if (-not [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected) {
	Set-PSReadLineOption -PredictionSource History -PredictionViewStyle ListView -EditMode Windows
} else {
	Set-PSReadLineOption -PredictionSource None -EditMode Windows
}

# True Lazy Loading (Defers heavy module loading until shell is idle)
$null = Register-EngineEvent -SourceIdentifier 'PowerShell.OnIdle' -MaxTriggerCount 1 -Action {
	Import-Module -Name Terminal-Icons -Global -ErrorAction SilentlyContinue
	Import-Module -Name Microsoft.WinGet.CommandNotFound -Global -ErrorAction SilentlyContinue

	$scoopHook = & scoop-search --hook
	if ($scoopHook) {
		. ([scriptblock]::Create($scoopHook))
	}
}

# System & Power
function shutdown { param([Parameter(ValueFromRemainingArguments)]$Args) if ($Args) { shutdown.exe @Args } else { shutdown.exe /s /t 0 } }
function restart { param([Parameter(ValueFromRemainingArguments)]$Args) if ($Args) { shutdown.exe @Args } else { shutdown.exe /r /t 0 } }
function abort { shutdown.exe /a }
function df { Get-Volume }
function sysinfo { Get-ComputerInfo }
function uptime { Get-Uptime }
function flushdns { Clear-DnsClientCache; Write-Host "DNS cache flushed" }
function ipa { Invoke-RestMethod -Uri "https://api.ipify.org" }
function winutil {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]"Administrator")) {
        Start-Process pwsh.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"& { iwr -useb https://christitus.com/win | iex }`"" -Verb RunAs
        return
    }
    iwr -useb https://christitus.com/win | iex
}

# Shell & Profile
function ep { nano $PROFILE }
function nep { npp $PROFILE }
function ch {
    npp "$($env:APPDATA)\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt"
}
function source { . $PROFILE }
function admin {
    param([string]$cmd = "")
    $argList = "pwsh.exe -NoExit"
    if ($cmd -ne "") {
        $argList += " -Command $cmd"
    }
    Start-Process wt -Verb runAs -ArgumentList $argList
}
function which { param([string]$name) (Get-Command $name -ErrorAction SilentlyContinue).Source ?? (Get-Command $name -ErrorAction SilentlyContinue).Definition }
function export { param([string]$name, [string]$value) Set-Item -Path "env:$name" -Value $value -Force }

# Navigation
function idocs { Set-Location "$HOME\Documents\_Important Documents" }
function coding { Set-Location "$HOME\Documents\_Important Documents\coding" }
function docs { Set-Location "$HOME\Documents" }
function dtop { Set-Location "$HOME\Desktop" }

# File Operations
function ll { Get-ChildItem -Force }
function lh {
    Get-ChildItem -Force | Select-Object Name,
    @{
        Name       = "Size"
        Expression = {
            if (-not $_.PSIsContainer) {
                $size = [double]$_.Length
                switch ($size) {
                    { $_ -ge 1GB } { "{0:N2} GB" -f ($size / 1GB); break }
                    { $_ -ge 1MB } { "{0:N2} MB" -f ($size / 1MB); break }
                    { $_ -ge 1KB } { "{0:N2} KB" -f ($size / 1KB); break }
                    default { "$($_.Length) B" }
                }
            } else {
                ""  # Leave blank for directories
            }
        }
    },
    LastWriteTime | Format-Table -AutoSize
}
function open { param([string]$Dir = ".") Invoke-Item $Dir }
function touch { param([string[]]$Files) foreach ($file in $Files) { if (-not (Test-Path $file)) { [System.IO.File]::Create($file).Dispose(); Write-Host "Created: $file" } } }
function nf { param([string]$name) New-Item -ItemType "file" -Path . -Name $name }
function mkcd { param([string]$dir) New-Item -ItemType Directory -Path $dir -Force | Out-Null && Set-Location $dir }
function unzip { param([string]$file, [string]$destination = ".") Expand-Archive -Path $file -DestinationPath $destination }
function fix20 { Get-ChildItem -Filter "*%20*" -File -Recurse | Rename-Item -NewName { $_.Name -replace '%20', '' } }
function getHash { param([string]$Path) (Get-FileHash -Path $Path).Hash }

# Media & Documents
function resize {
	if (-not (Test-Path -Path "resized" -PathType Container)) {
		New-Item -ItemType Directory -Path "resized" | Out-Null
	}
	mogrify -path resized -resize "1024x1024>" *.jpg *.jpeg *.png *.webp *.tiff
}
function pdf2md {
	param(
		[string]$file,
		[switch]$All
	)

	$files = if ($All) {
		(Get-ChildItem *.pdf -File).FullName
	} else {
		$file
	}

	python -c @"
import pymupdf4llm, pathlib, sys
for a in sys.argv[1:]:
    p = pathlib.Path(a)
    p.with_suffix('.md').write_text(pymupdf4llm.to_markdown(a), encoding='utf-8')
"@ @files
}
function cleanmp4 {
    param(
        [Parameter(Position = 0)]
        [string]$File,
        [Alias('a')]
        [switch]$All,
        [Alias('o')]
        [switch]$Overwrite
    )
    $toolArgs = @('-all=', '-ext', 'mp4')
    if ($Overwrite) { $toolArgs += '-overwrite_original' }
    if ($All) {
        $toolArgs += '.'
    } elseif ($File) {
        $toolArgs += $File
    } else {
        Write-Error "Provide file or pass -a for current directory."
        return
    }
    exiftool @toolArgs
}

# Python / UV Tooling
function Set-UvCacheDrive {
    $currDrive = $PWD.Drive?.Name
    if ($currDrive -and ($currDrive -ne 'C')) {
        $env:UV_CACHE_DIR = Join-Path $PWD.Drive.Root '.uv-cache'
    } else {
        Remove-Item env:UV_CACHE_DIR -ErrorAction SilentlyContinue
    }
}
function uv {
    Set-UvCacheDrive
    if ($MyInvocation.ExpectingInput) { $input | uv.exe @args } else { uv.exe @args }
}
function uvx {
    Set-UvCacheDrive
    if ($MyInvocation.ExpectingInput) { $input | uvx.exe @args } else { uvx.exe @args }
}

# Hugging Face CLI
function Invoke-HfDownload {
    param(
        [Parameter(Position = 0)][string]$Repo,
        [Alias('l')][switch]$Local,
        [Parameter(ValueFromRemainingArguments)][string[]]$Rest
    )
    if ($Repo -in '-h', '--help' -or $Rest -contains '-h' -or $Rest -contains '--help') {
        & hf download --help
        return
    }
    if (-not $Repo) {
        Write-Error "Usage: hfdown <repo> [files...] [-l] [hf options]"
        return
    }
    if ($Local -and ($Rest | Where-Object { $_ -eq '--local-dir' -or $_ -like '--local-dir=*' })) {
        Write-Error "Cannot combine -l with --local-dir."
        return
    }
    $hfArgs = @('download', $Repo)
    if ($Rest) { $hfArgs += $Rest }
    if ($Local) { $hfArgs += '--local-dir', '.' }
    & hf @hfArgs
}

function Invoke-HfUpload {
    param(
        [Parameter(Position = 0)][string]$Repo,
        [Parameter(Position = 1)][string]$Path,
        [Alias('d')][string]$Dir,
        [Parameter(ValueFromRemainingArguments)][string[]]$Rest
    )
    if ($Repo -in '-h', '--help' -or $Path -in '-h', '--help' -or $Rest -contains '-h' -or $Rest -contains '--help') {
        & hf upload --help
        return
    }
    if (-not $Repo -or -not $Path) {
        Write-Error "Usage: hfup <repo> <path> [-d <remote-dir>] [hf options]"
        return
    }
    if ($PSBoundParameters.ContainsKey('Dir') -and [string]::IsNullOrWhiteSpace($Dir)) {
        Write-Error "-d requires a non-empty directory."
        return
    }
    $hfArgs = @('upload', $Repo, $Path)
    if ($PSBoundParameters.ContainsKey('Dir')) {
        $cleanDir = ($Dir.Trim() -replace '\\', '/' -replace '^(\./)+', '').Trim('/')
        $isRoot = ($cleanDir -eq '' -or $cleanDir -eq '.')
        $isDirOrGlob = (-not (Test-Path -LiteralPath $Path -PathType Leaf)) -and (
            (Test-Path -LiteralPath $Path -PathType Container) -or ($Path -match '[*?]')
        )
        $leaf = [IO.Path]::GetFileName($Path.TrimEnd('\', '/'))
        $remote = if ($isDirOrGlob) {
            if ($isRoot) { '.' } else { $cleanDir }
        } elseif ($isRoot) {
            $leaf
        } else {
            "$cleanDir/$leaf"
        }
        $hfArgs += $remote
    }
    if ($Rest) { $hfArgs += $Rest }
    & hf @hfArgs
}

# Process Management
function pkill { param([string]$identifier) Stop-Process -Name $identifier -Force }
function pgrep { param([string]$name) Get-Process -Name $name }
function pfind { param([int]$port) Get-NetTCPConnection -LocalPort $port -ErrorAction SilentlyContinue | Select-Object LocalAddress, LocalPort, State, OwningProcess }

# Text Processing
function grep {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, Mandatory = $true)]
        [string]$Regex,
        [Parameter(Position = 1)]
        [string]$Dir = ".",
        [Parameter(ValueFromPipeline = $true)]
        [psobject]$InputObject,
        [Alias('f', 'r')]
        [switch]$File
    )
    process {
        if (-not $File -and $null -ne $InputObject) {
            $text = if ($InputObject -is [System.IO.FileSystemInfo]) { $InputObject.Name } else { "$InputObject" }
            if ($text -match $Regex) {
                $InputObject
            }
        }
    }
    end {
        if ($File) {
            if (Test-Path -Path $Dir -PathType Leaf -ErrorAction SilentlyContinue) {
                Select-String -Path $Dir -Pattern $Regex
            } else {
                Get-ChildItem -Path $Dir -File -Recurse -ErrorAction SilentlyContinue | Select-String -Pattern $Regex
            }
        }
    }
}
function head { param([string]$file, [int]$lines = 10) Get-Content -Path $file -TotalCount $lines }
function tail { param([string]$file, [int]$lines = 10) Get-Content -Path $file -Tail $lines }
function wc { @($input).Count }

# Git Shortcuts
function gs { git status }
function ga { git add . }
function gpull { git pull }
function gpush { git push }
function gcl { param([string]$repo) git clone "$repo" }
function gcom { param([string]$msg) git add . && git commit -m "$msg" }
function lazyg { param([string]$msg) git add . && git commit -m "$msg" && git push }
function gsmudge { $env:GIT_LFS_SKIP_SMUDGE = "1" }

# Clipboard
function cpy { param([string]$text) Set-Clipboard $text }
function pst { Get-Clipboard }

# Misc Utilities
function shizuku { param([Parameter(ValueFromRemainingArguments)]$AdbArgs) adb @AdbArgs shell sh /storage/emulated/0/Android/data/moe.shizuku.privileged.api/start.sh }
function hb { param([string]$text) Invoke-RestMethod -Uri "https://hastebin.com/documents" -Method Post -Body $text | Select-Object -ExpandProperty key }

# Aliases
Set-Alias npp "C:\Program Files\Notepad++\notepad++.exe"
Set-Alias whr where.exe
Set-Alias pm pnpm
Set-Alias yn yarn
Set-Alias cc Clear-Cache
Set-Alias nload win-nload
Set-Alias hfdown Invoke-HfDownload
Set-Alias hfup Invoke-HfUpload

# Help Function
function Show-Help {
    $help = @'
PowerShell Profile Help
=======================

System & Power:
---------------
Clear-Cache (cc) - Clears Windows and User cache directories.
shutdown [args] - Shuts down computer (defaults to /s /t 0).
restart [args] - Restarts computer (defaults to /r /t 0).
abort - Aborts active shutdown.
df - Displays disk volumes.
sysinfo - Displays system information.
uptime - Displays system uptime.
flushdns - Clears DNS client cache.
ipa - Displays public IP address.
winutil - Runs Chris Titus Tech winutil script.

Shell & Profile:
----------------
Show-Help [query] - Displays or searches profile help.
ep - Opens profile in Nano.
nep - Opens profile in Notepad++.
ch - Opens console history in Notepad++.
source - Reloads profile.
admin [cmd] - Runs command in elevated terminal.
which <cmd> - Displays command path or definition.
export <name> <value> - Sets environment variable.

Navigation:
-----------
idocs - Navigate to _Important Documents directory.
coding - Navigate to coding directory under _Important Documents.
docs - Navigate to Documents directory.
dtop - Navigate to Desktop directory.

File Operations:
----------------
ll - List files including hidden.
lh - Long listing of files with human-readable sizes.
open [dir] - Opens directory via default handler.
touch <file(s)> - Creates new file(s) if not existing.
nf <name> - Creates new file with given name.
mkcd <dir> - Creates directory and enters it.
unzip <file> [dest] - Extracts contents of zip file.
fix20 - Replaces '%20' in filenames with empty string.
getHash <path> - Returns hash of input file.

Media & Documents:
------------------
resize - Creates 'resized' directory and resizes images to 1024px.
pdf2md [file] [-All] - Converts PDF file(s) to Markdown.
cleanmp4 [file] [-a] [-o] - Strips metadata from mp4 via exiftool (-a all in dir, -o overwrite).

Python / UV Tooling:
--------------------
uv [args] - uv wrapper with per-drive cache.
uvx [args] - uvx wrapper with per-drive cache.

Hugging Face CLI:
-----------------
Invoke-HfDownload (hfdown) <repo> [files...] [-l] [args] - Downloads from HF Hub (-l for --local-dir .).
Invoke-HfUpload (hfup) <repo> <path> [-d <dir>] [args] - Uploads file/folder/glob to HF Hub (-d for remote folder).

Process Management:
-------------------
pkill <name> - Kills process by name.
pgrep <name> - Searches processes by name.
pfind <port> - Finds processes listening on port.

Text Processing:
----------------
grep <regex> [dir] [-File|-f|-r] - Filters pipeline. Only searches files when -File flag passed.
head <file> [lines] - First lines of file.
tail <file> [lines] - Last lines of file.
wc - Counts piped lines.

Git Shortcuts:
--------------
gs - git status
ga - git add .
gpull - git pull
gpush - git push
gcl <repo> - git clone
gcom <msg> - git add . && git commit -m <msg>
lazyg <msg> - git add . && git commit -m <msg> && git push
gsmudge - Sets GIT_LFS_SKIP_SMUDGE=1

Clipboard:
----------
cpy <text> - Copies text to clipboard.
pst - Pastes text from clipboard.

Misc Utilities:
---------------
shizuku [args] - Executes Shizuku command with ADB.
hb <text> - Uploads text to Hastebin.

Aliases:
--------
npp - Notepad++
whr - where.exe
pm - pnpm
yn - yarn
cc - Clear-Cache
nload - win-nload
hfdown - Invoke-HfDownload
hfup - Invoke-HfUpload
'@
    $q = ($args -join ' ').Trim()
    if (-not $q) {
        return ($help -split "`r?`n")
    }
    $sections = ($help -split "`r?`n`r?`n") | Select-Object -Skip 1
    $results = foreach ($section in $sections) {
        $lines = $section -split "`r?`n"
        $header, $rule = $lines[0], $lines[1]
        $items = $lines | Select-Object -Skip 2
        if ($header.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $header, $rule
            $items
            ""
        } else {
            $matched = $items | Where-Object { $_.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 }
            if ($matched) {
                $header, $rule
                $matched
                ""
            }
        }
    }
    if (-not $results) {
        Write-Host "No help entries matching '$q'." -ForegroundColor Yellow
        return
    }
    $results[0..($results.Count - 2)]
}

# Auto-import all .ps1 files from Scripts directory
$profileDir = if ($PSScriptRoot) { $PSScriptRoot } elseif ($PROFILE) { Split-Path -Parent $PROFILE } else { "$HOME\Documents\PowerShell" }
$scriptsDir = Join-Path -Path $profileDir -ChildPath 'Scripts'
if (Test-Path -Path $scriptsDir) {
    Get-ChildItem -Path $scriptsDir -Filter '*.ps1' -File | ForEach-Object { . $_.FullName }
}

if ($profileTimer) {
    $profileTimer.Stop()
    if (-not [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected) {
        Write-Host "Use 'Show-Help' for help. Profile loaded in $($profileTimer.ElapsedMilliseconds)ms." -ForegroundColor DarkGray
    }
    Remove-Variable profileTimer -ErrorAction SilentlyContinue
}
