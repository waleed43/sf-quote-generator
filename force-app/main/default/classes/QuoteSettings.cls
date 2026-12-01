/**
 * Reads the Default record of Quote_Setting__mdt (deployed with the project).
 */
public with sharing class QuoteSettings {
    public static final Decimal DEFAULT_THRESHOLD = 20;
    public static final Integer DEFAULT_VALIDITY_DAYS = 30;

    @TestVisible
    private static Quote_Setting__mdt settingOverride;

    private static Quote_Setting__mdt setting() {
        if (settingOverride != null) {
            return settingOverride;
        }
        return Quote_Setting__mdt.getInstance('Default');
    }

    public static Decimal approvalThreshold() {
        Quote_Setting__mdt s = setting();
        return s == null ||
            s.Discount_Approval_Threshold__c == null
            ? DEFAULT_THRESHOLD
            : s.Discount_Approval_Threshold__c;
    }

    public static Integer validityDays() {
        Quote_Setting__mdt s = setting();
        return s == null ||
            s.Default_Validity_Days__c == null
            ? DEFAULT_VALIDITY_DAYS
            : s.Default_Validity_Days__c.intValue();
    }
}
