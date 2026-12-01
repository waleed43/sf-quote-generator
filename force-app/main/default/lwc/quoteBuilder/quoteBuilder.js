import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getQuote from '@salesforce/apex/QuoteBuilderController.getQuote';
import searchProducts from '@salesforce/apex/QuoteBuilderController.searchProducts';
import saveLines from '@salesforce/apex/QuoteBuilderController.saveLines';
import submitForApproval from '@salesforce/apex/QuoteBuilderController.submitForApproval';
import generatePdf from '@salesforce/apex/QuoteBuilderController.generatePdf';
import CURRENCY from '@salesforce/i18n/currency';
import { calculateTotals, lineTotal, validateLine } from 'c/quoteMath';

const SEARCH_DELAY_MS = 300;
let keySeed = 0;
const newKey = () => `new-${++keySeed}`;

export default class QuoteBuilder extends NavigationMixin(LightningElement) {
    @api recordId;

    currencyCode = CURRENCY;
    quote;
    lines = [];
    threshold = 20;
    editable = true;
    dirty = false;
    isBusy = false;
    error;

    searchTerm = '';
    results = [];
    searchTimer;
    wiredQuote;

    @wire(getQuote, { quoteId: '$recordId' })
    wiredQuoteHandler(result) {
        this.wiredQuote = result;
        if (result.data) {
            const v = result.data;
            this.quote = v.quote;
            this.threshold = v.approvalThreshold;
            this.editable = v.editable;
            this.lines = v.lines.map((l) => ({
                key: l.Id,
                id: l.Id,
                productId: l.Product__c,
                name: l.Product_Name__c,
                productCode: l.Product_Code__c,
                quantity: l.Quantity__c,
                unitPrice: l.Unit_Price__c,
                discountPercent: l.Discount_Percent__c || 0
            }));
            this.dirty = false;
            this.error = undefined;
        } else if (result.error) {
            this.error = reduceError(result.error);
        }
    }

    // ---------- view model ----------
    get rows() {
        return this.lines.map((l) => ({
            ...l,
            total: lineTotal(l),
            error: validateLine(l),
            overThreshold: Number(l.discountPercent) > this.threshold
        }));
    }
    get hasLines() {
        return this.lines.length > 0;
    }
    get totals() {
        return calculateTotals(this.lines, this.threshold);
    }
    get hasInvalidLines() {
        return this.lines.some((l) => validateLine(l));
    }
    get status() {
        return this.quote ? this.quote.Status__c : '';
    }
    get readOnly() {
        return !this.editable;
    }
    get saveDisabled() {
        return this.readOnly || !this.dirty || this.isBusy || this.hasInvalidLines;
    }
    get submitDisabled() {
        return this.readOnly || this.dirty || this.isBusy || !this.hasLines;
    }
    get pdfDisabled() {
        return this.isBusy || !(this.status === 'Approved' || this.status === 'Sent');
    }
    get submitLabel() {
        return this.totals.requiresApproval ? 'Submit for approval' : 'Approve quote';
    }
    get hasResults() {
        return this.results.length > 0;
    }

    // ---------- product search ----------
    handleSearch(event) {
        this.searchTerm = event.target.value;
        clearTimeout(this.searchTimer);
        if (!this.searchTerm || this.searchTerm.length < 2) {
            this.results = [];
            return;
        }
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.searchTimer = setTimeout(() => this.runSearch(), SEARCH_DELAY_MS);
    }

    async runSearch() {
        try {
            this.results = await searchProducts({ searchTerm: this.searchTerm });
        } catch (e) {
            this.toast('Search failed', reduceError(e), 'error');
        }
    }

    handleAddProduct(event) {
        const product = this.results.find((p) => p.productId === event.currentTarget.dataset.productId);
        if (!product) {
            return;
        }
        this.lines = [
            ...this.lines,
            {
                key: newKey(),
                id: null,
                productId: product.productId,
                name: product.name,
                productCode: product.productCode,
                quantity: 1,
                unitPrice: product.unitPrice,
                discountPercent: 0
            }
        ];
        this.dirty = true;
        this.results = [];
        this.searchTerm = '';
    }

    // ---------- line editing ----------
    handleLineChange(event) {
        const { key, field } = event.target.dataset;
        const value = event.target.value === '' ? null : Number(event.target.value);
        this.lines = this.lines.map((l) => (l.key === key ? { ...l, [field]: value } : l));
        this.dirty = true;
    }

    handleRemove(event) {
        const { key } = event.currentTarget.dataset;
        this.lines = this.lines.filter((l) => l.key !== key);
        this.dirty = true;
    }

    // ---------- actions ----------
    async handleSave() {
        await this.run(async () => {
            const payload = this.lines.map(
                ({ id, productId, name, productCode, quantity, unitPrice, discountPercent }) => ({
                    id,
                    productId,
                    name,
                    productCode,
                    quantity,
                    unitPrice,
                    discountPercent
                })
            );
            await saveLines({ quoteId: this.recordId, linesJson: JSON.stringify(payload) });
            this.toast('Quote saved', 'Lines and totals were updated.', 'success');
            await refreshApex(this.wiredQuote);
        });
    }

    async handleSubmit() {
        await this.run(async () => {
            const status = await submitForApproval({ quoteId: this.recordId });
            const message =
                status === 'Pending Approval'
                    ? `A discount is above ${this.threshold}%, so the quote was sent for approval.`
                    : 'No approval needed. You can generate the PDF now.';
            this.toast(`Quote ${status.toLowerCase()}`, message, 'success');
            await refreshApex(this.wiredQuote);
        });
    }

    async handlePdf() {
        await this.run(async () => {
            const documentId = await generatePdf({ quoteId: this.recordId });
            this.toast('PDF saved', 'The quote PDF was saved to Files on this record.', 'success');
            this[NavigationMixin.Navigate]({
                type: 'standard__namedPage',
                attributes: { pageName: 'filePreview' },
                state: { selectedRecordId: documentId }
            });
        });
    }

    async run(action) {
        this.isBusy = true;
        try {
            await action();
        } catch (e) {
            this.toast('Something went wrong', reduceError(e), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}

function reduceError(error) {
    if (Array.isArray(error?.body)) {
        return error.body.map((e) => e.message).join(', ');
    }
    return error?.body?.message || error?.message || 'Unknown error';
}
