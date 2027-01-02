{ %OPT=-O2 }
{ Uses quotients and remainders of Currency numbers and of ranges that need 64 bits: converted, in a
  sum, a product, a comparison and a second division, with constants, with known numbers and with ones
  the compiler cannot know (patches 0412 and 0414, issues #272 and #273). Prints quotuse ok, or what is
  wrong. Written by scripts/quotient-uses.py smoke, whose run command tries far more: do not edit it
  here. }
program smokequotuse;

{$mode objfpc}{$inline on}{$Q+}{$R+}

type
  TBelow = -3000000000..100;
  TPositive = 1..5000000000;

var
  Zero: Int64;
  Count, Wrong: LongInt;

{ a number that the compiler cannot know }
function Number(A: Int64): Int64; noinline;
begin
  Result := A + Zero;
end;

procedure Check(const What: string; Known, Unknown, Expected: Int64); noinline;
begin
  Inc(Count);
  if (Known = Expected) and (Unknown = Expected) then
    Exit;
  Inc(Wrong);
  if Wrong <= 20 then
    WriteLn(What, ': known ', Known, ', unknown ', Unknown, ', expected ', Expected);
end;

procedure CheckConst(const What: string; Value, Expected: Int64);
begin
  Check(What, Value, Value, Expected);
end;

{$ifdef FPC_CURRENCY_IS_INT64}
{ Currency has div and mod where it is a 64-bit integer }
function Money(A: Currency): Currency; noinline;
begin
  PInt64(@A)^ := PInt64(@A)^ + Zero;
  Result := A;
end;

procedure CheckCurrency(const What: string; Known, Unknown: Currency; Expected: Int64); noinline;
begin
  Check(What, PInt64(@Known)^, PInt64(@Unknown)^, Expected);
end;

procedure CheckConstCurrency(const What: string; Value: Currency; Expected: Int64);
begin
  CheckCurrency(What, Value, Value, Expected);
end;

function F1(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A div B))) end;
function F2(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A div B)))+1 end;
function F3(A: Currency; B: Currency): Currency; inline; begin Result := (A div B)+B end;
function F4(A: Currency; B: Currency): Currency; inline; begin Result := (A div B)*(-3) end;
function F5(A: Currency; B: Currency): Currency; inline; begin Result := (A div B) div 3 end;
function F6(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div B)>0) end;
function F7(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div B)*2>100.0000) end;
function F8(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div B)*2<-100.0000) end;
function F9(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A div 1))) end;
function F10(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A div 1)))+1 end;
function F11(A: Currency; B: Currency): Currency; inline; begin Result := (A div 1)+B end;
function F12(A: Currency; B: Currency): Currency; inline; begin Result := (A div 1)*(-3) end;
function F13(A: Currency; B: Currency): Currency; inline; begin Result := (A div 1) div 3 end;
function F14(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 1)>0) end;
function F15(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 1)*2>100.0000) end;
function F16(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 1)*2<-100.0000) end;
function F17(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A div -1))) end;
function F18(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A div -1)))+1 end;
function F19(A: Currency; B: Currency): Currency; inline; begin Result := (A div -1)+B end;
function F20(A: Currency; B: Currency): Currency; inline; begin Result := (A div -1)*(-3) end;
function F21(A: Currency; B: Currency): Currency; inline; begin Result := (A div -1) div 3 end;
function F22(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div -1)>0) end;
function F23(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div -1)*2>100.0000) end;
function F24(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div -1)*2<-100.0000) end;
function F25(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A div 3))) end;
function F26(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A div 3)))+1 end;
function F27(A: Currency; B: Currency): Currency; inline; begin Result := (A div 3)+B end;
function F28(A: Currency; B: Currency): Currency; inline; begin Result := (A div 3)*(-3) end;
function F29(A: Currency; B: Currency): Currency; inline; begin Result := (A div 3) div 3 end;
function F30(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 3)>0) end;
function F31(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 3)*2>100.0000) end;
function F32(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A div 3)*2<-100.0000) end;
function F33(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A mod B))) end;
function F34(A: Currency; B: LongInt): Int64; inline; begin Result := Int64(LongWord(Trunc(A mod B)))+1 end;
function F35(A: Currency; B: LongInt): Currency; inline; begin Result := (A mod B)+B end;
function F36(A: Currency; B: Currency): Currency; inline; begin Result := (A mod B)*(-3) end;
function F37(A: Currency; B: Currency): Currency; inline; begin Result := (A mod B) div 3 end;
function F38(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod B)>0) end;
function F39(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod B)*2>100.0000) end;
function F40(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod B)*2<-100.0000) end;
function F41(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A mod 1))) end;
function F42(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A mod 1)))+1 end;
function F43(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 1)+B end;
function F44(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 1)*(-3) end;
function F45(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 1) div 3 end;
function F46(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 1)>0) end;
function F47(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 1)*2>100.0000) end;
function F48(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 1)*2<-100.0000) end;
function F49(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A mod -1))) end;
function F50(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A mod -1)))+1 end;
function F51(A: Currency; B: Currency): Currency; inline; begin Result := (A mod -1)+B end;
function F52(A: Currency; B: Currency): Currency; inline; begin Result := (A mod -1)*(-3) end;
function F53(A: Currency; B: Currency): Currency; inline; begin Result := (A mod -1) div 3 end;
function F54(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod -1)>0) end;
function F55(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod -1)*2>100.0000) end;
function F56(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod -1)*2<-100.0000) end;
function F57(A: Currency; B: Currency): Int64; inline; begin Result := Int64(SmallInt(Trunc(A mod 3))) end;
function F58(A: Currency; B: Currency): Int64; inline; begin Result := Int64(LongWord(Trunc(A mod 3)))+1 end;
function F59(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 3)+B end;
function F60(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 3)*(-3) end;
function F61(A: Currency; B: Currency): Currency; inline; begin Result := (A mod 3) div 3 end;
function F62(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 3)>0) end;
function F63(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 3)*2>100.0000) end;
function F64(A: Currency; B: Currency): Int64; inline; begin Result := Ord((A mod 3)*2<-100.0000) end;

procedure Amounts1;
begin
  Check('Int64(SmallInt(Trunc(A div B))), 300000.0000, 0.7000',
    F1(300000.0000, 0.7000), F1(Money(300000.0000), Money(0.7000)), -30181);
  CheckConst('Int64(SmallInt(Trunc(Currency(300000.0000) div Currency(0.7000))))',
    Int64(SmallInt(Trunc(Currency(300000.0000) div Currency(0.7000)))), -30181);
  Check('Int64(LongWord(Trunc(A div B)))+1, High(Currency), 100.0000',
    F2(High(Currency), 100.0000), F2(Money(High(Currency)), Money(100.0000)), 2077252343);
  CheckCurrency('(A div B)+B, -214748.3648, -2.0000',
    F3(-214748.3648, -2.0000), F3(Money(-214748.3648), Money(-2.0000)), 1073720000);
  CheckConstCurrency('(Currency(-214748.3648) div Currency(-2.0000))+Currency(-2.0000)',
    (Currency(-214748.3648) div Currency(-2.0000))+Currency(-2.0000), 1073720000);
  CheckCurrency('(A div B)*(-3), 0.9999, -0.0003',
    F4(0.9999, -0.0003), F4(Money(0.9999), Money(-0.0003)), 99990000);
  CheckConstCurrency('(Currency(0.9999) div Currency(-0.0003))*(-3)',
    (Currency(0.9999) div Currency(-0.0003))*(-3), 99990000);
  CheckCurrency('(A div B) div 3, 7.5000, 100.0000',
    F5(7.5000, 100.0000), F5(Money(7.5000), Money(100.0000)), 0);
  CheckConstCurrency('(Currency(7.5000) div Currency(100.0000)) div 3',
    (Currency(7.5000) div Currency(100.0000)) div 3, 0);
  Check('Ord((A div B)>0), 7.5000, 2.0000',
    F6(7.5000, 2.0000), F6(Money(7.5000), Money(2.0000)), 1);
  CheckConst('Ord((Currency(7.5000) div Currency(2.0000))>0)',
    Ord((Currency(7.5000) div Currency(2.0000))>0), 1);
  Check('Ord((A div B)*2>100.0000), High(Currency), 100.0000',
    F7(High(Currency), 100.0000), F7(Money(High(Currency)), Money(100.0000)), 1);
  Check('Ord((A div B)*2<-100.0000), 128.0000, -1.0000',
    F8(128.0000, -1.0000), F8(Money(128.0000), Money(-1.0000)), 1);
  CheckConst('Ord((Currency(128.0000) div Currency(-1.0000))*2<-100.0000)',
    Ord((Currency(128.0000) div Currency(-1.0000))*2<-100.0000), 1);
  Check('Int64(SmallInt(Trunc(A div 1))), High(Currency), 0.7000',
    F9(High(Currency), 0.7000), F9(Money(High(Currency)), Money(0.7000)), -30619);
  Check('Int64(LongWord(Trunc(A div 1)))+1, 7.5000, -0.0003',
    F10(7.5000, -0.0003), F10(Money(7.5000), Money(-0.0003)), 8);
  CheckConst('Int64(LongWord(Trunc(Currency(7.5000) div 1)))+1',
    Int64(LongWord(Trunc(Currency(7.5000) div 1)))+1, 8);
  CheckCurrency('(A div 1)+B, -100000000.0007, -2.0000',
    F11(-100000000.0007, -2.0000), F11(Money(-100000000.0007), Money(-2.0000)), -1000000020000);
  CheckConstCurrency('(Currency(-100000000.0007) div 1)+Currency(-2.0000)',
    (Currency(-100000000.0007) div 1)+Currency(-2.0000), -1000000020000);
  CheckCurrency('(A div 1)*(-3), 214748.3648, 0.7000',
    F12(214748.3648, 0.7000), F12(Money(214748.3648), Money(0.7000)), -6442440000);
  CheckConstCurrency('(Currency(214748.3648) div 1)*(-3)',
    (Currency(214748.3648) div 1)*(-3), -6442440000);
  CheckCurrency('(A div 1) div 3, -300000.0000, 3.0000',
    F13(-300000.0000, 3.0000), F13(Money(-300000.0000), Money(3.0000)), -1000000000);
  CheckConstCurrency('(Currency(-300000.0000) div 1) div 3',
    (Currency(-300000.0000) div 1) div 3, -1000000000);
  Check('Ord((A div 1)>0), 100000000.0000, -0.0003',
    F14(100000000.0000, -0.0003), F14(Money(100000000.0000), Money(-0.0003)), 1);
  CheckConst('Ord((Currency(100000000.0000) div 1)>0)',
    Ord((Currency(100000000.0000) div 1)>0), 1);
  Check('Ord((A div 1)*2>100.0000), 100000000.0000, -1.0000',
    F15(100000000.0000, -1.0000), F15(Money(100000000.0000), Money(-1.0000)), 1);
  CheckConst('Ord((Currency(100000000.0000) div 1)*2>100.0000)',
    Ord((Currency(100000000.0000) div 1)*2>100.0000), 1);
  Check('Ord((A div 1)*2<-100.0000), -12345.6789, 0.7000',
    F16(-12345.6789, 0.7000), F16(Money(-12345.6789), Money(0.7000)), 1);
  CheckConst('Ord((Currency(-12345.6789) div 1)*2<-100.0000)',
    Ord((Currency(-12345.6789) div 1)*2<-100.0000), 1);
  Check('Int64(SmallInt(Trunc(A div -1))), 65536.0000, 100.0000',
    F17(65536.0000, 100.0000), F17(Money(65536.0000), Money(100.0000)), 0);
  CheckConst('Int64(SmallInt(Trunc(Currency(65536.0000) div -1)))',
    Int64(SmallInt(Trunc(Currency(65536.0000) div -1))), 0);
  Check('Int64(LongWord(Trunc(A div -1)))+1, 100000000.0000, -0.0003',
    F18(100000000.0000, -0.0003), F18(Money(100000000.0000), Money(-0.0003)), 4194967297);
  CheckConst('Int64(LongWord(Trunc(Currency(100000000.0000) div -1)))+1',
    Int64(LongWord(Trunc(Currency(100000000.0000) div -1)))+1, 4194967297);
  CheckCurrency('(A div -1)+B, 65536.0000, 2.0000',
    F19(65536.0000, 2.0000), F19(Money(65536.0000), Money(2.0000)), -655340000);
  CheckConstCurrency('(Currency(65536.0000) div -1)+Currency(2.0000)',
    (Currency(65536.0000) div -1)+Currency(2.0000), -655340000);
  CheckCurrency('(A div -1)*(-3), 0.9999, -0.0003',
    F20(0.9999, -0.0003), F20(Money(0.9999), Money(-0.0003)), 0);
  CheckConstCurrency('(Currency(0.9999) div -1)*(-3)',
    (Currency(0.9999) div -1)*(-3), 0);
  CheckCurrency('(A div -1) div 3, 128.0000, 1.0000',
    F21(128.0000, 1.0000), F21(Money(128.0000), Money(1.0000)), -420000);
  CheckConstCurrency('(Currency(128.0000) div -1) div 3',
    (Currency(128.0000) div -1) div 3, -420000);
  Check('Ord((A div -1)>0), -300000.0000, 1.0000',
    F22(-300000.0000, 1.0000), F22(Money(-300000.0000), Money(1.0000)), 1);
  CheckConst('Ord((Currency(-300000.0000) div -1)>0)',
    Ord((Currency(-300000.0000) div -1)>0), 1);
  Check('Ord((A div -1)*2>100.0000), -214748.3649, 2.0000',
    F23(-214748.3649, 2.0000), F23(Money(-214748.3649), Money(2.0000)), 1);
  CheckConst('Ord((Currency(-214748.3649) div -1)*2>100.0000)',
    Ord((Currency(-214748.3649) div -1)*2>100.0000), 1);
  Check('Ord((A div -1)*2<-100.0000), 12345.6789, 10000.0000',
    F24(12345.6789, 10000.0000), F24(Money(12345.6789), Money(10000.0000)), 1);
  CheckConst('Ord((Currency(12345.6789) div -1)*2<-100.0000)',
    Ord((Currency(12345.6789) div -1)*2<-100.0000), 1);
  Check('Int64(SmallInt(Trunc(A div 3))), 32768.0000, 2.0000',
    F25(32768.0000, 2.0000), F25(Money(32768.0000), Money(2.0000)), 10922);
  CheckConst('Int64(SmallInt(Trunc(Currency(32768.0000) div 3)))',
    Int64(SmallInt(Trunc(Currency(32768.0000) div 3))), 10922);
  Check('Int64(LongWord(Trunc(A div 3)))+1, 0.9999, 10000.0000',
    F26(0.9999, 10000.0000), F26(Money(0.9999), Money(10000.0000)), 1);
  CheckConst('Int64(LongWord(Trunc(Currency(0.9999) div 3)))+1',
    Int64(LongWord(Trunc(Currency(0.9999) div 3)))+1, 1);
  CheckCurrency('(A div 3)+B, 214748.3647, 10000.0000',
    F27(214748.3647, 10000.0000), F27(Money(214748.3647), Money(10000.0000)), 815820000);
end;

procedure Amounts2;
begin
  CheckConstCurrency('(Currency(214748.3647) div 3)+Currency(10000.0000)',
    (Currency(214748.3647) div 3)+Currency(10000.0000), 815820000);
  CheckCurrency('(A div 3)*(-3), -100000000.0007, -1.0000',
    F28(-100000000.0007, -1.0000), F28(Money(-100000000.0007), Money(-1.0000)), 999999990000);
  CheckConstCurrency('(Currency(-100000000.0007) div 3)*(-3)',
    (Currency(-100000000.0007) div 3)*(-3), 999999990000);
  CheckCurrency('(A div 3) div 3, 2.0000, 2.0000',
    F29(2.0000, 2.0000), F29(Money(2.0000), Money(2.0000)), 0);
  CheckConstCurrency('(Currency(2.0000) div 3) div 3',
    (Currency(2.0000) div 3) div 3, 0);
  Check('Ord((A div 3)>0), 65536.0000, 10000.0000',
    F30(65536.0000, 10000.0000), F30(Money(65536.0000), Money(10000.0000)), 1);
  CheckConst('Ord((Currency(65536.0000) div 3)>0)',
    Ord((Currency(65536.0000) div 3)>0), 1);
  Check('Ord((A div 3)*2>100.0000), 32768.0000, 0.5000',
    F31(32768.0000, 0.5000), F31(Money(32768.0000), Money(0.5000)), 1);
  CheckConst('Ord((Currency(32768.0000) div 3)*2>100.0000)',
    Ord((Currency(32768.0000) div 3)*2>100.0000), 1);
  Check('Ord((A div 3)*2<-100.0000), -214748.3649, 1.0000',
    F32(-214748.3649, 1.0000), F32(Money(-214748.3649), Money(1.0000)), 1);
  CheckConst('Ord((Currency(-214748.3649) div 3)*2<-100.0000)',
    Ord((Currency(-214748.3649) div 3)*2<-100.0000), 1);
  Check('Int64(SmallInt(Trunc(A mod B))), 214748.3648, -2.0000',
    F33(214748.3648, -2.0000), F33(Money(214748.3648), Money(-2.0000)), 0);
  CheckConst('Int64(SmallInt(Trunc(Currency(214748.3648) mod Currency(-2.0000))))',
    Int64(SmallInt(Trunc(Currency(214748.3648) mod Currency(-2.0000)))), 0);
  Check('Int64(LongWord(Trunc(A mod B)))+1, 12345.6789, 2',
    F34(12345.6789, 2), F34(Money(12345.6789), Number(2)), 2);
  CheckConst('Int64(LongWord(Trunc(Currency(12345.6789) mod LongInt(2))))+1',
    Int64(LongWord(Trunc(Currency(12345.6789) mod LongInt(2))))+1, 2);
  CheckCurrency('(A mod B)+B, 128.0000, 2',
    F35(128.0000, 2), F35(Money(128.0000), Number(2)), 20000);
  CheckConstCurrency('(Currency(128.0000) mod LongInt(2))+LongInt(2)',
    (Currency(128.0000) mod LongInt(2))+LongInt(2), 20000);
  CheckCurrency('(A mod B)*(-3), 7.5000, 100.0000',
    F36(7.5000, 100.0000), F36(Money(7.5000), Money(100.0000)), -225000);
  CheckConstCurrency('(Currency(7.5000) mod Currency(100.0000))*(-3)',
    (Currency(7.5000) mod Currency(100.0000))*(-3), -225000);
  CheckCurrency('(A mod B) div 3, 12345.6789, -1.0000',
    F37(12345.6789, -1.0000), F37(Money(12345.6789), Money(-1.0000)), 0);
  CheckConstCurrency('(Currency(12345.6789) mod Currency(-1.0000)) div 3',
    (Currency(12345.6789) mod Currency(-1.0000)) div 3, 0);
  Check('Ord((A mod B)>0), 214748.3648, 0.7000',
    F38(214748.3648, 0.7000), F38(Money(214748.3648), Money(0.7000)), 1);
  CheckConst('Ord((Currency(214748.3648) mod Currency(0.7000))>0)',
    Ord((Currency(214748.3648) mod Currency(0.7000))>0), 1);
  Check('Ord((A mod B)*2>100.0000), 255.0000, 10000.0000',
    F39(255.0000, 10000.0000), F39(Money(255.0000), Money(10000.0000)), 1);
  CheckConst('Ord((Currency(255.0000) mod Currency(10000.0000))*2>100.0000)',
    Ord((Currency(255.0000) mod Currency(10000.0000))*2>100.0000), 1);
  Check('Ord((A mod B)*2<-100.0000), -12345.6789, 10000.0000',
    F40(-12345.6789, 10000.0000), F40(Money(-12345.6789), Money(10000.0000)), 1);
  CheckConst('Ord((Currency(-12345.6789) mod Currency(10000.0000))*2<-100.0000)',
    Ord((Currency(-12345.6789) mod Currency(10000.0000))*2<-100.0000), 1);
  Check('Int64(SmallInt(Trunc(A mod 1))), Low(Currency), 2.0000',
    F41(Low(Currency), 2.0000), F41(Money(Low(Currency)), Money(2.0000)), 0);
  Check('Int64(LongWord(Trunc(A mod 1)))+1, 0.0001, 0.5000',
    F42(0.0001, 0.5000), F42(Money(0.0001), Money(0.5000)), 1);
  CheckConst('Int64(LongWord(Trunc(Currency(0.0001) mod 1)))+1',
    Int64(LongWord(Trunc(Currency(0.0001) mod 1)))+1, 1);
  CheckCurrency('(A mod 1)+B, 0.9999, 0.7000',
    F43(0.9999, 0.7000), F43(Money(0.9999), Money(0.7000)), 16999);
  CheckConstCurrency('(Currency(0.9999) mod 1)+Currency(0.7000)',
    (Currency(0.9999) mod 1)+Currency(0.7000), 16999);
  CheckCurrency('(A mod 1)*(-3), 7.5000, 1.0000',
    F44(7.5000, 1.0000), F44(Money(7.5000), Money(1.0000)), -15000);
  CheckConstCurrency('(Currency(7.5000) mod 1)*(-3)',
    (Currency(7.5000) mod 1)*(-3), -15000);
  CheckCurrency('(A mod 1) div 3, -214748.3648, 3.0000',
    F45(-214748.3648, 3.0000), F45(Money(-214748.3648), Money(3.0000)), 0);
  CheckConstCurrency('(Currency(-214748.3648) mod 1) div 3',
    (Currency(-214748.3648) mod 1) div 3, 0);
  Check('Ord((A mod 1)>0), 0.0001, -0.0003',
    F46(0.0001, -0.0003), F46(Money(0.0001), Money(-0.0003)), 1);
  CheckConst('Ord((Currency(0.0001) mod 1)>0)',
    Ord((Currency(0.0001) mod 1)>0), 1);
  Check('Ord((A mod 1)*2>100.0000), 128.0000, -1.0000',
    F47(128.0000, -1.0000), F47(Money(128.0000), Money(-1.0000)), 0);
  CheckConst('Ord((Currency(128.0000) mod 1)*2>100.0000)',
    Ord((Currency(128.0000) mod 1)*2>100.0000), 0);
  Check('Ord((A mod 1)*2<-100.0000), 255.0000, 2.0000',
    F48(255.0000, 2.0000), F48(Money(255.0000), Money(2.0000)), 0);
  CheckConst('Ord((Currency(255.0000) mod 1)*2<-100.0000)',
    Ord((Currency(255.0000) mod 1)*2<-100.0000), 0);
  Check('Int64(SmallInt(Trunc(A mod -1))), -12345.6789, 3.0000',
    F49(-12345.6789, 3.0000), F49(Money(-12345.6789), Money(3.0000)), 0);
  CheckConst('Int64(SmallInt(Trunc(Currency(-12345.6789) mod -1)))',
    Int64(SmallInt(Trunc(Currency(-12345.6789) mod -1))), 0);
  Check('Int64(LongWord(Trunc(A mod -1)))+1, Low(Currency), 100.0000',
    F50(Low(Currency), 100.0000), F50(Money(Low(Currency)), Money(100.0000)), 1);
  CheckCurrency('(A mod -1)+B, 214748.3647, -2.0000',
    F51(214748.3647, -2.0000), F51(Money(214748.3647), Money(-2.0000)), -16353);
  CheckConstCurrency('(Currency(214748.3647) mod -1)+Currency(-2.0000)',
    (Currency(214748.3647) mod -1)+Currency(-2.0000), -16353);
  CheckCurrency('(A mod -1)*(-3), 100000000.0000, 3.0000',
    F52(100000000.0000, 3.0000), F52(Money(100000000.0000), Money(3.0000)), 0);
  CheckConstCurrency('(Currency(100000000.0000) mod -1)*(-3)',
    (Currency(100000000.0000) mod -1)*(-3), 0);
  CheckCurrency('(A mod -1) div 3, 300000.0000, 10000.0000',
    F53(300000.0000, 10000.0000), F53(Money(300000.0000), Money(10000.0000)), 0);
end;

procedure Amounts3;
begin
  CheckConstCurrency('(Currency(300000.0000) mod -1) div 3',
    (Currency(300000.0000) mod -1) div 3, 0);
  Check('Ord((A mod -1)>0), 214748.3648, 1.0000',
    F54(214748.3648, 1.0000), F54(Money(214748.3648), Money(1.0000)), 1);
  CheckConst('Ord((Currency(214748.3648) mod -1)>0)',
    Ord((Currency(214748.3648) mod -1)>0), 1);
  Check('Ord((A mod -1)*2>100.0000), 32768.0000, 0.7000',
    F55(32768.0000, 0.7000), F55(Money(32768.0000), Money(0.7000)), 0);
  CheckConst('Ord((Currency(32768.0000) mod -1)*2>100.0000)',
    Ord((Currency(32768.0000) mod -1)*2>100.0000), 0);
  Check('Ord((A mod -1)*2<-100.0000), 7.5000, 0.5000',
    F56(7.5000, 0.5000), F56(Money(7.5000), Money(0.5000)), 0);
  CheckConst('Ord((Currency(7.5000) mod -1)*2<-100.0000)',
    Ord((Currency(7.5000) mod -1)*2<-100.0000), 0);
  Check('Int64(SmallInt(Trunc(A mod 3))), -214748.3649, 0.7000',
    F57(-214748.3649, 0.7000), F57(Money(-214748.3649), Money(0.7000)), -2);
  CheckConst('Int64(SmallInt(Trunc(Currency(-214748.3649) mod 3)))',
    Int64(SmallInt(Trunc(Currency(-214748.3649) mod 3))), -2);
  Check('Int64(LongWord(Trunc(A mod 3)))+1, -214748.3648, 1.0000',
    F58(-214748.3648, 1.0000), F58(Money(-214748.3648), Money(1.0000)), 4294967295);
  CheckConst('Int64(LongWord(Trunc(Currency(-214748.3648) mod 3)))+1',
    Int64(LongWord(Trunc(Currency(-214748.3648) mod 3)))+1, 4294967295);
  CheckCurrency('(A mod 3)+B, -12345.6789, 1.0000',
    F59(-12345.6789, 1.0000), F59(Money(-12345.6789), Money(1.0000)), 3211);
  CheckConstCurrency('(Currency(-12345.6789) mod 3)+Currency(1.0000)',
    (Currency(-12345.6789) mod 3)+Currency(1.0000), 3211);
  CheckCurrency('(A mod 3)*(-3), -100000000.0007, -1.0000',
    F60(-100000000.0007, -1.0000), F60(Money(-100000000.0007), Money(-1.0000)), 30021);
  CheckConstCurrency('(Currency(-100000000.0007) mod 3)*(-3)',
    (Currency(-100000000.0007) mod 3)*(-3), 30021);
  CheckCurrency('(A mod 3) div 3, 12345.6789, 0.7000',
    F61(12345.6789, 0.7000), F61(Money(12345.6789), Money(0.7000)), 0);
  CheckConstCurrency('(Currency(12345.6789) mod 3) div 3',
    (Currency(12345.6789) mod 3) div 3, 0);
  Check('Ord((A mod 3)>0), 65536.0000, 0.7000',
    F62(65536.0000, 0.7000), F62(Money(65536.0000), Money(0.7000)), 1);
  CheckConst('Ord((Currency(65536.0000) mod 3)>0)',
    Ord((Currency(65536.0000) mod 3)>0), 1);
  Check('Ord((A mod 3)*2>100.0000), 255.0000, 2.0000',
    F63(255.0000, 2.0000), F63(Money(255.0000), Money(2.0000)), 0);
  CheckConst('Ord((Currency(255.0000) mod 3)*2>100.0000)',
    Ord((Currency(255.0000) mod 3)*2>100.0000), 0);
  Check('Ord((A mod 3)*2<-100.0000), 0.0001, -0.0003',
    F64(0.0001, -0.0003), F64(Money(0.0001), Money(-0.0003)), 0);
  CheckConst('Ord((Currency(0.0001) mod 3)*2<-100.0000)',
    Ord((Currency(0.0001) mod 3)*2<-100.0000), 0);
end;

{$endif}
function F65(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A div B)) end;
function F66(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(LongWord(A div B))+1 end;
function F67(A: TBelow; B: LongInt): Int64; inline; begin Result := (A div B)+B end;
function F68(A: TBelow; B: LongInt): Int64; inline; begin Result := (A div B)*(-3) end;
function F69(A: TBelow; B: Int64): Int64; inline; begin Result := (A div B) div 3 end;
function F70(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A div B)>0) end;
function F71(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A div B)*2>100) end;
function F72(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A div B)*2<-3000000000) end;
function F73(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A div 1)) end;
function F74(A: TBelow; B: LongInt): Int64; inline; begin Result := Int64(LongWord(A div 1))+1 end;
function F75(A: TBelow; B: LongInt): Int64; inline; begin Result := (A div 1)+B end;
function F76(A: TBelow; B: Int64): Int64; inline; begin Result := (A div 1)*(-3) end;
function F77(A: TBelow; B: Int64): Int64; inline; begin Result := (A div 1) div 3 end;
function F78(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A div 1)>0) end;
function F79(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A div 1)*2>100) end;
function F80(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A div 1)*2<-3000000000) end;
function F81(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A div -1)) end;
function F82(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(LongWord(A div -1))+1 end;
function F83(A: TBelow; B: LongInt): Int64; inline; begin Result := (A div -1)+B end;
function F84(A: TBelow; B: TBelow): Int64; inline; begin Result := (A div -1)*(-3) end;
function F85(A: TBelow; B: LongInt): Int64; inline; begin Result := (A div -1) div 3 end;
function F86(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A div -1)>0) end;
function F87(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A div -1)*2>100) end;
function F88(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A div -1)*2<-3000000000) end;
function F89(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(SmallInt(A div 3)) end;
function F90(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(LongWord(A div 3))+1 end;
function F91(A: TBelow; B: Int64): Int64; inline; begin Result := (A div 3)+B end;
function F92(A: TBelow; B: TBelow): Int64; inline; begin Result := (A div 3)*(-3) end;
function F93(A: TBelow; B: Int64): Int64; inline; begin Result := (A div 3) div 3 end;
function F94(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A div 3)>0) end;
function F95(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A div 3)*2>100) end;
function F96(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A div 3)*2<-3000000000) end;
function F97(A: TBelow; B: LongInt): Int64; inline; begin Result := Int64(SmallInt(A mod B)) end;
function F98(A: TBelow; B: LongInt): Int64; inline; begin Result := Int64(LongWord(A mod B))+1 end;
function F99(A: TBelow; B: LongInt): Int64; inline; begin Result := (A mod B)+B end;
function F100(A: TBelow; B: LongInt): Int64; inline; begin Result := (A mod B)*(-3) end;
function F101(A: TBelow; B: Int64): Int64; inline; begin Result := (A mod B) div 3 end;
function F102(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A mod B)>0) end;
function F103(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A mod B)*2>100) end;
function F104(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A mod B)*2<-3000000000) end;
function F105(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(SmallInt(A mod 1)) end;
function F106(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(LongWord(A mod 1))+1 end;
function F107(A: TBelow; B: LongInt): Int64; inline; begin Result := (A mod 1)+B end;
function F108(A: TBelow; B: TBelow): Int64; inline; begin Result := (A mod 1)*(-3) end;
function F109(A: TBelow; B: Int64): Int64; inline; begin Result := (A mod 1) div 3 end;
function F110(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A mod 1)>0) end;
function F111(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A mod 1)*2>100) end;
function F112(A: TBelow; B: TBelow): Int64; inline; begin Result := Ord((A mod 1)*2<-3000000000) end;
function F113(A: TBelow; B: LongInt): Int64; inline; begin Result := Int64(SmallInt(A mod -1)) end;
function F114(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(LongWord(A mod -1))+1 end;
function F115(A: TBelow; B: TBelow): Int64; inline; begin Result := (A mod -1)+B end;
function F116(A: TBelow; B: TBelow): Int64; inline; begin Result := (A mod -1)*(-3) end;
function F117(A: TBelow; B: TBelow): Int64; inline; begin Result := (A mod -1) div 3 end;
function F118(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A mod -1)>0) end;
function F119(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A mod -1)*2>100) end;
function F120(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A mod -1)*2<-3000000000) end;
function F121(A: TBelow; B: TBelow): Int64; inline; begin Result := Int64(SmallInt(A mod 3)) end;
function F122(A: TBelow; B: Int64): Int64; inline; begin Result := Int64(LongWord(A mod 3))+1 end;
function F123(A: TBelow; B: TBelow): Int64; inline; begin Result := (A mod 3)+B end;
function F124(A: TBelow; B: LongInt): Int64; inline; begin Result := (A mod 3)*(-3) end;
function F125(A: TBelow; B: LongInt): Int64; inline; begin Result := (A mod 3) div 3 end;
function F126(A: TBelow; B: Int64): Int64; inline; begin Result := Ord((A mod 3)>0) end;
function F127(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A mod 3)*2>100) end;
function F128(A: TBelow; B: LongInt): Int64; inline; begin Result := Ord((A mod 3)*2<-3000000000) end;
function F129(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A div B)) end;
function F130(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(LongWord(A div B))+1 end;
function F131(A: TPositive; B: Int64): Int64; inline; begin Result := (A div B)+B end;
function F132(A: TPositive; B: Int64): Int64; inline; begin Result := (A div B)*(-3) end;
function F133(A: TPositive; B: TPositive): Int64; inline; begin Result := (A div B) div 3 end;
function F134(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A div B)>0) end;
function F135(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A div B)*2>5000000000) end;
function F136(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A div B)*2<1) end;
function F137(A: TPositive; B: TPositive): Int64; inline; begin Result := Int64(SmallInt(A div 1)) end;
function F138(A: TPositive; B: LongInt): Int64; inline; begin Result := Int64(LongWord(A div 1))+1 end;
function F139(A: TPositive; B: LongInt): Int64; inline; begin Result := (A div 1)+B end;
function F140(A: TPositive; B: LongInt): Int64; inline; begin Result := (A div 1)*(-3) end;
function F141(A: TPositive; B: TPositive): Int64; inline; begin Result := (A div 1) div 3 end;
function F142(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A div 1)>0) end;
function F143(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A div 1)*2>5000000000) end;
function F144(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A div 1)*2<1) end;
function F145(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A div -1)) end;
function F146(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(LongWord(A div -1))+1 end;
function F147(A: TPositive; B: LongInt): Int64; inline; begin Result := (A div -1)+B end;
function F148(A: TPositive; B: LongInt): Int64; inline; begin Result := (A div -1)*(-3) end;
function F149(A: TPositive; B: Int64): Int64; inline; begin Result := (A div -1) div 3 end;
function F150(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A div -1)>0) end;
function F151(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A div -1)*2>5000000000) end;
function F152(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A div -1)*2<1) end;
function F153(A: TPositive; B: LongInt): Int64; inline; begin Result := Int64(SmallInt(A div 3)) end;
function F154(A: TPositive; B: TPositive): Int64; inline; begin Result := Int64(LongWord(A div 3))+1 end;
function F155(A: TPositive; B: LongInt): Int64; inline; begin Result := (A div 3)+B end;
function F156(A: TPositive; B: TPositive): Int64; inline; begin Result := (A div 3)*(-3) end;
function F157(A: TPositive; B: Int64): Int64; inline; begin Result := (A div 3) div 3 end;
function F158(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A div 3)>0) end;
function F159(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A div 3)*2>5000000000) end;
function F160(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A div 3)*2<1) end;
function F161(A: TPositive; B: TPositive): Int64; inline; begin Result := Int64(SmallInt(A mod B)) end;
function F162(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(LongWord(A mod B))+1 end;
function F163(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod B)+B end;
function F164(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod B)*(-3) end;
function F165(A: TPositive; B: Int64): Int64; inline; begin Result := (A mod B) div 3 end;
function F166(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A mod B)>0) end;
function F167(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A mod B)*2>5000000000) end;
function F168(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A mod B)*2<1) end;
function F169(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A mod 1)) end;
function F170(A: TPositive; B: LongInt): Int64; inline; begin Result := Int64(LongWord(A mod 1))+1 end;
function F171(A: TPositive; B: TPositive): Int64; inline; begin Result := (A mod 1)+B end;
function F172(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod 1)*(-3) end;
function F173(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod 1) div 3 end;
function F174(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A mod 1)>0) end;
function F175(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A mod 1)*2>5000000000) end;
function F176(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A mod 1)*2<1) end;
function F177(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(SmallInt(A mod -1)) end;
function F178(A: TPositive; B: LongInt): Int64; inline; begin Result := Int64(LongWord(A mod -1))+1 end;
function F179(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod -1)+B end;
function F180(A: TPositive; B: Int64): Int64; inline; begin Result := (A mod -1)*(-3) end;
function F181(A: TPositive; B: LongInt): Int64; inline; begin Result := (A mod -1) div 3 end;
function F182(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A mod -1)>0) end;
function F183(A: TPositive; B: TPositive): Int64; inline; begin Result := Ord((A mod -1)*2>5000000000) end;
function F184(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A mod -1)*2<1) end;
function F185(A: TPositive; B: LongInt): Int64; inline; begin Result := Int64(SmallInt(A mod 3)) end;
function F186(A: TPositive; B: Int64): Int64; inline; begin Result := Int64(LongWord(A mod 3))+1 end;
function F187(A: TPositive; B: TPositive): Int64; inline; begin Result := (A mod 3)+B end;
function F188(A: TPositive; B: Int64): Int64; inline; begin Result := (A mod 3)*(-3) end;
function F189(A: TPositive; B: Int64): Int64; inline; begin Result := (A mod 3) div 3 end;
function F190(A: TPositive; B: LongInt): Int64; inline; begin Result := Ord((A mod 3)>0) end;
function F191(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A mod 3)*2>5000000000) end;
function F192(A: TPositive; B: Int64): Int64; inline; begin Result := Ord((A mod 3)*2<1) end;

procedure Numbers1;
begin
  Check('Int64(SmallInt(A div B)), -10, -2',
    F65(-10, -2), F65(Number(-10), Number(-2)), 5);
  Check('Int64(LongWord(A div B))+1, -256, 1000000007',
    F66(-256, 1000000007), F66(Number(-256), Number(1000000007)), 1);
  Check('(A div B)+B, -65536, 1000000007',
    F67(-65536, 1000000007), F67(Number(-65536), Number(1000000007)), 1000000007);
  Check('(A div B)*(-3), 99, -65536',
    F68(99, -65536), F68(Number(99), Number(-65536)), 0);
  Check('(A div B) div 3, -65536, 2',
    F69(-65536, 2), F69(Number(-65536), Number(2)), -10922);
  Check('Ord((A div B)>0), -50, -1',
    F70(-50, -1), F70(Number(-50), Number(-1)), 1);
  Check('Ord((A div B)*2>100), -2147483649, -1',
    F71(-2147483649, -1), F71(Number(-2147483649), Number(-1)), 1);
  Check('Ord((A div B)*2<-3000000000), -2147483649, 1',
    F72(-2147483649, 1), F72(Number(-2147483649), Number(1)), 1);
  Check('Int64(SmallInt(A div 1)), -3000000000, 10000',
    F73(-3000000000, 10000), F73(Number(-3000000000), Number(10000)), -24064);
  Check('Int64(LongWord(A div 1))+1, 7, 1000000007',
    F74(7, 1000000007), F74(Number(7), Number(1000000007)), 8);
  Check('(A div 1)+B, -255, 100',
    F75(-255, 100), F75(Number(-255), Number(100)), -155);
  Check('(A div 1)*(-3), -65536, 1',
    F76(-65536, 1), F76(Number(-65536), Number(1)), 196608);
  Check('(A div 1) div 3, 7, 2',
    F77(7, 2), F77(Number(7), Number(2)), 2);
  Check('Ord((A div 1)>0), 50, -1',
    F78(50, -1), F78(Number(50), Number(-1)), 1);
  Check('Ord((A div 1)*2>100), 100, -65536',
    F79(100, -65536), F79(Number(100), Number(-65536)), 1);
  Check('Ord((A div 1)*2<-3000000000), -2147483648, -7',
    F80(-2147483648, -7), F80(Number(-2147483648), Number(-7)), 1);
  Check('Int64(SmallInt(A div -1)), -65536, -65536',
    F81(-65536, -65536), F81(Number(-65536), Number(-65536)), 0);
  Check('Int64(LongWord(A div -1))+1, 99, 2',
    F82(99, 2), F82(Number(99), Number(2)), 4294967198);
  Check('(A div -1)+B, 99, 1',
    F83(99, 1), F83(Number(99), Number(1)), -98);
  Check('(A div -1)*(-3), -10, -1',
    F84(-10, -1), F84(Number(-10), Number(-1)), -30);
  Check('(A div -1) div 3, 0, -1',
    F85(0, -1), F85(Number(0), Number(-1)), 0);
  Check('Ord((A div -1)>0), -2999999999, 100',
    F86(-2999999999, 100), F86(Number(-2999999999), Number(100)), 1);
  Check('Ord((A div -1)*2>100), -65536, 3',
    F87(-65536, 3), F87(Number(-65536), Number(3)), 1);
  Check('Ord((A div -1)*2<-3000000000), -256, 100',
    F88(-256, 100), F88(Number(-256), Number(100)), 0);
  Check('Int64(SmallInt(A div 3)), -2999999999, -1',
    F89(-2999999999, -1), F89(Number(-2999999999), Number(-1)), 13825);
  Check('Int64(LongWord(A div 3))+1, -10, -1',
    F90(-10, -1), F90(Number(-10), Number(-1)), 4294967294);
  Check('(A div 3)+B, -10, -1',
    F91(-10, -1), F91(Number(-10), Number(-1)), -4);
  Check('(A div 3)*(-3), -2147483649, -1',
    F92(-2147483649, -1), F92(Number(-2147483649), Number(-1)), 2147483649);
  Check('(A div 3) div 3, -256, -65536',
    F93(-256, -65536), F93(Number(-256), Number(-65536)), -28);
  Check('Ord((A div 3)>0), 100, -2',
    F94(100, -2), F94(Number(100), Number(-2)), 1);
  Check('Ord((A div 3)*2>100), -1, 100',
    F95(-1, 100), F95(Number(-1), Number(100)), 0);
  Check('Ord((A div 3)*2<-3000000000), 50, 3',
    F96(50, 3), F96(Number(50), Number(3)), 0);
  Check('Int64(SmallInt(A mod B)), 100, 3',
    F97(100, 3), F97(Number(100), Number(3)), 1);
  Check('Int64(LongWord(A mod B))+1, 100, -2',
    F98(100, -2), F98(Number(100), Number(-2)), 1);
  Check('(A mod B)+B, 1, 1000000007',
    F99(1, 1000000007), F99(Number(1), Number(1000000007)), 1000000008);
  Check('(A mod B)*(-3), -50, -7',
    F100(-50, -7), F100(Number(-50), Number(-7)), 3);
  Check('(A mod B) div 3, -256, 1000000007',
    F101(-256, 1000000007), F101(Number(-256), Number(1000000007)), -85);
  Check('Ord((A mod B)>0), 99, 2',
    F102(99, 2), F102(Number(99), Number(2)), 1);
  Check('Ord((A mod B)*2>100), 100, 10000',
    F103(100, 10000), F103(Number(100), Number(10000)), 1);
  Check('Ord((A mod B)*2<-3000000000), 50, 3',
    F104(50, 3), F104(Number(50), Number(3)), 0);
  Check('Int64(SmallInt(A mod 1)), -3000000000, 3',
    F105(-3000000000, 3), F105(Number(-3000000000), Number(3)), 0);
  Check('Int64(LongWord(A mod 1))+1, -10, 3',
    F106(-10, 3), F106(Number(-10), Number(3)), 1);
  Check('(A mod 1)+B, -65536, 100',
    F107(-65536, 100), F107(Number(-65536), Number(100)), 100);
  Check('(A mod 1)*(-3), -2147483648, -7',
    F108(-2147483648, -7), F108(Number(-2147483648), Number(-7)), 0);
  Check('(A mod 1) div 3, 1, -65536',
    F109(1, -65536), F109(Number(1), Number(-65536)), 0);
  Check('Ord((A mod 1)>0), 7, -2',
    F110(7, -2), F110(Number(7), Number(-2)), 0);
  Check('Ord((A mod 1)*2>100), 50, 2',
    F111(50, 2), F111(Number(50), Number(2)), 0);
  Check('Ord((A mod 1)*2<-3000000000), -2147483648, -1',
    F112(-2147483648, -1), F112(Number(-2147483648), Number(-1)), 0);
  Check('Int64(SmallInt(A mod -1)), -50, -2',
    F113(-50, -2), F113(Number(-50), Number(-2)), 0);
  Check('Int64(LongWord(A mod -1))+1, 7, -1',
    F114(7, -1), F114(Number(7), Number(-1)), 1);
end;

procedure Numbers2;
begin
  Check('(A mod -1)+B, -255, 100',
    F115(-255, 100), F115(Number(-255), Number(100)), 100);
  Check('(A mod -1)*(-3), -65536, 3',
    F116(-65536, 3), F116(Number(-65536), Number(3)), 0);
  Check('(A mod -1) div 3, -3000000000, -1',
    F117(-3000000000, -1), F117(Number(-3000000000), Number(-1)), 0);
  Check('Ord((A mod -1)>0), -3000000000, -1',
    F118(-3000000000, -1), F118(Number(-3000000000), Number(-1)), 0);
  Check('Ord((A mod -1)*2>100), 99, -2',
    F119(99, -2), F119(Number(99), Number(-2)), 0);
  Check('Ord((A mod -1)*2<-3000000000), 50, 1',
    F120(50, 1), F120(Number(50), Number(1)), 0);
  Check('Int64(SmallInt(A mod 3)), -2147483648, -7',
    F121(-2147483648, -7), F121(Number(-2147483648), Number(-7)), -2);
  Check('Int64(LongWord(A mod 3))+1, -10, -65536',
    F122(-10, -65536), F122(Number(-10), Number(-65536)), 4294967296);
  Check('(A mod 3)+B, -2999999999, 3',
    F123(-2999999999, 3), F123(Number(-2999999999), Number(3)), 1);
  Check('(A mod 3)*(-3), -3000000000, -7',
    F124(-3000000000, -7), F124(Number(-3000000000), Number(-7)), 0);
  Check('(A mod 3) div 3, -1, 1000000007',
    F125(-1, 1000000007), F125(Number(-1), Number(1000000007)), 0);
  Check('Ord((A mod 3)>0), 1, 3',
    F126(1, 3), F126(Number(1), Number(3)), 1);
  Check('Ord((A mod 3)*2>100), -256, -2',
    F127(-256, -2), F127(Number(-256), Number(-2)), 0);
  Check('Ord((A mod 3)*2<-3000000000), -65536, 3',
    F128(-65536, 3), F128(Number(-65536), Number(3)), 0);
  Check('Int64(SmallInt(A div B)), 100, 1000000007',
    F129(100, 1000000007), F129(Number(100), Number(1000000007)), 0);
  Check('Int64(LongWord(A div B))+1, 5000000000, 2',
    F130(5000000000, 2), F130(Number(5000000000), Number(2)), 2500000001);
  Check('(A div B)+B, 4999999999, 2',
    F131(4999999999, 2), F131(Number(4999999999), Number(2)), 2500000001);
  Check('(A div B)*(-3), 7, -1',
    F132(7, -1), F132(Number(7), Number(-1)), 21);
  Check('(A div B) div 3, 100, 2',
    F133(100, 2), F133(Number(100), Number(2)), 16);
  Check('Ord((A div B)>0), 2147483648, 2',
    F134(2147483648, 2), F134(Number(2147483648), Number(2)), 1);
  Check('Ord((A div B)*2>5000000000), 5000000000, 1',
    F135(5000000000, 1), F135(Number(5000000000), Number(1)), 1);
  Check('Ord((A div B)*2<1), 50, -7',
    F136(50, -7), F136(Number(50), Number(-7)), 1);
  Check('Int64(SmallInt(A div 1)), 2147483648, 10000',
    F137(2147483648, 10000), F137(Number(2147483648), Number(10000)), 0);
  Check('Int64(LongWord(A div 1))+1, 5000000000, -7',
    F138(5000000000, -7), F138(Number(5000000000), Number(-7)), 705032705);
  Check('(A div 1)+B, 2, 2',
    F139(2, 2), F139(Number(2), Number(2)), 4);
  Check('(A div 1)*(-3), 1, 3',
    F140(1, 3), F140(Number(1), Number(3)), -3);
  Check('(A div 1) div 3, 50, 1',
    F141(50, 1), F141(Number(50), Number(1)), 16);
  Check('Ord((A div 1)>0), 100, -7',
    F142(100, -7), F142(Number(100), Number(-7)), 1);
  Check('Ord((A div 1)*2>5000000000), 4294967296, 2',
    F143(4294967296, 2), F143(Number(4294967296), Number(2)), 1);
  Check('Ord((A div 1)*2<1), 2, 3',
    F144(2, 3), F144(Number(2), Number(3)), 0);
  Check('Int64(SmallInt(A div -1)), 2147483648, 1',
    F145(2147483648, 1), F145(Number(2147483648), Number(1)), 0);
  Check('Int64(LongWord(A div -1))+1, 2147483648, -2',
    F146(2147483648, -2), F146(Number(2147483648), Number(-2)), 2147483649);
  Check('(A div -1)+B, 100, 3',
    F147(100, 3), F147(Number(100), Number(3)), -97);
  Check('(A div -1)*(-3), 4999999999, 100',
    F148(4999999999, 100), F148(Number(4999999999), Number(100)), 14999999997);
  Check('(A div -1) div 3, 100, 2',
    F149(100, 2), F149(Number(100), Number(2)), -33);
  Check('Ord((A div -1)>0), 50, 10000',
    F150(50, 10000), F150(Number(50), Number(10000)), 0);
  Check('Ord((A div -1)*2>5000000000), 2, 100',
    F151(2, 100), F151(Number(2), Number(100)), 0);
  Check('Ord((A div -1)*2<1), 4999999999, 3',
    F152(4999999999, 3), F152(Number(4999999999), Number(3)), 1);
  Check('Int64(SmallInt(A div 3)), 4999999999, -7',
    F153(4999999999, -7), F153(Number(4999999999), Number(-7)), 20650);
  Check('Int64(LongWord(A div 3))+1, 2, 2',
    F154(2, 2), F154(Number(2), Number(2)), 1);
  Check('(A div 3)+B, 5000000000, 100',
    F155(5000000000, 100), F155(Number(5000000000), Number(100)), 1666666766);
  Check('(A div 3)*(-3), 4999999999, 10000',
    F156(4999999999, 10000), F156(Number(4999999999), Number(10000)), -4999999998);
  Check('(A div 3) div 3, 2147483648, 2',
    F157(2147483648, 2), F157(Number(2147483648), Number(2)), 238609294);
  Check('Ord((A div 3)>0), 7, 1000000007',
    F158(7, 1000000007), F158(Number(7), Number(1000000007)), 1);
  Check('Ord((A div 3)*2>5000000000), 2, 1000000007',
    F159(2, 1000000007), F159(Number(2), Number(1000000007)), 0);
  Check('Ord((A div 3)*2<1), 2, -65536',
    F160(2, -65536), F160(Number(2), Number(-65536)), 1);
  Check('Int64(SmallInt(A mod B)), 7, 3',
    F161(7, 3), F161(Number(7), Number(3)), 1);
  Check('Int64(LongWord(A mod B))+1, 4294967296, 100',
    F162(4294967296, 100), F162(Number(4294967296), Number(100)), 97);
  Check('(A mod B)+B, 5000000000, -65536',
    F163(5000000000, -65536), F163(Number(5000000000), Number(-65536)), -3584);
  Check('(A mod B)*(-3), 50, -2',
    F164(50, -2), F164(Number(50), Number(-2)), 0);
end;

procedure Numbers3;
begin
  Check('(A mod B) div 3, 7, -65536',
    F165(7, -65536), F165(Number(7), Number(-65536)), 2);
  Check('Ord((A mod B)>0), 4999999999, 1000000007',
    F166(4999999999, 1000000007), F166(Number(4999999999), Number(1000000007)), 1);
  Check('Ord((A mod B)*2>5000000000), 1, 1',
    F167(1, 1), F167(Number(1), Number(1)), 0);
  Check('Ord((A mod B)*2<1), 100, 100',
    F168(100, 100), F168(Number(100), Number(100)), 1);
  Check('Int64(SmallInt(A mod 1)), 50, -7',
    F169(50, -7), F169(Number(50), Number(-7)), 0);
  Check('Int64(LongWord(A mod 1))+1, 2147483648, 1000000007',
    F170(2147483648, 1000000007), F170(Number(2147483648), Number(1000000007)), 1);
  Check('(A mod 1)+B, 1, 10000',
    F171(1, 10000), F171(Number(1), Number(10000)), 10000);
  Check('(A mod 1)*(-3), 7, -65536',
    F172(7, -65536), F172(Number(7), Number(-65536)), 0);
  Check('(A mod 1) div 3, 1, -7',
    F173(1, -7), F173(Number(1), Number(-7)), 0);
  Check('Ord((A mod 1)>0), 5000000000, 100',
    F174(5000000000, 100), F174(Number(5000000000), Number(100)), 0);
  Check('Ord((A mod 1)*2>5000000000), 50, 1',
    F175(50, 1), F175(Number(50), Number(1)), 0);
  Check('Ord((A mod 1)*2<1), 100, 1',
    F176(100, 1), F176(Number(100), Number(1)), 1);
  Check('Int64(SmallInt(A mod -1)), 4294967296, 1000000007',
    F177(4294967296, 1000000007), F177(Number(4294967296), Number(1000000007)), 0);
  Check('Int64(LongWord(A mod -1))+1, 4999999999, 100',
    F178(4999999999, 100), F178(Number(4999999999), Number(100)), 1);
  Check('(A mod -1)+B, 2, 2',
    F179(2, 2), F179(Number(2), Number(2)), 2);
  Check('(A mod -1)*(-3), 1, 100',
    F180(1, 100), F180(Number(1), Number(100)), 0);
  Check('(A mod -1) div 3, 2147483648, -7',
    F181(2147483648, -7), F181(Number(2147483648), Number(-7)), 0);
  Check('Ord((A mod -1)>0), 1, 10000',
    F182(1, 10000), F182(Number(1), Number(10000)), 0);
  Check('Ord((A mod -1)*2>5000000000), 50, 2',
    F183(50, 2), F183(Number(50), Number(2)), 0);
  Check('Ord((A mod -1)*2<1), 4999999999, -2',
    F184(4999999999, -2), F184(Number(4999999999), Number(-2)), 1);
  Check('Int64(SmallInt(A mod 3)), 2, 3',
    F185(2, 3), F185(Number(2), Number(3)), 2);
  Check('Int64(LongWord(A mod 3))+1, 100, -65536',
    F186(100, -65536), F186(Number(100), Number(-65536)), 2);
  Check('(A mod 3)+B, 4999999999, 3',
    F187(4999999999, 3), F187(Number(4999999999), Number(3)), 4);
  Check('(A mod 3)*(-3), 2, -1',
    F188(2, -1), F188(Number(2), Number(-1)), -6);
  Check('(A mod 3) div 3, 2, -65536',
    F189(2, -65536), F189(Number(2), Number(-65536)), 0);
  Check('Ord((A mod 3)>0), 5000000000, 10000',
    F190(5000000000, 10000), F190(Number(5000000000), Number(10000)), 1);
  Check('Ord((A mod 3)*2>5000000000), 1, -7',
    F191(1, -7), F191(Number(1), Number(-7)), 0);
  Check('Ord((A mod 3)*2<1), 50, 10000',
    F192(50, 10000), F192(Number(50), Number(10000)), 0);
end;

begin
  Zero := ParamCount;
{$ifdef FPC_CURRENCY_IS_INT64}
  Amounts1;
  Amounts2;
  Amounts3;
{$endif}
  Numbers1;
  Numbers2;
  Numbers3;
  if Wrong > 0 then
  begin
    WriteLn(Wrong, ' of ', Count, ' uses are wrong');
    Halt(1);
  end;
  WriteLn('quotuse ok, ', Count, ' uses');
end.
