$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$prefix = $root.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
if (-not (Test-Path -LiteralPath (Join-Path $root 'index.html'))) { throw 'Extraire toute l archive ZIP avant de lancer ce fichier.' }
$port = 8765
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$port)
$mime = @{'.html'='text/html; charset=utf-8';'.js'='application/javascript';'.mjs'='application/javascript';'.json'='application/json';'.wasm'='application/wasm';'.css'='text/css';'.png'='image/png';'.jpg'='image/jpeg';'.jpeg'='image/jpeg';'.webp'='image/webp';'.svg'='image/svg+xml';'.ico'='image/x-icon';'.ttf'='font/ttf';'.otf'='font/otf';'.woff'='font/woff';'.woff2'='font/woff2'}
$crlf = [string][char]13 + [char]10
$listener.Start()
try {
    Write-Host "RoadMap Auto : http://localhost:$port"
    Write-Host 'Gardez cette fenetre ouverte. Ctrl+C pour arreter.'
    Start-Process "http://localhost:$port/"
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 5000
            $client.SendTimeout = 10000
            $stream = $client.GetStream()
            $reader = [IO.StreamReader]::new($stream,[Text.Encoding]::ASCII,$false,1024,$true)
            $line = $reader.ReadLine()
            if (-not $line) { continue }
            $parts = $line.Split(' ')
            if ($parts.Length -lt 3) { continue }
            $method = $parts[0]
            $requestPath = $parts[1].Split('?')[0]
            for ($i=0; $i -lt 100; $i++) { if ([string]::IsNullOrEmpty($reader.ReadLine())) { break } }
            $status = '404 Not Found'
            $type = 'text/plain; charset=utf-8'
            $bytes = [Text.Encoding]::UTF8.GetBytes('Not found')
            if ($method -in @('GET','HEAD') -and $requestPath.StartsWith('/')) {
                $rel = [Uri]::UnescapeDataString($requestPath.TrimStart('/'))
                if ($rel -eq '') { $rel = 'index.html' }
                $file = [IO.Path]::GetFullPath([IO.Path]::Combine($root,$rel))
                if ($file.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $file -PathType Leaf)) {
                    $status = '200 OK'
                    $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
                    $type = 'application/octet-stream'
                    if ($mime.ContainsKey($ext)) { $type = $mime[$ext] }
                    $bytes = [IO.File]::ReadAllBytes($file)
                }
            } elseif ($method -notin @('GET','HEAD')) { $status = '405 Method Not Allowed' }
            $header = [Text.Encoding]::ASCII.GetBytes((@("HTTP/1.1 $status","Content-Type: $type","Content-Length: $($bytes.Length)","Cache-Control: no-store","X-Content-Type-Options: nosniff","Connection: close",'','') -join $crlf))
            $stream.Write($header,0,$header.Length)
            if ($method -ne 'HEAD') { $stream.Write($bytes,0,$bytes.Length) }
        } catch { Write-Verbose $_ } finally { $client.Close() }
    }
} finally { $listener.Stop() }
