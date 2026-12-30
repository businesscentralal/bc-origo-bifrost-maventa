namespace Origo.Bifrost.Maventa;

using System.Utilities;

/// <summary>Extracts bounded refusal data. Raw provider bodies are never persisted or raised.</summary>
codeunit 10075971 "Maventa Refusal ori"
{
    Access = Internal;

    var
        Regex: Codeunit Regex;
        Parts: Codeunit "Maventa Contract Parts ori";
        AckRefusedTok: Label 'AckRefused', Locked = true;
        MissingLbl: Label 'Maventa gave no readable error (HTTP status %1).', Comment = '%1 = HTTP status, is-IS=Maventa skilaði engri læsilegri villu (HTTP-staða %1).';
        RecordedMissingLbl: Label 'No readable reason is recorded (HTTP status %1).', Comment = '%1 = HTTP status, is-IS=Engin læsileg ástæða er skráð (HTTP-staða %1).';
        MoreLeftOutLbl: Label '(more left out)', Comment = 'is-IS=(fleira var sleppt)';

    /// <summary>Reads only the top-level code, text and list of details texts; normalizes, redacts longest values first, then shortens.</summary>
    [NonDebuggable]
    internal procedure Reason(Body: Text; Status: Integer; Request: JsonObject; XmlValues: Text; RequireXml: Boolean): Text[250]
    var
        Answer: JsonObject;
        Values: List of [Text];
        Names: List of [Text];
        Details: List of [Text];
        Code: Text;
        MessageText: Text;
        ErrorText: Text;
        CleanCode: Text;
        Result: Text;
        XmlReadable: Boolean;
    begin
        if (Status < 400) or (Status > 499) then
            exit('');
        if not Answer.ReadFrom(Body) then
            exit('');
        Code := Property(Answer, 'code');
        ErrorText := Property(Answer, 'error');
        if not IsCode(Code) then
            Code := '';
        if (Code = '') and IsCode(ErrorText) then
            Code := ErrorText;
        MessageText := Property(Answer, 'message');
        if MessageText = '' then
            MessageText := Property(Answer, 'error_description');
        if (MessageText = '') and not IsCode(ErrorText) then
            MessageText := ErrorText;
        CollectJson(Request.AsToken(), '', Values, Names);
        XmlReadable := true;
        if RequireXml then
            XmlReadable := CollectXml(XmlValues, Values, Names);
        if not XmlReadable then
            MessageText := '';
        CleanCode := Clean(Code, Values, Names);
        if CleanCode <> Code then
            Code := '';
        MessageText := CleanText(MessageText, Values, Names);
        Result := Code;
        if (Result <> '') and (MessageText <> '') then
            Result += ': ';
        Result += MessageText;
        if XmlReadable then
            ReadDetails(Answer, Values, Names, Details);
        exit(AddDetails(Result, Details));
    end;

    /// <summary>Renders missing data in the viewer's language; legacy rows need no migration.</summary>
    internal procedure Display(ReasonText: Text; Status: Integer; Fresh: Boolean): Text
    begin
        if (Status < 400) or (Status > 499) then
            exit('');
        if ReasonText <> '' then
            exit(ReasonText);
        if Fresh then
            exit(StrSubstNo(MissingLbl, Status));
        exit(StrSubstNo(RecordedMissingLbl, Status));
    end;

    /// <summary>True when Maventa refused the last HANDLED acknowledgment of this exchange.</summary>
    internal procedure IsAcknowledgmentRefused(Entry: Record "Maventa Exchange Entry ori"): Boolean
    begin
        exit(Entry."Error Code" = AckRefusedTok);
    end;

    /// <summary>Renders why Maventa refused the HANDLED acknowledgment, in the viewer's language; blank for every other exchange.</summary>
    internal procedure AcknowledgmentReason(Entry: Record "Maventa Exchange Entry ori"): Text
    begin
        if not IsAcknowledgmentRefused(Entry) then
            exit('');
        exit(Display(Entry."Refusal Reason", Entry."Last HTTP Status", false));
    end;

    /// <summary>Reads the usable texts of a details list, each cleaned on its own; any other shape or entry is ignored.</summary>
    [NonDebuggable]
    local procedure ReadDetails(Answer: JsonObject; Values: List of [Text]; Names: List of [Text]; var Details: List of [Text])
    var
        DetailsToken: JsonToken;
        Entry: JsonToken;
        DetailText: Text;
    begin
        if not Answer.Get('details', DetailsToken) then
            exit;
        if not DetailsToken.IsArray() then
            exit;
        foreach Entry in DetailsToken.AsArray() do
            if Entry.IsValue() then
                if Parts.IsTextToken(Entry) then begin
                    DetailText := CleanText(Entry.AsValue().AsText(), Values, Names);
                    if DetailText <> '' then
                        Details.Add(DetailText);
                end;
    end;

    /// <summary>Appends cleaned details in order. When not all fit, whole texts are kept from the start (only the first may be cut) and a marker follows.</summary>
    local procedure AddDetails(Base: Text; Details: List of [Text]): Text[250]
    var
        DetailText: Text;
        Separator: Text;
        Complete: Text;
        Kept: Text;
        Marker: Text;
        Limit: Integer;
        Room: Integer;
    begin
        if Details.Count() = 0 then
            exit(CopyStr(Base, 1, 250));
        Marker := ' ' + MoreLeftOutLbl;
        Limit := 250 - StrLen(Marker);
        Complete := Base;
        Kept := Base;
        foreach DetailText in Details do begin
            if Complete <> '' then
                Separator := '; ';
            Complete += Separator + DetailText;
            // Complete only grows, so the first text that does not fit also ends the kept run.
            if StrLen(Complete) <= Limit then
                Kept := Complete;
        end;
        if StrLen(Complete) <= 250 then
            exit(CopyStr(Complete, 1, 250));
        if Kept = Base then begin
            Separator := '';
            if Base <> '' then
                Separator := '; ';
            Room := Limit - StrLen(Base) - StrLen(Separator);
            if Room > 0 then
                Kept := Base + Separator + CopyStr(Details.Get(1), 1, Room)
            else
                Kept := CopyStr(Base, 1, Limit);
        end;
        exit(CopyStr(Kept + Marker, 1, 250));
    end;

    /// <summary>Removes sent values and key patterns from one provider text; blank when nothing readable is left.</summary>
    [NonDebuggable]
    local procedure CleanText(Value: Text; Values: List of [Text]; Names: List of [Text]): Text
    begin
        Value := Clean(Value, Values, Names);
        // Pattern redaction is separate from literal request-value redaction, and cannot unwrap SecretText.
        Value := Regex.Replace(Value, '[^\s<>"'']+@[^\s<>"'']+', '***');
        Value := Regex.Replace(Value, '(?i)[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}', '***');
        Value := Regex.Replace(Value, '[A-Za-z0-9_+/=-]{8,}\.[A-Za-z0-9_+/=-]{8,}\.[A-Za-z0-9_+/=-]{8,}', '***');
        Value := Regex.Replace(Value, '(?:\d[ -]*){4,}', '***');
        // A token shaped like a request field name (recipient_post_code, recipient_address1) stays readable; it says what to fix.
        Value := Regex.Replace(Value, '(?<![A-Za-z0-9_+/=-])(?!(?:[a-z]{1,20}_)+[a-z]{1,20}[0-9]?(?![A-Za-z0-9_+/=-]))(?=[A-Za-z0-9_+/=-]*[0-9_+/=-])[A-Za-z0-9_+/=-]{16,}', '***');
        Value := Regex.Replace(Value, '[A-Za-z]{24,}', '***');
        if not Regex.IsMatch(Value, '[\p{L}\p{N}]') then
            exit('');
        exit(Value);
    end;

    local procedure Property(Answer: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Answer.Get(Name, Token) then
            if Token.IsValue() then
                if not Token.AsValue().IsNull() then
                    if not Token.AsValue().IsUndefined() then
                        if Parts.IsTextToken(Token) then
                            exit(Token.AsValue().AsText());
        exit('');
    end;

    local procedure IsCode(Value: Text): Boolean
    begin
        exit((Value <> '') and (StrLen(Value) <= 50) and Regex.IsMatch(Value, '^[A-Za-z_]+$') and not Regex.IsMatch(Value, '[A-Za-z]{21,}'));
    end;

    local procedure CollectJson(Token: JsonToken; PropertyName: Text; var Values: List of [Text]; var Names: List of [Text])
    var
        Child: JsonToken;
        OptionsJson: JsonObject;
        FieldName: Text;
    begin
        if Token.IsObject() then begin
            foreach FieldName in Token.AsObject().Keys() do begin
                Token.AsObject().Get(FieldName, Child);
                CollectJson(Child, FieldName, Values, Names);
            end;
            exit;
        end;
        if Token.IsArray() then begin
            foreach Child in Token.AsArray() do
                CollectJson(Child, PropertyName, Values, Names);
            exit;
        end;
        if PropertyName in ['locale', 'country', 'route', 'format', 'disabledRoutes', 'environment'] then
            exit;
        if Token.AsValue().IsNull() or Token.AsValue().IsUndefined() then
            exit;
        AddValue(Token.AsValue().AsText(), Values, Names);
        if PropertyName = 'options' then
            if OptionsJson.ReadFrom(Token.AsValue().AsText()) then
                CollectJson(OptionsJson.AsToken(), '', Values, Names);
        if PropertyName in ['name', 'firstName', 'lastName', 'first_name', 'last_name'] then
            AddName(Token.AsValue().AsText(), Values, Names);
    end;

    local procedure CollectXml(Value: Text; var Values: List of [Text]; var Names: List of [Text]): Boolean
    var
        Document: XmlDocument;
        Nodes: XmlNodeList;
        Node: XmlNode;
        NodeValue: Text;
    begin
        if not XmlDocument.ReadFrom(Value, Document) then
            exit(false);
        if Document.SelectNodes('//@* | //*[not(*)]', Nodes) then
            foreach Node in Nodes do begin
                if Node.IsXmlAttribute() then
                    NodeValue := Node.AsXmlAttribute().Value()
                else
                    NodeValue := Node.AsXmlElement().InnerText();
                AddValue(NodeValue, Values, Names);
                if Node.IsXmlElement() then
                    if LowerCase(Node.AsXmlElement().LocalName()).Contains('name') then
                        AddName(NodeValue, Values, Names);
            end;
        exit(true);
    end;

    local procedure AddName(Value: Text; var Values: List of [Text]; var Names: List of [Text])
    var
        Words: List of [Text];
        Word: Text;
    begin
        Regex.Split(Value, '[^\p{L}\p{N}]+', Words);
        foreach Word in Words do
            AddValue(Word, Values, Names);
    end;

    local procedure AddValue(Value: Text; var Values: List of [Text]; var Names: List of [Text])
    var
        Index: Integer;
    begin
        Value := Regex.Replace(Value, '[\r\n]+', ' ');
        // A value of 1-2 characters goes to the whole-word list: as a plain substring it would blank parts of other words.
        if StrLen(Value) < 3 then begin
            Value := Value.Trim();
            if Regex.IsMatch(Value, '[\p{L}\p{N}]') and not Names.Contains(Value) then
                Names.Add(Value);
            exit;
        end;
        if Values.Contains(Value) then
            exit;
        Index := 1;
        while Index <= Values.Count() do begin
            if StrLen(Values.Get(Index)) < StrLen(Value) then begin
                Values.Insert(Index, Value);
                exit;
            end;
            Index += 1;
        end;
        Values.Add(Value);
    end;

    local procedure Clean(Value: Text; Values: List of [Text]; Names: List of [Text]): Text
    var
        SentValue: Text;
        Pattern: Text;
    begin
        Value := Regex.Replace(Value, '[\r\n]+', ' ');
        foreach SentValue in Values do begin
            Pattern := Regex.Escape(SentValue);
            if Regex.IsMatch(SentValue, '^[0-9 -]+$') then
                Pattern := Regex.Replace(DelChr(SentValue, '=', ' -'), '(\d)', '$1[ -]*');
            Value := Regex.Replace(Value, '(?i)' + Pattern, '***');
        end;
        foreach SentValue in Names do
            Value := Regex.Replace(Value, '(?<![\p{L}\p{N}])' + Regex.Escape(SentValue) + '(?![\p{L}\p{N}])', '***');
        exit(Value);
    end;
}
