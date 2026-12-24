object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'Shop'
  ClientHeight = 300
  ClientWidth = 420
  Color = clBtnFace
  Menu = MainMenu
  OldCreateOrder = False
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 13
  object Pages: TPageControl
    Left = 8
    Top = 8
    Width = 400
    Height = 280
    ActivePage = OrderSheet
    TabOrder = 0
    object OrderSheet: TTabSheet
      Caption = 'Order'
      object Total: TLabel
        Left = 8
        Top = 220
        Width = 60
        Height = 13
        Caption = '0.00'
      end
      object NameEdit: TEdit
        Left = 8
        Top = 8
        Width = 200
        Height = 21
        TabOrder = 0
      end
      object AddButton: TBitBtn
        Left = 216
        Top = 6
        Width = 75
        Height = 25
        Caption = 'Add'
        TabOrder = 1
        OnClick = AddButtonClick
      end
      object List: TListBox
        Left = 8
        Top = 40
        Width = 180
        Height = 170
        ItemHeight = 13
        TabOrder = 2
      end
      object Grid: TVendorGrid
        Left = 200
        Top = 40
        Width = 180
        Height = 170
        TabOrder = 3
        Banded = True
      end
    end
  end
  object MainMenu: TMainMenu
    Left = 300
    Top = 240
    object FileItem: TMenuItem
      Caption = 'File'
      object CloseItem: TMenuItem
        Caption = 'Close'
        OnClick = CloseItemClick
      end
    end
  end
  object Clock: TTimer
    Interval = 60000
    OnTimer = ClockTimer
    Left = 340
    Top = 240
  end
end
