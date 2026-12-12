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
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Copy as cURL / SQL helpers for Observability Hub (S78). Mirrors Sidecar  }
{  field aliases; kept in-process and unit-testable.                        }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Observability.Copy;

interface

uses
  System.SysUtils,
  System.JSON;

type
  /// <summary>
  ///   Builds clipboard-friendly cURL / SQL text from telemetry event payloads.
  /// </summary>
  TObservabilityCopy = class
  public
    /// <summary>First non-empty string among AKeys on AData (case-sensitive keys).</summary>
    class function PickString(AData: TJSONObject; const AKeys: array of string): string; static;
    /// <summary>SQL text from sql / db.statement / db.query / statement.</summary>
    class function ExtractSql(AData: TJSONObject): string; static;
    /// <summary>HTTP method from http.method / method / Method (default GET).</summary>
    class function ExtractMethod(AData: TJSONObject): string; static;
    /// <summary>URL or path from http.url / url / Path / path.</summary>
    class function ExtractUrlOrPath(AData: TJSONObject): string; static;
    /// <summary>
    ///   Builds a curl command. Relative paths are prefixed with AHost
    ///   (default http://localhost).
    /// </summary>
    class function BuildCurl(AData: TJSONObject; const AHost: string = 'http://localhost'): string; static;
    /// <summary>Stack text from stack / exceptionStack / exception.stacktrace.</summary>
    class function ExtractStack(AData: TJSONObject): string; static;
  end;

implementation

class function TObservabilityCopy.PickString(AData: TJSONObject; const AKeys: array of string): string;
var
  Key: string;
  Value: TJSONValue;
begin
  Result := '';
  if AData = nil then
    Exit;
  for Key in AKeys do
  begin
    Value := AData.Values[Key];
    if Value = nil then
      Continue;
    if Value is TJSONNull then
      Continue;
    Result := Value.Value;
    if Result <> '' then
      Exit;
  end;
end;

class function TObservabilityCopy.ExtractSql(AData: TJSONObject): string;
begin
  Result := PickString(AData, ['sql', 'db.statement', 'db.query', 'statement', 'SQL']);
end;

class function TObservabilityCopy.ExtractMethod(AData: TJSONObject): string;
begin
  Result := PickString(AData, ['http.method', 'method', 'Method']);
  if Result = '' then
    Result := 'GET';
end;

class function TObservabilityCopy.ExtractUrlOrPath(AData: TJSONObject): string;
begin
  Result := PickString(AData, ['http.url', 'url', 'Path', 'path']);
end;

class function TObservabilityCopy.ExtractStack(AData: TJSONObject): string;
begin
  Result := PickString(AData, ['stack', 'exceptionStack', 'exception.stacktrace', 'stackTrace']);
end;

class function TObservabilityCopy.BuildCurl(AData: TJSONObject; const AHost: string): string;
var
  Method: string;
  Url: string;
  Host: string;
  Body: string;
begin
  Method := ExtractMethod(AData);
  Url := ExtractUrlOrPath(AData);
  Host := AHost.TrimRight(['/']);
  if Host = '' then
    Host := 'http://localhost';

  if Url = '' then
    Url := Host + '/'
  else if Url.StartsWith('/') then
    Url := Host + Url
  else if not (Url.StartsWith('http://', True) or Url.StartsWith('https://', True)) then
    Url := Host + '/' + Url;

  Result := Format('curl -X %s "%s"', [Method, StringReplace(Url, '"', '\"', [rfReplaceAll])]);

  Body := PickString(AData, ['body', 'request.body']);
  if Body <> '' then
    Result := Result + ' --data-raw "' + StringReplace(Body, '"', '\"', [rfReplaceAll]) + '"';
end;

end.
