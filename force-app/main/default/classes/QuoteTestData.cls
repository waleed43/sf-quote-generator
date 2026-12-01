@IsTest
public class QuoteTestData {
    /** Two active products in the standard price book (created as the admin running the test). */
    public static List<Product2> createProducts() {
        List<Product2> products = new List<Product2>{
            new Product2(Name = 'Implementation Package', ProductCode = 'IMPL-01', IsActive = true),
            new Product2(Name = 'Support Plan', ProductCode = 'SUP-12', IsActive = true),
            new Product2(Name = 'Retired Widget', ProductCode = 'OLD-1', IsActive = false)
        };
        insert products;
        Id std = Test.getStandardPricebookId();
        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = std, Product2Id = products[0].Id, UnitPrice = 1000, IsActive = true),
            new PricebookEntry(Pricebook2Id = std, Product2Id = products[1].Id, UnitPrice = 250, IsActive = true),
            new PricebookEntry(Pricebook2Id = std, Product2Id = products[2].Id, UnitPrice = 5, IsActive = true)
        };
        return products;
    }

    public static Quote__c createQuote() {
        Account acc = new Account(Name = 'Quote Test Co', BillingCity = 'Lahore', BillingCountry = 'Pakistan');
        insert acc;
        Quote__c q = new Quote__c(Account__c = acc.Id, Terms__c = 'Payment due in 30 days.');
        insert q;
        return q;
    }

    public static Quote_Line__c line(Id quoteId, Decimal qty, Decimal price, Decimal discount) {
        return new Quote_Line__c(
            Quote__c = quoteId,
            Product_Name__c = 'Item',
            Quantity__c = qty,
            Unit_Price__c = price,
            Discount_Percent__c = discount
        );
    }
}
