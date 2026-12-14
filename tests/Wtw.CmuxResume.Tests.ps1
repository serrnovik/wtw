BeforeAll {
    Import-Module "$PSScriptRoot/../wtw.psm1" -Force -DisableNameChecking
    Get-ChildItem -Path "$PSScriptRoot/../private" -Filter '*.ps1' -Recurse | ForEach-Object { . $_.FullName }
}

Describe 'cmux resume command helpers' {
    It 'builds a remote go command for SSH tabs' {
        InModuleScope wtw {
            $remote = [PSCustomObject]@{
                HostSelector = 'at'
                Name         = 'scoring'
            }
            Get-WtwCmuxResumeShellCommand -Remote $remote | Should -Be 'wtw --on at go scoring'
            Get-WtwCmuxResumeCheckpoint -Remote $remote | Should -Be 'wtw-remote:at:scoring'
        }
    }

    It 'omits the go name for a remote home tab' {
        InModuleScope wtw {
            $remote = [PSCustomObject]@{
                HostSelector = 'pt'
                Name         = ''
            }
            Get-WtwCmuxResumeShellCommand -Remote $remote | Should -Be 'wtw --on pt go'
            Get-WtwCmuxResumeCheckpoint -Remote $remote | Should -Be 'wtw-remote:pt:_'
        }
    }

    It 'quotes a local go name that has spaces' {
        InModuleScope wtw {
            Get-WtwCmuxResumeShellCommand -LocalName 'NTB real dogfood' | Should -Be "wtw go 'NTB real dogfood'"
            Get-WtwCmuxResumeCheckpoint -LocalName 'feature' | Should -Be 'wtw-local:feature'
        }
    }

    It 'uses POSIX quoting so zsh can resume a name with an apostrophe' {
        InModuleScope wtw {
            Get-WtwCmuxResumeShellCommand -LocalName "it's" | Should -Be "wtw go 'it'\''s'"
            $remote = [PSCustomObject]@{
                HostSelector = 'at'
                Name         = 'scoring'
                Via          = 'tailscale'
            }
            Get-WtwCmuxResumeShellCommand -Remote $remote | Should -Be 'wtw --on at --via tailscale go scoring'
        }
    }
}

Describe 'Set-WtwCmuxSurfaceResume' {
    It 'registers kind wtw with the remote go command' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldSurfaceId = $env:CMUX_SURFACE_ID
        try {
            $env:CMUX_WORKSPACE_ID = 'workspace:resume'
            $env:CMUX_SURFACE_ID = 'surface:resume'
            InModuleScope wtw {
                Mock Get-WtwCmuxBin { 'cmux' }
                Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }

                Set-WtwCmuxSurfaceResume `
                    -Remote ([PSCustomObject]@{ HostSelector = 'at'; Name = 'scoring' }) `
                    -PrettyName '🧊AT scoring' `
                    -InvokeRawCommand (Get-Command Invoke-WtwCmuxRawCommand) `
                    -CmuxBin 'cmux'

                Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                    $joined = $ArgumentList -join ' '
                    $joined -like 'surface resume set --kind wtw --name 🧊AT scoring --checkpoint wtw-remote:at:scoring --source cli --workspace workspace:resume --surface surface:resume --cwd * --shell wtw --on at go scoring'
                }
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $oldSurfaceId }
        }
    }

    It 'is a no-op outside cmux' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldSurfaceId = $env:CMUX_SURFACE_ID
        try {
            Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue
            Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue
            InModuleScope wtw {
                Mock Invoke-WtwCmuxRawCommand { throw 'must not call cmux outside a surface' }
                Set-WtwCmuxSurfaceResume -LocalName 'feature' -PrettyName 'feature'
                Should -Invoke Invoke-WtwCmuxRawCommand -Times 0 -Exactly
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $oldSurfaceId }
        }
    }
}

Describe 'wtw cmux reattach' {
    It 'SSHs a restored remote tab and sets the resume binding' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldHost = $env:WTW_REMOTE_HOST
        $oldName = $env:WTW_REMOTE_NAME
        try {
            $env:CMUX_WORKSPACE_ID = 'workspace:old'
            $env:WTW_REMOTE_HOST = 'at'
            $env:WTW_REMOTE_NAME = 'scoring'
            InModuleScope wtw {
                Mock Test-WtwCmuxPresent { $true }
                Mock Get-WtwCmuxBin { 'cmux' }
                Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
                Mock Resolve-WtwHost { @{ Name = 'arctictroll'; User = 'sno' } }
                Mock Get-WtwCmuxRemoteSessionPrettyName { '🧊AT scoring' }
                Mock Connect-WtwRemoteWorktree {}
                Mock Enter-WtwWorktree { throw 'remote reattach must not enter a local worktree' }

                Invoke-Wtw cmux reattach

                Should -Invoke Connect-WtwRemoteWorktree -Times 1 -Exactly -ParameterFilter {
                    $Name -eq 'scoring'
                }
                Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                    ($ArgumentList -join ' ') -like 'surface resume set --kind wtw * --shell wtw --on at go scoring'
                }
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldHost) { Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_HOST = $oldHost }
            if ($null -eq $oldName) { Remove-Item Env:WTW_REMOTE_NAME -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_NAME = $oldName }
        }
    }

    It 'enters a local worktree when the restored tab is not remote' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldHost = $env:WTW_REMOTE_HOST
        try {
            $env:CMUX_WORKSPACE_ID = 'workspace:local'
            Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue
            InModuleScope wtw {
                Mock Test-WtwCmuxPresent { $true }
                Mock Get-WtwCmuxBin { 'cmux' }
                Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
                Mock Get-WtwCmuxCurrentRemoteSession { $null }
                Mock Resolve-WtwCurrentTarget { 'feature' }
                Mock Connect-WtwRemoteWorktree { throw 'local reattach must not SSH' }
                Mock Enter-WtwWorktree {}

                Invoke-Wtw cmux reattach

                Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter {
                    $Name -eq 'feature'
                }
                Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                    ($ArgumentList -join ' ') -like 'surface resume set --kind wtw * --shell wtw go feature'
                }
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldHost) { Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_HOST = $oldHost }
        }
    }

    It 'refuses to run outside a cmux tab' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldSurfaceId = $env:CMUX_SURFACE_ID
        try {
            Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue
            Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue
            { Invoke-WtwCmuxReattach -ErrorAction Stop } | Should -Throw '*must run inside a cmux tab*'
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $oldSurfaceId }
        }
    }
}

Describe 'cmux resume keeps --via' {
    It 'reads WTW_REMOTE_VIA from env onto the resume command' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldSurfaceId = $env:CMUX_SURFACE_ID
        $oldHost = $env:WTW_REMOTE_HOST
        $oldName = $env:WTW_REMOTE_NAME
        $oldVia = $env:WTW_REMOTE_VIA
        try {
            $env:CMUX_WORKSPACE_ID = 'workspace:via'
            $env:CMUX_SURFACE_ID = 'surface:via'
            $env:WTW_REMOTE_HOST = 'at'
            $env:WTW_REMOTE_NAME = 'scoring'
            $env:WTW_REMOTE_VIA = 'tailscale'
            InModuleScope wtw {
                Mock Resolve-WtwHost { @{ Name = 'arctictroll'; User = 'sno'; HostNames = @('100.1.2.3') } }
                Mock Resolve-WtwHostVia { @{ Name = '100.1.2.3'; ViaOverride = 'tailscale' } }
                Mock Get-WtwCmuxCurrentWorkspaceObject {
                    [PSCustomObject]@{ name = '🧊AT 🐇 scoring-system-that-works' }
                }
                Mock Get-WtwCmuxRemoteSessionPrettyName { '🧊AT scoring' }
                Mock Get-WtwCmuxBin { 'cmux' }
                Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
                Mock Connect-WtwRemoteWorktree {}
                Mock Enter-WtwWorktree { throw 'remote init must not enter a local worktree' }

                Invoke-Wtw __cmux_init_current

                Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                    ($ArgumentList -join ' ') -like 'surface resume set --kind wtw * --shell wtw --on at --via tailscale go scoring'
                }
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $oldSurfaceId }
            if ($null -eq $oldHost) { Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_HOST = $oldHost }
            if ($null -eq $oldName) { Remove-Item Env:WTW_REMOTE_NAME -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_NAME = $oldName }
            if ($null -eq $oldVia) { Remove-Item Env:WTW_REMOTE_VIA -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_VIA = $oldVia }
        }
    }
}

Describe 'cmux init registers a resume command' {
    It 'sets a remote resume command from __cmux_init_current' {
        $oldWorkspaceId = $env:CMUX_WORKSPACE_ID
        $oldSurfaceId = $env:CMUX_SURFACE_ID
        $oldHost = $env:WTW_REMOTE_HOST
        $oldName = $env:WTW_REMOTE_NAME
        try {
            $env:CMUX_WORKSPACE_ID = 'workspace:remote'
            $env:CMUX_SURFACE_ID = 'surface:remote'
            $env:WTW_REMOTE_HOST = 'at'
            $env:WTW_REMOTE_NAME = 'scoring'
            InModuleScope wtw {
                Mock Resolve-WtwHost { @{ Name = 'arctictroll'; User = 'sno'; Emoji = '🧊'; Label = 'AT'; Separator = ' ' } }
                Mock Get-WtwCmuxCurrentWorkspaceObject {
                    [PSCustomObject]@{ name = '🧊AT 🐇 scoring-system-that-works' }
                }
                Mock Get-WtwCmuxBin { 'cmux' }
                Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
                Mock Connect-WtwRemoteWorktree {}
                Mock Enter-WtwWorktree { throw 'remote init must not enter a local worktree' }

                Invoke-Wtw __cmux_init_current

                Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                    ($ArgumentList -join ' ') -like 'surface resume set --kind wtw * --shell wtw --on at go scoring'
                }
            }
        } finally {
            if ($null -eq $oldWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $oldWorkspaceId }
            if ($null -eq $oldSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $oldSurfaceId }
            if ($null -eq $oldHost) { Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_HOST = $oldHost }
            if ($null -eq $oldName) { Remove-Item Env:WTW_REMOTE_NAME -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_NAME = $oldName }
        }
    }
}

Describe 'cmux local target fallback when tab starts outside the repo' {
    BeforeEach {
        $script:origWorkspaceId = $env:CMUX_WORKSPACE_ID
        $script:origSurfaceId = $env:CMUX_SURFACE_ID
        $script:origLocalName = $env:WTW_LOCAL_NAME
        $script:origRemoteHost = $env:WTW_REMOTE_HOST
        $env:CMUX_WORKSPACE_ID = 'workspace:local-1'
        $env:CMUX_SURFACE_ID = 'surface:local-1'
        Remove-Item Env:WTW_LOCAL_NAME -ErrorAction SilentlyContinue
        Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue

        $script:snPath = Join-Path $TestDrive 'snowmain1'
        $script:wtPath = Join-Path $TestDrive 'snowmain1-feat'
        $script:klPath = Join-Path $TestDrive 'kulissa-landing'
        $script:cmPath = Join-Path $TestDrive 'chezmoi'
        New-Item -Path $script:snPath, $script:wtPath, $script:klPath, $script:cmPath -ItemType Directory -Force | Out-Null

        $script:fakeRegistry = [PSCustomObject]@{
            repos = [PSCustomObject]@{
                snowmain1         = [PSCustomObject]@{
                    mainPath  = $script:snPath
                    aliases   = @('sn1', 'snowmain1')
                    emoji     = '🎸'
                    worktrees = [PSCustomObject]@{
                        'feat-x' = [PSCustomObject]@{
                            path       = $script:wtPath
                            prettyName = '🟢 Feat X'
                            color      = '#22aa44'
                        }
                    }
                }
                'kulissa-landing' = [PSCustomObject]@{
                    mainPath  = $script:klPath
                    aliases   = @('kl')
                    emoji     = '🎭'
                    worktrees = [PSCustomObject]@{}
                }
                chezmoi           = [PSCustomObject]@{
                    mainPath  = $script:cmPath
                    aliases   = @('cm')
                    emoji     = '🛏️'
                    worktrees = [PSCustomObject]@{}
                }
            }
        }
    }

    AfterEach {
        if ($null -eq $script:origWorkspaceId) { Remove-Item Env:CMUX_WORKSPACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_WORKSPACE_ID = $script:origWorkspaceId }
        if ($null -eq $script:origSurfaceId) { Remove-Item Env:CMUX_SURFACE_ID -ErrorAction SilentlyContinue } else { $env:CMUX_SURFACE_ID = $script:origSurfaceId }
        if ($null -eq $script:origLocalName) { Remove-Item Env:WTW_LOCAL_NAME -ErrorAction SilentlyContinue } else { $env:WTW_LOCAL_NAME = $script:origLocalName }
        if ($null -eq $script:origRemoteHost) { Remove-Item Env:WTW_REMOTE_HOST -ErrorAction SilentlyContinue } else { $env:WTW_REMOTE_HOST = $script:origRemoteHost }
    }

    It 'recovers local target from sidebar-state wtw status when cwd is home and records target cwd on resume' {
        $reg = $script:fakeRegistry
        $snPath = $script:snPath
        InModuleScope wtw -Parameters @{ reg = $reg; snPath = $snPath } {
            param($reg, $snPath)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{ 'snowmain1/main' = '#aaaaaa' } } }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { $null }
            Mock Get-WtwCmuxWorkspaceByRef { $null }
            Mock Get-WtwCmuxCurrentWorkspaceObject {
                [PSCustomObject]@{
                    ref               = 'workspace:local-1'
                    title             = '⚪ 🎸 snowmain1'
                    current_directory = '/Users/sno'
                    description       = $null
                }
            }
            Mock Invoke-WtwCmuxCommand {
                param($ArgumentList)
                if (($ArgumentList -join ' ') -eq 'sidebar-state --workspace workspace:local-1') {
                    return [PSCustomObject]@{
                        ExitCode = 0
                        Output   = "cwd=/Users/sno`nstatus_count=1`n  wtw=snowmain1 icon=git-branch color=#aaaaaa priority=90"
                    }
                }
                return [PSCustomObject]@{ ExitCode = 1; Output = '' }
            }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'sn1' }
            Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                $joined = $ArgumentList -join ' '
                $joined -like "surface resume set --kind wtw * --cwd $([System.IO.Path]::GetFullPath($snPath)) --shell wtw go sn1"
            }
        }
    }

    It 'recovers a local worktree from workspace description wtw: repo/task when cwd is home' {
        $reg = $script:fakeRegistry
        $wtPath = $script:wtPath
        InModuleScope wtw -Parameters @{ reg = $reg; wtPath = $wtPath } {
            param($reg, $wtPath)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{} } }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { $null }
            Mock Get-WtwCmuxWorkspaceByRef { $null }
            Mock Get-WtwCmuxCurrentWorkspaceObject {
                [PSCustomObject]@{
                    ref         = 'workspace:local-1'
                    title       = '🟢 Feat X'
                    description = 'wtw: snowmain1/feat-x'
                }
            }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'feat-x' }
            Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                $joined = $ArgumentList -join ' '
                $joined -like "surface resume set --kind wtw * --cwd $([System.IO.Path]::GetFullPath($wtPath)) --shell wtw go feat-x"
            }
        }
    }

    It 'recovers a humanized local repo title like 🔵 🎭 kulissa landing when cwd is home' {
        $reg = $script:fakeRegistry
        InModuleScope wtw -Parameters @{ reg = $reg } {
            param($reg)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{} } }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { $null }
            Mock Get-WtwCmuxWorkspaceByRef { $null }
            Mock Get-WtwCmuxCurrentWorkspaceObject {
                [PSCustomObject]@{
                    ref         = 'workspace:local-1'
                    title       = '🔵 🎭 kulissa landing'
                    description = $null
                }
            }
            Mock Invoke-WtwCmuxCommand { [PSCustomObject]@{ ExitCode = 1; Output = '' } }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'kl' }
        }
    }

    It 'resolves a generated local group header to its group repo even when cwd is a different repo, and preserves header title' {
        $reg = $script:fakeRegistry
        InModuleScope wtw -Parameters @{ reg = $reg } {
            param($reg)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{} } }
            Mock Get-WtwSelfBadge { '🍏SP' }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { 'kl' }
            Mock Get-WtwCmuxWorkspaceByRef {
                [PSCustomObject]@{
                    ref   = 'workspace:local-1'
                    title = '🍏SP/🛏️ chezmoi'
                }
            }
            Mock Get-WtwCmuxWorkspaceGroups {
                @(
                    [PSCustomObject]@{
                        Ref        = 'workspace_group:7'
                        Name       = '🍏SP/🛏️ chezmoi'
                        Key        = 'wtw.group.self.chezmoi'
                        AnchorRef  = 'workspace:local-1'
                        Generated  = $true
                        MemberRefs = @('workspace:local-1', 'workspace:local-2')
                    }
                )
            }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'cm' }
            Should -Invoke Invoke-WtwCmuxRawCommand -Times 0 -Exactly -ParameterFilter {
                ($ArgumentList -join ' ') -like 'workspace-action --workspace workspace:local-1 --action rename*'
            }
        }
    }

    It 'resolves a local group header from its <selfBadge>/<repo> title when the group has no idempotency key' {
        $reg = $script:fakeRegistry
        InModuleScope wtw -Parameters @{ reg = $reg } {
            param($reg)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{} } }
            Mock Get-WtwSelfBadge { '🍏SP' }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { 'kl' }
            Mock Get-WtwCmuxWorkspaceByRef {
                [PSCustomObject]@{
                    ref   = 'workspace:local-1'
                    title = '🍏SP/🛏️ chezmoi'
                }
            }
            Mock Get-WtwCmuxWorkspaceGroups {
                @(
                    [PSCustomObject]@{
                        Ref        = 'workspace_group:7'
                        Name       = '🍏SP/🛏️ chezmoi'
                        Key        = ''
                        AnchorRef  = 'workspace:local-1'
                        Generated  = $true
                        MemberRefs = @('workspace:local-1', 'workspace:local-2')
                    }
                )
            }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'cm' }
        }
    }

    It 'does not hijack an unrelated workspace in home with no wtw metadata' {
        $reg = $script:fakeRegistry
        InModuleScope wtw -Parameters @{ reg = $reg } {
            param($reg)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { $null }
            Mock Get-WtwCmuxWorkspaceByRef { $null }
            Mock Get-WtwCmuxCurrentWorkspaceObject {
                [PSCustomObject]@{
                    ref         = 'workspace:local-1'
                    title       = 'Terminal'
                    description = $null
                }
            }
            Mock Invoke-WtwCmuxCommand { [PSCustomObject]@{ ExitCode = 1; Output = '' } }
            Mock Get-WtwCmuxWorkspaceGroups { @() }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw __cmux_init_current

            Should -Invoke Enter-WtwWorktree -Times 0 -Exactly
        }
    }

    It 'wtw cmux reattach recovers a restored local tab from home via sidebar status' {
        $reg = $script:fakeRegistry
        $snPath = $script:snPath
        InModuleScope wtw -Parameters @{ reg = $reg; snPath = $snPath } {
            param($reg, $snPath)
            Mock Get-WtwRegistry { $reg }
            Mock Get-WtwColors { [PSCustomObject]@{ assignments = [PSCustomObject]@{ 'snowmain1/main' = '#aaaaaa' } } }
            Mock Test-WtwCmuxPresent { $true }
            Mock Get-WtwCmuxCurrentRemoteSession { $null }
            Mock Resolve-WtwCurrentTarget { $null }
            Mock Get-WtwCmuxWorkspaceByRef { $null }
            Mock Get-WtwCmuxCurrentWorkspaceObject {
                [PSCustomObject]@{
                    ref         = 'workspace:local-1'
                    title       = '⚪ 🎸 snowmain1'
                    description = $null
                }
            }
            Mock Invoke-WtwCmuxCommand {
                param($ArgumentList)
                if (($ArgumentList -join ' ') -eq 'sidebar-state --workspace workspace:local-1') {
                    return [PSCustomObject]@{
                        ExitCode = 0
                        Output   = "cwd=/Users/sno`nstatus_count=1`n  wtw=snowmain1 icon=git-branch color=#aaaaaa priority=90"
                    }
                }
                return [PSCustomObject]@{ ExitCode = 1; Output = '' }
            }
            Mock Get-WtwCmuxBin { 'cmux' }
            Mock Invoke-WtwCmuxRawCommand { [PSCustomObject]@{ ExitCode = 0; Output = '' } }
            Mock Enter-WtwWorktree {}

            Invoke-Wtw cmux reattach

            Should -Invoke Enter-WtwWorktree -Times 1 -Exactly -ParameterFilter { $Name -eq 'sn1' }
            Should -Invoke Invoke-WtwCmuxRawCommand -Times 1 -Exactly -ParameterFilter {
                $joined = $ArgumentList -join ' '
                $joined -like "surface resume set --kind wtw * --cwd $([System.IO.Path]::GetFullPath($snPath)) --shell wtw go sn1"
            }
        }
    }
}
