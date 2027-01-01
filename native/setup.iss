[Setup]
AppId={{407318F9-A3C8-4DFC-B7BC-A369FD363EA5}
AppName=IranProxy
AppVersion={#Version}
VersionInfoProductName=IranProxy
VersionInfoProductVersion={#Version}
VersionInfoProductTextVersion={#Version}
VersionInfoVersion={#Version}
VersionInfoTextVersion={#Version}
AppPublisherURL=https://hosseinronaghi.github.io/iranproxy/
InfoBeforeFile=..\build\windows-privacy.txt
DefaultDirName={localappdata}\Programs\IranProxy
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir=..
OutputBaseFilename=IranProxy-Setup-x64
UninstallDisplayIcon={app}\iranproxy.exe
[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{userprograms}\IranProxy"; Filename: "{app}\iranproxy.exe"
