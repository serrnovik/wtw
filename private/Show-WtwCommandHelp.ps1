function Show-WtwCommandHelp {
    param([string] $Command)

    $help = switch ($Command) {
        'init'        { @(
            'wtw init [aliases...]',
            'Initialise the *current repo* as a main repo in the wtw registry.',
            'Run this once, from inside the repo. Creates config + workspace template,',
            'picks a color for the main checkout, and registers aliases for `wtw go`.',
            'Use `wtw add` instead when the directory is an existing worktree.',
            '',
            'Options:',
            '  --template <alias|path>     Share workspace settings from another repo or file',
            '  --startup-script <name>     Script to run on session entry (overrides auto-detect)',
            '  --startup-script-zsh <name> Zsh-specific session script (e.g. start-session.zsh)',
            '  --startup-script-bash <name> Bash-specific session script',
            '  --workspaces-dir <path>     Override workspace files directory',
            '  --name <key>                Override the registry key',
            '  --emoji <prefix>            SourceGit / list / cmux / wmux / T3 prefix (e.g. 🎸 or "🎭 ☸️")',
            '                              Pass - / none to clear. Re-init keeps the existing value.',
            '  --sourcegit-folder          Put the main checkout in a SourceGit group folder',
            '  --no-sourcegit-folder       Do not create a folder (existing folders still collect worktrees)',
            '',
            'Session scripts are detected by extension:',
            '  .ps1  -> run with pwsh       (default for PowerShell sessions)',
            '  .zsh  -> sourced in zsh      .sh/.bash -> sourced in bash/zsh'
        ) }
        'add'         { @(
            'wtw add [path|task]',
            'Adopt an *existing-on-disk* git worktree with full wtw registration.',
            'For worktrees created by `git worktree add` outside wtw. Runs the same',
            'post-setup as `wtw create`: workspace file from template, color, pretty',
            'name, identity emoji, and cmux / Codex / Superset / SourceGit / agentctl',
            'registration. Does NOT create branches or touch the worktree directory.',
            'For the parent repo itself use `wtw init`.',
            '',
            'Arguments:',
            '  path    Worktree directory (default: current directory). A bare name from inside a worktree is the task.',
            '',
            'Options:',
            '  --repo <name>     Parent repo alias (auto-detected from the worktree .git pointer)',
            '  --task <name>     Registry key (default: folder name with the `<repo>_` prefix stripped)',
            '  --branch <name>   Override the branch name (default: auto-detected via git)',
            '  --name <pretty>   Display name (Superset workspace title, cmux entry, etc.)',
            '  --emoji <glyph>   Override the derived identity emoji (pass none / auto for derived)',
            '  --color <hex|name|random>',
            '                    Workspace color. Same input as `create --color`.',
            '  --alias a,b       Extra typed names for wtw go (spaces allowed)',
            '  --sourcegit-folder / --no-sourcegit-folder',
            '                    Create or skip a SourceGit group for the parent repo',
            '',
            'Examples:',
            '  wtw add update-routine --emoji ...',
            '  wtw add ../snowmain1_foo --task foo',
            '  cd ../snowmain1_foo ; wtw add --task foo --color "forest green"',
            '  wtw add ~/.t3/worktrees/snowmain1/t3code-ad4f13f1 --alias "onboarding video"',
            '  wtw add . --sourcegit-folder'
        ) }
        'create'      { @(
            'wtw create <task> [options]',
            'Create a worktree + workspace for a task. Default: new branch named <task>.',
            'Pass --branch <existing-ref> to adopt that branch instead — adoption is',
            'inferred automatically when the ref already exists (local or remote-tracking).',
            'All the usual logic (color, workspace file, registry, cmux/Superset/SourceGit)',
            'runs in both cases.',
            '',
            'Arguments:',
            '  task    Branch/task name for the worktree (used as registry key)',
            '',
            'Options:',
            '  --name <pretty>     Display name (shown in `list -d`; Superset workspace title)',
            '  --emoji <glyph>     Override the derived identity emoji (e.g. 🦔). none / auto = derived',
            '  --folder <name>     Folder suffix (default: <task>). e.g. --folder p2 → repo_p2',
            '  --branch <name>     Branch to use:',
            '                       - if the ref already exists (local or `origin/<name>`),',
            '                         the worktree adopts it (auto)',
            '                       - otherwise a new branch with that name is created',
            '                         starting from HEAD (or --from if given)',
            '  --adopt             Force-adopt the existing branch named <task> (no --branch needed).',
            '                      Alias: --no-branch (legacy).',
            '  --from <ref>        Start point for a *new* branch (branch/tag/SHA, or `current`',
            '                      = cwd worktree''s branch). Ignored when adopting.',
            '  --gt-track          After creating, run `gt track` to register with Graphite.',
            '  --color <hex|name|random>',
            '                      Workspace color. Hex (#rrggbb / rrggbb), palette name (e.g.',
            '                      "forest green", "navy"), or "random" (default).',
            '  --repo <alias>      Target repo when not auto-detected from cwd',
            '  --open              Open the workspace in the default editor after creating',
            '  --alias a,b         Extra typed names for wtw go (spaces allowed)',
            '',
            'Examples:',
            '  wtw create auth                                   # new branch + new worktree',
            '  wtw create my-feature --branch my-feature         # adopt existing local (auto)',
            '  wtw create my-feature --branch origin/my-feature  # adopt remote (creates tracking)',
            '  wtw create my-feature --adopt                     # same as --branch my-feature',
            '  wtw create p2 --folder p2 --branch some-long-existing-branch',
            '  wtw create initiative-016 --from MS-phase-5-swim-polish   # stack on another branch',
            '  wtw create auth --color "forest green"'
        ) }
        'import'      { @(
            'wtw import --from <host> <name>',
            'Check out a worktree that already exists on another machine.',
            'Both clones must share a git remote. The branch and commit come',
            'across, along with the color, emoji, pretty name, and aliases.',
            'If that branch is already checked out here, import stops.',
            'The name is the worktree on the other machine. When several local',
            'clones share that remote, import uses the one wtw tracks under that',
            'repo name or alias. --repo names a clone explicitly.',
            'Search ignores case when only one worktree matches.',
            '',
            'Arguments:',
            '  name    Same search as wtw go on that machine (task, alias, pretty name)',
            '',
            'Options:',
            '  --from <host>     Machine the worktree is on. Same matching as --on / --at',
            '                    (name, alias, or a unique prefix).',
            '  --repo <name>     Local clone to receive the worktree when several share',
            '                    that git remote.',
            '  --via <transport> tailscale | zerotier | mdns | lan',
            '  --dry-run         Show repo, branch, and commit without creating a worktree',
            '',
            'wtw --on <host> import <name> is the same command. Uncommitted files',
            'stay on the other machine. A local branch that is ahead of that commit,',
            'or has diverged from it, is left alone.',
            '',
            'Examples:',
            '  wtw import --from at auth',
            '  wtw import --from workstation "PF037 gamification" --dry-run',
            '  wtw --on at import auth'
        ) }
        'list'        { @('wtw list [repo] [-f|--filter <text>]', 'List registered repos and their worktrees.', '', 'Arguments:', '  repo    Exact repo name or alias (optional)', '', 'Options:', '  -f, --filter     Substring match on repo / alias / worktree / pretty name', '  -d, --detailed   Card layout with file links', '  --wide           Full aliases, paths, and branch names (no truncation)', '  -a, --all        Also list git worktrees wtw does not track yet (Kind untracked)', '  --prune          Remove entries git already removed without asking', '', 'A matching repo includes all of its worktrees. A matching worktree', 'keeps its parent repo row. `wtw list kul` still needs an exact repo;', 'use `wtw list -f kul` for kulissa-*.') }
        'ls'          { @('wtw list [repo] [-f|--filter <text>]', 'List registered repos and their worktrees.', '', 'Arguments:', '  repo    Exact repo name or alias (optional)', '', 'Options:', '  -f, --filter     Substring match on repo / alias / worktree / pretty name', '  -d, --detailed   Card layout with file links', '  --wide           Full aliases, paths, and branch names (no truncation)', '  -a, --all        Also list git worktrees wtw does not track yet (Kind untracked)', '  --prune          Remove entries git already removed without asking', '', 'A matching repo includes all of its worktrees. A matching worktree', 'keeps its parent repo row. `wtw list kul` still needs an exact repo;', 'use `wtw list -f kul` for kulissa-*.') }
        'info'        { @('wtw info <name>', 'Show full details for a repo or all its worktrees.', '', 'Arguments:', '  name    Anything wtw go accepts: repo alias, task name, alias-task combo, prefix, or fuzzy', '', 'Alias: wtw show') }
        'show'        { @('wtw info <name>', 'Show full details for a repo or all its worktrees.', '', 'Arguments:', '  name    Anything wtw go accepts: repo alias, task name, alias-task combo, prefix, or fuzzy', '', 'Alias: wtw show') }
        'go'          { @('wtw go <name>', 'Switch to a worktree (cd + session init).', '', 'Arguments:', '  name    Repo alias, task name, or alias-task combo') }
        'open'        { @('wtw open [name]', 'Open workspace in default editor.', '', 'Arguments:', '  name    Target to open (default: detected from cwd)', '', 'Falls back to opening the directory if no workspace file exists.') }
        'remove'      { @('wtw remove <task>', 'Remove a worktree and its workspace file.', '', 'Arguments:', '  task    Name of the worktree to remove') }
        'rm'          { @('wtw remove <task>', 'Remove a worktree and its workspace file.', '', 'Arguments:', '  task    Name of the worktree to remove') }
        'unregister'  { @('wtw unregister <name>', 'Remove a repo or worktree from the wtw registry only (no git/disk changes).', 'Pairs with: wtw init (main repo), wtw add (worktree listing). For full worktree teardown use wtw remove.', '', 'Arguments:', '  name    Repo alias, path, worktree, or alias-task', '', 'Options:', '  --repo <name>   Disambiguate when the same task exists in multiple repos', '  --force         Skip confirmation') }
        'unreg'       { @('wtw unregister <name>', 'Remove a repo or worktree from the wtw registry only (no git/disk changes).', 'Pairs with: wtw init (main repo), wtw add (worktree listing). For full worktree teardown use wtw remove.', '', 'Arguments:', '  name    Repo alias, path, worktree, or alias-task', '', 'Options:', '  --repo <name>   Disambiguate when the same task exists in multiple repos', '  --force         Skip confirmation') }
        { $_ -in 'edit', 'rename', 'ren' } {
            @(
                'wtw edit [name] [new-name] [options]',
                'Edit a registry record. Does not move git worktrees or rename branches.',
                'No flags: print the current record (cwd when name is omitted).',
                '',
                'Arguments:',
                '  name        Target (same resolution as wtw go). Default: cwd',
                '  new-name    Shorthand for --name',
                '',
                'Worktree options:',
                '  --name <pretty>   Display name (list/info, editor sidebars). Color circle is kept.',
                '  --task <key>      Registry key used by `wtw go` and aliases (sn-<key>)',
                '  --emoji <glyph>   Override the derived identity emoji. none / auto restores derived',
                '',
                'Repo options:',
                '  --alias a,b       Repo: replace typed aliases. Worktree: extra names',
                '                    (e.g. "onboarding video"). Pass - / none to clear worktree aliases',
                '  --name a,b        Same as --alias when the target is a repo',
                '  --key <name>      Registry key (also remaps color assignments)',
                '  --emoji <prefix>  Repo: SourceGit / list / cmux / wmux / T3 prefix',
                '                    Worktree: identity glyph override. Pass - / none / auto to clear',
                '  --sourcegit-folder / --no-sourcegit-folder',
                '                    Create or skip a SourceGit group folder',
                '',
                'Shared:',
                '  --repo <name>     Disambiguate when the same task exists in multiple repos',
                '  --no-sync         Skip workspace-file rewrite and SourceGit bookmark',
                '',
                'Aliases: wtw rename, wtw ren',
                '',
                'Examples:',
                '  wtw edit                         Show the current record',
                '  wtw edit auth --name "Login"     Change the worktree display name',
                '  wtw rename auth login            Same as --name login',
                '  wtw edit auth --task login       Retarget wtw go login',
                '  wtw edit snowmain1 --alias sn,sm Replace repo aliases',
                '  wtw edit snowmain1 --emoji 🎸     Prefix SourceGit / list / cmux / wmux names',
                '  wtw edit auth --emoji 🦔           Override the worktree identity glyph',
                '  wtw edit t3code-ad4f13f1 --alias "onboarding video"',
                '  wtw edit snowmain1 --sourcegit-folder'
            )
        }
        'workspace'   { @('wtw workspace <name>', 'Generate a workspace file only (no git worktree).', '', 'Arguments:', '  name    Target repo/worktree') }
        'ws'          { @('wtw workspace <name>', 'Generate a workspace file only (no git worktree).', '', 'Arguments:', '  name    Target repo/worktree') }
        'copy'        { @('wtw copy <name>', 'Create a standalone copy of workspace from template.', '', 'Arguments:', '  name    Target repo/worktree') }
        'sync'        { @('wtw sync [name] [--all]', 'Re-apply template settings to managed workspaces.', '', 'Arguments:', '  name    Target workspace (alias, task, or file path; default: detected from cwd)', '', 'Options:', '  --all               Sync all managed workspaces', '  --repo <name>       Limit --all to a specific repo', '  --template <path>   Override template source', '  --dry-run           Show what would be synced without writing', '  --color-source      json | workspace (single-file sync; skips interactive prompt)', '                      Default when omitted: prompt if interactive, else json-first', '', 'Examples:', '  wtw sync                  Sync current workspace', '  wtw sync proj-fix         Sync a specific workspace by name', '  wtw sync --all            Sync all registered workspaces', '  wtw sync --all --repo proj Sync all workspaces for one repo') }
        'color'       { @('wtw color [name] [hex|random]', 'Set or show the Peacock color for a workspace.', '', 'Arguments:', '  name     Target workspace (default: detected from cwd)', '  color    A hex color (rrggbb) or "random" for max contrast', '', 'Options:', '  --no-sync   Skip syncing the workspace file after color change', '', 'Examples:', '  wtw color                  Show color for current workspace', '  wtw color proj random      Pick a maximally contrasting color', '  wtw color my-task e05d44   Set a specific color', '', 'Note: # starts a comment in PowerShell. Either omit it', '  or quote it: ''#e05d44''') }
        'clean'       { @(
            'wtw clean [--worktrees] [--linked] [--branches] [--all] [--dry-run] [--force]',
            'Remove stale AI / detached / unregistered git worktrees, extra linked',
            'git worktrees (Fork / git worktree add), and leftover local branches',
            'that are already merged into the repo default branch (main/master).',
            '',
            'Options:',
            '  --worktrees   Stale AI folders, detached HEADs, and extra git worktrees',
            '                that are not registered in wtw',
            '  --linked      Extra git worktrees on registered repos, including',
            '                wtw-tracked ones (alias: --extra)',
            '  --branches    Local branches fully merged into the default branch',
            '                (skips any branch still checked out in a worktree)',
            '  --all         worktrees + branches (does not include --linked)',
            '  --dry-run     List only',
            '  --force       Skip the all/none/1,3,5 picker',
            '',
            'With none of --worktrees / --linked / --branches / --all, asks which sweep to run.',
            '',
            'Examples:',
            '  wtw clean',
            '  wtw clean --linked --dry-run',
            '  wtw clean --branches --dry-run',
            '  wtw clean --all --force'
        ) }
        'self'        { @(
            'wtw self [--emoji <char>] [--label <short>]',
            'Alias of `wtw host self`. Sets this machine''s cmux group badge',
            '(🍏SP in 🍏SP/🎸 snowmain1). Omit both flags to print the current badge.'
        ) }
        { $_ -in 'version', '--version', '-v' } {
            @(
                'wtw --version',
                'Print the running module version and where it was loaded from.',
                'Aliases: wtw -v, wtw version'
            )
        }
        'host'        { @(
            'wtw host [list|self|show|discover|add|remove|sync|trust|test] [name] [options]',
            'Manage the remote machines `wtw --on <host>` can open worktrees on.',
            '',
            'Hosts live in ~/.wtw/config.json and are mirrored into ~/.ssh/config.d/wtw,',
            'because the editor''s Remote-SSH extension resolves hosts through the ssh',
            'client rather than through wtw.',
            '',
            'Subcommands:',
            '  list              This machine''s cmux badge, then one line per remote host',
            '  self              Local machine badge for cmux groups (🍏SP/🎸 snowmain1)',
            '                    --emoji <char> and --label <short>; omit both to show',
            '                    Alias: wtw self',
            '  show [name]       Full config: every candidate, its transport and whether',
            '                    it is up, which one is active, and ssh-config conflicts',
            '  discover          Register machines found on your tailnet (Tailscale)',
            '                    --yes to skip the prompt, --exclude a,b to ignore for good',
            '  add <name>        Add or update a host, then sync ssh config',
            '                    and register a cmux project (`wtw remote: <name>`)',
            '  remove <name>     Drop a host, then sync ssh config',
            '  sync              Re-probe addresses, rewrite ~/.ssh/config.d/wtw,',
            '                    and refresh cmux remote projects',
            '  trust <name>      Show host-key fingerprints, then add to known_hosts',
            '  test <name>       Probe addresses, ssh config, and the remote wtw',
            '',
            'Transports are detected from the address itself:',
            '  tailscale  *.ts.net or 100.64.0.0/10      mdns   *.local',
            '  zerotier   a subnet this machine joined   lan    RFC1918 address',
            '',
            'Options for add:',
            '  --alias a,b            Short names (wtw --on at ...)',
            '  --user <u>             SSH user',
            '  --address <ip|dns>     HostName for ssh',
            '  --identity <path>      IdentityFile (also sets IdentitiesOnly)',
            '  --port <n>             SSH port',
            '  --platform <p>         windows | linux | macos  (drives remote path translation)',
            '  --wtw <cmd>            Command used to invoke wtw remotely (default: wtw)',
            '  --pwsh <path>          Explicit pwsh path, when the probe list misses it',
            '  --emoji <char>         Per-machine emoji for terminal titles (e.g. a snowflake)',
            '  --label <short>        Short machine label (default: shortest alias, upper-cased)',
            '  --separator <s>        Between label and worktree (default: "."; try " " or "")',
            '  --via <transport>      Prefer tailscale|zerotier|mdns|lan (default: any).',
            '                         A preference reorders the candidates; it never makes',
            '                         the host unreachable when that transport is down.',
            '',
            'Only the options you pass are written, so `wtw host add x --platform windows`',
            'is a targeted edit rather than a reset of the other fields.',
            '',
            'Example:',
            '  wtw host add workstation --alias at --user dev --address 192.168.1.10 \',
            '      --identity ~/.ssh/id_ed25519_workstation --platform windows'
        ) }
        'agent'       { @('wtw agent profile set <repo> <profile>', 'Configure which agentctl profile wtw create applies for a repo.', '', 'Examples:', '  wtw agent profile set snowmain1 solo', '  wtw agent profile default team', '  wtw agent profile get snowmain1', '  wtw agent profile list') }
        'install'     { @('wtw install', 'Install or update wtw globally to ~/.wtw/module/.', '', 'Options:', '  --skip-profile  Skip modifying shell profile') }
        'update'      { @(
            'wtw update [--check] [--yes] [--force]',
            'Replace ~/.wtw/module with the latest PowerShell Gallery release.',
            'Different from `wtw install`, which copies this checkout.',
            '',
            'Options:',
            '  --check   Report current vs published versions; change nothing',
            '  --yes     Install without prompting',
            '  --force   Reinstall even when the versions already match'
        ) }
        'reload'      { @(
            'wtw reload [--check]',
            'Re-import wtw in this PowerShell session so in-memory functions match',
            'the files on disk. Use after `wtw update` / `wtw install` in another',
            'window, or when this session still has an older copy loaded.',
            '',
            'wtw also does this automatically on the next command when the copy',
            'you imported is older than the files next to it (typically',
            '~/.wtw/module after an in-place update). A checkout that is older',
            'than the install is not yanked automatically; run `wtw reload`.',
            '',
            'Options:',
            '  --check   Print loaded vs on-disk vs installed versions',
            '',
            'Skip the automatic check: WTW_NO_SESSION_RELOAD=1',
            'Keep a checkout loaded:   WTW_USE_REPO_MODULE=1'
        ) }
        'skill'       { @('wtw skill [--agent claude|agents|all]', 'Install the wtw AI skill into the current repo.', '', 'Copies skill definitions so AI agents (Claude, Codex, Cursor, Gemini)', 'can discover and use wtw commands.', '', 'Options:', '  --agent claude    Claude Code only (.claude/skills/)', '  --agent agents    Cross-agent format (.agents/skills/)', '  --agent all       Both (default)') }
        { $_ -in 'claudecode', 'ccode' } {
            @('wtw claudecode [name] [--prompt <text>]', 'Start a new Claude Code chat in the Claude desktop app, rooted at the target.', '', 'Arguments:', '  name    Target to open (default: detected from cwd)', '', 'Options:', '  --prompt <text>   Pre-fill the new chat''s composer (not submitted)', '', 'Uses the app''s claude://code/new deep link. The desktop app names sessions', 'itself (auto-titled from the first message, renameable in the UI), so wtw', 'cannot set a chat title the way it labels Cursor/ChatGPT projects.', '', 'Use `wtw claude` to just bring the Claude app forward instead.')
        }
        { $_ -in 'cmux', 'cm' } {
            @(
                'wtw cmux [name]',
                'Open a target as a local cmux workspace (alias: cm).',
                '',
                'Arguments:',
                '  name    Target to open (default: detected from cwd)',
                '',
                'Main-repo titles use the registry key plus the optional repo --emoji',
                '(e.g. 🎸 snowmain1). Worktrees compose repo + worktree glyphs',
                '(e.g. 🎸🦔 auth).',
                '',
                'With --on / --at the cmux window stays on this machine and opens two',
                'SSH tabs (🌴 wtw + pwsh), the same session as `wtw --on <host> go [name]`.',
                'Further 🌴 wtw / pwsh actions in that workspace SSH to the same target.',
                'Omit the name to land in the remote home directory.',
                '',
                'Each open lands in a cmux sidebar group per machine/project:',
                '  🍏SP/🎸 snowmain1          local snowmain1 worktrees',
                '  🧊AT/🎭 kulissa-landing   remote AT worktrees in that repo',
                'Set this machine''s badge with `wtw host self --emoji 🍏 --label SP`.',
                '',
                'Each configured host is also registered as a cmux Command Palette /',
                'sidebar project (`wtw remote: <host>`). `wtw --on <host>` with no',
                'subcommand opens that project.',
                '',
                'After a cmux restart the tab title comes back but the SSH / wtw',
                'session does not. Each tab wtw opens registers a resume command',
                '(`cmux surface resume set --kind wtw`). Approve it once: right-click',
                'the tab → Resume Commands → Auto-Restore. Tabs opened before 0.2.53:',
                '  wtw cmux reattach',
                '',
                'Examples:',
                '  wtw cmux snowmain1',
                '  wtw cmux reattach',
                '  wtw --on at',
                '  wtw --on at cmux',
                '  wtw --at workstation cmux auth --via tailscale'
            )
        }
        { $_ -in 'wmux', 'wm' } {
            @(
                'wtw wmux [name]',
                'Open a target as a wmux workspace on Windows (alias: wm).',
                '',
                'Arguments:',
                '  name    Target to open (default: detected from cwd)',
                '',
                'Main-repo titles use the registry key plus the optional repo --emoji',
                '(e.g. 🎸 snowmain1). Worktrees compose repo + worktree glyphs',
                'plus the form name (e.g. 🎸🐕 NTB real dogfood) — dashes in derived',
                'slugs become spaces unless you passed --name. Existing tabs are',
                'matched by cwd, renamed to that title, and selected so the',
                'workspace is visible.'
            )
        }
        { $_ -in 'wave', 'wv' } {
            @(
                'wtw wave [name]',
                'Open a target as a Wave Terminal block (alias: wv).',
                '',
                'Arguments:',
                '  name    Target to open (default: detected from cwd)',
                '',
                'Run it from a Wave terminal: wsh only reaches the app through the',
                'token Wave injects into its own shells. wsh cannot create Wave',
                'workspaces or tabs, so the target opens as a terminal block in the',
                'current tab via `wsh term <path>`. A block already rooted at the',
                'target is focused instead. The block is titled with the wtw name',
                '(e.g. 🎸🐕 NTB real dogfood) and its frame tinted with the',
                'worktree color.'
            )
        }
        { $_ -in 'herdr', 'hd' } {
            @(
                'wtw herdr [name]',
                'Open a target as a Herdr workspace (alias: hd).',
                '',
                'Arguments:',
                '  name    Target to open (default: detected from cwd)',
                '',
                'Herdr is an agent multiplexer whose sidebar shows which agent is',
                'working, blocked or done. A workspace with a pane already rooted at',
                'the target is relabelled with the wtw name and focused; otherwise',
                '`herdr workspace create --cwd <path> --label <name>` opens one.',
                'With no Herdr server running, wtw starts `herdr` in a new Ghostty',
                'window at the target. Herdr has no workspace color, so the color',
                'emoji in the name stands in for it.'
            )
        }
        { $_ -in 'workmux', 'wmx' } {
            @(
                'wtw workmux [name]',
                'Open a target as a workmux tmux window (alias: wmx).',
                '',
                'Arguments:',
                '  name    Target to open (default: detected from cwd)',
                '',
                'workmux pairs git worktrees with tmux windows and adds an agent',
                'status sidebar (`workmux sidebar`) and dashboard. It reads `git',
                'worktree list`, so wtw runs `workmux open <dir-name>` from the',
                'target: it switches to the existing `wm-<dir>` window or creates',
                'one. With no tmux server running, wtw starts a tmux session in a',
                'new Ghostty window first.'
            )
        }
        { $_ -in 't3', 't3code' } {
            @('wtw t3 [name]', 'Register a target as a T3 Code project, then launch T3 Code.', '', 'Arguments:', '  name    Target to register (default: detected from cwd)', '', 'T3 Code ships no CLI and no folder-open deep link, so wtw cannot tell a', 'running app to open a directory. Instead it appends the project to T3''s', 'event store under the wtw pretty name, so the worktree is already in the', 'sidebar when the app comes up.', '', 'Registration only runs while T3 Code is stopped — its server owns the', 'store while running. When it is up, wtw points T3''s "Add project starts', 'in" setting at the worktree instead.', '', 'T3 Code has no project color, so `wtw color` does not reach it.')
        }
        default {
            # Check if it's an editor command
            $resolved = Resolve-WtwEditorCommand $Command
            if ($resolved) {
                $displayName = if ($resolved -is [hashtable]) { $resolved.appName } else { $resolved }
                @("wtw $Command [name]", "Open workspace/directory in $displayName.", '', 'Arguments:', '  name    Target to open (default: detected from cwd)', '', 'Falls back to opening the directory if no workspace file exists.')
            } else {
                $null
            }
        }
    }

    if ($help) {
        Write-WtwHost ''
        Write-WtwHost "  $($help[0])" -ForegroundColor Cyan
        for ($i = 1; $i -lt $help.Count; $i++) {
            Write-WtwHost "  $($help[$i])"
        }
        Write-WtwHost ''
    } else {
        Invoke-Wtw
    }
}
