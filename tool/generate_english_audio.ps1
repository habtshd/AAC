$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Speech

$seedPath = Join-Path $PSScriptRoot '..\assets\seed\vocabulary.json'
$outDir = Join-Path $PSScriptRoot '..\assets\audio\en'

if (-not (Test-Path $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$json = Get-Content -Raw -Encoding UTF8 $seedPath | ConvertFrom-Json

$items = [ordered]@{}

foreach ($cat in $json.categories) {
    foreach ($it in $cat.items) {
        $slug = [string]$it.slug
        $en = [string]$it.en
        if ($slug -and $en) {
            if (-not $items.Contains($slug)) {
                $items[$slug] = $en
            }
        }
        if ($it.related) {
            for ($i = 0; $i -lt $it.related.Count; $i++) {
                $rel = $it.related[$i]
                $relSlug = "${slug}_rel_$i"
                $relEn = [string]$rel.en
                if ($relEn -and (-not $items.Contains($relSlug))) {
                    $items[$relSlug] = $relEn
                }
            }
        }
    }
}

if ($json.response_items) {
    foreach ($resp in $json.response_items) {
        $slug = [string]$resp.slug
        $en = [string]$resp.en
        if ($slug -and $en -and (-not $items.Contains($slug))) {
            $items[$slug] = $en
        }
    }
}

# Ensure quick response panel & emergency items exist
$extraResponses = @{
    'resp_yes'      = 'Yes'
    'resp_no'       = 'No'
    'resp_is'       = 'Is'
    'resp_is_not'   = 'Is not'
    'resp_ok'       = 'Okay'
    'resp_why'      = 'Why'
    'pain_shortcut' = 'I am in pain'
    'help_me'       = 'Help! Please help me!'
}
foreach ($k in $extraResponses.Keys) {
    if (-not $items.Contains($k)) {
        $items[$k] = $extraResponses[$k]
    }
}

$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
try {
    $voices = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'en-*' }
    $zira = $voices | Where-Object { $_.VoiceInfo.Name -like '*Zira*' } | Select-Object -First 1
    if ($zira) {
        $synth.SelectVoice($zira.VoiceInfo.Name)
    } elseif ($voices.Count -gt 0) {
        $synth.SelectVoice($voices[0].VoiceInfo.Name)
    }
    $synth.Rate = 0
    $synth.Volume = 100

    $format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
        16000,
        [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
        [System.Speech.AudioFormat.AudioChannel]::Mono
    )

    $total = $items.Count
    $idx = 0
    $generated = 0
    $skipped = 0

    foreach ($entry in $items.GetEnumerator()) {
        $idx++
        $slug = $entry.Key
        $rawText = $entry.Value
        # Strip parenthetical grammar hints like "(m)", "(f)", "(pl)" for natural speech
        $spoken = ($rawText -replace '\s*\([^)]*\)', '').Trim()
        if (-not $spoken) { $spoken = $rawText }

        $outFile = Join-Path $outDir "$slug.wav"
        if ((Test-Path $outFile) -and ((Get-Item $outFile).Length -gt 100)) {
            $skipped++
            continue
        }

        $synth.SetOutputToWaveFile($outFile, $format)
        $synth.Speak($spoken)
        $synth.SetOutputToNull()
        $generated++
    }

    Write-Host "English audio generation complete. Total=$total, Generated=$generated, Skipped=$skipped"
} finally {
    $synth.Dispose()
}
