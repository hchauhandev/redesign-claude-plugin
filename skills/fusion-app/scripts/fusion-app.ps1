#Requires -Version 7
<#
Runs Fusion2 locally for the redesign workflow without Visual Studio.
Two web instances share one set of APIs: the redesigned UI and the classic UI (flag forced off),
so the tester can compare a screen before and after on the same data.

Commands:
  setup    create the redesign worktree on its own local branch tracking origin/<branch>, copy local appsettings into it, write app.json
  sync     rebase the worktree branch onto origin/<branch> (appsettings-safe), then re-copy local appsettings
The worktree never checks out <branch> itself, so the developer's main checkout stays free to use it.
Push from the worktree with: git push origin HEAD:<branch>
  build    build the web app (and the APIs with -All) into the run folder
  start    start the APIs that are not already listening, then both web instances
  restart  stop the web instances, rebuild the web app, start them again
  stop     stop every process this script started
  status   probe every service URL
  logs     show the tail of a log (-Name web|classic|<api>, -Tail N, -Grep pattern)
#>
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('setup', 'sync', 'build', 'start', 'restart', 'stop', 'status', 'logs')]
    [string]$Command,
    [string]$Repo = (Get-Location).Path,
    [switch]$All,
    [string]$Name = 'web',
    [int]$Tail = 120,
    [string]$Grep
)

$ErrorActionPreference = 'Stop'
$ConfigPath = Join-Path $Repo '.claude/redesign/app.json'

function Get-DefaultConfig {
    [ordered]@{
        branch     = '909-ui-redesign'
        localBranch = 'redesign-runner'
        worktree   = 'C:/fx/redesign'
        runRoot    = 'C:/fx/run'
        appsettingsToCopy = @(
            'FusionWebApp/appsettings.json', 'Fusion2.WebApi/appsettings.json', 'Plan.Api/appsettings.json',
            'Project.API/appsettings.json', 'Task.API/appsettings.json', 'CommonServices.Api/appsettings.json',
            'BackgroundServices/appsettings.json')
        apis       = @(
            @{ name = 'webapi';  project = 'Fusion2.WebApi/Fusion2.WebApi.csproj';         url = 'http://localhost:17161' },
            @{ name = 'plan';    project = 'Plan.Api/Plan.Api.csproj';                     url = 'https://localhost:44366' },
            @{ name = 'project'; project = 'Project.API/Project.API.csproj';               url = 'https://localhost:44391' },
            @{ name = 'task';    project = 'Task.API/Task.API.csproj';                     url = 'https://localhost:44374' },
            @{ name = 'common';  project = 'CommonServices.Api/CommonServices.Api.csproj'; url = 'https://localhost:44377' })
        web        = @{
            project     = 'FusionWebApp/Fusion2.WebApplication.csproj'
            contentRoot = 'FusionWebApp'
            redesignUrl = 'https://localhost:44340'
            classicUrl  = 'https://localhost:44341'
            healthPath  = '/Identity/Account/Login'
        }
    }
}

function Get-Config {
    if (-not (Test-Path $ConfigPath)) { throw "Missing $ConfigPath. Run: fusion-app.ps1 setup -Repo <Fusion2 checkout>" }
    $cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json
    if (-not $cfg.PSObject.Properties['localBranch']) { $cfg | Add-Member localBranch 'redesign-runner' }
    $cfg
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

function Test-Url([string]$Url, [int]$TimeoutSec = 10) {
    try {
        $r = Invoke-WebRequest -Uri $Url -SkipCertificateCheck -TimeoutSec $TimeoutSec -MaximumRedirection 0 -SkipHttpErrorCheck
        return [int]$r.StatusCode
    } catch { return 0 }
}

function Test-Port([string]$Url) {
    $u = [Uri]$Url
    $client = [System.Net.Sockets.TcpClient]::new()
    try { return $client.ConnectAsync($u.Host, $u.Port).Wait(1500) } catch { return $false } finally { $client.Dispose() }
}

function Get-Pids($cfg) {
    $p = Join-Path $cfg.runRoot 'pids.json'
    if (Test-Path $p) { Get-Content $p -Raw | ConvertFrom-Json -AsHashtable } else { @{} }
}

function Save-Pids($cfg, $pids) {
    $pids | ConvertTo-Json | Set-Content (Join-Path $cfg.runRoot 'pids.json')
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
        try { Stop-Process -Id $pids[$Key] -Force -ErrorAction Stop; Write-Host "stop $Key pid $($pids[$Key])" } catch { }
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

function Start-Web($cfg) {
    $dll = Join-Path $cfg.runRoot 'bin/web/Fusion2.WebApplication.dll'
    $root = Join-Path $cfg.worktree $cfg.web.contentRoot
    Start-FusionProcess $cfg 'web' $dll $cfg.web.redesignUrl $root @{ 'ApplicationSettings__UseRedesignedUiLayout' = 'true' }
    Start-FusionProcess $cfg 'classic' $dll $cfg.web.classicUrl $root @{ 'ApplicationSettings__UseRedesignedUiLayout' = 'false' }
    foreach ($u in @($cfg.web.redesignUrl, $cfg.web.classicUrl)) {
        $code = Wait-Healthy ($u + $cfg.web.healthPath)
        if ($code -eq 0) { throw "web instance $u did not become healthy; see logs" }
        Write-Host "healthy $u ($code)"
    }
}

switch ($Command) {
    'setup' {
        New-Item -ItemType Directory -Force (Split-Path $ConfigPath) | Out-Null
        if (-not (Test-Path $ConfigPath)) { Get-DefaultConfig | ConvertTo-Json -Depth 5 | Set-Content $ConfigPath; Write-Host "wrote $ConfigPath" }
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
        foreach ($f in $cfg.appsettingsToCopy) {
            Copy-Item (Join-Path $Repo $f) (Join-Path $cfg.worktree $f) -Force
        }
        Write-Host "worktree $($cfg.worktree) on $($cfg.localBranch) tracking origin/$($cfg.branch) (push with: git push origin HEAD:$($cfg.branch)); local appsettings copied (never stage them)"
    }
    'sync' {
        $cfg = Get-Config
        $wt = $cfg.worktree
        $current = & git -C $wt branch --show-current
        if ($current -ne $cfg.localBranch) { throw "worktree $wt is on '$current', not $($cfg.localBranch); run setup to migrate it" }
        foreach ($f in $cfg.appsettingsToCopy) { & git -C $wt checkout -- $f }
        $dirty = & git -C $wt status --porcelain
        if ($dirty) { throw "worktree has uncommitted changes; commit or discard them before sync:`n$($dirty -join "`n")" }
        & git -C $wt fetch -q origin
        & git -C $wt rebase "origin/$($cfg.branch)"
        if ($LASTEXITCODE -ne 0) { throw 'rebase stopped on a conflict; resolve it in the worktree (git -C <worktree> status), then run sync again' }
        foreach ($f in $cfg.appsettingsToCopy) { Copy-Item (Join-Path $Repo $f) (Join-Path $wt $f) -Force }
        Write-Host "$($cfg.localBranch) rebased onto origin/$($cfg.branch), at $(& git -C $wt log --oneline -1); local appsettings re-copied"
    }
    'build' {
        $cfg = Get-Config
        if ($All) { foreach ($a in $cfg.apis) { Invoke-Build $cfg $a.project $a.name } }
        Invoke-Build $cfg $cfg.web.project 'web'
    }
    'start' {
        $cfg = Get-Config
        foreach ($a in $cfg.apis) {
            if (Test-Port $a.url) { Write-Host "reuse $($a.name) already listening on $($a.url)"; continue }
            $dll = Get-ChildItem (Join-Path $cfg.runRoot "bin/$($a.name)") -Filter "$([IO.Path]::GetFileNameWithoutExtension($a.project)).dll" -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $dll) { throw "API $($a.name) is not built; run: fusion-app.ps1 build -All" }
            Start-FusionProcess $cfg $a.name $dll.FullName $a.url (Join-Path $cfg.worktree (Split-Path $a.project)) @{}
        }
        Start-Web $cfg
    }
    'restart' {
        $cfg = Get-Config
        Stop-Key $cfg 'web'; Stop-Key $cfg 'classic'
        Invoke-Build $cfg $cfg.web.project 'web'
        Start-Web $cfg
    }
    'stop' {
        $cfg = Get-Config
        foreach ($k in @((Get-Pids $cfg).Keys)) { Stop-Key $cfg $k }
    }
    'status' {
        $cfg = Get-Config
        foreach ($a in $cfg.apis) { Write-Host ("{0,-8} {1,-28} {2}" -f $a.name, $a.url, $(if (Test-Port $a.url) { 'listening' } else { 'down' })) }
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
}
