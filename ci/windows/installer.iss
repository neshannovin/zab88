; Shavix Windows installer (Inno Setup 6)
; Built automatically by .github/workflows/build-windows.yml
; Values passed from CI:  /DAppVersion=2.1.0  /DSrcDir=...\Release  /DOutDir=...\dist

#ifndef AppVersion
  #define AppVersion "2.1.0"
#endif
#ifndef SrcDir
  #define SrcDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutDir
  #define OutDir "..\..\dist"
#endif

[Setup]
AppId={{8F3C2A51-6B7E-4E2B-9C1D-5A7F3E2B9D10}
AppName=Shavix
AppVersion={#AppVersion}
AppVerName=Shavix {#AppVersion}
AppPublisher=Shavix
DefaultDirName={autopf}\Shavix
DefaultGroupName=Shavix
DisableProgramGroupPage=yes
OutputDir={#OutDir}
OutputBaseFilename=Shavix-Setup-{#AppVersion}
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\shavix.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=yes
MinVersion=10.0.17763

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SrcDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Shavix"; Filename: "{app}\shavix.exe"
Name: "{autoprograms}\Shavix Diagnostics"; Filename: "{app}\Shavix-Diagnostics.cmd"
Name: "{autodesktop}\Shavix"; Filename: "{app}\shavix.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\shavix.exe"; Description: "{cm:LaunchProgram,Shavix}"; Flags: nowait postinstall skipifsilent
