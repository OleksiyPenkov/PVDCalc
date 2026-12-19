object frameFitView: TframeFitView
  Left = 0
  Top = 0
  Width = 1020
  Height = 660
  TabOrder = 0
  object pgFit: TRzPageControl
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 1014
    Height = 654
    ActivePage = tsCalibration
    Align = alClient
    TabIndex = 0
    TabOrder = 0
    FixedDimension = 19
    object tsCalibration: TRzTabSheet
      Caption = 'Chamber Calibration (LFPSO)'
      object pnlFitTop: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 1004
        Height = 76
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object lblPop: TRzLabel
          Left = 10
          Top = 12
          Width = 60
          Height = 15
          Caption = 'Population:'
          Transparent = True
        end
        object edtLfpsoPop: TRzEdit
          Left = 76
          Top = 8
          Width = 56
          Height = 23
          Text = '24'
          TabOrder = 0
        end
        object lblMaxIter: TRzLabel
          Left = 146
          Top = 12
          Width = 48
          Height = 15
          Caption = 'Max Iter:'
          Transparent = True
        end
        object edtLfpsoMaxIter: TRzEdit
          Left = 200
          Top = 8
          Width = 56
          Height = 23
          Text = '60'
          TabOrder = 1
        end
        object lblTol: TRzLabel
          Left = 270
          Top = 12
          Width = 56
          Height = 15
          Caption = 'Tolerance:'
          Transparent = True
        end
        object edtLfpsoTol: TRzEdit
          Left = 332
          Top = 8
          Width = 76
          Height = 23
          Text = '1e-4'
          TabOrder = 2
        end
        object lblFitParticles: TRzLabel
          Left = 422
          Top = 12
          Width = 68
          Height = 15
          Caption = 'Fit Particles:'
          Transparent = True
        end
        object edtLfpsoParticles: TRzEdit
          Left = 496
          Top = 8
          Width = 78
          Height = 23
          Text = '50000'
          TabOrder = 3
        end
        object lblRelSigma: TRzLabel
          Left = 588
          Top = 12
          Width = 56
          Height = 15
          Caption = 'Rel Sigma:'
          Transparent = True
        end
        object edtLfpsoRelSigma: TRzEdit
          Left = 650
          Top = 8
          Width = 64
          Height = 23
          Text = '0.05'
          TabOrder = 4
        end
        object chkConstriction: TRzCheckBox
          Left = 10
          Top = 44
          Width = 100
          Height = 17
          Caption = 'Constriction'
          Checked = True
          State = cbChecked
          TabOrder = 5
          Transparent = True
        end
        object chkShake: TRzCheckBox
          Left = 120
          Top = 44
          Width = 80
          Height = 17
          Caption = 'Shake'
          Checked = True
          State = cbChecked
          TabOrder = 6
          Transparent = True
        end
        object btnRunFit: TRzButton
          Left = 216
          Top = 40
          Width = 130
          Height = 25
          Caption = 'Run Chamber Fit'
          TabOrder = 7
          OnClick = btnRunFitClick
        end
        object btnApplyFit: TRzButton
          Left = 358
          Top = 40
          Width = 165
          Height = 25
          Caption = 'Apply Calibrated Project'
          Enabled = False
          TabOrder = 8
          OnClick = btnApplyFitClick
        end
      end
      object pnlFitSplitTop: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 85
        Width = 1004
        Height = 185
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        object pnlDatasets: TRzPanel
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 420
          Height = 175
          Align = alLeft
          BorderOuter = fsFlatRounded
          TabOrder = 0
          Transparent = True
          object lblDatasets: TRzLabel
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 410
            Height = 17
            Align = alTop
            Caption = 'Calibration Datasets'
            Font.Charset = DEFAULT_CHARSET
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
          object grdDatasets: TStringGrid
            AlignWithMargins = True
            Left = 5
            Top = 28
            Width = 410
            Height = 142
            Align = alClient
            ColCount = 5
            DefaultRowHeight = 22
            FixedCols = 0
            RowCount = 2
            Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
            TabOrder = 0
            ColWidths = (
              52
              105
              95
              52
              100)
          end
        end
        object splDatasetsBounds: TSplitter
          AlignWithMargins = True
          Left = 431
          Top = 5
          Width = 5
          Height = 175
          Align = alLeft
        end
        object pnlBounds: TRzPanel
          AlignWithMargins = True
          Left = 442
          Top = 5
          Width = 557
          Height = 175
          Align = alClient
          BorderOuter = fsFlatRounded
          TabOrder = 1
          Transparent = True
          object lblBounds: TRzLabel
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 547
            Height = 17
            Align = alTop
            Caption = 'Fit Parameter Bounds'
            Font.Charset = DEFAULT_CHARSET
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
          object grdFitBounds: TStringGrid
            AlignWithMargins = True
            Left = 5
            Top = 28
            Width = 547
            Height = 142
            Align = alClient
            ColCount = 7
            DefaultRowHeight = 22
            FixedCols = 0
            RowCount = 2
            Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
            TabOrder = 0
            ColWidths = (
              52
              130
              48
              72
              72
              72
              60)
          end
        end
      end
      object splFitBottom: TSplitter
        AlignWithMargins = True
        Left = 3
        Top = 276
        Width = 1004
        Height = 5
        Cursor = crVSplit
        Align = alTop
      end
      object pnlFitBottom: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 287
        Width = 1004
        Height = 338
        Align = alClient
        BorderOuter = fsFlatRounded
        TabOrder = 2
        Transparent = True
        object pnlFitConv: TRzPanel
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 672
          Height = 328
          Align = alClient
          DoubleBuffered = True
          ParentDoubleBuffered = False
          BorderOuter = fsFlatRounded
          TabOrder = 0
          Transparent = True
          OnResize = pnlFitConvResize
          object pbFitConv: TPaintBox
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 662
            Height = 318
            Align = alClient
            OnPaint = pbFitConvPaint
          end
        end
        object splFitResults: TSplitter
          AlignWithMargins = True
          Left = 683
          Top = 5
          Width = 5
          Height = 328
          Align = alRight
        end
        object pnlFitResults: TRzPanel
          AlignWithMargins = True
          Left = 694
          Top = 5
          Width = 305
          Height = 328
          Align = alRight
          BorderOuter = fsFlatRounded
          TabOrder = 1
          Transparent = True
          object lblFitSummary: TRzLabel
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 295
            Height = 17
            Align = alTop
            Caption = 'Fit Results'
            Font.Charset = DEFAULT_CHARSET
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
          object grdFitResults: TStringGrid
            AlignWithMargins = True
            Left = 5
            Top = 28
            Width = 295
            Height = 295
            Align = alClient
            ColCount = 2
            DefaultRowHeight = 22
            FixedCols = 0
            RowCount = 2
            Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect]
            TabOrder = 0
            ColWidths = (
              140
              148)
          end
        end
      end
    end
    object tsBladeRamp: TRzTabSheet
      Caption = 'Blade Ramp (NNLS)'
      object pnlBladeControls: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 1004
        Height = 104
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object lblBladeXStart: TRzLabel
          Left = 10
          Top = 12
          Width = 72
          Height = 15
          Caption = 'Start X (mm):'
          Transparent = True
        end
        object edtBladeStartX: TRzEdit
          Left = 86
          Top = 8
          Width = 64
          Height = 23
          Text = '-8.0'
          TabOrder = 0
        end
        object lblBladeXEnd: TRzLabel
          Left = 164
          Top = 12
          Width = 68
          Height = 15
          Caption = 'End X (mm):'
          Transparent = True
        end
        object edtBladeEndX: TRzEdit
          Left = 236
          Top = 8
          Width = 64
          Height = 23
          Text = '8.0'
          TabOrder = 1
        end
        object lblBladeSegments: TRzLabel
          Left = 314
          Top = 12
          Width = 56
          Height = 15
          Caption = 'Segments:'
          Transparent = True
        end
        object edtBladeSegments: TRzEdit
          Left = 376
          Top = 8
          Width = 52
          Height = 23
          Text = '16'
          TabOrder = 2
        end
        object lblBladeThickStart: TRzLabel
          Left = 442
          Top = 12
          Width = 88
          Height = 15
          Caption = 'Target Start ('#197'):'
          Transparent = True
        end
        object edtBladeTargetStartA: TRzEdit
          Left = 536
          Top = 8
          Width = 72
          Height = 23
          Text = '800.0'
          TabOrder = 3
        end
        object lblBladeThickEnd: TRzLabel
          Left = 622
          Top = 12
          Width = 84
          Height = 15
          Caption = 'Target End ('#197'):'
          Transparent = True
        end
        object edtBladeTargetEndA: TRzEdit
          Left = 712
          Top = 8
          Width = 72
          Height = 23
          Text = '2400.0'
          TabOrder = 4
        end
        object lblBladeMinSpeed: TRzLabel
          Left = 10
          Top = 42
          Width = 98
          Height = 15
          Caption = 'Min Speed (mm/s):'
          Transparent = True
        end
        object edtBladeMinSpeed: TRzEdit
          Left = 114
          Top = 38
          Width = 60
          Height = 23
          Text = '0.05'
          TabOrder = 5
        end
        object lblBladeMaxSpeed: TRzLabel
          Left = 188
          Top = 42
          Width = 100
          Height = 15
          Caption = 'Max Speed (mm/s):'
          Transparent = True
        end
        object edtBladeMaxSpeed: TRzEdit
          Left = 294
          Top = 38
          Width = 60
          Height = 23
          Text = '10.0'
          TabOrder = 6
        end
        object lblBladeMaxAccel: TRzLabel
          Left = 368
          Top = 42
          Width = 104
          Height = 15
          Caption = 'Max Accel (mm/s'#178'):'
          Transparent = True
        end
        object edtBladeMaxAccel: TRzEdit
          Left = 478
          Top = 38
          Width = 60
          Height = 23
          Text = '50.0'
          TabOrder = 7
        end
        object lblBladePitch: TRzLabel
          Left = 552
          Top = 42
          Width = 88
          Height = 15
          Caption = 'Step Pitch (mm):'
          Transparent = True
        end
        object edtBladeStepPitch: TRzEdit
          Left = 646
          Top = 38
          Width = 60
          Height = 23
          Text = '0.01'
          TabOrder = 8
        end
        object lblBladeSmooth: TRzLabel
          Left = 720
          Top = 42
          Width = 90
          Height = 15
          Caption = 'Smooth Lambda:'
          Transparent = True
        end
        object edtBladeSmoothLambda: TRzEdit
          Left = 816
          Top = 38
          Width = 60
          Height = 23
          Text = '1.0'
          TabOrder = 9
        end
        object btnRunBladeOpt: TRzButton
          Left = 10
          Top = 70
          Width = 148
          Height = 25
          Caption = 'Optimize Blade Ramp'
          TabOrder = 10
          OnClick = btnRunBladeOptClick
        end
        object btnApplyBlade: TRzButton
          Left = 168
          Top = 70
          Width = 160
          Height = 25
          Caption = 'Apply Blade Trajectory'
          Enabled = False
          TabOrder = 11
          OnClick = btnApplyBladeClick
        end
        object lblBladeStatus: TRzLabel
          Left = 344
          Top = 75
          Width = 520
          Height = 15
          Caption = 'Ready'
          Transparent = True
        end
      end
      object pnlBladePlot: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 113
        Width = 1004
        Height = 512
        Align = alClient
        DoubleBuffered = True
        ParentDoubleBuffered = False
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        OnResize = pnlBladePlotResize
        object pbBladeRamp: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 994
          Height = 502
          Align = alClient
          OnPaint = pbBladeRampPaint
        end
      end
    end
    object tsSetpoints: TRzTabSheet
      Caption = 'Process Setpoints'
      object pnlSetpointsTop: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 1004
        Height = 136
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object chkTargetRate: TRzCheckBox
          Left = 10
          Top = 12
          Width = 126
          Height = 17
          Caption = 'Target Rate ('#197'/s):'
          Checked = True
          State = cbChecked
          TabOrder = 0
          Transparent = True
        end
        object edtTargetRate: TRzEdit
          Left = 142
          Top = 8
          Width = 72
          Height = 23
          Text = '5.0'
          TabOrder = 1
        end
        object lblRateWeight: TRzLabel
          Left = 224
          Top = 12
          Width = 42
          Height = 15
          Caption = 'Weight:'
          Transparent = True
        end
        object edtRateWeight: TRzEdit
          Left = 272
          Top = 8
          Width = 56
          Height = 23
          Text = '1.0'
          TabOrder = 2
        end
        object chkMaxNonUnif: TRzCheckBox
          Left = 356
          Top = 12
          Width = 146
          Height = 17
          Caption = 'Max Non-Unif (%):'
          Checked = True
          State = cbChecked
          TabOrder = 3
          Transparent = True
        end
        object edtMaxNonUnif: TRzEdit
          Left = 508
          Top = 8
          Width = 72
          Height = 23
          Text = '5.0'
          TabOrder = 4
        end
        object lblNonUnifWeight: TRzLabel
          Left = 590
          Top = 12
          Width = 42
          Height = 15
          Caption = 'Weight:'
          Transparent = True
        end
        object edtNonUnifWeight: TRzEdit
          Left = 638
          Top = 8
          Width = 56
          Height = 23
          Text = '1.0'
          TabOrder = 5
        end
        object chkTargetDepE: TRzCheckBox
          Left = 10
          Top = 44
          Width = 126
          Height = 17
          Caption = 'Dep Energy (eV):'
          State = cbUnchecked
          TabOrder = 6
          Transparent = True
        end
        object edtTargetDepE: TRzEdit
          Left = 142
          Top = 40
          Width = 72
          Height = 23
          Text = '25.0'
          TabOrder = 7
        end
        object lblDepEWeight: TRzLabel
          Left = 224
          Top = 44
          Width = 42
          Height = 15
          Caption = 'Weight:'
          Transparent = True
        end
        object edtDepEWeight: TRzEdit
          Left = 272
          Top = 40
          Width = 56
          Height = 23
          Text = '1.0'
          TabOrder = 8
        end
        object chkTargetIonNeutral: TRzCheckBox
          Left = 356
          Top = 44
          Width = 146
          Height = 17
          Caption = 'Ion/Neutral Ratio:'
          State = cbUnchecked
          TabOrder = 9
          Transparent = True
        end
        object edtTargetIonNeutral: TRzEdit
          Left = 508
          Top = 40
          Width = 72
          Height = 23
          Text = '0.2'
          TabOrder = 10
        end
        object lblIonNeutralWeight: TRzLabel
          Left = 590
          Top = 44
          Width = 42
          Height = 15
          Caption = 'Weight:'
          Transparent = True
        end
        object edtIonNeutralWeight: TRzEdit
          Left = 638
          Top = 40
          Width = 56
          Height = 23
          Text = '1.0'
          TabOrder = 11
        end
        object lblSetpointScope: TRzLabel
          Left = 10
          Top = 72
          Width = 126
          Height = 15
          Caption = 'Optimize Scope:'
          Transparent = True
        end
        object cmbSetpointScope: TRzComboBox
          Left = 142
          Top = 68
          Width = 330
          Height = 23
          Style = csDropDownList
          TabOrder = 12
          OnChange = cmbSetpointScopeChange
        end
        object btnRunSetpoints: TRzButton
          Left = 10
          Top = 102
          Width = 148
          Height = 25
          Caption = 'Optimize Setpoints'
          TabOrder = 13
          OnClick = btnRunSetpointsClick
        end
        object btnApplySetpoints: TRzButton
          Left = 168
          Top = 102
          Width = 148
          Height = 25
          Caption = 'Apply Setpoints'
          Enabled = False
          TabOrder = 14
          OnClick = btnApplySetpointsClick
        end
        object lblSetpointsStatus: TRzLabel
          Left = 332
          Top = 107
          Width = 520
          Height = 15
          Caption = 'Ready'
          Transparent = True
        end
      end
      object pnlSetpointsBody: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 145
        Width = 1004
        Height = 480
        Align = alClient
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        object pnlSetpointControls: TRzPanel
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 682
          Height = 470
          Align = alClient
          BorderOuter = fsFlatRounded
          TabOrder = 0
          Transparent = True
          object lblSetpointControls: TRzLabel
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 672
            Height = 17
            Align = alTop
            Caption = 'Adjustable Setpoint Controls'
            Font.Charset = DEFAULT_CHARSET
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
          object grdSetpointControls: TStringGrid
            AlignWithMargins = True
            Left = 5
            Top = 28
            Width = 672
            Height = 437
            Align = alClient
            ColCount = 6
            DefaultRowHeight = 22
            FixedCols = 0
            RowCount = 8
            Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
            TabOrder = 0
            ColWidths = (
              58
              150
              54
              90
              90
              90)
          end
        end
        object splSetpoints: TSplitter
          AlignWithMargins = True
          Left = 693
          Top = 5
          Width = 5
          Height = 470
          Align = alRight
        end
        object pnlSetpointsResult: TRzPanel
          AlignWithMargins = True
          Left = 704
          Top = 5
          Width = 295
          Height = 470
          Align = alRight
          BorderOuter = fsFlatRounded
          TabOrder = 1
          Transparent = True
          object lblSetpointsResTitle: TRzLabel
            AlignWithMargins = True
            Left = 5
            Top = 5
            Width = 285
            Height = 17
            Align = alTop
            Caption = 'Achieved Setpoints'
            Font.Charset = DEFAULT_CHARSET
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
          object grdSetpointsResult: TStringGrid
            AlignWithMargins = True
            Left = 5
            Top = 28
            Width = 285
            Height = 437
            Align = alClient
            ColCount = 2
            DefaultRowHeight = 22
            FixedCols = 0
            RowCount = 2
            Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect]
            TabOrder = 0
            ColWidths = (
              150
              128)
          end
        end
      end
    end
  end
end
