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
{***************************************************************************}
unit Dext.Logging.Tracing.Interceptor.Tests;

{$I Dext.inc}
{$M+}

interface

uses
  System.SysUtils,
  System.JSON,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Logging.Telemetry,
  Dext.Logging.Observability.Hub,
  Dext.Logging.Tracing.Attributes,
  Dext.Logging.Tracing.Interceptor,
  Dext.Interception;

type
  IOrderService = interface
    ['{B1E2C3D4-5F6A-4789-A012-3456789ABCDE}']
    [Trace]
    function PlaceOrder(const AId: string): string;
    function Ping: string;
    [Trace('Orders.Fail', 'APP')]
    procedure Fail;
  end;

  TOrderService = class(TInterfacedObject, IOrderService)
  public
    function PlaceOrder(const AId: string): string;
    function Ping: string;
    procedure Fail;
  end;

  [TestFixture('Dext Trace Interceptor')]
  TDextTraceInterceptorTests = class
  public
    [Test]
    procedure TracedMethod_ShouldEmitSpan;
    [Test]
    procedure UntacedMethod_ShouldNotEmitSpan;
    [Test]
    procedure TracedFailure_ShouldMarkErrorAndAttachStack;
    [Test]
    procedure InactiveTelemetry_ShouldSkipSpans;
  end;

implementation

{ TOrderService }

function TOrderService.PlaceOrder(const AId: string): string;
begin
  Result := 'ok:' + AId;
end;

function TOrderService.Ping: string;
begin
  Result := 'pong';
end;

procedure TOrderService.Fail;
begin
  raise Exception.Create('boom');
end;

{ TDextTraceInterceptorTests }

procedure TDextTraceInterceptorTests.TracedMethod_ShouldEmitSpan;
var
  Target: IOrderService;
  Proxied: IOrderService;
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Json: string;
begin
  Buffer := TInProcessTelemetryBuffer.Create(64);
  Observer := Buffer;
  Hub := Buffer;
  TDiagnosticSource.Instance.Subscribe(Observer);
  try
    Target := TOrderService.Create;
    Proxied := TProxy.CreateInterfaceWithTarget<IOrderService>(
      Target, TTraceInterceptor.Create(False));

    Should(Proxied.PlaceOrder('42')).Be('ok:42');
    Json := Hub.ToJson(0);
    Should(Json.Contains('PlaceOrder') or Json.Contains('IOrderService.PlaceOrder')).BeTrue;
  finally
    TDiagnosticSource.Instance.Unsubscribe(Observer);
  end;
end;

procedure TDextTraceInterceptorTests.UntacedMethod_ShouldNotEmitSpan;
var
  Target: IOrderService;
  Proxied: IOrderService;
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
begin
  Buffer := TInProcessTelemetryBuffer.Create(64);
  Observer := Buffer;
  Hub := Buffer;
  TDiagnosticSource.Instance.Subscribe(Observer);
  try
    Target := TOrderService.Create;
    Proxied := TProxy.CreateInterfaceWithTarget<IOrderService>(
      Target, TTraceInterceptor.Create(False));

    Should(Proxied.Ping).Be('pong');
    Should(Hub.Count).Be(0);
  finally
    TDiagnosticSource.Instance.Unsubscribe(Observer);
  end;
end;

procedure TDextTraceInterceptorTests.TracedFailure_ShouldMarkErrorAndAttachStack;
var
  Target: IOrderService;
  Proxied: IOrderService;
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Json: string;
  Raised: Boolean;
begin
  Buffer := TInProcessTelemetryBuffer.Create(64);
  Observer := Buffer;
  Hub := Buffer;
  TDiagnosticSource.Instance.Subscribe(Observer);
  Raised := False;
  try
    Target := TOrderService.Create;
    Proxied := TProxy.CreateInterfaceWithTarget<IOrderService>(
      Target, TTraceInterceptor.Create(False));
    try
      Proxied.Fail;
    except
      on E: Exception do
      begin
        Raised := True;
        Should(E.Message).Be('boom');
      end;
    end;
    Should(Raised).BeTrue;
    Json := Hub.ToJson(0);
    Should(Json.Contains('Orders.Fail')).BeTrue;
    Should(Json.Contains('Error')).BeTrue;
    Should(Json.Contains('boom')).BeTrue;
  finally
    TDiagnosticSource.Instance.Unsubscribe(Observer);
  end;
end;

procedure TDextTraceInterceptorTests.InactiveTelemetry_ShouldSkipSpans;
var
  Target: IOrderService;
  Proxied: IOrderService;
begin
  // No observers => IsActive False => interceptor proceeds without spans
  Target := TOrderService.Create;
  Proxied := TProxy.CreateInterfaceWithTarget<IOrderService>(
    Target, TTraceInterceptor.Create(False));
  Should(Proxied.PlaceOrder('1')).Be('ok:1');
end;

end.
