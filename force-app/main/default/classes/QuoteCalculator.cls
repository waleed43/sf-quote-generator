/**
 * Pure quote maths plus a bulk-safe recalculation of Quote__c totals.
 * Kept in Apex (not roll-up summaries) so the approval flag can use the configurable threshold.
 */
public with sharing class QuoteCalculator {
    public class Totals {
        public Decimal subtotal = 0;
        public Decimal discountAmount = 0;
        public Decimal total = 0;
        public Decimal maxDiscountPercent = 0;
        public Boolean requiresApproval = false;
    }

    public static Decimal lineSubtotal(Quote_Line__c l) {
        return nz(l.Quantity__c) * nz(l.Unit_Price__c);
    }

    public static Decimal lineTotal(Quote_Line__c l) {
        return (lineSubtotal(l) * (1 - nz(l.Discount_Percent__c) / 100)).setScale(2, System.RoundingMode.HALF_UP);
    }

    public static Totals calculate(List<Quote_Line__c> lines, Decimal threshold) {
        Totals t = new Totals();
        for (Quote_Line__c l : lines) {
            Decimal sub = lineSubtotal(l);
            Decimal net = lineTotal(l);
            t.subtotal += sub;
            t.total += net;
            t.maxDiscountPercent = Math.max(t.maxDiscountPercent, nz(l.Discount_Percent__c));
        }
        t.subtotal = t.subtotal.setScale(2, System.RoundingMode.HALF_UP);
        t.total = t.total.setScale(2, System.RoundingMode.HALF_UP);
        t.discountAmount = t.subtotal - t.total;
        t.requiresApproval = t.maxDiscountPercent > threshold;
        return t;
    }

    /** Recalculates and saves totals for the given quotes (system context, called from the line trigger). */
    public static void recalculate(Set<Id> quoteIds) {
        quoteIds.remove(null);
        if (quoteIds.isEmpty()) {
            return;
        }
        Decimal threshold = QuoteSettings.approvalThreshold();
        List<Quote__c> updates = new List<Quote__c>();
        for (Quote__c q : [
            SELECT Id, (SELECT Quantity__c, Unit_Price__c, Discount_Percent__c FROM Quote_Lines__r)
            FROM Quote__c
            WHERE Id IN :quoteIds
        ]) {
            Totals t = calculate(q.Quote_Lines__r, threshold);
            updates.add(
                new Quote__c(
                    Id = q.Id,
                    Subtotal__c = t.subtotal,
                    Discount_Amount__c = t.discountAmount,
                    Total__c = t.total,
                    Max_Discount_Percent__c = t.maxDiscountPercent,
                    Requires_Approval__c = t.requiresApproval
                )
            );
        }
        update updates;
    }

    private static Decimal nz(Decimal d) {
        return d == null ? 0 : d;
    }
}
