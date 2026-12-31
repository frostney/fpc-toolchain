{ thumbgeneric.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). The program uses a generic
  of a unit that is built for another processor, or as ARM code. Thumb code before Thumb-2 has another frame pointer than
  other code. The compiler chose it with the processor of the generic's unit, so a routine set up one register and used
  the other one (patch 0394, issue #263).
  Prints "thumbgeneric ok", or what went wrong and exits with 1. }
{$mode delphi}
program thumbgeneric;

uses
  SysUtils, Types;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Right: Boolean);
begin
  if not Right then
  begin
    WriteLn(What, ' is wrong');
    Inc(Bad);
  end;
end;

{ the string makes the compiler add a try block, so the routine has a frame pointer }
procedure FromDouble(const Text: string);
var
  Bytes: TBytes;
  Copied: string;
  Before, After: LongInt;
begin
  Before := 12345678;
  Copied := Text + 'c';
  SetLength(Bytes, SizeOf(Double));
  After := 87654321;
  TBitConverter.From<Double>(Double(3.25), Bytes);
  Check('a Double as bytes', PDouble(@Bytes[0])^ = 3.25);
  Check('a string', Copied = 'abc');
  Check('a local variable', (Before = 12345678) and (After = 87654321));
end;

procedure IntoInteger(const Text: string);
var
  Bytes: TBytes;
  Copied: string;
begin
  Copied := Text + 'c';
  Bytes := TBytes.Create(1, 2, 3, 4);
  Check('bytes as a LongInt', TBitConverter.InTo<LongInt>(Bytes) = $04030201);
  Check('a second string', Copied = 'abc');
end;

begin
  FromDouble('ab');
  IntoInteger('ab');
  if Bad > 0 then
    Halt(1);
  WriteLn('thumbgeneric ok');
end.
