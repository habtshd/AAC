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

# Read previous English sentences so we know which WAV files must be regenerated
$previousEn = @{}
if (Test-Path $outDartPath) {
    $prevContent = Get-Content -Raw -Encoding UTF8 $outDartPath
    $prevMatches = [regex]::Matches($prevContent, "  '((?:\\'|[^'])*)': '((?:\\'|[^'])*)',")
    foreach ($pm in $prevMatches) {
        $k = $pm.Groups[1].Value -replace "\\'", "'"
        $v = $pm.Groups[2].Value -replace "\\'", "'"
        $previousEn[$k] = $v
    }
}

$json = Get-Content -Raw -Encoding UTF8 $seedPath | ConvertFrom-Json

function Normalize-Text([string]$s) {
    return ($s -replace '\?', '' -replace '!', '' -replace '\s+', ' ').Trim()
}

function Capitalize-First([string]$s) {
    if ([string]::IsNullOrEmpty($s)) { return $s }
    return $s.Substring(0, 1).ToUpperInvariant() + $s.Substring(1)
}

function Add-IndefiniteArticle([string]$word) {
    if ($word -match '^[aeiouAEIOU]') {
        return "an $word"
    }
    return "a $word"
}

$drinkSlugs = @('water', 'milk', 'tea', 'juice', 'coffee', 'soda', 'tej', 'tella')
$countableFoodSlugs = @('apple', 'orange', 'egg', 'banana', 'mango', 'papaya', 'potato', 'burger', 'biscuit', 'soda')
$pluralOrMassObjectSlugs = @('shoes', 'glasses', 'pants', 'socks', 'scissors', 'soap', 'medicine')
$possessivePersonMap = @{
    'mom' = 'my mom'
    'dad' = 'my dad'
    'family' = 'my family'
    'brother' = 'my brother'
    'sister' = 'my sister'
    'uncle' = 'my uncle'
    'aunt' = 'my aunt'
    'grandma' = 'my grandmother'
    'grandpa' = 'my grandfather'
    'cousin_uncle' = 'my cousin'
    'cousin_aunt' = 'my cousin'
    'friend' = 'my friend'
    'classmate' = 'my classmate'
    'neighbor' = 'my neighbor'
    'teacher' = 'my teacher'
}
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
    'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ' = 'I want to go to the restroom'
    'እባክህ እርዳኝ' = 'Please help me'
    'ደህና ነኝ አመሰግናለሁ' = 'I am fine, thank you'
    'ውሃ እና እንጀራ እፈልጋለሁ' = 'I want water and injera'
    'የት ነው' = 'Where is it?'
    'የት እንሂድ' = 'Where should we go?'
    'መጸዳጃ ቤት የት ነው' = 'Where is the restroom?'
    'ቤት የት ነው' = 'Where is home?'
    'አሻንጉሊት የት ነው' = 'Where is the toy?'
    'አይብ የት ነው' = 'Where is the cheese?'
    'ወጥ የት ነው' = 'Where is the stew?'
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
        # Strip parenthetical notes and slash alternatives for clean spoken/written English
        $enClean = (($enRaw -replace '\s*\([^)]*\)', '') -split '/')[0].Trim()
        $enLower = $enClean.ToLowerInvariant()
        $wt = [string]$it.word_type

        if ($wt -eq 'food') {
            $foodName = switch ($slug) {
                'ayib' { 'cheese' }
                'wat'  { 'stew' }
                default { $enLower }
            }
            $np = if ($countableFoodSlugs -contains $slug) { Add-IndefiniteArticle $foodName } else { $foodName }
            $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want $np"
            if ($drinkSlugs -contains $slug) {
                $amToEn[(Normalize-Text "$am መጠጣት እፈልጋለሁ")] = "I want to drink $np"
                $amToEn[(Normalize-Text "$am ጠጣሁ")] = "I drank $np"
            } else {
                $amToEn[(Normalize-Text "$am መብላት እፈልጋለሁ")] = "I want to eat $np"
                $amToEn[(Normalize-Text "$am በላሁ")] = "I ate $np"
            }
            $amToEn[(Normalize-Text "እባክህ $am ስጠኝ")] = "Please give me $np"
        } elseif ($wt -eq 'place') {
            $placeName = switch ($slug) {
                'house'    { 'home' }
                'hospital' { 'hospital' }
                'market'   { 'market' }
                default    { $enLower }
            }
            if ($slug -eq 'house') {
                $amToEn[(Normalize-Text "ወደ $am መሄድ እፈልጋለሁ")] = 'I want to go home'
                $amToEn[(Normalize-Text "ወደ $am ሄድኩኝ")] = 'I went home'
                $amToEn[(Normalize-Text "ወደ $am እንሂድ")] = "Let's go home"
                $amToEn[(Normalize-Text "$am የት ነው")] = 'Where is home?'
            } elseif ($slug -eq 'school' -or $slug -eq 'church') {
                $amToEn[(Normalize-Text "ወደ $am መሄድ እፈልጋለሁ")] = "I want to go to $placeName"
                $amToEn[(Normalize-Text "ወደ $am ሄድኩኝ")] = "I went to $placeName"
                $amToEn[(Normalize-Text "ወደ $am እንሂድ")] = "Let's go to $placeName"
                $amToEn[(Normalize-Text "$am የት ነው")] = "Where is the ${placeName}?"
            } else {
                $amToEn[(Normalize-Text "ወደ $am መሄድ እፈልጋለሁ")] = "I want to go to the $placeName"
                $amToEn[(Normalize-Text "ወደ $am ሄድኩኝ")] = "I went to the $placeName"
                $amToEn[(Normalize-Text "ወደ $am እንሂድ")] = "Let's go to the $placeName"
                $amToEn[(Normalize-Text "$am የት ነው")] = "Where is the ${placeName}?"
            }
        } elseif ($wt -eq 'body') {
            $acc = if ($bodyAccusative1sg.ContainsKey($am)) { $bodyAccusative1sg[$am] } else { $am }
            if ($slug -eq 'teeth') {
                $amToEn[(Normalize-Text "$acc አመመኝ")] = 'My teeth hurt'
                $amToEn[(Normalize-Text "$acc አመመኝ መድሃኒት እፈልጋለሁ")] = 'My teeth hurt, I need medicine'
                $amToEn[(Normalize-Text "$acc አመመኝ እባክህ እርዳኝ")] = 'My teeth hurt, please help me'
            } else {
                $amToEn[(Normalize-Text "$acc አመመኝ")] = "My $enLower hurts"
                $amToEn[(Normalize-Text "$acc አመመኝ መድሃኒት እፈልጋለሁ")] = "My $enLower hurts, I need medicine"
                $amToEn[(Normalize-Text "$acc አመመኝ እባክህ እርዳኝ")] = "My $enLower hurts, please help me"
            }
        } elseif ($wt -eq 'feeling') {
            if ($slug -eq 'bandage') {
                $amToEn[(Normalize-Text 'ፋሻ እፈልጋለሁ')] = 'I need a bandage'
                $amToEn[(Normalize-Text 'እባክህ ፋሻ ስጠኝ')] = 'Please give me a bandage'
            } elseif ($slug -eq 'fever') {
                $amToEn[(Normalize-Text "$am አለኝ")] = 'I have a fever'
                $amToEn[(Normalize-Text "$am አለኝ እባክህ እርዳኝ")] = 'I have a fever, please help me'
            } elseif ($slug -eq 'pain') {
                $amToEn[(Normalize-Text "$am አለኝ")] = 'I have pain'
                $amToEn[(Normalize-Text "$am አለኝ እባክህ እርዳኝ")] = 'I have pain, please help me'
            } elseif ($slug -eq 'injection') {
                $amToEn[(Normalize-Text 'መርፌ እፈራለሁ')] = 'I am afraid of the injection'
                $amToEn[(Normalize-Text 'መርፌ አልፈልግም')] = 'I do not want an injection'
            } elseif ($slug -eq 'sick') {
                $amToEn[(Normalize-Text "$am እባክህ እርዳኝ")] = 'I am in pain, please help me'
                $amToEn[(Normalize-Text "በጣም $am")] = 'I am in a lot of pain'
                $amToEn[(Normalize-Text "አሁን $am")] = 'I am in pain now'
                $amToEn[(Normalize-Text "ዛሬ $am")] = 'I am in pain today'
            } elseif ($slug -eq 'hot') {
                $amToEn[(Normalize-Text "$am እባክህ እርዳኝ")] = 'I feel hot, please help me'
                $amToEn[(Normalize-Text "በጣም $am")] = 'I feel very hot'
                $amToEn[(Normalize-Text "አሁን $am")] = 'I feel hot now'
                $amToEn[(Normalize-Text "ዛሬ $am")] = 'I feel hot today'
            } elseif ($slug -eq 'cold') {
                $amToEn[(Normalize-Text "$am እባክህ እርዳኝ")] = 'I feel cold, please help me'
                $amToEn[(Normalize-Text "በጣም $am")] = 'I feel very cold'
                $amToEn[(Normalize-Text "አሁን $am")] = 'I feel cold now'
                $amToEn[(Normalize-Text "ዛሬ $am")] = 'I feel cold today'
            } elseif ($slug -eq 'thinking') {
                $amToEn[(Normalize-Text "በጣም $am")] = 'I am thinking deeply'
                $amToEn[(Normalize-Text "አሁን $am")] = 'I am thinking now'
                $amToEn[(Normalize-Text "ዛሬ $am")] = 'I am thinking today'
            } else {
                $adj = ($enLower -replace '^i am\s+', '').Trim()
                if ($slug -eq 'shy') { $adj = 'shy' }
                if ($slug -eq 'brave' -or $slug -eq 'lonely') {
                    $amToEn[(Normalize-Text "$am ነኝ")] = "I am $adj"
                    $amToEn[(Normalize-Text "በጣም $am ነኝ")] = "I am very $adj"
                } else {
                    $amToEn[(Normalize-Text "በጣም $am")] = "I am very $adj"
                    $amToEn[(Normalize-Text "አሁን $am")] = "I am $adj now"
                    $amToEn[(Normalize-Text "ዛሬ $am")] = "I am $adj today"
                }
            }
        } elseif ($wt -eq 'person') {
            $isFem = $femPeople -contains $am
            $cop = if ($isFem) { 'ነች' } else { 'ነው' }
            $came = if ($isFem) { 'መጣች' } else { 'መጣ' }
            $np = if ($possessivePersonMap.ContainsKey($slug)) {
                $possessivePersonMap[$slug]
            } else {
                "the $enLower"
            }
            $npCap = Capitalize-First $np
            $amToEn[(Normalize-Text "$am የት $cop")] = "Where is ${np}?"
            $amToEn[(Normalize-Text "${am}ን እፈልጋለሁ")] = "I want $np"
            $amToEn[(Normalize-Text "${am}ን እወዳለሁ")] = "I love $np"
            $amToEn[(Normalize-Text "$am $came")] = "$npCap came"
        } elseif ($wt -eq 'animal') {
            $artAnimal = Add-IndefiniteArticle $enLower
            $pluralAnimal = switch ($slug) {
                'sheep'     { 'sheep' }
                'fish'      { 'fish' }
                'mouse'     { 'mice' }
                'butterfly' { 'butterflies' }
                default     { "${enLower}s" }
            }
            $amToEn[(Normalize-Text "$am አየሁ")] = "I saw $artAnimal"
            $amToEn[(Normalize-Text "$am እወዳለሁ")] = "I love $pluralAnimal"
            $amToEn[(Normalize-Text "$am ቆንጆ ነው")] = "The $enLower is cute"
        } elseif ($catSlug -eq 'actions' -and $wt -eq 'verb') {
            if ($slug -ne 'sleep' -and $slug -ne 'fell') {
                $verbBase = ($enLower -replace '^to\s+', '').Trim()
                $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want to $verbBase"
                $amToEn[(Normalize-Text "$am ወደድኩ")] = "I like to $verbBase"
                $amToEn[(Normalize-Text "አሁን $am እፈልጋለሁ")] = "I want to $verbBase now"
            }
        } elseif ($wt -eq 'object') {
            $objName = if ($slug -eq 'toy') { 'toy' } else { $enLower }
            $np = if ($pluralOrMassObjectSlugs -contains $slug) {
                $objName
            } else {
                Add-IndefiniteArticle $objName
            }
            $amToEn[(Normalize-Text "$am እፈልጋለሁ")] = "I want $np"
            $amToEn[(Normalize-Text "$am አየሁ")] = "I saw $np"
            $amToEn[(Normalize-Text "እባክህ $am ስጠኝ")] = "Please give me $np"
        }
    }
}

$bundledContent = Get-Content -Raw -Encoding UTF8 $bundledPath
$matches = [regex]::Matches($bundledContent, "  '([^']+)': 'audio/am/(sent_[0-9a-f]+)\.mp3',")

$entries = @()
$missing = @()
$badGrammar = @()
foreach ($m in $matches) {
    $amKey = $m.Groups[1].Value -replace "\\'", "'"
    $sentId = $m.Groups[2].Value
    if ($amToEn.Contains($amKey)) {
        $enVal = $amToEn[$amKey]
        if ($enVal -match '/|Where is\s*$|a (apple|orange|eraser|elephant|ant|shoes|glasses|pants|socks|scissors|soap|medicine)\b|teeth hurts|Very i ') {
            $badGrammar += "$amKey => $enVal"
        }
        $entries += [PSCustomObject]@{ Am = $amKey; En = $enVal; Id = $sentId }
    } else {
        $missing += $amKey
    }
}

Write-Host "Matched: $($entries.Count), Missing: $($missing.Count), BadGrammar: $($badGrammar.Count)"
if ($missing.Count -gt 0) {
    $missing | Select-Object -First 10 | ForEach-Object { Write-Host "MISSING: $_" }
}
if ($badGrammar.Count -gt 0) {
    $badGrammar | Select-Object -First 10 | ForEach-Object { Write-Host "BAD GRAMMAR: $_" }
    throw "Grammar validation failed!"
}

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

    $regenerated = 0
    $skipped = 0
    foreach ($e in $entries) {
        $wavPath = Join-Path $outAudioDir "$($e.Id).wav"
        $unchanged = $previousEn.ContainsKey($e.Am) -and ($previousEn[$e.Am] -ceq $e.En)
        if ($unchanged -and (Test-Path $wavPath) -and ((Get-Item $wavPath).Length -gt 100)) {
            $skipped++
            continue
        }
        $synth.SetOutputToWaveFile($wavPath, $format)
        $synth.Speak($e.En)
        $synth.SetOutputToNull()
        $regenerated++
    }
    Write-Host "Sentence WAV update complete. Regenerated=$regenerated, Skipped=$skipped"
} finally {
    $synth.Dispose()
}
