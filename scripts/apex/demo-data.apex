// Clearly fake demo data. Every record name starts with "Demo".
// Run with: sf apex run --file scripts/apex/demo-data.apex
List<Account> accs = new List<Account>{
    new Account(
        Name = 'Demo - Northwind Traders',
        Industry = 'Retail',
        Rating = 'Warm',
        Website = 'https://www.northwind.example/'
    ),
    new Account(Name = 'Demo - Contoso Health', Industry = 'Healthcare', Rating = 'Warm', Website = 'contoso.example'),
    new Account(
        Name = 'Demo - Fabrikam Logistics',
        Industry = 'Transportation',
        Rating = 'Cold',
        Website = 'HTTP://Fabrikam.example'
    ),
    new Account(Name = 'Demo - Tailspin Software', Industry = 'Technology', Rating = 'Warm')
};
insert accs;

// Products + standard price book entries (Quote Generator)
Pricebook2 std = [SELECT Id, IsActive FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1];
if (!std.IsActive) {
    std.IsActive = true;
    update std;
}
List<Product2> prods = new List<Product2>{
    new Product2(Name = 'Demo - Implementation Package', ProductCode = 'DEMO-IMPL', IsActive = true),
    new Product2(Name = 'Demo - Support Plan (12 months)', ProductCode = 'DEMO-SUP12', IsActive = true),
    new Product2(Name = 'Demo - Training Day', ProductCode = 'DEMO-TRAIN', IsActive = true),
    new Product2(Name = 'Demo - Data Migration', ProductCode = 'DEMO-MIGR', IsActive = true),
    new Product2(Name = 'Demo - Admin Hours (10 pack)', ProductCode = 'DEMO-ADM10', IsActive = true)
};
insert prods;
List<Decimal> prices = new List<Decimal>{ 4000, 1800, 900, 2500, 750 };
List<PricebookEntry> pbes = new List<PricebookEntry>();
for (Integer i = 0; i < prods.size(); i++) {
    pbes.add(
        new PricebookEntry(Pricebook2Id = std.Id, Product2Id = prods[i].Id, UnitPrice = prices[i], IsActive = true)
    );
}
insert pbes;

Quote__c q = new Quote__c(Account__c = accs[3].Id, Terms__c = 'Demo quote. Payment due in 30 days.');
insert q;
insert new List<Quote_Line__c>{
    new Quote_Line__c(
        Quote__c = q.Id,
        Product__c = prods[0].Id,
        Product_Name__c = prods[0].Name,
        Product_Code__c = 'DEMO-IMPL',
        Quantity__c = 1,
        Unit_Price__c = 4000,
        Discount_Percent__c = 10
    ),
    new Quote_Line__c(
        Quote__c = q.Id,
        Product__c = prods[1].Id,
        Product_Name__c = prods[1].Name,
        Product_Code__c = 'DEMO-SUP12',
        Quantity__c = 1,
        Unit_Price__c = 1800,
        Discount_Percent__c = 5
    ),
    new Quote_Line__c(
        Quote__c = q.Id,
        Product__c = prods[2].Id,
        Product_Name__c = prods[2].Name,
        Product_Code__c = 'DEMO-TRAIN',
        Quantity__c = 2,
        Unit_Price__c = 900,
        Discount_Percent__c = 0
    )
};
Quote__c q2 = new Quote__c(Account__c = accs[0].Id, Terms__c = 'Demo quote with a large discount (needs approval).');
insert q2;
insert new List<Quote_Line__c>{
    new Quote_Line__c(
        Quote__c = q2.Id,
        Product__c = prods[3].Id,
        Product_Name__c = prods[3].Name,
        Product_Code__c = 'DEMO-MIGR',
        Quantity__c = 1,
        Unit_Price__c = 2500,
        Discount_Percent__c = 25
    )
};
