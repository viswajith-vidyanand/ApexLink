; Inno Setup script for ApexLink Bridge (Windows x64)
; Compiled automatically in GitHub Actions (.github/workflows/release.yml)

#define AppName "ApexLink Bridge"
#define AppPublisher "ApexLink"
#define AppExeName "SimRacingController.Bridge.Desktop.exe"
#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef StageDir
  #define StageDir "..\dist\windows-bridge"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

[Setup]
AppId={{7E8A4D2F-59C2-4D5A-9A7B-1F6D3456C101}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\ApexLink Bridge
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
OutputDir={#OutputDir}
OutputBaseFilename=ApexLink-Setup-win-x64
SetupIconFile=..\bridge\src\SimRacingController.Bridge.Desktop\Assets\app.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "vigembus"; Description: "Install ViGEmBus virtual Xbox 360 driver (skips if already installed)"; GroupDescription: "Driver & Network Setup:"
Name: "firewall"; Description: "Allow ApexLink Bridge UDP 20127 (Forza telemetry), 20128 (Phone input) & 20131 (LAN Scan)"; GroupDescription: "Driver & Network Setup:"

[Files]
Source: "{#StageDir}\SimRacingController.Bridge.Desktop.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\SimRacingController.Bridge.Cli.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\ViGEmBus_1.22.0_x64_x86_arm64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Tasks: vigembus; Check: NeedsViGEmBusInstall

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{tmp}\ViGEmBus_1.22.0_x64_x86_arm64.exe"; Parameters: "/qn /norestart"; StatusMsg: "Installing ViGEmBus virtual Xbox 360 driver..."; Flags: waituntilterminated runhidden; Tasks: vigembus; Check: NeedsViGEmBusInstall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - FH6 Data Out (UDP 20127)"""; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - Phone Control (UDP 20128)"""; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - LAN Discovery (UDP 20131)"""; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""ApexLink Bridge - FH6 Data Out (UDP 20127)"" dir=in action=allow protocol=UDP localport=20127 program=""{app}\{#AppExeName}"" profile=private,public"; StatusMsg: "Allowing Forza Data Out telemetry port (UDP 20127)..."; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""ApexLink Bridge - Phone Control (UDP 20128)"" dir=in action=allow protocol=UDP localport=20128 program=""{app}\{#AppExeName}"" profile=private,public"; StatusMsg: "Allowing phone controller port (UDP 20128)..."; Flags: runhidden; Tasks: firewall
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""ApexLink Bridge - LAN Discovery (UDP 20131)"" dir=in action=allow protocol=UDP localport=20131 program=""{app}\{#AppExeName}"" profile=private,public"; StatusMsg: "Allowing LAN discovery port (UDP 20131)..."; Flags: runhidden; Tasks: firewall
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - FH6 Data Out (UDP 20127)"""; Flags: runhidden; RunOnceId: "DelFw20127"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - Phone Control (UDP 20128)"""; Flags: runhidden; RunOnceId: "DelFw20128"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""ApexLink Bridge - LAN Discovery (UDP 20131)"""; Flags: runhidden; RunOnceId: "DelFw20131"

[Code]
function NeedsViGEmBusInstall(): Boolean;
begin
  Result := not RegKeyExists(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Services\ViGEmBus');
end;
