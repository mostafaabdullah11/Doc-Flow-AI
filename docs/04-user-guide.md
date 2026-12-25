# DocFlow AI user guide

Follow a supplier invoice or purchase order from upload to a final decision. If the application is not running yet, start with the [setup guide](../README.md#setup-guide).

[Sign in](#sign-in) · [Administrator setup](#administrator-setup) · [Upload a document](#upload-a-document) · [Review a document](#review-a-document) · [Dashboard reports](#dashboard-reports) · [Troubleshooting](#troubleshooting)

## Sign in

Open the workspace address, normally [http://127.0.0.1:8000/](http://127.0.0.1:8000/). Enter your **Work email** and **Password**, then select **Sign in**.

- **Existing company** — Ask the administrator for an employee account.
- **New company** — Follow [Administrator setup](#administrator-setup) to create the first account.
- **Temporary workspace** — Use one of the [sample accounts](../README.md#temporary-workspace) and its password from the current terminal. The sample company already has employees, suppliers and documents.

| Signed in as | Documents you can see | Actions available |
| --- | --- | --- |
| Administrator | All company documents | Manage the company, employees and suppliers. View reports and decisions |
| Uploader | Your own uploads | Create and edit drafts, extract data, submit records and track decisions |
| Reviewer | All company documents | Check submitted records from other employees and record decisions |

Use the sidebar to switch sections. On small screens, select **Open navigation** first. Select **Sign out** beside your name before switching accounts. Sessions expire after eight hours or when the server restarts.

## Administrator setup

### Create the workspace

1. On the sign-in page, select **Register a company**.
2. Enter the company name and unique company tax number. Check the number carefully because it becomes read-only.
3. Enter the administrator's name, work email and a password of 8–128 characters.
4. Select **Create workspace**. You enter the new workspace as its first administrator.

To update the company name, email or phone later, open **Company** → **Company profile** and select **Save changes**.

### Add employees

1. Open **Employees** → **Add employee**.
2. Enter a full name and a unique work email. Choose the role, set **Access** to **Active** and enter a password.
3. Select **Save employee**. Create at least one uploader and one reviewer so different employees can submit and review a document.

Use **Edit** to change a role, reset a password or set access to **Inactive**. Leave **New password (optional)** blank to keep the current password. A password reset or deactivation ends the employee's current sessions. Keep at least one active administrator.

### Link a supplier

1. Open **Suppliers** → **Link supplier**.
2. Enter the exact **Supplier tax number** from the source document and select **Look up supplier**.
3. If a supplier appears, check its name before selecting **Confirm link**. If the name looks wrong, verify the tax number with the supplier first.
4. For a new supplier, enter **Supplier name** and any available contact and address details. Select **Create and link**.
5. Check that the supplier appears in **Suppliers**. Uploaders can now select it when creating drafts.

Several companies can link to the same supplier. Each company keeps its own documents private. A **Shared profile** is read-only. For a supplier linked only to your company, use **Edit** and **Save contact** to update contact details. **Remove link** works only when your company has no documents using that link and another company remains linked.

## Upload a document

Sign in as an **Uploader**. Have the supplier's original file ready. A supplier must already be linked to your company.

### Create a draft

1. Open **Documents** → **Upload document**.
2. Choose **Invoice** or **Purchase order** and select the supplier.
3. Choose the **Source document**. The maximum file size is 10 MB. Use an unencrypted PDF with 1–10 pages, or a JPG or PNG image up to 16 megapixels.
4. Select **Create draft**. The record opens with its source file and editable details. Select **Open file** for a larger view.

### Check the details

Select **Extract data** to suggest values, or enter the details manually. Compare every value with the source, especially identifiers, decimal points and dates. **Retry extraction** fills empty fields and suggests line items only when the line list is empty. **Extraction history** shows the text returned by each attempt and a confidence score when available.

If **Tax number on source** appears, compare it with the original. Correct a misread number or switch to the matching supplier. A mismatch prevents submission.

| Field | Invoice | Purchase order |
| --- | --- | --- |
| Reference and date | Invoice number and invoice date | Order number and order date |
| Optional deadline | Due date | Delivery date |
| Currency | Three letters, such as EGP | Three letters, such as USD |
| Line items | At least one complete line | At least one complete line |
| Printed amounts | Printed subtotal, tax and printed total. Enter `0` for zero tax | Printed total |

Use **Add line** for each item. Enter a description, a positive quantity with up to three decimal places and a nonnegative unit price with up to four decimal places. Complete or remove any unfinished lines before saving. Enter printed amounts to two decimal places.

**Example invoice.** Two boxes at EGP 50 each give a calculated line subtotal of EGP 100. With EGP 10 tax, the expected total is EGP 110. If the invoice shows EGP 115, check the quantities, prices and tax again. Preserve the printed amount if the discrepancy is on the source itself. The reviewer will see a blocking finding.

### Save, submit and follow up

- Select **Save draft** to keep work in progress. You can reopen your draft from **Documents**. Save before navigating away or refreshing.
- Select **Submit for review** once the fields and lines are complete. Check that the status changes to **In review**. The submitted details are now read-only.
- To follow up, search **Documents** by reference, filename, supplier or document type. Open the record to see its status, reviewer, decision time and any comments once a decision is recorded.

The application rounds each line to two decimal places before adding the lines. It compares that sum with the invoice subtotal and adds tax for the invoice total. A purchase order uses the line sum directly. Amount discrepancies enter review as blocking findings. A deadline before the issue date produces a warning.

## Review a document

Sign in as a **Reviewer**. **Documents** initially shows **In review**. Choose **All statuses** to find an earlier decision.

1. Open a record and compare the source file against the supplier, reference, dates, line items, currency and amounts.
2. Work through **Review checks**. Open linked records in a separate tab to compare them with the current document.
3. After handling the checks, enter any explanation in **Comments (optional)** under **Final decision**.
4. Select **Approve** or **Reject**, then confirm the decision. To verify it, select **All statuses** and reopen the record.

| Review check | How to respond |
| --- | --- |
| Blocking amount discrepancy | Recalculate from the source. Use **Mark resolved** only when you can account for the difference. This action leaves the printed amounts unchanged. Reject the record if the discrepancy makes it unacceptable. |
| Date warning | Check the printed dates. A warning alone allows approval. |
| Possible duplicate | Open the linked record. The same supplier, document type and reference can trigger a flag even if the amounts differ. **Dismiss** a false match. **Confirm** a genuine duplicate and reject the copy. |
| Order match | Compare the invoice subtotal with the purchase order total, then check the currency, dates and items. **Confirm** a valid link or **Dismiss** an unrelated suggestion. A pending order match alone allows approval. |

**Approve** stays disabled while a blocking issue is open or a duplicate flag is pending or confirmed. A reviewer cannot decide their own upload. **The first recorded decision is final.** A rejected document remains available with its history. If a corrected document is needed, the uploader can create a new draft and the reviewer should check any resulting duplicate flag.

### Example from the temporary workspace

Sign in as `omar@reed.example` and open `INV-26-0005`. The subtotal is EGP 2,420 and tax is EGP 242. The expected total is EGP 2,662. The source shows EGP 2,712, a difference of EGP 50. Check **Review checks** for the blocking finding. You can inspect the discrepancy without recording a decision.

## Dashboard reports

Sign in as an **Administrator** and open **Dashboard**.

1. Choose a **Report**. Narrow the results with **From**, **To**, **Supplier** or **Document type**, then select **Apply**.
2. The dates include both endpoints and use the upload date in Cairo. A document issued in January and uploaded in February belongs to the February results.
3. Select **View** beside a result count to see its documents. Open a document to inspect its details. Use **Show all** to leave the selected group or **Reset** to clear the filters.

| Report | What it tells you |
| --- | --- |
| Upload activity | How many documents each uploader has at each status, by type |
| Approved supplier totals | Approved amounts by supplier, with currencies and document types kept separate |
| Open validation issues | Which rules still have unresolved findings and how severe they are |
| Extraction performance | How extraction engines performed. Each retry counts as an attempt and unscored attempts are excluded from average confidence |
| Duplicate reviews | How many suspected copies are pending, confirmed or dismissed |
| Order matching | Which approved or in-review records have confirmed, pending or missing matches |
| Reviewer decisions | Decisions by reviewer and average hours from upload to decision, including time spent in draft |

## Troubleshooting

| Problem | Next step |
| --- | --- |
| My sign-in fails | Ask the administrator to check your account and access status. In a temporary workspace, use the password printed at the latest launch. |
| I cannot find a document | Clear the search, choose **All statuses** and check your company and role. Uploaders see only their own documents. |
| The supplier is missing | Ask the administrator to link it by tax number. Refresh the list before uploading. |
| Extraction returns no useful text | Check the original file, enter the fields manually or ask the person running the app to check the [OCR setup](../README.md#setup-guide). |
| Submission fails | Check the supplier tax number, required dates, reference, currency, complete lines and printed amounts. Include zero tax explicitly for an untaxed invoice. |
| A review action fails after another employee saved | Refresh the record and check its latest findings and decision before acting again. |
| A report is empty | Select **Reset** and check the upload dates. Temporary sample records may fall outside the selected range. |
