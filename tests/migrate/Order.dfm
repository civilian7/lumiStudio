object OrderForm: TOrderForm
  Left = 192
  Top = 107
  BorderIcons = [biSystemMenu]
  Caption = #51452#47928' '#51077#47141
  ClientHeight = 300
  ClientWidth = 420
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  Menu = MainMenu1
  OldCreateOrder = False
  Position = poScreenCenter
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 13
  object TopPanel: TPanel
    Left = 0
    Top = 0
    Width = 420
    Height = 50
    Align = alTop
    BevelOuter = bvNone
    Caption = 'It''s "here"'
    Color = clNavy
    Font.Charset = ANSI_CHARSET
    Font.Color = clWhite
    Font.Height = -19
    Font.Name = 'Consolas'
    Font.Style = [fsBold]
    ParentBackground = False
    ParentFont = False
    TabOrder = 0
    ExplicitWidth = 418
    object Italic: TLabel
      Left = 8
      Top = 8
      Width = 60
      Height = 13
      Cursor = crHandPoint
      Caption = 'more'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clBlue
      Font.Height = -11
      Font.Name = 'Tahoma'
      Font.Style = [fsUnderline]
      ParentFont = False
      Layout = tlCenter
    end
  end
  object Note: TMemo
    Left = 16
    Top = 60
    Width = 180
    Height = 80
    Lines.Strings = (
      'one "two" \ three'
      ''
      '  four')
    ScrollBars = ssVertical
    TabOrder = 2
  end
  object Kind: TComboBox
    Left = 220
    Top = 60
    Width = 145
    Height = 21
    ItemHeight = 13
    TabOrder = 1
    Text = 'typed'
    Items.Strings = (
      'typed'
      'chosen')
  end
  object Fixed: TComboBox
    Left = 220
    Top = 90
    Width = 145
    Height = 21
    Style = csDropDownList
    TabOrder = 3
  end
  object Pages: TPageControl
    Left = 16
    Top = 150
    Width = 200
    Height = 100
    ActivePage = First
    TabOrder = 4
    OnChange = PagesChange
    object First: TTabSheet
      Caption = 'First'
    end
  end
  object Extra: TThirdPartyBox
    Left = 230
    Top = 150
    Width = 100
    Height = 60
    Radius = 3
    object Inner: TButton
      Left = 5
      Top = 6
      Width = 75
      Height = 25
      Caption = 'In'
      TabOrder = 0
      OnClick = InnerClick
    end
  end
  object Logo: TImage
    Left = 340
    Top = 150
    Width = 32
    Height = 32
    Picture.Data = {
      07544269746D61703A000000424D3A0000000000000036000000280000000100
      0000010000000100180000000000040000000000000000000000000000000000
      00000000FF00}
  end
  object MainMenu1: TMainMenu
    Left = 32
    Top = 8
    object FileItem: TMenuItem
      Caption = '&File'
      object OpenItem: TMenuItem
        Caption = '&Open'
        ShortCut = 16463
        OnClick = OpenClick
      end
      object N1: TMenuItem
        Caption = '-'
      end
    end
  end
  object Clock: TTimer
    Interval = 500
    Left = 80
    Top = 8
  end
end
