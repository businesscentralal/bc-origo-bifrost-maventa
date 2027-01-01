namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Company webhook validation, safe provider projection and person-approved writes.</summary>
codeunit 10075972 "Maventa Webhook Mgt ori"
{
    Access = Internal;

    trigger OnRun()
    begin
        // Codeunit.Run provides an isolated error boundary. Token cache writes cannot run in a TryFunction.
        ReaderToken := GetAccessToken(ReaderSetup.Code, true);
        Commit();
        ReaderMatch := FindSubscription(ReadRaw(ReaderSetup, ReaderToken), ReaderOperation, ReaderAddress, ReaderEvents, ReaderWebhookId);
    end;

    var
        ReaderSetup: Record "Maventa Setup ori";
        Parts: Codeunit "Maventa Contract Parts ori";
        TokenMgt: Codeunit "Maventa Token ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Http: Codeunit "Maventa HTTP ori";
        UriHelper: Codeunit Uri;
        ReaderToken: SecretText;
        ReaderOperation: Integer;
        ReaderAddress: Text;
        ReaderEvents: JsonArray;
        ReaderWebhookId: Text;
        ReaderMatch: Text;
        InputErr: Label 'The webhook request contains an invalid or unknown field. Use the documented fields and a connectionCode of 1 to 20 characters.', Comment = 'is-IS=Beiðnin um vefkrók inniheldur ógildan eða óþekktan reit. Notaðu skjalfesta reiti og connectionCode sem er 1 til 20 stafir.';
        AddressErr: Label 'Use a nonempty HTTPS webhook address without a user name, password, fragment or whitespace. The address is never stored.', Comment = 'is-IS=Notaðu HTTPS-slóð fyrir vefkrók án notandanafns, lykilorðs, brots eða bilstafa. Slóðin er aldrei vistuð.';
        EventsErr: Label 'Use an array of uppercase event names separated by dots. A wildcard must occupy a whole part. Missing or empty events default to DOCUMENTS.*.RECEIVED.', Comment = 'is-IS=Notaðu fylki atburðaheita með hástöfum og punktum á milli hluta. Algildistákn verður að vera heill hluti. Ef events vantar eða er tómt er DOCUMENTS.*.RECEIVED notað.';
        IdErr: Label 'webhookId and approvalId must be nonempty UUIDs when supplied. Use a webhookId from Maventa.Webhooks.List and an approvalId from the approval preparation.', Comment = 'is-IS=webhookId og approvalId verða að vera gild UUID ef þau eru gefin. Notaðu webhookId úr Maventa.Webhooks.List og approvalId úr undirbúningi samþykktar.';
        AnswerErr: Label 'Maventa returned an invalid webhook list or subscription. No write was sent after an unreadable list. Try reading the list again.', Comment = 'is-IS=Maventa skilaði ógildum lista eða ógildri áskrift fyrir vefkrók. Engin skrif voru send eftir ólæsilegan lista. Reyndu að lesa listann aftur.';
        RefusedErr: Label 'Maventa refused the webhook operation (HTTP %1, code %2). %3 Check the company ID and API key. The user who owns the API key needs the right to read and change company settings at Maventa (company:read and company:write).', Comment = '%1 = HTTP status, %2 = safe provider code, %3 = safe provider text, is-IS=Maventa hafnaði aðgerð fyrir vefkrók (HTTP %1, kóði %2). %3 Athugaðu fyrirtækisauðkenni og API-lykil. Notandinn sem á API-lykilinn þarf heimild til að lesa og breyta fyrirtækisstillingum hjá Maventa (company:read og company:write).';
        ProviderErr: Label 'The Maventa webhook operation failed (HTTP %1, code %2). %3 Check the public HTTPS address and connection, then read the list before preparing another write.', Comment = '%1 = HTTP status, %2 = safe provider code, %3 = safe provider text, is-IS=Aðgerð Maventa fyrir vefkrók mistókst (HTTP %1, kóði %2). %3 Athugaðu opinbera HTTPS-slóð og tengingu og lestu síðan listann áður en þú undirbýrð önnur skrif.';
        MissingErr: Label 'The webhook subscription does not exist in this company. Read Maventa.Webhooks.List for current IDs.', Comment = 'is-IS=Áskrift vefkróks er ekki til í þessu fyrirtæki. Lestu Maventa.Webhooks.List fyrir núverandi auðkenni.';
        ApprovalSummaryLbl: Label 'Review the webhook host, events and address digest, or the subscription ID, then approve this company webhook change.', Comment = 'is-IS=Yfirfarðu hýsil vefkróks, atburði og hakkgildi slóðar eða auðkenni áskriftar og samþykktu síðan breytinguna fyrir þetta fyrirtæki.';
        CreatedNoIdErr: Label 'Maventa created the subscription but returned no usable ID. Read Maventa.Webhooks.List to find its ID. This approval sends no further write.', Comment = 'is-IS=Maventa stofnaði áskriftina en skilaði engu nothæfu auðkenni. Lestu Maventa.Webhooks.List til að finna auðkennið. Þessi samþykkt sendir ekki önnur skrif.';
        FailedReplayErr: Label 'The approved webhook attempt failed or was refused. No further write can use this approval. Correct the cause and prepare a new approval if needed.', Comment = 'is-IS=Samþykkt tilraun fyrir vefkrók mistókst eða henni var hafnað. Ekki er hægt að nota þessa samþykkt fyrir frekari skrif. Leiðréttu orsökina og undirbúðu nýja samþykkt ef þörf er á.';
        UncertainErr: Label 'The approved webhook write is already claimed or its outcome is uncertain. Read Maventa.Webhooks.List and reconcile before preparing another approval. This approval sends no further write.', Comment = 'is-IS=Samþykkt skrif fyrir vefkrók eru þegar tekin til vinnslu eða niðurstaðan er óviss. Lestu Maventa.Webhooks.List og samræmdu áður en þú undirbýrð aðra samþykkt. Þessi samþykkt sendir ekki önnur skrif.';

    /// <summary>Validates every field before acquiring a token; the address remains in memory only.</summary>
    [NonDebuggable]
    procedure Execute(var Argument: Record "Message Argument ori"; Operation: Integer; Request: JsonObject)
    var
        Setup: Record "Maventa Setup ori";
        Canonical: JsonObject;
        Result: JsonObject;
        Response: JsonObject;
        Events: JsonArray;
        ConnectionCode: Code[20];
        Address: Text;
        Host: Text;
        WebhookId: Text;
        ApprovalId: Guid;
    begin
        ValidateRequest(Request, Operation, ConnectionCode, Address, Host, Events, WebhookId, ApprovalId);
        Parts.RequireConfigured(ConnectionCode, Setup);
        if Operation = 2 then
            Result.Add('webhooks', ReadList(Setup))
        else begin
            Canonical.Add('connectionCode', ConnectionCode);
            if Operation = 1 then begin
                Canonical.Add('host', Host);
                Canonical.Add('events', Events);
                Canonical.Add('addressSha256', ApprovalMgt.PayloadHash(Address));
            end else
                Canonical.Add('webhookId', WebhookId);
            Result := Write(Argument.ID, Setup, Operation, Canonical, Address, Events, WebhookId, ApprovalId);
        end;
        Response.Add('status', 'Success');
        Response.Add('result', Result);
        Argument.SetResponseJson(Response);
    end;

    [NonDebuggable]
    local procedure ValidateRequest(Request: JsonObject; Operation: Integer; var ConnectionCode: Code[20]; var Address: Text; var Host: Text; var Events: JsonArray; var WebhookId: Text; var ApprovalId: Guid)
    var
        Name: Text;
        Value: JsonToken;
        Connection: Text;
    begin
        foreach Name in Request.Keys() do
            if (Name <> 'connectionCode') and not ((Operation = 1) and (Name in ['address', 'events', 'approvalId'])) and not ((Operation = 3) and (Name in ['webhookId', 'approvalId'])) then
                Error(InputErr);
        Connection := RequiredText(Request, 'connectionCode');
        if ((Connection.Trim() = '') or (Connection.Trim() <> Connection)) or (StrLen(Connection) > 20) then
            Error(InputErr);
        ConnectionCode := CopyStr(Connection, 1, 20);
        TokenMgt.CheckConnectionCode(ConnectionCode);
        if Request.Get('approvalId', Value) then
            if not Evaluate(ApprovalId, RequiredText(Request, 'approvalId')) or IsNullGuid(ApprovalId) then
                Error(IdErr);
        if Operation = 1 then begin
            Address := RequiredText(Request, 'address');
            if not TryHost(Address, Host) then begin
                ClearLastError();
                Error(AddressErr);
            end;
            if (LowerCase(CopyStr(Address, 1, 8)) <> 'https://') or HasUserInfo(Address) or (StrPos(Address, '#') > 0) or (StrPos(Address, '\') > 0) or ContainsWhitespace(Address) then
                Error(AddressErr);
            if Request.Get('events', Value) then
                if not IsNullToken(Value) then begin
                    if not Value.IsArray() then
                        Error(EventsErr);
                    Events := NormalizeEvents(Value.AsArray());
                end;
            if Events.Count() = 0 then
                Events.Add('DOCUMENTS.*.RECEIVED');
        end;
        if Operation = 3 then
            WebhookId := NormalizeId(RequiredText(Request, 'webhookId'));
    end;

    local procedure RequiredText(Source: JsonObject; Name: Text): Text
    var
        Value: JsonToken;
    begin
        if not Source.Get(Name, Value) then
            Error(InputErr);
        if not Parts.IsTextToken(Value) then
            Error(InputErr);
        exit(Value.AsValue().AsText());
    end;

    local procedure NormalizeId(Value: Text): Text
    var
        Id: Guid;
    begin
        if not Evaluate(Id, Value) or IsNullGuid(Id) then
            Error(IdErr);
        exit(LowerCase(Format(Id, 0, 4)));
    end;

    local procedure HasUserInfo(Address: Text): Boolean
    var
        Authority: Text;
    begin
        Authority := CopyStr(Address, 9).Split('/').Get(1).Split('?').Get(1).Split('#').Get(1);
        exit(Authority.Contains('@'));
    end;

    local procedure ContainsWhitespace(Value: Text): Boolean
    var
        Index: Integer;
    begin
        for Index := 1 to StrLen(Value) do
            if Value[Index] <= 32 then
                exit(true);
        exit(false);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryHost(Address: Text; var Host: Text)
    begin
        UriHelper.Init(Address);
        Host := LowerCase(UriHelper.GetHost());
        if Host = '' then
            Error(AddressErr);
    end;

    local procedure NormalizeEvents(Input: JsonArray) Output: JsonArray
    var
        Values: List of [Text];
        Segments: List of [Text];
        Value: JsonToken;
        EventName: Text;
        Segment: Text;
        Index: Integer;
        InsertAt: Integer;
    begin
        foreach Value in Input do begin
            if not Parts.IsTextToken(Value) then
                Error(EventsErr);
            EventName := Value.AsValue().AsText();
            if (EventName = '') or (UpperCase(EventName) <> EventName) then
                Error(EventsErr);
            Segments := EventName.Split('.');
            foreach Segment in Segments do begin
                if Segment = '' then
                    Error(EventsErr);
                if Segment <> '*' then
                    for Index := 1 to StrLen(Segment) do
                        if StrPos('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_', CopyStr(Segment, Index, 1)) = 0 then
                            Error(EventsErr);
            end;
            if not Values.Contains(EventName) then begin
                InsertAt := 1;
                while InsertAt <= Values.Count() do begin
                    if Values.Get(InsertAt) > EventName then
                        break;
                    InsertAt += 1;
                end;
                if InsertAt > Values.Count() then
                    Values.Add(EventName)
                else
                    Values.Insert(InsertAt, EventName);
            end;
        end;
        foreach EventName in Values do
            Output.Add(EventName);
    end;

    [NonDebuggable]
    local procedure ReadRaw(Setup: Record "Maventa Setup ori"; AccessToken: SecretText) Rows: JsonArray
    var
        Body: Text;
        Status: Integer;
        EmptyBody: SecretText;
    begin
        Http.SendWebhook(Setup.Environment, 'GET', '/v1/company/notifications', EmptyBody, false, AccessToken, Setup."Timeout Milliseconds", '', Status, Body);
        if Status <> 200 then
            Fail(Status, Body, '');
        if not Rows.ReadFrom(Body) then
            Error(AnswerErr);
    end;

    [NonDebuggable]
    local procedure ReadList(Setup: Record "Maventa Setup ori") SafeRows: JsonArray
    var
        Rows: JsonArray;
        Row: JsonToken;
        Entry: JsonObject;
        SafeRow: JsonObject;
        Host: Text;
        AccessToken: SecretText;
    begin
        AccessToken := GetAccessToken(Setup.Code, false);
        Rows := ReadRaw(Setup, AccessToken);
        foreach Row in Rows do begin
            if not Row.IsObject() then
                Error(AnswerErr);
            Entry := Row.AsObject();
            if Parts.TextProperty(Entry, 'destination_type') = 'WEBHOOK' then begin
                if not TryHost(Parts.TextProperty(Entry, 'destination'), Host) then begin
                    ClearLastError();
                    Error(AnswerErr);
                end;
                Clear(SafeRow);
                SafeRow.Add('id', NormalizeId(Parts.TextProperty(Entry, 'id')));
                SafeRow.Add('host', Host);
                SafeRow.Add('events', RowEvents(Entry));
                SafeRows.Add(SafeRow);
            end;
        end;
    end;

    local procedure RowEvents(Row: JsonObject): JsonArray
    var
        Value: JsonToken;
    begin
        if not Row.Get('events', Value) then
            Error(AnswerErr);
        if not Value.IsArray() then
            Error(AnswerErr);
        exit(Value.AsArray());
    end;

    local procedure IsNullToken(Value: JsonToken): Boolean
    begin
        if Value.IsValue() then
            exit(Value.AsValue().IsNull());
        exit(false);
    end;

    /// <summary>Sets the in-memory context of an isolated pre-write read; no address is persisted.</summary>
    [NonDebuggable]
    internal procedure SetReadContext(Setup: Record "Maventa Setup ori"; Operation: Integer; Address: Text; Events: JsonArray; WebhookId: Text)
    begin
        ReaderSetup := Setup;
        ReaderOperation := Operation;
        ReaderAddress := Address;
        ReaderEvents := Events;
        ReaderWebhookId := WebhookId;
    end;

    /// <summary>Returns the token and matching ID from the isolated read, in memory only.</summary>
    [NonDebuggable]
    internal procedure ReadResult(var AccessToken: SecretText): Text
    begin
        AccessToken := ReaderToken;
        exit(ReaderMatch);
    end;

    [NonDebuggable]
    local procedure FindSubscription(Rows: JsonArray; Operation: Integer; Address: Text; Events: JsonArray; WebhookId: Text): Text
    var
        Value: JsonToken;
        Row: JsonObject;
        ExistingId: Text;
    begin
        foreach Value in Rows do begin
            if not Value.IsObject() then
                Error(AnswerErr);
            Row := Value.AsObject();
            if Parts.TextProperty(Row, 'destination_type') = 'WEBHOOK' then begin
                ExistingId := NormalizeId(Parts.TextProperty(Row, 'id'));
                if Operation = 1 then begin
                    if SameAddress(Parts.TextProperty(Row, 'destination'), Address) and SameEvents(RowEvents(Row), Events) then
                        exit(ExistingId);
                end else
                    if ExistingId = WebhookId then
                        exit(ExistingId);
            end;
        end;
        exit('');
    end;

    local procedure SameEvents(Left: JsonArray; Right: JsonArray): Boolean
    var
        Value: JsonToken;
        Name: Text;
        LeftSet: List of [Text];
        RightSet: List of [Text];
    begin
        foreach Value in Left do begin
            if not Parts.IsTextToken(Value) then
                Error(AnswerErr);
            Name := Value.AsValue().AsText();
            if not LeftSet.Contains(Name) then
                LeftSet.Add(Name);
        end;
        foreach Value in Right do begin
            Name := Value.AsValue().AsText();
            if not RightSet.Contains(Name) then
                RightSet.Add(Name);
            if not LeftSet.Contains(Name) then
                exit(false);
        end;
        exit(LeftSet.Count() = RightSet.Count());
    end;

    [NonDebuggable]
    local procedure SameAddress(Left: Text; Right: Text): Boolean
    begin
        // Both are HTTPS. Preserve every byte after the authority, including path/query case and escaping.
        exit(AddressForComparison(Left) = AddressForComparison(Right));
    end;

    local procedure AddressForComparison(Address: Text): Text
    var
        Index: Integer;
    begin
        for Index := 9 to StrLen(Address) do
            if CopyStr(Address, Index, 1) in ['/', '?', '#'] then
                exit(LowerCase(CopyStr(Address, 1, Index - 1)) + CopyStr(Address, Index));
        exit(LowerCase(Address));
    end;

    [NonDebuggable]
    local procedure Write(RequestId: Guid; Setup: Record "Maventa Setup ori"; Operation: Integer; Canonical: JsonObject; Address: Text; Events: JsonArray; WebhookId: Text; ApprovalId: Guid) Result: JsonObject
    var
        Approval: Record "Maventa Approval ori";
        Reader: Codeunit "Maventa Webhook Mgt ori";
        Payload: JsonObject;
        Answer: JsonObject;
        CanonicalText: Text;
        Body: Text;
        PublicBody: Text;
        OperationName: Text[100];
        Method: Text;
        Path: Text;
        ExistingId: Text;
        FailureText: Text;
        Status: Integer;
        SendWrite: Boolean;
        AccessToken: SecretText;
        SecretBody: SecretText;
        Value: JsonToken;
        CreatedId: Guid;
    begin
        if Operation = 1 then
            OperationName := 'Maventa.Webhook.Register'
        else
            OperationName := 'Maventa.Webhook.Delete';
        Canonical.WriteTo(CanonicalText);
        if not IsNullGuid(ApprovalId) then begin
            SendWrite := ApprovalMgt.ConsumeOperationByApprovalId(false, OperationName, ApprovalId, Setup.Code, CanonicalText, Setup."Timeout Milliseconds", Approval);
            if not SendWrite then begin
                if Approval.State = Approval.State::Completed then begin
                    Result.Add('completed', true);
                    Result.Add('alreadyProcessed', true);
                    exit;
                end;
                if Approval.State = Approval.State::Failed then
                    Error(FailedReplayErr);
                if Approval.State <> Approval.State::Unknown then
                    Error(UncertainErr);
            end;
        end;
        Reader.SetReadContext(Setup, Operation, Address, Events, WebhookId);
        Commit();
        if not Reader.Run() then begin
            // Only our token/adapter/validation errors cross this boundary; provider prose is handled by Fail.
            FailureText := GetLastErrorText();
            ClearLastError();
            if SendWrite then
                ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Failed, 0, Approval);
            Error('%1', FailureText);
        end;
        ExistingId := Reader.ReadResult(AccessToken);
        if not IsNullGuid(ApprovalId) and not SendWrite then begin
            Result.Add('reconciled', true);
            Result.Add('writeOutcomeUnknown', true);
            Result.Add('subscriptionExists', ExistingId <> '');
            if ExistingId <> '' then
                Result.Add('webhookId', ExistingId);
            exit;
        end;
        if (Operation = 1) and (ExistingId <> '') then begin
            Result.Add('alreadyRegistered', true);
            Result.Add('webhookId', ExistingId);
            if SendWrite then
                ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Completed, 200, Approval);
            exit;
        end;
        if (Operation = 3) and (ExistingId = '') then begin
            if SendWrite then
                ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Failed, 404, Approval);
            Error(MissingErr);
        end;
        if IsNullGuid(ApprovalId) then begin
            ApprovalId := ApprovalMgt.CreatePending(false, Setup.Code, OperationName, RequestId, ApprovalSummaryLbl, CanonicalText);
            Approval.SetRange("Approval Id", ApprovalId);
            Result.Add('approvalRequired', true);
            Result.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Result.Add('pageReference', GetUrl(ClientType::Web, CompanyName(), ObjectType::Page, Page::"Maventa Approvals ori", Approval, true));
            Result.Add('nextStep', ApprovalSummaryLbl);
            exit;
        end;
        if not ApprovalMgt.ConnectionMatches(Approval) or (Approval."Credential Revision" <> TokenMgt.GetCredentialRevision(false, Setup.Code)) then begin
            ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Failed, 0, Approval);
            Error(UncertainErr);
        end;
        Path := '/v1/company/notifications';
        if Operation = 1 then begin
            Method := 'POST';
            Payload.Add('destination_type', 'WEBHOOK');
            Payload.Add('destination', Address);
            Payload.Add('events', Events);
            OnInspectWebhookBody(Payload);
            Payload.WriteTo(Body);
            SecretBody := Body;
            Clear(Body);
            Payload.Replace('destination', '[redacted]');
            Payload.WriteTo(PublicBody);
        end else begin
            Method := 'DELETE';
            Path += '/' + WebhookId;
        end;
        if not TrySend(Setup, Method, Path, SecretBody, Operation = 1, AccessToken, PublicBody, Status, Body) then begin
            FailureText := GetLastErrorText();
            ClearLastError();
            if Http.WebhookRequestMayHaveLeft() then
                ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Unknown, Status, Approval)
            else
                ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Failed, Status, Approval);
            Error('%1', FailureText);
        end;
        if ((Operation = 1) and (Status = 201)) or ((Operation = 3) and (Status in [200, 204])) then begin
            ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Completed, Status, Approval);
            if Operation = 1 then begin
                if not Answer.ReadFrom(Body) then
                    Error(CreatedNoIdErr);
                if not Answer.Get('id', Value) then
                    Error(CreatedNoIdErr);
                if not Parts.IsTextToken(Value) then
                    Error(CreatedNoIdErr);
                if not Evaluate(CreatedId, Value.AsValue().AsText()) or IsNullGuid(CreatedId) then
                    Error(CreatedNoIdErr);
                Result.Add('webhookId', LowerCase(Format(CreatedId, 0, 4)));
                Result.Add('alreadyRegistered', false);
            end else
                Result.Add('deleted', true);
            exit;
        end;
        if not (Status in [400, 401, 403, 404, 409, 422]) then begin
            ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Unknown, Status, Approval);
            Error(UncertainErr);
        end;
        ApprovalMgt.RecordOperationOutcome(false, OperationName, ApprovalId, Approval.State::Failed, Status, Approval);
        if (Operation = 3) and (Status = 404) then
            Error(MissingErr);
        Fail(Status, Body, Address);
    end;

    [NonDebuggable]
    local procedure GetAccessToken(ConnectionCode: Code[20]; WriteAccess: Boolean): SecretText
    begin
        // Token acquisition stores secrets and cache metadata, so it must never run inside a TryFunction.
        if WriteAccess then
            exit(TokenMgt.GetToken(false, ConnectionCode, 'company:read company:write'));
        exit(TokenMgt.GetCustomerScopeToken(ConnectionCode, 'company:read'));
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TrySend(Setup: Record "Maventa Setup ori"; Method: Text; Path: Text; Body: SecretText; HasBody: Boolean; AccessToken: SecretText; PublicBody: Text; var Status: Integer; var ResponseBody: Text)
    begin
        Http.SendWebhook(Setup.Environment, Method, Path, Body, HasBody, AccessToken, Setup."Timeout Milliseconds", PublicBody, Status, ResponseBody);
    end;

    [NonDebuggable]
    local procedure Fail(Status: Integer; Body: Text; Address: Text)
    var
        Refusal: Codeunit "Maventa Refusal ori";
        Answer: JsonObject;
        Request: JsonObject;
        ProviderCode: Text;
        ProviderText: Text;
    begin
        if Answer.ReadFrom(Body) then begin
            ProviderCode := Parts.TextProperty(Answer, 'code');
            if ProviderCode = '' then
                ProviderCode := Parts.TextProperty(Answer, 'error');
            if (StrLen(ProviderCode) > 100) or (DelChr(ProviderCode, '=', 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') <> '') then
                ProviderCode := '';
            if (Address <> '') and ContainsAddressPart(ProviderCode, Address) then
                ProviderCode := '';
            // Inspect decoded strings before Refusal masks or truncates any part of an address key.
            if (Address <> '') and not ContainsAddressPart(Body, Address) and not ContainsDecodedAddressPart(Answer.AsToken(), Address) then
                ProviderText := Refusal.Reason(Body, Status, Request, '', false);
        end;
        if Status in [401, 403] then
            Error(RefusedErr, Status, ProviderCode, ProviderText);
        Error(ProviderErr, Status, ProviderCode, ProviderText);
    end;

    [NonDebuggable]
    local procedure ContainsDecodedAddressPart(Token: JsonToken; Address: Text): Boolean
    var
        Child: JsonToken;
        PropertyName: Text;
    begin
        if Token.IsObject() then begin
            foreach PropertyName in Token.AsObject().Keys() do begin
                Token.AsObject().Get(PropertyName, Child);
                if ContainsDecodedAddressPart(Child, Address) then
                    exit(true);
            end;
            exit(false);
        end;
        if Token.IsArray() then begin
            foreach Child in Token.AsArray() do
                if ContainsDecodedAddressPart(Child, Address) then
                    exit(true);
            exit(false);
        end;
        if Parts.IsTextToken(Token) then
            exit(ContainsAddressPart(Token.AsValue().AsText(), Address));
        exit(false);
    end;

    [NonDebuggable]
    local procedure ContainsAddressPart(Body: Text; Address: Text): Boolean
    var
        Index: Integer;
        DecodeLevel: Integer;
        Segment: Text;
        Tail: Text;
        BodyVariant: Text;
        BodyVariants: List of [Text];
    begin
        for Index := 9 to StrLen(Address) do
            if CopyStr(Address, Index, 1) in ['/', '?'] then begin
                Tail := CopyStr(Address, Index);
                break;
            end;
        // Keep both sides at raw, once-decoded and twice-decoded levels, including mixed echoes.
        for DecodeLevel := 0 to 2 do begin
            BodyVariants.Add(LowerCase(Body));
            Body := UriHelper.UnescapeDataString(Body);
        end;
        for DecodeLevel := 0 to 2 do begin
            foreach Segment in Tail.Split('/', '?', '&', '=', '%') do
                if Segment <> '' then
                    foreach BodyVariant in BodyVariants do
                        if BodyVariant.Contains(LowerCase(Segment)) or BodyVariant.Contains(LowerCase(UriHelper.EscapeDataString(Segment))) then
                            exit(true);
            Tail := UriHelper.UnescapeDataString(Tail);
        end;
        exit(false);
    end;

    /// <summary>Test-only observation of the actual JSON before it becomes a secret HTTP body. Never logged.</summary>
    [InternalEvent(false)]
    local procedure OnInspectWebhookBody(Payload: JsonObject)
    begin
    end;
}
