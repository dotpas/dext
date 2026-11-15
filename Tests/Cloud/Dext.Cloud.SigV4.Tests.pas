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
{           software distributed under the LICENSE is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.SigV4.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Cloud.Aws.SigV4,
  Dext.Cloud.Azure.SharedKey,
  Dext.Cloud.Storage,
  Dext.Cloud.Storage.S3;

type
  [TestFixture('Dext.Cloud AWS SigV4')]
  TDextAwsSigV4Tests = class
  public
    [Test]
    procedure EmptyPayloadHash_ShouldMatchAwsKnownValue;
    [Test]
    procedure UriEncode_ShouldKeepUnreservedAndEncodeSlashWhenAsked;
    [Test]
    procedure EncodePath_ShouldEncodeSegmentsKeepSlashes;
    [Test]
    procedure Sign_ShouldProduceAuthorizationAndRequiredHeaders;
    [Test]
    procedure Sign_ShouldBeStableForFixedTimestamp;
    [Test]
    procedure PresignUrl_ShouldContainRequiredQueryParams;
    [Test]
    procedure HashStream_ShouldMatchEmptyAndNonEmpty;
  end;

  [TestFixture('Dext.Cloud S3 Config')]
  TDextS3ConfigTests = class
  public
    [Test]
    procedure ForAws_ShouldUseVirtualHostedDefaults;
    [Test]
    procedure ForMinIO_ShouldUsePathStyle;
    [Test]
    procedure Default_ShouldEnableMultipartThreshold;
  end;

  [TestFixture('Dext.Cloud S3 Multipart')]
  TDextS3MultipartTests = class
  public
    [Test]
    procedure BuildCompleteXml_ShouldIncludePartsAndQuotedEtags;
  end;

  [TestFixture('Dext.Cloud Azure Shared Key')]
  TDextAzureSharedKeyTests = class
  public
    [Test]
    procedure AuthorizationHeader_ShouldStartWithSharedKey;
    [Test]
    procedure BuildBlobReadSas_ShouldContainRequiredParams;
    [Test]
    procedure ForAzure_ShouldSetPublicEndpoint;
  end;

implementation

uses
  System.DateUtils;

{ TDextAwsSigV4Tests }

procedure TDextAwsSigV4Tests.EmptyPayloadHash_ShouldMatchAwsKnownValue;
begin
  Should(TDextAwsSigV4.EmptyPayloadHash).Be(
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
end;

procedure TDextAwsSigV4Tests.UriEncode_ShouldKeepUnreservedAndEncodeSlashWhenAsked;
begin
  Should(TDextAwsSigV4.UriEncode('abc-._~XYZ012', True)).Be('abc-._~XYZ012');
  Should(TDextAwsSigV4.UriEncode('a/b', True)).Be('a%2Fb');
  Should(TDextAwsSigV4.UriEncode('a/b', False)).Be('a/b');
  Should(TDextAwsSigV4.UriEncode('a b', True)).Be('a%20b');
end;

procedure TDextAwsSigV4Tests.EncodePath_ShouldEncodeSegmentsKeepSlashes;
begin
  Should(TDextAwsSigV4.EncodePath('/foo/bar')).Be('/foo/bar');
  Should(TDextAwsSigV4.EncodePath('/foo bar/baz')).Be('/foo%20bar/baz');
  Should(TDextAwsSigV4.EncodePath('/')).Be('/');
end;

procedure TDextAwsSigV4Tests.Sign_ShouldProduceAuthorizationAndRequiredHeaders;
var
  Request: TSigV4Request;
  Signed: TSigV4SignResult;
begin
  Request.Method := 'GET';
  Request.CanonicalUri := '/test.txt';
  Request.CanonicalQueryString := '';
  Request.Host := 'examplebucket.s3.amazonaws.com';
  Request.Region := 'us-east-1';
  Request.Service := 's3';
  Request.AccessKey := 'AKIAIOSFODNN7EXAMPLE';
  Request.SecretKey := 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY';
  Request.RequestTimeUtc := EncodeDateTime(2013, 5, 24, 0, 0, 0, 0);
  Request.PayloadHashHex := TDextAwsSigV4.EmptyPayloadHash;
  Request.ExtraHeaders := nil;

  Signed := TDextAwsSigV4.Sign(Request);
  Should(Signed.Authorization.StartsWith('AWS4-HMAC-SHA256 Credential=')).BeTrue;
  Should(Signed.Authorization.Contains('AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request')).BeTrue;
  Should(Signed.Authorization.Contains('SignedHeaders=')).BeTrue;
  Should(Signed.Authorization.Contains('Signature=')).BeTrue;
  Should(Signed.AmzDate).Be('20130524T000000Z');
  Should(Signed.DateStamp).Be('20130524');
  Should(Signed.Headers.ContainsKey('Authorization')).BeTrue;
  Should(Signed.Headers.ContainsKey('x-amz-date')).BeTrue;
  Should(Signed.Headers.ContainsKey('x-amz-content-sha256')).BeTrue;
  Should(Length(Signed.Signature)).Be(64);
end;

procedure TDextAwsSigV4Tests.Sign_ShouldBeStableForFixedTimestamp;
var
  Request: TSigV4Request;
  First: TSigV4SignResult;
  Second: TSigV4SignResult;
begin
  Request.Method := 'PUT';
  Request.CanonicalUri := '/mybucket/obj.txt';
  Request.CanonicalQueryString := '';
  Request.Host := 's3.us-east-1.amazonaws.com';
  Request.Region := 'us-east-1';
  Request.Service := 's3';
  Request.AccessKey := 'AKID';
  Request.SecretKey := 'SECRET';
  Request.RequestTimeUtc := EncodeDateTime(2024, 1, 15, 12, 0, 0, 0);
  Request.PayloadHashHex := TDextAwsSigV4.EmptyPayloadHash;
  Request.ExtraHeaders := nil;

  First := TDextAwsSigV4.Sign(Request);
  Second := TDextAwsSigV4.Sign(Request);
  Should(First.Signature).Be(Second.Signature);
  Should(First.Authorization).Be(Second.Authorization);
  Should(First.CanonicalRequest).Be(Second.CanonicalRequest);
end;

procedure TDextAwsSigV4Tests.PresignUrl_ShouldContainRequiredQueryParams;
var
  Url: string;
begin
  Url := TDextAwsSigV4.PresignUrl(
    'https://mybucket.s3.us-east-1.amazonaws.com',
    '/file.pdf',
    'mybucket.s3.us-east-1.amazonaws.com',
    'AKID', 'SECRET', 'us-east-1', 's3',
    900, EncodeDateTime(2024, 6, 1, 10, 0, 0, 0), 'GET');

  Should(Url.StartsWith('https://mybucket.s3.us-east-1.amazonaws.com/file.pdf?')).BeTrue;
  Should(Url.Contains('X-Amz-Algorithm=AWS4-HMAC-SHA256')).BeTrue;
  Should(Url.Contains('X-Amz-Credential=')).BeTrue;
  Should(Url.Contains('X-Amz-Date=')).BeTrue;
  Should(Url.Contains('X-Amz-Expires=900')).BeTrue;
  Should(Url.Contains('X-Amz-SignedHeaders=host')).BeTrue;
  Should(Url.Contains('X-Amz-Signature=')).BeTrue;
end;

procedure TDextAwsSigV4Tests.HashStream_ShouldMatchEmptyAndNonEmpty;
var
  Stream: TMemoryStream;
  Bytes: TBytes;
begin
  Should(TDextAwsSigV4.HashStreamHex(nil)).Be(TDextAwsSigV4.EmptyPayloadHash);

  Stream := TMemoryStream.Create;
  try
    Should(TDextAwsSigV4.HashStreamHex(Stream)).Be(TDextAwsSigV4.EmptyPayloadHash);
    Bytes := TEncoding.UTF8.GetBytes('hello');
    Stream.WriteBuffer(Bytes[0], Length(Bytes));
    Should(TDextAwsSigV4.HashStreamHex(Stream)).Be(TDextAwsSigV4.HashPayloadHex(Bytes));
  finally
    Stream.Free;
  end;
end;

{ TDextS3ConfigTests }

procedure TDextS3ConfigTests.ForAws_ShouldUseVirtualHostedDefaults;
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.ForAws('A', 'S', 'sa-east-1');
  Should(Config.Region).Be('sa-east-1');
  Should(Config.Endpoint).Be('s3.sa-east-1.amazonaws.com');
  Should(Config.UsePathStyle).BeFalse;
  Should(Config.UseSSL).BeTrue;
end;

procedure TDextS3ConfigTests.ForMinIO_ShouldUsePathStyle;
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.ForMinIO('A', 'S', 'localhost:9000', False);
  Should(Config.Endpoint).Be('localhost:9000');
  Should(Config.UsePathStyle).BeTrue;
  Should(Config.UseSSL).BeFalse;
end;

procedure TDextS3ConfigTests.Default_ShouldEnableMultipartThreshold;
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.Default;
  Should(Config.MultipartThresholdBytes).Be(8 * 1024 * 1024);
  Should(Config.MultipartPartSizeBytes).Be(8 * 1024 * 1024);
end;

{ TDextS3MultipartTests }

procedure TDextS3MultipartTests.BuildCompleteXml_ShouldIncludePartsAndQuotedEtags;
var
  Xml: string;
  Parts: TArray<Integer>;
  Etags: TArray<string>;
begin
  SetLength(Parts, 2);
  Parts[0] := 1;
  Parts[1] := 2;
  SetLength(Etags, 2);
  Etags[0] := 'aaa';
  Etags[1] := '"bbb"';
  Xml := TDextS3StorageProvider.BuildCompleteMultipartXml(Parts, Etags);
  Should(Xml.Contains('<PartNumber>1</PartNumber>')).BeTrue;
  Should(Xml.Contains('<ETag>"aaa"</ETag>')).BeTrue;
  Should(Xml.Contains('<ETag>"bbb"</ETag>')).BeTrue;
  Should(Xml.StartsWith('<CompleteMultipartUpload>')).BeTrue;
end;

{ TDextAzureSharedKeyTests }

procedure TDextAzureSharedKeyTests.AuthorizationHeader_ShouldStartWithSharedKey;
var
  Req: TAzureSharedKeyRequest;
  StringToSign: string;
  Auth: string;
begin
  Req.Method := 'GET';
  Req.ContentLength := '';
  Req.ContentType := '';
  Req.CanonicalizedHeaders := 'x-ms-date:2024-01-01T00:00:00Z'#10'x-ms-version:2020-10-02'#10;
  Req.CanonicalizedResource := '/devstoreaccount1/container/blob';
  StringToSign := TDextAzureSharedKey.BuildStringToSign(Req);
  Auth := TDextAzureSharedKey.AuthorizationHeader(
    'devstoreaccount1',
    'Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==',
    StringToSign);
  Should(Auth.StartsWith('SharedKey devstoreaccount1:')).BeTrue;
  Should(Length(Auth) > Length('SharedKey devstoreaccount1:')).BeTrue;
end;

procedure TDextAzureSharedKeyTests.BuildBlobReadSas_ShouldContainRequiredParams;
var
  Sas: string;
begin
  Sas := TDextAzureSharedKey.BuildBlobReadSas(
    'acct',
    'Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==',
    'container', 'file.bin',
    EncodeDateTime(2024, 6, 1, 12, 0, 0, 0), 'r', '2020-10-02');
  Should(Sas.Contains('sv=')).BeTrue;
  Should(Sas.Contains('se=')).BeTrue;
  Should(Sas.Contains('sr=b')).BeTrue;
  Should(Sas.Contains('sp=r')).BeTrue;
  Should(Sas.Contains('sig=')).BeTrue;
end;

procedure TDextAzureSharedKeyTests.ForAzure_ShouldSetPublicEndpoint;
var
  Config: TDextAzureBlobConfig;
begin
  Config := TDextAzureBlobConfig.ForAzure('myacct', 'key');
  Should(Config.Endpoint).Be('myacct.blob.core.windows.net');
  Should(Config.UseSSL).BeTrue;
end;

end.
