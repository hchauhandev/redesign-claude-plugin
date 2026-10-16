#Requires -Version 7
<#
Runs Fusion2 locally for the redesign workflow without Visual Studio, fully apart from the developer's own runs.
The runner builds its own five APIs and its web app from the redesign worktree and starts them on its own ports,
so Visual Studio (IIS Express ports 17161 and 443xx) and other worktree runners can run any branch at the same time.
Two web instances share the runner's APIs: the redesigned UI and the classic UI (flag forced off).

Commands:
  setup          create the redesign worktree on its own local branch tracking origin/<branch>, keep a runner copy of the
                 developer's appsettings (taken once), mark the worktree as owned by the runner, write app.json
  sync           rebase the worktree branch onto origin/<branch> (appsettings-safe), then apply the runner's appsettings
  refresh-config re-copy the developer's appsettings into the runner copy (only when the developer asks)
  build          build the web app (and the APIs with -All) into the run folder
  start          start the runner's APIs, then both web instances
  restart        stop the web instances, rebuild the web app, start them again (-All: the APIs too)
  stop           stop every process this script started
  status         probe every runner service URL
  logs           show the tail of a log (-Name web|classic|<api>, -Tail N, -Grep pattern)
  snapshot       record checksums of the drop's files (-Files a,b,...) after the self-check
  guard          before a commit: fail if any changed file is outside -Files, or a snapshotted file changed since
The worktree never checks out <branch> itself, so the developer's main checkout stays free to use it.
Push from the worktree with: git push origin HEAD:<branch>
#>
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('setup', 'sync', 'refresh-config', 'build', 'start', 'restart', 'stop', 'status', 'logs', 'snapshot', 'guard')]
    [string]$Command,
    [string]$Repo = (Get-Location).Path,
    [switch]$All,
    [string]$Name = 'web',
    [int]$Tail = 120,
    [string]$Grep,
    [string[]]$Files = @()
)

$ErrorActionPreference = 'Stop'
$ConfigPath = Join-Path $Repo '.claude/redesign/app.json'
$LayoutVersion = 2
$OwnerFile = '.fusion-redesign-owner'

function Get-DefaultApis {
    @(
        @{ name = 'webapi';  setting = 'WebApiUrl';     project = 'Fusion2.WebApi/Fusion2.WebApi.csproj';         url = 'http://localhost:46161' },
        @{ name = 'plan';    setting = 'PlanApiUrl';    project = 'Plan.Api/Plan.Api.csproj';                     url = 'https://localhost:46366' },
        @{ name = 'project'; setting = 'ProjectApiUrl'; project = 'Project.API/Project.API.csproj';               url = 'https://localhost:46391' },
        @{ name = 'task';    setting = 'TaskApiUrl';    project = 'Task.API/Task.API.csproj';                     url = 'https://localhost:46374' },
        @{ name = 'common';  setting = 'CommonApiUrl';  project = 'CommonServices.Api/CommonServices.Api.csproj'; url = 'https://localhost:46377' })
}

function Get-DefaultConfig {
    [ordered]@{
        layoutVersion = $LayoutVersion
        branch        = '909-ui-redesign'
        localBranch   = 'redesign-runner'
        worktree      = 'C:/fx/redesign'
        runRoot       = 'C:/fx/run'
        configDir     = 'C:/fx/run/config'
        redesignFlags = @('UseRedesignedUiLayout', 'UseRedesignedPlanningLayout')
        appsettingsToCopy = @(
            'FusionWebApp/appsettings.json', 'Fusion2.WebApi/appsettings.json', 'Plan.Api/appsettings.json',
            'Project.API/appsettings.json', 'Task.API/appsettings.json', 'CommonServices.Api/appsettings.json',
            'BackgroundServices/appsettings.json')
        apis          = Get-DefaultApis
        web           = @{
            project     = 'FusionWebApp/Fusion2.WebApplication.csproj'
            contentRoot = 'FusionWebApp'
            redesignUrl = 'https://localhost:46340'
            classicUrl  = 'https://localhost:46341'
            healthPath  = '/Identity/Account/Login'
        }
    }
}

function Save-Config($cfg) {
    $cfg | ConvertTo-Json -Depth 5 | Set-Content $ConfigPath
}

# app.json written by an older runner shared the Visual Studio ports; move it onto the runner's own layout once.
function Update-ConfigLayout($cfg) {
    if ($cfg.PSObject.Properties['layoutVersion'] -and $cfg.layoutVersion -ge $LayoutVersion) { return $cfg }
    $defaults = Get-DefaultConfig
    foreach ($key in @('localBranch', 'configDir')) {
        if (-not $cfg.PSObject.Properties[$key]) { $cfg | Add-Member $key $defaults[$key] }
    }
    $cfg.apis = $defaults.apis | ForEach-Object { [pscustomobject]$_ }
    $cfg.web.redesignUrl = $defaults.web.redesignUrl
    $cfg.web.classicUrl = $defaults.web.classicUrl
    if ($cfg.PSObject.Properties['layoutVersion']) { $cfg.layoutVersion = $LayoutVersion } else { $cfg | Add-Member layoutVersion $LayoutVersion }
    Save-Config $cfg
    Write-Host "app.json moved to the runner's own ports (APIs 46161/46366/46391/46374/46377, web 46340/46341) and config folder $($cfg.configDir)"
    return $cfg
}

function Get-Config {
    if (-not (Test-Path $ConfigPath)) { throw "Missing $ConfigPath. Run: fusion-app.ps1 setup -Repo <Fusion2 checkout>" }
    $cfg = Update-ConfigLayout (Get-Content $ConfigPath -Raw | ConvertFrom-Json)
    if (-not $cfg.PSObject.Properties['redesignFlags']) { $cfg | Add-Member redesignFlags (Get-DefaultConfig).redesignFlags }
    $cfg
}

# The global flag owns the chrome; each module flag (UseRedesigned<Module>Layout) owns that module's screens.
# The redesigned instance turns every flag on, the classic instance turns every flag off.
function Get-FlagEnv($cfg, [bool]$On) {
    $vars = Get-ServiceEnv $cfg
    foreach ($flag in $cfg.redesignFlags) { $vars["ApplicationSettings__$flag"] = $(if ($On) { 'true' } else { 'false' }) }
    return $vars
}

function Test-LocalBranch([string]$Dir, [string]$Branch) {
    & git -C $Dir show-ref --verify --quiet "refs/heads/$Branch"
    return $LASTEXITCODE -eq 0
}

function Set-RunnerBranch($cfg) {
    $wt = $cfg.worktree
    $local = $cfg.localBranch
    $current = & git -C $wt branch --show-current
    if ($current -ne $local) {
        if ($current -and $current -ne $cfg.branch) { throw "worktree $wt is on '$current'; expected '$local' or '$($cfg.branch)'. Move it by hand." }
        if (Test-LocalBranch $wt $local) {
            & git -C $wt merge-base --is-ancestor $local HEAD
            if ($LASTEXITCODE -ne 0) { throw "branch $local already exists and is not an ancestor of the worktree HEAD; reconcile it by hand" }
        }
        & git -C $wt switch -q -C $local
        if ($LASTEXITCODE -ne 0) { throw "could not move worktree $wt onto $local" }
        Write-Host "worktree moved from $(if ($current) { $current } else { 'detached HEAD' }) to $local (commits and uncommitted changes kept)"
    }
    & git -C $wt branch -q --set-upstream-to "origin/$($cfg.branch)" $local
    if ($LASTEXITCODE -ne 0) { throw "could not set upstream of $local to origin/$($cfg.branch)" }
}

function Set-Owner($cfg) {
    $wt = $cfg.worktree
    Set-Content (Join-Path $wt $OwnerFile) "Owned by the fusion-redesign runner. Other sessions and tools must not edit files in this folder; work in your own checkout or worktree instead."
    $exclude = Join-Path (& git -C $wt rev-parse --path-format=absolute --git-common-dir) 'info/exclude'
    if (-not (Test-Path $exclude) -or -not (Select-String -Path $exclude -SimpleMatch $OwnerFile -Quiet)) {
        Add-Content $exclude $OwnerFile
    }
}

function Save-ConfigFromRepo($cfg) {
    foreach ($f in $cfg.appsettingsToCopy) {
        $target = Join-Path $cfg.configDir $f
        New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
        Copy-Item (Join-Path $Repo $f) $target -Force
    }
    Write-Host "runner appsettings copied from $Repo into $($cfg.configDir)"
}

function Set-WorktreeConfig($cfg) {
    foreach ($f in $cfg.appsettingsToCopy) {
        $source = Join-Path $cfg.configDir $f
        if (-not (Test-Path $source)) { throw "missing $source; run: fusion-app.ps1 refresh-config -Repo <Fusion2 checkout>" }
        Copy-Item $source (Join-Path $cfg.worktree $f) -Force
    }
}

# Every runner process gets the runner's API URLs, so nothing it starts ever calls a Visual Studio or other runner's service.
function Get-ServiceEnv($cfg) {
    $vars = @{}
    foreach ($a in $cfg.apis) { $vars["ApplicationSettings__$($a.setting)"] = $a.url.TrimEnd('/') + '/api/' }
    return $vars
}

function Test-Url([string]$Url, [int]$TimeoutSec = 10) {
    try {
        $r = Invoke-WebRequest -Uri $Url -SkipCertificateCheck -TimeoutSec $TimeoutSec -MaximumRedirection 0 -SkipHttpErrorCheck
        return [int]$r.StatusCode
    } catch { return 0 }
}

function Get-PortOwner([string]$Url) {
    $port = ([Uri]$Url).Port
    $c = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return [int]$c.OwningProcess } else { return 0 }
}

function Get-Pids($cfg) {
    $p = Join-Path $cfg.runRoot 'pids.json'
    if (Test-Path $p) { Get-Content $p -Raw | ConvertFrom-Json -AsHashtable } else { @{} }
}

function Save-Pids($cfg, $pids) {
    $pids | ConvertTo-Json | Set-Content (Join-Path $cfg.runRoot 'pids.json')
}

# A saved pid counts only while that process still runs a dll from this runner's bin folder; Windows reuses pids.
function Test-RunnerPid($cfg, [int]$ProcessId) {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    if (-not $p -or -not $p.CommandLine) { return $false }
    $bin = (Join-Path $cfg.runRoot 'bin').Replace('/', '')
    return $p.CommandLine.Replace('/', '').Contains($bin)
}

function Test-OwnProcess($cfg, [string]$Key) {
    $pids = Get-Pids $cfg
    if (-not $pids.ContainsKey($Key)) { return $false }
    return Test-RunnerPid $cfg $pids[$Key]
}

function Assert-PortFree($cfg, [string]$Key, [string]$Url) {
    $owner = Get-PortOwner $Url
    if ($owner -ne 0) {
        throw "port $(([Uri]$Url).Port) for $Key is held by pid $owner, which this runner did not start. Free it or change the port in $ConfigPath; the runner never shares ports."
    }
}

function Invoke-Build($cfg, [string]$Project, [string]$OutName) {
    $out = Join-Path $cfg.runRoot "bin/$OutName"
    $log = Join-Path $cfg.runRoot "logs/build-$OutName.log"
    Write-Host "build $OutName -> $out"
    & dotnet build (Join-Path $cfg.worktree $Project) -o $out -nologo -v q *> $log
    if ($LASTEXITCODE -ne 0) {
        Get-Content $log | Select-String -Pattern ' error ' | Select-Object -First 30 | ForEach-Object { Write-Host $_ }
        throw "build failed for $OutName, see $log"
    }
    $warn = (Get-Content $log | Select-String -Pattern ' warning ').Count
    Write-Host "  ok ($warn warning lines, log $log)"
}

function Start-FusionProcess($cfg, [string]$Key, [string]$Dll, [string]$Url, [string]$ContentRoot, [hashtable]$Env) {
    Assert-PortFree $cfg $Key $Url
    $pids = Get-Pids $cfg
    $logOut = Join-Path $cfg.runRoot "logs/$Key.log"
    $logErr = Join-Path $cfg.runRoot "logs/$Key.err.log"
    $saved = @{}
    $Env['ASPNETCORE_ENVIRONMENT'] = 'Development'
    foreach ($k in $Env.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
    try {
        $proc = Start-Process -FilePath 'dotnet' -ArgumentList @($Dll, '--urls', $Url, '--contentRoot', $ContentRoot) `
            -WorkingDirectory $ContentRoot -RedirectStandardOutput $logOut -RedirectStandardError $logErr -WindowStyle Hidden -PassThru
    } finally {
        foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    }
    $pids[$Key] = $proc.Id
    Save-Pids $cfg $pids
    Write-Host "start $Key pid $($proc.Id) on $Url"
}

function Stop-Key($cfg, [string]$Key) {
    $pids = Get-Pids $cfg
    if ($pids.ContainsKey($Key)) {
        if (Test-RunnerPid $cfg $pids[$Key]) {
            try { Stop-Process -Id $pids[$Key] -Force -ErrorAction Stop; Write-Host "stop $Key pid $($pids[$Key])" } catch { }
        }
        $pids.Remove($Key)
        Save-Pids $cfg $pids
    }
}

function Wait-Healthy([string]$Url, [int]$Seconds = 180) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        $code = Test-Url $Url 15
        if ($code -ge 200 -and $code -lt 500) { return $code }
        Start-Sleep -Seconds 3
    }
    return 0
}

function Start-Apis($cfg) {
    foreach ($a in $cfg.apis) {
        if (Test-OwnProcess $cfg $a.name) { Write-Host "running $($a.name) on $($a.url)"; continue }
        $dll = Get-ChildItem (Join-Path $cfg.runRoot "bin/$($a.name)") -Filter "$([IO.Path]::GetFileNameWithoutExtension($a.project)).dll" -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $dll) { throw "API $($a.name) is not built; run: fusion-app.ps1 build -All" }
        Start-FusionProcess $cfg $a.name $dll.FullName $a.url (Join-Path $cfg.worktree (Split-Path $a.project)) (Get-ServiceEnv $cfg)
    }
    foreach ($a in $cfg.apis) {
        $deadline = (Get-Date).AddSeconds(120)
        while ((Get-PortOwner $a.url) -eq 0 -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 2 }
        if ((Get-PortOwner $a.url) -eq 0) { throw "API $($a.name) did not open $($a.url); see logs -Name $($a.name).err" }
    }
}

function Start-Web($cfg) {
    $dll = Join-Path $cfg.runRoot 'bin/web/Fusion2.WebApplication.dll'
    $root = Join-Path $cfg.worktree $cfg.web.contentRoot
    Start-FusionProcess $cfg 'web' $dll $cfg.web.redesignUrl $root (Get-FlagEnv $cfg $true)
    Start-FusionProcess $cfg 'classic' $dll $cfg.web.classicUrl $root (Get-FlagEnv $cfg $false)
    foreach ($u in @($cfg.web.redesignUrl, $cfg.web.classicUrl)) {
        $code = Wait-Healthy ($u + $cfg.web.healthPath)
        if ($code -eq 0) { throw "web instance $u did not become healthy; see logs" }
        Write-Host "healthy $u ($code)"
    }
}

function Get-ChangedFiles($cfg) {
    $ignored = @($cfg.appsettingsToCopy) + @($OwnerFile)
    & git -C $cfg.worktree status --porcelain --untracked-files=all | ForEach-Object { $_.Substring(3).Trim('"') -replace '^.* -> ', '' } |
        Where-Object { $ignored -notcontains $_ }
}

function Get-FileHashes($cfg, [string[]]$List) {
    $hashes = @{}
    foreach ($f in $List) {
        $path = Join-Path $cfg.worktree $f
        $hashes[$f] = if (Test-Path $path) { (Get-FileHash $path -Algorithm SHA256).Hash } else { 'deleted' }
    }
    return $hashes
}

switch ($Command) {
    'setup' {
        New-Item -ItemType Directory -Force (Split-Path $ConfigPath) | Out-Null
        if (-not (Test-Path $ConfigPath)) { Save-Config ([pscustomobject](Get-DefaultConfig)); Write-Host "wrote $ConfigPath" }
        $cfg = Get-Config
        New-Item -ItemType Directory -Force (Join-Path $cfg.runRoot 'logs'), (Join-Path $cfg.runRoot 'bin') | Out-Null
        & git -C $Repo fetch -q origin
        if ($LASTEXITCODE -ne 0) { throw 'git fetch failed' }
        if (-not (Test-Path (Join-Path $cfg.worktree '.git'))) {
            $start = if (Test-LocalBranch $Repo $cfg.localBranch) { @($cfg.localBranch) } else { @('-b', $cfg.localBranch, "origin/$($cfg.branch)") }
            & git -C $Repo -c core.longpaths=true worktree add $cfg.worktree @start
            if ($LASTEXITCODE -ne 0) { throw 'worktree add failed' }
            & git -C $cfg.worktree config core.longpaths true
        }
        Set-RunnerBranch $cfg
        if (-not (Test-Path (Join-Path $cfg.configDir $cfg.appsettingsToCopy[0]))) { Save-ConfigFromRepo $cfg }
        Set-WorktreeConfig $cfg
        Set-Owner $cfg
        Write-Host "worktree $($cfg.worktree) on $($cfg.localBranch) tracking origin/$($cfg.branch) (push with: git push origin HEAD:$($cfg.branch)); runner appsettings applied (never stage them)"
    }
    'sync' {
        $cfg = Get-Config
        $wt = $cfg.worktree
        $current = & git -C $wt branch --show-current
        if ($current -ne $cfg.localBranch) { throw "worktree $wt is on '$current', not $($cfg.localBranch); run setup to migrate it" }
        foreach ($f in $cfg.appsettingsToCopy) { & git -C $wt checkout -- $f }
        $dirty = Get-ChangedFiles $cfg
        if ($dirty) { throw "worktree has uncommitted changes; commit or discard them before sync:`n$($dirty -join "`n")" }
        & git -C $wt fetch -q origin
        & git -C $wt rebase "origin/$($cfg.branch)"
        if ($LASTEXITCODE -ne 0) { throw 'rebase stopped on a conflict; resolve it in the worktree (git -C <worktree> status), then run sync again' }
        Set-WorktreeConfig $cfg
        Set-Owner $cfg
        Write-Host "$($cfg.localBranch) rebased onto origin/$($cfg.branch), at $(& git -C $wt log --oneline -1); runner appsettings applied"
    }
    'refresh-config' {
        $cfg = Get-Config
        Save-ConfigFromRepo $cfg
        Set-WorktreeConfig $cfg
    }
    'build' {
        $cfg = Get-Config
        if ($All) { foreach ($a in $cfg.apis) { Invoke-Build $cfg $a.project $a.name } }
        Invoke-Build $cfg $cfg.web.project 'web'
    }
    'start' {
        $cfg = Get-Config
        Start-Apis $cfg
        Start-Web $cfg
    }
    'restart' {
        $cfg = Get-Config
        Stop-Key $cfg 'web'; Stop-Key $cfg 'classic'
        if ($All) {
            foreach ($a in $cfg.apis) { Stop-Key $cfg $a.name }
            foreach ($a in $cfg.apis) { Invoke-Build $cfg $a.project $a.name }
        }
        Invoke-Build $cfg $cfg.web.project 'web'
        Start-Apis $cfg
        Start-Web $cfg
    }
    'stop' {
        $cfg = Get-Config
        foreach ($k in @((Get-Pids $cfg).Keys)) { Stop-Key $cfg $k }
    }
    'status' {
        $cfg = Get-Config
        foreach ($a in $cfg.apis) {
            $owner = Get-PortOwner $a.url
            $state = if ($owner -eq 0) { 'down' } elseif (Test-OwnProcess $cfg $a.name) { 'listening' } else { "held by foreign pid $owner" }
            Write-Host ("{0,-8} {1,-28} {2}" -f $a.name, $a.url, $state)
        }
        foreach ($w in @(@('web', $cfg.web.redesignUrl), @('classic', $cfg.web.classicUrl))) {
            Write-Host ("{0,-8} {1,-28} {2}" -f $w[0], $w[1], (Test-Url ($w[1] + $cfg.web.healthPath)))
        }
    }
    'logs' {
        $cfg = Get-Config
        $file = Join-Path $cfg.runRoot "logs/$Name.log"
        if (-not (Test-Path $file)) { throw "no log $file" }
        if ($Grep) { Select-String -Path $file, (Join-Path $cfg.runRoot "logs/$Name.err.log") -Pattern $Grep -Context 0, 8 | Select-Object -Last 20 }
        else { Get-Content $file -Tail $Tail }
    }
    'snapshot' {
        $cfg = Get-Config
        if (-not $Files) { throw 'pass the drop files: snapshot -Files a,b,...' }
        Get-FileHashes $cfg $Files | ConvertTo-Json | Set-Content (Join-Path $cfg.runRoot 'guard.json')
        Write-Host "snapshot of $($Files.Count) drop files saved"
    }
    'guard' {
        $cfg = Get-Config
        if (-not $Files) { throw 'pass the drop files: guard -Files a,b,...' }
        $outside = @(Get-ChangedFiles $cfg | Where-Object { $Files -notcontains $_ })
        if ($outside) { throw "files changed outside this drop; something else edited the worktree, stop and ask:`n$($outside -join "`n")" }
        $snapshotPath = Join-Path $cfg.runRoot 'guard.json'
        if (Test-Path $snapshotPath) {
            $before = Get-Content $snapshotPath -Raw | ConvertFrom-Json -AsHashtable
            $now = Get-FileHashes $cfg @($before.Keys)
            $moved = @($before.Keys | Where-Object { $before[$_] -ne $now[$_] })
            if ($moved) { throw "drop files changed after the last snapshot; re-run the self-check and snapshot, or stop and ask:`n$($moved -join "`n")" }
        }
        Write-Host 'guard ok: only drop files changed, none since the snapshot'
    }
}
