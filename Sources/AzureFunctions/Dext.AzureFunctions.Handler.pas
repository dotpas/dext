{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{           License.                                                        }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Azure Functions custom-handler scaffold (in-memory host for unit path).  }
{                                                                           }
{***************************************************************************}
unit Dext.AzureFunctions.Handler;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>One Functions host → custom-handler invocation.</summary>
  TAzureFunctionInvocation = record
    FunctionName: string;
    /// <summary>Raw JSON body from the Functions host (HTTP trigger proxy or queue payload).</summary>
    Payload: string;
    /// <summary>Optional HTTP method when the trigger is HTTP.</summary>
    HttpMethod: string;
    /// <summary>Optional request path when the trigger is HTTP.</summary>
    HttpPath: string;
  end;

  /// <summary>User handler: invocation in, response body out.</summary>
  TAzureFunctionHandler = reference to function(
    const AInvocation: TAzureFunctionInvocation): string;

  /// <summary>
  ///   In-memory Azure Functions custom-handler host for local/unit tests.
  ///   Live host listens on <c>FUNCTIONS_CUSTOMHANDLER_PORT</c>; this double
  ///   records Invoke calls without binding a socket.
  /// </summary>
  TInMemoryAzureFunctionsHost = class
  private
    FHandler: TAzureFunctionHandler;
    FResponses: IList<string>;
    FInvocations: IList<string>;
  public
    constructor Create(const AHandler: TAzureFunctionHandler);
    /// <summary>Dispatches one invocation and stores the response body.</summary>
    function Invoke(const AFunctionName, APayload: string;
      const AHttpMethod: string = ''; const AHttpPath: string = ''): string;
    /// <summary>Default HTTP response JSON for a healthy ping.</summary>
    class function HttpOkJson(const ABody: string;
      AStatusCode: Integer = 200): string; static;
    /// <summary>Reads port from env (empty when unset).</summary>
    class function CustomHandlerPortFromEnv: string; static;
    property Responses: IList<string> read FResponses;
    property Invocations: IList<string> read FInvocations;
  end;

  /// <summary>Minimal HTTP-trigger request helpers for custom-handler payloads.</summary>
  TAzureHttpTriggerAdapter = class
  public
    /// <summary>Builds an invocation shaped like an HTTP trigger proxy call.</summary>
    class function FromHttp(const AFunctionName, AMethod, APath,
      ABody: string): TAzureFunctionInvocation; static;
  end;

implementation

{ TInMemoryAzureFunctionsHost }

constructor TInMemoryAzureFunctionsHost.Create(const AHandler: TAzureFunctionHandler);
begin
  inherited Create;
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');
  FHandler := AHandler;
  FResponses := TCollections.CreateList<string>;
  FInvocations := TCollections.CreateList<string>;
end;

class function TInMemoryAzureFunctionsHost.CustomHandlerPortFromEnv: string;
begin
  Result := GetEnvironmentVariable('FUNCTIONS_CUSTOMHANDLER_PORT');
end;

class function TInMemoryAzureFunctionsHost.HttpOkJson(const ABody: string;
  AStatusCode: Integer): string;
begin
  Result := Format(
    '{"Outputs":{"res":{"statusCode":%d,"body":%s}},"Logs":[],"ReturnValue":null}',
    [AStatusCode, ABody]);
end;

function TInMemoryAzureFunctionsHost.Invoke(const AFunctionName, APayload: string;
  const AHttpMethod, AHttpPath: string): string;
var
  Inv: TAzureFunctionInvocation;
begin
  if AFunctionName = '' then
    raise EArgumentException.Create('AFunctionName is required');
  Inv.FunctionName := AFunctionName;
  Inv.Payload := APayload;
  Inv.HttpMethod := AHttpMethod;
  Inv.HttpPath := AHttpPath;
  FInvocations.Add(AFunctionName + '|' + AHttpMethod + '|' + AHttpPath);
  Result := FHandler(Inv);
  FResponses.Add(Result);
end;

{ TAzureHttpTriggerAdapter }

class function TAzureHttpTriggerAdapter.FromHttp(const AFunctionName, AMethod,
  APath, ABody: string): TAzureFunctionInvocation;
begin
  Result.FunctionName := AFunctionName;
  Result.HttpMethod := AMethod;
  Result.HttpPath := APath;
  Result.Payload := ABody;
end;

end.
