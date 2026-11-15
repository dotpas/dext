{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  DI helpers that register interface services behind a [Trace] proxy.      }
{                                                                           }
{***************************************************************************}
unit Dext.Logging.Tracing.DI;

interface

uses
  System.SysUtils,
  System.TypInfo,
  System.Rtti,
  Dext.DI.Interfaces,
  Dext.Interception,
  Dext.Logging.Tracing.Interceptor,
  Dext.Logging.Tracing.Attributes,
  Dext.Core.Activator,
  Dext.Core.Reflection;

type
  /// <summary>
  ///   Registers interface services wrapped with <c>TTraceInterceptor</c>.
  /// </summary>
  TDextTracingServicesHelper = record helper for TDextServices
  public
    /// <summary>
    ///   Registers a singleton interface implementation behind a Trace proxy.
    ///   Methods with <c>[Trace]</c> (or a type-level <c>[Trace]</c>) emit spans when telemetry is active.
    /// </summary>
    function AddTracedSingleton<TService: IInterface; TImplementation: class, constructor>: TDextServices;

    /// <summary>
    ///   Registers a scoped interface implementation behind a Trace proxy.
    /// </summary>
    function AddTracedScoped<TService: IInterface; TImplementation: class, constructor>: TDextServices;

    /// <summary>
    ///   Registers a transient interface implementation behind a Trace proxy.
    /// </summary>
    function AddTracedTransient<TService: IInterface; TImplementation: class, constructor>: TDextServices;
  end;

implementation

type
  TTracedRegistration = class
  public
    class function CreateFactory<TService: IInterface; TImplementation: class>(
      ATraceAll: Boolean): TFunc<IServiceProvider, TObject>; static;
    class function TypeHasTraceAttribute(AClass: TClass): Boolean; static;
  end;

{ TTracedRegistration }

class function TTracedRegistration.TypeHasTraceAttribute(AClass: TClass): Boolean;
var
  RttiType: TRttiType;
begin
  RttiType := TReflection.Context.GetType(AClass);
  Result := (RttiType <> nil) and RttiType.HasAttribute<TraceAttribute>;
end;

class function TTracedRegistration.CreateFactory<TService; TImplementation>(
  ATraceAll: Boolean): TFunc<IServiceProvider, TObject>;
begin
  Result :=
    function(Provider: IServiceProvider): TObject
    var
      Impl: TObject;
      Target: TService;
      Proxied: TService;
      TraceAll: Boolean;
      ServiceGuid: TGUID;
    begin
      Impl := TActivator.CreateInstance(Provider, TImplementation);
      ServiceGuid := GetTypeData(TypeInfo(TService))^.Guid;
      if not Supports(Impl, ServiceGuid, Target) then
      begin
        Impl.Free;
        raise EDextDIException.CreateFmt(
          'Implementation %s does not support the traced service interface',
          [TImplementation.ClassName]);
      end;

      TraceAll := ATraceAll or TypeHasTraceAttribute(TImplementation);
      Proxied := TProxy.CreateInterfaceWithTarget<TService>(
        Target, TTraceInterceptor.Create(TraceAll));
      Result := Proxied as TObject;
    end;
end;

{ TDextTracingServicesHelper }

function TDextTracingServicesHelper.AddTracedSingleton<TService; TImplementation>: TDextServices;
begin
  Result := AddSingleton<TService, TImplementation>(
    TTracedRegistration.CreateFactory<TService, TImplementation>(False));
end;

function TDextTracingServicesHelper.AddTracedScoped<TService; TImplementation>: TDextServices;
begin
  Result := AddScoped<TService, TImplementation>(
    TTracedRegistration.CreateFactory<TService, TImplementation>(False));
end;

function TDextTracingServicesHelper.AddTracedTransient<TService; TImplementation>: TDextServices;
begin
  Result := AddTransient<TService, TImplementation>(
    TTracedRegistration.CreateFactory<TService, TImplementation>(False));
end;

end.
