{ %OPT=-O2 }
{ smoke-cargs.pas: the smoke row <target>:cargs (SMOKE_CARGS in toolchain.conf). The C ABI of each processor says where
  an argument is and which records are returned in registers. The compiler did it another way, so a C function got wrong
  values (issues #174, #177, #183, #228 to #230). Calls each function through a type that has the same registers and
  stack places in another form, so no C compiler is needed. Also uses a packed record with numbers that are not aligned
  (issue #178). Prints "cargs ok". }
{$mode objfpc}
program cargs;

type
  TThreeBytes = packed record A, B, C: Byte; end;
  TTwoNumbers = record A, B: LongInt; end;
  TOneSingle = record A: Single; end;
  TOneDouble = record A: Double; end;
  TPacked = packed record A: Byte; B: Double; C: Single; end;
  TOneByte = record A: Byte; end;
  TEmpty = record end;
  TNested = record A: TEmpty; B: Double; end;

{$if FPC_FULLVERSION >= 30300}
  {$push}{$packrecords c}
  TPadded = record A: LongInt; end align 16;
  {$pop}
  TAlignedDouble = record A: Double; end align 16;
{$endif}

  { fourteen numbers fill the registers of each processor }
  TWideCall = function(A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q: NativeInt): LongInt; cdecl;
  TNarrowCall = function(A, B, C, D, E, F, G, H, I, J, K, L, M, N: NativeInt; O: Byte; P: SmallInt;
    Q: LongInt): LongInt; cdecl;

var
  Failures: LongInt;

procedure Check(const What: string; Got, Want: Int64);
begin
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn(What, ': got ', Got, ' instead of ', Want);
end;

function Narrow(A, B, C, D, E, F, G, H, I, J, K, L, M, N: NativeInt; O: Byte; P: SmallInt; Q: LongInt): LongInt; cdecl;
begin
  Result := Ord((A = 1) and (N = 14)) + 2 * Ord(O = 200) + 4 * Ord(P = -300) + 8 * Ord(Q = -70000);
end;

{ no caller has to extend a value for this routine, which looks at its low part only }
function Wide(A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q: NativeInt): LongInt; cdecl;
begin
  Result := Ord((A = 1) and (N = 14)) + 2 * Ord(Byte(O) = 200) + 4 * Ord(SmallInt(P) = -300) +
    8 * Ord(LongInt(Q) = -70000);
end;

{ some processors stop the program at a floating-point load or store that is not aligned }
procedure FillPacked(var Small: TPacked; Value: Double);
begin
  Small.B := Value;
  Small.C := Small.B + 1;
end;

{ the address of a parameter makes the routine store it }
function FirstByte(A: TOneByte; B: LongInt): LongInt; cdecl;
begin
  Result := PByte(@A)^ + B;
end;

{$if defined(cpupowerpc64)}
type
  TRecordCall = function(A, B, C, D, E, F, G, H: Int64; I: TThreeBytes; J: Int64): LongInt; cdecl;
  TNestedCall = function(A: LongInt; B: TNested): LongInt; cdecl;
  TInt64Call = function(A: Int64): LongInt; cdecl;
{$if FPC_FULLVERSION >= 30300}
  TWideAligned = record A, B: Int64; end align 16;
  TAlignedCall = function(A: LongInt; B: TWideAligned; C: Int64): LongInt; cdecl;
  TOneAlignedCall = function(A: LongInt; B: TAlignedDouble; C: Int64): LongInt; cdecl;

{ a record aligned to 16 bytes starts at a multiple of 16 }
function GetAligned(A: LongInt; Hole, B1, B2, C: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 2) and (B2 = 3)) + 4 * Ord(C = 4);
end;

{ with padding behind its number, a record is in integer registers }
function GetOneAligned(A: LongInt; Hole, B1, B2, C: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B1 = $4000000000000000) + 4 * Ord(C = 4);
end;
{$endif}

{ an empty record beside a number does not count }
function GetNested(A: LongInt; B: Double): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2);
end;

function GetThree(A: TThreeBytes): LongInt; cdecl;
begin
  Result := A.A + 10 * A.B + 100 * A.C;
end;

{ a record smaller than a doubleword is at the end of it }
function GetRecord(A, B, C, D, E, F, G, H, I, J: Int64): LongInt; cdecl;
begin
  Result := Ord(I and $FFFFFF = {$ifdef ENDIAN_BIG}$010203{$else}$030201{$endif}) + 2 * Ord(J = 10);
end;

procedure CheckProcessor;
const
  Bytes: TThreeBytes = (A: 1; B: 2; C: 3);
{$if FPC_FULLVERSION >= 30300}
  Aligned: TWideAligned = (A: 2; B: 3);
  OneAligned: TAlignedDouble = (A: 2);
{$endif}
var
  Nested: TNested;
begin
{$if FPC_FULLVERSION >= 30300}
  Check('a record aligned to 16 bytes', TAlignedCall(@GetAligned)(1, Aligned, 4), 7);
  Check('a Double aligned to 16 bytes', TOneAlignedCall(@GetOneAligned)(1, OneAligned, 4), 7);
{$endif}
  Check('a record of three bytes on the stack', TRecordCall(@GetRecord)(1, 2, 3, 4, 5, 6, 7, 8, Bytes, 10), 3);
  Nested.B := 2;
  Check('a record of a Double and an empty record', TNestedCall(@GetNested)(1, Nested), 3);
  Check('a record of three bytes in a register',
    TInt64Call(@GetThree)({$ifdef ENDIAN_BIG}$010203{$else}$030201{$endif}), 321);
end;
{$elseif defined(cpupowerpc)}
type
  TAlignedCall = function(A, B, C, D, E, F, G, H, I: LongInt; J: Int64; K: LongInt; L: Int64): LongInt; cdecl;
  TNinthDouble = function(A, B, C, D, E, F, G, H, I: Double; J: LongInt): LongInt; cdecl;

{ a value of 8 bytes is at a multiple of 8 }
function Aligned(A, B, C, D, E, F, G, H, I, Hole, J1, J2, K, Hole2, L1, L2: LongInt): LongInt; cdecl;
begin
  Result := Ord(I = 9) + 2 * Ord((J1 = 0) and (J2 = 10)) + 4 * Ord(K = 11) + 8 * Ord((L1 = 0) and (L2 = 12));
end;

{ a Double on the stack uses no integer register }
function Ninth(J: LongInt; A, B, C, D, E, F, G, H, I: Double): LongInt; cdecl;
begin
  Result := Ord(H = 8) + 2 * Ord(I = 9) + 4 * Ord(J = 10);
end;

procedure CheckProcessor;
begin
  Check('numbers of 64 bits on the stack', TAlignedCall(@Aligned)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12), 15);
  Check('a number behind nine Doubles', TNinthDouble(@Ninth)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10), 7);
end;
{$elseif defined(cpumips) or defined(cpuarm)}
type
  TPackedNumber = packed record A: Int64; end;
  TOuterRecord = record A: TPackedNumber; end;
  TPackedCall = function(A: LongInt; B: TPackedNumber; C: LongInt): LongInt; cdecl;
  TOuterCall = function(A: LongInt; B: TOuterRecord; C: LongInt): LongInt; cdecl;
  TRecordCall = function(A: LongInt; B: TTwoNumbers; C: LongInt; D: TTwoNumbers): LongInt; cdecl;

{ a record of two numbers has the alignment of a number }
function GetRecord(A, B1, B2, C, D1, D2: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 2) and (B2 = 3)) + 4 * Ord(C = 4) + 8 * Ord((D1 = 5) and (D2 = 6));
end;

{$if defined(cpuarm) and defined(fpc_abi_eabihf)}
type
  THoleCall = function(A, B, C, D, E, F, G, H: Double; I: Single; J: Double): LongInt; cdecl;

{ eight numbers fill the registers; a Double starts at a multiple of 8 on the stack }
function GetHole(A, B, C, D, E, F, G, H: Double; I, Hole: Single; J: Double): LongInt; cdecl;
begin
  Result := Ord((A = 1) and (H = 8)) + 2 * Ord(I = 9) + 4 * Ord(J = 10);
end;
{$endif}

{ a packed record has the alignment of a byte, whatever its fields are }
function GetPacked(A, B1, B2, C: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B1 + B2 = 5) + 4 * Ord(C = 4);
end;

procedure CheckProcessor;
const
  First: TTwoNumbers = (A: 2; B: 3);
  Second: TTwoNumbers = (A: 5; B: 6);
  Number: TPackedNumber = (A: 3 * Int64(4294967296) + 2);
var
  Outer: TOuterRecord;
begin
  Outer.A := Number;
  Check('a record of a packed record', TOuterCall(@GetPacked)(1, Outer, 4), 7);
  Check('a packed record of one number', TPackedCall(@GetPacked)(1, Number, 4), 7);
  Check('records of two numbers', TRecordCall(@GetRecord)(1, First, 4, Second), 15);
{$if defined(cpuarm) and defined(fpc_abi_eabihf)}
  Check('a Double behind a Single on the stack', THoleCall(@GetHole)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10), 7);
{$endif}
end;
{$elseif defined(cpum68k)}
type
  TInt64Result = function(A: LongInt): Int64; cdecl;
  TSingleResult = function(A: LongInt): Single; cdecl;
  TDoubleResult = function(A: LongInt): Double; cdecl;
  TColor = record A: TThreeBytes; B: LongInt; end;
  TLarge = record A: array[0..2] of LongInt; end;
  TLargeResult = function(A: LongInt): TLarge; cdecl;

{ a record with a record of three bytes in it is returned in memory, whatever its own size is }
function GiveColor(A: LongInt): TColor; cdecl;
begin
  Result.A.A := A;
  Result.A.B := A + 1;
  Result.A.C := A + 2;
  Result.B := A + 3;
end;

function GiveTwo(A: LongInt): TTwoNumbers; cdecl;
begin
  Result.A := A;
  Result.B := A + 1;
end;

function GiveSingle(A: LongInt): TOneSingle; cdecl;
begin
  Result.A := A;
end;

function GiveDouble(A: LongInt): TOneDouble; cdecl;
begin
  Result.A := A;
end;

var
  Other: Double;

{ the second number takes the place of the first one in the floating-point register }
function GiveNested(A: LongInt): TNested; cdecl;
begin
  Result.B := A;
  Other := Other + 1;
end;

function Half(A: Double): Double; cdecl;
begin
  Result := A / 2;
end;

{ Last is directly below the frame pointer, which the call must not change }
function KeepFrame(A: LongInt): LongInt;
var
  Last: Double;
  Other: LongInt;
begin
  Last := A;
  Other := A + 1;
  Last := Half(Last);
  Result := Ord(Last = 5) + 2 * Ord(Other = 11) + 4 * Ord(A = 10);
end;

function GiveLarge(A: LongInt): TLarge; cdecl;
begin
  Result.A[0] := A;
  Result.A[2] := A + 2;
end;

{ nothing may be left on the stack by a call whose result is in memory }
function StackLeft: PtrInt;
var
  Before: PtrUInt;
  Large: TLarge;
begin
  Before := PtrUInt(SPtr);
  Large := GiveLarge(1);
  Large := GiveLarge(Large.A[2]);
  Result := PtrInt(Before - PtrUInt(SPtr)) + Large.A[0] - 3;
end;

procedure CheckProcessor;
var
  Two: TTwoNumbers;
  Large: TLarge;
  Color: TColor;
begin
  Large := TLargeResult(@GiveColor)(5);
  Check('a result with three bytes in it', Ord((Large.A[0] shr 8 = $050607) and (Large.A[1] = 8)), 1);
  Check('bytes left on the stack by calls with a result in memory', StackLeft, 0);
  Color := GiveColor(5);
  Check('a result with three bytes in Pascal', Ord((Color.A.C = 7) and (Color.B = 8)), 1);
  Check('a result of two numbers', TInt64Result(@GiveTwo)(5), 5 * Int64(4294967296) + 6);
  Two := GiveTwo(7);
  Check('a result of two numbers in Pascal', Ord((Two.A = 7) and (Two.B = 8)), 1);
  Check('a result of one Single', Trunc(TSingleResult(@GiveSingle)(5)), 5);
  Check('a result of one Double', Trunc(TDoubleResult(@GiveDouble)(5)), 5);
  Check('a result of a Double and an empty record', Trunc(TDoubleResult(@GiveNested)(5)), 5);
  Check('a Double below the frame pointer', KeepFrame(10), 7);
end;
{$elseif defined(cpusparc64)}
type
  TMixed = record A: Double; B: Int64; end;
  TFiveNumbers = record A: array[0..4] of Int64; end;
  TDoubleFirst = record A: Double; B: LongInt; C: Single; end;
  TThreeNumbers = record A, B, C: LongInt; end;
  TElevenBytes = packed record A: Int64; B: Word; C: Byte; end;
  {$push}{$packrecords 2}
  TDoubleSingleWord = record A: Double; B: Single; C: Word; end;
  TSinglesWords = record A, B: Single; C: array[0..2] of Word; end;
  {$pop}
  TWithVariant = record
    A: Double;
    case Boolean of
      False: (B: Int64);
      True: (C: Double);
  end;
{$if FPC_FULLVERSION >= 30300}
  TWideAligned = record A, B: Int64; end align 16;
  TAlignedCall = function(A: LongInt; B: TWideAligned; C: Int64): LongInt; cdecl;
{$endif}
  TDoubleCall = function(A, B, C, D, E, F, G, H: Int64; I: Double; J: Int64; K: Double): LongInt; cdecl;
  TFirstCall = function(A: LongInt; B: TDoubleFirst): LongInt; cdecl;
  TVariantCall = function(A: LongInt; B: TWithVariant; C: LongInt): LongInt; cdecl;
  TSplitCall = function(A, B, C, D, E: Int64; F: TThreeNumbers; G: Int64): LongInt; cdecl;
  TElevenCall = function(A, B, C, D, E: Int64; F: TElevenBytes; G: Int64): LongInt; cdecl;
  TWordCall = function(A: LongInt; B: TDoubleSingleWord): LongInt; cdecl;
  TWordsCall = function(A, B, C, D, E: Int64; F: TSinglesWords; G: Int64): LongInt; cdecl;
  TDoubleResult = function(A: LongInt): Double; cdecl;
  TMixedCall = function(A: LongInt; B: TMixed; C: LongInt): LongInt; cdecl;
  TBytesCall = function(A: LongInt; B: TThreeBytes): LongInt; cdecl;
  TAddressCall = function(var R: TFiveNumbers; A: Int64): Pointer; cdecl;

{ a Double as argument nine has a floating-point register; a record of a Double has the same one }
function GetDoubles(A, B, C, D, E, F, G, H: Int64; I: TOneDouble; J: Int64; K: TOneDouble): LongInt; cdecl;
begin
  Result := Ord((A = 1) and (H = 8)) + 2 * Ord(I.A = 9) + 4 * Ord(J = 10) + 8 * Ord(K.A = 11);
end;

{ each number of a record has the register it would have alone }
function GetMixed(A: LongInt; B1: Double; B2: Int64; C: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 2) and (B2 = 3)) + 4 * Ord(C = 4);
end;

{ the LongInt is the upper half of an integer register, and the Single beside it has the register of its place }
function GetFirst(A: LongInt; B: Double; C: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C shr 32 = 3);
end;

function GetFirstSingle(A: LongInt; B: Double; C: Single): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = 4);
end;

function GiveFirst(A: LongInt): TDoubleFirst; cdecl;
begin
  Result.A := A;
  Result.B := A + 1;
  Result.C := A + 2;
end;

function PassFirst(A: LongInt; B: TDoubleFirst): TDoubleFirst; cdecl;
begin
  Result := B;
  Result.B := Result.B + A;
end;

{ a Double in a variant part is in an integer register, one before it is not }
function GetVariant(A: LongInt; B: Double; C: Int64; D: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = $4008000000000000) + 8 * Ord(D = 4);
end;

{ the end of the record is on the stack }
function GetSplit(A, B, C, D, E, F1, F2, G: Int64): LongInt; cdecl;
begin
  Result := Ord(E = 5) + 2 * Ord(F1 = 6 * Int64(4294967296) + 7) + 4 * Ord(F2 shr 32 = 8) + 8 * Ord(G = 9);
end;

{ a Word behind a Single is in the lower half of an integer register }
function GetWord(A: LongInt; B: Double; C: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord((C shr 16) and $FFFF = 4);
end;

{ three Words behind two Singles are on the stack, and the Singles are not }
function GetWords(A, B, C, D, E: Int64; F1: Double; F2, G: Int64): LongInt; cdecl;
begin
  Result := Ord(E = 5) + 2 * Ord(PInt64(@F1)^ = $3F80000040000000) + 4 * Ord(F2 shr 16 = $000300040005) +
    8 * Ord(G = 9);
end;

function GetEleven(A, B, C, D, E, F1, F2, G: Int64): LongInt; cdecl;
begin
  Result := Ord(E = 5) + 2 * Ord(F1 = 6) + 4 * Ord(F2 shr 40 = $010203) + 8 * Ord(G = 9);
end;

function Same(A: Int64): Int64; cdecl;
begin
  Result := A;
end;

{$if FPC_FULLVERSION >= 30300}
{ a record aligned to 16 bytes starts at a place with an even number }
function GetAligned(A: LongInt; Hole, B1, B2, C: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 2) and (B2 = 3)) + 4 * Ord(C = 4);
end;
{$endif}

{ a small record is at the start of its register }
function GetBytes(A: LongInt; B: Int64): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B shr 40 = $010203);
end;

{ the address of a large result is the first argument }
function GiveFive(A: Int64): TFiveNumbers; cdecl;
begin
  Result.A[0] := A;
  Result.A[4] := A + 4;
end;

{ a Double for "..." is in an integer register }
function GetBits(A, B: Int64): LongInt; cdecl; public name 'smoke_cargs_bits';
begin
  Result := Ord(A = 1) + 2 * Ord(B = $4000000000000000);
end;

function PassVariable(A: Int64): LongInt; cdecl; varargs; external name 'smoke_cargs_bits';

{ a Single is in the second half of a register for a Double, whose first half looks free }
function KeepSingles(A, B: Single; C, D: LongInt): LongInt; cdecl;
var
  X, Y, Z: Double;
begin
  X := C;
  Y := D;
  Z := X * Y;
  X := X + Z;
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord((X = 15) and (Y = 4) and (Z = 12));
end;

procedure CheckProcessor;
const
  Bytes: TThreeBytes = (A: 1; B: 2; C: 3);
  Mixed: TMixed = (A: 2; B: 3);
  DoubleFirst: TDoubleFirst = (A: 2; B: 3; C: 4);
  Three: TThreeNumbers = (A: 6; B: 7; C: 8);
  Eleven: TElevenBytes = (A: 6; B: $0102; C: 3);
  WithWord: TDoubleSingleWord = (A: 2; B: 3; C: 4);
  WithWords: TSinglesWords = (A: 1; B: 2; C: (3, 4, 5));
{$if FPC_FULLVERSION >= 30300}
  Aligned: TWideAligned = (A: 2; B: 3);
{$endif}
var
  Five: TFiveNumbers;
  Number: Double;
  First: TDoubleFirst;
  WithVariant: TWithVariant;
begin
  Check('Doubles behind the sixth argument', TDoubleCall(@GetDoubles)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11), 15);
  Check('a record with a Double', TMixedCall(@GetMixed)(1, Mixed, 4), 7);
  Check('a record of three bytes', TBytesCall(@GetBytes)(1, Bytes), 3);
  TAddressCall(@GiveFive)(Five, 7);
  Check('a large result', Ord((Five.A[0] = 7) and (Five.A[4] = 11)), 1);
  Check('a record with three kinds of numbers', TFirstCall(@GetFirst)(1, DoubleFirst), 7);
  Check('a Single in the second half of a place', TFirstCall(@GetFirstSingle)(1, DoubleFirst), 7);
  Check('the first number of a result', Trunc(TDoubleResult(@GiveFirst)(5)), 5);
  First := GiveFirst(5);
  Check('a result with three kinds of numbers', Ord((First.A = 5) and (First.B = 6) and (First.C = 7)), 1);
  First := PassFirst(1, DoubleFirst);
  Check('the same record as argument and result', Ord((First.A = 2) and (First.B = 4) and (First.C = 4)), 1);
  WithVariant.A := 2;
  WithVariant.C := 3;
  Check('a record with a variant part', TVariantCall(@GetVariant)(1, WithVariant, 4), 15);
  Check('a record in a register and on the stack', TSplitCall(@GetSplit)(1, 2, 3, 4, 5, Three, Same(9)), 15);
  Check('a Word at the end of a record', TWordCall(@GetWord)(1, WithWord), 7);
  Check('three Words at the end of a record', TWordsCall(@GetWords)(1, 2, 3, 4, 5, WithWords, Same(9)), 15);
  Check('a record of eleven bytes', TElevenCall(@GetEleven)(1, 2, 3, 4, 5, Eleven, Same(9)), 15);
{$if FPC_FULLVERSION >= 30300}
  Check('a record aligned to 16 bytes', TAlignedCall(@GetAligned)(1, Aligned, 4), 7);
{$endif}
  Number := 2;
  Check('a Double as a variable argument', PassVariable(1, Number), 3);
  Check('two Singles beside Doubles', KeepSingles(1, 2, 3, 4), 7);
end;
{$elseif defined(cpuriscv64) or defined(cpuloongarch64)}
type
  TWideNumbers = record A, B: Int64; end;
  TWideAligned = record A, B: Int64; end align 16;
  TAlignedCall = function(A, B, C, D, E, F, G, H, I: Int64; J: TWideAligned; K: Int64): LongInt; cdecl;
  TOneAlignedCall = function(A: TAlignedDouble; B: Double): LongInt; cdecl;

{ a record aligned to 16 bytes starts at a multiple of 16 on the stack }
function GetAligned(A, B, C, D, E, F, G, H, I, Hole, J1, J2, K: Int64): LongInt; cdecl;
begin
  Result := Ord((A = 1) and (I = 9)) + 2 * Ord((J1 = 2) and (J2 = 3)) + 4 * Ord(K = 4);
end;

{ padding behind a Double takes no register }
function GetDoubles(A, B: Double): LongInt; cdecl;
begin
  Result := Ord(A = 2) + 2 * Ord(B = 3);
end;

{ for "..." only such a record starts in a register with an even number }
function GetVariable(A, B1, B2, Hole, C1, C2: Int64): LongInt; cdecl; public name 'smoke_cargs_variable';
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 5) and (B2 = 6)) + 4 * Ord((C1 = 2) and (C2 = 3));
end;

function PassVariable(A: Int64): LongInt; cdecl; varargs; external name 'smoke_cargs_variable';

procedure CheckProcessor;
const
  Numbers: TWideNumbers = (A: 5; B: 6);
  Aligned: TWideAligned = (A: 2; B: 3);
  OneAligned: TAlignedDouble = (A: 2);
begin
  Check('a record aligned to 16 bytes', TAlignedCall(@GetAligned)(1, 2, 3, 4, 5, 6, 7, 8, 9, Aligned, 4), 7);
  Check('a Double aligned to 16 bytes', TOneAlignedCall(@GetDoubles)(OneAligned, 3), 3);
  Check('records as variable arguments', PassVariable(1, Numbers, Aligned), 7);
end;
{$elseif defined(cpuaarch64)}
type
  TOtherDouble = type Double;
  TTwoSingles = record A, B: Single; end;
  TVector = record case Byte of 0: (X, Y: Single); 1: (V: array[0..1] of Single); end;
  TColor = record case Byte of 0: (R, G, B, A: Double); 1: (V: array[0..3] of Double); end;
  TTwoNames = record A: Double; B: TOtherDouble; end;
  TVectorCall = function(A: TVector; B: Single): LongInt; cdecl;
  TVectorResult = function(A, B: Single): TVector; cdecl;
  TColorCall = function(A: TColor; B: Double): LongInt; cdecl;
  TNamesCall = function(A: TTwoNames; B: Double): LongInt; cdecl;

function GetSingles(A, B, C: Single): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = 3);
end;

function MakeSingles(A, B: Single): TTwoSingles; cdecl;
begin
  Result.A := B;
  Result.B := A;
end;

function GetDoubles(A, B, C, D, E: Double): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = 3) + 8 * Ord(D = 4) + 16 * Ord(E = 5);
end;

function GetThreeDoubles(A, B, C: Double): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = 3);
end;

{ up to four numbers of one kind are in floating-point registers, also when a variant part names them twice }
procedure CheckProcessor;
const
  Vector: TVector = (X: 1; Y: 2);
  Color: TColor = (R: 1; G: 2; B: 3; A: 4);
  Names: TTwoNames = (A: 1; B: 2);
var
  Made: TVector;
begin
  Check('a vector with two names', TVectorCall(@GetSingles)(Vector, 3), 7);
  Made := TVectorResult(@MakeSingles)(3, 4);
  Check('a vector with two names as the result', Ord(Made.X = 4) + 2 * Ord(Made.Y = 3), 3);
  Check('four Doubles with two names', TColorCall(@GetDoubles)(Color, 5), 31);
  Check('a Double and another type of Double', TNamesCall(@GetThreeDoubles)(Names, 3), 7);
end;
{$elseif defined(cpux86_64) and not defined(win64) and (FPC_FULLVERSION >= 30300)}
type
  TOneAlignedCall = function(A: TAlignedDouble; B: Double): LongInt; cdecl;
  TOneAlignedResult = function(A: Double): TAlignedDouble; cdecl;
  TPaddedCall = function(A: TPadded; B: LongInt): LongInt; cdecl;
  TBitPacked = bitpacked record A: 0..7; B: LongInt; end align 16;
  TBitPackedResult = function(A: Int64): TBitPacked; cdecl;

function GetDoubles(A, B: Double): LongInt; cdecl;
begin
  Result := Ord(A = 2) + 2 * Ord(B = 3);
end;

function GetDouble(A: Double): Double; cdecl;
begin
  Result := A + 1;
end;

function GetNumbers(A, B: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 2) + 2 * Ord(B = 3);
end;

function GetNumber(A: Int64): Int64; cdecl;
begin
  Result := A + 1;
end;

{ padding behind a number takes no register }
procedure CheckProcessor;
const
  OneAligned: TAlignedDouble = (A: 2);
  Padded: TPadded = (A: 2);
var
  Bits: TBitPacked;
begin
  Bits := TBitPackedResult(@GetNumber)(8 * 5 + 2);
  Check('a bit-packed record aligned to 16 bytes as the result', Bits.A + 10 * Bits.B, 53);
  Check('a Double aligned to 16 bytes', TOneAlignedCall(@GetDoubles)(OneAligned, 3), 3);
  Check('a Double aligned to 16 bytes as the result', Trunc(TOneAlignedResult(@GetDouble)(2).A), 3);
  Check('a number aligned to 16 bytes', TPaddedCall(@GetNumbers)(Padded, 3), 3);
end;
{$else}
procedure CheckProcessor;
begin
end;
{$endif}

const
  OneByte: TOneByte = (A: 200);
var
  Small: TPacked;

begin
{$if not (defined(cpuaarch64) and defined(darwin))} { there each number takes only its own size on the stack }
  Check('small numbers on the stack, read', TWideCall(@Narrow)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 200, -300,
    -70000), 15);
  Check('small numbers on the stack, passed', TNarrowCall(@Wide)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 200,
    -300, -70000), 15);
{$endif}
  Check('a record of one byte', FirstByte(OneByte, 1), 201);
  FillPacked(Small, 2);
  Check('a packed record', Ord((Small.B = 2) and (Small.C = 3)), 1);
{$if FPC_FULLVERSION >= 30300}
  Check('the size of a record aligned to 16 bytes', SizeOf(TPadded), 16);
{$endif}
  CheckProcessor;
  if Failures = 0 then
    WriteLn('cargs ok')
  else
    Halt(1);
end.
