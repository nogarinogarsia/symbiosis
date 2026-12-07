# godot/web/make_pages.py 와 같은 일을 하는 PowerShell 판 (Python 없는 PC용).
#   powershell -File godot/web/make_pages.ps1 <build/web> <출력 폴더> [-EditDefault]
# .pck 를 95MB 조각 + gzip 으로 나누고(GitHub Pages 100MB 제한), index.html 에 조각 목록을 넣고, mobile/index.html 과 release.json 을 만든다.
# -EditDefault: 주소에 edit= 가 없으면 edit=1 을 붙임 (맵 편집기 전용 배포)
param([Parameter(Mandatory=$true)][string]$Src, [Parameter(Mandatory=$true)][string]$Dst, [switch]$EditDefault)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
function Write-Utf8([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false)) }
function Gzip-Bytes([byte[]]$data) {
  $ms = New-Object IO.MemoryStream
  $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionLevel]::Optimal, $true)
  $gz.Write($data, 0, $data.Length); $gz.Dispose()
  return $ms.ToArray()
}
New-Item -ItemType Directory -Force (Join-Path $Dst 'mobile') | Out-Null
foreach ($name in 'index.html','index.js','index.wasm','index.pck','index.png','index.icon.png','index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js') {
  $s = Join-Path $Src $name
  if (Test-Path $s) { Copy-Item $s (Join-Path $Dst $name) -Force }
}
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Copy-Item (Join-Path $here '..\assets\ui\logo.png') (Join-Path $Dst 'logo.png') -Force

$PART_SIZE = 95 * 1000 * 1000
$pck = Join-Path $Dst 'index.pck'
$data = [IO.File]::ReadAllBytes($pck)
$digest = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($data)) -replace '-','').ToLower()
$v = $digest.Substring(0, 12)
Get-ChildItem $Dst -File | Where-Object { $_.Name -match '^index.pck.[0-9]' } | Remove-Item -Force
$parts = @(); $cparts = @(); $k = 0
for ($i = 0; $i -lt $data.Length; $i += $PART_SIZE) {
  $n = [math]::Min($PART_SIZE, $data.Length - $i)
  $chunk = New-Object byte[] $n
  [Array]::Copy($data, $i, $chunk, 0, $n)
  $name = 'index.pck.' + $k; $k += 1
  [IO.File]::WriteAllBytes((Join-Path $Dst $name), $chunk)
  $gz = Gzip-Bytes $chunk
  [IO.File]::WriteAllBytes((Join-Path $Dst ($name + '.gz')), $gz)
  $parts += [ordered]@{ url = "$name`?v=$v"; size = $n }
  $cparts += [ordered]@{ url = "$name.gz?v=$v"; size = $n; transfer_size = $gz.Length }
}
Remove-Item $pck -Force
$wasm = [IO.File]::ReadAllBytes((Join-Path $Dst 'index.wasm'))
$wasmGz = Gzip-Bytes $wasm
[IO.File]::WriteAllBytes((Join-Path $Dst 'index.wasm.gz'), $wasmGz)

# Godot 로더: .wasm.gz 를 스트리밍 해제 (make_pages.py 와 같은 치환)
$loaderPath = Join-Path $Dst 'index.js'
$loader = [IO.File]::ReadAllText($loaderPath, [Text.Encoding]::UTF8)
$needle = 'loadPromise = preloader.loadPromise(`${loadPath}.wasm`, size, true);'
if (([regex]::Matches($loader, [regex]::Escape($needle))).Count -ne 1) { throw 'Godot WASM loader changed; review compressed loader integration' }
$replacement = @'
loadPromise = (typeof DecompressionStream !== 'undefined')
                ? fetch(`${loadPath}.wasm.gz`).then(function (response) {
                    if (!response.ok) throw new Error('WASM download failed: ' + response.status);
                    return new Response(response.body.pipeThrough(new DecompressionStream('gzip')), {headers: {'Content-Type': 'application/wasm'}});
                }).catch(function () { return preloader.loadPromise(`${loadPath}.wasm`, size, true); })
                : preloader.loadPromise(`${loadPath}.wasm`, size, true);
'@
$loader = $loader.Replace($needle, $replacement.TrimEnd())
Write-Utf8 $loaderPath $loader
$loaderVersion = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($loader))) -replace '-','').ToLower().Substring(0, 12)

function ToJson($o) { ($o | ConvertTo-Json -Compress -Depth 5) }
$inject = "<script>window.NYANG_PACK_PARTS = $(ToJson $parts); window.NYANG_COMPRESSED_PARTS = $(ToJson $cparts); window.NYANG_WASM_SIZE = $($wasm.Length);</script>`n"
if ($EditDefault) { $inject = "<script>(()=>{const u=new URL(location.href);if(!u.searchParams.has('edit')){u.searchParams.set('edit','1');history.replaceState(null,'',u)}})();</script>`n" + $inject }
$html = [IO.File]::ReadAllText((Join-Path $Src 'index.html'), [Text.Encoding]::UTF8)
$idx = $html.IndexOf('</head>')
$html = $html.Substring(0, $idx) + $inject + "`t" + $html.Substring($idx)
$html = $html.Replace('src="index.js"', 'src="index.js?v=' + $loaderVersion + '"')
Write-Utf8 (Join-Path $Dst 'index.html') $html
$marker = "<script>`n// 모바일 링크"
if ($html.Contains("<script>`r`n// 모바일 링크")) { $marker = "<script>`r`n// 모바일 링크" }
$mobile = $html.Replace($marker, "<script>window.NYANG_MOBILE = true; window.NYANG_BASE = '../';</script>`n`t`t" + $marker)
if ($mobile -eq $html) { throw 'shell.html 표시를 찾지 못했어요' }
$mobile = $mobile.Replace('src="index.js?', 'src="../index.js?').Replace('href="index.icon.png"', 'href="../index.icon.png"').Replace('href="index.apple-touch-icon.png"', 'href="../index.apple-touch-icon.png"')
$mobile = $mobile.Replace('<title>MEOW VILLAGE · 냥냥 빌리지</title>', '<title>MEOW VILLAGE · 냥냥 빌리지 (모바일)</title>')
Write-Utf8 (Join-Path $Dst 'mobile\index.html') $mobile
Write-Utf8 (Join-Path $Dst '.nojekyll') ''
$compressedTotal = 0; foreach ($cp in $cparts) { $compressedTotal += $cp.transfer_size }
$release = [ordered]@{ pack_sha256 = $digest; pack_size = $data.Length; parts = $parts; compressed_parts = $cparts; compressed_size = $compressedTotal; wasm_size = $wasm.Length; wasm_compressed_size = $wasmGz.Length }
Write-Utf8 (Join-Path $Dst 'release.json') (($release | ConvertTo-Json -Depth 5) + "`n")
Get-ChildItem $Dst -Recurse -File | Where-Object { $_.Length -gt 1MB } | ForEach-Object { '{0,7:N1} MB  {1}' -f ($_.Length / 1MB), $_.FullName.Substring($Dst.Length + 1) }
