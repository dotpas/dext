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
{  DI / proxy interceptor that opens a TTracer span for [Trace] methods.    }
{                                                                           }
{***************************************************************************}
unit Dext.Logging.Tracing.Interceptor;

interface

uses
  System.SysUtils,
  System.Rtti,
  Dext.Interception,
  Dext.Logging.Tracing,
  Dext.Logging.Tracing.Attributes;

type
  /// <summary>
  ///   Opens a DiagnosticSource span around proxied method calls marked with <c>[Trace]</c>.
  ///   When telemetry is inactive the call proceeds with no allocation.
  ///   On exception, attaches a symbolized stack string when MAP symbols are available.
  /// </summary>
  TTraceInterceptor = class(TInterfacedObject, IInterceptor)
  private
    FTraceAllMethods: Boolean;
    function ShouldTrace(const AMethod: TRttiMethod; out AAttr: TraceAttribute): Boolean;
    function ResolveSpanName(const AMethod: TRttiMethod; AAttr: TraceAttribute): string;
    function ResolveCategory(AAttr: TraceAttribute): string;
    function IsNoiseMethod(const AMethod: TRttiMethod): Boolean;
    function CaptureStackSafe: string;
  public
    /// <summary>
    ///   Creates the interceptor.
    ///   When ATraceAllMethods is True, every non-noise method is traced (type-level [Trace]).
    ///   When False, only methods that carry [Trace] (or declaring type) are traced.
    /// </summary>
    constructor Create(ATraceAllMethods: Boolean = False);

    /// <summary>Intercepts the invocation and optionally wraps it in a span.</summary>
    procedure Intercept(const Invocation: IInvocation);
  end;

implementation

uses
  Dext.Logging.Telemetry,
  Dext.Core.Reflection,
  Dext.Core.Debug;

{ TTraceInterceptor }

constructor TTraceInterceptor.Create(ATraceAllMethods: Boolean);
begin
  inherited Create;
  FTraceAllMethods := ATraceAllMethods;
end;

function TTraceInterceptor.IsNoiseMethod(const AMethod: TRttiMethod): Boolean;
var
  MethodName: string;
begin
  MethodName := AMethod.Name;
  Result := SameText(MethodName, 'QueryInterface')
    or SameText(MethodName, '_AddRef')
    or SameText(MethodName, '_Release')
    or SameText(MethodName, 'GetHashCode')
    or SameText(MethodName, 'ToString')
    or SameText(MethodName, 'Equals')
    or SameText(MethodName, 'AfterConstruction')
    or SameText(MethodName, 'BeforeDestruction')
    or SameText(MethodName, 'Free')
    or SameText(MethodName, 'Destroy')
    or SameText(MethodName, 'Create');
end;

function TTraceInterceptor.ShouldTrace(const AMethod: TRttiMethod;
  out AAttr: TraceAttribute): Boolean;
var
  DeclaringType: TRttiType;
begin
  AAttr := nil;
  if (AMethod = nil) or IsNoiseMethod(AMethod) then
    Exit(False);

  AAttr := AMethod.GetAttribute<TraceAttribute>;
  if AAttr <> nil then
    Exit(True);

  DeclaringType := AMethod.Parent;
  if DeclaringType <> nil then
  begin
    AAttr := DeclaringType.GetAttribute<TraceAttribute>;
    if AAttr <> nil then
      Exit(True);
  end;

  Result := FTraceAllMethods;
end;

function TTraceInterceptor.ResolveSpanName(const AMethod: TRttiMethod;
  AAttr: TraceAttribute): string;
var
  TypeName: string;
begin
  if (AAttr <> nil) and (AAttr.Name <> '') then
    Exit(AAttr.Name);

  TypeName := '';
  if (AMethod.Parent <> nil) then
    TypeName := AMethod.Parent.Name;
  if TypeName <> '' then
    Result := TypeName + '.' + AMethod.Name
  else
    Result := AMethod.Name;
end;

function TTraceInterceptor.ResolveCategory(AAttr: TraceAttribute): string;
begin
  if (AAttr <> nil) and (AAttr.Category <> '') then
    Result := AAttr.Category
  else
    Result := 'APP';
end;

function TTraceInterceptor.CaptureStackSafe: string;
begin
  Result := '';
  try
    TStackTrace.EnsureInitialized;
    Result := TStackTrace.Capture(3);
  except
    Result := '';
  end;
end;

procedure TTraceInterceptor.Intercept(const Invocation: IInvocation);
var
  Attr: TraceAttribute;
  Span: TSpan;
  StackText: string;
begin
  if not TDiagnosticSource.Instance.IsActive then
  begin
    Invocation.Proceed;
    Exit;
  end;

  if not ShouldTrace(Invocation.Method, Attr) then
  begin
    Invocation.Proceed;
    Exit;
  end;

  Span := TTracer.BeginSpan(ResolveSpanName(Invocation.Method, Attr), ResolveCategory(Attr));
  try
    try
      Invocation.Proceed;
    except
      on E: Exception do
      begin
        Span.SetStatus(tsError, E.Message);
        StackText := CaptureStackSafe;
        if StackText <> '' then
          Span.SetAttribute('stack', StackText);
        if E.StackTrace <> '' then
          Span.SetAttribute('exceptionStack', E.StackTrace);
        raise;
      end;
    end;
  finally
    Span.Finish;
  end;
end;

end.
