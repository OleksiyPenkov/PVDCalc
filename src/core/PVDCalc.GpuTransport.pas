unit PVDCalc.GpuTransport;

interface

uses
  System.SysUtils, System.SyncObjs, System.Math, System.Diagnostics,
  Winapi.Windows, Winapi.DXGI, Winapi.D3DCommon, Winapi.D3D11, Winapi.D3DCompiler,
  PVDCalc.Types, PVDCalc.Mask, PVDCalc.Materials, PVDCalc.BergReactive,
  PVDCalc.TargetBCA, PVDCalc.ScatteringZBL, PVDCalc.Geometry, PVDCalc.TransportMC;

type
  EGpuTransportError = class(Exception);

  TGpuTransportEvaluator = class
  private type
    TParamsCB = packed record
      GridNx: UINT;
      GridNy: UINT;
      NumCells: UINT;
      NumSpecies: UINT;

      NumBatchSrc: UINT;
      SrcIdx: UINT;
      PartOffset: UINT;
      PartCount: UINT;

      SeedLo: UINT;
      SeedHi: UINT;
      HasGas: UINT;
      IncludeResputtering: UINT;

      RecordBladePackets: UINT;
      MaxBladePackets: UINT;
      GridStride: UINT;
      CollisionCounterIdx: UINT;

      PacketCounterIdx: UINT;
      FilmZRef: UINT;
      BladeEnabled: UINT;
      ShutterOpen: UINT;

      ChimneyEnabled: UINT;
      GasActive0: UINT;
      GasActive1: UINT;
      GasActive2: UINT;

      HalfWx: Single;
      HalfWy: Single;
      InvDx: Single;
      InvDy: Single;

      ChamberRadiusMm: Single;
      TopZMm: Single;
      ChimneyRadiusMm: Single;
      ChimneyHeightMm: Single;

      ShutterZMm: Single;
      SubstrateWidthXMm: Single;
      SubstrateWidthYMm: Single;
      BladeGapZMm: Single;

      BladeEdgeXMm: Single;
      BladeMarginX: Single;
      BladeMarginY: Single;
      GasTempK: Single;

      InvDzSlice: Single;
      TotalNMaxEff: Single;
      InvFilmMassRef: Single;
      FilmMassRef: Single;

      FilmUsRef: Single;
      LogEcmMin: Single;
      InvLogEcmSpan255: Single;
      IsPass1: UINT;

      GasMassAmu0: Single;
      GasMassAmu1: Single;
      GasMassAmu2: Single;
      EnergyLossSlotBase: UINT;

      GasNMaxEff0: Single;
      GasNMaxEff1: Single;
      GasNMaxEff2: Single;
      Pad2: Single;

      GasSigmaV0_0: Single;
      GasSigmaV0_1: Single;
      GasSigmaV0_2: Single;
      Pad3: Single;

      GasSigmaVBound0: Single;
      GasSigmaVBound1: Single;
      GasSigmaVBound2: Single;
      Pad4: Single;

      ShutterModel: UINT;
      ShutterMotion: UINT;
      CarouselEnabled: UINT;
      HolderMotion: UINT;

      ShutterDiskRadiusMm: Single;
      ShutterApertureRadiusMm: Single;
      ShutterAngleRad: Single;
      CarouselOrbitRadiusMm: Single;

      HolderAngleRad: Single;
      ShutterTrajCount: UINT;
      HolderTrajCount: UINT;
      NumAllChimneys: UINT;

      DepTimeSec: Single;
      SubstrateHitCounterIdx: UINT;
      SubstrateMotion: UINT;
      NumProbes: UINT;

      NumMasks: UINT;
      SequentialSourceFilter: UINT;
      RecordMaskPackets: UINT;
      MaxMaskPacketsPerSrc: UINT;

      MaskPacketBaseOffset: UINT;
      MaskCounterBaseWord: UINT;
      GlobalSrcIdx: UINT;
      MaskPad: UINT;
    end;

    TGpuMaskMetaRec = packed record
      Mount: UINT;
      SourceIndex: Integer;
      Flags: UINT; // bit0=BlockOutside, bit1=TrackShutter, bit2=TrackHolder, bit3=RecordOnly, bit4=HasStaticPlane, bit5=ShutterOpenFlag
      GridRes: UINT;
      SdfOffset: UINT;
      ZMm, ZOffsetMm, CenterXMm: Single;
      CenterYMm, OuterRadiusMm, RotSin, RotCos: Single;
      HalfExtentMm, InvCellSize, OriginX, OriginY: Single;
      OriginZ, AxisUX, AxisUY, AxisUZ: Single;
      AxisVX, AxisVY, AxisVZ, NormX: Single;
      NormY, NormZ, Pad0, Pad1: Single;
    end;

    TGpuMaskPacketRec = packed record
      SubX, SubY, WeightA: Single;
      Meta: UINT;
      PackedMaskIdx: UINT;
      U0, U1, U2, U3: Single;
      V0, V1, V2, V3: Single;
    end;

    TGpuProbeRec = packed record
      XMm, YMm, RadiusSqMm, Pad: Single;
    end;

    TGpuChimneyRec = packed record
      CenterX, CenterY, LiftZ, Radius: Single;
      Height, BottomZ, TopZ, IsWorldVert: Single;
      ExX, ExY, ExZ, EyX: Single;
      EyY, EyZ, EzX, EzY: Single;
      EzZ, Pad0, Pad1, Pad2: Single;
    end;

    TGpuAngleKeyRec = packed record
      TimeSec, AngleRad: Single;
    end;

    TGpuSourceRec = packed record
      Kind: UINT;
      ChannelStart: UINT;
      ChannelCount: UINT;
      RacetrackStart: UINT;
      RacetrackCount: UINT;
      CenterXMm, CenterYMm, LiftZMm: Single;
      ExX, ExY, ExZ: Single;
      EyX, EyY, EyZ: Single;
      EzX, EzY, EzZ: Single;
      TargetRadiusMm: Single;
      RelBatchWeight: Single;
      IonFracAr: Single;
      IonFracO2: Single;
      Vd: Single;
      Pad0, Pad1, Pad2: Single;
    end;

    TGpuChannelRec = packed record
      SpeciesIdx: UINT;
      EnergyMode: UINT;
      DirMode: UINT;
      IsDepositingMetal: UINT;
      CumProb: Single;
      ParamA, ParamB, ParamC: Single;
      DirParam: Single;
      BladeWeightBase: Single;
      Pad0, Pad1: Single;
    end;

    TGpuSpeciesRec = packed record
      AtomicNumberZ: UINT;
      StripKind: UINT;
      StrippedSpeciesIdx: Integer;
      LutGroupIdx: Integer;
      MassAmu: Single;
      Pad: Single;
    end;

    TGpuRacetrackRec = packed record
      BinMm: Single;
      Cdf: Single;
    end;

    TGpuLutMetaRec = packed record
      MuAmu: array[0..2] of Single;
      SigmaMaxA2: array[0..2] of Single;
    end;

    TGpuBladePacketRec = packed record
      Xb, Yb, Vx, Vy, Vz, EnergyEv: Single;
      SpeciesIdx: UINT;
      Weight: Single;
    end;
  private class var
    FLock: TCriticalSection;
    FShaderCode: TBytes;
    FProbed, FProbeOK: Boolean;
    FProbeName, FProbeError: string;
    FProbeTick: UInt64;
    FFailAfter: Integer;
    FStrict: Boolean;
    FShaderMode: string;
    FSelfChecked: Boolean;
    FSelfCheckError: Double;
    FSelfCheckEnergyError: Double;
    FSelfCheckBound: Double;
    FSelfCheckEnergyBound: Double;
    FFailSelfChecks: Integer;
    FSelfCheckFailMsg: string;
    FSelfCheckFailTick: UInt64;
  private
    FDev: ID3D11Device;
    FCtx: ID3D11DeviceContext;
    FShader: ID3D11ComputeShader;
    FAdapterName: string;
    FInSelfCheck: Boolean;

    class procedure Check(HR: HRESULT; const AWhat: string); static;
    class function CompileEntry(const AEntry: AnsiString; AStrict: Boolean): TBytes; static;
    class procedure CompileShader; static;
    function CreateStructuredBuffer(AElemSize, ACount, ABind: UINT; AInit: Pointer): ID3D11Buffer;
    function CreateStagingBuffer(AByteSize: UINT; AStructStride: UINT = 4): ID3D11Buffer;
    procedure SelfCheck(out AThicknessRmse, AEnergyRelDiff: Double);
  public
    class constructor Create;
    class destructor Destroy;
    class function Available(out AAdapterName, AError: string): Boolean; static;

    constructor Create;
    destructor Destroy; override;

    function RunTransport(const AConfig: TTransportConfig): TTransportResult;

    property AdapterName: string read FAdapterName;

    class property ShaderMode: string read FShaderMode;
    class property SelfCheckError: Double read FSelfCheckError;
    class property SelfCheckEnergyError: Double read FSelfCheckEnergyError;
    class property SelfCheckBound: Double read FSelfCheckBound write FSelfCheckBound;
    class property SelfCheckEnergyBound: Double read FSelfCheckEnergyBound write FSelfCheckEnergyBound;
    class property FailAfter: Integer read FFailAfter write FFailAfter;
    class property FailSelfChecks: Integer read FFailSelfChecks write FFailSelfChecks;
    class procedure ResetShaders; static;
  end;

function RunTransportAuto(const AConfig: TTransportConfig; AUseGPU: Boolean;
  out ADeviceUsed, AGpuError: string): TTransportResult;

implementation

const
  NUM_GAS = 3;
  NUM_Z_SLICES = 32;
  THREADS_X = 256;
  CHUNK_VACUUM = 1048576;
  CHUNK_GAS_LOW = 524288;
  CHUNK_GAS_HIGH = 262144;
  MAX_BUFFER_BYTES = Int64(1) shl 30;
  MAX_BLADE_PACKETS = 16000000;
  PROBE_E_BINS = 64;
  PROBE_THETA_BINS = 32;
  PROBE_PHI_BINS = 36;
  PROBE_TOTAL_BINS = PROBE_E_BINS * PROBE_THETA_BINS * PROBE_PHI_BINS;
  PROBE_STRIDE = 3 + PROBE_TOTAL_BINS;
  PROBE_E_MIN_EV = 0.01;
  PROBE_E_MAX_EV = 1000.0;
  FIXED_SCALE = 1048576.0;
  INV_FIXED_SCALE = 1.0 / FIXED_SCALE;
  PASS1_MAX_PARTICLES = 100000;

  AVOGADRO = 6.02214076e23;
  MASS_O_AMU = 15.999;
  MASS_N_AMU = 14.007;
  MASS_O2_AMU = 31.998;
  MASS_N2_AMU = 28.014;
  MASS_CN_AMU = 26.018;
  MASS_AR_AMU = 39.948;
  Z_O = 8;
  Z_N = 7;
  Z_AR = 18;
  Z_CN = 7;

  HLSL = '''
    cbuffer Params : register(b0)
    {
        uint GridNx;
        uint GridNy;
        uint NumCells;
        uint NumSpecies;

        uint NumBatchSrc;
        uint SrcIdx;
        uint PartOffset;
        uint PartCount;

        uint SeedLo;
        uint SeedHi;
        uint HasGas;
        uint IncludeResputtering;

        uint RecordBladePackets;
        uint MaxBladePackets;
        uint GridStride;
        uint CollisionCounterIdx;

        uint PacketCounterIdx;
        uint FilmZRef;
        uint BladeEnabled;
        uint ShutterOpen;

        uint ChimneyEnabled;
        uint GasActive0;
        uint GasActive1;
        uint GasActive2;

        float HalfWx;
        float HalfWy;
        float InvDx;
        float InvDy;

        float ChamberRadiusMm;
        float TopZMm;
        float ChimneyRadiusMm;
        float ChimneyHeightMm;

        float ShutterZMm;
        float SubstrateWidthXMm;
        float SubstrateWidthYMm;
        float BladeGapZMm;

        float BladeEdgeXMm;
        float BladeMarginX;
        float BladeMarginY;
        float GasTempK;

        float InvDzSlice;
        float TotalNMaxEff;
        float InvFilmMassRef;
        float FilmMassRef;

        float FilmUsRef;
        float LogEcmMin;
        float InvLogEcmSpan255;
        uint IsPass1;

        float GasMassAmu0;
        float GasMassAmu1;
        float GasMassAmu2;
        uint EnergyLossSlotBase;

        float GasNMaxEff0;
        float GasNMaxEff1;
        float GasNMaxEff2;
        float Pad2;

        float GasSigmaV0_0;
        float GasSigmaV0_1;
        float GasSigmaV0_2;
        float Pad3;

        float GasSigmaVBound0;
        float GasSigmaVBound1;
        float GasSigmaVBound2;
        float Pad4;

        uint ShutterModel;
        uint ShutterMotion;
        uint CarouselEnabled;
        uint HolderMotion;

        float ShutterDiskRadiusMm;
        float ShutterApertureRadiusMm;
        float ShutterAngleRad;
        float CarouselOrbitRadiusMm;

        float HolderAngleRad;
        uint ShutterTrajCount;
        uint HolderTrajCount;
        uint NumAllChimneys;

        float DepTimeSec;
        uint SubstrateHitCounterIdx;
        uint SubstrateMotion;
        uint NumProbes;

        uint NumMasks;
        uint SequentialSourceFilter;
        uint RecordMaskPackets;
        uint MaxMaskPacketsPerSrc;

        uint MaskPacketBaseOffset;
        uint MaskCounterBaseWord;
        uint GlobalSrcIdx;
        uint MaskPad;
    };

    struct TGpuMaskMeta
    {
        uint Mount;
        int SourceIndex;
        uint Flags;
        uint GridRes;
        uint SdfOffset;
        float ZMm, ZOffsetMm, CenterXMm;
        float CenterYMm, OuterRadiusMm, RotSin, RotCos;
        float HalfExtentMm, InvCellSize, OriginX, OriginY;
        float OriginZ, AxisUX, AxisUY, AxisUZ;
        float AxisVX, AxisVY, AxisVZ, NormX;
        float NormY, NormZ, Pad0, Pad1;
    };

    struct TGpuMaskPacket
    {
        float SubX, SubY, WeightA;
        uint Meta;
        uint PackedMaskIdx;
        float U0, U1, U2, U3;
        float V0, V1, V2, V3;
    };

    struct TGpuProbe
    {
        float XMm, YMm, RadiusSqMm, Pad;
    };

    struct TGpuChimney
    {
        float CenterX, CenterY, LiftZ, Radius;
        float Height, BottomZ, TopZ, IsWorldVert;
        float ExX, ExY, ExZ, EyX;
        float EyY, EyZ, EzX, EzY;
        float EzZ, Pad0, Pad1, Pad2;
    };

    struct TGpuAngleKey
    {
        float TimeSec;
        float AngleRad;
    };

    struct TGpuSource
    {
        uint Kind;
        uint ChannelStart;
        uint ChannelCount;
        uint RacetrackStart;
        uint RacetrackCount;
        float CenterXMm;
        float CenterYMm;
        float LiftZMm;
        float ExX, ExY, ExZ;
        float EyX, EyY, EyZ;
        float EzX, EzY, EzZ;
        float TargetRadiusMm;
        float RelBatchWeight;
        float IonFracAr;
        float IonFracO2;
        float Vd;
        float Pad0, Pad1, Pad2;
    };

    struct TGpuChannel
    {
        uint SpeciesIdx;
        uint EnergyMode;
        uint DirMode;
        uint IsDepositingMetal;
        float CumProb;
        float ParamA;
        float ParamB;
        float ParamC;
        float DirParam;
        float BladeWeightBase;
        float Pad0;
        float Pad1;
    };

    struct TGpuSpecies
    {
        uint AtomicNumberZ;
        uint StripKind;
        int StrippedSpeciesIdx;
        int LutGroupIdx;
        float MassAmu;
        float Pad;
    };

    struct TGpuRacetrack
    {
        float BinMm;
        float Cdf;
    };

    struct TGpuLutMeta
    {
        float MuAmu0, MuAmu1, MuAmu2;
        float SigmaMaxA2_0, SigmaMaxA2_1, SigmaMaxA2_2;
    };

    struct TGpuBladePacket
    {
        float Xb, Yb, Vx, Vy, Vz, EnergyEv;
        uint SpeciesIdx;
        float Weight;
    };

    StructuredBuffer<TGpuSource>    Sources       : register(t0);
    StructuredBuffer<TGpuChannel>   Channels      : register(t1);
    StructuredBuffer<TGpuSpecies>   Species       : register(t2);
    StructuredBuffer<TGpuRacetrack> Racetrack     : register(t3);
    StructuredBuffer<TGpuLutMeta>   LutMeta       : register(t4);
    StructuredBuffer<float>         BMaxBuf       : register(t5);
    StructuredBuffer<float>         GridChiBuf    : register(t6);
    StructuredBuffer<float>         GasTempSlices : register(t7);
    StructuredBuffer<TGpuChimney>   AllChimneys   : register(t8);
    StructuredBuffer<TGpuAngleKey>  ShutterTraj   : register(t9);
    StructuredBuffer<TGpuAngleKey>  HolderTraj    : register(t10);
    StructuredBuffer<TGpuProbe>     Probes        : register(t11);
    StructuredBuffer<TGpuMaskMeta>  Masks         : register(t12);
    StructuredBuffer<float>         MaskSdf       : register(t13);

    RWStructuredBuffer<uint>            GridAccum    : register(u0);
    RWStructuredBuffer<TGpuBladePacket> BladePackets : register(u1);
    RWStructuredBuffer<uint>            ProbeAccum   : register(u2);
    RWStructuredBuffer<TGpuMaskPacket>  MaskPackets  : register(u3);

    static const float PI_F = 3.1415926535897932f;
    static const float TWO_PI_F = 6.2831853071795865f;
    static const float HALF_PI_F = 1.5707963267948966f;
    static const uint PROBE_E_BINS = 64u;
    static const uint PROBE_THETA_BINS = 32u;
    static const uint PROBE_PHI_BINS = 36u;
    static const uint PROBE_TOTAL_BINS = 73728u;
    static const uint PROBE_STRIDE = 73731u;
    static const float PROBE_E_MIN_EV = 0.01f;
    static const float PROBE_LOG_E_MIN = -4.605170185988091f;
    static const float PROBE_INV_LOG_E_RANGE = 5.472108152300383f;
    static const float EV_TO_V2 = 192.971111f;
    static const float INV_EV_TO_V2 = 1.0f / 192.971111f;
    static const float RAY_EPS_MM = 1.0e-4f;
    static const float DIR_EPS = 1.0e-7f;
    static const float QUAD_EPS = 1.0e-10f;

    uint PcgHash(uint v)
    {
        uint state = v * 747796405u + 2891336453u;
        uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
        return (word >> 22u) ^ word;
    }

    void RngInit(out uint2 rng, uint seedLo, uint seedHi, uint pIdx, uint srcIdx)
    {
        uint s0 = PcgHash(seedLo ^ 0x9E3779B9u) ^ PcgHash(seedHi + 0x85EBCA6Bu);
        uint s1 = PcgHash((seedLo * 2246822519u) ^ (seedHi * 3266489917u) ^ (srcIdx * 2654435761u) ^ 0xC2B2AE35u);
        uint h0 = PcgHash(pIdx * 747796405u + s0);
        uint h1 = PcgHash(h0 ^ s1);
        rng.x = PcgHash(h1 ^ 0x85EBCA6Bu);
        rng.y = (PcgHash(h0 ^ (s1 + 0x9E3779B9u)) << 1u) | 1u;
    }

    uint RngNextU32(inout uint2 rng)
    {
        uint oldstate = rng.x;
        rng.x = oldstate * 747796405u + rng.y;
        uint word = ((oldstate >> ((oldstate >> 28u) + 4u)) ^ oldstate) * 277803737u;
        return (word >> 22u) ^ word;
    }

    float RngNextFloat(inout uint2 rng)
    {
        return (RngNextU32(rng) >> 8u) * 5.9604644775390625e-8f;
    }

    void AtomicAddU64(uint wordBase, uint addLo, uint addHi)
    {
        uint origLo = 0u;
        if (addLo != 0u)
        {
            InterlockedAdd(GridAccum[wordBase], addLo, origLo);
            if (origLo > (0xFFFFFFFFu - addLo))
                addHi += 1u;
        }
        if (addHi != 0u)
        {
            uint dummy;
            InterlockedAdd(GridAccum[wordBase + 1u], addHi, dummy);
        }
    }

    void AtomicAddScaledFloat(uint slotIndex, float value, float uRand)
    {
        if (!(value > 0.0f) || isinf(value)) return;
        float scaled = value * 1048576.0f + uRand;
        float fHi = floor(scaled * 2.3283064365386963e-10f);
        uint addHi = (uint)fHi;
        float rem = scaled - fHi * 4294967296.0f;
        if (rem < 0.0f) rem = 0.0f;
        if (rem >= 4294967040.0f)
        {
            addHi += 1u;
            rem = 0.0f;
        }
        uint addLo = (uint)rem;
        AtomicAddU64(slotIndex * 2u, addLo, addHi);
    }

    void AtomicAddProbeU64(uint wordBase, uint addLo, uint addHi)
    {
        uint origLo = 0u;
        if (addLo != 0u)
        {
            InterlockedAdd(ProbeAccum[wordBase], addLo, origLo);
            if (origLo > (0xFFFFFFFFu - addLo))
                addHi += 1u;
        }
        if (addHi != 0u)
        {
            uint dummy;
            InterlockedAdd(ProbeAccum[wordBase + 1u], addHi, dummy);
        }
    }

    void AtomicAddProbeScaledFloat(uint slotIndex, float value, float uRand)
    {
        if (!(value > 0.0f) || isinf(value)) return;
        float scaled = value * 1048576.0f + uRand;
        float fHi = floor(scaled * 2.3283064365386963e-10f);
        uint addHi = (uint)fHi;
        float rem = scaled - fHi * 4294967296.0f;
        if (rem < 0.0f) rem = 0.0f;
        if (rem >= 4294967040.0f)
        {
            addHi += 1u;
            rem = 0.0f;
        }
        uint addLo = (uint)rem;
        AtomicAddProbeU64(slotIndex * 2u, addLo, addHi);
    }

    float GetGasMass(uint g)
    {
        return g == 0u ? GasMassAmu0 : (g == 1u ? GasMassAmu1 : GasMassAmu2);
    }
    float GetGasNMaxEff(uint g)
    {
        return g == 0u ? GasNMaxEff0 : (g == 1u ? GasNMaxEff1 : GasNMaxEff2);
    }
    float GetGasSigmaV0(uint g)
    {
        return g == 0u ? GasSigmaV0_0 : (g == 1u ? GasSigmaV0_1 : GasSigmaV0_2);
    }
    float GetGasSigmaVBound(uint g)
    {
        return g == 0u ? GasSigmaVBound0 : (g == 1u ? GasSigmaVBound1 : GasSigmaVBound2);
    }
    float GetLutMu(uint grp, uint g)
    {
        TGpuLutMeta m = LutMeta[grp];
        return g == 0u ? m.MuAmu0 : (g == 1u ? m.MuAmu1 : m.MuAmu2);
    }
    float GetLutSigmaMaxA2(uint grp, uint g)
    {
        TGpuLutMeta m = LutMeta[grp];
        return g == 0u ? m.SigmaMaxA2_0 : (g == 1u ? m.SigmaMaxA2_1 : m.SigmaMaxA2_2);
    }

    float BMaxAtEnergyAngstrom(uint grp, uint g, float ecmEv)
    {
        uint slot = grp * 3u + g;
        uint base = slot * 256u;
        if (ecmEv <= 0.0f) return BMaxBuf[base];
        float fe = (log(ecmEv) - LogEcmMin) * InvLogEcmSpan255;
        if (!(fe > 0.0f)) return BMaxBuf[base];
        if (fe >= 255.0f) return BMaxBuf[base + 255u];
        uint i0 = (uint)fe;
        uint i1 = i0 + 1u;
        float t = fe - (float)i0;
        return BMaxBuf[base + i0] * (1.0f - t) + BMaxBuf[base + i1] * t;
    }

    float SigmaTotA2(uint grp, uint g, float ecmEv)
    {
        float b = BMaxAtEnergyAngstrom(grp, g, ecmEv);
        return PI_F * b * b;
    }

    float LookupChiRad(uint grp, uint g, float ecmEv, float bNorm)
    {
        uint slot = grp * 3u + g;
        uint base = slot * 65536u;
        float fe = ecmEv <= 0.0f ? 0.0f : clamp((log(ecmEv) - LogEcmMin) * InvLogEcmSpan255, 0.0f, 255.0f);
        uint ie0 = (uint)fe;
        uint ie1;
        float te;
        if (ie0 >= 255u) { ie0 = 255u; ie1 = 255u; te = 0.0f; }
        else { ie1 = ie0 + 1u; te = fe - (float)ie0; }

        float bn = clamp(bNorm, 0.0f, 1.0f);
        float fb = (bn * bn) * 255.0f;
        uint ib0 = (uint)fb;
        uint ib1;
        float tb;
        if (ib0 >= 255u) { ib0 = 255u; ib1 = 255u; tb = 0.0f; }
        else { ib1 = ib0 + 1u; tb = fb - (float)ib0; }

        uint row0 = base + ie0 * 256u;
        uint row1 = base + ie1 * 256u;
        float c0 = GridChiBuf[row0 + ib0] * (1.0f - tb) + GridChiBuf[row0 + ib1] * tb;
        float c1 = GridChiBuf[row1 + ib0] * (1.0f - tb) + GridChiBuf[row1 + ib1] * tb;
        return c0 * (1.0f - te) + c1 * te;
    }

    float NegIonStripA2(uint stripKind, float energyEv, float gasMassAmu)
    {
        if (energyEv <= 0.0f || stripKind == 0u) return 0.0f;
        float eth = stripKind == 1u ? 1.461f : 3.862f;
        float smax = stripKind == 1u ? 8.5f : 6.5f;
        float ehalf = stripKind == 1u ? 35.0f : 50.0f;
        float projMass = stripKind == 1u ? 15.999f : 26.018f;
        float ecm = gasMassAmu > 0.0f ? energyEv * (gasMassAmu / (projMass + gasMassAmu)) : energyEv;
        float de = ecm - eth;
        if (de <= 0.0f) return 0.0f;
        return smax * (de / (de + ehalf)) * sqrt(de / (de + eth));
    }

    float LookupYamamuraQ(uint z2)
    {
        if (z2 == 5u) return 0.45f;
        if (z2 == 6u) return 0.40f;
        if (z2 == 13u) return 0.92f;
        if (z2 == 14u) return 0.66f;
        if (z2 == 22u) return 0.68f;
        if (z2 == 29u) return 1.30f;
        if (z2 == 42u) return 0.80f;
        if (z2 == 44u) return 0.95f;
        if (z2 == 74u) return 0.72f;
        return 0.78f;
    }

    float ComputeYamamuraResputter(uint z1, float m1, uint z2, float m2, float us, float energyEv, float cosTheta)
    {
        if (energyEv <= us || us <= 0.0f || m1 <= 0.0f || m2 <= 0.0f || z1 == 0u || z2 == 0u)
            return 0.0f;
        float denomM = m1 + m2;
        float gamma = 4.0f * m1 * m2 / (denomM * denomM);
        float eth = (m1 >= m2)
            ? max(us, (6.7f * us) / max(1.0e-6f, gamma))
            : max(us, ((1.0f + 5.7f * (m1 / m2)) * us) / max(1.0e-6f, gamma));
        if (energyEv <= eth) return 0.0f;

        float z1_23 = pow((float)z1, 0.66666667f);
        float z2_23 = pow((float)z2, 0.66666667f);
        float zTerm = sqrt(z1_23 + z2_23);
        float eps = (0.03255f / ((float)z1 * (float)z2 * zTerm)) * (m2 / denomM) * energyEv;
        if (eps <= 0.0f) return 0.0f;

        float sqEps = sqrt(eps);
        float snRed = (3.441f * sqEps * log(eps + 2.718281828459045f)) /
                      (1.0f + 6.355f * sqEps + eps * (6.882f * sqEps - 1.708f));
        if (snRed <= 0.0f) return 0.0f;

        float snPhys = 84.78f * ((float)z1 * (float)z2 / zTerm) * (m1 / denomM) * snRed;
        float ratio = m2 / m1;
        float alpha = (m1 <= m2)
            ? (0.249f * pow(ratio, 0.56f) + 0.0035f * pow(ratio, 1.5f))
            : (0.0875f * pow(ratio, -0.15f) + 0.165f * ratio);
        alpha = clamp(alpha, 0.10f, 1.8f);
        float ke = 0.079f * (pow(denomM, 1.5f) / (pow(m1, 1.5f) * sqrt(m2))) *
                   (z1_23 * sqrt((float)z2) / pow(z1_23 + z2_23, 0.75f));
        float m1Ratio = m1 / 7.0f;
        float gammaE = 1.0f / (1.0f + m1Ratio * m1Ratio * m1Ratio);
        float qVal = LookupYamamuraQ(z2);
        float y0 = ((0.042f * qVal * alpha * snPhys / us) / (1.0f + gammaE * ke * pow(eps, 0.3f))) *
                   pow(max(0.0f, 1.0f - sqrt(eth / energyEv)), 2.8f);
        if (y0 <= 0.0f) return 0.0f;
        if (cosTheta <= 0.05f) return 0.0f;
        float expArg = -1.8f * 0.35f * ((1.0f / cosTheta) - 1.0f);
        if (expArg < -80.0f) return 0.0f;
        return max(0.0f, y0 * pow(cosTheta, -1.8f) * exp(expArg));
    }

    float WrapAnglePi(float a)
    {
        return a - TWO_PI_F * floor((a + PI_F) / TWO_PI_F);
    }

    struct TRayHit
    {
        uint Kind; // 0=none, 1=substrate, 2=blade, 3=bladePlaneOpen, 4=other, 5=mask, 6=maskPlaneRecord
        float Distance;
        float3 Pos;
        int MaskIdx;
        float MaskU;
        float MaskV;
    };

    bool SampleMaskOpen(TGpuMaskMeta mm, float u, float v)
    {
        if (u * u + v * v > mm.OuterRadiusMm * mm.OuterRadiusMm)
            return ((mm.Flags & 1u) == 0u);
        if (mm.GridRes == 0u)
            return true;
        float fx = clamp((u + mm.HalfExtentMm) * mm.InvCellSize - 0.5f, 0.0f, (float)(mm.GridRes - 1u));
        float fy = clamp((v + mm.HalfExtentMm) * mm.InvCellSize - 0.5f, 0.0f, (float)(mm.GridRes - 1u));
        uint ix0 = (uint)floor(fx);
        uint iy0 = (uint)floor(fy);
        uint ix1 = min(mm.GridRes - 1u, ix0 + 1u);
        uint iy1 = min(mm.GridRes - 1u, iy0 + 1u);
        float tx = fx - (float)ix0;
        float ty = fy - (float)iy0;
        float v00 = MaskSdf[mm.SdfOffset + iy0 * mm.GridRes + ix0];
        float v10 = MaskSdf[mm.SdfOffset + iy0 * mm.GridRes + ix1];
        float v01 = MaskSdf[mm.SdfOffset + iy1 * mm.GridRes + ix0];
        float v11 = MaskSdf[mm.SdfOffset + iy1 * mm.GridRes + ix1];
        float top = v00 + tx * (v10 - v00);
        float bot = v01 + tx * (v11 - v01);
        return (top + ty * (bot - top)) >= 0.0f;
    }

    float2 WorldToSubLocal(float wx, float wy, float holderAngleRad)
    {
        if (CarouselEnabled != 0u && CarouselOrbitRadiusMm > 0.0f)
        {
            float sH, cH;
            sincos(WrapAnglePi(holderAngleRad), sH, cH);
            float dx = wx - CarouselOrbitRadiusMm * cH;
            float dy = wy - CarouselOrbitRadiusMm * sH;
            return float2(dx * cH + dy * sH, -dx * sH + dy * cH);
        }
        return float2(wx, wy);
    }

    float InterpShutterAngle(float tSec, float defaultAngle)
    {
        if (ShutterTrajCount == 0u) return defaultAngle;
        if (ShutterTrajCount == 1u || tSec <= ShutterTraj[0].TimeSec) return ShutterTraj[0].AngleRad;
        if (tSec >= ShutterTraj[ShutterTrajCount - 1u].TimeSec) return ShutterTraj[ShutterTrajCount - 1u].AngleRad;
        uint lo = 0u;
        uint hi = ShutterTrajCount - 1u;
        [loop]
        while (hi - lo > 1u)
        {
            uint mid = (lo + hi) >> 1u;
            if (ShutterTraj[mid].TimeSec <= tSec) lo = mid;
            else hi = mid;
        }
        float dt = ShutterTraj[hi].TimeSec - ShutterTraj[lo].TimeSec;
        if (dt > 0.0f)
        {
            float f = (tSec - ShutterTraj[lo].TimeSec) / dt;
            return ShutterTraj[lo].AngleRad + f * (ShutterTraj[hi].AngleRad - ShutterTraj[lo].AngleRad);
        }
        return ShutterTraj[lo].AngleRad;
    }

    float InterpHolderAngle(float tSec, float defaultAngle)
    {
        if (HolderTrajCount == 0u) return defaultAngle;
        if (HolderTrajCount == 1u || tSec <= HolderTraj[0].TimeSec) return HolderTraj[0].AngleRad;
        if (tSec >= HolderTraj[HolderTrajCount - 1u].TimeSec) return HolderTraj[HolderTrajCount - 1u].AngleRad;
        uint lo = 0u;
        uint hi = HolderTrajCount - 1u;
        [loop]
        while (hi - lo > 1u)
        {
            uint mid = (lo + hi) >> 1u;
            if (HolderTraj[mid].TimeSec <= tSec) lo = mid;
            else hi = mid;
        }
        float dt = HolderTraj[hi].TimeSec - HolderTraj[lo].TimeSec;
        if (dt > 0.0f)
        {
            float f = (tSec - HolderTraj[lo].TimeSec) / dt;
            return HolderTraj[lo].AngleRad + f * (HolderTraj[hi].AngleRad - HolderTraj[lo].AngleRad);
        }
        return HolderTraj[lo].AngleRad;
    }

    TRayHit TraceChamber(TGpuSource src, float3 orig, float3 dir, float bladeEdgeX, bool recordBladePlane,
        float shutterAngleRad, float holderAngleRad, int ignoreMaskIdx)
    {
        TRayHit res;
        res.Kind = 0u;
        res.Distance = 1.0e30f;
        res.Pos = float3(0.0f, 0.0f, 0.0f);
        res.MaskIdx = -1;
        res.MaskU = 0.0f;
        res.MaskV = 0.0f;

        float bestT = 1.0e30f;
        uint bestKind = 0u;
        int bestMaskIdx = -1;
        float bestMaskU = 0.0f;
        float bestMaskV = 0.0f;

        if (dir.z < -DIR_EPS)
        {
            float t = -orig.z / dir.z;
            if (t > RAY_EPS_MM && t < bestT)
            {
                float hx = orig.x + t * dir.x;
                float hy = orig.y + t * dir.y;
                float2 lp = WorldToSubLocal(hx, hy, holderAngleRad);
                bestT = t;
                if (SubstrateWidthXMm > 0.0f && SubstrateWidthYMm > 0.0f)
                {
                    if (SubstrateMotion == 1u)
                    {
                        float rSqMax = 0.25f * (SubstrateWidthXMm * SubstrateWidthXMm + SubstrateWidthYMm * SubstrateWidthYMm);
                        bestKind = ((lp.x * lp.x + lp.y * lp.y) <= rSqMax) ? 1u : 4u;
                    }
                    else
                    {
                        bestKind = (abs(lp.x) <= 0.5f * SubstrateWidthXMm && abs(lp.y) <= 0.5f * SubstrateWidthYMm) ? 1u : 4u;
                    }
                }
                else
                    bestKind = 4u;
            }
        }

        if (BladeEnabled != 0u && BladeGapZMm > 0.0f && abs(dir.z) > DIR_EPS)
        {
            float t = (BladeGapZMm - orig.z) / dir.z;
            if (t > RAY_EPS_MM && t < bestT)
            {
                float hx = orig.x + t * dir.x;
                if (hx <= bladeEdgeX)
                {
                    bestT = t;
                    bestKind = 2u;
                }
                else if (recordBladePlane && dir.z < 0.0f)
                {
                    bestT = t;
                    bestKind = 3u;
                }
            }
        }

        if (ShutterZMm > 0.0f && abs(dir.z) > DIR_EPS)
        {
            if (ShutterModel == 1u)
            {
                float t = (ShutterZMm - orig.z) / dir.z;
                if (t > RAY_EPS_MM && t < bestT)
                {
                    float hx = orig.x + t * dir.x;
                    float hy = orig.y + t * dir.y;
                    if (hx * hx + hy * hy <= ShutterDiskRadiusMm * ShutterDiskRadiusMm)
                    {
                        float sSh, cSh;
                        sincos(WrapAnglePi(shutterAngleRad), sSh, cSh);
                        float dxAp = hx - CarouselOrbitRadiusMm * cSh;
                        float dyAp = hy - CarouselOrbitRadiusMm * sSh;
                        if (dxAp * dxAp + dyAp * dyAp > ShutterApertureRadiusMm * ShutterApertureRadiusMm)
                        {
                            bestT = t;
                            bestKind = 4u;
                        }
                    }
                }
            }
            else if (ShutterOpen == 0u)
            {
                float t = (ShutterZMm - orig.z) / dir.z;
                if (t > RAY_EPS_MM && t < bestT)
                {
                    bestT = t;
                    bestKind = 4u;
                }
            }
        }

        if (NumMasks > 0u)
        {
            [loop]
            for (uint mi = 0u; mi < NumMasks; ++mi)
            {
                if ((int)mi == ignoreMaskIdx)
                    continue;
                TGpuMaskMeta mm = Masks[mi];
                if (mm.Mount == 1u && SequentialSourceFilter != 0u && mm.SourceIndex != (int)GlobalSrcIdx)
                    continue;
                if (mm.Mount == 0u && ShutterModel == 0u && ShutterOpen == 0u)
                    continue;

                float3 mOrig = float3(mm.OriginX, mm.OriginY, mm.OriginZ);
                float3 mAxU = float3(mm.AxisUX, mm.AxisUY, mm.AxisUZ);
                float3 mAxV = float3(mm.AxisVX, mm.AxisVY, mm.AxisVZ);
                float3 mNorm = float3(mm.NormX, mm.NormY, mm.NormZ);

                if ((mm.Flags & 16u) == 0u)
                {
                    float ang = (mm.Mount == 0u) ? shutterAngleRad : holderAngleRad;
                    float sA, cA;
                    sincos(ang, sA, cA);
                    if (mm.Mount == 0u)
                    {
                        mOrig = float3(CarouselOrbitRadiusMm * cA, CarouselOrbitRadiusMm * sA, ShutterZMm + mm.ZOffsetMm);
                    }
                    else
                    {
                        mOrig = float3(
                            (CarouselOrbitRadiusMm + mm.CenterXMm) * cA - mm.CenterYMm * sA,
                            (CarouselOrbitRadiusMm + mm.CenterXMm) * sA + mm.CenterYMm * cA,
                            mm.ZMm);
                    }
                    float3 baseU = float3(cA, sA, 0.0f);
                    float3 baseV = float3(-sA, cA, 0.0f);
                    mAxU = baseU * mm.RotCos + baseV * mm.RotSin;
                    mAxV = baseU * (-mm.RotSin) + baseV * mm.RotCos;
                    mNorm = float3(0.0f, 0.0f, 1.0f);
                }

                float denom = dot(dir, mNorm);
                if (abs(denom) <= DIR_EPS)
                    continue;
                float t = dot(mOrig - orig, mNorm) / denom;
                if (t <= RAY_EPS_MM || t >= bestT)
                    continue;
                float3 mPt = (orig + t * dir) - mOrig;
                float mu = dot(mPt, mAxU);
                float mv = dot(mPt, mAxV);
                bool recordOnly = ((mm.Flags & 8u) != 0u);
                if (recordOnly)
                {
                    float r2 = mu * mu + mv * mv;
                    if (r2 <= mm.OuterRadiusMm * mm.OuterRadiusMm || ((mm.Flags & 1u) != 0u))
                    {
                        bestT = t;
                        bestKind = 6u;
                        bestMaskIdx = (int)mi;
                        bestMaskU = mu;
                        bestMaskV = mv;
                    }
                }
                else
                {
                    if (!SampleMaskOpen(mm, mu, mv))
                    {
                        bestT = t;
                        bestKind = 5u;
                        bestMaskIdx = (int)mi;
                        bestMaskU = mu;
                        bestMaskV = mv;
                    }
                }
            }
        }

        [loop]
        for (uint si = 0u; si < NumBatchSrc; ++si)
        {
            TGpuSource s = Sources[si];
            if (s.TargetRadiusMm > 0.0f)
            {
                float3 ex = float3(s.ExX, s.ExY, s.ExZ);
                float3 ey = float3(s.EyX, s.EyY, s.EyZ);
                float3 ez = float3(s.EzX, s.EzY, s.EzZ);
                float3 relO = orig - float3(s.CenterXMm, s.CenterYMm, s.LiftZMm);
                float dLocZ = dot(dir, ez);
                if (abs(dLocZ) > DIR_EPS)
                {
                    float t = -dot(relO, ez) / dLocZ;
                    if (t > RAY_EPS_MM && t < bestT)
                    {
                        float3 relH = relO + t * dir;
                        float hx = dot(relH, ex);
                        float hy = dot(relH, ey);
                        if (hx * hx + hy * hy <= s.TargetRadiusMm * s.TargetRadiusMm)
                        {
                            bestT = t;
                            bestKind = 4u;
                        }
                    }
                }
            }
        }

        [loop]
        for (uint ci = 0u; ci < NumAllChimneys; ++ci)
        {
            TGpuChimney chm = AllChimneys[ci];
            if (chm.IsWorldVert > 0.5f)
            {
                float a = dir.x * dir.x + dir.y * dir.y;
                if (a > QUAD_EPS)
                {
                    float ox = orig.x - chm.CenterX;
                    float oy = orig.y - chm.CenterY;
                    float b = ox * dir.x + oy * dir.y;
                    float c = ox * ox + oy * oy - chm.Radius * chm.Radius;
                    precise float disc = b * b - a * c;
                    if (disc >= 0.0f)
                    {
                        float sqD = sqrt(disc);
                        precise float t1 = (-b - sqD) / a;
                        if (t1 > RAY_EPS_MM && t1 < bestT)
                        {
                            float hz = orig.z + t1 * dir.z;
                            if (hz >= chm.BottomZ && hz <= chm.TopZ)
                            {
                                bestT = t1;
                                bestKind = 4u;
                            }
                        }
                        precise float t2 = (-b + sqD) / a;
                        if (t2 > RAY_EPS_MM && t2 < bestT)
                        {
                            float hz = orig.z + t2 * dir.z;
                            if (hz >= chm.BottomZ && hz <= chm.TopZ)
                            {
                                bestT = t2;
                                bestKind = 4u;
                            }
                        }
                    }
                }
            }
            else
            {
                float3 relO = orig - float3(chm.CenterX, chm.CenterY, chm.LiftZ);
                float3 ex = float3(chm.ExX, chm.ExY, chm.ExZ);
                float3 ey = float3(chm.EyX, chm.EyY, chm.EyZ);
                float3 ez = float3(chm.EzX, chm.EzY, chm.EzZ);
                float3 oLoc = float3(dot(relO, ex), dot(relO, ey), dot(relO, ez));
                float3 dLoc = float3(dot(dir, ex), dot(dir, ey), dot(dir, ez));

                float a = dLoc.x * dLoc.x + dLoc.y * dLoc.y;
                if (a > QUAD_EPS)
                {
                    float b = oLoc.x * dLoc.x + oLoc.y * dLoc.y;
                    float c = oLoc.x * oLoc.x + oLoc.y * oLoc.y - chm.Radius * chm.Radius;
                    precise float disc = b * b - a * c;
                    if (disc >= 0.0f)
                    {
                        float sqD = sqrt(disc);
                        precise float t1 = (-b - sqD) / a;
                        if (t1 > RAY_EPS_MM && t1 < bestT)
                        {
                            float zLoc = oLoc.z + t1 * dLoc.z;
                            if (zLoc >= 0.0f && zLoc <= chm.Height)
                            {
                                bestT = t1;
                                bestKind = 4u;
                            }
                        }
                        precise float t2 = (-b + sqD) / a;
                        if (t2 > RAY_EPS_MM && t2 < bestT)
                        {
                            float zLoc = oLoc.z + t2 * dLoc.z;
                            if (zLoc >= 0.0f && zLoc <= chm.Height)
                            {
                                bestT = t2;
                                bestKind = 4u;
                            }
                        }
                    }
                }
            }
        }

        if (dir.z > DIR_EPS)
        {
            float t = (TopZMm - orig.z) / dir.z;
            if (t > RAY_EPS_MM && t < bestT)
            {
                bestT = t;
                bestKind = 4u;
            }
        }

        if (ChamberRadiusMm > 0.0f)
        {
            float a = dir.x * dir.x + dir.y * dir.y;
            if (a > QUAD_EPS)
            {
                float b = orig.x * dir.x + orig.y * dir.y;
                float c = orig.x * orig.x + orig.y * orig.y - ChamberRadiusMm * ChamberRadiusMm;
                precise float disc = b * b - a * c;
                if (disc >= 0.0f)
                {
                    float sqD = sqrt(disc);
                    precise float t1 = (-b - sqD) / a;
                    if (t1 > RAY_EPS_MM && t1 < bestT)
                    {
                        float hz = orig.z + t1 * dir.z;
                        if (hz >= -RAY_EPS_MM && hz <= TopZMm + RAY_EPS_MM)
                        {
                            bestT = t1;
                            bestKind = 4u;
                        }
                    }
                    precise float t2 = (-b + sqD) / a;
                    if (t2 > RAY_EPS_MM && t2 < bestT)
                    {
                        float hz = orig.z + t2 * dir.z;
                        if (hz >= -RAY_EPS_MM && hz <= TopZMm + RAY_EPS_MM)
                        {
                            bestT = t2;
                            bestKind = 4u;
                        }
                    }
                }
            }
        }

        if (bestKind != 0u)
        {
            res.Kind = bestKind;
            res.Distance = bestT;
            res.Pos = orig + bestT * dir;
            res.MaskIdx = bestMaskIdx;
            res.MaskU = bestMaskU;
            res.MaskV = bestMaskV;
        }
        return res;
    }

    [numthreads(256, 1, 1)]
    void TransportKernel(uint3 gid : SV_DispatchThreadID)
    {
        uint localIdx = gid.x;
        if (localIdx >= PartCount) return;
        uint globalIdx = PartOffset + localIdx;

        uint2 rng;
        RngInit(rng, SeedLo, SeedHi, globalIdx, SrcIdx);

        TGpuSource src = Sources[SrcIdx];
        uint chIdx = src.ChannelStart;
        if (src.ChannelCount > 1u)
        {
            float uCh = RngNextFloat(rng);
            chIdx = src.ChannelStart + src.ChannelCount - 1u;
            for (uint k = 0u; k < src.ChannelCount; ++k)
            {
                uint cand = src.ChannelStart + k;
                if (uCh < Channels[cand].CumProb)
                {
                    chIdx = cand;
                    break;
                }
            }
        }
        TGpuChannel ch = Channels[chIdx];
        uint speciesIdx = ch.SpeciesIdx;
        TGpuSpecies sp = Species[speciesIdx];

        float rBirth = 0.0f;
        if (src.RacetrackCount >= 2u)
        {
            float uR = RngNextFloat(rng);
            uint lo = 0u;
            uint hi = src.RacetrackCount - 1u;
            [loop]
            while (hi - lo > 1u)
            {
                uint mid = (lo + hi) >> 1u;
                if (Racetrack[src.RacetrackStart + mid].Cdf <= uR)
                    lo = mid;
                else
                    hi = mid;
            }
            TGpuRacetrack rtLo = Racetrack[src.RacetrackStart + lo];
            TGpuRacetrack rtHi = Racetrack[src.RacetrackStart + hi];
            float span = rtHi.Cdf - rtLo.Cdf;
            float tR = span > 0.0f ? clamp((uR - rtLo.Cdf) / span, 0.0f, 1.0f) : 0.0f;
            rBirth = rtLo.BinMm + tR * (rtHi.BinMm - rtLo.BinMm);
        }
        else if (src.TargetRadiusMm > 0.0f)
        {
            rBirth = src.TargetRadiusMm * sqrt(RngNextFloat(rng));
        }
        if (src.TargetRadiusMm > 0.0f)
            rBirth = clamp(rBirth, 0.0f, src.TargetRadiusMm);

        float phiPos = TWO_PI_F * RngNextFloat(rng);
        float spPos, cpPos;
        sincos(phiPos, spPos, cpPos);
        float3 posLoc = float3(rBirth * cpPos, rBirth * spPos, 0.0f);

        float energyEv = 0.2f;
        float dirParamUse = ch.DirParam;
        if (ch.EnergyMode == 0u)
        {
            float usEv = ch.ParamA;
            float eMaxEv = ch.ParamB;
            float kFac = ch.ParamC;
            if (src.IonFracAr < 0.9999f)
            {
                float uIon = RngNextFloat(rng);
                float ionMass = 39.948f;
                float ionE = src.Vd;
                if (uIon >= src.IonFracAr)
                {
                    if (uIon < src.IonFracAr + src.IonFracO2)
                    {
                        ionMass = 15.999f;
                        ionE = 0.5f * src.Vd;
                    }
                    else
                    {
                        ionMass = 14.007f;
                        ionE = 0.5f * src.Vd;
                    }
                }
                float sumM = ionMass + sp.MassAmu;
                float gammaIon = 4.0f * ionMass * sp.MassAmu / max(1.0e-6f, sumM * sumM);
                float kBackIon = (sp.MassAmu > ionMass) ? max(0.25f * gammaIon, gammaIon * (1.0f - gammaIon)) : (0.25f * gammaIon);
                eMaxEv = max(usEv, kBackIon * ionE - usEv);
                kFac = eMaxEv / (eMaxEv + usEv);
                float alphaIon = 0.7f + 0.6f * clamp((ionE - 300.0f) / 700.0f, 0.0f, 1.0f);
                dirParamUse = 1.0f / (alphaIon + 1.0f);
            }
            float gammaEion = eMaxEv + usEv;
            energyEv = 0.5f * usEv;
            [loop]
            for (uint attempt = 0u; attempt < 64u; ++attempt)
            {
                float uE = clamp(RngNextFloat(rng), 1.0e-7f, 0.9999999f);
                float tE = kFac * sqrt(uE);
                float candE = min(eMaxEv, usEv * tE / max(1.0e-7f, 1.0f - tE));
                float accept = 1.0f - sqrt((candE + usEv) / max(1.0e-6f, gammaEion));
                energyEv = candE;
                if (accept > 0.0f && RngNextFloat(rng) <= accept)
                    break;
            }
        }
        else if (ch.EnergyMode == 1u)
        {
            if (ch.ParamA <= 0.0f) energyEv = 0.0f;
            else energyEv = ch.ParamA * pow(max(1.0e-7f, RngNextFloat(rng)), ch.ParamB);
        }
        else if (ch.EnergyMode == 2u)
        {
            energyEv = ch.ParamA + ch.ParamC + ch.ParamB * RngNextFloat(rng);
        }
        else
        {
            energyEv = ch.ParamA;
        }
        energyEv = max(1.0e-4f, energyEv);

        float cosTheta, sinTheta;
        if (ch.DirMode == 0u)
        {
            float uD = clamp(RngNextFloat(rng), 0.0f, 0.9999999f);
            cosTheta = clamp(pow(max(1.0e-7f, 1.0f - uD), dirParamUse), 1.0e-6f, 1.0f);
            sinTheta = sqrt(max(0.0f, 1.0f - cosTheta * cosTheta));
        }
        else
        {
            float uD = clamp(RngNextFloat(rng), 0.0f, 0.9999999f);
            float theta = min(0.25f * PI_F, ch.DirParam * sqrt(-2.0f * log(max(1.0e-7f, 1.0f - uD))));
            sincos(theta, sinTheta, cosTheta);
        }
        float phiDir = TWO_PI_F * RngNextFloat(rng);
        float spDir, cpDir;
        sincos(phiDir, spDir, cpDir);
        float3 dirLoc = float3(sinTheta * cpDir, sinTheta * spDir, cosTheta);

        float3 ex = float3(src.ExX, src.ExY, src.ExZ);
        float3 ey = float3(src.EyX, src.EyY, src.EyZ);
        float3 ez = float3(src.EzX, src.EzY, src.EzZ);
        float3 pos = float3(src.CenterXMm, src.CenterYMm, src.LiftZMm) +
                     ex * posLoc.x + ey * posLoc.y + ez * posLoc.z;
        float3 dir = normalize(ex * dirLoc.x + ey * dirLoc.y + ez * dirLoc.z);

        float massAmu = sp.MassAmu;
        float vp = sqrt(EV_TO_V2 * energyEv / massAmu);
        if (vp <= 1.0e-7f) return;
        float3 vProj = dir * vp;
        int lutGrp = sp.LutGroupIdx;
        uint stripKind = sp.StripKind;

        bool recordedBlade = false;
        bool hitSubstrate = false;
        uint localCollisions = 0u;
        uint crossCount = 0u;
        uint packedMaskIdx = 0u;
        int lastPassedMaskIdx = -1;
        float crossU0 = 0.0f, crossU1 = 0.0f, crossU2 = 0.0f, crossU3 = 0.0f;
        float crossV0 = 0.0f, crossV1 = 0.0f, crossV2 = 0.0f, crossV3 = 0.0f;

        float shutterAngleRad = ShutterAngleRad;
        float holderAngleRad = HolderAngleRad;
        if (ShutterMotion != 0u || HolderMotion != 0u)
        {
            float tSampleAng = RngNextFloat(rng) * DepTimeSec;
            if (ShutterMotion == 1u)
                shutterAngleRad = TWO_PI_F * RngNextFloat(rng);
            else if (ShutterMotion == 2u)
                shutterAngleRad = InterpShutterAngle(tSampleAng, ShutterAngleRad);
            if (HolderMotion == 1u)
                holderAngleRad = TWO_PI_F * RngNextFloat(rng);
            else if (HolderMotion == 2u)
                holderAngleRad = InterpHolderAngle(tSampleAng, HolderAngleRad);
        }

        if (HasGas == 0u)
        {
            [loop]
            for (uint bounce = 0u; bounce < 12u; ++bounce)
            {
                bool recordBladeNow = (IsPass1 == 0u) && (RecordBladePackets != 0u) && (BladeEnabled != 0u) && (!recordedBlade);
                float traceBladeX = recordBladeNow ? -1.0e30f : BladeEdgeXMm;
                TRayHit hit = TraceChamber(src, pos, dir, traceBladeX, recordBladeNow, shutterAngleRad, holderAngleRad, lastPassedMaskIdx);
                if (hit.Kind == 6u)
                {
                    if (crossCount < 4u)
                    {
                        uint shiftBits = crossCount * 8u;
                        packedMaskIdx |= ((uint)(hit.MaskIdx & 0xFF) << shiftBits);
                        if (crossCount == 0u) { crossU0 = hit.MaskU; crossV0 = hit.MaskV; }
                        else if (crossCount == 1u) { crossU1 = hit.MaskU; crossV1 = hit.MaskV; }
                        else if (crossCount == 2u) { crossU2 = hit.MaskU; crossV2 = hit.MaskV; }
                        else { crossU3 = hit.MaskU; crossV3 = hit.MaskV; }
                        crossCount += 1u;
                    }
                    else if (IsPass1 == 0u && RecordMaskPackets != 0u)
                    {
                        uint dummyOv = 0u;
                        InterlockedAdd(GridAccum[MaskCounterBaseWord + SrcIdx * 3u + 2u], 1u, dummyOv);
                    }
                    pos = hit.Pos;
                    lastPassedMaskIdx = hit.MaskIdx;
                }
                else if (hit.Kind == 3u)
                {
                    recordedBlade = true;
                    if (ch.IsDepositingMetal != 0u &&
                        abs(hit.Pos.x) <= BladeMarginX && abs(hit.Pos.y) <= BladeMarginY)
                    {
                        uint pktIdx = 0u;
                        InterlockedAdd(GridAccum[PacketCounterIdx], 1u, pktIdx);
                        if (pktIdx < MaxBladePackets)
                        {
                            TGpuBladePacket pkt;
                            pkt.Xb = hit.Pos.x;
                            pkt.Yb = hit.Pos.y;
                            pkt.Vx = vProj.x;
                            pkt.Vy = vProj.y;
                            pkt.Vz = vProj.z;
                            pkt.EnergyEv = energyEv;
                            pkt.SpeciesIdx = speciesIdx;
                            pkt.Weight = ch.BladeWeightBase;
                            BladePackets[pktIdx] = pkt;
                        }
                    }
                    if (hit.Pos.x <= BladeEdgeXMm)
                        break;
                    pos = hit.Pos;
                }
                else if (hit.Kind == 1u)
                {
                    pos = hit.Pos;
                    hitSubstrate = true;
                    break;
                }
                else
                {
                    break;
                }
            }
        }
        else
        {
            uint collisions = 0u;
            uint steps = 0u;
            bool needTrace = true;
            bool needRateUpdate = true;
            TRayHit hit;
            hit.Kind = 0u;
            hit.Distance = 0.0f;
            hit.Pos = float3(0.0f, 0.0f, 0.0f);
            float distToBound = 0.0f;

            float gMax0 = 0.0f, gMax1 = 0.0f, gMax2 = 0.0f;
            float sigUp0 = 0.0f, sigUp1 = 0.0f, sigUp2 = 0.0f;
            float nuElast0 = 0.0f, nuElast1 = 0.0f, nuElast2 = 0.0f;
            float nuMaxStrip = 0.0f;
            float nuMaxTot = 0.0f;

            bool particleAlive = true;

            [loop]
            while (collisions < 10000u && steps < 100000u)
            {
                steps += 1u;
                if (needTrace)
                {
                    bool recordBladeNow = (IsPass1 == 0u) && (RecordBladePackets != 0u) && (BladeEnabled != 0u) && (!recordedBlade);
                    float traceBladeX = recordBladeNow ? -1.0e30f : BladeEdgeXMm;
                    hit = TraceChamber(src, pos, dir, traceBladeX, recordBladeNow, shutterAngleRad, holderAngleRad, lastPassedMaskIdx);
                    if (hit.Kind == 0u) { particleAlive = false; break; }
                    distToBound = hit.Distance;
                    needTrace = false;
                }

                if (needRateUpdate)
                {
                    nuMaxTot = 0.0f;
                    if (GasActive0 != 0u && lutGrp >= 0)
                    {
                        gMax0 = vp + 4.5f * GasSigmaVBound0;
                        float vMin = vp - 4.5f * GasSigmaVBound0;
                        if (vMin > 0.0f)
                        {
                            float eMin = vMin * vMin * GetLutMu((uint)lutGrp, 0u) * INV_EV_TO_V2;
                            sigUp0 = SigmaTotA2((uint)lutGrp, 0u, eMin);
                        }
                        else
                            sigUp0 = GetLutSigmaMaxA2((uint)lutGrp, 0u);
                        nuElast0 = GasNMaxEff0 * gMax0 * sigUp0;
                        nuMaxTot += nuElast0;
                    }
                    else { gMax0 = 0.0f; sigUp0 = 0.0f; nuElast0 = 0.0f; }

                    if (GasActive1 != 0u && lutGrp >= 0)
                    {
                        gMax1 = vp + 4.5f * GasSigmaVBound1;
                        float vMin = vp - 4.5f * GasSigmaVBound1;
                        if (vMin > 0.0f)
                        {
                            float eMin = vMin * vMin * GetLutMu((uint)lutGrp, 1u) * INV_EV_TO_V2;
                            sigUp1 = SigmaTotA2((uint)lutGrp, 1u, eMin);
                        }
                        else
                            sigUp1 = GetLutSigmaMaxA2((uint)lutGrp, 1u);
                        nuElast1 = GasNMaxEff1 * gMax1 * sigUp1;
                        nuMaxTot += nuElast1;
                    }
                    else { gMax1 = 0.0f; sigUp1 = 0.0f; nuElast1 = 0.0f; }

                    if (GasActive2 != 0u && lutGrp >= 0)
                    {
                        gMax2 = vp + 4.5f * GasSigmaVBound2;
                        float vMin = vp - 4.5f * GasSigmaVBound2;
                        if (vMin > 0.0f)
                        {
                            float eMin = vMin * vMin * GetLutMu((uint)lutGrp, 2u) * INV_EV_TO_V2;
                            sigUp2 = SigmaTotA2((uint)lutGrp, 2u, eMin);
                        }
                        else
                            sigUp2 = GetLutSigmaMaxA2((uint)lutGrp, 2u);
                        nuElast2 = GasNMaxEff2 * gMax2 * sigUp2;
                        nuMaxTot += nuElast2;
                    }
                    else { gMax2 = 0.0f; sigUp2 = 0.0f; nuElast2 = 0.0f; }

                    nuMaxStrip = 0.0f;
                    if (stripKind != 0u)
                    {
                        if (GasActive0 != 0u)
                            nuMaxStrip += GasNMaxEff0 * vp * NegIonStripA2(stripKind, energyEv, GasMassAmu0);
                        if (GasActive1 != 0u)
                            nuMaxStrip += GasNMaxEff1 * vp * NegIonStripA2(stripKind, energyEv, GasMassAmu1);
                        if (GasActive2 != 0u)
                            nuMaxStrip += GasNMaxEff2 * vp * NegIonStripA2(stripKind, energyEv, GasMassAmu2);
                        nuMaxTot += nuMaxStrip;
                    }
                    needRateUpdate = false;
                }

                float stepDist = 1.0e30f;
                if (nuMaxTot > 0.0f)
                {
                    float uStep = max(1.0e-7f, RngNextFloat(rng));
                    stepDist = vp * (-log(uStep) / nuMaxTot);
                }

                if (stepDist >= distToBound)
                {
                    if (hit.Kind == 6u)
                    {
                        if (crossCount < 4u)
                        {
                            uint shiftBits = crossCount * 8u;
                            packedMaskIdx |= ((uint)(hit.MaskIdx & 0xFF) << shiftBits);
                            if (crossCount == 0u) { crossU0 = hit.MaskU; crossV0 = hit.MaskV; }
                            else if (crossCount == 1u) { crossU1 = hit.MaskU; crossV1 = hit.MaskV; }
                            else if (crossCount == 2u) { crossU2 = hit.MaskU; crossV2 = hit.MaskV; }
                            else { crossU3 = hit.MaskU; crossV3 = hit.MaskV; }
                            crossCount += 1u;
                        }
                        else if (IsPass1 == 0u && RecordMaskPackets != 0u)
                        {
                            uint dummyOv = 0u;
                            InterlockedAdd(GridAccum[MaskCounterBaseWord + SrcIdx * 3u + 2u], 1u, dummyOv);
                        }
                        pos = hit.Pos;
                        lastPassedMaskIdx = hit.MaskIdx;
                        needTrace = true;
                    }
                    else if (hit.Kind == 3u)
                    {
                        recordedBlade = true;
                        if (ch.IsDepositingMetal != 0u &&
                            abs(hit.Pos.x) <= BladeMarginX && abs(hit.Pos.y) <= BladeMarginY)
                        {
                            uint pktIdx = 0u;
                            InterlockedAdd(GridAccum[PacketCounterIdx], 1u, pktIdx);
                            if (pktIdx < MaxBladePackets)
                            {
                                TGpuBladePacket pkt;
                                pkt.Xb = hit.Pos.x;
                                pkt.Yb = hit.Pos.y;
                                pkt.Vx = vProj.x;
                                pkt.Vy = vProj.y;
                                pkt.Vz = vProj.z;
                                pkt.EnergyEv = energyEv;
                                pkt.SpeciesIdx = speciesIdx;
                                pkt.Weight = ch.BladeWeightBase;
                                BladePackets[pktIdx] = pkt;
                            }
                        }
                        if (hit.Pos.x <= BladeEdgeXMm)
                        {
                            particleAlive = false;
                            break;
                        }
                        pos = hit.Pos;
                        needTrace = true;
                    }
                    else if (hit.Kind == 1u)
                    {
                        pos = hit.Pos;
                        hitSubstrate = true;
                        particleAlive = false;
                        break;
                    }
                    else
                    {
                        particleAlive = false;
                        break;
                    }
                }
                else
                {
                    pos += dir * stepDist;
                    distToBound -= stepDist;

                    int sliceIdx = clamp((int)floor(pos.z * InvDzSlice), 0, 31);
                    float tLoc = GasTempSlices[sliceIdx];
                    float rhoScale = GasTempK / tLoc;

                    float pick = RngNextFloat(rng) * nuMaxTot;
                    if (nuMaxStrip > 0.0f && pick < nuMaxStrip)
                    {
                        if (RngNextFloat(rng) < rhoScale)
                        {
                            if (sp.StrippedSpeciesIdx >= 0)
                            {
                                speciesIdx = (uint)sp.StrippedSpeciesIdx;
                                sp = Species[speciesIdx];
                            }
                            stripKind = 0u;
                            collisions += 1u;
                            localCollisions += 1u;
                            needRateUpdate = true;
                        }
                    }
                    else if (lutGrp >= 0)
                    {
                        pick -= nuMaxStrip;
                        int chosenG = -1;
                        float acc = 0.0f;
                        if (nuElast0 > 0.0f) { acc += nuElast0; chosenG = 0; }
                        if ((chosenG < 0 || pick >= acc) && nuElast1 > 0.0f) { acc += nuElast1; chosenG = 1; }
                        if ((chosenG < 0 || pick >= acc) && nuElast2 > 0.0f) { chosenG = 2; }

                        if (chosenG >= 0)
                        {
                            uint ug = (uint)chosenG;
                            float sigV = GetGasSigmaV0(ug) * sqrt(tLoc / GasTempK);
                            float u1 = max(1.0e-7f, RngNextFloat(rng));
                            float u2 = RngNextFloat(rng);
                            float u3 = max(1.0e-7f, RngNextFloat(rng));
                            float u4 = RngNextFloat(rng);
                            float r1 = sqrt(-2.0f * log(u1));
                            float r2 = sqrt(-2.0f * log(u3));
                            float s1, c1;
                            sincos(TWO_PI_F * u2, s1, c1);
                            float3 vGas = float3(sigV * r1 * c1, sigV * r1 * s1, sigV * r2 * cos(TWO_PI_F * u4));

                            float3 gVec = vProj - vGas;
                            float relSpeed = length(gVec);
                            float mu = GetLutMu((uint)lutGrp, ug);
                            float ecm = relSpeed * relSpeed * mu * INV_EV_TO_V2;
                            float gMaxSel = ug == 0u ? gMax0 : (ug == 1u ? gMax1 : gMax2);
                            float sigUpSel = ug == 0u ? sigUp0 : (ug == 1u ? sigUp1 : sigUp2);
                            float prob = min(1.0f, rhoScale * (relSpeed * SigmaTotA2((uint)lutGrp, ug, ecm)) / (gMaxSel * sigUpSel));

                            if (RngNextFloat(rng) < prob)
                            {
                                float eBefore = energyEv;
                                if (relSpeed > 1.0e-7f)
                                {
                                    float mp = massAmu;
                                    float mg = GetGasMass(ug);
                                    float invMTot = 1.0f / (mp + mg);
                                    float3 vCm = vProj * (mp * invMTot) + vGas * (mg * invMTot);
                                    float bNorm = sqrt(RngNextFloat(rng));
                                    float chi = LookupChiRad((uint)lutGrp, ug, ecm, bNorm);
                                    float psi = TWO_PI_F * RngNextFloat(rng);
                                    float3 e3 = gVec / relSpeed;
                                    float3 refAxis = abs(e3.z) < 0.9f ? float3(0.0f, 0.0f, 1.0f) : float3(1.0f, 0.0f, 0.0f);
                                    float3 e1 = normalize(cross(refAxis, e3));
                                    float3 e2 = cross(e3, e1);
                                    float sChi, cChi, sPsi, cPsi;
                                    sincos(chi, sChi, cChi);
                                    sincos(psi, sPsi, cPsi);
                                    float3 gPrime = (e3 * cChi + e1 * (sChi * cPsi) + e2 * (sChi * sPsi)) * relSpeed;
                                    vProj = vCm + gPrime * (mg * invMTot);
                                }
                                vp = length(vProj);
                                if (vp <= 1.0e-7f) { particleAlive = false; break; }
                                energyEv = vp * vp * massAmu * INV_EV_TO_V2;
                                if (IsPass1 != 0u)
                                {
                                    if (eBefore > energyEv)
                                        AtomicAddScaledFloat(EnergyLossSlotBase + (uint)sliceIdx,
                                            (eBefore - energyEv) * src.RelBatchWeight, RngNextFloat(rng));
                                    else if (energyEv > eBefore)
                                        AtomicAddScaledFloat(EnergyLossSlotBase + 32u + (uint)sliceIdx,
                                            (energyEv - eBefore) * src.RelBatchWeight, RngNextFloat(rng));
                                }
                                dir = vProj / vp;
                                collisions += 1u;
                                localCollisions += 1u;
                                lastPassedMaskIdx = -1;
                                needTrace = true;
                                needRateUpdate = true;
                            }
                        }
                    }
                }
            }
            if (IsPass1 == 0u && particleAlive)
                AtomicAddU64(SubstrateHitCounterIdx + 2u, 1u, 0u);
        }

        if (IsPass1 != 0u)
            return;

        if (localCollisions > 0u)
            AtomicAddU64(CollisionCounterIdx, localCollisions, 0u);

        if (hitSubstrate)
        {
            float2 subLoc = WorldToSubLocal(pos.x, pos.y, holderAngleRad);
            float preRotX = subLoc.x;
            float preRotY = subLoc.y;
            float rotAngle = 0.0f;
            if (SubstrateMotion == 1u)
            {
                rotAngle = TWO_PI_F * RngNextFloat(rng);
                float sinA, cosA;
                sincos(rotAngle, sinA, cosA);
                float rx = cosA * subLoc.x + sinA * subLoc.y;
                float ry = -sinA * subLoc.x + cosA * subLoc.y;
                if (abs(rx) > HalfWx || abs(ry) > HalfWy)
                    return;
                subLoc = float2(rx, ry);
            }
            int ix = (int)floor((subLoc.x + HalfWx) * InvDx);
            int iy = (int)floor((subLoc.y + HalfWy) * InvDy);
            if (ix >= (int)GridNx) ix = (int)GridNx - 1;
            if (iy >= (int)GridNy) iy = (int)GridNy - 1;
            if (ix >= 0 && iy >= 0)
            {
                AtomicAddU64(SubstrateHitCounterIdx, 1u, 0u);
                uint cellIdx = (uint)iy * GridNx + (uint)ix;
                uint baseSlot = cellIdx * GridStride;
                float w = src.RelBatchWeight;
                float cosPol = clamp(abs(dir.z), 0.0f, 1.0f);
                float polarRad = acos(cosPol);
                float momFactor = sqrt((massAmu * InvFilmMassRef) * energyEv);

                AtomicAddScaledFloat(baseSlot + speciesIdx, w, RngNextFloat(rng));
                if (ch.IsDepositingMetal != 0u)
                    AtomicAddScaledFloat(baseSlot + NumSpecies + SrcIdx, w, RngNextFloat(rng));

                uint sumBase = baseSlot + NumSpecies + NumBatchSrc;
                AtomicAddScaledFloat(sumBase + 0u, w, RngNextFloat(rng));
                AtomicAddScaledFloat(sumBase + 1u, w * energyEv, RngNextFloat(rng));
                AtomicAddScaledFloat(sumBase + 2u, w * polarRad, RngNextFloat(rng));
                AtomicAddScaledFloat(sumBase + 3u, w * momFactor, RngNextFloat(rng));

                float resputY = 0.0f;
                if (IncludeResputtering != 0u)
                {
                    resputY = ComputeYamamuraResputter(sp.AtomicNumberZ, massAmu,
                        FilmZRef, FilmMassRef, FilmUsRef, energyEv, cosPol);
                    if (resputY > 0.0f)
                        AtomicAddScaledFloat(sumBase + 4u, w * resputY, RngNextFloat(rng));
                }

                if (RecordMaskPackets != 0u)
                {
                    float rawW = 0.0f;
                    uint flagNonMetal = 0u;
                    if (ch.IsDepositingMetal != 0u)
                    {
                        float factor = (IncludeResputtering != 0u) ? (1.0f - resputY) : 1.0f;
                        rawW = factor * ch.BladeWeightBase;
                    }
                    else if (IncludeResputtering != 0u && resputY > 0.0f)
                    {
                        rawW = -resputY * w;
                        flagNonMetal = 1u;
                    }

                    if (ch.IsDepositingMetal != 0u || rawW != 0.0f)
                    {
                        uint cntBase = MaskCounterBaseWord + SrcIdx * 3u;
                        uint dummyHit = 0u;
                        InterlockedAdd(GridAccum[cntBase + 1u], 1u, dummyHit);
                        uint slotIdx = 0u;
                        InterlockedAdd(GridAccum[cntBase + 0u], 1u, slotIdx);
                        if (slotIdx < MaxMaskPacketsPerSrc)
                        {
                            TGpuMaskPacket mp;
                            mp.SubX = preRotX;
                            mp.SubY = preRotY;
                            mp.WeightA = rawW;
                            mp.Meta = (GlobalSrcIdx & 0xFFFFu) | ((crossCount & 0xFFu) << 16u) | (flagNonMetal << 24u);
                            mp.PackedMaskIdx = packedMaskIdx;
                            mp.U0 = crossU0; mp.U1 = crossU1; mp.U2 = crossU2; mp.U3 = crossU3;
                            mp.V0 = crossV0; mp.V1 = crossV1; mp.V2 = crossV2; mp.V3 = crossV3;
                            MaskPackets[MaskPacketBaseOffset + slotIdx] = mp;
                        }
                    }
                }

                if (NumProbes > 0u)
                {
                    float probeX = subLoc.x;
                    float probeY = subLoc.y;
                    float azimRad = atan2(dir.y, dir.x) - rotAngle;
                    if (CarouselEnabled != 0u)
                        azimRad -= holderAngleRad;
                    azimRad = azimRad - TWO_PI_F * floor((azimRad + PI_F) / TWO_PI_F);
                    if (azimRad >= PI_F) azimRad -= TWO_PI_F;
                    if (azimRad < -PI_F) azimRad += TWO_PI_F;

                    uint ie = (energyEv <= PROBE_E_MIN_EV) ? 0u :
                        (uint)clamp(1 + (int)floor((log(energyEv) - PROBE_LOG_E_MIN) * PROBE_INV_LOG_E_RANGE), 0, 63);
                    uint iTheta = (uint)clamp((int)floor(polarRad * (32.0f / HALF_PI_F)), 0, 31);
                    uint iPhi = (uint)clamp((int)floor((azimRad + PI_F) * (36.0f / TWO_PI_F)), 0, 35);
                    uint binIdx = (ie * PROBE_THETA_BINS + iTheta) * PROBE_PHI_BINS + iPhi;

                    [loop]
                    for (uint pr = 0u; pr < NumProbes; ++pr)
                    {
                        TGpuProbe prb = Probes[pr];
                        float dxP = probeX - prb.XMm;
                        float dyP = probeY - prb.YMm;
                        if (dxP * dxP + dyP * dyP <= prb.RadiusSqMm)
                        {
                            uint pairBase = (pr * NumSpecies + speciesIdx) * PROBE_STRIDE;
                            AtomicAddProbeScaledFloat(pairBase + 0u, w, RngNextFloat(rng));
                            AtomicAddProbeScaledFloat(pairBase + 1u, w * energyEv, RngNextFloat(rng));
                            AtomicAddProbeScaledFloat(pairBase + 2u, w * polarRad, RngNextFloat(rng));
                            AtomicAddProbeScaledFloat(pairBase + 3u + binIdx, w, RngNextFloat(rng));
                        }
                    }
                }
            }
        }
    }
    ''';

type
  TSpeciesInfo = record
    Name: string;
    Kind: TSpeciesKind;
    AtomicNumberZ: Integer;
    MassAmu: Double;
    ChargeSign: ShortInt;
    IsDepositingMetal: Boolean;
    IsReactiveO: Boolean;
    IsReactiveN: Boolean;
    StripKind: Byte;
    StrippedSpeciesIdx: Integer;
    LutGroupIdx: Integer;
  end;

  TLutGroup = record
    AtomicNumberZ: Integer;
    MassAmu: Double;
    Luts: array[0..NUM_GAS - 1] of TScatteringPairLUT;
    MuAmu: array[0..NUM_GAS - 1] of Double;
    SigmaMaxMm2: array[0..NUM_GAS - 1] of Double;
  end;

  TSourceChannel = record
    SpeciesIdx: Integer;
    Kind: TSpeciesKind;
    SpeciesName: string;
    RatePerS: Double;
    CumProb: Double;
    IsDepositingMetal: Boolean;
    AtomVolAngstromMm2: Double;
  end;

  TPreparedSource = record
    Config: TSourceConfig;
    Rates: TTargetEmissionRates;
    Channels: TArray<TSourceChannel>;
    TotalRatePerS: Double;
    VmMetalCm3Mol: Double;
    VmOxideCm3Mol: Double;
    VmNitrideCm3Mol: Double;
    StoichRatioO: Double;
    StoichRatioN: Double;
    AlphaWallO: Double;
    AlphaWallN: Double;
    FilmZ: Integer;
    FilmMassAmu: Double;
    FilmUsEv: Double;
    CompoundMetalFrac: Double;
  end;

function FindOrAddSpecies(var ASpecies: TArray<TSpeciesInfo>;
  const AName: string; AKind: TSpeciesKind; AZ: Integer; AMassAmu: Double;
  AChargeSign: ShortInt): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(ASpecies) do
    if SameText(ASpecies[I].Name, AName) and
       (ASpecies[I].Kind = AKind) and
       (ASpecies[I].ChargeSign = AChargeSign) then
      Exit(I);

  N := Length(ASpecies);
  SetLength(ASpecies, N + 1);
  ASpecies[N].Name := AName;
  ASpecies[N].Kind := AKind;
  ASpecies[N].AtomicNumberZ := AZ;
  ASpecies[N].MassAmu := AMassAmu;
  ASpecies[N].ChargeSign := AChargeSign;
  ASpecies[N].IsReactiveO := SameText(AName, 'O') or SameText(AName, 'O-');
  ASpecies[N].IsReactiveN := SameText(AName, 'N');
  ASpecies[N].IsDepositingMetal := (AKind = skTargetNeutral) and
    (not ASpecies[N].IsReactiveO) and (not ASpecies[N].IsReactiveN);
  if (AChargeSign < 0) and SameText(AName, 'O-') then
    ASpecies[N].StripKind := 1
  else if (AChargeSign < 0) and SameText(AName, 'CN-') then
    ASpecies[N].StripKind := 2
  else
    ASpecies[N].StripKind := 0;
  ASpecies[N].StrippedSpeciesIdx := -1;
  ASpecies[N].LutGroupIdx := -1;
  Result := N;
end;

function FindOrAddLutGroup(var AGroups: TArray<TLutGroup>; AZ: Integer; AMassAmu: Double): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(AGroups) do
    if (AGroups[I].AtomicNumberZ = AZ) and (Abs(AGroups[I].MassAmu - AMassAmu) < 1.0e-6) then
      Exit(I);

  N := Length(AGroups);
  SetLength(AGroups, N + 1);
  AGroups[N] := Default(TLutGroup);
  AGroups[N].AtomicNumberZ := AZ;
  AGroups[N].MassAmu := AMassAmu;
  Result := N;
end;

function PrepareSource(const ASrcCfg: TSourceConfig; const AConfig: TTransportConfig;
  var ASpecies: TArray<TSpeciesInfo>): TPreparedSource;
var
  I, ChCount, SIdx, StripIdx: Integer;
  Mat: TMaterialEntry;
  VmM, VmO, VmN, StoichO, StoichN, AlphaO, AlphaN, AtomVolM, MetalFrac: Double;
  TotalRate, Acc: Double;
begin
  Result := Default(TPreparedSource);
  Result.Config := ASrcCfg;
  Mat := ASrcCfg.Material;

  Result.Rates := ComputeTargetEmissionRates(Mat, ASrcCfg.BergState,
    ASrcCfg.IonCurrentA, AConfig.PressureArPa, ASrcCfg.NegIonYieldOverride);

  MetalFrac := CompoundDepositingMetalFraction(Mat);
  VmM := (Mat.MassAmu / Max(0.01, Mat.DensityGcm3)) / MetalFrac;
  if (Mat.Oxide.MetalStoichX > 0.0) and (Mat.Oxide.ReactiveStoichY > 0.0) and
     (Mat.Oxide.DensityGcm3 > 0.0) then
  begin
    StoichO := Mat.Oxide.ReactiveStoichY / Mat.Oxide.MetalStoichX;
    VmO := (Mat.MassAmu + StoichO * MASS_O_AMU) / Mat.Oxide.DensityGcm3;
    AlphaO := Mat.Oxide.AlphaWall;
    if AlphaO <= 0.0 then
      AlphaO := 0.5;
  end
  else
  begin
    StoichO := 0.0;
    VmO := VmM;
    AlphaO := 0.0;
  end;

  if (Mat.Nitride.MetalStoichX > 0.0) and (Mat.Nitride.ReactiveStoichY > 0.0) and
     (Mat.Nitride.DensityGcm3 > 0.0) then
  begin
    StoichN := Mat.Nitride.ReactiveStoichY / Mat.Nitride.MetalStoichX;
    VmN := (Mat.MassAmu + StoichN * MASS_N_AMU) / Mat.Nitride.DensityGcm3;
    AlphaN := Mat.Nitride.AlphaWall;
    if AlphaN <= 0.0 then
      AlphaN := 0.5;
  end
  else
  begin
    StoichN := 0.0;
    VmN := VmM;
    AlphaN := 0.0;
  end;

  Result.VmMetalCm3Mol := VmM;
  Result.VmOxideCm3Mol := VmO;
  Result.VmNitrideCm3Mol := VmN;
  Result.StoichRatioO := StoichO;
  Result.StoichRatioN := StoichN;
  Result.AlphaWallO := AlphaO;
  Result.AlphaWallN := AlphaN;
  Result.FilmZ := Max(1, Mat.AtomicNumberZ);
  Result.FilmMassAmu := Max(1.0, Mat.MassAmu);
  Result.FilmUsEv := Max(1.0, Mat.SurfaceBindingEv);
  Result.CompoundMetalFrac := MetalFrac;

  AtomVolM := (VmM / AVOGADRO) * 1.0e10;

  SetLength(Result.Channels, Length(Result.Rates.SputteredRatesPerS) + 5);
  ChCount := 0;

  for I := 0 to High(Result.Rates.SputteredRatesPerS) do
  begin
    if Result.Rates.SputteredRatesPerS[I].FluxPerS <= 0.0 then
      Continue;
    if (ASrcCfg.Pose.Kind = pskEvaporator) and
       (SameText(Result.Rates.SputteredRatesPerS[I].SpeciesName, 'O') or
        SameText(Result.Rates.SputteredRatesPerS[I].SpeciesName, 'N')) then
      Continue;

    SIdx := FindOrAddSpecies(ASpecies,
      Result.Rates.SputteredRatesPerS[I].SpeciesName,
      Result.Rates.SputteredRatesPerS[I].Kind,
      Result.Rates.SputteredRatesPerS[I].AtomicNumberZ,
      Result.Rates.SputteredRatesPerS[I].MassAmu,
      Result.Rates.SputteredRatesPerS[I].ChargeSign);

    Result.Channels[ChCount].SpeciesIdx := SIdx;
    Result.Channels[ChCount].Kind := Result.Rates.SputteredRatesPerS[I].Kind;
    Result.Channels[ChCount].SpeciesName := Result.Rates.SputteredRatesPerS[I].SpeciesName;
    Result.Channels[ChCount].RatePerS := Result.Rates.SputteredRatesPerS[I].FluxPerS;
    Result.Channels[ChCount].IsDepositingMetal := ASpecies[SIdx].IsDepositingMetal;
    if ASpecies[SIdx].IsDepositingMetal then
      Result.Channels[ChCount].AtomVolAngstromMm2 := AtomVolM
    else
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
    Inc(ChCount);
  end;

  if ASrcCfg.Pose.Kind = pskMagnetron then
  begin
    if (Result.Rates.ReflectedArRatePerS > 0.0) and (AConfig.PressureArPa > 0.0) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'Ar', skReflectedGas, Z_AR, MASS_AR_AMU, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'Ar';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedArRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.ReflectedORatePerS > 0.0) and
       ((AConfig.PressureO2Pa > 0.0) or (ASrcCfg.BergState.PartialPressureO2Pa > 0.0)) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'O', skReflectedGas, Z_O, MASS_O_AMU, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'O';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedORatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.ReflectedNRatePerS > 0.0) and
       ((AConfig.PressureN2Pa > 0.0) or (ASrcCfg.BergState.PartialPressureN2Pa > 0.0)) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, 'N', skReflectedGas, Z_N, MASS_N_AMU, 0);
      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skReflectedGas;
      Result.Channels[ChCount].SpeciesName := 'N';
      Result.Channels[ChCount].RatePerS := Result.Rates.ReflectedNRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.NegIonRatePerS > 0.0) and
       (SameText(Result.Rates.NegIonSpecies, 'O-') or SameText(Result.Rates.NegIonSpecies, 'CN-')) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, Result.Rates.NegIonSpecies, skNegativeIon,
        Result.Rates.NegIonAtomicNumberZ, Result.Rates.NegIonMassAmu, -1);
      if SameText(Result.Rates.NegIonSpecies, 'O-') then
        StripIdx := FindOrAddSpecies(ASpecies, 'O', skCxNeutral, Z_O, MASS_O_AMU, 0)
      else
        StripIdx := FindOrAddSpecies(ASpecies, 'CN', skCxNeutral, Z_CN, MASS_CN_AMU, 0);
      ASpecies[SIdx].StrippedSpeciesIdx := StripIdx;

      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skNegativeIon;
      Result.Channels[ChCount].SpeciesName := Result.Rates.NegIonSpecies;
      Result.Channels[ChCount].RatePerS := Result.Rates.NegIonRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;

    if (Result.Rates.SecondaryNegIonRatePerS > 0.0) and
       (SameText(Result.Rates.SecondaryNegIonSpecies, 'O-') or
        SameText(Result.Rates.SecondaryNegIonSpecies, 'CN-')) then
    begin
      SIdx := FindOrAddSpecies(ASpecies, Result.Rates.SecondaryNegIonSpecies, skNegativeIon,
        Result.Rates.SecondaryNegIonAtomicNumberZ, Result.Rates.SecondaryNegIonMassAmu, -1);
      if SameText(Result.Rates.SecondaryNegIonSpecies, 'O-') then
        StripIdx := FindOrAddSpecies(ASpecies, 'O', skCxNeutral, Z_O, MASS_O_AMU, 0)
      else
        StripIdx := FindOrAddSpecies(ASpecies, 'CN', skCxNeutral, Z_CN, MASS_CN_AMU, 0);
      ASpecies[SIdx].StrippedSpeciesIdx := StripIdx;

      Result.Channels[ChCount].SpeciesIdx := SIdx;
      Result.Channels[ChCount].Kind := skNegativeIon;
      Result.Channels[ChCount].SpeciesName := Result.Rates.SecondaryNegIonSpecies;
      Result.Channels[ChCount].RatePerS := Result.Rates.SecondaryNegIonRatePerS;
      Result.Channels[ChCount].IsDepositingMetal := False;
      Result.Channels[ChCount].AtomVolAngstromMm2 := 0.0;
      Inc(ChCount);
    end;
  end;

  SetLength(Result.Channels, ChCount);
  TotalRate := 0.0;
  for I := 0 to ChCount - 1 do
    TotalRate := TotalRate + Result.Channels[I].RatePerS;
  Result.TotalRatePerS := TotalRate;

  if TotalRate > 0.0 then
  begin
    Acc := 0.0;
    for I := 0 to ChCount - 1 do
    begin
      Acc := Acc + Result.Channels[I].RatePerS / TotalRate;
      Result.Channels[I].CumProb := Acc;
    end;
    Result.Channels[ChCount - 1].CumProb := 1.0;
  end;
end;

function EffectiveVd(const AMat: TMaterialEntry; const ABerg: TBergState): Double;
var
  ThetaO, ThetaN, ThetaM: Double;
begin
  if ABerg.DischargeVoltageV > 0.0 then
    Exit(ABerg.DischargeVoltageV);
  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);
  Result := ThetaM * AMat.MetallicVoltageV +
    ThetaO * AMat.Oxide.DischargeVoltageV +
    ThetaN * AMat.Nitride.DischargeVoltageV;
  if Result <= 0.0 then
    Result := 500.0;
end;

function ResolveChannelSurfaceBinding(const AMat: TMaterialEntry; const ABerg: TBergState;
  const AName: string): Double;
var
  I: Integer;
  ThetaO, ThetaN, ThetaM, UsO, UsN: Double;
begin
  if AMat.IsCompoundTarget then
  begin
    for I := 0 to High(AMat.Components) do
    begin
      if SameText(AMat.Components[I].Symbol, AName) then
      begin
        if AMat.Components[I].SurfaceBindingEv > 0.0 then
          Exit(AMat.Components[I].SurfaceBindingEv)
        else
          Exit(Max(0.1, AMat.SurfaceBindingEv));
      end;
    end;
  end;

  if SameText(AName, 'O') then
  begin
    if AMat.Oxide.SurfaceBindingEv > 0.0 then
      Exit(AMat.Oxide.SurfaceBindingEv)
    else
      Exit(5.0);
  end;

  if SameText(AName, 'N') then
  begin
    if AMat.Nitride.SurfaceBindingEv > 0.0 then
      Exit(AMat.Nitride.SurfaceBindingEv)
    else
      Exit(5.0);
  end;

  ThetaO := EnsureRange(ABerg.ThetaTargetO, 0.0, 1.0);
  ThetaN := EnsureRange(ABerg.ThetaTargetN, 0.0, 1.0);
  ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);
  if AMat.Oxide.SurfaceBindingEv > 0.0 then
    UsO := AMat.Oxide.SurfaceBindingEv
  else
    UsO := AMat.SurfaceBindingEv;
  if AMat.Nitride.SurfaceBindingEv > 0.0 then
    UsN := AMat.Nitride.SurfaceBindingEv
  else
    UsN := AMat.SurfaceBindingEv;
  Result := ThetaM * AMat.SurfaceBindingEv + ThetaO * UsO + ThetaN * UsN;
  if Result <= 0.0 then
    Result := 5.0;
end;

procedure ComputeReflectedChannelParams(const AMat: TMaterialEntry;
  const ABerg: TBergState; Vd: Double; const ASpeciesName: string;
  out AMeanFrac, AEReflMax: Double);
var
  ProjZ, ProjMass, ProjE, RnTmp: Double;
begin
  if SameText(ASpeciesName, 'O') then
  begin
    ProjZ := Z_O;
    ProjMass := MASS_O_AMU;
    ProjE := 0.5 * Vd;
  end
  else if SameText(ASpeciesName, 'N') then
  begin
    ProjZ := Z_N;
    ProjMass := MASS_N_AMU;
    ProjE := 0.5 * Vd;
  end
  else
  begin
    ProjZ := Z_AR;
    ProjMass := MASS_AR_AMU;
    ProjE := Vd;
  end;

  ComputeSurfacePhaseReflection(AMat, ABerg, ProjZ, ProjMass, ProjE,
    RnTmp, AMeanFrac, AEReflMax);
end;

procedure ApplyRossnagelProfile(const AEnergyLossEvPerS: array of Double;
  AZRefMm, AGasTempK, ARarefactionAlpha: Double; const AGasSigmaV0: array of Double;
  var AGasTempSlices, AGasSigmaVBound: array of Double);
const
  KAPPA_GAS_W_MK = 0.018;
var
  I, Pass, G: Integer;
  DzM, PowerW, DeltaTLin, Ratio, MaxT: Double;
  RawT, TmpT: array[0..NUM_Z_SLICES - 1] of Double;
begin
  DzM := (AZRefMm / NUM_Z_SLICES) * 1.0e-3;
  if DzM <= 0.0 then
    DzM := 1.0e-3;

  for I := 0 to NUM_Z_SLICES - 1 do
  begin
    PowerW := Max(0.0, AEnergyLossEvPerS[I]) * E_CHARGE_C;
    DeltaTLin := PowerW / (4.0 * Pi * KAPPA_GAS_W_MK * DzM);
    Ratio := Max(1.0, 1.0 + 1.75 * ARarefactionAlpha * (DeltaTLin / AGasTempK));
    RawT[I] := EnsureRange(AGasTempK * Power(Ratio, 1.0 / 1.75), AGasTempK, 5000.0);
  end;

  for Pass := 1 to 2 do
  begin
    for I := 0 to NUM_Z_SLICES - 1 do
    begin
      if I = 0 then
        TmpT[I] := 0.75 * RawT[0] + 0.25 * RawT[1]
      else if I = NUM_Z_SLICES - 1 then
        TmpT[I] := 0.25 * RawT[NUM_Z_SLICES - 2] + 0.75 * RawT[NUM_Z_SLICES - 1]
      else
        TmpT[I] := 0.25 * RawT[I - 1] + 0.5 * RawT[I] + 0.25 * RawT[I + 1];
    end;
    for I := 0 to NUM_Z_SLICES - 1 do
      RawT[I] := TmpT[I];
  end;

  MaxT := AGasTempK;
  for I := 0 to NUM_Z_SLICES - 1 do
  begin
    AGasTempSlices[I] := Max(AGasTempK, RawT[I]);
    if AGasTempSlices[I] > MaxT then
      MaxT := AGasTempSlices[I];
  end;
  Ratio := Sqrt(MaxT / AGasTempK);
  for G := 0 to NUM_GAS - 1 do
    AGasSigmaVBound[G] := AGasSigmaV0[G] * Ratio;
end;

function BuildSelfCheckSiConfig: TTransportConfig;
var
  SiMat: TMaterialEntry;
  Src: TSourceConfig;
begin
  SiMat := Default(TMaterialEntry);
  SiMat.Symbol := 'Si';
  SiMat.AtomicNumberZ := 14;
  SiMat.MassAmu := 28.085;
  SiMat.DensityGcm3 := 2.33;
  SiMat.SurfaceBindingEv := 4.70;
  SiMat.MetallicYieldAt500eV := 0.50;
  SiMat.GammaSEE := 0.07;
  SiMat.MetallicVoltageV := 800.0;
  SiMat.Oxide.NegIonSpecies := 'none';
  SiMat.Nitride.NegIonSpecies := 'none';

  Result := Default(TTransportConfig);
  Result.Geometry.ChamberRadiusMm := 225.0;
  Result.Geometry.ChamberHeightMm := 350.0;
  Result.Geometry.WallAreaMm2 := 400000.0;
  Result.Geometry.ChimneyEnabled := True;
  Result.Geometry.ChimneyRadiusMm := 62.0;
  Result.Geometry.ChimneyHeightMm := 50.0;
  Result.Geometry.ShutterOpen := True;
  Result.Geometry.ShutterZMm := 55.0;
  Result.Geometry.SubstrateWidthXMm := 100.0;
  Result.Geometry.SubstrateWidthYMm := 100.0;
  Result.Geometry.HolderAreaMm2 := 10000.0;
  Result.Geometry.BladeEnabled := False;
  Result.Geometry.BladeGapZMm := 0.3;

  Src := Default(TSourceConfig);
  Src.Pose.Kind := pskMagnetron;
  Src.Pose.LiftZMm := 100.0;
  Src.Pose.TargetRadiusMm := 50.8;
  Src.Material := SiMat;
  Src.Racetrack := CreateGaussianRacetrack(50.8, 30.0, 7.0);
  Src.IonCurrentA := 0.65;
  Src.BergState.DischargeVoltageV := 800.0;
  Src.BergState.EffectiveMetalYield := 0.50;
  Src.NegIonYieldOverride := -1.0;

  Result.SourceMode := srmSequential;
  SetLength(Result.Sources, 1);
  Result.Sources[0] := Src;
  Result.SubstrateMotion := smStatic;
  Result.PressureArPa := MTorrToPa(2.0);
  Result.GasTempK := 300.0;
  Result.RarefactionAlpha := 0.0;
  Result.Potential := pmZBL;
  Result.ChiMinDeg := 1.0;
  Result.GridNx := 32;
  Result.GridNy := 32;
  Result.NumParticles := 500000;
  Result.DepositionTimeSec := 10.0;
  Result.IncludeResputtering := False;
  Result.StaticFilterMode := sfmOff;
  Result.Seed := 12345;
end;

function BuildSelfCheckReactiveConfig: TTransportConfig;
begin
  Result := BuildSelfCheckSiConfig;
  Result.Sources[0].Material.Oxide.Formula := 'SiO2';
  Result.Sources[0].Material.Oxide.MetalStoichX := 1.0;
  Result.Sources[0].Material.Oxide.ReactiveStoichY := 2.0;
  Result.Sources[0].Material.Oxide.DensityGcm3 := 2.20;
  Result.Sources[0].Material.Oxide.SurfaceBindingEv := 6.0;
  Result.Sources[0].Material.Oxide.SputterYieldAt500eV := 0.14;
  Result.Sources[0].Material.Oxide.GammaSEE := 0.22;
  Result.Sources[0].Material.Oxide.DischargeVoltageV := 385.0;
  Result.Sources[0].Material.Oxide.AlphaWall := 0.6;
  Result.Sources[0].Material.Oxide.NegIonSpecies := 'O-';
  Result.Sources[0].Material.Oxide.NegIonYield := 0.03;
  Result.Sources[0].BergState.ThetaTargetO := 0.7;
  Result.Sources[0].BergState.PartialPressureO2Pa := MTorrToPa(0.4);
  Result.Sources[0].BergState.DischargeVoltageV := 500.0;
  Result.Sources[0].BergState.EffectiveMetalYield := 0.15;
  Result.Sources[0].BergState.EffectiveOxideYield := 0.10;
  Result.Sources[0].BergState.EffectiveGammaSEE := 0.18;
  Result.PressureO2Pa := MTorrToPa(0.4);
  Result.RarefactionAlpha := 0.5;
  Result.IncludeResputtering := True;
  Result.NumParticles := 500000;
  Result.Seed := 22345;
end;

function BuildSelfCheckTiltedProbeConfig: TTransportConfig;
begin
  Result := BuildSelfCheckSiConfig;
  Result.Sources[0].Pose.CenterXMm := 25.0;
  Result.Sources[0].Pose.TiltThetaRad := DegToRad(15.0);
  Result.Sources[0].Pose.TiltPhiRad := DegToRad(180.0);
  Result.Geometry.BladeEnabled := True;
  Result.Geometry.BladeEdgeXMm := -5.0;
  Result.RecordBladePackets := True;
  SetLength(Result.MdProbes, 1);
  Result.MdProbes[0].Name := 'center';
  Result.MdProbes[0].XMm := 10.0;
  Result.MdProbes[0].YMm := 0.0;
  Result.MdProbes[0].RadiusMm := 15.0;
  Result.NumParticles := 500000;
  Result.Seed := 32345;
end;

{ TGpuTransportEvaluator }

class constructor TGpuTransportEvaluator.Create;
begin
  FLock := TCriticalSection.Create;
  FSelfCheckBound := 0.025;
  FSelfCheckEnergyBound := 0.030;
end;

class destructor TGpuTransportEvaluator.Destroy;
begin
  FShaderCode := nil;
  FLock.Free;
end;

class procedure TGpuTransportEvaluator.Check(HR: HRESULT; const AWhat: string);
begin
  if Failed(HR) then
    raise EGpuTransportError.CreateFmt('%s failed (HRESULT 0x%.8x)', [AWhat, Cardinal(HR)]);
end;

class function TGpuTransportEvaluator.CompileEntry(const AEntry: AnsiString; AStrict: Boolean): TBytes;
var
  Src: AnsiString;
  Code, Errors: ID3DBlob;
  HR: HRESULT;
  Flags1: UINT;
begin
  Src := AnsiString(HLSL);
  Flags1 := D3DCOMPILE_OPTIMIZATION_LEVEL3;
  if AStrict then
    Flags1 := Flags1 or D3DCOMPILE_IEEE_STRICTNESS;
  try
    HR := D3DCompile(PAnsiChar(Src), Length(Src), 'PVDCalc.GpuTransport.hlsl', nil, nil,
      PAnsiChar(AEntry), 'cs_5_0', Flags1, 0, Code, Errors);
  except
    on E: Exception do
      raise EGpuTransportError.Create('D3DCompile unavailable: ' + E.Message);
  end;
  if Failed(HR) then
  begin
    if Errors <> nil then
      raise EGpuTransportError.Create('Shader compilation failed: ' +
        string(PAnsiChar(Errors.GetBufferPointer)));
    Check(HR, 'D3DCompile');
  end;
  SetLength(Result, Code.GetBufferSize);
  Move(Code.GetBufferPointer^, Result[0], Length(Result));
end;

class procedure TGpuTransportEvaluator.CompileShader;
begin
  FLock.Enter;
  try
    if Length(FShaderCode) = 0 then
      FShaderCode := CompileEntry('TransportKernel', FStrict);
  finally
    FLock.Leave;
  end;
end;

class function TGpuTransportEvaluator.Available(out AAdapterName, AError: string): Boolean;
var
  G: TGpuTransportEvaluator;
begin
  FLock.Enter;
  try
    if (not FProbed) or ((not FProbeOK) and (GetTickCount64 - FProbeTick > 60000)) then
    begin
      FProbed := True;
      FProbeError := '';
      try
        try
          G := TGpuTransportEvaluator.Create;
          try
            FProbeName := G.AdapterName;
            FProbeOK := True;
          finally
            G.Free;
          end;
        except
          on E: Exception do
          begin
            FProbeOK := False;
            FProbeError := E.Message;
          end;
        end;
      finally
        FProbeTick := GetTickCount64;
      end;
    end;
    AAdapterName := FProbeName;
    AError := FProbeError;
    Result := FProbeOK;
  finally
    FLock.Leave;
  end;
end;

class procedure TGpuTransportEvaluator.ResetShaders;
begin
  FLock.Enter;
  try
    FShaderCode := nil;
    FStrict := False;
    FSelfChecked := False;
    FShaderMode := '';
    FSelfCheckError := 0.0;
    FSelfCheckEnergyError := 0.0;
    FSelfCheckFailMsg := '';
    FSelfCheckFailTick := 0;
    FProbed := False;
    FProbeOK := False;
    FProbeName := '';
    FProbeError := '';
    FProbeTick := 0;
  finally
    FLock.Leave;
  end;
end;

constructor TGpuTransportEvaluator.Create;
const
  SOFTWARE_ADAPTER = 2;
var
  Factory: IDXGIFactory1;
  Adapter, Best: IDXGIAdapter1;
  Desc: TDXGIAdapterDesc1;
  BestMem: NativeUInt;
  I: UINT;
  FL, OutFL: D3D_FEATURE_LEVEL;
  Err, EnergyErr, FirstErr, FirstEnergyErr: Double;
  Bad: Boolean;
begin
  inherited Create;
  try
    Check(CreateDXGIFactory1(IDXGIFactory1, Factory), 'CreateDXGIFactory1');
  except
    on E: EGpuTransportError do
      raise;
    on E: Exception do
      raise EGpuTransportError.Create('DirectX is not available: ' + E.Message);
  end;

  BestMem := 0;
  I := 0;
  while Factory.EnumAdapters1(I, Adapter) = S_OK do
  begin
    if Succeeded(Adapter.GetDesc1(Desc)) and ((Desc.Flags and SOFTWARE_ADAPTER) = 0) and
       ((Best = nil) or (Desc.DedicatedVideoMemory > BestMem)) then
    begin
      BestMem := Desc.DedicatedVideoMemory;
      Best := Adapter;
      FAdapterName := Trim(string(Desc.Description));
    end;
    Inc(I);
  end;
  if Best = nil then
    raise EGpuTransportError.Create('No hardware graphics adapter');

  FL := D3D_FEATURE_LEVEL_11_0;
  try
    Check(D3D11CreateDevice(Best, D3D_DRIVER_TYPE_UNKNOWN, 0,
      D3D11_CREATE_DEVICE_SINGLETHREADED, @FL, 1, D3D11_SDK_VERSION, FDev, OutFL, FCtx),
      'D3D11CreateDevice on ' + FAdapterName);
  except
    on E: EGpuTransportError do
      raise;
    on E: Exception do
      raise EGpuTransportError.Create('D3D11CreateDevice failed: ' + E.Message);
  end;

  FLock.Enter;
  try
    if (FSelfCheckFailMsg <> '') and (GetTickCount64 - FSelfCheckFailTick <= 60000) then
      raise EGpuTransportError.Create(FSelfCheckFailMsg);

    CompileShader;
    Check(FDev.CreateComputeShader(@FShaderCode[0], Length(FShaderCode), nil, FShader),
      'CreateComputeShader(TransportKernel)');

    if not FSelfChecked then
    begin
      SelfCheck(Err, EnergyErr);
      FirstErr := Err;
      FirstEnergyErr := EnergyErr;
      Bad := not ((not IsNan(Err)) and (not IsInfinite(Err)) and (Err >= 0.0) and (Err <= FSelfCheckBound) and
                  (not IsNan(EnergyErr)) and (not IsInfinite(EnergyErr)) and (EnergyErr >= 0.0) and (EnergyErr <= FSelfCheckEnergyBound));
      if FFailSelfChecks > 0 then
      begin
        Dec(FFailSelfChecks);
        Bad := True;
      end;

      if Bad and not FStrict then
      begin
        FStrict := True;
        FShaderCode := nil;
        FShader := nil;
        try
          CompileShader;
          Check(FDev.CreateComputeShader(@FShaderCode[0], Length(FShaderCode), nil, FShader),
            'CreateComputeShader(TransportKernel, IEEE strict)');
          SelfCheck(Err, EnergyErr);
        except
          FStrict := False;
          FShaderCode := nil;
          FShader := nil;
          raise;
        end;
        Bad := not ((not IsNan(Err)) and (not IsInfinite(Err)) and (Err >= 0.0) and (Err <= FSelfCheckBound) and
                    (not IsNan(EnergyErr)) and (not IsInfinite(EnergyErr)) and (EnergyErr >= 0.0) and (EnergyErr <= FSelfCheckEnergyBound));
        if FFailSelfChecks > 0 then
        begin
          Dec(FFailSelfChecks);
          Bad := True;
        end;
      end;

      if Bad then
      begin
        FShaderMode := '';
        FStrict := False;
        FShaderCode := nil;
        FSelfCheckFailMsg := Format(
          'GPU self-check failed: radial RMSE / energy diff %.4f/%.4f with precise and %.4f/%.4f with IEEE strictness',
          [FirstErr, FirstEnergyErr, Err, EnergyErr]);
        FSelfCheckFailTick := GetTickCount64;
      end
      else
      begin
        FSelfChecked := True;
        FSelfCheckFailMsg := '';
        FSelfCheckFailTick := 0;
        if FStrict then
          FShaderMode := 'ieee_strict'
        else
          FShaderMode := 'precise';
      end;
    end;
    if FShaderMode = '' then
      raise EGpuTransportError.Create(FSelfCheckFailMsg);
  finally
    FLock.Leave;
  end;
end;

destructor TGpuTransportEvaluator.Destroy;
begin
  if FCtx <> nil then
    FCtx.ClearState;
  FShader := nil;
  FCtx := nil;
  FDev := nil;
  inherited Destroy;
end;

function TGpuTransportEvaluator.CreateStructuredBuffer(AElemSize, ACount, ABind: UINT;
  AInit: Pointer): ID3D11Buffer;
var
  Desc: TD3D11_BUFFER_DESC;
  Data: D3D11_SUBRESOURCE_DATA;
  PData: PD3D11_SUBRESOURCE_DATA;
  SafeCount: UINT;
begin
  SafeCount := ACount;
  if SafeCount = 0 then
    SafeCount := 1;
  FillChar(Desc, SizeOf(Desc), 0);
  Desc.ByteWidth := AElemSize * SafeCount;
  Desc.Usage := D3D11_USAGE_DEFAULT;
  Desc.BindFlags := ABind;
  Desc.MiscFlags := UINT(D3D11_RESOURCE_MISC_BUFFER_STRUCTURED);
  Desc.StructureByteStride := AElemSize;
  PData := nil;
  if (AInit <> nil) and (ACount > 0) then
  begin
    FillChar(Data, SizeOf(Data), 0);
    Data.pSysMem := AInit;
    PData := @Data;
  end;
  Check(FDev.CreateBuffer(Desc, PData, Result), 'CreateBuffer');
end;

function TGpuTransportEvaluator.CreateStagingBuffer(AByteSize: UINT; AStructStride: UINT): ID3D11Buffer;
var
  Desc: TD3D11_BUFFER_DESC;
begin
  if AByteSize = 0 then
    AByteSize := AStructStride;
  FillChar(Desc, SizeOf(Desc), 0);
  Desc.ByteWidth := AByteSize;
  Desc.Usage := D3D11_USAGE_STAGING;
  Desc.CPUAccessFlags := D3D11_CPU_ACCESS_READ;
  Desc.MiscFlags := UINT(D3D11_RESOURCE_MISC_BUFFER_STRUCTURED);
  Desc.StructureByteStride := AStructStride;
  Check(FDev.CreateBuffer(Desc, nil, Result), 'CreateBuffer(staging)');
end;

procedure TGpuTransportEvaluator.SelfCheck(out AThicknessRmse, AEnergyRelDiff: Double);
const
  NUM_RINGS = 8;

  procedure EvalOneCase(const ACfgGpu: TTransportConfig; ACpuParticles: Int64;
    out ACaseRmse, ACaseEnergyDiff: Double);
  var
    CfgCpu: TTransportConfig;
    ResCpu, ResGpu: TTransportResult;
    Ix, Iy, B, S, CellIdx: Integer;
    Dx, Dy, Xc, Yc, R2, RMax2, FracR2: Double;
    RingGpu, RingCpu: array[0..NUM_RINGS - 1] of Double;
    RingCnt: array[0..NUM_RINGS - 1] of Integer;
    MaxRef, SumSq, Diff, FCellGpu, FCellCpu, SumEGpu, SumECpu, SumFGpu, SumFCpu, MeanEGpu, MeanECpu: Double;
    SpSumGpu, SpSumCpu, SpDiff: Double;
  begin
    CfgCpu := ACfgGpu;
    CfgCpu.NumParticles := ACpuParticles;
    ResCpu := RunTransportMC(CfgCpu);
    ResGpu := RunTransport(ACfgGpu);

    for B := 0 to NUM_RINGS - 1 do
    begin
      RingGpu[B] := 0.0;
      RingCpu[B] := 0.0;
      RingCnt[B] := 0;
    end;

    Dx := ACfgGpu.Geometry.SubstrateWidthXMm / ACfgGpu.GridNx;
    Dy := ACfgGpu.Geometry.SubstrateWidthYMm / ACfgGpu.GridNy;
    RMax2 := Sqr(0.5 * Min(ACfgGpu.Geometry.SubstrateWidthXMm, ACfgGpu.Geometry.SubstrateWidthYMm));
    SumEGpu := 0.0;
    SumECpu := 0.0;
    SumFGpu := 0.0;
    SumFCpu := 0.0;

    for Iy := 0 to ACfgGpu.GridNy - 1 do
    begin
      Yc := -0.5 * ACfgGpu.Geometry.SubstrateWidthYMm + (Iy + 0.5) * Dy;
      for Ix := 0 to ACfgGpu.GridNx - 1 do
      begin
        Xc := -0.5 * ACfgGpu.Geometry.SubstrateWidthXMm + (Ix + 0.5) * Dx;
        CellIdx := Iy * ACfgGpu.GridNx + Ix;
        R2 := Xc * Xc + Yc * Yc;
        if R2 < RMax2 then
        begin
          FracR2 := R2 / RMax2;
          B := EnsureRange(Floor(FracR2 * NUM_RINGS), 0, NUM_RINGS - 1);
          RingGpu[B] := RingGpu[B] + ResGpu.ThicknessAngstrom[CellIdx];
          RingCpu[B] := RingCpu[B] + ResCpu.ThicknessAngstrom[CellIdx];
          Inc(RingCnt[B]);
        end;

        FCellGpu := 0.0;
        for S := 0 to High(ResGpu.FluxBySpecies) do
          FCellGpu := FCellGpu + ResGpu.FluxBySpecies[S][CellIdx];
        SumFGpu := SumFGpu + FCellGpu;
        SumEGpu := SumEGpu + FCellGpu * ResGpu.MeanEnergyEv[CellIdx];

        FCellCpu := 0.0;
        for S := 0 to High(ResCpu.FluxBySpecies) do
          FCellCpu := FCellCpu + ResCpu.FluxBySpecies[S][CellIdx];
        SumFCpu := SumFCpu + FCellCpu;
        SumECpu := SumECpu + FCellCpu * ResCpu.MeanEnergyEv[CellIdx];
      end;
    end;

    MaxRef := 0.0;
    for B := 0 to NUM_RINGS - 1 do
    begin
      if RingCnt[B] > 0 then
      begin
        RingGpu[B] := RingGpu[B] / RingCnt[B];
        RingCpu[B] := RingCpu[B] / RingCnt[B];
        if Abs(RingCpu[B]) > MaxRef then
          MaxRef := Abs(RingCpu[B]);
      end;
    end;

    if MaxRef <= 0.0 then
      ACaseRmse := 1.0
    else
    begin
      SumSq := 0.0;
      for B := 0 to NUM_RINGS - 1 do
      begin
        Diff := RingGpu[B] - RingCpu[B];
        SumSq := SumSq + Diff * Diff;
      end;
      ACaseRmse := Sqrt(SumSq / NUM_RINGS) / MaxRef;
    end;

    if (SumFGpu > 0.0) and (SumFCpu > 0.0) then
    begin
      MeanEGpu := SumEGpu / SumFGpu;
      MeanECpu := SumECpu / SumFCpu;
      ACaseEnergyDiff := Abs(MeanEGpu - MeanECpu) / Max(1.0e-12, MeanECpu);
    end
    else
      ACaseEnergyDiff := 1.0;

    if (Length(ResGpu.FluxBySpecies) = Length(ResCpu.FluxBySpecies)) and (SumFCpu > 0.0) then
    begin
      for S := 0 to High(ResCpu.FluxBySpecies) do
      begin
        SpSumGpu := 0.0;
        SpSumCpu := 0.0;
        for CellIdx := 0 to High(ResCpu.FluxBySpecies[S]) do
        begin
          SpSumGpu := SpSumGpu + ResGpu.FluxBySpecies[S][CellIdx];
          SpSumCpu := SpSumCpu + ResCpu.FluxBySpecies[S][CellIdx];
        end;
        if SpSumCpu > 0.05 * SumFCpu then
        begin
          SpDiff := Abs(SpSumGpu - SpSumCpu) / SpSumCpu;
          if SpDiff > ACaseRmse then
            ACaseRmse := SpDiff;
        end;
      end;
    end;
  end;
var
  Rmse1, En1, Rmse2, En2, Rmse3, En3: Double;
begin
  FInSelfCheck := True;
  try
    EvalOneCase(BuildSelfCheckSiConfig, 600000, Rmse1, En1);
    EvalOneCase(BuildSelfCheckReactiveConfig, 600000, Rmse2, En2);
    EvalOneCase(BuildSelfCheckTiltedProbeConfig, 600000, Rmse3, En3);

    AThicknessRmse := Max(Rmse1, Max(Rmse2, Rmse3));
    AEnergyRelDiff := Max(En1, Max(En2, En3));
    FSelfCheckError := AThicknessRmse;
    FSelfCheckEnergyError := AEnergyRelDiff;
  finally
    FInSelfCheck := False;
  end;
end;

function TGpuTransportEvaluator.RunTransport(const AConfig: TTransportConfig): TTransportResult;
const
  ANGSTROM2_TO_MM2 = 1.0e-14;
var
  Stopwatch: TStopwatch;
  GridNx, GridNy, NumCells, NumSpecies, NumLutGroups, NumGasSlots: Integer;
  GasTempK, ChiMinDeg, DepTimeSec: Double;
  PAr, PO2, PN2, TotalGasP: Double;
  HasGas: Boolean;
  AllSpecies: TArray<TSpeciesInfo>;
  AllPrepared: TArray<TPreparedSource>;
  LutGroups: TArray<TLutGroup>;
  GasMix: TMultiGasMixture;
  GasActive: array[0..NUM_GAS - 1] of Boolean;
  GasNMax, GasSigmaV0, GasSigmaVBound: array[0..NUM_GAS - 1] of Double;
  TotalNMax: Double;
  CellAreaMm2, InvCellArea, HalfWx, HalfWy, InvDx, InvDy, BladeMarginX, BladeMarginY: Double;
  GasFluxO2Mm2, GasFluxN2Mm2: Double;
  SumFluxAll, SumEnergyFlux, SumPolarFlux, SumMomentumFlux: TArray<Double>;
  AccDepFlux, AccThetaOWeighted, AccThetaNWeighted: TArray<Double>;

  SpeciesRecs: TArray<TGpuSpeciesRec>;
  LutMetaRecs: TArray<TGpuLutMetaRec>;
  BMaxFlat, GridChiFlat: TArray<Single>;
  SpeciesBuf, LutMetaBuf, BMaxBuf, GridChiBuf, GasSlicesBuf, CBBuf: ID3D11Buffer;
  SpeciesSRV, LutMetaSRV, BMaxSRV, GridChiSRV, GasSlicesSRV: ID3D11ShaderResourceView;

  I, J, K, G, S, BatchIdx, NumBatches, BatchStart, BatchEnd, NumBatchSrc: Integer;
  BatchSources: TArray<TPreparedSource>;
  MaxLiftZ, WeightedZ, WeightedM, WeightedUs, TotalRateAll, MaxBatchRate: Double;
  EstBatchHits, HitsPerCell, StaticTargetHits: Double;
  BatchPoses: TArray<TSourcePose>;
  BatchAxisymmetric, UseAzimuthal: Boolean;
  FilmZRef: Integer;
  FilmMassRef, FilmUsRef, TopZMm: Double;
  GasTempSlices: array[0..NUM_Z_SLICES - 1] of Double;
  GasTempSlicesF: array[0..NUM_Z_SLICES - 1] of Single;

  SourceRecs: TArray<TGpuSourceRec>;
  ChannelRecs: TArray<TGpuChannelRec>;
  RacetrackRecs: TArray<TGpuRacetrackRec>;
  ChTotal, RtTotal, ChCursor, RtCursor, NCh, NRt: Integer;
  Vd, ThetaO, ThetaN, ThetaM, CosT, SinT, CosP, SinP: Double;
  UsEv, Emax, Alpha, MeanFrac, EReflMax, MeanX, Beta: Double;
  SourcesBuf, ChannelsBuf, RacetrackBuf, AllChimneysBuf, ShutterTrajBuf, HolderTrajBuf: ID3D11Buffer;
  SourcesSRV, ChannelsSRV, RacetrackSRV, AllChimneysSRV, ShutterTrajSRV, HolderTrajSRV: ID3D11ShaderResourceView;
  ChimneyRecs: TArray<TGpuChimneyRec>;
  ShutterTrajRecs, HolderTrajRecs: TArray<TGpuAngleKeyRec>;
  ChimEn: Boolean;
  ChimR, ChimH, ChimBotZ, ChimTopZ, ZLiftCand: Double;
  NumActiveChimneys, ShutterTrajCnt, HolderTrajCnt: Integer;

  GridStride, EnergyLossSlotBase, GridAccumWordCount, CollisionSlot, PacketCounterSlot, SubstrateHitSlot, TruncatedSlot: Integer;
  NumCells64, GridStride64, CollisionSlot64, PacketCounterSlot64, SubstrateHitSlot64, TruncatedSlot64: Int64;
  EnergyLossSlotBase64, GridAccumWordCount64, GridAccumBytes64: Int64;
  RarefPass: Integer;
  AngleBaseDeg, AvgHitsPerCell, EffHitsPerCell, LastStaticTargetHits: Double;
  LastUseAzimuthal: Boolean;
  TotalLaunchedParticles, BatchSubstrateHits: Int64;
  GainU64: UInt64;
  NumProbes, P, ProbeAccumWordCount: Integer;
  ProbeAccumWordCount64, ProbeAccumBytes64, PairBase64, PairWordBase: Int64;
  ProbeAreaMm2, ProbeFluxVal: Double;
  ProbeRecs: TArray<TGpuProbeRec>;
  ZeroProbeAccum: TArray<UInt32>;
  ProbeHostArr: TArray<UInt32>;
  TotalProbeFlux, TotalProbeE, TotalProbePol: TArray<TArray<Double>>;
  TotalProbeCounts: TArray<TArray<TArray<Double>>>;
  ProbesBuf, ProbeAccumBuf, ProbeAccumStage: ID3D11Buffer;
  ProbesSRV: ID3D11ShaderResourceView;
  ProbeAccumUAV: ID3D11UnorderedAccessView;
  Pass1Particles, ChunkSize: Int64;
  EnergyLossScale: Double;
  EnergyLossSlices: array[0..NUM_Z_SLICES - 1] of Double;
  ZeroAccum: TArray<UInt32>;
  GridAccumBuf, GridAccumStage, BladePacketsBuf, BladePacketsStage: ID3D11Buffer;
  GridAccumUAV, BladePacketsUAV: ID3D11UnorderedAccessView;
  MasksBuf, MaskSdfBuf, MaskPacketsBuf, MaskPacketsStage: ID3D11Buffer;
  MasksSRV, MaskSdfSRV: ID3D11ShaderResourceView;
  MaskPacketsUAV: ID3D11UnorderedAccessView;
  MaskMetaRecs: TArray<TGpuMaskMetaRec>;
  MaskSdfFlat: TArray<Single>;
  MaskPktHost: TArray<TGpuMaskPacketRec>;
  NumMasksCompiled, MaskCounterBaseWord, MaxMaskPacketsPerSrc, TotalMaskPacketsCap: Integer;
  SdfCursor, MaskFlags, MaskSrcCnt, MaskRecCnt, MaskHitTot, MaskOvTot, MaskOutOffset: Integer;
  MaskWeightScale, NonMetalVolMm2, MaskRescale: Double;
  MaskPktOut: TMaskHitPacket;

  ParamsCB: TParamsCB;
  CBDesc: TD3D11_BUFFER_DESC;
  SRVs: array[0..13] of ID3D11ShaderResourceView;
  UAVs: array[0..3] of ID3D11UnorderedAccessView;
  NoCI: ID3D11ClassInstance;
  MaxBladePackets: Int64;
  SeedBatch: UInt64;
  Mapped: D3D11_MAPPED_SUBRESOURCE;
  AccumHost: TArray<UInt32>;
  PktHost: TArray<TGpuBladePacketRec>;
  Box: D3D11_BOX;

  RawU64: UInt64;
  BatchScale: Double;
  BatchFluxBySpecies, BatchSourceMetalFlux: TArray<TArray<Double>>;
  BatchResputter, BatchSumFlux, BatchSumEnergy, BatchSumPolar, BatchSumMomentum: TArray<Double>;
  SlotBase, SumSlotBase: Integer;
  BatchMetalTot, BatchCompMetalFrac, DemandO, DemandN, AlphaO, AlphaN, GrossMetal: Double;
  BatchOFlux, BatchNFlux, SupplyO, SupplyN, RatioO, RatioN, ScaleNet, NetBatchMetal: Double;
  BatchRawResput, BatchResput, VmEff, AtomVolEff, DeltaH, GrossDeltaH, LayerDeltaH: Double;
  ExcessFilmThick, PriorFilm, ErodedPrior, RemSubFrac, RefE, YieldFilm, YieldSub, YieldRatio, SubEtchThick, TotalNegDelta: Double;
  CellHasFactor: TArray<Boolean>;
  CellThetaM, CellThetaO, CellThetaN, CellScaleNet: TArray<Double>;
  SpecVmM, SpecVmO, SpecVmN: TArray<Double>;
  SumFactorWeight, SumThetaM, SumThetaO, SumThetaN, SumScaleNet: Double;
  MeanThetaM, MeanThetaO, MeanThetaN, MeanScaleNet: Double;
  LocThetaM, LocThetaO, LocThetaN, LocScaleNet, PacketFactor: Double;
  Ix, Iy, CellIdx, SpIdx, RawPktCount, PrevLen: Integer;
  GapZ, VzAbs, DtGap, XSub, YSub: Double;
  GpuPkt: TGpuBladePacketRec;
  CpuPkt: TBladePlanePacket;
  BatchStartPct, BatchEndPct, Pass1EndPct, Pass2StartPct: Integer;
  BatchLabel: string;
  Cancelled: Boolean;

  procedure DispatchSources(AParticleCount: Int64; AStartPct, AEndPct: Integer;
    const AStage: string);
  var
    SrcI, LastPct, Pct: Integer;
    POff, PCnt, TotalWork, DoneWork: Int64;
  begin
    FCtx.CSSetShader(FShader, NoCI, 0);
    FCtx.CSSetConstantBuffers(0, 1, CBBuf);
    FCtx.CSSetShaderResources(0, Length(SRVs), SRVs[0]);
    FCtx.CSSetUnorderedAccessViews(0, Length(UAVs), UAVs[0], nil);

    TotalWork := Int64(NumBatchSrc) * AParticleCount;
    DoneWork := 0;
    LastPct := AStartPct;
    if Assigned(AConfig.OnProgress) then
      AConfig.OnProgress(LastPct, AStage);

    for SrcI := 0 to NumBatchSrc - 1 do
    begin
      if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
        Exit;
      if (Length(BatchSources[SrcI].Channels) = 0) or (BatchSources[SrcI].TotalRatePerS <= 0.0) then
      begin
        Inc(DoneWork, AParticleCount);
        Continue;
      end;
      ParamsCB.SrcIdx := UINT(SrcI);
      ParamsCB.GlobalSrcIdx := UINT(BatchStart + SrcI);
      ParamsCB.MaskPacketBaseOffset := UINT(SrcI * MaxMaskPacketsPerSrc);
      POff := 0;
      while POff < AParticleCount do
      begin
        if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
          Exit;
        PCnt := AParticleCount - POff;
        if PCnt > ChunkSize then
          PCnt := ChunkSize;
        ParamsCB.PartOffset := UINT(POff);
        ParamsCB.PartCount := UINT(PCnt);
        FCtx.UpdateSubresource(CBBuf, 0, nil, @ParamsCB, 0, 0);
        FCtx.Dispatch(UINT((PCnt + THREADS_X - 1) div THREADS_X), 1, 1);
        FCtx.Flush;
        Inc(POff, PCnt);
        Inc(DoneWork, PCnt);
        if Assigned(AConfig.OnProgress) and (TotalWork > 0) then
        begin
          Pct := AStartPct + Round(EnsureRange(DoneWork / TotalWork, 0.0, 1.0) * (AEndPct - AStartPct));
          if Pct > LastPct then
          begin
            LastPct := Pct;
            AConfig.OnProgress(Pct, AStage);
          end;
        end;
      end;
    end;
    if Assigned(AConfig.OnProgress) and (AEndPct > LastPct) and
       ((AConfig.CancelFlag = nil) or (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) = 0)) then
      AConfig.OnProgress(AEndPct, AStage);
  end;
begin
  Stopwatch := TStopwatch.StartNew;
  Result := Default(TTransportResult);
  Cancelled := False;
  TotalLaunchedParticles := 0;
  LastUseAzimuthal := False;
  LastStaticTargetHits := 0.0;

  if AConfig.Geometry.BladeEnabled and (AConfig.SubstrateMotion = smRotate) then
    raise EArgumentException.Create('Moving blade and substrate rotation are mutually interlocked');
  if AConfig.Geometry.BladeEnabled and AConfig.Geometry.CarouselEnabled then
    raise EArgumentException.Create('Linear blade and carousel holder are mutually interlocked');
  if Length(AConfig.Sources) = 0 then
    raise EArgumentException.Create('At least one source configuration is required');
  if AConfig.DepositionTimeSec < 0.0 then
    raise EArgumentOutOfRangeException.Create('DepositionTimeSec must be non-negative');
  if AConfig.Geometry.BladeEnabled and AConfig.UseTimeSlicedBlade then
    raise EGpuTransportError.Create('GPU transport does not support UseTimeSlicedBlade');
  if AConfig.NumParticles > Int64(High(UINT)) then
    raise EGpuTransportError.CreateFmt('GPU transport particle count %d exceeds 32-bit UINT dispatch limit',
      [AConfig.NumParticles]);

  if (FFailAfter > 0) and (not FInSelfCheck) then
  begin
    if TInterlocked.Decrement(FFailAfter) = 0 then
      raise EGpuTransportError.Create('injected GPU failure (TGpuTransportEvaluator.FailAfter)');
  end;

  GridNx := AConfig.GridNx;
  if GridNx <= 0 then
    GridNx := 64;
  GridNy := AConfig.GridNy;
  if GridNy <= 0 then
    GridNy := 64;
  NumCells64 := Int64(GridNx) * Int64(GridNy);
  if (NumCells64 <= 0) or (NumCells64 > High(Integer)) then
    raise EGpuTransportError.Create('GPU grid cell count exceeds integer range');
  NumCells := Integer(NumCells64);

  CellAreaMm2 := (AConfig.Geometry.SubstrateWidthXMm / GridNx) *
    (AConfig.Geometry.SubstrateWidthYMm / GridNy);
  if CellAreaMm2 <= 0.0 then
    raise EArgumentOutOfRangeException.Create('Substrate dimensions must be positive');
  InvCellArea := 1.0 / CellAreaMm2;
  HalfWx := 0.5 * AConfig.Geometry.SubstrateWidthXMm;
  HalfWy := 0.5 * AConfig.Geometry.SubstrateWidthYMm;
  InvDx := GridNx / AConfig.Geometry.SubstrateWidthXMm;
  InvDy := GridNy / AConfig.Geometry.SubstrateWidthYMm;
  BladeMarginX := HalfWx + Max(10.0, 50.0 * Max(0.0, AConfig.Geometry.BladeGapZMm));
  BladeMarginY := HalfWy + Max(10.0, 50.0 * Max(0.0, AConfig.Geometry.BladeGapZMm));

  GasTempK := AConfig.GasTempK;
  if GasTempK <= 0.0 then
    GasTempK := 300.0;
  ChiMinDeg := AConfig.ChiMinDeg;
  if ChiMinDeg <= 0.0 then
    ChiMinDeg := 1.0;
  DepTimeSec := AConfig.DepositionTimeSec;

  PAr := Max(0.0, AConfig.PressureArPa);
  PO2 := Max(0.0, AConfig.PressureO2Pa);
  PN2 := Max(0.0, AConfig.PressureN2Pa);
  TotalGasP := PAr + PO2 + PN2;
  HasGas := TotalGasP > 0.0;

  SetLength(AllSpecies, 0);
  SetLength(AllPrepared, Length(AConfig.Sources));
  for I := 0 to High(AConfig.Sources) do
    AllPrepared[I] := PrepareSource(AConfig.Sources[I], AConfig, AllSpecies);

  NumSpecies := Length(AllSpecies);
  SetLength(LutGroups, 0);
  GasMix := CreateMultiGasMixture(PAr, PO2, PN2, GasTempK);
  TotalNMax := 0.0;
  for G := 0 to NUM_GAS - 1 do
  begin
    GasNMax[G] := GasMix.PartialDensityMm3[G];
    GasActive[G] := GasNMax[G] > 0.0;
    GasSigmaV0[G] := Sqrt((KB_SI * GasTempK) / (GasMix.GasMassAmu[G] * AMU_KG)) * 1.0e-3;
    TotalNMax := TotalNMax + GasNMax[G];
  end;

  if HasGas then
  begin
    for S := 0 to NumSpecies - 1 do
      AllSpecies[S].LutGroupIdx := FindOrAddLutGroup(LutGroups,
        AllSpecies[S].AtomicNumberZ, AllSpecies[S].MassAmu);

    for I := 0 to High(LutGroups) do
      for G := 0 to NUM_GAS - 1 do
        if GasActive[G] then
        begin
          LutGroups[I].Luts[G] := BuildScatteringLUT(
            LutGroups[I].AtomicNumberZ, LutGroups[I].MassAmu,
            GasMix.GasZ[G], GasMix.GasMassAmu[G],
            AConfig.Potential, ChiMinDeg);
          LutGroups[I].MuAmu[G] := (LutGroups[I].MassAmu * GasMix.GasMassAmu[G]) /
            (LutGroups[I].MassAmu + GasMix.GasMassAmu[G]);
          LutGroups[I].SigmaMaxMm2[G] := LutGroups[I].Luts[G].SigmaTotAtEnergyMm2(0.005);
        end;
  end;

  Result.GridNx := GridNx;
  Result.GridNy := GridNy;
  SetLength(Result.SpeciesNames, NumSpecies);
  SetLength(Result.SpeciesKinds, NumSpecies);
  SetLength(Result.SpeciesMassesAmu, NumSpecies);
  SetLength(Result.SpeciesChargeSigns, NumSpecies);
  SetLength(Result.FluxBySpecies, NumSpecies);
  for S := 0 to NumSpecies - 1 do
  begin
    Result.SpeciesNames[S] := AllSpecies[S].Name;
    Result.SpeciesKinds[S] := AllSpecies[S].Kind;
    Result.SpeciesMassesAmu[S] := AllSpecies[S].MassAmu;
    Result.SpeciesChargeSigns[S] := AllSpecies[S].ChargeSign;
    SetLength(Result.FluxBySpecies[S], NumCells);
  end;

  SetLength(Result.ThicknessAngstrom, NumCells);
  SetLength(Result.SourceNames, Length(AConfig.Sources));
  SetLength(Result.SourceThicknessAngstrom, Length(AConfig.Sources));
  for I := 0 to High(AConfig.Sources) do
  begin
    Result.SourceNames[I] := AConfig.Sources[I].Material.Symbol;
    SetLength(Result.SourceThicknessAngstrom[I], NumCells);
  end;
  SetLength(Result.MeanEnergyEv, NumCells);
  SetLength(Result.MeanPolarRad, NumCells);
  SetLength(Result.DepEnergyPerAtomEv, NumCells);
  SetLength(Result.PeeningMomentumPStar, NumCells);
  SetLength(Result.SubstrateThetaO, NumCells);
  SetLength(Result.SubstrateThetaN, NumCells);
  SetLength(Result.GasTempProfileK, NUM_Z_SLICES);
  for I := 0 to NUM_Z_SLICES - 1 do
    Result.GasTempProfileK[I] := GasTempK;

  if AConfig.NumParticles <= 0 then
  begin
    if Assigned(AConfig.OnProgress) then
      AConfig.OnProgress(100, 'GPU transport complete');
    Stopwatch.Stop;
    Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
    Exit;
  end;

  SetLength(SumFluxAll, NumCells);
  SetLength(SumEnergyFlux, NumCells);
  SetLength(SumPolarFlux, NumCells);
  SetLength(SumMomentumFlux, NumCells);
  SetLength(AccDepFlux, NumCells);
  SetLength(AccThetaOWeighted, NumCells);
  SetLength(AccThetaNWeighted, NumCells);

  if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
  begin
    SetLength(CellHasFactor, NumCells);
    SetLength(CellThetaM, NumCells);
    SetLength(CellThetaO, NumCells);
    SetLength(CellThetaN, NumCells);
    SetLength(CellScaleNet, NumCells);
    SetLength(SpecVmM, NumSpecies);
    SetLength(SpecVmO, NumSpecies);
    SetLength(SpecVmN, NumSpecies);
  end;

  if PO2 > 0.0 then
    GasFluxO2Mm2 := (PO2 / Sqrt(2.0 * Pi * MASS_O2_AMU * AMU_KG * KB_SI * GasTempK)) * 1.0e-6
  else
    GasFluxO2Mm2 := 0.0;

  if PN2 > 0.0 then
    GasFluxN2Mm2 := (PN2 / Sqrt(2.0 * Pi * MASS_N2_AMU * AMU_KG * KB_SI * GasTempK)) * 1.0e-6
  else
    GasFluxN2Mm2 := 0.0;

  SetLength(SpeciesRecs, NumSpecies);
  for S := 0 to NumSpecies - 1 do
  begin
    SpeciesRecs[S].AtomicNumberZ := UINT(Max(0, AllSpecies[S].AtomicNumberZ));
    SpeciesRecs[S].StripKind := AllSpecies[S].StripKind;
    SpeciesRecs[S].StrippedSpeciesIdx := AllSpecies[S].StrippedSpeciesIdx;
    SpeciesRecs[S].LutGroupIdx := AllSpecies[S].LutGroupIdx;
    SpeciesRecs[S].MassAmu := Single(AllSpecies[S].MassAmu);
    SpeciesRecs[S].Pad := 0.0;
  end;
  SpeciesBuf := CreateStructuredBuffer(SizeOf(TGpuSpeciesRec), Length(SpeciesRecs),
    D3D11_BIND_SHADER_RESOURCE, Pointer(SpeciesRecs));
  Check(FDev.CreateShaderResourceView(SpeciesBuf, nil, SpeciesSRV), 'SRV(species)');

  NumLutGroups := Length(LutGroups);
  if NumLutGroups > 0 then
  begin
    NumGasSlots := NumLutGroups * NUM_GAS;
    SetLength(LutMetaRecs, NumLutGroups);
    SetLength(BMaxFlat, NumGasSlots * ZBL_LUT_ENERGY_BINS);
    SetLength(GridChiFlat, NumGasSlots * ZBL_LUT_ENERGY_BINS * ZBL_LUT_B_BINS);
    for I := 0 to NumLutGroups - 1 do
    begin
      for G := 0 to NUM_GAS - 1 do
      begin
        LutMetaRecs[I].MuAmu[G] := Single(LutGroups[I].MuAmu[G]);
        LutMetaRecs[I].SigmaMaxA2[G] := Single(LutGroups[I].SigmaMaxMm2[G] / ANGSTROM2_TO_MM2);
        if GasActive[G] then
        begin
          K := (I * NUM_GAS + G) * ZBL_LUT_ENERGY_BINS;
          for J := 0 to ZBL_LUT_ENERGY_BINS - 1 do
            BMaxFlat[K + J] := Single(LutGroups[I].Luts[G].BMaxAngstrom[J]);
          K := (I * NUM_GAS + G) * ZBL_LUT_ENERGY_BINS * ZBL_LUT_B_BINS;
          for J := 0 to ZBL_LUT_ENERGY_BINS * ZBL_LUT_B_BINS - 1 do
            GridChiFlat[K + J] := Single(LutGroups[I].Luts[G].GridChi[J]);
        end;
      end;
    end;
    LutMetaBuf := CreateStructuredBuffer(SizeOf(TGpuLutMetaRec), NumLutGroups,
      D3D11_BIND_SHADER_RESOURCE, @LutMetaRecs[0]);
    BMaxBuf := CreateStructuredBuffer(SizeOf(Single), Length(BMaxFlat),
      D3D11_BIND_SHADER_RESOURCE, @BMaxFlat[0]);
    GridChiBuf := CreateStructuredBuffer(SizeOf(Single), Length(GridChiFlat),
      D3D11_BIND_SHADER_RESOURCE, @GridChiFlat[0]);
  end
  else
  begin
    SetLength(LutMetaRecs, 1);
    SetLength(BMaxFlat, 1);
    SetLength(GridChiFlat, 1);
    LutMetaBuf := CreateStructuredBuffer(SizeOf(TGpuLutMetaRec), 0,
      D3D11_BIND_SHADER_RESOURCE, nil);
    BMaxBuf := CreateStructuredBuffer(SizeOf(Single), 0,
      D3D11_BIND_SHADER_RESOURCE, nil);
    GridChiBuf := CreateStructuredBuffer(SizeOf(Single), 0,
      D3D11_BIND_SHADER_RESOURCE, nil);
  end;
  Check(FDev.CreateShaderResourceView(LutMetaBuf, nil, LutMetaSRV), 'SRV(lutmeta)');
  Check(FDev.CreateShaderResourceView(BMaxBuf, nil, BMaxSRV), 'SRV(bmax)');
  Check(FDev.CreateShaderResourceView(GridChiBuf, nil, GridChiSRV), 'SRV(gridchi)');

  GasSlicesBuf := CreateStructuredBuffer(SizeOf(Single), NUM_Z_SLICES,
    D3D11_BIND_SHADER_RESOURCE, nil);
  Check(FDev.CreateShaderResourceView(GasSlicesBuf, nil, GasSlicesSRV), 'SRV(gasslices)');

  FillChar(CBDesc, SizeOf(CBDesc), 0);
  CBDesc.ByteWidth := SizeOf(TParamsCB);
  CBDesc.Usage := D3D11_USAGE_DEFAULT;
  CBDesc.BindFlags := D3D11_BIND_CONSTANT_BUFFER;
  Check(FDev.CreateBuffer(CBDesc, nil, CBBuf), 'CreateBuffer(cbuffer)');

  NumProbes := Length(AConfig.MdProbes);
  SetLength(ProbeRecs, Max(1, NumProbes));
  if NumProbes = 0 then
    ProbeRecs[0] := Default(TGpuProbeRec)
  else
    for P := 0 to NumProbes - 1 do
    begin
      ProbeRecs[P].XMm := Single(AConfig.MdProbes[P].XMm);
      ProbeRecs[P].YMm := Single(AConfig.MdProbes[P].YMm);
      ProbeRecs[P].RadiusSqMm := Single(Sqr(Max(0.0, AConfig.MdProbes[P].RadiusMm)));
      ProbeRecs[P].Pad := 0.0;
    end;
  ProbesBuf := CreateStructuredBuffer(SizeOf(TGpuProbeRec), UINT(Length(ProbeRecs)),
    D3D11_BIND_SHADER_RESOURCE, @ProbeRecs[0]);
  Check(FDev.CreateShaderResourceView(ProbesBuf, nil, ProbesSRV), 'SRV(probes)');

  ProbeAccumWordCount := 0;
  if NumProbes > 0 then
  begin
    ProbeAccumWordCount64 := Int64(NumProbes) * Int64(NumSpecies) * Int64(PROBE_STRIDE) * 2;
    ProbeAccumBytes64 := ProbeAccumWordCount64 * SizeOf(UInt32);
    if (ProbeAccumWordCount64 <= 0) or (ProbeAccumWordCount64 > High(Integer)) or
       (ProbeAccumBytes64 > MAX_BUFFER_BYTES) then
      raise EGpuTransportError.Create('GPU probe accumulation buffer exceeds maximum allocation size');
    ProbeAccumWordCount := Integer(ProbeAccumWordCount64);
    SetLength(ZeroProbeAccum, ProbeAccumWordCount);
    ProbeAccumBuf := CreateStructuredBuffer(SizeOf(UInt32), UINT(ProbeAccumWordCount),
      D3D11_BIND_UNORDERED_ACCESS, @ZeroProbeAccum[0]);
    ProbeAccumStage := CreateStagingBuffer(UINT(ProbeAccumBytes64));
    SetLength(TotalProbeFlux, NumProbes);
    SetLength(TotalProbeE, NumProbes);
    SetLength(TotalProbePol, NumProbes);
    SetLength(TotalProbeCounts, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      SetLength(TotalProbeFlux[P], NumSpecies);
      SetLength(TotalProbeE[P], NumSpecies);
      SetLength(TotalProbePol[P], NumSpecies);
      SetLength(TotalProbeCounts[P], NumSpecies);
      for S := 0 to NumSpecies - 1 do
        SetLength(TotalProbeCounts[P][S], PROBE_TOTAL_BINS);
    end;
  end
  else
  begin
    ProbeAccumBuf := CreateStructuredBuffer(SizeOf(UInt32), 0,
      D3D11_BIND_UNORDERED_ACCESS, nil);
    ProbeAccumStage := nil;
  end;
  Check(FDev.CreateUnorderedAccessView(ProbeAccumBuf, nil, ProbeAccumUAV), 'UAV(probeaccum)');

  if AConfig.SourceMode = srmCosputter then
    NumBatches := 1
  else
    NumBatches := Length(AllPrepared);

  for BatchIdx := 0 to NumBatches - 1 do
  begin
    if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
    begin
      Cancelled := True;
      Break;
    end;

    BatchStartPct := (BatchIdx * 100) div Max(1, NumBatches);
    BatchEndPct := ((BatchIdx + 1) * 100) div Max(1, NumBatches);
    if AConfig.SourceMode = srmCosputter then
    begin
      BatchStart := 0;
      BatchEnd := High(AllPrepared);
      BatchLabel := 'GPU Co-sputter';
    end
    else
    begin
      BatchStart := BatchIdx;
      BatchEnd := BatchIdx;
      BatchLabel := Format('GPU Layer %d/%d (%s)',
        [BatchIdx + 1, NumBatches, AllPrepared[BatchIdx].Config.Material.Symbol]);
    end;

    NumBatchSrc := BatchEnd - BatchStart + 1;
    SetLength(BatchSources, NumBatchSrc);
    MaxLiftZ := 1.0;
    WeightedZ := 0.0;
    WeightedM := 0.0;
    WeightedUs := 0.0;
    TotalRateAll := 0.0;
    MaxBatchRate := 0.0;
    for I := BatchStart to BatchEnd do
    begin
      J := I - BatchStart;
      BatchSources[J] := AllPrepared[I];
      if AllPrepared[I].Config.Pose.LiftZMm > MaxLiftZ then
        MaxLiftZ := AllPrepared[I].Config.Pose.LiftZMm;
      WeightedZ := WeightedZ + AllPrepared[I].FilmZ * Max(1.0, AllPrepared[I].TotalRatePerS);
      WeightedM := WeightedM + AllPrepared[I].FilmMassAmu * Max(1.0, AllPrepared[I].TotalRatePerS);
      WeightedUs := WeightedUs + AllPrepared[I].FilmUsEv * Max(1.0, AllPrepared[I].TotalRatePerS);
      TotalRateAll := TotalRateAll + Max(1.0, AllPrepared[I].TotalRatePerS);
      if AllPrepared[I].TotalRatePerS > MaxBatchRate then
        MaxBatchRate := AllPrepared[I].TotalRatePerS;
    end;
    if MaxBatchRate <= 0.0 then
      MaxBatchRate := 1.0;

    FilmZRef := Max(1, Round(WeightedZ / TotalRateAll));
    FilmMassRef := Max(1.0, WeightedM / TotalRateAll);
    FilmUsRef := Max(1.0, WeightedUs / TotalRateAll);

    for I := 0 to NUM_Z_SLICES - 1 do
    begin
      GasTempSlices[I] := GasTempK;
      GasTempSlicesF[I] := Single(GasTempK);
    end;
    for G := 0 to NUM_GAS - 1 do
      GasSigmaVBound[G] := GasSigmaV0[G];
    FCtx.UpdateSubresource(GasSlicesBuf, 0, nil, @GasTempSlicesF[0], 0, 0);

    ChTotal := 0;
    RtTotal := 0;
    for J := 0 to NumBatchSrc - 1 do
    begin
      Inc(ChTotal, Length(BatchSources[J].Channels));
      if (Length(BatchSources[J].Config.Racetrack.RadialBinsMm) >= 2) and
         (Length(BatchSources[J].Config.Racetrack.RadialCdf) = Length(BatchSources[J].Config.Racetrack.RadialBinsMm)) then
        Inc(RtTotal, Length(BatchSources[J].Config.Racetrack.RadialBinsMm));
    end;

    SetLength(SourceRecs, NumBatchSrc);
    SetLength(ChannelRecs, Max(1, ChTotal));
    SetLength(RacetrackRecs, Max(1, RtTotal));
    ChCursor := 0;
    RtCursor := 0;

    for J := 0 to NumBatchSrc - 1 do
    begin
      NCh := Length(BatchSources[J].Channels);
      if (Length(BatchSources[J].Config.Racetrack.RadialBinsMm) >= 2) and
         (Length(BatchSources[J].Config.Racetrack.RadialCdf) = Length(BatchSources[J].Config.Racetrack.RadialBinsMm)) then
        NRt := Length(BatchSources[J].Config.Racetrack.RadialBinsMm)
      else
        NRt := 0;

      SourceRecs[J].Kind := UINT(Ord(BatchSources[J].Config.Pose.Kind));
      SourceRecs[J].ChannelStart := UINT(ChCursor);
      SourceRecs[J].ChannelCount := UINT(NCh);
      SourceRecs[J].RacetrackStart := UINT(RtCursor);
      SourceRecs[J].RacetrackCount := UINT(NRt);
      SourceRecs[J].CenterXMm := Single(BatchSources[J].Config.Pose.CenterXMm);
      SourceRecs[J].CenterYMm := Single(BatchSources[J].Config.Pose.CenterYMm);
      SourceRecs[J].LiftZMm := Single(BatchSources[J].Config.Pose.LiftZMm);

      SinT := Sin(BatchSources[J].Config.Pose.TiltThetaRad);
      CosT := Cos(BatchSources[J].Config.Pose.TiltThetaRad);
      SinP := Sin(BatchSources[J].Config.Pose.TiltPhiRad);
      CosP := Cos(BatchSources[J].Config.Pose.TiltPhiRad);
      SourceRecs[J].ExX := Single(CosT * CosP);
      SourceRecs[J].ExY := Single(CosT * SinP);
      SourceRecs[J].ExZ := Single(SinT);
      SourceRecs[J].EyX := Single(SinP);
      SourceRecs[J].EyY := Single(-CosP);
      SourceRecs[J].EyZ := 0.0;
      SourceRecs[J].EzX := Single(SinT * CosP);
      SourceRecs[J].EzY := Single(SinT * SinP);
      SourceRecs[J].EzZ := Single(-CosT);
      SourceRecs[J].TargetRadiusMm := Single(BatchSources[J].Config.Pose.TargetRadiusMm);
      SourceRecs[J].RelBatchWeight := Single(BatchSources[J].TotalRatePerS / MaxBatchRate);
      Vd := EffectiveVd(BatchSources[J].Config.Material, BatchSources[J].Config.BergState);
      SourceRecs[J].IonFracAr := Single(BatchSources[J].Rates.IonFracAr);
      SourceRecs[J].IonFracO2 := Single(BatchSources[J].Rates.IonFracO2);
      SourceRecs[J].Vd := Single(Vd);
      SourceRecs[J].Pad0 := 0.0;
      SourceRecs[J].Pad1 := 0.0;
      SourceRecs[J].Pad2 := 0.0;

      for I := 0 to NRt - 1 do
      begin
        RacetrackRecs[RtCursor + I].BinMm := Single(BatchSources[J].Config.Racetrack.RadialBinsMm[I]);
        RacetrackRecs[RtCursor + I].Cdf := Single(BatchSources[J].Config.Racetrack.RadialCdf[I]);
      end;
      Inc(RtCursor, NRt);

      for K := 0 to NCh - 1 do
      begin
        ChannelRecs[ChCursor + K] := Default(TGpuChannelRec);
        ChannelRecs[ChCursor + K].SpeciesIdx := UINT(BatchSources[J].Channels[K].SpeciesIdx);
        ChannelRecs[ChCursor + K].IsDepositingMetal := UINT(Ord(BatchSources[J].Channels[K].IsDepositingMetal));
        ChannelRecs[ChCursor + K].CumProb := Single(BatchSources[J].Channels[K].CumProb);
        ChannelRecs[ChCursor + K].BladeWeightBase := Single(
          (BatchSources[J].TotalRatePerS / AConfig.NumParticles) * DepTimeSec *
          BatchSources[J].Channels[K].AtomVolAngstromMm2);

        if BatchSources[J].Config.Pose.Kind = pskEvaporator then
        begin
          ChannelRecs[ChCursor + K].EnergyMode := 3;
          ChannelRecs[ChCursor + K].ParamA := 0.2;
          ChannelRecs[ChCursor + K].DirMode := 0;
          ChannelRecs[ChCursor + K].DirParam := 0.5;
        end
        else
        begin
          case BatchSources[J].Channels[K].Kind of
            skTargetNeutral:
              begin
                UsEv := Max(0.1, ResolveChannelSurfaceBinding(
                  BatchSources[J].Config.Material, BatchSources[J].Config.BergState,
                  BatchSources[J].Channels[K].SpeciesName));
                S := BatchSources[J].Channels[K].SpeciesIdx;
                Emax := ComputeBackwardRecoilEmaxEv(MASS_AR_AMU, AllSpecies[S].MassAmu, Vd, UsEv);
                ChannelRecs[ChCursor + K].EnergyMode := 0;
                ChannelRecs[ChCursor + K].ParamA := Single(UsEv);
                ChannelRecs[ChCursor + K].ParamB := Single(Emax);
                ChannelRecs[ChCursor + K].ParamC := Single(Emax / (Emax + UsEv));
                Alpha := 0.7 + 0.6 * EnsureRange((Vd - 300.0) / 700.0, 0.0, 1.0);
                ChannelRecs[ChCursor + K].DirMode := 0;
                ChannelRecs[ChCursor + K].DirParam := Single(1.0 / (Alpha + 1.0));
              end;
            skReflectedGas:
              begin
                ComputeReflectedChannelParams(BatchSources[J].Config.Material,
                  BatchSources[J].Config.BergState, Vd,
                  BatchSources[J].Channels[K].SpeciesName, MeanFrac, EReflMax);
                MeanX := EnsureRange(MeanFrac, 0.02, 0.85);
                Beta := (1.0 - MeanX) / MeanX;
                ChannelRecs[ChCursor + K].EnergyMode := 1;
                ChannelRecs[ChCursor + K].ParamA := Single(EReflMax);
                ChannelRecs[ChCursor + K].ParamB := Single(Beta);
                ChannelRecs[ChCursor + K].DirMode := 0;
                ChannelRecs[ChCursor + K].DirParam := 0.5;
              end;
            skNegativeIon:
              begin
                ChannelRecs[ChCursor + K].EnergyMode := 2;
                ChannelRecs[ChCursor + K].ParamA := Single(Vd);
                ChannelRecs[ChCursor + K].ParamB := 9.0;
                ChannelRecs[ChCursor + K].ParamC := 1.0;
                ChannelRecs[ChCursor + K].DirMode := 1;
                ChannelRecs[ChCursor + K].DirParam := Single(DegToRad(3.0));
              end;
            skPositiveIon:
              begin
                ChannelRecs[ChCursor + K].EnergyMode := 3;
                ChannelRecs[ChCursor + K].ParamA := 1.0;
                ChannelRecs[ChCursor + K].DirMode := 0;
                ChannelRecs[ChCursor + K].DirParam := 0.5;
              end;
            skCxNeutral:
              begin
                ChannelRecs[ChCursor + K].EnergyMode := 3;
                ChannelRecs[ChCursor + K].ParamA := Single(Max(0.025, 0.1 * Vd));
                ChannelRecs[ChCursor + K].DirMode := 0;
                ChannelRecs[ChCursor + K].DirParam := 0.5;
              end;
          end;
        end;
      end;
      Inc(ChCursor, NCh);
    end;

    SourcesBuf := CreateStructuredBuffer(SizeOf(TGpuSourceRec), NumBatchSrc,
      D3D11_BIND_SHADER_RESOURCE, @SourceRecs[0]);
    ChannelsBuf := CreateStructuredBuffer(SizeOf(TGpuChannelRec), ChTotal,
      D3D11_BIND_SHADER_RESOURCE, @ChannelRecs[0]);
    RacetrackBuf := CreateStructuredBuffer(SizeOf(TGpuRacetrackRec), RtTotal,
      D3D11_BIND_SHADER_RESOURCE, @RacetrackRecs[0]);
    Check(FDev.CreateShaderResourceView(SourcesBuf, nil, SourcesSRV), 'SRV(sources)');
    Check(FDev.CreateShaderResourceView(ChannelsBuf, nil, ChannelsSRV), 'SRV(channels)');
    Check(FDev.CreateShaderResourceView(RacetrackBuf, nil, RacetrackSRV), 'SRV(racetrack)');

    GridStride64 := Int64(NumSpecies) + Int64(NumBatchSrc) + 5;
    CollisionSlot64 := Int64(NumCells) * GridStride64 * 2;
    PacketCounterSlot64 := CollisionSlot64 + 2;
    SubstrateHitSlot64 := PacketCounterSlot64 + 2;
    TruncatedSlot64 := SubstrateHitSlot64 + 2;
    EnergyLossSlotBase64 := Int64(NumCells) * GridStride64 + 4;
    GridAccumWordCount64 := (EnergyLossSlotBase64 + Int64(2 * NUM_Z_SLICES)) * 2;
    MaskCounterBaseWord := Integer(GridAccumWordCount64);
    GridAccumWordCount64 := GridAccumWordCount64 + Int64(NumBatchSrc) * 3;
    GridAccumBytes64 := GridAccumWordCount64 * SizeOf(UInt32);
    if (GridAccumWordCount64 <= 0) or (GridAccumWordCount64 > High(Integer)) or
       (GridAccumBytes64 > MAX_BUFFER_BYTES) then
      raise EGpuTransportError.Create('GPU accumulation buffer exceeds maximum allocation size');

    GridStride := Integer(GridStride64);
    CollisionSlot := Integer(CollisionSlot64);
    PacketCounterSlot := Integer(PacketCounterSlot64);
    SubstrateHitSlot := Integer(SubstrateHitSlot64);
    TruncatedSlot := Integer(TruncatedSlot64);
    EnergyLossSlotBase := Integer(EnergyLossSlotBase64);
    GridAccumWordCount := Integer(GridAccumWordCount64);

    SetLength(ZeroAccum, GridAccumWordCount);
    GridAccumBuf := CreateStructuredBuffer(SizeOf(UInt32), UINT(GridAccumWordCount),
      D3D11_BIND_UNORDERED_ACCESS, @ZeroAccum[0]);
    GridAccumStage := CreateStagingBuffer(UINT(GridAccumBytes64));
    Check(FDev.CreateUnorderedAccessView(GridAccumBuf, nil, GridAccumUAV), 'UAV(gridaccum)');

    if AConfig.RecordMaskPackets and (NumMasksCompiled > 0) and (MaskPacketsStage <> nil) then
    begin
      for J := 0 to NumBatchSrc - 1 do
      begin
        MaskSrcCnt := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 0]);
        MaskHitTot := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 1]);
        MaskOvTot := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 2]);
        Result.MaskPacketTotalDepositHits := Result.MaskPacketTotalDepositHits + MaskHitTot;
        Result.MaskCrossingOverflowCount := Result.MaskCrossingOverflowCount + MaskOvTot;
        MaskRecCnt := Min(MaskSrcCnt, MaxMaskPacketsPerSrc);
        if MaskRecCnt <= 0 then
          Continue;
        if MaskHitTot > MaskRecCnt then
          MaskRescale := Double(MaskHitTot) / Double(MaskRecCnt)
        else
          MaskRescale := 1.0;

        FillChar(Box, SizeOf(Box), 0);
        Box.left := UINT(J * MaxMaskPacketsPerSrc * SizeOf(TGpuMaskPacketRec));
        Box.right := UINT((J * MaxMaskPacketsPerSrc + MaskRecCnt) * SizeOf(TGpuMaskPacketRec));
        Box.bottom := 1;
        Box.back := 1;
        FCtx.CopySubresourceRegion(MaskPacketsStage, 0, 0, 0, 0, MaskPacketsBuf, 0, @Box);
        Check(FCtx.Map(MaskPacketsStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(maskpackets)');
        try
          SetLength(MaskPktHost, MaskRecCnt);
          Move(Mapped.pData^, MaskPktHost[0], MaskRecCnt * SizeOf(TGpuMaskPacketRec));
        finally
          FCtx.Unmap(MaskPacketsStage, 0);
        end;

        if SumFactorWeight > 0.0 then
        begin
          MeanThetaM := SumThetaM / SumFactorWeight;
          MeanThetaO := SumThetaO / SumFactorWeight;
          MeanThetaN := SumThetaN / SumFactorWeight;
        end
        else
        begin
          MeanThetaM := 1.0;
          MeanThetaO := 0.0;
          MeanThetaN := 0.0;
        end;

        NonMetalVolMm2 := (MaxBatchRate / AConfig.NumParticles) * DepTimeSec *
          ((BatchSources[J].VmMetalCm3Mol * BatchSources[J].CompoundMetalFrac) / AVOGADRO) * 1.0e10;
        MaskOutOffset := Length(Result.MaskPackets);
        SetLength(Result.MaskPackets, MaskOutOffset + MaskRecCnt);
        for K := 0 to MaskRecCnt - 1 do
        begin
          MaskPktOut := Default(TMaskHitPacket);
          MaskPktOut.SubX := MaskPktHost[K].SubX;
          MaskPktOut.SubY := MaskPktHost[K].SubY;
          MaskPktOut.Meta := MaskPktHost[K].Meta;
          MaskPktOut.PackedMaskIdx := MaskPktHost[K].PackedMaskIdx;
          MaskPktOut.U[0] := MaskPktHost[K].U0; MaskPktOut.U[1] := MaskPktHost[K].U1;
          MaskPktOut.U[2] := MaskPktHost[K].U2; MaskPktOut.U[3] := MaskPktHost[K].U3;
          MaskPktOut.V[0] := MaskPktHost[K].V0; MaskPktOut.V[1] := MaskPktHost[K].V1;
          MaskPktOut.V[2] := MaskPktHost[K].V2; MaskPktOut.V[3] := MaskPktHost[K].V3;

          if ((MaskPktHost[K].Meta shr 24) and $FF) = 0 then
          begin
            XSub := Double(MaskPktHost[K].SubX);
            YSub := Double(MaskPktHost[K].SubY);
            LocThetaM := MeanThetaM;
            LocThetaO := MeanThetaO;
            LocThetaN := MeanThetaN;
            if (XSub >= -HalfWx) and (XSub <= HalfWx) and (YSub >= -HalfWy) and (YSub <= HalfWy) then
            begin
              Ix := Floor((XSub + HalfWx) * InvDx);
              Iy := Floor((YSub + HalfWy) * InvDy);
              if Ix >= GridNx then Ix := GridNx - 1;
              if Iy >= GridNy then Iy := GridNy - 1;
              if (Ix >= 0) and (Iy >= 0) and CellHasFactor[Iy * GridNx + Ix] then
              begin
                LocThetaM := CellThetaM[Iy * GridNx + Ix];
                LocThetaO := CellThetaO[Iy * GridNx + Ix];
                LocThetaN := CellThetaN[Iy * GridNx + Ix];
              end;
            end;
            if BatchSources[J].VmMetalCm3Mol > 0.0 then
            begin
              VmEff := LocThetaM * BatchSources[J].VmMetalCm3Mol +
                LocThetaO * BatchSources[J].VmOxideCm3Mol +
                LocThetaN * BatchSources[J].VmNitrideCm3Mol;
              PacketFactor := VmEff / BatchSources[J].VmMetalCm3Mol;
            end
            else
              PacketFactor := 1.0;
            MaskWeightScale := PacketFactor * InvCellArea * MaskRescale;
          end
          else
            MaskWeightScale := NonMetalVolMm2 * InvCellArea * MaskRescale;

          MaskPktOut.WeightA := Single(Double(MaskPktHost[K].WeightA) * MaskWeightScale);
          Result.MaskPackets[MaskOutOffset + K] := MaskPktOut;
        end;
      end;
    end;

    if AConfig.RecordBladePackets and AConfig.Geometry.BladeEnabled then
    begin
      if Int64(NumBatchSrc) * AConfig.NumParticles > Int64(High(UINT)) then
        raise EGpuTransportError.Create('GPU total blade-packet dispatch count exceeds 32-bit UINT counter limit');
      MaxBladePackets := Min(Int64(NumBatchSrc) * AConfig.NumParticles, Int64(MAX_BLADE_PACKETS));
      if MaxBladePackets * SizeOf(TGpuBladePacketRec) > MAX_BUFFER_BYTES then
        MaxBladePackets := MAX_BUFFER_BYTES div SizeOf(TGpuBladePacketRec);
      BladePacketsBuf := CreateStructuredBuffer(SizeOf(TGpuBladePacketRec), UINT(MaxBladePackets),
        D3D11_BIND_UNORDERED_ACCESS, nil);
      BladePacketsStage := CreateStagingBuffer(UINT(MaxBladePackets * SizeOf(TGpuBladePacketRec)),
        SizeOf(TGpuBladePacketRec));
    end
    else
    begin
      MaxBladePackets := 0;
      BladePacketsBuf := CreateStructuredBuffer(SizeOf(TGpuBladePacketRec), 0,
        D3D11_BIND_UNORDERED_ACCESS, nil);
      BladePacketsStage := nil;
    end;
    Check(FDev.CreateUnorderedAccessView(BladePacketsBuf, nil, BladePacketsUAV), 'UAV(bladepackets)');

    NumMasksCompiled := Length(AConfig.Geometry.Masks);
    if NumMasksCompiled > MAX_COMPILED_MASKS then
      NumMasksCompiled := MAX_COMPILED_MASKS;
    SetLength(MaskMetaRecs, Max(1, NumMasksCompiled));
    if NumMasksCompiled = 0 then
    begin
      MaskMetaRecs[0] := Default(TGpuMaskMetaRec);
      SetLength(MaskSdfFlat, 1);
      MaskSdfFlat[0] := 1.0;
    end
    else
    begin
      SdfCursor := 0;
      for I := 0 to NumMasksCompiled - 1 do
        SdfCursor := SdfCursor + Max(0, Length(AConfig.Geometry.Masks[I].Sdf));
      SetLength(MaskSdfFlat, Max(1, SdfCursor));
      SdfCursor := 0;
      for I := 0 to NumMasksCompiled - 1 do
      begin
        MaskMetaRecs[I] := Default(TGpuMaskMetaRec);
        MaskMetaRecs[I].Mount := UINT(Ord(AConfig.Geometry.Masks[I].Mount));
        MaskMetaRecs[I].SourceIndex := AConfig.Geometry.Masks[I].SourceIndex;
        MaskFlags := 0;
        if AConfig.Geometry.Masks[I].BlockOutsideOuterRadius then MaskFlags := MaskFlags or 1;
        if AConfig.Geometry.Masks[I].TrackShutterAngle then MaskFlags := MaskFlags or 2;
        if AConfig.Geometry.Masks[I].TrackHolderOrbit then MaskFlags := MaskFlags or 4;
        if AConfig.Geometry.Masks[I].RecordOnly then MaskFlags := MaskFlags or 8;
        if AConfig.Geometry.Masks[I].HasStaticPlane then MaskFlags := MaskFlags or 16;
        if AConfig.Geometry.ShutterOpen then MaskFlags := MaskFlags or 32;
        MaskMetaRecs[I].Flags := UINT(MaskFlags);
        MaskMetaRecs[I].GridRes := UINT(AConfig.Geometry.Masks[I].GridRes);
        MaskMetaRecs[I].SdfOffset := UINT(SdfCursor);
        MaskMetaRecs[I].ZMm := Single(AConfig.Geometry.Masks[I].ZMm);
        MaskMetaRecs[I].ZOffsetMm := Single(AConfig.Geometry.Masks[I].ZOffsetMm);
        MaskMetaRecs[I].CenterXMm := Single(AConfig.Geometry.Masks[I].CenterXMm);
        MaskMetaRecs[I].CenterYMm := Single(AConfig.Geometry.Masks[I].CenterYMm);
        MaskMetaRecs[I].OuterRadiusMm := Single(AConfig.Geometry.Masks[I].OuterRadiusMm);
        MaskMetaRecs[I].RotSin := Single(Sin(AConfig.Geometry.Masks[I].RotationRad));
        MaskMetaRecs[I].RotCos := Single(Cos(AConfig.Geometry.Masks[I].RotationRad));
        MaskMetaRecs[I].HalfExtentMm := Single(AConfig.Geometry.Masks[I].HalfExtentMm);
        MaskMetaRecs[I].InvCellSize := Single(AConfig.Geometry.Masks[I].InvCellSize);
        MaskMetaRecs[I].OriginX := Single(AConfig.Geometry.Masks[I].PlaneOrigin.X);
        MaskMetaRecs[I].OriginY := Single(AConfig.Geometry.Masks[I].PlaneOrigin.Y);
        MaskMetaRecs[I].OriginZ := Single(AConfig.Geometry.Masks[I].PlaneOrigin.Z);
        MaskMetaRecs[I].AxisUX := Single(AConfig.Geometry.Masks[I].AxisU.X);
        MaskMetaRecs[I].AxisUY := Single(AConfig.Geometry.Masks[I].AxisU.Y);
        MaskMetaRecs[I].AxisUZ := Single(AConfig.Geometry.Masks[I].AxisU.Z);
        MaskMetaRecs[I].AxisVX := Single(AConfig.Geometry.Masks[I].AxisV.X);
        MaskMetaRecs[I].AxisVY := Single(AConfig.Geometry.Masks[I].AxisV.Y);
        MaskMetaRecs[I].AxisVZ := Single(AConfig.Geometry.Masks[I].AxisV.Z);
        MaskMetaRecs[I].NormX := Single(AConfig.Geometry.Masks[I].PlaneNormal.X);
        MaskMetaRecs[I].NormY := Single(AConfig.Geometry.Masks[I].PlaneNormal.Y);
        MaskMetaRecs[I].NormZ := Single(AConfig.Geometry.Masks[I].PlaneNormal.Z);
        if Length(AConfig.Geometry.Masks[I].Sdf) > 0 then
        begin
          Move(AConfig.Geometry.Masks[I].Sdf[0], MaskSdfFlat[SdfCursor],
            Length(AConfig.Geometry.Masks[I].Sdf) * SizeOf(Single));
          Inc(SdfCursor, Length(AConfig.Geometry.Masks[I].Sdf));
        end;
      end;
    end;
    MasksBuf := CreateStructuredBuffer(SizeOf(TGpuMaskMetaRec), UINT(Length(MaskMetaRecs)),
      D3D11_BIND_SHADER_RESOURCE, @MaskMetaRecs[0]);
    Check(FDev.CreateShaderResourceView(MasksBuf, nil, MasksSRV), 'SRV(masks)');
    MaskSdfBuf := CreateStructuredBuffer(SizeOf(Single), UINT(Length(MaskSdfFlat)),
      D3D11_BIND_SHADER_RESOURCE, @MaskSdfFlat[0]);
    Check(FDev.CreateShaderResourceView(MaskSdfBuf, nil, MaskSdfSRV), 'SRV(masksdf)');

    if AConfig.RecordMaskPackets and (NumMasksCompiled > 0) then
    begin
      if AConfig.MaxMaskPackets > 0 then
        TotalMaskPacketsCap := AConfig.MaxMaskPackets
      else
        TotalMaskPacketsCap := DEFAULT_MAX_MASK_PACKETS;
      MaxMaskPacketsPerSrc := Max(1024, TotalMaskPacketsCap div Max(1, NumBatchSrc));
      TotalMaskPacketsCap := MaxMaskPacketsPerSrc * NumBatchSrc;
      if Int64(TotalMaskPacketsCap) * SizeOf(TGpuMaskPacketRec) > MAX_BUFFER_BYTES then
      begin
        MaxMaskPacketsPerSrc := Integer((MAX_BUFFER_BYTES div SizeOf(TGpuMaskPacketRec)) div Max(1, NumBatchSrc));
        TotalMaskPacketsCap := MaxMaskPacketsPerSrc * NumBatchSrc;
      end;
      MaskPacketsBuf := CreateStructuredBuffer(SizeOf(TGpuMaskPacketRec), UINT(TotalMaskPacketsCap),
        D3D11_BIND_UNORDERED_ACCESS, nil);
      MaskPacketsStage := CreateStagingBuffer(UINT(TotalMaskPacketsCap * SizeOf(TGpuMaskPacketRec)),
        SizeOf(TGpuMaskPacketRec));
    end
    else
    begin
      MaxMaskPacketsPerSrc := 0;
      TotalMaskPacketsCap := 0;
      MaskPacketsBuf := CreateStructuredBuffer(SizeOf(TGpuMaskPacketRec), 0,
        D3D11_BIND_UNORDERED_ACCESS, nil);
      MaskPacketsStage := nil;
    end;
    Check(FDev.CreateUnorderedAccessView(MaskPacketsBuf, nil, MaskPacketsUAV), 'UAV(maskpackets)');

    TopZMm := AConfig.Geometry.ChamberHeightMm;
    if TopZMm <= 0.0 then
      TopZMm := Max(MaxLiftZ * 1.5, 500.0)
    else if TopZMm < MaxLiftZ then
      TopZMm := MaxLiftZ;
    for I := 0 to High(AConfig.Sources) do
    begin
      ZLiftCand := AConfig.Sources[I].Pose.LiftZMm +
        Max(0.0, AConfig.Sources[I].Pose.TargetRadiusMm) * Abs(Sin(AConfig.Sources[I].Pose.TiltThetaRad)) + 1.0;
      if TopZMm < ZLiftCand then
        TopZMm := ZLiftCand;
    end;

    SetLength(ChimneyRecs, 0);
    NumActiveChimneys := 0;
    for I := 0 to High(AConfig.Sources) do
    begin
      ResolveSourceChimney(AConfig.Geometry, AConfig.Sources[I].Pose, ChimEn, ChimR, ChimH, ChimBotZ);
      if ChimEn and (ChimR > 0.0) and ((ChimBotZ > 0.0) or (ChimH > 0.0)) then
      begin
        SetLength(ChimneyRecs, NumActiveChimneys + 1);
        ChimneyRecs[NumActiveChimneys] := Default(TGpuChimneyRec);
        ChimneyRecs[NumActiveChimneys].CenterX := Single(AConfig.Sources[I].Pose.CenterXMm);
        ChimneyRecs[NumActiveChimneys].CenterY := Single(AConfig.Sources[I].Pose.CenterYMm);
        ChimneyRecs[NumActiveChimneys].LiftZ := Single(AConfig.Sources[I].Pose.LiftZMm);
        ChimneyRecs[NumActiveChimneys].Radius := Single(ChimR);
        ChimneyRecs[NumActiveChimneys].Height := Single(ChimH);
        ChimneyRecs[NumActiveChimneys].BottomZ := Single(ChimBotZ);
        if ChimBotZ > 0.0 then
        begin
          ChimTopZ := Max(AConfig.Sources[I].Pose.LiftZMm + 5.0, ChimBotZ + Max(ChimH, 120.0));
          ChimneyRecs[NumActiveChimneys].TopZ := Single(ChimTopZ);
          ChimneyRecs[NumActiveChimneys].IsWorldVert := 1.0;
        end
        else
        begin
          SinT := Sin(AConfig.Sources[I].Pose.TiltThetaRad);
          CosT := Cos(AConfig.Sources[I].Pose.TiltThetaRad);
          SinP := Sin(AConfig.Sources[I].Pose.TiltPhiRad);
          CosP := Cos(AConfig.Sources[I].Pose.TiltPhiRad);
          ChimneyRecs[NumActiveChimneys].ExX := Single(CosT * CosP);
          ChimneyRecs[NumActiveChimneys].ExY := Single(CosT * SinP);
          ChimneyRecs[NumActiveChimneys].ExZ := Single(SinT);
          ChimneyRecs[NumActiveChimneys].EyX := Single(SinP);
          ChimneyRecs[NumActiveChimneys].EyY := Single(-CosP);
          ChimneyRecs[NumActiveChimneys].EyZ := 0.0;
          ChimneyRecs[NumActiveChimneys].EzX := Single(SinT * CosP);
          ChimneyRecs[NumActiveChimneys].EzY := Single(SinT * SinP);
          ChimneyRecs[NumActiveChimneys].EzZ := Single(-CosT);
          ChimneyRecs[NumActiveChimneys].IsWorldVert := 0.0;
        end;
        Inc(NumActiveChimneys);
      end;
    end;
    if NumActiveChimneys = 0 then
    begin
      SetLength(ChimneyRecs, 1);
      ChimneyRecs[0] := Default(TGpuChimneyRec);
    end;
    AllChimneysBuf := CreateStructuredBuffer(SizeOf(TGpuChimneyRec), UINT(Length(ChimneyRecs)),
      D3D11_BIND_SHADER_RESOURCE, @ChimneyRecs[0]);
    Check(FDev.CreateShaderResourceView(AllChimneysBuf, nil, AllChimneysSRV), 'SRV(chimneys)');

    ShutterTrajCnt := Min(Length(AConfig.ShutterTrajectory.TimesSec), Length(AConfig.ShutterTrajectory.AnglesDeg));
    SetLength(ShutterTrajRecs, Max(1, ShutterTrajCnt));
    if ShutterTrajCnt = 0 then
      ShutterTrajRecs[0] := Default(TGpuAngleKeyRec)
    else
    begin
      AngleBaseDeg := 360.0 * Floor(AConfig.ShutterTrajectory.AnglesDeg[0] / 360.0);
      for I := 0 to ShutterTrajCnt - 1 do
      begin
        ShutterTrajRecs[I].TimeSec := Single(AConfig.ShutterTrajectory.TimesSec[I]);
        ShutterTrajRecs[I].AngleRad := Single(DegToRad(AConfig.ShutterTrajectory.AnglesDeg[I] - AngleBaseDeg));
      end;
    end;
    ShutterTrajBuf := CreateStructuredBuffer(SizeOf(TGpuAngleKeyRec), UINT(Length(ShutterTrajRecs)),
      D3D11_BIND_SHADER_RESOURCE, @ShutterTrajRecs[0]);
    Check(FDev.CreateShaderResourceView(ShutterTrajBuf, nil, ShutterTrajSRV), 'SRV(shuttertraj)');

    HolderTrajCnt := Min(Length(AConfig.HolderTrajectory.TimesSec), Length(AConfig.HolderTrajectory.AnglesDeg));
    SetLength(HolderTrajRecs, Max(1, HolderTrajCnt));
    if HolderTrajCnt = 0 then
      HolderTrajRecs[0] := Default(TGpuAngleKeyRec)
    else
    begin
      AngleBaseDeg := 360.0 * Floor(AConfig.HolderTrajectory.AnglesDeg[0] / 360.0);
      for I := 0 to HolderTrajCnt - 1 do
      begin
        HolderTrajRecs[I].TimeSec := Single(AConfig.HolderTrajectory.TimesSec[I]);
        HolderTrajRecs[I].AngleRad := Single(DegToRad(AConfig.HolderTrajectory.AnglesDeg[I] - AngleBaseDeg));
      end;
    end;
    HolderTrajBuf := CreateStructuredBuffer(SizeOf(TGpuAngleKeyRec), UINT(Length(HolderTrajRecs)),
      D3D11_BIND_SHADER_RESOURCE, @HolderTrajRecs[0]);
    Check(FDev.CreateShaderResourceView(HolderTrajBuf, nil, HolderTrajSRV), 'SRV(holdertraj)');

    ParamsCB := Default(TParamsCB);
    ParamsCB.GridNx := UINT(GridNx);
    ParamsCB.GridNy := UINT(GridNy);
    ParamsCB.NumCells := UINT(NumCells);
    ParamsCB.NumSpecies := UINT(NumSpecies);
    ParamsCB.NumBatchSrc := UINT(NumBatchSrc);
    SeedBatch := DeriveStreamSeed(AConfig.Seed, UInt64(BatchIdx));
    ParamsCB.SeedLo := UINT(SeedBatch and $FFFFFFFF);
    ParamsCB.SeedHi := UINT(SeedBatch shr 32);
    ParamsCB.HasGas := UINT(Ord(HasGas));
    ParamsCB.IncludeResputtering := UINT(Ord(AConfig.IncludeResputtering));
    ParamsCB.RecordBladePackets := UINT(Ord(AConfig.RecordBladePackets));
    ParamsCB.MaxBladePackets := UINT(MaxBladePackets);
    ParamsCB.GridStride := UINT(GridStride);
    ParamsCB.CollisionCounterIdx := UINT(CollisionSlot);
    ParamsCB.PacketCounterIdx := UINT(PacketCounterSlot);
    ParamsCB.FilmZRef := UINT(FilmZRef);
    ParamsCB.BladeEnabled := UINT(Ord(AConfig.Geometry.BladeEnabled));
    ParamsCB.ShutterOpen := UINT(Ord(AConfig.Geometry.ShutterOpen));
    ParamsCB.ChimneyEnabled := UINT(Ord(AConfig.Geometry.ChimneyEnabled));
    ParamsCB.GasActive0 := UINT(Ord(GasActive[0]));
    ParamsCB.GasActive1 := UINT(Ord(GasActive[1]));
    ParamsCB.GasActive2 := UINT(Ord(GasActive[2]));
    ParamsCB.HalfWx := Single(HalfWx);
    ParamsCB.HalfWy := Single(HalfWy);
    ParamsCB.InvDx := Single(InvDx);
    ParamsCB.InvDy := Single(InvDy);
    ParamsCB.ChamberRadiusMm := Single(AConfig.Geometry.ChamberRadiusMm);
    ParamsCB.TopZMm := Single(TopZMm);
    ParamsCB.ChimneyRadiusMm := Single(AConfig.Geometry.ChimneyRadiusMm);
    ParamsCB.ChimneyHeightMm := Single(AConfig.Geometry.ChimneyHeightMm);
    ParamsCB.ShutterZMm := Single(AConfig.Geometry.ShutterZMm);
    ParamsCB.SubstrateWidthXMm := Single(AConfig.Geometry.SubstrateWidthXMm);
    ParamsCB.SubstrateWidthYMm := Single(AConfig.Geometry.SubstrateWidthYMm);
    ParamsCB.BladeGapZMm := Single(AConfig.Geometry.BladeGapZMm);
    ParamsCB.BladeEdgeXMm := Single(AConfig.Geometry.BladeEdgeXMm);
    ParamsCB.BladeMarginX := Single(BladeMarginX);
    ParamsCB.BladeMarginY := Single(BladeMarginY);
    ParamsCB.GasTempK := Single(GasTempK);
    ParamsCB.InvDzSlice := Single(NUM_Z_SLICES / MaxLiftZ);
    ParamsCB.TotalNMaxEff := Single(TotalNMax * ANGSTROM2_TO_MM2);
    ParamsCB.InvFilmMassRef := Single(1.0 / Max(1.0, FilmMassRef));
    ParamsCB.FilmMassRef := Single(FilmMassRef);
    ParamsCB.FilmUsRef := Single(FilmUsRef);
    ParamsCB.LogEcmMin := Single(Ln(0.005));
    ParamsCB.InvLogEcmSpan255 := Single((ZBL_LUT_ENERGY_BINS - 1) / (Ln(2000.0) - Ln(0.005)));
    ParamsCB.IsPass1 := 0;
    ParamsCB.GasMassAmu0 := Single(GasMix.GasMassAmu[0]);
    ParamsCB.GasMassAmu1 := Single(GasMix.GasMassAmu[1]);
    ParamsCB.GasMassAmu2 := Single(GasMix.GasMassAmu[2]);
    ParamsCB.EnergyLossSlotBase := UINT(EnergyLossSlotBase);
    ParamsCB.GasNMaxEff0 := Single(GasNMax[0] * ANGSTROM2_TO_MM2);
    ParamsCB.GasNMaxEff1 := Single(GasNMax[1] * ANGSTROM2_TO_MM2);
    ParamsCB.GasNMaxEff2 := Single(GasNMax[2] * ANGSTROM2_TO_MM2);
    ParamsCB.GasSigmaV0_0 := Single(GasSigmaV0[0]);
    ParamsCB.GasSigmaV0_1 := Single(GasSigmaV0[1]);
    ParamsCB.GasSigmaV0_2 := Single(GasSigmaV0[2]);
    ParamsCB.GasSigmaVBound0 := Single(GasSigmaVBound[0]);
    ParamsCB.GasSigmaVBound1 := Single(GasSigmaVBound[1]);
    ParamsCB.GasSigmaVBound2 := Single(GasSigmaVBound[2]);
    ParamsCB.ShutterModel := UINT(Ord(AConfig.Geometry.ShutterModel));
    ParamsCB.ShutterMotion := UINT(Ord(AConfig.Geometry.ShutterMotion));
    ParamsCB.CarouselEnabled := UINT(Ord(AConfig.Geometry.CarouselEnabled));
    ParamsCB.HolderMotion := UINT(Ord(AConfig.Geometry.HolderMotion));
    ParamsCB.ShutterDiskRadiusMm := Single(AConfig.Geometry.ShutterDiskRadiusMm);
    ParamsCB.ShutterApertureRadiusMm := Single(AConfig.Geometry.ShutterApertureRadiusMm);
    ParamsCB.ShutterAngleRad := Single(DegToRad(AConfig.Geometry.ShutterAngleDeg));
    ParamsCB.CarouselOrbitRadiusMm := Single(AConfig.Geometry.CarouselOrbitRadiusMm);
    ParamsCB.HolderAngleRad := Single(DegToRad(AConfig.Geometry.HolderAngleDeg));
    ParamsCB.ShutterTrajCount := UINT(ShutterTrajCnt);
    ParamsCB.HolderTrajCount := UINT(HolderTrajCnt);
    ParamsCB.NumAllChimneys := UINT(NumActiveChimneys);
    ParamsCB.DepTimeSec := Single(AConfig.DepositionTimeSec);
    ParamsCB.SubstrateHitCounterIdx := UINT(SubstrateHitSlot);
    ParamsCB.SubstrateMotion := UINT(Ord(AConfig.SubstrateMotion));
    ParamsCB.NumProbes := UINT(NumProbes);
    ParamsCB.NumMasks := UINT(NumMasksCompiled);
    ParamsCB.SequentialSourceFilter := UINT(Ord(AConfig.SourceMode = srmSequential));
    ParamsCB.RecordMaskPackets := UINT(Ord(AConfig.RecordMaskPackets and (NumMasksCompiled > 0)));
    ParamsCB.MaxMaskPacketsPerSrc := UINT(MaxMaskPacketsPerSrc);
    ParamsCB.MaskPacketBaseOffset := 0;
    ParamsCB.MaskCounterBaseWord := UINT(MaskCounterBaseWord);
    ParamsCB.GlobalSrcIdx := UINT(BatchStart);
    ParamsCB.MaskPad := 0;

    if (NumProbes > 0) and (BatchIdx > 0) then
      FCtx.UpdateSubresource(ProbeAccumBuf, 0, nil, @ZeroProbeAccum[0], 0, 0);

    SRVs[0] := SourcesSRV;
    SRVs[1] := ChannelsSRV;
    SRVs[2] := SpeciesSRV;
    SRVs[3] := RacetrackSRV;
    SRVs[4] := LutMetaSRV;
    SRVs[5] := BMaxSRV;
    SRVs[6] := GridChiSRV;
    SRVs[7] := GasSlicesSRV;
    SRVs[8] := AllChimneysSRV;
    SRVs[9] := ShutterTrajSRV;
    SRVs[10] := HolderTrajSRV;
    SRVs[11] := ProbesSRV;
    SRVs[12] := MasksSRV;
    SRVs[13] := MaskSdfSRV;
    UAVs[0] := GridAccumUAV;
    UAVs[1] := BladePacketsUAV;
    UAVs[2] := ProbeAccumUAV;
    UAVs[3] := MaskPacketsUAV;
    try

    NoCI := nil;
    if not HasGas then
      ChunkSize := CHUNK_VACUUM
    else if TotalGasP > 2.0 then
      ChunkSize := CHUNK_GAS_HIGH
    else
      ChunkSize := CHUNK_GAS_LOW;

    Pass2StartPct := BatchStartPct;
    if HasGas and (AConfig.RarefactionAlpha > 0.0) then
    begin
      Pass1EndPct := BatchStartPct + Round(0.15 * (BatchEndPct - BatchStartPct));
      Pass2StartPct := Pass1EndPct;
      Pass1Particles := Min(AConfig.NumParticles, Int64(PASS1_MAX_PARTICLES));
      for RarefPass := 0 to 1 do
      begin
        SeedBatch := DeriveStreamSeed(AConfig.Seed xor UInt64($A5A55A5A00000001),
          UInt64(BatchIdx) * 4 + UInt64(RarefPass));
        ParamsCB.SeedLo := UINT(SeedBatch and $FFFFFFFF);
        ParamsCB.SeedHi := UINT(SeedBatch shr 32);
        ParamsCB.IsPass1 := 1;
        if RarefPass = 0 then
          DispatchSources(Pass1Particles, BatchStartPct, (BatchStartPct + Pass1EndPct) div 2,
            BatchLabel + ' (rarefaction)')
        else
          DispatchSources(Pass1Particles, (BatchStartPct + Pass1EndPct) div 2, Pass1EndPct,
            BatchLabel + ' (rarefaction)');
        if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
        begin
          Cancelled := True;
          Break;
        end;

        FCtx.ClearState;
        FCtx.CopyResource(GridAccumStage, GridAccumBuf);
        Check(FCtx.Map(GridAccumStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(pass1)');
        try
          SetLength(AccumHost, GridAccumWordCount);
          Move(Mapped.pData^, AccumHost[0], GridAccumWordCount * SizeOf(UInt32));
        finally
          FCtx.Unmap(GridAccumStage, 0);
        end;

        EnergyLossScale := (MaxBatchRate / Pass1Particles) * INV_FIXED_SCALE;
        for I := 0 to NUM_Z_SLICES - 1 do
        begin
          K := (EnergyLossSlotBase + I) * 2;
          RawU64 := UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32);
          K := (EnergyLossSlotBase + NUM_Z_SLICES + I) * 2;
          GainU64 := UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32);
          EnergyLossSlices[I] := (Double(RawU64) - Double(GainU64)) * EnergyLossScale;
        end;
        ApplyRossnagelProfile(EnergyLossSlices, MaxLiftZ, GasTempK, AConfig.RarefactionAlpha,
          GasSigmaV0, GasTempSlices, GasSigmaVBound);
        for I := 0 to NUM_Z_SLICES - 1 do
        begin
          Result.GasTempProfileK[I] := GasTempSlices[I];
          GasTempSlicesF[I] := Single(GasTempSlices[I]);
        end;
        FCtx.UpdateSubresource(GasSlicesBuf, 0, nil, @GasTempSlicesF[0], 0, 0);
        FCtx.UpdateSubresource(GridAccumBuf, 0, nil, @ZeroAccum[0], 0, 0);

        ParamsCB.GasSigmaVBound0 := Single(GasSigmaVBound[0]);
        ParamsCB.GasSigmaVBound1 := Single(GasSigmaVBound[1]);
        ParamsCB.GasSigmaVBound2 := Single(GasSigmaVBound[2]);
      end;
      if Cancelled then
        Break;
    end
    else
    begin
      for I := 0 to NUM_Z_SLICES - 1 do
        Result.GasTempProfileK[I] := GasTempK;
    end;

    SeedBatch := DeriveStreamSeed(AConfig.Seed, UInt64(BatchIdx));
    ParamsCB.SeedLo := UINT(SeedBatch and $FFFFFFFF);
    ParamsCB.SeedHi := UINT(SeedBatch shr 32);
    ParamsCB.IsPass1 := 0;
    DispatchSources(AConfig.NumParticles, Pass2StartPct, BatchEndPct, BatchLabel);
    if (AConfig.CancelFlag <> nil) and (TInterlocked.CompareExchange(AConfig.CancelFlag^, 0, 0) <> 0) then
    begin
      Cancelled := True;
      Break;
    end;

    FCtx.ClearState;

    FCtx.CopyResource(GridAccumStage, GridAccumBuf);
    Check(FCtx.Map(GridAccumStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(gridaccum)');
    try
      SetLength(AccumHost, GridAccumWordCount);
      Move(Mapped.pData^, AccumHost[0], GridAccumWordCount * SizeOf(UInt32));
    finally
      FCtx.Unmap(GridAccumStage, 0);
    end;

    RawU64 := UInt64(AccumHost[CollisionSlot]) or (UInt64(AccumHost[CollisionSlot + 1]) shl 32);
    Result.TotalGasCollisions := Result.TotalGasCollisions + Int64(RawU64);
    RawU64 := UInt64(AccumHost[SubstrateHitSlot]) or (UInt64(AccumHost[SubstrateHitSlot + 1]) shl 32);
    BatchSubstrateHits := Int64(RawU64);
    Result.TotalSubstrateHits := Result.TotalSubstrateHits + BatchSubstrateHits;
    RawU64 := UInt64(AccumHost[TruncatedSlot]) or (UInt64(AccumHost[TruncatedSlot + 1]) shl 32);
    Result.TruncatedParticles := Result.TruncatedParticles + Int64(RawU64);
    TotalLaunchedParticles := TotalLaunchedParticles + Int64(NumBatchSrc) * AConfig.NumParticles;

    BatchScale := (MaxBatchRate / AConfig.NumParticles) * INV_FIXED_SCALE;

    if NumProbes > 0 then
    begin
      FCtx.CopyResource(ProbeAccumStage, ProbeAccumBuf);
      Check(FCtx.Map(ProbeAccumStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(probeaccum)');
      try
        SetLength(ProbeHostArr, ProbeAccumWordCount);
        Move(Mapped.pData^, ProbeHostArr[0], ProbeAccumWordCount * SizeOf(UInt32));
      finally
        FCtx.Unmap(ProbeAccumStage, 0);
      end;
      for P := 0 to NumProbes - 1 do
        for S := 0 to NumSpecies - 1 do
        begin
          PairBase64 := (Int64(P) * Int64(NumSpecies) + Int64(S)) * Int64(PROBE_STRIDE);
          PairWordBase := PairBase64 * 2;
          RawU64 := UInt64(ProbeHostArr[PairWordBase]) or (UInt64(ProbeHostArr[PairWordBase + 1]) shl 32);
          if RawU64 = 0 then
            Continue;
          ProbeFluxVal := Double(RawU64) * BatchScale;
          TotalProbeFlux[P][S] := TotalProbeFlux[P][S] + ProbeFluxVal;
          RawU64 := UInt64(ProbeHostArr[PairWordBase + 2]) or (UInt64(ProbeHostArr[PairWordBase + 3]) shl 32);
          TotalProbeE[P][S] := TotalProbeE[P][S] + Double(RawU64) * BatchScale;
          RawU64 := UInt64(ProbeHostArr[PairWordBase + 4]) or (UInt64(ProbeHostArr[PairWordBase + 5]) shl 32);
          TotalProbePol[P][S] := TotalProbePol[P][S] + Double(RawU64) * BatchScale;
          K := Integer(PairWordBase + 6);
          for I := 0 to PROBE_TOTAL_BINS - 1 do
          begin
            RawU64 := UInt64(ProbeHostArr[K]) or (UInt64(ProbeHostArr[K + 1]) shl 32);
            if RawU64 <> 0 then
              TotalProbeCounts[P][S][I] := TotalProbeCounts[P][S][I] + Double(RawU64) * BatchScale;
            Inc(K, 2);
          end;
        end;
    end;

    SetLength(BatchFluxBySpecies, NumSpecies);
    for S := 0 to NumSpecies - 1 do
      SetLength(BatchFluxBySpecies[S], NumCells);
    SetLength(BatchSourceMetalFlux, NumBatchSrc);
    for J := 0 to NumBatchSrc - 1 do
      SetLength(BatchSourceMetalFlux[J], NumCells);
    SetLength(BatchResputter, NumCells);
    SetLength(BatchSumFlux, NumCells);
    SetLength(BatchSumEnergy, NumCells);
    SetLength(BatchSumPolar, NumCells);
    SetLength(BatchSumMomentum, NumCells);

    for I := 0 to NumCells - 1 do
    begin
      SlotBase := I * GridStride;
      for S := 0 to NumSpecies - 1 do
      begin
        K := (SlotBase + S) * 2;
        RawU64 := UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32);
        BatchFluxBySpecies[S][I] := Double(RawU64) * BatchScale;
      end;
      for J := 0 to NumBatchSrc - 1 do
      begin
        K := (SlotBase + NumSpecies + J) * 2;
        RawU64 := UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32);
        BatchSourceMetalFlux[J][I] := Double(RawU64) * BatchScale;
      end;
      SumSlotBase := SlotBase + NumSpecies + NumBatchSrc;
      K := (SumSlotBase + 0) * 2;
      BatchSumFlux[I] := Double(UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32)) * BatchScale;
      K := (SumSlotBase + 1) * 2;
      BatchSumEnergy[I] := Double(UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32)) * BatchScale;
      K := (SumSlotBase + 2) * 2;
      BatchSumPolar[I] := Double(UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32)) * BatchScale;
      K := (SumSlotBase + 3) * 2;
      BatchSumMomentum[I] := Double(UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32)) * BatchScale;
      if AConfig.IncludeResputtering then
      begin
        K := (SumSlotBase + 4) * 2;
        BatchResputter[I] := Double(UInt64(AccumHost[K]) or (UInt64(AccumHost[K + 1]) shl 32)) * BatchScale;
      end;
    end;

    EstBatchHits := Double(BatchSubstrateHits);

    if AConfig.SubstrateMotion = smRotate then
    begin
      UseAzimuthal := True;
      StaticTargetHits := 0.0;
    end
    else if AConfig.Geometry.BladeEnabled or (Length(AConfig.Geometry.Masks) > 0) or (EstBatchHits <= 0.0) then
    begin
      UseAzimuthal := False;
      StaticTargetHits := 0.0;
    end
    else
    begin
      SetLength(BatchPoses, Length(AConfig.Sources));
      for J := 0 to High(AConfig.Sources) do
        BatchPoses[J] := AConfig.Sources[J].Pose;
      BatchAxisymmetric := IsAxisymmetricStaticBatch(AConfig.Geometry, BatchPoses);
      case AConfig.StaticFilterMode of
        sfmOff:
          begin
            UseAzimuthal := False;
            StaticTargetHits := 0.0;
          end;
        sfmAdaptiveLight:
          begin
            UseAzimuthal := False;
            StaticTargetHits := 80.0;
          end;
        sfmAdaptiveStrong:
          begin
            UseAzimuthal := False;
            StaticTargetHits := 6000.0;
          end;
        sfmAxisymmetricAuto:
          begin
            UseAzimuthal := BatchAxisymmetric;
            if UseAzimuthal then
              StaticTargetHits := 0.0
            else
              StaticTargetHits := 80.0;
          end;
        sfmBoth:
          begin
            UseAzimuthal := BatchAxisymmetric;
            if UseAzimuthal then
              StaticTargetHits := 0.0
            else
              StaticTargetHits := 6000.0;
          end;
      else
        UseAzimuthal := False;
        StaticTargetHits := 80.0;
      end;
    end;

    LastUseAzimuthal := UseAzimuthal;
    LastStaticTargetHits := StaticTargetHits;
    if UseAzimuthal then
    begin
      for S := 0 to NumSpecies - 1 do
        AzimuthallyAverageGrid(BatchFluxBySpecies[S], GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      for J := 0 to NumBatchSrc - 1 do
        AzimuthallyAverageGrid(BatchSourceMetalFlux[J], GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      if AConfig.IncludeResputtering then
        AzimuthallyAverageGrid(BatchResputter, GridNx, GridNy,
          AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      AzimuthallyAverageGrid(BatchSumFlux, GridNx, GridNy,
        AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      AzimuthallyAverageGrid(BatchSumEnergy, GridNx, GridNy,
        AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      AzimuthallyAverageGrid(BatchSumPolar, GridNx, GridNy,
        AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
      AzimuthallyAverageGrid(BatchSumMomentum, GridNx, GridNy,
        AConfig.Geometry.SubstrateWidthXMm, AConfig.Geometry.SubstrateWidthYMm, EstBatchHits);
    end
    else if StaticTargetHits > 0.0 then
    begin
      HitsPerCell := EstBatchHits / NumCells;
      for S := 0 to NumSpecies - 1 do
        SmoothStaticGridAdaptive(BatchFluxBySpecies[S], GridNx, GridNy, HitsPerCell, StaticTargetHits);
      for J := 0 to NumBatchSrc - 1 do
        SmoothStaticGridAdaptive(BatchSourceMetalFlux[J], GridNx, GridNy, HitsPerCell, StaticTargetHits);
      if AConfig.IncludeResputtering then
        SmoothStaticGridAdaptive(BatchResputter, GridNx, GridNy, HitsPerCell, StaticTargetHits);
      SmoothStaticGridAdaptive(BatchSumFlux, GridNx, GridNy, HitsPerCell, StaticTargetHits);
      SmoothStaticGridAdaptive(BatchSumEnergy, GridNx, GridNy, HitsPerCell, StaticTargetHits);
      SmoothStaticGridAdaptive(BatchSumPolar, GridNx, GridNy, HitsPerCell, StaticTargetHits);
      SmoothStaticGridAdaptive(BatchSumMomentum, GridNx, GridNy, HitsPerCell, StaticTargetHits);
    end;

    for S := 0 to NumSpecies - 1 do
      for I := 0 to NumCells - 1 do
        Result.FluxBySpecies[S][I] := Result.FluxBySpecies[S][I] +
          BatchFluxBySpecies[S][I] * InvCellArea;

    SumFactorWeight := 0.0;
    SumThetaM := 0.0;
    SumThetaO := 0.0;
    SumThetaN := 0.0;
    SumScaleNet := 0.0;

    for I := 0 to NumCells - 1 do
    begin
      if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
        CellHasFactor[I] := False;
      SumFluxAll[I] := SumFluxAll[I] + BatchSumFlux[I];
      SumEnergyFlux[I] := SumEnergyFlux[I] + BatchSumEnergy[I];
      SumPolarFlux[I] := SumPolarFlux[I] + BatchSumPolar[I];
      SumMomentumFlux[I] := SumMomentumFlux[I] + BatchSumMomentum[I];

      BatchMetalTot := 0.0;
      BatchCompMetalFrac := 0.0;
      DemandO := 0.0;
      DemandN := 0.0;
      AlphaO := 0.0;
      AlphaN := 0.0;
      for J := 0 to NumBatchSrc - 1 do
      begin
        GrossMetal := BatchSourceMetalFlux[J][I] * InvCellArea;
        if GrossMetal > 0.0 then
        begin
          BatchMetalTot := BatchMetalTot + GrossMetal;
          BatchCompMetalFrac := BatchCompMetalFrac + GrossMetal * BatchSources[J].CompoundMetalFrac;
          DemandO := DemandO + GrossMetal * BatchSources[J].StoichRatioO;
          DemandN := DemandN + GrossMetal * BatchSources[J].StoichRatioN;
          AlphaO := AlphaO + GrossMetal * BatchSources[J].AlphaWallO;
          AlphaN := AlphaN + GrossMetal * BatchSources[J].AlphaWallN;
        end;
      end;

      if BatchMetalTot > 0.0 then
      begin
        BatchCompMetalFrac := BatchCompMetalFrac / BatchMetalTot;
        AlphaO := AlphaO / BatchMetalTot;
        AlphaN := AlphaN / BatchMetalTot;

        BatchOFlux := 0.0;
        BatchNFlux := 0.0;
        for S := 0 to NumSpecies - 1 do
        begin
          if AllSpecies[S].IsReactiveO then
            BatchOFlux := BatchOFlux + BatchFluxBySpecies[S][I] * InvCellArea
          else if AllSpecies[S].IsReactiveN then
            BatchNFlux := BatchNFlux + BatchFluxBySpecies[S][I] * InvCellArea;
        end;

        SupplyO := 2.0 * AlphaO * GasFluxO2Mm2 + BatchOFlux;
        SupplyN := 2.0 * AlphaN * GasFluxN2Mm2 + BatchNFlux;

        if DemandO > 0.0 then
          RatioO := SupplyO / DemandO
        else
          RatioO := 0.0;
        if DemandN > 0.0 then
          RatioN := SupplyN / DemandN
        else
          RatioN := 0.0;

        ThetaO := RatioO / (1.0 + RatioO + RatioN);
        ThetaN := RatioN / (1.0 + RatioO + RatioN);
        ThetaM := Max(0.0, 1.0 - ThetaO - ThetaN);

        if AConfig.IncludeResputtering then
        begin
          BatchRawResput := BatchResputter[I] * InvCellArea;
          BatchResput := BatchRawResput * BatchCompMetalFrac;
        end
        else
        begin
          BatchRawResput := 0.0;
          BatchResput := 0.0;
        end;

        NetBatchMetal := Max(0.0, BatchMetalTot - BatchResput);
        ScaleNet := NetBatchMetal / BatchMetalTot;

        DeltaH := 0.0;
        GrossDeltaH := 0.0;
        for J := 0 to NumBatchSrc - 1 do
        begin
          GrossMetal := BatchSourceMetalFlux[J][I] * InvCellArea;
          if GrossMetal > 0.0 then
          begin
            VmEff := ThetaM * BatchSources[J].VmMetalCm3Mol +
              ThetaO * BatchSources[J].VmOxideCm3Mol +
              ThetaN * BatchSources[J].VmNitrideCm3Mol;
            AtomVolEff := (VmEff / AVOGADRO) * 1.0e10;
            GrossDeltaH := GrossDeltaH + GrossMetal * DepTimeSec * AtomVolEff;
            LayerDeltaH := (GrossMetal * ScaleNet) * DepTimeSec * AtomVolEff;
            DeltaH := DeltaH + LayerDeltaH;
            Result.SourceThicknessAngstrom[BatchStart + J][I] :=
              Result.SourceThicknessAngstrom[BatchStart + J][I] + LayerDeltaH;
          end;
        end;

        if AConfig.AllowSubstrateEtching and AConfig.IncludeResputtering and
           (AConfig.SubstrateAtomVolA3 > 0.0) and (BatchResput > BatchMetalTot) then
        begin
          ExcessFilmThick := ((BatchResput - BatchMetalTot) / BatchMetalTot) * GrossDeltaH;
          PriorFilm := Max(0.0, Result.ThicknessAngstrom[I]);
          ErodedPrior := Min(PriorFilm, ExcessFilmThick);
          if ExcessFilmThick > 1.0e-30 then
            RemSubFrac := ((ExcessFilmThick - ErodedPrior) / ExcessFilmThick) *
              (1.0 - BatchMetalTot / BatchResput)
          else
            RemSubFrac := 0.0;
          SubEtchThick := 0.0;
          if RemSubFrac > 0.0 then
          begin
            if BatchSumFlux[I] > 0.0 then
              RefE := Max(100.0, BatchSumEnergy[I] / BatchSumFlux[I])
            else
              RefE := 200.0;
            YieldFilm := ComputeYamamuraResputterYield(18, 39.948,
              FilmZRef, FilmMassRef, FilmUsRef, RefE, 0.0);
            YieldSub := ComputeYamamuraResputterYield(18, 39.948,
              AConfig.SubstrateZ, AConfig.SubstrateMassAmu, AConfig.SubstrateUsEv, RefE, 0.0);
            if YieldFilm > 1.0e-12 then
              YieldRatio := EnsureRange(YieldSub / YieldFilm, 0.1, 20.0)
            else
              YieldRatio := 1.0;
            SubEtchThick := (RemSubFrac * BatchRawResput * YieldRatio) * DepTimeSec * AConfig.SubstrateAtomVolA3;
          end;
          TotalNegDelta := -(ErodedPrior + SubEtchThick);
          DeltaH := DeltaH + TotalNegDelta;
          for J := 0 to NumBatchSrc - 1 do
          begin
            GrossMetal := BatchSourceMetalFlux[J][I] * InvCellArea;
            if GrossMetal > 0.0 then
              Result.SourceThicknessAngstrom[BatchStart + J][I] :=
                Result.SourceThicknessAngstrom[BatchStart + J][I] +
                TotalNegDelta * (GrossMetal / BatchMetalTot);
          end;
        end;

        Result.ThicknessAngstrom[I] := Result.ThicknessAngstrom[I] + DeltaH;
        AccDepFlux[I] := AccDepFlux[I] + NetBatchMetal * CellAreaMm2;
        AccThetaOWeighted[I] := AccThetaOWeighted[I] + ThetaO * BatchMetalTot;
        AccThetaNWeighted[I] := AccThetaNWeighted[I] + ThetaN * BatchMetalTot;

        if AConfig.RecordBladePackets or AConfig.RecordMaskPackets then
        begin
          CellHasFactor[I] := True;
          CellThetaM[I] := ThetaM;
          CellThetaO[I] := ThetaO;
          CellThetaN[I] := ThetaN;
          CellScaleNet[I] := ScaleNet;
          SumFactorWeight := SumFactorWeight + BatchMetalTot;
          SumThetaM := SumThetaM + ThetaM * BatchMetalTot;
          SumThetaO := SumThetaO + ThetaO * BatchMetalTot;
          SumThetaN := SumThetaN + ThetaN * BatchMetalTot;
          SumScaleNet := SumScaleNet + ScaleNet * BatchMetalTot;
        end;
      end;
    end;

    if AConfig.RecordMaskPackets and (NumMasksCompiled > 0) and (MaskPacketsStage <> nil) then
    begin
      for J := 0 to NumBatchSrc - 1 do
      begin
        MaskSrcCnt := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 0]);
        MaskHitTot := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 1]);
        MaskOvTot := Integer(AccumHost[MaskCounterBaseWord + J * 3 + 2]);
        Result.MaskPacketTotalDepositHits := Result.MaskPacketTotalDepositHits + MaskHitTot;
        Result.MaskCrossingOverflowCount := Result.MaskCrossingOverflowCount + MaskOvTot;
        MaskRecCnt := Min(MaskSrcCnt, MaxMaskPacketsPerSrc);
        if MaskRecCnt <= 0 then
          Continue;
        if MaskHitTot > MaskRecCnt then
          MaskRescale := Double(MaskHitTot) / Double(MaskRecCnt)
        else
          MaskRescale := 1.0;

        FillChar(Box, SizeOf(Box), 0);
        Box.left := UINT(J * MaxMaskPacketsPerSrc * SizeOf(TGpuMaskPacketRec));
        Box.right := UINT((J * MaxMaskPacketsPerSrc + MaskRecCnt) * SizeOf(TGpuMaskPacketRec));
        Box.bottom := 1;
        Box.back := 1;
        FCtx.CopySubresourceRegion(MaskPacketsStage, 0, 0, 0, 0, MaskPacketsBuf, 0, @Box);
        Check(FCtx.Map(MaskPacketsStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(maskpackets)');
        try
          SetLength(MaskPktHost, MaskRecCnt);
          Move(Mapped.pData^, MaskPktHost[0], MaskRecCnt * SizeOf(TGpuMaskPacketRec));
        finally
          FCtx.Unmap(MaskPacketsStage, 0);
        end;

        if SumFactorWeight > 0.0 then
        begin
          MeanThetaM := SumThetaM / SumFactorWeight;
          MeanThetaO := SumThetaO / SumFactorWeight;
          MeanThetaN := SumThetaN / SumFactorWeight;
        end
        else
        begin
          MeanThetaM := 1.0;
          MeanThetaO := 0.0;
          MeanThetaN := 0.0;
        end;

        NonMetalVolMm2 := (MaxBatchRate / AConfig.NumParticles) * DepTimeSec *
          ((BatchSources[J].VmMetalCm3Mol * BatchSources[J].CompoundMetalFrac) / AVOGADRO) * 1.0e10;
        MaskOutOffset := Length(Result.MaskPackets);
        SetLength(Result.MaskPackets, MaskOutOffset + MaskRecCnt);
        for K := 0 to MaskRecCnt - 1 do
        begin
          MaskPktOut := Default(TMaskHitPacket);
          MaskPktOut.SubX := MaskPktHost[K].SubX;
          MaskPktOut.SubY := MaskPktHost[K].SubY;
          MaskPktOut.Meta := MaskPktHost[K].Meta;
          MaskPktOut.PackedMaskIdx := MaskPktHost[K].PackedMaskIdx;
          MaskPktOut.U[0] := MaskPktHost[K].U0; MaskPktOut.U[1] := MaskPktHost[K].U1;
          MaskPktOut.U[2] := MaskPktHost[K].U2; MaskPktOut.U[3] := MaskPktHost[K].U3;
          MaskPktOut.V[0] := MaskPktHost[K].V0; MaskPktOut.V[1] := MaskPktHost[K].V1;
          MaskPktOut.V[2] := MaskPktHost[K].V2; MaskPktOut.V[3] := MaskPktHost[K].V3;

          if ((MaskPktHost[K].Meta shr 24) and $FF) = 0 then
          begin
            XSub := Double(MaskPktHost[K].SubX);
            YSub := Double(MaskPktHost[K].SubY);
            LocThetaM := MeanThetaM;
            LocThetaO := MeanThetaO;
            LocThetaN := MeanThetaN;
            if (XSub >= -HalfWx) and (XSub <= HalfWx) and (YSub >= -HalfWy) and (YSub <= HalfWy) then
            begin
              Ix := Floor((XSub + HalfWx) * InvDx);
              Iy := Floor((YSub + HalfWy) * InvDy);
              if Ix >= GridNx then Ix := GridNx - 1;
              if Iy >= GridNy then Iy := GridNy - 1;
              if (Ix >= 0) and (Iy >= 0) and CellHasFactor[Iy * GridNx + Ix] then
              begin
                LocThetaM := CellThetaM[Iy * GridNx + Ix];
                LocThetaO := CellThetaO[Iy * GridNx + Ix];
                LocThetaN := CellThetaN[Iy * GridNx + Ix];
              end;
            end;
            if BatchSources[J].VmMetalCm3Mol > 0.0 then
            begin
              VmEff := LocThetaM * BatchSources[J].VmMetalCm3Mol +
                LocThetaO * BatchSources[J].VmOxideCm3Mol +
                LocThetaN * BatchSources[J].VmNitrideCm3Mol;
              PacketFactor := VmEff / BatchSources[J].VmMetalCm3Mol;
            end
            else
              PacketFactor := 1.0;
            MaskWeightScale := PacketFactor * InvCellArea * MaskRescale;
          end
          else
            MaskWeightScale := NonMetalVolMm2 * InvCellArea * MaskRescale;

          MaskPktOut.WeightA := Single(Double(MaskPktHost[K].WeightA) * MaskWeightScale);
          Result.MaskPackets[MaskOutOffset + K] := MaskPktOut;
        end;
      end;
    end;

    if AConfig.RecordBladePackets and AConfig.Geometry.BladeEnabled then
    begin
      if UInt64(AccumHost[PacketCounterSlot]) > UInt64(MaxBladePackets) then
        raise EGpuTransportError.CreateFmt('Blade packet buffer overflow (%u > %d)',
          [AccumHost[PacketCounterSlot], MaxBladePackets]);
      RawPktCount := Integer(AccumHost[PacketCounterSlot]);
      if RawPktCount > 0 then
      begin
        FillChar(Box, SizeOf(Box), 0);
        Box.left := 0;
        Box.right := UINT(RawPktCount * SizeOf(TGpuBladePacketRec));
        Box.bottom := 1;
        Box.back := 1;
        FCtx.CopySubresourceRegion(BladePacketsStage, 0, 0, 0, 0, BladePacketsBuf, 0, @Box);
        Check(FCtx.Map(BladePacketsStage, 0, D3D11_MAP_READ, 0, Mapped), 'Map(bladepackets)');
        try
          SetLength(PktHost, RawPktCount);
          Move(Mapped.pData^, PktHost[0], RawPktCount * SizeOf(TGpuBladePacketRec));
        finally
          FCtx.Unmap(BladePacketsStage, 0);
        end;

        for S := 0 to NumSpecies - 1 do
        begin
          SpecVmM[S] := 0.0;
          SpecVmO[S] := 0.0;
          SpecVmN[S] := 0.0;
        end;
        for J := 0 to NumBatchSrc - 1 do
          for K := 0 to High(BatchSources[J].Channels) do
            if BatchSources[J].Channels[K].IsDepositingMetal then
            begin
              SpIdx := BatchSources[J].Channels[K].SpeciesIdx;
              if (SpIdx >= 0) and (SpIdx < NumSpecies) then
              begin
                SpecVmM[SpIdx] := BatchSources[J].VmMetalCm3Mol;
                SpecVmO[SpIdx] := BatchSources[J].VmOxideCm3Mol;
                SpecVmN[SpIdx] := BatchSources[J].VmNitrideCm3Mol;
              end;
            end;

        if SumFactorWeight > 0.0 then
        begin
          MeanThetaM := SumThetaM / SumFactorWeight;
          MeanThetaO := SumThetaO / SumFactorWeight;
          MeanThetaN := SumThetaN / SumFactorWeight;
          MeanScaleNet := SumScaleNet / SumFactorWeight;
        end
        else
        begin
          MeanThetaM := 1.0;
          MeanThetaO := 0.0;
          MeanThetaN := 0.0;
          MeanScaleNet := 1.0;
        end;

        PrevLen := Length(Result.BladePackets);
        SetLength(Result.BladePackets, PrevLen + RawPktCount);
        GapZ := Max(0.0, AConfig.Geometry.BladeGapZMm);

        for K := 0 to RawPktCount - 1 do
        begin
          GpuPkt := PktHost[K];
          LocThetaM := MeanThetaM;
          LocThetaO := MeanThetaO;
          LocThetaN := MeanThetaN;
          LocScaleNet := MeanScaleNet;

          if GpuPkt.Vz < -1.0e-12 then
          begin
            VzAbs := Abs(Double(GpuPkt.Vz));
            DtGap := GapZ / VzAbs;
            XSub := Double(GpuPkt.Xb) + Double(GpuPkt.Vx) * DtGap;
            YSub := Double(GpuPkt.Yb) + Double(GpuPkt.Vy) * DtGap;
            if (XSub >= -HalfWx) and (XSub <= HalfWx) and
               (YSub >= -HalfWy) and (YSub <= HalfWy) then
            begin
              Ix := Floor((XSub + HalfWx) * InvDx);
              Iy := Floor((YSub + HalfWy) * InvDy);
              if Ix >= GridNx then Ix := GridNx - 1;
              if Iy >= GridNy then Iy := GridNy - 1;
              if (Ix >= 0) and (Iy >= 0) then
              begin
                CellIdx := Iy * GridNx + Ix;
                if CellHasFactor[CellIdx] then
                begin
                  LocThetaM := CellThetaM[CellIdx];
                  LocThetaO := CellThetaO[CellIdx];
                  LocThetaN := CellThetaN[CellIdx];
                  LocScaleNet := CellScaleNet[CellIdx];
                end;
              end;
            end;
          end;

          SpIdx := Integer(GpuPkt.SpeciesIdx);
          if (SpIdx >= 0) and (SpIdx < NumSpecies) and (SpecVmM[SpIdx] > 0.0) then
          begin
            VmEff := LocThetaM * SpecVmM[SpIdx] +
              LocThetaO * SpecVmO[SpIdx] +
              LocThetaN * SpecVmN[SpIdx];
            PacketFactor := (VmEff / SpecVmM[SpIdx]) * LocScaleNet;
          end
          else
            PacketFactor := LocScaleNet;

          CpuPkt.Xb := GpuPkt.Xb;
          CpuPkt.Yb := GpuPkt.Yb;
          CpuPkt.Vx := GpuPkt.Vx;
          CpuPkt.Vy := GpuPkt.Vy;
          CpuPkt.Vz := GpuPkt.Vz;
          CpuPkt.EnergyEv := GpuPkt.EnergyEv;
          CpuPkt.SpeciesIdx := Byte(GpuPkt.SpeciesIdx and $FF);
          CpuPkt.Weight := Single(Double(GpuPkt.Weight) * PacketFactor);
          Result.BladePackets[PrevLen + K] := CpuPkt;
        end;
      end;
    end;

    finally
      FCtx.ClearState;
      for I := 0 to High(SRVs) do
        SRVs[I] := nil;
      for I := 0 to High(UAVs) do
        UAVs[I] := nil;
      SourcesSRV := nil;
      ChannelsSRV := nil;
      RacetrackSRV := nil;
      AllChimneysSRV := nil;
      ShutterTrajSRV := nil;
      HolderTrajSRV := nil;
      SourcesBuf := nil;
      ChannelsBuf := nil;
      RacetrackBuf := nil;
      AllChimneysBuf := nil;
      ShutterTrajBuf := nil;
      HolderTrajBuf := nil;
      GridAccumUAV := nil;
      BladePacketsUAV := nil;
      GridAccumBuf := nil;
      GridAccumStage := nil;
      BladePacketsBuf := nil;
      BladePacketsStage := nil;
      MasksSRV := nil;
      MaskSdfSRV := nil;
      MaskPacketsUAV := nil;
      MasksBuf := nil;
      MaskSdfBuf := nil;
      MaskPacketsBuf := nil;
      MaskPacketsStage := nil;
    end;
  end;

  ProbesSRV := nil;
  ProbesBuf := nil;
  ProbeAccumUAV := nil;
  ProbeAccumBuf := nil;
  ProbeAccumStage := nil;

  for I := 0 to NumCells - 1 do
  begin
    if SumFluxAll[I] > 0.0 then
    begin
      Result.MeanEnergyEv[I] := SumEnergyFlux[I] / SumFluxAll[I];
      Result.MeanPolarRad[I] := SumPolarFlux[I] / SumFluxAll[I];
    end;
    if AccDepFlux[I] > 0.0 then
    begin
      Result.DepEnergyPerAtomEv[I] := SumEnergyFlux[I] / AccDepFlux[I];
      Result.PeeningMomentumPStar[I] := SumMomentumFlux[I] / AccDepFlux[I];
    end;
    GrossMetal := 0.0;
    for S := 0 to NumSpecies - 1 do
      if AllSpecies[S].IsDepositingMetal then
        GrossMetal := GrossMetal + Result.FluxBySpecies[S][I];
    if GrossMetal > 0.0 then
    begin
      Result.SubstrateThetaO[I] := EnsureRange(AccThetaOWeighted[I] / GrossMetal, 0.0, 1.0);
      Result.SubstrateThetaN[I] := EnsureRange(AccThetaNWeighted[I] / GrossMetal, 0.0, 1.0);
    end;
  end;

  if NumProbes > 0 then
  begin
    SetLength(Result.Probe3DEad, NumProbes);
    for P := 0 to NumProbes - 1 do
    begin
      Result.Probe3DEad[P].Name := AConfig.MdProbes[P].Name;
      Result.Probe3DEad[P].XMm := AConfig.MdProbes[P].XMm;
      Result.Probe3DEad[P].YMm := AConfig.MdProbes[P].YMm;
      Result.Probe3DEad[P].RadiusMm := AConfig.MdProbes[P].RadiusMm;
      Result.Probe3DEad[P].NumEnergyBins := PROBE_E_BINS;
      Result.Probe3DEad[P].NumPolarBins := PROBE_THETA_BINS;
      Result.Probe3DEad[P].NumAzimuthBins := PROBE_PHI_BINS;

      SetLength(Result.Probe3DEad[P].EnergyEdgesEv, PROBE_E_BINS + 1);
      Result.Probe3DEad[P].EnergyEdgesEv[0] := 0.0;
      for I := 1 to PROBE_E_BINS do
        Result.Probe3DEad[P].EnergyEdgesEv[I] := PROBE_E_MIN_EV *
          Power(PROBE_E_MAX_EV / PROBE_E_MIN_EV, (I - 1) / (PROBE_E_BINS - 1));
      SetLength(Result.Probe3DEad[P].PolarEdgesRad, PROBE_THETA_BINS + 1);
      for I := 0 to PROBE_THETA_BINS do
        Result.Probe3DEad[P].PolarEdgesRad[I] := (0.5 * Pi) * (I / PROBE_THETA_BINS);
      SetLength(Result.Probe3DEad[P].AzimuthEdgesRad, PROBE_PHI_BINS + 1);
      for I := 0 to PROBE_PHI_BINS do
        Result.Probe3DEad[P].AzimuthEdgesRad[I] := -Pi + (2.0 * Pi) * (I / PROBE_PHI_BINS);

      ProbeAreaMm2 := Pi * Sqr(Max(1.0e-6, AConfig.MdProbes[P].RadiusMm));
      SetLength(Result.Probe3DEad[P].Species, NumSpecies);
      for S := 0 to NumSpecies - 1 do
      begin
        Result.Probe3DEad[P].Species[S].SpeciesName := AllSpecies[S].Name;
        Result.Probe3DEad[P].Species[S].Kind := AllSpecies[S].Kind;
        Result.Probe3DEad[P].Species[S].MassAmu := AllSpecies[S].MassAmu;
        Result.Probe3DEad[P].Species[S].ChargeSign := AllSpecies[S].ChargeSign;
        Result.Probe3DEad[P].Species[S].FluxMm2S := TotalProbeFlux[P][S] / ProbeAreaMm2;
        if TotalProbeFlux[P][S] > 0.0 then
        begin
          Result.Probe3DEad[P].Species[S].MeanEnergyEv := TotalProbeE[P][S] / TotalProbeFlux[P][S];
          Result.Probe3DEad[P].Species[S].MeanPolarRad := TotalProbePol[P][S] / TotalProbeFlux[P][S];
        end;
        SetLength(Result.Probe3DEad[P].Species[S].Counts3D, PROBE_TOTAL_BINS);
        for I := 0 to PROBE_TOTAL_BINS - 1 do
          Result.Probe3DEad[P].Species[S].Counts3D[I] := TotalProbeCounts[P][S][I] / ProbeAreaMm2;
      end;
    end;
  end;

  if TotalLaunchedParticles > 0 then
    Result.TruncatedParticleFraction := Double(Result.TruncatedParticles) / Double(TotalLaunchedParticles)
  else
    Result.TruncatedParticleFraction := 0.0;

  if (Result.TotalSubstrateHits > 0) and (NumBatches > 0) and (NumCells > 0) then
  begin
    AvgHitsPerCell := (Double(Result.TotalSubstrateHits) / Double(NumBatches)) / Double(NumCells);
    if LastUseAzimuthal then
      EffHitsPerCell := Max(AvgHitsPerCell,
        (Double(Result.TotalSubstrateHits) / Double(NumBatches)) / Max(1.0, 0.5 * Max(GridNx, GridNy)))
    else if LastStaticTargetHits > 0.0 then
    begin
      if LastStaticTargetHits > 200.0 then
        EffHitsPerCell := Max(AvgHitsPerCell,
          Min(LastStaticTargetHits, (Double(Result.TotalSubstrateHits) / Double(NumBatches)) * 0.16))
      else
        EffHitsPerCell := Max(AvgHitsPerCell,
          Min(LastStaticTargetHits, (Double(Result.TotalSubstrateHits) / Double(NumBatches)) * 0.0625));
    end
    else
      EffHitsPerCell := AvgHitsPerCell;
    Result.McRelStdErrPct := 100.0 / Sqrt(Max(1.0, EffHitsPerCell));
  end
  else
    Result.McRelStdErrPct := 0.0;

  if (not Cancelled) and Assigned(AConfig.OnProgress) then
    AConfig.OnProgress(100, 'GPU transport complete');
  Stopwatch.Stop;
  Result.ElapsedMs := Stopwatch.Elapsed.TotalMilliseconds;
end;

function RunTransportAuto(const AConfig: TTransportConfig; AUseGPU: Boolean;
  out ADeviceUsed, AGpuError: string): TTransportResult;
var
  Adapter, Err: string;
  Eval: TGpuTransportEvaluator;
begin
  if not AUseGPU then
  begin
    ADeviceUsed := 'CPU';
    AGpuError := '';
    Exit(RunTransportMC(AConfig));
  end;

  if AConfig.Geometry.BladeEnabled and AConfig.UseTimeSlicedBlade then
  begin
    ADeviceUsed := 'CPU (time-sliced blade unsupported on GPU)';
    AGpuError := '';
    Exit(RunTransportMC(AConfig));
  end;

  if not TGpuTransportEvaluator.Available(Adapter, Err) then
  begin
    ADeviceUsed := 'CPU';
    AGpuError := Err;
    Exit(RunTransportMC(AConfig));
  end;

  try
    Eval := TGpuTransportEvaluator.Create;
    try
      Result := Eval.RunTransport(AConfig);
      ADeviceUsed := 'GPU: ' + Eval.AdapterName;
      AGpuError := '';
    finally
      Eval.Free;
    end;
  except
    on E: EGpuTransportError do
    begin
      TGpuTransportEvaluator.FLock.Enter;
      try
        TGpuTransportEvaluator.FProbeOK := False;
        TGpuTransportEvaluator.FProbeError := E.Message;
        TGpuTransportEvaluator.FProbeTick := GetTickCount64;
      finally
        TGpuTransportEvaluator.FLock.Leave;
      end;
      ADeviceUsed := 'CPU';
      AGpuError := E.Message;
      Result := RunTransportMC(AConfig);
    end;
  end;
end;

end.
