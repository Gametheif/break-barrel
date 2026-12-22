# The tests, side by side, and only the ones a change can have touched.
#   powershell -ExecutionPolicy Bypass -File tests/check.ps1            what is needed since it last passed here
#   ... -All      everything      ... -List   only say what would run      ... -Only guns,ui   just these groups
# A group is skipped while the files it depends on (its line in $groups) are the same as when it last passed; that is
# kept in .godot/test_passes.json. A script no group names counts for all of them, so a new file never slips through.
# Headless tests run on a simulated clock (--fixed-fps 60: the same steps, as fast as the processor can). Only the sound
# tests need the real one. A group that fails is run once more by itself: passing then is reported as UNSTEADY and not kept.
param([switch]$All, [switch]$List, [string]$Only = '', [int]$Jobs = 3)
$root = Split-Path $PSScriptRoot; Set-Location $root
. "$PSScriptRoot\godot.ps1"
$godot = Find-Godot

$base  = 'g|main|gfx|boxes'
$body  = 'cowboy|body_anim|skel|ragdoll|rag_part|goap|character_voice|scream_limiter|enemy_\w+|flay|hide_cloth'
$hand  = 'player|guns|break_action|projectile|shockwave|match'
$land  = 'level|level_gen|features|terrain|rocks|grass|world_chunks|houses|glass|breakable|barrel|jug|tumbleweed'
$fluid = 'fx|marks|liquid|fire|dust'
$feat  = "$base|level|level_gen|features|terrain|player|feat_train|$body"
$T = '--headless --fixed-fps 60 --path . -- --autotest'
# name, arguments, scripts it depends on, other files it depends on, longest it may take (s)
$groups = @(     # (the slowest first)
    @('audio',    '--headless --path . -- --autotest --area=audio', 'g|sfx|ambience|character_voice|scream_limiter', '^sounds/|^audio/|^tools/', 150),
    @('core',     "$T --area=core",                             "$base|$hand|$body|$land|$fluid|hud|sfx", '', 90),
    @('hands',    "$T --area=guns,coach_gun,ui,graphics",       "$base|$hand|$fluid|hud|mod_menu|health_bar|posters|fsr|sheet|shell_belt|wood_type|grass|sfx", '', 90),
    @('skinner',  "$T --area=skinner",                          "$base|$hand|$body|$fluid|level", '^textures/hide_peel', 90),
    @('enemies',  "$T --area=enemies,body_anim",                "$base|$body|player|level|terrain|breakable|barrel", '^audio/vo/', 120),
    @('ragdoll',  "$T --area=ragdoll",                          "$base|$body|level|terrain", '', 120),
    @('effects',  "$T --area=effects",                          "$base|$fluid|$hand|level|breakable|barrel", '^shaders/marks', 60),
    @('town',     "$T --area=world,town",                       "$base|$land", '', 120),
    @('stairs',   "$T --area=stairs",                           "$base|$land|feat_\w+|player", '', 150),
    @('land',     "$T --area=land,terrain",                     "$base|$land|feat_\w+|cowboy|player", '', 120),
    # (each set piece in a canyon that has it: on the classic map their building checks are left out)
    @('sets_a',   "$T --area=feat_bank,feat_mine --seed=2 --features=bank,mine",                 "$feat|feat_bank|feat_mine|houses|glass|rocks", '', 120),
    @('sets_b',   "$T --area=feat_train,feat_gallows --seed=2 --features=train,gallows",         "$feat|feat_gallows|sfx", '', 120),
    @('sets_c',   "$T --area=feat_graveyard,feat_camp --seed=2 --features=graveyard,camp",       "$feat|feat_graveyard|feat_camp|barrel", '', 120),
    @('sets_d',   "$T --area=feat_waterfall,feat_sniper_tower --seed=5 --features=waterfall,sniper_tower", "$feat|feat_waterfall|feat_sniper_tower|sfx", '', 120),
    @('walk_2',   "$T --seed=2",                                "$base|$land|feat_\w+|cowboy|enemy_\w+", '', 120),
    @('walk_5',   "$T --seed=5",                                "$base|$land|feat_\w+|cowboy|enemy_\w+", '', 120),
    @('maps_1',   '--headless --path . -- --gentest --from=1 --seeds=100',   'level_gen|features|feat_\w+', '^tests/gentest', 120),
    @('maps_2',   '--headless --path . -- --gentest --from=101 --seeds=100', 'level_gen|features|feat_\w+', '^tests/gentest', 120),
    @('maps_3',   '--headless --path . -- --gentest --from=201 --seeds=100', 'level_gen|features|feat_\w+', '^tests/gentest', 120)
)

# a test file no group mentions gets a group of its own, which depends on everything
foreach ($f in Get-ChildItem tests/areas/*.gd) {
    $n = $f.BaseName
    if ($n -notlike '_*' -and -not ($groups | Where-Object { $_[1] -match ("--area=(\S+,)?" + $n + "(,| |$)") })) { $groups += , @($n, "$T --area=$n", '\w+', '', 120) }
}

# every file that can matter, with the hash of its contents
$files = @{}
$sha = [Security.Cryptography.SHA1]::Create()
foreach ($f in Get-ChildItem scripts, shaders, tests, sounds, audio, textures, tools, project.godot, main.tscn -Recurse -File -ErrorAction SilentlyContinue) {
    if ($f.Extension -in '.uid', '.import', '.ps1', '.sh', '.md', '.txt') { continue }
    $files[$f.FullName.Substring($root.Length + 1).Replace('\', '/')] = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($f.FullName)))
}
$known = '^scripts/(' + (($groups | Where-Object { $_[2] -ne '\w+' } | ForEach-Object { $_[2] }) -join '|') + ')\.gd$'
function Get-Stamp($grp) {
    $areas = if ($grp[1] -match '--area=(\S+)') { $Matches[1].Replace(',', '|') } else { '-' }
    $mine = foreach ($k in ($files.Keys | Sort-Object)) {
        $on = switch -Regex ($k) {
            '^scripts/'     { $k -match "^scripts/($($grp[2]))\.gd$" -or $k -notmatch $known; break }
            '^shaders/'     { $grp[0] -in 'core', 'hands', 'town', 'effects'; break }     # (looks are checked in pictures; here: that they load)
            '^tests/areas/' { $k -match "^tests/areas/($areas)\.gd$" -or ($k -match 'feat_' -and $areas -match 'feat_'); break }
            '^tests/autotest\.gd|^project\.godot|^main\.tscn' { $true; break }
            default         { $grp[3] -ne '' -and $k -match $grp[3] }
        }
        if ($on) { "$k=$($files[$k])" }
    }
    $b = [Text.Encoding]::UTF8.GetBytes($grp[1] + ($mine -join "`n"))
    [BitConverter]::ToString($sha.ComputeHash($b)).Replace('-', '')
}

$store = '.godot/test_passes.json'; $passed = @{}
if (Test-Path $store) { (Get-Content $store -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $passed[$_.Name] = $_.Value } }
$todo = @(); $skip = @()
foreach ($x in $groups) {
    if ($Only) { if ($x[0] -in $Only.Split(',')) { $todo += , ($x + (Get-Stamp $x)) }; continue }
    $s = Get-Stamp $x
    if (-not $All -and $passed[$x[0]] -eq $s) { $skip += $x[0] } else { $todo += , ($x + $s) }
}
if ($skip) { "unchanged since they passed: $($skip -join ', ')" }
if (-not $todo) { 'CHECK DONE 0 (nothing to run)'; exit 0 }
"to run: $(($todo | ForEach-Object { $_[0] }) -join ', ')"
if ($List) { exit 0 }

$logs = '.godot/test_logs'; New-Item -ItemType Directory -Force $logs | Out-Null
function Start-Group($x, $tag) {
    $a = if ($x[1] -match '^--headless') { "--audio-driver Dummy $($x[1])" } else { $x[1] }
    $p = Start-Process $godot -ArgumentList $a -PassThru -WindowStyle Hidden -RedirectStandardOutput "$logs/$($x[0])$tag.txt" -RedirectStandardError "$logs/$($x[0])$tag.err.txt"
    $null = $p.Handle
    @{ g = $x; p = $p; t = [Diagnostics.Stopwatch]::StartNew(); tag = $tag }
}
function Get-Result($j) {     # '' = passed
    $l = @(Get-Content "$logs/$($j.g[0])$($j.tag).txt", "$logs/$($j.g[0])$($j.tag).err.txt" -Encoding UTF8)
    $bad = @($l | Where-Object { $_ -match ': FAIL|SCRIPT ERROR|^\s*ERROR|^  ZF|^  seed \d+: ' } | Select-Object -First 12)
    if (-not ($l -match 'TEST DONE \d')) { $bad += 'did not reach the end' }
    elseif (-not ($l -match 'TEST DONE 0')) { $bad += 'reported failures' }
    $bad -join "`n    "
}

$clock = [Diagnostics.Stopwatch]::StartNew()
if (-not (Test-Path '.godot/global_script_class_cache.cfg')) { 'importing first...'; Start-Process $godot -ArgumentList '--headless --path . --import' -WindowStyle Hidden -Wait }
# a typo costs seconds, not a hung minute
$c = Start-Group @('compile', '--headless --path . -- --gentest --seeds=1') ''
if (-not $c.p.WaitForExit(40000)) { taskkill /PID $c.p.Id /T /F | Out-Null }
$r = Get-Result $c
if ($r) { "COMPILE FAILED`n    $r"; 'CHECK DONE 1'; exit 1 }

$queue = [Collections.Queue]::new(); $todo | ForEach-Object { $queue.Enqueue($_) }
$busy = @(); $again = @()
while ($queue.Count -or $busy) {
    while ($queue.Count -and $busy.Count -lt $Jobs) { $busy += Start-Group $queue.Dequeue() '' }
    Start-Sleep -Milliseconds 200
    $still = @()
    foreach ($j in $busy) {
        if (-not $j.p.HasExited) {
            if ($j.t.Elapsed.TotalSeconds -lt $j.g[4]) { $still += $j; continue }
            taskkill /PID $j.p.Id /T /F | Out-Null; $j.p.WaitForExit()
        }
        $r = Get-Result $j
        '{0,-9} {1,3:n0} s  {2}' -f $j.g[0], $j.t.Elapsed.TotalSeconds, $(if ($r) { "FAIL`n    $r" } else { 'pass' })
        if ($r) { $again += , $j.g } else { $passed[$j.g[0]] = $j.g[5] }
    }
    $busy = $still
}
$fails = 0
foreach ($x in $again) {
    $j = Start-Group $x '.again'
    if (-not $j.p.WaitForExit($x[4] * 1000)) { taskkill /PID $j.p.Id /T /F | Out-Null; $j.p.WaitForExit() }
    $r = Get-Result $j
    if ($r) { $fails++; "$($x[0]) alone: FAIL again`n    $r" } else { "$($x[0]) alone: passes, so UNSTEADY (not kept as passed)" }
}
$passed | ConvertTo-Json | Set-Content $store -Encoding utf8
"CHECK DONE $fails ($([int]$clock.Elapsed.TotalSeconds) s; logs in $logs)"
exit $(if ($fails) { 1 } else { 0 })