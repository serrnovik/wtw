function ConvertTo-WtwPosixQuotedCliCommand {
    <#
    .SYNOPSIS
        Join argv tokens into a POSIX shell command (zsh after a cmux restart).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]] $Tokens)

    $quoted = foreach ($token in $Tokens) {
        if ($token -match '[^\w@%+=:,./-]') {
            "'" + ($token -replace "'", "'\''") + "'"
        } else {
            $token
        }
    }
    return ($quoted -join ' ')
}

function Get-WtwCmuxResumeShellCommand {
    <#
    .SYNOPSIS
        Public wtw CLI that recreates this tab after a cmux restart.
    .DESCRIPTION
        Restored tabs start as the default local shell (often zsh), so the
        command must work from that shell: ``wtw --on <host> go [name]`` or
        ``wtw go [name]``. Quoting is POSIX, not PowerShell.
    #>
    [CmdletBinding()]
    param(
        $Remote,
        [AllowNull()][AllowEmptyString()][string] $LocalName
    )

    $tokens = [System.Collections.Generic.List[string]]::new()
    if ($Remote) {
        foreach ($part in @('wtw', '--on', [string]$Remote.HostSelector)) {
            [void]$tokens.Add($part)
        }
        $via = Get-WtwPropertyValue -Object $Remote -Name 'Via'
        if ($via) {
            [void]$tokens.Add('--via')
            [void]$tokens.Add([string]$via)
        }
        [void]$tokens.Add('go')
        if ($Remote.Name) { [void]$tokens.Add([string]$Remote.Name) }
        return ConvertTo-WtwPosixQuotedCliCommand -Tokens @($tokens)
    }

    [void]$tokens.Add('wtw')
    [void]$tokens.Add('go')
    if ($LocalName) { [void]$tokens.Add($LocalName) }
    return ConvertTo-WtwPosixQuotedCliCommand -Tokens @($tokens)
}

function Get-WtwCmuxResumeCheckpoint {
    <#
    .SYNOPSIS
        Stable cmux resume checkpoint so later sets replace the same binding.
    #>
    [CmdletBinding()]
    param(
        $Remote,
        [AllowNull()][AllowEmptyString()][string] $LocalName
    )

    if ($Remote) {
        $name = if ($Remote.Name) { [string]$Remote.Name } else { '_' }
        return "wtw-remote:$($Remote.HostSelector):$name"
    }

    $name = if ($LocalName) { $LocalName } else { '_' }
    return "wtw-local:$name"
}

function Set-WtwCmuxSurfaceResume {
    <#
    .SYNOPSIS
        Bind this cmux surface to a wtw command cmux can run after a restart.
    .DESCRIPTION
        cmux does not save the tab's start command. A resume binding is stored
        on the surface and auto-runs only after the user approves the ``wtw``
        prefix (tab menu: Resume Commands → Auto-Restore). Older cmux builds
        that lack ``surface resume set`` fail silently.
    #>
    [CmdletBinding()]
    param(
        $Remote,
        [AllowNull()][AllowEmptyString()][string] $LocalName,
        [AllowNull()][AllowEmptyString()][string] $PrettyName,
        [AllowNull()][AllowEmptyString()][string] $Cwd,
        $InvokeRawCommand,
        [string] $CmuxBin
    )

    if (-not ($env:CMUX_SURFACE_ID -or $env:CMUX_WORKSPACE_ID)) { return }

    if (-not $CmuxBin) { $CmuxBin = Get-WtwCmuxBin }
    if (-not $CmuxBin) { return }

    if (-not $InvokeRawCommand) {
        $InvokeRawCommand = Get-Command Invoke-WtwCmuxRawCommand -ErrorAction SilentlyContinue
    }
    if (-not $InvokeRawCommand) { return }

    $shell = Get-WtwCmuxResumeShellCommand -Remote $Remote -LocalName $LocalName
    if (-not $shell) { return }

    $checkpoint = Get-WtwCmuxResumeCheckpoint -Remote $Remote -LocalName $LocalName
    $displayName = if ($PrettyName) { $PrettyName } else { 'wtw' }

    $argumentList = [System.Collections.Generic.List[string]]::new()
    foreach ($part in @(
            'surface', 'resume', 'set',
            '--kind', 'wtw',
            '--name', $displayName,
            '--checkpoint', $checkpoint,
            '--source', 'cli'
        )) {
        [void]$argumentList.Add($part)
    }

    if ($env:CMUX_WORKSPACE_ID) {
        [void]$argumentList.Add('--workspace')
        [void]$argumentList.Add($env:CMUX_WORKSPACE_ID)
    }
    if ($env:CMUX_SURFACE_ID) {
        [void]$argumentList.Add('--surface')
        [void]$argumentList.Add($env:CMUX_SURFACE_ID)
    }

    $cwd = if ($Cwd) { $Cwd } else { (Get-Location).Path }
    if ($cwd) {
        [void]$argumentList.Add('--cwd')
        [void]$argumentList.Add($cwd)
    }

    [void]$argumentList.Add('--shell')
    [void]$argumentList.Add($shell)

    & $InvokeRawCommand -CmuxBin $CmuxBin -ArgumentList @($argumentList) | Out-Null
}

function Invoke-WtwCmuxReattach {
    <#
    .SYNOPSIS
        Reconnect the current cmux tab and register its resume command.
    .DESCRIPTION
        For tabs opened before wtw 0.2.53: detect the remote or local target
        from workspace env / ``wtw-remote:`` description / cwd, bind the
        resume command, and SSH or ``wtw go`` now. Must run inside cmux.
    #>
    [CmdletBinding()]
    param()

    if (-not ($env:CMUX_WORKSPACE_ID -or $env:CMUX_SURFACE_ID)) {
        Write-Error 'wtw cmux reattach must run inside a cmux tab.'
        return
    }

    if (-not (Test-WtwCmuxPresent)) {
        Write-Error "cmux is not installed or not on PATH. Install cmux or symlink '/Applications/cmux.app/Contents/Resources/bin/cmux'."
        return
    }

    $setResume = Get-Command Set-WtwCmuxSurfaceResume -ErrorAction SilentlyContinue
    $invokeRawCommand = Get-Command Invoke-WtwCmuxRawCommand -ErrorAction SilentlyContinue
    $cmuxBin = Get-WtwCmuxBin

    $remote = Get-WtwCmuxCurrentRemoteSession
    if ($remote) {
        $prettyName = Get-WtwCmuxRemoteSessionPrettyName -Remote $remote
        if ($setResume) {
            & $setResume `
                -Remote $remote `
                -PrettyName $prettyName `
                -InvokeRawCommand $invokeRawCommand `
                -CmuxBin $cmuxBin
        }
        Write-WtwHost "  cmux: resume set for $prettyName — Auto-Restore once from the tab menu" -ForegroundColor DarkGray
        Connect-WtwRemoteWorktree -HostEntry $remote.HostEntry -Name $remote.Name
        return
    }

    $resolvedLocal = Resolve-WtwCmuxCurrentLocalTarget -PreferWorkspaceForGroupHeader
    $currentName = if ($resolvedLocal) { $resolvedLocal.Name } else { $null }
    if ($currentName) {
        $resumePretty = $currentName
        $resumeCwd = $null
        try {
            $localTarget = & { Resolve-WtwTarget $currentName -SkipFuzzy -ErrorAction SilentlyContinue } 6>$null
            if ($localTarget) {
                $localMeta = Resolve-WtwTerminalWorkspaceMetadata -Target $localTarget
                if ($localMeta) {
                    if ($localMeta.PrettyName) { $resumePretty = $localMeta.PrettyName }
                    if ($localMeta.Path) { $resumeCwd = $localMeta.Path }
                }
            }
        } catch {}
        if ($setResume) {
            & $setResume `
                -LocalName $currentName `
                -PrettyName $resumePretty `
                -Cwd $resumeCwd `
                -InvokeRawCommand $invokeRawCommand `
                -CmuxBin $cmuxBin
        }
        Write-WtwHost "  cmux: resume set for $currentName — Auto-Restore once from the tab menu" -ForegroundColor DarkGray
        Enter-WtwWorktree -Name $currentName
        return
    }

    Write-Error "This tab does not look like a wtw session. Open it with ``wtw cmux <name>`` or ``wtw --on <host> cmux [name]``, then Auto-Restore the resume command from the tab menu."
}
