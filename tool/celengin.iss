; Pemasang Windows untuk Celengin (Inno Setup 6).
; Dipanggil dari release.yml: iscc /DAppVersion=1.6.0 /DTag=v1.6.0 tool\celengin.iss
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef Tag
  #define Tag "v0.0.0"
#endif

[Setup]
AppId={{6F1C2B7E-4A0D-4C3B-9E57-CA7A7C0B1D21}
AppName=Celengin
AppVersion={#AppVersion}
AppPublisher=Celengin
DefaultDirName={autopf}\Celengin
DefaultGroupName=Celengin
DisableProgramGroupPage=yes
; Pasang untuk pengguna saat ini tanpa hak admin.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=Celengin-{#Tag}-windows-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\catatku.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; Pintasan dari masa aplikasi ini bernama Catatku.
[InstallDelete]
Type: files; Name: "{autoprograms}\Catatku.lnk"
Type: files; Name: "{autodesktop}\Catatku.lnk"

[Icons]
Name: "{autoprograms}\Celengin"; Filename: "{app}\catatku.exe"
Name: "{autodesktop}\Celengin"; Filename: "{app}\catatku.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\catatku.exe"; Description: "{cm:LaunchProgram,Celengin}"; Flags: nowait postinstall skipifsilent
; Pembaruan dari dalam aplikasi berjalan tanpa jendela, lalu Celengin dibuka lagi.
Filename: "{app}\catatku.exe"; Flags: nowait; Check: FromApp

[Code]
function FromApp: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:BUKALAGI|0}') = '1');
end;
