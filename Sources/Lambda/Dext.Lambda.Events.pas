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
{  S80 — Lambda event adapters (API Gateway HTTP API / Function URL).       }
{                                                                           }
{***************************************************************************}
unit Dext.Lambda.Events;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.JSON,
  Dext.Lambda.Runtime;

type
  /// <summary>Parsed API Gateway HTTP API / Function URL request (v2 payload).</summary>
  TApiGatewayRequest = record
    Method: string;
    RawPath: string;
    Body: string;
    IsBase64Encoded: Boolean;
    RequestId: string;
    /// <summary>True when version/requestContext look like an HTTP API event.</summary>
    function IsHttpApi: Boolean;
  end;

  /// <summary>HTTP API request handler returning a proxy response JSON body.</summary>
  TApiGatewayHttpHandler = reference to function(const ARequest: TApiGatewayRequest): string;

  /// <summary>Helpers to map Function URL / API Gateway events to JSON responses.</summary>
  TApiGatewayAdapter = class
  public
    /// <summary>Parses a Lambda event JSON into an HTTP API request view.</summary>
    class function TryParseRequest(const APayload: string; out ARequest: TApiGatewayRequest): Boolean; static;
    /// <summary>Builds a Function URL / HTTP API proxy response JSON.</summary>
    class function Response(AStatusCode: Integer; const ABody: string;
      const AContentType: string = 'application/json'): string; static;
    /// <summary>
    ///   Wraps a simple string handler as a Lambda handler that understands HTTP API events
    ///   and returns a proxy response; non-HTTP events are passed through.
    /// </summary>
    class function WrapHttp(const AHttpHandler: TApiGatewayHttpHandler): TLambdaHandler; static;
  end;

implementation

function TApiGatewayRequest.IsHttpApi: Boolean;
begin
  Result := (Method <> '') and (RawPath <> '');
end;

{ TApiGatewayAdapter }

class function TApiGatewayAdapter.TryParseRequest(const APayload: string;
  out ARequest: TApiGatewayRequest): Boolean;
var
  Root: TJSONValue;
  Obj: TJSONObject;
  RequestContext: TJSONObject;
  Http: TJSONObject;
  Value: TJSONValue;
begin
  ARequest := Default(TApiGatewayRequest);
  Result := False;
  Root := TJSONObject.ParseJSONValue(APayload);
  if Root = nil then
    Exit;
  try
    if not (Root is TJSONObject) then
      Exit;
    Obj := TJSONObject(Root);

    Value := Obj.Values['rawPath'];
    if Value <> nil then
      ARequest.RawPath := Value.Value;

    Value := Obj.Values['body'];
    if Value <> nil then
      ARequest.Body := Value.Value;

    Value := Obj.Values['isBase64Encoded'];
    if Value <> nil then
      ARequest.IsBase64Encoded := SameText(Value.Value, 'true');

    RequestContext := Obj.Values['requestContext'] as TJSONObject;
    if RequestContext <> nil then
    begin
      Value := RequestContext.Values['requestId'];
      if Value <> nil then
        ARequest.RequestId := Value.Value;
      Http := RequestContext.Values['http'] as TJSONObject;
      if Http <> nil then
      begin
        Value := Http.Values['method'];
        if Value <> nil then
          ARequest.Method := Value.Value;
        Value := Http.Values['path'];
        if (ARequest.RawPath = '') and (Value <> nil) then
          ARequest.RawPath := Value.Value;
      end;
    end;

    // REST API v1 fallback
    if ARequest.Method = '' then
    begin
      Value := Obj.Values['httpMethod'];
      if Value <> nil then
        ARequest.Method := Value.Value;
    end;
    if ARequest.RawPath = '' then
    begin
      Value := Obj.Values['path'];
      if Value <> nil then
        ARequest.RawPath := Value.Value;
    end;

    Result := ARequest.IsHttpApi;
  finally
    Root.Free;
  end;
end;

class function TApiGatewayAdapter.Response(AStatusCode: Integer; const ABody,
  AContentType: string): string;
var
  Root: TJSONObject;
  Headers: TJSONObject;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair('statusCode', TJSONNumber.Create(AStatusCode));
    Root.AddPair('body', ABody);
    Root.AddPair('isBase64Encoded', TJSONBool.Create(False));
    Headers := TJSONObject.Create;
    Headers.AddPair('content-type', AContentType);
    Root.AddPair('headers', Headers);
    Result := Root.ToJSON;
  finally
    Root.Free;
  end;
end;

class function TApiGatewayAdapter.WrapHttp(
  const AHttpHandler: TApiGatewayHttpHandler): TLambdaHandler;
begin
  Result :=
    function(const APayload: string; const AContext: TLambdaContext): string
    var
      Request: TApiGatewayRequest;
    begin
      if not Assigned(AHttpHandler) then
        Exit(TApiGatewayAdapter.Response(500, '{"error":"no handler"}'));
      if not TApiGatewayAdapter.TryParseRequest(APayload, Request) then
        Exit(TApiGatewayAdapter.Response(400, '{"error":"not an HTTP API event"}'));
      Result := AHttpHandler(Request);
    end;
end;

end.
