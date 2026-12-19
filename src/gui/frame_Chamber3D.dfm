object frameChamber3D: TframeChamber3D
  Left = 0
  Top = 0
  Width = 960
  Height = 620
  TabOrder = 0
  object pnlControls: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 954
    Height = 44
    Align = alTop
    BorderOuter = fsFlatRounded
    TabOrder = 0
    Transparent = True
    object lblAzimuth: TRzLabel
      Left = 10
      Top = 14
      Width = 78
      Height = 15
      Caption = 'Azimuth (deg):'
      Transparent = True
    end
    object edtAzimuth: TRzEdit
      Left = 94
      Top = 10
      Width = 64
      Height = 23
      Text = '35'
      TabOrder = 0
      OnExit = edtAngleExit
      OnKeyDown = edtAngleKeyDown
    end
    object lblElevation: TRzLabel
      Left = 172
      Top = 14
      Width = 84
      Height = 15
      Caption = 'Elevation (deg):'
      Transparent = True
    end
    object edtElevation: TRzEdit
      Left = 262
      Top = 10
      Width = 64
      Height = 23
      Text = '25'
      TabOrder = 1
      OnExit = edtAngleExit
      OnKeyDown = edtAngleKeyDown
    end
    object chkCrossSection: TRzCheckBox
      Left = 344
      Top = 13
      Width = 126
      Height = 17
      Caption = 'X-Z Cross Section'
      State = cbUnchecked
      TabOrder = 2
      Transparent = True
      OnClick = chkCrossSectionClick
    end
    object btnResetView: TRzButton
      Left = 484
      Top = 9
      Width = 90
      Height = 25
      Caption = 'Reset View'
      TabOrder = 3
      OnClick = btnResetViewClick
    end
    object btnExportPng: TRzButton
      Left = 584
      Top = 9
      Width = 100
      Height = 25
      Caption = 'Export PNG...'
      TabOrder = 4
      OnClick = btnExportPngClick
    end
  end
  object pnlBody: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 53
    Width = 954
    Height = 564
    Align = alClient
    BorderOuter = fsFlatRounded
    TabOrder = 1
    Transparent = True
    object pnlCanvas: TRzPanel
      AlignWithMargins = True
      Left = 5
      Top = 5
      Width = 626
      Height = 554
      Align = alClient
      DoubleBuffered = True
      ParentDoubleBuffered = False
      BorderOuter = fsFlatRounded
      TabOrder = 0
      Transparent = True
      OnResize = pnlCanvasResize
      object pbChamber: TPaintBox
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 616
        Height = 544
        Align = alClient
        OnMouseDown = pbChamberMouseDown
        OnMouseMove = pbChamberMouseMove
        OnMouseUp = pbChamberMouseUp
        OnPaint = pbChamberPaint
      end
    end
    object splGeom: TSplitter
      AlignWithMargins = True
      Left = 637
      Top = 5
      Width = 5
      Height = 554
      Align = alRight
    end
    object pnlSummary: TRzPanel
      AlignWithMargins = True
      Left = 648
      Top = 5
      Width = 301
      Height = 554
      Align = alRight
      BorderOuter = fsFlatRounded
      TabOrder = 1
      Transparent = True
      object lblSummaryTitle: TRzLabel
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 291
        Height = 18
        Align = alTop
        Caption = 'Chamber Geometry Summary'
        Font.Charset = DEFAULT_CHARSET
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
        Transparent = True
      end
      object grdGeomSummary: TStringGrid
        AlignWithMargins = True
        Left = 5
        Top = 29
        Width = 291
        Height = 520
        Align = alClient
        ColCount = 2
        DefaultRowHeight = 22
        FixedCols = 0
        RowCount = 2
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect]
        TabOrder = 0
        ColWidths = (
          110
          175)
      end
    end
  end
  object dlgSavePng: TSaveDialog
    DefaultExt = 'png'
    Filter = 'PNG Image (*.png)|*.png'
    Left = 720
    Top = 10
  end
end
