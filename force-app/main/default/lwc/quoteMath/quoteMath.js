/**
 * Client-side quote maths. Mirrors QuoteCalculator.cls so the user sees totals
 * (and the approval warning) before saving.
 */
const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;
const num = (v) => {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
};

export function lineTotal(line) {
    return round2(num(line.quantity) * num(line.unitPrice) * (1 - num(line.discountPercent) / 100));
}

export function calculateTotals(lines = [], threshold = 20) {
    let subtotal = 0;
    let total = 0;
    let maxDiscountPercent = 0;
    lines.forEach((l) => {
        subtotal += num(l.quantity) * num(l.unitPrice);
        total += lineTotal(l);
        maxDiscountPercent = Math.max(maxDiscountPercent, num(l.discountPercent));
    });
    subtotal = round2(subtotal);
    total = round2(total);
    return {
        subtotal,
        total,
        discountAmount: round2(subtotal - total),
        maxDiscountPercent,
        requiresApproval: maxDiscountPercent > num(threshold)
    };
}

/** Returns an error message for a line, or null when it is valid. */
export function validateLine(line) {
    if (num(line.quantity) <= 0) {
        return 'Quantity must be greater than zero.';
    }
    if (num(line.unitPrice) < 0) {
        return 'Unit price cannot be negative.';
    }
    const d = num(line.discountPercent);
    if (d < 0 || d > 100) {
        return 'Discount must be between 0 and 100.';
    }
    return null;
}
