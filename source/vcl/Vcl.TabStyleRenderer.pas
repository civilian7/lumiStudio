/// <summary>
///   탭 <b>모양의 단일 출처(SSOT)</b>. 스타일 열거형과 배경 렌더를 여기서만 정의한다.
/// </summary>
/// <remarks>
///   탭 스타일은 <c>TPageControl</c> 안에만 있었고 <c>TTabSet</c>·<c>TTabControl</c> 은
///   스타일 개념 없이 각자 단색으로 그렸다. 같은 "탭"인데 컨트롤마다 모양이 달라지는 구조였다
///   (리뷰 225: "탭스타일은 하위 컴포넌트다 — 타 컴포넌트에서도 쓸 수 있도록 공통화").
///
///   <para>이 유닛은 <b>배경 형태만</b> 그린다. 텍스트·아이콘·닫기 버튼·고정 표시처럼 컨트롤마다
///   다른 요소는 각 컨트롤이 그린다 — 공통화할 수 있는 것과 없는 것을 섞지 않기 위해서다.</para>
/// </remarks>
unit Vcl.TabStyleRenderer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Types,
  Winapi.D2D1,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>탭 모양.</summary>
  TTabStyle = (
    tsFlat,            /// 직사각형 + 하단 액센트 바
    tsUnderline,       /// 텍스트 아래 밑줄만
    tsRounded,         /// 둥근 상단 모서리 (Chrome 스타일)
    tsCard,            /// 둥근 사각형 카드
    tsPill,            /// 캡슐형 (pill)
    tsButton,          /// 버튼형 (활성 탭 밝은 배경, 출력 패널용)
    tsNone,            /// 탭바 숨김 (컨텐츠만 표시)
    tsTrapezoid,       /// 사다리꼴(직선 대각선 베벨) — 곡선 없는 각진 형태
    tsLine,            /// 상단 라인 + 활성 탭 외곽선만 (비활성 탭은 텍스트만)
    tsCompact,         /// 작고 심플한 텍스트 탭 (폼 에디터 하단 Code/Design 형)
    tsDock             /// 도크 툴창 전용 — 각진 사각 탭 + 활성 탭 콘텐츠 연결
  );

  /// <summary>탭 바가 놓인 위치. 모양의 상하 반전을 결정한다.</summary>
  TTabBarPosition = (
    tbpTop,
    tbpBottom
  );

  /// <summary>탭 줄을 컨트롤의 어느 변에 둘지. <c>TPageControl</c>·<c>TTabControl</c> 이 함께 쓴다.</summary>
  /// <remarks>
  ///   주의: <b>순서를 바꾸지 않는다</b> — 왼쪽·오른쪽은 끝에 붙였다. 서수로 저장된 설정이 다른 변으로
  ///   읽히지 않게 한다.
  ///   <para>왼쪽·오른쪽은 위쪽 탭 줄을 <b>돌려 얹은</b> 모양이다 — 왼쪽은 −90도(글자는 아래→위),
  ///   오른쪽은 +90도(글자는 위→아래). 탭의 열린 쪽이 늘 내용을 향한다.</para>
  ///   <para>모양의 상하 반전(<see cref="TTabBarPosition"/>)과는 다른 축이다 — 세로 띠는 위쪽 모양을
  ///   돌린 것이므로 렌더러에는 <c>tbpTop</c> 으로 넘긴다.</para>
  /// </remarks>
  TTabPosition = (
    /// <summary>위쪽(기본).</summary>
    tpTop,
    /// <summary>아래쪽.</summary>
    tpBottom,
    /// <summary>왼쪽(탭 줄을 −90도 돌린 세로 띠).</summary>
    tpLeft,
    /// <summary>오른쪽(탭 줄을 +90도 돌린 세로 띠).</summary>
    tpRight
  );

  /// <summary>사용자가 다른 탭으로 옮기기 직전. <c>AAllowChange</c> 를 <c>False</c> 로 주면 옮기지 않는다.</summary>
  TTabChangingEvent = procedure(ASender: TObject; var AAllowChange: Boolean) of object;

  /// <summary>
  ///   모양을 그리는 데 필요한 수치. 컨트롤마다 프로퍼티 이름이 달라 레코드로 받는다.
  /// </summary>
  /// <remarks>
  ///   주의: 길이 필드는 전부 <b>96DPI 논리값</b>이고, 렌더러가 <see cref="Scale"/> 로 올린다.
  ///   호출부마다 스스로 스케일하게 두었더니 한 곳(PageControl)만 하고 나머지는 안 해서
  ///   같은 탭 모양이 컨트롤마다 다른 크기로 그려졌다.
  ///   주의: 레코드는 <see cref="TTabStyleRenderer.DefaultParams"/> 로 만든다 — 지역 레코드를
  ///   그냥 선언하면 <c>Scale</c> 이 쓰레기 값이다.
  /// </remarks>
  TTabShapeParams = record
    /// <summary>둥근 모서리 반경(크롬형 탭, 96DPI).</summary>
    CornerRadius: Integer;
    /// <summary>탭 본체 좌우 인셋 — 인접 탭 본체 사이 간격(96DPI).</summary>
    Inset: Integer;
    /// <summary>어깨 곡선 폭(크롬형) / 베벨 폭(사다리꼴)(96DPI).</summary>
    ShoulderWidth: Integer;
    /// <summary>탭 바 위치.</summary>
    Position: TTabBarPosition;
    /// <summary>96DPI 값을 화면 px 로 올리는 배율(현재 PPI/96 × 앱 줌). 컨트롤의 <c>Sc(1.0)</c>.</summary>
    Scale: Single;
    /// <summary>96DPI 논리값을 <see cref="Scale"/> 로 올린 화면 px.</summary>
    function Px(AValue: Integer): Integer; inline;
  end;

  /// <summary>탭 배경 렌더러. 인스턴스를 만들지 않는다.</summary>
  TTabStyleRenderer = class
  public
    /// <summary>
    ///   지정 스타일·상태로 탭 <b>배경</b>을 그린다. 텍스트·아이콘은 호출자가 그린다.
    /// </summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">탭 하나가 차지하는 영역.</param>
    /// <param name="AStyle">탭 모양.</param>
    /// <param name="AActive">활성(선택) 탭이면 True.</param>
    /// <param name="AHover">마우스가 올라간 탭이면 True.</param>
    /// <param name="AParams">모양 수치.</param>
    /// <param name="AOverlay">호출측이 <c>ResolvedPartStyle('tab', 상태)</c> 로 미리 해석해 둔
    ///   스타일. 스타일시트가 <c>::tab</c> 부분을 지정하지 않으면 이 레코드는 미설정 상태이고,
    ///   그 경우 아래 각 분기의 <c>Theme(...)</c> 리터럴이 그대로 쓰여 오늘과 동일하게 렌더된다
    ///   (오버레이 관용구 — ResolveStyleColor 참조).</param>
    class procedure PaintBackground(AD2D: TD2DCanvas; const ARect: TRect;
      AStyle: TTabStyle; AActive, AHover: Boolean;
      const AParams: TTabShapeParams; const AOverlay: TResolvedStyle); static;

    /// <summary>
    ///   기본 모양 수치를 만든다. 스타일별로 어울리는 값이 달라 여기서 한 번만 정한다.
    /// </summary>
    /// <param name="AStyle">탭 모양.</param>
    /// <param name="APosition">탭 바 위치.</param>
    /// <param name="AScale">96DPI → 화면 px 배율. 컨트롤에서는 <c>Sc(1.0)</c> 을 넘긴다.</param>
    /// <returns>기본 수치(길이는 96DPI 논리값).</returns>
    class function DefaultParams(AStyle: TTabStyle;
      APosition: TTabBarPosition = tbpTop; AScale: Single = 1.0): TTabShapeParams; static;

    /// <summary>
    ///   활성 탭의 <b>액센트 표시</b>(플랫/도크의 바, 밑줄형의 밑줄)를 그린다.
    /// </summary>
    /// <remarks>
    ///   주의: 배경만으로 활성을 나타내는 스타일(<c>tsRounded</c>·<c>tsCard</c>·<c>tsPill</c>·
    ///   <c>tsButton</c>)에서는 아무것도 그리지 않는다 — 호출자가 스타일을 분기할 필요가 없다.
    ///
    ///   바는 언제나 <b>콘텐츠와 맞닿는 변</b>에 붙는다. 탭 바가 아래에 있으면(<c>tbpBottom</c>)
    ///   위쪽 변이 콘텐츠 쪽이므로 위로 뒤집힌다.
    /// </remarks>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="ARect">탭 하나가 차지하는 영역(탭 바 높이 전체).</param>
    /// <param name="AStyle">탭 모양.</param>
    /// <param name="AParams">모양 수치(위치 포함).</param>
    /// <param name="AColor">액센트 색.</param>
    /// <param name="APadding">밑줄형에서 좌우로 줄일 여백(화면 px — 호출측이 이미 스케일한 값).</param>
    class procedure PaintAccent(AD2D: TD2DCanvas; const ARect: TRect;
      AStyle: TTabStyle; const AParams: TTabShapeParams; AColor: TColor;
      APadding: Integer = 0); static;

    /// <summary>스타일에 어울리는 탭 바 높이(96DPI 논리값).</summary>
    /// <param name="AStyle">탭 모양.</param>
    /// <returns>권장 높이.</returns>
    class function DefaultBarHeight(AStyle: TTabStyle): Integer; static;

    /// <summary>
    ///   <b>탭 줄 좌표</b>를 표면에 얹는 변환. 위·아래면 항등.
    /// </summary>
    /// <remarks>
    ///   탭 줄 좌표는 위쪽 탭 줄의 좌표계다 — x(u)가 탭이 늘어서는 방향, y(v)가 바깥(0)에서 내용 쪽으로.
    ///   세로 띠는 배치·판정·그리기를 전부 이 좌표로 하고 그리기만 이 변환으로 돌려 얹는다.
    ///   <para>주의: 왼쪽은 <b>전치</b>(x=v, y=u)다 — 순수 −90도 회전이면 u 가 위로 자라 첫 탭이 맨 아래에
    ///   선다. 거울상이 된 탭 하나하나는 <see cref="UnmirrorMatrix"/> 로 제자리에서 다시 뒤집어
    ///   −90도 회전으로 되돌린다. 오른쪽은 +90도 회전(x=AAcross−v, y=u)이라 뒤집을 것이 없다.</para>
    ///   <para>90도 단위라 정수 좌표가 정수로, 반 픽셀이 반 픽셀로 간다 — 렌더러의 반 픽셀 보정이 그대로 산다.</para>
    /// </remarks>
    /// <param name="APosition">탭 줄 위치.</param>
    /// <param name="AAcross">표면의 가로 폭(px) — 오른쪽 띠가 오른쪽 변에서 안쪽으로 자란다.</param>
    class function BarMatrix(APosition: TTabPosition; AAcross: Integer): TD2D1Matrix3x2F; static;
    /// <summary>탭 줄 x 구간 <paramref name="ALeft"/>~<paramref name="ARight"/> 를 제자리에서 뒤집는 변환(왼쪽 띠용).</summary>
    class function UnmirrorMatrix(ALeft, ARight: Integer): TD2D1Matrix3x2F; static;
    /// <summary>클라이언트 <b>픽셀</b>을 탭 줄 좌표로. 오른쪽 띠의 픽셀 열 x 는 v = AWidth−1−x 칸이다.</summary>
    class function ClientToBar(APosition: TTabPosition; AWidth: Integer; const APoint: TPoint): TPoint; static;
    /// <summary>탭 줄 좌표의 점(연속 좌표)을 클라이언트로 — 팝업 기준점용.</summary>
    class function BarToClient(APosition: TTabPosition; AWidth: Integer; const APoint: TPoint): TPoint; static;
    /// <summary>탭 줄 좌표의 사각형을 클라이언트 사각형으로.</summary>
    class function BarRectToClient(APosition: TTabPosition; AWidth: Integer; const ARect: TRect): TRect; static;
  end;

implementation

{$REGION 'TTabShapeParams'}

function TTabShapeParams.Px(AValue: Integer): Integer;
begin
  Result := Round(AValue * Scale);
end;

{$ENDREGION}

{$REGION 'TTabStyleRenderer'}

class function TTabStyleRenderer.DefaultParams(AStyle: TTabStyle;
  APosition: TTabBarPosition; AScale: Single): TTabShapeParams;
begin
  Result.Position := APosition;
  Result.Scale := AScale;

  case AStyle of
    tsCompact:
      begin
        { 공간 절약형 — 작은 반경. 인셋은 0(아래 기본 분기의 「탭이 겹쳐 보이게」 참조). }
        Result.CornerRadius := 4;
        Result.Inset := 0;
        Result.ShoulderWidth := 4;
      end;

    tsTrapezoid:
      begin
        Result.CornerRadius := 0;
        Result.Inset := 2;
        Result.ShoulderWidth := 10;   // 베벨 폭
      end;

    tsDock:
      begin
        { 도크 툴창 — 각진 사각 탭이고 탭끼리 붙어 있다(IDE 도크 관행).
          주의: tsDock 렌더는 FillRect 라 반경을 무시하지만, 값도 "각진 탭"에 맞춰 둔다 —
            else 의 둥근 값을 받으면 파생 컨트롤이 참조할 때 오해를 부른다. }
        Result.CornerRadius := 0;
        Result.Inset := 0;
        Result.ShoulderWidth := 0;
      end;
  else
    begin
      { 주의: 인셋 0 — 본체가 칸 끝까지 닿고 어깨 곡선이 이웃 위로 얹혀 탭이 <b>겹쳐</b> 보인다(크롬 인터록).
        인셋을 두면 탭 사이에 바탕이 드러나 낱장으로 떨어져 보인다.
        주의: 겹치므로 호출측은 활성 탭(과 마우스 올린 탭)을 나중에 그려야 한다. }
      Result.CornerRadius := 7;
      Result.Inset := 0;
      Result.ShoulderWidth := 9;
    end;
  end;
end;

class procedure TTabStyleRenderer.PaintAccent(AD2D: TD2DCanvas; const ARect: TRect;
  AStyle: TTabStyle; const AParams: TTabShapeParams; AColor: TColor;
  APadding: Integer);
begin
  if AD2D = nil then
  begin
    Exit;
  end;

  var LFlip := AParams.Position = tbpBottom;

  case AStyle of
    tsFlat, tsDock:
      begin
        { 탭 폭 전체를 가로지르는 2px 바. }
        if LFlip then
        begin
          AD2D.FillRect(Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + AParams.Px(2)), AColor);
        end
        else
        begin
          AD2D.FillRect(Rect(ARect.Left, ARect.Bottom - AParams.Px(2), ARect.Right, ARect.Bottom), AColor);
        end;
      end;

    tsUnderline:
      begin
        { 텍스트 폭에 맞춰 좌우를 여백만큼 줄인 밑줄. 변에서 1px 띄워 떠 있는 느낌을 준다. }
        var LL := ARect.Left + APadding;
        var LR := ARect.Right - APadding;
        if LR <= LL then
        begin
          LL := ARect.Left;
          LR := ARect.Right;
        end;

        if LFlip then
        begin
          AD2D.FillRect(Rect(LL, ARect.Top + AParams.Px(1), LR, ARect.Top + AParams.Px(3)), AColor);
        end
        else
        begin
          AD2D.FillRect(Rect(LL, ARect.Bottom - AParams.Px(3), LR, ARect.Bottom - AParams.Px(1)), AColor);
        end;
      end;
  end;

  { tsRounded/tsLine/tsCompact/tsTrapezoid/tsCard/tsPill/tsButton — 배경 모양 자체가 활성
    표시라 액센트 바가 없다(있으면 이중 강조가 된다). }
end;

class function TTabStyleRenderer.BarMatrix(APosition: TTabPosition; AAcross: Integer): TD2D1Matrix3x2F;
begin
  { D2D 행벡터: x' = u·_11 + v·_21 + _31, y' = u·_12 + v·_22 + _32 }
  Result := TD2D1Matrix3x2F.Identity;
  case APosition of
    tpLeft:
      begin
        Result._11 := 0;
        Result._12 := 1;
        Result._21 := 1;
        Result._22 := 0;
      end;

    tpRight:
      begin
        Result._11 := 0;
        Result._12 := 1;
        Result._21 := -1;
        Result._22 := 0;
        Result._31 := AAcross;
      end;
  end;
end;

class function TTabStyleRenderer.UnmirrorMatrix(ALeft, ARight: Integer): TD2D1Matrix3x2F;
begin
  { u → (ALeft+ARight)−u. 구간은 제자리에 남고 그 안만 뒤집힌다. }
  Result := TD2D1Matrix3x2F.Identity;
  Result._11 := -1;
  Result._31 := ALeft + ARight;
end;

class function TTabStyleRenderer.ClientToBar(APosition: TTabPosition; AWidth: Integer;
  const APoint: TPoint): TPoint;
begin
  case APosition of
    tpLeft:
      begin
        Result := TPoint.Create(APoint.Y, APoint.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(APoint.Y, AWidth - 1 - APoint.X);
      end;
  else
    begin
      Result := APoint;
    end;
  end;
end;

class function TTabStyleRenderer.BarToClient(APosition: TTabPosition; AWidth: Integer;
  const APoint: TPoint): TPoint;
begin
  case APosition of
    tpLeft:
      begin
        Result := TPoint.Create(APoint.Y, APoint.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(AWidth - APoint.Y, APoint.X);
      end;
  else
    begin
      Result := APoint;
    end;
  end;
end;

class function TTabStyleRenderer.BarRectToClient(APosition: TTabPosition; AWidth: Integer;
  const ARect: TRect): TRect;
begin
  case APosition of
    tpLeft:
      begin
        Result := Rect(ARect.Top, ARect.Left, ARect.Bottom, ARect.Right);
      end;

    tpRight:
      begin
        Result := Rect(AWidth - ARect.Bottom, ARect.Left, AWidth - ARect.Top, ARect.Right);
      end;
  else
    begin
      Result := ARect;
    end;
  end;
end;

class function TTabStyleRenderer.DefaultBarHeight(AStyle: TTabStyle): Integer;
begin
  case AStyle of
    tsNone:
      begin
        Result := 0;
      end;

    tsCompact, tsDock:
      begin
        Result := 24;   // 공간 절약형
      end;

    tsPill, tsCard:
      begin
        Result := 34;
      end;
  else
    begin
      Result := 30;
    end;
  end;
end;

class procedure TTabStyleRenderer.PaintBackground(AD2D: TD2DCanvas; const ARect: TRect;
  AStyle: TTabStyle; AActive, AHover: Boolean; const AParams: TTabShapeParams;
  const AOverlay: TResolvedStyle);
begin
  case AStyle of
    tsFlat:
      begin
        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg, 0.3);
        end;
      end;

    tsUnderline:
      begin
        { 배경 없음 — 밑줄만(호출자가 그린다) }
      end;

    tsRounded, tsLine, tsCompact:
      begin
        { 크롬 브라우저 스타일: 둥근 상단 모서리 + 하단 양옆이 바깥으로 벌어지는 오목 어깨곡선.
          본체 인셋(Inset)과 어깨 곡선 폭(ShoulderWidth)을 분리한다 — 인셋은 인접 탭 본체 간
          간격을, 어깨 폭은 아래쪽 모서리 둥글기를 결정한다. 어깨가 인셋보다 넓으면 슬롯 밖으로
          나가 인접 탭과 겹치므로(자연스러운 크롬 인터록) 호출자가 활성 탭을 마지막에 그린다.
          주의: 세 스타일은 탭 '형태'가 같다. 차이는 비활성 탭 채우기다 — tsRounded/tsCompact 는
          배경색으로 채워 블록으로 보이고, tsLine 은 채우지 않아 텍스트만 남긴다. }
        var LFlip := AParams.Position = tbpBottom;

        var LR: TRect;
        if LFlip then
        begin
          LR := Rect(ARect.Left + AParams.Px(AParams.Inset), ARect.Top,
            ARect.Right - AParams.Px(AParams.Inset), ARect.Bottom - AParams.Px(3));
        end
        else
        begin
          LR := Rect(ARect.Left + AParams.Px(AParams.Inset), ARect.Top + AParams.Px(3),
            ARect.Right - AParams.Px(AParams.Inset), ARect.Bottom);
        end;

        if AActive then
        begin
          { 선택된 탭: 밝은 색(tab.inactive)으로 채워 도드라지게 한다(기본색↔선택색 스왑). }
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.inactive'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);

          { 콘텐츠와 맞닿는 변만 열어 삼면만 그리는 외곽선 → 탭이 콘텐츠로 이어진다. }
          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);

          { 주의: <b>반 픽셀 옮겨 그린다</b>. 길은 정수 좌표라 1px
            선이 두 픽셀에 걸쳐 번지고, 어깨 끝이 탭 줄 가로선(픽셀 가운데에 긋는다 — 위 배치는 Bottom-1,
            아래 배치는 Top)과 반 픽셀 엇갈려 이음매에서 턱이 진다. 가로는 +0.5, 세로는 가로선이 있는
            쪽으로 0.5 — 그러면 세로변·윗변이 한 픽셀에 또렷이 서고 어깨 끝이 가로선에 그대로 닿는다. }
          var LDY: Single := -0.5;
          if LFlip then
          begin
            LDY := 0.5;
          end;

          AD2D.TranslateBy(0.5, LDY);
          try
            AD2D.DrawTabShapeOutline(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth),
              LBorder, 1.0, 1.0, False, LFlip);
          finally
            AD2D.PopTransform;
          end;
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);
        end
        else
        if AStyle in [tsRounded, tsCompact] then
        begin
          { 기본(비활성) 탭: 콘텐츠 배경색으로 채워 뒤로 물러나게 한다. }
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('bg'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);
        end;
      end;

    tsTrapezoid:
      begin
        { 사다리꼴: 곡선 없이 직선 대각선 베벨로 좁아지는 모양. 콘텐츠와 맞닿는 변이 넓고,
          반대편(바깥쪽) 변은 사각형이다. ShoulderWidth 를 베벨 폭으로 재사용한다. }
        var LOpenTop := AParams.Position = tbpBottom;

        var LR: TRect;
        if LOpenTop then
        begin
          LR := Rect(ARect.Left + AParams.Px(2), ARect.Top, ARect.Right - AParams.Px(2), ARect.Bottom - AParams.Px(2));
        end
        else
        begin
          LR := Rect(ARect.Left + AParams.Px(2), ARect.Top + AParams.Px(2), ARect.Right - AParams.Px(2), ARect.Bottom);
        end;

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.inactive'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);

          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawTrapezoidTabOutline(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop,
            LBorder, 1.0, 1.0, False);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);
        end
        else
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('bg'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);
        end;
      end;

    tsCard:
      begin
        var LR := Rect(ARect.Left + AParams.Px(2), ARect.Top + AParams.Px(4), ARect.Right - AParams.Px(2), ARect.Bottom - AParams.Px(4));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(4), LBg);

          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawRoundRectOutline(LR, AParams.Px(4), LBorder, 0.5);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(4), LBg, 0.2);
        end;
      end;

    tsPill:
      begin
        var LR := Rect(ARect.Left + AParams.Px(4), ARect.Top + AParams.Px(5), ARect.Right - AParams.Px(4), ARect.Bottom - AParams.Px(5));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('accent'), LBg);
          { 비치게 칠하지 않는다. 옅어지면 위의 흰 글자가 읽히지 않는다. }
          AD2D.FillRoundRect(LR, (LR.Bottom - LR.Top) div 2, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, (LR.Bottom - LR.Top) div 2, LBg, 0.3);
        end;
      end;

    tsButton:
      begin
        var LR := Rect(ARect.Left + AParams.Px(1), ARect.Top + AParams.Px(3), ARect.Right - AParams.Px(1), ARect.Bottom - AParams.Px(2));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('control.bg'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(3), LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(3), LBg);
        end;
      end;

    tsDock:
      begin
        { 도크 툴창 전용 — 각진 사각 탭. 활성 탭은 콘텐츠 배경색으로 채워 아래 콘텐츠와 이어지는
          느낌을 주고, 비활성은 옅게 채워 뒤로 물러난다. 탭 사이는 얇은 세로 구분선으로 나눈다
          (작고 밀집한 IDE 도크 탭). 액센트 바는 호출자가 그린다. }
        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('control.bg'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg, 0.35);
        end;

        if not AActive then
        begin
          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawLine(ARect.Right - 1, ARect.Top + AParams.Px(4),
            ARect.Right - 1, ARect.Bottom - AParams.Px(4), LBorder, 0.5, 1.0);
        end;
      end;
  end;
end;

{$ENDREGION}

end.
