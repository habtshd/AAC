$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Speech

$root = Split-Path -Parent $PSScriptRoot
$seedPath = Join-Path $root 'assets\seed\vocabulary.json'
$bundledPath = Join-Path $root 'lib\services\bundled_sentences.dart'
$outDartPath = Join-Path $root 'lib\services\bundled_sentences_en.dart'
$outAudioDir = Join-Path $root 'assets\audio\en'

if (-not (Test-Path $outAudioDir)) {
    New-Item -ItemType Directory -Path $outAudioDir -Force | Out-Null
}

$json = Get-Content -Raw -Encoding UTF8 $seedPath | ConvertFrom-Json

# Helper to normalize spaces like Dart script
function Normalize-Text([string]$s) {
    return ($s -replace '\?', '' -replace '!', '' -replace '\s+', ' ').Trim()
}

$drinkSlugs = @('water', 'milk', 'tea', 'juice', 'coffee', 'soda', 'tej', 'tella')
$femPeople = @('እናቴ', 'እህቴ', 'አክስቴ', 'ቤት አያቴ', 'ሴት ልጅ')
$bodyAccusative1sg = @{
    'ራስ' = 'ራሴን'; 'ሆድ' = 'ሆዴን'; 'ጥርስ' = 'ጥርሴን'; 'እጅ' = 'እጄን'; 'እግር' = 'እግሬን';
    'አፍ' = 'አፌን'; 'አፍንጫ' = 'አፍንጫዬን'; 'ዐይን' = 'ዐይኔን'; 'ጆሮ' = 'ጆሮዬን';
    'ክንድ' = 'ክንዴን'; 'ጣት' = 'ጣቴን'; 'ጉልበት' = 'ጉልበቴን'; 'ጀርባ' = 'ጀርባዬን';
    'ደረት' = 'ደረቴን'; 'አንገት' = 'አንገቴን'; 'ፊት' = 'ፊቴን'; 'ትከሻ' = 'ትከሻዬን';
    'የእግር ጣት' = 'የእግር ጣቴን'; 'ምላስ' = 'ምላሴን'; 'ክርን' = 'ክርኔን'
}

$amToEn = [ordered]@{
    'ውሃ እፈልጋለሁ' = 'I want water'
    'እንጀራ መብላት እፈልጋለሁ' = 'I want to eat injera'
    'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ' = 'I want to go to the toilet'
    'እባክህ እርዳኝ' = 'Please help me'
    'ደህና ነኝ አመሰግናለሁ' = 'I am fine, thank you'
    'ውሃ እና እንጀራ እፈልጋለሁ' = 'I want water and injera'
    'የት ነው' = 'Where is it?'
    'የት እንሂድ' = 'Where should we go?'
    'መጸዳጃ ቤት የት ነው' = 'Where is the toilet?'
    'ቤት የት ነው' = 'Where is home?'
    'ምን ነው' = 'What is it?'
    'ምን አለ' = 'What is there?'
    'ምን ተፈጠረ' = 'What happened?'
    'መቼ ነው' = 'When is it?'
    'መቼ እንሄዳለን' = 'When are we going?'
    'ማን ነው' = 'Who is it?'
    'ማን መጣ' = 'Who came?'
    'ለምን አይሆንም' = 'Why not?'
    'ለምን ነው' = 'Why is it?'
    'እንዴት ነህ' = 'How are you?'
    'እንዴት ነሽ' = 'How are you?'
    'እንዴት ነው' = 'How is it?'
    'ሰላም ደህና ነህ' = 'Hello, how are you?'
    'ሰላም እንደምን ነህ' = 'Hello, how are you?'
    'በጣም አመሰግናለሁ' = 'Thank you very much'
    'አመሰግናለሁ ደህና ሁን' = 'Thank you, goodbye'
    'ራበኝ እንጀራ መብላት እፈልጋለሁ' = 'I am hungry, I want to eat injera'
    'ራበኝ ምሳ እፈልጋለሁ' = 'I am hungry, I want lunch'
    'ጠማኝ ውሃ እፈልጋለሁ' = 'I am thirsty, I want water'
    'ጠማኝ ውሃ መጠጣት እፈልጋለሁ' = 'I am thirsty, I want to drink water'
    'ደከመኝ መተኛት እፈልጋለሁ' = 'I am tired, I want to sleep'
    'እንቅልፌ መጣ መተኛት እፈልጋለሁ' = 'I am sleepy, I want to sleep'
    'ፈራሁኝ እባክህ እርዳኝ' = 'I am scared, please help me'
    'ተጨነኩ እባክህ እርዳኝ' = 'I am worried, please help me'
    'ህመም አለኝ' = 'I have pain'
    'ህመም አለኝ እባክህ እርዳኝ' = 'I have pain, please help me'
    'መርፌ አልፈልግም' = 'I do not want an injection'
    'መርፌ እፈራለሁ' = 'I am afraid of the injection'
    'ሙቀት ተሰማኝ እባክህ እርዳኝ' = 'I feel hot, please help me'
    'ብርድ ተሰማኝ እባክህ እርዳኝ' = 'I feel cold, please help me'
    'ትኩሳት አለኝ' = 'I have a fever'
    'ትኩሳት አለኝ እባክህ እርዳኝ' = 'I have a fever, please help me'
    'አመመኝ እባክህ እርዳኝ' = 'I am in pain, please help me'
    'እባክህ ፋሻ ስጠኝ' = 'Please give me a bandage'
    'ፋሻ እፈልጋለሁ' = 'I need a bandage'
}

foreach ($cat in $json.categories) {
    $catSlug = [string]$cat.slug
    foreach ($it in $cat.items) {
        $slug = [string]$it.slug
        $am = ([string]$it.am).Trim()
        $enRaw = ([string]$it.en).Trim()
        $en = ($enRaw -replace '\s*\([^)]*\)', '').Trim()
        $enLower = $en.ToLowerInvariant()
        $wt = [string]$it.word_type

        if ($wt -eq 'food') {
            $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want $enLower"
            if ($drinkSlugs -contains $slug) {
                $amToEn[(Normalize-Text "$am መጠጣት እፈልጋለሁ")] = "I want to drink $enLower"
                $amToEn[(Normalize-Text "$am ጠጣሁ")] = "I drank $enLower"
            } else {
                $amToEn[(Normalize-Text "$am መብላት እፈልጋለሁ")] = "I want to eat $enLower"
                $amToEn[(Normalize-Text "$am በላሁ")] = "I ate $enLower"
            }
            $amToEn[(Normalize-Text "እባክህ $am ስጠኝ")] = "Please give me $enLower"
        } elseif ($wt -eq 'place') {
            $amToEn[(Normalize-Text "ወደ $am መሄድ እፈልጋለሁ")] = "I want to go to $enLower"
            $amToEn[(Normalize-Text "ወደ $am ሄድኩኝ")] = "I went to $enLower"
            $amToEn[(Normalize-Text "ወደ $am እንሂድ")] = "Let's go to $enLower"
            $amToEn[(Normalize-Text "$am የት ነው")] = "Where is $enLower?"
        } elseif ($wt -eq 'body') {
            if ($slug -eq 'bandage') {
                $amToEn[(Normalize-Text 'ፋሻ እፈልጋለሁ')] = 'I need a bandage'
                $amToEn[(Normalize-Text 'እባክህ ፋሻ ስጠኝ')] = 'Please give me a bandage'
            } elseif ($slug -eq 'fever' -or $slug -eq 'pain') {
                $amToEn[(Normalize-Text "$am አለኝ")] = "I have $enLower"
                $amToEn[(Normalize-Text "$am አለኝ እባክህ እርዳኝ")] = "I have $enLower, please help me"
            } elseif ($slug -eq 'injection') {
                $amToEn[(Normalize-Text 'መርፌ እፈራለሁ')] = 'I am afraid of the injection'
                $amToEn[(Normalize-Text 'መርፌ አልፈልግም')] = 'I do not want an injection'
            } elseif ($slug -eq 'sick' -or $slug -eq 'hot' -or $slug -eq 'cold') {
                $amToEn[(Normalize-Text "$am እባክህ እርዳኝ")] = "$en, please help me"
                $amToEn[(Normalize-Text "በጣም $am")] = "Very $enLower"
                $amToEn[(Normalize-Text "አሁን $am")] = "$en now"
            } else {
                $acc = if ($bodyAccusative1sg.ContainsKey($am)) { $bodyAccusative1sg[$am] } else { $am }
                $amToEn[(Normalize-Text "$acc አመመኝ")] = "My $enLower hurts"
                $amToEn[(Normalize-Text "$acc አመመኝ መድሃኒት እፈልጋለሁ")] = "My $enLower hurts, I need medicine"
                $amToEn[(Normalize-Text "$acc አመመኝ እባክህ እርዳኝ")] = "My $enLower hurts, please help me"
            }
        } elseif ($wt -eq 'feeling') {
            if ($slug -eq 'brave' -or $slug -eq 'lonely') {
                $amToEn[(Normalize-Text "$am ነኝ")] = "I am $enLower"
                $amToEn[(Normalize-Text "በጣም $am ነኝ")] = "I am very $enLower"
            } else {
                $amToEn[(Normalize-Text "በጣም $am")] = "Very $enLower"
                $amToEn[(Normalize-Text "አሁን $am")] = "$en now"
                $amToEn[(Normalize-Text "ዛሬ $am")] = "$en today"
            }
        } elseif ($wt -eq 'person') {
            $isFem = $femPeople -contains $am
            $cop = if ($isFem) { 'ነች' } else { 'ነው' }
            $came = if ($isFem) { 'መጣች' } else { 'መጣ' }
            $amToEn[(Normalize-Text "$am የት $cop")] = "Where is $enLower?"
            $amToEn[(Normalize-Text "${am}ን እፈልጋለሁ")] = "I want $enLower"
            $amToEn[(Normalize-Text "${am}ን እወዳለሁ")] = "I love $enLower"
            $amToEn[(Normalize-Text "$am $came")] = "$en came"
        } elseif ($wt -eq 'animal') {
            $amToEn[(Normalize-Text "$am አየሁ")] = "I saw a $enLower"
            $amToEn[(Normalize-Text "$am እወዳለሁ")] = "I love $enLower"
            $amToEn[(Normalize-Text "$am ቆንጆ ነው")] = "The $enLower is cute"
        } elseif ($catSlug -eq 'actions' -and $wt -eq 'verb') {
            if ($slug -ne 'sleep' -and $slug -ne 'fell') {
                $verbBase = ($enLower -replace '^to\s+', '').Trim()
                $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want to $verbBase"
                $amToEn[(Normalize-Text "$am ወደድኩ")] = "I liked to $verbBase"
                $amToEn[(Normalize-Text "አሁን $am እፈልጋለሁ")] = "I want to $verbBase now"
            }
        } elseif ($wt -eq 'object') {
            $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want $enLower"
            $amToEn[(Normalize-Text "$am አየሁ")] = "I saw a $enLower"
            $amToEn[(Normalize-Text "እባክህ $am ስጠኝ")] = "Please give me $enLower"
        }
    }
}

# Read all keys from bundled_sentences.dart
$bundledContent = Get-Content -Raw -Encoding UTF8 $bundledPath
$matches = [regex]::Matches($bundledContent, "  '([^']+)': 'audio/am/(sent_[0-9a-f]+)\.mp3',")

$entries = @()
$missing = @()
foreach ($m in $matches) {
    $amKey = $m.Groups[1].Value -replace "\\'", "'"
    $sentId = $m.Groups[2].Value
    if ($amToEn.Contains($amKey)) {
        $entries += [PSCustomObject]@{ Am = $amKey; En = $amToEn[$amKey]; Id = $sentId }
    } else {
        $missing += $amKey
    }
}

Write-Host "Matched: $($entries.Count), Missing: $($missing.Count)"
if ($missing.Count -gt 0) {
    $missing | Select-Object -First 10 | ForEach-Object { Write-Host "MISSING: $_" }
}

# Write lib/services/bundled_sentences_en.dart
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('// GENERATED CODE - DO NOT MODIFY BY HAND.')
[void]$sb.AppendLine('// Generated by tool/generate_english_sentences.ps1')
[void]$sb.AppendLine()
[void]$sb.AppendLine('const Map<String, String> kBundledSentenceEn = {')
foreach ($e in $entries) {
    $amEsc = $e.Am.Replace("'", "\'")
    $enEsc = $e.En.Replace("'", "\'")
    [void]$sb.AppendLine("  '$amEsc': '$enEsc',")
}
[void]$sb.AppendLine('};')
[System.IO.File]::WriteAllText($outDartPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding $false))

# Generate WAV files for each sentence
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
try {
    $voices = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'en-*' }
    $zira = $voices | Where-Object { $_.VoiceInfo.Name -like '*Zira*' } | Select-Object -First 1
    if ($zira) { $synth.SelectVoice($zira.VoiceInfo.Name) }
    elseif ($voices.Count -gt 0) { $synth.SelectVoice($voices[0].VoiceInfo.Name) }
    $synth.Rate = 0
    $synth.Volume = 100

    $format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
        16000,
        [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
        [System.Speech.AudioFormat.AudioChannel]::Mono
    )

    $generated = 0
    $skipped = 0
    foreach ($e in $entries) {
        $wavPath = Join-Path $outAudioDir "$($e.Id).wav"
        if ((Test-Path $wavPath) -and ((Get-Item $wavPath).Length -gt 100)) {
            $skipped++
            continue
        }
        $synth.SetOutputToWaveFile($wavPath, $format)
        $synth.Speak($e.En)
        $synth.SetOutputToNull()
        $generated++
    }
    Write-Host "Sentence WAV generation complete. Generated=$generated, Skipped=$skipped"
} finally {
    $synth.Dispose()
}
