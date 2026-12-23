object frameMaskDesign: TframeMaskDesign
  Left = 0
  Top = 0
  Width = 960
  Height = 560
  TabOrder = 0
  object pnlMaskTop: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 954
    Height = 132
    Align = alTop
    BorderOuter = fsFlatRounded
    TabOrder = 0
    Transparent = True
    object lblMount: TRzLabel
      Left = 10
      Top = 12
      Width = 37
      Height = 15
      Caption = 'Mount:'
      Transparent = True
    end
    object cmbMount: TRzComboBox
      Left = 56
      Top = 9
      Width = 115
      Height = 23
      Style = csDropDownList
      TabOrder = 0
    end
    object lblMultiSource: TRzLabel
      Left = 180
      Top = 12
      Width = 34
      Height = 15
      Caption = 'Mode:'
      Transparent = True
    end
    object cmbMultiSource: TRzComboBox
      Left = 220
      Top = 9
      Width = 115
      Height = 23
      Style = csDropDownList
      TabOrder = 1
    end
    object lblSource: TRzLabel
      Left = 344
      Top = 12
      Width = 39
      Height = 15
      Caption = 'Source:'
      Transparent = True
    end
    object cmbSource: TRzComboBox
      Left = 390
      Top = 9
      Width = 140
      Height = 23
      Style = csDropDownList
      TabOrder = 2
    end
    object lblShape: TRzLabel
      Left = 540
      Top = 12
      Width = 36
      Height = 15
      Caption = 'Shape:'
      Transparent = True
    end
    object cmbShape: TRzComboBox
      Left = 582
      Top = 9
      Width = 125
      Height = 23
      Style = csDropDownList
      TabOrder = 3
    end
    object lblPolarity: TRzLabel
      Left = 716
      Top = 12
      Width = 43
      Height = 15
      Caption = 'Polarity:'
      Transparent = True
    end
    object cmbPolarity: TRzComboBox
      Left = 766
      Top = 9
      Width = 125
      Height = 23
      Style = csDropDownList
      TabOrder = 4
    end
    object lblTargetKind: TRzLabel
      Left = 10
      Top = 42
      Width = 36
      Height = 15
      Caption = 'Target:'
      Transparent = True
    end
    object cmbTargetKind: TRzComboBox
      Left = 56
      Top = 39
      Width = 115
      Height = 23
      Style = csDropDownList
      TabOrder = 5
    end
    object lblAxis: TRzLabel
      Left = 180
      Top = 42
      Width = 25
      Height = 15
      Caption = 'Axis:'
      Transparent = True
    end
    object cmbAxis: TRzComboBox
      Left = 220
      Top = 39
      Width = 72
      Height = 23
      Style = csDropDownList
      TabOrder = 6
    end
    object lblSlope: TRzLabel
      Left = 302
      Top = 42
      Width = 62
      Height = 15
      Caption = 'Slope /mm:'
      Transparent = True
    end
    object edtSlope: TRzEdit
      Left = 370
      Top = 39
      Width = 64
      Height = 23
      Text = '0'
      TabOrder = 7
    end
    object lblRoiMargin: TRzLabel
      Left = 446
      Top = 42
      Width = 62
      Height = 15
      Caption = 'Margin mm:'
      Transparent = True
    end
    object edtRoiMargin: TRzEdit
      Left = 514
      Top = 39
      Width = 54
      Height = 23
      Text = '2'
      TabOrder = 8
    end
    object chkCircularRoi: TRzCheckBox
      Left = 580
      Top = 42
      Width = 86
      Height = 17
      Caption = 'Circular ROI'
      State = cbUnchecked
      TabOrder = 9
      Transparent = True
    end
    object lblRoiRadius: TRzLabel
      Left = 674
      Top = 42
      Width = 38
      Height = 15
      Caption = 'R mm:'
      Transparent = True
    end
    object edtRoiRadius: TRzEdit
      Left = 718
      Top = 39
      Width = 56
      Height = 23
      Text = '25'
      TabOrder = 10
    end
    object lblMinFeature: TRzLabel
      Left = 10
      Top = 72
      Width = 70
      Height = 15
      Caption = 'Min feat mm:'
      Transparent = True
    end
    object edtMinFeature: TRzEdit
      Left = 86
      Top = 69
      Width = 54
      Height = 23
      Text = '1'
      TabOrder = 11
    end
    object lblMinTrans: TRzLabel
      Left = 150
      Top = 72
      Width = 57
      Height = 15
      Caption = 'Min trans:'
      Transparent = True
    end
    object edtMinTrans: TRzEdit
      Left = 212
      Top = 69
      Width = 54
      Height = 23
      Text = '0.2'
      TabOrder = 12
    end
    object lblParticles: TRzLabel
      Left = 278
      Top = 72
      Width = 48
      Height = 15
      Caption = 'Particles:'
      Transparent = True
    end
    object edtParticles: TRzEdit
      Left = 332
      Top = 69
      Width = 80
      Height = 23
      Text = '200000'
      TabOrder = 13
    end
    object chkVerifyMc: TRzCheckBox
      Left = 424
      Top = 72
      Width = 105
      Height = 17
      Caption = 'Verify Full MC'
      Checked = True
      State = cbChecked
      TabOrder = 14
      Transparent = True
    end
    object lblActiveMask: TRzLabel
      Left = 540
      Top = 72
      Width = 34
      Height = 15
      Caption = 'Mask:'
      Transparent = True
    end
    object cmbActiveMask: TRzComboBox
      Left = 582
      Top = 69
      Width = 210
      Height = 23
      Style = csDropDownList
      TabOrder = 15
      OnChange = cmbActiveMaskChange
    end
    object btnDesignMask: TRzButton
      Left = 10
      Top = 99
      Width = 96
      Height = 25
      Caption = 'Design Mask'
      TabOrder = 16
      OnClick = btnDesignMaskClick
    end
    object btnApplyMask: TRzButton
      Left = 112
      Top = 99
      Width = 108
      Height = 25
      Caption = 'Apply to Project'
      TabOrder = 17
      OnClick = btnApplyMaskClick
    end
    object btnImportMask: TRzButton
      Left = 226
      Top = 99
      Width = 78
      Height = 25
      Caption = 'Import...'
      TabOrder = 18
      OnClick = btnImportMaskClick
    end
    object btnExportDxf: TRzButton
      Left = 310
      Top = 99
      Width = 82
      Height = 25
      Caption = 'Export DXF'
      TabOrder = 19
      OnClick = btnExportDxfClick
    end
    object btnExportSvg: TRzButton
      Left = 398
      Top = 99
      Width = 82
      Height = 25
      Caption = 'Export SVG'
      TabOrder = 20
      OnClick = btnExportSvgClick
    end
    object btnExportCsv: TRzButton
      Left = 486
      Top = 99
      Width = 82
      Height = 25
      Caption = 'Export CSV'
      TabOrder = 21
      OnClick = btnExportCsvClick
    end
    object lblMaskStatus: TRzLabel
      Left = 582
      Top = 104
      Width = 350
      Height = 15
      AutoSize = False
      Caption = 'Ready'
      Transparent = True
    end
  end
  object pnlMaskBody: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 141
    Width = 954
    Height = 416
    Align = alClient
    BorderOuter = fsFlatRounded
    TabOrder = 1
    Transparent = True
    object pnlMaskPlots: TRzPanel
      AlignWithMargins = True
      Left = 4
      Top = 4
      Width = 946
      Height = 274
      Align = alClient
      BorderOuter = fsFlatRounded
      TabOrder = 0
      Transparent = True
      object pnlMask2D: TRzPanel
        AlignWithMargins = True
        Left = 4
        Top = 4
        Width = 458
        Height = 266
        Align = alLeft
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        OnResize = pnlMask2DResize
        object pbMask2D: TPaintBox
          AlignWithMargins = True
          Left = 4
          Top = 4
          Width = 450
          Height = 258
          Align = alClient
          OnPaint = pbMask2DPaint
        end
      end
      object splMaskPlots: TSplitter
        AlignWithMargins = True
        Left = 468
        Top = 4
        Width = 5
        Height = 266
        Align = alLeft
      end
      object pnlMaskProfile: TRzPanel
        AlignWithMargins = True
        Left = 479
        Top = 4
        Width = 463
        Height = 266
        Align = alClient
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        OnResize = pnlMaskProfileResize
        object pbMaskProfile: TPaintBox
          AlignWithMargins = True
          Left = 4
          Top = 4
          Width = 455
          Height = 258
          Align = alClient
          OnPaint = pbMaskProfilePaint
        end
      end
    end
    object splMaskMetrics: TSplitter
      AlignWithMargins = True
      Left = 4
      Top = 284
      Width = 946
      Height = 5
      Cursor = crVSplit
      Align = alBottom
    end
    object pnlMaskMetrics: TRzPanel
      AlignWithMargins = True
      Left = 4
      Top = 295
      Width = 946
      Height = 117
      Align = alBottom
      BorderOuter = fsFlatRounded
      TabOrder = 1
      Transparent = True
      object grdMaskMetrics: TStringGrid
        AlignWithMargins = True
        Left = 4
        Top = 4
        Width = 938
        Height = 109
        Align = alClient
        ColCount = 8
        DefaultRowHeight = 22
        FixedCols = 0
        RowCount = 2
        Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing]
        TabOrder = 0
      end
    end
  end
  object dlgOpenMask: TOpenDialog
    Filter = 'Mask Files (*.dxf;*.csv)|*.dxf;*.csv|DXF Files (*.dxf)|*.dxf|CSV Files (*.csv)|*.csv|All Files (*.*)|*.*'
    Title = 'Import Mask Geometry'
    Left = 820
    Top = 64
  end
  object dlgSaveMask: TSaveDialog
    Options = [ofOverwritePrompt, ofHideReadOnly, ofEnableSizing]
    Title = 'Export Mask'
    Left = 860
    Top = 64
  end
end
