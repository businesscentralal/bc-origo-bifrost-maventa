namespace Origo.Bifrost.Maventa;

/// <summary>
/// Reads billed transaction counts of a partner from the Maventa Billing API v2 (Test host only). Counts only: no prices, no
/// calculated invoices, no POST. The latest complete month is read first on every call; a month newer than that marker is
/// returned as provisional. Only companies with an eligible local link are returned by link id; all other rows are summed
/// into unlinkedCount without any identifier. All dates are UTC.
/// </summary>
codeunit 10075961 "Maventa Billing Mgt ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        TokenMgt: Codeunit "Maventa Token ori";
        Http: Codeunit "Maventa HTTP ori";
        ReportPathTok: Label '/api/billing/v2/reports/billing_company_transactions', Locked = true;
        AvailablePathTok: Label '/api/billing/v2/reports/billing_company_transactions/available', Locked = true;
        PeriodUnavailableTok: Label 'PeriodUnavailable', Locked = true;
        UnknownTypeTok: Label 'Unknown', Locked = true;
        InputErr: Label 'The request must contain partnerCode (1 to 20 characters), year (integer) and month (integer 1 to 12) and only the documented fields. Correct the request and try again.', Comment = 'is-IS=Beiðnin verður að innihalda partnerCode (1 til 20 stafi), year (heiltölu) og month (heiltölu 1 til 12) og aðeins skjalfesta reiti. Leiðréttu beiðnina og reyndu aftur.';
        FutureErr: Label 'The month %1 is in the future. Use the current month or an earlier month.', Comment = '%1 = month as YYYY-MM, is-IS=Mánuðurinn %1 er í framtíðinni. Notaðu yfirstandandi mánuð eða fyrri mánuð.';
        PeriodUnavailableErr: Label '%1: Maventa no longer keeps the billing report of %2. The oldest month that can be read is %3. Use that month or a newer one.', Comment = '%1 = fixed error code, %2 = requested month as YYYY-MM, %3 = oldest readable month as YYYY-MM, is-IS=%1: Maventa geymir ekki lengur reikningsskýrslu %2. Elsti mánuðurinn sem hægt er að lesa er %3. Notaðu þann mánuð eða nýrri.';
        NotConfiguredErr: Label 'The Maventa partner connection is missing, not enabled or incomplete. Complete Maventa Partner Setup and try again.', Comment = 'is-IS=Maventa-samstarfstengingin vantar, er ekki virk eða er ófullgerð. Ljúktu uppsetningu Maventa-samstarfsaðila og reyndu aftur.';
        MarkerErr: Label 'Maventa did not report a valid latest complete billing month. No result was returned. Read again later.', Comment = 'is-IS=Maventa skilaði ekki gildum síðasta fullgerðum reikningsmánuði. Engu var skilað. Lestu aftur síðar.';
        ReadErr: Label 'Maventa billing read %1 failed (HTTP %2, code %3). Check the partner connection and its billing scope, then read again later.', Comment = '%1 = fixed read path, %2 = status, %3 = sanitized code, is-IS=Lestur Maventa-reikninga %1 mistókst (HTTP %2, kóði %3). Athugaðu samstarfstenginguna og reikningsheimild hennar og lestu aftur síðar.';
        InvalidAnswerErr: Label 'Maventa billing read %1 returned an invalid answer. No partial result was returned. Read again later.', Comment = '%1 = fixed read path, is-IS=Lestur Maventa-reikninga %1 skilaði ógildu svari. Engu hlutasvari var skilað. Lestu aftur síðar.';

    /// <summary>Validates the complete request before any HTTP and refuses a future month.</summary>
    procedure ValidateRequest(Request: JsonObject; var PartnerCode: Code[20]; var Year: Integer; var Month: Integer)
    var
        Name: Text;
        Value: JsonToken;
        TextValue: Text;
    begin
        foreach Name in Request.Keys() do
            if not (Name in ['partnerCode', 'year', 'month']) then
                Error(InputErr);
        if not Request.Get('partnerCode', Value) then
            Error(InputErr);
        if not IsTextToken(Value) then
            Error(InputErr);
        TextValue := Value.AsValue().AsText();
        if (StrLen(TextValue) < 1) or (StrLen(TextValue) > 20) or (TextValue.Trim() <> TextValue) then
            Error(InputErr);
        PartnerCode := CopyStr(TextValue, 1, 20);
        TokenMgt.CheckConnectionCode(PartnerCode);
        Year := ReadInteger(Request, 'year', 4);
        Month := ReadInteger(Request, 'month', 2);
        if (Year < 1) or (Month < 1) or (Month > 12) then
            Error(InputErr);
        if MonthIndex(Year, Month) > CurrentIndex() then
            Error(FutureErr, MonthText(MonthIndex(Year, Month)));
    end;

    /// <summary>Reads one billing month. Returns the response object; Stale is true when the latest complete month is older than the previous calendar month.</summary>
    procedure ReadCounts(PartnerCode: Code[20]; Year: Integer; Month: Integer; var Stale: Boolean) Result: JsonObject
    var
        Environment: Enum "Maventa Environment ori";
        AccessToken: SecretText;
        Marker: Integer;
        Requested: Integer;
        Current: Integer;
        Oldest: Integer;
        Rows: JsonArray;
        Transactions: JsonArray;
        Unlinked: BigInteger;
        UnlinkedCount: Integer;
    begin
        Requested := MonthIndex(Year, Month);
        Current := CurrentIndex();
        if Requested > Current then
            Error(FutureErr, MonthText(Requested));
        LoadPartner(PartnerCode, Environment);
        AccessToken := TokenMgt.GetBillingToken(PartnerCode);
        Marker := ReadMarker(Environment, AccessToken, Current);
        Stale := Marker < Current - 1;
        Oldest := OldestReadable(Current);
        if Requested < Oldest then
            Error(PeriodUnavailableErr, PeriodUnavailableTok, MonthText(Requested), MonthText(Oldest));
        Rows := ReadRows(Environment, AccessToken, Year, Month);
        MapRows(Rows, PartnerCode, Environment, MonthText(Requested), Transactions, Unlinked);
        Result.Add('latestCompleteMonth', MonthText(Marker));
        Result.Add('provisional', Requested > Marker);
        Result.Add('transactions', Transactions);
        Evaluate(UnlinkedCount, Format(Unlinked, 0, 9));
        Result.Add('unlinkedCount', UnlinkedCount);
    end;

    /// <summary>The oldest month that can be read: the previous month, the first month of the current quarter and, up to the 15th of that month, the previous quarter.</summary>
    procedure OldestReadable(Current: Integer) Oldest: Integer
    var
        QuarterStart: Integer;
        Today: Date;
        Cutoff: Date;
    begin
        Today := UtcToday();
        QuarterStart := (Current div 12) * 12 + ((Current mod 12) div 3) * 3;
        Oldest := Current - 1;
        if QuarterStart < Oldest then
            Oldest := QuarterStart;
        Cutoff := DMY2Date(15, QuarterStart mod 12 + 1, QuarterStart div 12);
        if Today <= Cutoff then
            if QuarterStart - 3 < Oldest then
                Oldest := QuarterStart - 3;
    end;

    /// <summary>Text of a month index as YYYY-MM.</summary>
    procedure MonthText(Index: Integer): Text
    begin
        exit(Format(Index div 12, 0, '<Integer,4><Filler Character,0>') + '-' + Format(Index mod 12 + 1, 0, '<Integer,2><Filler Character,0>'));
    end;

    local procedure MonthIndex(Year: Integer; Month: Integer): Integer
    begin
        exit(Year * 12 + Month - 1);
    end;

    local procedure CurrentIndex(): Integer
    var
        UtcDay: Date;
    begin
        UtcDay := UtcToday();
        exit(MonthIndex(Date2DMY(UtcDay, 3), Date2DMY(UtcDay, 2)));
    end;

    /// <summary>The current UTC calendar date. All eligibility and staleness checks use it, never the session's time zone.</summary>
    procedure UtcToday(): Date
    begin
        exit(UtcDate(Now()));
    end;

    /// <summary>The UTC calendar date of a point in time. DT2Date would return the date in the user's time zone.</summary>
    procedure UtcDate(Value: DateTime): Date
    var
        UtcText: Text;
        Year: Integer;
        Month: Integer;
        Day: Integer;
    begin
        // Format standard 9 writes the point in time as XML/ISO 8601 in UTC: YYYY-MM-DDThh:mm:ss[.fff]Z.
        UtcText := Format(Value, 0, 9);
        Evaluate(Year, CopyStr(UtcText, 1, 4));
        Evaluate(Month, CopyStr(UtcText, 6, 2));
        Evaluate(Day, CopyStr(UtcText, 9, 2));
        exit(DMY2Date(Day, Month, Year));
    end;

    /// <summary>The current time. Server time, which is UTC in Business Central online. Subscribers may replace it in tests.</summary>
    local procedure Now() Value: DateTime
    begin
        Value := CurrentDateTime();
        OnReadBillingClock(Value);
    end;

    [InternalEvent(false)]
    local procedure OnReadBillingClock(var Value: DateTime)
    begin
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure LoadPartner(PartnerCode: Code[20]; var Environment: Enum "Maventa Environment ori")
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        PartnerSetup.ReadIsolation := IsolationLevel::ReadCommitted;
        if not PartnerSetup.Get(PartnerCode) then
            Error(NotConfiguredErr);
        if not PartnerSetup.Enabled or IsNullGuid(PartnerSetup."Partner Company Reference") or (PartnerSetup."User Secret Code" = '') or (PartnerSetup."Vendor Secret Code" = '') then
            Error(NotConfiguredErr);
        Environment := PartnerSetup.Environment;
    end;

    local procedure ReadMarker(Environment: Enum "Maventa Environment ori"; AccessToken: SecretText; Current: Integer) Marker: Integer
    var
        Answer: JsonObject;
        Value: JsonToken;
        Text: Text;
        Year: Integer;
        Month: Integer;
    begin
        Answer := ReadObject(Environment, AccessToken, AvailablePathTok);
        if not Answer.Get('latest_available_month', Value) then
            Error(MarkerErr);
        if not IsTextToken(Value) then
            Error(MarkerErr);
        Text := Value.AsValue().AsText();
        if (StrLen(Text) <> 7) or (Text[5] <> '-') then
            Error(MarkerErr);
        if (DelChr(CopyStr(Text, 1, 4), '=', '0123456789') <> '') or (DelChr(CopyStr(Text, 6, 2), '=', '0123456789') <> '') then
            Error(MarkerErr);
        Evaluate(Year, CopyStr(Text, 1, 4));
        Evaluate(Month, CopyStr(Text, 6, 2));
        if (Year < 1) or (Month < 1) or (Month > 12) then
            Error(MarkerErr);
        Marker := MonthIndex(Year, Month);
        if Marker > Current then
            Error(MarkerErr);
    end;

    local procedure ReadObject(Environment: Enum "Maventa Environment ori"; AccessToken: SecretText; Path: Text) Answer: JsonObject
    var
        Body: Text;
    begin
        Body := Fetch(Environment, AccessToken, Path);
        if not Answer.ReadFrom(Body) then
            Error(InvalidAnswerErr, Path);
    end;

    local procedure ReadRows(Environment: Enum "Maventa Environment ori"; AccessToken: SecretText; Year: Integer; Month: Integer) Rows: JsonArray
    var
        Body: Text;
    begin
        Body := Fetch(Environment, AccessToken, ReportPathTok + '?year=' + Format(Year, 0, 9) + '&month=' + Format(Month, 0, 9));
        if not Rows.ReadFrom(Body) then
            Error(InvalidAnswerErr, ReportPathTok);
    end;

    [TryFunction]
    local procedure TrySend(Environment: Enum "Maventa Environment ori"; AccessToken: SecretText; Path: Text; var Status: Integer; var Body: Text)
    begin
        Http.SendBilling(Environment, Path, AccessToken, Http.DefaultTimeout(), Status, Body);
    end;

    local procedure Fetch(Environment: Enum "Maventa Environment ori"; AccessToken: SecretText; Path: Text) Body: Text
    var
        Status: Integer;
        ShownPath: Text;
    begin
        ShownPath := CopyStr(Path, 1, StrPos(Path + '?', '?') - 1);
        if not TrySend(Environment, AccessToken, Path, Status, Body) then
            Error(ReadErr, ShownPath, Status, 'none');
        if Status <> 200 then
            Error(ReadErr, ShownPath, Status, TokenMgt.SanitizedCode(Body));
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    local procedure MapRows(Rows: JsonArray; PartnerCode: Code[20]; Environment: Enum "Maventa Environment ori"; Period: Text; var Transactions: JsonArray; var Unlinked: BigInteger)
    var
        CompanyLink: Record "Maventa Company Link ori";
        Token: JsonToken;
        Row: JsonObject;
        Item: JsonObject;
        Value: JsonToken;
        ProviderId: Guid;
        Count: Integer;
        TypeText: Text;
        Text: Text;
    begin
        Unlinked := 0;
        foreach Token in Rows do begin
            if not Token.IsObject() then
                Error(InvalidAnswerErr, ReportPathTok);
            Row := Token.AsObject();
            if not Row.Get('company_id', Value) then
                Error(InvalidAnswerErr, ReportPathTok);
            if not IsTextToken(Value) then
                Error(InvalidAnswerErr, ReportPathTok);
            Text := Value.AsValue().AsText();
            if (StrLen(Text) <> 36) or not Evaluate(ProviderId, Text) or IsNullGuid(ProviderId) then
                Error(InvalidAnswerErr, ReportPathTok);
            TypeText := ActionType(Row);
            Count := ActionCount(Row);
            CompanyLink.SetRange("Partner Code", PartnerCode);
            CompanyLink.SetRange(Environment, Environment);
            CompanyLink.SetRange("Provider Company Id", ProviderId);
            if CompanyLink.FindFirst() then begin
                Clear(Item);
                Item.Add('linkId', LowerCase(Format(CompanyLink."Link Id", 0, 4)));
                Item.Add('type', TypeText);
                Item.Add('count', Count);
                Item.Add('period', Period);
                Transactions.Add(Item);
            end else begin
                Unlinked += Count;
                if Unlinked > 2147483647 then
                    Error(InvalidAnswerErr, ReportPathTok);
            end;
        end;
    end;

    local procedure ActionType(Row: JsonObject): Text
    var
        Value: JsonToken;
        Text: Text;
    begin
        if not Row.Get('action_name', Value) then
            Error(InvalidAnswerErr, ReportPathTok);
        if not IsTextToken(Value) then
            Error(InvalidAnswerErr, ReportPathTok);
        Text := Value.AsValue().AsText();
        if Text.Trim() = '' then
            Error(InvalidAnswerErr, ReportPathTok);
        if IsPlainCode(Text) then
            exit(Text);
        exit(UnknownTypeTok);
    end;

    /// <summary>A plain code: 1 to 50 letters, digits, spaces, hyphens, underscores; not GUID-shaped; no run of 20 or more letters and digits.</summary>
    procedure IsPlainCode(Text: Text): Boolean
    var
        Index: Integer;
        RunLength: Integer;
        Char: Text[1];
        Compact: Text;
    begin
        if (StrLen(Text) < 1) or (StrLen(Text) > 50) then
            exit(false);
        for Index := 1 to StrLen(Text) do begin
            Char := CopyStr(Text, Index, 1);
            if IsAlphanumeric(Char) then begin
                RunLength += 1;
                if RunLength >= 20 then
                    exit(false);
            end else begin
                RunLength := 0;
                if not (Char in [' ', '-', '_']) then
                    exit(false);
            end;
        end;
        Compact := DelChr(Text, '=', '-');
        if (StrLen(Compact) = 32) and (DelChr(UpperCase(Compact), '=', '0123456789ABCDEF') = '') then
            if (StrLen(Text) = 32) or ((StrLen(Text) = 36) and (Text[9] = '-') and (Text[14] = '-') and (Text[19] = '-') and (Text[24] = '-')) then
                exit(false);
        exit(true);
    end;

    local procedure IsAlphanumeric(Char: Text[1]): Boolean
    begin
        exit(StrPos('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789', Char) > 0);
    end;

    local procedure ActionCount(Row: JsonObject) Count: Integer
    var
        Value: JsonToken;
        Text: Text;
    begin
        if not Row.Get('action_count', Value) then
            Error(InvalidAnswerErr, ReportPathTok);
        if not Value.IsValue() then
            Error(InvalidAnswerErr, ReportPathTok);
        Value.WriteTo(Text);
        if not IsDigits(Text, 10) then
            Error(InvalidAnswerErr, ReportPathTok);
        if not Evaluate(Count, Text, 9) then
            Error(InvalidAnswerErr, ReportPathTok);
    end;

    local procedure ReadInteger(Request: JsonObject; Name: Text; MaxDigits: Integer) Number: Integer
    var
        Value: JsonToken;
        Text: Text;
    begin
        if not Request.Get(Name, Value) then
            Error(InputErr);
        if not Value.IsValue() then
            Error(InputErr);
        Value.WriteTo(Text);
        if not IsDigits(Text, MaxDigits) or (Text[1] = '0') and (StrLen(Text) > 1) then
            Error(InputErr);
        if not Evaluate(Number, Text, 9) then
            Error(InputErr);
    end;

    local procedure IsDigits(Text: Text; MaxDigits: Integer): Boolean
    begin
        exit((StrLen(Text) >= 1) and (StrLen(Text) <= MaxDigits) and (DelChr(Text, '=', '0123456789') = ''));
    end;

    local procedure IsTextToken(Value: JsonToken): Boolean
    var
        Serialized: Text;
    begin
        if not Value.IsValue() then
            exit(false);
        Value.WriteTo(Serialized);
        exit(Serialized.StartsWith('"'));
    end;
}
