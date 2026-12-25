{ %OPT=-Faautoone,autotwo }
{ smoke-autounit.pas: the smoke row <target>:autounit (SMOKE_AUTOUNIT in toolchain.conf). The first compile takes the
  units that -Fa names, which use each other, from their sources in smoke-autounit/, the second from their PPUs (patch
  0203). They are initialized before the program, and each after the units it uses: autotwo before autoone. Prints
  "autounit ok". }
{$mode objfpc}
program autounit;

uses
  SysUtils;

begin
  if InitOrder <> 'two one ' then
    Halt(1);
  if IntToStr(TwoValue) <> '42' then
    Halt(2);
  WriteLn('autounit ok');
end.
