{ routines.inc: the checks of the calling convention CONV, as methods of TROUTINES (checks.inc) }
type
  TROUTINES = class
  public type
    { the same call as its caller sees it: the address of the memory for the result goes in and comes back }
    TCall = function(Address: Pointer; X: PtrInt): Pointer; CONV;
  public
    class function Assigned(X: PtrInt): TBig; static; CONV;
    class function OddSize(X: PtrInt): TOdd; static; CONV;
    class function ShortText(X: PtrInt): TName; static; CONV;
    class function BigSet(X: PtrInt): TBytes; static; CONV;
    class function Text(X: PtrInt): AnsiString; static; CONV;
    class function FromCall(X: PtrInt): TBig; static; CONV;
    class function Untouched(X: PtrInt): TBig; static; CONV;
    class function EarlyExit(X: PtrInt): TBig; static; CONV;
    class function InLoop(X: PtrInt): TBig; static; CONV;
    class function ManagedLocal(X: PtrInt): TBig; static; CONV;
    class function FinallyExit(X: PtrInt): TBig; static; CONV;
    class function AfterExcept(X: PtrInt): TBig; static; CONV;
    class function FromNested(X: PtrInt): TBig; static; CONV;
{$ifdef X86}
    class function AsmBlock(X: PtrInt): TBig; static; CONV;
{$endif}
{$ifdef cpui386}
    class function AsmRoutine(X: PtrInt): TBig; static; CONV; assembler;
{$endif}
    class function Check(const Name: string): LongInt; static;
  end;

class function TROUTINES.Assigned(X: PtrInt): TBig; CONV;
begin
  Result.A := X;
  Result.B := X + 1;
  Result.C := X + 2;
  Seen := X * 7;
end;

class function TROUTINES.OddSize(X: PtrInt): TOdd; CONV;
begin
  Result.A := X;
  Result.B := Note(X);
  Result.C := Byte(Note(X));
end;

class function TROUTINES.ShortText(X: PtrInt): TName; CONV;
begin
  Str(X, Result);
  Note(X);
end;

class function TROUTINES.BigSet(X: PtrInt): TBytes; CONV;
begin
  Result := [Byte(X)];
  Note(X);
end;

{ a managed result: always in memory }
class function TROUTINES.Text(X: PtrInt): AnsiString; CONV;
begin
  Result := IntToStr(X);
  Note(X);
end;

{ the routine that it calls writes through the same address }
class function TROUTINES.FromCall(X: PtrInt): TBig; CONV;
begin
  Result := Triple(X);
end;

class function TROUTINES.Untouched(X: PtrInt): TBig; CONV;
begin
  Note(X);
end;

class function TROUTINES.EarlyExit(X: PtrInt): TBig; CONV;
begin
  Result.A := X;
  if X = Input then
    Exit;
  if X > Input then
    Exit(Triple(X));
  Note(X);
end;

class function TROUTINES.InLoop(X: PtrInt): TBig; CONV;
var
  I: PtrInt;
begin
  Result := Default(TBig);
  for I := 1 to X do
  begin
    Inc(Result.A, Note(I));
    if Result.A = 0 then
      Exit;
    Dec(Result.A, Seen);
    Inc(Result.B, I * X);
  end;
  Result.A := X;
end;

{ released behind the last statement }
class function TROUTINES.ManagedLocal(X: PtrInt): TBig; CONV;
var
  S: AnsiString;
begin
  S := IntToStr(X);
  Result.A := StrToInt(S);
  S := S + S;
  Result.B := Length(S);
end;

class function TROUTINES.FinallyExit(X: PtrInt): TBig; CONV;
begin
  try
    Result := Triple(X);
    if X = Input then
      Exit;
    Result.A := 0;
  finally
    Note(X);
  end;
  Note(X);
end;

class function TROUTINES.AfterExcept(X: PtrInt): TBig; CONV;
begin
  try
    Result.A := X;
    if X = Input then
      raise EAbort.Create('');
    Result.A := 0;
  except
    on E: EAbort do
      Result.B := Note(X);
  end;
end;

class function TROUTINES.FromNested(X: PtrInt): TBig; CONV;

  procedure Fill;
  begin
    Result.A := X;
    Note(X);
  end;

begin
  Fill;
end;

{$ifdef X86}
{ the assembler block writes through the address }
class function TROUTINES.AsmBlock(X: PtrInt): TBig; CONV;
var
  Address: ^TBig;
begin
  Address := @Result;
  asm
{$ifdef cpui386}
    movl X, %eax
    movl Address, %edx
    movl %eax, (%edx)
    movl $0, 4(%edx)
    movl $1, %eax
  end ['eax', 'edx'];
{$else}
    movq X, %rax
    movq Address, %rdx
    movq %rax, (%rdx)
    movq $1, %rax
  end ['rax', 'rdx'];
{$endif}
end;
{$endif}

{$ifdef cpui386}
{ an assembler routine with a stack frame that uses its result }
class function TROUTINES.AsmRoutine(X: PtrInt): TBig; CONV; assembler;
asm
  movl X, %ecx
  movl Result, %edx
  movl %ecx, (%edx)
  movl $0, 4(%edx)
  movl $1, %eax
end;
{$endif}

class function TROUTINES.Check(const Name: string): LongInt;
var
  Buffer: TBig;
  Filler: array[0..31] of Byte; { ShortText and BigSet write 32 bytes }
  Strings: AnsiString;
  Failed: LongInt;

  procedure One(const Routine: string; F: CodePointer; Address: Pointer; Expected: Int64);
  var
    Returned: Pointer;
  begin
    Buffer.A := 0;
    Returned := {$if declared(CallRoutine)}CallRoutine(F, Address, Pointer(Input)){$else}TCall(F)(Address, Input){$endif};
    if (Returned = Address) and ((Address <> @Buffer) or (Buffer.A = Expected)) then
      Exit;
    WriteLn(Routine, ', ', Name, ': gave ', HexStr(Address), ', got ', HexStr(Returned), ', first field ', Buffer.A);
    Inc(Failed);
  end;

begin
  Failed := 0;
  Strings := '';
{$ifdef cpum68k}
  IsRecord := True;
{$endif}
  One('Assigned', @Assigned, @Buffer, Input);
  One('FromCall', @FromCall, @Buffer, Input);
  One('EarlyExit', @EarlyExit, @Buffer, Input);
  One('InLoop', @InLoop, @Buffer, Input);
  One('ManagedLocal', @ManagedLocal, @Buffer, Input);
  One('FinallyExit', @FinallyExit, @Buffer, Input);
  One('AfterExcept', @AfterExcept, @Buffer, Input);
  One('FromNested', @FromNested, @Buffer, Input);
{$ifdef X86}
  One('AsmBlock', @AsmBlock, @Buffer, Input);
{$endif}
  One('Untouched', @Untouched, @Buffer, 0);
{$ifdef cpui386}
  One('AsmRoutine', @AsmRoutine, @Buffer, Input);
{$endif}
  One('OddSize', @OddSize, @Filler, 0);
{$ifdef cpum68k}
  IsRecord := False;
{$endif}
  One('ShortText', @ShortText, @Filler, 0);
  One('BigSet', @BigSet, @Filler, 0);
  One('Text', @Text, @Strings, 0);
  if Strings <> IntToStr(Input) then
  begin
    WriteLn('Text, ', Name, ': result ', Strings);
    Inc(Failed);
  end;
  Result := Failed;
end;
