param(
    [switch]$BuildApk,
    [switch]$BuildIos,
    [switch]$BuildIosSimulator,
    [switch]$BuildWindows,
    [switch]$BuildLinux,
    [switch]$BuildMacOS
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if ($BuildApk) {
    $pubspec = Get-Content (Join-Path $root "pubspec.yaml") -Raw -Encoding UTF8
    $versionMatch = [regex]::Match($pubspec, '(?m)^version:[ \t]*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)(?:\+[0-9A-Za-z.-]+)?[ \t]*\r?$')
    if (-not $versionMatch.Success) { throw "Invalid or missing version in pubspec.yaml" }
    $apkVersion = $versionMatch.Groups[1].Value
}
if (($BuildIos -or $BuildIosSimulator) -and -not $IsMacOS) {
    throw "iOS builds require macOS with Xcode."
}
if ($BuildWindows -and $env:OS -ne 'Windows_NT') {
    throw "Windows builds require Windows with Visual Studio."
}
if ($BuildLinux -and -not $IsLinux) {
    throw "Linux builds require Linux."
}
if ($BuildMacOS -and -not $IsMacOS) { throw "macOS builds require macOS with Xcode." }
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
  if ($BuildWindows -and !(Test-Path "$dest/windows/CMakeLists.txt")) {
    Run-Flutter -flutterArgs @('create', '--platforms=windows', '--org', 'at.vocwizard', '--project-name', $project, $dest)
  }
  if ($BuildLinux -and !(Test-Path "$dest/linux/CMakeLists.txt")) {
    Run-Flutter -flutterArgs @('create', '--platforms=linux', '--org', 'at.vocwizard', '--project-name', $project, $dest)
  }
  if ($BuildMacOS) {
    if (!(Test-Path "$dest/macos/Runner.xcodeproj/project.pbxproj")) {
      Run-Flutter -flutterArgs @('create', '--platforms=macos', '--org', 'at.vocwizard', '--project-name', $project, $dest)
    }
    $config = "$dest/macos/Runner/Configs/AppInfo.xcconfig"
    $c = Get-Content $config -Raw
    $c = $c -replace '(?m)^PRODUCT_NAME\s*=.*$', "PRODUCT_NAME = $name"
    [IO.File]::WriteAllText($config,$c)
    $iconTarget = "$dest/macos/Runner/Assets.xcassets/AppIcon.appiconset"
    Copy-Item "$root/macos_icons/$role/*" $iconTarget -Force
    foreach ($entitlement in @('DebugProfile.entitlements','Release.entitlements')) {
      $ep = "$dest/macos/Runner/$entitlement"
      foreach ($key in @('com.apple.security.network.client','com.apple.security.network.server','com.apple.security.files.user-selected.read-write','com.apple.security.device.camera')) {
        & /usr/libexec/PlistBuddy -c "Set :$key true" $ep 2>$null
        if ($LASTEXITCODE -ne 0) {
          & /usr/libexec/PlistBuddy -c "Add :$key bool true" $ep
          if ($LASTEXITCODE -ne 0) { throw "Cannot set entitlement $key" }
        }
      }
      & /usr/libexec/PlistBuddy -c 'Print :keychain-access-groups' $ep 2>$null
      if ($LASTEXITCODE -ne 0) {
        & /usr/libexec/PlistBuddy -c 'Add :keychain-access-groups array' $ep
        if ($LASTEXITCODE -ne 0) { throw 'Cannot configure Keychain entitlement' }
      }
    }
    $mp = "$dest/macos/Runner/Info.plist"
    foreach ($entry in @(@('NSLocalNetworkUsageDescription','Vokabeln und Lernfortschritte im WLAN synchronisieren.'),@('NSCameraUsageDescription','QR-Code des Elternservers scannen.'))) {
      & /usr/libexec/PlistBuddy -c "Set :$($entry[0]) $($entry[1])" $mp 2>$null
      if ($LASTEXITCODE -ne 0) {
        & /usr/libexec/PlistBuddy -c "Add :$($entry[0]) string $($entry[1])" $mp
        if ($LASTEXITCODE -ne 0) { throw 'Cannot configure macOS Info.plist' }
      }
    }
  }
  if ($BuildLinux) {
    $runner = "$dest/linux/runner/my_application.cc"
    $c = Get-Content $runner -Raw
    $c = $c -replace '(gtk_(?:window|header_bar)_set_title\([^,]+,\s*)"[^"\r\n]*"', ('$1"' + $name + '"')
    [IO.File]::WriteAllText($runner,$c)
  }
  if ($BuildWindows) {
    Copy-Item "$root/windows_icons/$role.ico" "$dest/windows/runner/resources/app_icon.ico" -Force
    $winMain = "$dest/windows/runner/main.cpp"
    $w = Get-Content $winMain -Raw
    $w = $w -replace 'window\.Create\(L"[^"]*"', ('window.Create(L"' + $name + '"')
    [IO.File]::WriteAllText($winMain,$w)

    # Ensure Flutter installs into the local Windows build bundle.
    $cmake = "$dest/windows/CMakeLists.txt"
    $c = Get-Content $cmake -Raw
    $c = $c -replace '(?m)^[ \t]*if\(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT\)\s*\r?\n([ \t]*set\(CMAKE_INSTALL_PREFIX[^\r\n]+\))\s*\r?\n[ \t]*endif\(\)', '$1'
    [IO.File]::WriteAllText($cmake,$c)
  }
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
  [IO.File]::WriteAllText($gradle,$g)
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
        "$root/${project}_${apkVersion}.apk" -Force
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
    if ($BuildWindows) {
      Run-Flutter -flutterArgs @('build','windows','--release',"--dart-define=APP_ROLE=$role")
      $release = Join-Path $dest 'build/windows/x64/runner/Release'
      if (!(Test-Path (Join-Path $release "$project.exe"))) { throw "Windows executable missing: $project" }
      Compress-Archive -Path "$release/*" -DestinationPath "$root/${project}_windows.zip" -Force
    }
    if ($BuildMacOS) {
      Run-Flutter -flutterArgs @('build','macos','--release',"--dart-define=APP_ROLE=$role")
      $bundle = Join-Path $dest "build/macos/Build/Products/Release/$name.app"
      if (!(Test-Path $bundle)) { throw "macOS bundle missing: $bundle" }
      & ditto -c -k --sequesterRsrc --keepParent $bundle "$root/${project}_macos.zip"
      if ($LASTEXITCODE -ne 0) { throw "macOS packaging failed: $project" }
    }
    if ($BuildLinux) {
      Run-Flutter -flutterArgs @('build','linux','--release',"--dart-define=APP_ROLE=$role")
      $bundle = Join-Path $dest 'build/linux/x64/release/bundle'
      if (!(Test-Path (Join-Path $bundle $project))) { throw "Linux executable missing: $project" }
      $iconDir = if ($role -eq 'parent') { 'parent_ios_icons' } else { 'child_ios_icons' }
      Copy-Item "$root/$iconDir/Icon-App-1024x1024@1x.png" "$bundle/icon.png" -Force
      & tar -czf "$root/${project}_linux.tar.gz" -C $bundle .
      if ($LASTEXITCODE -ne 0) { throw "Linux packaging failed: $project" }
    }
  } finally {
    Pop-Location
  }
}
