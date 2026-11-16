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
{  Umbrella unit for Dext.Cloud (S53 storage + queues).                     }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud;

{$I Dext.inc}

interface

uses
  Dext.Cloud.Storage,
  Dext.Cloud.Storage.S3,
  Dext.Cloud.Storage.Azure,
  Dext.Cloud.Queue,
  Dext.Cloud.Queue.Sqs,
  Dext.Cloud.Storage.Extensions,
  Dext.Cloud.Aws.SigV4,
  Dext.Cloud.Azure.SharedKey;

type
  /// <summary>Alias: object listing metadata.</summary>
  TDextStorageObject = Dext.Cloud.Storage.TDextStorageObject;
  /// <summary>Alias: vendor-neutral storage contract.</summary>
  IDextStorageProvider = Dext.Cloud.Storage.IDextStorageProvider;
  /// <summary>Alias: S3-compatible configuration.</summary>
  TDextS3Config = Dext.Cloud.Storage.TDextS3Config;
  /// <summary>Alias: Azure Blob configuration.</summary>
  TDextAzureBlobConfig = Dext.Cloud.Storage.TDextAzureBlobConfig;
  /// <summary>Alias: storage / S3 errors.</summary>
  EDextStorageException = Dext.Cloud.Storage.EDextStorageException;
  /// <summary>Alias: S3-compatible provider.</summary>
  TDextS3StorageProvider = Dext.Cloud.Storage.S3.TDextS3StorageProvider;
  /// <summary>Alias: Azure Blob provider.</summary>
  TDextAzureBlobProvider = Dext.Cloud.Storage.Azure.TDextAzureBlobProvider;
  /// <summary>Alias: queue message.</summary>
  TDextQueueMessage = Dext.Cloud.Queue.TDextQueueMessage;
  /// <summary>Alias: vendor-neutral queue contract.</summary>
  IDextQueueProvider = Dext.Cloud.Queue.IDextQueueProvider;
  /// <summary>Alias: SQS configuration.</summary>
  TDextSqsConfig = Dext.Cloud.Queue.TDextSqsConfig;
  /// <summary>Alias: SQS provider.</summary>
  TDextSqsQueueProvider = Dext.Cloud.Queue.Sqs.TDextSqsQueueProvider;
  /// <summary>Alias: AWS SigV4 helpers.</summary>
  TDextAwsSigV4 = Dext.Cloud.Aws.SigV4.TDextAwsSigV4;
  /// <summary>Alias: SigV4 request input.</summary>
  TSigV4Request = Dext.Cloud.Aws.SigV4.TSigV4Request;
  /// <summary>Alias: SigV4 sign result.</summary>
  TSigV4SignResult = Dext.Cloud.Aws.SigV4.TSigV4SignResult;
  /// <summary>Alias: Azure Shared Key helpers.</summary>
  TDextAzureSharedKey = Dext.Cloud.Azure.SharedKey.TDextAzureSharedKey;
  /// <summary>Alias: S3 config configurator.</summary>
  TDextS3ConfigProc = Dext.Cloud.Storage.Extensions.TDextS3ConfigProc;
  /// <summary>Alias: Azure Blob config configurator.</summary>
  TDextAzureBlobConfigProc = Dext.Cloud.Storage.Extensions.TDextAzureBlobConfigProc;
  /// <summary>Alias: SQS config configurator.</summary>
  TDextSqsConfigProc = Dext.Cloud.Storage.Extensions.TDextSqsConfigProc;

implementation

end.
