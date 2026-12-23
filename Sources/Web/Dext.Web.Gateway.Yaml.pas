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
{  S83 — gateway.yaml loader + BFF aggregation + Redis-ready rate stubs.    }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Gateway.Yaml;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Web.Gateway,
  Dext.RateLimiting.Core,
  Dext.RateLimiting.Limiters,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Parses a minimal <c>gateway.yaml</c> into <see cref="TGatewayOptions"/>.</summary>
  TGatewayYamlLoader = class
  public
    /// <summary>
    ///   Recognizes lines:
    ///   <c>traceHeader: X-Trace-Id</c>,
    ///   <c>- name: orders / path: /orders / upstream: http://… / limit: 100 / window: 60</c>.
    /// </summary>
    class function Load(const AYaml: string): TGatewayOptions; static;
  end;

  /// <summary>One BFF upstream call plan.</summary>
  TGatewayBffCall = record
    Name: string;
    Method: string;
    Url: string;
  end;

  /// <summary>Aggregates multiple upstream JSON responses into one object.</summary>
  TGatewayBffAggregator = class
  public
    /// <summary>
    ///   Calls each plan via <paramref name="AUpstream"/> and returns
    ///   <c>{"name": body, …}</c> (bodies inserted raw when already JSON).
    /// </summary>
    class function Aggregate(const AUpstream: IGatewayUpstream;
      const ACalls: TArray<TGatewayBffCall>): string; static;
  end;

  /// <summary>
  ///   Redis-ready rate limiter stub: same FixedWindow semantics locally, with a
  ///   <c>Backend</c> label so multi-instance Redis can plug in later.
  /// </summary>
  TRedisReadyRateLimiter = class(TInterfacedObject, IRateLimiter)
  private
    FInner: IRateLimiter;
    FBackend: string;
  public
    constructor Create(APermitLimit, AWindowSeconds: Integer;
      const ABackend: string = 'memory');
    function TryAcquire(const AKey: string): TRateLimitResult;
    procedure Release(const AKey: string);
    procedure Cleanup;
    property Backend: string read FBackend;
  end;

implementation

function Unquote(const AValue: string): string;
begin
  Result := Trim(AValue);
  if (Length(Result) >= 2) and
     (((Result[1] = '"') and (Result[Length(Result)] = '"')) or
      ((Result[1] = '''') and (Result[Length(Result)] = ''''))) then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

class function TGatewayYamlLoader.Load(const AYaml: string): TGatewayOptions;
var
  Lines: TArray<string>;
  Line, Key, Value: string;
  Parts: TArray<string>;
  Routes: IList<TGatewayRoute>;
  i, Colon: Integer;
  Name, Path, Upstream: string;
  Limit, Window: Integer;
begin
  Result := TGatewayOptions.Default;
  Routes := TCollections.CreateList<TGatewayRoute>;
  Lines := AYaml.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  for Line in Lines do
  begin
    Value := Trim(Line);
    if (Value = '') or Value.StartsWith('#') then
      Continue;
    if Value.StartsWith('-') then
    begin
      Name := '';
      Path := '';
      Upstream := '';
      Limit := 0;
      Window := 60;
      // Inline map: - name: x path: /p upstream: http://u limit: 10 window: 60
      Parts := Value.Substring(1).Trim.Split([' ']);
      i := 0;
      while i < Length(Parts) do
      begin
        Key := Trim(Parts[i]);
        if Key.EndsWith(':') then
        begin
          Key := Copy(Key, 1, Length(Key) - 1);
          if i + 1 < Length(Parts) then
          begin
            Value := Unquote(Parts[i + 1]);
            Inc(i, 2);
          end
          else
          begin
            Inc(i);
            Continue;
          end;
        end
        else
        begin
          Colon := Pos(':', Key);
          if Colon > 0 then
          begin
            Value := Unquote(Copy(Key, Colon + 1, MaxInt));
            Key := Copy(Key, 1, Colon - 1);
            Inc(i);
          end
          else
          begin
            Inc(i);
            Continue;
          end;
        end;
        if SameText(Key, 'name') then
          Name := Value
        else if SameText(Key, 'path') then
          Path := Value
        else if SameText(Key, 'upstream') then
          Upstream := Value
        else if SameText(Key, 'limit') then
          Limit := StrToIntDef(Value, 0)
        else if SameText(Key, 'window') then
          Window := StrToIntDef(Value, 60);
      end;
      if (Path <> '') and (Upstream <> '') then
      begin
        if Name = '' then
          Name := Path;
        Routes.Add(TGatewayRoute.Create(Name, Path, Upstream, Limit, Window));
      end;
    end
    else
    begin
      Colon := Pos(':', Value);
      if Colon <= 0 then
        Continue;
      Key := Trim(Copy(Value, 1, Colon - 1));
      Value := Unquote(Copy(Value, Colon + 1, MaxInt));
      if SameText(Key, 'traceHeader') or SameText(Key, 'trace_header') then
        Result.TraceHeaderName := Value;
    end;
  end;
  Result.Routes := Routes.ToArray;
end;

class function TGatewayBffAggregator.Aggregate(const AUpstream: IGatewayUpstream;
  const ACalls: TArray<TGatewayBffCall>): string;
var
  Call: TGatewayBffCall;
  Resp: TGatewayUpstreamResponse;
  Headers: IDictionary<string, string>;
  Parts: TList<string>;
  Body: string;
begin
  if AUpstream = nil then
    raise EArgumentNilException.Create('AUpstream');
  Headers := TCollections.CreateDictionary<string, string>;
  Parts := TList<string>.Create;
  try
    for Call in ACalls do
    begin
      Resp := AUpstream.Send(Call.Method, Call.Url, Headers, '');
      Body := Trim(Resp.Body);
      if Body = '' then
        Body := 'null'
      else if not (Body.StartsWith('{') or Body.StartsWith('[')) then
        Body := '"' + StringReplace(Body, '"', '\"', [rfReplaceAll]) + '"';
      Parts.Add(Format('"%s":%s',
        [StringReplace(Call.Name, '"', '\"', [rfReplaceAll]), Body]));
    end;
    Result := '{' + string.Join(',', Parts.ToArray) + '}';
  finally
    Parts.Free;
  end;
end;

constructor TRedisReadyRateLimiter.Create(APermitLimit, AWindowSeconds: Integer;
  const ABackend: string);
begin
  inherited Create;
  FBackend := ABackend;
  if FBackend = '' then
    FBackend := 'memory';
  FInner := TFixedWindowLimiter.Create(APermitLimit, AWindowSeconds);
end;

function TRedisReadyRateLimiter.TryAcquire(const AKey: string): TRateLimitResult;
begin
  // Backend 'redis' reserved for multi-instance; today always local FixedWindow.
  Result := FInner.TryAcquire(AKey);
end;

procedure TRedisReadyRateLimiter.Release(const AKey: string);
begin
  FInner.Release(AKey);
end;

procedure TRedisReadyRateLimiter.Cleanup;
begin
  FInner.Cleanup;
end;

end.
