unit Dext.Testing.SmartGuid.Tests;

// Should must accept a Prop<TGUID> or Prop<TUUID> Smart Property directly.
// Without its own overload, the call is ambiguous (E2251), because Prop<T>
// converts implicitly to TGUID, Variant and IExpression.

interface

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Core.SmartTypes,
  Dext.Types.UUID;

type
  TSmartIdentity = class
  private
    FId: Prop<TGUID>;
    FToken: Prop<TUUID>;
  public
    property Id: Prop<TGUID> read FId write FId;
    property Token: Prop<TUUID> read FToken write FToken;
  end;

  [TestFixture]
  TSmartGuidAssertionTests = class
  public
    [Test]
    procedure Should_Accepts_Prop_TGUID;
    [Test]
    procedure Should_Prop_TGUID_Fails_With_Different_Guid;
    [Test]
    procedure Should_Prop_TGUID_Detects_Empty;
    [Test]
    procedure Should_Accepts_Prop_TUUID;
  end;

implementation

procedure TSmartGuidAssertionTests.Should_Accepts_Prop_TGUID;
var
  A, B: TSmartIdentity;
begin
  A := TSmartIdentity.Create;
  B := TSmartIdentity.Create;
  try
    A.Id := TGUID.NewGuid;
    B.Id := TGUID.NewGuid;
    Should(A.Id).NotBeEmpty;
    Should(B.Id).NotBe(A.Id);
    Should(A.Id).Be(A.Id.Value);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TSmartGuidAssertionTests.Should_Prop_TGUID_Fails_With_Different_Guid;
var
  A: TSmartIdentity;
  Other: TGUID;
begin
  A := TSmartIdentity.Create;
  try
    A.Id := TGUID.NewGuid;
    Other := TGUID.NewGuid;
    Should(
      procedure
      begin
        Should(A.Id).Be(Other);
      end).Throw<EAssertionFailed>;
  finally
    A.Free;
  end;
end;

procedure TSmartGuidAssertionTests.Should_Prop_TGUID_Detects_Empty;
var
  A: TSmartIdentity;
begin
  A := TSmartIdentity.Create;
  try
    Should(A.Id).BeEmpty;
    Should(
      procedure
      begin
        Should(A.Id).NotBeEmpty;
      end).Throw<EAssertionFailed>;
  finally
    A.Free;
  end;
end;

procedure TSmartGuidAssertionTests.Should_Accepts_Prop_TUUID;
var
  A: TSmartIdentity;
  U: TUUID;
begin
  A := TSmartIdentity.Create;
  try
    U := TUUID.NewV7;
    A.Token := U;
    Should(A.Token).Be(U);
    Should(A.Token).NotBeEmpty;
  finally
    A.Free;
  end;
end;

end.
