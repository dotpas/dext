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
{  [Trace] attribute for business-method spans (S78).                       }
{                                                                           }
{***************************************************************************}
unit Dext.Logging.Tracing.Attributes;

interface

uses
  System.SysUtils;

type
  /// <summary>
  ///   Marks a method or type so <c>TTraceInterceptor</c> emits a DiagnosticSource span.
  ///   Apply on interface methods, or on the interface/implementation type to cover all methods.
  ///   The attribute is always compiled; runtime cost is gated by <c>TDiagnosticSource.IsActive</c>.
  /// </summary>
  TraceAttribute = class(TCustomAttribute)
  private
    FName: string;
    FCategory: string;
  public
    /// <summary>Uses the method name as the span name and category <c>APP</c>.</summary>
    constructor Create; overload;
    /// <summary>Uses an explicit span name and optional category (default <c>APP</c>).</summary>
    constructor Create(const AName: string; const ACategory: string = 'APP'); overload;

    /// <summary>Span name override. Empty means derive from the method.</summary>
    property Name: string read FName;
    /// <summary>Telemetry category. Default: APP.</summary>
    property Category: string read FCategory;
  end;

implementation

{ TraceAttribute }

constructor TraceAttribute.Create;
begin
  inherited Create;
  FName := '';
  FCategory := 'APP';
end;

constructor TraceAttribute.Create(const AName: string; const ACategory: string);
begin
  inherited Create;
  FName := AName;
  if ACategory <> '' then
    FCategory := ACategory
  else
    FCategory := 'APP';
end;

end.
