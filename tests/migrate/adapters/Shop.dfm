object ShopForm: TShopForm
  Left = 0
  Top = 0
  Caption = 'Shop'
  ClientHeight = 300
  ClientWidth = 500
  Color = clBtnFace
  PixelsPerInch = 96
  TextHeight = 13
  object Skin: TVendorSkinController
    NativeStyle = False
    SkinName = 'Blue'
    Left = 16
    Top = 200
  end
  object Host: TVendorShell
    Left = 8
    Top = 8
    Width = 480
    Height = 180
    TabOrder = 0
    Frame.Kind = fkFlat
    Frame.Edges = [feLeft, feTop]
    Look.Border.Style = bsNone
    object NameEdit: TVendorTextEdit
      Left = 8
      Top = 8
      Width = 121
      Height = 21
      TabOrder = 0
      Text = 'x'
      MaxNum = 99
      Rate = 1.5
      FocusColor = clYellow
      LabelFont.Charset = DEFAULT_CHARSET
      LabelFont.Color = clRed
      LabelFont.Height = -13
      LabelFont.Name = 'Tahoma'
      LabelFont.Style = [fsBold]
      Hints.Strings = (
        'a'
        'b')
      Skin = Skin
      FrameKind = fkSunken
      Nothing = []
      OnValidate = NameEditValidate
      OnLeaveField = NameEditLeaveField
    end
    object Grid: TVendorDataView
      Left = 8
      Top = 40
      Width = 300
      Height = 100
      TabOrder = 1
      Bands = <
        item
          Caption = 'First'
          HeaderColor = clNavy
          Align = taCenter
          Title.Text = 'T'
          Kind = fkFlat
        end
        item
          Caption = 'Second'
          Width = 40
        end>
      OnDrawBand = GridDrawBand
    end
  end
end
