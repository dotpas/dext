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
{  S80 — Lambda event adapters (HTTP API, SQS, EventBridge).                }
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

  /// <summary>One record from an SQS event batch.</summary>
  TSqsMessage = record
    MessageId: string;
    ReceiptHandle: string;
    Body: string;
    EventSourceArn: string;
  end;

  /// <summary>Handler for a single SQS message; return False to report failure for that message.</summary>
  TSqsMessageHandler = reference to function(const AMessage: TSqsMessage;
    const AContext: TLambdaContext): Boolean;

  /// <summary>Parses SQS event batches and builds partial-batch failure responses.</summary>
  TSqsAdapter = class
  public
    /// <summary>True when the payload has a Records array with eventSource aws:sqs.</summary>
    class function IsSqsEvent(const APayload: string): Boolean; static;
    /// <summary>Extracts SQS records from a Lambda event JSON.</summary>
    class function TryParseMessages(const APayload: string;
      out AMessages: TArray<TSqsMessage>): Boolean; static;
    /// <summary>
    ///   Invokes AHandler for each record. Returns JSON with batchItemFailures for
    ///   messages that returned False or raised (ReportBatchItemFailures).
    /// </summary>
    class function Wrap(const AHandler: TSqsMessageHandler): TLambdaHandler; static;
  end;

  /// <summary>Parsed EventBridge / CloudWatch Events envelope.</summary>
  TEventBridgeEvent = record
    Id: string;
    Source: string;
    DetailType: string;
    DetailJson: string;
    Time: string;
  end;

  /// <summary>Handler for a single EventBridge event; returns optional response body.</summary>
  TEventBridgeHandler = reference to function(const AEvent: TEventBridgeEvent;
    const AContext: TLambdaContext): string;

  /// <summary>Parses EventBridge scheduled / custom events.</summary>
  TEventBridgeAdapter = class
  public
    class function TryParse(const APayload: string; out AEvent: TEventBridgeEvent): Boolean; static;
    class function Wrap(const AHandler: TEventBridgeHandler): TLambdaHandler; static;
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

{ TSqsAdapter }

class function TSqsAdapter.IsSqsEvent(const APayload: string): Boolean;
var
  Messages: TArray<TSqsMessage>;
begin
  Result := TryParseMessages(APayload, Messages) and (Length(Messages) > 0);
end;

class function TSqsAdapter.TryParseMessages(const APayload: string;
  out AMessages: TArray<TSqsMessage>): Boolean;
var
  Root: TJSONValue;
  Obj: TJSONObject;
  Records: TJSONArray;
  I: Integer;
  Rec: TJSONObject;
  Value: TJSONValue;
  Msg: TSqsMessage;
begin
  SetLength(AMessages, 0);
  Result := False;
  Root := TJSONObject.ParseJSONValue(APayload);
  if Root = nil then
    Exit;
  try
    if not (Root is TJSONObject) then
      Exit;
    Obj := TJSONObject(Root);
    Records := Obj.Values['Records'] as TJSONArray;
    if (Records = nil) or (Records.Count = 0) then
      Exit;
    SetLength(AMessages, Records.Count);
    for I := 0 to Records.Count - 1 do
    begin
      Rec := Records.Items[I] as TJSONObject;
      if Rec = nil then
        Continue;
      Value := Rec.Values['eventSource'];
      if (Value = nil) or not SameText(Value.Value, 'aws:sqs') then
      begin
        SetLength(AMessages, 0);
        Exit(False);
      end;
      Msg := Default(TSqsMessage);
      Value := Rec.Values['messageId'];
      if Value <> nil then
        Msg.MessageId := Value.Value;
      Value := Rec.Values['receiptHandle'];
      if Value <> nil then
        Msg.ReceiptHandle := Value.Value;
      Value := Rec.Values['body'];
      if Value <> nil then
        Msg.Body := Value.Value;
      Value := Rec.Values['eventSourceARN'];
      if Value <> nil then
        Msg.EventSourceArn := Value.Value;
      AMessages[I] := Msg;
    end;
    Result := Length(AMessages) > 0;
  finally
    Root.Free;
  end;
end;

class function TSqsAdapter.Wrap(const AHandler: TSqsMessageHandler): TLambdaHandler;
begin
  Result :=
    function(const APayload: string; const AContext: TLambdaContext): string
    var
      Messages: TArray<TSqsMessage>;
      Failures: TJSONArray;
      Root: TJSONObject;
      Item: TJSONObject;
      I: Integer;
      Ok: Boolean;
    begin
      if not Assigned(AHandler) then
        Exit('{"batchItemFailures":[]}');
      if not TSqsAdapter.TryParseMessages(APayload, Messages) then
        Exit('{"batchItemFailures":[]}');
      Failures := TJSONArray.Create;
      try
        for I := 0 to High(Messages) do
        begin
          Ok := False;
          try
            Ok := AHandler(Messages[I], AContext);
          except
            Ok := False;
          end;
          if not Ok then
          begin
            Item := TJSONObject.Create;
            Item.AddPair('itemIdentifier', Messages[I].MessageId);
            Failures.AddElement(Item);
          end;
        end;
        Root := TJSONObject.Create;
        try
          Root.AddPair('batchItemFailures', Failures);
          Failures := nil;
          Result := Root.ToJSON;
        finally
          Root.Free;
        end;
      finally
        Failures.Free;
      end;
    end;
end;

{ TEventBridgeAdapter }

class function TEventBridgeAdapter.TryParse(const APayload: string;
  out AEvent: TEventBridgeEvent): Boolean;
var
  Root: TJSONValue;
  Obj: TJSONObject;
  Value: TJSONValue;
  Detail: TJSONValue;
begin
  AEvent := Default(TEventBridgeEvent);
  Result := False;
  Root := TJSONObject.ParseJSONValue(APayload);
  if Root = nil then
    Exit;
  try
    if not (Root is TJSONObject) then
      Exit;
    Obj := TJSONObject(Root);
    Value := Obj.Values['source'];
    if Value = nil then
      Exit;
    AEvent.Source := Value.Value;
    Value := Obj.Values['id'];
    if Value <> nil then
      AEvent.Id := Value.Value;
    Value := Obj.Values['detail-type'];
    if Value <> nil then
      AEvent.DetailType := Value.Value;
    Value := Obj.Values['time'];
    if Value <> nil then
      AEvent.Time := Value.Value;
    Detail := Obj.Values['detail'];
    if Detail <> nil then
      AEvent.DetailJson := Detail.ToJSON
    else
      AEvent.DetailJson := '{}';
    Result := AEvent.Source <> '';
  finally
    Root.Free;
  end;
end;

class function TEventBridgeAdapter.Wrap(
  const AHandler: TEventBridgeHandler): TLambdaHandler;
begin
  Result :=
    function(const APayload: string; const AContext: TLambdaContext): string
    var
      Event: TEventBridgeEvent;
    begin
      if not Assigned(AHandler) then
        Exit('{}');
      if not TEventBridgeAdapter.TryParse(APayload, Event) then
        Exit('{"error":"not an EventBridge event"}');
      Result := AHandler(Event, AContext);
      if Result = '' then
        Result := '{}';
    end;
end;

end.
