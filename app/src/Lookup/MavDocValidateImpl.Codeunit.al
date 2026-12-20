namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Validate one staged XML e-invoice file with the Maventa Validator without creating any document.</summary>
codeunit 10076416 "Mav Doc Validate Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        Parts: Codeunit "Maventa Contract Parts ori";
        TokenMgt: Codeunit "Maventa Token ori";
        Http: Codeunit "Maventa HTTP ori";
        DescriptionLbl: Label 'Validate one staged XML e-invoice file with the Maventa Validator without creating any document.', Comment = 'is-IS=Sannreyna eina XML-rafreikningsskrá úr millivistun með Maventa Validator án þess að búa til skjal.';
        CapabilityNextStepLbl: Label 'Assign the customer read capability (BIFROST MAVRead ori) to the user.', Comment = 'is-IS=Úthlutaðu notandanum viðskiptavinaheimild til lesturs (BIFROST MAVRead ori).';
        KeywordsLbl: Label 'Maventa validate, validator, UBL, Peppol BIS, e-invoice check, XML', Comment = 'is-IS=Maventa-sannreynsla, sannreynir, UBL, Peppol BIS, athugun rafreiknings, XML';
        NotStagedErr: Label 'The staged file does not exist, is not yours or was already used. Stage the XML file again and retry.', Comment = 'is-IS=Skráin í millivistun er ekki til, er ekki þín eða hefur þegar verið notuð. Settu XML-skrána aftur í millivistun og reyndu aftur.';
        NotXmlErr: Label 'The staged file is not a well-formed XML file of a supported type. Stage a well-formed XML e-invoice file and retry.', Comment = 'is-IS=Skráin í millivistun er ekki rétt mótuð XML-skrá af studdri gerð. Settu rétt mótaða XML-rafreikningsskrá í millivistun og reyndu aftur.';
        TooLargeErr: Label 'The staged file is larger than the limit of %1 bytes of the connection. No request was sent.', Comment = 'is-IS=Skráin í millivistun er stærri en mörk tengingarinnar, %1 bæti. Engin beiðni var send.';
        UnknownDocumentErr: Label 'Maventa refused the file (HTTP 400, code UNKNOWN_DOCUMENT): the document format could not be detected. Check that the file is a supported e-invoice format, stage it again and retry.', Comment = 'is-IS=Maventa hafnaði skránni (HTTP 400, kóði UNKNOWN_DOCUMENT): ekki tókst að greina snið skjalsins. Athugaðu að skráin sé á studdu rafreikningssniði, settu hana aftur í millivistun og reyndu aftur.';
        FailedErr: Label 'The Maventa Validator refused the file (HTTP %1, code %2). The file is not validated. Stage it again and retry later.', Comment = 'is-IS=Maventa Validator hafnaði skránni (HTTP %1, kóði %2). Skráin er ekki sannreynd. Settu hana aftur í millivistun og reyndu síðar.';

    /// <summary>Checks the actual customer read capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        Setup: Record "Maventa Setup ori";
    begin
        exit(Setup.ReadPermission());
    end;

    /// <summary>Returns the customer connection filter table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
    end;

    /// <summary>Describes this operation in the current language.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search terms in the current language.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Reads are Outbound, also the Validator POST.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Outbound);
    end;

    /// <summary>Executes under Foundation charging and licensing, returning structured errors.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityNextStepLbl);
            exit;
        end;
        if not Codeunit.Run(Codeunit::"Mav Doc Validate Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Maventa Setup ori";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Content: BigText;
        Request: JsonObject;
        Response: JsonObject;
        Answer: JsonObject;
        Assertions: JsonArray;
        Mapped: JsonObject;
        Provider: JsonObject;
        Item: JsonToken;
        Value: JsonToken;
        AllowedTypes: List of [Text];
        FileName: Text;
        StagedName: Text;
        ContentType: Text;
        StagingText: Text;
        ResultText: Text;
        Body: Text;
        Multipart: Text;
        Boundary: Text;
        ResponseText: Text;
        Detected: Text;
        ConnectionCode: Code[20];
        StagingId: Guid;
        StatusCode: Integer;
        MaxBytes: Integer;
        AccessToken: SecretText;
        XmlDoc: XmlDocument;
        InStr: InStream;
    begin
        Request := Argument.GetRequestJson();
        Parts.ValidateFieldNames(Request, '|connectionCode|stagingId|fileName|');
        ConnectionCode := Parts.ParseConnectionCode(Request);
        Parts.GetText(Request, 'stagingId', true, 36, 36, StagingText);
        if not Evaluate(StagingId, StagingText) then
            Parts.RefuseField('stagingId');
        if IsNullGuid(StagingId) or (LowerCase(StagingText) <> LowerCase(Format(StagingId, 0, 4))) then
            Parts.RefuseField('stagingId');
        Parts.GetText(Request, 'fileName', true, 5, 250, FileName);
        if not LowerCase(FileName).EndsWith('.xml') then
            Parts.RefuseField('fileName');
        Parts.RequireConfigured(ConnectionCode, Setup);
        if not BlobStaging.Exists(StagingId) then
            Error(NotStagedErr);

        if not BlobStaging.Take(StagingId, TempBlob, ContentType, StagedName) then
            Error(NotStagedErr);
        AllowedTypes.Add('application/xml');
        AllowedTypes.Add('text/xml');
        if not BlobStaging.NormalizeMetadata(ContentType, StagedName, AllowedTypes) then
            Error(NotXmlErr);
        MaxBytes := Setup."Max File Bytes";
        if (MaxBytes < 1) or (MaxBytes > Http.DefaultMaxFileBytes()) then
            MaxBytes := Http.DefaultMaxFileBytes();
        if TempBlob.Length() = 0 then
            Error(NotXmlErr);
        if TempBlob.Length() > MaxBytes then
            Error(TooLargeErr, MaxBytes);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        if not XmlDocument.ReadFrom(InStr, XmlDoc) then
            Error(NotXmlErr);
        Clear(InStr);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        Content.Read(InStr);
        Content.GetSubText(Body, 1);
        Boundary := 'bift' + DelChr(Format(CreateGuid(), 0, 4), '=', '-');
        if Body.Contains(Boundary) then
            Error(NotXmlErr);
        Multipart := '--' + Boundary + CrLf() + 'Content-Disposition: form-data; name="file"; filename="' + SafeName(FileName) + '"' + CrLf() +
            'Content-Type: application/xml' + CrLf() + CrLf() + Body + CrLf() + '--' + Boundary + '--' + CrLf();

        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'validate');
        if not Parts.TrySendValidate(Setup, Multipart, Boundary, AccessToken, StatusCode, ResponseText) then
            Error(GetLastErrorText());
        if StatusCode <> 200 then begin
            if (StatusCode = 400) and (Parts.ProviderCode(ResponseText) = 'UNKNOWN_DOCUMENT') then
                Error(UnknownDocumentErr);
            Error(FailedErr, StatusCode, Parts.ProviderCode(ResponseText));
        end;
        if not Answer.ReadFrom(ResponseText) then
            Parts.RefuseInvalidAnswer('/v1/validate');
        ResultText := Parts.TextProperty(Answer, 'result');
        if not (ResultText in ['OK', 'WARNING', 'ERROR']) then
            Parts.RefuseInvalidAnswer('/v1/validate');
        if Answer.Get('assertions', Value) then begin
            if not Value.IsArray() then
                Parts.RefuseInvalidAnswer('/v1/validate');
            foreach Item in Value.AsArray() do begin
                if not Item.IsObject() then
                    Parts.RefuseInvalidAnswer('/v1/validate');
                Provider := Item.AsObject();
                Clear(Mapped);
                Mapped.Add('severity', Parts.Clip(Parts.TextProperty(Provider, 'status'), 250));
                Mapped.Add('code', Parts.Clip(Parts.TextProperty(Provider, 'test'), 250));
                Mapped.Add('message', Parts.Clip(Parts.TextProperty(Provider, 'title'), 250));
                Mapped.Add('location', Parts.Clip(Parts.TextProperty(Provider, 'location'), 250));
                Assertions.Add(Mapped);
            end;
        end;
        Detected := Parts.TextProperty(Answer, 'document_format');
        Response.Add('status', 'Success');
        Response.Add('result', ResultText);
        Response.Add('assertions', Assertions);
        if Detected <> '' then
            Response.Add('detectedFormat', Parts.Clip(Detected, 250));
        Argument.SetResponseJson(Response);
    end;

    local procedure CrLf() Result: Text
    begin
        Result[1] := 13;
        Result[2] := 10;
    end;

    local procedure SafeName(FileName: Text): Text
    var
        Result: Text;
        i: Integer;
        Letter: Text[1];
    begin
        for i := 1 to StrLen(FileName) do begin
            Letter := CopyStr(FileName, i, 1);
            if StrPos('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-', Letter) > 0 then
                Result += Letter
            else
                Result += '_';
        end;
        exit(Result);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"The connection is in data.connectionCode."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."},{"name":"stagingId","type":"string","format":"uuid","required":true,"description":"A staged XML file owned by the caller. It is consumed (taken) by this request."},{"name":"fileName","type":"string","required":true,"description":"The file name, 1 to 250 characters, ending in .xml."}]');
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"result","type":"string","description":"OK, WARNING or ERROR, exactly as the Validator reported."},{"name":"assertions","type":"array","description":"Only assertions the Validator sent.","children":[{"name":"severity","type":"string","description":"Validator status."},{"name":"code","type":"string","description":"Validator test."},{"name":"message","type":"string","description":"Validator title."},{"name":"location","type":"string","description":"Validator location."}]},{"name":"detectedFormat","type":"string","description":"The detected document format when reported.","optional":true}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid or unknown request field, unconfigured connection, refused or failed provider read, or an invalid provider answer. Refusals name the fixed path, HTTP status and a sanitized code. No partial result.","fix":"Correct the request or setup. 400 and 404 are never retried with unchanged input; 429, 500, 503 and timeouts were already retried up to three attempts, so try again later."},{"code":"PermissionDenied","when":"The caller lacks the customer read capability. No provider call.","fix":"Assign BIFROST MAVRead ori (or Foundation Read or Full)."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect": "read", "changes": "POSTs one multipart file to the Validator (a read despite POST). Takes the staged file. No invoice or Business Central record is created.", "idempotent": true, "permissionSet": "BIFROST MAVRead ori", "preconditions": ["Customer read capability. Provider scope validate. No approval is needed and no Business Central record is written."]}');
        exit(true);
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom('[{"name":"Maventa.Receivers.Lookup","useInsteadWhen":"Find the recipient of the invoice after it validates."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Stage the XML first, then call this type with the stagingId. After a successful answer (OK, WARNING or ERROR) the staged file is gone: stage it again to validate again. HTTP 400 UNKNOWN_DOCUMENT is a refusal, never a valid document; check that the file is a supported e-invoice format, stage it again and retry."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Validate a staged file","request":{"type":"Maventa.Document.Validate","data":{"connectionCode":"XTEST","stagingId":"00000000-0000-0000-0000-000000000001","fileName":"invoice.xml"}},"response":{"status":"Success","result":"WARNING","assertions":[{"severity":"WARNING","code":"example-test","message":"Example title","location":"/Invoice"}],"detectedFormat":"UBL"}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Validate one staged XML file with the Maventa Validator. The result mirrors the Validator: OK, WARNING and ERROR stay distinct. Nothing is created.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Before any HTTP: field checks, the .xml file name, the owner-bound staging check, the XML content type, the size limit of the connection and well-formed XML. The staged file is taken before the checks on its content; a refusal raised as an error rolls the take back and Foundation retention removes the file later. Reads retry only 429, 500, 503 and timeouts. HTTP 400 UNKNOWN_DOCUMENT and every other non-200 answer are refusals with the HTTP status and a sanitized code; the provider message is never repeated. Maventa stores nothing locally.';
        exit(true);
    end;
}
