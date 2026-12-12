; ACHORD Windows x64 setup. Compile only after the VST3 GUI/ABI tests pass.
#ifndef AppVersion
  #error AppVersion must be supplied by the release build
#endif
#ifndef PluginPath
  #error PluginPath must point to the verified ACHORD.vst3 PE module
#endif
#ifndef ReleaseOutput
  #error ReleaseOutput must point to the release assets directory
#endif
[Setup]
AppId={{BAFB3A0E-60D9-4BEF-A1C7-10A126C7B29D}
AppName=ACHORD
AppVersion={#AppVersion}
AppPublisher=Anton Kryzhan
AppPublisherURL=https://github.com/AntonKryzhan/ACHORD
AppSupportURL=https://github.com/AntonKryzhan/ACHORD/issues
AppUpdatesURL=https://github.com/AntonKryzhan/ACHORD/releases
DefaultDirName={commonpf64}\ACHORD
DisableDirPage=yes
DisableProgramGroupPage=yes
UninstallDisplayName=ACHORD VST3
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
OutputDir={#ReleaseOutput}
OutputBaseFilename=ACHORD-v{#AppVersion}-windows-x86_64-Setup
CloseApplications=yes
RestartApplications=no

[Files]
Source: "{#PluginPath}"; DestDir: "{commoncf64}\VST3\ACHORD.vst3\Contents\x86_64-win"; Flags: ignoreversion

[UninstallDelete]
Type: dirifempty; Name: "{commoncf64}\VST3\ACHORD.vst3\Contents\x86_64-win"
Type: dirifempty; Name: "{commoncf64}\VST3\ACHORD.vst3\Contents"
Type: dirifempty; Name: "{commoncf64}\VST3\ACHORD.vst3"
