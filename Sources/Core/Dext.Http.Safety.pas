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
{  Created: 2026-12-22                                                      }
{                                                                           }
{  HTTP response header, query-string, HTML and download-name guards.       }
{                                                                           }
{***************************************************************************}
unit Dext.Http.Safety;

interface

const
  /// <summary>Maximum query pairs accepted from one request.</summary>
  MaxQueryPairs = 64;
  /// <summary>Maximum decoded query key or value length in characters.</summary>
  MaxQueryValueChars = 4096;

/// <summary>
///   True when AName or AValue contains CR, LF or NUL and must not be written
///   as an HTTP header.
/// </summary>
function HeaderHasCtl(const AName, AValue: string): Boolean;

/// <summary>
///   Returns AValue with CR, LF and NUL removed. Used when a header must still
///   be sent after stripping injection characters.
/// </summary>
function StripHeaderCtl(const AValue: string): string;

/// <summary>
///   Sanitizes a download file name for Content-Disposition.
/// </summary>
function SafeDownloadFileName(const AName: string): string;

/// <summary>HTML-encodes text for login pages and Swagger titles.</summary>
function HtmlEncode(const AText: string): string;

/// <summary>
///   Encodes a string for embedding in a double-quoted JavaScript literal.
/// </summary>
function JsEncode(const AText: string): string;

/// <summary>
///   True when adding another query pair would exceed MaxQueryPairs, or when
///   the decoded key or value exceeds MaxQueryValueChars. Query parsers keep
///   an oversized pair and continue with the pairs after it, and still stop
///   at MaxQueryPairs.
/// </summary>
function QueryPairRejected(APairCount: Integer; const AKey, AValue: string): Boolean;

implementation

uses
  System.SysUtils;

function HeaderHasCtl(const AName, AValue: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to Length(AName) do
    if (AName[i] = #13) or (AName[i] = #10) or (AName[i] = #0) then
      Exit(True);
  for i := 1 to Length(AValue) do
    if (AValue[i] = #13) or (AValue[i] = #10) or (AValue[i] = #0) then
      Exit(True);
  Result := False;
end;

function StripHeaderCtl(const AValue: string): string;
var
  i, n: Integer;
begin
  SetLength(Result, Length(AValue));
  n := 0;
  for i := 1 to Length(AValue) do
    if (AValue[i] <> #13) and (AValue[i] <> #10) and (AValue[i] <> #0) then
    begin
      Inc(n);
      Result[n] := AValue[i];
    end;
  SetLength(Result, n);
end;

function SafeDownloadFileName(const AName: string): string;
var
  i: Integer;
  Ch: Char;
begin
  Result := StripHeaderCtl(AName);
  for i := 1 to Length(Result) do
  begin
    Ch := Result[i];
    if (Ch = '"') or (Ch = '\') or (Ch = '/') or (Ch = ':') then
      Result[i] := '_';
  end;
  if Result = '' then
    Result := 'download';
end;

function HtmlEncode(const AText: string): string;
var
  i: Integer;
  Ch: Char;
begin
  Result := '';
  for i := 1 to Length(AText) do
  begin
    Ch := AText[i];
    case Ch of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      '''': Result := Result + '&#39;';
    else
      Result := Result + Ch;
    end;
  end;
end;

function JsEncode(const AText: string): string;
var
  i: Integer;
  Ch: Char;
begin
  Result := '';
  for i := 1 to Length(AText) do
  begin
    Ch := AText[i];
    case Ch of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #13: Result := Result + '\r';
      #10: Result := Result + '\n';
      '<': Result := Result + '\u003c';
      '>': Result := Result + '\u003e';
      '&': Result := Result + '\u0026';
    else
      if Ord(Ch) < 32 then
        Result := Result + '\u' + IntToHex(Ord(Ch), 4)
      else
        Result := Result + Ch;
    end;
  end;
end;

function QueryPairRejected(APairCount: Integer; const AKey, AValue: string): Boolean;
begin
  Result := (APairCount >= MaxQueryPairs) or
    (Length(AKey) > MaxQueryValueChars) or
    (Length(AValue) > MaxQueryValueChars);
end;

end.
