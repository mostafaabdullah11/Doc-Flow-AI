# DocFlow AI — user guide

## Administrator

Sign in with an administrator account or register a new company. The dashboard summarizes documents, approvals and validation findings. Use the report selector and date/supplier/type filters to inspect the seven reports. The employee directory lets an administrator create accounts with ADMIN, REVIEWER or UPLOADER roles. The supplier directory links suppliers by their tax numbers. Shared supplier profiles are read-only; a supplier already used by a document cannot be unlinked.

## Uploader

Sign in with an uploader account. Select Documents, choose Upload document, select the document type and linked supplier, and upload the source file. Use extraction to suggest values or enter fields manually. Check the source, supplier, line items, dates and printed totals. Save a draft or submit the complete document for review.

## Reviewer

Sign in with a reviewer account. Open documents in review, inspect the source and extracted fields, and investigate validation issues, duplicate flags and invoice/order matches. Resolve or record outcomes for findings before approving. A rejected document can retain unresolved findings. A final decision cannot be edited.

## Local files and accounts

Use Sign out to switch roles. The MySQL login is separate from application credentials. The supplied seed accounts receive usable passwords only when the launcher is explicitly run with -PrepareDemo or -Demo. Back up persistent uploads along with the MySQL database.
