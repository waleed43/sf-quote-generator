@IsTest
private class QuoteCalculatorTest {
    @IsTest
    static void pureCalculation() {
        List<Quote_Line__c> lines = new List<Quote_Line__c>{
            new Quote_Line__c(Quantity__c = 2, Unit_Price__c = 100, Discount_Percent__c = 10),
            new Quote_Line__c(Quantity__c = 1, Unit_Price__c = 50)
        };
        QuoteCalculator.Totals t = QuoteCalculator.calculate(lines, 20);
        Assert.areEqual(250, t.subtotal);
        Assert.areEqual(230, t.total);
        Assert.areEqual(20, t.discountAmount);
        Assert.areEqual(10, t.maxDiscountPercent);
        Assert.isFalse(t.requiresApproval);

        lines[1].Discount_Percent__c = 25;
        Assert.isTrue(QuoteCalculator.calculate(lines, 20).requiresApproval, '25% > 20% threshold');
        Assert.isFalse(QuoteCalculator.calculate(new List<Quote_Line__c>(), 20).requiresApproval);
    }

    @IsTest
    static void thresholdIsExclusive() {
        List<Quote_Line__c> lines = new List<Quote_Line__c>{
            new Quote_Line__c(Quantity__c = 1, Unit_Price__c = 100, Discount_Percent__c = 20)
        };
        Assert.isFalse(QuoteCalculator.calculate(lines, 20).requiresApproval, 'Exactly the threshold is allowed');
    }

    @IsTest
    static void triggerKeepsTotalsInSync() {
        Quote__c q = QuoteTestData.createQuote();
        Quote_Line__c a = QuoteTestData.line(q.Id, 2, 100, 0);
        Quote_Line__c b = QuoteTestData.line(q.Id, 1, 1000, 30);
        insert new List<Quote_Line__c>{ a, b };

        Quote__c after = [
            SELECT Subtotal__c, Total__c, Discount_Amount__c, Max_Discount_Percent__c, Requires_Approval__c
            FROM Quote__c
            WHERE Id = :q.Id
        ];
        Assert.areEqual(1200, after.Subtotal__c);
        Assert.areEqual(900, after.Total__c);
        Assert.areEqual(300, after.Discount_Amount__c);
        Assert.isTrue(after.Requires_Approval__c);

        b.Discount_Percent__c = 5;
        update b;
        after = [SELECT Total__c, Requires_Approval__c FROM Quote__c WHERE Id = :q.Id];
        Assert.areEqual(1150, after.Total__c);
        Assert.isFalse(after.Requires_Approval__c);

        delete b;
        Assert.areEqual(200, [SELECT Total__c FROM Quote__c WHERE Id = :q.Id].Total__c);

        undelete b;
        Assert.areEqual(1150, [SELECT Total__c FROM Quote__c WHERE Id = :q.Id].Total__c);

        Assert.areEqual(
            950,
            [SELECT Line_Total__c FROM Quote_Line__c WHERE Id = :b.Id].Line_Total__c,
            'Formula matches Apex maths'
        );
    }

    @IsTest
    static void validationErrors() {
        Quote__c q = QuoteTestData.createQuote();
        List<Quote_Line__c> bad = new List<Quote_Line__c>{
            QuoteTestData.line(q.Id, 0, 100, 0),
            QuoteTestData.line(q.Id, 1, -5, 0),
            QuoteTestData.line(q.Id, 1, 100, 120)
        };
        List<Database.SaveResult> results = Database.insert(bad, false);
        for (Database.SaveResult sr : results) {
            Assert.isFalse(sr.isSuccess());
        }
        Assert.isTrue(results[0].getErrors()[0].getMessage().contains('Quantity'));
        Assert.isTrue(results[1].getErrors()[0].getMessage().contains('negative'));
        Assert.isTrue(results[2].getErrors()[0].getMessage().contains('between 0 and 100'));
    }

    @IsTest
    static void approvedQuotesAreLocked() {
        Quote__c q = QuoteTestData.createQuote();
        Quote_Line__c l = QuoteTestData.line(q.Id, 1, 100, 0);
        insert l;
        update new Quote__c(Id = q.Id, Status__c = 'Approved');

        l.Quantity__c = 5;
        Database.SaveResult sr = Database.update(l, false);
        Assert.isFalse(sr.isSuccess());
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('Approved'));

        Database.DeleteResult dr = Database.delete(l, false);
        Assert.isFalse(dr.isSuccess());

        Database.SaveResult ins = Database.insert(QuoteTestData.line(q.Id, 1, 1, 0), false);
        Assert.isFalse(ins.isSuccess());
    }

    @IsTest
    static void newQuotesStartAsDraftWithValidity() {
        Quote__c q = new Quote__c(Status__c = 'Approved');
        insert q;
        q = [SELECT Status__c, Valid_Until__c FROM Quote__c WHERE Id = :q.Id];
        Assert.areEqual('Draft', q.Status__c, 'Nobody can create a pre-approved quote');
        Assert.areEqual(Date.today().addDays(QuoteSettings.validityDays()), q.Valid_Until__c);
    }

    @IsTest
    static void settingsFallbacks() {
        QuoteSettings.settingOverride = new Quote_Setting__mdt(
            Discount_Approval_Threshold__c = 15,
            Default_Validity_Days__c = 7
        );
        Assert.areEqual(15, QuoteSettings.approvalThreshold());
        Assert.areEqual(7, QuoteSettings.validityDays());
        QuoteSettings.settingOverride = new Quote_Setting__mdt();
        Assert.areEqual(QuoteSettings.DEFAULT_THRESHOLD, QuoteSettings.approvalThreshold());
        Assert.areEqual(QuoteSettings.DEFAULT_VALIDITY_DAYS, QuoteSettings.validityDays());
    }
}
