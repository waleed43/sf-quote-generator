/**
 * Renders pages/QuotePdf.page as a PDF and stores it as a File (ContentVersion) on the quote.
 */
public with sharing class QuotePdfService {
    public class PdfException extends Exception {
    }

    public static Id savePdf(Id quoteId) {
        Quote__c q = [
            SELECT Id, Name, Status__c, Requires_Approval__c
            FROM Quote__c
            WHERE Id = :quoteId
            WITH USER_MODE
        ];
        if (q.Status__c != 'Approved' && q.Status__c != 'Sent') {
            throw new PdfException('The quote must be approved before a PDF can be generated.');
        }

        PageReference page = Page.QuotePdf;
        page.getParameters().put('id', quoteId);
        // getContentAsPDF() is not supported in test context
        Blob pdf = Test.isRunningTest() ? Blob.valueOf('%PDF-test') : page.getContentAsPDF();

        Integer version = [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :quoteId] + 1;
        ContentVersion cv = new ContentVersion(
            Title = q.Name + ' v' + version,
            PathOnClient = q.Name + '.pdf',
            VersionData = pdf,
            FirstPublishLocationId = quoteId
        );
        insert cv;
        return [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
    }
}
