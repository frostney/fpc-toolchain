{ %OPT=-O2 }
{ smoke-keepxmm.pas: the smoke row <target>:keepxmm (SMOKE_KEEPXMM in toolchain.conf). On 64-bit Windows a routine keeps
  all 128 bits of its caller's xmm6 to xmm15. One with a frame pointer could return with the upper half of the last one
  changed, because a local variable had the same place on the stack (issue #153). Calls five routines with different
  registers and locals, with a value in every one of these. Prints "keepxmm ok". }
{$mode objfpc}
{$asmmode att}
{$optimization noautoinline}
program keepxmm;

uses
  SysUtils;

type
  TWork = procedure(Count: LongInt);

var
  Before, After: array[0..19] of QWord;
  Sum: Int64;
  Total: Double;

function Step(Value: Int64): Int64;
begin
  Result := Value + 1;
end;

function Scale(Value: Double): Double;
begin
  Result := Value * 1.5;
end;

{ the strings are cleared at the start and released at the end, so each of these has locals beside the saved
  registers and a frame pointer; their number decides which routine 3.2.4 and which 3.3.1 got wrong }

procedure Work1(Count: LongInt);
var
  S, T: AnsiString;
  D, E: Double;
  I: LongInt;
begin
  D := 1.0;
  E := 2.0;
  for I := 1 to Count do
  begin
    S := IntToStr(I);
    T := S + 'x';
    D := D + Scale(E);
    E := E + Scale(D);
  end;
  Total := D + E;
  Sum := Length(T);
end;

procedure Work2(Count: LongInt);
var
  S, T: AnsiString;
  D, E: Double;
  I: LongInt;
  A: Int64;
begin
  D := 1.0;
  E := 2.0;
  A := 1;
  for I := 1 to Count do
  begin
    S := IntToStr(A);
    T := S + 'x';
    D := D + Scale(E);
    E := E + Scale(D);
    A := A + Step(A);
  end;
  Total := D + E;
  Sum := A + Length(T);
end;

procedure Work3(Count: LongInt);
var
  S, T: AnsiString;
  D, E: Double;
  I: LongInt;
  A, B: Int64;
begin
  D := 1.0;
  E := 2.0;
  A := 1;
  B := 2;
  for I := 1 to Count do
  begin
    S := IntToStr(A);
    T := S + 'x';
    D := D + Scale(E);
    E := E + Scale(D);
    A := A + Step(B);
    B := B + Step(A);
  end;
  Total := D + E;
  Sum := A + B + Length(T);
end;

procedure Work4(Count: LongInt);
var
  S, T, U: AnsiString;
  D, E: Double;
  I: LongInt;
  A, B, C: Int64;
begin
  D := 1.0;
  E := 2.0;
  A := 1;
  B := 2;
  C := 3;
  for I := 1 to Count do
  begin
    S := IntToStr(A);
    T := S + 'x';
    U := T + 'y';
    D := D + Scale(E);
    E := E + Scale(D);
    A := A + Step(B);
    B := B + Step(C);
    C := C + Step(A);
  end;
  Total := D + E;
  Sum := A + B + C + Length(U);
end;

procedure Work5(Count: LongInt);
var
  S, T, U: AnsiString;
  D: Double;
  I: LongInt;
  A, B, C, F: Int64;
begin
  D := 1.0;
  A := 1;
  B := 2;
  C := 3;
  F := 4;
  for I := 1 to Count do
  begin
    S := IntToStr(A);
    T := S + 'x';
    U := T + 'y';
    D := D + Scale(D);
    A := A + Step(B);
    B := B + Step(C);
    C := C + Step(F);
    F := F + Step(A);
  end;
  Total := D;
  Sum := A + B + C + F + Length(U);
end;

{ calls Work as a caller that keeps values in all of xmm6 to xmm15 }
procedure CallWith(Work: TWork; Count: LongInt); assembler; nostackframe;
asm
  subq $200,%rsp
  movups %xmm6,32(%rsp)
  movups %xmm7,48(%rsp)
  movups %xmm8,64(%rsp)
  movups %xmm9,80(%rsp)
  movups %xmm10,96(%rsp)
  movups %xmm11,112(%rsp)
  movups %xmm12,128(%rsp)
  movups %xmm13,144(%rsp)
  movups %xmm14,160(%rsp)
  movups %xmm15,176(%rsp)
  leaq Before(%rip),%rax
  movups (%rax),%xmm6
  movups 16(%rax),%xmm7
  movups 32(%rax),%xmm8
  movups 48(%rax),%xmm9
  movups 64(%rax),%xmm10
  movups 80(%rax),%xmm11
  movups 96(%rax),%xmm12
  movups 112(%rax),%xmm13
  movups 128(%rax),%xmm14
  movups 144(%rax),%xmm15
  movq %rcx,%rax
  movl %edx,%ecx
  call *%rax
  leaq After(%rip),%rax
  movups %xmm6,(%rax)
  movups %xmm7,16(%rax)
  movups %xmm8,32(%rax)
  movups %xmm9,48(%rax)
  movups %xmm10,64(%rax)
  movups %xmm11,80(%rax)
  movups %xmm12,96(%rax)
  movups %xmm13,112(%rax)
  movups %xmm14,128(%rax)
  movups %xmm15,144(%rax)
  movups 32(%rsp),%xmm6
  movups 48(%rsp),%xmm7
  movups 64(%rsp),%xmm8
  movups 80(%rsp),%xmm9
  movups 96(%rsp),%xmm10
  movups 112(%rsp),%xmm11
  movups 128(%rsp),%xmm12
  movups 144(%rsp),%xmm13
  movups 160(%rsp),%xmm14
  movups 176(%rsp),%xmm15
  addq $200,%rsp
end;

const
  WORKS: array[1..5] of TWork = (@Work1, @Work2, @Work3, @Work4, @Work5);
  HALVES: array[0..1] of string = ('lower', 'upper');
var
  I, J: LongInt;
  Failed: Boolean;
begin
  for J := 0 to High(Before) do
    Before[J] := QWord($1111111111111111) * QWord(J mod 15 + 1);
  Failed := False;
  for I := Low(WORKS) to High(WORKS) do
  begin
    CallWith(WORKS[I], 3);
    for J := 0 to High(Before) do
      if After[J] <> Before[J] then
      begin
        WriteLn('keepxmm FAIL: Work', I, ' changed the ', HALVES[J mod 2], ' half of xmm',
          6 + J div 2, ' to ', HexStr(After[J], 16));
        Failed := True;
      end;
  end;
  if Failed then
    Halt(1);
  WriteLn('keepxmm ok');
end.
