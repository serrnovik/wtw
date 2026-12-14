function ConvertTo-WtwTargetGoName {
    <#
    .SYNOPSIS
        Turn a resolved wtw target into a go-name that ``wtw go`` resolves cleanly.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Target)

    $repoName = [string](Get-WtwPropertyValue -Object $Target -Name 'RepoName')
    $repoEntry = Get-WtwPropertyValue -Object $Target -Name 'RepoEntry'
    $taskName = [string](Get-WtwPropertyValue -Object $Target -Name 'TaskName')

    $repoAliasList = Get-WtwRepoAliases $repoEntry
    $aliases = @($repoAliasList)
    $primaryAlias = if ($aliases.Count -gt 0) { [string]$aliases[0] } else { $repoName }

    if ($taskName) {
        $registry = Get-WtwRegistry
        $repos = Get-WtwPropertyValue -Object $registry -Name 'repos'
        $taskMatches = 0
        if ($repos) {
            foreach ($rn in (Get-WtwPropertyNames -Object $repos)) {
                $r = $repos.$rn
                $wts = Get-WtwPropertyValue -Object $r -Name 'worktrees'
                if ($wts -and (Resolve-WtwWorktreeKey -Worktrees $wts -Name $taskName)) {
                    $taskMatches++
                }
            }
        }
        if ($taskMatches -le 1) { return $taskName }
        if ($primaryAlias) { return "$primaryAlias-$taskName" }
        return $taskName
    }

    if ($primaryAlias) { return $primaryAlias }
    return $repoName
}

function ConvertFrom-WtwCmuxLocalDescription {
    <#
    .SYNOPSIS
        Parse ``wtw: <target>`` from a cmux workspace description (ignoring ``wtw-remote:``).
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $Description)

    if ([string]::IsNullOrWhiteSpace($Description)) { return $null }

    $trimmed = $Description.Trim()
    if ($trimmed -match '^wtw:\s*(?<value>.+)$') {
        $value = $matches['value'].Trim()
        if ($value) { return $value }
    }

    return $null
}

function Get-WtwCmuxSidebarWtwStatus {
    <#
    .SYNOPSIS
        Read the ``wtw=<status>`` entry from ``cmux sidebar-state`` for a workspace.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $WorkspaceRef)

    if ([string]::IsNullOrWhiteSpace($WorkspaceRef)) { return $null }

    try {
        $result = Invoke-WtwCmuxCommand -ArgumentList @('sidebar-state', '--workspace', $WorkspaceRef)
    } catch {
        return $null
    }
    if (-not $result -or $result.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($result.Output)) {
        return $null
    }

    foreach ($line in ($result.Output -split '\r?\n')) {
        if ($line -match '^\s*wtw=(?<val>.+?)(?:\s+(?:icon|color|priority)=|$)') {
            $value = $matches['val'].Trim()
            if ($value) { return $value }
        }
    }

    return $null
}

function Resolve-WtwLocalTargetFromStatusValue {
    <#
    .SYNOPSIS
        Resolve an explicit wtw status/env value (``repo``, ``repo/task``, or alias) to a go-name.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $StatusValue)

    if ([string]::IsNullOrWhiteSpace($StatusValue)) { return $null }
    $trimmed = $StatusValue.Trim()

    if ($trimmed -match '^(?<repo>[^/]+)/(?<task>.+)$') {
        $repoPart = $matches['repo'].Trim()
        $taskPart = $matches['task'].Trim()
        if ($repoPart -and $taskPart) {
            try {
                $target = & { Resolve-WtwTarget -Name $taskPart -RepoAlias $repoPart -SkipFuzzy -ErrorAction SilentlyContinue } 6>$null
                if ($target) { return (ConvertTo-WtwTargetGoName -Target $target) }
            } catch {}
        }
    }

    try {
        $target = & { Resolve-WtwTarget -Name $trimmed -SkipFuzzy -ErrorAction SilentlyContinue } 6>$null
        if ($target) { return (ConvertTo-WtwTargetGoName -Target $target) }
    } catch {}

    return $null
}

function Get-WtwCmuxLocalNameFromTitle {
    <#
    .SYNOPSIS
        Strip leading emoji/color-circle tokens from a local cmux workspace title.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $Title)

    if ([string]::IsNullOrWhiteSpace($Title)) { return '' }

    $text = $Title.Trim()
    if ($text -match '^wtw:\s*(?<rest>.+)$') {
        $text = $matches['rest'].Trim()
    }

    $parts = @($text -split '\s+' | Where-Object { $_ })
    if ($parts.Count -eq 0) { return '' }

    $index = 0
    while ($index -lt $parts.Count -and $parts[$index] -notmatch '[\p{L}\p{N}]') {
        $index++
    }
    if ($index -ge $parts.Count) { return '' }
    return ($parts[$index..($parts.Count - 1)] -join ' ')
}

function Resolve-WtwLocalTargetFromTitle {
    <#
    .SYNOPSIS
        Exact/humanized/slug match of a cmux workspace title against the local wtw registry.
    .DESCRIPTION
        Avoids substring or fuzzy matching so unrelated workspaces (e.g. ``cmux.com`` or
        ``Terminal``) never hijack into a random repo or worktree.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $Title)

    $stripped = Get-WtwCmuxLocalNameFromTitle -Title $Title
    if ([string]::IsNullOrWhiteSpace($stripped)) { return $null }

    $registry = Get-WtwRegistry
    $repos = Get-WtwPropertyValue -Object $registry -Name 'repos'
    if (-not $repos) { return $null }

    $titleSlug = ConvertTo-WtwCmuxGroupSlug -Value $stripped
    $wtMatches = [System.Collections.Generic.List[object]]::new()
    $repoMatches = [System.Collections.Generic.List[object]]::new()

    foreach ($repoName in (Get-WtwPropertyNames -Object $repos)) {
        $repo = $repos.$repoName
        $wts = Get-WtwPropertyValue -Object $repo -Name 'worktrees'
        if ($wts) {
            foreach ($taskName in (Get-WtwPropertyNames -Object $wts)) {
                $wt = $wts.$taskName
                $candidates = [System.Collections.Generic.List[string]]::new()
                [void]$candidates.Add($taskName)
                $humanTask = ConvertTo-WtwHumanizedLabel -Name $taskName -Slug $taskName
                if ($humanTask) { [void]$candidates.Add($humanTask) }
                $pretty = [string](Get-WtwPropertyValue -Object $wt -Name 'prettyName')
                if ($pretty) {
                    [void]$candidates.Add($pretty)
                    $strippedPretty = Get-WtwCmuxLocalNameFromTitle -Title $pretty
                    if ($strippedPretty) { [void]$candidates.Add($strippedPretty) }
                }
                $wtAliasList = Get-WtwWorktreeAliases $wt
                foreach ($wtAlias in @($wtAliasList)) {
                    if ($wtAlias) { [void]$candidates.Add([string]$wtAlias) }
                }

                $matchedWt = $false
                foreach ($cand in $candidates) {
                    if ([string]::Equals($cand, $stripped, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $matchedWt = $true
                        break
                    }
                }
                if ($matchedWt) {
                    [void]$wtMatches.Add([PSCustomObject]@{
                            RepoName      = $repoName
                            RepoEntry     = $repo
                            TaskName      = $taskName
                            WorktreeEntry = $wt
                        })
                }
            }
        }

        $repoCandidates = [System.Collections.Generic.List[string]]::new()
        [void]$repoCandidates.Add($repoName)
        $humanRepo = ConvertTo-WtwHumanizedLabel -Name $repoName -Slug $repoName
        if ($humanRepo) { [void]$repoCandidates.Add($humanRepo) }
        $repoAliasList = Get-WtwRepoAliases $repo
        foreach ($alias in @($repoAliasList)) {
            if ($alias) { [void]$repoCandidates.Add([string]$alias) }
        }

        $matchedRepo = $false
        foreach ($cand in $repoCandidates) {
            if ([string]::Equals($cand, $stripped, [System.StringComparison]::OrdinalIgnoreCase)) {
                $matchedRepo = $true
                break
            }
        }
        if (-not $matchedRepo -and $titleSlug -and (ConvertTo-WtwCmuxGroupSlug -Value $repoName) -eq $titleSlug) {
            $matchedRepo = $true
        }

        if ($matchedRepo) {
            [void]$repoMatches.Add([PSCustomObject]@{
                    RepoName      = $repoName
                    RepoEntry     = $repo
                    TaskName      = $null
                    WorktreeEntry = $null
                })
        }
    }

    if ($wtMatches.Count -eq 1) { return (ConvertTo-WtwTargetGoName -Target $wtMatches[0]) }
    if ($wtMatches.Count -gt 1) { return $null }
    if ($repoMatches.Count -eq 1) { return (ConvertTo-WtwTargetGoName -Target $repoMatches[0]) }
    return $null
}

function Resolve-WtwLocalTargetFromGroupKey {
    <#
    .SYNOPSIS
        Map a local ``wtw.group.self.<repo>`` key back to a registered repo go-name.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string] $Key)

    if ($Key -notmatch '^wtw\.group\.self\.(?<repo>.+)$') { return $null }
    $repoSlug = $matches['repo']

    $registry = Get-WtwRegistry
    $repos = Get-WtwPropertyValue -Object $registry -Name 'repos'
    if (-not $repos) { return $null }

    $exact = Get-WtwPropertyValue -Object $repos -Name $repoSlug
    if ($exact) {
        return (ConvertTo-WtwTargetGoName -Target ([PSCustomObject]@{
                    RepoName      = $repoSlug
                    RepoEntry     = $exact
                    TaskName      = $null
                    WorktreeEntry = $null
                }))
    }

    $slugMatches = [System.Collections.Generic.List[object]]::new()
    foreach ($repoName in (Get-WtwPropertyNames -Object $repos)) {
        $repo = $repos.$repoName
        if ((ConvertTo-WtwCmuxGroupSlug -Value $repoName) -eq $repoSlug) {
            [void]$slugMatches.Add([PSCustomObject]@{
                    RepoName      = $repoName
                    RepoEntry     = $repo
                    TaskName      = $null
                    WorktreeEntry = $null
                })
        }
    }
    if ($slugMatches.Count -eq 1) { return (ConvertTo-WtwTargetGoName -Target $slugMatches[0]) }
    if ($slugMatches.Count -gt 1) { return $null }

    $aliasMatches = [System.Collections.Generic.List[object]]::new()
    foreach ($repoName in (Get-WtwPropertyNames -Object $repos)) {
        $repo = $repos.$repoName
        $repoAliasList = Get-WtwRepoAliases $repo
        foreach ($alias in @($repoAliasList)) {
            if ($alias -and (ConvertTo-WtwCmuxGroupSlug -Value ([string]$alias)) -eq $repoSlug) {
                [void]$aliasMatches.Add([PSCustomObject]@{
                        RepoName      = $repoName
                        RepoEntry     = $repo
                        TaskName      = $null
                        WorktreeEntry = $null
                    })
                break
            }
        }
    }
    if ($aliasMatches.Count -eq 1) { return (ConvertTo-WtwTargetGoName -Target $aliasMatches[0]) }
    return $null
}

function Resolve-WtwCmuxLocalTargetFromGroupHeader {
    <#
    .SYNOPSIS
        Local target for a generated local group header workspace (``🍏SP/🛏️ chezmoi``).
    #>
    [CmdletBinding()]
    param([AllowNull()] $Workspace)

    if (-not $Workspace) { return $null }

    $ref = Get-WtwCmuxWorkspaceRef -Workspace $Workspace
    if (-not $ref) { return $null }

    $title = [string](Get-WtwCmuxWorkspaceName -Workspace $Workspace)
    $selfBadge = Get-WtwSelfBadge
    if (-not ($selfBadge -and $title -and ($title -eq $selfBadge -or $title.StartsWith("$selfBadge/", [System.StringComparison]::Ordinal)))) {
        return $null
    }

    try {
        $groups = @(Get-WtwCmuxWorkspaceGroups)
    } catch {
        return $null
    }

    foreach ($group in $groups) {
        if (-not $group.AnchorRef) { continue }
        if (-not [string]::Equals($group.AnchorRef, "$ref", [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        $fromKey = Resolve-WtwLocalTargetFromGroupKey -Key $group.Key
        if ($fromKey) { return $fromKey }
        break
    }

    $slash = $title.IndexOf('/')
    if ($slash -ge 0) {
        $rest = $title.Substring($slash + 1).Trim()
        if ($rest) {
            return (Resolve-WtwLocalTargetFromTitle -Title $rest)
        }
    }

    return $null
}

function Resolve-WtwCmuxLocalTargetFromWorkspace {
    <#
    .SYNOPSIS
        Recover a local wtw go-name from cmux workspace metadata when cwd is outside any repo.
    .DESCRIPTION
        Restored tabs and newly opened ``🌴 wtw`` tabs can start in ``$HOME`` or ``/tmp``
        when the workspace's focused tab drifted out of the repo. Checks, in order:
        1. ``WTW_LOCAL_NAME`` (process env or workspace env)
        2. Local group header (``🍏SP/<repo>``)
        3. Workspace description (``wtw: <target>``)
        4. Sidebar status (``cmux sidebar-state`` ``wtw=<target>``)
        5. Workspace title (exact/humanized/slug match against registry)
        6. Local workspace group membership (``wtw.group.self.<repo>``)
    #>
    [CmdletBinding()]
    param([AllowNull()] $Workspace)

    $envName = $env:WTW_LOCAL_NAME
    if (-not $envName -and $Workspace) {
        $envName = [string](Get-WtwCmuxObjectValue -Object $Workspace -Names @(
                'env.WTW_LOCAL_NAME',
                'environment.WTW_LOCAL_NAME',
                'workspace.env.WTW_LOCAL_NAME'
            ))
    }
    if ($envName) {
        $resolved = Resolve-WtwLocalTargetFromStatusValue -StatusValue $envName
        if ($resolved) { return $resolved }
    }

    if ($Workspace) {
        $fromHeader = Resolve-WtwCmuxLocalTargetFromGroupHeader -Workspace $Workspace
        if ($fromHeader) { return $fromHeader }

        $description = [string](Get-WtwCmuxObjectValue -Object $Workspace -Names @(
                'description', 'desc', 'subtitle', 'sidebar.description', 'status'
            ))
        $fromDesc = ConvertFrom-WtwCmuxLocalDescription -Description $description
        if ($fromDesc) {
            $resolved = Resolve-WtwLocalTargetFromStatusValue -StatusValue $fromDesc
            if ($resolved) { return $resolved }
        }
    }

    $wsRef = if ($Workspace) { Get-WtwCmuxWorkspaceRef -Workspace $Workspace } else { $env:CMUX_WORKSPACE_ID }
    if ($wsRef) {
        $sidebarStatus = Get-WtwCmuxSidebarWtwStatus -WorkspaceRef "$wsRef"
        if ($sidebarStatus) {
            $resolved = Resolve-WtwLocalTargetFromStatusValue -StatusValue $sidebarStatus
            if ($resolved) { return $resolved }
        }
    }

    if ($Workspace) {
        $title = [string](Get-WtwCmuxWorkspaceName -Workspace $Workspace)
        if ($title) {
            $resolved = Resolve-WtwLocalTargetFromTitle -Title $title
            if ($resolved) { return $resolved }
        }
    }

    if ($wsRef) {
        try {
            $groups = @(Get-WtwCmuxWorkspaceGroups)
        } catch {
            $groups = @()
        }
        foreach ($group in $groups) {
            $isMatch = ($group.AnchorRef -and [string]::Equals($group.AnchorRef, "$wsRef", [System.StringComparison]::OrdinalIgnoreCase)) -or
                (@($group.MemberRefs) | Where-Object { [string]::Equals("$_", "$wsRef", [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1)
            if (-not $isMatch) { continue }
            $resolved = Resolve-WtwLocalTargetFromGroupKey -Key $group.Key
            if ($resolved) { return $resolved }
        }
    }

    return $null
}

function Resolve-WtwCmuxCurrentLocalTarget {
    <#
    .SYNOPSIS
        Resolve the local wtw go-name for the current cmux tab (cwd, or workspace fallback).
    .DESCRIPTION
        Returns an object ``@{ Name = <go-name>; IsGroupHeader = <bool> }`` or ``$null``.
        When ``-PreferWorkspaceForGroupHeader`` is set, a generated local group header
        (``🍏SP/<repo>``) resolves to its group's repo even if its accidental cwd points
        at a different checkout.
    #>
    [CmdletBinding()]
    param([switch] $PreferWorkspaceForGroupHeader)

    $workspaceByRef = $null
    if ($PreferWorkspaceForGroupHeader -and $env:CMUX_WORKSPACE_ID) {
        try {
            $workspaceByRef = Get-WtwCmuxWorkspaceByRef -WorkspaceRef $env:CMUX_WORKSPACE_ID
        } catch {
            $workspaceByRef = $null
        }
        if ($workspaceByRef) {
            $fromHeader = Resolve-WtwCmuxLocalTargetFromGroupHeader -Workspace $workspaceByRef
            if ($fromHeader) {
                return [PSCustomObject]@{
                    Name          = $fromHeader
                    IsGroupHeader = $true
                }
            }
        }
    }

    $fromCwd = Resolve-WtwCurrentTarget
    if ($fromCwd) {
        return [PSCustomObject]@{
            Name          = $fromCwd
            IsGroupHeader = $false
        }
    }

    $workspace = $workspaceByRef
    if (-not $workspace) {
        try {
            $workspace = Get-WtwCmuxCurrentWorkspaceObject
        } catch {
            $workspace = $null
        }
    }

    $fromWorkspace = Resolve-WtwCmuxLocalTargetFromWorkspace -Workspace $workspace
    if ($fromWorkspace) {
        $isHeader = [bool]($workspace -and (Resolve-WtwCmuxLocalTargetFromGroupHeader -Workspace $workspace))
        return [PSCustomObject]@{
            Name          = $fromWorkspace
            IsGroupHeader = $isHeader
        }
    }

    return $null
}
