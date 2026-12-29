{ %OPT=-k--defsym=EDGE64_4=0x20007ff8 -k--defsym=EDGE64_1=0x20027ff8 -k--defsym=EDGE64_0=0x20047ff0 -k--defsym=EDGE64_C=0x20067ffc }
program edge64test;

{ smoke-edge64.pas: the smoke row <target>:edge64 (SMOKE_EDGE64 in toolchain.conf). The linker puts four variables just
  before a place where the high part of an address changes on MIPS, so that an Int64 of them lies on both sides of it.
  The compiler used the high part of the first byte for all of them, and read and wrote the rest 64 KB lower. Prints
  "edge64 ok". }
{$mode objfpc}

uses
  BaseUnix;

type
  {$packrecords 4}
  TFour = record
    Before: LongInt;
    Value: Int64;
    After: LongInt;
  end;
  {$packrecords 1}
  TOne = record
    Before: array[0..2] of Byte;
    Value: Int64;
    After: LongInt;
  end;
  {$packrecords default}

const
  Start = $1FFF0000;
  Size = $80000;

var
  Four: TFour; external name 'EDGE64_4';
  One: TOne; external name 'EDGE64_1';
  Whole: Int64; external name 'EDGE64_0';
  { where $CODEALIGN VARMAX=4 can put one }
  Moved: Int64; external name 'EDGE64_C';
  Failures: LongInt;

procedure Check(const What: string; Got, Want: Int64);
begin
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn(What, ': ', HexStr(Got, 16), ' instead of ', HexStr(Want, 16));
end;

procedure Test(FourAt: Pointer; OneAt: Pointer; WholeAt: PInt64; MovedAt: PByte; Value: Int64);
var
  Copy: Int64;
begin
  Four.Value := Value;
  Move(TFour(FourAt^).Value, Copy, 8);
  Check('store at 4', Copy, Value);
  One.Value := Value + 1;
  Move(TOne(OneAt^).Value, Copy, 8);
  Check('store at 1', Copy, Value + 1);
  Whole := Value + 2;
  Check('store at 8', WholeAt^, Value + 2);
  Moved := Value + 5;
  Move(MovedAt^, Copy, 8);
  Check('store of a moved one', Copy, Value + 5);

  Copy := Value + 3;
  Move(Copy, TFour(FourAt^).Value, 8);
  Check('load at 4', Four.Value, Value + 3);
  Inc(Copy);
  Move(Copy, TOne(OneAt^).Value, 8);
  Check('load at 1', One.Value, Value + 4);
  Inc(Copy, 2);
  Move(Copy, MovedAt^, 8);
  Check('load of a moved one', Moved, Value + 6);
  Inc(Four.Value, Value);
  Check('add at 4', TFour(FourAt^).Value, Value + Value + 3);
end;

begin
  if Fpmmap(Pointer(PtrUInt(Start)), Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS or MAP_FIXED, -1,
    0) <> Pointer(PtrUInt(Start)) then
  begin
    WriteLn('no memory at ', HexStr(Start, 8));
    Halt(1);
  end;
  Test(@Four, @One, @Whole, @Moved, $1122334455667788);
  Test(@Four, @One, @Whole, @Moved, -$0011223344556677);
  if Failures <> 0 then
    Halt(1);
  WriteLn('edge64 ok');
end.
