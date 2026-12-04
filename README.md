# Quote Generator for Salesforce

> **Portfolio project.** This is a demo build by Waleed Rafique. It is not client work and makes no claims about real-world results.

Reps build a quote in a Lightning Web Component: search products, set quantities and discounts, and watch totals update live. Any discount above a **configurable threshold** goes through an **approval process**. Once approved, one click renders a branded **Visualforce PDF** and saves it as a **File** on the quote.

## Demo video

[![Demo of sf-quote-generator](docs/demo/demo.gif)](docs/demo/demo.mp4)

Click the preview to open the full 69 s walkthrough with English voiceover ([`docs/demo/demo.mp4`](docs/demo/demo.mp4); [transcript](docs/demo/narration.md)), recorded in a Salesforce Developer Edition org with clearly fake "Demo" data. Adds a product in the builder, shows the 20% discount warning, saves and approves, generates the PDF as a File, and shows the Approval History of a quote that was sent for approval. The PDF preview is not shown.

## The problem

Without a CPQ licence, quotes often live in spreadsheets. Discounts get approved over chat (or not at all), totals are retyped by hand, and the PDF the customer receives does not match what is in Salesforce.

## Features

- **Data model:** `Quote__c` (Sales Quote) with master-detail `Quote_Line__c`, linked to Opportunity, Account and Product2.
- **Product picker:** a debounced search over active products in the **standard price book**. Each product is added with its list price.
- **Line editing:** quantity and discount % inputs with inline validation and a warning icon when a line is above the threshold.
- **Live totals in the browser** (`c/quoteMath`). The same maths runs on the server in `QuoteCalculator.cls`, so the screen and the record always agree.
- **Configurable threshold:** custom metadata `Quote_Setting__mdt.Default` (20% approval threshold, 30-day validity). You can change it in Setup without a deploy.
- **Approval process** `Quote_Discount_Approval`:
  - Entry criteria: `Requires_Approval__c = true`.
  - Assigned to the **Quote Approvers** queue.
  - Field updates set the status to Pending Approval, then Approved or Rejected, or back to Draft on recall.
- **Tamper-proof status:** users have **read-only** access to `Status__c` and the totals. Only Apex (in system mode, after checks) and the approval process change them, so nobody can approve their own quote by editing a field.
- **Locked lines:** lines can't be added, edited or deleted while a quote is Pending Approval, Approved or Sent.
- **Visualforce PDF** (`QuotePdf.page`, `renderAs="pdf"`) with company, bill-to, lines, totals and terms. It is saved as a versioned `ContentVersion` (`Q-00001 v1`, `v2`...) and opened in the file preview.
- **Tests:**
  - Apex tests for maths, trigger recalculation, validation, locking, the approval path (submit → approve or reject, run by a permission-set user plus an admin approver) and PDF saving
  - Jest tests for the LWC and the maths module

## Architecture

```mermaid
flowchart LR
    subgraph LWC [quoteBuilder LWC]
        S[Product search] --> L[Editable lines]
        L --> M[quoteMath<br/>live totals + approval warning]
    end
    S -- searchProducts --> C[QuoteBuilderController]
    L -- "saveLines(JSON)" --> C
    C -- USER_MODE DML --> QL[(Quote_Line__c)]
    QL -- trigger --> H[QuoteLineTriggerHandler<br/>validate + lock]
    H --> QC[QuoteCalculator<br/>totals + Requires_Approval__c]
    QC --> Q[(Quote__c)]
    MDT[(Quote_Setting__mdt<br/>threshold)] --> QC
    LWC -- submitForApproval --> C
    C -->|discount ≤ threshold| A1[Status = Approved<br/>system mode]
    C -->|discount > threshold| AP[Approval Process<br/>Quote_Discount_Approval]
    AP --> QUEUE[Quote Approvers queue]
    QUEUE -->|approve / reject| FU[Field updates<br/>Approved / Rejected]
    LWC -- generatePdf --> PS[QuotePdfService]
    PS --> VF[QuotePdf.page<br/>renderAs=pdf]
    PS --> F[(ContentVersion<br/>File on Quote)]
```

## Project structure

```
force-app/main/default
├── classes
│   ├── QuoteBuilderController.cls     # search, save lines, submit, generate PDF
│   ├── QuoteCalculator.cls            # totals + approval flag (bulk-safe)
│   ├── QuoteLineTriggerHandler.cls    # validation, locking, recalculation
│   ├── QuotePdfService.cls            # getContentAsPDF → ContentVersion
│   ├── QuotePdfController.cls         # Visualforce extension
│   ├── QuoteSettings.cls              # reads Quote_Setting__mdt
│   └── *Test.cls, QuoteTestData.cls, TestUserFactory.cls
├── triggers/QuoteLineTrigger, QuoteTrigger
├── pages/QuotePdf.page                # PDF template
├── lwc/quoteBuilder, lwc/quoteMath
├── objects/Quote__c, Quote_Line__c, Quote_Setting__mdt
├── customMetadata/Quote_Setting.Default
├── approvalProcesses/Quote__c.Quote_Discount_Approval
├── workflows/Quote__c                 # status field updates used by the approval process
├── queues/Quote_Approvers
└── permissionsets/Quote_Generator_User
```

## Setup and deploy

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`), Node 20+, and a Dev Hub or [Developer Edition org](https://developer.salesforce.com/signup).

```bash
git clone https://github.com/waleed43/sf-quote-generator.git
cd sf-quote-generator
npm install

sf org login web --set-default-dev-hub --alias devhub
sf org create scratch --definition-file config/project-scratch-def.json --alias quotes --set-default --duration-days 7
# or: sf org login web --alias quotes --set-default   (Developer Edition)

sf project deploy start
sf org assign permset --name Quote_Generator_User
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 10
```

After deploy:

1. **Approvers.** In Setup, go to **Queues → Quote Approvers** and add the users (or a role) who approve discounts.
2. **Products.** Create a few active products with prices in the **Standard Price Book**, or run `sf apex run --file scripts/apex/demo-data.apex` for clearly fake "Demo" products and a sample quote.
3. **Record page.** This is already set up. The deploy includes the **Sales Quotes** tab, page layouts, and the `Quote_Record_Page` FlexiPage, set as the default record page.
4. **Optional.** In Setup, go to **Custom Metadata Types → Quote Setting → Default** to change the threshold or validity days.

To try it, add two products, set one discount to 35% and click **Submit for approval**. Approve the request as a queue member, then click **Generate PDF**.

## Local checks (no org needed)

```bash
npm run lint              # ESLint for LWC
npm run test:unit         # Jest tests for the LWC
npm run prettier:verify   # Prettier (also parses every Apex class and the Visualforce page)
npm run validate:xml      # all metadata XML well-formed
```

A GitHub Actions workflow that runs these checks is included at `ci/github-actions-ci.yml`. To enable it, move the file to `.github/workflows/`.

## Skills demonstrated

- Data modelling: master-detail, lookups, a formula field and custom metadata for configuration
- Declarative automation: an approval process with a queue approver, field updates and recall, driven from Apex with `Approval.ProcessSubmitRequest` and `ProcessWorkitemRequest`
- Apex: bulk-safe trigger handler, aggregate recalculation, savepoint/rollback, `USER_MODE` versus deliberate `SYSTEM_MODE`, and `UserRecordAccess` checks
- Visualforce `renderAs="pdf"`, `PageReference.getContentAsPDF()` and Files (`ContentVersion`, `ContentDocumentLink`)
- LWC: debounced search, an editable table, shared pure-JS module, `NavigationMixin` file preview and toasts
- Security by design: read-only status and totals for users, locked lines during approval, and FLS through a permission set
- Testing: Apex (including the approval process end to end), Jest with mocked navigation, plus ESLint, Prettier and CI

## Tested in a Developer Edition org

Deployed with `sf project deploy start` to a free Salesforce Developer Edition org on 2 Dec 2026. The Apex tests were run there with `sf apex run test --code-coverage`:

| Tests | Result      | Coverage of this project's classes and triggers |
| ----- | ----------- | ----------------------------------------------- |
| 16    | all passing | **98.2%** (220/224 lines)                       |

![Apex test results](docs/screenshots/apex-test-results.png)

## Screenshots

These are from the demo org, with clearly fake "Demo" products and accounts. The approval and the PDF were run through the UI in that org.

**25% discount: approval needed, PDF blocked**

![Quote Builder with a discount above the threshold](docs/screenshots/quote-builder.png)

**After "Submit for approval": locked, Pending Approval, with the Quote Approvers queue in Approval History**

![Quote submitted for approval](docs/screenshots/quote-submitted-for-approval.png)

**Under the threshold: approved, and the generated PDF saved as a File**

![Approved quote with the PDF saved as a File](docs/screenshots/quote-approved-with-pdf.png)

**The generated PDF** (the org's company name is blanked out)

![Generated quote PDF](docs/screenshots/quote-pdf.png)

## Licence

[MIT](LICENSE)
