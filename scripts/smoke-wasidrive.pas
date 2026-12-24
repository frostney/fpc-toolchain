{ smoke-wasidrive.pas: the smoke row <target>:wasidrive (SMOKE_WASIDRIVE in toolchain.conf). A host on Windows can name
  a preopened directory with a drive, 'C:\dir' or 'C:/dir', but no file below it was found: the run-time library kept
  its name as ':/di', and ExpandFileName did not see the drive of a path (patch 0172, issue 85). smoke.sh and smoke.ps1
  give the directory this program is built in as C:/smoke, E:\smoke\ and D:. Prints "wasidrive ok". }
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

procedure CheckPath(const APath, ABase, AExpected: string);
begin
  Check('ExpandFileName(''' + APath + ''', ''' + ABase + ''')', ExpandFileName(APath, ABase), AExpected);
  Check('the Unicode ExpandFileName(''' + APath + ''', ''' + ABase + ''')',
    string(ExpandFileName(unicodestring(APath), unicodestring(ABase))), AExpected);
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
  CheckFile('E:\smoke\wasidrive.pas', 'E:/smoke/wasidrive.pas');
  CheckFile('D:/wasidrive.pas', 'D:/wasidrive.pas');
  Check('FileExists(''/wasidrive.pas'')', BoolToStr(FileExists('/wasidrive.pas'), true), 'False');
  Check('FileExists(''C:/wasidrive.pas'')', BoolToStr(FileExists('C:/wasidrive.pas'), true), 'False');
  Check('FileExists(''D:/smoke/wasidrive.pas'')', BoolToStr(FileExists('D:/smoke/wasidrive.pas'), true), 'False');
  { the cases of FreePascal's test texpfnwasi1 with a drive in the path, and a name that is none }
  CheckPath('C:/d/x/../b', 'C:/d', 'C:/d/b');
  CheckPath('C:/d/x/../b', '/app', 'C:/d/b');
  CheckPath('C:/d/x/../b', '.', 'C:/d/b');
  CheckPath('E:/../b', 'C:/d', 'E:/b');
  CheckPath('E:/', 'C:/d', 'E:/');
  CheckPath('c:\d\.\b', '/', 'C:/d/b');
  CheckPath('b', 'c:/d', 'C:/d/b');
  CheckPath('C:b', '/d', '/d/C:b');
  CheckPath('C:', '/d', '/d/C:');
  CheckPath('m.js', 'c:app', 'c:app/m.js');
  if Failed then
    halt(1);
  WriteLn('wasidrive ok');
end.
