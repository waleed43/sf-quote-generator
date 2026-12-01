trigger QuoteLineTrigger on Quote_Line__c(
    before insert,
    before update,
    before delete,
    after insert,
    after update,
    after delete,
    after undelete
) {
    if (Trigger.isBefore) {
        if (Trigger.isDelete) {
            QuoteLineTriggerHandler.beforeDelete(Trigger.old);
        } else {
            QuoteLineTriggerHandler.beforeUpsert(Trigger.new);
        }
    } else {
        QuoteLineTriggerHandler.afterChange(Trigger.new, Trigger.old);
    }
}
