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
{  Created: 2025-12-08                                                      }
{                                                                           }
{***************************************************************************}
unit Dext.Auth.JWT;

{$I Dext.inc}

interface

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Classes,
  System.DateUtils,
  System.Hash,
  System.JSON,
  System.NetEncoding,
  System.Rtti,
  System.SysUtils,
  IdGlobal,
  IdHashSHA,
  IdHMAC,
  IdHMACSHA1,
  IdSSLOpenSSL,
  Dext.Core.Span,
  Dext.Collections;

type
  /// <summary>
  ///   Represents a claim (key-value pair) in a JWT token.
  /// </summary>
  TClaim = record
    /// <summary>The type/key of the claim.</summary>
    ClaimType: string;
    /// <summary>The value of the claim.</summary>
    Value: string;
    /// <summary>Creates a new Claim record.</summary>
    constructor Create(const AType, AValue: string);
  end;

  /// <summary>
  ///   JWT token validation result.
  /// </summary>
  TJwtValidationResult = record
    /// <summary>Indicates whether the validation succeeded.</summary>
    IsValid: Boolean;
    /// <summary>Contains the error description if validation failed.</summary>
    ErrorMessage: string;
    /// <summary>Claims extracted from the verified token.</summary>
    Claims: TArray<TClaim>;
  end;

  /// <summary>
  ///   JWT token handler contract, allowing for generation and validation.
  /// </summary>
  IJwtTokenHandler = interface
    ['{A1B2C3D4-E5F6-7A8B-9C0D-1E2F3A4B5C6D}']
    /// <summary>Generates a token with specified claims signed with HMAC-SHA256.</summary>
    function GenerateToken(const AClaims: TArray<TClaim>): string;
    /// <summary>Validates and decodes the given JWT token.</summary>
    function ValidateToken(const AToken: string): TJwtValidationResult;
    /// <summary>Gets the claims of a token without checking signature. Use with caution.</summary>
    function GetClaims(const AToken: string): TArray<TClaim>;
    
    /// <summary>Secret key getter.</summary>
    function GetSecretKey: string;
    /// <summary>Secret key setter.</summary>
    procedure SetSecretKey(const Value: string);
    /// <summary>Issuer getter.</summary>
    function GetIssuer: string;
    /// <summary>Issuer setter.</summary>
    procedure SetIssuer(const Value: string);
    /// <summary>Audience getter.</summary>
    function GetAudience: string;
    /// <summary>Audience setter.</summary>
    procedure SetAudience(const Value: string);
    /// <summary>Expiration time in minutes getter.</summary>
    function GetExpirationMinutes: Integer;
    /// <summary>Expiration time in minutes setter.</summary>
    procedure SetExpirationMinutes(const Value: Integer);
    
    /// <summary>Secret key used to sign and verify tokens.</summary>
    property SecretKey: string read GetSecretKey write SetSecretKey;
    /// <summary>Issuer of the token.</summary>
    property Issuer: string read GetIssuer write SetIssuer;
    /// <summary>Target audience of the token.</summary>
    property Audience: string read GetAudience write SetAudience;
    /// <summary>Token lifespan in minutes.</summary>
    property ExpirationMinutes: Integer read GetExpirationMinutes write SetExpirationMinutes;
  end;

  /// <summary>
  ///   JWT configuration options (Secret, Issuer, Audience, Algorithm, PublicKey).
  /// </summary>
  TJwtOptions = record
  public
    /// <summary>Secret key used for signing and validating HS256 tokens.</summary>
    SecretKey: string;
    /// <summary>Token issuer (iss claim).</summary>
    Issuer: string;
    /// <summary>Token audience (aud claim).</summary>
    Audience: string;
    /// <summary>Token expiration time in minutes.</summary>
    ExpirationMinutes: Integer;
    /// <summary>Algorithm used (HS256, RS256, ES256, PS256).</summary>
    Algorithm: string;
    /// <summary>PEM or JWK public key used to verify RS256, ES256, or PS256.</summary>
    PublicKey: string;
    /// <summary>PEM private key used to issue RS256, ES256, or PS256 tokens.</summary>
    PrivateKey: string;

    /// <summary>Creates default JWT options.</summary>
    class function Create: TJwtOptions; overload; static;
    /// <summary>Creates JWT options with a secret key.</summary>
    class function Create(const ASecretKey: string): TJwtOptions; overload; static;
  end;

  /// <summary>
  ///   Fluent builder for creating TJwtOptions objects.
  /// </summary>
  TJwtOptionsBuilder = record
  private
    FOptions: TJwtOptions;
    FInitialized: Boolean;
    procedure EnsureInitialized(const ASecretKey: string = '');
  public
    /// <summary>Creates a new JWT options builder.</summary>
    class function Create: TJwtOptionsBuilder; overload; static;
    /// <summary>Creates a new JWT options builder with the given secret.</summary>
    class function Create(const ASecretKey: string): TJwtOptionsBuilder; overload; static;
    /// <summary>Sets the secret key.</summary>
    function SecretKey(const ASecret: string): TJwtOptionsBuilder;
    /// <summary>Sets the token issuer.</summary>
    function Issuer(const AIssuer: string): TJwtOptionsBuilder;
    /// <summary>Sets the token audience.</summary>
    function Audience(const AAudience: string): TJwtOptionsBuilder;
    /// <summary>Sets the token expiration in minutes.</summary>
    function ExpirationMinutes(AMinutes: Integer): TJwtOptionsBuilder;
    /// <summary>Sets the signing algorithm.</summary>
    function Algorithm(const AAlg: string): TJwtOptionsBuilder;
    /// <summary>Sets the public key for asymmetric validation.</summary>
    function PublicKey(const APubKey: string): TJwtOptionsBuilder;
    /// <summary>Sets the PEM private key used to issue asymmetric tokens.</summary>
    function PrivateKey(const APrivKey: string): TJwtOptionsBuilder;

    /// <summary>Sets the token issuer (deprecated).</summary>
    function WithIssuer(const AIssuer: string): TJwtOptionsBuilder; deprecated 'Use Issuer instead';
    /// <summary>Sets the token audience (deprecated).</summary>
    function WithAudience(const AAudience: string): TJwtOptionsBuilder; deprecated 'Use Audience instead';
    /// <summary>Sets the token expiration (deprecated).</summary>
    function WithExpirationMinutes(AMinutes: Integer): TJwtOptionsBuilder; deprecated 'Use ExpirationMinutes instead';

    /// <summary>Builds and returns the JWT options.</summary>
    function Build: TJwtOptions;
    /// <summary>Implicit conversion to TJwtOptions.</summary>
    class operator Implicit(const ABuilder: TJwtOptionsBuilder): TJwtOptions;
  end;

  /// <summary>Delegate for configuring JWT options via builder.</summary>
  TJwtBuilderProc = reference to procedure(var Builder: TJwtOptionsBuilder);

  /// <summary>Helper for implicit conversion of TJwtOptions to TValue.</summary>
  TJwtOptionsHelper = record helper for TJwtOptions
  public
    /// <summary>Converts a TJwtOptions instance implicitly to TValue.</summary>
    class operator Implicit(const AValue: TJwtOptions): TValue;
  end;

  /// <summary>
  ///   Default implementation of the JWT token handler using HS256 and RS256.
  /// </summary>
  TJwtTokenHandler = class(TInterfacedObject, IJwtTokenHandler)
  private
    FSecretKey: string;
    FIssuer: string;
    FAudience: string;
    FExpirationMinutes: Integer;
    FAlgorithm: string;
    FPublicKey: string;
    FPrivateKey: string;
    FBase64: TBase64Encoding;
    class function ToBase64Url(const ABase64: string): string; static;

    function Base64UrlEncode(const AInput: string): string;
    function Base64UrlDecode(const AInput: string): string;
    function CreateSignature(const AHeader, APayload: string): string;
    function VerifySignature(const AToken: string): Boolean;
    
    function GetSecretKey: string;
    procedure SetSecretKey(const Value: string);
    function GetIssuer: string;
    procedure SetIssuer(const Value: string);
    function GetAudience: string;
    procedure SetAudience(const Value: string);
    function GetExpirationMinutes: Integer;
    procedure SetExpirationMinutes(const Value: Integer);
  public
    /// <summary>Initializes a new instance of the token handler.</summary>
    constructor Create(const ASecretKey: string; const AIssuer: string = '';
      const AAudience: string = ''; AExpirationMinutes: Integer = 60); overload;
    /// <summary>Initializes a new instance of the token handler with full options.</summary>
    constructor Create(const AOptions: TJwtOptions); overload;
    /// <summary>Destroys the token handler instance.</summary>
    destructor Destroy; override;

    /// <summary>Generates a JWT token with the specified claims.</summary>
    function GenerateToken(const AClaims: TArray<TClaim>): string;
    /// <summary>Validates a JWT token and returns the claims if valid.</summary>
    function ValidateToken(const AToken: string): TJwtValidationResult;
    /// <summary>Extracts claims from a token without full validation.</summary>
    function GetClaims(const AToken: string): TArray<TClaim>;

    /// <summary>Secret key.</summary>
    property SecretKey: string read GetSecretKey write SetSecretKey;
    /// <summary>Token issuer.</summary>
    property Issuer: string read GetIssuer write SetIssuer;
    /// <summary>Token audience.</summary>
    property Audience: string read GetAudience write SetAudience;
    /// <summary>Expiration time in minutes.</summary>
    property ExpirationMinutes: Integer read GetExpirationMinutes write SetExpirationMinutes;
    /// <summary>Algorithm.</summary>
    property Algorithm: string read FAlgorithm write FAlgorithm;
    /// <summary>Public Key.</summary>
    property PublicKey: string read FPublicKey write FPublicKey;
    /// <summary>PEM private key used to issue RS256, ES256, or PS256 tokens.</summary>
    property PrivateKey: string read FPrivateKey write FPrivateKey;
  end;

/// <summary>Factory function returning a fluent builder for TJwtOptions.</summary>
function JwtOptions(const ASecretKey: string = ''): TJwtOptionsBuilder;

implementation

uses
  System.StrUtils
  {$IFDEF POSIX}
  , Posix.Dlfcn
  {$ENDIF}
  ;

function OpenSslSignJwt(const APrivateKeyPem, AAlgorithm, AHeader, APayload: string): string; forward;
function OpenSslVerifyJwt(const APublicKey, AAlgorithm, AHeader, APayload,
  ASignatureB64Url: string): Boolean; forward;

{ TClaim }

constructor TClaim.Create(const AType, AValue: string);
begin
  ClaimType := AType;
  Value := AValue;
end;

{ TJwtTokenHandler }

constructor TJwtTokenHandler.Create(const ASecretKey, AIssuer, AAudience: string;
  AExpirationMinutes: Integer);
begin
  inherited Create;
  FSecretKey := ASecretKey;
  FIssuer := AIssuer;
  FAudience := AAudience;
  FExpirationMinutes := AExpirationMinutes;
  FAlgorithm := 'HS256';
  FPublicKey := '';
  FPrivateKey := '';
  FBase64 := TBase64Encoding.Create(0);
end;

constructor TJwtTokenHandler.Create(const AOptions: TJwtOptions);
begin
  inherited Create;
  FSecretKey := AOptions.SecretKey;
  FIssuer := AOptions.Issuer;
  FAudience := AOptions.Audience;
  FExpirationMinutes := AOptions.ExpirationMinutes;
  FAlgorithm := AOptions.Algorithm;
  FPublicKey := AOptions.PublicKey;
  FPrivateKey := AOptions.PrivateKey;
  if FAlgorithm = '' then
    FAlgorithm := 'HS256';
  FBase64 := TBase64Encoding.Create(0);
end;

class function TJwtTokenHandler.ToBase64Url(const ABase64: string): string;
var
  i, j, len: Integer;
begin
  len := Length(ABase64);
  SetLength(Result, len);
  j := 1;
  for i := 1 to len do
  begin
    case ABase64[i] of
      '+':
        begin
          Result[j] := '-';
          Inc(j);
        end;
      '/':
        begin
          Result[j] := '_';
          Inc(j);
        end;
      '=':
        ; // skip padding
    else
      Result[j] := ABase64[i];
      Inc(j);
    end;
  end;
  SetLength(Result, j - 1);
end;

function TJwtTokenHandler.Base64UrlEncode(const AInput: string): string;
var
  bytes: TBytes;
begin
  bytes := TEncoding.UTF8.GetBytes(AInput);
  Result := ToBase64Url(FBase64.EncodeBytesToString(bytes));
end;

function TJwtTokenHandler.Base64UrlDecode(const AInput: string): string;
var
  base64: string;
  bytes: TBytes;
  padding: Integer;
begin
  base64 := AInput;
  base64 := base64.Replace('-', '+', [rfReplaceAll]);
  base64 := base64.Replace('_', '/', [rfReplaceAll]);
  
  padding := 4 - (Length(base64) mod 4);
  if padding < 4 then
    base64 := base64 + StringOfChar('=', padding);
  
  bytes := TNetEncoding.Base64.DecodeStringToBytes(base64);
  Result := TEncoding.UTF8.GetString(bytes);
end;

{$IFDEF MSWINDOWS}
type
  TBCryptRsaKeyBlob = record
    Magic: Cardinal;
    BitLength: Cardinal;
    cbPublicExp: Cardinal;
    cbModulus: Cardinal;
    cbPrime1: Cardinal;
    cbPrime2: Cardinal;
  end;

  TBCryptPkcs1PaddingInfo = record
    pszAlgId: LPCWSTR;
  end;

// Windows CNG helper function to compute HMAC-SHA256
function BCryptHMACSHA256(const AKey, AHeader, APayload: string; out ABytes: TBytes): Boolean;
const
  BCRYPT_SHA256_ALGORITHM = 'SHA256';
  BCRYPT_ALG_HANDLE_HMAC_FLAG = $00000008;
  BCRYPT_OBJECT_LENGTH = 'ObjectLength';
  BCRYPT_HASH_LENGTH = 'HashLength';
  STATUS_SUCCESS = HRESULT($00000000);
type
  TBCryptOpenAlgorithmProvider = function(out phAlgorithm: THandle; pszAlgId: LPCWSTR; pszImplementation: LPCWSTR; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptCloseAlgorithmProvider = function(hAlgorithm: THandle; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptGetProperty = function(hObject: THandle; pszProperty: LPCWSTR; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptCreateHash = function(hAlgorithm: THandle; out phHash: THandle; pbHashObject: PByte; cbHashObject: ULONG; pbSecret: PByte; cbSecret: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptHashData = function(hHash: THandle; pbInput: PByte; cbInput: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptFinishHash = function(hHash: THandle; pbOutput: PByte; cbOutput: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptDestroyHash = function(hHash: THandle): HRESULT; stdcall;
var
  hBCrypt: HMODULE;
  BCryptOpenAlgorithmProvider: TBCryptOpenAlgorithmProvider;
  BCryptCloseAlgorithmProvider: TBCryptCloseAlgorithmProvider;
  BCryptGetProperty: TBCryptGetProperty;
  BCryptCreateHash: TBCryptCreateHash;
  BCryptHashData: TBCryptHashData;
  BCryptFinishHash: TBCryptFinishHash;
  BCryptDestroyHash: TBCryptDestroyHash;

  hAlg: THandle;
  hHash: THandle;
  status: HRESULT;
  cbResult: Cardinal;
  cbHashObject: Cardinal;
  cbHash: Cardinal;
  pbHashObject: PByte;
  pbHash: PByte;
  keyBytes: TBytes;
  headerBytes: TBytes;
  dotByte: Byte;
  payloadBytes: TBytes;
begin
  Result := False;
  BCryptCloseAlgorithmProvider := nil;
  BCryptDestroyHash := nil;

  hAlg := 0;
  hHash := 0;
  pbHashObject := nil;
  pbHash := nil;

  hBCrypt := LoadLibrary('bcrypt.dll');
  if hBCrypt = 0 then
    Exit;

  try
    @BCryptOpenAlgorithmProvider := GetProcAddress(hBCrypt, 'BCryptOpenAlgorithmProvider');
    @BCryptCloseAlgorithmProvider := GetProcAddress(hBCrypt, 'BCryptCloseAlgorithmProvider');
    @BCryptGetProperty := GetProcAddress(hBCrypt, 'BCryptGetProperty');
    @BCryptCreateHash := GetProcAddress(hBCrypt, 'BCryptCreateHash');
    @BCryptHashData := GetProcAddress(hBCrypt, 'BCryptHashData');
    @BCryptFinishHash := GetProcAddress(hBCrypt, 'BCryptFinishHash');
    @BCryptDestroyHash := GetProcAddress(hBCrypt, 'BCryptDestroyHash');

    if not Assigned(BCryptOpenAlgorithmProvider) or not Assigned(BCryptCloseAlgorithmProvider) or
       not Assigned(BCryptGetProperty) or not Assigned(BCryptCreateHash) or
       not Assigned(BCryptHashData) or not Assigned(BCryptFinishHash) or
       not Assigned(BCryptDestroyHash) then
      Exit;

    status := BCryptOpenAlgorithmProvider(hAlg, BCRYPT_SHA256_ALGORITHM, nil, BCRYPT_ALG_HANDLE_HMAC_FLAG);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptGetProperty(hAlg, BCRYPT_OBJECT_LENGTH, @cbHashObject, SizeOf(cbHashObject), cbResult, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptGetProperty(hAlg, BCRYPT_HASH_LENGTH, @cbHash, SizeOf(cbHash), cbResult, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    GetMem(pbHashObject, cbHashObject);
    GetMem(pbHash, cbHash);

    keyBytes := TEncoding.UTF8.GetBytes(AKey);
    headerBytes := TEncoding.UTF8.GetBytes(AHeader);
    dotByte := Ord('.');
    payloadBytes := TEncoding.UTF8.GetBytes(APayload);

    status := BCryptCreateHash(hAlg, hHash, pbHashObject, cbHashObject, PByte(keyBytes), Length(keyBytes), 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptHashData(hHash, PByte(headerBytes), Length(headerBytes), 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptHashData(hHash, @dotByte, 1, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptHashData(hHash, PByte(payloadBytes), Length(payloadBytes), 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptFinishHash(hHash, pbHash, cbHash, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    SetLength(ABytes, cbHash);
    Move(pbHash^, ABytes[0], cbHash);
    Result := True;

  finally
    if hHash <> 0 then
      BCryptDestroyHash(hHash);
    if hAlg <> 0 then
      BCryptCloseAlgorithmProvider(hAlg, 0);
    if pbHashObject <> nil then
      FreeMem(pbHashObject);
    if pbHash <> nil then
      FreeMem(pbHash);
    FreeLibrary(hBCrypt);
  end;
end;

// Windows CNG helper function to verify RS256 signatures
function BCryptVerifyRS256(const APublicKeyPemOrModulusExponent, AHeader, APayload, ASignatureB64Url: string): Boolean;
const
  BCRYPT_SHA256_ALGORITHM = 'SHA256';
  BCRYPT_RSA_ALGORITHM = 'RSA';
  BCRYPT_PAD_PKCS1 = $00000002;
  STATUS_SUCCESS = HRESULT($00000000);
type
  TBCryptOpenAlgorithmProvider = function(out phAlgorithm: THandle; pszAlgId: LPCWSTR; pszImplementation: LPCWSTR; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptCloseAlgorithmProvider = function(hAlgorithm: THandle; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptImportKeyPair = function(hAlgorithm: THandle; hPubKey: THandle; pszBlobType: LPCWSTR; out phKey: THandle; pbInput: PByte; cbInput: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptDestroyKey = function(hKey: THandle): HRESULT; stdcall;
  TBCryptCreateHash = function(hAlgorithm: THandle; out phHash: THandle; pbHashObject: PByte; cbHashObject: ULONG; pbSecret: PByte; cbSecret: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptHashData = function(hHash: THandle; pbInput: PByte; cbInput: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptFinishHash = function(hHash: THandle; pbOutput: PByte; cbOutput: ULONG; dwFlags: ULONG): HRESULT; stdcall;
  TBCryptDestroyHash = function(hHash: THandle): HRESULT; stdcall;
  TBCryptVerifySignature = function(hKey: THandle; pPaddingInfo: Pointer; pbHash: PByte; cbHash: ULONG; pbSignature: PByte; cbSignature: ULONG; dwFlags: ULONG): HRESULT; stdcall;
var
  hBCrypt: HMODULE;
  BCryptOpenAlgorithmProvider: TBCryptOpenAlgorithmProvider;
  BCryptCloseAlgorithmProvider: TBCryptCloseAlgorithmProvider;
  BCryptImportKeyPair: TBCryptImportKeyPair;
  BCryptDestroyKey: TBCryptDestroyKey;
  BCryptCreateHash: TBCryptCreateHash;
  BCryptHashData: TBCryptHashData;
  BCryptFinishHash: TBCryptFinishHash;
  BCryptDestroyHash: TBCryptDestroyHash;
  BCryptVerifySignature: TBCryptVerifySignature;

  hRsaAlg: THandle;
  hHashAlg: THandle;
  hKey: THandle;
  hHash: THandle;
  status: HRESULT;
  sigBytes: TBytes;
  signedData: string;
  dataBytes: TBytes;
  hashBytes: TBytes;
  paddingInfo: TBCryptPkcs1PaddingInfo;
  
  // Public key parsing
  nBytes: TBytes;
  eBytes: TBytes;
  blobBytes: TBytes;
  blobHeader: TBCryptRsaKeyBlob;
  keyJson: TJSONObject;
  base64UrlStr: string;
begin
  Result := False;
  BCryptCloseAlgorithmProvider := nil;
  BCryptDestroyKey := nil;
  BCryptDestroyHash := nil;

  hRsaAlg := 0;
  hHashAlg := 0;
  hKey := 0;
  hHash := 0;

  hBCrypt := LoadLibrary('bcrypt.dll');
  if hBCrypt = 0 then
    Exit;

  try
    @BCryptOpenAlgorithmProvider := GetProcAddress(hBCrypt, 'BCryptOpenAlgorithmProvider');
    @BCryptCloseAlgorithmProvider := GetProcAddress(hBCrypt, 'BCryptCloseAlgorithmProvider');
    @BCryptImportKeyPair := GetProcAddress(hBCrypt, 'BCryptImportKeyPair');
    @BCryptDestroyKey := GetProcAddress(hBCrypt, 'BCryptDestroyKey');
    @BCryptCreateHash := GetProcAddress(hBCrypt, 'BCryptCreateHash');
    @BCryptHashData := GetProcAddress(hBCrypt, 'BCryptHashData');
    @BCryptFinishHash := GetProcAddress(hBCrypt, 'BCryptFinishHash');
    @BCryptDestroyHash := GetProcAddress(hBCrypt, 'BCryptDestroyHash');
    @BCryptVerifySignature := GetProcAddress(hBCrypt, 'BCryptVerifySignature');

    if not Assigned(BCryptOpenAlgorithmProvider) or not Assigned(BCryptCloseAlgorithmProvider) or
       not Assigned(BCryptImportKeyPair) or not Assigned(BCryptDestroyKey) or
       not Assigned(BCryptCreateHash) or not Assigned(BCryptHashData) or
       not Assigned(BCryptFinishHash) or not Assigned(BCryptDestroyHash) or
       not Assigned(BCryptVerifySignature) then
      Exit;

    // Parse Public Key JSON (JWK format) or raw base64 PEM
    nBytes := nil;
    eBytes := nil;
    if APublicKeyPemOrModulusExponent.Trim.StartsWith('{') then
    begin
      try
        keyJson := TJSONObject.ParseJSONValue(APublicKeyPemOrModulusExponent) as TJSONObject;
        if keyJson <> nil then
        begin
          try
            if keyJson.Values['n'] <> nil then
            begin
              base64UrlStr := keyJson.Values['n'].Value;
              base64UrlStr := base64UrlStr.Replace('-', '+', [rfReplaceAll]).Replace('_', '/', [rfReplaceAll]);
              while Length(base64UrlStr) mod 4 <> 0 do
                base64UrlStr := base64UrlStr + '=';
              nBytes := TNetEncoding.Base64.DecodeStringToBytes(base64UrlStr);
            end;
            if keyJson.Values['e'] <> nil then
            begin
              base64UrlStr := keyJson.Values['e'].Value;
              base64UrlStr := base64UrlStr.Replace('-', '+', [rfReplaceAll]).Replace('_', '/', [rfReplaceAll]);
              while Length(base64UrlStr) mod 4 <> 0 do
                base64UrlStr := base64UrlStr + '=';
              eBytes := TNetEncoding.Base64.DecodeStringToBytes(base64UrlStr);
            end;
          finally
            keyJson.Free;
          end;
        end;
      except
        Exit;
      end;
    end;

    if (Length(nBytes) = 0) or (Length(eBytes) = 0) then
      Exit; // Could not parse RSA Modulus/Exponent

    // Construct BCRYPT_RSAKEY_BLOB
    blobHeader.Magic := $31415352; // 'RSA1'
    blobHeader.BitLength := Length(nBytes) * 8;
    blobHeader.cbPublicExp := Length(eBytes);
    blobHeader.cbModulus := Length(nBytes);
    blobHeader.cbPrime1 := 0;
    blobHeader.cbPrime2 := 0;

    SetLength(blobBytes, SizeOf(TBCryptRsaKeyBlob) + Length(eBytes) + Length(nBytes));
    Move(blobHeader, blobBytes[0], SizeOf(TBCryptRsaKeyBlob));
    Move(eBytes[0], blobBytes[SizeOf(TBCryptRsaKeyBlob)], Length(eBytes));
    Move(nBytes[0], blobBytes[SizeOf(TBCryptRsaKeyBlob) + Length(eBytes)], Length(nBytes));

    // Initialize algorithm provider and import key
    status := BCryptOpenAlgorithmProvider(hRsaAlg, BCRYPT_RSA_ALGORITHM, nil, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptImportKeyPair(hRsaAlg, 0, 'RSAPUBLICBLOB', hKey, @blobBytes[0], Length(blobBytes), 0);
    if status <> STATUS_SUCCESS then
      Exit;

    // Hash the JWT Header + Payload
    status := BCryptOpenAlgorithmProvider(hHashAlg, BCRYPT_SHA256_ALGORITHM, nil, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    status := BCryptCreateHash(hHashAlg, hHash, nil, 0, nil, 0, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    signedData := AHeader + '.' + APayload;
    dataBytes := TEncoding.UTF8.GetBytes(signedData);
    status := BCryptHashData(hHash, PByte(dataBytes), Length(dataBytes), 0);
    if status <> STATUS_SUCCESS then
      Exit;

    SetLength(hashBytes, 32); // SHA256 digest size
    status := BCryptFinishHash(hHash, @hashBytes[0], 32, 0);
    if status <> STATUS_SUCCESS then
      Exit;

    // Verify signature
    base64UrlStr := ASignatureB64Url;
    base64UrlStr := base64UrlStr.Replace('-', '+', [rfReplaceAll]).Replace('_', '/', [rfReplaceAll]);
    while Length(base64UrlStr) mod 4 <> 0 do
      base64UrlStr := base64UrlStr + '=';
    sigBytes := TNetEncoding.Base64.DecodeStringToBytes(base64UrlStr);

    paddingInfo.pszAlgId := 'SHA256';
    status := BCryptVerifySignature(hKey, @paddingInfo, @hashBytes[0], 32, @sigBytes[0], Length(sigBytes), BCRYPT_PAD_PKCS1);
    Result := status = STATUS_SUCCESS;

  finally
    if hKey <> 0 then
      BCryptDestroyKey(hKey);
    if hRsaAlg <> 0 then
      BCryptCloseAlgorithmProvider(hRsaAlg, 0);
    if hHashAlg <> 0 then
      BCryptCloseAlgorithmProvider(hHashAlg, 0);
    if hHash <> 0 then
      BCryptDestroyHash(hHash);
    FreeLibrary(hBCrypt);
  end;
end;
{$ENDIF}

function TJwtTokenHandler.CreateSignature(const AHeader, APayload: string): string;
var
  data: string;
  base64Hash: string;
  hashBytes: TBytes;
  {$IFNDEF DEXT_HAS_SYSTEM_HASH}
  hmac: TIdHMACSHA256;
  idHash: TIdBytes;
  {$ENDIF}
begin
  if not SameText(FAlgorithm, 'HS256') then
    raise ENotSupportedException.Create(FAlgorithm + ' signing needs the asymmetric path.');

  {$IFDEF MSWINDOWS}
  // 1. Try Windows CNG API first
  if BCryptHMACSHA256(FSecretKey, AHeader, APayload, hashBytes) then
  begin
    base64Hash := TNetEncoding.Base64.EncodeBytesToString(hashBytes);
    Result := ToBase64Url(base64Hash);
    Exit;
  end;
  {$ENDIF}

  // Fallback to System.Hash or Indy/OpenSSL
  data := AHeader + '.' + APayload;

  {$IFDEF DEXT_HAS_SYSTEM_HASH}
  // 2. Use native Delphi System.Hash (Delphi XE8+)
  hashBytes := THashSHA2.GetHMACAsBytes(
    TEncoding.UTF8.GetBytes(data),
    TEncoding.UTF8.GetBytes(FSecretKey)
  );
  base64Hash := TNetEncoding.Base64.EncodeBytesToString(hashBytes);
  {$ELSE}
  // 3. Fallback to Indy/OpenSSL for older Delphi versions
  if not TIdHashSHA256.IsAvailable then
    LoadOpenSSLLibrary;
  
  hmac := TIdHMACSHA256.Create;
  try
    hmac.Key := IndyTextEncoding_UTF8.GetBytes(FSecretKey);
    idHash := hmac.HashValue(IndyTextEncoding_UTF8.GetBytes(data));
    base64Hash := TNetEncoding.Base64.EncodeBytesToString(idHash);
  finally
    hmac.Free;
  end;
  {$ENDIF}
    
  Result := ToBase64Url(base64Hash);
end;

destructor TJwtTokenHandler.Destroy;
begin
  FBase64.Free;
  inherited;
end;

function TJwtTokenHandler.GetSecretKey: string;
begin
  Result := FSecretKey;
end;

procedure TJwtTokenHandler.SetSecretKey(const Value: string);
begin
  FSecretKey := Value;
end;

function TJwtTokenHandler.GetIssuer: string;
begin
  Result := FIssuer;
end;

procedure TJwtTokenHandler.SetIssuer(const Value: string);
begin
  FIssuer := Value;
end;

function TJwtTokenHandler.GetAudience: string;
begin
  Result := FAudience;
end;

procedure TJwtTokenHandler.SetAudience(const Value: string);
begin
  FAudience := Value;
end;

function TJwtTokenHandler.GetExpirationMinutes: Integer;
begin
  Result := FExpirationMinutes;
end;

procedure TJwtTokenHandler.SetExpirationMinutes(const Value: Integer);
begin
  FExpirationMinutes := Value;
end;

{ TJwtOptions }

class function TJwtOptions.Create: TJwtOptions;
begin
  Result := TJwtOptions.Create('');
end;

class function TJwtOptions.Create(const ASecretKey: string): TJwtOptions;
begin
  Result.SecretKey := ASecretKey;
  Result.Issuer := '';
  Result.Audience := '';
  Result.ExpirationMinutes := 60;
  Result.Algorithm := 'HS256';
  Result.PublicKey := '';
  Result.PrivateKey := '';
end;

{ TJwtOptionsBuilder }
 
procedure TJwtOptionsBuilder.EnsureInitialized(const ASecretKey: string);
begin
  if not FInitialized then
  begin
    FOptions := TJwtOptions.Create(ASecretKey);
    FInitialized := True;
  end;
end;

class function TJwtOptionsBuilder.Create: TJwtOptionsBuilder;
begin
  Result := TJwtOptionsBuilder.Create('');
end;

class function TJwtOptionsBuilder.Create(const ASecretKey: string): TJwtOptionsBuilder;
begin
  Result.FOptions := TJwtOptions.Create(ASecretKey);
  Result.FInitialized := True;
end;

function TJwtOptionsBuilder.SecretKey(const ASecret: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.SecretKey := ASecret;
  Result := Self;
end;

function TJwtOptionsBuilder.Issuer(const AIssuer: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.Issuer := AIssuer;
  Result := Self;
end;

function TJwtOptionsBuilder.Audience(const AAudience: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.Audience := AAudience;
  Result := Self;
end;

function TJwtOptionsBuilder.ExpirationMinutes(AMinutes: Integer): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.ExpirationMinutes := AMinutes;
  Result := Self;
end;

function TJwtOptionsBuilder.Algorithm(const AAlg: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.Algorithm := AAlg;
  Result := Self;
end;

function TJwtOptionsBuilder.PublicKey(const APubKey: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.PublicKey := APubKey;
  Result := Self;
end;

function TJwtOptionsBuilder.PrivateKey(const APrivKey: string): TJwtOptionsBuilder;
begin
  EnsureInitialized;
  FOptions.PrivateKey := APrivKey;
  Result := Self;
end;

function TJwtOptionsBuilder.WithIssuer(const AIssuer: string): TJwtOptionsBuilder;
begin
  Result := Issuer(AIssuer);
end;

function TJwtOptionsBuilder.WithAudience(const AAudience: string): TJwtOptionsBuilder;
begin
  Result := Audience(AAudience);
end;

function TJwtOptionsBuilder.WithExpirationMinutes(AMinutes: Integer): TJwtOptionsBuilder;
begin
  Result := ExpirationMinutes(AMinutes);
end;

function TJwtOptionsBuilder.Build: TJwtOptions;
begin
  EnsureInitialized;
  Result := FOptions;
end;

class operator TJwtOptionsBuilder.Implicit(const ABuilder: TJwtOptionsBuilder): TJwtOptions;
begin
  Result := ABuilder.FOptions;
end;

function JwtOptions(const ASecretKey: string = ''): TJwtOptionsBuilder;
begin
  if ASecretKey <> '' then
    Result := TJwtOptionsBuilder.Create(ASecretKey)
  else
    Result := TJwtOptionsBuilder.Create;
end;

{ TJwtOptionsHelper }

class operator TJwtOptionsHelper.Implicit(const AValue: TJwtOptions): TValue;
begin
  Result := TValue.From<TJwtOptions>(AValue);
end;

function LooksLikePem(const AValue: string): Boolean;
begin
  Result := AValue.Trim.StartsWith('-----BEGIN');
end;

function LooksLikeJwk(const AValue: string): Boolean;
begin
  Result := AValue.Trim.StartsWith('{');
end;

function TJwtTokenHandler.GenerateToken(const AClaims: TArray<TClaim>): string;
var
  headerStr, payloadStr, signature: string;
  claim: TClaim;
  expirationTime: TDateTime;
  payloadJson: TStringBuilder;
begin
  if FAlgorithm = '' then
    FAlgorithm := 'HS256';
  headerStr := Base64UrlEncode('{"alg":"' + FAlgorithm + '","typ":"JWT"}');

  payloadJson := TStringBuilder.Create;
  try
    payloadJson.Append('{');
    
    if FIssuer <> '' then
      payloadJson.AppendFormat('"iss":"%s",', [FIssuer]);
    
    if FAudience <> '' then
      payloadJson.AppendFormat('"aud":"%s",', [FAudience]);
    
    payloadJson.AppendFormat('"iat":%d,', [DateTimeToUnix(Now, False)]);
    
    expirationTime := IncMinute(Now, FExpirationMinutes);
    payloadJson.AppendFormat('"exp":%d', [DateTimeToUnix(expirationTime, False)]);
    
    for claim in AClaims do
      payloadJson.AppendFormat(',"%s":"%s"', [claim.ClaimType, claim.Value]);
    
    payloadJson.Append('}');
    payloadStr := payloadJson.ToString;
    payloadStr := Base64UrlEncode(payloadStr);
  finally
    payloadJson.Free;
  end;

  if SameText(FAlgorithm, 'HS256') then
    signature := CreateSignature(headerStr, payloadStr)
  else if SameText(FAlgorithm, 'RS256') or SameText(FAlgorithm, 'ES256') or
          SameText(FAlgorithm, 'PS256') then
  begin
    if not LooksLikePem(FPrivateKey) then
      raise ENotSupportedException.Create(FAlgorithm + ' issuance needs a PEM private key.');
    signature := OpenSslSignJwt(FPrivateKey, FAlgorithm, headerStr, payloadStr);
    if signature = '' then
      raise EInvalidOpException.Create(FAlgorithm + ' signing failed. libcrypto could not sign the token.');
  end
  else
    raise ENotSupportedException.Create('Unsupported JWT algorithm: ' + FAlgorithm);
  Result := headerStr + '.' + payloadStr + '.' + signature;
end;

function ConstantTimeEqual(const ALeft, ARight: string): Boolean;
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

function HeaderAlgorithmMatches(const AHeaderJson, AAlgorithm: string): Boolean;
var
  HeaderObj: TJSONObject;
  AlgValue: TJSONValue;
begin
  Result := False;
  try
    HeaderObj := TJSONObject.ParseJSONValue(AHeaderJson) as TJSONObject;
    if HeaderObj = nil then
      Exit;
    try
      AlgValue := HeaderObj.Values['alg'];
      if AlgValue = nil then
        Exit;
      Result := SameText(AlgValue.Value, AAlgorithm);
    finally
      HeaderObj.Free;
    end;
  except
    Result := False;
  end;
end;

function DecodeBase64UrlBytes(const AValue: string): TBytes;
var
  Encoded: string;
begin
  Encoded := AValue.Replace('-', '+', [rfReplaceAll]).Replace('_', '/', [rfReplaceAll]);
  while (Length(Encoded) mod 4) <> 0 do
    Encoded := Encoded + '=';
  Result := TNetEncoding.Base64.DecodeStringToBytes(Encoded);
end;

function DerLength(ALen: Integer): TBytes;
begin
  if ALen < 128 then
  begin
    SetLength(Result, 1);
    Result[0] := Byte(ALen);
  end
  else if ALen < 256 then
  begin
    SetLength(Result, 2);
    Result[0] := $81;
    Result[1] := Byte(ALen);
  end
  else
  begin
    SetLength(Result, 3);
    Result[0] := $82;
    Result[1] := Byte(ALen shr 8);
    Result[2] := Byte(ALen and $FF);
  end;
end;

function DerWrap(ATag: Byte; const ABody: TBytes): TBytes;
var
  LenBytes: TBytes;
begin
  LenBytes := DerLength(Length(ABody));
  SetLength(Result, 1 + Length(LenBytes) + Length(ABody));
  Result[0] := ATag;
  if Length(LenBytes) > 0 then
    Move(LenBytes[0], Result[1], Length(LenBytes));
  if Length(ABody) > 0 then
    Move(ABody[0], Result[1 + Length(LenBytes)], Length(ABody));
end;

function DerInteger(const AValue: TBytes): TBytes;
var
  Start, I: Integer;
  Body: TBytes;
begin
  Start := 0;
  while (Start < Length(AValue) - 1) and (AValue[Start] = 0) do
    Inc(Start);
  if Start >= Length(AValue) then
  begin
    SetLength(Body, 1);
    Body[0] := 0;
  end
  else if (AValue[Start] and $80) <> 0 then
  begin
    SetLength(Body, Length(AValue) - Start + 1);
    Body[0] := 0;
    Move(AValue[Start], Body[1], Length(AValue) - Start);
  end
  else
  begin
    SetLength(Body, Length(AValue) - Start);
    Move(AValue[Start], Body[0], Length(Body));
  end;
  Result := DerWrap($02, Body);
  for I := 0 to 0 do
    if I < 0 then
      Result := nil;
end;

function ConcatBytes(const ALeft, ARight: TBytes): TBytes;
begin
  SetLength(Result, Length(ALeft) + Length(ARight));
  if Length(ALeft) > 0 then
    Move(ALeft[0], Result[0], Length(ALeft));
  if Length(ARight) > 0 then
    Move(ARight[0], Result[Length(ALeft)], Length(ARight));
end;

function BytesToPem(const ADer: TBytes): string;
var
  B64: string;
  I: Integer;
begin
  B64 := TNetEncoding.Base64.EncodeBytesToString(ADer);
  B64 := StringReplace(B64, #13, '', [rfReplaceAll]);
  B64 := StringReplace(B64, #10, '', [rfReplaceAll]);
  Result := '-----BEGIN PUBLIC KEY-----'#10;
  I := 1;
  while I <= Length(B64) do
  begin
    Result := Result + Copy(B64, I, 64) + #10;
    Inc(I, 64);
  end;
  Result := Result + '-----END PUBLIC KEY-----'#10;
end;

function PadLeft(const AValue: TBytes; ASize: Integer): TBytes;
begin
  if Length(AValue) >= ASize then
  begin
    SetLength(Result, ASize);
    Move(AValue[Length(AValue) - ASize], Result[0], ASize);
    Exit;
  end;
  SetLength(Result, ASize);
  FillChar(Result[0], ASize - Length(AValue), 0);
  if Length(AValue) > 0 then
    Move(AValue[0], Result[ASize - Length(AValue)], Length(AValue));
end;

function JwkToPublicPem(const AJwk: string): string;
const
  RsaOid: array[0..10] of Byte = ($06, $09, $2A, $86, $48, $86, $F7, $0D, $01, $01, $01);
  EcOid: array[0..8] of Byte = ($06, $07, $2A, $86, $48, $CE, $3D, $02, $01);
  P256Oid: array[0..9] of Byte = ($06, $08, $2A, $86, $48, $CE, $3D, $03, $01, $07);
  NullTag: array[0..1] of Byte = ($05, $00);
var
  Obj: TJSONObject;
  Kty, Crv, Alg: string;
  NBytes, EBytes, XBytes, YBytes: TBytes;
  AlgId, Spki, Point, BitBody: TBytes;
  I: Integer;
begin
  Result := '';
  Obj := TJSONObject.ParseJSONValue(AJwk) as TJSONObject;
  if Obj = nil then
    Exit;
  try
    if Obj.Values['kty'] = nil then
      Exit;
    Kty := Obj.Values['kty'].Value;
    Alg := '';
    if Obj.Values['alg'] <> nil then
      Alg := Obj.Values['alg'].Value;
    if SameText(Kty, 'RSA') then
    begin
      if (Obj.Values['n'] = nil) or (Obj.Values['e'] = nil) then
        Exit;
      if (Alg <> '') and not (SameText(Alg, 'RS256') or SameText(Alg, 'PS256')) then
        Exit;
      NBytes := DecodeBase64UrlBytes(Obj.Values['n'].Value);
      EBytes := DecodeBase64UrlBytes(Obj.Values['e'].Value);
      if (Length(NBytes) = 0) or (Length(EBytes) = 0) then
        Exit;
      SetLength(AlgId, Length(RsaOid) + Length(NullTag));
      Move(RsaOid[0], AlgId[0], Length(RsaOid));
      Move(NullTag[0], AlgId[Length(RsaOid)], Length(NullTag));
      SetLength(BitBody, 1);
      BitBody[0] := 0;
      Spki := DerWrap($30, ConcatBytes(DerWrap($30, AlgId),
        DerWrap($03, ConcatBytes(BitBody,
          DerWrap($30, ConcatBytes(DerInteger(NBytes), DerInteger(EBytes)))))));
      Result := BytesToPem(Spki);
    end
    else if SameText(Kty, 'EC') then
    begin
      if Obj.Values['crv'] = nil then
        Exit;
      Crv := Obj.Values['crv'].Value;
      if not SameText(Crv, 'P-256') then
        Exit;
      if (Alg <> '') and not SameText(Alg, 'ES256') then
        Exit;
      if (Obj.Values['x'] = nil) or (Obj.Values['y'] = nil) then
        Exit;
      XBytes := PadLeft(DecodeBase64UrlBytes(Obj.Values['x'].Value), 32);
      YBytes := PadLeft(DecodeBase64UrlBytes(Obj.Values['y'].Value), 32);
      SetLength(Point, 65);
      Point[0] := 4;
      Move(XBytes[0], Point[1], 32);
      Move(YBytes[0], Point[33], 32);
      SetLength(AlgId, Length(EcOid) + Length(P256Oid));
      Move(EcOid[0], AlgId[0], Length(EcOid));
      Move(P256Oid[0], AlgId[Length(EcOid)], Length(P256Oid));
      SetLength(BitBody, 1 + Length(Point));
      BitBody[0] := 0;
      Move(Point[0], BitBody[1], Length(Point));
      Spki := DerWrap($30, ConcatBytes(DerWrap($30, AlgId), DerWrap($03, BitBody)));
      Result := BytesToPem(Spki);
    end;
  finally
    Obj.Free;
  end;
  I := Length(Result);
  if I < 0 then
    Result := '';
end;

function DerReadLength(const ADer: TBytes; var APos: Integer; out ALen: Integer): Boolean;
var
  Count, I: Integer;
begin
  Result := False;
  ALen := 0;
  if APos >= Length(ADer) then
    Exit;
  if ADer[APos] < $80 then
  begin
    ALen := ADer[APos];
    Inc(APos);
    Exit(True);
  end;
  Count := ADer[APos] and $7F;
  Inc(APos);
  if (Count < 1) or (Count > 2) or (APos + Count > Length(ADer)) then
    Exit;
  for I := 1 to Count do
  begin
    ALen := (ALen shl 8) or ADer[APos];
    Inc(APos);
  end;
  Result := True;
end;

function DerReadInteger(const ADer: TBytes; var APos: Integer; ASize: Integer;
  out AValue: TBytes): Boolean;
var
  Len, Start: Integer;
begin
  Result := False;
  if (APos >= Length(ADer)) or (ADer[APos] <> $02) then
    Exit;
  Inc(APos);
  if not DerReadLength(ADer, APos, Len) then
    Exit;
  if (Len <= 0) or (APos + Len > Length(ADer)) then
    Exit;
  Start := APos;
  while (Len > 1) and (ADer[Start] = 0) do
  begin
    Inc(Start);
    Dec(Len);
  end;
  if Len > ASize then
    Exit;
  SetLength(AValue, Len);
  Move(ADer[Start], AValue[0], Len);
  AValue := PadLeft(AValue, ASize);
  Inc(APos, APos + (Start - APos) + Len - APos);
  // APos must land after the original integer bytes.
  APos := Start + Len;
  Result := True;
end;

function EcdsaDerToRaw(const ADer: TBytes): TBytes;
var
  Pos, Len: Integer;
  R, S: TBytes;
begin
  Result := nil;
  Pos := 0;
  if (Length(ADer) < 8) or (ADer[0] <> $30) then
    Exit;
  Inc(Pos);
  if not DerReadLength(ADer, Pos, Len) then
    Exit;
  if not DerReadInteger(ADer, Pos, 32, R) then
    Exit;
  if not DerReadInteger(ADer, Pos, 32, S) then
    Exit;
  Result := ConcatBytes(R, S);
end;

function EcdsaRawToDer(const ARaw: TBytes): TBytes;
var
  R, S: TBytes;
begin
  Result := nil;
  if Length(ARaw) <> 64 then
    Exit;
  SetLength(R, 32);
  SetLength(S, 32);
  Move(ARaw[0], R[0], 32);
  Move(ARaw[32], S[0], 32);
  Result := DerWrap($30, ConcatBytes(DerInteger(R), DerInteger(S)));
end;

function OpenSslSignJwt(const APrivateKeyPem, AAlgorithm, AHeader, APayload: string): string;
var
  Lib: Pointer;
  BIO_new_mem_buf: function(const buf: Pointer; len: Integer): Pointer; cdecl;
  BIO_free: function(b: Pointer): Integer; cdecl;
  PEM_read_bio_PrivateKey: function(bp: Pointer; x: Pointer; cb: Pointer; u: Pointer): Pointer; cdecl;
  EVP_PKEY_free: procedure(pkey: Pointer); cdecl;
  EVP_MD_CTX_new: function: Pointer; cdecl;
  EVP_MD_CTX_free: procedure(ctx: Pointer); cdecl;
  EVP_sha256: function: Pointer; cdecl;
  EVP_DigestSignInit: function(ctx: Pointer; pctx: PPointer; typ: Pointer;
    e: Pointer; pkey: Pointer): Integer; cdecl;
  EVP_DigestSignUpdate: function(ctx: Pointer; const d: Pointer; cnt: NativeUInt): Integer; cdecl;
  EVP_DigestSignFinal: function(ctx: Pointer; sig: PByte; var siglen: NativeUInt): Integer; cdecl;
  EVP_PKEY_CTX_set_rsa_padding: function(ctx: Pointer; pad: Integer): Integer; cdecl;
  EVP_PKEY_CTX_set_rsa_pss_saltlen: function(ctx: Pointer; saltlen: Integer): Integer; cdecl;
  Bio, Key, Ctx, Pctx: Pointer;
  PemBytes, DataBytes, SigBytes, RawSig: TBytes;
  Data, SigB64: string;
  SigLen: NativeUInt;

  function LoadCrypto: Pointer;
  begin
    {$IFDEF MSWINDOWS}
    Result := Pointer(LoadLibrary('libcrypto-3-x64.dll'));
    if Result = nil then
      Result := Pointer(LoadLibrary('libcrypto-3.dll'));
    if Result = nil then
      Result := Pointer(LoadLibrary('libeay32.dll'));
    {$ELSE}
    Result := Pointer(dlopen('libcrypto.so.3', RTLD_LAZY));
    if Result = nil then
      Result := Pointer(dlopen('libcrypto.so.1.1', RTLD_LAZY));
    {$ENDIF}
  end;

  function CryptoProc(const AName: PAnsiChar): Pointer;
  begin
    {$IFDEF MSWINDOWS}
    Result := GetProcAddress(HMODULE(Lib), AName);
    {$ELSE}
    Result := Pointer(dlsym(NativeUInt(Lib), AName));
    {$ENDIF}
  end;

begin
  Result := '';
  Lib := LoadCrypto;
  if Lib = nil then
    Exit;
  try
    @BIO_new_mem_buf := CryptoProc('BIO_new_mem_buf');
    @BIO_free := CryptoProc('BIO_free');
    @PEM_read_bio_PrivateKey := CryptoProc('PEM_read_bio_PrivateKey');
    @EVP_PKEY_free := CryptoProc('EVP_PKEY_free');
    @EVP_MD_CTX_new := CryptoProc('EVP_MD_CTX_new');
    @EVP_MD_CTX_free := CryptoProc('EVP_MD_CTX_free');
    @EVP_sha256 := CryptoProc('EVP_sha256');
    @EVP_DigestSignInit := CryptoProc('EVP_DigestSignInit');
    @EVP_DigestSignUpdate := CryptoProc('EVP_DigestSignUpdate');
    @EVP_DigestSignFinal := CryptoProc('EVP_DigestSignFinal');
    @EVP_PKEY_CTX_set_rsa_padding := CryptoProc('EVP_PKEY_CTX_set_rsa_padding');
    @EVP_PKEY_CTX_set_rsa_pss_saltlen := CryptoProc('EVP_PKEY_CTX_set_rsa_pss_saltlen');
    if not Assigned(BIO_new_mem_buf) or not Assigned(BIO_free) or
       not Assigned(PEM_read_bio_PrivateKey) or not Assigned(EVP_PKEY_free) or
       not Assigned(EVP_MD_CTX_new) or not Assigned(EVP_MD_CTX_free) or
       not Assigned(EVP_sha256) or not Assigned(EVP_DigestSignInit) or
       not Assigned(EVP_DigestSignUpdate) or not Assigned(EVP_DigestSignFinal) then
      Exit;

    PemBytes := TEncoding.UTF8.GetBytes(APrivateKeyPem);
    if Length(PemBytes) = 0 then
      Exit;
    Bio := BIO_new_mem_buf(@PemBytes[0], Length(PemBytes));
    if Bio = nil then
      Exit;
    try
      Key := PEM_read_bio_PrivateKey(Bio, nil, nil, nil);
    finally
      BIO_free(Bio);
    end;
    if Key = nil then
      Exit;
    try
      Data := AHeader + '.' + APayload;
      DataBytes := TEncoding.UTF8.GetBytes(Data);
      Ctx := EVP_MD_CTX_new;
      if Ctx = nil then
        Exit;
      try
        Pctx := nil;
        if EVP_DigestSignInit(Ctx, @Pctx, EVP_sha256, nil, Key) <> 1 then
          Exit;
        if SameText(AAlgorithm, 'PS256') then
        begin
          if not Assigned(EVP_PKEY_CTX_set_rsa_padding) or
             not Assigned(EVP_PKEY_CTX_set_rsa_pss_saltlen) then
            Exit;
          if EVP_PKEY_CTX_set_rsa_padding(Pctx, 6) <= 0 then
            Exit;
          if EVP_PKEY_CTX_set_rsa_pss_saltlen(Pctx, -1) <= 0 then
            Exit;
        end;
        if (Length(DataBytes) > 0) and
           (EVP_DigestSignUpdate(Ctx, @DataBytes[0], Length(DataBytes)) <> 1) then
          Exit;
        SigLen := 0;
        if EVP_DigestSignFinal(Ctx, nil, SigLen) <> 1 then
          Exit;
        SetLength(SigBytes, SigLen);
        if EVP_DigestSignFinal(Ctx, @SigBytes[0], SigLen) <> 1 then
          Exit;
        SetLength(SigBytes, SigLen);
        if SameText(AAlgorithm, 'ES256') then
        begin
          RawSig := EcdsaDerToRaw(SigBytes);
          if Length(RawSig) <> 64 then
            Exit;
          SigBytes := RawSig;
        end;
        SigB64 := TNetEncoding.Base64.EncodeBytesToString(SigBytes);
        Result := TJwtTokenHandler.ToBase64Url(SigB64);
      finally
        EVP_MD_CTX_free(Ctx);
      end;
    finally
      EVP_PKEY_free(Key);
    end;
  finally
    {$IFDEF MSWINDOWS}
    FreeLibrary(HMODULE(Lib));
    {$ELSE}
    dlclose(NativeUInt(Lib));
    {$ENDIF}
  end;
end;

function OpenSslVerifyJwt(const APublicKey, AAlgorithm, AHeader, APayload,
  ASignatureB64Url: string): Boolean;
var
  Lib: Pointer;
  BIO_new_mem_buf: function(const buf: Pointer; len: Integer): Pointer; cdecl;
  BIO_free: function(b: Pointer): Integer; cdecl;
  PEM_read_bio_PUBKEY: function(bp: Pointer; x: Pointer; cb: Pointer; u: Pointer): Pointer; cdecl;
  EVP_PKEY_free: procedure(pkey: Pointer); cdecl;
  EVP_MD_CTX_new: function: Pointer; cdecl;
  EVP_MD_CTX_free: procedure(ctx: Pointer); cdecl;
  EVP_sha256: function: Pointer; cdecl;
  EVP_DigestVerifyInit: function(ctx: Pointer; pctx: PPointer; typ: Pointer;
    e: Pointer; pkey: Pointer): Integer; cdecl;
  EVP_DigestVerifyUpdate: function(ctx: Pointer; const d: Pointer; cnt: NativeUInt): Integer; cdecl;
  EVP_DigestVerifyFinal: function(ctx: Pointer; const sig: PByte; siglen: NativeUInt): Integer; cdecl;
  EVP_PKEY_CTX_set_rsa_padding: function(ctx: Pointer; pad: Integer): Integer; cdecl;
  EVP_PKEY_CTX_set_rsa_pss_saltlen: function(ctx: Pointer; saltlen: Integer): Integer; cdecl;
  Bio, Key, Ctx, Pctx: Pointer;
  Pem, PemText: string;
  PemBytes, DataBytes, SigBytes, DerSig: TBytes;
  Data: string;

  function LoadCrypto: Pointer;
  begin
    {$IFDEF MSWINDOWS}
    Result := Pointer(LoadLibrary('libcrypto-3-x64.dll'));
    if Result = nil then
      Result := Pointer(LoadLibrary('libcrypto-3.dll'));
    if Result = nil then
      Result := Pointer(LoadLibrary('libeay32.dll'));
    {$ELSE}
    Result := Pointer(dlopen('libcrypto.so.3', RTLD_LAZY));
    if Result = nil then
      Result := Pointer(dlopen('libcrypto.so.1.1', RTLD_LAZY));
    {$ENDIF}
  end;

  function CryptoProc(const AName: PAnsiChar): Pointer;
  begin
    {$IFDEF MSWINDOWS}
    Result := GetProcAddress(HMODULE(Lib), AName);
    {$ELSE}
    Result := Pointer(dlsym(NativeUInt(Lib), AName));
    {$ENDIF}
  end;

begin
  Result := False;
  if LooksLikeJwk(APublicKey) then
    PemText := JwkToPublicPem(APublicKey)
  else if LooksLikePem(APublicKey) then
    PemText := APublicKey
  else
    Exit;
  if PemText = '' then
    Exit;

  Lib := LoadCrypto;
  if Lib = nil then
    Exit;
  try
    @BIO_new_mem_buf := CryptoProc('BIO_new_mem_buf');
    @BIO_free := CryptoProc('BIO_free');
    @PEM_read_bio_PUBKEY := CryptoProc('PEM_read_bio_PUBKEY');
    @EVP_PKEY_free := CryptoProc('EVP_PKEY_free');
    @EVP_MD_CTX_new := CryptoProc('EVP_MD_CTX_new');
    @EVP_MD_CTX_free := CryptoProc('EVP_MD_CTX_free');
    @EVP_sha256 := CryptoProc('EVP_sha256');
    @EVP_DigestVerifyInit := CryptoProc('EVP_DigestVerifyInit');
    @EVP_DigestVerifyUpdate := CryptoProc('EVP_DigestVerifyUpdate');
    @EVP_DigestVerifyFinal := CryptoProc('EVP_DigestVerifyFinal');
    @EVP_PKEY_CTX_set_rsa_padding := CryptoProc('EVP_PKEY_CTX_set_rsa_padding');
    @EVP_PKEY_CTX_set_rsa_pss_saltlen := CryptoProc('EVP_PKEY_CTX_set_rsa_pss_saltlen');
    if not Assigned(BIO_new_mem_buf) or not Assigned(BIO_free) or
       not Assigned(PEM_read_bio_PUBKEY) or not Assigned(EVP_PKEY_free) or
       not Assigned(EVP_MD_CTX_new) or not Assigned(EVP_MD_CTX_free) or
       not Assigned(EVP_sha256) or not Assigned(EVP_DigestVerifyInit) or
       not Assigned(EVP_DigestVerifyUpdate) or not Assigned(EVP_DigestVerifyFinal) then
      Exit;

    PemBytes := TEncoding.UTF8.GetBytes(PemText);
    Bio := BIO_new_mem_buf(@PemBytes[0], Length(PemBytes));
    if Bio = nil then
      Exit;
    try
      Key := PEM_read_bio_PUBKEY(Bio, nil, nil, nil);
    finally
      BIO_free(Bio);
    end;
    if Key = nil then
      Exit;
    try
      SigBytes := DecodeBase64UrlBytes(ASignatureB64Url);
      if Length(SigBytes) = 0 then
        Exit;
      if SameText(AAlgorithm, 'ES256') then
      begin
        DerSig := EcdsaRawToDer(SigBytes);
        if Length(DerSig) = 0 then
          Exit;
        SigBytes := DerSig;
      end;
      Data := AHeader + '.' + APayload;
      DataBytes := TEncoding.UTF8.GetBytes(Data);
      Ctx := EVP_MD_CTX_new;
      if Ctx = nil then
        Exit;
      try
        Pctx := nil;
        if EVP_DigestVerifyInit(Ctx, @Pctx, EVP_sha256, nil, Key) <> 1 then
          Exit;
        if SameText(AAlgorithm, 'PS256') then
        begin
          if not Assigned(EVP_PKEY_CTX_set_rsa_padding) or
             not Assigned(EVP_PKEY_CTX_set_rsa_pss_saltlen) then
            Exit;
          if EVP_PKEY_CTX_set_rsa_padding(Pctx, 6) <= 0 then
            Exit;
          if EVP_PKEY_CTX_set_rsa_pss_saltlen(Pctx, -1) <= 0 then
            Exit;
        end;
        if (Length(DataBytes) > 0) and
           (EVP_DigestVerifyUpdate(Ctx, @DataBytes[0], Length(DataBytes)) <> 1) then
          Exit;
        Result := EVP_DigestVerifyFinal(Ctx, @SigBytes[0], Length(SigBytes)) = 1;
      finally
        EVP_MD_CTX_free(Ctx);
      end;
    finally
      EVP_PKEY_free(Key);
    end;
  finally
    {$IFDEF MSWINDOWS}
    FreeLibrary(HMODULE(Lib));
    {$ELSE}
    dlclose(NativeUInt(Lib));
    {$ENDIF}
  end;
  Pem := PemText;
  if Pem = '' then
    Result := False;
end;

function TJwtTokenHandler.VerifySignature(const AToken: string): Boolean;
var
  dot1, dot2: Integer;
  header, payload,   signature: string;
  expectedSignature: string;
  headerJson: string;
begin
  Result := False;
  dot1 := AToken.IndexOf('.');
  if dot1 < 0 then
    Exit;
  
  dot2 := AToken.IndexOf('.', dot1 + 1);
  if dot2 < 0 then
    Exit;
    
  if AToken.IndexOf('.', dot2 + 1) >= 0 then
    Exit;

  header := AToken.Substring(0, dot1);
  payload := AToken.Substring(dot1 + 1, dot2 - dot1 - 1);
  signature := AToken.Substring(dot2 + 1);

  headerJson := Base64UrlDecode(header);
  if not HeaderAlgorithmMatches(headerJson, FAlgorithm) then
    Exit;
  
  if SameText(FAlgorithm, 'RS256') or SameText(FAlgorithm, 'ES256') or
     SameText(FAlgorithm, 'PS256') then
  begin
    if not (LooksLikePem(FPublicKey) or LooksLikeJwk(FPublicKey)) then
      Exit;
    Result := OpenSslVerifyJwt(FPublicKey, FAlgorithm, header, payload, signature);
  end
  else if SameText(FAlgorithm, 'HS256') then
  begin
    if LooksLikePem(FSecretKey) or LooksLikeJwk(FSecretKey) then
      Exit;
    expectedSignature := CreateSignature(header, payload);
    Result := ConstantTimeEqual(signature, expectedSignature);
  end;
end;

function TJwtTokenHandler.GetClaims(const AToken: string): TArray<TClaim>;
var
  dot1, dot2: Integer;
  payloadJson: string;
  payloadObj: TJSONObject;
  pair: TJSONPair;
  claimsList: IList<TClaim>;
  claim: TClaim;
begin
  SetLength(Result, 0);
  
  dot1 := AToken.IndexOf('.');
  if dot1 < 0 then
    Exit;
  
  dot2 := AToken.IndexOf('.', dot1 + 1);
  if dot2 < 0 then
    Exit;
  
  try
    payloadJson := Base64UrlDecode(AToken.Substring(dot1 + 1, dot2 - dot1 - 1));
    payloadObj := TJSONObject.ParseJSONValue(payloadJson) as TJSONObject;
    if payloadObj = nil then
      Exit;
    
    try
      claimsList := TCollections.CreateList<TClaim>;
      for pair in payloadObj do
      begin
        claim.ClaimType := pair.JsonString.Value;
        if pair.JsonValue is TJSONString then
          claim.Value := TJSONString(pair.JsonValue).Value
        else if pair.JsonValue is TJSONNumber then
          claim.Value := TJSONNumber(pair.JsonValue).ToString
        else if pair.JsonValue is TJSONBool then
          claim.Value := BoolToStr(TJSONBool(pair.JsonValue).AsBoolean, True)
        else
          claim.Value := pair.JsonValue.ToString;
        
        claimsList.Add(claim);
      end;
      
      Result := claimsList.ToArray;
    finally
      payloadObj.Free;
    end;
  except
    SetLength(Result, 0);
  end;
end;

function TJwtTokenHandler.ValidateToken(const AToken: string): TJwtValidationResult;
var
  claims: TArray<TClaim>;
  claim: TClaim;
  expClaim: string;
  expTime: Int64;
  issuerFound, audienceFound: Boolean;
begin
  Result.IsValid := False;
  Result.ErrorMessage := '';
  SetLength(Result.Claims, 0);
  
  if not VerifySignature(AToken) then
  begin
    Result.ErrorMessage := 'Invalid signature';
    Exit;
  end;
  
  claims := GetClaims(AToken);
  if Length(claims) = 0 then
  begin
    Result.ErrorMessage := 'Invalid token format';
    Exit;
  end;
  
  expClaim := '';
  for claim in claims do
  begin
    if claim.ClaimType = 'exp' then
    begin
      expClaim := claim.Value;
      Break;
    end;
  end;
  
  if expClaim <> '' then
  begin
    expTime := StrToInt64Def(expClaim, 0);
    if expTime > 0 then
    begin
      if DateTimeToUnix(Now, False) > expTime then
      begin
        Result.ErrorMessage := 'Token expired';
        Exit;
      end;
    end;
  end;
  
  if FIssuer <> '' then
  begin
    issuerFound := False;
    for claim in claims do
    begin
      if (claim.ClaimType = 'iss') and (claim.Value = FIssuer) then
      begin
        issuerFound := True;
        Break;
      end;
    end;
    
    if not issuerFound then
    begin
      Result.ErrorMessage := 'Invalid issuer';
      Exit;
    end;
  end;
  
  if FAudience <> '' then
  begin
    audienceFound := False;
    for claim in claims do
    begin
      if (claim.ClaimType = 'aud') and (claim.Value = FAudience) then
      begin
        audienceFound := True;
        Break;
      end;
    end;
    
    if not audienceFound then
    begin
      Result.ErrorMessage := 'Invalid audience';
      Exit;
    end;
  end;
  
  Result.IsValid := True;
  Result.Claims := claims;
end;

end.
