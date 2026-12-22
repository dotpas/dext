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
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-22                                                      }
{                                                                           }
{  Identity provider: login, TOTP second factor, lockout, confirmed-email   }
{  account linking, refresh-token rotation, and strict redirect URIs.       }
{                                                                           }
{***************************************************************************}
unit Dext.Identity.Provider;

interface

uses
  System.SysUtils,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Outcome of a login, second-factor, or refresh call.</summary>
  TIdentityLoginResult = record
    /// <summary>True when access and refresh tokens were issued.</summary>
    Ok: Boolean;
    /// <summary>True when the password was accepted and a TOTP code is still required.</summary>
    NeedsTwoFactor: Boolean;
    /// <summary>True when the account is locked after too many failed attempts.</summary>
    Locked: Boolean;
    /// <summary>Pending ticket that CompleteTwoFactor must present. Empty otherwise.</summary>
    PendingTicket: string;
    /// <summary>HS256 access token. Empty until the second factor succeeds.</summary>
    AccessToken: string;
    /// <summary>Opaque refresh token. Empty until the second factor succeeds.</summary>
    RefreshToken: string;
    /// <summary>Machine-readable error code, for example invalid_credentials.</summary>
    ErrorCode: string;
    /// <summary>Human-readable error. Callers that render HTML must encode it.</summary>
    ErrorMessage: string;
  end;

  /// <summary>
  ///   In-process identity provider. Pass the same StoreDirectory to every
  ///   instance that shares users and refresh tokens.
  /// </summary>
  TIdentityProvider = class
  private
    FSecretKey: string;
    FStoreDirectory: string;
    FLock: TObject;
    FUsers: IDictionary<string, string>;
    FPending: IDictionary<string, string>;
    FClients: IDictionary<string, string>;
    FClientSecrets: IDictionary<string, string>;
    FMaxFailures: Integer;
    FLockoutMinutes: Integer;
    function UserPath(const AEmail: string): string;
    function TokenPath(const ATokenHash: string): string;
    function ClientPath(const AClientId: string): string;
    function ClientSecretPath(const AClientId: string): string;
    function LockPath: string;
    function HashSecret(const AValue, ASalt: string): string;
    function HashToken(const AToken: string): string;
    function ConstantEqual(const ALeft, ARight: string): Boolean;
    function LoadUser(const AEmail: string; out ARecord: string): Boolean;
    procedure SaveUser(const AEmail, ARecord: string);
    function Field(const ARecord, AName: string): string;
    function SetField(const ARecord, AName, AValue: string): string;
    function IssueTokens(const AEmail, AClientId: string): TIdentityLoginResult;
    function CurrentTotp(const ASecret: string; AUnixStep: Int64): string;
    function TotpMatches(const ASecret, ACode: string; out AStep: Int64): Boolean;
    function AcquireStoreLock: TObject;
    procedure ReleaseStoreLock(ALock: TObject);
    procedure RegisterFailure(var ARecord: string);
    function IsLocked(const ARecord: string): Boolean;
    function EmailAllowed(const AEmail: string): Boolean;
    procedure WriteStoreText(const APath, AText: string);
  public
    /// <summary>
    ///   Creates a provider. AStoreDirectory empty keeps state in memory.
    ///   A non-empty directory shares users and refresh tokens across instances.
    /// </summary>
    constructor Create(const ASecretKey: string; const AStoreDirectory: string = '');
    destructor Destroy; override;

    /// <summary>Registers a user. The email starts unconfirmed.</summary>
    function RegisterUser(const AEmail, APassword: string): Boolean;
    /// <summary>Marks the email confirmed. Linking requires this flag.</summary>
    function ConfirmEmail(const AEmail: string): Boolean;
    /// <summary>
    ///   Enables TOTP. Returns the Base32 secret. Password login then returns
    ///   NeedsTwoFactor and does not issue tokens.
    /// </summary>
    function EnableTwoFactor(const AEmail: string): string;
    /// <summary>Returns the current TOTP code for ASecret. Used by tests and authenticators.</summary>
    function TotpCode(const ASecret: string): string;

    /// <summary>
    ///   Checks email and password. When two-factor is enabled, Ok stays False
    ///   and PendingTicket must be completed with CompleteTwoFactor.
    ///   Instances that share StoreDirectory take the directory lock, so the
    ///   failure counter and TOTP reuse check stay consistent across instances.
    ///   AClientId, when present, is stored on the refresh token and on the
    ///   access token as client_id.
    /// </summary>
    function Login(const AEmail, APassword: string; const AClientId: string = ''): TIdentityLoginResult;
    /// <summary>
    ///   Completes login with a TOTP code. Wrong codes count toward lockout.
    ///   The same code is accepted at most once, including across instances
    ///   that share StoreDirectory.
    /// </summary>
    function CompleteTwoFactor(const APendingTicket, ACode: string): TIdentityLoginResult;

    /// <summary>
    ///   Links an external subject to an existing account only when that
    ///   account email is confirmed.
    /// </summary>
    function LinkExternal(const AEmail, AProvider, ASubject: string): Boolean;

    /// <summary>
    ///   Registers an OAuth client and its exact redirect URIs, separated by spaces.
    ///   Disk files are named from a hash of the client id, so a client id cannot
    ///   collide with another client's secret file.
    /// </summary>
    procedure RegisterClient(const AClientId, ARedirectUris: string);
    /// <summary>True when RegisterClient stored this client id.</summary>
    function ClientRegistered(const AClientId: string): Boolean;
    /// <summary>True only when ARedirectUri matches a registered URI exactly.</summary>
    function RedirectUriAllowed(const AClientId, ARedirectUri: string): Boolean;
    /// <summary>Stores the client secret used by client credentials and introspection.</summary>
    procedure RegisterClientSecret(const AClientId, ASecret: string);
    /// <summary>True when this client has a stored secret.</summary>
    function ClientHasSecret(const AClientId: string): Boolean;
    /// <summary>Constant-time check of the stored client secret.</summary>
    function ClientSecretMatches(const AClientId, ASecret: string): Boolean;
    /// <summary>
    ///   True when the refresh token is unused. AEmail is the subject and
    ///   ABoundClient is the client that received the token, or empty when the
    ///   login was not issued for a client. Does not consume the token.
    /// </summary>
    function InspectRefresh(const ARefreshToken: string; out AEmail, ABoundClient: string): Boolean;
    /// <summary>HS256 access token whose subject is the client id.</summary>
    function IssueClientAccess(const AClientId: string): string;

    /// <summary>
    ///   Rotates a refresh token. The presented token is consumed. A second
    ///   use of the same token fails, including across instances that share
    ///   StoreDirectory. The store path is normalized, so /x and /x/. share
    ///   one lock. A busy lock waits until the holder releases it.
    /// </summary>
    function RotateRefresh(const ARefreshToken: string; const AClientId: string = ''): TIdentityLoginResult;

    /// <summary>HTML login page. AError is HTML-encoded before it is written.</summary>
    function LoginPageHtml(const AError: string): string;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Hash,
  System.IOUtils,
  System.SyncObjs,
{$IFDEF POSIX}
  Posix.Base,
  Posix.Fcntl,
  Posix.SysStat,
  Posix.SysTypes,
  Posix.Unistd,
{$ENDIF}
  Dext.Auth.JWT,
  Dext.Http.Safety,
  Dext.Security.Csprng;

var
  StoreGates: TDictionary<string, TCriticalSection>;
  StoreGatesGuard: TCriticalSection;

function NormalizeStoreDirectory(const ADirectory: string): string;
begin
  Result := '';
  if ADirectory = '' then
    Exit;
  Result := ExcludeTrailingPathDelimiter(TPath.GetFullPath(ADirectory));
end;

{$IFDEF POSIX}
const
  LockExclusive = 2;
  LockUnlock = 8;

function posix_flock(fd: Integer; operation: Integer): Integer; cdecl;
  external libc name 'flock';
{$ENDIF}

procedure RestrictStorePath(const APath: string; ADirectory: Boolean);
{$IFDEF POSIX}
var
  Utf8: UTF8String;
  Mode: Integer;
{$ENDIF}
begin
{$IFDEF POSIX}
  Utf8 := UTF8String(APath);
  if ADirectory then
    Mode := S_IRUSR or S_IWUSR or S_IXUSR
  else
    Mode := S_IRUSR or S_IWUSR;
  chmod(MarshaledAString(Utf8), Mode);
{$ENDIF}
end;

function GateForStore(const ADirectory: string): TCriticalSection;
var
  Key: string;
begin
  Key := LowerCase(NormalizeStoreDirectory(ADirectory));
  StoreGatesGuard.Enter;
  try
    if not StoreGates.TryGetValue(Key, Result) then
    begin
      Result := TCriticalSection.Create;
      StoreGates.Add(Key, Result);
    end;
  finally
    StoreGatesGuard.Leave;
  end;
end;

type
  TStoreLock = class
  public
    Stream: TFileStream;
    Gate: TCriticalSection;
    destructor Destroy; override;
  end;

destructor TStoreLock.Destroy;
begin
  Stream.Free;
  inherited;
end;

function BytesToHex(const ABytes: TBytes): string;
const
  Digits: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');
var
  i: Integer;
begin
  SetLength(Result, Length(ABytes) * 2);
  for i := 0 to High(ABytes) do
  begin
    Result[2 * i + 1] := Digits[ABytes[i] shr 4];
    Result[2 * i + 2] := Digits[ABytes[i] and $0F];
  end;
end;

function Base32Encode(const ABytes: TBytes): string;
const
  Alphabet: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
var
  Buffer: Integer;
  Bits: Integer;
  i: Integer;
begin
  Result := '';
  Buffer := 0;
  Bits := 0;
  for i := 0 to High(ABytes) do
  begin
    Buffer := (Buffer shl 8) or ABytes[i];
    Inc(Bits, 8);
    while Bits >= 5 do
    begin
      Dec(Bits, 5);
      Result := Result + Alphabet[(Buffer shr Bits) and 31 + 1];
    end;
  end;
  if Bits > 0 then
    Result := Result + Alphabet[(Buffer shl (5 - Bits)) and 31 + 1];
end;

function Base32Decode(const AText: string): TBytes;
var
  Buffer: Integer;
  Bits: Integer;
  i: Integer;
  n: Integer;
  Ch: Char;
  Value: Integer;
begin
  SetLength(Result, 0);
  Buffer := 0;
  Bits := 0;
  n := 0;
  for i := 1 to Length(AText) do
  begin
    Ch := UpCase(AText[i]);
    if (Ch >= 'A') and (Ch <= 'Z') then
      Value := Ord(Ch) - Ord('A')
    else if (Ch >= '2') and (Ch <= '7') then
      Value := Ord(Ch) - Ord('2') + 26
    else
      Continue;
    Buffer := (Buffer shl 5) or Value;
    Inc(Bits, 5);
    if Bits >= 8 then
    begin
      Dec(Bits, 8);
      Inc(n);
      SetLength(Result, n);
      Result[n - 1] := (Buffer shr Bits) and $FF;
    end;
  end;
end;

constructor TIdentityProvider.Create(const ASecretKey, AStoreDirectory: string);
{$IFDEF POSIX}
var
  Utf8: UTF8String;
{$ENDIF}
begin
  inherited Create;
  FSecretKey := ASecretKey;
  FStoreDirectory := NormalizeStoreDirectory(AStoreDirectory);
  FLock := TCriticalSection.Create;
  FUsers := TCollections.CreateDictionary<string, string>;
  FPending := TCollections.CreateDictionary<string, string>;
  FClients := TCollections.CreateDictionary<string, string>;
  FClientSecrets := TCollections.CreateDictionary<string, string>;
  FMaxFailures := 5;
  FLockoutMinutes := 15;
  if FStoreDirectory <> '' then
  begin
{$IFDEF POSIX}
    if not TDirectory.Exists(FStoreDirectory) then
    begin
      Utf8 := UTF8String(FStoreDirectory);
      __mkdir(MarshaledAString(Utf8), S_IRUSR or S_IWUSR or S_IXUSR);
    end;
{$ENDIF}
    TDirectory.CreateDirectory(FStoreDirectory);
    RestrictStorePath(FStoreDirectory, True);
  end;
end;

destructor TIdentityProvider.Destroy;
begin
  TCriticalSection(FLock).Free;
  inherited;
end;

function TIdentityProvider.UserPath(const AEmail: string): string;
begin
  Result := TPath.Combine(FStoreDirectory, 'user-' + HashToken(LowerCase(AEmail)) + '.txt');
end;

function TIdentityProvider.TokenPath(const ATokenHash: string): string;
begin
  Result := TPath.Combine(FStoreDirectory, 'rt-' + ATokenHash + '.txt');
end;

function TIdentityProvider.ClientPath(const AClientId: string): string;
begin
  Result := TPath.Combine(FStoreDirectory, 'client-' + HashToken('client:' + AClientId) + '.txt');
end;

function TIdentityProvider.ClientSecretPath(const AClientId: string): string;
begin
  Result := TPath.Combine(FStoreDirectory, 'secret-' + HashToken('secret:' + AClientId) + '.txt');
end;

function TIdentityProvider.LockPath: string;
begin
  Result := TPath.Combine(FStoreDirectory, 'idp.lock');
end;

function TIdentityProvider.HashSecret(const AValue, ASalt: string): string;
var
  Bytes: TBytes;
  i: Integer;
begin
  Bytes := THashSHA2.GetHMACAsBytes(ASalt + ':' + AValue, FSecretKey);
  for i := 1 to 2000 do
    Bytes := THashSHA2.GetHMACAsBytes(Bytes, TEncoding.UTF8.GetBytes(FSecretKey));
  Result := BytesToHex(Bytes);
end;

function TIdentityProvider.HashToken(const AToken: string): string;
begin
  Result := BytesToHex(THashSHA2.GetHashBytes(AToken));
end;

function TIdentityProvider.ConstantEqual(const ALeft, ARight: string): Boolean;
var
  i: Integer;
  Diff: Integer;
begin
  if Length(ALeft) <> Length(ARight) then
    Exit(False);
  Diff := 0;
  for i := 1 to Length(ALeft) do
    Diff := Diff or (Ord(ALeft[i]) xor Ord(ARight[i]));
  Result := Diff = 0;
end;

function TIdentityProvider.Field(const ARecord, AName: string): string;
var
  Parts: TArray<string>;
  i: Integer;
  Pair: string;
  Eq: Integer;
begin
  Result := '';
  Parts := ARecord.Split(['|']);
  for i := 0 to High(Parts) do
  begin
    Pair := Parts[i];
    Eq := Pair.IndexOf('=');
    if (Eq > 0) and SameText(Pair.Substring(0, Eq), AName) then
      Exit(Pair.Substring(Eq + 1));
  end;
end;

function TIdentityProvider.SetField(const ARecord, AName, AValue: string): string;
var
  Parts: TArray<string>;
  i: Integer;
  Pair: string;
  Eq: Integer;
  Found: Boolean;
begin
  Parts := ARecord.Split(['|']);
  Found := False;
  Result := '';
  for i := 0 to High(Parts) do
  begin
    Pair := Parts[i];
    Eq := Pair.IndexOf('=');
    if (Eq > 0) and SameText(Pair.Substring(0, Eq), AName) then
    begin
      Pair := AName + '=' + AValue;
      Found := True;
    end;
    if Result <> '' then
      Result := Result + '|';
    Result := Result + Pair;
  end;
  if not Found then
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + AName + '=' + AValue;
  end;
end;

function TIdentityProvider.LoadUser(const AEmail: string; out ARecord: string): Boolean;
var
  Path: string;
begin
  ARecord := '';
  if FStoreDirectory <> '' then
  begin
    Path := UserPath(AEmail);
    if not TFile.Exists(Path) then
      Exit(False);
    ARecord := TFile.ReadAllText(Path, TEncoding.UTF8);
    Exit(ARecord <> '');
  end;
  Result := FUsers.TryGetValue(LowerCase(AEmail), ARecord);
end;

procedure TIdentityProvider.SaveUser(const AEmail, ARecord: string);
begin
  if FStoreDirectory <> '' then
    WriteStoreText(UserPath(AEmail), ARecord)
  else
    FUsers.AddOrSetValue(LowerCase(AEmail), ARecord);
end;

function TIdentityProvider.EmailAllowed(const AEmail: string): Boolean;
var
  i: Integer;
  Ch: Char;
begin
  Result := False;
  if AEmail = '' then
    Exit;
  for i := 1 to Length(AEmail) do
  begin
    Ch := AEmail[i];
    if (Ch < #32) or (Ch = '|') or (Ch = '"') or (Ch = '\') or
      (Ch = '{') or (Ch = '}') or (Ch = '[') or (Ch = ']') then
      Exit;
  end;
  Result := True;
end;

procedure TIdentityProvider.WriteStoreText(const APath, AText: string);
{$IFDEF POSIX}
var
  Utf8: UTF8String;
  Bytes: TBytes;
  Fd: Integer;
  Written: Integer;
  Offset: Integer;
{$ENDIF}
begin
{$IFDEF POSIX}
  Utf8 := UTF8String(APath);
  Bytes := TEncoding.UTF8.GetBytes(AText);
  Fd := open(MarshaledAString(Utf8), O_WRONLY or O_CREAT or O_TRUNC,
    S_IRUSR or S_IWUSR);
  if Fd < 0 then
    raise EFCreateError.CreateFmt('Cannot create identity store file %s', [APath]);
  try
    if fchmod(Fd, S_IRUSR or S_IWUSR) <> 0 then
      raise EFCreateError.CreateFmt('Cannot restrict identity store file %s', [APath]);
    Offset := 0;
    while Offset < Length(Bytes) do
    begin
      Written := __write(Fd, @Bytes[Offset], Length(Bytes) - Offset);
      if Written <= 0 then
        raise EFCreateError.CreateFmt('Cannot write identity store file %s', [APath]);
      Inc(Offset, Written);
    end;
  finally
    __close(Fd);
  end;
{$ELSE}
  TFile.WriteAllText(APath, AText, TEncoding.UTF8);
{$ENDIF}
end;

function TIdentityProvider.AcquireStoreLock: TObject;
var
  StoreLock: TStoreLock;
  Path: string;
  Opened: Boolean;
begin
  StoreLock := TStoreLock.Create;
  if FStoreDirectory <> '' then
    StoreLock.Gate := GateForStore(FStoreDirectory)
  else
    StoreLock.Gate := TCriticalSection(FLock);
  StoreLock.Gate.Enter;
  try
    if FStoreDirectory <> '' then
    begin
      Path := LockPath;
      if not TFile.Exists(Path) then
        WriteStoreText(Path, 'lock');
      Opened := False;
      while not Opened do
      begin
        try
          StoreLock.Stream := TFileStream.Create(Path, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
          if posix_flock(Integer(StoreLock.Stream.Handle), LockExclusive) <> 0 then
          begin
            StoreLock.Stream.Free;
            StoreLock.Stream := nil;
            TThread.Sleep(10);
            Continue;
          end;
{$ENDIF}
          Opened := True;
        except
          on E: EFOpenError do
            TThread.Sleep(10);
        end;
      end;
    end;
  except
    StoreLock.Gate.Leave;
    StoreLock.Free;
    raise;
  end;
  Result := StoreLock;
end;

procedure TIdentityProvider.ReleaseStoreLock(ALock: TObject);
var
  StoreLock: TStoreLock;
begin
  StoreLock := TStoreLock(ALock);
{$IFDEF POSIX}
  if StoreLock.Stream <> nil then
    posix_flock(Integer(StoreLock.Stream.Handle), LockUnlock);
{$ENDIF}
  StoreLock.Stream.Free;
  StoreLock.Stream := nil;
  StoreLock.Gate.Leave;
  StoreLock.Free;
end;

function TIdentityProvider.IsLocked(const ARecord: string): Boolean;
var
  UntilText: string;
  UntilTime: TDateTime;
begin
  UntilText := Field(ARecord, 'lock');
  if UntilText = '' then
    Exit(False);
  UntilTime := UnixToDateTime(StrToInt64Def(UntilText, 0), False);
  Result := UntilTime > Now;
end;

procedure TIdentityProvider.RegisterFailure(var ARecord: string);
var
  Failures: Integer;
begin
  Failures := StrToIntDef(Field(ARecord, 'fail'), 0) + 1;
  ARecord := SetField(ARecord, 'fail', IntToStr(Failures));
  if Failures >= FMaxFailures then
    ARecord := SetField(ARecord, 'lock',
      IntToStr(DateTimeToUnix(IncMinute(Now, FLockoutMinutes), False)));
end;

function TIdentityProvider.RegisterUser(const AEmail, APassword: string): Boolean;
var
  RecordText: string;
  Salt: string;
  Existing: string;
begin
  Result := False;
  if (AEmail = '') or (APassword = '') or not EmailAllowed(AEmail) then
    Exit;
  if LoadUser(AEmail, Existing) then
    Exit;
  Salt := RandomString(16);
  RecordText := 'email=' + LowerCase(AEmail) +
    '|salt=' + Salt +
    '|hash=' + HashSecret(APassword, Salt) +
    '|confirmed=0|totp=|fail=0|lock=|links=';
  SaveUser(AEmail, RecordText);
  Result := True;
end;

function TIdentityProvider.ConfirmEmail(const AEmail: string): Boolean;
var
  RecordText: string;
begin
  Result := False;
  if not LoadUser(AEmail, RecordText) then
    Exit;
  RecordText := SetField(RecordText, 'confirmed', '1');
  SaveUser(AEmail, RecordText);
  Result := True;
end;

function TIdentityProvider.EnableTwoFactor(const AEmail: string): string;
var
  RecordText: string;
  Secret: string;
begin
  Result := '';
  if not LoadUser(AEmail, RecordText) then
    Exit;
  Secret := Base32Encode(RandomBytes(20));
  RecordText := SetField(RecordText, 'totp', Secret);
  SaveUser(AEmail, RecordText);
  Result := Secret;
end;

function TIdentityProvider.CurrentTotp(const ASecret: string; AUnixStep: Int64): string;
var
  Key: TBytes;
  Msg: TBytes;
  Hmac: TBytes;
  Offset: Integer;
  Bin: Integer;
  Otp: Integer;
begin
  Key := Base32Decode(ASecret);
  SetLength(Msg, 8);
  Msg[0] := Byte(AUnixStep shr 56);
  Msg[1] := Byte(AUnixStep shr 48);
  Msg[2] := Byte(AUnixStep shr 40);
  Msg[3] := Byte(AUnixStep shr 32);
  Msg[4] := Byte(AUnixStep shr 24);
  Msg[5] := Byte(AUnixStep shr 16);
  Msg[6] := Byte(AUnixStep shr 8);
  Msg[7] := Byte(AUnixStep);
  Hmac := THashSHA1.GetHMACAsBytes(Msg, Key);
  Offset := Hmac[High(Hmac)] and $0F;
  Bin := ((Hmac[Offset] and $7F) shl 24) or
    (Hmac[Offset + 1] shl 16) or
    (Hmac[Offset + 2] shl 8) or
    Hmac[Offset + 3];
  Otp := Bin mod 1000000;
  Result := Format('%.6d', [Otp]);
end;

function TIdentityProvider.TotpCode(const ASecret: string): string;
begin
  Result := CurrentTotp(ASecret, DateTimeToUnix(Now, False) div 30);
end;

function TIdentityProvider.TotpMatches(const ASecret, ACode: string; out AStep: Int64): Boolean;
var
  Step: Int64;
  i: Integer;
begin
  Result := False;
  AStep := -1;
  Step := DateTimeToUnix(Now, False) div 30;
  for i := -1 to 1 do
    if ConstantEqual(CurrentTotp(ASecret, Step + i), ACode) then
    begin
      AStep := Step + i;
      Exit(True);
    end;
end;

function TIdentityProvider.IssueTokens(const AEmail, AClientId: string): TIdentityLoginResult;
var
  Handler: IJwtTokenHandler;
  Refresh: string;
  Hash: string;
begin
  Result.Ok := True;
  Result.NeedsTwoFactor := False;
  Result.Locked := False;
  Result.PendingTicket := '';
  Result.ErrorCode := '';
  Result.ErrorMessage := '';
  Handler := TJwtTokenHandler.Create(FSecretKey, 'dext-idp', 'dext', 15);
  if AClientId <> '' then
    Result.AccessToken := Handler.GenerateToken([
      TClaim.Create('sub', LowerCase(AEmail)),
      TClaim.Create('email', LowerCase(AEmail)),
      TClaim.Create('client_id', AClientId)
    ])
  else
    Result.AccessToken := Handler.GenerateToken([
      TClaim.Create('sub', LowerCase(AEmail)),
      TClaim.Create('email', LowerCase(AEmail))
    ]);
  Refresh := RandomString(32);
  Result.RefreshToken := Refresh;
  Hash := HashToken(Refresh);
  if FStoreDirectory <> '' then
    WriteStoreText(TokenPath(Hash), LowerCase(AEmail) + '|0|' + AClientId)
  else
    FPending.AddOrSetValue('rt:' + Hash, LowerCase(AEmail) + '|0|' + AClientId);
end;

function TIdentityProvider.Login(const AEmail, APassword, AClientId: string): TIdentityLoginResult;
var
  RecordText: string;
  Salt: string;
  Ticket: string;
  StoreLock: TObject;
begin

  Result.Ok := False;
  Result.NeedsTwoFactor := False;
  Result.Locked := False;
  Result.PendingTicket := '';
  Result.AccessToken := '';
  Result.RefreshToken := '';
  Result.ErrorCode := 'invalid_credentials';
  Result.ErrorMessage := 'Invalid email or password';
  if not EmailAllowed(AEmail) then
    Exit;
  StoreLock := AcquireStoreLock;
  if StoreLock = nil then
  begin
    Result.ErrorCode := 'store_busy';
    Result.ErrorMessage := 'Identity store is busy';
    Exit;
  end;
  try
    if not LoadUser(AEmail, RecordText) then
      Exit;
    if IsLocked(RecordText) then
    begin
      Result.Locked := True;
      Result.ErrorCode := 'locked';
      Result.ErrorMessage := 'Account locked';
      Exit;
    end;
    Salt := Field(RecordText, 'salt');
    if not ConstantEqual(Field(RecordText, 'hash'), HashSecret(APassword, Salt)) then
    begin
      RegisterFailure(RecordText);
      SaveUser(AEmail, RecordText);
      if IsLocked(RecordText) then
      begin
        Result.Locked := True;
        Result.ErrorCode := 'locked';
        Result.ErrorMessage := 'Account locked';
      end;
      Exit;
    end;
    if Field(RecordText, 'totp') <> '' then
    begin
      Ticket := RandomString(24);
      FPending.AddOrSetValue(Ticket, LowerCase(AEmail) + '|' + AClientId);
      if FStoreDirectory <> '' then
        WriteStoreText(TPath.Combine(FStoreDirectory, 'pending-' + Ticket + '.txt'),
          LowerCase(AEmail) + '|' + AClientId);
      Result.NeedsTwoFactor := True;
      Result.PendingTicket := Ticket;
      Result.ErrorCode := '';
      Result.ErrorMessage := '';
      Exit;
    end;
    RecordText := SetField(RecordText, 'fail', '0');
    SaveUser(AEmail, RecordText);
    Result := IssueTokens(AEmail, AClientId);
  finally
    ReleaseStoreLock(StoreLock);
  end;
end;

function TIdentityProvider.CompleteTwoFactor(const APendingTicket, ACode: string): TIdentityLoginResult;
var
  Pending: string;
  Email: string;
  ClientId: string;
  RecordText: string;
  Path: string;
  Step: Int64;
  LastStep: Int64;
  Parts: TArray<string>;
  StoreLock: TObject;
begin
  Result.Ok := False;
  Result.NeedsTwoFactor := False;
  Result.Locked := False;
  Result.PendingTicket := '';
  Result.AccessToken := '';
  Result.RefreshToken := '';
  Result.ErrorCode := 'invalid_code';
  Result.ErrorMessage := 'Invalid authentication code';
  StoreLock := AcquireStoreLock;
  if StoreLock = nil then
  begin
    Result.ErrorCode := 'store_busy';
    Result.ErrorMessage := 'Identity store is busy';
    Exit;
  end;
  try
    Pending := '';
    if not FPending.TryGetValue(APendingTicket, Pending) then
    begin
      if FStoreDirectory <> '' then
      begin
        Path := TPath.Combine(FStoreDirectory, 'pending-' + APendingTicket + '.txt');
        if TFile.Exists(Path) then
          Pending := TFile.ReadAllText(Path, TEncoding.UTF8);
      end;
    end;
    if Pending = '' then
      Exit;
    Parts := Pending.Split(['|']);
    Email := Parts[0];
    ClientId := '';
    if Length(Parts) > 1 then
      ClientId := Parts[1];
    if Email = '' then
      Exit;
    if not LoadUser(Email, RecordText) then
      Exit;
    if IsLocked(RecordText) then
    begin
      Result.Locked := True;
      Result.ErrorCode := 'locked';
      Result.ErrorMessage := 'Account locked';
      Exit;
    end;
    if not TotpMatches(Field(RecordText, 'totp'), ACode, Step) then
    begin
      RegisterFailure(RecordText);
      SaveUser(Email, RecordText);
      if IsLocked(RecordText) then
      begin
        Result.Locked := True;
        Result.ErrorCode := 'locked';
        Result.ErrorMessage := 'Account locked';
      end;
      Exit;
    end;
    LastStep := StrToInt64Def(Field(RecordText, 'totpstep'), -1);
    if Step <= LastStep then
    begin
      RegisterFailure(RecordText);
      SaveUser(Email, RecordText);
      if IsLocked(RecordText) then
      begin
        Result.Locked := True;
        Result.ErrorCode := 'locked';
        Result.ErrorMessage := 'Account locked';
      end;
      Exit;
    end;
    FPending.Remove(APendingTicket);
    if FStoreDirectory <> '' then
    begin
      Path := TPath.Combine(FStoreDirectory, 'pending-' + APendingTicket + '.txt');
      if TFile.Exists(Path) then
        TFile.Delete(Path);
    end;
    RecordText := SetField(RecordText, 'fail', '0');
    RecordText := SetField(RecordText, 'totpstep', IntToStr(Step));
    SaveUser(Email, RecordText);
    Result := IssueTokens(Email, ClientId);
  finally
    ReleaseStoreLock(StoreLock);
  end;
end;

function TIdentityProvider.LinkExternal(const AEmail, AProvider, ASubject: string): Boolean;
var
  RecordText: string;
  Links: string;
begin
  Result := False;
  if not LoadUser(AEmail, RecordText) then
    Exit;
  if Field(RecordText, 'confirmed') <> '1' then
    Exit;
  Links := Field(RecordText, 'links');
  if Links <> '' then
    Links := Links + ',';
  Links := Links + AProvider + ':' + ASubject;
  RecordText := SetField(RecordText, 'links', Links);
  SaveUser(AEmail, RecordText);
  Result := True;
end;

procedure TIdentityProvider.RegisterClient(const AClientId, ARedirectUris: string);
begin
  FClients.AddOrSetValue(AClientId, ARedirectUris);
  if FStoreDirectory <> '' then
    WriteStoreText(ClientPath(AClientId), ARedirectUris);
end;

function TIdentityProvider.ClientRegistered(const AClientId: string): Boolean;
var
  Uris: string;
begin
  Result := False;
  if AClientId = '' then
    Exit;
  if FClients.TryGetValue(AClientId, Uris) then
    Exit(True);
  if FStoreDirectory = '' then
    Exit;
  Result := TFile.Exists(ClientPath(AClientId));
end;

function TIdentityProvider.RedirectUriAllowed(const AClientId, ARedirectUri: string): Boolean;
var
  Uris: string;
  Parts: TArray<string>;
  i: Integer;
  Path: string;
begin
  Result := False;
  if not FClients.TryGetValue(AClientId, Uris) then
  begin
    if FStoreDirectory = '' then
      Exit;
    Path := ClientPath(AClientId);
    if not TFile.Exists(Path) then
      Exit;
    Uris := TFile.ReadAllText(Path, TEncoding.UTF8);
  end;
  Parts := Uris.Split([' ']);
  for i := 0 to High(Parts) do
    if Parts[i] = ARedirectUri then
      Exit(True);
end;

procedure TIdentityProvider.RegisterClientSecret(const AClientId, ASecret: string);
begin
  if (AClientId = '') or (ASecret = '') then
    Exit;
  FClientSecrets.AddOrSetValue(AClientId, ASecret);
  if FStoreDirectory <> '' then
    WriteStoreText(ClientSecretPath(AClientId), ASecret);
end;

function TIdentityProvider.ClientHasSecret(const AClientId: string): Boolean;
var
  Secret: string;
  Path: string;
begin
  Result := False;
  if AClientId = '' then
    Exit;
  if FClientSecrets.TryGetValue(AClientId, Secret) then
    Exit(Secret <> '');
  if FStoreDirectory = '' then
    Exit;
  Path := ClientSecretPath(AClientId);
  Result := TFile.Exists(Path) and (TFile.ReadAllText(Path, TEncoding.UTF8) <> '');
end;

function TIdentityProvider.ClientSecretMatches(const AClientId, ASecret: string): Boolean;
var
  Stored: string;
  Path: string;
begin
  Result := False;
  if not FClientSecrets.TryGetValue(AClientId, Stored) then
  begin
    if FStoreDirectory = '' then
      Exit;
    Path := ClientSecretPath(AClientId);
    if not TFile.Exists(Path) then
      Exit;
    Stored := TFile.ReadAllText(Path, TEncoding.UTF8);
  end;
  Result := (Stored <> '') and ConstantEqual(Stored, ASecret);
end;

function TIdentityProvider.InspectRefresh(const ARefreshToken: string;
  out AEmail, ABoundClient: string): Boolean;
var
  Hash: string;
  Path: string;
  Payload: string;
  Parts: TArray<string>;
  Used: string;
begin
  Result := False;
  AEmail := '';
  ABoundClient := '';
  if ARefreshToken = '' then
    Exit;
  Hash := HashToken(ARefreshToken);
  Payload := '';
  if FStoreDirectory <> '' then
  begin
    Path := TokenPath(Hash);
    if TFile.Exists(Path) then
      Payload := TFile.ReadAllText(Path, TEncoding.UTF8);
  end
  else
    FPending.TryGetValue('rt:' + Hash, Payload);
  if Payload = '' then
    Exit;
  Parts := Payload.Split(['|']);
  AEmail := Parts[0];
  Used := '';
  if Length(Parts) > 1 then
    Used := Parts[1];
  if Length(Parts) > 2 then
    ABoundClient := Parts[2];
  if (Used = '1') or (AEmail = '') then
  begin
    AEmail := '';
    ABoundClient := '';
    Exit;
  end;
  Result := True;
end;

function TIdentityProvider.IssueClientAccess(const AClientId: string): string;
var
  Handler: IJwtTokenHandler;
begin
  Handler := TJwtTokenHandler.Create(FSecretKey, 'dext-idp', 'dext', 15);
  Result := Handler.GenerateToken([
    TClaim.Create('sub', AClientId),
    TClaim.Create('client_id', AClientId)
  ]);
end;

function TIdentityProvider.RotateRefresh(const ARefreshToken, AClientId: string): TIdentityLoginResult;
var
  StoreLock: TObject;
  Hash: string;
  Path: string;
  Payload: string;
  Email: string;
  Used: string;
  BoundClient: string;
  Parts: TArray<string>;
begin
  Result.Ok := False;
  Result.NeedsTwoFactor := False;
  Result.Locked := False;
  Result.PendingTicket := '';
  Result.AccessToken := '';
  Result.RefreshToken := '';
  Result.ErrorCode := 'invalid_refresh';
  Result.ErrorMessage := 'Invalid refresh token';
  Hash := HashToken(ARefreshToken);
  StoreLock := nil;
  try
    StoreLock := AcquireStoreLock;
    if StoreLock = nil then
      Exit;
    Payload := '';
    if FStoreDirectory <> '' then
    begin
      Path := TokenPath(Hash);
      if TFile.Exists(Path) then
        Payload := TFile.ReadAllText(Path, TEncoding.UTF8);
    end
    else
      FPending.TryGetValue('rt:' + Hash, Payload);
    if Payload = '' then
      Exit;
    Parts := Payload.Split(['|']);
    Email := Parts[0];
    Used := '';
    BoundClient := '';
    if Length(Parts) > 1 then
      Used := Parts[1];
    if Length(Parts) > 2 then
      BoundClient := Parts[2];
    if Used = '1' then
      Exit;
    if (BoundClient <> '') and (BoundClient <> AClientId) then
      Exit;
    if FStoreDirectory <> '' then
      WriteStoreText(TokenPath(Hash), Email + '|1|' + BoundClient)
    else
      FPending.AddOrSetValue('rt:' + Hash, Email + '|1|' + BoundClient);
    Result := IssueTokens(Email, BoundClient);
  finally
    if StoreLock <> nil then
      ReleaseStoreLock(StoreLock);
  end;
end;

function TIdentityProvider.LoginPageHtml(const AError: string): string;
begin
  Result :=
    '<!DOCTYPE html><html><body><h1>Sign in</h1>';
  if AError <> '' then
    Result := Result + '<p class="error">' + HtmlEncode(AError) + '</p>';
  Result := Result +
    '<form method="post" action="/idp/login">' +
    '<input name="email" type="email">' +
    '<input name="password" type="password">' +
    '<button type="submit">Sign in</button></form></body></html>';
end;

initialization
  StoreGates := TDictionary<string, TCriticalSection>.Create;
  StoreGatesGuard := TCriticalSection.Create;

finalization
  StoreGates.Free;
  StoreGatesGuard.Free;

end.
