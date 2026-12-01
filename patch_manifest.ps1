$p = "android\app\src\main\AndroidManifest.xml"
$t = Get-Content $p -Raw -Encoding UTF8
$t = $t -replace 'android:label="[^"]*"', 'android:label="LPA"'
if ($t -notmatch 'android.permission.INTERNET') {
  $intent = '<intent><action android:name="android.intent.action.VIEW"/><data android:scheme="tel"/></intent>'
  if ($t -match '<queries>') {
    $t = $t -replace '<queries>', ('<queries>' + $intent)
  } else {
    $t = $t -replace '</manifest>', ('<queries>' + $intent + '</queries></manifest>')
  }
  $t = $t -replace '<application', ('<uses-permission android:name="android.permission.INTERNET"/><application')
  Write-Host "AndroidManifest.xml patched."
} else {
  Write-Host "AndroidManifest.xml already patched."
}
Set-Content $p $t -Encoding UTF8
