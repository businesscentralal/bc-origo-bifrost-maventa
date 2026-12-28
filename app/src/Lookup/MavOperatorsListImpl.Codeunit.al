namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>List the operators defined by Maventa.</summary>
codeunit 10076415 "Mav Operators List Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'List the operators defined by Maventa.', Comment = 'is-IS=Birta rekstraraðila sem Maventa skilgreinir.';
        CapabilityNextStepLbl: Label 'Assign the customer read capability (BIFROST MAVRead ori) to the user.', Comment = 'is-IS=Úthlutaðu notandanum viðskiptavinaheimild til lesturs (BIFROST MAVRead ori).';
        KeywordsLbl: Label 'Maventa operators, operator list, definitions', Comment = 'is-IS=Maventa-rekstraraðilar, rekstraraðilalisti, skilgreiningar';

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
        if not Codeunit.Run(Codeunit::"Mav Operators List Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Maventa Setup ori";
        Request: JsonObject;
        Response: JsonObject;
        Operators: JsonArray;
        Rows: JsonArray;
        Row: JsonObject;
        Candidate: JsonObject;
        Item: JsonToken;
        Code: Text;
        ConnectionCode: Code[20];
        AccessToken: SecretText;
    begin
        Request := Argument.GetRequestJson();
        Parts.ValidateFieldNames(Request, '|connectionCode|');
        ConnectionCode := Parts.ParseConnectionCode(Request);
        Parts.RequireConfigured(ConnectionCode, Setup);
        AccessToken := TokenMgt.GetCustomerScopeToken(ConnectionCode, 'lookup');
        Rows := Parts.ReadLookupList(Setup, AccessToken, '/v1/definitions/operators', '/v1/definitions/operators', Request);
        foreach Item in Rows do begin
            if not Item.IsObject() then
                Parts.RefuseInvalidAnswer('/v1/definitions/operators');
            Row := Item.AsObject();
            Code := Parts.TextProperty(Row, 'operator_id');
            if Code = '' then
                Parts.RefuseInvalidAnswer('/v1/definitions/operators');
            Clear(Candidate);
            Candidate.Add('code', Parts.Clip(Code, 250));
            Candidate.Add('name', Parts.Clip(Parts.TextProperty(Row, 'name'), 250));
            Operators.Add(Candidate);
        end;
        Response.Add('status', 'Success');
        Response.Add('operators', Operators);
        Argument.SetResponseJson(Response);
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
        Parameters.ReadFrom('[{"name":"connectionCode","type":"string","format":"code20","required":true,"description":"An enabled customer connection in this Business Central company; 1 to 20 characters."}]');
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success."},{"name":"operators","type":"array","description":"Operators in provider order.","children":[{"name":"code","type":"string","description":"The operator id."},{"name":"name","type":"string","description":"The operator name."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"BusinessCentralError","when":"Invalid or unknown request field, unconfigured connection, refused or failed provider read, or an invalid provider answer. Refusals name the fixed path, the HTTP status and Maventa''s code when it is safe to show. For HTTP 400 with the code invalid_parameters the error says that Maventa refused a value and shows Maventa''s code, message and details, without sent values, keys and web addresses. No partial result.","fix":"Correct the request or setup. 400 and 404 are never retried with unchanged input; 429, 500, 503 and timeouts were already retried up to three attempts, so try again later."},{"code":"PermissionDenied","when":"The caller lacks the customer read capability. No provider call.","fix":"Assign BIFROST MAVRead ori (or Foundation Read or Full)."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"effect": "read", "changes": "Reads GET /v1/definitions/operators. May renew the lookup token cache.", "idempotent": true, "permissionSet": "BIFROST MAVRead ori", "preconditions": ["Customer read capability. Provider scope lookup. No approval is needed and no Business Central record is written."]}');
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
        Related.ReadFrom('[{"name":"Maventa.Receivers.Lookup","useInsteadWhen":"Search receivers; each row names its operator."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Read the list once and cache it on the caller side. It has no parameters other than the connection."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"List operators","request":{"type":"Maventa.Operators.List","data":{"connectionCode":"XTEST"}},"response":{"status":"Success","operators":[{"code":"EXAMPLE","name":"Example Operator"}]}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'List the operators of the Maventa network as code and name.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Reads retry only 429, 500, 503 and timeouts, at most three attempts. The provider country field is dropped. Unknown provider fields are ignored.';
        exit(true);
    end;
}
