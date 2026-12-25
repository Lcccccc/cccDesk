; Inno Setup script for Ccc Desk (based on RustDesk 1.5.5).
; Build: "D:\tools\InnoSetup\ISCC.exe" deploy\windows\CccDesk.iss
; Prerequisite: dist\stage contains the Flutter Release output plus VC runtime DLLs.
; For official builds, deploy\windows\ccc_build_config.iss (gitignored) provides
; the server defaults used to seed a fresh service configuration.

#define MyAppName "Ccc Desk"
#define MyAppVersion "0.8.10"
#define MyAppPublisher "Ccc Desk"
#define MyAppExeName "rustdesk.exe"
#define MyAppId "{{5B0E2D6A-2F53-4E1C-9B09-3A7C1C8D6F10}}"

#ifexist "ccc_build_config.iss"
  #include "ccc_build_config.iss"
#else
  #define CCC_ID_SERVER ""
  #define CCC_RELAY_SERVER ""
  #define CCC_SERVER_KEY ""
#endif

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\CccDesk
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
UsePreviousAppDir=yes
DisableDirPage=no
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
Source: "install_service.ps1"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Registry]
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "CccDesk"; ValueData: """{app}\{#MyAppExeName}"""; Flags: uninsdeletevalue
Root: HKLM; Subkey: "Software\RustDesk\InstallState\RustDesk"; ValueType: string; ValueName: "InstallLocation"; ValueData: "{app}"; Flags: uninsdeletekey

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{tmp}\install_service.ps1"" -AppDir ""{app}"" -UserConfig ""{userappdata}\RustDesk\config"" -IdServer ""{#CCC_ID_SERVER}"" -RelayServer ""{#CCC_RELAY_SERVER}"" -ServerKey ""{#CCC_SERVER_KEY}"""; Flags: runhidden waituntilterminated; StatusMsg: "Installing Ccc Desk service..."
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent runasoriginaluser
Filename: "{app}\{#MyAppExeName}"; Flags: nowait runasoriginaluser; Check: IsSilentUpdate

[UninstallRun]
Filename: "sc.exe"; Parameters: "stop RustDesk"; Flags: runhidden waituntilterminated; RunOnceId: "StopService"
Filename: "taskkill.exe"; Parameters: "/F /IM rustdesk.exe"; Flags: runhidden waituntilterminated; RunOnceId: "KillApp"
Filename: "sc.exe"; Parameters: "delete RustDesk"; Flags: runhidden waituntilterminated; RunOnceId: "DeleteService"
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Ccc Desk Service"""; Flags: runhidden waituntilterminated; RunOnceId: "DeleteFirewallRule"

[Code]
procedure InitializeWizard;
var
  OldPerUserDir: String;
begin
  { Old versions installed per-user under LocalAppData; move those to Program Files. }
  OldPerUserDir := LowerCase(ExpandConstant('{localappdata}\Programs\CccDesk'));
  if Pos(OldPerUserDir, LowerCase(WizardForm.DirEdit.Text)) = 1 then
    WizardForm.DirEdit.Text := ExpandConstant('{autopf}\CccDesk');
end;

function IsSilentUpdate(): Boolean;
begin
  Result := WizardSilent;
end;

procedure RemoveOldPerUserInstall;
var
  FindRec: TFindRec;
  Dir, Exe: String;
  ResultCode: Integer;
begin
  Dir := ExpandConstant('{localappdata}\Programs\CccDesk');
  if FindFirst(Dir + '\unins*.exe', FindRec) then
  begin
    try
      repeat
        Exe := Dir + '\' + FindRec.Name;
        Exec(Exe, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
        Break;
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec('sc.exe', 'stop RustDesk', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM rustdesk.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM ccc_desk.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);

  { Remove the previous per-user Ccc Desk installation (same AppId, older layout). }
  RemoveOldPerUserInstall;

  Result := '';
end;
