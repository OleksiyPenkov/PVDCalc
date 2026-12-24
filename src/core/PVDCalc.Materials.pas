unit PVDCalc.Materials;

interface

uses
  System.SysUtils, System.IOUtils, System.JSON,
  System.Generics.Collections, System.Generics.Defaults;

type
  TElementFraction = record
    Symbol: string;
    AtomicNumberZ: Integer;
    MassAmu: Double;
    Fraction: Double;
    SurfaceBindingEv: Double;
  end;

  TCompoundSpec = record
    Formula: string;
    MetalStoichX, ReactiveStoichY: Double;
    DensityGcm3, SurfaceBindingEv, SputterYieldAt500eV, GammaSEE,
    DischargeVoltageV, AlphaTarget, AlphaWall: Double;
    NegIonSpecies: string;
    NegIonYield: Double;
  end;

  TMaterialEntry = record
    Symbol: string;
    AtomicNumberZ: Integer;
    MassAmu, DensityGcm3, SurfaceBindingEv, MetallicYieldAt500eV,
    GammaSEE, MetallicVoltageV: Double;
    IsGas, IsCompoundTarget: Boolean;
    Components: TArray<TElementFraction>;
    Oxide, Nitride: TCompoundSpec;
  end;

  TMaterialLibrary = class
  private
    FEntries: TList<TMaterialEntry>;
    FIndexBySymbol: TDictionary<string, Integer>;
    class function ParseCompound(AObj: TJSONObject): TCompoundSpec; static;
    class function ParseComponents(AArr: TJSONArray): TArray<TElementFraction>; static;
    class function ParseEntry(AObj: TJSONObject): TMaterialEntry; static;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromFile(const APath: string);
    function FindBySymbol(const ASymbol: string; out AEntry: TMaterialEntry): Boolean;
    function ListSymbols: TArray<string>;
    function Count: Integer;
    function GetEntries: TArray<TMaterialEntry>;
  end;

function CompoundDepositingMetalFraction(const AMat: TMaterialEntry): Double;

implementation

uses
  PVDCalc.Types;

function ReadJsonString(AObj: TJSONObject; const AKey, ADefault: string): string;
begin
  if (AObj = nil) or (not AObj.TryGetValue<string>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonInt(AObj: TJSONObject; const AKey: string; ADefault: Integer): Integer;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Integer>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonDouble(AObj: TJSONObject; const AKey: string; ADefault: Double): Double;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Double>(AKey, Result)) then
    Result := ADefault;
end;

function ReadJsonBool(AObj: TJSONObject; const AKey: string; ADefault: Boolean): Boolean;
begin
  if (AObj = nil) or (not AObj.TryGetValue<Boolean>(AKey, Result)) then
    Result := ADefault;
end;

constructor TMaterialLibrary.Create;
begin
  inherited Create;
  FEntries := TList<TMaterialEntry>.Create;
  FIndexBySymbol := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
end;

destructor TMaterialLibrary.Destroy;
begin
  FIndexBySymbol.Free;
  FEntries.Free;
  inherited Destroy;
end;

class function TMaterialLibrary.ParseCompound(AObj: TJSONObject): TCompoundSpec;
begin
  Result := Default(TCompoundSpec);
  if AObj = nil then
  begin
    Result.NegIonSpecies := 'none';
    Exit;
  end;
  Result.Formula := ReadJsonString(AObj, 'formula', '');
  Result.MetalStoichX := ReadJsonDouble(AObj, 'metal_stoich_x', 0.0);
  Result.ReactiveStoichY := ReadJsonDouble(AObj, 'reactive_stoich_y', 0.0);
  Result.DensityGcm3 := ReadJsonDouble(AObj, 'density_g_cm3', 0.0);
  Result.SurfaceBindingEv := ReadJsonDouble(AObj, 'surface_binding_ev', 0.0);
  Result.SputterYieldAt500eV := ReadJsonDouble(AObj, 'sputter_yield_500ev', 0.0);
  Result.GammaSEE := ReadJsonDouble(AObj, 'gamma_see', 0.0);
  Result.DischargeVoltageV := ReadJsonDouble(AObj, 'discharge_voltage_v', 0.0);
  Result.AlphaTarget := ReadJsonDouble(AObj, 'alpha_target', 0.0);
  Result.AlphaWall := ReadJsonDouble(AObj, 'alpha_wall', 0.0);
  Result.NegIonSpecies := ReadJsonString(AObj, 'neg_ion_species', 'none');
  Result.NegIonYield := ReadJsonDouble(AObj, 'neg_ion_yield', 0.0);
end;

class function TMaterialLibrary.ParseComponents(AArr: TJSONArray): TArray<TElementFraction>;
var
  I, Count: Integer;
  ItemObj: TJSONObject;
begin
  if (AArr = nil) or (AArr.Count = 0) then
  begin
    SetLength(Result, 0);
    Exit;
  end;

  SetLength(Result, AArr.Count);
  Count := 0;
  for I := 0 to AArr.Count - 1 do
  begin
    if not (AArr.Items[I] is TJSONObject) then
      Continue;
    ItemObj := TJSONObject(AArr.Items[I]);
    Result[Count] := Default(TElementFraction);
    Result[Count].Symbol := ReadJsonString(ItemObj, 'symbol', '');
    Result[Count].AtomicNumberZ := ReadJsonInt(ItemObj, 'atomic_number_z', 0);
    Result[Count].MassAmu := ReadJsonDouble(ItemObj, 'mass_amu', 0.0);
    Result[Count].Fraction := ReadJsonDouble(ItemObj, 'fraction', 0.0);
    Result[Count].SurfaceBindingEv := ReadJsonDouble(ItemObj, 'surface_binding_ev', 0.0);
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

class function TMaterialLibrary.ParseEntry(AObj: TJSONObject): TMaterialEntry;
var
  SubVal: TJSONValue;
begin
  Result := Default(TMaterialEntry);
  Result.Symbol := ReadJsonString(AObj, 'symbol', '');
  Result.AtomicNumberZ := ReadJsonInt(AObj, 'atomic_number_z', 0);
  Result.MassAmu := ReadJsonDouble(AObj, 'mass_amu', 0.0);
  Result.DensityGcm3 := ReadJsonDouble(AObj, 'density_g_cm3', 0.0);
  Result.SurfaceBindingEv := ReadJsonDouble(AObj, 'surface_binding_ev', 0.0);
  Result.MetallicYieldAt500eV := ReadJsonDouble(AObj, 'metallic_yield_500ev', 0.0);
  Result.GammaSEE := ReadJsonDouble(AObj, 'gamma_see', 0.0);
  Result.MetallicVoltageV := ReadJsonDouble(AObj, 'metallic_voltage_v', 0.0);
  Result.IsGas := ReadJsonBool(AObj, 'is_gas', False);
  Result.IsCompoundTarget := ReadJsonBool(AObj, 'is_compound_target', False);

  SubVal := AObj.GetValue('components');
  if SubVal is TJSONArray then
    Result.Components := ParseComponents(TJSONArray(SubVal))
  else
    SetLength(Result.Components, 0);

  SubVal := AObj.GetValue('oxide');
  if SubVal is TJSONObject then
    Result.Oxide := ParseCompound(TJSONObject(SubVal))
  else
    Result.Oxide := ParseCompound(nil);

  SubVal := AObj.GetValue('nitride');
  if SubVal is TJSONObject then
    Result.Nitride := ParseCompound(TJSONObject(SubVal))
  else
    Result.Nitride := ParseCompound(nil);
end;

procedure TMaterialLibrary.LoadFromFile(const APath: string);
var
  JsonText: string;
  RootVal, MaterialsVal: TJSONValue;
  RootObj, ItemObj: TJSONObject;
  MaterialsArr: TJSONArray;
  I, Idx: Integer;
  Entry: TMaterialEntry;
begin
  if not TFile.Exists(APath) then
    raise EFileNotFoundException.CreateFmt('Materials database not found: %s', [APath]);

  JsonText := TFile.ReadAllText(APath, TEncoding.UTF8);
  RootVal := TJSONObject.ParseJSONValue(JsonText);
  if RootVal = nil then
    raise EJSONException.CreateFmt('Invalid JSON in materials database: %s', [APath]);

  try
    if not (RootVal is TJSONObject) then
      raise EJSONException.Create('Materials database root must be a JSON object');

    RootObj := TJSONObject(RootVal);
    MaterialsVal := RootObj.GetValue('materials');
    if not (MaterialsVal is TJSONArray) then
      raise EJSONException.Create('Materials database missing "materials" array');

    MaterialsArr := TJSONArray(MaterialsVal);
    FEntries.Clear;
    FIndexBySymbol.Clear;

    for I := 0 to MaterialsArr.Count - 1 do
    begin
      if not (MaterialsArr.Items[I] is TJSONObject) then
        Continue;
      ItemObj := TJSONObject(MaterialsArr.Items[I]);
      Entry := ParseEntry(ItemObj);
      if Entry.Symbol = '' then
        Continue;
      if FIndexBySymbol.TryGetValue(Entry.Symbol, Idx) then
        FEntries[Idx] := Entry
      else
      begin
        Idx := FEntries.Add(Entry);
        FIndexBySymbol.Add(Entry.Symbol, Idx);
      end;
    end;
  finally
    RootVal.Free;
  end;
end;

function TMaterialLibrary.FindBySymbol(const ASymbol: string; out AEntry: TMaterialEntry): Boolean;
var
  Idx: Integer;
begin
  if FIndexBySymbol.TryGetValue(Trim(ASymbol), Idx) then
  begin
    AEntry := FEntries[Idx];
    Exit(True);
  end;
  AEntry := Default(TMaterialEntry);
  Result := False;
end;

function TMaterialLibrary.ListSymbols: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, FEntries.Count);
  for I := 0 to FEntries.Count - 1 do
    Result[I] := FEntries[I].Symbol;
end;

function TMaterialLibrary.Count: Integer;
begin
  Result := FEntries.Count;
end;

function TMaterialLibrary.GetEntries: TArray<TMaterialEntry>;
begin
  Result := FEntries.ToArray;
end;

function CompoundDepositingMetalFraction(const AMat: TMaterialEntry): Double;
var
  I: Integer;
  FracSum, MetalSum: Double;
begin
  if (not AMat.IsCompoundTarget) or (Length(AMat.Components) = 0) then
    Exit(1.0);
  FracSum := 0.0;
  MetalSum := 0.0;
  for I := 0 to High(AMat.Components) do
    if AMat.Components[I].Fraction > 0.0 then
    begin
      FracSum := FracSum + AMat.Components[I].Fraction;
      if IsDepositingMetalSpecies(skTargetNeutral, AMat.Components[I].Symbol) then
        MetalSum := MetalSum + AMat.Components[I].Fraction;
    end;
  if (FracSum > 0.0) and (MetalSum > 0.0) then
    Result := MetalSum / FracSum
  else
    Result := 1.0;
end;

end.
