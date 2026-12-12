{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextHttpSimdTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Fluent,
  Dext.Server.Http.Simd;

type
  [TestFixture('Dext.Server HTTP SIMD helpers')]
  TDextHttpSimdTests = class
  public
    [Test]
    procedure Utf8_Ascii_IsValid;
    [Test]
    procedure Utf8_Overlong_IsInvalid;
    [Test]
    procedure HeaderName_Token_IsValid;
    [Test]
    procedure HeaderName_Space_IsInvalid;
  end;

implementation

procedure TDextHttpSimdTests.Utf8_Ascii_IsValid;
begin
  Should(TDextHttpSimd.IsValidUtf8Bytes(BytesOf('hello'))).BeTrue;
end;

procedure TDextHttpSimdTests.Utf8_Overlong_IsInvalid;
var
  B: TBytes;
begin
  // C0 AF is overlong encoding of '/'
  SetLength(B, 2);
  B[0] := $C0;
  B[1] := $AF;
  Should(TDextHttpSimd.IsValidUtf8Bytes(B)).BeFalse;
end;

procedure TDextHttpSimdTests.HeaderName_Token_IsValid;
var
  B: TBytes;
begin
  B := BytesOf('Content-Type');
  Should(TDextHttpSimd.IsValidHeaderNameBytes(B, 0, Length(B))).BeTrue;
end;

procedure TDextHttpSimdTests.HeaderName_Space_IsInvalid;
var
  B: TBytes;
begin
  B := BytesOf('Bad Name');
  Should(TDextHttpSimd.IsValidHeaderNameBytes(B, 0, Length(B))).BeFalse;
end;

end.
