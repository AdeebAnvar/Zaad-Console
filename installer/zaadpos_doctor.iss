; Zaad Console (formerly ZaadPOS Doctor) — Windows installer (Inno Setup 6+)
;
; Prerequisites:
;   1. flutter build windows --release
;   2. Open this script in Inno Setup Compiler and Build
;
; Output: installer\output\ZaadConsole_Setup_1.0.0.exe
;
; AppId is unchanged so this upgrades existing ZaadPOS Doctor installs.
; The POS starts the console as:
;   "{app}\zaad_console.exe" --db <pos.sqlite> --device-id <id> [--logs <dir>] [--backups <dir>]

#define MyAppName "Zaad Console"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "ZaadPOS"
#define MyAppExeName "zaad_console.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{A7E3B9C1-4F2D-4A8E-9B1C-2D5E8F0A3C6B}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; Use "Zaad Console" rather than the old "ZaadPOS Doctor" Start Menu folder.
UsePreviousGroup=no
OutputDir=output
OutputBaseFilename=ZaadConsole_Setup_{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Leftovers from ZaadPOS Doctor installs (renamed to Zaad Console).
Type: files; Name: "{app}\project_doctor.exe"
Type: filesandordirs; Name: "{autoprograms}\ZaadPOS Doctor"
Type: files; Name: "{autodesktop}\ZaadPOS Doctor.lnk"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
