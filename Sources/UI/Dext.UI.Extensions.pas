{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S86 — AddDextUI DI registration. Memory always; VCL when DEXT_UI_VCL.    }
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
  Dext.UI.Renderer.Fmx,
  Dext.UI.Renderer.Skia,
  Dext.UI.Renderer.Web
{$IFDEF DEXT_UI_VCL}
  , Dext.UI.Renderer.Vcl
{$ENDIF}
  ;

type
  /// <summary>Fluent options for <c>AddDextUI</c>.</summary>
  TDextUiOptions = record
    Backend: TDextUiBackend;
    /// <summary>Default backend: VCL when DEXT_UI_VCL is defined, else memory.</summary>
    class function Default: TDextUiOptions; static;
    function UseMemory: TDextUiOptions;
    function UseVcl: TDextUiOptions;
    function UseFmx: TDextUiOptions;
    function UseSkia: TDextUiOptions;
    function UseWeb: TDextUiOptions;
  end;

  /// <summary>Service collection helpers for the multi-renderer UI DSL.</summary>
  TDextUiServiceExtensions = class
  public
    class function AddDextUI(const AServices: IServiceCollection;
      const AOptions: TDextUiOptions): IServiceCollection; overload; static;
    class function AddDextUI(const AServices: IServiceCollection;
      ABackend: TDextUiBackend = ubMemory): IServiceCollection; overload; static;
  end;

implementation

{ TDextUiOptions }

class function TDextUiOptions.Default: TDextUiOptions;
begin
{$IFDEF DEXT_UI_VCL}
  Result.Backend := ubVcl;
{$ELSE}
  Result.Backend := ubMemory;
{$ENDIF}
end;

function TDextUiOptions.UseMemory: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubMemory;
end;

function TDextUiOptions.UseVcl: TDextUiOptions;
begin
{$IFNDEF DEXT_UI_VCL}
  raise ENotSupportedException.Create(
    'UseVcl requires DEXT_UI_VCL (Dext.UI.Core package defines it; FMX/Skia are separate)');
{$ENDIF}
  Result := Self;
  Result.Backend := ubVcl;
end;

function TDextUiOptions.UseFmx: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubFmx;
end;

function TDextUiOptions.UseSkia: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubSkia;
end;

function TDextUiOptions.UseWeb: TDextUiOptions;
begin
  Result := Self;
  Result.Backend := ubWeb;
end;

{ TDextUiServiceExtensions }

class function TDextUiServiceExtensions.AddDextUI(const AServices: IServiceCollection;
  const AOptions: TDextUiOptions): IServiceCollection;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');

  case AOptions.Backend of
    ubMemory:
      AServices.AddSingleton(
        TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
        TMemoryUiRenderer);
    ubVcl:
      begin
{$IFDEF DEXT_UI_VCL}
        AServices.AddSingleton(
          TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
          TVclUiRenderer);
{$ELSE}
        raise ENotSupportedException.Create(
          'ubVcl requires DEXT_UI_VCL — link Dext.UI.Core (VCL) or UseMemory');
{$ENDIF}
      end;
    ubFmx:
      AServices.AddSingleton(
        TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
        TFmxUiRenderer);
    ubSkia:
      AServices.AddSingleton(
        TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
        TSkiaUiRenderer);
    ubWeb:
      AServices.AddSingleton(
        TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
        TWebUiRenderer);
  else
    AServices.AddSingleton(
      TServiceType.FromInterface(TypeInfo(IDextUiRenderer)),
      TMemoryUiRenderer);
  end;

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
