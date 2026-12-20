# 掲示板サーバー (PowerShell 5.1 / 追加インストール不要)
# 起動: powershell -ExecutionPolicy Bypass -File server.ps1
param([int]$Port = 3000)

$root = $PSScriptRoot
$dataFile = Join-Path $root 'data.json'
$indexFile = Join-Path $root 'public\index.html'
$utf8 = New-Object System.Text.UTF8Encoding($false)

$posts = New-Object System.Collections.ArrayList
if (Test-Path $dataFile) {
  $raw = [IO.File]::ReadAllText($dataFile, $utf8)
  if ($raw.Trim()) { foreach ($p in @($raw | ConvertFrom-Json)) { [void]$posts.Add($p) } }
}

function Save-Posts { [IO.File]::WriteAllText($dataFile, (ConvertTo-Json -InputObject @($posts) -Depth 5), $utf8) }

function Send($ctx, [int]$code, [string]$text, [string]$type) {
  $bytes = $utf8.GetBytes($text)
  $ctx.Response.StatusCode = $code
  $ctx.Response.ContentType = $type
  $ctx.Response.ContentLength64 = $bytes.Length
  $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $ctx.Response.Close()
}
$json = 'application/json; charset=utf-8'

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "掲示板: http://localhost:$Port  (Ctrl+C で終了)"

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  try {
    $path = $ctx.Request.Url.AbsolutePath
    $method = $ctx.Request.HttpMethod

    if ($method -eq 'GET' -and $path -eq '/') {
      Send $ctx 200 ([IO.File]::ReadAllText($indexFile, $utf8)) 'text/html; charset=utf-8'
    }
    elseif ($method -eq 'GET' -and $path -eq '/api/posts') {
      Send $ctx 200 (ConvertTo-Json -InputObject @($posts) -Depth 5) $json
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/posts') {
      $reader = New-Object IO.StreamReader($ctx.Request.InputStream, $utf8)
      $text = $reader.ReadToEnd()
      if ($text.Length -gt 20000) { Send $ctx 400 '{"error":"too large"}' $json; continue }
      try { $d = $text | ConvertFrom-Json } catch { Send $ctx 400 '{"error":"不正なデータです"}' $json; continue }
      $name = ([string]$d.name).Trim(); if ($name.Length -gt 30) { $name = $name.Substring(0, 30) }
      if (-not $name) { $name = '名無しさん' }
      $body = ([string]$d.body).Trim(); if ($body.Length -gt 2000) { $body = $body.Substring(0, 2000) }
      if (-not $body) { Send $ctx 400 '{"error":"本文を入力してください"}' $json; continue }
      $id = 1; if ($posts.Count -gt 0) { $id = [int]$posts[$posts.Count - 1].id + 1 }
      $post = [ordered]@{ id = $id; name = $name; body = $body; createdAt = (Get-Date).ToUniversalTime().ToString('o') }
      [void]$posts.Add([pscustomobject]$post)
      if ($posts.Count -gt 1000) { $posts.RemoveAt(0) }
      Save-Posts
      Send $ctx 201 (ConvertTo-Json -InputObject $post) $json
    }
    else { Send $ctx 404 '{"error":"Not found"}' $json }
  } catch {
    try { Send $ctx 500 '{"error":"server error"}' $json } catch {}
  }
}
