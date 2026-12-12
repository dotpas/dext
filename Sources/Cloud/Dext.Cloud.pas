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
{  Umbrella unit for Dext.Cloud (S53 + Front 2 §7 AddDextCloud).             }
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
  Dext.Cloud.Queue.ServiceBus,
  Dext.Cloud.Email,
  Dext.Cloud.Email.Ses,
  Dext.Cloud.Email.SendGrid,
  Dext.Cloud.DocumentDb,
  Dext.Cloud.DocumentDb.Cosmos,
  Dext.Cloud.Storage.Extensions,
  Dext.Cloud.Memory,
  Dext.Cloud.Extensions,
  Dext.Cloud.Aws.SigV4,
  Dext.Cloud.Azure.SharedKey,
  Dext.Cloud.Azure.ServiceBus.Sas;

type
  TDextStorageObject = Dext.Cloud.Storage.TDextStorageObject;
  IDextStorageProvider = Dext.Cloud.Storage.IDextStorageProvider;
  TDextS3Config = Dext.Cloud.Storage.TDextS3Config;
  TDextAzureBlobConfig = Dext.Cloud.Storage.TDextAzureBlobConfig;
  EDextStorageException = Dext.Cloud.Storage.EDextStorageException;
  TDextS3StorageProvider = Dext.Cloud.Storage.S3.TDextS3StorageProvider;
  TDextAzureBlobProvider = Dext.Cloud.Storage.Azure.TDextAzureBlobProvider;
  TDextQueueMessage = Dext.Cloud.Queue.TDextQueueMessage;
  IDextQueueProvider = Dext.Cloud.Queue.IDextQueueProvider;
  TDextSqsConfig = Dext.Cloud.Queue.TDextSqsConfig;
  TDextSqsQueueProvider = Dext.Cloud.Queue.Sqs.TDextSqsQueueProvider;
  TDextServiceBusConfig = Dext.Cloud.Queue.ServiceBus.TDextServiceBusConfig;
  TDextServiceBusQueueProvider = Dext.Cloud.Queue.ServiceBus.TDextServiceBusQueueProvider;
  TDextEmailMessage = Dext.Cloud.Email.TDextEmailMessage;
  TDextEmailSendResult = Dext.Cloud.Email.TDextEmailSendResult;
  IDextEmailProvider = Dext.Cloud.Email.IDextEmailProvider;
  TDextSesConfig = Dext.Cloud.Email.TDextSesConfig;
  TDextSesEmailProvider = Dext.Cloud.Email.Ses.TDextSesEmailProvider;
  TDextSendGridConfig = Dext.Cloud.Email.SendGrid.TDextSendGridConfig;
  TDextSendGridEmailProvider = Dext.Cloud.Email.SendGrid.TDextSendGridEmailProvider;
  TDextDocumentDbItem = Dext.Cloud.DocumentDb.TDextDocumentDbItem;
  IDextDocumentDbProvider = Dext.Cloud.DocumentDb.IDextDocumentDbProvider;
  EDextDocumentDbException = Dext.Cloud.DocumentDb.EDextDocumentDbException;
  TDextCosmosDbConfig = Dext.Cloud.DocumentDb.TDextCosmosDbConfig;
  TDextCosmosDbProvider = Dext.Cloud.DocumentDb.Cosmos.TDextCosmosDbProvider;
  TDextCosmosMasterKeyAuth = Dext.Cloud.DocumentDb.Cosmos.TDextCosmosMasterKeyAuth;
  TDextAwsSigV4 = Dext.Cloud.Aws.SigV4.TDextAwsSigV4;
  TSigV4Request = Dext.Cloud.Aws.SigV4.TSigV4Request;
  TSigV4SignResult = Dext.Cloud.Aws.SigV4.TSigV4SignResult;
  TDextAzureSharedKey = Dext.Cloud.Azure.SharedKey.TDextAzureSharedKey;
  TDextServiceBusSas = Dext.Cloud.Azure.ServiceBus.Sas.TDextServiceBusSas;
  TDextS3ConfigProc = Dext.Cloud.Storage.Extensions.TDextS3ConfigProc;
  TDextAzureBlobConfigProc = Dext.Cloud.Storage.Extensions.TDextAzureBlobConfigProc;
  TDextSqsConfigProc = Dext.Cloud.Storage.Extensions.TDextSqsConfigProc;
  TDextServiceBusConfigProc = Dext.Cloud.Storage.Extensions.TDextServiceBusConfigProc;
  TDextSesConfigProc = Dext.Cloud.Storage.Extensions.TDextSesConfigProc;
  TDextSendGridConfigProc = Dext.Cloud.Storage.Extensions.TDextSendGridConfigProc;
  TDextCosmosDbConfigProc = Dext.Cloud.Storage.Extensions.TDextCosmosDbConfigProc;
  TMemoryStorageProvider = Dext.Cloud.Memory.TMemoryStorageProvider;
  TMemoryQueueProvider = Dext.Cloud.Memory.TMemoryQueueProvider;
  TMemoryEmailProvider = Dext.Cloud.Memory.TMemoryEmailProvider;
  TMemoryDocumentDbProvider = Dext.Cloud.Memory.TMemoryDocumentDbProvider;
  TDextCloudOptions = Dext.Cloud.Extensions.TDextCloudOptions;
  IDextCloud = Dext.Cloud.Extensions.IDextCloud;
  TDextCloudFacade = Dext.Cloud.Extensions.TDextCloudFacade;
  TDextCloudServiceExtensions = Dext.Cloud.Extensions.TDextCloudServiceExtensions;

implementation

end.
