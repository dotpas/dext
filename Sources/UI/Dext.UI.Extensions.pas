{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S86 — AddDextUI DI registration.                                         }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.UI.Renderer,
  Dext.UI.Renderer.Vcl;

type
  /// <summary>Fluent options for <c>AddDextUI</c>.</summary>
  TDextUiOptions = record
    Backend: TDextUiBackend;
    class function Default: TDextUiOptions; static;
    function UseMemory: TDextUiOptions;
    function UseVcl: TDextUiOptions;
  end;

  /// <summary>Service collection helpers for the multi-renderer UI DSL.</summary>
  TDextUiServiceExtensions = class
  public
    class function AddDextUI(const AServices: IServiceCollection;
      const AOptions: TDextUiOptions): IServiceCollection; overload; static;
    class function AddDextUI(const AServices: IServiceCollection;
      ABackend: TDextUiBackend = ubVcl): IServiceCollection; overload; static;
  end;

implementation

{ TDextUiOptions }

class function TDextUiOptions.Default: TDextUiOptions;
begin
  Result.Backend := ubVcl;
end;

function TDextUiOptions.UseMemory: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubMemory;
end;

function TDextUiOptions.UseVcl: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubVcl;
end;

{ TDextUiServiceExtensions }

class function TDextUiServiceExtensions.AddDextUI(const AServices: IServiceCollection;
  const AOptions: TDextUiOptions): IServiceCollection;
var
  Instance: TObject;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');

  case AOptions.Backend of
    ubMemory:
      Instance := TMemoryUiRenderer.Create;
    ubVcl:
      Instance := TVclUiRenderer.Create;
  else
    Instance := TMemoryUiRenderer.Create;
  end;

  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
    Instance);
  Result := AServices;
end;

class function TDextUiServiceExtensions.AddDextUI(const AServices: IServiceCollection;
  ABackend: TDextUiBackend): IServiceCollection;
var
  Options: TDextUiOptions;
begin
  Options := TDextUiOptions.Default;
  Options.Backend := ABackend;
  Result := AddDextUI(AServices, Options);
end;

end.
