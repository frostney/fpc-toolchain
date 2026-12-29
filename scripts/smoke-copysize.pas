{ %OPT=-O2 -Os }
{ smoke-copysize.pas: the smoke row <target>:copysize (SMOKE_COPYSIZE in toolchain.conf). Copies records of many sizes
  and alignments and checks the value and the memory before and behind it. On AArch64, 3.2.4 copied some of them in a
  loop that wrote four times their size (issue #196). Passes packed records at odd addresses by value and returns them,
  too: on MIPS, SPARC and SPARC64, 3.2.4 stopped there. Stores a 64-bit number at an odd address, which destroyed the
  stored variable on MIPS, and reads a negative LongInt from one, which lost its sign on SPARC64 (issue #212). Prints
  "copysize ok". }
{$mode objfpc}
program CopySize;

type
  generic TCopy<T> = class
  private type
    TGuarded = record
      Before: array[0..15] of Byte;
      Value: T;
      After: array[0..4 * SizeOf(T) + 15] of Byte;
    end;
    class procedure Copy(var ASource, ADest: T); static;
  public
    class procedure Check; static;
  end;

var
  Bad: LongInt = 0;

class procedure TCopy.Copy(var ASource, ADest: T);
begin
  ADest := ASource;
end;

class procedure TCopy.Check;
var
  Source, Dest: TGuarded;
  I, First: LongInt;
  Expected: Byte;
begin
  for I := 0 to SizeOf(Source) - 1 do
    PByte(@Source)[I] := 1 + I mod 199;
  FillChar(Dest, SizeOf(Dest), 255);
  Copy(Source.Value, Dest.Value);
  First := PByte(@Dest.Value) - PByte(@Dest);
  for I := 0 to SizeOf(Dest) - 1 do begin
    Expected := 255;
    if (I >= First) and (I < First + SizeOf(T)) then
      Expected := PByte(@Source)[I];
    if PByte(@Dest)[I] <> Expected then begin
      Inc(Bad);
      WriteLn('a record of ', SizeOf(T), ' bytes: byte ', I - First, ' is ', PByte(@Dest)[I], ' instead of ', Expected);
      Break;
    end;
  end;
end;

type
  { packed records that start at an odd address }
  generic TOddCopy<T> = class
  private type
    TOdd = packed record
      Before: Byte;
      Value: T;
      After: Byte;
    end;
    class function Same(AValue: T): T; static;
  public
    class procedure Check; static;
  end;

class function TOddCopy.Same(AValue: T): T;
begin
  Result := AValue;
end;

class procedure TOddCopy.Check;
var
  Source, Dest: TOdd;
  I: LongInt;
begin
  for I := 0 to SizeOf(Source) - 1 do
    PByte(@Source)[I] := 1 + I;
  FillChar(Dest, SizeOf(Dest), 255);
  Dest.Value := Same(Source.Value);
  Source.Before := 255;
  Source.After := 255;
  if CompareByte(Source, Dest, SizeOf(Dest)) <> 0 then begin
    Inc(Bad);
    WriteLn('a record of ', SizeOf(T), ' bytes at an odd address is wrong');
  end;
end;

type
  TOddQWord = packed record
    Before: Byte;
    Value: QWord;
  end;
  TOddLongInt = packed record
    Before: Byte;
    Value: LongInt;
  end;

procedure Expect(AValue, AExpected: Int64; const AName: string);
begin
  if AValue <> AExpected then begin
    Inc(Bad);
    WriteLn(AName, ': ', AValue, ' instead of ', AExpected);
  end;
end;

procedure StoreOdd(out ADest: TOddQWord; ANumber: QWord);
var
  Number: QWord;
begin
  Number := ANumber + 1;
  ADest.Value := Number;
  Expect(Number, $0123456789ABCDEF, 'a variable after it is stored at an odd address');
end;

function ReadOdd(const ASource: TOddLongInt): Int64;
begin
  Result := ASource.Value;
end;

procedure CheckOddNumbers;
var
  Stored: TOddQWord;
  Source: TOddLongInt;
begin
  StoreOdd(Stored, $0123456789ABCDEE);
  Expect(Stored.Value, $0123456789ABCDEF, 'a QWord at an odd address');
  Source.Value := -5;
  Expect(ReadOdd(Source), -5, 'a LongInt at an odd address');
end;

type
  TBytes1 = record A: array[0..0] of Byte; end;
  TBytes2 = record A: array[0..1] of Byte; end;
  TBytes3 = record A: array[0..2] of Byte; end;
  TBytes4 = record A: array[0..3] of Byte; end;
  TBytes7 = record A: array[0..6] of Byte; end;
  TBytes15 = record A: array[0..14] of Byte; end;
  TBytes16 = record A: array[0..15] of Byte; end;
  TBytes17 = record A: array[0..16] of Byte; end;
  TBytes31 = record A: array[0..30] of Byte; end;
  TBytes33 = record A: array[0..32] of Byte; end;
  TBytes40 = record A: array[0..39] of Byte; end;
  TWords1 = record A: array[0..0] of Word; end;
  TWords3 = record A: array[0..2] of Word; end;
  TWords9 = record A: array[0..8] of Word; end;
  TWords15 = record A: array[0..14] of Word; end;
  TWords17 = record A: array[0..16] of Word; end;
  TWords33 = record A: array[0..32] of Word; end;
  TLongWords1 = record A: array[0..0] of LongWord; end;
  TLongWords2 = record A: array[0..1] of LongWord; end;
  TLongWords3 = record A: array[0..2] of LongWord; end;
  TLongWords4 = record A: array[0..3] of LongWord; end;
  TLongWords5 = record A: array[0..4] of LongWord; end;
  TLongWords6 = record A: array[0..5] of LongWord; end;
  TLongWords7 = record A: array[0..6] of LongWord; end;
  TLongWords8 = record A: array[0..7] of LongWord; end;
  TLongWords9 = record A: array[0..8] of LongWord; end;
  TLongWords10 = record A: array[0..9] of LongWord; end;
  TLongWords11 = record A: array[0..10] of LongWord; end;
  TLongWords12 = record A: array[0..11] of LongWord; end;
  TLongWords13 = record A: array[0..12] of LongWord; end;
  TLongWords14 = record A: array[0..13] of LongWord; end;
  TLongWords15 = record A: array[0..14] of LongWord; end;
  TLongWords16 = record A: array[0..15] of LongWord; end;
  TLongWords17 = record A: array[0..16] of LongWord; end;
  TLongWords18 = record A: array[0..17] of LongWord; end;
  TQWords1 = record A: array[0..0] of QWord; end;
  TQWords2 = record A: array[0..1] of QWord; end;
  TQWords3 = record A: array[0..2] of QWord; end;
  TQWords4 = record A: array[0..3] of QWord; end;
  TQWords5 = record A: array[0..4] of QWord; end;
  TQWords6 = record A: array[0..5] of QWord; end;
  TQWords7 = record A: array[0..6] of QWord; end;
  TQWords8 = record A: array[0..7] of QWord; end;
  TQWords9 = record A: array[0..8] of QWord; end;
  TQWords10 = record A: array[0..9] of QWord; end;
  TQWords11 = record A: array[0..10] of QWord; end;
  TQWords12 = record A: array[0..11] of QWord; end;
  TQWords13 = record A: array[0..12] of QWord; end;
  TQWords14 = record A: array[0..13] of QWord; end;
  TQWords15 = record A: array[0..14] of QWord; end;
  TQWords16 = record A: array[0..15] of QWord; end;
  TQWords17 = record A: array[0..16] of QWord; end;

begin
  specialize TCopy<TBytes1>.Check;
  specialize TCopy<TBytes3>.Check;
  specialize TCopy<TBytes15>.Check;
  specialize TCopy<TBytes16>.Check;
  specialize TCopy<TBytes17>.Check;
  specialize TCopy<TBytes31>.Check;
  specialize TCopy<TBytes33>.Check;
  specialize TCopy<TBytes40>.Check;
  specialize TCopy<TWords1>.Check;
  specialize TCopy<TWords3>.Check;
  specialize TCopy<TWords9>.Check;
  specialize TCopy<TWords15>.Check;
  specialize TCopy<TWords17>.Check;
  specialize TCopy<TWords33>.Check;
  specialize TCopy<TLongWords1>.Check;
  specialize TCopy<TLongWords2>.Check;
  specialize TCopy<TLongWords3>.Check;
  specialize TCopy<TLongWords4>.Check;
  specialize TCopy<TLongWords5>.Check;
  specialize TCopy<TLongWords6>.Check;
  specialize TCopy<TLongWords7>.Check;
  specialize TCopy<TLongWords8>.Check;
  specialize TCopy<TLongWords9>.Check;
  specialize TCopy<TLongWords10>.Check;
  specialize TCopy<TLongWords11>.Check;
  specialize TCopy<TLongWords12>.Check;
  specialize TCopy<TLongWords13>.Check;
  specialize TCopy<TLongWords14>.Check;
  specialize TCopy<TLongWords15>.Check;
  specialize TCopy<TLongWords16>.Check;
  specialize TCopy<TLongWords17>.Check;
  specialize TCopy<TLongWords18>.Check;
  specialize TCopy<TQWords1>.Check;
  specialize TCopy<TQWords2>.Check;
  specialize TCopy<TQWords3>.Check;
  specialize TCopy<TQWords4>.Check;
  specialize TCopy<TQWords5>.Check;
  specialize TCopy<TQWords6>.Check;
  specialize TCopy<TQWords7>.Check;
  specialize TCopy<TQWords8>.Check;
  specialize TCopy<TQWords9>.Check;
  specialize TCopy<TQWords10>.Check;
  specialize TCopy<TQWords11>.Check;
  specialize TCopy<TQWords12>.Check;
  specialize TCopy<TQWords13>.Check;
  specialize TCopy<TQWords14>.Check;
  specialize TCopy<TQWords15>.Check;
  specialize TCopy<TQWords16>.Check;
  specialize TCopy<TQWords17>.Check;
  specialize TOddCopy<TBytes1>.Check;
  specialize TOddCopy<TBytes2>.Check;
  specialize TOddCopy<TBytes3>.Check;
  specialize TOddCopy<TBytes4>.Check;
  specialize TOddCopy<TBytes7>.Check;
  specialize TOddCopy<TBytes15>.Check;
  specialize TOddCopy<TBytes16>.Check;
  specialize TOddCopy<TBytes17>.Check;
  specialize TOddCopy<TBytes31>.Check;
  specialize TOddCopy<TBytes33>.Check;
  specialize TOddCopy<TBytes40>.Check;
  CheckOddNumbers;
  if Bad <> 0 then begin
    WriteLn(Bad, ' wrong values');
    Halt(1);
  end;
  WriteLn('copysize ok');
end.
