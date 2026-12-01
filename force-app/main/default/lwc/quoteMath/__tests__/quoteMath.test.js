import { lineTotal, calculateTotals, validateLine } from 'c/quoteMath';

describe('quoteMath', () => {
    it('calculates a discounted line total', () => {
        expect(lineTotal({ quantity: 2, unitPrice: 100, discountPercent: 10 })).toBe(180);
        expect(lineTotal({ quantity: 3, unitPrice: 9.99 })).toBe(29.97);
        expect(lineTotal({ quantity: 'x', unitPrice: 10 })).toBe(0);
    });

    it('matches the Apex calculator for a mixed quote', () => {
        const t = calculateTotals(
            [
                { quantity: 2, unitPrice: 100, discountPercent: 10 },
                { quantity: 1, unitPrice: 50 }
            ],
            20
        );
        expect(t).toEqual({
            subtotal: 250,
            total: 230,
            discountAmount: 20,
            maxDiscountPercent: 10,
            requiresApproval: false
        });
    });

    it('flags approval only above the threshold', () => {
        expect(calculateTotals([{ quantity: 1, unitPrice: 100, discountPercent: 20 }], 20).requiresApproval).toBe(
            false
        );
        expect(calculateTotals([{ quantity: 1, unitPrice: 100, discountPercent: 20.5 }], 20).requiresApproval).toBe(
            true
        );
        expect(calculateTotals().total).toBe(0);
    });

    it('validates lines', () => {
        expect(validateLine({ quantity: 0, unitPrice: 1 })).toMatch(/Quantity/);
        expect(validateLine({ quantity: 1, unitPrice: -1 })).toMatch(/negative/);
        expect(validateLine({ quantity: 1, unitPrice: 1, discountPercent: 101 })).toMatch(/between/);
        expect(validateLine({ quantity: 1, unitPrice: 1, discountPercent: 15 })).toBeNull();
    });
});
