#ifndef AppVersion
  #define AppVersion "1.0.1"
#endif
#ifndef StageDir
  #error "StageDir must be defined."
#endif
#ifndef RepoDir
  #error "RepoDir must be defined."
#endif
#ifndef OutputRoot
  #define OutputRoot "."
#endif

[Setup]
AppId={{8D4F2C91-5A3E-47B8-9C14-6E2B7A0D3F52}
AppName=PVDCalc
AppVersion={#AppVersion}
AppPublisher=Oleksiy Penkov / APS Technology
AppPublisherURL=https://github.com/OleksiyPenkov/PVDCalc
AppSupportURL=https://github.com/OleksiyPenkov/PVDCalc/issues
DefaultDirName={autopf}\PVDCalc
DefaultGroupName=PVDCalc
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
ChangesAssociations=yes
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
LicenseFile={#RepoDir}\LICENSE
SetupIconFile={#RepoDir}\Artwork\Windows\AppIcon.ico
UninstallDisplayIcon={app}\PVDCalc.exe
OutputDir={#OutputRoot}
OutputBaseFilename=PVDCalc-Setup-{#AppVersion}

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "pvdxassoc"; Description: "Associate .pvdx project files with PVDCalc"; GroupDescription: "File associations:"; Flags: unchecked

[Registry]
Root: HKA; Subkey: "Software\Classes\.pvdx"; ValueType: string; ValueName: ""; ValueData: "PVDCalc.Project"; Flags: uninsdeletevalue uninsdeletekeyifempty; Tasks: pvdxassoc
Root: HKA; Subkey: "Software\Classes\PVDCalc.Project"; ValueType: string; ValueName: ""; ValueData: "PVDCalc Project"; Flags: uninsdeletekey; Tasks: pvdxassoc
Root: HKA; Subkey: "Software\Classes\PVDCalc.Project\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\PVDCalc.exe,0"; Tasks: pvdxassoc
Root: HKA; Subkey: "Software\Classes\PVDCalc.Project\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\PVDCalc.exe"" ""%1"""; Tasks: pvdxassoc

[InstallDelete]
Type: files; Name: "{app}\data\default_ads_c310.pvdx"
Type: files; Name: "{app}\data\demos\01_ads_c310_sio2_lvf.pvdx"
Type: files; Name: "{app}\data\demos\06_ads_c310_real_6flange_carousel.pvdx"
Type: files; Name: "{userdocs}\PVDCalc\Demos\01_ads_c310_sio2_lvf.pvdx"; Check: not IsAdminInstallMode
Type: files; Name: "{userdocs}\PVDCalc\Demos\06_ads_c310_real_6flange_carousel.pvdx"; Check: not IsAdminInstallMode

[Files]
Source: "{#StageDir}\PVDCalc.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\PVDCalcCLI.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\PVDCalcMCP.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\data\materials.json"; DestDir: "{app}\data"; Flags: ignoreversion
Source: "{#StageDir}\data\default_ads.pvdx"; DestDir: "{app}\data"; Flags: ignoreversion
Source: "{#StageDir}\data\demos\*.pvdx"; DestDir: "{app}\data\demos"; Flags: ignoreversion
Source: "{#StageDir}\data\demos\*.pvdx"; DestDir: "{userdocs}\PVDCalc\Demos"; Flags: ignoreversion onlyifdoesntexist uninsneveruninstall; Check: not IsAdminInstallMode
Source: "{#StageDir}\Help\*"; DestDir: "{app}\Help"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PVDCalc"; Filename: "{app}\PVDCalc.exe"; WorkingDir: "{app}"
Name: "{group}\PVDCalc User Manual"; Filename: "{app}\Help\index.html"; WorkingDir: "{app}\Help"
Name: "{group}\PVDCalc Demo Projects"; Filename: "{userdocs}\PVDCalc\Demos"; Check: not IsAdminInstallMode
Name: "{group}\PVDCalc Demo Projects"; Filename: "{app}\data\demos"; Check: IsAdminInstallMode
Name: "{group}\Uninstall PVDCalc"; Filename: "{uninstallexe}"
Name: "{autodesktop}\PVDCalc"; Filename: "{app}\PVDCalc.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\PVDCalc.exe"; Description: "{cm:LaunchProgram,PVDCalc}"; Flags: nowait postinstall skipifsilent
