@IsTest
private class QuoteBuilderControllerTest {
    private static User rep() {
        return TestUserFactory.createUser('Quote_Generator_User');
    }

    private static String linesJson(List<Map<String, Object>> lines) {
        return JSON.serialize(lines);
    }

    @IsTest
    static void searchesActiveStandardPriceBookProducts() {
        QuoteTestData.createProducts();
        System.runAs(rep()) {
            List<QuoteBuilderController.ProductOption> all = QuoteBuilderController.searchProducts('');
            Assert.areEqual(2, all.size(), 'Inactive products are excluded');
            List<QuoteBuilderController.ProductOption> byCode = QuoteBuilderController.searchProducts('SUP');
            Assert.areEqual(1, byCode.size());
            Assert.areEqual(250, byCode[0].unitPrice);
            Assert.areEqual(2, QuoteBuilderController.searchProducts(null).size());
        }
    }

    @IsTest
    static void saveInsertUpdateAndDeleteLines() {
        List<Product2> products = QuoteTestData.createProducts();
        System.runAs(rep()) {
            Quote__c q = QuoteTestData.createQuote();

            QuoteBuilderController.QuoteView v = QuoteBuilderController.saveLines(
                q.Id,
                linesJson(
                    new List<Map<String, Object>>{
                        new Map<String, Object>{
                            'productId' => products[0].Id,
                            'name' => 'Implementation Package',
                            'quantity' => 1,
                            'unitPrice' => 1000,
                            'discountPercent' => 10
                        },
                        new Map<String, Object>{
                            'productId' => products[1].Id,
                            'name' => 'Support Plan',
                            'quantity' => 12,
                            'unitPrice' => 250,
                            'discountPercent' => 0
                        }
                    }
                )
            );
            Assert.areEqual(2, v.lines.size());
            Assert.areEqual(3900, v.quote.Total__c);
            Assert.isTrue(v.editable);
            Assert.areEqual(QuoteSettings.approvalThreshold(), v.approvalThreshold);

            // keep the first line (updated), drop the second
            Id keepId = v.lines[0].Id;
            v = QuoteBuilderController.saveLines(
                q.Id,
                linesJson(
                    new List<Map<String, Object>>{
                        new Map<String, Object>{
                            'id' => keepId,
                            'productId' => products[0].Id,
                            'name' => 'Implementation Package',
                            'quantity' => 2,
                            'unitPrice' => 1000,
                            'discountPercent' => 25
                        }
                    }
                )
            );
            Assert.areEqual(1, v.lines.size());
            Assert.areEqual(keepId, v.lines[0].Id);
            Assert.areEqual(1500, v.quote.Total__c);
            Assert.isTrue(v.quote.Requires_Approval__c);
        }
    }

    @IsTest
    static void saveRollsBackOnError() {
        System.runAs(rep()) {
            Quote__c q = QuoteTestData.createQuote();
            try {
                QuoteBuilderController.saveLines(
                    q.Id,
                    linesJson(
                        new List<Map<String, Object>>{
                            new Map<String, Object>{ 'name' => 'Good', 'quantity' => 1, 'unitPrice' => 10 },
                            new Map<String, Object>{ 'name' => 'Bad', 'quantity' => 0, 'unitPrice' => 10 }
                        }
                    )
                );
                Assert.fail('Expected AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Quantity'), e.getMessage());
            }
            Assert.areEqual(0, [SELECT COUNT() FROM Quote_Line__c WHERE Quote__c = :q.Id]);
        }
    }

    @IsTest
    static void smallDiscountIsApprovedImmediatelyAndPdfIsSaved() {
        System.runAs(rep()) {
            Quote__c q = QuoteTestData.createQuote();
            insert QuoteTestData.line(q.Id, 1, 500, 5);

            Assert.areEqual('Approved', QuoteBuilderController.submitForApproval(q.Id));
            Assert.isFalse(QuoteBuilderController.getQuote(q.Id).editable);

            Id docId = QuoteBuilderController.generatePdf(q.Id);
            ContentDocumentLink link = [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :q.Id
            ];
            Assert.areEqual(docId, link.ContentDocumentId);
            ContentVersion cv = [SELECT Title, PathOnClient FROM ContentVersion WHERE ContentDocumentId = :docId];
            Assert.isTrue(cv.Title.endsWith(' v1'));
            Assert.isTrue(cv.PathOnClient.endsWith('.pdf'));
        }
    }

    @IsTest
    static void bigDiscountGoesThroughApprovalProcess() {
        User owner = rep();
        Quote__c q;
        System.runAs(owner) {
            q = QuoteTestData.createQuote();
            insert QuoteTestData.line(q.Id, 1, 1000, 35);

            Assert.areEqual('Pending Approval', QuoteBuilderController.submitForApproval(q.Id));
            Assert.areEqual('Pending Approval', [SELECT Status__c FROM Quote__c WHERE Id = :q.Id].Status__c);

            try {
                QuoteBuilderController.generatePdf(q.Id);
                Assert.fail('PDF must wait for approval');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('approved'));
            }
        }

        // An admin (the test runner) approves the queue work item
        ProcessInstanceWorkitem item = [
            SELECT Id
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :q.Id
        ];
        Approval.ProcessWorkitemRequest approve = new Approval.ProcessWorkitemRequest();
        approve.setWorkitemId(item.Id);
        approve.setAction('Approve');
        approve.setComments('Approved for strategic account.');
        Assert.isTrue(Approval.process(approve).isSuccess());

        Assert.areEqual('Approved', [SELECT Status__c FROM Quote__c WHERE Id = :q.Id].Status__c);
    }

    @IsTest
    static void rejectionAllowsResubmit() {
        User owner = rep();
        Quote__c q;
        System.runAs(owner) {
            q = QuoteTestData.createQuote();
            insert QuoteTestData.line(q.Id, 1, 1000, 50);
            QuoteBuilderController.submitForApproval(q.Id);
        }
        ProcessInstanceWorkitem item = [
            SELECT Id
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :q.Id
        ];
        Approval.ProcessWorkitemRequest reject = new Approval.ProcessWorkitemRequest();
        reject.setWorkitemId(item.Id);
        reject.setAction('Reject');
        Approval.process(reject);
        Assert.areEqual('Rejected', [SELECT Status__c FROM Quote__c WHERE Id = :q.Id].Status__c);

        System.runAs(owner) {
            Assert.isTrue(QuoteBuilderController.getQuote(q.Id).editable, 'Rejected quotes can be edited again');
        }
    }

    @IsTest
    static void submitValidation() {
        System.runAs(rep()) {
            Quote__c empty = QuoteTestData.createQuote();
            try {
                QuoteBuilderController.submitForApproval(empty.Id);
                Assert.fail('Expected error for a quote with no lines');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('at least one line'));
            }

            insert QuoteTestData.line(empty.Id, 1, 10, 0);
            QuoteBuilderController.submitForApproval(empty.Id);
            try {
                QuoteBuilderController.submitForApproval(empty.Id);
                Assert.fail('Expected error for an already approved quote');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Only Draft or Rejected'));
            }
        }
    }

    @IsTest
    static void pdfControllerLoadsQuoteAndLines() {
        System.runAs(rep()) {
            Quote__c q = QuoteTestData.createQuote();
            insert QuoteTestData.line(q.Id, 3, 100, 0);
            Test.setCurrentPage(Page.QuotePdf);
            QuotePdfController ctrl = new QuotePdfController(new ApexPages.StandardController(q));
            Assert.areEqual(1, ctrl.lines.size());
            Assert.areEqual(300, ctrl.quote.Total__c);
            Assert.areEqual('Quote Test Co', ctrl.quote.Account__r.Name);
            Assert.areEqual(UserInfo.getOrganizationName(), ctrl.companyName);
            Assert.areEqual(Date.today(), ctrl.issuedOn);
        }
    }

    @IsTest
    static void standardPricebookIdInTests() {
        Assert.areEqual(Test.getStandardPricebookId(), QuoteBuilderController.standardPricebookId());
    }
}
