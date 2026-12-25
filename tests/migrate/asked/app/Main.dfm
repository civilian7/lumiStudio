object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'Shop'
  ClientHeight = 200
  ClientWidth = 300
  object Grid: TVendorGrid
    Left = 8
    Top = 8
    Width = 200
    Height = 100
    Caption = 'Rows'
    Kinds = [vkPlain, vkMoney]
    MaxLen = 12
    OnAsk = GridAsk
  end
  object Price: TVendorMoneyEdit
    Left = 8
    Top = 120
    Width = 100
    Height = 21
    Text = '12'
    Amount = 12.5
  end
  object Sales: TChart
    Left = 8
    Top = 150
    Width = 100
    Height = 40
    Look.Note = 'thin'
  end
end
