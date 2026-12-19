{ smoke-errnostr.pas: the smoke row <target>:errnostr (SMOKE_ERRNOSTR in toolchain.conf). The Darwin errno table
  gave EILSEQ (92) the text 'llegal byte sequence', so StrError and SysErrorMessage returned it on every Darwin
  target (patch 0166, issue 64). Prints "errnostr ok". }
{$mode objfpc}{$H+}
program errnostr;

uses
  BaseUnix, Errors, SysUtils;

const
  Expected = 'Illegal byte sequence';

begin
  if ESysEILSEQ <> 92 then
  begin
    WriteLn('ESysEILSEQ = ', ESysEILSEQ);
    Halt(1);
  end;
  if StrError(ESysEILSEQ) <> Expected then
  begin
    WriteLn('StrError(ESysEILSEQ) = ''', StrError(ESysEILSEQ), '''');
    Halt(2);
  end;
  if SysErrorMessage(ESysEILSEQ) <> Expected then
  begin
    WriteLn('SysErrorMessage(ESysEILSEQ) = ''', SysErrorMessage(ESysEILSEQ), '''');
    Halt(3);
  end;
  WriteLn('errnostr ok');
end.
