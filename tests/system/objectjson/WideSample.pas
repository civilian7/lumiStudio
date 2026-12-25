unit WideSample;

{ An object with 200 published properties (made by a script: P000 .. P199 over one array), for timing. }

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

const
  WidePropCount = 200;

type
  TWide = class(TPersistent)
  private
    FValues: array[0..WidePropCount - 1] of Integer;
    function GetValue(AIndex: Integer): Integer;
    procedure SetValue(AIndex: Integer; AValue: Integer);
  public
    { how many times a property was set }
    Writes: Integer;
  published
    property P000: Integer index 0 read GetValue write SetValue;
    property P001: Integer index 1 read GetValue write SetValue;
    property P002: Integer index 2 read GetValue write SetValue;
    property P003: Integer index 3 read GetValue write SetValue;
    property P004: Integer index 4 read GetValue write SetValue;
    property P005: Integer index 5 read GetValue write SetValue;
    property P006: Integer index 6 read GetValue write SetValue;
    property P007: Integer index 7 read GetValue write SetValue;
    property P008: Integer index 8 read GetValue write SetValue;
    property P009: Integer index 9 read GetValue write SetValue;
    property P010: Integer index 10 read GetValue write SetValue;
    property P011: Integer index 11 read GetValue write SetValue;
    property P012: Integer index 12 read GetValue write SetValue;
    property P013: Integer index 13 read GetValue write SetValue;
    property P014: Integer index 14 read GetValue write SetValue;
    property P015: Integer index 15 read GetValue write SetValue;
    property P016: Integer index 16 read GetValue write SetValue;
    property P017: Integer index 17 read GetValue write SetValue;
    property P018: Integer index 18 read GetValue write SetValue;
    property P019: Integer index 19 read GetValue write SetValue;
    property P020: Integer index 20 read GetValue write SetValue;
    property P021: Integer index 21 read GetValue write SetValue;
    property P022: Integer index 22 read GetValue write SetValue;
    property P023: Integer index 23 read GetValue write SetValue;
    property P024: Integer index 24 read GetValue write SetValue;
    property P025: Integer index 25 read GetValue write SetValue;
    property P026: Integer index 26 read GetValue write SetValue;
    property P027: Integer index 27 read GetValue write SetValue;
    property P028: Integer index 28 read GetValue write SetValue;
    property P029: Integer index 29 read GetValue write SetValue;
    property P030: Integer index 30 read GetValue write SetValue;
    property P031: Integer index 31 read GetValue write SetValue;
    property P032: Integer index 32 read GetValue write SetValue;
    property P033: Integer index 33 read GetValue write SetValue;
    property P034: Integer index 34 read GetValue write SetValue;
    property P035: Integer index 35 read GetValue write SetValue;
    property P036: Integer index 36 read GetValue write SetValue;
    property P037: Integer index 37 read GetValue write SetValue;
    property P038: Integer index 38 read GetValue write SetValue;
    property P039: Integer index 39 read GetValue write SetValue;
    property P040: Integer index 40 read GetValue write SetValue;
    property P041: Integer index 41 read GetValue write SetValue;
    property P042: Integer index 42 read GetValue write SetValue;
    property P043: Integer index 43 read GetValue write SetValue;
    property P044: Integer index 44 read GetValue write SetValue;
    property P045: Integer index 45 read GetValue write SetValue;
    property P046: Integer index 46 read GetValue write SetValue;
    property P047: Integer index 47 read GetValue write SetValue;
    property P048: Integer index 48 read GetValue write SetValue;
    property P049: Integer index 49 read GetValue write SetValue;
    property P050: Integer index 50 read GetValue write SetValue;
    property P051: Integer index 51 read GetValue write SetValue;
    property P052: Integer index 52 read GetValue write SetValue;
    property P053: Integer index 53 read GetValue write SetValue;
    property P054: Integer index 54 read GetValue write SetValue;
    property P055: Integer index 55 read GetValue write SetValue;
    property P056: Integer index 56 read GetValue write SetValue;
    property P057: Integer index 57 read GetValue write SetValue;
    property P058: Integer index 58 read GetValue write SetValue;
    property P059: Integer index 59 read GetValue write SetValue;
    property P060: Integer index 60 read GetValue write SetValue;
    property P061: Integer index 61 read GetValue write SetValue;
    property P062: Integer index 62 read GetValue write SetValue;
    property P063: Integer index 63 read GetValue write SetValue;
    property P064: Integer index 64 read GetValue write SetValue;
    property P065: Integer index 65 read GetValue write SetValue;
    property P066: Integer index 66 read GetValue write SetValue;
    property P067: Integer index 67 read GetValue write SetValue;
    property P068: Integer index 68 read GetValue write SetValue;
    property P069: Integer index 69 read GetValue write SetValue;
    property P070: Integer index 70 read GetValue write SetValue;
    property P071: Integer index 71 read GetValue write SetValue;
    property P072: Integer index 72 read GetValue write SetValue;
    property P073: Integer index 73 read GetValue write SetValue;
    property P074: Integer index 74 read GetValue write SetValue;
    property P075: Integer index 75 read GetValue write SetValue;
    property P076: Integer index 76 read GetValue write SetValue;
    property P077: Integer index 77 read GetValue write SetValue;
    property P078: Integer index 78 read GetValue write SetValue;
    property P079: Integer index 79 read GetValue write SetValue;
    property P080: Integer index 80 read GetValue write SetValue;
    property P081: Integer index 81 read GetValue write SetValue;
    property P082: Integer index 82 read GetValue write SetValue;
    property P083: Integer index 83 read GetValue write SetValue;
    property P084: Integer index 84 read GetValue write SetValue;
    property P085: Integer index 85 read GetValue write SetValue;
    property P086: Integer index 86 read GetValue write SetValue;
    property P087: Integer index 87 read GetValue write SetValue;
    property P088: Integer index 88 read GetValue write SetValue;
    property P089: Integer index 89 read GetValue write SetValue;
    property P090: Integer index 90 read GetValue write SetValue;
    property P091: Integer index 91 read GetValue write SetValue;
    property P092: Integer index 92 read GetValue write SetValue;
    property P093: Integer index 93 read GetValue write SetValue;
    property P094: Integer index 94 read GetValue write SetValue;
    property P095: Integer index 95 read GetValue write SetValue;
    property P096: Integer index 96 read GetValue write SetValue;
    property P097: Integer index 97 read GetValue write SetValue;
    property P098: Integer index 98 read GetValue write SetValue;
    property P099: Integer index 99 read GetValue write SetValue;
    property P100: Integer index 100 read GetValue write SetValue;
    property P101: Integer index 101 read GetValue write SetValue;
    property P102: Integer index 102 read GetValue write SetValue;
    property P103: Integer index 103 read GetValue write SetValue;
    property P104: Integer index 104 read GetValue write SetValue;
    property P105: Integer index 105 read GetValue write SetValue;
    property P106: Integer index 106 read GetValue write SetValue;
    property P107: Integer index 107 read GetValue write SetValue;
    property P108: Integer index 108 read GetValue write SetValue;
    property P109: Integer index 109 read GetValue write SetValue;
    property P110: Integer index 110 read GetValue write SetValue;
    property P111: Integer index 111 read GetValue write SetValue;
    property P112: Integer index 112 read GetValue write SetValue;
    property P113: Integer index 113 read GetValue write SetValue;
    property P114: Integer index 114 read GetValue write SetValue;
    property P115: Integer index 115 read GetValue write SetValue;
    property P116: Integer index 116 read GetValue write SetValue;
    property P117: Integer index 117 read GetValue write SetValue;
    property P118: Integer index 118 read GetValue write SetValue;
    property P119: Integer index 119 read GetValue write SetValue;
    property P120: Integer index 120 read GetValue write SetValue;
    property P121: Integer index 121 read GetValue write SetValue;
    property P122: Integer index 122 read GetValue write SetValue;
    property P123: Integer index 123 read GetValue write SetValue;
    property P124: Integer index 124 read GetValue write SetValue;
    property P125: Integer index 125 read GetValue write SetValue;
    property P126: Integer index 126 read GetValue write SetValue;
    property P127: Integer index 127 read GetValue write SetValue;
    property P128: Integer index 128 read GetValue write SetValue;
    property P129: Integer index 129 read GetValue write SetValue;
    property P130: Integer index 130 read GetValue write SetValue;
    property P131: Integer index 131 read GetValue write SetValue;
    property P132: Integer index 132 read GetValue write SetValue;
    property P133: Integer index 133 read GetValue write SetValue;
    property P134: Integer index 134 read GetValue write SetValue;
    property P135: Integer index 135 read GetValue write SetValue;
    property P136: Integer index 136 read GetValue write SetValue;
    property P137: Integer index 137 read GetValue write SetValue;
    property P138: Integer index 138 read GetValue write SetValue;
    property P139: Integer index 139 read GetValue write SetValue;
    property P140: Integer index 140 read GetValue write SetValue;
    property P141: Integer index 141 read GetValue write SetValue;
    property P142: Integer index 142 read GetValue write SetValue;
    property P143: Integer index 143 read GetValue write SetValue;
    property P144: Integer index 144 read GetValue write SetValue;
    property P145: Integer index 145 read GetValue write SetValue;
    property P146: Integer index 146 read GetValue write SetValue;
    property P147: Integer index 147 read GetValue write SetValue;
    property P148: Integer index 148 read GetValue write SetValue;
    property P149: Integer index 149 read GetValue write SetValue;
    property P150: Integer index 150 read GetValue write SetValue;
    property P151: Integer index 151 read GetValue write SetValue;
    property P152: Integer index 152 read GetValue write SetValue;
    property P153: Integer index 153 read GetValue write SetValue;
    property P154: Integer index 154 read GetValue write SetValue;
    property P155: Integer index 155 read GetValue write SetValue;
    property P156: Integer index 156 read GetValue write SetValue;
    property P157: Integer index 157 read GetValue write SetValue;
    property P158: Integer index 158 read GetValue write SetValue;
    property P159: Integer index 159 read GetValue write SetValue;
    property P160: Integer index 160 read GetValue write SetValue;
    property P161: Integer index 161 read GetValue write SetValue;
    property P162: Integer index 162 read GetValue write SetValue;
    property P163: Integer index 163 read GetValue write SetValue;
    property P164: Integer index 164 read GetValue write SetValue;
    property P165: Integer index 165 read GetValue write SetValue;
    property P166: Integer index 166 read GetValue write SetValue;
    property P167: Integer index 167 read GetValue write SetValue;
    property P168: Integer index 168 read GetValue write SetValue;
    property P169: Integer index 169 read GetValue write SetValue;
    property P170: Integer index 170 read GetValue write SetValue;
    property P171: Integer index 171 read GetValue write SetValue;
    property P172: Integer index 172 read GetValue write SetValue;
    property P173: Integer index 173 read GetValue write SetValue;
    property P174: Integer index 174 read GetValue write SetValue;
    property P175: Integer index 175 read GetValue write SetValue;
    property P176: Integer index 176 read GetValue write SetValue;
    property P177: Integer index 177 read GetValue write SetValue;
    property P178: Integer index 178 read GetValue write SetValue;
    property P179: Integer index 179 read GetValue write SetValue;
    property P180: Integer index 180 read GetValue write SetValue;
    property P181: Integer index 181 read GetValue write SetValue;
    property P182: Integer index 182 read GetValue write SetValue;
    property P183: Integer index 183 read GetValue write SetValue;
    property P184: Integer index 184 read GetValue write SetValue;
    property P185: Integer index 185 read GetValue write SetValue;
    property P186: Integer index 186 read GetValue write SetValue;
    property P187: Integer index 187 read GetValue write SetValue;
    property P188: Integer index 188 read GetValue write SetValue;
    property P189: Integer index 189 read GetValue write SetValue;
    property P190: Integer index 190 read GetValue write SetValue;
    property P191: Integer index 191 read GetValue write SetValue;
    property P192: Integer index 192 read GetValue write SetValue;
    property P193: Integer index 193 read GetValue write SetValue;
    property P194: Integer index 194 read GetValue write SetValue;
    property P195: Integer index 195 read GetValue write SetValue;
    property P196: Integer index 196 read GetValue write SetValue;
    property P197: Integer index 197 read GetValue write SetValue;
    property P198: Integer index 198 read GetValue write SetValue;
    property P199: Integer index 199 read GetValue write SetValue;
  end;

implementation

function TWide.GetValue(AIndex: Integer): Integer;
begin
  Result := FValues[AIndex];
end;

procedure TWide.SetValue(AIndex: Integer; AValue: Integer);
begin
  FValues[AIndex] := AValue;
  Writes += 1;
end;

end.
