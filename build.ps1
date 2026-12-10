# build.ps1
# Bundles src/*.lua into dist/autofarm.lua with a local require shim, in
# dependency order. Executors do not resolve require("name"), so the bundle is
# the only runnable form; the module files are the source of truth.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src  = Join-Path $root 'src'
$dist = Join-Path $root 'dist'
$out  = Join-Path $dist 'autofarm.lua'

$order = @(
    'config',
    'util',
    'state',
    'capture',
    'resolver',
    'char',
    'combat',
    'quest',
    'farm',
    'ui',
    'main'
)

foreach ($name in $order) {
    $path = Join-Path $src "$name.lua"
    if (-not (Test-Path -LiteralPath $path)) {
        throw "missing module: $path"
    }
}

if (-not (Test-Path -LiteralPath $dist)) {
    New-Item -ItemType Directory -Path $dist | Out-Null
}

$sb = [System.Text.StringBuilder]::new()

[void]$sb.AppendLine('-- olliE / blox fruits autofarm - generated bundle, do not edit')
[void]$sb.AppendLine('-- source of truth: src/*.lua   regenerate with build.ps1')
[void]$sb.AppendLine('local __mods, __cache = {}, {}')
[void]$sb.AppendLine('local function require(name)')
[void]$sb.AppendLine('    if __cache[name] ~= nil then return __cache[name] end')
[void]$sb.AppendLine('    local f = __mods[name]')
[void]$sb.AppendLine('    if not f then error("module not bundled: " .. tostring(name), 2) end')
[void]$sb.AppendLine('    local v = f()')
[void]$sb.AppendLine('    __cache[name] = (v == nil) and true or v')
[void]$sb.AppendLine('    return __cache[name]')
[void]$sb.AppendLine('end')
[void]$sb.AppendLine('')

foreach ($name in $order) {
    $path = Join-Path $src "$name.lua"
    $body = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    [void]$sb.AppendLine("__mods[`"$name`"] = function()")
    [void]$sb.AppendLine($body)
    [void]$sb.AppendLine('end')
    [void]$sb.AppendLine('')
}

[void]$sb.AppendLine('return require("main")')

$bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($sb.ToString())
[System.IO.File]::WriteAllBytes($out, $bytes)

$kb = [math]::Round((Get-Item -LiteralPath $out).Length / 1024, 1)
Write-Output "wrote $out ($kb KB, $($order.Count) modules)"
