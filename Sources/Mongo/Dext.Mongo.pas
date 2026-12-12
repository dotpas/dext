{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S81 — Facade for Dext.Mongo document API.                                }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo;

{$I Dext.inc}

interface

uses
  Dext.Mongo.Attributes,
  Dext.Mongo.Client,
  Dext.Mongo.Filter,
  Dext.Mongo.Builders,
  Dext.Mongo.Aggregate,
  Dext.Mongo.ChangeStreams,
  Dext.Mongo.VectorSearch,
  Dext.Mongo.Memory,
  Dext.Mongo.Bson,
  Dext.Mongo.Wire,
  Dext.Mongo.Extensions;

type
  BsonIdAttribute = Dext.Mongo.Attributes.BsonIdAttribute;
  BsonElementAttribute = Dext.Mongo.Attributes.BsonElementAttribute;
  BsonIgnoreAttribute = Dext.Mongo.Attributes.BsonIgnoreAttribute;
  BsonId = Dext.Mongo.Attributes.BsonId;
  BsonElement = Dext.Mongo.Attributes.BsonElement;
  BsonIgnore = Dext.Mongo.Attributes.BsonIgnore;

  EDextMongoException = Dext.Mongo.Client.EDextMongoException;
  TMongoConnectionString = Dext.Mongo.Client.TMongoConnectionString;
  IMongoCollection = Dext.Mongo.Client.IMongoCollection;
  IMongoDatabase = Dext.Mongo.Client.IMongoDatabase;
  IMongoClient = Dext.Mongo.Client.IMongoClient;
  IMongoDocumentStore = Dext.Mongo.Client.IMongoDocumentStore;
  TMongoMapper = Dext.Mongo.Client.TMongoMapper;
  // TMongoCollectionOf<T> — use Dext.Mongo.Client.TMongoCollectionOf<T>
  TMongoClient = Dext.Mongo.Client.TMongoClient;

  TMongoFilterMatcher = Dext.Mongo.Filter.TMongoFilterMatcher;
  TMongoUpdateNormalizer = Dext.Mongo.Filter.TMongoUpdateNormalizer;

  TMongoFilterDefinition = Dext.Mongo.Builders.TMongoFilterDefinition;
  TMongoProjectionDefinition = Dext.Mongo.Builders.TMongoProjectionDefinition;
  TMongoSortDefinition = Dext.Mongo.Builders.TMongoSortDefinition;
  TMongoUpdateDefinition = Dext.Mongo.Builders.TMongoUpdateDefinition;
  TMongoExpressionRenderer = Dext.Mongo.Builders.TMongoExpressionRenderer;
  TMongoElementNames = Dext.Mongo.Builders.TMongoElementNames;
  TMongoPrototype = Dext.Mongo.Builders.TMongoPrototype;
  TMongoFilter = Dext.Mongo.Builders.TMongoFilter;
  // TMongoBuilders<T> / TMongoCollectionFluent<T> / TMongoFindFluent<T> —
  // use Dext.Mongo.Builders (generic types are not re-exported here).

  TMongoAggregateRunner = Dext.Mongo.Aggregate.TMongoAggregateRunner;
  TMongoChangeOperation = Dext.Mongo.ChangeStreams.TMongoChangeOperation;
  TMongoChangeEvent = Dext.Mongo.ChangeStreams.TMongoChangeEvent;
  IMongoChangeStream = Dext.Mongo.ChangeStreams.IMongoChangeStream;
  IMongoChangeStreamHub = Dext.Mongo.ChangeStreams.IMongoChangeStreamHub;
  TMongoChangeStreams = Dext.Mongo.ChangeStreams.TMongoChangeStreams;
  TMemoryChangeStreamHub = Dext.Mongo.ChangeStreams.TMemoryChangeStreamHub;
  TMongoVectorSearchOptions = Dext.Mongo.VectorSearch.TMongoVectorSearchOptions;
  TMongoVectorSearch = Dext.Mongo.VectorSearch.TMongoVectorSearch;  TMemoryMongoStore = Dext.Mongo.Memory.TMemoryMongoStore;
  TMongoBson = Dext.Mongo.Bson.TMongoBson;
  IMongoWireTransport = Dext.Mongo.Wire.IMongoWireTransport;
  TMongoOpMsg = Dext.Mongo.Wire.TMongoOpMsg;
  TMockMongoWireTransport = Dext.Mongo.Wire.TMockMongoWireTransport;
  TTcpMongoWireTransport = Dext.Mongo.Wire.TTcpMongoWireTransport;
  TWireMongoStore = Dext.Mongo.Wire.TWireMongoStore;
  TMongoServiceExtensions = Dext.Mongo.Extensions.TMongoServiceExtensions;

implementation

end.
