namespace Origo.Bifrost.Maventa;

using System.Environment.Configuration;
using System.Utilities;

/// <summary>
/// Company webhook subscriptions of a Maventa connection for the pages Maventa Webhooks and Register Webhook; nothing else calls it.
/// A person confirms every POST and DELETE, and no write is ever repeated. The password is SecretText here. The list from Maventa can hold
/// passwords, so its raw text is never stored, logged or shown, and no text from an answer reaches a message.
/// </summary>
codeunit 10075972 "Maventa Webhook Mgt ori"
{
    Access = Internal;

    trigger OnRun()
    begin
        // Codeunit.Run is the error boundary of a read after a write. Sign-in stores the token, so a TryFunction cannot be used.
        // A trigger cannot be NonDebuggable, so it only calls a procedure that is.
        ReadForReader();
    end;

    var
        ReaderSetup: Record "Maventa Setup ori";
        TempReaderWebhook: Record "Maventa Webhook ori" temporary;
        Parts: Codeunit "Maventa Contract Parts ori";
        TokenMgt: Codeunit "Maventa Token ori";
        Http: Codeunit "Maventa HTTP ori";
        [NonDebuggable]
        ReaderRows: JsonArray;
        ReaderWriteAccess: Boolean;
        PathTok: Label '/v1/company/notifications', Locked = true;
        DestinationTok: Label 'https://bifrost:%1@%2', Comment = '%1 = password, %2 = address without https://', Locked = true;
        EventTok: Label 'DOCUMENTS.*.RECEIVED', Locked = true;
        PasswordCharsTok: Label 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_', Locked = true;
        EventCharsTok: Label 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.*', Locked = true;
        StatusTok: Label 'HTTP %1', Comment = '%1 = HTTP status', Locked = true;
        StatusAndCodeTok: Label 'HTTP %1, %2', Comment = '%1 = HTTP status, %2 = known provider code', Locked = true;
        PersonErr: Label 'Only a person can change webhooks, on the Maventa Webhooks page.', Comment = 'is-IS=Aðeins einstaklingur getur breytt vefkrókum, á síðunni Maventa-vefkrókar.';
        AddressErr: Label 'The address must start with https:// and have no user name, password, space or #. Nothing was sent.', Comment = 'is-IS=Vefslóðin verður að byrja á https:// og vera án notandanafns, lykilorðs, bils og #. Ekkert var sent.';
        PasswordErr: Label 'The password must have 32 to 100 characters, and only letters A to Z, numbers, - and _. Enter it again. Nothing was sent.', Comment = 'is-IS=Lykilorðið verður að vera 32 til 100 stafir og aðeins með bókstöfum A til Z, tölustöfum, - og _. Sláðu það inn aftur. Ekkert var sent.';
        AnswerErr: Label 'Maventa returned a list of webhooks that could not be read. Nothing was changed. Try again later.', Comment = 'is-IS=Maventa skilaði lista yfir vefkróka sem ekki var hægt að lesa. Engu var breytt. Reyndu aftur síðar.';
        ListErr: Label 'The webhooks could not be read from Maventa (%1). Nothing was changed. Check the connection and try again.', Comment = '%1 = HTTP status and known provider code, is-IS=Ekki tókst að lesa vefkróka frá Maventa (%1). Engu var breytt. Athugaðu tenginguna og reyndu aftur.';
        RightsErr: Label 'Maventa refused the request (%1). Nothing was changed. Check the company ID and API key of the connection. The user who owns the API key must be allowed to read and change company settings at Maventa.', Comment = '%1 = HTTP status and known provider code, is-IS=Maventa hafnaði beiðninni (%1). Engu var breytt. Athugaðu fyrirtækisauðkenni og API-lykil tengingarinnar. Notandinn sem á API-lykilinn verður að hafa leyfi til að lesa og breyta fyrirtækisstillingum hjá Maventa.';
        RegisterErr: Label 'Maventa refused to register the webhook (%1). Nothing was changed. Check that the address is correct and open to the internet, then try again.', Comment = '%1 = HTTP status and known provider code, is-IS=Maventa hafnaði skráningu vefkróksins (%1). Engu var breytt. Athugaðu hvort vefslóðin sé rétt og opin á netinu og reyndu svo aftur.';
        DeleteErr: Label 'Maventa refused to delete webhook %1 (%2). Nothing was changed. Try again later.', Comment = '%1 = webhook ID, %2 = HTTP status and known provider code, is-IS=Maventa hafnaði eyðingu vefkróksins %1 (%2). Engu var breytt. Reyndu aftur síðar.';
        MissingErr: Label 'The selected webhook is not in the list of this company at Maventa. Nothing was deleted. Open the page again to see the current list.', Comment = 'is-IS=Valinn vefkrókur er ekki á lista þessa fyrirtækis hjá Maventa. Engu var eytt. Opnaðu síðuna aftur til að sjá núverandi lista.';
        AmbiguousErr: Label 'The address is already registered at Maventa, more than once or with other events than documents received. Nothing was changed. Delete the webhooks you do not want on this page first, then register again. IDs: %1', Comment = '%1 = list of webhook IDs, is-IS=Vefslóðin er þegar skráð hjá Maventa, oftar en einu sinni eða með öðrum atburðum en mótteknum skjölum. Engu var breytt. Eyddu fyrst á þessari síðu þeim vefkrókum sem þú vilt ekki hafa og skráðu svo aftur. Auðkenni: %1';
        RegisterQst: Label 'Do you want to register this webhook at Maventa?\\Company: %1\Connection: %2\Environment: %3\Host: %4', Comment = '%1 = company name, %2 = connection code, %3 = Maventa environment, %4 = host name of the address, is-IS=Viltu skrá þennan vefkrók hjá Maventa?\\Fyrirtæki: %1\Tenging: %2\Umhverfi: %3\Hýsill: %4';
        ReplaceQst: Label 'This address is already registered at Maventa. Do you want to replace the password?\A new webhook is registered first, and then the old one (%5) is deleted.\\Company: %1\Connection: %2\Environment: %3\Host: %4', Comment = '%1 = company name, %2 = connection code, %3 = Maventa environment, %4 = host name of the address, %5 = ID of the old webhook, is-IS=Þessi vefslóð er þegar skráð hjá Maventa. Viltu skipta um lykilorð?\Nýr vefkrókur er skráður fyrst og síðan er þeim gamla (%5) eytt.\\Fyrirtæki: %1\Tenging: %2\Umhverfi: %3\Hýsill: %4';
        DeleteQst: Label 'Do you want to delete this webhook at Maventa?\\Company: %1\Connection: %2\Environment: %3\Address: %4\ID: %5', Comment = '%1 = company name, %2 = connection code, %3 = Maventa environment, %4 = address without secrets, %5 = webhook ID, is-IS=Viltu eyða þessum vefkrók hjá Maventa?\\Fyrirtæki: %1\Tenging: %2\Umhverfi: %3\Vefslóð: %4\Auðkenni: %5';
        RegisteredMsg: Label 'The webhook is registered at Maventa. ID: %1', Comment = '%1 = webhook ID, is-IS=Vefkrókurinn er skráður hjá Maventa. Auðkenni: %1';
        ReplacedMsg: Label 'The password is replaced. The new webhook is %1, and the old one is deleted.', Comment = '%1 = ID of the new webhook, is-IS=Skipt var um lykilorð. Nýi vefkrókurinn er %1 og þeim gamla var eytt.';
        OldRemainsMsg: Label 'The new webhook %1 is registered, but the old webhook %2 may still be at Maventa (%3). Delete %2 on this page.', Comment = '%1 = ID of the new webhook, %2 = ID of the old webhook, %3 = HTTP status or no clear answer, is-IS=Nýi vefkrókurinn %1 er skráður en gamli vefkrókurinn %2 er hugsanlega enn hjá Maventa (%3). Eyddu %2 á þessari síðu.';
        UnclearRegisterMsg: Label 'It is unclear whether Maventa registered the webhook. No webhook was deleted, and nothing is sent again automatically. Check the list before you try again.', Comment = 'is-IS=Óljóst er hvort Maventa skráði vefkrókinn. Engum vefkrók var eytt og ekkert er sent aftur sjálfkrafa. Athugaðu listann áður en þú reynir aftur.';
        UnclearReplaceMsg: Label 'It is unclear whether Maventa registered the new webhook. The old webhook %1 was kept, and nothing is sent again automatically. Check the list before you try again.', Comment = '%1 = ID of the old webhook, is-IS=Óljóst er hvort Maventa skráði nýja vefkrókinn. Gamla vefkróknum %1 var haldið og ekkert er sent aftur sjálfkrafa. Athugaðu listann áður en þú reynir aftur.';
        DeletedMsg: Label 'Webhook %1 is deleted at Maventa.', Comment = '%1 = webhook ID, is-IS=Vefkróknum %1 var eytt hjá Maventa.';
        UnclearDeleteMsg: Label 'It is unclear whether Maventa deleted webhook %1. Nothing is sent again automatically. Check the list before you try again.', Comment = '%1 = webhook ID, is-IS=Óljóst er hvort Maventa eyddi vefkróknum %1. Ekkert er sent aftur sjálfkrafa. Athugaðu listann áður en þú reynir aftur.';
        NotRefreshedMsg: Label 'The list could not be read again. Open the page again to see the current list.', Comment = 'is-IS=Ekki tókst að lesa listann aftur. Opnaðu síðuna aftur til að sjá núverandi lista.';
        NoAnswerTxt: Label 'no clear answer', Comment = 'is-IS=ekkert skýrt svar';
        HiddenAddressTxt: Label '(the address cannot be shown)', Comment = 'is-IS=(ekki er hægt að sýna vefslóðina)';
        HiddenEventTxt: Label '(unknown event)', Comment = 'is-IS=(óþekktur atburður)';

    /// <summary>Refuses a user without MAV Admin ori and a session without a user interface.</summary>
    procedure CheckPerson()
    begin
        TokenMgt.CheckCapability(false);
        if not GuiAllowed() then
            Error(PersonErr);
    end;

    /// <summary>Refuses an address that is not https or has a user name, password, fragment or whitespace. The refusal does not repeat the address.</summary>
    /// <param name="Address">The address as entered.</param>
    [NonDebuggable]
    procedure CheckAddress(Address: Text)
    var
        CompareKey: Text;
        Shown: Text;
        Host: Text;
        Index: Integer;
    begin
        if LowerCase(CopyStr(Address, 1, 8)) <> 'https://' then
            Error(AddressErr);
        for Index := 1 to StrLen(Address) do
            if (Address[Index] <= 32) or (Address[Index] in [127, 160]) then
                Error(AddressErr);
        if Address.Contains('#') or Address.Contains('\') or GetAuthority(CopyStr(Address, 9)).Contains('@') then
            Error(AddressErr);
        if not SplitAddress(Address, CompareKey, Shown, Host) then
            Error(AddressErr);
    end;

    /// <summary>Tells whether the typed password has 32 to 100 characters, all of them safe in an address without encoding.</summary>
    /// <param name="Password">The typed password. Only the field of the register dialog calls this with plain text.</param>
    /// <returns>Boolean. True when the password can be used.</returns>
    [NonDebuggable]
    procedure IsValidPassword(Password: Text): Boolean
    begin
        if (StrLen(Password) < 32) or (StrLen(Password) > 100) then
            exit(false);
        exit(DelChr(Password, '=', PasswordCharsTok) = '');
    end;

    /// <summary>Refuses when no valid password was entered. The refusal gives the rule only.</summary>
    /// <param name="Password">The accepted password, empty when it was refused or not entered.</param>
    procedure CheckPasswordEntered(Password: SecretText)
    begin
        if Password.IsEmpty() then
            Error(PasswordErr);
    end;

    /// <summary>Reads the company subscriptions into the rows of the page. Any failure is an error, so the page does not open.</summary>
    /// <param name="ConnectionCode">The customer connection.</param>
    /// <param name="TempWebhook">Receives the rows without secrets.</param>
    [NonDebuggable]
    procedure ReadRows(ConnectionCode: Code[20]; var TempWebhook: Record "Maventa Webhook ori" temporary)
    var
        Setup: Record "Maventa Setup ori";
    begin
        CheckPerson();
        Parts.RequireConfigured(ConnectionCode, Setup);
        FillRows(ReadRaw(Setup, GetAccessToken(ConnectionCode, false)), TempWebhook);
    end;

    /// <summary>Reads the list again after a write. A failure never hides the result of the write: it is added to the notice and the old rows stay.</summary>
    /// <param name="ConnectionCode">The customer connection.</param>
    /// <param name="TempWebhook">The rows of the page.</param>
    /// <param name="Notice">The result of the write.</param>
    /// <returns>Text. The notice to show.</returns>
    [NonDebuggable]
    procedure RefreshRows(ConnectionCode: Code[20]; var TempWebhook: Record "Maventa Webhook ori" temporary; Notice: Text): Text
    var
        Setup: Record "Maventa Setup ori";
        Reader: Codeunit "Maventa Webhook Mgt ori";
    begin
        if Setup.Get(ConnectionCode) then
            if TryReadAgain(Reader, Setup, false) then begin
                Reader.GetReadRows(TempWebhook);
                exit(Notice);
            end;
        exit(Notice + ' ' + NotRefreshedMsg);
    end;

    /// <summary>
    /// Registers the address with the password, after one confirmation. When the address is registered already, the confirmation is about replacing
    /// the password: the new subscription is made first and the old one is deleted after that.
    /// </summary>
    /// <param name="ConnectionCode">The customer connection.</param>
    /// <param name="Address">The https address without user name and password.</param>
    /// <param name="Password">The webhook password.</param>
    /// <param name="Notice">Receives the result to show when something was sent.</param>
    /// <returns>Boolean. False when the person answered No and nothing was sent.</returns>
    [NonDebuggable]
    procedure Register(ConnectionCode: Code[20]; Address: Text; Password: SecretText; var Notice: Text): Boolean
    var
        Setup: Record "Maventa Setup ori";
        AccessToken: SecretText;
        ExistingIds: List of [Text];
        Question: Text;
        ResponseBody: Text;
        OldId: Text;
        NewId: Text;
        Status: Integer;
        OnlyReceived: Boolean;
    begin
        CheckPerson();
        CheckAddress(Address);
        CheckPasswordEntered(Password);
        Parts.RequireConfigured(ConnectionCode, Setup);
        AccessToken := GetAccessToken(ConnectionCode, true);
        FindSameAddress(ReadRaw(Setup, AccessToken), Address, ExistingIds, OnlyReceived);
        if (ExistingIds.Count() > 1) or ((ExistingIds.Count() = 1) and not OnlyReceived) then
            Error(AmbiguousErr, JoinTexts(ExistingIds));
        Question := RegisterQst;
        if ExistingIds.Count() = 1 then begin
            OldId := ExistingIds.Get(1);
            Question := ReplaceQst;
        end;
        // The token is cached now. No database transaction is held across the question or the write.
        Commit();
        Question := StrSubstNo(Question, ShownCompanyName(), ConnectionCode, Format(Setup.Environment), HostOf(Address), OldId);
        if not Confirm(Question, false) then
            exit(false);

        if not Send(Setup, 'POST', PathTok, BuildBody(Address, Password), true, AccessToken, Status, ResponseBody) then begin
            Notice := UnclearRegister(OldId);
            exit(true);
        end;
        if Status <> 201 then begin
            if IsRefusal(Status) then
                Refuse(Status, ResponseBody, StrSubstNo(RegisterErr, StatusText(Status, ResponseBody)));
            Notice := UnclearRegister(OldId);
            exit(true);
        end;
        NewId := CreatedId(ResponseBody);
        if (NewId = '') or (NewId = OldId) then
            NewId := FindNewId(Setup, Address, OldId);
        if NewId = '' then begin
            Notice := UnclearRegister(OldId);
            exit(true);
        end;
        if OldId = '' then
            Notice := StrSubstNo(RegisteredMsg, NewId)
        else
            Notice := DeleteOld(Setup, AccessToken, OldId, NewId);
        exit(true);
    end;

    /// <summary>Deletes one subscription after a confirmation, and only when a fresh read shows it in the company's own list.</summary>
    /// <param name="ConnectionCode">The customer connection.</param>
    /// <param name="WebhookId">The ID of the selected row.</param>
    /// <param name="ShownAddress">The address of the selected row as shown on the page, for the question.</param>
    /// <param name="Notice">Receives the result to show when something was sent.</param>
    /// <returns>Boolean. False when the person answered No and nothing was sent.</returns>
    [NonDebuggable]
    procedure Delete(ConnectionCode: Code[20]; WebhookId: Text; ShownAddress: Text; var Notice: Text): Boolean
    var
        Setup: Record "Maventa Setup ori";
        TempWebhook: Record "Maventa Webhook ori" temporary;
        AccessToken: SecretText;
        Question: Text;
        ResponseBody: Text;
        Status: Integer;
    begin
        CheckPerson();
        if WebhookId = '' then
            Error(MissingErr);
        Parts.RequireConfigured(ConnectionCode, Setup);
        // Sign in before the question, so that the answer belongs to the company that was shown.
        AccessToken := GetAccessToken(ConnectionCode, true);
        Commit();
        Question := StrSubstNo(DeleteQst, ShownCompanyName(), ConnectionCode, Format(Setup.Environment), ShownAddress, WebhookId);
        if not Confirm(Question, false) then
            exit(false);
        FillRows(ReadRaw(Setup, AccessToken), TempWebhook);
        if not TempWebhook.Get(WebhookId) then
            Error(MissingErr);
        if not SendDelete(Setup, AccessToken, WebhookId, Status, ResponseBody) then begin
            Notice := StrSubstNo(UnclearDeleteMsg, WebhookId);
            exit(true);
        end;
        if IsDeleted(Status) then begin
            Notice := StrSubstNo(DeletedMsg, WebhookId);
            exit(true);
        end;
        if IsRefusal(Status) then
            Refuse(Status, ResponseBody, StrSubstNo(DeleteErr, WebhookId, StatusText(Status, ResponseBody)));
        Notice := StrSubstNo(UnclearDeleteMsg, WebhookId);
        exit(true);
    end;

    /// <summary>Sets what the isolated read (Codeunit.Run on an instance of this codeunit) reads.</summary>
    /// <param name="Setup">The connection.</param>
    /// <param name="WriteAccess">True to use the token with write access, which is cached already during a write.</param>
    procedure SetReadContext(Setup: Record "Maventa Setup ori"; WriteAccess: Boolean)
    begin
        ReaderSetup := Setup;
        ReaderWriteAccess := WriteAccess;
    end;

    /// <summary>Replaces the rows with the rows of the isolated read.</summary>
    /// <param name="TempWebhook">Receives the rows without secrets.</param>
    [NonDebuggable]
    procedure GetReadRows(var TempWebhook: Record "Maventa Webhook ori" temporary)
    begin
        TempWebhook.Reset();
        TempWebhook.DeleteAll();
        if TempReaderWebhook.FindSet() then
            repeat
                TempWebhook := TempReaderWebhook;
                TempWebhook.Insert();
            until TempReaderWebhook.Next() = 0;
    end;

    /// <summary>Returns the raw list of the isolated read. It can contain passwords: compare with it, never show or store it.</summary>
    /// <returns>JsonArray. The list from Maventa.</returns>
    [NonDebuggable]
    procedure GetRawRows(): JsonArray
    begin
        exit(ReaderRows);
    end;

    [NonDebuggable]
    local procedure ReadForReader()
    begin
        ReaderRows := ReadRaw(ReaderSetup, GetAccessToken(ReaderSetup.Code, ReaderWriteAccess));
        FillRows(ReaderRows, TempReaderWebhook);
    end;

    [NonDebuggable]
    local procedure TryReadAgain(var Reader: Codeunit "Maventa Webhook Mgt ori"; Setup: Record "Maventa Setup ori"; WriteAccess: Boolean): Boolean
    begin
        Reader.SetReadContext(Setup, WriteAccess);
        Commit();
        if Reader.Run() then
            exit(true);
        ClearLastError();
        exit(false);
    end;

    [NonDebuggable]
    local procedure FindNewId(Setup: Record "Maventa Setup ori"; Address: Text; OldId: Text): Text
    var
        Reader: Codeunit "Maventa Webhook Mgt ori";
        Ids: List of [Text];
        OnlyReceived: Boolean;
    begin
        if not TryReadAgain(Reader, Setup, true) then
            exit('');
        FindSameAddress(Reader.GetRawRows(), Address, Ids, OnlyReceived);
        if OldId <> '' then
            if not Ids.Remove(OldId) then
                exit('');
        if (Ids.Count() <> 1) or not OnlyReceived then
            exit('');
        exit(Ids.Get(1));
    end;

    [NonDebuggable]
    local procedure DeleteOld(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; OldId: Text; NewId: Text): Text
    var
        ResponseBody: Text;
        Status: Integer;
    begin
        if not SendDelete(Setup, AccessToken, OldId, Status, ResponseBody) then
            exit(StrSubstNo(OldRemainsMsg, NewId, OldId, NoAnswerTxt));
        if IsDeleted(Status) then
            exit(StrSubstNo(ReplacedMsg, NewId));
        exit(StrSubstNo(OldRemainsMsg, NewId, OldId, StatusText(Status, ResponseBody)));
    end;

    local procedure UnclearRegister(OldId: Text): Text
    begin
        if OldId = '' then
            exit(UnclearRegisterMsg);
        exit(StrSubstNo(UnclearReplaceMsg, OldId));
    end;

    local procedure IsDeleted(Status: Integer): Boolean
    begin
        // 404: the subscription is gone, which is what was asked for.
        exit(Status in [200, 204, 404]);
    end;

    local procedure IsRefusal(Status: Integer): Boolean
    begin
        exit(Status in [400, 401, 403, 404, 409, 422]);
    end;

    [NonDebuggable]
    local procedure Refuse(Status: Integer; ResponseBody: Text; OtherText: Text)
    begin
        if Status in [401, 403] then
            Error(RightsErr, StatusText(Status, ResponseBody));
        Error('%1', OtherText);
    end;

    [NonDebuggable]
    local procedure StatusText(Status: Integer; ResponseBody: Text): Text
    var
        ProviderCode: Text;
    begin
        ProviderCode := KnownCode(ResponseBody);
        if ProviderCode = '' then
            exit(StrSubstNo(StatusTok, Status));
        exit(StrSubstNo(StatusAndCodeTok, Status, ProviderCode));
    end;

    [NonDebuggable]
    local procedure KnownCode(ResponseBody: Text): Text
    var
        Answer: JsonObject;
        ProviderCode: Text;
    begin
        // Only an exact match leaves this procedure. Anything else can be a part of the address or the password.
        if not Answer.ReadFrom(ResponseBody) then
            exit('');
        ProviderCode := Parts.TextProperty(Answer, 'code');
        if ProviderCode = '' then
            ProviderCode := Parts.TextProperty(Answer, 'error');
        case ProviderCode of
            'invalid_parameters', 'invalid_request', 'invalid_token', 'insufficient_scope', 'unauthorized', 'forbidden', 'not_found', 'server_error', 'temporarily_unavailable':
                exit(ProviderCode);
        end;
        exit('');
    end;

    local procedure ShownCompanyName(): Text
    begin
        exit(CompanyProperty.DisplayName());
    end;

    [NonDebuggable]
    local procedure BuildBody(Address: Text; Password: SecretText) Body: SecretText
    var
        Payload: JsonObject;
        Events: JsonArray;
        Content: HttpContent;
        Destination: SecretText;
    begin
        // Built in parts, so that a percent sign in the address is never read as a placeholder.
        Destination := SecretStrSubstNo(DestinationTok, Password, CopyStr(Address, 9));
        Events.Add(EventTok);
        Payload.Add('destination_type', 'WEBHOOK');
        Payload.Add('destination', '');
        Payload.Add('events', Events);
        Payload.WriteWithSecretsTo('$.destination', Destination, Body);
        // An event parameter cannot be SecretText. HttpContent keeps the body secret: it can only be read back as SecretText.
        Content.WriteFrom(Body);
        OnAfterBuildBody(Content);
    end;

    [NonDebuggable]
    local procedure Send(Setup: Record "Maventa Setup ori"; Method: Text; Path: Text; Body: SecretText; HasBody: Boolean; AccessToken: SecretText; var Status: Integer; var ResponseBody: Text): Boolean
    var
        FailureText: Text;
    begin
        if TrySend(Setup, Method, Path, Body, HasBody, AccessToken, Status, ResponseBody) then
            exit(true);
        // Errors of the HTTP adapter are this app's own texts and never contain the answer.
        FailureText := GetLastErrorText();
        ClearLastError();
        if not Http.WebhookRequestMayHaveLeft() then
            Error('%1', FailureText);
        exit(false);
    end;

    [NonDebuggable]
    local procedure SendDelete(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; WebhookId: Text; var Status: Integer; var ResponseBody: Text): Boolean
    var
        NoBody: SecretText;
    begin
        exit(Send(Setup, 'DELETE', PathTok + '/' + WebhookId, NoBody, false, AccessToken, Status, ResponseBody));
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TrySend(Setup: Record "Maventa Setup ori"; Method: Text; Path: Text; Body: SecretText; HasBody: Boolean; AccessToken: SecretText; var Status: Integer; var ResponseBody: Text)
    begin
        Http.SendWebhook(Setup.Environment, Method, Path, Body, HasBody, AccessToken, Setup."Timeout Milliseconds", '', Status, ResponseBody);
    end;

    [NonDebuggable]
    local procedure GetAccessToken(ConnectionCode: Code[20]; WriteAccess: Boolean): SecretText
    begin
        if WriteAccess then
            exit(TokenMgt.GetToken(false, ConnectionCode, 'company:read company:write'));
        exit(TokenMgt.GetToken(false, ConnectionCode, 'company:read'));
    end;

    [NonDebuggable]
    local procedure ReadRaw(Setup: Record "Maventa Setup ori"; AccessToken: SecretText) Rows: JsonArray
    var
        NoBody: SecretText;
        ResponseBody: Text;
        Status: Integer;
    begin
        Http.SendWebhook(Setup.Environment, 'GET', PathTok, NoBody, false, AccessToken, Setup."Timeout Milliseconds", '', Status, ResponseBody);
        if Status <> 200 then
            Refuse(Status, ResponseBody, StrSubstNo(ListErr, StatusText(Status, ResponseBody)));
        if not Rows.ReadFrom(ResponseBody) then
            Error(AnswerErr);
    end;

    [NonDebuggable]
    local procedure FillRows(Rows: JsonArray; var TempWebhook: Record "Maventa Webhook ori" temporary)
    var
        Row: JsonObject;
        Value: JsonToken;
        CompareKey: Text;
        Shown: Text;
        Host: Text;
    begin
        TempWebhook.Reset();
        TempWebhook.DeleteAll();
        foreach Value in Rows do
            if IsCompanyWebhook(Value, Row) then begin
                if not SplitAddress(Parts.TextProperty(Row, 'destination'), CompareKey, Shown, Host) then
                    Shown := HiddenAddressTxt;
                TempWebhook.Init();
                TempWebhook."Webhook ID" := RowId(Row);
                TempWebhook.Address := CopyStr(Shown, 1, MaxStrLen(TempWebhook.Address));
                TempWebhook.Events := CopyStr(ShownEvents(RowEvents(Row)), 1, MaxStrLen(TempWebhook.Events));
                if not TempWebhook.Insert() then
                    Error(AnswerErr);
            end;
    end;

    [NonDebuggable]
    local procedure FindSameAddress(Rows: JsonArray; Address: Text; var Ids: List of [Text]; var OnlyReceived: Boolean)
    var
        Row: JsonObject;
        Value: JsonToken;
        WantedKey: Text;
        CompareKey: Text;
        Shown: Text;
        Host: Text;
    begin
        Clear(Ids);
        OnlyReceived := true;
        SplitAddress(Address, WantedKey, Shown, Host);
        foreach Value in Rows do
            if IsCompanyWebhook(Value, Row) then
                if SplitAddress(Parts.TextProperty(Row, 'destination'), CompareKey, Shown, Host) then
                    if CompareKey = WantedKey then begin
                        Ids.Add(RowId(Row));
                        if not HasOnlyReceived(RowEvents(Row)) then
                            OnlyReceived := false;
                    end;
    end;

    [NonDebuggable]
    local procedure IsCompanyWebhook(Value: JsonToken; var Row: JsonObject): Boolean
    begin
        if not Value.IsObject() then
            Error(AnswerErr);
        Row := Value.AsObject();
        exit(Parts.TextProperty(Row, 'destination_type') = 'WEBHOOK');
    end;

    [NonDebuggable]
    local procedure RowId(Row: JsonObject): Text[36]
    var
        Id: Text[36];
    begin
        Id := NormalizedId(Parts.TextProperty(Row, 'id'));
        if Id = '' then
            Error(AnswerErr);
        exit(Id);
    end;

    [NonDebuggable]
    local procedure CreatedId(ResponseBody: Text): Text
    var
        Answer: JsonObject;
    begin
        if Answer.ReadFrom(ResponseBody) then
            exit(NormalizedId(Parts.TextProperty(Answer, 'id')));
        exit('');
    end;

    [NonDebuggable]
    local procedure NormalizedId(Value: Text): Text[36]
    var
        Id: Guid;
    begin
        if not Evaluate(Id, Value) or IsNullGuid(Id) then
            exit('');
        exit(CopyStr(LowerCase(Format(Id, 0, 4)), 1, 36));
    end;

    [NonDebuggable]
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

    [NonDebuggable]
    local procedure HasOnlyReceived(Events: JsonArray): Boolean
    var
        Value: JsonToken;
    begin
        foreach Value in Events do begin
            if not Parts.IsTextToken(Value) then
                exit(false);
            if Value.AsValue().AsText() <> EventTok then
                exit(false);
        end;
        exit(Events.Count() > 0);
    end;

    [NonDebuggable]
    local procedure ShownEvents(Events: JsonArray): Text
    var
        Value: JsonToken;
        Names: List of [Text];
        Name: Text;
    begin
        foreach Value in Events do begin
            Name := '';
            if Parts.IsTextToken(Value) then
                Name := Value.AsValue().AsText();
            // A name with other characters is not an event name and could repeat a part of an address.
            if (Name = '') or (DelChr(Name, '=', EventCharsTok) <> '') then
                Name := HiddenEventTxt;
            Names.Add(Name);
        end;
        exit(JoinTexts(Names));
    end;

    local procedure JoinTexts(Values: List of [Text]) Result: Text
    var
        Value: Text;
    begin
        foreach Value in Values do begin
            if Result <> '' then
                Result += ', ';
            Result += Value;
        end;
    end;

    [NonDebuggable]
    local procedure HostOf(Address: Text) Host: Text
    var
        CompareKey: Text;
        Shown: Text;
    begin
        SplitAddress(Address, CompareKey, Shown, Host);
    end;

    /// <summary>
    /// Takes an address apart without its user name and password. CompareKey ignores the case of scheme and host and has the port always
    /// (443 when it is missing in https); path and query are unchanged. Shown has no query.
    /// </summary>
    [NonDebuggable]
    local procedure SplitAddress(Address: Text; var CompareKey: Text; var Shown: Text; var Host: Text): Boolean
    var
        Scheme: Text;
        Authority: Text;
        Tail: Text;
        SchemeEnd: Integer;
        Port: Integer;
    begin
        CompareKey := '';
        Shown := '';
        Host := '';
        SchemeEnd := StrPos(Address, '://');
        if SchemeEnd < 2 then
            exit(false);
        Scheme := LowerCase(CopyStr(Address, 1, SchemeEnd - 1));
        Address := CopyStr(Address, SchemeEnd + 3);
        Authority := GetAuthority(Address);
        Tail := CopyStr(Address, StrLen(Authority) + 1);
        Authority := CopyStr(Authority, Authority.LastIndexOf('@') + 1);
        if not TryHostAndPort(Scheme + '://' + Authority, Host, Port) then begin
            ClearLastError();
            exit(false);
        end;
        if Host = '' then
            exit(false);
        CompareKey := Scheme + '://' + Host + ':' + Format(Port, 0, 9) + Tail;
        Shown := Scheme + '://' + Authority + Tail.Split('?').Get(1).Split('#').Get(1);
        exit(true);
    end;

    [NonDebuggable]
    local procedure GetAuthority(AddressAfterScheme: Text): Text
    begin
        exit(AddressAfterScheme.Split('/').Get(1).Split('?').Get(1).Split('#').Get(1).Split('\').Get(1));
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryHostAndPort(AddressWithoutSecrets: Text; var Host: Text; var Port: Integer)
    var
        UriHelper: Codeunit Uri;
    begin
        UriHelper.Init(AddressWithoutSecrets);
        Host := LowerCase(UriHelper.GetHost());
        Port := UriHelper.GetPort();
    end;

    /// <summary>Test-only observation of the finished body. A test reads it as SecretText and compares its keyed hash.</summary>
    /// <param name="Content">The body of the POST.</param>
    [InternalEvent(false)]
    local procedure OnAfterBuildBody(Content: HttpContent)
    begin
    end;
}
