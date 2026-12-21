namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Send an exported posted invoice or credit memo after person approval; reconcile uncertain sends by the saved UUID.</summary>
codeunit 10076417 "Mav Inv Send Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        OmitCommitErr: Label 'Invoice sending requires a durable intent. Turn off Omit Commit before preparing or sending the document.', Comment = 'is-IS=Sending reiknings krefst varanlegrar sendingarbeiðni. Slökktu á Sleppa vistun áður en skjalið er undirbúið eða sent.';
        DescriptionLbl: Label 'Send an exported posted invoice or credit memo after person approval; reconcile uncertain sends by the saved UUID.', Comment = 'is-IS=Senda útfluttan bókaðan reikning eða kreditreikning eftir samþykki einstaklings; samræma óvissar sendingar með vistuðu auðkenni.';
        CapabilityNextStepLbl: Label 'Assign the customer capability of this type.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild fyrir þessa tegund.';
        KeywordsLbl: Label 'Maventa invoice, credit memo, send, approval, reconciliation', Comment = 'is-IS=Maventa-reikningur, kreditreikningur, senda, samþykkt, samræming';

    /// <summary>Checks the actual customer capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        TokenMgt: Codeunit "Maventa Token ori";
    begin
        exit(TokenMgt.HasSendCapability());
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

    /// <summary>Read operations are Outbound; linking is Inbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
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
        if Argument."Omit Commit" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, OmitCommitErr, '', '', '', OmitCommitErr);
            exit;
        end;
        Commit();
        if not Codeunit.Run(Codeunit::"Mav Inv Send Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        SendMgt: Codeunit "Maventa Send Mgt ori";
        Response: JsonObject;
    begin
        Response.Add('status', 'Success');
        Response.Add('result', SendMgt.Execute(Argument));
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom('{"subject":{"use":"notUsed","forms":[],"description":"Use data.sourceRecordId for the posted document."},"dataRequired":true,"version":"1.0","contentType":"text/json"}');
        exit(true);
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        Target.ReadFrom('[]');
        exit(true);
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('connectionCode', 'string', true, 'Customer connection, 1-20 characters.'));
        Parameters.Add(Contract.Parameter('sourceRecordId', 'string', true, 'Current-company posted sales invoice or credit memo RecordId, invariant format 9.'));
        Parameters.Add(Contract.Parameter('stagingId', 'string', true, 'Owned staging UUID; file is consumed into the immutable intent. Replays use the original id.'));
        Parameters.Add(Contract.Parameter('fileName', 'string', true, 'Matching XML file name, max 250; no paths, quotes or controls.'));
        Parameters.Add(Contract.Parameter('format', 'string', true, 'PEPPOLBIS30.'));
        Parameters.Add(Contract.Parameter('recipientAddress', 'string', true, 'Business e-invoice destination, 1-250 characters.'));
        Parameters.Add(Contract.Parameter('recipientOperator', 'string', true, 'Business e-invoice operator, 1-250 characters.'));
        Parameters.Add(Contract.Parameter('disabledRoutes', 'array', true, 'Zero to three unique values: email, print, einvoice. The exact selection is approved and persisted.'));
        Parameters.Add(Contract.Parameter('approvalId', 'string', false, 'Approval UUID returned by preparation; a person approves on Maventa Approvals.'));
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error."},{"name":"result","type":"object","children":[{"name":"exchangeEntryId","type":"string","description":"Durable intent UUID."},{"name":"invoiceId","type":"string","description":"Our persisted provider invoice UUID."},{"name":"state","type":"string","description":"Prepared, Sending, Unknown, Sent or Failed; Sent means accepted, not necessarily delivered."},{"name":"duplicate","type":"boolean","description":"An existing immutable intent was used."},{"name":"approvalId","type":"string","description":"Person approval UUID."},{"name":"approvalRequired","type":"boolean","description":"Preparation response; review on Maventa Approvals."}]}]}');
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom('[{"code":"Validation","when":"Invalid input, changed intent, inaccessible source, foreign staging or invalid approval. Zero provider calls.","fix":"Correct the request and obtain a matching person approval."},{"code":"PermissionDenied","when":"Missing MAV Send ori.","fix":"Assign the send capability."}]');
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom('{"mode":"write","changes":"Persists immutable source, binary bytes, SHA256, route, approval and UUID before one provider POST. No accounting posting. Rejects Omit Commit before effects.","idempotent":true,"permissionSet":"MAV Send ori","preconditions":["Person approval bound to the exact payload and credential revision.","Scope invoice:send. Provider charges may apply."]}');
        exit(true);
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom('{"text":"Ordinary chargeable Foundation business type. Provider charges may apply."}');
        exit(true);
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom('[{"name":"Maventa.Document.Validate","useInsteadWhen":"Validate exported XML first; then stage the identical bytes again for Send."}]');
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom('{"text":"Stage exported PEPPOL BIS 3.0 XML and prepare without approvalId. Review recipient, document, hash and route on Maventa Approvals, approve, and repeat with approvalId. Use a fresh dispatch id. The frozen bytes and UUID survive timeout. Unknown must first read invoice and actions; only two confirmed 404 answers permit a same-byte retry. Sent replay never posts again. Never retry a live acceptance POST beyond its test cap."}');
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom('[{"title":"Prepare one exported invoice","request":{"type":"Maventa.Invoice.Send","data":{"connectionCode":"XTEST","sourceRecordId":"112: X-INVOICE","stagingId":"00000000-0000-0000-0000-000000000001","fileName":"invoice.xml","format":"PEPPOLBIS30","recipientAddress":"TEST-RECIPIENT","recipientOperator":"TEST-OPERATOR","disabledRoutes":["email","print"]}}}]');
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Send an already exported PEPPOL BIS 3.0 posted sales invoice or credit memo with a payload-bound person approval. No serializer or accounting posting.';
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Preparation makes no HTTP call. Staging is owned by the caller and current company, XML kind and document number must match the posted record. Preserve the original request including stagingId for replay. 400/401/403/404/422 write refusals are terminal; 429/500/503/timeouts stay Unknown until reconciliation. Reads retry only 429/500/503/timeouts, bounded to three. No raw provider body or credentials are returned. Licence-path checks are not part of per-PR verification.';
        exit(true);
    end;

}
