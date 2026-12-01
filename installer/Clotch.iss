; Inno Setup script for Clotch (per-user install, no admin rights).
; Build through tools/build-installer.ps1, which publishes the app and passes:
;   /DAppVersion=x.y.z   version from Directory.Build.props
;   /DFlavor=sc|fd       sc = self-contained exe, fd = framework-dependent exe
;   /DSourceDir=<dir>    dotnet publish output that holds Clotch.exe
;   /DOutputDir=<dir>    where the setup exe is written

#ifndef AppVersion
  #error AppVersion is not defined
#endif
#ifndef Flavor
  #define Flavor "sc"
#endif
#ifndef SourceDir
  #error SourceDir is not defined
#endif
#ifndef OutputDir
  #define OutputDir "..\artifacts\installer"
#endif

#if Flavor == "fd"
  #define FlavorSuffix "-fd"
  #define FlavorLabel "framework-dependent"
#else
  #define FlavorSuffix ""
  #define FlavorLabel "self-contained"
#endif

#define AppName "Clotch"
#define AppExe "Clotch.exe"
#define AppPublisher "AndreCat08"
#define AppUrl "https://github.com/AndreCat08/clotch"

[Setup]
; Both flavors share one AppId and folder, so installing one replaces the other.
AppId={{B8C3F0E2-4D7A-4C1E-9A5B-6E2F1D8C7A31}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}/releases
VersionInfoVersion={#AppVersion}
VersionInfoDescription={#AppName} setup ({#FlavorLabel})
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir={#OutputDir}
OutputBaseFilename={#AppName}-{#AppVersion}-setup-x64{#FlavorSuffix}
SetupIconFile=..\src\Clotch.App\Assets\clotch.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Clotch is a tray app without a main window, so ask Restart Manager to terminate it.
CloseApplications=force
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "autostart"; Description: "Run {#AppName} when Windows starts"; GroupDescription: "Startup:"; Flags: unchecked

[Files]
Source: "{#SourceDir}\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
; Same key and value format as Clotch.Core.Settings.AutoStart, so the tray menu shows it as enabled.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "{#AppName}"; ValueData: """{app}\{#AppExe}"""; Tasks: autostart

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM {#AppExe}"; Flags: runhidden; RunOnceId: "StopClotch"

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  // The autostart value may also have been set from the tray menu, so remove it on uninstall.
  if CurUninstallStep = usPostUninstall then
    RegDeleteValue(HKEY_CURRENT_USER, RunKey, '{#AppName}');
end;

#if Flavor == "fd"
const
  RuntimeUrl = 'https://dotnet.microsoft.com/download/dotnet/10.0';

function HasDesktopRuntime10: Boolean;
var
  FindRec: TFindRec;
begin
  Result := False;
  if FindFirst(ExpandConstant('{commonpf64}\dotnet\shared\Microsoft.WindowsDesktop.App\10.*'), FindRec) then
  begin
    try
      repeat
        if FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
          Result := True;
      until Result or not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

function InitializeSetup: Boolean;
var
  ErrorCode: Integer;
begin
  Result := True;
  if HasDesktopRuntime10 then
    Exit;
  case SuppressibleMsgBox(
    'This build of {#AppName} needs the .NET 10 Desktop Runtime (x64), which was not found.' + #13#10#13#10 +
    'Yes: open the download page and continue setup.' + #13#10 +
    'No: continue setup without it (Clotch will not start until the runtime is installed).' + #13#10 +
    'Cancel: exit setup.' + #13#10#13#10 +
    'Alternatively, use the self-contained installer, which does not need .NET.',
    mbConfirmation, MB_YESNOCANCEL, IDNO) of
    IDYES: ShellExec('open', RuntimeUrl, '', '', SW_SHOWNORMAL, ewNoWait, ErrorCode);
    IDCANCEL: Result := False;
  end;
end;
#endif
