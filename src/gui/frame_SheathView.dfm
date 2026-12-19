object frameSheathView: TframeSheathView
  Left = 0
  Top = 0
  Width = 980
  Height = 640
  TabOrder = 0
  object pnlWarningBanner: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 974
    Height = 44
    Align = alTop
    BorderOuter = fsFlatRounded
    TabOrder = 0
    Transparent = True
    Visible = False
    object lblWarningBanner: TRzLabel
      AlignWithMargins = True
      Left = 5
      Top = 5
      Width = 964
      Height = 34
      Align = alClient
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
      Transparent = True
      WordWrap = True
    end
  end
  object pgSheath: TRzPageControl
    AlignWithMargins = True
    Left = 3
    Top = 53
    Width = 974
    Height = 584
    ActivePage = tsSheathIed
    Align = alClient
    TabIndex = 0
    TabOrder = 1
    FixedDimension = 19
    object tsSheathIed: TRzTabSheet
      Caption = 'Bipolar Sheath && IED'
      object pnlSheathPlot: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 640
        Height = 555
        Align = alClient
        DoubleBuffered = True
        ParentDoubleBuffered = False
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        OnResize = pnlSheathPlotResize
        object pbSheathIed: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 630
          Height = 545
          Align = alClient
          OnPaint = pbSheathIedPaint
        end
      end
      object splSheath: TSplitter
        AlignWithMargins = True
        Left = 649
        Top = 3
        Width = 5
        Height = 555
        Align = alRight
      end
      object pnlSheathMetrics: TRzPanel
        AlignWithMargins = True
        Left = 660
        Top = 3
        Width = 307
        Height = 555
        Align = alRight
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        object lblSheathTitle: TRzLabel
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 297
          Height = 18
          Align = alTop
          Caption = 'Sheath Diagnostics'
          Font.Charset = DEFAULT_CHARSET
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
          Transparent = True
        end
        object grdSheathMetrics: TStringGrid
          AlignWithMargins = True
          Left = 5
          Top = 29
          Width = 297
          Height = 521
          Align = alClient
          ColCount = 2
          DefaultRowHeight = 22
          FixedCols = 0
          RowCount = 2
          Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect]
          TabOrder = 0
          ColWidths = (
            155
            135)
        end
      end
    end
    object tsProbeEad: TRzTabSheet
      Caption = '3D Probe EAD && LAMMPS'
      object pnlProbeControls: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 964
        Height = 44
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object lblProbe: TRzLabel
          Left = 10
          Top = 14
          Width = 35
          Height = 15
          Caption = 'Probe:'
          Transparent = True
        end
        object cmbProbe: TRzComboBox
          Left = 50
          Top = 10
          Width = 140
          Height = 23
          Style = csDropDownList
          TabOrder = 0
          OnChange = cmbProbeChange
        end
        object lblProbeSpecies: TRzLabel
          Left = 202
          Top = 14
          Width = 44
          Height = 15
          Caption = 'Species:'
          Transparent = True
        end
        object cmbProbeSpecies: TRzComboBox
          Left = 252
          Top = 10
          Width = 120
          Height = 23
          Style = csDropDownList
          TabOrder = 1
          OnChange = cmbProbeSpeciesChange
        end
        object lblLammpsImpacts: TRzLabel
          Left = 386
          Top = 14
          Width = 46
          Height = 15
          Caption = 'Impacts:'
          Transparent = True
        end
        object edtLammpsImpacts: TRzEdit
          Left = 438
          Top = 10
          Width = 76
          Height = 23
          Text = '10000'
          TabOrder = 2
        end
        object lblLammpsDir: TRzLabel
          Left = 526
          Top = 14
          Width = 44
          Height = 15
          Caption = 'Out Dir:'
          Transparent = True
        end
        object edtLammpsDir: TRzEdit
          Left = 576
          Top = 10
          Width = 180
          Height = 23
          Text = 'lammps_out'
          TabOrder = 3
        end
        object btnExportLammps: TRzButton
          Left = 768
          Top = 9
          Width = 125
          Height = 25
          Caption = 'Export LAMMPS'
          TabOrder = 4
          OnClick = btnExportLammpsClick
        end
      end
      object pnlProbePlot: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 53
        Width = 964
        Height = 505
        Align = alClient
        DoubleBuffered = True
        ParentDoubleBuffered = False
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        OnResize = pnlProbePlotResize
        object pbProbeEad: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 954
          Height = 495
          Align = alClient
          OnPaint = pbProbeEadPaint
        end
      end
    end
    object tsReactive: TRzTabSheet
      Caption = 'Reactive Hysteresis'
      object pnlReactiveControls: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 3
        Width = 964
        Height = 44
        Align = alTop
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object lblReactiveGas: TRzLabel
          Left = 10
          Top = 14
          Width = 24
          Height = 15
          Caption = 'Gas:'
          Transparent = True
        end
        object cmbReactiveGas: TRzComboBox
          Left = 40
          Top = 10
          Width = 80
          Height = 23
          Style = csDropDownList
          TabOrder = 0
          Items.Strings = (
            'O2'
            'N2')
          ItemIndex = 0
        end
        object lblMaxFlow: TRzLabel
          Left = 136
          Top = 14
          Width = 94
          Height = 15
          Caption = 'Max Flow (sccm):'
          Transparent = True
        end
        object edtMaxFlowSccm: TRzEdit
          Left = 236
          Top = 10
          Width = 72
          Height = 23
          Text = '25.0'
          TabOrder = 1
        end
        object lblSweepSteps: TRzLabel
          Left = 324
          Top = 14
          Width = 34
          Height = 15
          Caption = 'Steps:'
          Transparent = True
        end
        object edtSweepSteps: TRzEdit
          Left = 364
          Top = 10
          Width = 60
          Height = 23
          Text = '24'
          TabOrder = 2
        end
        object btnRunSweep: TRzButton
          Left = 442
          Top = 9
          Width = 110
          Height = 25
          Caption = 'Run Sweep'
          TabOrder = 3
          OnClick = btnRunSweepClick
        end
      end
      object pnlReactivePlot: TRzPanel
        AlignWithMargins = True
        Left = 3
        Top = 53
        Width = 964
        Height = 505
        Align = alClient
        DoubleBuffered = True
        ParentDoubleBuffered = False
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        OnResize = pnlReactivePlotResize
        object pbReactive: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 954
          Height = 495
          Align = alClient
          OnPaint = pbReactivePaint
        end
      end
    end
  end
end
