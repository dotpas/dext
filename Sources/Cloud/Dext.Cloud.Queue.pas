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
{  Created: 2026-11-16                                                      }
{                                                                           }
{  S53 — Vendor-neutral cloud queue contracts.                              }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Queue;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Threading.Async;

type
  /// <summary>One message received from a queue.</summary>
  TDextQueueMessage = record
    /// <summary>Provider message id.</summary>
    MessageId: string;
    /// <summary>Opaque handle required to delete (SQS receipt handle).</summary>
    ReceiptHandle: string;
    /// <summary>UTF-8 body.</summary>
    Body: string;
  end;

  /// <summary>Vendor-neutral queue surface (SQS first; Service Bus later).</summary>
  IDextQueueProvider = interface
    ['{C4E91A70-2F8B-4D1E-9A55-7B0C3D8E1F22}']
    /// <summary>Sends a UTF-8 message body to the queue URL / name.</summary>
    function SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
    /// <summary>Receives up to AMaxMessages (long-poll when AWaitSeconds &gt; 0).</summary>
    function ReceiveAsync(const AQueueUrl: string; AMaxMessages: Integer = 1;
      AWaitSeconds: Integer = 0): TAsyncBuilder<TArray<TDextQueueMessage>>;
    /// <summary>Deletes a previously received message.</summary>
    function DeleteAsync(const AQueueUrl, AReceiptHandle: string): TAsyncBuilder<Boolean>;
  end;

  /// <summary>Raised for queue configuration or protocol errors.</summary>
  EDextQueueException = class(Exception);

  /// <summary>AWS SQS client configuration.</summary>
  TDextSqsConfig = record
    AccessKey: string;
    SecretKey: string;
    Region: string;
    /// <summary>Optional custom endpoint (LocalStack / ElasticMQ).</summary>
    Endpoint: string;
    UseSSL: Boolean;
    class function Default: TDextSqsConfig; static;
    class function ForAws(const AAccessKey, ASecretKey, ARegion: string): TDextSqsConfig; static;
  end;

implementation

class function TDextSqsConfig.Default: TDextSqsConfig;
begin
  Result.AccessKey := '';
  Result.SecretKey := '';
  Result.Region := 'us-east-1';
  Result.Endpoint := '';
  Result.UseSSL := True;
end;

class function TDextSqsConfig.ForAws(const AAccessKey, ASecretKey,
  ARegion: string): TDextSqsConfig;
begin
  Result := Default;
  Result.AccessKey := AAccessKey;
  Result.SecretKey := ASecretKey;
  if ARegion <> '' then
    Result.Region := ARegion;
end;

end.
