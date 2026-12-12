<#
  fix-apriel.ps1
  Makes Apriel-1.6-15b-Thinker GGUF models run in Ollama on Windows.

  Problem: Ollama fails with
    "Unable to generate parser for this template ... syntax error while parsing object key"
  because the chat template embedded in the GGUF is too complex for Ollama's parser.
  A TEMPLATE line in a Modelfile alone does not help, because the runner still reads
  the template stored inside the GGUF file.

  Fix: copy the GGUF with a simple chat template written into its metadata,
  then create the Ollama model from that copy. The model weights are unchanged.

  Usage:
    .\fix-apriel.ps1
    .\fix-apriel.ps1 -Ref hf.co/<org>/<repo>-GGUF:Q4_K_M -Name apriel -Context 16384
#>
param(
    [string]$Ref = 'hf.co/mradermacher/Apriel-1.6-15b-Thinker-Magic_alpha-decensored_MPOA-GGUF:Q2_K',
    [string]$Name = 'apriel',
    [int]$Context = 16384
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { throw 'Ollama is not installed: https://ollama.com/download' }
if (Get-Command py -ErrorAction SilentlyContinue) { $pyExe = 'py'; $pyArgs = @('-3') }
elseif (Get-Command python -ErrorAction SilentlyContinue) { $pyExe = 'python'; $pyArgs = @() }
else { throw 'Python 3 is needed: https://www.python.org/downloads/' }

Write-Host "1/4 Downloading $Ref (skipped if you already have it)..."
ollama pull $Ref
if ($LASTEXITCODE) { throw 'ollama pull failed' }

$blobs = ollama show $Ref --modelfile | Select-String '^FROM (.+)$' | ForEach-Object { $_.Matches[0].Groups[1].Value.Trim() }
$gguf = $blobs | Where-Object { Test-Path $_ } | Sort-Object { (Get-Item $_).Length } -Descending | Select-Object -First 1
if (-not $gguf) { throw 'Could not find the downloaded model file.' }

$work = Join-Path $env:TEMP ("apriel-fix-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $work | Out-Null
try {
    Write-Host '2/4 Installing the small gguf Python tool in a temporary folder...'
    & $pyExe @pyArgs -m venv "$work\venv"
    & "$work\venv\Scripts\python.exe" -m pip install -q gguf
    if ($LASTEXITCODE) { throw 'pip install gguf failed' }

    Write-Host '3/4 Writing a copy of the model with a simple chat template...'
    $template = Get-Content "$here\chat_template.jinja" -Raw
    & "$work\venv\Scripts\gguf-new-metadata.exe" --chat-template $template --force $gguf "$work\model.gguf"
    if ($LASTEXITCODE) { throw 'gguf-new-metadata failed' }

    Write-Host "4/4 Creating Ollama model '$Name'..."
    (Get-Content "$here\Modelfile" -Raw) -replace 'num_ctx \d+', "num_ctx $Context" |
        Set-Content "$work\Modelfile" -Encoding utf8 -NoNewline
    Push-Location $work
    try { ollama create $Name -f Modelfile } finally { Pop-Location }
    if ($LASTEXITCODE) { throw 'ollama create failed' }
}
finally {
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "Done. Chat with it:  ollama run $Name"
Write-Host "Optional: free about 6 GB by removing the broken original:  ollama rm $Ref"
