object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'PVDCalc - Magnetron Sputtering & LVF Simulator'
  ClientHeight = 840
  ClientWidth = 1420
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Menu = mmMain
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object tlbMain: TRzToolbar
    AlignWithMargins = True
    Left = 3
    Top = 3
    Width = 1414
    Height = 38
    Images = vilToolbar
    RowHeight = 32
    ButtonWidth = 30
    ButtonHeight = 30
    TextOptions = ttoNoTextLabels
    Align = alTop
    BorderInner = fsNone
    BorderOuter = fsFlatRounded
    ShowHint = True
    TabOrder = 0
    ToolbarControls = (
      btnNewPreset
      btnOpenProject
      btnSaveProject
      btnSaveAs
      spcFile
      btnRunCalc
      btnReactiveSweep
      btnRunFit
      btnOptimize
      btnCancel
      spcSim
      btnExportLammps
      btnMaterialsDb
      btnGpuInfo
      spcHelp
      btnHelpManual
      btnAbout)
    object btnNewPreset: TRzToolButton
      Left = 4
      Top = 4
      Width = 30
      Height = 30
      Action = actNewPreset
    end
    object btnOpenProject: TRzToolButton
      Left = 34
      Top = 4
      Width = 30
      Height = 30
      Action = actOpenProject
    end
    object btnSaveProject: TRzToolButton
      Left = 64
      Top = 4
      Width = 30
      Height = 30
      Action = actSaveProject
    end
    object btnSaveAs: TRzToolButton
      Left = 94
      Top = 4
      Width = 30
      Height = 30
      Action = actSaveAs
    end
    object spcFile: TRzSpacer
      Left = 124
      Top = 4
      Width = 10
      Height = 30
      Grooved = True
    end
    object btnRunCalc: TRzToolButton
      Left = 134
      Top = 4
      Width = 30
      Height = 30
      Action = actRunCalc
    end
    object btnReactiveSweep: TRzToolButton
      Left = 164
      Top = 4
      Width = 30
      Height = 30
      Action = actReactiveSweep
    end
    object btnRunFit: TRzToolButton
      Left = 194
      Top = 4
      Width = 30
      Height = 30
      Action = actRunFit
    end
    object btnOptimize: TRzToolButton
      Left = 224
      Top = 4
      Width = 30
      Height = 30
      Action = actOptimize
    end
    object btnCancel: TRzToolButton
      Left = 254
      Top = 4
      Width = 30
      Height = 30
      Action = actCancel
    end
    object spcSim: TRzSpacer
      Left = 284
      Top = 4
      Width = 10
      Height = 30
      Grooved = True
    end
    object btnExportLammps: TRzToolButton
      Left = 294
      Top = 4
      Width = 30
      Height = 30
      Action = actExportLammps
    end
    object btnMaterialsDb: TRzToolButton
      Left = 324
      Top = 4
      Width = 30
      Height = 30
      Action = actMaterialsDb
    end
    object btnGpuInfo: TRzToolButton
      Left = 354
      Top = 4
      Width = 30
      Height = 30
      Action = actGpuInfo
    end
    object spcHelp: TRzSpacer
      Left = 384
      Top = 4
      Width = 10
      Height = 30
      Grooved = True
    end
    object btnHelpManual: TRzToolButton
      Left = 394
      Top = 4
      Width = 30
      Height = 30
      Action = actHelpManual
    end
    object btnAbout: TRzToolButton
      Left = 424
      Top = 4
      Width = 30
      Height = 30
      Action = actAbout
    end
  end
  object stsBar: TRzStatusBar
    AlignWithMargins = True
    Left = 3
    Top = 813
    Width = 1414
    Height = 24
    Align = alBottom
    BorderInner = fsNone
    BorderOuter = fsFlatRounded
    TabOrder = 1
    object stsProject: TRzStatusPane
      AlignWithMargins = True
      Left = 3
      Top = 3
      Width = 260
      Height = 18
      Align = alLeft
      Caption = 'Default Preset'
    end
    object stsStatus: TRzStatusPane
      AlignWithMargins = True
      Left = 269
      Top = 3
      Width = 620
      Height = 18
      Align = alClient
      Caption = 'Ready'
    end
    object stsProgress: TRzProgressStatus
      AlignWithMargins = True
      Left = 895
      Top = 3
      Width = 170
      Height = 18
      Align = alRight
      Percent = 0
      ShowPercent = True
      Visible = False
    end
    object stsGpu: TRzStatusPane
      AlignWithMargins = True
      Left = 1071
      Top = 3
      Width = 340
      Height = 18
      Align = alRight
      Caption = 'Compute: Probing...'
    end
  end
  object pnlMain: TRzPanel
    AlignWithMargins = True
    Left = 3
    Top = 47
    Width = 1414
    Height = 760
    Align = alClient
    BorderOuter = fsFlatRounded
    TabOrder = 2
    Transparent = True
    object pnlLeft: TRzPanel
      AlignWithMargins = True
      Left = 5
      Top = 5
      Width = 390
      Height = 750
      Align = alLeft
      BorderOuter = fsFlatRounded
      TabOrder = 0
      Transparent = True
      object pgcInspector: TRzPageControl
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 380
        Height = 740
        ActivePage = tsChamber
        Align = alClient
        MultiLine = True
        TabIndex = 0
        TabOrder = 0
        FixedDimension = 19
        object tsChamber: TRzTabSheet
          Caption = 'Chamber'
          object sbChamber: TScrollBox
            AlignWithMargins = True
            Left = 3
            Top = 3
            Width = 370
            Height = 690
            Align = alClient
            BorderStyle = bsNone
            TabOrder = 0
            object grpProjectMeta: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 346
              Height = 62
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Project'
              TabOrder = 0
              Transparent = True
              object lblProjectName: TRzLabel
                Left = 10
                Top = 26
                Width = 36
                Height = 15
                Caption = 'Name:'
                Transparent = True
              end
              object edtProjectName: TRzEdit
                Left = 60
                Top = 22
                Width = 274
                Height = 23
                Text = '4-inch SiO2 LVF Preset'
                TabOrder = 0
                OnExit = edtGeomParamExit
              end
            end
            object grpChamberGeom: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 71
              Width = 346
              Height = 260
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Chamber, Chimney && Shutter'
              TabOrder = 1
              Transparent = True
              object lblChamberRadius: TRzLabel
                Left = 10
                Top = 26
                Width = 114
                Height = 15
                Caption = 'Chamber Radius (mm):'
                Transparent = True
              end
              object edtChamberRadius: TRzEdit
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Text = '225'
                TabOrder = 0
                OnExit = edtGeomParamExit
              end
              object lblChamberHeight: TRzLabel
                Left = 10
                Top = 54
                Width = 116
                Height = 15
                Caption = 'Chamber Height (mm):'
                Transparent = True
              end
              object edtChamberHeight: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '350'
                TabOrder = 1
                OnExit = edtGeomParamExit
              end
              object lblWallArea: TRzLabel
                Left = 10
                Top = 82
                Width = 96
                Height = 15
                Caption = 'Wall Area (mm^2):'
                Transparent = True
              end
              object edtWallArea: TRzEdit
                Left = 186
                Top = 78
                Width = 148
                Height = 23
                Text = '400000'
                TabOrder = 2
              end
              object chkChimneyEnabled: TRzCheckBox
                Left = 10
                Top = 110
                Width = 160
                Height = 17
                Caption = 'Chimney Enabled'
                Checked = True
                State = cbChecked
                TabOrder = 3
                Transparent = True
                OnClick = edtGeomParamExit
              end
              object lblChimneyRadius: TRzLabel
                Left = 10
                Top = 136
                Width = 118
                Height = 15
                Caption = 'Chimney Radius (mm):'
                Transparent = True
              end
              object edtChimneyRadius: TRzEdit
                Left = 186
                Top = 132
                Width = 148
                Height = 23
                Text = '62'
                TabOrder = 4
                OnExit = edtGeomParamExit
              end
              object lblChimneyHeight: TRzLabel
                Left = 10
                Top = 164
                Width = 118
                Height = 15
                Caption = 'Chimney Height (mm):'
                Transparent = True
              end
              object edtChimneyHeight: TRzEdit
                Left = 186
                Top = 160
                Width = 148
                Height = 23
                Text = '50'
                TabOrder = 5
                OnExit = edtGeomParamExit
              end
              object chkShutterOpen: TRzCheckBox
                Left = 10
                Top = 192
                Width = 160
                Height = 17
                Caption = 'Shutter Open'
                Checked = True
                State = cbChecked
                TabOrder = 6
                Transparent = True
                OnClick = edtGeomParamExit
              end
              object lblShutterZ: TRzLabel
                Left = 10
                Top = 218
                Width = 92
                Height = 15
                Caption = 'Shutter Z (mm):'
                Transparent = True
              end
              object edtShutterZ: TRzEdit
                Left = 186
                Top = 214
                Width = 148
                Height = 23
                Text = '55'
                TabOrder = 7
                OnExit = edtGeomParamExit
              end
            end
            object grpCarouselShutter: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 337
              Width = 346
              Height = 278
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Carousel && Rotary Shutter'
              TabOrder = 2
              Transparent = True
              object chkCarouselEnabled: TRzCheckBox
                Left = 10
                Top = 24
                Width = 240
                Height = 17
                Caption = 'Carousel Holder Enabled (Locks Blade)'
                State = cbUnchecked
                TabOrder = 0
                Transparent = True
                OnClick = chkCarouselEnabledClick
              end
              object lblOrbitRadius: TRzLabel
                Left = 10
                Top = 50
                Width = 114
                Height = 15
                Caption = 'Orbit Radius (mm):'
                Transparent = True
              end
              object edtOrbitRadius: TRzEdit
                Left = 186
                Top = 46
                Width = 148
                Height = 23
                Text = '230'
                TabOrder = 1
                OnExit = edtGeomParamExit
              end
              object lblHolderMotion: TRzLabel
                Left = 10
                Top = 78
                Width = 96
                Height = 15
                Caption = 'Holder Motion:'
                Transparent = True
              end
              object cmbHolderMotion: TRzComboBox
                Left = 186
                Top = 74
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 2
                Items.Strings = (
                  'Fixed Angle'
                  'Continuous Orbit'
                  'Trajectory')
                ItemIndex = 0
                OnChange = edtGeomParamExit
              end
              object lblHolderAngleDeg: TRzLabel
                Left = 10
                Top = 106
                Width = 116
                Height = 15
                Caption = 'Holder Angle (deg):'
                Transparent = True
              end
              object edtHolderAngleDeg: TRzEdit
                Left = 186
                Top = 102
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 3
                OnExit = edtGeomParamExit
              end
              object lblShutterModel: TRzLabel
                Left = 10
                Top = 134
                Width = 96
                Height = 15
                Caption = 'Shutter Model:'
                Transparent = True
              end
              object cmbShutterModel: TRzComboBox
                Left = 186
                Top = 130
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 4
                Items.Strings = (
                  'Standard Plane'
                  'Rotary Aperture')
                ItemIndex = 0
                OnChange = edtGeomParamExit
              end
              object lblShutterDiskRadius: TRzLabel
                Left = 10
                Top = 162
                Width = 128
                Height = 15
                Caption = 'Shutter Disk R (mm):'
                Transparent = True
              end
              object edtShutterDiskRadius: TRzEdit
                Left = 186
                Top = 158
                Width = 148
                Height = 23
                Text = '325'
                TabOrder = 5
                OnExit = edtGeomParamExit
              end
              object lblShutterApRadius: TRzLabel
                Left = 10
                Top = 190
                Width = 136
                Height = 15
                Caption = 'Aperture Radius (mm):'
                Transparent = True
              end
              object edtShutterApRadius: TRzEdit
                Left = 186
                Top = 186
                Width = 148
                Height = 23
                Text = '55'
                TabOrder = 6
                OnExit = edtGeomParamExit
              end
              object lblShutterMotion: TRzLabel
                Left = 10
                Top = 218
                Width = 100
                Height = 15
                Caption = 'Shutter Motion:'
                Transparent = True
              end
              object cmbShutterMotion: TRzComboBox
                Left = 186
                Top = 214
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 7
                Items.Strings = (
                  'Fixed Angle'
                  'Continuous Spin'
                  'Trajectory')
                ItemIndex = 0
                OnChange = edtGeomParamExit
              end
              object lblShutterAngleDeg: TRzLabel
                Left = 10
                Top = 246
                Width = 120
                Height = 15
                Caption = 'Shutter Angle (deg):'
                Transparent = True
              end
              object edtShutterAngleDeg: TRzEdit
                Left = 186
                Top = 242
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 8
                OnExit = edtGeomParamExit
              end
            end
            object grpBladeInterlock: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 621
              Width = 346
              Height = 144
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'LVF Linear Blade'
              TabOrder = 3
              Transparent = True
              object chkBladeEnabled: TRzCheckBox
                Left = 10
                Top = 24
                Width = 220
                Height = 17
                Caption = 'Linear Blade Enabled (Locks Static)'
                Checked = True
                State = cbChecked
                TabOrder = 0
                Transparent = True
                OnClick = chkBladeEnabledClick
              end
              object lblBladeGapZ: TRzLabel
                Left = 10
                Top = 52
                Width = 106
                Height = 15
                Caption = 'Blade Gap Z (mm):'
                Transparent = True
              end
              object edtBladeGapZ: TRzEdit
                Left = 186
                Top = 48
                Width = 148
                Height = 23
                Text = '0.3'
                TabOrder = 1
                OnExit = edtGeomParamExit
              end
              object lblBladeEdgeX: TRzLabel
                Left = 10
                Top = 80
                Width = 112
                Height = 15
                Caption = 'Blade Edge X (mm):'
                Transparent = True
              end
              object edtBladeEdgeX: TRzEdit
                Left = 186
                Top = 76
                Width = 148
                Height = 23
                Text = '-7.5'
                TabOrder = 2
                OnExit = edtGeomParamExit
              end
              object lblInterlockHint: TRzLabel
                Left = 10
                Top = 108
                Width = 324
                Height = 34
                AutoSize = False
                Caption = 'Hardware interlock: substrate rotation is disabled while LVF blade is active.'
                Transparent = True
                WordWrap = True
              end
            end
          end
        end
        object tsSources: TRzTabSheet
          Caption = 'Sources'
          object sbSources: TScrollBox
            AlignWithMargins = True
            Left = 3
            Top = 3
            Width = 370
            Height = 690
            Align = alClient
            BorderStyle = bsNone
            TabOrder = 0
            object grpSourceList: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 346
              Height = 148
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Source Configuration'
              TabOrder = 0
              Transparent = True
              object lblSourceMode: TRzLabel
                Left = 10
                Top = 26
                Width = 76
                Height = 15
                Caption = 'Source Mode:'
                Transparent = True
              end
              object cmbSourceMode: TRzComboBox
                Left = 114
                Top = 22
                Width = 220
                Height = 23
                Style = csDropDownList
                TabOrder = 0
                Items.Strings = (
                  'Sequential'
                  'Co-sputter')
                ItemIndex = 0
              end
              object lblSourceSelect: TRzLabel
                Left = 10
                Top = 56
                Width = 82
                Height = 15
                Caption = 'Active Source:'
                Transparent = True
              end
              object cmbSourceSelect: TRzComboBox
                Left = 114
                Top = 52
                Width = 220
                Height = 23
                Style = csDropDownList
                TabOrder = 1
                OnChange = cmbSourceSelectChange
              end
              object btnAddSource: TRzButton
                Left = 114
                Top = 82
                Width = 104
                Height = 25
                Caption = 'Add Source'
                TabOrder = 2
                OnClick = btnAddSourceClick
              end
              object btnRemoveSource: TRzButton
                Left = 226
                Top = 82
                Width = 108
                Height = 25
                Caption = 'Remove Source'
                TabOrder = 3
                OnClick = btnRemoveSourceClick
              end
              object btnImportSourcesXml: TRzButton
                Left = 114
                Top = 113
                Width = 220
                Height = 25
                Caption = 'Import Sources.xml...'
                TabOrder = 4
                OnClick = mniImportSourcesXmlClick
              end
            end
            object grpSourcePose: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 157
              Width = 346
              Height = 408
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Selected Source Geometry && Target'
              TabOrder = 1
              Transparent = True
              object lblSrcName: TRzLabel
                Left = 10
                Top = 26
                Width = 76
                Height = 15
                Caption = 'Source Name:'
                Transparent = True
              end
              object edtSrcName: TRzEdit
                Left = 154
                Top = 22
                Width = 180
                Height = 23
                Text = 'DC_B_Si_4in'
                TabOrder = 0
                OnExit = edtSourceParamExit
              end
              object lblSrcKind: TRzLabel
                Left = 10
                Top = 54
                Width = 72
                Height = 15
                Caption = 'Source Kind:'
                Transparent = True
              end
              object cmbSrcKind: TRzComboBox
                Left = 154
                Top = 50
                Width = 180
                Height = 23
                Style = csDropDownList
                TabOrder = 1
                Items.Strings = (
                  'Magnetron'
                  'Evaporator')
                ItemIndex = 0
                OnChange = edtSourceParamExit
              end
              object lblSrcMaterial: TRzLabel
                Left = 10
                Top = 82
                Width = 88
                Height = 15
                Caption = 'Target Material:'
                Transparent = True
              end
              object cmbSrcMaterial: TRzComboBox
                Left = 154
                Top = 78
                Width = 180
                Height = 23
                AutoComplete = False
                TabOrder = 2
                Text = 'Si'
                OnChange = edtSourceParamExit
              end
              object lblSrcCenterX: TRzLabel
                Left = 10
                Top = 110
                Width = 84
                Height = 15
                Caption = 'Center X (mm):'
                Transparent = True
              end
              object edtSrcCenterX: TRzEdit
                Left = 154
                Top = 106
                Width = 180
                Height = 23
                Text = '0'
                TabOrder = 3
                OnExit = edtSourceParamExit
              end
              object lblSrcCenterY: TRzLabel
                Left = 10
                Top = 138
                Width = 84
                Height = 15
                Caption = 'Center Y (mm):'
                Transparent = True
              end
              object edtSrcCenterY: TRzEdit
                Left = 154
                Top = 134
                Width = 180
                Height = 23
                Text = '0'
                TabOrder = 4
                OnExit = edtSourceParamExit
              end
              object lblSrcLiftZ: TRzLabel
                Left = 10
                Top = 166
                Width = 68
                Height = 15
                Caption = 'Lift Z (mm):'
                Transparent = True
              end
              object edtSrcLiftZ: TRzEdit
                Left = 154
                Top = 162
                Width = 180
                Height = 23
                Text = '100'
                TabOrder = 5
                OnExit = edtSourceParamExit
              end
              object lblSrcTiltTheta: TRzLabel
                Left = 10
                Top = 194
                Width = 96
                Height = 15
                Caption = 'Tilt Theta (deg):'
                Transparent = True
              end
              object edtSrcTiltThetaDeg: TRzEdit
                Left = 154
                Top = 190
                Width = 180
                Height = 23
                Text = '0'
                TabOrder = 6
                OnExit = edtSourceParamExit
              end
              object lblSrcTiltPhi: TRzLabel
                Left = 10
                Top = 222
                Width = 84
                Height = 15
                Caption = 'Tilt Phi (deg):'
                Transparent = True
              end
              object edtSrcTiltPhiDeg: TRzEdit
                Left = 154
                Top = 218
                Width = 180
                Height = 23
                Text = '0'
                TabOrder = 7
                OnExit = edtSourceParamExit
              end
              object lblSrcTargetRadius: TRzLabel
                Left = 10
                Top = 250
                Width = 108
                Height = 15
                Caption = 'Target Radius (mm):'
                Transparent = True
              end
              object edtSrcTargetRadius: TRzEdit
                Left = 154
                Top = 246
                Width = 180
                Height = 23
                Text = '50.8'
                TabOrder = 8
                OnExit = edtSourceParamExit
              end
              object chkSrcChimneyOverride: TRzCheckBox
                Left = 10
                Top = 278
                Width = 190
                Height = 17
                Caption = 'Per-Source Chimney Override'
                State = cbUnchecked
                TabOrder = 9
                Transparent = True
                OnClick = edtSourceParamExit
              end
              object chkSrcChimneyEnabled: TRzCheckBox
                Left = 10
                Top = 300
                Width = 190
                Height = 17
                Caption = 'Source Chimney Enabled'
                State = cbUnchecked
                TabOrder = 10
                Transparent = True
                OnClick = edtSourceParamExit
              end
              object lblSrcChimneyRadius: TRzLabel
                Left = 10
                Top = 326
                Width = 118
                Height = 15
                Caption = 'Chimney R (mm):'
                Transparent = True
              end
              object edtSrcChimneyRadius: TRzEdit
                Left = 154
                Top = 322
                Width = 180
                Height = 23
                Text = '68'
                TabOrder = 11
                OnExit = edtSourceParamExit
              end
              object lblSrcChimneyBottomZ: TRzLabel
                Left = 10
                Top = 354
                Width = 132
                Height = 15
                Caption = 'Chimney Bottom Z (mm):'
                Transparent = True
              end
              object edtSrcChimneyBottomZ: TRzEdit
                Left = 154
                Top = 350
                Width = 180
                Height = 23
                Text = '55'
                TabOrder = 12
                OnExit = edtSourceParamExit
              end
              object lblSrcChimneyHeight: TRzLabel
                Left = 10
                Top = 382
                Width = 118
                Height = 15
                Caption = 'Chimney H (mm):'
                Transparent = True
              end
              object edtSrcChimneyHeight: TRzEdit
                Left = 154
                Top = 378
                Width = 180
                Height = 23
                Text = '240'
                TabOrder = 13
                OnExit = edtSourceParamExit
              end
            end
            object grpSourceDischarge: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 571
              Width = 346
              Height = 228
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Racetrack && Discharge'
              TabOrder = 2
              Transparent = True
              object chkSrcUseBField: TRzCheckBox
                Left = 10
                Top = 24
                Width = 190
                Height = 17
                Caption = 'Use Imported B-Field CSV'
                State = cbUnchecked
                TabOrder = 0
                Transparent = True
                OnClick = edtSourceParamExit
              end
              object lblSrcBFieldPath: TRzLabel
                Left = 10
                Top = 50
                Width = 82
                Height = 15
                Caption = 'B-Field CSV:'
                Transparent = True
              end
              object edtSrcBFieldPath: TRzEdit
                Left = 154
                Top = 46
                Width = 180
                Height = 23
                TabOrder = 1
                OnExit = edtSourceParamExit
              end
              object lblSrcRacetrackR0: TRzLabel
                Left = 10
                Top = 78
                Width = 112
                Height = 15
                Caption = 'Racetrack R0 (mm):'
                Transparent = True
              end
              object edtSrcRacetrackR0: TRzEdit
                Left = 154
                Top = 74
                Width = 180
                Height = 23
                Text = '30'
                TabOrder = 2
                OnExit = edtSourceParamExit
              end
              object lblSrcRacetrackSigma: TRzLabel
                Left = 10
                Top = 106
                Width = 128
                Height = 15
                Caption = 'Racetrack Sigma (mm):'
                Transparent = True
              end
              object edtSrcRacetrackSigma: TRzEdit
                Left = 154
                Top = 102
                Width = 180
                Height = 23
                Text = '7'
                TabOrder = 3
                OnExit = edtSourceParamExit
              end
              object lblSrcIonCurrent: TRzLabel
                Left = 10
                Top = 134
                Width = 92
                Height = 15
                Caption = 'Ion Current (A):'
                Transparent = True
              end
              object edtSrcIonCurrent: TRzEdit
                Left = 154
                Top = 130
                Width = 180
                Height = 23
                Text = '0.65'
                TabOrder = 4
                OnExit = edtSourceParamExit
              end
              object lblSrcPowerW: TRzLabel
                Left = 10
                Top = 162
                Width = 118
                Height = 15
                Caption = 'Discharge Power (W):'
                Transparent = True
              end
              object edtSrcPowerW: TRzEdit
                Left = 154
                Top = 158
                Width = 180
                Height = 23
                Text = '250'
                TabOrder = 5
                OnExit = edtSourceParamExit
              end
              object lblSrcNegIonOverride: TRzLabel
                Left = 10
                Top = 190
                Width = 134
                Height = 15
                Caption = 'Neg-Ion Yield (-1=auto):'
                Transparent = True
              end
              object edtSrcNegIonOverride: TRzEdit
                Left = 154
                Top = 186
                Width = 180
                Height = 23
                Text = '-1'
                TabOrder = 6
                OnExit = edtSourceParamExit
              end
            end
          end
        end
        object tsGasReactive: TRzTabSheet
          Caption = 'Gas && Reactive'
          object sbGasReactive: TScrollBox
            AlignWithMargins = True
            Left = 3
            Top = 3
            Width = 370
            Height = 690
            Align = alClient
            BorderStyle = bsNone
            TabOrder = 0
            object grpGas: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 346
              Height = 278
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Process Gas && Pumping'
              TabOrder = 0
              Transparent = True
              object lblPressureAr: TRzLabel
                Left = 10
                Top = 26
                Width = 116
                Height = 15
                Caption = 'Pressure Ar (mTorr):'
                Transparent = True
              end
              object edtPressureAr: TRzEdit
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Text = '2'
                TabOrder = 0
              end
              object lblPressureO2: TRzLabel
                Left = 10
                Top = 54
                Width = 120
                Height = 15
                Caption = 'Pressure O2 (mTorr):'
                Transparent = True
              end
              object edtPressureO2: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 1
              end
              object lblPressureN2: TRzLabel
                Left = 10
                Top = 82
                Width = 120
                Height = 15
                Caption = 'Pressure N2 (mTorr):'
                Transparent = True
              end
              object edtPressureN2: TRzEdit
                Left = 186
                Top = 78
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 2
              end
              object lblFlowAr: TRzLabel
                Left = 10
                Top = 110
                Width = 92
                Height = 15
                Caption = 'Flow Ar (sccm):'
                Transparent = True
              end
              object edtFlowAr: TRzEdit
                Left = 186
                Top = 106
                Width = 148
                Height = 23
                Text = '30'
                TabOrder = 3
              end
              object lblFlowO2: TRzLabel
                Left = 10
                Top = 138
                Width = 96
                Height = 15
                Caption = 'Flow O2 (sccm):'
                Transparent = True
              end
              object edtFlowO2: TRzEdit
                Left = 186
                Top = 134
                Width = 148
                Height = 23
                Text = '8'
                TabOrder = 4
              end
              object lblFlowN2: TRzLabel
                Left = 10
                Top = 166
                Width = 96
                Height = 15
                Caption = 'Flow N2 (sccm):'
                Transparent = True
              end
              object edtFlowN2: TRzEdit
                Left = 186
                Top = 162
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 5
              end
              object lblPumpSpeed: TRzLabel
                Left = 10
                Top = 194
                Width = 110
                Height = 15
                Caption = 'Pump Speed (L/s):'
                Transparent = True
              end
              object edtPumpSpeed: TRzEdit
                Left = 186
                Top = 190
                Width = 148
                Height = 23
                Text = '120'
                TabOrder = 6
              end
              object lblGasTempK: TRzLabel
                Left = 10
                Top = 222
                Width = 86
                Height = 15
                Caption = 'Gas Temp (K):'
                Transparent = True
              end
              object edtGasTempK: TRzEdit
                Left = 186
                Top = 218
                Width = 148
                Height = 23
                Text = '300'
                TabOrder = 7
              end
              object lblRarefactionAlpha: TRzLabel
                Left = 10
                Top = 250
                Width = 116
                Height = 15
                Caption = 'Rarefaction Alpha:'
                Transparent = True
              end
              object edtRarefactionAlpha: TRzEdit
                Left = 186
                Top = 246
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 8
              end
            end
            object grpReactive: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 287
              Width = 346
              Height = 278
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Berg Reactive Model'
              TabOrder = 1
              Transparent = True
              object chkReactiveEnabled: TRzCheckBox
                Left = 10
                Top = 24
                Width = 180
                Height = 17
                Caption = 'Reactive Sputtering Enabled'
                Checked = True
                State = cbChecked
                TabOrder = 0
                Transparent = True
                OnClick = chkReactiveEnabledClick
              end
              object lblInitThetaO: TRzLabel
                Left = 10
                Top = 52
                Width = 102
                Height = 15
                Caption = 'Initial theta_O:'
                Transparent = True
              end
              object edtInitThetaO: TRzEdit
                Left = 186
                Top = 48
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 1
              end
              object lblInitThetaN: TRzLabel
                Left = 10
                Top = 80
                Width = 102
                Height = 15
                Caption = 'Initial theta_N:'
                Transparent = True
              end
              object edtInitThetaN: TRzEdit
                Left = 186
                Top = 76
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 2
              end
              object lblDispRate: TRzLabel
                Left = 10
                Top = 108
                Width = 150
                Height = 15
                Caption = 'O/N Displacement Rate:'
                Transparent = True
              end
              object edtDispRate: TRzEdit
                Left = 186
                Top = 104
                Width = 148
                Height = 23
                Text = '1'
                TabOrder = 3
              end
              object lblAlphaTargetO2: TRzLabel
                Left = 10
                Top = 136
                Width = 114
                Height = 15
                Caption = 'Alpha Target O2:'
                Transparent = True
              end
              object edtAlphaTargetO2: TRzEdit
                Left = 186
                Top = 132
                Width = 148
                Height = 23
                Text = '0.8'
                TabOrder = 4
              end
              object lblAlphaWallO2: TRzLabel
                Left = 10
                Top = 164
                Width = 106
                Height = 15
                Caption = 'Alpha Wall O2:'
                Transparent = True
              end
              object edtAlphaWallO2: TRzEdit
                Left = 186
                Top = 160
                Width = 148
                Height = 23
                Text = '0.8'
                TabOrder = 5
              end
              object lblAlphaTargetN2: TRzLabel
                Left = 10
                Top = 192
                Width = 114
                Height = 15
                Caption = 'Alpha Target N2:'
                Transparent = True
              end
              object edtAlphaTargetN2: TRzEdit
                Left = 186
                Top = 188
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 6
              end
              object lblAlphaWallN2: TRzLabel
                Left = 10
                Top = 220
                Width = 106
                Height = 15
                Caption = 'Alpha Wall N2:'
                Transparent = True
              end
              object edtAlphaWallN2: TRzEdit
                Left = 186
                Top = 216
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 7
              end
              object lblYieldVoltageExp: TRzLabel
                Left = 10
                Top = 248
                Width = 128
                Height = 15
                Caption = 'Yield Voltage Exp:'
                Transparent = True
              end
              object edtYieldVoltageExp: TRzEdit
                Left = 186
                Top = 244
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 8
              end
            end
          end
        end
        object tsSubstratePlasma: TRzTabSheet
          Caption = 'Substrate && Plasma'
          object sbSubstratePlasma: TScrollBox
            AlignWithMargins = True
            Left = 3
            Top = 3
            Width = 370
            Height = 690
            Align = alClient
            BorderStyle = bsNone
            TabOrder = 0
            object grpSubstrateGeom: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 346
              Height = 224
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Substrate Geometry'
              TabOrder = 0
              Transparent = True
              object lblSubWidthX: TRzLabel
                Left = 10
                Top = 26
                Width = 124
                Height = 15
                Caption = 'Substrate Width X (mm):'
                Transparent = True
              end
              object edtSubWidthX: TRzEdit
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Text = '20'
                TabOrder = 0
                OnExit = edtGeomParamExit
              end
              object lblSubWidthY: TRzLabel
                Left = 10
                Top = 54
                Width = 124
                Height = 15
                Caption = 'Substrate Width Y (mm):'
                Transparent = True
              end
              object edtSubWidthY: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '36'
                TabOrder = 1
                OnExit = edtGeomParamExit
              end
              object lblHolderArea: TRzLabel
                Left = 10
                Top = 82
                Width = 112
                Height = 15
                Caption = 'Holder Area (mm^2):'
                Transparent = True
              end
              object edtHolderArea: TRzEdit
                Left = 186
                Top = 78
                Width = 148
                Height = 23
                Text = '2500'
                TabOrder = 2
              end
              object lblSubMotion: TRzLabel
                Left = 10
                Top = 110
                Width = 102
                Height = 15
                Caption = 'Substrate Motion:'
                Transparent = True
              end
              object cmbSubstrateMotion: TRzComboBox
                Left = 186
                Top = 106
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 3
                OnChange = cmbSubstrateMotionChange
                Items.Strings = (
                  'Static'
                  'Rotate')
                ItemIndex = 0
              end
              object chkSubInsulating: TRzCheckBox
                Left = 10
                Top = 138
                Width = 220
                Height = 17
                Caption = 'Insulating Substrate (Glass)'
                Checked = True
                State = cbChecked
                TabOrder = 4
                Transparent = True
              end
              object lblSubThicknessMm: TRzLabel
                Left = 10
                Top = 164
                Width = 128
                Height = 15
                Caption = 'Substrate Thickness (mm):'
                Transparent = True
              end
              object edtSubThicknessMm: TRzEdit
                Left = 186
                Top = 160
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 5
              end
              object lblSubEpsilonR: TRzLabel
                Left = 10
                Top = 192
                Width = 118
                Height = 15
                Caption = 'Dielectric Epsilon_r:'
                Transparent = True
              end
              object edtSubEpsilonR: TRzEdit
                Left = 186
                Top = 188
                Width = 148
                Height = 23
                Text = '4.6'
                TabOrder = 6
              end
            end
            object grpSubstrate: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 233
              Width = 346
              Height = 210
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Bipolar Bias && Resputtering'
              TabOrder = 1
              Transparent = True
              object lblBiasMode: TRzLabel
                Left = 10
                Top = 26
                Width = 72
                Height = 15
                Caption = 'Bias Mode:'
                Transparent = True
              end
              object cmbBiasMode: TRzComboBox
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 0
                OnChange = cmbBiasModeChange
                Items.Strings = (
                  'Floating'
                  'DC'
                  'Pulsed DC'
                  'RF')
                ItemIndex = 0
              end
              object lblBiasV: TRzLabel
                Left = 10
                Top = 54
                Width = 88
                Height = 15
                Caption = 'Bias Voltage (V):'
                Transparent = True
              end
              object edtBiasV: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 1
              end
              object lblBiasOffV: TRzLabel
                Left = 10
                Top = 82
                Width = 98
                Height = 15
                Caption = 'Bias Off Voltage (V):'
                Transparent = True
              end
              object edtBiasOffV: TRzEdit
                Left = 186
                Top = 78
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 2
              end
              object lblBiasFreqKHz: TRzLabel
                Left = 10
                Top = 110
                Width = 98
                Height = 15
                Caption = 'Bias Freq (kHz):'
                Transparent = True
              end
              object edtBiasFreqKHz: TRzEdit
                Left = 186
                Top = 106
                Width = 148
                Height = 23
                Text = '40'
                TabOrder = 3
              end
              object lblBiasDuty: TRzLabel
                Left = 10
                Top = 138
                Width = 98
                Height = 15
                Caption = 'Bias Duty [0..1]:'
                Transparent = True
              end
              object edtBiasDuty: TRzEdit
                Left = 186
                Top = 134
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 4
              end
              object chkIncludeResputter: TRzCheckBox
                Left = 10
                Top = 162
                Width = 160
                Height = 17
                Caption = 'Include Resputtering'
                Checked = True
                State = cbChecked
                TabOrder = 5
                Transparent = True
              end
              object chkIncludeIonBiasResputter: TRzCheckBox
                Left = 10
                Top = 184
                Width = 220
                Height = 17
                Caption = 'Include Ion-Bias Resputtering'
                State = cbUnchecked
                TabOrder = 6
                Transparent = True
              end
            end
            object grpPlasma: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 435
              Width = 346
              Height = 196
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Plasma Parameters'
              TabOrder = 2
              Transparent = True
              object lblPlasmaVp0: TRzLabel
                Left = 10
                Top = 26
                Width = 112
                Height = 15
                Caption = 'Plasma Potential Vp0:'
                Transparent = True
              end
              object edtPlasmaVp0: TRzEdit
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Text = '15'
                TabOrder = 0
              end
              object lblPlasmaTe: TRzLabel
                Left = 10
                Top = 54
                Width = 118
                Height = 15
                Caption = 'Electron Temp Te (eV):'
                Transparent = True
              end
              object edtPlasmaTe: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '2.5'
                TabOrder = 1
              end
              object lblPlasmaNiScale: TRzLabel
                Left = 10
                Top = 82
                Width = 110
                Height = 15
                Caption = 'Ion Density Scale:'
                Transparent = True
              end
              object edtPlasmaNiScale: TRzEdit
                Left = 186
                Top = 78
                Width = 148
                Height = 23
                Text = '1e16'
                TabOrder = 2
              end
              object lblPlasmaMetalIonFrac: TRzLabel
                Left = 10
                Top = 110
                Width = 114
                Height = 15
                Caption = 'Metal Ion Fraction:'
                Transparent = True
              end
              object edtPlasmaMetalIonFrac: TRzEdit
                Left = 186
                Top = 106
                Width = 148
                Height = 23
                Text = '0.02'
                TabOrder = 3
              end
              object lblPlasmaDissocO2: TRzLabel
                Left = 10
                Top = 138
                Width = 118
                Height = 15
                Caption = 'O2 Dissoc Fraction:'
                Transparent = True
              end
              object edtPlasmaDissocO2: TRzEdit
                Left = 186
                Top = 134
                Width = 148
                Height = 23
                Text = '0.1'
                TabOrder = 4
              end
              object lblPlasmaDissocN2: TRzLabel
                Left = 10
                Top = 166
                Width = 118
                Height = 15
                Caption = 'N2 Dissoc Fraction:'
                Transparent = True
              end
              object edtPlasmaDissocN2: TRzEdit
                Left = 186
                Top = 162
                Width = 148
                Height = 23
                Text = '0.05'
                TabOrder = 5
              end
            end
          end
        end
        object tsProbesSolver: TRzTabSheet
          Caption = 'Probes && Solver'
          object sbProbesSolver: TScrollBox
            AlignWithMargins = True
            Left = 3
            Top = 3
            Width = 370
            Height = 690
            Align = alClient
            BorderStyle = bsNone
            TabOrder = 0
            object grpSim: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 346
              Height = 358
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Monte Carlo Transport Solver'
              TabOrder = 0
              Transparent = True
              object lblPotential: TRzLabel
                Left = 10
                Top = 26
                Width = 108
                Height = 15
                Caption = 'Scattering Potential:'
                Transparent = True
              end
              object cmbPotential: TRzComboBox
                Left = 186
                Top = 22
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 0
                Items.Strings = (
                  'ZBL'
                  'KrC')
                ItemIndex = 0
              end
              object lblChiMinDeg: TRzLabel
                Left = 10
                Top = 54
                Width = 100
                Height = 15
                Caption = 'Chi Min (deg):'
                Transparent = True
              end
              object edtChiMinDeg: TRzEdit
                Left = 186
                Top = 50
                Width = 148
                Height = 23
                Text = '0.5'
                TabOrder = 1
              end
              object lblGridNx: TRzLabel
                Left = 10
                Top = 82
                Width = 68
                Height = 15
                Caption = 'Grid Nx / Ny:'
                Transparent = True
              end
              object edtGridNx: TRzEdit
                Left = 186
                Top = 78
                Width = 70
                Height = 23
                Text = '40'
                TabOrder = 2
              end
              object edtGridNy: TRzEdit
                Left = 264
                Top = 78
                Width = 70
                Height = 23
                Text = '72'
                TabOrder = 3
              end
              object lblNumParticles: TRzLabel
                Left = 10
                Top = 110
                Width = 112
                Height = 15
                Caption = 'Monte Carlo Rays:'
                Transparent = True
              end
              object edtNumParticles: TRzEdit
                Left = 186
                Top = 106
                Width = 148
                Height = 23
                Text = '200000'
                TabOrder = 4
              end
              object lblDepTimeSec: TRzLabel
                Left = 10
                Top = 138
                Width = 118
                Height = 15
                Caption = 'Deposition Time (s):'
                Transparent = True
              end
              object edtDepTimeSec: TRzEdit
                Left = 186
                Top = 134
                Width = 148
                Height = 23
                Text = '120'
                TabOrder = 5
              end
              object lblSeed: TRzLabel
                Left = 10
                Top = 166
                Width = 88
                Height = 15
                Caption = 'PRNG Seed:'
                Transparent = True
              end
              object edtSeed: TRzEdit
                Left = 186
                Top = 162
                Width = 148
                Height = 23
                Text = '42'
                TabOrder = 6
              end
              object lblNumThreads: TRzLabel
                Left = 10
                Top = 194
                Width = 128
                Height = 15
                Caption = 'CPU Threads (0=auto):'
                Transparent = True
              end
              object edtNumThreads: TRzEdit
                Left = 186
                Top = 190
                Width = 148
                Height = 23
                Text = '0'
                TabOrder = 7
              end
              object chkRecordBladePackets: TRzCheckBox
                Left = 10
                Top = 222
                Width = 220
                Height = 17
                Caption = 'Record Blade-Plane Packets'
                Checked = True
                State = cbChecked
                TabOrder = 8
                Transparent = True
              end
              object chkTimeSlicedBlade: TRzCheckBox
                Left = 10
                Top = 246
                Width = 220
                Height = 17
                Caption = 'Use Time-Sliced Blade Trajectory'
                State = cbUnchecked
                TabOrder = 9
                Transparent = True
              end
              object chkSplitMolecular: TRzCheckBox
                Left = 10
                Top = 270
                Width = 220
                Height = 17
                Caption = 'Split Molecular Impacts (LAMMPS)'
                Checked = True
                State = cbChecked
                TabOrder = 10
                Transparent = True
              end
              object chkUseGpu: TRzCheckBox
                Left = 10
                Top = 294
                Width = 240
                Height = 17
                Caption = 'Use DirectCompute GPU (Auto Fallback)'
                Checked = True
                State = cbChecked
                TabOrder = 11
                Transparent = True
              end
              object lblStaticFilter: TRzLabel
                Left = 10
                Top = 324
                Width = 120
                Height = 15
                Caption = 'Static Map Filter:'
                Transparent = True
              end
              object cmbStaticFilter: TRzComboBox
                Left = 186
                Top = 320
                Width = 148
                Height = 23
                Style = csDropDownList
                TabOrder = 12
                Items.Strings = (
                  '2D Light (80 hits)'
                  '2D Strong (6000 hits)'
                  'On-Axis Symmetry'
                  'Both (Sym + Strong)'
                  'Off (Raw MC)')
                ItemIndex = 3
              end
            end
            object grpProbes: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 367
              Width = 346
              Height = 168
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'MD Virtual Probes'
              TabOrder = 1
              Transparent = True
              object pnlProbeBtns: TRzPanel
                AlignWithMargins = True
                Left = 5
                Top = 19
                Width = 336
                Height = 32
                Align = alTop
                BorderOuter = fsFlatRounded
                TabOrder = 0
                Transparent = True
                object btnAddProbe: TRzButton
                  Left = 6
                  Top = 3
                  Width = 90
                  Height = 24
                  Caption = 'Add Probe'
                  TabOrder = 0
                  OnClick = btnAddProbeClick
                end
                object btnRemoveProbe: TRzButton
                  Left = 104
                  Top = 3
                  Width = 102
                  Height = 24
                  Caption = 'Remove Probe'
                  TabOrder = 1
                  OnClick = btnRemoveProbeClick
                end
              end
              object grdProbes: TStringGrid
                AlignWithMargins = True
                Left = 5
                Top = 57
                Width = 336
                Height = 106
                Align = alClient
                ColCount = 4
                DefaultRowHeight = 21
                FixedCols = 0
                RowCount = 2
                Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
                TabOrder = 1
                ColWidths = (
                  100
                  72
                  72
                  72)
              end
            end
            object grpBladeTraj: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 509
              Width = 346
              Height = 168
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Blade Trajectory Schedule'
              TabOrder = 2
              Transparent = True
              object pnlTrajBtns: TRzPanel
                AlignWithMargins = True
                Left = 5
                Top = 19
                Width = 336
                Height = 32
                Align = alTop
                BorderOuter = fsFlatRounded
                TabOrder = 0
                Transparent = True
                object btnAddTrajPt: TRzButton
                  Left = 6
                  Top = 3
                  Width = 90
                  Height = 24
                  Caption = 'Add Point'
                  TabOrder = 0
                  OnClick = btnAddTrajPtClick
                end
                object btnRemoveTrajPt: TRzButton
                  Left = 104
                  Top = 3
                  Width = 102
                  Height = 24
                  Caption = 'Remove Point'
                  TabOrder = 1
                  OnClick = btnRemoveTrajPtClick
                end
              end
              object grdBladeTraj: TStringGrid
                AlignWithMargins = True
                Left = 5
                Top = 57
                Width = 336
                Height = 106
                Align = alClient
                ColCount = 2
                DefaultRowHeight = 21
                FixedCols = 0
                RowCount = 2
                Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
                TabOrder = 1
                ColWidths = (
                  150
                  160)
              end
            end
            object grpShutterTraj: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 683
              Width = 346
              Height = 150
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Shutter Angle Trajectory'
              TabOrder = 3
              Transparent = True
              object pnlShutterTrajBtns: TRzPanel
                AlignWithMargins = True
                Left = 5
                Top = 19
                Width = 336
                Height = 32
                Align = alTop
                BorderOuter = fsFlatRounded
                TabOrder = 0
                Transparent = True
                object btnAddShutterTrajPt: TRzButton
                  Left = 6
                  Top = 3
                  Width = 90
                  Height = 24
                  Caption = 'Add Point'
                  TabOrder = 0
                  OnClick = btnAddShutterTrajPtClick
                end
                object btnRemoveShutterTrajPt: TRzButton
                  Left = 104
                  Top = 3
                  Width = 102
                  Height = 24
                  Caption = 'Remove Point'
                  TabOrder = 1
                  OnClick = btnRemoveShutterTrajPtClick
                end
              end
              object grdShutterTraj: TStringGrid
                AlignWithMargins = True
                Left = 5
                Top = 57
                Width = 336
                Height = 88
                Align = alClient
                ColCount = 2
                DefaultRowHeight = 21
                FixedCols = 0
                RowCount = 2
                Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
                TabOrder = 1
                ColWidths = (
                  150
                  160)
              end
            end
            object grpHolderTraj: TRzGroupBox
              AlignWithMargins = True
              Left = 3
              Top = 839
              Width = 346
              Height = 150
              Align = alTop
              BorderOuter = fsFlatRounded
              Caption = 'Carousel Holder Trajectory'
              TabOrder = 4
              Transparent = True
              object pnlHolderTrajBtns: TRzPanel
                AlignWithMargins = True
                Left = 5
                Top = 19
                Width = 336
                Height = 32
                Align = alTop
                BorderOuter = fsFlatRounded
                TabOrder = 0
                Transparent = True
                object btnAddHolderTrajPt: TRzButton
                  Left = 6
                  Top = 3
                  Width = 90
                  Height = 24
                  Caption = 'Add Point'
                  TabOrder = 0
                  OnClick = btnAddHolderTrajPtClick
                end
                object btnRemoveHolderTrajPt: TRzButton
                  Left = 104
                  Top = 3
                  Width = 102
                  Height = 24
                  Caption = 'Remove Point'
                  TabOrder = 1
                  OnClick = btnRemoveHolderTrajPtClick
                end
              end
              object grdHolderTraj: TStringGrid
                AlignWithMargins = True
                Left = 5
                Top = 57
                Width = 336
                Height = 88
                Align = alClient
                ColCount = 2
                DefaultRowHeight = 21
                FixedCols = 0
                RowCount = 2
                Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing]
                TabOrder = 1
                ColWidths = (
                  150
                  160)
              end
            end
          end
        end
      end
    end
    object splMain: TSplitter
      AlignWithMargins = True
      Left = 401
      Top = 5
      Width = 5
      Height = 750
      Align = alLeft
    end
    object pnlRight: TRzPanel
      AlignWithMargins = True
      Left = 412
      Top = 5
      Width = 997
      Height = 750
      Align = alClient
      BorderOuter = fsFlatRounded
      TabOrder = 1
      Transparent = True
      object pnlRightTop: TRzPanel
        AlignWithMargins = True
        Left = 5
        Top = 5
        Width = 987
        Height = 602
        Align = alClient
        BorderOuter = fsFlatRounded
        TabOrder = 0
        Transparent = True
        object pgcViews: TRzPageControl
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 977
          Height = 592
          ActivePage = tsChamber3D
          Align = alClient
          TabIndex = 0
          TabOrder = 0
          FixedDimension = 19
          object tsChamber3D: TRzTabSheet
            Caption = 'Chamber 3D'
            inline fraChamber3D: TframeChamber3D
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 967
              Height = 563
              Align = alClient
              TabOrder = 0
            end
          end
          object tsFluxMap: TRzTabSheet
            Caption = 'Flux && Thickness Maps'
            inline fraFluxMap: TframeFluxMap
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 967
              Height = 563
              Align = alClient
              TabOrder = 0
            end
          end
          object tsSheathView: TRzTabSheet
            Caption = 'Sheath, EAD && Reactive'
            inline fraSheathView: TframeSheathView
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 967
              Height = 563
              Align = alClient
              TabOrder = 0
            end
          end
          object tsFitView: TRzTabSheet
            Caption = 'Fit && Optimize'
            inline fraFitView: TframeFitView
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 967
              Height = 563
              Align = alClient
              TabOrder = 0
            end
          end
          object tsMaskDesign: TRzTabSheet
            Caption = 'Mask Design'
            inline fraMaskDesign: TframeMaskDesign
              AlignWithMargins = True
              Left = 3
              Top = 3
              Width = 967
              Height = 563
              Align = alClient
              TabOrder = 0
            end
          end
        end
      end
      object splLog: TSplitter
        AlignWithMargins = True
        Left = 5
        Top = 613
        Width = 987
        Height = 5
        Cursor = crVSplit
        Align = alBottom
      end
      object pnlLog: TRzPanel
        AlignWithMargins = True
        Left = 5
        Top = 624
        Width = 987
        Height = 121
        Align = alBottom
        BorderOuter = fsFlatRounded
        TabOrder = 1
        Transparent = True
        object lblLogTitle: TRzLabel
          AlignWithMargins = True
          Left = 5
          Top = 5
          Width = 977
          Height = 16
          Align = alTop
          Caption = 'Activity && Solver Log'
          Font.Charset = DEFAULT_CHARSET
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
          Transparent = True
        end
        object mmoLog: TRzMemo
          AlignWithMargins = True
          Left = 5
          Top = 27
          Width = 977
          Height = 89
          Align = alClient
          ReadOnly = True
          ScrollBars = ssVertical
          TabOrder = 0
        end
      end
    end
  end
  object mmMain: TMainMenu
    Images = vilMenu
    Left = 168
    Top = 24
    object mniFile: TMenuItem
      Caption = '&File'
      OnClick = mniFileClick
      object mniNewPreset: TMenuItem
        Action = actNewPreset
      end
      object mniDemoProjects: TMenuItem
        Caption = 'Demo &Projects'
        ImageIndex = 1
      end
      object mniOpenDemosFolder: TMenuItem
        Action = actOpenDemosFolder
      end
      object mniSepDemos: TMenuItem
        Caption = '-'
      end
      object mniOpenProject: TMenuItem
        Action = actOpenProject
      end
      object mniImportSourcesXml: TMenuItem
        Caption = 'Import Sources.xml...'
        OnClick = mniImportSourcesXmlClick
      end
      object mniSaveProject: TMenuItem
        Action = actSaveProject
      end
      object mniSaveAs: TMenuItem
        Action = actSaveAs
      end
      object mniSepFile: TMenuItem
        Caption = '-'
      end
      object mniExit: TMenuItem
        Caption = 'E&xit'
        OnClick = mniExitClick
      end
    end
    object mniSimulation: TMenuItem
      Caption = '&Simulation'
      object mniRunCalc: TMenuItem
        Action = actRunCalc
      end
      object mniReactiveSweep: TMenuItem
        Action = actReactiveSweep
      end
      object mniRunFit: TMenuItem
        Action = actRunFit
      end
      object mniOptimize: TMenuItem
        Action = actOptimize
      end
      object mniSepSim1: TMenuItem
        Caption = '-'
      end
      object mniCancel: TMenuItem
        Action = actCancel
      end
      object mniSepSim2: TMenuItem
        Caption = '-'
      end
      object mniExportLammps: TMenuItem
        Action = actExportLammps
      end
    end
    object mniTools: TMenuItem
      Caption = '&Tools'
      object mniMaterialsDb: TMenuItem
        Action = actMaterialsDb
      end
      object mniGpuInfo: TMenuItem
        Action = actGpuInfo
      end
    end
    object mniHelp: TMenuItem
      Caption = '&Help'
      object mniHelpManual: TMenuItem
        Action = actHelpManual
      end
      object mniSepHelp: TMenuItem
        Caption = '-'
      end
      object mniAbout: TMenuItem
        Action = actAbout
      end
    end
  end
  object actList: TActionList
    Images = vilMenu
    Left = 216
    Top = 24
    object actNewPreset: TAction
      Category = 'File'
      Caption = '&New Preset'
      Hint = 'Reset to default chamber preset'
      ImageIndex = 0
      ShortCut = 16462
      OnExecute = actNewPresetExecute
    end
    object actOpenDemosFolder: TAction
      Category = 'File'
      Caption = 'Open Demo Projects &Folder...'
      Hint = 'Open the visible Documents\PVDCalc\Demos folder in Explorer'
      ImageIndex = 1
      OnExecute = actOpenDemosFolderExecute
    end
    object actOpenProject: TAction
      Category = 'File'
      Caption = '&Open Project...'
      Hint = 'Open .pvdx project file'
      ImageIndex = 1
      ShortCut = 16463
      OnExecute = actOpenProjectExecute
    end
    object actSaveProject: TAction
      Category = 'File'
      Caption = '&Save Project'
      Hint = 'Save current .pvdx project'
      ImageIndex = 2
      ShortCut = 16467
      OnExecute = actSaveProjectExecute
    end
    object actSaveAs: TAction
      Category = 'File'
      Caption = 'Save Project &As...'
      Hint = 'Save project to a new .pvdx file'
      ImageIndex = 3
      ShortCut = 24659
      OnExecute = actSaveAsExecute
    end
    object actRunCalc: TAction
      Category = 'Simulation'
      Caption = '&Run Forward Calc'
      Hint = 'Run Monte Carlo transport and bipolar sheath calculation (F5)'
      ImageIndex = 4
      ShortCut = 116
      OnExecute = actRunCalcExecute
    end
    object actReactiveSweep: TAction
      Category = 'Simulation'
      Caption = 'Reactive &Hysteresis Sweep'
      Hint = 'Run Berg reactive hysteresis sweep (F6)'
      ImageIndex = 5
      ShortCut = 117
      OnExecute = actReactiveSweepExecute
    end
    object actRunFit: TAction
      Category = 'Simulation'
      Caption = '&Fit Chamber Parameters'
      Hint = 'Run LFPSO chamber parameter calibration (F7)'
      ImageIndex = 6
      ShortCut = 118
      OnExecute = actRunFitExecute
    end
    object actOptimize: TAction
      Category = 'Simulation'
      Caption = '&Optimize Blade Ramp'
      Hint = 'Optimize LVF linear blade trajectory (F8)'
      ImageIndex = 7
      ShortCut = 119
      OnExecute = actOptimizeExecute
    end
    object actCancel: TAction
      Category = 'Simulation'
      Caption = '&Cancel Job'
      Enabled = False
      Hint = 'Cancel active background simulation (Shift+Esc)'
      ImageIndex = 8
      ShortCut = 16411
      OnExecute = actCancelExecute
    end
    object actExportLammps: TAction
      Category = 'Simulation'
      Caption = '&Export LAMMPS Bundle...'
      Hint = 'Export 3D EAD and LAMMPS impact schedule'
      ImageIndex = 9
      ShortCut = 16453
      OnExecute = actExportLammpsExecute
    end
    object actMaterialsDb: TAction
      Category = 'Tools'
      Caption = '&Materials Database...'
      Hint = 'Inspect loaded materials.json library'
      ImageIndex = 10
      OnExecute = actMaterialsDbExecute
    end
    object actGpuInfo: TAction
      Category = 'Tools'
      Caption = '&GPU Compute Status...'
      Hint = 'Check DirectCompute GPU device status'
      ImageIndex = 11
      OnExecute = actGpuInfoExecute
    end
    object actHelpManual: TAction
      Category = 'Help'
      Caption = '&User Manual'
      Hint = 'Open PVDCalc HTML User Manual (F1)'
      ImageIndex = 12
      ShortCut = 112
      OnExecute = actHelpManualExecute
    end
    object actAbout: TAction
      Category = 'Help'
      Caption = '&About PVDCalc...'
      Hint = 'About PVDCalc'
      ImageIndex = 13
      OnExecute = actAboutExecute
    end
  end
  object dlgOpenProject: TOpenDialog
    DefaultExt = 'pvdx'
    Filter = 'PVDCalc Project (*.pvdx)|*.pvdx|All Files (*.*)|*.*'
    Left = 264
    Top = 24
  end
  object dlgOpenSourcesXml: TOpenDialog
    DefaultExt = 'xml'
    Filter = 'Chamber Sources XML (*.xml)|*.xml|All Files (*.*)|*.*'
    Left = 216
    Top = 24
  end
  object dlgSaveProject: TSaveDialog
    DefaultExt = 'pvdx'
    Filter = 'PVDCalc Project (*.pvdx)|*.pvdx|All Files (*.*)|*.*'
    Options = [ofOverwritePrompt, ofHideReadOnly, ofEnableSizing]
    Left = 312
    Top = 24
  end
  object icMain: TImageCollection
    Images = <
      item
        Name = 'new_preset'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F4000006D449444154789CB5576B6C54C715FE66E6DE5DEFDD8777D736C60B75
              6C13A3A6640BA1856C6252532B28691335312909A53825A1A99AAA3FA246A52A
              2AA1B4A8554823D1975412211948D546A4B42455D3479A088A4A6CA0C510533F
              82D310B37EC5AFBBEBF5EEBD7766AA59EF3AC6C1891BE34F1ADDBB7B67E67CE7
              9C6F66CE0053B16103C3BC63270540F2BFC8942FEA5D2E8E6DBE9E13D75D1022
              2C840054F76B0002666954FEB5FB64E3A9A9F6C804A99D14BB76C9486CCB1392
              EADFA784400A1BE40A7E7381040805A80BC24E1F26C279347EEAE090E240505B
              ABE1D831A774D5E65DBA27F84481CEF7DDBE3AFA8BBA5B570C0F8F8F319D7339
              17D3B6C588E1D34477DFA0EBB9178FAD1F4D5A4F713BF34A4FD3757760C30592
              75B17CF5E64A472BE8F2E874FFD0BF0F7D756834E503A0F4A08CAB3EB3D586C8
              B5AB818403C66875DD371AE243E983B635B6B1AFA9F1F96C862DA2D51342B16E
              ED8ABDCA784BCB45C3344D2D1E4FB872248667D99CCE9E1EB7699AFAF4168FC7
              F5A633174B9AFEF093DFC149F540C887956D2D9B2122C21036EA3EBD544DC22A
              2B4B7832494824E24F6F7DFC67D5FF7CA363A39DB1A41092BC4F944AA73A130B
              A3F7D08A4581BF3FF7ED9AE39D3D097F75999F4FED160804643C9E50A32D4669
              8F0D1E9A2400491C1082E1A1543EEC181B4B12C09FEE78A777C9E818DF66B875
              B85CDAC4C7A99012A00C29E1C21BAD6D2B819A574ACBFC221E8FD3482472D574
              48489D1092798F406E35E82ED7F4F989D7E3B2D2A9A4F3F39D8F8DACAD59EE24
              CC14212C2709093046309A4C93AFED3D597869A0EFF6AA355F69EC3A71606B20
              12F177F6F4B0EAB2327E750E1336E90C8299D255A88E9A6114B080A1317FC060
              01BF27DBFCD9A7C1023E8349295DA521AF6D733454AD79783F00B3BAAC2C950B
              FB8CA098251C47C011806373384EAED91C9C73D85C60249122B5B7C5F8AA9B6F
              1E4F69A1864FDEFF64E3D37FBABC2812F13BA639F38642674B809289BD841032
              D92823E04222E42F102BAB8BEDDFBED659D0962CF5042B63B6B628F6E5237F39
              FD68C8EF1E796B2039E332D63047280D3246B1E3C1D58907EA4698C7C5901C4B
              F3EFEE39184CF1548632B592FB00F8E687002140C672C8829047942FF071A601
              A699E162AC9F66AC940AD5078ED7E64A204FC2E112A66511A6518C8C6508A80E
              4A95F71F0C8A6B06B582253C051A42419FCC3A2E39191C36D9BC13105242D775
              040BDDF2EDEE77E9DF5E6D7639B603E6765B4585061F4FA5C8BCA5404809C3AD
              CBCBFD436CC7EE7DDEE6739DAE9424C4C5A8E023A986F25BB7C663D1E87ED334
              7D57961FD7808094122E4D87327EDF83DB837D9E425AB1E521C85011A863D34C
              5B5BF9C06BC77F7943DDD717FDE7D55FEDBCF076575124E2BF76299002300A20
              77ECDEE753C6973DFE1802559578B6AE0AF5CB1683DE562BCAEE5FCF4793E9ED
              9F7F64F76762D12A73FAD14E3FB27129E176EBE8786B80359FEBD42BEEB91B4C
              70F89C0C6E0A17A0DAC7A027466928BA4C7A97DD88F6B36D5F54F5C9B432101F
              9D8090F0B8213B3A2FB1A42004E1623CBDB21847EF5892DDB2D75704D17CEF52
              44436EC24B4A613BD64D00DCF9D3F6FFD68090028203424C2C37253E9B033EBF
              4752C155CEF17277121786C6F1405508E787D368EA4BA06F9C80D996E084A85A
              E37D27A3F6A196099590E086C7C30D068704DC84D1F76AB5B5B77C82579786AC
              C1B367D90B25A54C3307B169491067FA93F861EB082A3C5458EDED7A301CFE73
              2E05FA8C046CCB9ABE4EA495B13497C7C37EB0F750F14F033E702E267757750E
              681AC350DAC1C8F113082C8EA0307AA3F3AD73A3A43F4DB2C6078EFE51777A2F
              B73DF9EB1F1D06500820315507DAC44C137F183EFF6405E3F5FA94939A37E01B
              2CD006FFD1DAD1A58E6042A76A8800824BE2F51AC245247DA7F140CD707485F6
              66C902302B03ABBD8339FDF1963BEFAA7BE8CE1BAE1B7EFD7C57612C5AA5ACA9
              5490490204AA24A3A277D054E121C96492A872CA344DEF4BCF6C3F0B60DD8725
              4AB9F1854776D7B4B6B4D473C759CE891C0917875FDEF3CCF78EAE5BF9F1A196
              968B8122C3500E5229A40F0463F9815878CB96558C799AC35EF69DEE93FBF734
              9DBE58928F82AA0D5374E6AD340FB5DDC6A251339767750A2963CA53FFEBE7BB
              748F90F2B3B5CBFBD76CDC56F3AFD6DE138E95DAD6D77CE02992BD0F1E3ECC17
              AE6E38C25C46FDC74A029B4F1ED9F37B55BDE63DC3ECC1726344EE997FCF7A5E
              FFCD1F7FEA4CCB7F7FC33997064F2F7FF373D7ABCA77220AE56B36051DC7FD3C
              D13DEBE08CF7504A7B09A44AD19C6E46B9F9B994D210D4BD943BD62570FBBEDE
              53874EAB2B613EB4939E96C5B66C82C49724645156E63981CE1592108B69EC68
              66F0DD6707DB5F4C4CDC92775D51B64F4663FE91BDA267F13FE8490FAAD16C74
              270000000049454E44AE426082}
          end>
      end
      item
        Name = 'open_project'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000069849444154789CB5576B6C14D715FEEE9D999DDDD907EB1786A1E0E2
              60DA346D20A5A134504CDCB869D41F11891C11EA486E52296A04FD9156A1AA0A
              D4414A54A2085AA5540E22A2A44D1A10B450294181484669953A3C8D4A2A6A0C
              2636BB7EED2EFB9CDDD9997BAAD9B51DDBD4F652934F5A69F7CECEFDBEF3B8E7
              9C0B8C47539384CF1DDB390036FA8B8D7BE27CA72FAC6A5E6233D7F72144B910
              0270FE7E07C0209932A7F7FB3EDA7F7A3C1F2B8ADACED1DA4AFAAA966DC4955F
              71C640220F3641DF6C4000E3007741E4B38798B07E1C3A7D20EA6860A8AF9771
              EA94557D7F73ABE2096E732B76DB432BBFF65AC303CB6331232D29B64DB3A1CE
              9B12D37CB2E81B88B8FE78ECD463F194F98A9DCF9D0C77D43C8CA64F58C1C445
              2B9B175BB2FBAA47E1FBA2E7DFFC51349EF10170F26156E493C0CA035ABCAEE1
              B9A742D1EC81BC99DE30D0B1FF1DD979623279BDC4381AD72DDFFDFBF6365F67
              67B7B67871953DD38E29C6583A0556ED2531E37F5329D671B6BBAAAE6EFEE185
              0F3CFD6B087A1A40510031510E9147C33796C61CCB1DF2402030ADF52180EB80
              093F442809B7EEC7B4229CFD42A1A493D2A6C479380FBBCC592FE63831CB4988
              58345392DBC349483A90FADDB9DEB93BCE0E2CD6FD488792A59F1702298C399C
              40C103A3A74171B9C6C81DB543C6E02D9BC64D595A7B774DFF731FF6AEBD64D0
              216296FFCC896B3F6F7FA4F637BD1655044ACB1B021539E5A9E2A5EB7AFAAB41
              DD60C53C2D20124BF0729F5B3CD17EBDF152C27A97CB924156568D7BE7EC5E77
              BCC71500F62400778922309500AEEB7AA6A1796B63F5377FB8DACCE6043151F0
              44EDBA67517DDFC6F4BF3F1D6EF15757EFB1A3C359832B9BB56CE2D598E05B5E
              FDF8C6D19F2EF50E7646B22E4DD09808AFD747BAEE17250BA8080632952B7EF0
              50DA92376B8A0B8C7380085CE288C70522BB7EDBF3C6FD953BF73EFE93673237
              D39E771FAE7D19C02E0009E7FD6541A427F32412096D62E19D5A00223713ECAE
              079F4D6B2AB3FEBA77FB60C0AF4979330FD5EDC2E5EE3EFEFC8B6D5F6C3A72BE
              E3BEAFFCE7925A5767376EDEFDA8140A4729E8F330CB16205164629C7296603E
              AFFBE6DF5EFFC5858181B00BF0CF2CC00191E00C4C76C8FD3E8F64592E1011BE
              B562091D6CDB16D9FAE29EF9BD57BB17F40EDF44ACE3E25BB669029C4D8C3E09
              B8352F544938F5BF3EC3332A2641C60CC85B16140E9215094E242C13A899E717
              7FDEB365E8DC273DF2E0505452BFF3C22DF11582E0F7B9AD2D2FEDABBCF8AF2B
              A98A391EE35AEF15EDB604084108785CF4F6075D9EA37FBFAABA15C69CD42241
              05433D1E37298A4C242687BC08894B94F17E9957DDB37059605D4BFB133B2EEC
              3FFECA823F8031A924015C62481A167BEBE465AD3F6EF005F3E6D89665B3914E
              8AA8997672734A384738AFB8C8E5F796E7B246FDDD7515CF970734F2DFBB9166
              14605902C1808C7F5E0AB9AEF42578CB935F37BEBDBAD64C674C36BE364C0547
              98AACAB4BBEDB0BBA74752831EF9E0AE4D6B2FEEDA94516BD63C234AF0008773
              94DFFBF8BA1A0CBAE9AEDA4A3B1637B82DA8A429A1102A106416E08CF26251B5
              FF4F231D7612CB14D05C402C65E11F17FBD57BBE34D72E2BF708DB1605B71643
              30FD8773865CCEA6745A552496BB70706BC3C9AE70320060429795A71220449E
              647F0D548F86E5F7EAA6D32E24898F08981ECE71F57814EAECBC21F50F66C053
              7D49873893B9F56579AA4DB8A408F875AB7AAEDFD4E705CC78C29891784C8028
              FAFF5CE70D59E43396397CCD5966400A806F660165010FD57CF7973E54D6C8F1
              9429BFB6EFBCE658755B1322114CA7859871E452F1398E53714B85C6FF142062
              09437B6CEBF193C386306CD310F96CA106DD160404BCAA5BD866986BE565D701
              A89AA6D1B402F2A6E9182942A1A47664C7F74E94F9D4632821E65383C0B88C68
              3CAD24128980977CA302D84401545CD07C8596C97C3EA25032E96DEF8C4CEC1C
              FF1752E8EA0A535DDD7C3B954A8E34A9C249F86C206160161817FD9184326E20
              1133CD79A5E1B3A41B1A4A735DF77312E4032B26845C7822B1F7C095D603874F
              34BDF4B30D3B3BCE745775758525679098BD80117263903F58BF6C70CD861756
              0BEE5E42C8BCEEACB3C27DF0D0217BDECAA78E482E6DFDC2AA40F3474776FEC5
              995E47AF4FB3E41EDD83AFDFF4F28AB39D3D6FDBB64D9A9D5D76E59125A9D1D2
              85456B36062D4B7D87299E4658469873DECF40F21D1260139126B8BAD4B6CC4F
              61E71FEF3FFDE619E74A389A8D6396CE5FD5B211842709543152D0EFC8059118
              3325593A9A8B0CEF8D5C3E962CDE925B27E4D898373E7F14AEE805FC173186EB
              18D71F240D0000000049454E44AE426082}
          end>
      end
      item
        Name = 'save_project'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000063149444154789CB5577D6C1445147F6F66F76EF73E6BF1287711A4A1
              879AD0B40822F2A980314621021211212A1A13C5C49018343116AAF10B88318A
              A2101304E3172042484CD410F88B5468B4425083F8EDB5A5F4AED7BBDDEEEDEE
              CC98D96B8F2BD25269F92577BBB3FB66DEEF7DEC9B3700E558B68CC215C77A02
              00D837C2B237F25E5C337D650D43DF5DC07925E71C408A8F0010A8AD10F1D5DF
              47771C2BD7874552EB0934368AC4F4871A045137104410DC01ECC76F38100048
              00880FB863ED46EE3E9E3AB6332D3920CC9DABC091236ED54D2B1B55BDA24153
              D97B0BA6D56E9937A33E93E931A8CA98188E6AC7A6180829FCEFF64EDF87078E
              2CC9E6ED4DCC297CD3DA74ED1DB0EC147A268E9BB6B2DA55B45F7595BC9FFE6E
              D7A3E9AC190200990FC3527E01B03212C826E73DB12A95B6763AB6B1BCBD69C7
              A78A7C63A3B2982281DB6FAD7F63EBE1F7422D2D6702D5D531D6DE6E109054F2
              00DEB5F87709E4C1344D8CE9A37928244A06E4F3796C6A3E134B26E37BC7CE58
              FD1A70B11A008A0404F24AE00ECC9B3A31232D97CAE5F364326E0080775F063E
              9085C55FD85B1200F4542AA72612614F3E128988542A2753DAA684B43AC0AE92
              CF3D0220D00544C8A44DCFEDED864192F1B83171FEE39B4C9BD576A7CF8958F5
              645239BE0EDC82A549D90B952300233ED56A3D79185537977E69ED034F3DB074
              5E474BCB99505DDD04B75C58805011B1709E40EFD7A0FA7CE531770DB3E7E650
              A472CA941BC6419A24A08B51409FFA0FA0E7150440E1CD9563C6C3C87DA3AE4F
              56C3A9933FC033AF7F346EFC988ABB67CEBC317BFA746B20998C977B528028EA
              540609261A66C1A89F349AEDDFF6EC3F9BF79CBCFAAD7DDFF3890FCF5AC7835A
              CEB51D050915C2E1C41FBF2A9F3F74625AC7B77F6D7875C3A3E99F4E34D335CF
              6F9F7CDFBA770EBEFBC2930BEF9E5FDF9D4AA5FCBDE1E907320801200884732E
              C3A2146C9B22222D64AC70216386EDAE9EB0DD6586EDAC19EE69CF44B8C50284
              20ED389751572D9AE3BEF2EC835DB6CB27AF59BFE50BE9DC4422C10DCCFF2776
              643002FD04251B242250A19BA1D111237875D808C62246A0326886E31143D57D
              9694A194407781E19AFB1714562C9A5DE8ECEAAEFDE0934332E19C8BADAB0C51
              3F3A2E70A3C7D67FDB73FC39C6052B5551EF2D32C244A4C770803181B292DA00
              188D86517061462B02BD39731904B077DAB8AAB03BB336EE86FCBEEB2E561B09
              08B01CD789867C8271E169735D57AA258E6D0F58D3954B11906E95D62C9C31BE
              70EFDC1A0BC9C5EB80D48902D0725C342D17C31AE5F8DFCFF5FF13909006CBB5
              0819386F686F190A6A8AB0E9D0B750E55202B2984AA13FDA7234D56912552503
              EF1008E03201213F1573265515CE17E26110E05CC85D491C3CFA87FFEDFD2702
              BA4AC16517AFC632F91C26E0961B62EE9C497714C410182830444817C7A21A6C
              7D6A36682A2D86A59C28088FC08BBB9A65991CF22EAA0C55900B019420CC9A34
              6650B968D0079D79AFCC8F2C0109E9D19CE9404053BCFBF22497EE961E707B3F
              C1114C4251F2401F89BE5F3978DFB8EC5DDF9CCB26C0050845A1721516D07D5C
              B28904D501A48B762B1480D2DE399A5F485C3601CDAFD2D4D90CBEB66D6F65D3
              AF8E8E54C737F79D82D2A7D82F04C5616B970B462EE3DBB8FD8BCAA3CD3FFA75
              CDE77615ACA11170FA974CD4757F77AAAD23DBB06987185D33D51935BE1E367F
              D60C32CA5E4F7D81FDD2D86828084EAE131A367F0DC160B810D4B56EC32805A8
              BFBBA0D411151F0442C5F6A92A189457BD61EDAAC7F2394B1913D5C0822858A0
              4155953698D3209BB5C0B22640C523B5D095B5C0304CB17AC98C9CD41514A122
              91524303450208B22523BCADB35B06186503198944F0E17BE6748F5067ECE9E9
              E83048221126828B102018E73D40F14B206AE3CEBD5F2F7BF9E9E51B9B8E9F89
              9D3EDD2A1B11DABF2BBE3C48CB3B7ACE92DBE6D69D9DB57CDD4C4EB41A01E6B6
              A2F1F23CB87B371B336DD5E7D417583C36165979F4F38DFB64F7DA17DA615ADF
              B70659FCE42B539A5B7EFF98312602CCAAFBE5CE1AAF452A1E4E66ADA8705DFF
              A7A8EAB783DBD34A08694310CA08116042880027FE89CCB5FF04E62C6D3BB6EB
              B83C12F66563C9D2F8F487568080FB058851C58A3332074481685385EE2F749E
              DBDEF9F3815CF194DCD86F572B79E3CAC33BA27BF8175ABCB03FC4E26DB80000
              000049454E44AE426082}
          end>
      end
      item
        Name = 'save_as'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F4000006EB49444154789CB5570B6C54C715BD77E6EDC7FBF38FB5CD161B5130
              6950C85A502C489C4069AC364215252D812283500A691CA2286A2B124A1B6C29
              529BD016C88704115A8C49238A48DB349F9654A216695D7E698D4204714D2936
              CF5EECF5E7EDBEDDB76FE7CD54F3D636B659DB342657DACF9BB9EFDE73EFDCDF
              008CA4D5AB297CEEB48300000E3DE1881DF95FCC585C33C742E70AE0BC80730E
              20D96F0321505321E27847F3C13323F56106D40E02F5F522B478E3B38238EA08
              22089E061C856F2A240090001027F0B4711439AB55CF1CEA951810962E55A0A9
              89152FAAA977E4E43DEB7658FB1EA89CFFF2F27B2AFAFA923A755896988AEAB4
              49D1E353784724EA3CFC76D343037173A7954EFDA5F3D4CCAFC1EA4FD036B1AC
              B2661653DC97731CE440EF3F1B37F50E247C0020E3614ACAC71016043C03E5CB
              1F5FAFF61A87D2A6BE3672EAE01145EE98A8ACA248A07A59C5EE57FFBACFD7D2
              D2E609068BB88E71843800483899AFF1291E8704496030A788FB7CE226E0F178
              1C4F9D6B0B96974F3F567ACF23CF03178F00400680405E003C0DCBBF3CB74F5A
              1E0CE6F050C89F02F09B63E4586302572A1A8C6AFFD0B34FD3340C0402A340C8
              67558D495E9312D299062B5FAEDB0040200344E8EB4D48B7935028A42DFCC6F7
              37F5C48CB5FD3DD779C1AC3009CEACA0CC4878800CA785002E0871388D447FA7
              11B9F4212D0E16B47CF2E7977E1808043CAAAA4A393C9BB304080722A66E0018
              CC0687D3295163615EC02C5CB0AE5C80E3BE7B2BEF02DD550A3DCC325CC1C009
              CB0205D0763121148DE4805991575834A3F8CE59D072F15AD51DD5B5FE4B1FBC
              BA29140AF9B379E206868C4E920D61B45F43C659CAA9A0F5DEAFEAAE7EF3814A
              164B199F963E55FDCBDC95E157F2BEBDE0E5C0CA8A57666C7BF0E749054E9697
              155B27DE78AEE3E1154B621D5DDA863BBE5AFB3A0024C6513E8AC8F85B7686D0
              7EDD54CC749A122454F426DC98602ED4994BFE421F7329481CCCB2688A83B2AB
              EE5163C343CB62DDFDC68679D55B7E0100B1D6D6CE09ABAB32194224B6C379DA
              64FEC8F10B0B9349D385289704495C54E3A66E96702184C5017583E1EEFACDFA
              C5B676EFF90B6D95D240AFD727A604800B408FC769E4BB1D65CE2BD13ACA6FC8
              9315339F2078DD44660BB1984C1205FC3E2FB1384F4C267B52009420C412697C
              78F91C63C5E29906A57893359C0B542881448A2121C4CE518B7320786B5D4499
              8C41C6BBDBE9104E8A8099C2998D4502195E18C185DDDDBA0D2414F2F3CF0440
              92101C1813763FC94A38BA3A65DEC974BB70B8441E0557D59827DBAB641C9137
              EB2099BCC8FAC9C68F60050B02A92F2EDDFCFA5DD55B9E9A3F6F7A4F77F23AF9
              4C1EF87FC93E134A45E1FC357BE3E05C934AB13533966C8C8567CFDE3FD66872
              7B150BB03850C541D2CC30EED72DAC2DADDD6CE55755B148447B71D9FABAAF17
              E47A4D1076A7BDBD0084104015621F557FB40F15970BCB9E789CCBA23B70FAAC
              E2F5390FEDA97BECEFBD03BA0310F8ADD701CB02399A715969B26781ED724A11
              FC5E453CB96DAFFFFCA7EDCABC6D4F0B6E717E75EF6B8A8B251BDB9A1B368DE8
              E9E2960020CA36EA15B91E2AD25C193F0B06534F2A3FFCC72677C58F9F81544F
              0F74FEE688E202F3D7979B1B1E03007F4B4B9B120ECF1E554B94F10412828231
              8B9FF8DBBF14AFC74D196340B2209045C7E375E391631FB8DF7CE7A47BC18EED
              426FEF60D71A1A597168DAF6F3EFEFDBA3699ADDFBE59033F67D259BF2C2BC80
              082EAA71C692167974EBEE6913CEA688C09909D4E982F08EED5C6F6FE7EAE1DF
              3ADC01CFF96BFF68D8D5DAFAA36071B197CBCE188FC770420069D3B42B69B45F
              0B7CF799171B2FB7F734294AB1A0828F5302097AFCDEC4D9E6733B73EFBFEFEE
              C47FDB49E7E137C8B492A29FDC3D6FF6F1D7DEDD5528C3284B5B1E96A7642465
              163C3EBB5C0A55559D077EF6642B007C3C91ED72703976BCB964DD4717EEEC3B
              7DC60223D9FA85D29297AE9CDCBFF7E33FC53C9AA6E5649D09F0C668A7649EE5
              4846785754730C6D689AE68A44F49CF1B447A34912EDD7F495DF7B6E6E7E6EEE
              F38BBE54F6FB837B7EF01F397FB6B46D2952D5180F8502A3CE5CF68550C84F04
              173E40D0875D51B264E3224A734E1778E9D31DCD075E3875B62D28D727EBE5BA
              1EC7F2F2E9D21A0D00DCAA1A735F8D76D3B2C2A05C1B45B20C7F6561F87AD5DA
              ADF77E74A1EB436626B6464E37EC44FB3E78F4A85552B9FE2DEAF4AC2A0D066A
              9ADF7AE177727A1DBA3E4D046290475636FBF8B2F00FC920AB9EF8E9C2732D57
              DEB42C4B782C23FCEF07E7C4E566E67252B52E8F31D71174E454034B761242BA
              1084721B2E2776600B213C9CB8E65ACCBC0A56FA5B5D671ACFCA2BE150340E5B
              3A7DF1C67520E03B0244A15DE2060374AA24104DAAD03FA4A23DFBA397DE8E65
              6EC9F5A36264D81B9F3FD957749BFE071F1B07CD40D8EA890000000049454E44
              AE426082}
          end>
      end
      item
        Name = 'run_calc'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000061649444154789CB5576D4C5357187ECFB9F7B6A5C0058AA0AD823350
              DD664CFD1A51863089F8815BA29B44746814B74C89FAC7C52D5BA290F831DD16
              DD5CE6C75C344A368DD16566D16CBA4D5470A8641233D8C2EACC261485B6705B
              4ADB7BCF39CB6945412922E09334E93DE7DEF33CEF7B9FF3DEF7007447418100
              CF1C9B3100A0AE2BD46D86FF67A3A615A513A49B0F949A28A500FCF621000221
              2862F6D39D2B87AF75E74361519B31949531CBB4159B18964A3142C0A80AA887
              BEC18001200C80754055FF0944B5354DD78EB8B80604393922545468C35F2A2A
              93A2E2371924B27F56C6842F723327BADD9D1D8244081B0CB51A14903146A477
              EE3A75E5A72B5E6FF7063F266AE0BCA37AF41C28A843A11053338AC668A2E156
              9484BF76FD7EF42D57BB2F0600B81F0645FE08904936B65B734B9635B9FC47D4
              6047E1DDEAC3C7453E1344E2420161C87B65E2EEBD17F6C7D4D6DA8D63C62491
              212407AFD78BAA6BEC4956ABF9644A66F10EA0AC1800C20218A226A02AE44E1D
              EBE691737259961F8BBEC1E110864747D3DEE69E04FE4C5393875B3A2860EC50
              8124F0F1B0C719D2B821DC2E5FC4B42B8A82AC66B35B96655A6BB787840F140C
              988410E784AE4D16DE0D924ED76BD49C3FB3E083D5E36695EC0200CD9696E6E2
              D1343484E606A821CC8923DDA128809A3C809DADADD8141FAB114213BC01B476
              E49437AF642CD85064B1C42A56ABB99D67E37E6A07041CC930B20C414B2C785E
              1C6DD210AF0B9AA661BD48E2B273C637B6288752262D3D3B6B79E96C5B5A5AAB
              C512DBF9DBCD9B127F4D4F2B40EC654CB0582C4ADEC633C56D9A61E93813DDC4
              B4E00586000363C2B039B383F2D429A2FB5265EE1F35D7739FCB585E9E979FFB
              E9A9CFD6DF70BA15B9D66E37D8D2D2B4C1640025C4EA833EBF9A4EB16186E20B
              9818A37C38149DE6EDC0FAE4643C62F12232AA782515ACCF17FD70FA5CC5B009
              8BB7EC397131D19696D6D2CD3B0312006E4F00210C01AA761251107A44833006
              A6AA403C5EC1989E8E47152F2723962C91FD71891F6EDBBAB772D2BCF5ABF97D
              56B3B98D7BE349FEC09126180B7D080446C9E3EF15A19010EAF703EDF40BF2E4
              892CB5E41D2D313FDFDC12605F5A262EB99CB5E8BDD7B851F9AF2F6F60180C30
              0E8921BE4E04948989B933D9E8756B48425EDE0BB7EFB59F1C3DE3ED1F5F2DDE
              922DCB32892402C31020B44B2801460892124C6048194991DE00AAAA4D6D76B6
              A503003751AF1007C5CC783D6180753A10F43AD251578F5D97AB848EFA3A353E
              2EF693D2F7577E51B820BB515194045E8ABD5E0FEAB700847078F548DC940292
              2410A3A268A0B1115C972A05A5A606F48896CF9A9BF579F9F6921A0088A9B5DB
              87F5B52DC5C8C1510161113116ECA99A7749DC9DD1D14C53DAA9BBE292E0AEAA
              02EC517E193F61ECAEF3474ACF008081138F494A224FAA0962A40460847D8C92
              769D88D5079D1B4FB7318A318C88527D5570FE5A21682DCD7FA6A48EDC71F5E2
              BE6FF82D9C38292A99F6B71889BD8C6900EDF19B96DB0EDE6E654793A39D819F
              F7E800F19C8B987AEBEB91FB62A5E0BFFD4F8BC914B7AFEEC6B1DDFCD3D1D4E4
              89EFE8F0229BB5FF553062061405A1BCC9A93EFE59687004F5DC095894180D68
              B8F9D871354A120E6EDDB6EEA355F333FF0380B85ABBDD148E38169E1638D284
              A22882A280E4F361E46AF32006208A54ABCE9F3B7DFAADAA436B57CDCF74F374
              2B8A829FA6F6F7990135F8D0705D5D8F4D0E2D1EB7785EF681D20D855B00A0B3
              D66E4FEC8FC1FA00EA298085078C31B1910A062EDD50E8E03D4B4383437EDAF7
              DC0B3DEF371F362408900608D366A722F14BDE0F3CFA8CA228BA505B66350FB8
              596D69E9E07C98511603889B1DEE67404067014B65474E9E2BD8F66EE1CEEAEB
              F624DE6E4547C7742B44614DBD55B37E9177DEC333736CF7B20A37BE4CB1219D
              81EF4078557E1E3C71828CC858764AD01917A624C945574EEDFC8E77AF5DC7A7
              8146DC4D395F032F5CBB7D4A4DEDED6F0921CC48FCB6BFE7A587521D3E9C642D
              8DD734FD712445E581D6E9C018372360E21009208C3123C5FAB1440BFE0B447D
              A3F9DAD1EBFC48D895CE07919AA7AD580A0C96306089BCF2751974B060080505
              51F83EE06CFDCAF9D7694FF8945CD6C3F40FB2F1EC113AA287F03F78EAC0A008
              5CBC930000000049454E44AE426082}
          end>
      end
      item
        Name = 'reactive_sweep'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000063F49444154789CB5575B6C1C4516BD55D53D2F77B75F99044F08E0D8
              0E88248A9580372448660D160216410886808C1411F82042BC0448C02AACF763
              7909090908CB53C459698522B2241F2011946009308E638309410433C124C38C
              C71E7B1EDDD3D3D3DD55B5AA1E1B9C5D4F8863737EAABBABBACEB9B7EEAD5B05
              30131D1D04FE703C8D01004DBFA1193DE2999FBFBEB39122DF0DC0580D630C40
              0C5F002020B684F9C7B1DE77FB67F2A192A8A7317475F1C8FAAD3B3896FF8611
              02CE1C40A7E99B0F3800C200D807CCB1F620E6DE17EFEF9E141A10B4B64AD0D3
              E32EB9BCB34B0E56ED08C8F4F56B5A56BFD2B6A1399D2EE4894C299F0FB56313
              145224164B4EF8FEB5BFE796AC61BF409DE22789BE0BAF858EEF9067E2052D9D
              F5AE14381194F1DB935FEDBE67326B2A0020E2615EE4FF0354A385B24D6DDBEF
              8A4F5ADD8E9DDF92EC7BF73D49F4D848DA441086F6AB9A5F7AEDD3D795A1A168
              A8BE3E4C0D032145E10B22C2300CD437100D3735D5BDBF6CC3DDCF01E3770340
              490047AC0698036D97AD480BCB05B9A6694CD3804E79E29C82210780B4292F6A
              9AC6E3715D84B44D304E3840ABC5F7528C73E40A8EF4A4E9B95D0C1E8A46E597
              77EFAF15EDD92E455C079CD081440D43CAE53CF2E26CE338701921C109D34956
              CA06D9E713444244FEB11DBBD63DFBCF0FBF12AD781F1E4E90B2A4A57F20A282
              59A742BA4151C6350DEC1707E2E70B2FCC6200075EE294CA18C35DE6C880A0D2
              6BCB78409047542800800500954FF4A7568E58B431E3B87FB2A8BB8111B979E8
              F37847F7C6C847095DAF9C6D1EA99C3B11C24225F7DAD9C8C12337B61D8A6E8C
              E18AAD3675D752C6579090262122039D4803CBEAC90C2E2C818D91B24B2895EB
              98D631DB475DD7714455CDC70F2756FDE8C8BB905F5AEAA472E08E658067A3DF
              05381CA82A5A5F6C5B423EBBE9FEF65C0E40AB53551AD7BD209C938059318610
              56010A8329F34152135E9AFDA4BF609FC8F8C201F2F0C19D37BF25227D4A7C45
              0EC03F9D09B341823942045583A258EFFC90AD7708B98E26C7A81BCB0611A699
              A71EBA6AAF98F3E809430B04395B52A18A543E6306E1B90A18370C11F1C6BE9F
              533792CAEA5AF7546A9C3B00924F3A7AF58ADAC9E14422B07AB9E234D5A9F4F7
              C8CF494083A288FC55D305F600CDEB3A8DA57F22810AA8F0932FAAD540C134D5
              396D5A782E8313BAEE59DFD973B295D48697E3BC396027B3D5621F5B5A1B3C98
              D62D7F2834B7AD1B9FF54805C05055F1C462BAF500A70E9747330719900670CC
              E4239B9ABF0180A058F70515C031162E25C793AEAF09A0F0D4E15F56F180D68A
              8AC611E7FB5153AE5C24CB847CD9B272F1C4704297CF66DDCF5E004220E50DAB
              CA8FADBF345B290D2163306DDD26D72C922291EA9DF98C792910194201DC0B00
              AE6996CAFB5C209DC972EEBA50A86F6ADC7C8C85AE3F145BD77260E45213703B
              3D39C2BE3FF4ED430EC6CB9139695DB44C3D0C00BEF062852D98008608A64513
              8A55E12B7ED65927F32F025628004D4D8039180527575885FD01E7BC0ABE7DD7
              93570F7E7AF85875756D2D1B1FCBFF9F57D73434B87316408051E2F3F34022D9
              A38D4E0C583F8DE20A8B9E5AEA0F9D0CACBCD87EF6B98B8E8BFF6BAAD45CCD9B
              E2CC87B2E5E69ACCE8A2F6CFBA3C52997FB85BB42524FB51ECD8D76DA9C1DE41
              467000F9C82547B1B45254AA0FBA253F00E78BD7758A6A0908212E6AD7F404DE
              3BE2882064ED3B30F8EA4DED6BCD3C129B985A5E8063DB6202B18ECA5FEFBDAD
              6FDBDF77F65A0EBBBD2805EFF062DBF60AE4D410E15524349C31881167FAF048
              EC2D80B5C6CC9ED305F0D28790E2E5308FC7E3A4BD7DADFE326CBF3599312559
              CE7380209C1B0AB0B9ED0A53705570A5A4167947BDDF0E2408900B08B3D1899C
              3CDD91CBE57CC26D53E6CE171ECFF8781E47222AE68C2B8020FF9B0708FA08B0
              DCD5FDFE818E7F3CBAE5F9BE23D1703E9F47C9641E8B1D70BE10968F17C6F09F
              5BD78C5DB9E5F18D0C071A39986F883EE4DD07F7ECA1E7B5DCB597F8429B9685
              B5CEDEBDCFFF67464D9FEFB17C7A0EBCE9FE67D60D0C8DFC9B52CA43D45AF3E3
              758D86E82C5D4EAEBCB3CA75FDEF2139D80E6E2181311E45C0A505124039E721
              86FD2BA86B9F04EA6C1EEDDF7D445C09A7A3F1574BEBD66FBD1338DCC181D77A
              113E15A0F30547C82612D9579C48BD39717CBF5EBA25779D165FBF7AE38F8777
              45F7F05F2606C92D1D8564240000000049454E44AE426082}
          end>
      end
      item
        Name = 'run_fit'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000067A49444154789CB5576D7054D5197EDF73EFDDECC7DDBBF960CD72A7
              918966817E204E541A949112B2068A5386AF16686CA9A5638BEDB463B5435B07
              883FDA4AAD58A38240472575D049B525D8960A75483B4E0C0495024A4C93891A
              EE922C9B64F7DEFDC8DE7BCFE99CDD4403B242BAF1F97376EFB9F73CCF79CEFB
              BEE71C808958B34680CF1C5B0900E0F83F9CD0C37FB3CFD53454D9E858069496
              524A01F8EB530004212312F66A7FFBB3C727F2614ED456028D8D4CADD9B08511
              691B4104464DC08BF415020680048038809AE916A4D60FB4E3FB86B80684850B
              45686BB3CA6F6968945CC55B9C92FD74DDBC394FD4DE7AE3F0702A2148B6CD0A
              A1363302BA6591F60F441D7F6C6D5B193332BFB5CDD123E18E19F5B0E61DCC4E
              F1DA790D9596E8EC7549E40F436F356F1C8A256500E0F15010F925C052C51D0B
              D66EBA4B1B4AEF333389B5031DCFBE28F29E0C8A2B042410FACA8D8FED3CFAB4
              7CF2648FBBB2D26F1B06A22CB32911611806769CE8F10783D35FAAB8F5EE8781
              B2BB01202780212D056A42EDCD3387F9CC39B9A2285451C01E73A2E060501485
              699ACE433A23101236C12EE1CF7331CED0E21CC343C9ACEDFCE5933D3D525373
              6B196FA7782980019310392740D681F16C901C0E4EC445241ED8F25CED99BEC1
              FD070F75AE7BF5F987FED9DD1DF60583D3B92359C4E3711C4824081800498228
              9707B8D1E09265AA02D02B6BC8718AF95EB0A82901822FDB5EE200275714C554
              142539E6A255EC10E848C6E6833A2016F374279342B9C743B99B9FA644CCD781
              48B84A966D2F43FEC89E96B25D2F1CDD69A652A5555FADFBCBEDAF852BEE3CF2
              8115708AAFEF5DA01E0FFA7C310090354D9754D54B272D600C9F08BE772EA4C4
              1A4519D9F9DCA1279D3317AF2F326D78FFDDFE2533EA15005709F49A69B8FD4F
              FF79DDDCBDE3E16FACAF3FF5930D6B239AA6BBF289106112E8D675A1E6BA726E
              BB4095E21B2063590EDF34D138FB9621F49DF97D51B98A43FDE7960D1C3C7C1B
              3867B53ED6DCDE953EDBB764F36F365FD034DD79B931C9D5920F674685A0D79B
              7AE5BD0F95D0D1F32F04BEBDE18694D18DC3675FFB709A87FDF458C3BC07FFBD
              58FDE5E0EFB61F1459A9551C9CAF3BAFF9E2AC677AE3BB7841045D834204E02C
              45C8E83A381FE9315BA9A76485CB3FED54DD8FBFB578F7EAC0CD275A7734B7B4
              9F51474CE6F205CAFBACF4889831A25ED388805C24B5E532CB0B852C81E0AB10
              D275AF74ED25FE6BABD950B8F3E733C8F2D0ECE0202CBA5FD134DD13AA9E9DD6
              34CDD3F9D7A6E7BF54FFFD12BDFBDC728F641D38D1FCD4A3108B15ABB3543A56
              882627C01624A1D881A98547CE6D666AE53A3B128ED6973ABF139A1D889E328C
              B239B26C8E0798AAAA341E8F7B4EFF63D7E300D0C4D3370E50A2F87C7953917C
              2A3B22C82ED1B8AEF69E7B4E37EDD91AFDDBC1C49C1965AB7F714BA0ABC7307C
              9CFCD24F78DEF3A2A5E9BA97B7CA15AA28C93B736002B34D78F7F4D995F1A28A
              5D2E77D0116B7B5B7C63D38F54FE1D0D87F30ECC2BA6EAF5D2899573D20218A3
              8804C1F4284B05C96B3BCBA6675C6A5551CCC69AB212653449C8949C5648DE0E
              06946FC4FE3BEA1975A68491EE379CC9FE37BB562F99FF447438AE54FAFD579C
              DDD540CC2B8008946F2925BDEF3D30F39B5FA3BD3B1E15962EFBF2DBDBEEDB38
              70F4D8194F499993422472552473AFBFDE9AB40044C25010982799881C5AFE85
              7F11971B1E3FB61FB6DDB71157DE51A3C3243034A2F3BDFFB24B26E6F9869966
              7617C4D3EF6BF70616DDBB8C5A961301EDCFD76DA2D7DCD470C5F54744C690A1
              80983E70F8CD279787AA9309343E5190C4897FCC4C860FCC735A7EF07B5FEFF8
              EE434FB5A746D9AAD4A8218C1FA02705444046F5EEBEFEBD00D5C6C49E8B05B0
              DC03B79C2D284CD3342114AAD69B60D3EA8191A428490906E082FF0F2958553B
              9F6F60A287C9B9D4C5EC51EFE30309025A80849E8FC6B3B6F367F178DCC16D1B
              73A450647922910451552F6194C98090F8D80101FF0E446ADCF7D2E135BFBA7F
              EDF68ECE1E7F2291C0818104017E402F107CE691D42059B470EEE082B53FBB8D
              12671583E46EDE87D9FB604B8B1D9877D7CB82C3BDA2C2AF34B4BFBCFDCFFCF4
              3A7E7D2A907F7C0CB2E287BFBEE9C4C9BEFDB66D33B79D9EFBDFA55506EFCC5D
              4E16AC2FB6ACA217517285C04A850921E711983845026CC6989B92A299B695F9
              006C73D5F9E3CD9DFC4A381E8D1FCD747ACD86F5C0601D035606BC148E0568A1
              60881941140E8C462FEC8976B5EAB95B72E345F1F5911B9F3DB257F42CFE0766
              15CA4F3B0028FC0000000049454E44AE426082}
          end>
      end
      item
        Name = 'optimize'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000066449444154789CB5570B6C145514BDEFCD9BDD657666D8165BBA5B3E
              967EFCA0A911A5F8835AC11F18298A012D117F188DD184A8512448F10F8668A2
              51C02F6AD4108A365A23AD093511D30092266A80B22258779796EEB6B3B39FD9
              9937CFBC59BB50655B4BF1249BECBC99FBEEB977EE3D731FC0A958BC5880FF1D
              CF6200408357E8943BFC3F9B34ABA18222D77CB0ED42DBB601F8E3670108840C
              C16C67F78F1FEC39D51FCA927A164363230BCC5ABE8661712D4608986D021AC2
              6F2C600008036017D8667A1BB2AD87427BB64639070473E610686FB7265EDED0
              288EF3ADF18874D3DC9917BF5177E525B1582A218894B2B1B836330292646277
              1FEF737DDCDCBE6840CF6CA0A6D116EE987A032CFE1539214E99D9506611CF6F
              E344FC6E74FF47F74707923200F07A1893F37F0015AAD24065DDC3CB42D1F456
              33935872BCE383CF09BF9341A45E4018E6D55EF2DA5BBB36C99D9D41A9ACAC88
              8EC59B8E104AE880BC32309931A6EB3AEAD8172CAAACF46F9F7CE5BDAF80CDEE
              05802C0186EC42B04DA8BBAC2AC623E7CE55553DA3E8BBE271410605020AA441
              011E844703400155B543A1382FE98C8071D8045AC09FCFD63843162F88583439
              D6B4B34A45D1CF5351EFAD6D47EFB9BEEDD83B00A0A9009493C83D044C4488FB
              04703230D80DA2CB35C47957575848E2E488AD5056544E5515EC6044175F38DC
              3FEBAE1FC2C6513DE537BD854BE77D7BC468BDA1ECD1BF6BEA140E599F24DFA6
              9AA6A1CA4A7F7FA14F31472210ED8FFBF8A6ED1A9583066E21BE42A09901A0D1
              1E1315972E5FF4DDD1BD4DD74D7DEB4026551C0065882DC9574001453166DCB2
              F2818935F74C45CCB219E38D7C125C2A78200811FAFCE61DEFAD5E511F2E06CB
              906D632DC48EBBC0B6402364258BF51CACBFC0D702004A817BDCBF0A9B9C8E40
              42D711288AD1131BB88F82EB525EA0434573100C1066F0DE272D17AE5E517FFB
              82AA09C90555135E54103267B7049F11246F62E9059E85CB8AC787E2008A97FD
              BBBEF03099E5226102B321FF8F01A30618B6B8B0BCF6C10F0120D9D4D13D31DE
              CF0A6FAC9BB67DFCE1634F6E59BDF3B9E73EFB799A02904E201DFDA70C786599
              33153C6EB2CF30210302B681B13C64F99E26A5363A77C18A97AFD9FDD9BAB645
              5A52FAE2B11D73FB52689D0DA860B287ACCA172C39DD22170EDEBF87BEDBF404
              80D3CB2381EFC3DBCABC7BDACCD9331E6E7E9922F7154C34E290B1FB4DFE7119
              C6302F42A1B894FF2E004FE99F5143A89D7E2E1730CFEC955FAF1948B25548C4
              BD2535FE6706BA7A6BF4EED87C49A6F61911080494BC869DC108A92EF71B957E
              88DFF17CDBF55D7FE81B98E8B9482A11BF9C545BF1955255D2173BD03E9B77FC
              703E088C12A1781C738DAF2E2F89062391C28697F6AC4F99640596C4DF8B2E2E
              6E2CBA6CCAA164581B9FEE894BE0B4EAF020A371DE19D44975B9920205D2F5EB
              DAE61FF9537F038838492EF57C5C3AF7FC56AE15DC397F168B386FF6464D2094
              8B5A39B1A5F9E0D4CDDF1ED868827BA1209143C535539E2A38DFDF9DEAD51D89
              C32E4269DA208CDAE8AC10E8CC469D0005CC9B9EDEB92C1C4B6D048C655F95F2
              6669DD79BBCDB4291AB1A497B8050B6121977222792C4728CE9480A669485555
              5A5B5DD0F3D0EBBB2F6ADD1F7E2543D1CD4422BFF86BA6BCEF29F5C5B423D173
              1C49C6FC5D9F6C73DBB404C1256480026FC061BF25E4748B7C78080402B4F5A7
              13D2F4FB9B9EF87A6F6495E05601D909B092E9E97FEC3AFC2A206E3ACC6B665C
              A6DD0082005A8C08A3CB80E2BC4EF3EDE6FD5750403EC5656F60ACDF02116160
              386BC3AC11D38BB0C9809054459927FD9F94D0CC64D0A0126A1AB8B7AF9DF77D
              812CB638B639311BDDBC128B1BDC907FAEB1973912EF701B4A80651724F9A4F0
              A82A38247675C68655C391D0198C4075798933FDE4801C793F3990204016206C
              47FA34915FF21AE033212751ADCA438D470D3E6067D1DB9BC081808299CD6440
              90C81100017D03586CDCBABD75F18B8F2F59DFB13758C4C731AF3797B231A337
              D583AF9D53DD73F59227AFB2B1A7824172335F47CE7970DB365A32735993E092
              EA2717A90D3F36ADDFC1A7D7C1E3D3187D0FEE81EB1F7969C6BECEDF3FA59432
              89A6AB0FDF54E10C08D9C3C9D577FA2CCBFD3912C7CD032B15C6184710307296
              0850C69864637715B532C7809AB745F67CB4971F0907AB3117A97FD6F23B81C1
              52066C8223647F17E858C110CA0844F8D2E83BB1A5EF60733C7B4A6E1C2224B9
              6CFCFF708EE80EFE02DEB3C29319FF955B0000000049454E44AE426082}
          end>
      end
      item
        Name = 'cancel'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F4000007F249444154789CB5577D6C14D7119F79FBE1BBBDBDBD0F7CD8676103
              06D3363525E5CB7C493450ABAA5A2785142918282869558546F48F2AB8725B82
              A542454082A6049444A980944404952A4983AAB652024A4180097269692AFB22
              1BE89D8D7D9FBBB7E7DB8FF7AAB7078460134848E68FD3EDECDB99DFCC9B37BF
              7900B7CAAA55027CE1F20C0100BCF184B7BCE1FFD9A4056BA7BB287F07288D52
              4A01F8F2CF4110044B24ECAF574F1F3877AB3FAC807A86405717AB5BB0610B23
              D25682088CDA801FC3773FC20090001019A83D7A14A9F364F2DCA10CC780B074
              A908274E3835F3D67649FEF0169FE4BEF0CDF933F72E5BF460365B2A0A92EBB2
              FB716D5B022AAA48AF0EA5E53FBC796265DEB076BA76F9EFA93393BF05AB2EA1
              1762C3FCB5531DD1F7A15F222F672EBCF2C34CDE540180D7C37D39BF4D30AA29
              F9A6651BD72533A3876CABF8D8D099034744FEC642718580045ABFF1E09EFDEF
              BEA0F6F42494A95363EEB8560C03B1542245D344A5BA9A721DFF8FFC79C21497
              A96C5CD08661E099F389585353FC8FF58B1EDF01943D0E0015000C6914A80DCB
              E6CEC8F2C8B9734DD3C618D2532921585767717B6A253B12D707011C00E06002
              7A2AE50F0602146EFB9EDB4B26755ED2964048CA0637C2F51E0060E800226433
              E6F8692F14BCAD0AC6E3D9E1932763C9BD7BBF8FF9FCDCB26DCF248C214AD280
              A028E7430B171E9FD2D1D107000A249312D4D57919BA5D18300911CB1F01B87E
              1A24591E1B753249821543E685871FFE29E4F34F6B825063530AA3AEEB85AE50
              BA48759CD5D9B7DFDE967BE79DDFC777EEECAA9939B3E865231E1F6F2B19B08A
              4F713C84B7467EDDB9DEDDDAFAE2444A370C515ACE5555BD0A81C05959964718
              22B31D47CB168B5F715D77558D6D3FF9BF4D9B5A84CECEB6EAD6D6BC9E4A2977
              000177075011F35C6BEB4BD5AEBB7E08E03DA9A1E1395F2432ECEABA4629F5DA
              1493E52286C30901F1F8507FFF3A8DD23557B66F7F0B14A5AD7AF162030A05E9
              F69AB821E44E5E79C181A6E5CFB7B53D5543E9FA61807FA873E66CB64646961A
              FDFD0F31592E534AAB5CC79199205037979BE20E0CFC406B6EDE9F97E5172710
              32BB6FCB967DBCE8C030EED8D1C8784A341083F1B8C50BCEC9E57E91B66D538E
              C77F6B5CBCD81E2C977FC20A859F9587879B89DFAF0BA268D1D151D51E19793A
              68DBEDF99E9E6DEAE4C947538EF3AF08A58FFCF3892716435D5DC10BE85E0198
              E97EBE58BFBC7BF777AB25296C49D25B6224328CA2983129D565C400CB64B6DA
              C3C35F721813DD64F2D732634D79D70514C5016E43D0B4233CECF2E5CBEB00C0
              097E861A60D4345B6CC6981C0A9DA6BAAEF9E2F15365512C58994C979F10B598
              CDFE92E572F900E2548752608AB2DFD7D878CCD6F5901C0A7D90CEE54C81D216
              0050811762A50FDC3D034AA5C3C9D4B21EC83B0EA22C8F20A5C435CDB01C89FC
              4788447E35CAD83511202A3136D5A2B4440381E7FCF5F56FB8D96C94514A5092
              4C22080394D2C6FE0307A23C0B88636B817C42069020A730DE25D0AB60462903
              C791C560F00A05D0B9CA618CF75E077CBE0FA9EB1224E456271418137C9FE084
              8CEBD934B9111B0819500801562E6B4C1419FA7C25C771FCD6952B3BFC88D36C
              C62803284B8841964E6FB33399AF82A2E43C238E2353D7AD414148D6AE5CC9C1
              0A8CA9EC9E00144D13A570D8257E7FB72A08E09866335655994CD76B9D54AA4B
              0268E47B2EA9EAF355B15887CD5851420CD04C668B3B383857F2FB75BB58ACD7
              04A19A88620F685A0E7A7BC7AD37329E92B39A9DCBA9C1254BFE9CB66D074BA5
              479131B4F2F9E561C42687317014657FD5A449C78570B817A3D1AD366385B020
              04ED4261ADE0F38D5AD9ECF7FC84803861C2AB3CA9BACA19FE1E01309531DEC7
              677474F4BA7EFF811A49AA3512890DA1E6E6DFE510DFA53EDF215F43C331A754
              0AF1ED1163B18B100AED2C02F4041A1B37EBFDFD8B228C2D1BA6F4E2D75F7FFD
              2F9C0C3D86FC34C73058F920D072F060E7FBEDEDB32300AB0B972E157C8D8DDB
              0542182D9542C038152245D3D4FC3535DD4E6DEDA9F2D0508BA4EB9D16402E38
              6FDE8F00A0A4A752418F0F0CFD539C024D631EA5C6E3A586CECEB622C0851AC7
              F9F1685FDFAED154AA8572369324931F379024DB4EA7A75B89C4CF03BABE9D1F
              0CBBB9F9910776ED3A6F2412DA6727A3BA3A0AA9949FB35A8990B6F48E1DBB35
              4A57A1617C2D9BCB1551102E536F9EA1319590984608E888DD6CF6EC4DB3F7EC
              396724125175DA34CED8704F006CCB1A4B1AF1B8CB29B57EF972BD7EF9F2F51F
              6CDCB8DFE8EB5B2703CCB51C6706E1FD8290E4A8249D621327BE36EBF0E1BFF1
              6E7E17E737FD88DE2FAB281435386EA17829E4946A18F297F7ED3B050027F9F2
              ECE1C351F0F920D2DA6A7847ADB2A5AADEDB1B0C3635DD397204BE251F0D2408
              7C242374305DE0331EF20172CC4CC89F358DE9BDBD1AEF76341673236BD6F019
              928B00A954D46B8D8100D59A9AC6DDF3E1E122A9AB0B1246990A08C59BA9A85D
              B8619E20F8CF460342C7D5D32F3F7BA63B11E3FA40606CE7BA21C5A281378FB6
              C11DDF79ADE7BC748D3C3467D6B5258F6D5EFCFEBF07DF732C73F3D0D9833BD1
              BB0F1E3DEAD6CE5F774C909515F5316DEDE963CFFEC91B24AE5F9FE0FEE4860D
              B2E2A9DFCC39DFD3FF9AEBBA4C714767F57D7BBAC74E95CBC992F6B0E3541D41
              C9DF0A4E294508194460E2E704C0658C299454CD701DEB32B8F6A383E75EE9E6
              57C21BD57833D2F8820DEDC0603503360138CF5D2FD0FB15866809A2F046393D
              F252FABF6FEA955B72D7C78AFE6636BE78F1AEE89EFC1F436EDAA8AC5914CC00
              00000049454E44AE426082}
          end>
      end
      item
        Name = 'export_lammps'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000072449444154789CB5576D7013C7197E77EF4EB64E771749E00F1D6003
              463424D3986988AA4018136A26E338D018C63390E2D622495393FE680BC3A44D
              0236E9D42D9D4E60D29010884D31B44DA813E24E530AFCA87F24E082491D3A6E
              A9A2008E39D9962C5BA72F5BA7BBEDAC645111F3E1E0E49DB959ED87F67976F7
              79DF7D1720D76A6B19F8CA6D07060094ADA19C1EFA9BCC766F5CA02353351886
              DD300C003AFC4B30044C92C5E444FFE9836773F15086D40E0C4D4D4476D76F27
              986BC40801313440D7F19B8E11008401B0090C6DEC2832520DCAD94321CA0141
              45050B9D9DA9A20736367166EBF67C4EDF57E9FAFA6F572E5D3C329288319CAE
              93E9406B4906F1026BF40F0E9B0E7774AE0D4793BFD6B5F153FEAED247A0B617
              A59758E2DA382FC5E67F6AE6F09BA18FDA9E0A85E30200503D4C0BFC7386EC12
              1F76AEDC5CA784C60E69C9D8FAC1AE836FB1B42789D81A066158B562F1EED7FE
              BE4FE8E9F1F1F3E615E85399F55220C0F03C4FE2F1382A30171A82406E483A1A
              8DA2AE6E5F81D3E9689FB374D3AFC0209B0020438020C30E86062B972C1CA12B
              A7E092245D9B485555343818C345451623B75D5122B8BCAC6C7442509430AF28
              11932C8BC6E709D0FFD1F174BD0CC67E0D741B6DCF689CA0149D6324149FB4ED
              5EAF9F912449733A1DA3B4A475DA7EE6C2054E96C5F037563DF39DD94BEA4ECE
              75D5B5BC71E8945596C584A228B7F41D028443886202A47720EB0D9CC9741D38
              65EC743AD41777B59674FEA3F79E0AD73DBD2F6DF3F4294A44AC5EFEE0E07C77
              5D5DC86C6F29AED900892BFDCB5FDADBB6E8B19A6F56C9B2ACABAA8A73776B32
              870C26BE194B0A2ECB62F4B1FAC6075BDFFBB0F38ACA1CA3E5EA4D3BDDB22CEA
              959EE6655787C2CFCF7CB42A252DBE4F2BAC5E95E44ACB96ACADD9520100117A
              643005636FD4188D22444154152CFFBC78E58030CFEDC8B7CADAD8C8554777EF
              990ED9ED3110C35A0D42C6133E1F2B2C5AA88F2B7E461B0E182573E5CF00C064
              B108E48E094C98BEF748BB8D203C9BE3AD542398E3AD0461561205D32F17394B
              FFB2685651F0F09F3B5B137D7D6E2D14D2EC7A62EBDB071A3FF27AFD56A7D3A1
              DF3101412054B1A6E71AD6F51FF8E3FB2D51E5DF0D66DB2C88072FEB66D6D817
              E8FADD4FFF7322660100C3E379644DBDE7E74B1D73660CFCA965CF795555A5A9
              82DF9440960400583EE97C73DBDD2B9F1A1AFDF4F293A0EBDCC7A7DAB64B528B
              9D7A03DD66A7EC487D70FCD5F7A986BFC8CAB3866FD641154C95DCE3F3F143E7
              8E34DA25A115D8BCA21D7BF617D3084B6302F5773A86022B4A84CF05572211EC
              F5476E7BBBE25B755212BCC193909AC8B749FC05C470F0F17F3F9B0F00B1DEDE
              209B1D438173838FAA02924531EA7488A3B723816FC7D062491F055E5B55D16D
              2462C625EF955AAA72B77BFE0D030E755F4982C4B75F38BEFAE12DEF6E763AC4
              608F6F80BD630282907627F4CAFEA32FE4398A1194CCAD2B717B3A33514F4ED2
              304D57AC4400D32F9048FB3FEA0FC67E14263376576E3DF6F48AC5A5433DBE28
              FB850978FDE9303C7A5FC593DFC30BEEF6CCD9DC609434FC4013577CCBD5FCCA
              C1667A149702714692605C1641A55F7959B10A0063DDAFAF7B148FABA783716E
              F7EA178F57949709910972538E03406FB819F6BBF4BBE65639CDB20C9CCD9622
              BA8ECCA5257A58379CF428CACB8A472BB7743C33AA711B408BE984004300610C
              249E32480161CCE61E5FE8C8FE8E8BCB9F5EF3357AD9A1291328309B8DE150D8
              E2F9F1AEB693673EACE76C362B2B0A10FCDB09289A29EDCDDE82E3297D564A67
              5D2465A40820361BE7019124E81A15A735108AE6DD28BF606F45409665C3EBF5
              F3AD2F6FFBD7E39EED6BCEB7BFFD9C41402CB4F1ADDD27F71D569408BDFDF27E
              F3FD65BBBD83B1D77483106D1C212E8F90EF56CE0F3FF0ECB123296CAEB69BC6
              9EFF59FDFD7D3DBE01A1BCAC38366502D4A88B294A443AD6BAB31B006AB2C9E4
              04385D1D72DD5B38E6BA17E239BA8AB99E6D3FA0E71556E72787F69E7F7DFD1E
              A53134B3C06C999427B03005A34034D0C4625144A31F2D73838EAAAA0C8094F6
              F7C158043B1D22CBB1CC55341EFCFDE957D7FD44690ECD148848A21041B724A0
              2593374D8333AB15276AD93263B9F7BE24899458FE077B1EDF39B11B3C059724
              20D1E83501A2EB09904C032F4C4EA5EED0901289D0C4160442C8A4C404A5D3B7
              FF272408500A10360686558E566902395D06B2281AF4CB050F04D27100138308
              8020272563D05F01734D87DA4FD6FE62EBFA5D5DE77C05D9DB6EBA44AE812786
              F0C315E5430FADDFB6CCC0F90B08C4DFA0ED28FD1E3C7A542F76D5BDC398F89A
              3905D2C6D3EFEC7A9766AF59C54F133B3B07AEF961F3FDDD3D97FFA0EB3AE1F5
              B1F24FAA16A4B73AF33879E8096B2A95F716E2CCAB2095F0638C071010F64B22
              A013427803E72DD453C93ED0B5750367DBCED12761AE2AD3400E77FD13406003
              013203E8453821D0E91A4128C9B0CC7BE3C3C1FDC3173B22995772D375A2BFB6
              1B5FBDA59FE869FB1F818941B784E2EE4F0000000049454E44AE426082}
          end>
      end
      item
        Name = 'materials_db'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000085149444154789CB557096C54C719FE67E6BDBD77BDBBF6DA78836D8C
              6D5A4A891D99C34920262634699BB4858A2A4526A5094A09AA9AA46AE8912894
              46222D8E52A21C2DA95048480F4A394B1B3521954C4A6D832118884B58167398
              DDF5B1BBE6EDF1DEBE63A69AB7B6B1914102924F1AEDDB39FEFFFB67FE7FFE7F
              00C662E952029F3BD662004023FFD09811FECD263734571BC8F275A0D44F2905
              E0D33F032020AA80D9FBBD6D5B0E8FD587F2A4D66258B78E051B563CCFB0F84B
              8C1030AA011AC7EF56C0001006C016A09AB21D51FD89C8E177129C0382C64601
              5A5BF592D9CDEB44BBF7799B686CBA6FCECCD79AEEAA4B26E50C110D83DD8A6A
              4D25C8E112686F5FDCF2EEDED62597D36A8BA1E5F6473B2AEE87A5DDC834B17C
              4E73A52ED8CEDA45BC39F1F1D69589CB591700707FB85A39BAAA5D65A6093AC1
              3A73ADDFE3B85CD3B47A7924A1BCA3A99987FB3AB66C334F5845C26284302C5A
              50B7912BEFEA0A3B244912244912790B85A2D6AE70D806798FC801400600927E
              AF3B31E6370D00592E2F14CDCF1F59CF5B2412113B8E84031DBB5FDA017A360A
              943DCAE70A267544FD4035689A352DC92DAFAC0C181E8FC7B422148A929A9A52
              2E3CD7158E153DDBB2A5363594F10FC4076697CC6A16A62F5CCD4A663D82E62E
              79E684AFC0DD775F53C3E99F2CFFCA456E7124922A0806DD7C4780CB8B4452DC
              0095601CD5C0F08D1200867440089289ECB86D0F454DE552F3932FDDDE7EECF4
              D3B2A23EC010F10146C307307C0A08E072360717A34938FEC919F5D54D7F3D58
              35A574E3BFDF7DE1FD4824E572B9181B31287F564C4408E5AE10188E06D16219
              9DD4D515169A1AEBFA2BE6AF5CD53728FD0E44216D9D3AE543DBE4B26EC1ED4E
              3BA64D8B00A5791AA2C5C89DEB2952E309AF128B542ABD91F9A77AFAF65437FD
              6073E2E89F562686523E4992F018B761C0F23A85893CB72F93C1B5B555A999DF
              78EAC15028B2D152E4EF9CB1A9E5394305928B0DD9684E217A262B8E4AA30672
              D7CFEEC556F1BCE0757516CCB06E3EF9D886EFA7FF77E6B1C0AC6639148AFEAA
              A6A654EFCB440500F7385D782202F14119FBBD2E391A8D2F628858939158D9A9
              75BFFDA6DC76E436A26B82CDED315C15E5697B45799AFF3A2A2B530EBF471305
              82B4508FFFF4735B9BFABA4FCF5572324B67E4D5DBDE6BF5008031912E61A24E
              735B11064337B20EBB852D9833DDF5D1A1934F74B6756445A7B3175BAC2947A0
              F01C02661A8030D1B3C944A99E510A75395B2230E65F38AF562344C87D70A053
              2E29F59B8E7843043828A3582404BDB1E1E98B3D17A2D67FEC6FF71E3DFE6995
              2465C8A558A25E372820F3D6A430A5C40FEEF26236E38B95E9F90DB5BD0FCE9F
              29AD7DFD6F93F7ED6F176C561EC13741808331068389CB647A75A97E7BF5E201
              06D0AF0140FF608650C6F2173A655054E8A6360118778CB40EC400208A92439C
              E0F5205C77344F01044C202B53A42839420481F1282C703BF3DA8791CBE9242B
              33A094226A5070F8ED06E11319BB79021863605834F388C58299A2E67D961FA8
              A669E34C330FD9BCA0116082B97733D5400811810128D7D601D7B29B3170D86C
              8C16DD01BFFECBC9006200250556DDE716A9DB2E5241244C1C6E8460705A4556
              E01269C063D14B0BACFA2B7BBA0BF79EC4AEA240B171FEFCF91BDF01841064B3
              692490101C3C6E77353DB5DB7D4F5D305D3F2D2097055C5A798947331845FCDE
              1409613D4949BC349011BAC203F603C722CED8906A29B34BFAC9A1015C32A9E2
              C60970E81483984BC0EB3FBAABF7BDC3516FEBB18BEE5D07CE16F03187950077
              420E5E3FE4340A9A41C1E7B2D09953FDD9F5AB1B63FBFEBECFDBDEAAE29B8E02
              8C017486A1FA369FBAFECBC1BEA45C3778E69264B914CF08DD3D719BAE1B0861
              04D4605053EECD5514BBB5AAC95ED5EB14A90D83BE43A53E8431BB852840E685
              9D56541497AD6018947D698A4F9E39D5070FCD9D2C8D9D693AA60148510D141F
              9271B1DFCEFD7064E8E6083046AD0821E62FE0F509F35283A28CAC51BEF5ECEA
              8A6B383B629EDC192322C090C36E3518632E4DE3F1780304EC0E078B2725A1EE
              6B4F86E3A91CDABEEF005BF59D7B77503B11D31AD8A941714ED5458C796C0050
              CA904510744430755A21278225F3DF13E7EEF8E8507795D36E6BFBC2A422E55A
              11274CD459197018A150D477EC9FAFBC31B5F1F1193FFFCDDBABD6B6BCD51E28
              F4BCD5D830FDD4B2457599450B17A4AEA457065945B3BDF8DA2EE79E0F0F4EE9
              8D0E3E94CAE9B3AC041DE9EFDC7A3F2F722449224EE662D725A0A9EAE856D5D4
              94F2ECE53DDBFAE6330D4BD69CB8D49F7C7628AD3DB2E7838F61F7BF8E2881D9
              DF3B058C611EAF08402BBBFBD10A06A81010018689525E5AF0EA96177EFCF270
              652404831E9A4EA746E48FEA11860D303B1CAE7CF93402499278BFB57DE786DF
              03C01F173FBEBE2E74213A5F3368B122CB77324002DF7F06885845719F451422
              C501FFA19FADFA56C703F7D4C778251689442CC16070BC232233355F294810F0
              920CD3585CE2B904A5D369C44BA89132AA2B1C2EAAADAAD277BDF98B0E0038E0
              F7BA596228C5D78E9E81DFEBD6F947F7508ACB707485C381CA40C018AB7C6020
              838341376694B90099852D980226DDB9623621F6437E27F9696FDBE60D1D9DE1
              00EF773AAF9C592693467145C68A2C9B6B6C76CAB8B38E8C27E38AE96436BB9D
              15DAEC74EC5A53B9DC8FEFADAFED9FF7F09ABB8F7E12FB8FAE66D7F41D7ABB05
              99EFC1EDDB8D497396EF2416C7E2B280A7B96DE7865DBC7A1D793EC1AD614406
              5EFCC317EB8F749DFBB36118CC6128B567BE5A9D1E7D6094CF5BE6D575EB3624
              DA17812E4731C631044CF88C08F0FBC041B1759AA1AB17C0D0BE1D3BBCB5933F
              09C77AA5A9A8B461C53260F05D06ACD0CCE5E3B2FECD8321A41281ECC9C507FF
              10FF746F2AFF4A5E37CE39277A6E7D4E309FE826FE0FE243DE2B20CB3A8D0000
              000049454E44AE426082}
          end>
      end
      item
        Name = 'gpu_device'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000075F49444154789CB5577F7054C51DFFEEEE7B77F7DE5D2E97BB24900B
              A40281A9C694186B8652C64834154A6142353392064BD5198582904E4DEB1F0A
              A19DE20843ADE358D42AFEE84CC732FEACF547D2D1A1B485FC006406D2200605
              6292CBDDE59277F7DEFD78EFED76F6DD5D48F452E204BF737B779F7DBBFBF9BE
              DDCFEEF7BB0093ADB191C0376E3B3100A02C42939EF0FF6CDEB2E67213D9D600
              A55E4A29006F7E150C01490998B50F1C7DB17B321F4A3BB513435B1BF32FDBF4
              28C3E22E8C1030AA039AE2DF6C8C01200C806D40F5C421448DCD83DD2F8F721F
              10D4D60A70F8B031E7A6E63651F23CEA10CD676EABA97CAA6E79552412578968
              9A6C36D47A8A20D925D08140D8F6E7B70FFF783C96DA6BEAC97F0C757EEB7668
              EC45D62B96D5342F3004C77949C4CF8F9E7CE5BED171CD05005C0F5F26C79962
              CC104F36E475CBE38BEBB66C1C1C4DBCACA7D4BB029D2FBE6AAD700A09EB11C2
              507F4BD5139CFCD4A97E595114415114315B06A3511B6F0A00110010AE841505
              C429FD0707C5CEE3FD459D6FEE7B0D0C6D0828BB27EB313044BD4075A8FBEE12
              DE992C585064BADD6E962D31E446FEBC3CB5E1910F7EB062C75B8F759CB8E8B0
              F0AEDCB8EBCC88CDED0613C00DD931FC7E3F753A5D7C465304E321005630E100
              306470414446B55CD30EC191186F971C0EC756C50C7B6BCFE961BE44A9E16074
              752EDCD93F2401009D4E170C988810E784EC264BEF06D166CB29B84858C30532
              A692CB3DC2CCA4F1F0DD35231E0999922B3F27DEB66E69F80ADA64C0D29CC274
              2D06A3511C1C41389908E15B6AAE51AEAD7BA0F1D227C7EBB1DD4D16D6FD7C97
              E7860D6397FA3A6FC30E9F90C5037D5DB722C9275CBFE6170F9EFEFBFE27032A
              E0DE5000FB24992E2EC93373F108B92A633184FCFE3CD59F07498FECA6D7D56D
              BEF3E298F957C97E01D8B84109716C27CE2260D12FC01CBBC08898C6101D0088
              5E301453FC4DF9CDF714867B5EDA11D14C6B67280AE4CFD401ECF7E7690D8FBC
              7B7B50C3B555DBDA954BBDFF592BDB87E86B7FDA1DF2B89D44B2619D1F219431
              CC8B80B1C1CF2C356E109B4D849FB53C967FFC936053D5D6F7B5E52DEFD91D82
              FEF9877BD71D0CA820CDC801008887C653CB55EAD8C1D42823B20FB1D825C6C9
              892042CFB990246094962BB23EA24E199416BACCCA229B81998904A9A0702C16
              7F9802864422F56F007856D3541920EF8A0E1800E3053B37553F71F2B3C1E75A
              EF58155C58B7A58D10C783B28DE8DD9F86A4FBF67E98EF72D9F90CA407C10846
              C7E3B0F94715F1CA8DD56314D9C444A8EFD8918EDD0D2FBC71DA55EC73F0F341
              2E929C74461A3837A491FAEAB270E3CD0B077FD76C4241F54FC220FB321D10B8
              5C3698B3EA7A602201A01404BB00C607BD60C3992D8C313023AE953971800209
              8CA93A5214F0CE58038B4B4AF8A1B3BAE2FE776A6D028971B533E50BC6D79B37
              A00C2C72260A9603FC9733672604335337C5FCD2C595DBDAF7249249C7CA5FFE
              EDB38FF6AD7DE16B6A206E6920A6C61896BC88ABDD72201B2079A89E5C2E1B02
              6A5041F2CC1F55B45F730D1096E41A78269706F0FFD340D34ACF925307D67B8D
              91D34F62D181B8DA393FC108049B604D7DB61082211DDAC044825D4C84CE1F3B
              F2F4BAB9F7D65F53DEBAA16AC3EC3520F9AC97E76A8F8C2580B6F74E9CB59C3C
              341081C477E666E6E72A6B60A0AFEB56880E3035A993D24227DDB2AE4213D3E7
              E9E5355B5A0235D716EBA6C5AE9BA2C75F7E9534A0522479318A5E3044D10ED7
              95894665F30D894C5B94696F1DB39C9C002091802E380ACA66A201613A0DECBF
              7FF9FECEFEA13FF2C052F1C396ED512AEEFEE9F6DFFA04844C138B22CF1F9899
              02A0A68E04876809C04C8128A0C4D98B11879088BE77F2E9B6A6036FF6791695
              C95FEF1C5014846A2A8A133515C51AC767DEFDFD1FCA6BEFF57E7C3E7A27B6BB
              4A93A1BE63CCD01262FEBC7241F6CC4B04FF9BC1A58B885C305F4CA8EFB434D5
              6DE721FA81866FF31C835BCE8C5BC85599764221006EAB138F6AE1EE832DD55B
              3BE2112DD1FACF8EDD0D654E14A8DCD6B167349A7CE8487BDB048EC4920F9D78
              6ACDDD3C7F38371475CE71E65100C54A4C72F1E0C9404FA526D2E07426035609
              870238A251ACA963F92665E4D94327F2465586B4D8583E6553317F7EE0FD8F79
              E41339797A8CAF904FF060EB9BA52B6417F7F6ABE62B94793D71D86D6709E847
              FC73DC493E7B0E87BD2F175E54ECE56B3EBD214BB497131204C80084E97058E1
              BB0BC5623134D96B9E4C280AB83FDABFF6205733F7D5C2FBA6C54EEE307FFBC9
              BCC1A0CA433D6694B900813A311573BFB7E92642A42EAF93FC6AE0E8F38F77F6
              F417F1FA4C1239612A8A214D4328ABE62BE129E4F111BCF2C6A5232BEE6AFDFE
              8933C3FF32525A6BA0EBA5BDC8BA0F1E3A64CEADD9F83AB1C9EBE717B99B8FBE
              FEF81B9914DBBA3EC1EC2C3B065EBF75CF8DC74F7DFE17D334996C26967EBABA
              3CC61FA62F272B9A3C86617F1589523D18F1218CF13002265C25074CC6984CB1
              7D8969A42E82A9DF31DCFD4A0FBF1266D538F1A625CB363501830D0C98CF8AAF
              1981CED61842292290B792E1D073E1B36F47D3B7E4B62F85D1A9B7E56FD0AC2B
              BA65FF03C361E690F749D68F0000000049454E44AE426082}
          end>
      end
      item
        Name = 'help_manual'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F40000070B49444154789CB5576B6C1C57153EE7DE997DCCEE8EEDB537CE6EEA
              A44EEC10A0C14E4B82D344244D1B450591264556D2904028450A058490CA433C
              52FC878A1621A88A20A4452545A2256D295505128D5003AA4A6AE7E1804212C7
              899D46BB5EBF16EFCEAE7767E6DE83EEACD72FC8D3EEF76777EEBD73CE77CE7C
              F7DC7301A6A3BD9DC3FB8EC7190060E509A7CDA8FF745BDBEE2681BE4F829451
              2925805A3E0F40E0B6C6E82F57DE79BE73BA3F2C937A9C41470725DAF6EE27A6
              FF80210249077006BFB980009001301F48A77818A5FBA564E7A151C50161C306
              0D8E1E75EB57EFEED083D5FB03BA3870DF9A95CF6CBABB359319CF735D089A8B
              6BC7E668843579253DE2FBEDEB471F1CB3ECA784533A923AB6640BB49F412FC4
              C56B7637BA5AE0625067CF8D9E7CE191D1B1421800941EE6E47C16306A1A63CD
              9B1EDD931C2D1E72ECFCCEF4B1E75FD2D48C8DDA768E0C366F6CFDE92FDE3A10
              EEEEEE351A1B63621E9D83655978EC786FACB939FE4AC3DD0FFF08243D0C0065
              0284320AD2814D1F5D9E51912BE7A669CE67F4A0EC25933925699B33967240D4
              A8718F0010BA800899D1C28CB44FBC00E130D1CD12CA66B3685988F9BC85CDCD
              F119D924201D114B5304267683EEF3D174038984999B780C2493397D687CD023
              140B2E90D3494D3A430B0B8502AAF944C2744D136C8088A36298B5E509A8EC53
              BB46CAC4C65DDFB93F1C30ACAFEEDD726ECBC7570F2720529C30E40300BF2205
              910824CC49673600A868F574DAAA79ECA9673FD0DB9F6AFCFABE6D7F6FBF776D
              3E9FB7384064861FEDFF394FE7F3CC34CDDCC5CBE9EFDB02EF6CFFF28F072541
              6F3018E88E56874F2F6F5C74E66B9F7DE0D27DEB3F3C0C006E5FDF60B4E3C0CB
              CD274EF7AC480F675A0B85C22A29A1D93002099D73EA3D9F5C0EF742CECBC32C
              68D7F88C58C897AC8FDCD1449F6FDF6CBC7BF2ECDADEF7D26BDF4B0E4157F779
              D8FAC8F746634B5BCFD72D5959EA79FBE5269F06F1DA68947DA8B9111A6F8BC1
              C756AD28BDDB7D4EFEFE8DB7728BEA2257D58F760D02E09260915010F76C5D97
              7D60EBBABC708106472CDE7F39A5F75FEC0BFEE9D458DB858C06DF7A7487DB72
              C732AB6171C24E2C880A9F0E50C5410E8C64A2AE2B78C01F805B222009308004
              BFBC900B3FDD9D34EBFC9C8AC870755D95FDF31D9B47B2BE7F8BB36F9C0E7E77
              DF8EE1E72EE523FB4F0FD69998A1E1A2835B96D517AB853B4B7B374900552925
              80D65AC3F9CCD29A82A131280A890BFD5C48005E28143902F2D4C8B876BB2EDD
              0713A1F190CEA8E008589588389D80570FFD460870042A4982B61A6EAF0ED509
              44060C010A8E40A9E61923F56C03E2FA0511FB9EFA88B7B7A514A0F9B97C5B52
              B05CEC6F918082DAF839096CD072386758AE5244B038C8C5F435FF715C96B7A5
              47D01512E27E7E4367A976AD4997000D8EF0627F3EF8F4A9A419F533B204618B
              E9777EBDA1212389509D95A6CEE56FFAC742CF9ECF18511F52C6169E064C8E44
              D7A99FDA8D68606575C079E8F62A4F0336112CF471397D4D491256D6043942C1
              15D05A1F723A09E64F03771A750219F31C165D814ADF0CD1D3C0B890D85617B4
              D7D7854A6A811402FC8179D20002C0B8041CCEDBBC624C12403CC84525BF2425
              58B6C0A26DAB660A8424880782AADE5FCF3C5CAF0E08CE981B64E0D44703DE01
              A0300EC07400E9F3E99E872AD390A65F9D68BA548254A78F0EE0067C3E9788DC
              5B254086E1AB3AD73FA47DE28B4F34C46335B0285E0BA5920B1F6C6E186F5858
              2DFA2E0FE84020DFFCDB8990C6084EFCB3D75029CBE60A70E9CA20A406331009
              19C695E11CDE14815038AC22F3C7EB6B0F8E65C797749D3CE3966CA755483281
              88EB3A5F211D1B6B1AEF32AA1A56B27DDFFE992B5D9B8410A72451567D2B9FAE
              7785C24127565B555ADA50AD4E51765D028E6D7B4CC34494CD667DC75FFBC9C1
              DA9A88C390C1D8E8983E6184BDF8DA3FEA39B7E491B3EEA2C11C2CF8C2373EF7
              2F33C0C4DE6D1B479546957462D1AA529E08FA335965B35ABD17222F3085C98C
              68E56497078C7064727BA966A3A72755FDD7AE53DE5C4F4F8A42A1B2819DDBDA
              94236CFF140CA972010041359ECD66F5743AEF57EB8E749EA85263DDBDBDD0B2
              6CD94C1DA0D7334C352408AA2563726024ABA244D5402A02B35BA90A9423F56B
              21EA790BB03E441E71F58E6A64D4FF044C0553C1D0509E2512114692C280909F
              CA00C73F03D33B0EBDF266FB0F1FDBF9E4B1AEDE584F4F8A5722FE5F4C692A04
              40AA1DF3085957179B6AE7EED9D032B87EE737D74916682228FCAA6C49DD070F
              1F160BD7EC7995FB8CED0D3173F73BAF3EF907D5BD56AE4F3037546CB0ED5F79
              E2AEE3DD7DBF134290218A2D17EE6FB2D464F972B27E57B5EBFA5F423DB819DC
              F114636C0081B47922A08A9621997FB970EDCB209C4F0F74BED0A5AE8495944D
              461A6FDBBB0B081E22A05AAF924D0874AE20449B6BFC8FA591E18323E75ECF95
              6FC91D337432998DF71FDE15DDC37F01D5D93022C941D2EA0000000049454E44
              AE426082}
          end>
      end
      item
        Name = 'about'
        SourceImages = <
          item
            Image.Data = {
              89504E470D0A1A0A0000000D4948445200000020000000200806000000737A7A
              F4000007E349444154789CB5577B7054D519FFCEB9F7EE66B3776F9E4B92A53C
              22596BAA21D1944090020DA211821DC44C6D064A908E0ABE650A151D304E0746
              319D4EB5B5C0500332144A41652A30D807691126098F098510BA4904C4DD90C7
              BE77EFDDFB38A773360F09D94519F4F7C7CE9EEF9C7BBEC7F99DEFFB0EC0F5A8
              AEE6E03BC77A0C00686884AE9B61FFE9F7A62D2E3090693E109249080160CBBF
              0520E0541ED323574F34B45CAF0F0D18B51E435D1D754CAB5D47B1F03A460828
              D1008DB0EF7640011006C026209AB217117D85BB658797D98060D62C1E1A1BF5
              9C298BEB044BFABA14C1D8FC4059D1BB15D34B7C3E39C20986416F47B5A67228
              55E4C9D56BFDA69D071A1F0D84D54D8616FBBBA769C24350DD86E22E8E2F5B9C
              AFF3295D16016FF39EF9E017DE40540400C687DB527E0350A6941A7056AC5CE2
              F62A3B3435F2F8B5A6863D3C9B5111BF904318E6CE2EF9ED7B47378BADAD9DA9
              F9F97623D12EE13042BD720F96A30865A5580893457114B1F1F82CBB218A34A1
              D1E17018359DEAB43B9D79FBC64D7FE24D20F4090018308022920944838A1FDE
              E9639E33E592248DDAC8E5F1704E479EE6005B080098726170CA181C5B5D2E8F
              2527C74A6EFC9E8DDDEE10A3B4CA61ECD1C0C860F2B80140910E0881CF1B4D18
              F66030183F2A675E9EEF68F3F9ECD51B1BAA7DFE5099A2C44A8022CC9B70974D
              B4B654CD997A60C3AA9A0E6688DB1D121C0E5B3C4237820215104231F67FF092
              0DDC06C1641AA5DCED766366BD244991C9F35F7CA9E6B94D6D57BBFD5B649D2C
              E7D2C4742EC36AD531FF705F20FAE6FB7B8E9C73CE59F9FBD6CE6EB3C361535C
              2E4FB2BC42810EE8E4932C18F6DCE170302F4205152BB64415526BB1679FCD99
              5AB6757CE5EC733DCD574A7559CF183BF38E8DDDA75AC77A8E1EAB085DED7E72
              C1D2D7CADE59BF72FE4FE6DE1770B93CA94E675E423E7DAD01838814543CBD35
              AAD0A539A577BF5FFCFC33FFC0664EEBDC776CB6FF42EF0A4002A83E7F6EC1D2
              590D131F9AFBA78EBF7E78BCEBE383AF3E5BF7874FCCE655F32A67164682C1A0
              9088530C49F31C0B9F244981C9F35E7881291F736FE1F6FB563F7FC4E7EA4857
              BC7D82DC179E0498074A358805E5EFAB7EBFA9BFED42E6C4858F5C2C78EC9137
              0870252BD6BEBD050062ECE624D3831309D9074E679EDA7CFE52765F9F6F5D4A
              8678AEF4972F1EF6B6B93238B349D782B225AF7CD2416C269D88037F56C9F89D
              484798B758B55047475AFE630B2E661616EC8EE9A86AC1531B66381CB660323E
              F0898457FA7B3987C3E67DE6B5777F0A9CD99A3B6DCA4139103101C614618E1A
              9ACEA564DA8213E715D5EBAA2A58ECE9412D229BD91C36998CC8E76E7162D5BC
              63DEF68E47DBDA2F2D03807FDD520406417DDEC07424E058CEFDE51DAACF6746
              18C7CF9129D264D59432263B2AE58FF319B26E62B2A1393D26F3193FB8CB6796
              C4CF155999C6AE653222E244C2ACEC7886136231ED6E3EC5DC67CD1D231343C3
              6C734A0C84399EC4420153F3BA375EFA6CD5DA57FB4E9F1E274892CAE6E21B10
              8278CC51736646172164C21F771FCE02003D82C2E8D66E016506A251EC659120
              6A8C57FAFAEFA106E562C1808879815042D05024E2EB10668E604DC3B746C268
              34CE5A83E7B94B4453D3547F6038C45F598128E2F928202008C7155DB7EBC051
              A9A1502EC6B8FBB9250F06598AB752917E2303E4681465A5DB0C514A6D3162BA
              ADE7CC59072F5A35A26B23D7538A13EDC10966C3FFE51756C5EBBB4B1084FF02
              80DFE5F2248C364E246455ADDF1F12173C50FE11D562D4D3F89F3936475694EA
              FAC8F50831CF47786F28326F199B17FDE2D0A793894AAC8EB163B6DFD0797DBD
              01A24829AB6AACB058C59486F0973DB32FEEDC7F8F2DBF2060C4149E9D35CBE5
              54D753194F2821F17D0C59E1CDD9D972A0E3A2E43971F2E71C68178EFF65E361
              00B0B10AF98D0D6018FCC07A6857FD1A8C8C335D070EBF72E5D0C182ECA2C27E
              C40B847120252BB3CD942EB978518CB2E3C92870FA955EAFB9B5FEBD5788A270
              3F2A2FAA6527CAC29F2C15F3900483F55B703A6CF2D60DABE63FB9B6FE60C7BE
              BFBDEE6FFFDFAE71950F9EB09794F44C9C5B5AC7D6AA7E10025D976D5DFB3F2A
              717FD6B4CC50147EEABDCECA5DBF79F94C6B6B674671F1243D991E1E6E0256CF
              D95154CE2C0CD6FF6A79D59AB71BDEE93D7BA1A6EF7C7B8D3923ED82392DED32
              8B84168ED815AFAF90A88695C3B4756659D1D37B7EF7F2C9D6CECECC9B291F65
              80A6AAA3C8C232182BA9D555E5A1EAAAF29AF94F6D286F6FBFBC2CD6DB3F45EE
              BE360728BBEEB85B30F38D774CC8DBF1EFDDBFFE94DDE4B8F24949950FEBE1E3
              BF7440902A26EE609811ACA486C3C8F4C9E6B5C701A0912DDFB6EF9F2CC3C1F2
              4515AC45F30F72CAE672796CC5CE9B788EE22DDC570D0902D69261D2DD1F643D
              1E620D64A29E4E9280DD0E8935A1F976BBB17C5105EB21193897C79305E101F2
              26CBFBBDBD11EC70D8302554040491E150E496D74EE1384B73A6955B73F5C4B6
              B79A4E76DA99DC6A1D9DB98610898411B0E69D217CF3B571E5720FFE716971CF
              8CC757DF7FFA7CF7315D8DAEBED6BC7D138ABF07F7EE3572CB96ECE74CA90BC7
              D9A5C527F6BFF52123F7D0F3096E0F437BE085CF6E2C3DD57AE9CF8661D05443
              29EE78B8205E9D061E27336AD275DDBC070996B9A0CB1E96C31150FE5B32C0A0
              94A6126CBED3D0D52B60688BBA5B3E38C99E84436C1CF6346F5A6D0D50F81905
              9A05EC8D3148D0DB054548E578EEE3587FDFD6FE8B074203AFE4BA11A41F8EC6
              778FF8133D8EFF0372B6A156DCDA90A20000000049454E44AE426082}
          end>
      end>
    Left = 24
    Top = 24
  end
  object vilToolbar: TVirtualImageList
    Images = <
      item
        CollectionIndex = 0
        CollectionName = 'new_preset'
        Name = 'new_preset'
      end
      item
        CollectionIndex = 1
        CollectionName = 'open_project'
        Name = 'open_project'
      end
      item
        CollectionIndex = 2
        CollectionName = 'save_project'
        Name = 'save_project'
      end
      item
        CollectionIndex = 3
        CollectionName = 'save_as'
        Name = 'save_as'
      end
      item
        CollectionIndex = 4
        CollectionName = 'run_calc'
        Name = 'run_calc'
      end
      item
        CollectionIndex = 5
        CollectionName = 'reactive_sweep'
        Name = 'reactive_sweep'
      end
      item
        CollectionIndex = 6
        CollectionName = 'run_fit'
        Name = 'run_fit'
      end
      item
        CollectionIndex = 7
        CollectionName = 'optimize'
        Name = 'optimize'
      end
      item
        CollectionIndex = 8
        CollectionName = 'cancel'
        Name = 'cancel'
      end
      item
        CollectionIndex = 9
        CollectionName = 'export_lammps'
        Name = 'export_lammps'
      end
      item
        CollectionIndex = 10
        CollectionName = 'materials_db'
        Name = 'materials_db'
      end
      item
        CollectionIndex = 11
        CollectionName = 'gpu_device'
        Name = 'gpu_device'
      end
      item
        CollectionIndex = 12
        CollectionName = 'help_manual'
        Name = 'help_manual'
      end
      item
        CollectionIndex = 13
        CollectionName = 'about'
        Name = 'about'
      end>
    ImageCollection = icMain
    Width = 24
    Height = 24
    Left = 72
    Top = 24
  end
  object vilMenu: TVirtualImageList
    Images = <
      item
        CollectionIndex = 0
        CollectionName = 'new_preset'
        Name = 'new_preset'
      end
      item
        CollectionIndex = 1
        CollectionName = 'open_project'
        Name = 'open_project'
      end
      item
        CollectionIndex = 2
        CollectionName = 'save_project'
        Name = 'save_project'
      end
      item
        CollectionIndex = 3
        CollectionName = 'save_as'
        Name = 'save_as'
      end
      item
        CollectionIndex = 4
        CollectionName = 'run_calc'
        Name = 'run_calc'
      end
      item
        CollectionIndex = 5
        CollectionName = 'reactive_sweep'
        Name = 'reactive_sweep'
      end
      item
        CollectionIndex = 6
        CollectionName = 'run_fit'
        Name = 'run_fit'
      end
      item
        CollectionIndex = 7
        CollectionName = 'optimize'
        Name = 'optimize'
      end
      item
        CollectionIndex = 8
        CollectionName = 'cancel'
        Name = 'cancel'
      end
      item
        CollectionIndex = 9
        CollectionName = 'export_lammps'
        Name = 'export_lammps'
      end
      item
        CollectionIndex = 10
        CollectionName = 'materials_db'
        Name = 'materials_db'
      end
      item
        CollectionIndex = 11
        CollectionName = 'gpu_device'
        Name = 'gpu_device'
      end
      item
        CollectionIndex = 12
        CollectionName = 'help_manual'
        Name = 'help_manual'
      end
      item
        CollectionIndex = 13
        CollectionName = 'about'
        Name = 'about'
      end>
    ImageCollection = icMain
    Width = 16
    Height = 16
    Left = 120
    Top = 24
  end
end
