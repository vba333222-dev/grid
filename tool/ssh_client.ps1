# SSH Remote Client for Windows
# Usage: .\ssh_client.ps1 -Host "100.125.54.116" -Username "dec_prx01" -Password "yourpass" -Commands "systemctl status nginx","df -h"

param(
    [Parameter(Mandatory=$true)]
    [string]$Host,
    
    [Parameter(Mandatory=$true)]
    [string]$Username,
    
    [Parameter(Mandatory=$false)]
    [string]$Password,
    
    [Parameter(Mandatory=$false)]
    [string[]]$Commands
)

$ErrorActionPreference = "Stop"

function Send-SSHCommand {
    param(
        [string]$Host,
        [string]$Username,
        [string]$Password,
        [string[]]$Commands
    )
    
    # Build SSH command
    $sshArgs = @(
        "-o", "StrictHostKeyChecking=no",
        "-o", "UserKnownHostsFile=NUL",
        "-o", "BatchMode=yes",
        "${Username}@${Host}"
    )
    
    # If commands provided, execute them
    if ($Commands -and $Commands.Count -gt 0) {
        $commandString = $Commands -join " && "
        $sshArgs += $commandString
        
        # Execute with password via stdin
        $sshProcess = Start-Process -FilePath "ssh" -ArgumentList $sshArgs -NoNewWindow -Wait -PassThru -RedirectStandardInput -RedirectStandardOutput -RedirectStandardError
        
        # Note: This basic approach may not work with password
        # For password auth, consider using SSH key or plink
        Write-Host "SSH connection to ${Host}"
        Write-Host "Commands: ${commandString}"
        
    } else {
        # Interactive session
        Write-Host "Starting interactive SSH session to ${Username}@${Host}"
        Start-Process -FilePath "ssh" -ArgumentList $sshArgs
    }
}

# Alternative: Using Plink (PuTTY) if available
function Connect-WithPlink {
    param(
        [string]$Host,
        [string]$Username,
        [string]$Password,
        [string[]]$Commands
    )
    
    $plinkPath = "plink"  # or full path to plink.exe
    
    $plinkArgs = @(
        "-ssh",
        "-batch",
        "-pw", $Password,
        "${Username}@${Host}"
    )
    
    if ($Commands -and $Commands.Count -gt 0) {
        $commandString = $Commands -join " && "
        $plinkArgs += $commandString
    }
    
    try {
        if ($Commands) {
            $output = & $plinkPath $plinkArgs 2>&1
            Write-Host $output
        } else {
            Start-Process -FilePath $plinkPath -ArgumentList $plinkArgs
        }
    } catch {
        Write-Error "Plink not found or connection failed. Please install PuTTY or use SSH key authentication."
    }
}

# Main execution
Write-Host "========================================"
Write-Host "  SSH Remote Client"
Write-Host "========================================"
Write-Host "Host: $Host"
Write-Host "Username: $Username"
Write-Host ""

if (-not $Password) {
    $Password = Read-Host "Enter password" -AsSecureString
    $Password = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto([System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password))
}

# Check if plink is available
$plinkAvailable = Get-Command plink -ErrorAction SilentlyContinue

if ($plinkAvailable) {
    Write-Host "Using Plink for connection..."
    Connect-WithPlink -Host $Host -Username $Username -Password $Password -Commands $Commands
} else {
    Write-Host "Plink not found. Checking for SSH with key-based auth..."
    
    # Check if password is provided for batch mode
    if (-not $Commands) {
        Write-Host "No commands specified. Starting interactive session..."
        Send-SSHCommand -Host $Host -Username $Username -Password $Password -Commands $Commands
    } else {
        Write-Host "For password-based non-interactive SSH, please:"
        Write-Host "1. Install PuTTY (includes plink): winget install PuTTY.PuTTY"
        Write-Host "2. Or setup SSH key-based authentication"
        Write-Host ""
        Write-Host "Installing plink via winget..."
        winget install --id PuTTY.PuTTY -e --silent 2>$null
        
        if (Get-Command plink -ErrorAction SilentlyContinue) {
            Connect-WithPlink -Host $Host -Username $Username -Password $Password -Commands $Commands
        }
    }
}
