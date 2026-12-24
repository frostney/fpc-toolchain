{ smoke-wasipath.pas: the smoke row <target>:wasipath (SMOKE_WASIPATH in toolchain.conf). On WASI a path has a drive
  only when the host names a preopened directory 'C:/dir', but ExpandFileName took the first two characters of every
  path for one, so '/sub/../b.js' became '/sub.js' and 'm.js' in the directory /js became '/jsm.js' (patch 0171,
  GocciaScript issue 3281). Prints "wasipath ok". }
program wasipath;

{$mode objfpc}{$h+}

uses
  SysUtils;

var
  Failed: boolean = false;

procedure Check(const APath, ABase, AExpected: string);
var
  Ansi: string;
  Wide: unicodestring;
begin
  Ansi := ExpandFileName(APath, ABase);
  Wide := ExpandFileName(unicodestring(APath), unicodestring(ABase));
  if (Ansi = AExpected) and (Wide = unicodestring(AExpected)) then
    exit;
  Failed := true;
  WriteLn('ExpandFileName(''', APath, ''', ''', ABase, ''') is ''', Ansi, ''' and ''', Wide, ''', not ''', AExpected, '''');
end;

begin
  { a rooted path, whatever the base }
  Check('/sub/../b.js', '/', '/b.js');
  Check('/./b.js', '/app', '/b.js');
  Check('/a/../b.js', '/', '/b.js');
  Check('/ab/../../b.js', '/', '/b.js');
  Check('/../b.js', '/', '/b.js');
  Check('/host/cwd/../..', '/', '/');
  Check('/host/cwd/../../..', '/', '/');
  Check('/a/..', '/', '/');
  Check('/a/.', '/', '/a');
  Check('/a/', '/', '/a/');
  Check('/', '/app', '/');
  Check('/sub/../b.js', '.', '/b.js');
  Check('/b.js', '', '/b.js');
  Check('/sub/x/../b.js', '/app', '/sub/b.js');
  { a name joined to a rooted base }
  Check('m.js', '/', '/m.js');
  Check('m.js', '/j', '/j/m.js');
  Check('m.js', '/js', '/js/m.js');
  Check('m.js', '/app', '/app/m.js');
  Check('m.js', '/app/', '/app/m.js');
  Check('m.js', '', '/m.js');
  Check('../m.js', '/js', '/m.js');
  Check('../../m.js', '/js', '/m.js');
  Check('sub/../m.js', '/', '/m.js');
  Check('./m.js', '/', '/m.js');
  Check('.', '/js', '/js');
  Check('..', '/js', '/');
  Check('', '/js', '/js/');
  Check('', '/', '/');
  Check('', '', '/');
  Check('a//b', '/js', '/js/a/b');
  { a relative base stays as it is }
  Check('m.js', '.', './m.js');
  Check('./m.js', '.', './m.js');
  Check('sub/../m.js', '.', './m.js');
  Check('.', '.', '.');
  Check('', '.', './');
  Check('a/..', '.', '.');
  Check('..', '.', './..');
  Check('m.js', '../..', '../../m.js');
  Check('sub/../m.js', '../..', '../../m.js');
  Check('m.js', 'lib', 'lib/m.js');
  Check('m.js', 'lib/', 'lib/m.js');
  Check('../m.js', '.', './../m.js');
  Check('sub/../../m.js', 'lib', 'lib/sub/../../m.js');
  { the drive of a base path that has one }
  Check('/sub/../b.js', 'C:/app', 'C:/b.js');
  Check('../../b.js', 'C:/app', 'C:/b.js');
  Check('m.js', 'C:/', 'C:/m.js');
  Check('../m.js', '/:x', '/m.js');
  Check('m.js', 'C:app', 'C:app/m.js');
  Check('a/../m.js', 'C:app', 'C:app/m.js');
  if Failed then
    halt(1);
  WriteLn('wasipath ok');
end.
