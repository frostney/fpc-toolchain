{ %OPT=-O2 }
{ smoke-cargs.pas: the smoke row <target>:cargs (SMOKE_CARGS in toolchain.conf). The C ABIs of ARM, PowerPC, PowerPC64,
  MIPS, SPARC64 and m68k say where an argument is on the stack and which records are returned in registers. The compiler
  did it another way, so a C function got wrong values (issues #174, #177 and #183). Calls each function through a type
  that has the same registers and stack places in another form, so no C compiler is needed. Also uses a packed record
  with numbers that are not aligned (issue #178). Prints "cargs ok". }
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

{ the caller need not extend a value, so look at the low part only }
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
var
  Nested: TNested;
begin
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
  TPackedCall = function(A: LongInt; B: TPackedNumber; C: LongInt): LongInt; cdecl;
  TRecordCall = function(A: LongInt; B: TTwoNumbers; C: LongInt; D: TTwoNumbers): LongInt; cdecl;

{ a record of two numbers has the alignment of a number }
function GetRecord(A, B1, B2, C, D1, D2: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B1 = 2) and (B2 = 3)) + 4 * Ord(C = 4) + 8 * Ord((D1 = 5) and (D2 = 6));
end;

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
begin
  Check('a packed record of one number', TPackedCall(@GetPacked)(1, Number, 4), 7);
  Check('records of two numbers', TRecordCall(@GetRecord)(1, First, 4, Second), 15);
end;
{$elseif defined(cpum68k)}
type
  TInt64Result = function(A: LongInt): Int64; cdecl;
  TSingleResult = function(A: LongInt): Single; cdecl;
  TDoubleResult = function(A: LongInt): Double; cdecl;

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

procedure CheckProcessor;
var
  Two: TTwoNumbers;
begin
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
  TDoubleCall = function(A, B, C, D, E, F, G, H: Int64; I: Double; J: Int64; K: Double): LongInt; cdecl;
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
var
  Five: TFiveNumbers;
  Number: Double;
begin
  Check('Doubles behind the sixth argument', TDoubleCall(@GetDoubles)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11), 15);
  Check('a record with a Double', TMixedCall(@GetMixed)(1, Mixed, 4), 7);
  Check('a record of three bytes', TBytesCall(@GetBytes)(1, Bytes), 3);
  TAddressCall(@GiveFive)(Five, 7);
  Check('a large result', Ord((Five.A[0] = 7) and (Five.A[4] = 11)), 1);
  Number := 2;
  Check('a Double as a variable argument', PassVariable(1, Number), 3);
  Check('two Singles beside Doubles', KeepSingles(1, 2, 3, 4), 7);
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
  Check('small numbers on the stack, read', TWideCall(@Narrow)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 200, -300,
    -70000), 15);
  Check('small numbers on the stack, passed', TNarrowCall(@Wide)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 200,
    -300, -70000), 15);
  Check('a record of one byte', FirstByte(OneByte, 1), 201);
  FillPacked(Small, 2);
  Check('a packed record', Ord((Small.B = 2) and (Small.C = 3)), 1);
  CheckProcessor;
  if Failures = 0 then
    WriteLn('cargs ok')
  else
    Halt(1);
end.
