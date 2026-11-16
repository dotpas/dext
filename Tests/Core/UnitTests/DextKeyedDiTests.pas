{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextKeyedDiTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.DI.Interfaces,
  Dext.DI.Core;

type
  IKeyedProbe = interface
    ['{A8A28901-8900-4B11-9C01-ABCDEF000089}']
    function Name: string;
  end;

  TKeyedProbe = class(TInterfacedObject, IKeyedProbe)
  private
    FName: string;
  public
    constructor Create(const AName: string);
    function Name: string;
  end;

  [TestFixture('Keyed DI')]
  TDextKeyedDiTests = class
  public
    [Test]
    procedure ResolvesDistinctKeyedSingletons;
    [Test]
    procedure UnkeyedDoesNotSeeKeyedRegistration;
    [Test]
    procedure EmptyKeyRaisesOnRegister;
  end;

implementation

{ TKeyedProbe }

constructor TKeyedProbe.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

function TKeyedProbe.Name: string;
begin
  Result := FName;
end;

{ TDextKeyedDiTests }

procedure TDextKeyedDiTests.ResolvesDistinctKeyedSingletons;
var
  Services: TDextServices;
  Provider: IServiceProvider;
  Big, Small, BigAgain: IKeyedProbe;
begin
  Services := TDextServices.New;
  Services.Collection.AddKeyedSingleton(
    TServiceType.FromInterface(TypeInfo(IKeyedProbe)), 'big', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TKeyedProbe.Create('big');
    end);
  Services.Collection.AddKeyedSingleton(
    TServiceType.FromInterface(TypeInfo(IKeyedProbe)), 'small', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TKeyedProbe.Create('small');
    end);
  Provider := Services.BuildServiceProvider;
  Big := TDextServices.GetRequiredKeyedService<IKeyedProbe>(Provider, 'big');
  Small := TDextServices.GetRequiredKeyedService<IKeyedProbe>(Provider, 'small');
  BigAgain := TDextServices.GetRequiredKeyedService<IKeyedProbe>(Provider, 'big');
  Dext.Assertions.Should(Big.Name).Be('big');
  Dext.Assertions.Should(Small.Name).Be('small');
  Dext.Assertions.Should(NativeInt(Pointer(Big)) = NativeInt(Pointer(BigAgain))).BeTrue;
end;

procedure TDextKeyedDiTests.UnkeyedDoesNotSeeKeyedRegistration;
var
  Services: TDextServices;
  Provider: IServiceProvider;
  Unkeyed: IKeyedProbe;
begin
  Services := TDextServices.New;
  Services.Collection.AddKeyedSingleton(
    TServiceType.FromInterface(TypeInfo(IKeyedProbe)), 'only', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TKeyedProbe.Create('only');
    end);
  Provider := Services.BuildServiceProvider;
  Unkeyed := TDextServices.GetService<IKeyedProbe>(Provider);
  Dext.Assertions.Should(Unkeyed = nil).BeTrue;
end;

procedure TDextKeyedDiTests.EmptyKeyRaisesOnRegister;
var
  Services: TDextServices;
  Raised: Boolean;
begin
  Services := TDextServices.New;
  Raised := False;
  try
    Services.Collection.AddKeyedSingleton(
      TServiceType.FromInterface(TypeInfo(IKeyedProbe)), '', TKeyedProbe, nil);
  except
    on EDextDIException do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
end;

end.
