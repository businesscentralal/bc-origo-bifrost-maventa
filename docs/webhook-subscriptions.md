# Maventa webhooks

Maventa can call an address of ours as soon as a document is received. A playbook can then fetch the document at once instead of at the next scheduled fetch. Webhooks are managed by a person on a page in Business Central. There is no message type for them, because the password must not pass through the assistant or a stored message.

## Before you start

- The connection is enabled on **Maventa Setup**, and the user who owns the API key may read and change company settings at Maventa.
- You have the address of the webhook endpoint from the Bifröst service. The address is not a secret.
- The webhook password is saved in the company's own Key Vault. It has 32 to 100 characters: letters A to Z, numbers, `-` and `_`.
- You have the permission set **MAV Admin ori**, or the Foundation Full role.

## Show the webhooks

Select the connection on **Maventa Setup** and choose **Webhook**. **Maventa Webhooks** reads the company-level `WEBHOOK` subscriptions from Maventa and shows the ID, address and events. User name, password and query are never shown. Nothing from the list is stored. If the list can't be read, the page shows the reason and does not open. Subscriptions of a software vendor (`VENDOR_WEBHOOK`) are not shown or changed.

## Register a webhook

1. Choose **Register Webhook**.
2. Enter the address. It starts with `https://` and has no user name, password, space or `#`.
3. Enter the password and choose **OK**.
4. Check the company, connection, environment and host name, and choose **Yes**.

Business Central sends one `POST /v1/company/notifications` with `https://bifrost:<password>@<address>` and the event `DOCUMENTS.*.RECEIVED`. Maventa then sends the user name and password with every event.

### The address is registered already

Addresses are compared without user name and password. Scheme and host ignore case, and a missing port is 443. Port, path and query must be equal.

| At Maventa | What happens |
| --- | --- |
| One webhook with this address, only for `DOCUMENTS.*.RECEIVED` | You are asked whether to replace the password. The new webhook is registered first, and then the old one is deleted. |
| One webhook with this address and other events, or several with this address | Nothing is changed. The message names the IDs. Delete the ones you do not want, and register again. |

If the old webhook can't be deleted, the message names the ID that may be left. Delete it on the page.

## Delete a webhook

Select the webhook, choose **Delete Webhook** and confirm. The list is read again first. Only a webhook in the company's own list is deleted.

## When the answer is unclear

Nothing is sent twice automatically. If Maventa does not give a clear answer, the message says so and the old webhook is kept. Check the list before you try again. When Maventa confirms a new webhook without a usable ID, the list is read again. The old webhook is deleted only when the list shows the new one.

## Messages and the password

- The password is not stored in Business Central and is not in a log or message. It leaves the field of the dialog as soon as it is entered.
- Text from Maventa is not shown, because it can repeat the address. Messages have the HTTP status, a code from a fixed list and our own explanation.
- HTTP 401 or 403 and a refused sign-in mean a wrong company ID or API key, or that the owner of the API key may not read and change company settings.

## Start receiving from an event

1. Start the ordinary receive steps in a job queue with a job queue category.
2. Prevent overlapping runs of the receiving playbook. Each document can produce an event, and an event can arrive more than once.
3. Keep a scheduled fetch a couple of times a day as a safety net. Maventa removes a subscription after 30 days of failed deliveries without notice.
