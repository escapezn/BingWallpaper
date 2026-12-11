Param (
    $Path = $env:WallpaperPath,
    $Resolution = ($env:WallpaperResolution, '1920x1080' | Select-Object -First 1),
    $EnSearch = ($env:WallpaperEnSearch, 0 | Select-Object -First 1),
    $DaysAgo = ($env:WallpaperDaysAgo, 0 | Select-Object -First 1),
    $LockScreen = ($env:WallpaperLockScreen, 1 | Select-Object -First 1),
    $LockScreenEnSearch = $env:WallpaperLockScreenEnSearch,
    $LockScreenDaysAgo = $env:WallpaperLockScreenDaysAgo
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
if ($null -eq $LockScreenEnSearch -or $LockScreenEnSearch -eq '') { $LockScreenEnSearch = $EnSearch }
if ($null -eq $LockScreenDaysAgo -or $LockScreenDaysAgo -eq '') { $LockScreenDaysAgo = $DaysAgo }
$Wallpaper = "$env:TMP\wallpaper.jpg"
$WallpaperBitmap = "$env:TMP\wallpaper.bmp"

# Download wallpaper
$WebClient = New-Object Net.WebClient
$WebClient.Encoding = [Text.Encoding]::UTF8
function Get-BingWallpaper($TargetPath, $ImageDaysAgo, $ImageEnSearch) {
    $Bing = [Xml]$WebClient.DownloadString("https://www.bing.com/HPImageArchive.aspx?n=1&mkt=$PSCulture&idx=$ImageDaysAgo&ensearch=$ImageEnSearch")
    $WebClient.DownloadFile("https://www.bing.com$($Bing.images.image.urlBase)_$Resolution.jpg", $TargetPath)
}
Get-BingWallpaper $Wallpaper $DaysAgo $EnSearch

# Set wallpaper
Add-Type -Assembly System.Drawing
$Bitmap = [Drawing.Bitmap]$Wallpaper
$Bitmap.Save($WallpaperBitmap, 'bmp')
$Bitmap.Dispose()

(Add-Type '[DllImport("user32.dll")]public static extern bool SystemParametersInfo (uint uiAction, uint uiParam, String pvParam, uint fWinIni);' -Name '_' -PassThru)::SystemParametersInfo(20, 0, $WallpaperBitmap, 3)

# Set lock screen wallpaper (Windows 10+ & Windows PowerShell 5.1)
if ($LockScreen -ne '0' -and $LockScreen -ne 0 -and
    $PSVersionTable.PSVersion.Major -le 5 -and
    [Environment]::OSVersion.Version.Major -ge 10) {
    $LockScreenWallpaper = $null
    try {
        if ("$LockScreenDaysAgo" -eq "$DaysAgo" -and "$LockScreenEnSearch" -eq "$EnSearch") {
            $LockScreenImage = $Wallpaper
        }
        else {
            $LockScreenWallpaper = "$env:TMP\lockscreen.jpg"
            Get-BingWallpaper $LockScreenWallpaper $LockScreenDaysAgo $LockScreenEnSearch
            $LockScreenImage = $LockScreenWallpaper
        }

        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $AsTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and
            $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
        })[0]
        $AsTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and
            $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
        })[0]

        [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
        [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime] | Out-Null

        $FileTask = $AsTaskGeneric.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($LockScreenImage)))
        $FileTask.Wait(-1) | Out-Null
        $SetTask = $AsTaskAction.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($FileTask.Result)))
        $SetTask.Wait(-1) | Out-Null
    }
    catch {
        Write-Warning "Failed to set lock screen wallpaper: $_"
    }
    finally {
        if ($LockScreenWallpaper -and (Test-Path $LockScreenWallpaper)) {
            Remove-Item $LockScreenWallpaper -Force
        }
    }
}

# Save wallpaper if $env:WallpaperPath is set
if ($Path) {
    if ($Path -notmatch '.jpg$') {
        $Path = Join-Path $Path '%Y-%m-%d.jpg'
    }
    Copy-Item $Wallpaper $(Get-Date -UFormat $Path) -Force
}
Remove-Item $Wallpaper -Force

# Update launcher
$Launcher = "$env:ALLUSERSPROFILE\BingWallpaper.ps1"
if (Test-Path $Launcher) {
    @'
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
(New-Object Net.WebClient).DownloadString('https://cdn.jsdelivr.net/gh/star2000/BingWallpaper@master/wallup.ps1') | iex
'@ | Set-Content -Path $Launcher -Encoding ASCII
}

# Count
$ErrorActionPreference = 'SilentlyContinue'
$WebClient.DownloadString('https://cdn.jsdelivr.net/gh/star2000/count@2/count')
