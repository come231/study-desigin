$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
try {
    python tools/export_mysql.py
    if ($LASTEXITCODE) { throw 'MySQL catalog export failed' }
    python tools/prepare_demo.py
    if ($LASTEXITCODE) { throw 'H2 schema generation failed' }
    npm.cmd --prefix frontend run build
    if ($LASTEXITCODE) { throw 'Vue build failed' }
    Copy-Item -LiteralPath 'frontend/dist/index.html' -Destination 'prototype/知径学习-交互版.html'
    mvn.cmd -f backend/pom.xml package
    if ($LASTEXITCODE) { throw 'Spring Boot build failed' }
} finally {
    Pop-Location
}
