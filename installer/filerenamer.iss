; Inno Setup 7 script for FileRenamer (Windows x64).
;
; Build the installer with installer\build.ps1. It builds the Flutter release
; app, checks it, and passes the version from pubspec.yaml to this script.
; The finished installer is build\installer\FileRenamer-Setup-<version>.exe.
;
; The version lives only in pubspec.yaml. Never type it into this file.

#ifndef AppVersion
  #error Run installer\build.ps1, or pass /DAppVersion=x.y.z to ISCC.
#endif

#define AppName      "FileRenamer"
#define AppExeName   "filerenamer.exe"
#define AppPublisher "FileRenamer Project"
#define AppURL       "https://github.com/chuanqnqc/renamer"
; Flutter's release output folder, relative to this script.
#define Release      "..\build\windows\x64\runner\Release"

[Setup]
; NEVER change AppId. Windows uses it to find an existing install, so an
; upgrade replaces the old version in place instead of installing beside it.
AppId={{76932FA7-3DBB-4FC5-9C39-43F87F40A5BC}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
VersionInfoVersion={#AppVersion}
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} Setup

; No AppMutex: FileRenamer does no long background work and holds no named mutex.

; FileRenamer renames files in any folder the user picks, which may be reached
; through junctions, symlinks or redirected folders. Setup does not elevate, so
; the app launched from the last page would inherit Setup's RedirectionGuard
; and be blocked from those paths. Turn it off.
RedirectionGuard=no

; Per-user install, no admin rights needed. The dialog still lets someone with
; admin rights install for all users.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes

; Flutter Windows builds are 64-bit only.
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

; Wizard pages: license (GNU AGPL v3), terms of use and privacy, and a
; getting-started page after the install.
LicenseFile=..\LICENSE
InfoBeforeFile=TERMS_AND_PRIVACY.txt
InfoAfterFile=GETTING_STARTED.txt

SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
OutputDir=..\build\installer
OutputBaseFilename={#AppName}-Setup-{#AppVersion}

[Languages]
; The app's UI is English only.
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Flutter's data folder (assets, AOT code, ICU data) is replaced as a whole by
; each version. Remove the old one so no stale files survive an upgrade.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

; User data is deliberately NOT deleted on uninstall. Saved presets and the
; undo history live in the user's AppData folder (%APPDATA%), not in {app}, so
; that they survive an uninstall/reinstall or an upgrade. There is no
; [UninstallDelete] entry for them on purpose.
