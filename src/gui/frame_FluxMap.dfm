object frameFluxMap: TframeFluxMap
  Left = 0
  Top = 0
  Width = 980
  Height = 640
  TabOrder = 0
  object pnlControls: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 974
    Height = 44
    Align = alTop
    BorderOuter = fsFlatRounded
    TabOrder = 0
    Transparent = True
    object lblField: TRzLabel
      Left = 10
      Top = 14
      Width = 30
      Height = 15
      Caption = 'Field:'
      Transparent = True
    end
    object cmbField: TRzComboBox
      Left = 46
      Top = 10
      Width = 225
      Height = 23
      Style = csDropDownList
      TabOrder = 0
      OnChange = cmbFieldChange
      Items.Strings = (
        'Thickness ('#197')'
        'Blade Ramp Thickness ('#197')'
        'Mean Arrival Energy (eV)'
        'Deposited Energy (eV/atom)'
        'Peening Momentum (P*)'
        'Mean Polar Angle (deg)'
        'Substrate Coverage theta_O'
        'Substrate Coverage theta_N'
        'Species Flux (mm^-2 s^-1)')
      ItemIndex = 0
    end
    object lblSpecies: TRzLabel
      Left = 285
      Top = 14
      Width = 44
      Height = 15
      Caption = 'Species:'
      Transparent = True
    end
    object cmbSpecies: TRzComboBox
      Left = 335
      Top = 10
      Width = 140
      Height = 23
      Style = csDropDownList
      Enabled = False
      TabOrder = 1
      OnChange = cmbSpeciesChange
    end
    object btnExportCsv: TRzButton
      Left = 492
      Top = 9
      Width = 105
      Height = 25
      Caption = 'Export CSV...'
      TabOrder = 2
      OnClick = btnExportCsvClick
    end
    object btnExportPng: TRzButton
      Left = 607
      Top = 9
      Width = 105
      Height = 25
      Caption = 'Export PNG...'
      TabOrder = 3
      OnClick = btnExportPngClick
    end
  end
  object pnlBody: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 53
    Width = 974
    Height = 584
    Align = alClient
    BorderOuter = fsFlatRounded
    TabOrder = 1
    Transparent = True
    object pnlPlots: TRzPanel
      AlignWithMargins = True
      Left = 5
      Top = 5
      Width = 640
      Height = 574
      Align = alClient
      BorderOuter = fsFlatRounded
      TabOrder = 0
      Transparent = True
      object pnlHeatmap: TRzPanel
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 630
        Height = 353
        Align = alClient
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        OnResize = pnlPlotsResize
        object pbHeatmap: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 620
          Height = 343
          Align = alClient
          OnPaint = pbHeatmapPaint
        end
      end
      object splPlots: TSplitter
        AlignWithMargins = True
        Left = 5
        Top = 364
        Width = 630
        Height = 5
        Cursor = crVSplit
        Align = alBottom
      end
      object pnlLinecut: TRzPanel
        AlignWithMargins = True
        Left = 5
        Top = 375
        Width = 630
        Height = 194
        Align = alBottom
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        OnResize = pnlPlotsResize
        object pbLinecut: TPaintBox
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 620
          Height = 184
          Align = alClient
          OnPaint = pbLinecutPaint
        end
      end
    end
    object splStats: TSplitter
      AlignWithMargins = True
      Left = 651
      Top = 5
      Width = 5
      Height = 574
      Align = alRight
    end
    object pnlStats: TRzPanel
      AlignWithMargins = True
      Left = 662
      Top = 5
      Width = 307
      Height = 574
      Align = alRight
      BorderOuter = fsFlatRounded
      TabOrder = 1
      Transparent = True
      object lblStatsTitle: TRzLabel
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 297
        Height = 18
        Align = alTop
        Caption = 'Flux & Thickness Statistics'
        Font.Charset = DEFAULT_CHARSET
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
        Transparent = True
      end
      object grdFluxStats: TStringGrid
        AlignWithMargins = True
        Left = 5
        Top = 29
        Width = 297
        Height = 540
        Align = alClient
        ColCount = 2
        DefaultRowHeight = 22
        FixedCols = 0
        RowCount = 2
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect]
        TabOrder = 0
        ColWidths = (
          140
          150)
      end
    end
  end
  object dlgSaveCsv: TSaveDialog
    DefaultExt = 'csv'
    Filter = 'CSV Files (*.csv)|*.csv'
    Left = 740
    Top = 10
  end
  object dlgSavePng: TSaveDialog
    DefaultExt = 'png'
    Filter = 'PNG Image (*.png)|*.png'
    Left = 790
    Top = 10
  end
end
