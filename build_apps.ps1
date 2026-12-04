param(
    [switch]$BuildApk,
    [switch]$BuildIos,
    [switch]$BuildIosSimulator
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (($BuildIos -or $BuildIosSimulator) -and -not $IsMacOS) {
    throw "iOS builds require macOS with Xcode."
}
function Run-Flutter {
    param([string[]]$flutterArgs)
    & flutter @flutterArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter fehlgeschlagen: $($flutterArgs -join ' ')"
    }
}
foreach ($role in @('parent','child')) {
  $name = if ($role -eq 'parent') { 'Voc Wizard Parent' } else { 'Voc Wizard' }
  $project = "voc_wizard_$role"
  $dest = Join-Path $root "apps/$project"
  if (!(Test-Path $dest)) { Run-Flutter -flutterArgs @('create', '--platforms=android,ios', '--org', 'at.vocwizard', '--project-name', $project, $dest) }
  Copy-Item "$root/lib/*" "$dest/lib" -Recurse -Force
  Copy-Item "$root/pubspec.yaml" "$dest/pubspec.yaml" -Force
  Copy-Item "$root/android/app/src/main/res/*" "$dest/android/app/src/main/res" -Recurse -Force
  if ($role -eq 'parent') { Copy-Item "$root/parent_res/*" "$dest/android/app/src/main/res" -Recurse -Force }
  $manifest = "$dest/android/app/src/main/AndroidManifest.xml"
  $xml = Get-Content $manifest -Raw
  $xml = [regex]::Replace($xml, 'android:label="[^"]*"', "android:label=`"$name`"")
  if ($xml -notmatch 'android.permission.INTERNET') { $xml = $xml -replace '(<manifest\b[^>]*>)', ('$1' + "`n    <uses-permission android:name=`"android.permission.INTERNET`" />") }
  if ($xml -notmatch 'android:usesCleartextTraffic') { $xml = $xml -replace '<application\b', '<application android:usesCleartextTraffic="true"' }
  if ($xml -notmatch 'android.intent.action.TTS_SERVICE') {
    $ttsQuery = '<intent><action android:name="android.intent.action.TTS_SERVICE" /></intent>'
    if ($xml -match '<queries\s*>') { $xml = $xml -replace '<queries\s*>', ('<queries>' + $ttsQuery) }
    else { $xml = $xml -replace '</manifest>', ('<queries>' + $ttsQuery + '</queries></manifest>') }
  }
  if ($role -eq 'parent') {
    if ($xml -notmatch 'VOC_WIZARD_CSV_FILTERS') {
      $filters = @'
<!-- VOC_WIZARD_CSV_FILTERS -->
<intent-filter>
  <action android:name="android.intent.action.VIEW" />
  <category android:name="android.intent.category.DEFAULT" />
  <data android:scheme="content" />
  <data android:scheme="file" />
  <data android:mimeType="text/csv" />
  <data android:mimeType="application/csv" />
  <data android:mimeType="application/vnd.ms-excel" />
</intent-filter>
<intent-filter>
  <action android:name="android.intent.action.SEND" />
  <category android:name="android.intent.category.DEFAULT" />
  <data android:mimeType="text/csv" />
  <data android:mimeType="application/csv" />
  <data android:mimeType="application/vnd.ms-excel" />
  <data android:mimeType="application/octet-stream" />
  <data android:mimeType="text/plain" />
</intent-filter>
'@
      $xml = $xml -replace '</activity>', ($filters + "`n</activity>")
    }
    $activity = Get-ChildItem "$dest/android/app/src/main/kotlin" -Filter MainActivity.kt -Recurse | Select-Object -First 1
    if (!$activity) { throw 'MainActivity.kt fehlt' }
    $package = [regex]::Match((Get-Content $activity.FullName -Raw), '(?m)^package\s+[^\r\n]+').Value
    if (!$package) { throw 'Kotlin package fehlt' }
    $native = (Get-Content "$root/android_integration/MainActivity.kt" -Raw) -replace '(?m)^package[^\r\n]+', $package
    [IO.File]::WriteAllText($activity.FullName,$native)
  }
  [IO.File]::WriteAllText($manifest,$xml)
  $gradle = "$dest/android/app/build.gradle.kts"
  if (!(Test-Path $gradle)) { throw 'Aktuelles Flutter mit Kotlin Gradle DSL erforderlich.' }
  $g = Get-Content $gradle -Raw
  $g = $g -replace 'minSdk\s*=\s*flutter.minSdkVersion','minSdk = 23'
  # ML Kit optional scripts are not used by Voc Wizard (Latin OCR only).
  $rules = "$dest/android/app/proguard-rules.pro"
  $existing = if (Test-Path $rules) { [IO.File]::ReadAllText($rules) } else { '' }
  foreach ($script in @('chinese','devanagari','japanese','korean')) {
    $rule = "-dontwarn com.google.mlkit.vision.text.$script.**"
    if (!$existing.Contains($rule)) { $existing += "`r`n$rule`r`n" }
  }
  [IO.File]::WriteAllText($rules,$existing)
  if ($g -notmatch '"proguard-rules\.pro"') {
    if ($g -notmatch 'release\s*\{') { throw 'Release block not found in build.gradle.kts' }
    $g = [regex]::Replace($g, 'release\s*\{', 'release {' + "`n            proguardFiles(getDefaultProguardFile(`"proguard-android-optimize.txt`"), `"proguard-rules.pro`")")
  }
  [IO.File]::WriteAllText($gradle,$g)
  Write-Host "R8 rules configured: $project"
  $iosIcons = if ($role -eq 'parent') { 'parent_ios_icons' } else { 'child_ios_icons' }
  Copy-Item "$root/$iosIcons/*" "$dest/ios/Runner/Assets.xcassets/AppIcon.appiconset" -Force
  $plist = "$dest/ios/Runner/Info.plist"
  $x = Get-Content $plist -Raw
  $x = [regex]::Replace($x,'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)', '${1}'+$name+'${2}')
  if ($x -notmatch 'NSLocalNetworkUsageDescription') { $x = $x -replace '</dict>\s*</plist>','<key>NSLocalNetworkUsageDescription</key><string>Vokabeln und Lernfortschritte im WLAN synchronisieren.</string><key>NSCameraUsageDescription</key><string>QR-Code und Vokabelseiten erfassen.</string><key>NSPhotoLibraryUsageDescription</key><string>Vokabelseiten importieren.</string><key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict></dict></plist>' }
  [IO.File]::WriteAllText($plist,$x)
  # Set minimum iOS deployment target for Google ML Kit.
  $iosMinVersion = '15.5'

  $pbxproj = "$dest/ios/Runner.xcodeproj/project.pbxproj"
  $p = Get-Content $pbxproj -Raw
  $p = $p -replace 'IPHONEOS_DEPLOYMENT_TARGET\s*=\s*[\d.]+;', "IPHONEOS_DEPLOYMENT_TARGET = $iosMinVersion;"
  [IO.File]::WriteAllText($pbxproj, $p)

  $podfile = "$dest/ios/Podfile"
  if (Test-Path $podfile) {
    $p = Get-Content $podfile -Raw
    if ($p -match "(?m)^\s*#?\s*platform\s+:ios,.*$") {
      $p = $p -replace "(?m)^\s*#?\s*platform\s+:ios,.*$", "platform :ios, '$iosMinVersion'"
    } else {
      $p = "platform :ios, '$iosMinVersion'`n" + $p
    }
    [IO.File]::WriteAllText($podfile, $p)
  }
  Remove-Item "$dest/test/widget_test.dart" -ErrorAction SilentlyContinue
  Copy-Item "$root/test/*" "$dest/test" -Force
    Push-Location $dest
  try {
    Run-Flutter -flutterArgs @('pub', 'get')

    if ($BuildApk) {
      Run-Flutter -flutterArgs @(
        'build',
        'apk',
        '--release',
        "--dart-define=APP_ROLE=$role"
      )

      Copy-Item `
        'build/app/outputs/flutter-apk/app-release.apk' `
        "$root/$project.apk" -Force
    }

    if ($BuildIos) {
      Run-Flutter -flutterArgs @(
        'build',
        'ios',
        '--release',
        '--no-codesign',
        "--dart-define=APP_ROLE=$role"
      )
    }
    if ($BuildIosSimulator) {
      Run-Flutter -flutterArgs @(
        'build',
        'ios',
        '--simulator',
        '--debug',
        "--dart-define=APP_ROLE=$role"
      )
    }
  } finally {
    Pop-Location
  }
}
