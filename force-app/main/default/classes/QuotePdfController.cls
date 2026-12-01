/**
 * Extension for the QuotePdf Visualforce page.
 */
public with sharing class QuotePdfController {
    public Quote__c quote { get; private set; }
    public List<Quote_Line__c> lines { get; private set; }
    public String companyName { get; private set; }
    public Date issuedOn { get; private set; }

    public QuotePdfController(ApexPages.StandardController std) {
        Id quoteId = std.getId();
        quote = [
            SELECT
                Id,
                Name,
                Status__c,
                Valid_Until__c,
                Terms__c,
                Subtotal__c,
                Discount_Amount__c,
                Total__c,
                Account__r.Name,
                Account__r.BillingStreet,
                Account__r.BillingCity,
                Account__r.BillingCountry,
                Owner.Name
            FROM Quote__c
            WHERE Id = :quoteId
            WITH USER_MODE
        ];
        lines = [
            SELECT Product_Name__c, Product_Code__c, Quantity__c, Unit_Price__c, Discount_Percent__c, Line_Total__c
            FROM Quote_Line__c
            WHERE Quote__c = :quoteId
            WITH USER_MODE
            ORDER BY Name
        ];
        companyName = UserInfo.getOrganizationName();
        issuedOn = Date.today();
    }
}
