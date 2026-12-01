trigger QuoteTrigger on Quote__c(before insert) {
    Integer days = QuoteSettings.validityDays();
    for (Quote__c q : Trigger.new) {
        // New quotes always start as Draft; only Apex/approvals move them forward
        q.Status__c = 'Draft';
        if (q.Valid_Until__c == null) {
            q.Valid_Until__c = Date.today().addDays(days);
        }
    }
}
