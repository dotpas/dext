{***************************************************************************}
{                                                                           }
{  Fixture unit for dext doc XMLDoc / generics export tests.                }
{                                                                           }
{***************************************************************************}
unit DocGenSample;

interface

type
  /// <summary>
  ///   A generic box that holds a value of type T.
  /// </summary>
  /// <remarks>
  ///   Used by dext doc unit tests. Do not remove XMLDoc tags.
  /// </remarks>
  TBox<T> = record
  private
    FValue: T;
  public
    /// <summary>Creates a box with the given value.</summary>
    /// <param name="AValue">The value to store inside the box.</param>
    constructor Create(const AValue: T);

    /// <summary>Returns the boxed value.</summary>
    /// <returns>The stored value of type T.</returns>
    function GetValue: T;

    /// <summary>Maps this box into another generic box of strings.</summary>
    /// <param name="ALabel">Label used when building the string box.</param>
    /// <returns>A string box derived from this value.</returns>
    function MapToLabel(const ALabel: string): TBox<string>;
  end;

  /// <summary>Non-generic companion for MD/OpenAPI export smoke.</summary>
  TLabelPair = record
    Name: string;
    Value: string;
  end;

implementation

constructor TBox<T>.Create(const AValue: T);
begin
  FValue := AValue;
end;

function TBox<T>.GetValue: T;
begin
  Result := FValue;
end;

function TBox<T>.MapToLabel(const ALabel: string): TBox<string>;
begin
  Result := TBox<string>.Create(ALabel);
end;

end.
