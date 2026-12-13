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
