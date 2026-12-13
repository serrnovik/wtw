# Tab completion for wtw CLI
Register-ArgumentCompleter -Native -CommandName wtw -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)

    function Get-WtwRepoAliasesJson {
        param([psobject] $Repo)
        if ((Get-WtwPropertyNames -Object $Repo) -contains 'aliases' -and $Repo.aliases) {
            return @($Repo.aliases)
        }
        if ((Get-WtwPropertyNames -Object $Repo) -contains 'alias' -and $Repo.alias) {
            return @($Repo.alias)
        }
        return @()
    }

    function Get-WtwWorktreePath {
        param([psobject] $WorktreeEntry, [string] $TaskFallback)
        if ($WorktreeEntry -and (Get-WtwPropertyNames -Object $WorktreeEntry) -contains 'path' -and $WorktreeEntry.path) {
            return [string]$WorktreeEntry.path
        }
        return $TaskFallback
    }

    function Build-WtwAllTargets {
        param([psobject] $Registry)
        $list = [System.Collections.Generic.List[object]]::new()
        foreach ($repoName in (Get-WtwPropertyNames -Object $Registry.repos)) {
            $repo = $Registry.repos.$repoName
            $aliases = @(Get-WtwRepoAliasesJson $repo)
            $mainTip = if ($repo.mainPath) { "$repoName → $([string]$repo.mainPath)" } else { "$repoName (main)" }
            $list.Add([ordered]@{ Name = $repoName; Tip = $mainTip })
            foreach ($a in $aliases) {
                if ($a) { $list.Add([ordered]@{ Name = [string]$a; Tip = $mainTip }) }
            }
            if ($repo.worktrees) {
                foreach ($task in (Get-WtwPropertyNames -Object $repo.worktrees)) {
                    $wt = $repo.worktrees.$task
                    $pathTip = Get-WtwWorktreePath -WorktreeEntry $wt -TaskFallback $task
                    $wtTip = "$repoName → $pathTip"
                    $list.Add([ordered]@{ Name = $task; Tip = $wtTip })
                    foreach ($a in $aliases) {
                        if ($a) {
                            $list.Add([ordered]@{ Name = "$a-$task"; Tip = $wtTip })
                        }
                    }
                    if ((Get-WtwPropertyNames -Object $wt) -contains 'aliases' -and $wt.aliases) {
                        foreach ($custom in @($wt.aliases)) {
                            if ($custom) {
                                $list.Add([ordered]@{ Name = [string]$custom; Tip = $wtTip })
                                $shell = ([string]$custom).Trim() -replace '\s+', '-'
                                if ($shell -and $shell -ne $custom) {
                                    $list.Add([ordered]@{ Name = $shell; Tip = $wtTip })
                                }
                            }
                        }
                    }
                }
            }
        }
        $seen = @{}
        foreach ($item in $list) {
            if (-not $seen.ContainsKey($item.Name)) {
                $seen[$item.Name] = $true
                $item
            }
        }
    }

    function Build-WtwRepoFilterList {
        param([psobject] $Registry)
        $byName = @{}
        foreach ($repoName in (Get-WtwPropertyNames -Object $Registry.repos)) {
            $repo = $Registry.repos.$repoName
            if (-not $byName.ContainsKey($repoName)) {
                $byName[$repoName] = @{ Name = $repoName; Tip = "repo $repoName" }
            }
            foreach ($a in (Get-WtwRepoAliasesJson $repo)) {
                if ($a -and -not $byName.ContainsKey([string]$a)) {
                    $byName[[string]$a] = @{ Name = [string]$a; Tip = "alias → $repoName" }
                }
            }
        }
        return @($byName.Values)
    }

    function Filter-WtwMatches {
        param(
            [object[]] $Items,
            [string] $Word
        )
        if ([string]::IsNullOrWhiteSpace($Word)) {
            return $Items | Sort-Object -Property Name
        }
        $esc = [WildcardPattern]::Escape($Word)
        $hit = $Items | Where-Object { $_.Name -like "$esc*" -or $_.Name -like "*$esc*" }
        $prefix = @($hit | Where-Object { $_.Name -like "$esc*" } | Sort-Object -Property Name)
        $rest = @($hit | Where-Object { $_.Name -notlike "$esc*" } | Sort-Object -Property Name)
        return @($prefix + $rest)
    }

    $elems = @($commandAst.CommandElements)
    $registryPath = Join-Path $HOME '.wtw' 'registry.json'

    # VS Code family shortcuts come from the shared table so this list cannot
    # drift from what Resolve-WtwEditorCommand actually accepts.
    $familyNames = @(Get-WtwEditorFamily | ForEach-Object { $_.Prefixes } | ForEach-Object { $_ })

    $knownSubcommands = @(
        (Get-WtwCliCommandNames)
        '__resolve', '__resolve_json', '__export_json', '__aliases', '__commands', '__hosts', '__shell_state'
    )

    $targetSubcommands = @(
        'go', 'open', 'info', 'show', 'remove', 'rm', 'unregister', 'unreg', 'edit', 'rename', 'ren', 'sync', 'color',
        'chatgpt', 'cgpt', 'sbx', 'run', 'connect', 'conn', 'ssh'
    ) + $familyNames + @(
        'sourcegit', 'sgit', 'sg',
        'codex', 'droid', 'factory', 'claude', 'cowork', 'claudecode', 'ccode', 't3', 't3code',
        'cmux', 'cm', 'wmux', 'wm', 'wave', 'wv', 'herdr', 'hd', 'workmux', 'wmx',
        'ss', 'superset', 'supersetsh',
        'workspace', 'ws'
    )

    # `--on <host>` value completion (`--at` is the same flag).
    if ($elems.Count -ge 2) {
        $prevToken = $elems[$elems.Count - 2].Extent.Text
        $importFrom = ($prevToken -ieq '--from') -and (@($elems | ForEach-Object { $_.Extent.Text }) -contains 'import')
        if ($prevToken -ieq '--on' -or $prevToken -ieq '--at' -or $importFrom) {
            Get-WtwHostNames | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', "remote host $_")
            }
            return
        }
    }

    # First token after wtw: subcommand (or refine partial)
    if ($elems.Count -lt 2) {
        $subcommands = @(
            @{ Name = 'init';   Tip = 'Register current repo in wtw' }
            @{ Name = 'add';    Tip = 'Add existing repo/worktree to registry' }
            @{ Name = 'create'; Tip = 'Create worktree + workspace' }
            @{ Name = 'import'; Tip = 'Check out a worktree from another machine' }
            @{ Name = 'list';   Tip = 'List registered worktrees' }
            @{ Name = 'info';   Tip = 'Show full details for a repo or worktree' }
            @{ Name = 'show';   Tip = 'Alias for info' }
            @{ Name = 'go';     Tip = 'Switch to worktree' }
            @{ Name = 'open';   Tip = 'Open workspace in editor' }
            @{ Name = 'remove'; Tip = 'Remove worktree + workspace' }
            @{ Name = 'unregister'; Tip = 'Drop repo/worktree from wtw registry only' }
            @{ Name = 'unreg'; Tip = 'Alias for unregister' }
            @{ Name = 'edit'; Tip = 'Edit a registry record (name, task, aliases)' }
            @{ Name = 'rename'; Tip = 'Alias for edit' }
            @{ Name = 'ren';    Tip = 'Alias for edit' }
            @{ Name = 'clean';       Tip = 'Clean stale / extra git worktrees and merged branches' }
            @{ Name = 'agent';       Tip = 'Configure agentctl profile overlays' }
            @{ Name = 'skill';       Tip = 'Install AI skill into current repo' }
            @{ Name = 'sbx';         Tip = 'Launch AI sandbox with workspace folders mounted' }
            @{ Name = 'run';         Tip = 'With --on: run a wtw command on the remote' }
            @{ Name = 'connect';     Tip = 'With --on: ssh into a remote worktree' }
            @{ Name = 'chatgpt';     Tip = 'Open in ChatGPT (aliases: cgpt, codex)' }
            @{ Name = 'cgpt';        Tip = 'Open in ChatGPT' }
            @{ Name = 'codex';       Tip = 'Open in ChatGPT' }
            @{ Name = 'droid';       Tip = 'Open in Factory desktop app (alias: factory)' }
            @{ Name = 'factory';     Tip = 'Open in Factory desktop app' }
            @{ Name = 'claude';      Tip = 'Open Claude.ai app' }
            @{ Name = 'claudecode';  Tip = 'New Claude Code chat in the worktree (alias: ccode)' }
            @{ Name = 'cmux';        Tip = 'Open as a cmux workspace (also: wtw --on <host> cmux; wtw cmux reattach)' }
            @{ Name = 'wmux';        Tip = 'Open as a wmux workspace on Windows' }
            @{ Name = 'wave';        Tip = 'Open in a Wave Terminal block (wsh)' }
            @{ Name = 'herdr';       Tip = 'Open as a Herdr workspace (alias: hd)' }
            @{ Name = 'workmux';     Tip = 'Open as a workmux tmux window (alias: wmx)' }
            @{ Name = 't3';          Tip = 'Register + open a T3 Code project' }
            @{ Name = 'ss';          Tip = 'Find & open matching Superset workspace' }
            @{ Name = 'host';        Tip = 'Manage remote machines for --on' }
            @{ Name = 'help';        Tip = 'Show help' }
        )
        $prefix = $wordToComplete
        $subcommands | Where-Object { $_.Name -like "$prefix*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
        }
        return
    }

    $firstArg = $elems[1].Extent.Text
    if ($firstArg -notin $knownSubcommands) {
        $subMatches = @($knownSubcommands | Where-Object { $_ -like "$firstArg*" } | Select-Object -Unique)
        if ($subMatches.Count -gt 0) {
            $subMatches | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', "wtw $_")
            }
            return
        }
        if (-not (Test-Path $registryPath)) { return }
        $registry = Get-Content $registryPath -Raw | ConvertFrom-Json
        $targets = @(Build-WtwAllTargets $registry)
        $needle = if (-not [string]::IsNullOrWhiteSpace($wordToComplete)) { $wordToComplete } else { $firstArg }
        Filter-WtwMatches $targets $needle | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
        }
        return
    }

    $subCommand = $firstArg

    if (-not (Test-Path $registryPath)) { return }
    $registry = Get-Content $registryPath -Raw | ConvertFrom-Json

    # --repo / -f / --filter value
    if ($elems.Count -ge 3 -and $wordToComplete -notmatch '^-') {
        $prev = $elems[$elems.Count - 2].Extent.Text
        if (($prev -ieq '--repo' -or (($prev -ieq '-f' -or $prev -ieq '--filter') -and $subCommand -in @('list', 'ls'))) -and $subCommand -in @(
                'create', 'remove', 'rm', 'open', 'unregister', 'unreg', 'edit', 'rename', 'ren', 'sync', 'list', 'ls'
            )) {
            $repos = Build-WtwRepoFilterList $registry
            Filter-WtwMatches $repos $wordToComplete | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
            }
            return
        }
    }

    # wtw list [repoFilter]
    if ($subCommand -in @('list', 'ls')) {
        if ($elems.Count -ge 3 -and $elems[2].Extent.Text -notlike '-*') {
            $repos = Build-WtwRepoFilterList $registry
            Filter-WtwMatches $repos $wordToComplete | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
            }
            return
        }
        if ($elems.Count -eq 2 -and [string]::IsNullOrWhiteSpace($wordToComplete)) {
            $repos = Build-WtwRepoFilterList $registry
            Filter-WtwMatches $repos '' | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
            }
            return
        }
    }

    # wtw cmux reattach — reconnect a restored tab
    if ($subCommand -in @('cmux', 'cm') -and $elems.Count -eq 2) {
        $reattachTip = 'Reconnect this cmux tab after a restart'
        if ([string]::IsNullOrWhiteSpace($wordToComplete) -or 'reattach' -like "$wordToComplete*") {
            [System.Management.Automation.CompletionResult]::new('reattach', 'reattach', 'ParameterValue', $reattachTip)
        }
    }

    # Positional target
    if ($subCommand -in $targetSubcommands) {
        if ($elems.Count -ge 3 -and $elems[2].Extent.Text -notlike '-*') {
            $targets = @(Build-WtwAllTargets $registry)
            Filter-WtwMatches $targets $wordToComplete | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
            }
            return
        }
        if ($elems.Count -eq 2 -and [string]::IsNullOrWhiteSpace($wordToComplete)) {
            $targets = @(Build-WtwAllTargets $registry)
            Filter-WtwMatches $targets '' | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_.Name, $_.Name, 'ParameterValue', $_.Tip)
            }
            return
        }
    }

    if ($wordToComplete -like '-*' -or $wordToComplete -like '--*') {
        $flags = switch ($subCommand) {
            'init'   { @('--template', '--startup-script', '--startup-script-zsh', '--startup-script-bash', '--workspaces-dir', '--name', '--emoji', '--sourcegit-folder', '--no-sourcegit-folder') }
            'skill'  { @('--agent') }
            'add'    { @('--repo', '--task', '--branch', '--name', '--emoji', '--color', '--alias', '--sourcegit-folder', '--no-sourcegit-folder') }
            'create' { @('--name', '--emoji', '--folder', '--branch', '--adopt', '--no-branch', '--color', '--repo', '--open', '--from', '--gt-track', '--alias') }
            'import' { @('--from', '--via', '--dry-run', '--repo') }
            'clean'  { @('--dry-run', '--force', '--all', '--worktrees', '--linked', '--extra', '--branches') }
            'remove' { @('--repo', '--force') }
            'rm'     { @('--repo', '--force') }
            'delete' { @('--repo', '--force') }
            'del'    { @('--repo', '--force') }
            'unregister' { @('--repo', '--force') }
            'unreg'      { @('--repo', '--force') }
            'edit'       { @('--name', '--task', '--alias', '--key', '--emoji', '--sourcegit-folder', '--no-sourcegit-folder', '--repo', '--no-sync') }
            'rename'     { @('--name', '--task', '--alias', '--key', '--emoji', '--sourcegit-folder', '--no-sourcegit-folder', '--repo', '--no-sync') }
            'ren'        { @('--name', '--task', '--alias', '--key', '--emoji', '--sourcegit-folder', '--no-sourcegit-folder', '--repo', '--no-sync') }
            'open'   { @('--repo', '--editor', '--prompt', '--skip-restart') }
            'cursor' { @('--repo', '--skip-restart') }
            'code'   { @('--repo', '--skip-restart') }
            'chatgpt' { @('--repo', '--skip-restart') }
            'cgpt'   { @('--repo', '--skip-restart') }
            'codex'  { @('--repo', '--skip-restart') }
            'claudecode' { @('--repo', '--prompt') }
            'ccode'  { @('--repo', '--prompt') }
            'list'   { @('--repo', '--detailed', '-d', '--wide', '-a', '--all', '--prune', '-f', '--filter') }
            'ls'     { @('--repo', '--detailed', '-d', '--wide', '-a', '--all', '--prune', '-f', '--filter') }
            'sync'   { @('--all', '--repo', '--template', '--dry-run', '--color-source') }
            'color'  { @('--no-sync') }
            'sbx'    { @('--name', '--agent', '--template', '--writable', '--dry-run') }
            'install' { @('--skip-profile') }
            'update' { @('--check', '--yes', '--force') }
            'host'   { @('--alias', '--user', '--address', '--identity', '--port', '--wtw', '--pwsh', '--yes', '--exclude', '--emoji', '--label', '--separator') }
            'self'   { @('--emoji', '--label') }
            default  { @() }
        }
        $flags = @($flags) + @('--help', '-h', '--on', '--at')
        $flags | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterName', $_)
        }
    }
}
