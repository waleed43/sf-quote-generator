/**
 * Validates lines, blocks edits on quotes that are in or past approval, and keeps quote totals in sync.
 */
public with sharing class QuoteLineTriggerHandler {
    public static final Set<String> LOCKED_STATUSES = new Set<String>{ 'Pending Approval', 'Approved', 'Sent' };

    public static void beforeUpsert(List<Quote_Line__c> lines) {
        for (Quote_Line__c l : lines) {
            if (l.Quantity__c == null || l.Quantity__c <= 0) {
                l.Quantity__c.addError('Quantity must be greater than zero.');
            }
            if (l.Unit_Price__c == null || l.Unit_Price__c < 0) {
                l.Unit_Price__c.addError('Unit price cannot be negative.');
            }
            if (l.Discount_Percent__c != null && (l.Discount_Percent__c < 0 || l.Discount_Percent__c > 100)) {
                l.Discount_Percent__c.addError('Discount must be between 0 and 100.');
            }
        }
        blockLockedQuotes(lines);
    }

    public static void beforeDelete(List<Quote_Line__c> lines) {
        blockLockedQuotes(lines);
    }

    public static void afterChange(List<Quote_Line__c> newLines, List<Quote_Line__c> oldLines) {
        Set<Id> quoteIds = new Set<Id>();
        for (Quote_Line__c l : newLines == null ? new List<Quote_Line__c>() : newLines) {
            quoteIds.add(l.Quote__c);
        }
        for (Quote_Line__c l : oldLines == null ? new List<Quote_Line__c>() : oldLines) {
            quoteIds.add(l.Quote__c);
        }
        QuoteCalculator.recalculate(quoteIds);
    }

    private static void blockLockedQuotes(List<Quote_Line__c> lines) {
        Set<Id> quoteIds = new Set<Id>();
        for (Quote_Line__c l : lines) {
            quoteIds.add(l.Quote__c);
        }
        Map<Id, Quote__c> quotes = new Map<Id, Quote__c>(
            [SELECT Id, Status__c FROM Quote__c WHERE Id IN :quoteIds AND Status__c IN :LOCKED_STATUSES]
        );
        for (Quote_Line__c l : lines) {
            if (quotes.containsKey(l.Quote__c)) {
                l.addError('Lines cannot be changed while the quote is ' + quotes.get(l.Quote__c).Status__c + '.');
            }
        }
    }
}
