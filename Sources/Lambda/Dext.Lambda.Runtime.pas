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
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S80 — AWS Lambda custom runtime (Runtime API client + invocation loop).  }
{                                                                           }
{***************************************************************************}
unit Dext.Lambda.Runtime;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections;

type
  /// <summary>Per-invocation context from Runtime API headers and env vars.</summary>
  TLambdaContext = record
    /// <summary>Aws request id (path segment for /response and /error).</summary>
    RequestId: string;
    /// <summary>Invocation attempt id (echo on /response when present).</summary>
    InvocationId: string;
    /// <summary>Deadline in Unix epoch milliseconds.</summary>
    DeadlineMs: Int64;
    /// <summary>Invoked function ARN.</summary>
    InvokedFunctionArn: string;
    /// <summary>X-Ray trace header value.</summary>
    TraceId: string;
    /// <summary>Function name from AWS_LAMBDA_FUNCTION_NAME.</summary>
    FunctionName: string;
    /// <summary>Memory limit in MB from AWS_LAMBDA_FUNCTION_MEMORY_SIZE.</summary>
    MemoryLimitInMB: Integer;
    /// <summary>True when RequestId is non-empty.</summary>
    function IsValid: Boolean;
  end;

  /// <summary>One event pulled from GET /runtime/invocation/next.</summary>
  TLambdaInvocation = record
    Context: TLambdaContext;
    /// <summary>Raw JSON event body.</summary>
    Payload: string;
  end;

  /// <summary>
  ///   Transport for the Lambda Runtime API (HTTP against AWS_LAMBDA_RUNTIME_API
  ///   or an in-memory fake for unit tests).
  /// </summary>
  ILambdaRuntimeClient = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>Blocks until the next invocation is available.</summary>
    function GetNextInvocation: TLambdaInvocation;
    /// <summary>Posts a successful handler response body.</summary>
    procedure PostResponse(const ARequestId, AInvocationId, ABody: string);
    /// <summary>Posts a handler/runtime error for the request.</summary>
    procedure PostError(const ARequestId, AInvocationId, AErrorType, AErrorMessage: string);
    /// <summary>Reports init failure before the loop starts.</summary>
    procedure PostInitError(const AErrorType, AErrorMessage: string);
  end;

  /// <summary>User handler: event JSON in, response JSON out.</summary>
  TLambdaHandler = reference to function(const APayload: string;
    const AContext: TLambdaContext): string;

  /// <summary>In-memory Runtime API for local unit tests (no AWS).</summary>
  TInMemoryLambdaRuntimeClient = class(TInterfacedObject, ILambdaRuntimeClient)
  private
    FQueue: IList<TLambdaInvocation>;
    FResponses: IList<string>;
    FErrors: IList<string>;
    FInitErrors: IList<string>;
    FClosed: Boolean;
  public
    constructor Create;
    /// <summary>Enqueues an invocation for the next GetNextInvocation call.</summary>
    procedure Enqueue(const APayload: string; const ARequestId: string = 'req-1';
      const AInvocationId: string = 'inv-1');
    /// <summary>Stops the loop after the current queue drains (raises EAbort on next).</summary>
    procedure Close;
    function GetNextInvocation: TLambdaInvocation;
    procedure PostResponse(const ARequestId, AInvocationId, ABody: string);
    procedure PostError(const ARequestId, AInvocationId, AErrorType, AErrorMessage: string);
    procedure PostInitError(const AErrorType, AErrorMessage: string);
    /// <summary>Bodies posted via PostResponse (order preserved).</summary>
    property Responses: IList<string> read FResponses;
    /// <summary>Error lines posted via PostError.</summary>
    property Errors: IList<string> read FErrors;
    /// <summary>Init errors posted via PostInitError.</summary>
    property InitErrors: IList<string> read FInitErrors;
  end;

  /// <summary>
  ///   HTTP Runtime API client. Base URL is typically
  ///   http://$AWS_LAMBDA_RUNTIME_API/2018-06-01
  /// </summary>
  THttpLambdaRuntimeClient = class(TInterfacedObject, ILambdaRuntimeClient)
  private
    FBaseUrl: string;
    function RuntimeApiBase: string;
  public
    /// <summary>
    ///   When ARuntimeApiHost is empty, reads AWS_LAMBDA_RUNTIME_API from the environment.
    /// </summary>
    constructor Create(const ARuntimeApiHost: string = '');
    function GetNextInvocation: TLambdaInvocation;
    procedure PostResponse(const ARequestId, AInvocationId, ABody: string);
    procedure PostError(const ARequestId, AInvocationId, AErrorType, AErrorMessage: string);
    procedure PostInitError(const AErrorType, AErrorMessage: string);
  end;

  /// <summary>Runs the invocation loop until cancelled or the client signals stop.</summary>
  TLambdaRuntime = class
  public
    /// <summary>Processes invocations with AClient until EAbort / empty stop.</summary>
    class procedure Run(const AClient: ILambdaRuntimeClient; const AHandler: TLambdaHandler); overload; static;
    /// <summary>
    ///   Production entry: builds HTTP client from AWS_LAMBDA_RUNTIME_API and runs forever.
    /// </summary>
    class procedure Run(const AHandler: TLambdaHandler); overload; static;
  end;

implementation

uses
  System.JSON,
  System.Net.HttpClient,
  System.Net.URLClient,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
{$IFDEF POSIX}
  Posix.Stdlib,
{$ENDIF}
  Dext.Logging.Tracing;

function EnvOrDefault(const AName, ADefault: string): string;
begin
  Result := GetEnvironmentVariable(AName);
  if Result = '' then
    Result := ADefault;
end;

function TLambdaContext.IsValid: Boolean;
begin
  Result := RequestId <> '';
end;

{ TInMemoryLambdaRuntimeClient }

constructor TInMemoryLambdaRuntimeClient.Create;
begin
  inherited Create;
  FQueue := TCollections.CreateList<TLambdaInvocation>;
  FResponses := TCollections.CreateList<string>;
  FErrors := TCollections.CreateList<string>;
  FInitErrors := TCollections.CreateList<string>;
  FClosed := False;
end;

procedure TInMemoryLambdaRuntimeClient.Enqueue(const APayload, ARequestId, AInvocationId: string);
var
  Item: TLambdaInvocation;
begin
  Item.Payload := APayload;
  Item.Context.RequestId := ARequestId;
  Item.Context.InvocationId := AInvocationId;
  Item.Context.DeadlineMs := 0;
  Item.Context.InvokedFunctionArn := 'arn:aws:lambda:local:0:function:test';
  Item.Context.TraceId := '';
  Item.Context.FunctionName := 'test';
  Item.Context.MemoryLimitInMB := 128;
  FQueue.Add(Item);
end;

procedure TInMemoryLambdaRuntimeClient.Close;
begin
  FClosed := True;
end;

function TInMemoryLambdaRuntimeClient.GetNextInvocation: TLambdaInvocation;
begin
  if FClosed or (FQueue.Count = 0) then
    raise EAbort.Create('lambda runtime stopped');
  Result := FQueue[0];
  FQueue.Delete(0);
  if FQueue.Count = 0 then
    FClosed := True;
end;

procedure TInMemoryLambdaRuntimeClient.PostResponse(const ARequestId, AInvocationId, ABody: string);
begin
  FResponses.Add(ARequestId + '|' + ABody);
end;

procedure TInMemoryLambdaRuntimeClient.PostError(const ARequestId, AInvocationId, AErrorType,
  AErrorMessage: string);
begin
  FErrors.Add(ARequestId + '|' + AErrorType + '|' + AErrorMessage);
end;

procedure TInMemoryLambdaRuntimeClient.PostInitError(const AErrorType, AErrorMessage: string);
begin
  FInitErrors.Add(AErrorType + '|' + AErrorMessage);
end;

{ THttpLambdaRuntimeClient }

constructor THttpLambdaRuntimeClient.Create(const ARuntimeApiHost: string);
var
  Host: string;
begin
  inherited Create;
  Host := ARuntimeApiHost;
  if Host = '' then
    Host := GetEnvironmentVariable('AWS_LAMBDA_RUNTIME_API');
  if Host = '' then
    raise EArgumentException.Create('AWS_LAMBDA_RUNTIME_API is not set');
  if not Host.StartsWith('http', True) then
    Host := 'http://' + Host;
  FBaseUrl := Host.TrimRight(['/']) + '/2018-06-01';
end;

function THttpLambdaRuntimeClient.RuntimeApiBase: string;
begin
  Result := FBaseUrl;
end;

function THttpLambdaRuntimeClient.GetNextInvocation: TLambdaInvocation;
var
  Client: THTTPClient;
  Response: IHTTPResponse;
  DeadlineText: string;
begin
  Result.Payload := '';
  Result.Context := Default(TLambdaContext);
  Client := THTTPClient.Create;
  try
    // Long-poll: Lambda may hold the connection until an event arrives.
    Client.ResponseTimeout := 900000;
    Client.ConnectionTimeout := 5000;
    Response := Client.Get(RuntimeApiBase + '/runtime/invocation/next');
    Result.Payload := Response.ContentAsString;
    Result.Context.RequestId := Response.HeaderValue['Lambda-Runtime-Aws-Request-Id'];
    Result.Context.InvocationId := Response.HeaderValue['Lambda-Runtime-Invocation-Id'];
    Result.Context.InvokedFunctionArn := Response.HeaderValue['Lambda-Runtime-Invoked-Function-Arn'];
    Result.Context.TraceId := Response.HeaderValue['Lambda-Runtime-Trace-Id'];
    DeadlineText := Response.HeaderValue['Lambda-Runtime-Deadline-Ms'];
    if DeadlineText <> '' then
      Result.Context.DeadlineMs := StrToInt64Def(DeadlineText, 0);
    Result.Context.FunctionName := EnvOrDefault('AWS_LAMBDA_FUNCTION_NAME', '');
    Result.Context.MemoryLimitInMB := StrToIntDef(
      EnvOrDefault('AWS_LAMBDA_FUNCTION_MEMORY_SIZE', '128'), 128);
    if Result.Context.TraceId <> '' then
    begin
{$IFDEF MSWINDOWS}
      SetEnvironmentVariable(PChar('_X_AMZN_TRACE_ID'), PChar(Result.Context.TraceId));
{$ENDIF}
{$IFDEF POSIX}
      setenv(PAnsiChar(AnsiString('_X_AMZN_TRACE_ID')),
        PAnsiChar(AnsiString(Result.Context.TraceId)), 1);
{$ENDIF}
    end;
  finally
    Client.Free;
  end;
end;

procedure THttpLambdaRuntimeClient.PostResponse(const ARequestId, AInvocationId, ABody: string);
var
  Client: THTTPClient;
  Headers: TNetHeaders;
  Stream: TStringStream;
begin
  Client := THTTPClient.Create;
  try
    SetLength(Headers, 0);
    if AInvocationId <> '' then
    begin
      SetLength(Headers, 1);
      Headers[0].Name := 'Lambda-Runtime-Invocation-Id';
      Headers[0].Value := AInvocationId;
    end;
    Stream := TStringStream.Create(ABody, TEncoding.UTF8);
    try
      Client.Post(RuntimeApiBase + '/runtime/invocation/' + ARequestId + '/response',
        Stream, nil, Headers);
    finally
      Stream.Free;
    end;
  finally
    Client.Free;
  end;
end;

procedure THttpLambdaRuntimeClient.PostError(const ARequestId, AInvocationId, AErrorType,
  AErrorMessage: string);
var
  Client: THTTPClient;
  Headers: TNetHeaders;
  Stream: TStringStream;
  Body: string;
  Json: TJSONObject;
begin
  Json := TJSONObject.Create;
  try
    Json.AddPair('errorType', AErrorType);
    Json.AddPair('errorMessage', AErrorMessage);
    Body := Json.ToJSON;
  finally
    Json.Free;
  end;

  Client := THTTPClient.Create;
  try
    SetLength(Headers, 1);
    Headers[0].Name := 'Lambda-Runtime-Function-Error-Type';
    Headers[0].Value := AErrorType;
    if AInvocationId <> '' then
    begin
      SetLength(Headers, 2);
      Headers[0].Name := 'Lambda-Runtime-Function-Error-Type';
      Headers[0].Value := AErrorType;
      Headers[1].Name := 'Lambda-Runtime-Invocation-Id';
      Headers[1].Value := AInvocationId;
    end;
    Stream := TStringStream.Create(Body, TEncoding.UTF8);
    try
      Client.Post(RuntimeApiBase + '/runtime/invocation/' + ARequestId + '/error',
        Stream, nil, Headers);
    finally
      Stream.Free;
    end;
  finally
    Client.Free;
  end;
end;

procedure THttpLambdaRuntimeClient.PostInitError(const AErrorType, AErrorMessage: string);
var
  Client: THTTPClient;
  Headers: TNetHeaders;
  Stream: TStringStream;
  Body: string;
  Json: TJSONObject;
begin
  Json := TJSONObject.Create;
  try
    Json.AddPair('errorType', AErrorType);
    Json.AddPair('errorMessage', AErrorMessage);
    Body := Json.ToJSON;
  finally
    Json.Free;
  end;
  Client := THTTPClient.Create;
  try
    SetLength(Headers, 1);
    Headers[0].Name := 'Lambda-Runtime-Function-Error-Type';
    Headers[0].Value := AErrorType;
    Stream := TStringStream.Create(Body, TEncoding.UTF8);
    try
      Client.Post(RuntimeApiBase + '/runtime/init/error', Stream, nil, Headers);
    finally
      Stream.Free;
    end;
  finally
    Client.Free;
  end;
end;

{ TLambdaRuntime }

class procedure TLambdaRuntime.Run(const AClient: ILambdaRuntimeClient;
  const AHandler: TLambdaHandler);
var
  Invocation: TLambdaInvocation;
  ResponseBody: string;
  Span: TSpan;
begin
  if AClient = nil then
    raise EArgumentNilException.Create('AClient');
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');

  while True do
  begin
    try
      Invocation := AClient.GetNextInvocation;
    except
      on E: EAbort do
        Exit;
    end;

    if not Invocation.Context.IsValid then
    begin
      AClient.PostError('unknown', '', 'Runtime.InvalidRequestId', 'Missing request id');
      Continue;
    end;

    Span := TTracer.BeginSpan('Lambda.Invoke', 'LAMBDA');
    try
      Span.SetAttribute('requestId', Invocation.Context.RequestId);
      Span.SetAttribute('functionName', Invocation.Context.FunctionName);
      try
        ResponseBody := AHandler(Invocation.Payload, Invocation.Context);
        AClient.PostResponse(Invocation.Context.RequestId, Invocation.Context.InvocationId,
          ResponseBody);
      except
        on E: Exception do
          AClient.PostError(Invocation.Context.RequestId, Invocation.Context.InvocationId,
            E.ClassName, E.Message);
      end;
    finally
      Span.Finish;
    end;
  end;
end;

class procedure TLambdaRuntime.Run(const AHandler: TLambdaHandler);
var
  Client: ILambdaRuntimeClient;
begin
  Client := THttpLambdaRuntimeClient.Create('');
  TLambdaRuntime.Run(Client, AHandler);
end;

end.
