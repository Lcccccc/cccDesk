; Inno Setup script for Ccc Desk (based on RustDesk 1.5.5).
; Build: "D:\tools\InnoSetup\ISCC.exe" deploy\windows\CccDesk.iss
; Prerequisite: dist\stage contains the Flutter Release output plus VC runtime DLLs.

#define MyAppName "Ccc Desk"
#define MyAppVersion "0.8.5"
#define MyAppPublisher "Ccc Desk"
#define MyAppExeName "rustdesk.exe"
#define MyAppId "{{5B0E2D6A-2F53-4E1C-9B09-3A7C1C8D6F10}}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\CccDesk
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\dist
OutputBaseFilename=CccDesk-Setup-{#MyAppVersion}
SetupIconFile=..\..\flutter\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
SetupLogging=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: checkedonce

[Files]
Source: "..\..\dist\stage\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "CccDesk"; ValueData: """{app}\{#MyAppExeName}"""; Flags: uninsdeletevalue

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{#MyAppExeName}"; Flags: nowait; Check: IsSilentUpdate

[Code]
function IsSilentUpdate(): Boolean;
begin
  Result := WizardSilent;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
  OldUninstaller: String;
begin
  Exec('taskkill.exe', '/F /IM rustdesk.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM ccc_desk.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  { Migrate from the legacy Ccc-UU installation that used the same folder and AppId. }
  OldUninstaller := ExpandConstant('{app}\unins000.exe');
  if FileExists(OldUninstaller) and not FileExists(ExpandConstant('{app}\rustdesk.exe')) then
    Exec(OldUninstaller, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Result := '';
end;
