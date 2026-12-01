/**
 * Backs the quoteBuilder LWC: product search, saving lines, approval submission and PDF generation.
 */
public with sharing class QuoteBuilderController {
    public static final String APPROVAL_PROCESS = 'Quote_Discount_Approval';

    public class ProductOption {
        @AuraEnabled
        public Id productId;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String productCode;
        @AuraEnabled
        public Decimal unitPrice;
    }

    public class QuoteView {
        @AuraEnabled
        public Quote__c quote;
        @AuraEnabled
        public List<Quote_Line__c> lines;
        @AuraEnabled
        public Decimal approvalThreshold;
        @AuraEnabled
        public Boolean editable;
    }

    /** JSON shape sent by the LWC when saving. */
    public class LineInput {
        public Id id;
        public Id productId;
        public String name;
        public String productCode;
        public Decimal quantity;
        public Decimal unitPrice;
        public Decimal discountPercent;
    }

    @AuraEnabled(cacheable=true)
    public static QuoteView getQuote(Id quoteId) {
        QuoteView v = new QuoteView();
        v.quote = [
            SELECT
                Id,
                Name,
                Status__c,
                Valid_Until__c,
                Subtotal__c,
                Discount_Amount__c,
                Total__c,
                Max_Discount_Percent__c,
                Requires_Approval__c,
                Account__r.Name
            FROM Quote__c
            WHERE Id = :quoteId
            WITH USER_MODE
        ];
        v.lines = [
            SELECT
                Id,
                Product__c,
                Product_Name__c,
                Product_Code__c,
                Quantity__c,
                Unit_Price__c,
                Discount_Percent__c,
                Line_Total__c
            FROM Quote_Line__c
            WHERE Quote__c = :quoteId
            WITH USER_MODE
            ORDER BY Name
        ];
        v.approvalThreshold = QuoteSettings.approvalThreshold();
        v.editable = !QuoteLineTriggerHandler.LOCKED_STATUSES.contains(v.quote.Status__c);
        return v;
    }

    /** Active products with a price in the standard price book. */
    @AuraEnabled(cacheable=true)
    public static List<ProductOption> searchProducts(String searchTerm) {
        String term = '%' + (searchTerm == null ? '' : searchTerm.trim()) + '%';
        Id pricebookId = standardPricebookId();
        List<ProductOption> result = new List<ProductOption>();
        for (PricebookEntry pbe : [
            SELECT Product2Id, Product2.Name, Product2.ProductCode, UnitPrice
            FROM PricebookEntry
            WHERE
                Pricebook2Id = :pricebookId
                AND IsActive = TRUE
                AND Product2.IsActive = TRUE
                AND (Product2.Name LIKE :term
                OR Product2.ProductCode LIKE :term)
            WITH USER_MODE
            ORDER BY Product2.Name
            LIMIT 25
        ]) {
            ProductOption o = new ProductOption();
            o.productId = pbe.Product2Id;
            o.name = pbe.Product2.Name;
            o.productCode = pbe.Product2.ProductCode;
            o.unitPrice = pbe.UnitPrice;
            result.add(o);
        }
        return result;
    }

    /** Replaces the quote's lines with the given list (insert new, update existing, delete removed). */
    @AuraEnabled
    public static QuoteView saveLines(Id quoteId, String linesJson) {
        Savepoint sp = Database.setSavepoint();
        try {
            List<LineInput> inputs = (List<LineInput>) JSON.deserialize(linesJson, List<LineInput>.class);
            Map<Id, Quote_Line__c> existing = new Map<Id, Quote_Line__c>(
                [SELECT Id FROM Quote_Line__c WHERE Quote__c = :quoteId WITH USER_MODE]
            );
            List<Quote_Line__c> toInsert = new List<Quote_Line__c>();
            List<Quote_Line__c> toUpdate = new List<Quote_Line__c>();
            for (LineInput i : inputs) {
                Quote_Line__c l = new Quote_Line__c(
                    Product__c = i.productId,
                    Product_Name__c = i.name,
                    Product_Code__c = i.productCode,
                    Quantity__c = i.quantity,
                    Unit_Price__c = i.unitPrice,
                    Discount_Percent__c = i.discountPercent
                );
                if (i.id != null && existing.containsKey(i.id)) {
                    l.Id = i.id;
                    toUpdate.add(l);
                    existing.remove(i.id);
                } else {
                    l.Quote__c = quoteId;
                    toInsert.add(l);
                }
            }
            if (!existing.isEmpty()) {
                Database.delete(existing.values(), AccessLevel.USER_MODE);
            }
            if (!toUpdate.isEmpty()) {
                Database.update(toUpdate, AccessLevel.USER_MODE);
            }
            if (!toInsert.isEmpty()) {
                Database.insert(toInsert, AccessLevel.USER_MODE);
            }
            return getQuote(quoteId);
        } catch (Exception e) {
            Database.rollback(sp);
            throw auraError(e);
        }
    }

    /**
     * Discount above the threshold -> submit to the Quote_Discount_Approval process.
     * Otherwise the quote is approved straight away. Status is changed in system mode because
     * users only have read access to Status__c (so nobody can approve their own quote by editing it).
     */
    @AuraEnabled
    public static String submitForApproval(Id quoteId) {
        try {
            Quote__c q = [SELECT Id, Status__c, Requires_Approval__c FROM Quote__c WHERE Id = :quoteId WITH USER_MODE];
            if (!new Set<String>{ 'Draft', 'Rejected' }.contains(q.Status__c)) {
                throw new QuoteException('Only Draft or Rejected quotes can be submitted.');
            }
            if ([SELECT COUNT() FROM Quote_Line__c WHERE Quote__c = :quoteId WITH USER_MODE] == 0) {
                throw new QuoteException('Add at least one line before submitting.');
            }
            if (!hasEditAccess(quoteId)) {
                throw new QuoteException('You do not have access to submit this quote.');
            }
            if (!q.Requires_Approval__c) {
                Database.update(new Quote__c(Id = quoteId, Status__c = 'Approved'), AccessLevel.SYSTEM_MODE);
                return 'Approved';
            }
            Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
            req.setObjectId(quoteId);
            req.setProcessDefinitionNameOrId(APPROVAL_PROCESS);
            req.setComments('Discount above the approval threshold.');
            Approval.ProcessResult result = Approval.process(req);
            if (!result.isSuccess()) {
                throw new QuoteException('Approval submission failed: ' + result.getErrors());
            }
            return 'Pending Approval';
        } catch (Exception e) {
            throw auraError(e);
        }
    }

    /** Renders the Visualforce PDF and saves it as a File on the quote. Returns the ContentDocumentId. */
    @AuraEnabled
    public static Id generatePdf(Id quoteId) {
        try {
            return QuotePdfService.savePdf(quoteId);
        } catch (Exception e) {
            throw auraError(e);
        }
    }

    public class QuoteException extends Exception {
    }

    private static Boolean hasEditAccess(Id recordId) {
        return [
            SELECT RecordId, HasEditAccess
            FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :recordId
        ]
        .HasEditAccess;
    }

    @TestVisible
    private static Id standardPricebookId() {
        if (Test.isRunningTest()) {
            return Test.getStandardPricebookId();
        }
        return [SELECT Id FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1].Id;
    }

    private static AuraHandledException auraError(Exception e) {
        String message = e instanceof DmlException ? ((DmlException) e).getDmlMessage(0) : e.getMessage();
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
