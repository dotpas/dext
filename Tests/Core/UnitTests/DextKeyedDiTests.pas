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
  Dext.DI.Attributes,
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

  TKeyedConsumer = class
  private
    FProbe: IKeyedProbe;
  public
    constructor Create([FromKeyedServices('primary')] const AProbe: IKeyedProbe);
    property Probe: IKeyedProbe read FProbe;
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
    [Test]
    procedure KeyedScoped_SharesWithinScope_IsolatesAcrossScopes;
    [Test]
    procedure FromKeyedServices_InjectsConstructorParam;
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

{ TKeyedConsumer }

constructor TKeyedConsumer.Create(const AProbe: IKeyedProbe);
begin
  inherited Create;
  FProbe := AProbe;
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

procedure TDextKeyedDiTests.KeyedScoped_SharesWithinScope_IsolatesAcrossScopes;
var
  Services: TDextServices;
  Root: IServiceProvider;
  ScopeA, ScopeB: IServiceScope;
  A1, A2, B1: IKeyedProbe;
begin
  Services := TDextServices.New;
  Services.Collection.AddKeyedScoped(
    TServiceType.FromInterface(TypeInfo(IKeyedProbe)), 'tenant', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TKeyedProbe.Create('tenant');
    end);
  Root := Services.BuildServiceProvider;
  ScopeA := Root.CreateScope;
  ScopeB := Root.CreateScope;
  A1 := TDextServices.GetRequiredKeyedService<IKeyedProbe>(ScopeA.ServiceProvider, 'tenant');
  A2 := TDextServices.GetRequiredKeyedService<IKeyedProbe>(ScopeA.ServiceProvider, 'tenant');
  B1 := TDextServices.GetRequiredKeyedService<IKeyedProbe>(ScopeB.ServiceProvider, 'tenant');
  Dext.Assertions.Should(A1.Name).Be('tenant');
  Dext.Assertions.Should(NativeInt(Pointer(A1)) = NativeInt(Pointer(A2))).BeTrue;
  Dext.Assertions.Should(NativeInt(Pointer(A1)) = NativeInt(Pointer(B1))).BeFalse;
end;

procedure TDextKeyedDiTests.FromKeyedServices_InjectsConstructorParam;
var
  Services: TDextServices;
  Provider: IServiceProvider;
  Consumer: TKeyedConsumer;
begin
  Services := TDextServices.New;
  Services.Collection.AddKeyedSingleton(
    TServiceType.FromInterface(TypeInfo(IKeyedProbe)), 'primary', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TKeyedProbe.Create('primary');
    end);
  Services.Collection.AddTransient(TServiceType.FromClass(TKeyedConsumer), TKeyedConsumer, nil);
  Provider := Services.BuildServiceProvider;
  Consumer := TKeyedConsumer(Provider.GetRequiredService(TServiceType.FromClass(TKeyedConsumer)));
  try
    Dext.Assertions.Should(Consumer.Probe.Name).Be('primary');
  finally
    Consumer.Free;
  end;
end;

end.
