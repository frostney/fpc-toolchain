{ smoke-wasidrive.pas: the smoke row <target>:wasidrive (SMOKE_WASIDRIVE in toolchain.conf). A host on Windows can name
  a preopened directory with a drive, 'C:\dir' or 'C:/dir', but no file below it was found: the run-time library kept
  its name as ':/dir', and ExpandFileName took no drive of a path for one (patch 0172, issue 85). smoke.sh and smoke.ps1
  give the directory this program is built in as C:/smoke and as E:\smoke. Prints "wasidrive ok". }
program wasidrive;

{$mode objfpc}{$h+}

uses
  SysUtils;

var
  Failed: boolean = false;

procedure Check(const AWhat, AActual, AExpected: string);
begin
  if AActual = AExpected then
    exit;
  Failed := true;
  WriteLn(AWhat, ' is ''', AActual, ''', not ''', AExpected, '''');
end;

procedure CheckFile(const AName, AExpanded: string);
var
  F: Text;
  Line: string;
begin
  Check('ExpandFileName(''' + AName + ''')', ExpandFileName(AName), AExpanded);
  Check('FileExists(''' + AName + ''')', BoolToStr(FileExists(AName), true), 'True');
  Check('FileExists(''' + AExpanded + ''')', BoolToStr(FileExists(AExpanded), true), 'True');
  Line := '';
  {$i-}
  Assign(F, AName);
  Reset(F);
  ReadLn(F, Line);
  Close(F);
  {$i+}
  Check('reading ''' + AName + '''', BoolToStr((IOResult = 0) and (Line <> ''), true), 'True');
end;

begin
  Check('the current directory', GetCurrentDir, 'C:/smoke');
  CheckFile('wasidrive.pas', 'C:/smoke/wasidrive.pas');
  CheckFile('C:/smoke/wasidrive.pas', 'C:/smoke/wasidrive.pas');
  CheckFile('c:/smoke/./wasidrive.pas', 'C:/smoke/wasidrive.pas');
  CheckFile('E:/smoke/wasidrive.pas', 'E:/smoke/wasidrive.pas');
  Check('ExpandFileName(''E:\smoke\x\..\wasidrive.pas'')', ExpandFileName('E:\smoke\x\..\wasidrive.pas'),
    'E:/smoke/wasidrive.pas');
  Check('FileExists(''/wasidrive.pas'')', BoolToStr(FileExists('/wasidrive.pas'), true), 'False');
  Check('FileExists(''C:/wasidrive.pas'')', BoolToStr(FileExists('C:/wasidrive.pas'), true), 'False');
  Check('FileExists(''D:/smoke/wasidrive.pas'')', BoolToStr(FileExists('D:/smoke/wasidrive.pas'), true), 'False');
  if Failed then
    halt(1);
  WriteLn('wasidrive ok');
end.
